# tui-mockup-kit

A Haskell design generator imports `TUI.Mockup.Manifest` and uses `manifest` to serialize scene, key, paste and view bindings. The terminal player reads these bindings alongside a TUI Studio board and an SCXML chart. The consumer generates its user guide from its own commands and labels.

Build the library with `stack build`. Both consumers pin this Git repository by commit for Stack and npm. The npm component uses the consumer's built copy of TUI Studio 1.0.0. Once the dependencies are installed, the player runs offline.

From an installed demo checkout, run `./play --generated` or `./play --manifest PATH/TO/bindings.json`. Its npm test command runs the shared contract checks against the consumer's generated fixture. The shared checks use a two-step scenario with a live slot, an ignored pasted shortcut and a key that moves from the opening scene to another playable scene.

## Ownership

* The library owns the portable binding format, structural validation, slot projection, input dispatch and terminal lifecycle.
* [SEC/EDGAR](https://github.com/black-belt-badger/sec-edgar-brick-demo/issues/14) owns synthetic filings, comparison and Find behavior, field policy and the reviewed screens and traces.
* [Ollama](https://github.com/black-belt-badger/ollama-brick-demo/issues/7) owns replay routes, costs, endings, progress and the reviewed screens and traces.
* [Build regeneration](https://github.com/black-belt-badger/haskell-verification-tools/issues/48) and [source distribution checks](https://github.com/black-belt-badger/haskell-verification-tools/issues/49) belong to the tooling repository. The demo builds invoke their own generators today.

The format supports trusted local fixtures, printable ASCII input and one active SCXML leaf. See the [version 1 contract and worked examples](https://github.com/black-belt-badger/sec-edgar-brick-demo/blob/ce5a2a65183a531e61d772182ccb695a5227038d/docs/binding-manifest.md#version-1-contract).

## Binding manifest v1

The root object carries `version: 1`, sibling filenames `board` and `chart`, and a `scenes` array. Declare one scene per non-final chart leaf. Each scene has a unique `state`, `keys`, a `paste` policy and ordered `views`.

* A key entry maps a physical `key` to an SCXML `event`. Set `sendKey` to include the printable character as its payload. Exact bindings take precedence over the `text` fallback. Bracketed paste uses either `ignore` or the text fallback. The driver serializes input and waits for each transition to settle.
* A view names a Studio template and lists ordered `slots`. The first template that fits the terminal width and height wins. A resize reprojects the current chart snapshot. All scenes share a minimum supported viewport.
* A slot's `source` names a chart data field. Its `target`, when required, names a unique node in the composed Studio layout. Fill operations run on a fresh layout in declaration order.

| Slot | Projection |
| --- | --- |
| `text`, `right` | Read a text field into a node or a bar's right label. |
| `flag` | Use the node's checked label when the field is true or 1. |
| `select` | Map a field to a list index and optional pane title. |
| `copy`, `pane` | Reuse a named template node or pane fragment. |
| `label`, `content` | Read a board label or lookup table. Content can retain tagged items and append a fragment. |
| `input` | Fill the unique input node with a chart string. |

Use `--check` from either demo to validate the bundle before playback. The runner checks state and event coverage, key uniqueness, viewport ordering and slot references against a disposable session. The consumer's acceptance traces check that the resulting interaction matches its design.

## Generating Studio and SCXML

Version 0.1.1.0 adds two Haskell modules used by both demo generators.

| Module | Shared decisions | Decisions supplied by the demo |
| --- | --- | --- |
| `TUI.Mockup.Studio` | Single-line quoted scalars, text and foreground markup, ordered bar fields, board headers, viewport and frame headers | Title, theme, color roles, dimensions, pane contents, ordering, compact and wide layouts |
| `TUI.Mockup.SCXML` | Document wrapper, state opening and final state, data and assignment elements, ordered transition attributes and XML escaping | Initial state, hierarchy, events, guards, internal transition scope, ordered effects and target states |

Pass raw ECMAScript expressions to the SCXML helpers. The serializer escapes XML attribute values once. For example, EDGAR supplies `query.length < 20`, and the chart contains `query.length &lt; 20`. Application compilers still construct expressions from their trusted fixture vocabulary. Studio accepts authored field names and scalar fragments. Use `quote` for single-line display strings with punctuation.

### Comparison at extraction

The baseline is [SEC/EDGAR cca93f2](https://github.com/black-belt-badger/sec-edgar-brick-demo/tree/cca93f28f2846fe77a086d71309076e8b71bd6aa/design) and [Ollama 7a4f40d](https://github.com/black-belt-badger/ollama-brick-demo/tree/7a4f40d216b3c360b3c32873548b9b3dbbb31e6b/design). Two Studio definitions had identical bodies for scalar quoting and text nodes. The board and chart writers also emitted the same syntax using different string concatenations.

| Physical lines | Before | After |
| --- | ---: | ---: |
| EDGAR Studio / Interaction | 156 / 132 | 149 / 123 |
| Ollama Studio / Interaction | 177 / 85 | 170 / 80 |
| Shared Studio / SCXML | 0 / 0 | 40 / 49 |
| Total | 550 | 611 |

Count with `wc -l` on those six source files, including comments, signatures, blank lines and the existing manual functions in Interaction. Generated files, tests, playback and manifest code are outside the count. The demos shed 28 local lines. Shared syntax and escaping now have one implementation and six focused regression cases.

EDGAR still assembles its list and comparison panes, resolves first matches and restores selection through shallow history. Ollama still chooses when cloud review is required, appends the final fragment and calculates ending progress. Each demo's build regenerates the same four reviewed artifacts.
