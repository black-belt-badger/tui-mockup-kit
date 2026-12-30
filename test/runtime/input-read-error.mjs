// The supervisor chooses whether to close the input master after the player
// handles read EIO on a still-attached tty. fd 3 releases the event loop.
import { readSync, writeSync } from 'node:fs';

process.stdin.on('keypress', text => {
  if (text !== '!') return;
  process.stdin.once('error', () => {
    writeSync(1, 'read EIO delivered');
    if (readSync(3, Buffer.alloc(1), 0, 1) !== 1) throw new Error('missing supervisor acknowledgement');
  });
  const error = Object.assign(new Error('fixture read EIO'), { code: 'EIO', syscall: 'read' });
  process.stdin.destroy(error);
});
