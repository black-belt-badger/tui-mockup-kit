module Main (main) where

import Brick (attrMap, str)
import qualified Data.ByteString as Bytes
import qualified Graphics.Vty as V
import TUI.Mockup.Brick

-- The probe exposes the runner's callback boundary to the tmux test.
main :: IO ()
main = runTerminal terminal (0 :: Int, Bytes.empty, ' ')
  where
    terminal = Terminal (40, 10) (attrMap V.defAttr []) draw input
    draw _ (count, bytes, key) =
      str (show count ++ " paste(s) " ++ show (Bytes.unpack bytes) ++ " key=" ++ [key])
    input (Paste bytes) (count, _, key) = Just (count + 1, bytes, key)
    input (KeyPress (V.KChar 'q')) _ = Nothing
    input (KeyPress (V.KChar c)) (count, bytes, _) = Just (count, bytes, c)
    input _ state = Just state
