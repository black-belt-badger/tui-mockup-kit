module Main (main) where

import Control.Monad (forM_)
import qualified Graphics.Vty as V
import TUI.Mockup.Binding (PhysicalKey(..))
import TUI.Mockup.Brick (decodeVtyKey)

main :: IO ()
main = do
  forM_ [(V.KChar '\t', "Tab"), (V.KEnter, "Enter"), (V.KEsc, "Esc"),
         (V.KBS, "Backspace"), (V.KUp, "Up"), (V.KDown, "Down"),
         (V.KHome, "Home"), (V.KEnd, "End")] $ \(key, name) ->
    case decodeVtyKey key of
      Just (Named actual) | actual == name -> pure ()
      _ -> fail ("Expected " ++ show key ++ " to decode as " ++ name)
  forM_ "qX /-κ" $ \c -> case decodeVtyKey (V.KChar c) of
    Just (Literal actual) | actual == c -> pure ()
    _ -> fail ("Expected literal " ++ show c)
  forM_ [V.KBackTab, V.KLeft, V.KFun 1] $ \key ->
    case decodeVtyKey key of
      Nothing -> pure ()
      Just _ -> fail ("Unexpected mapping for " ++ show key)
