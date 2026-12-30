#!/usr/bin/env bash
# Run inside a private tmux pane. Keep the parent tty alive for inspection.
set -u
records=$1
shift

# stty records termios. Cursor visibility, alternate screen and bracketed
# paste are emulator modes. Probe the latter with a paste into a plain read.
record_modes() {
  local name=$1 received
  tmux display-message -p -t "$TMUX_PANE" '#{alternate_on} #{cursor_flag}' > "$records/$name.modes" || return 1
  tmux set-buffer -b "exit-$TMUX_PANE" -- probe &&
    tmux paste-buffer -b "exit-$TMUX_PANE" -d -p -t "$TMUX_PANE" &&
    tmux send-keys -t "$TMUX_PANE" Enter &&
    IFS= read -r -t 3 received || return 1
  printf '%q\n' "$received" >> "$records/$name.modes"
}

stty -g > "$records/before" && record_modes before || exit 1
"$@"
code=$?
stty -g > "$records/after" || exit 1
echo "status=$code"
if cmp "$records/before" "$records/after" && record_modes after &&
   diff -u "$records/before.modes" "$records/after.modes"; then
  echo "tty restored [$code]"
else
  echo "terminal restoration failed (exit $code)"
fi
sleep 60
