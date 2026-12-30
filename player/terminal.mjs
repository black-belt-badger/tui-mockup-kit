import { emitKeypressEvents } from 'node:readline';
import { stdin, stdout } from 'node:process';
import { isatty } from 'node:tty';
import { setTimeout as delay } from 'node:timers/promises';
import { loadPlayer, displayLines } from './preview.mjs';

const [file, ...flags] = process.argv.slice(2);
const mono = flags.includes('--mono') || Boolean(process.env.NO_COLOR);
function failStartup(error) {
  console.error(file + ': ' + error.message);
  process.exit(1);
}
const player = await loadPlayer(file).catch(failStartup);
const { start, press, project, minimum, fitsPreview } = player;
if (flags.includes('--check')) {
  console.log('OK ' + file + ' (' + player.sceneCount + ' scenes, minimum ' + minimum.cols + 'x' + minimum.rows + ')');
  process.exit(0);
}
if (!stdin.isTTY || !stdout.isTTY || process.env.TERM === 'dumb') {
  console.error('Open ./play in an interactive terminal with ANSI support.');
  process.exit(1);
}

const session = await start().catch(failStartup);
const originalRaw = stdin.isRaw;
const jobControl = process.platform !== 'win32';
let closed = false;
let suspended = false;
let screenRequested = false;
let pasting = false;
let pending = Promise.resolve();
let scheduled;
let outputWatch;

function takeTerminal() {
  stdin.setRawMode(true);
  screenRequested = true;
  stdout.write('\x1b[?1049h\x1b[?25l\x1b[?2004h');
  draw(true);
}

function releaseTerminal() {
  try {
    if (isatty(stdin.fd) && stdin.isRaw !== originalRaw) stdin.setRawMode(originalRaw);
  } finally {
    if (screenRequested && isatty(stdout.fd) && !stdout.destroyed) stdout.write('\x1b[0m\x1b[?2004l\x1b[?25h\x1b[?1049l');
    screenRequested = false;
  }
}

function close(code = 0, error) {
  if (closed) return;
  closed = true;
  clearImmediate(scheduled);
  clearInterval(outputWatch);
  stdin.removeListener('keypress', onKey);
  stdout.removeListener('resize', resize);
  stdin.pause();
  process.exitCode = code;
  try {
    releaseTerminal();
  } finally {
    session.dispose();
  }
  if (error) console.error(error);
}

function suspend() {
  if (closed || suspended) return;
  try {
    suspended = true;
    pasting = false;
    releaseTerminal();
    process.kill(process.pid, 'SIGSTOP');
  } catch (error) { close(1, error); }
}

function resume() {
  if (closed) return;
  try {
    if (suspended) {
      suspended = false;
      takeTerminal();
    } else {
      draw(true);
    }
    // A resize while the shell was foreground may have signalled only the shell.
    process.kill(process.pid, 'SIGWINCH');
  } catch (error) { close(1, error); }
}

function draw(clear = false) {
  if (closed || suspended) return;
  try {
    const { columns, rows } = stdout;
    const screen = project(session, columns, rows);
    const lines = screen ? displayLines(screen, mono) :
      ['Resize to ' + minimum.cols + 'x' + minimum.rows, 'Ctrl+C exits'].slice(0, rows).map(line => line.slice(0, columns));
    const top = 1 + Math.floor((rows - lines.length) / 2);
    const left = screen ? 1 + Math.floor((columns - screen.viewport.cols) / 2) : 1;
    const frame = lines.map((line, i) => '\x1b[' + (top + i) + ';' + left + 'H' + line).join('');
    stdout.write((clear ? '\x1b[2J' : '') + frame + '\x1b[0m');
  } catch (error) { close(1, error); }
}

function resize() { draw(true); }

function onKey(text, key) {
  try {
    handleKey(text, key);
  } catch (error) {
    close(1, error);
  }
}

function handleKey(text, key) {
  if (suspended) return;
  if (jobControl && !pasting && key.ctrl && !key.meta && key.name === 'z') return suspend();
  if (!pasting && key.ctrl && key.name === 'c') return close(130);
  if (key.name === 'paste-start') { pasting = true; return; }
  if (key.name === 'paste-end') { pasting = false; return; }
  if (key.ctrl || (key.meta && key.name !== 'escape') || !fitsPreview(stdout.columns, stdout.rows)) return;

  const paste = pasting;
  const physical = text?.length === 1 && text >= ' ' && text <= '~' ? text :
    key.name === 'return' ? 'enter' : key.name;
  if (!physical || (paste && physical.length !== 1)) return;
  pending = pending.then(async () => {
    if (closed) return;
    await press(session, physical, { paste });
    if (closed) return;
    if (session.status === 'done') return close();
    if (!scheduled) scheduled = setImmediate(() => { scheduled = undefined; draw(); });
  }).catch(error => close(1, error));
}

for (const [signal, code] of [['SIGHUP', 129], ['SIGINT', 130], ['SIGTERM', 143]]) {
  process.once(signal, () => close(code));
}
if (jobControl) {
  process.on('SIGTSTP', suspend);
  process.on('SIGCONT', resume);
}
// A foreground hangup can deliver EOF before the queued SIGHUP callback.
// stdin.isTTY describes startup. isatty(fd) checks the current device.
stdin.once('end', () => close(isatty(stdin.fd) ? 0 : 129));
async function streamError(error, fd, operation) {
  // Linux can wake a reader or writer before the tty check observes hangup.
  if (process.platform === 'linux' && error.code === 'EIO' && error.syscall === operation) {
    for (let attempt = 0; attempt < 10 && !closed && isatty(fd); attempt++) {
      await delay(10);
    }
  }
  if (isatty(fd)) close(1, error);
  else close(129);
}
stdin.once('error', error => streamError(error, stdin.fd, 'read'));
stdout.on('error', error => streamError(error, stdout.fd, 'write'));
// An idle stdout stream emits no event when only its PTY master closes.
if (process.platform === 'linux') {
  outputWatch = setInterval(() => { if (!isatty(stdout.fd)) close(129); }, 250);
  outputWatch.unref();
}
try {
  emitKeypressEvents(stdin, { escapeCodeTimeout: 75 });
  stdin.on('keypress', onKey);
  stdout.on('resize', resize);
  takeTerminal();
} catch (error) { close(1, error); }
