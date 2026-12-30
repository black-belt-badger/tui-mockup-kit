# Source from a Bash acceptance test running at its demo root.
terminal_test_init() {
  terminal_test_dir=$(mktemp -d)
  trap terminal_test_cleanup EXIT
}

terminal_tmux() { tmux -S "$terminal_test_dir/socket" -f /dev/null "$@"; }

terminal_test_cleanup() {
  terminal_tmux kill-server 2>/dev/null || true
  rm -rf -- "$terminal_test_dir"
}

# Each start selects a fresh session and a separate pair of tty snapshots.
start_player() {
  local width=$2 height=$3
  terminal_session=$1
  shift 3
  terminal_tty_dir=$(mktemp -d "$terminal_test_dir/tty.XXXXXXXX")
  terminal_tmux new-session -d -s "$terminal_session" -x "$width" -y "$height" \
    -c "$PWD" bash -c '
      tty_dir=$1
      shift
      stty -g > "$tty_dir/before" || exit 1
      ./play "$@"
      result=$?
      stty -g > "$tty_dir/after" || exit 1
      echo "status=$result"
      sleep 60
    ' terminal-player "$terminal_tty_dir" "$@"
}

send_keys() { terminal_tmux send-keys -t "$terminal_session" "$@"; }
resize_preview() { terminal_tmux resize-window -t "$terminal_session" -x "$1" -y "$2"; }
paste_text() {
  terminal_tmux set-buffer -- "$1"
  terminal_tmux paste-buffer -p -t "$terminal_session"
}
capture_frame() { terminal_tmux capture-pane -p -t "$terminal_session" "$@"; }

# Match all requested literal strings in one decoded frame.
terminal_wait_for() {
  local frame attempt expected matched
  for ((attempt=0; attempt<100; attempt++)); do
    frame=$(capture_frame) || return 1
    matched=true
    for expected in "$@"; do
      if [[ "$frame" != *"$expected"* ]]; then matched=false; break; fi
    done
    if [[ $matched == true ]]; then return 0; fi
    sleep .05
  done
  printf 'Timed out waiting for [%s] in session %s. Last frame:\n%s\n' "$*" "$terminal_session" "$frame" >&2
  return 1
}
