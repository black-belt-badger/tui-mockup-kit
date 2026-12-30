-- A serializer for the SCXML elements shared by the demo compilers.
-- Pass raw expressions to attributes. Element bodies contain serialized XML.
module TUI.Mockup.SCXML
  ( document, stateStart, finalState, datum, assign, transition, Scope(..) ) where

import Data.List (intercalate)

attribute :: String -> String -> String
attribute name value = " " ++ name ++ "=\"" ++ concatMap escape value ++ "\""
  where
    escape '&' = "&amp;"
    escape '<' = "&lt;"
    escape '>' = "&gt;"
    escape '"' = "&quot;"
    escape '\n' = "&#10;"
    escape '\r' = "&#13;"
    escape '\t' = "&#9;"
    escape c = [c]

document :: String -> String -> [String] -> String
document comment initial body = unlines $
  ["<?xml version=\"1.0\" encoding=\"UTF-8\"?>", "<!-- " ++ comment ++ " -->",
   "<scxml xmlns=\"http://www.w3.org/2005/07/scxml\" version=\"1.0\" datamodel=\"ecmascript\""
      ++ attribute "initial" initial ++ ">"] ++ body ++ ["</scxml>"]

stateStart :: String -> Maybe String -> String
stateStart name initial = "<state" ++ attribute "id" name ++ maybe "" (attribute "initial") initial ++ ">"

finalState :: String -> String
finalState name = "<final" ++ attribute "id" name ++ "/>"

datum, assign :: String -> String -> String
datum name expr = "<data" ++ attribute "id" name ++ attribute "expr" expr ++ "/>"
assign name expr = "<assign" ++ attribute "location" name ++ attribute "expr" expr ++ "/>"

data Scope = External | Internal

-- Nothing emits an empty element. Just "" preserves an explicit empty body.
transition :: String -> [String] -> Scope -> String -> Maybe String -> String
transition event guards scope target body =
  "<transition" ++ attribute "event" event ++ condition ++ kind ++ attribute "target" target ++
  maybe "/>" (\xml -> ">" ++ xml ++ "</transition>") body
  where
    condition = case guards of
      [] -> ""
      _ -> attribute "cond" (intercalate " && " guards)
    kind = case scope of
      External -> ""
      Internal -> attribute "type" "internal"
