#!/usr/bin/env bash
# Requires Stack and tmux.
set -euo pipefail
cd "$(dirname "$0")/../.."
source test/tmux.sh
terminal_test_init
stack build tui-mockup-kit-brick
stack exec -- ghc -threaded -outputdir "$terminal_test_dir" -o "$terminal_test_dir/probe" \
  -package tui-mockup-kit-brick -package bytestring -package brick -package vty brick/test/PasteProbe.hs
terminal_session=probe
terminal_tmux new-session -d -s "$terminal_session" -x 100 -y 16 env "$terminal_test_dir/probe"
terminal_wait_for '0 paste(s) []'
# q, a literal Ctrl+C and Tab, then the two UTF-8 bytes of κ.
paste_text $'q\003\tκ'
send_keys a
terminal_wait_for '1 paste(s) [113,3,9,206,186] key=a'
resize_preview 30 8
terminal_wait_for 'Resize to 40x10'
paste_text 'discard'
resize_preview 100 16
terminal_wait_for '1 paste(s) [113,3,9,206,186] key=a'
send_keys b
terminal_wait_for '1 paste(s) [113,3,9,206,186] key=b'
echo 'PASS Brick delivers one unchanged paste, gates it by size and resumes ordinary keys'
