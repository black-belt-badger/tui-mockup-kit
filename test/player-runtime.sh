#!/usr/bin/env bash
# Requires the kit's installed player dependencies and tmux.
set -euo pipefail
kit=$(cd "$(dirname "$0")/.." && pwd)
source "$kit/test/tmux.sh"
terminal_test_init
fixture="$kit/test/runtime"

for fault in dispatch redraw resize decode; do
  width=100
  options=()
  case $fault in
    dispatch|decode) options=(--import "$fixture/input-faults.mjs") ;;
    resize) width=60 ;;
  esac
  err="$terminal_test_dir/$fault.stderr"
  start_terminal "$fault" "$width" 24 bash -c 'err=$1; shift; exec "$@" 2>"$err"' \
    runtime "$err" node "${options[@]}" "$kit/player/terminal.mjs" "$fixture/bindings.json"
  terminal_wait_for 'Ready for input'
  terminal_check_takeover
  send_keys a
  terminal_wait_for 'Input accepted'
  case $fault in
    decode) send_keys '!'; diagnostic='fixture key decoding failed' ;;
    dispatch) send_keys i; diagnostic='fixture dispatch failed' ;;
    redraw|resize)
      send_keys d
      if [[ $fault == resize ]]; then
        terminal_wait_for 'Compact still fits'
        resize_preview 100 24
      fi
      diagnostic='Expected text'
      ;;
  esac
  terminal_wait_for_exit 1
  grep -Fq "$diagnostic" "$err"
  echo "PASS player $fault failure after live input: diagnostic, status 1 and tty restored"
done

terminal_check_signals 'Ready for input' node "$kit/player/terminal.mjs" "$fixture/bindings.json"
if [[ $(uname -s) == Linux ]]; then ruby "$kit/test/terminal-loss.rb"; fi
terminal_check_job_control 'Ready for input' 'Input accepted' 'Input accepted' node "$kit/player/terminal.mjs" "$fixture/bindings.json"
