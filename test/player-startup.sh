#!/usr/bin/env bash
# Run from a configured demo root; the kit owns all failure fixtures.
set -euo pipefail
kit=$(cd "$(dirname "$0")/.." && pwd)
source "$kit/test/tmux.sh"
terminal_test_init
manifest="$PWD/docs/generated/bindings.json"

# --check can run in a pipe. Interactive mode must reject either missing tty.
env TERM=dumb ./play --generated --check </dev/null > "$terminal_test_dir/check"
grep -q '^OK ' "$terminal_test_dir/check"
for failure in input output dumb; do
  case $failure in
    input) command=(bash -c 'exec ./play --generated </dev/null') ;;
    output) command=(bash -c 'exec ./play --generated >"$1"' play "$terminal_test_dir/stdout") ;;
    dumb) command=(env TERM=dumb ./play --generated) ;;
  esac
  start_terminal "refuse-$failure" 100 24 "${command[@]}"
  terminal_wait_for 'interactive terminal with ANSI support'
  terminal_wait_for_exit 1
done
test ! -s "$terminal_test_dir/stdout"

echo '{"version":0}' > "$terminal_test_dir/bad.json"
start_player bad-bundle 132 24 --manifest "$terminal_test_dir/bad.json"
terminal_wait_for 'Expected binding manifest version 1'
terminal_wait_for_exit 1

# Throw only on the first frame, after the real driver has emitted takeover.
cat > "$terminal_test_dir/fail-draw.mjs" <<'JS'
const write = process.stdout.write.bind(process.stdout);
let entered = false;
process.stdout.write = (chunk, ...args) => {
  if (typeof chunk === 'string') {
    if (chunk.includes('\x1b[?1049h')) entered = true;
    if (entered && chunk.startsWith('\x1b[2J')) throw new Error('fixture first draw failed');
  }
  return write(chunk, ...args);
};
JS
start_terminal bad-draw 100 24 node --import "$terminal_test_dir/fail-draw.mjs" "$kit/player/terminal.mjs" "$manifest"
terminal_wait_for 'fixture first draw failed'
terminal_wait_for_exit 1
echo 'PASS player headless check, startup refusals, invalid bundle and first-frame failure'
