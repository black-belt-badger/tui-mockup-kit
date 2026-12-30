{-# LANGUAGE CApiFFI, CPP #-}
module Main (main) where

import Brick (attrMap, str)
import qualified Data.ByteString as Bytes
import qualified Graphics.Vty as V
import System.Environment (getArgs)
#ifdef linux_HOST_OS
import Control.Concurrent (MVar, newEmptyMVar, putMVar, runInBoundThread, takeMVar)
import Control.Exception (bracket_, finally)
import Control.Monad (replicateM_, unless)
import Data.List (sort)
import Foreign.C.Error (Errno(..), throwErrnoIfMinus1Retry)
import Foreign.C.Types (CInt(..))
import Foreign.Marshal.Array (allocaArray, peekArray)
import Foreign.Ptr (Ptr)
import System.Environment (getExecutablePath)
import System.IO (Handle, hClose, hFlush, hGetChar, hIsTerminalDevice, hPutStrLn, stderr, stdout)
import System.Posix.IO (fdToHandle)
import System.Posix.Process (executeFile)
import System.Posix.Signals (Handler(Catch, CatchOnce, CatchInfo, CatchInfoOnce, Default, Ignore), SignalInfo(..),
                            SignalSpecificInfo(..), addSignal, blockSignals, emptySignalSet,
                            getPendingSignals, getSignalMask, inSignalSet, installHandler, raiseSignal, setSignalMask, sigHUP, sigINT, sigTERM, sigUSR1, unblockSignals)
#endif
import TUI.Mockup.Brick

-- The probe exposes the runner's callback boundary to the tmux test.
main :: IO ()
main = getArgs >>= runProbe

runProbe :: [String] -> IO ()
#ifdef linux_HOST_OS
runProbe ("--thread-pending-sigint" : args) = runInBoundThread $ do
  mask <- getSignalMask
  unless (inSignalSet sigINT mask) (fail "thread-directed SIGINT needs to be blocked")
  raiseSignal sigINT
  runProbe args
#endif
runProbe args = do
  let probe = case args of
        ["--fail-first-frame"] -> terminal { drawScreen = \_ _ -> error "fixture first draw failed" }
        ["--runtime-faults"] -> terminal { drawScreen = runtimeDraw, onInput = runtimeInput }
        _ -> terminal
  let initial = (0 :: Int, Bytes.empty, ' ')
      run = runTerminal probe initial
#ifdef linux_HOST_OS
      scoped = runTerminalSession probe initial
      hup = addSignal sigHUP emptySignalSet
  case args of
    -- exec makes every new RTS thread inherit the blocked mask. The parent
    -- closes the actual master; there is no test-generated SIGHUP.
    ["--defer-hup"] -> do
      exe <- getExecutablePath
      blockSignals hup
      executeFile exe False ["--release-hup-on-return"] Nothing
    ["--release-hup-on-return"] -> run `finally` do
      mask <- getSignalMask
      unless (inSignalSet sigHUP mask) (fail "caller's SIGHUP mask changed")
      previous <- installHandler sigHUP Default Nothing
      case previous of
        Default -> do
          unblockSignals hup
          outputLive <- hIsTerminalDevice stdout
          hPutStrLn (if outputLive then stdout else stderr) "caller unmasked SIGHUP"
        _ -> fail "caller's SIGHUP disposition changed"
    ["--inspect-hup"] -> observeCaller run (const (pure ()))
    ["--inspect-scoped-hup"] -> observeCaller scoped (const (pure ()))
    ["--checkpoint-window-hup"] -> observeCallerWith maskedCheckpoint scoped (const (pure ()))
    ["--late-hup"] -> run `finally` waitForControllingClose
    ["--custom-hup"] -> observeCustomCaller Catch run
    ["--custom-scoped-hup"] -> observeCustomCaller Catch scoped
    ["--once-hup"] -> observeCustomCaller CatchOnce run
    ["--once-scoped-hup"] -> observeCustomCaller CatchOnce scoped
    ["--info-hup"] -> observeInfoCaller 2 CatchInfo run
    ["--info-scoped-hup"] -> observeInfoCaller 2 CatchInfo scoped
    ["--info-once-hup"] -> observeInfoCaller 1 CatchInfoOnce run
    ["--info-once-scoped-hup"] -> observeInfoCaller 1 CatchInfoOnce scoped
    ["--mask-hup"] -> observeMaskedCaller run
    ["--mask-scoped-hup"] -> observeMaskedCaller scoped
    ["--native-hup"] -> observeNativeCaller run
    ["--native-scoped-hup"] -> observeNativeCaller scoped
    ["--native-info-hup"] -> observeNativeInfoCaller run
    ["--native-info-scoped-hup"] -> observeNativeInfoCaller scoped
    ["--native-info-once-hup"] -> observeNativeInfoOnceCaller run
    ["--native-info-once-scoped-hup"] -> observeNativeInfoOnceCaller scoped
    ["--scoped-hup"] -> scoped `finally` do
      -- This caller continues after the session and chooses its own policy.
      previous <- installHandler sigHUP Ignore Nothing
      case previous of
        Default -> waitForControllingClose
        _ -> fail "session did not restore the default SIGHUP disposition"
    _ -> run
#else
  run
#endif
  where
    terminal = Terminal (40, 10) (attrMap V.defAttr []) draw input
    draw _ (count, bytes, key) =
      str (show count ++ " paste(s) " ++ show (Bytes.unpack bytes) ++ " key=" ++ [key])
    input (Paste bytes) (count, _, key) = Just (count + 1, bytes, key)
    input (KeyPress (V.KChar 'q')) _ = Nothing
    input (KeyPress (V.KChar c)) (count, bytes, _) = Just (count, bytes, c)
    input _ state = Just state
    runtimeInput (KeyPress (V.KChar 'i')) _ = error "fixture input callback failed"
    runtimeInput event state = input event state
    runtimeDraw size@(width, _) state@(_, _, key)
      | key == 'd' || (key == 'r' && width >= 80) = error "fixture redraw failed"
      | otherwise = draw size state

#ifdef linux_HOST_OS
-- Snapshot on the caller thread before announcing the marker. While the
-- supervisor reads the marker, the RTS may already be running GC on this
-- OS thread with user signals temporarily blocked.
checkpoint :: Handle -> String -> IO ()
checkpoint = checkpointWith id

checkpointWith :: (IO () -> IO ()) -> Handle -> String -> IO ()
checkpointWith duringReport control marker = do
  tid <- getTid
  snapshot <- getSignalMask
  pending <- getPendingSignals
  let bits = sum [2 ^ (sig - 1) | sig <- [1 .. signalLimit - 1], inSignalSet sig snapshot] :: Integer
  duringReport $ do
    let intState = if inSignalSet sigINT pending then "INT=pending" else "INT=clear"
    hPutStrLn control (unwords [show bits, intState, "TID=" ++ show tid, marker])
    hFlush control
    ack <- hGetChar control
    unless (ack == 'x') (fail ("missing acknowledgement for " ++ marker))

-- Hold SIGINT blocked through the acknowledgement to exercise the sampling
-- window without depending on GC timing.
maskedCheckpoint :: Handle -> String -> IO ()
maskedCheckpoint control "second master closed" = do
  original <- getSignalMask
  checkpointWith (bracket_ (blockSignals (addSignal sigINT emptySignalSet)) (setSignalMask original))
    control "second master closed"
maskedCheckpoint control marker = checkpoint control marker

observeCaller :: IO () -> (Handle -> IO ()) -> IO ()
observeCaller = observeCallerWith checkpoint

observeCallerWith :: (Handle -> String -> IO ()) -> IO () -> (Handle -> IO ()) -> IO ()
observeCallerWith report action afterClose = do
  control <- fdToHandle 3
  report control "before takeover"
  action `finally` do
    report control "caller cleanup pending"
    report control "second master closed"
    afterClose control
    hClose control
    hPutStrLn stderr "caller cleanup finished"

-- A caught bit in /proc cannot identify a Haskell callback. Require delivery
-- to this closure after the caller has regained control of the signal.
observeCustomCaller :: (IO () -> Handler) -> IO () -> IO ()
observeCustomCaller makeHandler = observeDeliveries 1 $ \ack ->
  makeHandler (hPutStrLn stderr "caller handled SIGHUP" >> ack)

-- Emit the fields provided by unix. The probe receives no expected origin.
observeInfoCaller :: Int -> ((SignalInfo -> IO ()) -> Handler) -> IO () -> IO ()
observeInfoCaller count makeHandler = observeDeliveries count $ \ack -> makeHandler $ \info -> do
  let Errno err = siginfoError info
      specific = case siginfoSpecific info of
        NoSignalSpecificInfo -> "NoSignalSpecificInfo"
        SigChldInfo{} -> "SigChldInfo"
  hPutStrLn stderr (unwords ["CatchInfo", show (siginfoSignal info), show err, specific])
  ack

observeDeliveries :: Int -> (IO () -> Handler) -> IO () -> IO ()
observeDeliveries count makeHandler action = do
  arrived <- newEmptyMVar
  _ <- installHandler sigHUP (makeHandler (putMVar arrived ())) Nothing
  observeCaller action $ \control -> replicateM_ count $ do
    awaitDelivery arrived
    checkpoint control "callback completed"

awaitDelivery :: MVar () -> IO ()
awaitDelivery arrived = do
  original <- getSignalMask
  if inSignalSet sigHUP original
    then bracket_ (unblockSignals (addSignal sigHUP emptySignalSet)) (setSignalMask original)
           (takeMVar arrived)
    else takeMVar arrived

-- Query sa_mask directly. The callback runs on an RTS thread, whose blocked
-- signals do not describe the native action that queued the callback.
foreign import ccall unsafe "gettid" getTid :: IO CInt
foreign import capi unsafe "signal.h value NSIG" signalLimit :: CInt
foreign import ccall unsafe "probe_hup_mask_members" hupMaskMembers :: Ptr CInt -> IO CInt

hupActionMask :: IO [CInt]
hupActionMask = allocaArray (fromIntegral signalLimit) $ \members -> do
  count <- throwErrnoIfMinus1Retry "sigaction(SIGHUP)" (hupMaskMembers members)
  peekArray (fromIntegral count) members

observeMaskedCaller :: IO () -> IO ()
observeMaskedCaller action = do
  arrived <- newEmptyMVar
  let requested = addSignal sigUSR1 (addSignal sigTERM emptySignalSet)
      callback = hPutStrLn stderr "caller handled SIGHUP" >> putMVar arrived ()
  _ <- installHandler sigHUP (Catch callback) (Just requested)
  before <- hupActionMask
  let verify = do
        after <- hupActionMask
        unless (after == before) $
          fail ("SIGHUP action mask changed from " ++ show before ++ " to " ++ show after)
  observeCaller (action `finally` verify) $ \control -> do
    awaitDelivery arrived
    verify
    checkpoint control "callback completed"

foreign import ccall unsafe "probe_install_native_hup" installNativeHup :: IO CInt
foreign import ccall unsafe "probe_native_hup_matches" nativeHupMatches :: IO CInt

foreign import ccall unsafe "probe_install_native_info_hup" installNativeInfoHup :: IO CInt
foreign import ccall unsafe "probe_native_info_hup_matches" nativeInfoHupMatches :: IO CInt

foreign import ccall unsafe "probe_install_native_info_once_hup" installNativeInfoOnceHup :: IO CInt
foreign import ccall unsafe "probe_native_info_once_hup_matches" nativeInfoOnceHupMatches :: IO CInt
foreign import ccall unsafe "probe_native_hup_is_default" nativeHupIsDefault :: IO CInt

data NativeLifetime = Persistent | OneShot

observeNativeCaller, observeNativeInfoCaller, observeNativeInfoOnceCaller :: IO () -> IO ()
observeNativeCaller = observeNativeAction Persistent installNativeHup nativeHupMatches
observeNativeInfoCaller = observeNativeAction Persistent installNativeInfoHup nativeInfoHupMatches
observeNativeInfoOnceCaller = observeNativeAction OneShot installNativeInfoOnceHup nativeInfoOnceHupMatches

observeNativeAction :: NativeLifetime -> IO CInt -> IO CInt -> IO () -> IO ()
observeNativeAction lifetime install inspect action = do
  _ <- throwErrnoIfMinus1Retry "install native SIGHUP" install
  let verify = do
        members <- hupActionMask
        matches <- throwErrnoIfMinus1Retry "inspect native SIGHUP" inspect
        unless (matches == 1 && members == sort [sigUSR1, sigTERM]) $
          fail ("native SIGHUP action mismatch: handler/flags=" ++ show matches ++ " mask=" ++ show members)
  verify
  observeCaller (action `finally` verify) $ \control -> do
    -- A blocked late HUP is pending here. The supervisor waits for the C
    -- callback's write before acknowledging, including for process-directed HUP.
    original <- getSignalMask
    bracket_ (unblockSignals (addSignal sigHUP emptySignalSet)) (setSignalMask original)
      (checkpoint control "native delivery enabled")
    case lifetime of
      Persistent -> verify
      OneShot -> do
        isDefault <- throwErrnoIfMinus1Retry "inspect SIGHUP after delivery" nativeHupIsDefault
        unless (isDefault == 1) (fail "one-shot SIGHUP did not reset to SIG_DFL")
    checkpoint control "callback completed"

waitForControllingClose :: IO ()
waitForControllingClose = do
  control <- fdToHandle 3
  checkpoint control "caller cleanup pending"
  hClose control
  hPutStrLn stderr "caller cleanup finished"
#endif
