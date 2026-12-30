-- | Terminal plumbing shared by native, keyboard-driven mockups.
module TUI.Mockup.Brick
  ( Terminal(..), Input(..), decodeVtyKey, runTerminal, runTerminalSession, fits, tokyoNight, rgb ) where

import Brick
import Control.Exception (onException)
import Control.Monad (unless, when)
import Control.Monad.IO.Class (liftIO)
import Data.ByteString (ByteString)
import qualified Graphics.Vty as V
import Graphics.Vty.Config (defaultConfig)
import Graphics.Vty.CrossPlatform (mkVty)
import System.Environment (lookupEnv)
import System.Exit (ExitCode(..), die, exitWith)
import System.IO (hIsTerminalDevice, stdin, stdout)
import TUI.Mockup.Brick.Lifetime (Lifecycle(..), Lifetime(..), withLifecycleEvents, shutdownTerminal, supportsSuspend, stopProcess, saveInputMode, guardVtyResume, guardVtyOutput)
import TUI.Mockup.Binding (PhysicalKey(..))

data Input = KeyPress V.Key | Paste ByteString

-- | Decode an unmodified Vty key using the spelling of the generated bindings.
-- FormText is a binding pattern. A terminal delivers individual characters.
decodeVtyKey :: V.Key -> Maybe PhysicalKey
decodeVtyKey (V.KChar '\t') = Just (Named "Tab")
decodeVtyKey (V.KChar c)    = Just (Literal c)
decodeVtyKey V.KEnter       = Just (Named "Enter")
decodeVtyKey V.KEsc         = Just (Named "Esc")
decodeVtyKey V.KBS          = Just (Named "Backspace")
decodeVtyKey V.KUp          = Just (Named "Up")
decodeVtyKey V.KDown        = Just (Named "Down")
decodeVtyKey V.KHome        = Just (Named "Home")
decodeVtyKey V.KEnd         = Just (Named "End")
decodeVtyKey _              = Nothing

data Terminal s = Terminal
  { minimumSize :: (Int, Int)
  , colors :: AttrMap
  , drawScreen :: (Int, Int) -> s -> Widget ()
  , onInput :: Input -> s -> Maybe s -- ^ Return Nothing for a normal quit.
  }

data Screen s = Screen { session :: s, bounds :: (Int, Int), outcome :: Lifecycle }

-- | Width and height must both meet the requested size.
fits :: (Int, Int) -> (Int, Int) -> Bool
fits (width, height) (w, h) = width >= w && height >= h

-- | The shared Tokyo Night foreground and background. Callers assign semantic roles.
tokyoNight :: [(AttrName, V.Attr)] -> AttrMap
tokyoNight = attrMap (fg (rgb 192 202 245) `V.withBackColor` rgb 26 27 38)

rgb :: Int -> Int -> Int -> V.Color
rgb = V.rgbColor

-- | The executable must be linked with -threaded. Ctrl+C exits with status
-- 130 after Brick restores the terminal. Normal quit returns to the caller.
-- Let a physical disconnect exit the executable with 129. On Linux a still-live
-- controlling PTY can send a second hangup during the caller's finalizers.
runTerminal :: Terminal s -> s -> IO ()
runTerminal = runWithLifetime Executable

-- | For callers that catch a terminal exit and continue running. Restore their
-- signal dispositions on every path; subsequent hangups belong to the caller.
runTerminalSession :: Terminal s -> s -> IO ()
runTerminalSession = runWithLifetime Session

runWithLifetime :: Lifetime -> Terminal s -> s -> IO ()
runWithLifetime lifetime terminal initial = do
  inputTTY <- hIsTerminalDevice stdin
  outputTTY <- hIsTerminalDevice stdout
  term <- lookupEnv "TERM"
  unless (inputTTY && outputTTY && term /= Just "dumb") $
    die "Open the interactive demo in a terminal with ANSI support."
  mono <- maybe False (not . null) <$> lookupEnv "NO_COLOR"
  withLifecycleEvents lifetime $ \events -> do
    let run current = do
          restoreMode <- saveInputMode
          let buildVty = guardVtyOutput <$> mkVty defaultConfig
          initialVty <- buildVty
          (final, vty) <- customMainWithVty initialVty buildVty events (app mono) (Screen current (0,0) (Exit ExitSuccess))
          case outcome final of
            Suspend -> do
              V.shutdown vty
              restoreMode
              stopProcess
              run (session final)
            Exit status -> do
              shutdownTerminal status vty
              unless (status == ExitSuccess) (exitWith status)
    run initial
  where
    app mono = App
      { appDraw = \s -> [draw s]
      , appChooseCursor = neverShowCursor
      , appStartEvent = do
          vty <- getVtyHandle
          let out = V.outputIface vty
          -- Brick 2.9 runs this hook before the event loop's exception handler.
          size <- liftIO $ (do
            guardVtyResume
            bounds' <- V.displayBounds out
            V.setMode out V.BracketedPaste True
            pure bounds') `onException` V.shutdown vty
          modify (\s -> s { bounds = size })
      , appHandleEvent = handle
      , appAttrMap = const (if mono then attrMap V.defAttr [] else colors terminal)
      }
    ready s = fits (bounds s) (minimumSize terminal)
    draw s
      | ready s = drawScreen terminal (bounds s) (session s)
      | otherwise = str ("Resize to " ++ show w ++ "x" ++ show h ++ "\nCtrl+C exits")
      where (w,h) = minimumSize terminal
    handle event = do
      s <- get
      let dispatch input = case onInput terminal input (session s) of
            Nothing -> halt
            Just next -> put s { session = next }
      case event of
        AppEvent request -> put s { outcome = request } >> halt
        VtyEvent (V.EvKey (V.KChar 'z') [V.MCtrl]) | supportsSuspend -> put s { outcome = Suspend } >> halt
        VtyEvent (V.EvResize w h) -> do
          -- Vty also delivers SIGCONT as a resize at the same dimensions.
          -- Its diff cache may still describe cells another writer erased.
          when (bounds s == (w,h)) (getVtyHandle >>= liftIO . V.refresh)
          put s { bounds = (w,h) }
        VtyEvent (V.EvKey (V.KChar 'c') [V.MCtrl]) -> put s { outcome = Exit (ExitFailure 130) } >> halt
        _ | not (ready s) -> pure ()
        VtyEvent (V.EvKey k []) -> dispatch (KeyPress k)
        VtyEvent (V.EvPaste bytes) -> dispatch (Paste bytes)
        _ -> pure ()
