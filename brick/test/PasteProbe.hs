{-# LANGUAGE CPP #-}
module Main (main) where

import Brick (attrMap, str)
import qualified Data.ByteString as Bytes
import qualified Graphics.Vty as V
import System.Environment (getArgs)
#ifdef linux_HOST_OS
import Control.Exception (finally)
import Control.Monad (unless)
import System.Environment (getExecutablePath)
import System.IO (hIsTerminalDevice, hPutStrLn, stderr, stdout)
import System.Posix.Process (executeFile)
import System.Posix.Signals (Handler(Default), addSignal, blockSignals, emptySignalSet,
                            getSignalMask, inSignalSet, installHandler, sigHUP, unblockSignals)
#endif
import TUI.Mockup.Brick

-- The probe exposes the runner's callback boundary to the tmux test.
main :: IO ()
main = do
  args <- getArgs
  let probe = case args of
        ["--fail-first-frame"] -> terminal { drawScreen = \_ _ -> error "fixture first draw failed" }
        ["--runtime-faults"] -> terminal { drawScreen = runtimeDraw, onInput = runtimeInput }
        _ -> terminal
  let run = runTerminal probe (0 :: Int, Bytes.empty, ' ')
#ifdef linux_HOST_OS
      hup = addSignal sigHUP emptySignalSet
  case args of
    -- exec makes every new RTS thread inherit the blocked mask. The parent
    -- closes the actual master; there is no test-generated SIGHUP.
    ["--defer-hup"] -> do
      exe <- getExecutablePath
      blockSignals hup
      executeFile exe False ["--release-hup-on-return"] Nothing
    ["--release-hup-on-return"] -> run `finally` do
      mask <- getSignalMask
      unless (inSignalSet sigHUP mask) (fail "caller's SIGHUP mask changed")
      previous <- installHandler sigHUP Default Nothing
      case previous of
        Default -> do
          unblockSignals hup
          outputLive <- hIsTerminalDevice stdout
          hPutStrLn (if outputLive then stdout else stderr) "caller unmasked SIGHUP"
        _ -> fail "caller's SIGHUP disposition changed"
    _ -> run
#else
  run
#endif
  where
    terminal = Terminal (40, 10) (attrMap V.defAttr []) draw input
    draw _ (count, bytes, key) =
      str (show count ++ " paste(s) " ++ show (Bytes.unpack bytes) ++ " key=" ++ [key])
    input (Paste bytes) (count, _, key) = Just (count + 1, bytes, key)
    input (KeyPress (V.KChar 'q')) _ = Nothing
    input (KeyPress (V.KChar c)) (count, bytes, _) = Just (count, bytes, c)
    input _ state = Just state
    runtimeInput (KeyPress (V.KChar 'i')) _ = error "fixture input callback failed"
    runtimeInput event state = input event state
    runtimeDraw size@(width, _) state@(_, _, key)
      | key == 'd' || (key == 'r' && width >= 80) = error "fixture redraw failed"
      | otherwise = draw size state
