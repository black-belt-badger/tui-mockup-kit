{-# LANGUAGE CPP #-}
{-# LANGUAGE NoRebindableSyntax #-}
#if __GLASGOW_HASKELL__ >= 810
{-# OPTIONS_GHC -Wno-prepositive-qualified-module #-}
#endif
{-# OPTIONS_GHC -fno-warn-missing-import-lists #-}
{-# OPTIONS_GHC -w #-}
module Paths_tui_mockup_kit_brick (
    version,
    getBinDir, getLibDir, getDynLibDir, getDataDir, getLibexecDir,
    getDataFileName, getSysconfDir
  ) where


import qualified Control.Exception as Exception
import qualified Data.List as List
import Data.Version (Version(..))
import System.Environment (getEnv)
import Prelude


#if defined(VERSION_base)

#if MIN_VERSION_base(4,0,0)
catchIO :: IO a -> (Exception.IOException -> IO a) -> IO a
#else
catchIO :: IO a -> (Exception.Exception -> IO a) -> IO a
#endif

#else
catchIO :: IO a -> (Exception.IOException -> IO a) -> IO a
#endif
catchIO = Exception.catch

version :: Version
version = Version [0,1,0,0] []

getDataFileName :: FilePath -> IO FilePath
getDataFileName name = do
  dir <- getDataDir
  return (dir `joinFileName` name)

getBinDir, getLibDir, getDynLibDir, getDataDir, getLibexecDir, getSysconfDir :: IO FilePath




bindir, libdir, dynlibdir, datadir, libexecdir, sysconfdir :: FilePath
bindir     = "/home/marek/Projects/black-belt-badger/repos/tui-mockup-kit/.stack-work/install/x86_64-linux/91f32e7e620199af66a93d309ecf818bdd6508a9b67256e05800595a548cd761/9.10.3/bin"
libdir     = "/home/marek/Projects/black-belt-badger/repos/tui-mockup-kit/.stack-work/install/x86_64-linux/91f32e7e620199af66a93d309ecf818bdd6508a9b67256e05800595a548cd761/9.10.3/lib/x86_64-linux-ghc-9.10.3-1be3/tui-mockup-kit-brick-0.1.0.0-Jl9wVsIFcHg8rDKf3G7P8r"
dynlibdir  = "/home/marek/Projects/black-belt-badger/repos/tui-mockup-kit/.stack-work/install/x86_64-linux/91f32e7e620199af66a93d309ecf818bdd6508a9b67256e05800595a548cd761/9.10.3/lib/x86_64-linux-ghc-9.10.3-1be3"
datadir    = "/home/marek/Projects/black-belt-badger/repos/tui-mockup-kit/.stack-work/install/x86_64-linux/91f32e7e620199af66a93d309ecf818bdd6508a9b67256e05800595a548cd761/9.10.3/share/x86_64-linux-ghc-9.10.3-1be3/tui-mockup-kit-brick-0.1.0.0"
libexecdir = "/home/marek/Projects/black-belt-badger/repos/tui-mockup-kit/.stack-work/install/x86_64-linux/91f32e7e620199af66a93d309ecf818bdd6508a9b67256e05800595a548cd761/9.10.3/libexec/x86_64-linux-ghc-9.10.3-1be3/tui-mockup-kit-brick-0.1.0.0"
sysconfdir = "/home/marek/Projects/black-belt-badger/repos/tui-mockup-kit/.stack-work/install/x86_64-linux/91f32e7e620199af66a93d309ecf818bdd6508a9b67256e05800595a548cd761/9.10.3/etc"

getBinDir     = catchIO (getEnv "tui_mockup_kit_brick_bindir")     (\_ -> return bindir)
getLibDir     = catchIO (getEnv "tui_mockup_kit_brick_libdir")     (\_ -> return libdir)
getDynLibDir  = catchIO (getEnv "tui_mockup_kit_brick_dynlibdir")  (\_ -> return dynlibdir)
getDataDir    = catchIO (getEnv "tui_mockup_kit_brick_datadir")    (\_ -> return datadir)
getLibexecDir = catchIO (getEnv "tui_mockup_kit_brick_libexecdir") (\_ -> return libexecdir)
getSysconfDir = catchIO (getEnv "tui_mockup_kit_brick_sysconfdir") (\_ -> return sysconfdir)



joinFileName :: String -> String -> FilePath
joinFileName ""  fname = fname
joinFileName "." fname = fname
joinFileName dir ""    = dir
joinFileName dir fname
  | isPathSeparator (List.last dir) = dir ++ fname
  | otherwise                       = dir ++ pathSeparator : fname

pathSeparator :: Char
pathSeparator = '/'

isPathSeparator :: Char -> Bool
isPathSeparator c = c == '/'
