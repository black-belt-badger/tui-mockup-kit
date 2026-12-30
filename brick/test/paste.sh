#!/usr/bin/env bash
# Requires Stack and tmux.
set -euo pipefail
cd "$(dirname "$0")/../.."
source test/tmux.sh
terminal_test_init
stack build tui-mockup-kit-brick
stack exec -- ghc -threaded -outputdir "$terminal_test_dir" -o "$terminal_test_dir/probe" \
  -package tui-mockup-kit-brick -package bytestring -package brick -package vty brick/test/PasteProbe.hs
start_terminal probe 40 10 "$terminal_test_dir/probe"
terminal_wait_for '0 paste(s) []'
terminal_check_takeover
# q, a literal Ctrl+C and Tab, then the two UTF-8 bytes of κ.
paste_text $'q\003\tκ'
send_keys a
terminal_wait_for '1 paste(s) [113,3,9,206,186] key=a'
terminal_resize_roundtrip 40 10 discard q z
send_keys b
terminal_wait_for '1 paste(s) [113,3,9,206,186] key=b'
echo 'PASS Brick delivers one unchanged paste, gates it by size and resumes ordinary keys'

send_keys q
terminal_wait_for_exit 0
for height in 10 9; do
  start_terminal "interrupt-$height" 40 "$height" "$terminal_test_dir/probe"
  if [[ $height == 10 ]]; then terminal_wait_for '0 paste(s) []'; else terminal_wait_for 'Ctrl+C exits'; fi
  send_keys C-c
  terminal_wait_for_exit 130
done
echo 'PASS Brick callback quit and Ctrl+C restore the terminal at usable and undersized bounds'

for failure in input output dumb; do
  case $failure in
    input) command=(bash -c 'exec "$1" </dev/null' probe "$terminal_test_dir/probe") ;;
    output) command=(bash -c 'exec "$1" >"$2"' probe "$terminal_test_dir/probe" "$terminal_test_dir/stdout") ;;
    dumb) command=(env TERM=dumb "$terminal_test_dir/probe") ;;
  esac
  start_terminal "refuse-$failure" 100 24 "${command[@]}"
  terminal_wait_for 'terminal with ANSI support'
  terminal_wait_for_exit 1
done
test ! -s "$terminal_test_dir/stdout"
start_terminal bad-draw 100 24 "$terminal_test_dir/probe" --fail-first-frame
terminal_wait_for 'fixture first draw failed'
terminal_wait_for_exit 1
echo 'PASS Brick startup refusals and first-frame failure restore the shell'
