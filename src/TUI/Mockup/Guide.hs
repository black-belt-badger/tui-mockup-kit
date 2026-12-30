module TUI.Mockup.Guide (table, codeSpan, bindingHints) where

import Data.List (group, intercalate)
import TUI.Mockup.Binding (BindingOf(..))

-- Single-line, nonempty key labels or identifiers.
codeSpan :: String -> String
codeSpan value = fence ++ pad ++ value ++ pad ++ fence
  where
    ticks = [length run | run@('`':_) <- group value]
    fence = replicate (1 + maximum (0 : ticks)) '`'
    pad = case value of
      [] -> ""
      first:_ | first == '`' || last value == '`' -> " "
              | first == ' ' && last value == ' ' && any (/= ' ') value -> " "
              | otherwise -> ""

-- Cells contain single-line inline Markdown. The table owns pipe escaping.
table :: [String] -> [[String]] -> [String]
table headers rows = map row (headers : map (const "---") headers : rows)
  where
    row cells = "| " ++ intercalate " | " (map (concatMap escape) cells) ++ " |"
    escape '|' = "\\|"
    escape c = [c]

bindingHints :: (key -> String) -> (action -> String) -> [BindingOf key action] -> [(String, String)]
bindingHints label describe bindings =
  [(codeSpan (label key), describe action) | Bind key action <- bindings]
