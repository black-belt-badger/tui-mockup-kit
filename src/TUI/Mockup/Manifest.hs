-- The shared, closed vocabulary of the offline player. Only data crosses
-- this boundary. Domain types and transition decisions stay in each design.
module TUI.Mockup.Manifest (manifest, SceneSpec(..), KeySpec(..), View(..), Slot(..)) where

import Data.Char (ord)
import Data.List (intercalate)
import Numeric (showHex)

data SceneSpec = SceneSpec String [KeySpec] Bool [View]
data KeySpec = KeySpec String String Bool
data View = View String [Slot]
data Slot
  = Text String String
  | RightText String String String
  | Flag String String
  | Input String
  | Select String String [String] [String]
  | Copy String String String
  | Pane String String String
  | Content String String (Maybe (String, String))
  | Label String String

-- Keep the generator base-only. Haskell's Show escapes differ from JSON.
quote :: String -> String
quote s = '"' : concatMap escape s ++ "\""
  where
    escape '"' = "\\\""
    escape '\\' = "\\\\"
    escape c | ord c < 32 = let h = showHex (ord c) "" in "\\u" ++ replicate (4 - length h) '0' ++ h
             | otherwise = [c]

object :: [(String, String)] -> String
object fields = "{" ++ intercalate ", " [quote k ++ ": " ++ v | (k,v) <- fields] ++ "}"

array :: [String] -> String
array values = "[" ++ intercalate ", " values ++ "]"

slot :: Slot -> String
slot value = object $ case value of
  Text t s -> live "text" t s
  RightText t s suffix -> live "right" t s ++ [("suffix", quote suffix)]
  Flag t s -> live "flag" t s
  Input s -> [("kind", quote "input"), ("source", quote s)]
  Select t s values titles -> live "select" t s ++
    [("values", array (map quote values)), ("titles", array (map quote titles))]
  Copy t view node -> at "copy" t ++ [("view", quote view), ("node", quote node)]
  Pane t table row -> at "pane" t ++ [("table", quote table), ("row", quote row)]
  Content s table extra -> [("kind", quote "content"), ("source", quote s), ("table", quote table)] ++
    maybe [] (\(tag,end) -> [("retain", quote tag), ("append", quote end)]) extra
  Label t name -> at "label" t ++ [("fragment", quote name)]
  where
    at k t = [("kind", quote k), ("target", quote t)]
    live k t s = at k t ++ [("source", quote s)]

manifest :: String -> [SceneSpec] -> String
manifest stem scenes = unlines
  [ "{", "  \"version\": 1,", "  \"board\": " ++ quote (stem ++ ".tui.yaml") ++ ","
  , "  \"chart\": " ++ quote (stem ++ ".scxml") ++ ",", "  \"scenes\": ["
  , intercalate ",\n" (map scene scenes), "  ]", "}" ]
  where
    scene (SceneSpec name keys paste views) =
      "    {\"state\": " ++ quote name ++ ", \"paste\": " ++ quote (if paste then "text" else "ignore") ++
      ",\n     \"keys\": " ++ array (map key keys) ++ ",\n     \"views\": [\n      " ++
      intercalate ",\n      " (map frame views) ++ "]}"
    key (KeySpec k event payload) = object $
      [("key", quote k), ("event", quote event)] ++ [("sendKey", "true") | payload]
    frame (View name slots) = object [("name", quote name), ("slots", array (map slot slots))]
