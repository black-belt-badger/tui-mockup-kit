import assert, { AssertionError } from 'node:assert/strict';
import { execFileSync, spawnSync } from 'node:child_process';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { setTimeout as delay } from 'node:timers/promises';
import { displayLines, loadPlayer } from '../player/preview.mjs';

const namedKeys = new Map(Object.entries({
  up: 'Up', down: 'Down', home: 'Home', end: 'End', enter: 'Enter',
  escape: 'Escape', backspace: 'BSpace', tab: 'Tab', 'ctrl+c': 'C-c',
}));

// Keep the pane alive after exit so the test can inspect the terminal restoration marker.
const launch = [
  'before=$(stty -g) || exit 1',
  '"$@"',
  'code=$?',
  'after=$(stty -g) || exit 1',
  'if [[ "$before" == "$after" ]]; then echo "tty restored, exit $code"; fi',
  'sleep 30',
].join('\n');

// Resolve the Stack executable and load the reference once per suite. Each call
// to the returned function gets its own tmux server, dimensions and SCXML data.
export async function createBrickRunner({ root, executable, args, manifest = join(root, 'docs/generated/bindings.json') }) {
  const player = await loadPlayer(manifest);
  const install = execFileSync('stack', ['path', '--local-install-root'], { cwd: root, encoding: 'utf8' }).trim();
  const program = join(install, 'bin', executable);

  return async function runBrick(width, height, scenario) {
    const dir = mkdtempSync(join(tmpdir(), 'brick-test-'));
    const options = ['-S', join(dir, 'socket'), '-f', '/dev/null'];
    const tmux = (...command) => execFileSync('tmux', [...options, ...command], { encoding: 'utf8' });
    const target = ['-t', 'app'];
    let session;
    function sendKey(key) {
      if (key.length === 1) tmux('send-keys', ...target, '-l', '--', key);
      else {
        const name = namedKeys.get(key);
        if (!name) throw new Error('Unsupported terminal key: ' + key);
        tmux('send-keys', ...target, name);
      }
    }
    function paste(text) {
      tmux('set-buffer', '--', text);
      tmux('paste-buffer', '-p', ...target);
    }
    function resize(cols, rows) {
      tmux('resize-window', ...target, '-x', String(cols), '-y', String(rows));
      width = cols;
      height = rows;
    }
    async function waitFor(check, description) {
      let lastError, frame;
      for (let i = 0; i < 80; i++) {
        frame = tmux('capture-pane', '-p', ...target);
        try {
          await check(frame);
          return;
        } catch (e) {
          if (!(e instanceof AssertionError)) throw e;
          lastError = e;
        }
        await delay(25);
      }
      throw new Error(description + '\nLast terminal frame:\n' + frame, { cause: lastError });
    }
    // Drive only the native terminal while blocked. The reference stays on the
    // current scene; the caller checks the recovered app at its compact size.
    async function checkResizeRecovery({ keys, pasted, checkRestored }) {
      const { cols, rows } = player.minimum;
      for (const [width, height] of [[cols - 1, rows], [cols, rows - 1]]) {
        resize(width, height);
        await waitFor(frame => {
          const lines = frame.split('\n').map(line => line.trim()).filter(Boolean);
          assert.deepEqual(lines, ['Resize to ' + cols + 'x' + rows, 'Ctrl+C exits']);
        }, 'Size guard at ' + width + 'x' + height);
        for (const key of keys) sendKey(key);
        paste(pasted);
        resize(cols, rows);
        await checkRestored();
      }
    }
    try {
      session = await player.start();
      tmux('new-session', '-d', '-s', 'app', '-x', String(width), '-y', String(height),
        '-c', root, 'bash', '-c', launch, 'brick-test', program, ...args);
      await scenario({
        session, sendKey, paste, resize, waitFor, checkResizeRecovery,
        async press(key) {
          sendKey(key);
          await player.press(session, key);
        },
        referenceLines() {
          return displayLines(player.project(session, width, height), true);
        },
        waitForExit(code, description) {
          return waitFor(frame => assert.ok(frame.split('\n').includes('tty restored, exit ' + code), frame), description);
        },
      });
    } finally {
      try {
        session?.dispose();
      } finally {
        spawnSync('tmux', [...options, 'kill-server'], { stdio: 'ignore' });
        rmSync(dir, { recursive: true, force: true });
      }
    }
  };
}
