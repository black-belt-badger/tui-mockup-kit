import test from 'node:test';
import assert from 'node:assert/strict';
import { copyFileSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { tmpdir } from 'node:os';
import { loadPlayer } from '../player/preview.mjs';
import { loadTestBundle } from './player.mjs';

const generated = process.env.MOCKUP_BUNDLE_DIR;

function fixture(t) {
  const dir = mkdtempSync(join(tmpdir(), 'binding test '));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const file = join(dir, 'bindings.json');
  const spec = JSON.parse(readFileSync(join(generated, 'bindings.json'), 'utf8'));
  for (const name of [spec.board, spec.chart]) copyFileSync(join(generated, name), join(dir, name));
  return { dir, spec, load() { writeFileSync(file, JSON.stringify(spec)); return loadPlayer(file); } };
}

test('the same player accepts a physical key change with untouched chart and board', async t => {
  const { spec, load } = fixture(t);
  const player = await load();
  const original = await player.start();
  t.after(() => original.dispose());
  const first = spec.scenes.find(s => s.state === original.activeStateIds().at(-1));
  const binding = first.keys.find(k => !k.sendKey);
  const old = binding.key;
  await player.press(original, old);
  assert.notEqual(original.activeStateIds().at(-1), first.state);

  binding.key = '!';
  const changed = await load();
  const session = await changed.start();
  t.after(() => session.dispose());
  await changed.press(session, old);
  await changed.press(session, '!', { paste: true });
  assert.equal(session.activeStateIds().at(-1), first.state);
  await changed.press(session, '!');
  assert.deepEqual(session.activeStateIds(), original.activeStateIds());
  assert.deepEqual(session.snapshot(), original.snapshot());
  assert.equal(changed.project(session, 180, 50).ansi, player.project(original, 180, 50).ansi);
});

test('reject inconsistent bundles before taking over a terminal', async t => {
  const { dir, spec, load } = fixture(t);
  const saved = structuredClone(spec);
  async function reject(edit, reason) {
    Object.assign(spec, structuredClone(saved));
    edit(spec.scenes[0], spec.scenes[0].views[0]);
    await assert.rejects(load(), reason);
  }
  await reject(() => spec.version++, /version/);
  await reject(() => spec.board = '../outside.yaml', /sibling/);
  await reject(() => spec.scenes.pop(), /chart leaves/);
  await reject(s => spec.scenes.push(s), /duplicate state/);
  await reject(s => s.keys.push(s.keys[0]), /duplicate key/);
  await reject(s => s.keys[0].event = 'missing', /Unknown key or event/);
  await reject(s => s.keys = [], /Missing event binding/);
  await reject(s => s.paste = 'text', /paste policy/);
  await reject((s, v) => v.name = 'missing', /Missing view/);
  await reject((s, v) => s.views.push(v), /shadowed viewport/);
  await reject((s, v) => v.slots[0].source = 'missing', /Unknown field/);
  await reject((s, v) => v.slots[0].target = 'missing', /target missing/);
  await reject((s, v) => v.slots[0].kind = 'custom', /Unknown slot kind/);
  const path = join(dir, spec.chart);
  writeFileSync(path, readFileSync(path, 'utf8').replace('</scxml>', '<script/></scxml>'));
  await reject(() => {}, /Unsupported chart element/);
});

test('projection selects the first fitting authored view and preserves the session', async t => {
  const bundle = await loadTestBundle(join(generated, 'bindings.json'));
  const session = await bundle.start(t);
  const active = [...session.activeStateIds()];
  const data = structuredClone(session.snapshot());
  const scene = bundle.manifest.scenes.find(s => s.state === active.at(-1));
  const views = scene.views.map(view => bundle.screens.get(view.name));
  const widths = new Set(), heights = new Set();
  for (const { viewport: { cols, rows } } of views) {
    widths.add(cols - 1).add(cols);
    heights.add(rows - 1).add(rows);
    bundle.assertFrame(session, cols, rows);
  }
  for (const width of widths) {
    for (const height of heights) {
      const expected = views.find(({ viewport }) => viewport.cols <= width && viewport.rows <= height);
      const screen = bundle.project(session, width, height);
      assert.equal(screen?.name ?? null, expected?.name ?? null, `${width}x${height}`);
      assert.deepEqual(session.activeStateIds(), active);
      assert.deepEqual(session.snapshot(), data);
    }
  }
});

test('unmapped input preserves the session and a new session starts independently', async t => {
  const bundle = await loadTestBundle(join(generated, 'bindings.json'));
  const session = await bundle.start(t);
  const initialStates = [...session.activeStateIds()];
  const initialData = structuredClone(session.snapshot());
  await bundle.press(session, 'f12');
  assert.deepEqual(session.activeStateIds(), initialStates);
  assert.deepEqual(session.snapshot(), initialData);

  // The contract fixture supplies a non-payload shortcut to another playable scene.
  const scene = bundle.manifest.scenes.find(s => s.state === initialStates.at(-1));
  await bundle.press(session, scene.keys.find(key => !key.sendKey).key);
  const advancedStates = [...session.activeStateIds()];
  assert.notDeepEqual(advancedStates, initialStates);
  const fresh = await bundle.start(t);
  assert.deepEqual(fresh.activeStateIds(), initialStates);
  assert.deepEqual(fresh.snapshot(), initialData);
  assert.deepEqual(session.activeStateIds(), advancedStates);
});
