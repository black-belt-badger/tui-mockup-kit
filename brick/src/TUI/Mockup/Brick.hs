-- | Terminal plumbing shared by native, keyboard-driven mockups.
module TUI.Mockup.Brick
  ( Terminal(..), Input(..), decodeVtyKey, runTerminal, fits, tokyoNight, rgb ) where

import Brick
import Control.Exception (onException)
import Control.Monad (unless, when)
import Control.Monad.IO.Class (liftIO)
import Data.ByteString (ByteString)
import qualified Graphics.Vty as V
import System.Environment (lookupEnv)
import System.Exit (ExitCode(..), die, exitWith)
import System.IO (hIsTerminalDevice, stdin, stdout)
import TUI.Mockup.Brick.Lifetime (withExitEvents, shutdownTerminal)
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

data Screen s = Screen { session :: s, bounds :: (Int, Int), exitStatus :: ExitCode }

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
runTerminal :: Terminal s -> s -> IO ()
runTerminal terminal initial = do
  inputTTY <- hIsTerminalDevice stdin
  outputTTY <- hIsTerminalDevice stdout
  term <- lookupEnv "TERM"
  unless (inputTTY && outputTTY && term /= Just "dumb") $
    die "Open the interactive demo in a terminal with ANSI support."
  mono <- maybe False (not . null) <$> lookupEnv "NO_COLOR"
  withExitEvents $ \events -> do
    (final, vty) <- customMainWithDefaultVty events (app mono) (Screen initial (0,0) ExitSuccess)
    let status = exitStatus final
    shutdownTerminal status vty
    when (status /= ExitSuccess) (exitWith status)
  where
    app mono = App
      { appDraw = \s -> [draw s]
      , appChooseCursor = neverShowCursor
      , appStartEvent = do
          vty <- getVtyHandle
          let out = V.outputIface vty
          -- Brick 2.9 runs this hook before the event loop's exception handler.
          size <- liftIO $ (do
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
        AppEvent status -> put s { exitStatus = status } >> halt
        VtyEvent (V.EvResize w h) -> put s { bounds = (w,h) }
        VtyEvent (V.EvKey (V.KChar 'c') [V.MCtrl]) -> put s { exitStatus = ExitFailure 130 } >> halt
        _ | not (ready s) -> pure ()
        VtyEvent (V.EvKey k []) -> dispatch (KeyPress k)
        VtyEvent (V.EvPaste bytes) -> dispatch (Paste bytes)
        _ -> pure ()
