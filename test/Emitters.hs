module Main where

import Control.Monad (unless)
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
  where
    equal label expected actual = unless (expected == actual) (fail label)
