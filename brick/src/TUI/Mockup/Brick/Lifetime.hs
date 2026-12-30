{-# LANGUAGE CPP #-}
module TUI.Mockup.Brick.Lifetime (Lifecycle(..), Lifetime(..), withLifecycleEvents, stopProcess, supportsSuspend, saveInputMode, guardVtyResume, guardVtyOutput, shutdownTerminal) where

import Brick.BChan (BChan)
import qualified Graphics.Vty as V
import System.Exit (ExitCode(..))

#ifndef mingw32_HOST_OS
import Brick.BChan (newBChan, writeBChan)
import Control.Concurrent (forkIO, killThread, newEmptyMVar, putMVar, runInBoundThread, takeMVar, threadWaitRead)
import Control.Exception (bracket, finally, fromException, mask, onException, throwIO, try)
import Control.Monad (void, when)
import Foreign.C.Error (Errno(..), eIO, throwErrnoIfMinus1, throwErrnoIfMinus1Retry)
import Foreign.C.Types (CInt(..))
import Foreign.Marshal.Alloc (alloca)
import Foreign.Ptr (Ptr)
import Foreign.Storable (peek)
import System.Posix.IO (closeFd, createPipe, fdWrite, stdInput, stdOutput)
import System.Posix.Process (getProcessGroupID)
import System.Posix.Terminal (getTerminalProcessGroupID, getTerminalAttributes, setTerminalAttributes, TerminalState(Immediately))
import System.Posix.Types (Fd(..))
import System.IO (hIsTerminalDevice, stdout)
import System.IO.Error (catchIOError, ioeGetLocation)
import GHC.IO.Exception (ioe_errno)
import System.Posix.Signals (Handler(Catch), addSignal, emptySignalSet, getSignalMask, setSignalMask, unblockSignals, installHandler, raiseSignal, sigHUP, sigSTOP, sigTERM, sigTSTP)

#ifdef linux_HOST_OS
import Control.Concurrent (readMVar)
import Control.Exception (mask_)
import Control.Monad (join)
import System.Posix.Signals.Exts (continueProcess, windowChange)
#endif

data HupScope
foreign import ccall unsafe "mockup_take_hup" takeHup :: Ptr (Ptr HupScope) -> IO Fd
foreign import ccall unsafe "mockup_release_hup" releaseHup :: Ptr HupScope -> CInt -> IO CInt
foreign import ccall unsafe "mockup_tty_hung_up" ttyHungUp :: Fd -> IO CInt

foreign import ccall unsafe "mockup_tty_sends_sighup" ttySendsHup :: Fd -> IO CInt
foreign import ccall safe "mockup_wait_tty_hangup" waitTtyHangup :: Fd -> Fd -> IO CInt
#endif

data Lifecycle = Exit ExitCode | Suspend
data Lifetime = Executable | Session

supportsSuspend :: Bool
stopProcess :: IO ()
#ifdef mingw32_HOST_OS
supportsSuspend = False
stopProcess = pure ()
#else
supportsSuspend = True
-- By the time the process stops, Vty has finished releasing its terminal.
stopProcess = do
  raiseSignal sigSTOP
  group <- getProcessGroupID
  -- With a controlling tty, a background SIGCONT must leave the shell in
  -- charge. A supervisor using a PTY without job control may resume directly.
  foreground <- getTerminalProcessGroupID stdInput `catchIOError` const (pure group)
  when (foreground > 0 && foreground /= group) stopProcess
#endif

-- Snapshot before GHC or Vty configures stdin. GHC can leave ICANON off
-- until process exit, whereas the shell needs its original mode on suspend.
saveInputMode :: IO (IO ())
#ifdef mingw32_HOST_OS
saveInputMode = pure (pure ())
#else
saveInputMode = do
  original <- getTerminalAttributes stdInput
  pure (setTerminalAttributes stdInput original Immediately)
#endif

-- vty-unix installs the same Catch action for continue and resize. It sets
-- the raw attributes, then queues ResumeAfterInterrupt. Guard the action on
-- its own signal thread, where the exception is raised. Vty removes these
-- handlers on shutdown and installs new ones on each foreground resume.
guardVtyResume :: IO ()
#ifdef linux_HOST_OS
guardVtyResume = mapM_ guard [continueProcess, windowChange]
  where
    guard signal = mask_ $ do
      action <- newEmptyMVar
      previous <- installHandler signal (Catch (join (readMVar action))) Nothing
      case previous of
        Catch poke -> putMVar action (guardHangup stdInput "setTerminalAttributes" poke)
        _ -> do
          -- A backend with a different disposition retains its own behavior.
          void (installHandler signal previous Nothing)
          putMVar action (raiseSignal signal)
#else
guardVtyResume = pure ()
#endif

-- Let the watcher deliver Exit 129 even if a redraw beats it to the dead
-- display. Wrap shutdown too: Brick calls it while unwinding other errors.
guardVtyOutput :: V.Vty -> V.Vty
#ifndef mingw32_HOST_OS
guardVtyOutput vty = vty
  { V.update = writing . V.update vty
  , V.refresh = writing (V.refresh vty)
  , V.shutdown = writing (V.shutdown vty)
  }
  where writing = guardHangup stdOutput "fdWriteBuf"

guardHangup :: Fd -> String -> IO () -> IO ()
guardHangup fd location action = action `catchIOError` \err ->
  if ioeGetLocation err == location && Just eIO == (Errno <$> ioe_errno err)
  then do
    lost <- ttyHungUp fd
    when (lost == 0) (ioError err)
  else ioError err
#else
guardVtyOutput = id
#endif

-- Deliver lifecycle events through Brick's event loop. Vty remains the sole
-- reader of stdin.
withLifecycleEvents :: Lifetime -> (Maybe (BChan Lifecycle) -> IO a) -> IO a
#ifdef mingw32_HOST_OS
withLifecycleEvents _ action = action Nothing
#else
withLifecycleEvents lifetime action = do
  channel <- newBChan 8
  let notify = writeBChan channel
      handler signal callback run = bracket
        (installHandler signal (Catch callback) Nothing)
        (\previous -> installHandler signal previous Nothing)
        (const run)
      watch hupFd cancel = do
        lost <- throwErrnoIfMinus1Retry "poll(terminal)" (waitTtyHangup cancel hupFd)
        when (lost /= 0) (notify (Exit (ExitFailure 129)))
      runWatcher hupFd = bracket createPipe (\(r, w) -> closeFd r `finally` closeFd w) $ \(r, w) -> do
        done <- newEmptyMVar
        bracket (forkIO (watch hupFd r `finally` putMVar done ()))
                (\tid -> fdWrite w "x" >> killThread tid >> takeMVar done)
                (const (action (Just channel)))
      installHup = alloca $ \slot -> do
        fd <- throwErrnoIfMinus1Retry "take SIGHUP" (takeHup slot)
        scope <- peek slot
        pure (scope, fd)
      -- Cleanup always restores the original action, except for the CLI's
      -- late default-HUP guard when the controlling master remains live.
      withHup run = mask $ \restore -> do
        (scope, hupFd) <- installHup
        let release guardDefault = void $
              throwErrnoIfMinus1 "restore SIGHUP" (releaseHup scope guardDefault)
        (result, guardDefault) <- run restore hupFd `onException` release 0
        release guardDefault
        pure result
  result <- withHup $ \restore hupFd -> do
    inputOwner <- (/= 0) <$> ttySendsHup stdInput
    outputOwner <- (/= 0) <$> ttySendsHup stdOutput
    result <- try $ restore $ handler sigTERM (notify (Exit (ExitFailure 143))) $
      handler sigTSTP (notify Suspend) (runWatcher hupFd)
    inputLost <- (/= 0) <$> ttyHungUp stdInput
    outputLost <- (/= 0) <$> ttyHungUp stdOutput
    -- POLLHUP can precede signal delivery. Consume the controlling HUP
    -- before restoring a disposition that might terminate the caller.
    let controllingLost = (inputOwner && inputLost) || (outputOwner && outputLost)
    when controllingLost $
      runInBoundThread $ bracket getSignalMask setSignalMask $ \_ -> do
        unblockSignals (addSignal sigHUP emptySignalSet)
        threadWaitRead hupFd
    let guardDefault = case (lifetime, result) of
          (Executable, Left err)
            | fromException err == Just (ExitFailure 129)
            , not controllingLost
            , (outputOwner && inputLost) || (inputOwner && outputLost) -> 1
          _ -> 0
    pure (result, guardDefault)
  either throwIO pure result
#endif

shutdownTerminal :: ExitCode -> V.Vty -> IO ()
#ifdef mingw32_HOST_OS
shutdownTerminal _ = V.shutdown
#else
shutdownTerminal status vty
  | status == ExitFailure 129 || status == ExitFailure 143 =
      V.shutdown vty `catchIOError` recover
  | otherwise = V.shutdown vty
  where
    -- Vty restores input before releasing the display. If the input PTY
    -- vanished, tcsetattr can fail while a separate output PTY still works.
    recover err = do
      guardHangup stdInput "setTerminalAttributes" (ioError err)
      outputLive <- hIsTerminalDevice stdout
      when outputLive $
        writing (V.releaseDisplay out) `finally` writing (V.releaseTerminal out)
    writing = guardHangup stdOutput "fdWriteBuf"
    out = V.outputIface vty
#endif
