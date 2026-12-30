#!/usr/bin/env bash
# Requires Stack and tmux.
set -euo pipefail
cd "$(dirname "$0")/../.."
source test/tmux.sh
terminal_test_init
stack build tui-mockup-kit-brick
link_options=()
if [[ $(uname -s) == Linux ]]; then
  link_options=(brick/test/hup-action-mask.c brick/test/fail-tcsetattr.c brick/test/output-write.c -optl-Wl,--wrap=tcsetattr -optl-Wl,--wrap=write)
fi
stack exec -- ghc -threaded -outputdir "$terminal_test_dir" -o "$terminal_test_dir/probe" \
  -package tui-mockup-kit-brick -package bytestring -package brick -package vty "${link_options[@]}" brick/test/PasteProbe.hs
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

for fault in input redraw resize; do
  stderr="$terminal_test_dir/$fault.stderr"
  start_terminal "$fault" 60 24 bash -c 'exec "$1" --runtime-faults 2>"$2"' probe "$terminal_test_dir/probe" "$stderr"
  terminal_wait_for '0 paste(s) []'
  terminal_check_takeover
  send_keys a
  terminal_wait_for 'key=a'
  case $fault in
    input) send_keys i; diagnostic='fixture input callback failed' ;;
    redraw) send_keys d; diagnostic='fixture redraw failed' ;;
    resize)
      send_keys r
      terminal_wait_for 'key=r'
      resize_preview 100 24
      diagnostic='fixture redraw failed'
      ;;
  esac
  terminal_wait_for_exit 1
  grep -Fq "$diagnostic" "$stderr"
  echo "PASS Brick $fault failure after live input: diagnostic, status 1 and tty restored"
done

terminal_check_signals '0 paste(s) []' "$terminal_test_dir/probe"
if [[ $(uname -s) == Linux ]]; then
  ruby test/terminal-loss.rb "$terminal_test_dir/probe"
  marker="$terminal_test_dir/fail-next-tcsetattr"
  err="$terminal_test_dir/resume.stderr"
  start_terminal resume-error 100 24 --job-control env MOCKUP_TEST_FAIL_TCSETATTR="$marker" \
    bash -c 'exec "$1" 2>"$2"' probe "$terminal_test_dir/probe" "$err"
  terminal_wait_for '0 paste(s) []'
  : > "$marker"
  kill -CONT "$(cat "$terminal_tty_dir/pid")"
  for ((i=0; i<100; i++)); do
    if grep -Fq 'setTerminalAttributes:' "$err"; then break; fi
    sleep .05
  done
  grep -Fq 'setTerminalAttributes:' "$err"
  test ! -e "$marker"
  send_keys a
  terminal_wait_for 'key=a'
  send_keys q
  terminal_wait_for_exit 0
  echo 'PASS live SIGCONT tcsetattr EIO remains visible and the tty restores'
fi
terminal_check_job_control '0 paste(s)' '1 paste(s) [26] key=a' '2 paste(s) [100] key=b' "$terminal_test_dir/probe"
