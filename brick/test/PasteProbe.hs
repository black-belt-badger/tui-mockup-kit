module Main (main) where

import Brick (attrMap, str)
import qualified Data.ByteString as Bytes
import qualified Graphics.Vty as V
import System.Environment (getArgs)
import TUI.Mockup.Brick

-- The probe exposes the runner's callback boundary to the tmux test.
main :: IO ()
main = do
  args <- getArgs
  let probe = case args of
        ["--fail-first-frame"] -> terminal { drawScreen = \_ _ -> error "fixture first draw failed" }
        ["--runtime-faults"] -> terminal { drawScreen = runtimeDraw, onInput = runtimeInput }
        _ -> terminal
  runTerminal probe (0 :: Int, Bytes.empty, ' ')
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
