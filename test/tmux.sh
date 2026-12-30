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
  local session=$1 width=$2 height=$3
  shift 3
  start_terminal "$session" "$width" "$height" ./play "$@"
}

start_terminal() {
  local width=$2 height=$3 wrapper
  terminal_stops=0
  terminal_session=$1
  shift 3
  wrapper=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/tty-run.sh
  terminal_tty_dir=$(mktemp -d "$terminal_test_dir/tty.XXXXXXXX")
  terminal_tmux new-session -d -s "$terminal_session" -x "$width" -y "$height" \
    -c "$PWD" bash "$wrapper" "$terminal_tty_dir" "$@"
}

terminal_wait_for_exit() { terminal_wait_for "tty restored [$1]"; }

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

# Begin on a settled frame at the app's exact minimum. The caller supplies input
# that would change this particular session if the terminal delivered it.
terminal_resize_roundtrip() {
  local width=$1 height=$2 pasted=$3 before guard cols rows axis frame
  shift 3
  before=$(capture_frame) || return 1
  guard="Resize to ${width}x${height}"
  for axis in width height; do
    cols=$width rows=$height
    if [[ $axis == width ]]; then cols=$((width - 1)); else rows=$((height - 1)); fi
    resize_preview "$cols" "$rows"
    terminal_wait_for "$guard" 'Ctrl+C exits' || return 1
    frame=$(capture_frame | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' -e '/^$/d')
    if [[ $frame != "$guard"$'\n''Ctrl+C exits' ]]; then
      printf 'Unexpected frame at %sx%s:\n%s\n' "$cols" "$rows" "$frame" >&2
      return 1
    fi
    send_keys "$@"
    paste_text "$pasted"
    resize_preview "$width" "$height"
    terminal_wait_for "$before" || return 1
    if [[ $(capture_frame) != "$before" ]]; then
      echo "Frame changed after restoring ${width}x${height} from ${cols}x${rows}" >&2
      return 1
    fi
  done
}

# Starting below the minimum must still allow a clean interrupt.
terminal_check_small_interrupt() {
  local width=$1 height=$2
  shift 2
  start_player interrupt "$width" "$((height - 1))" "$@"
  terminal_wait_for "Resize to ${width}x${height}" 'Ctrl+C exits'
  send_keys C-c
  terminal_wait_for_exit 130
}

# Call after observing a first frame, while the app owns the pane.
terminal_check_takeover() {
  local modes tty flags
  flags=$(terminal_tmux display-message -p -t "$terminal_session" '#{alternate_on} #{cursor_flag}')
  tty=$(terminal_tmux display-message -p -t "$terminal_session" '#{pane_tty}')
  modes=" $(LC_ALL=C stty -a < "$tty" | tr ';\n' '  ') "
  if [[ $flags != '1 0' || $modes != *' -icanon '* || $modes != *' -echo '* ]]; then
    printf 'Expected alternate screen, hidden cursor, noncanonical input and echo off. Got %s\n%s\n' "$flags" "$modes" >&2
    return 1
  fi
}

# Signal the runner's PID while leaving the supervising shell and emulator
# alive to check the actual cursor, screen, paste and termios state.
terminal_check_signals() {
  local ready=$1 signal code pidfile="$terminal_test_dir/runner.pid"
  shift
  for signal in HUP TERM; do
    case $signal in HUP) code=129 ;; TERM) code=143 ;; esac
    start_terminal "signal-$signal" 100 24 bash -c \
      'echo "$$" > "$1"; shift; exec "$@"' runner "$pidfile" "$@"
    terminal_wait_for "$ready" || return 1
    terminal_check_takeover || return 1
    kill -s "$signal" "$(cat "$pidfile")" || return 1
    terminal_wait_for_exit "$code" || return 1
    echo "PASS attached SIG$signal restores the tty (exit $code)"
  done
}

# Use start_terminal SESSION COLS ROWS --job-control COMMAND... for these
# helpers. The shell checks its own modes and uses fg to give the job the tty.
terminal_suspend() {
  local trigger=$1 pid
  pid=$(cat "$terminal_tty_dir/pid") || return 1
  case $trigger in
    key) send_keys C-z ;;
    signal) kill -TSTP "$pid" ;;
    *) echo "Unknown suspend trigger $trigger" >&2; return 1 ;;
  esac
  terminal_wait_stopped "$pid"
}

terminal_wait_stopped() {
  local pid=$1
  terminal_stops=$((terminal_stops + 1))
  terminal_wait_for "tty restored for stop [$terminal_stops]" || return 1
  [[ $(ps -o stat= -p "$pid") == *T* ]] || { echo "Job $pid did not stop" >&2; return 1; }
}

terminal_foreground() { send_keys f g Enter; }

# One live session through both stop paths. The first fg must repaint the
# undersized guard; the second must redraw the previous state at a usable size.
terminal_check_job_control() {
  local first=$1 advanced=$2 after_paste=$3 tty
  shift 3
  start_terminal job-control 90 24 --job-control "$@"
  terminal_wait_for "$first" || return 1
  paste_text $'\032'
  send_keys a
  terminal_wait_for "$advanced" || return 1
  # A bare SIGCONT must repair damaged cells even at the same dimensions.
  tty=$(terminal_tmux display-message -p -t "$terminal_session" '#{pane_tty}') || return 1
  printf '\033[2J\033[1;1Hscreen overwritten' > "$tty"
  terminal_wait_for 'screen overwritten' || return 1
  kill -CONT "$(cat "$terminal_tty_dir/pid")" || return 1
  terminal_wait_for "$advanced" || return 1
  terminal_suspend key || return 1
  send_keys b g Enter
  terminal_wait_stopped "$(cat "$terminal_tty_dir/pid")" || return 1
  resize_preview 30 8
  terminal_foreground
  terminal_wait_for 'Ctrl+C exits' || return 1
  terminal_check_takeover || return 1
  terminal_suspend signal || return 1
  resize_preview 90 24
  terminal_foreground
  terminal_wait_for "$advanced" || return 1
  terminal_check_takeover || return 1
  paste_text d
  send_keys b
  terminal_wait_for "$after_paste" || return 1
  send_keys C-c
  terminal_wait_for_exit 130 || return 1
  echo 'PASS Ctrl+Z, external SIGTSTP, foreground redraw and exit'
}
