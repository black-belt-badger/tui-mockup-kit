import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { compile, createSession, parseSCXML } from '@tinyactors/scxmljs';
import { compileScreen, parseSpecContent } from 'tui-studio';

const fits = (size, width, height) => size.cols <= width && size.rows <= height;
const printable = key => typeof key === 'string' && /^[ -~]$/.test(key);
const namedKeys = new Set(['enter', 'escape', 'tab', 'backspace', 'up', 'down', 'home', 'end', 'text']);

function check(ok, message) {
  if (!ok) throw new Error(message);
}

function index(items, field) {
  const result = new Map();
  for (const item of items) {
    const name = item[field];
    check(typeof name === 'string' && name.length && !result.has(name), `Invalid or duplicate ${field}: ${name}`);
    result.set(name, item);
  }
  return result;
}

function lookup(table, name) {
  check(typeof name === 'string' && table && Object.hasOwn(table, name), `Unknown field or fragment: ${name}`);
  return table[name];
}

function string(value) {
  check(typeof value === 'string', 'Expected text');
  return value;
}

// A target must be unique in the current layout, including inserted fragments.
function one(root, predicate, description) {
  const matches = [];
  function visit(node) {
    if (predicate(node)) matches.push(node);
    for (const child of node.children ?? node.content ?? []) visit(child);
  }
  visit(root);
  check(matches.length === 1, `Expected one ${description}, found ${matches.length}`);
  return matches[0];
}

const byId = (root, id) => one(root, node => node.id === string(id), `target ${id}`);

function copyPane(target, source) {
  check(target.type === 'pane' && Array.isArray(source.content), 'Expected pane content');
  target.title = string(source.title);
  target.content = structuredClone(source.content);
}

// Ordered, closed operations on a fresh layout. No property paths or callbacks.
function fill(layout, slot, data, templates, fragments) {
  const read = () => lookup(data, slot.source);
  const fragment = name => lookup(fragments, name);
  if (slot.kind === 'content') {
    const items = lookup(fragment(slot.table), read());
    check(layout.type === 'pane' && Array.isArray(items), 'Expected a content list');
    check(('retain' in slot) === ('append' in slot), 'Pair retain with append');
    let body = items;
    if ('retain' in slot) {
      const retained = items.filter(item => item[string(slot.retain)] === true);
      const extra = fragment(slot.append);
      check(retained.length && Array.isArray(extra), 'Invalid content composition');
      body = [...retained, ...extra];
    }
    layout.content = structuredClone(body);
    return;
  }
  if (slot.kind === 'input') {
    one(layout, node => node.input, 'input').input.value = string(read());
    return;
  }
  const target = byId(layout, slot.target);
  switch (slot.kind) {
    case 'text':
    case 'label':
      string(target.text);
      target.text = string(slot.kind === 'label' ? fragment(slot.fragment) : read());
      break;
    case 'right':
      string(target.right);
      target.right = string(read()) + string(slot.suffix);
      break;
    case 'flag': {
      const value = read();
      check([0, 1, false, true].includes(value), 'Expected a flag');
      string(target.text);
      string(target.checked);
      if (value) target.text = target.checked;
      break;
    }
    case 'select': {
      const list = one(target, item => item.list, 'list').list;
      const { values, titles } = slot;
      check(Array.isArray(values) && values.every(v => typeof v === 'string') && values.length === list.items.length &&
            new Set(values).size === values.length && Array.isArray(titles) &&
            (!titles.length || titles.length === values.length) && titles.every(t => typeof t === 'string'),
            'Invalid list mapping');
      const i = values.indexOf(read());
      check(i >= 0, 'Unknown selection');
      list.selected_index = i;
      if (titles.length) target.title = string(titles[i]);
      break;
    }
    case 'pane':
      copyPane(target, lookup(fragment(slot.table), slot.row));
      break;
    case 'copy': {
      const template = templates.get(slot.view);
      check(template, `Missing view: ${slot.view}`);
      const from = byId(template.layout, slot.node);
      check(from.type === target.type, 'Incompatible copy');
      if (from.type === 'bar') Object.assign(target, structuredClone(from), { id: slot.target });
      else copyPane(target, from);
      break;
    }
    default: throw new Error(`Unknown slot kind: ${slot.kind}`);
  }
}

export async function loadPlayer(file) {
  const manifest = JSON.parse(readFileSync(file, 'utf8'));
  check(manifest.version === 1, 'Expected binding manifest version 1');
  function sibling(name) {
    check(/^[A-Za-z0-9][A-Za-z0-9_.-]*$/.test(string(name)), 'Expected a sibling filename');
    return readFileSync(join(dirname(file), name), 'utf8');
  }
  const board = parseSpecContent(sibling(manifest.board));
  const chart = sibling(manifest.chart);
  const root = parseSCXML(chart);
  const allowed = new Set(['state', 'final', 'history', 'transition', 'onentry', 'onexit',
                           'datamodel', 'data', 'assign']);
  for (const node of root.getElementsByTagName('*')) {
    check(allowed.has(node.localName) && !node.hasAttribute('src'), 'Unsupported chart element: ' + node.localName);
  }
  const model = await compile(root);
  const scenes = index(manifest.scenes, 'state');
  const templates = index(board.states, 'name');
  const leaves = model.states.filter(s => s.kind === 'state' && !s.children.length);
  check(leaves.length > 0 && scenes.size === leaves.length && leaves.every(s => scenes.has(s.id)),
        'Scenes must cover exactly the non-final chart leaves');

  function render(view, data) {
    const layout = structuredClone(templates.get(view.name).layout);
    for (const slot of view.slots) fill(layout, slot, data, templates, board.player);
    return compileScreen({ layout, theme: board.theme, viewport: view.size }, view.name);
  }

  async function start() {
    const session = await createSession(chart);
    try {
      session.start();
      await session.settled();
      return session;
    } catch (error) {
      session.dispose();
      throw error;
    }
  }

  // Check every scene before switching the terminal into raw mode.
  let minimum;
  const probe = await start();
  try {
    const initial = probe.snapshot();
    for (const scene of scenes.values()) {
      const events = new Set();
      for (let state = model.byId.get(scene.state); state; state = state.parent) {
        for (const t of state.transitions) for (const event of t.events) events.add(event);
      }
      scene.keys = index(scene.keys, 'key');
      for (const { key, event, sendKey = false } of scene.keys.values()) {
        check((namedKeys.has(key) || printable(key)) && events.has(event), `Unknown key or event: ${key} → ${event}`);
        check(typeof sendKey === 'boolean' && (!sendKey || printable(key) || key === 'text'), 'Invalid key payload');
        check(key !== 'text' || sendKey, 'Text input requires a key payload');
      }
      const mapped = new Set([...scene.keys.values()].map(k => k.event));
      check(events.size === mapped.size, 'Missing event binding in ' + scene.state);
      check(scene.paste === 'ignore' || (scene.paste === 'text' && scene.keys.get('text')?.sendKey),
            `Invalid paste policy in ${scene.state}`);
      check(Array.isArray(scene.views) && scene.views.length, `No views for ${scene.state}`);
      const sizes = [];
      for (const view of scene.views) {
        const template = templates.get(view.name);
        check(template, `Missing view: ${view.name}`);
        view.size = template.viewport ?? board.viewport;
        const { cols, rows } = view.size;
        check([cols, rows].every(n => Number.isInteger(n) && n > 0) && !sizes.some(s => fits(s, cols, rows)),
              `Invalid or shadowed viewport: ${view.name}`);
        sizes.push(view.size);
        try {
          render(view, initial);
          for (const slot of view.slots.filter(s => s.kind === 'content')) {
            const rows = new Set(Object.keys(lookup(board.player, slot.table)));
            for (const other of scene.views.flatMap(v => v.slots)) {
              if (other.kind === 'select' && other.source === slot.source) {
                for (const id of other.values) rows.add(id);
              }
            }
            for (const value of rows) {
              render(view, { ...initial, [slot.source]: value });
            }
          }
        } catch (e) { throw new Error(`${scene.state}/${view.name}: ${e.message}`, { cause: e }); }
      }
      minimum ??= sizes.at(-1);
      check(sizes.every(s => fits(minimum, s.cols, s.rows)) && fits(sizes.at(-1), minimum.cols, minimum.rows),
            'All scenes need the same smallest viewport');
    }
  } finally { probe.dispose(); }

  const current = session => scenes.get(session.activeStateIds().at(-1));
  async function press(session, key, { paste = false } = {}) {
    const scene = current(session);
    if (!scene || (paste && scene.paste !== 'text')) return;
    const binding = (!paste && scene.keys.get(key)) || (printable(key) && scene.keys.get('text'));
    if (!binding || (binding.key === 'text' && !printable(key))) return;
    if (binding.sendKey) session.send(binding.event, key);
    else session.send(binding.event);
    await session.settled();
  }
  function project(session, width, height) {
    const view = current(session)?.views.find(v => fits(v.size, width, height));
    return view ? render(view, session.snapshot()) : null;
  }
  return { start, press, project, minimum, sceneCount: scenes.size,
           fitsPreview: (width, height) => fits(minimum, width, height) };
}

export function displayLines(screen, mono) {
  return mono ? screen.cells.map(row => row.map(cell => cell.char).join(''))
              : screen.ansi.split('\n');
}
