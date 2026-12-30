import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { compileDocument } from 'tui-studio';
import { displayLines, loadPlayer } from '../player/preview.mjs';

// Compare live projections with Studio's independent compilation of the board.
export async function loadTestBundle(file) {
  const path = file instanceof URL ? fileURLToPath(file) : file;
  const player = await loadPlayer(path);
  const manifest = JSON.parse(readFileSync(path, 'utf8'));
  const board = readFileSync(join(dirname(path), manifest.board), 'utf8');
  const screens = new Map(compileDocument(board).screens.map(screen => [screen.name, screen]));

  async function start(t) {
    const session = await player.start();
    t.after(() => session.dispose());
    return session;
  }

  // Use for exact authored sizes. A larger terminal may select a smaller view.
  function assertFrame(session, cols, rows) {
    const screen = player.project(session, cols, rows);
    assert.ok(screen, `Missing projection at ${cols}x${rows}`);
    assert.deepEqual(screen.viewport, { cols, rows });
    const lines = displayLines(screen, true);
    assert.deepEqual(lines, screen.cells.map(row => row.map(cell => cell.char).join('')));
    assert.doesNotMatch(lines.join('\n'), /\x1b/);
    return { screen, lines };
  }

  function assertStudioSnapshot(screen, name = screen.name) {
    const reference = screens.get(name);
    assert.ok(reference, `Missing Studio snapshot: ${name}`);
    assert.equal(screen.ansi, reference.ansi, name);
  }

  return { ...player, start, manifest, screens, assertFrame, assertStudioSnapshot };
}
