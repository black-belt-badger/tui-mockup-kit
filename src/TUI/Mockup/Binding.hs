module TUI.Mockup.Binding
  ( BindingOf(..), PhysicalKey(..), keyLabel, physicalName, bindEvent ) where

import Data.Char (toLower)
import TUI.Mockup.Manifest (KeySpec(..))

-- The action parameter can be a mode-indexed GADT in the consuming demo.
data BindingOf key action = Bind key action

data PhysicalKey = Literal Char | Named String | FormText

keyLabel :: PhysicalKey -> String
keyLabel (Literal c) = [c]
keyLabel (Named name) = name
keyLabel FormText = "Text"

physicalName :: PhysicalKey -> String
physicalName (Named "Esc") = "escape"
physicalName (Named name) = map toLower name
physicalName (Literal c) = [c]
physicalName FormText = "text"

-- Event names and payload policy come from the application's chart compiler.
bindEvent :: PhysicalKey -> String -> Bool -> KeySpec
bindEvent key = KeySpec (physicalName key)
