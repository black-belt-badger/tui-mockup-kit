-- Small emitters for Studio's line-oriented design files. The header accepts
-- authored YAML scalars (including a quoted scalar), and frame names are IDs.
module TUI.Mockup.Studio
  ( quote, text, foreground, bar, Viewport(..), boardHeader, frameHeader, verticalFrame ) where

import Data.List (intercalate)

quote :: String -> String
quote s = "'" ++ concatMap escape s ++ "'"
  where
    escape '\'' = "''"
    escape c = [c]

text :: String -> String
text s = "{text: " ++ quote s ++ "}"

foreground :: String -> String -> String
foreground color s = "[fg:" ++ color ++ "]" ++ s ++ "[/fg]"

-- Ordered fields are authored YAML scalars, including quoted text and IDs.
bar :: [(String, String)] -> String
bar fields = "{" ++ intercalate ", " ("type: bar" : [k ++ ": " ++ v | (k, v) <- fields]) ++ "}"

data Viewport = Viewport Int Int

viewport :: Viewport -> String
viewport (Viewport cols rows) =
  "viewport: {cols: " ++ show cols ++ ", rows: " ++ show rows ++ "}"

boardHeader :: String -> String -> Viewport -> Int -> Int -> [String]
boardHeader title theme size columns gap =
  ["title: " ++ title, "theme: " ++ theme, viewport size,
   "board: {columns: " ++ show columns ++ ", gap: " ++ show gap ++ "}", "states:"]

frameHeader :: String -> Maybe Viewport -> [String]
frameHeader name size =
  ["  - name: " ++ name] ++ maybe [] (\v -> ["    " ++ viewport v]) size ++ ["    layout:"]

verticalFrame :: String -> Maybe Viewport -> [String]
verticalFrame name size = frameHeader name size ++ ["      type: vertical", "      children:"]
