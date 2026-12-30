module Main where

import Control.Monad (unless)
import qualified TUI.Mockup.Binding as Binding
import qualified TUI.Mockup.Guide as Guide
import TUI.Mockup.Manifest (KeySpec(..))
import qualified TUI.Mockup.Studio as Studio
import qualified TUI.Mockup.SCXML as XML

main :: IO ()
main = do
  equal "apostrophe in display text" "{text: 'It''s ready'}" (Studio.text "It's ready")
  equal "explicit empty bar" "{type: bar}" (Studio.bar [])
  equal "inherited viewport" ["  - name: main", "    layout:"] (Studio.frameHeader "main" Nothing)
  equal "ordered raw guards and assignment"
    "<transition event=\"type\" cond=\"a &lt; 4 &amp;&amp; b === &quot;&amp;&quot;\" type=\"internal\" target=\"next\"><assign location=\"x\" expr=\"'a &gt; b'\"/></transition>"
    (XML.transition "type" ["a < 4", "b === \"&\""] XML.Internal "next" (Just (XML.assign "x" "'a > b'")))
  equal "empty element" "<transition event=\"end\" target=\"done\"/>"
    (XML.transition "end" [] XML.External "done" Nothing)
  equal "explicit end tag" "<transition event=\"end\" target=\"done\"></transition>"
    (XML.transition "end" [] XML.External "done" (Just ""))
  let bindings = [Binding.Bind "a" "first", Binding.Bind "ab" "second"]
  equal "lookup preserves declaration order" (Just "first")
    (Binding.lookupBinding (elem 'a') bindings)
  equal "lookup skips nonmatching keys" (Just "second")
    (Binding.lookupBinding (== "ab") bindings)
  equal "unbound key" Nothing (Binding.lookupBinding (== "b") bindings)
  let event key name payload = case Binding.bindEvent key name payload of
        KeySpec physical scxml sendKey -> (physical, scxml, sendKey)
  equal "literal preserves case and application payload" ("A", "char", True)
    (event (Binding.Literal 'A') "char" True)
  equal "physical and chart names differ" ("escape", "esc", False)
    (event (Binding.Named "Esc") "esc" False)
  equal "text fallback" ("text", "char", True) (event Binding.FormText "char" True)
  equal "literal tick label" "`` ` ``" (Guide.codeSpan "`")
  equal "interior tick run" "```a``b```" (Guide.codeSpan "a``b")
  equal "label with exterior spaces" "`  x  `" (Guide.codeSpan " x ")
  let hints = Guide.bindingHints Binding.keyLabel id
        [Binding.Bind (Binding.Literal '|') "one", Binding.Bind (Binding.Named "Esc") "two"]
  equal "binding order and literal pipes in guide tables"
    ["| Key | Effect |", "| --- | --- |", "| `\\|` | one |", "| `Esc` | two |"]
    (Guide.table ["Key", "Effect"] [[key, effect] | (key, effect) <- hints])
  where
    equal label expected actual = unless (expected == actual) (fail label)
