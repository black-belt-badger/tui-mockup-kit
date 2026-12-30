{-# LANGUAGE CPP #-}
module TUI.Mockup.Brick.Lifetime (withExitEvents, shutdownTerminal) where

import Brick.BChan (BChan)
import qualified Graphics.Vty as V
import System.Exit (ExitCode(..))

#ifndef mingw32_HOST_OS
import Brick.BChan (newBChan, writeBChanNonBlocking)
import Control.Concurrent (forkFinally, newEmptyMVar, putMVar, takeMVar)
import Control.Exception (bracket, bracket_, finally, throwIO)
import Control.Monad (void, when)
import Foreign.C.Error (throwErrnoIfMinus1Retry)
import Foreign.C.Types (CInt(..))
import System.Posix.IO (closeFd, createPipe, fdWrite)
import System.Posix.Types (Fd(..))
import System.IO (hIsTerminalDevice, stdin, stdout)
import System.IO.Error (catchIOError)
import System.Posix.Signals (Handler(Catch), installHandler, sigHUP, sigTERM)

foreign import ccall safe "mockup_wait_input_hangup" waitInputHangup :: Fd -> IO CInt
#endif

-- Deliver lifecycle events through Brick's event loop. Vty remains the sole
-- reader of stdin. Restore the caller's signal handlers when the runner ends.
withExitEvents :: (Maybe (BChan ExitCode) -> IO a) -> IO a
#ifdef mingw32_HOST_OS
withExitEvents action = action Nothing
#else
withExitEvents action = do
  channel <- newBChan 1
  let notify code = void (writeBChanNonBlocking channel (ExitFailure code))
      handler signal code run = bracket
        (installHandler signal (Catch (notify code)) Nothing)
        (\previous -> installHandler signal previous Nothing)
        (const run)
      watch cancel = do
        lost <- throwErrnoIfMinus1Retry "poll(stdin)" (waitInputHangup cancel)
        when (lost /= 0) (notify 129)
  handler sigHUP 129 $ handler sigTERM 143 $
    bracket createPipe (\(r, w) -> closeFd r `finally` closeFd w) $ \(r, w) -> do
      done <- newEmptyMVar
      bracket_ (forkFinally (watch r) (putMVar done))
               (fdWrite w "x" >> takeMVar done >>= either throwIO pure)
               (action (Just channel))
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
      inputLive <- hIsTerminalDevice stdin
      outputLive <- hIsTerminalDevice stdout
      case (inputLive, outputLive) of
        (False, True) -> V.releaseDisplay out `finally` V.releaseTerminal out
        (_, False) -> pure ()
        (True, True) -> ioError err
    out = V.outputIface vty
#endif
