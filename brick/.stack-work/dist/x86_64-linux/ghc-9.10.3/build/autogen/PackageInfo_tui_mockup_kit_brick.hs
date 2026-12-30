{-# LANGUAGE NoRebindableSyntax #-}
{-# OPTIONS_GHC -fno-warn-missing-import-lists #-}
{-# OPTIONS_GHC -w #-}
module PackageInfo_tui_mockup_kit_brick (
    name,
    version,
    synopsis,
    copyright,
    homepage,
  ) where

import Data.Version (Version(..))
import Prelude

name :: String
name = "tui_mockup_kit_brick"
version :: Version
version = Version [0,1,0,0] []

synopsis :: String
synopsis = "Terminal lifecycle for native Brick mockup adapters"
copyright :: String
copyright = ""
homepage :: String
homepage = ""
