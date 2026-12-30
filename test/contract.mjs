import test from 'node:test';
import assert from 'node:assert/strict';
import { copyFileSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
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
  await reject(s => s.paste = 'keys', /paste policy/);
  await reject(s => s.keys.push({ key: 'text', event: s.keys[0].event }), /key payload/);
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
  assert.deepEqual(bundle.minimum, views.at(-1).viewport);
  const widths = new Set(), heights = new Set();
  for (const { viewport: { cols, rows } } of views) {
    widths.add(cols - 1).add(cols);
    heights.add(rows - 1).add(rows);
    bundle.assertFrame(session, cols, rows);
  }
  for (const width of widths) {
    for (const height of heights) {
      const expected = views.find(({ viewport }) => viewport.cols <= width && viewport.rows <= height);
      assert.equal(bundle.fitsPreview(width, height), Boolean(expected), `input guard at ${width}x${height}`);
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

test('paste uses only the text fallback of the active scene', async t => {
  const { dir, spec, load } = fixture(t);
  const template = spec.scenes[0].views.at(-1).name;
  const views = [{ name: template, slots: [] }];
  const shortcut = { key: '!', event: 'switch' };
  const keys = [shortcut, { key: 'text', event: 'append', sendKey: true }];
  // Both scenes have exactly the same bindings. Only their paste policy differs.
  spec.scenes = ['field', 'other'].map((state, index) => ({
    state, keys, views, paste: index === 0 ? 'text' : 'ignore',
  }));
  writeFileSync(join(dir, spec.chart), `<scxml xmlns="http://www.w3.org/2005/07/scxml" version="1.0" initial="field">
    <datamodel><data id="value" expr="''"/></datamodel>
    ${spec.scenes.map(({ state }) => `<state id="${state}">
      <transition event="switch" target="${state === 'field' ? 'other' : 'field'}"/>
      <transition event="append"><assign location="value" expr="value + _event.data"/></transition>
    </state>`).join('\n')}
  </scxml>`);
  const player = await load();
  const s = await player.start();
  t.after(() => s.dispose());
  for (const key of ['A', '!', ' ', 'tab', 'enter', 'escape', '\n', 'κ', 'BC', 'z'])
    await player.press(s, key, { paste: true });
  assert.equal(s.activeStateIds().at(-1), 'field');
  assert.equal(s.snapshot().value, 'A! z');
  await player.press(s, '!');
  assert.equal(s.activeStateIds().at(-1), 'other');
  for (const key of ['!', 'x']) await player.press(s, key, { paste: true });
  assert.equal(s.activeStateIds().at(-1), 'other');
  assert.equal(s.snapshot().value, 'A! z');
  await player.press(s, 'x');
  assert.equal(s.snapshot().value, 'A! zx');
});

test('normal completion follows the bound event into a top-level final state', async t => {
  const { dir, spec, load } = fixture(t);
  const name = spec.scenes[0].views.at(-1).name;
  spec.scenes = [{ state: 'open', keys: [{ key: '!', event: 'finish' }],
    paste: 'ignore', views: [{ name, slots: [] }] }];
  writeFileSync(join(dir, spec.chart), `<scxml xmlns="http://www.w3.org/2005/07/scxml" version="1.0" initial="open">
    <state id="open"><transition event="finish" target="finished"/></state>
    <final id="finished"/>
  </scxml>`);
  const player = await load();
  const session = await player.start();
  t.after(() => session.dispose());
  for (const key of ['q', 'escape']) await player.press(session, key);
  assert.equal(session.activeStateIds().at(-1), 'open');
  await player.press(session, '!');
  assert.equal(session.status, 'done');
});

test('a chart execution error can settle and accept the next key', async t => {
  const player = await loadPlayer(fileURLToPath(new URL('./runtime/bindings.json', import.meta.url)));
  const session = await player.start();
  t.after(() => session.dispose());
  const errors = [];
  session.addEventListener('error', event => errors.push(event.kind));
  await player.press(session, 'e');
  assert.deepEqual(errors, ['error.execution']);
  assert.equal(session.snapshot().status, 'Ready for input');
  await player.press(session, 'a');
  assert.equal(session.snapshot().status, 'Input accepted');
});
