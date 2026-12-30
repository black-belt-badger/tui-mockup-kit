// Arm a single frame on 'b'. Let the supervisor remove the actual output
// master while that write is in flight, or inject EIO on a live display.
import { readSync, writeSync } from 'node:fs';
import { stdin, stdout } from 'node:process';

let armed = false;
stdin.on('keypress', text => { if (text === 'b') armed = true; });
const write = stdout.write;
stdout.write = function (...args) {
  if (armed || (process.env.MOCKUP_TEST_RESET_WRITE && String(args[0]).includes('\x1b[?1049l'))) {
    armed = false;
    const command = Buffer.alloc(1);
    if (readSync(3, command, 0, 1) !== 1) throw new Error('missing write command');
    writeSync(1, 'output write pending');
    if (readSync(3, Buffer.alloc(1), 0, 1) !== 1) throw new Error('missing write acknowledgement');
    if (command.toString() === 'e') {
      this.emit('error', Object.assign(new Error('fixture write EIO'), { code: 'EIO', syscall: 'write' }));
      return false;
    }
  }
  return write.apply(this, args);
};

if (process.env.MOCKUP_TEST_RESET_INPUT) {
  const setRawMode = stdin.setRawMode;
  stdin.setRawMode = function (raw) {
    if (!raw) {
      if (readSync(3, Buffer.alloc(1), 0, 1) !== 1) throw new Error('missing restore command');
      writeSync(0, 'input restore pending');
      if (readSync(3, Buffer.alloc(1), 0, 1) !== 1) throw new Error('missing restore acknowledgement');
    }
    return setRawMode.call(this, raw);
  };
}
