// Loaded only by the two input probes, in their own Node processes.
import { Session } from '@tinyactors/scxmljs';

const send = Session.prototype.send;
Session.prototype.send = function (event, ...args) {
  if (event === 'dispatch-fault') throw new Error('fixture dispatch failed');
  return send.call(this, event, ...args);
};

process.stdin.prependListener('keypress', (text, key) => {
  if (text === '!') Object.defineProperty(key, 'name', {
    get() { throw new Error('fixture key decoding failed'); },
  });
});
