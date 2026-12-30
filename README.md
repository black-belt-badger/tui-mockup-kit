# tui-mockup-kit

## Parked on 31 December 2026

[Filing field test (SEC/EDGAR #76)](https://github.com/black-belt-badger/sec-edgar-brick-demo/issues/76) · [Cloud replay comparison (Ollama #70)](https://github.com/black-belt-badger/ollama-brick-demo/issues/70)

Two independent consumers now use a compact Haskell design to generate TUI Studio YAML, SCXML, a binding manifest and a Markdown guide. The shared player runs the reference interaction offline. Each demo owns its native Brick rendering, domain logic and acceptance scenarios. Across the two demos, 90 comparisons passed between the generated player and the native executables.

The shared contract earned its place when both demos needed identical input dispatch, rendering helpers or terminal cleanup. Later signal investigations improved confidence in the runner while consuming time on repeated demo dependency updates. The final [integration PR #50](https://github.com/black-belt-badger/tui-mockup-kit/pull/50) includes a regression for SIGINT pending on both the caller thread and the process. All 320 disconnect trials exited normally with status 129. The two demos use `81463a6`. The final regression required only tests and documentation.

**When we resume**, start with a reproducible problem in one of the demos or a shared requirement from a consumer. Use its generated bundle to reproduce the behavior, then run `stack test` here and `bash brick/test/paste.sh` for terminal lifecycle changes. Update consumer pins when they need a runtime or contract change. The [filing walkthrough](https://github.com/black-belt-badger/sec-edgar-brick-demo) and [replay walkthrough](https://github.com/black-belt-badger/ollama-brick-demo) provide working examples.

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

The player loads three sibling files. SCXML owns state, transitions, guards and data. Studio YAML owns templates, dimensions and fragments. The manifest connects a physical input to a chart event and a chart snapshot to an ordered choice of views. The launcher reads the separate Markdown guide for help. [Haskell encoder](src/TUI/Mockup/Manifest.hs) · [Player loader](player/preview.mjs)

| JSON object | Required agreement |
| --- | --- |
| Root | Numeric `version` must equal `1`. `board` and `chart` are sibling filenames (ASCII letters, digits, dot, underscore or hyphen, beginning with a letter or digit). `scenes` covers every non-final SCXML leaf exactly once by `state`. Parent, history and final states have no scene. |
| Scene input | `keys` lists unique physical keys for the scene. The set of mapped `event` names must equal the set declared on the leaf and its ancestors. Multiple keys may send the same event. `paste` is either `ignore` or `text`. |
| Scene display | `views` is a nonempty ordered list. Each `name` resolves to a Studio template. Its viewport comes from the template or the board default. Each dimension is a positive integer. An earlier view must not fit everywhere a later one fits. The last view has the same minimum dimensions in every scene of a bundle. |

**Input.** A physical key is one printable ASCII character or one of `enter`, `escape`, `tab`, `backspace`, `up`, `down`, `home`, `end`. The reserved `text` binding catches printable characters. Ordinary keypresses try the exact binding first, then the fallback. An unmapped key leaves the session alone. Optional boolean `sendKey` defaults to false. When true it sends the character as the event payload and is valid only on printable keys or the required-payload `text` fallback. Bracketed paste bypasses shortcuts. A scene with `paste: "text"` must provide the fallback and receives printable pasted characters individually. The terminal serializes input and waits for each event to settle. [Terminal driver](player/terminal.mjs)

**Display.** The player chooses the first view that fits both dimensions, clones its layout, and applies its `slots` in order using the current snapshot. A resize repeats that projection on the same session. Below the minimum the terminal shows the resize prompt. A `source` names a chart data field. A `target` identifies exactly one node in the layout as composed so far.

| Slot kind | Operands and effect |
| --- | --- |
| `text` | Write the string at `source` into `target.text`. |
| `right` | Write the string at `source` plus the literal `suffix` into `target.right`. |
| `flag` | Read `source` as 0, 1 or a boolean. For a set flag, replace the target’s text with its authored checked label. |
| `select` | Find `source`’s value in the distinct string `values`, one per item in the target’s single list. Set its selected index. A nonempty `titles` supplies one corresponding target title per value. |
| `copy` | Copy the named `node` from template `view` into a compatible `target` (bar, or pane title and content). |
| `pane` | Read the pane at the fixed `row` in the board fragment `table` and copy its title and content into `target`. |
| `content` | Use `source`’s value to select a content list from fragment `table` for the root pane. Optional `retain` and `append` occur together to keep tagged items and append a named fragment. |
| `input` | Fill the layout’s unique input from the string at `source`. |
| `label` | Set the target’s text from the named board `fragment`. |

### The two generated bundles

| What the player reads | SEC/EDGAR | Ollama |
| --- | --- | --- |
| Playable scenes | Four filing rows and two Find states | Seventeen route/page combinations, including three endings per route |
| Input | Four Browse scenes ignore paste. The two Find scenes accept text. Both slash and q can send `char` with different payloads. | All scenes ignore paste and omit payloads. On Pause, x sends `letter_x`. |
| Projection | 18 view entries reuse eight named templates. Six slot kinds project `selected` and `query` or copy authored content. Minimum 40×10. | 51 entries use 51 templates. `right`, `text` and `flag` project `progress`, `reply` and three ending flags. Minimum 40×12. |

These are examples of a single versioned contract. Each demo owns its event names, payload choices, state IDs, priority order and slot operands. Edit the demo’s Haskell design and regenerate the bundle. [Generated filing manifest](https://github.com/black-belt-badger/sec-edgar-brick-demo/blob/461c52b5eb24494e21761d9a59da44b201e40117/docs/generated/bindings.json) · [Generated replay manifest](https://github.com/black-belt-badger/ollama-brick-demo/blob/d22a4cfe118679902657749345107b041931a557/docs/generated/bindings.json)

Run `./play --generated --check` from either demo. Before raw terminal mode, the loader restricts chart elements, checks references and coverage, and renders each declared view against the initial snapshot from a disposable session. It also tries the content-table rows and corresponding selection values. This checks structural compatibility on trusted local bundles. A valid event can still lead to an unintended state, and a later snapshot can contain different values. The demos’ acceptance traces exercise those outcomes. [Shared contract tests](test/contract.mjs)

## SCXML consumed by the player

Both generated files declare SCXML 1.0, an ECMAScript datamodel and an initial state. The player runs trusted local charts with one active leaf. It parses and compiles the manifest’s sibling chart using `@tinyactors/scxmljs`. Its loader permits the descendant elements `state`, `final`, `history`, `transition`, `onentry`, `onexit`, `datamodel`, `data` and `assign`, and rejects a `src` attribute on them. This is the subset the demo player consumes. [Loader](player/preview.mjs)

| | Filing chart | Replay chart |
| --- | --- | --- |
| States | Two compound states, six playable leaves and shallow row history. Starts in `browse/amendment`. | Seventeen flat route/page states. Starts in `DaemonDraft`. The three endings are ordinary, resettable states on each route. |
| Transitions | Row navigation, payload guards on `char`, ordered Enter guards, internal edits and cancellation through history. Find’s leaves inherit the parent transitions. | Named events select explicit targets without guards or payloads. Assignments on the transitions start an attempt, record an ending or clear the reply. |
| Session data | Row entry writes `selected`. Edits update `query`, which clears on exit from Find. | `reply` clears on reset. `attempts`, `progress` and three ending flags persist across resets. |
| Completion | Browse Esc or q reaches the final `closed`. | q reaches the final `closed` from every playable state. |

**Before playback**, the loader requires exactly one manifest scene for each non-final chart leaf. Each scene’s mapped event names must cover exactly the events declared on that leaf and its ancestors. Multiple guarded transitions may share one event. Parents, history nodes and finals need no scene. A disposable session starts and settles, and the loader renders each declared view against the initial snapshot to check its data references. Chart fields used only by the application, such as replay’s `attempts`, need no display slot. [Binding manifest v1](#binding-manifest-v1)

**During playback**, the terminal sends the mapped event, including its character payload when requested, and waits for the session to settle. The active leaf selects the scene, and the session snapshot supplies its slot values. A resize reads the same session. The terminal closes when the interpreter reports completion. The choice of state IDs, guards, assignment order, history and reset semantics belongs to each demo’s Haskell design. [Terminal driver](player/terminal.mjs) · [Filing chart](https://github.com/black-belt-badger/sec-edgar-brick-demo/blob/bfae023befe0a08100d6ede812bdfc289e49cb80/docs/generated/filings.scxml) · [Replay chart](https://github.com/black-belt-badger/ollama-brick-demo/blob/58e8219b97cf821429df1b8017a536444feaa8ee/docs/generated/chat.scxml)

**What acceptance tests add.** Two temporary chart edits preserved the state names, events and data fields. One sent a 10-K match to the prior annual filing. The other appended `XX` on completion. Both loaded successfully and produced the changed outcomes. The shared tests exercise bundle compatibility. The demo tests establish which filing and which reply the reader should get. [Shared contract tests](test/contract.mjs)

## Studio YAML consumed by the player

Studio treats the entries in `states` as screens on a design board. The common player indexes those entries by unique, nonempty `name` and uses their `layout` trees as templates. The active SCXML leaf picks a manifest scene, whose ordered `views` name the eligible templates. This permits six filing scenes to share eight templates and seventeen replay scenes to use 51 distinct ones. Both boards specify the `tokyo-night` theme. Their titles and board grid settings arrange or identify the Studio overview. Terminal rendering uses the chosen layout, theme and viewport. [Player loader and projection](player/preview.mjs)

**Viewport selection.** A template inherits the board viewport unless it specifies its own. The player chooses the first manifest view that fits both width and height, renders at the authored dimensions and centers the result. Preflight rejects nonpositive or noninteger dimensions and a view shadowed by an earlier one. Each scene in a bundle must end at the same minimum viewport. Below it the driver displays a resize prompt. A resize reprojects the existing session. [Terminal driver](player/terminal.mjs)

| Terminal (columns × rows) | Filing view | Replay view |
| --- | --- | --- |
| 40×10 | Compact card | Resize prompt |
| 80×16 | Standard list and detail | Standard conversation |
| 132×15 | Wide comparison or detail | Compact conversation |
| 132×19 | Wide | Standard |
| 132×20 | Wide | Wide with inspector |

**Layout composition.** For each projection the player clones the template, applies the manifest slots in order to the live snapshot and calls Studio’s screen compiler. A referenced node ID must resolve exactly once in the relevant layout and have the shape its slot expects. YAML anchors and aliases reuse authored structure when the board is parsed. The optional top-level `player` map supplies named fragments to slots during projection. Filing uses both forms of reuse. Replay keeps its text and checked labels inline and needs only node targets. [Slot operands](#binding-manifest-v1)

**Checking a board change.** Run `./play --generated --check` in a demo. Preflight compiles each referenced view with initial chart data and exercises the content-table rows used by fragments. Renaming `compactFind` in a temporary filing board or `counter` in a replay template caused preflight to reject the missing reference. A structurally valid view can still omit an important accession or show a misleading cost. Each demo owns its layout trees, dimensions, content and rendered assertions. [Generated filing board](https://github.com/black-belt-badger/sec-edgar-brick-demo/blob/1f512428ceabd0e222c82d2000d257ef82e613e5/docs/generated/filings.tui.yaml) · [Generated replay board](https://github.com/black-belt-badger/ollama-brick-demo/blob/6f2cae7ab116afabf87355b6d282d92f0a560a82/docs/generated/chat.tui.yaml)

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

### Ownership of the responsive Studio layouts

Both `design/Studio.hs` modules assemble a board from the Haskell model. They share `quote` for single-line YAML scalars, `text`, `foreground`, ordered `bar` fields, `Viewport`, and the board and frame header helpers. The player selects the first authored view that fits the terminal, then fills its declared slots. The demos supply the view order and the meaning of each slot.

| Layout decision | SEC/EDGAR | Ollama |
| --- | --- | --- |
| Template generation | Six 80×16 frames plus one 132×15 split and one 40×10 card. Six scenes share eight templates through 18 view references. | Seventeen route/page scenes each emit an 80×16 standard, 132×20 wide and 40×12 compact frame. All 51 references name distinct templates. |
| Model to content | Typed fields determine column values and widths. The authored filing pair drives comparison fragments. Find keeps selected context in a compact card. | Route and page determine prompt, reply, evidence and cost copy. Wide adds an inspector and ending flags. Compact splits the available keys over footer bars. |
| Live projection | YAML aliases reuse static structure. Manifest slots select rows, copy panes and fill the query or miss hint. | One naming function connects board variants to manifest views and slots for reply, progress and endings tried. |

Keep both view generators local. The remaining textual overlap is chiefly indentation and declarations for panes, children, borders and padding. The filing split fixes the results pane width and uses the remaining space for detail. The replay split gives the conversation flexible width and fixes the inspector width. The existing primitive emitters leave those distinct decisions visible. Revisit a small, format-only pane or child-list emitter if the same structure needs the same fix in both demos. Preserve ordered YAML, aliases, node IDs and rendered cells when evaluating such a change. [Filing generator](https://github.com/black-belt-badger/sec-edgar-brick-demo/blob/e787b594a8cdfc35780a11008961e8b53bcf160c/design/Studio.hs) · [Replay generator](https://github.com/black-belt-badger/ollama-brick-demo/blob/8ea33e60331440ccfa29f150ca68ecded534707f/design/Studio.hs)

## Generating binding manifests and user guides

Both applications start with ordered bindings between a key and a mode-specific action. Version 0.1.2.0 shares that pair as `BindingOf key action`. Each demo supplies its own action GADT, so a change can still fail to typecheck when an action belongs to a different mode.

| Layer | Shared implementation | Decision in each demo |
| --- | --- | --- |
| Key spelling | `TUI.Mockup.Binding` turns a physical key into a guide label or player name. Esc displays as `Esc` and dispatches as `escape`. Literal characters preserve case. | Which keys a mode accepts and which chart event and payload each one sends. |
| Binding manifest | `bindEvent` constructs a key entry. The existing `TUI.Mockup.Manifest` writer serializes the ordered scenes, paste policy, views and slots to version 1 JSON. | Scene enumeration, restrictions at navigation boundaries, paste permission, view priority and slot sources. |
| User guide | `TUI.Mockup.Guide` derives ordered key/effect pairs and renders Markdown code spans and tables, including literal pipes inside cells. | The order and grouping of tasks, command descriptions, headings, examples and explanatory prose. |

**SEC/EDGAR** uses one row per key in separate Browse and Find tables. A third table derives the first matching filing, date and accession from the fixture. The Find text fallback sends `char` with the character as payload. Paste is enabled while editing. Filing selection, history and the composition of detail panes determine the six manifest scenes.

**Ollama** keeps its closed key type and maps it to physical keys. The guide puts several shortcuts in one cell for each of five reader-facing screen groups. Its manifest describes 17 playable scenes. On the pause screen `x` sends `letter_x` without a payload. The demo owns the route choices, explanations of partial replies and session progress.

Both generators read their own Haskell models directly for the guide. The manifest omits explanations and the guide groups several runtime states together. The original comparison inputs are [SEC/EDGAR](https://github.com/black-belt-badger/sec-edgar-brick-demo/tree/4d39aad0fc9e44888c564badcf732ac7910494b0/design) and [Ollama](https://github.com/black-belt-badger/ollama-brick-demo/tree/bed4a6511bd27e1b3a71aa4cecd2b50b586bca53/design). Each demo's `design/check.sh` regenerates the bundle and tests a temporary key change through the guide, rendered hints and live player.

### How the kit carries mode-indexed actions

[`BindingOf`](src/TUI/Mockup/Binding.hs) is an ordinary two-parameter data type with one constructor, `Bind key action`. When a consumer fixes the action parameter to a GADT at a particular index, GHC checks every entry in its binding list against that index. The kit can preserve binding order and project physical keys without knowing what the index means.

| Model decision | SEC/EDGAR | Ollama |
| --- | --- | --- |
| What selects legal actions? | Separate `[Binding Browse]` and `[Binding Find]` tables. | Matching `Page m` selects actions of the same phase in `bindings route page`. |
| What can vary within one index? | Within Browse, the selected filing controls which navigation keys are enabled. | In Draft, Enter starts a local replay or opens a cloud review. The three endings share one Finished phase. |
| What needs an existential type? | `Field Filing` packages differently typed record selectors with matching formatters in one list. | `Scene` packages pages of different phases in one route/page list. |
| Who defines physical keys? | The demo uses the kit’s `PhysicalKey` directly, including `FormText`. | The demo defines `Key` and translates it to `PhysicalKey` when generating artifacts. |

The models keep their own action GADTs and transition destinations. The demos separately choose targets, available scenes and the meaning of each shortcut. A shared page type or transition class would still need each consumer to supply its scene and transition rules. The native reducers now also share [ordered binding lookup](#applying-typed-bindings-in-a-native-reducer). [Filing model](https://github.com/black-belt-badger/sec-edgar-brick-demo/blob/d2cd7000f8f1b129d56c458cd312033efd51e96d/design/Model.hs) · [Replay model](https://github.com/black-belt-badger/ollama-brick-demo/blob/0ec477f17c4867eb0668719806f16f005d811986/design/Model.hs)

### Where model-to-manifest projection stops

Both `Bindings.hs` modules read ordered `Bind key action` values and call `bindEvent` with a physical key, chart event name and payload flag. `manifest` serializes each `SceneSpec` with its paste policy and ordered views/slots. The chart uses the action to define transitions and effects. A manifest entry only needs enough information to dispatch an input and project the resulting state.

| Design choice | Filing manifest | Replay manifest |
| --- | --- | --- |
| Scene enumeration | Four fixture rows plus two Find scenes. Row position restricts available navigation. | Seventeen route/page combinations. Local skips Review; every route has three endings. |
| Event and payload | Literal shortcuts and the text fallback send `char` with the character. Find accepts paste. | The closed replay key type maps to physical keys. `x` sends `letter_x`; every scene ignores paste and sends events without key payloads. |
| View projection | 18 ordered view entries reuse eight named templates. The selection, comparison, query and compact-content slots depend on the scene. | 51 entries name 51 templates. Progress, reply and ending flags depend on page and size. |

Retain the existing `BindingOf`, physical key spelling, `bindEvent`, manifest vocabulary, serializer and player preflight as the shared API. For example, both demos normalize Esc to physical `escape`; the filing chart expects event `escape` and the replay chart expects `esc`. A generic scene builder would need callbacks for enumeration, allowed bindings, event names, payloads, paste policy and views. The small list traversals are clearer at the point where each model makes those decisions. [Filing projection](https://github.com/black-belt-badger/sec-edgar-brick-demo/blob/630f90642920dc3b0f0e551da3ecf23f2e425a1d/design/Bindings.hs) · [Replay projection](https://github.com/black-belt-badger/ollama-brick-demo/blob/34f574bb902183fa45a2f2c6a086319474933935/design/Bindings.hs)

### Compiling interactions into SCXML and guides

Each demo’s `Interaction.hs` projects its Haskell bindings twice. The chart compiler uses actions to choose targets, guards and ordered effects. The guide uses bindings and fixture data to describe tasks. A guide can group several states, explain an outcome, or include reference data that a transition alone cannot supply.

| Projection | SEC/EDGAR | Ollama |
| --- | --- | --- |
| Chart structure | Nested Browse and Find states, row-specific navigation, shallow history, guarded text entry and exact matches before a miss fallback. | Flat route/page states. Local skips cloud approval. Ordered effects build replies and distinguish attempts from distinct endings. |
| Reader guide | One key/effect row per binding in Browse and Find, plus a table derived from the same first-match list as Submit. | Several key/hint pairs in each of five screen groups, plus prose about partial replies, endings and reset. |

Keep both interaction compilers local. The kit owns `document`, state/final elements, `datum`, `assign` and `transition`, including XML attribute escaping, ordered guard conjunction and the encoding of internal scope. The caller chooses expressions, scope, transition order and effect order. On the guide side, `bindingHints` pairs formatted keys with consumer descriptions in binding order; `codeSpan` and `table` handle Markdown delimiters and pipe escaping.

The residual shared markup consists mostly of data-model wrappers, closing tags and indentation. A new state-machine builder would still need both demos’ target and effect logic. History and entry/exit handling occur only in the filing compiler, and the two guides require different row groupings. Keep the existing API. Revisit a small XML helper if another consumer needs the same construct. [Filing interaction compiler](https://github.com/black-belt-badger/sec-edgar-brick-demo/blob/20ff57fb9ecc6f7a602dc6bebc60d50d18fcdd2e/design/Interaction.hs) · [Replay interaction compiler](https://github.com/black-belt-badger/ollama-brick-demo/blob/91ccd7f24f3fb8759e31f1905622fc6fca9f38a9/design/Interaction.hs)

## Installing and launching a demo

The kit's `cli/` directory owns the Bash launcher, the pinned TUI Studio revision and build steps, and the cross-demo terminal test harness. The demos expose the same three reader commands.

| Command in a demo | What runs |
| --- | --- |
| `bash mockup/setup.sh` | A local bootstrap runs `npm ci` with that demo's lockfile, then invokes the installed kit's `cli/setup-studio.sh` with the demo's mockup directory. The script fetches and builds the pinned renderer under `.studio/`. npm links the local Studio peer there. First setup needs Git, npm, Node 22.12+ and network access. |
| `./play` | The kit distributes `cli/play` as a standalone executable at each demo root. Help reads the selected bundle's sibling guide even in a checkout with no installed packages. Playback uses the locally installed kit and renderer. |
| `bash mockup/check-shared.sh OTHER_CHECKOUT` | The wrapper supplies its installation root. The kit stages the peer's manifest, named board and chart, guide and terminal test in a temporary directory, then runs the peer scenario against this installation in monochrome. The peer checkout needs the reviewed files and its trusted scenario script. |

The default bundle follows the demo's files. A manifest at `docs/mockups/bindings.json` selects the original design. Otherwise the default is `docs/generated/bindings.json`. Use `--generated` to explicitly select generated output or `--manifest FILE` for a path relative to the caller. `--check` preflights a bundle without a TTY.

The demo owns its dependency pins, reviewed bundles and guides, and `mockup/terminal-test.sh` with its task-specific keys, assertions and terminal sizes. On kit upgrades, copy the installed `cli/play` to the demo root and preserve its executable bit. The kit's `test/launcher.sh DEMO_ROOT` checks the copy byte-for-byte and exercises help, flag errors and missing setup in a clean fixture. The Haskell artifact build uses a separate entry point.

## How the launcher serves guide.md

`./play --help` (or `-h`) prints two usage lines, a blank line and the contents of `guide.md` from the directory of the selected manifest. The shell copies that Markdown verbatim to standard output. It handles help before checking installed packages or starting Node, so it works in a fresh checkout, through a pipe or outside a TTY. Bundle validation is a separate invocation of `--check`. A missing or unreadable sibling guide makes help exit unsuccessfully. [Launcher](cli/play) · [Cold-checkout launcher tests](test/launcher.sh)

| Command from the demo root | SEC/EDGAR guide | Ollama guide |
| --- | --- | --- |
| `./play --help` | `docs/mockups/guide.md` | `docs/generated/guide.md` |
| `./play --generated --help` | `docs/generated/guide.md` | `docs/generated/guide.md` |
| `./play --manifest FILE --help` | `guide.md` beside FILE | `guide.md` beside FILE |

The default follows the presence of `docs/mockups/bindings.json`. An explicit relative FILE resolves from the caller’s working directory. Help reads the sibling file directly, so the manifest needs no guide field or list of screens to document.

SEC/EDGAR organizes help around two input modes and a fixture lookup that lets the reader verify an accession. Ollama groups its route/page states into five sets of controls and explains how to interpret a partial reply. Each demo generates its guide from local bindings, fixtures and authored prose. The kit owns the CLI usage header, bundle selection and the Markdown helpers for ordered hints, code spans and tables. Local rebinding checks follow a key change through guide text and playback. The launcher test checks which file reaches the reader. [Formatting helpers](src/TUI/Mockup/Guide.hs) · [Filing guide](https://github.com/black-belt-badger/sec-edgar-brick-demo/blob/c2f2e44ae2654c49ddc3a082caf3c72511761aa0/docs/generated/guide.md) · [Replay guide](https://github.com/black-belt-badger/ollama-brick-demo/blob/2b400932098a202ace7781ca58b36bc168e1882c/docs/generated/guide.md)

## Writing a terminal scenario

From the demo root, source the installed kit's `test/tmux.sh` in Bash and call `terminal_test_init`. It creates a private tmux socket and installs an exit trap to remove the server and temporary files. Call `start_player SESSION WIDTH HEIGHT [PLAYER_ARG ...]` to run `./play` in a new session. Later operations target the most recently started session.

| Operation | What the scenario controls |
| --- | --- |
| `send_keys KEY ...` and `paste_text TEXT` | Physical keys and bracketed paste input. |
| `resize_preview WIDTH HEIGHT` | Dimensions at each step. |
| `terminal_wait_for TEXT [TEXT ...]` | Literal strings that must appear together in one decoded frame. A timeout prints the last frame. |
| `capture_frame -e` | Capture with styling escapes so a scenario can check monochrome rendering. |
| `terminal_wait_for_exit CODE` | Verify exact status and restored terminal state after the scenario sends its chosen quit key or Ctrl+C. |

SEC/EDGAR chooses filing lookup inputs and expected rows. Ollama chooses replay routes, costs, endings and the screens that must show its offline marker. Both demos choose the terminal sizes and expected rendering at those sizes.

## Testing a player bundle

The `/testing` npm entry point exports `loadTestBundle(manifestPathOrFileURL)`. A demo can call `start(t)` with its Node test context to create a fresh session that is disposed after the test. The bundle exposes the usual `press` and `project` operations and a map of independently compiled Studio screens keyed by name.

- `assertFrame(session, cols, rows)` checks an exact authored viewport and returns its screen and monochrome lines. It compares those lines with the underlying cells and checks for escape characters.
- `assertStudioSnapshot(screen, name)` compares the projected ANSI with the named Studio reference. Omit the name to compare with the reference for the projected view. Each demo chooses the session steps and frames where exact equality is expected.

The shared `test/contract.mjs` also probes the opening scene at and just below the board's authored widths and heights. It checks view priority, the too-small result, and preservation of chart state and data during projection. It also checks unmapped input and independent sessions. Each demo tests its own layout cutoffs in the context of a task and owns its expected labels, values, and interaction traces.

### Checking a regenerated key binding

After a demo edits a temporary copy of its Haskell model and regenerates the bundle, its Node test calls `assertKeyRebinding(t, directory, expectations)` from `/testing`. The demo supplies a screen-name predicate, the expected screen count, the old and new hint and guide text, and an ordered trace of physical keys and expected SCXML leaves. The helper checks every selected Studio screen and the guide for both the new wording and the absence of the old wording. It runs the trace on a fresh player session and returns the final data snapshot for domain assertions.

The demo owns the source edit, compiler diagnostics and expected behavior. Common tooling #48 owns the proposed generator runner, exact output inventory, read-only drift check and explicit update mode. Common tooling #49 owns the proposed offline check that rebuilds the packaged generator and compares fresh output with the original source archive members. [Generator runner #48](https://github.com/black-belt-badger/haskell-verification-tools/issues/48) · [Source archive verification #49](https://github.com/black-belt-badger/haskell-verification-tools/issues/49)

## Generator validation and output ownership

The kit owns how a mockup bundle represents keys, events, views, slots and artifact references. The Haskell emitters serialize the consumer’s design; the player checks the emitted files together before playback. In particular, physical keys must be unique within a scene, and multiple keys may send the same event. SEC/EDGAR uses this for literal keys sent as `char` with a payload. Ollama’s stronger requirement that event names be unique per scene belongs to its replay model.

The demo generator validates its own fixture, selects a stem and writes four payloads into a caller-provided directory. Keep the short write sequences in the demos. If the names need a shared authoring API later, a pure bundle description in the kit could derive the board and chart names consistently with `manifest`. Filing field review, comparison pairs, replay text limits and per-mode shortcuts stay with their respective models. [Filing generator](https://github.com/black-belt-badger/sec-edgar-brick-demo/blob/9d5a0f169ad9a91f8ac46df763499ef747e12384/design/Generate.hs) · [Replay generator](https://github.com/black-belt-badger/ollama-brick-demo/blob/527682895c3dc508db097a5a8243cd7592222dc1/design/Generate.hs)

Common tooling #48 owns the proposed runner: fresh staging, generator failure handling, exact file inventory, read-only drift checks and installation in update mode. It can verify output files without interpreting a chart or importing the kit. [Generator runner #48](https://github.com/black-belt-badger/haskell-verification-tools/issues/48)

## Native Brick adapters

The optional `tui-mockup-kit-brick` package under `brick/` exposes
`TUI.Mockup.Brick`. The generator library at the repository root keeps its
existing dependencies. A Stack consumer of both packages pins this repository
once with `subdirs: [., brick]`. Link the native executable with `-threaded`.

The two first slices had the same Brick startup, Vty bounds query, bracketed
paste setup, resize handling, input guard, monochrome override and cleanup.
`runTerminal` owns that lifecycle. The demo supplies the minimum dimensions,
a color map, a drawing function and a pure input handler. Below the minimum,
the runner shows the resize hint and preserves the session. Ctrl+C exits with
status 130 at any size. A handler returning `Nothing` requests normal quit.
Unmodified Vty keys and bracketed paste are distinct inputs. Both apps use
the same Tokyo Night base colors and assign their own semantic roles.

| Responsibility | SEC/EDGAR | Ollama |
| --- | --- | --- |
| Minimum and larger layouts | 40×10, list and filing comparison | 40×12, conversation and replay inspector |
| Key interpretation | Browse navigation and editable Find | Typed route, review, ending and reset actions |
| Bracketed paste | Find accepts permitted form characters | Ignored throughout replay |
| Domain state and evidence | Selected filing, draft and match feedback | Reply, approval, costs and distinct endings |

The render trees, key maps and terminal comparison tests stay with their demos.
[First filing adapter](https://github.com/black-belt-badger/sec-edgar-brick-demo/blob/9d49e205202edc6ae0fc5d024c2dc52efcf4ff64/app/FilingApp.hs) · [First replay adapter](https://github.com/black-belt-badger/ollama-brick-demo/blob/fe775e18cba2fac3cffa072b30e17eacc4c9cf0c/app/ReplayApp.hs)

### Verified native consumers

Both demos pin kit commit `7021dde5b549722432a84b0e24463a9b2a2a9ade` in
Stack and npm. The filing adapter went from 121 to 91 lines and the replay
adapter from 101 to 77. The shared runner is 70 lines. Counts include module
headers and blank lines. The extraction gives both apps one implementation
of terminal setup, resize gating and exit.

| Tested consumer | Terminal comparison against the generated reference |
| --- | --- |
| [SEC/EDGAR at 575952d](https://github.com/black-belt-badger/sec-edgar-brick-demo/commit/575952d16f5b733096f0772b317dc573a3c690e9) | `node mockup/brick-traces.mjs` passed all six filing scenarios at 40×10, 80×16 and 132×15. Paste filtered correctly in Find and resizing preserved the draft. |
| [Ollama at ff9d71e](https://github.com/black-belt-badger/ollama-brick-demo/commit/ff9d71e9c3402db815bf204d55c2f3373322035d) | `node mockup/brick-replay.mjs` passed all nine route/ending combinations at 40×12, 80×16 and 132×20. Paste was ignored and resizing preserved the paused replay. |

Both terminal comparisons passed again with `NO_COLOR=1`. Captured initial
frames had styled cells in color mode and plain cells in monochrome. The
tests also exercised normal quit and terminal restoration on Ctrl+C. Each
demo passed `bash ci/verify.sh`, `npm --prefix mockup test` and cross-demo
playback with its pinned kit installation. Both regenerated their four
artifacts byte for byte. `stack test` in the kit built the optional package
and passed the emitter suite.

## Comparing native Brick to a generated bundle

Both demo scripts used the same private tmux socket, Stack executable lookup,
TTY settings check, frame polling and SCXML session lifecycle. The npm export
`@black-belt-badger/tui-mockup-kit/testing/brick` now provides `createBrickRunner`.
Pass the checkout root, executable name and argument array. The default reference
is `docs/generated/bindings.json`. The returned function takes a width, a height
and a scenario callback. Each scenario gets a fresh terminal and reference session,
and both are cleaned up when it returns or throws.

Use `press(key)` to send one physical key to Brick and advance the reference.
`referenceLines()` projects the current reference at the current terminal size.
Use `waitFor(check, description)` to retry a local frame assertion until it passes.
For terminal-only probes, `sendKey`, bracketed `paste` and `resize` leave the
SCXML session untouched. `waitForExit(code, description)` also checks that the
program restored the terminal settings. Each demo owns its viewport sizes, key
sequences and evidence. Filing checks the accession, draft and document fields.
Replay compares visible phrases and itemized costs and checks the ending reached.

Both demos verified this API at kit commit `b40d28ed6c94613c47485731fedc9d01a746d56b`.
The [filing suite](https://github.com/black-belt-badger/sec-edgar-brick-demo/blob/f2e38002adda3e11503b405175cdcd04701ad0d3/mockup/brick-traces.mjs)
passed its six archived traces at 40×10, 80×16 and 132×15. The
[replay suite](https://github.com/black-belt-badger/ollama-brick-demo/blob/d0cf7a623ad1ce9aa1158d778c0e0abe6f26fb05/mockup/brick-replay.mjs)
passed all nine route/ending combinations at 40×12, 80×16 and 132×20.
Both passed in color and with `NO_COLOR=1`, including their native-only paste,
resize and interrupt probes. An intentional frame assertion failure retained
the assertion cause and captured frame, cleaned up the temporary directory
and allowed a fresh session to start and exit normally.

## Pure Haskell reducer tests

Keep the pure test helpers in each demo. Both suites already use
`Control.Monad.foldM` to thread state through inputs and `forM_` to visit
cases. The remaining work is deciding what each transition proves.

| Test decision | SEC/EDGAR | Ollama |
| --- | --- | --- |
| Source of expectations | An independent JSON trace supplies the physical key, expected leaf and optional draft at every step. Each named trace starts from the initial browser. | Typed keys drive a Haskell scenario. Each route starts fresh, then carries attempts and the ordered list of distinct endings across resets. |
| Step and quit | `press :: Browser -> String -> Browser`. Quit produces an observable `Closed` state. Find and quit steps also check that the previous filing stays selected. | `press :: Key -> Replay -> Maybe Replay`. The local `step` fails on unexpected quit. A separate assertion requires `Nothing` on an explicit result-page quit. |
| Observations | `checkStep` projects the browser into leaf, draft and selected filing. Separate checks cover Browse paste, accepted Find characters and the 20-character limit. | `check` opens the typed scene and compares route, page, reply, attempt count and endings. The scenario decides when review, ignored keys and reset must preserve those values. |

A shared trace runner would still need both decoders or scenario builders,
both quit conventions and both sets of observations. An equality wrapper
would save only the comparison and would still need local failure context.
Keep the kit’s emitter equality helper private as well. A future shared test
would belong here if multiple consumers had to satisfy the same observable
transition invariant with the same expectations.

**Verification.** Both demos passed `bash ci/verify.sh`, including all 54
steps of the six filing traces and 12 replay attempts (three endings and a
repeat of Complete on each route). The kit passed `stack test`. In temporary
copies, an incorrect filing expectation identified the trace, failing key and
browser state. An incorrect completed reply identified the route and the
expected and actual replay observations. [Tested filing suite](https://github.com/black-belt-badger/sec-edgar-brick-demo/blob/f2e38002adda3e11503b405175cdcd04701ad0d3/test/Traces.hs) · [Tested replay suite](https://github.com/black-belt-badger/ollama-brick-demo/blob/d0cf7a623ad1ce9aa1158d778c0e0abe6f26fb05/test/Routes.hs)

## Applying typed bindings in a native reducer

Both reducers select a binding list for the current state and take the first
matching action in declaration order. `TUI.Mockup.Binding.lookupBinding`
captures that operation. Its predicate lets the caller choose how to match
keys. The `Maybe action` result preserves the action type of the input list,
including a demo’s GADT mode index.

| Reducer | How it matches a binding | What the demo does with the result |
| --- | --- | --- |
| SEC/EDGAR | Browse searches the keys enabled for the selected row. Find searches its explicit keys by physical name and excludes the `FormText` placeholder. | Browse applies navigation or quit. Find handles submit, erase and cancel, then uses its single-character fallback on unmatched input. Paste uses the local form-character filter and length limit. |
| Ollama | A typed scene supplies the route and page. Replay compares the incoming `Key` by equality against that page’s bindings. | An unbound key preserves the session. A bound action selects a destination or quits. Entering Pause counts an attempt and reaching a result records a distinct ending. |

This is a binding-list operation. Its `Nothing` means that no key matched.
Ollama’s outer `Maybe Replay` separately represents whether the session
continues. Filing represents quit in the browser state as `Closed`.

**Verified consumers.** The kit tests cover overlapping matches, skipping a
nonmatching binding, and an unbound key. Both demos pin kit revision
`b9624a18b18f6ca3f2fe2a6e24b1cdf166b8c64b`. Their pure suites passed all
54 filing steps and 12 replay attempts. In the native terminal, all six filing
scenarios and all nine route/ending combinations matched the generated player at
three sizes in color and monochrome. The four artifacts in each demo regenerated
byte for byte. [Filing reducer](https://github.com/black-belt-badger/sec-edgar-brick-demo/blob/b9d99d896bee5fc0e1c4d8625433373feee4c373/app/Browser.hs) · [Replay reducer](https://github.com/black-belt-badger/ollama-brick-demo/blob/b944ea044b99bdc653dbd0dd13dec4530c5183ce/app/Replay.hs)

## From Vty input to a physical key

The optional Brick package exposes `decodeVtyKey :: V.Key -> Maybe PhysicalKey`
for adapters receiving an unmodified `KeyPress`. Both demos use the existing
binding vocabulary before looking up a typed action.

| Vty input | Decoder result | Filing | Replay |
| --- | --- | --- | --- |
| `KChar c` except Tab | `Literal c`, preserving case | Browse shortcut or Find character, subject to the local input filter | Candidate `Letter c` for the active page |
| `KChar '\t'` | `Named "Tab"` | Unbound in Browse and Find | Route switch in Draft |
| Enter and Escape | `Named "Enter"`, `Named "Esc"` | Find submission, cancellation or Browse quit according to mode | Page-specific approval, ending, back or reset |
| Up, Down, Home, End and Backspace | Corresponding named key | Row navigation or field erasure where enabled | Ignored |
| Other special keys, including BackTab | `Nothing` | Ignored | Ignored |

The runner handles resize and Ctrl+C before key dispatch, suppresses ordinary
input below the minimum size, ignores other modified keys, and delivers paste
as a separate input. `FormText` exists only in binding tables. Filing applies
its own paste filter and replay ignores paste. Callers with a different key
vocabulary can still use the raw Vty key from `KeyPress`.

Both demos pin the decoder at `4c6e73dfd3a37134e71ccf23f7fc35e33bbba227`.
The kit tests exercise the mapping directly, including case, Unicode and
unsupported keys. The six filing scenarios and nine replay route/ending
combinations matched the generated player at three terminal sizes, in color
and monochrome. All four artifacts in each demo regenerated byte for byte.
[Filing adapter](https://github.com/black-belt-badger/sec-edgar-brick-demo/blob/973e0556a23f72646c9934798ccc5a34b8258a44/app/FilingApp.hs) · [Replay adapter](https://github.com/black-belt-badger/ollama-brick-demo/blob/6fbddd86289bda7b82ac0c8b304116ce75d9dada/app/ReplayApp.hs)

## Bracketed paste from the terminal to the app

| Boundary | What happens | Where to check it |
| --- | --- | --- |
| JavaScript terminal driver | Enables bracketed paste, tracks readline’s start/end markers and captures the paste flag before queueing each input. While inside the brackets it discards modified and named control keys, including Ctrl+C. Input below the minimum size is ignored. Exit disables bracketed paste. | [Terminal driver](player/terminal.mjs) and the demos’ real-terminal tests |
| Manifest dispatcher | In an `ignore` scene, paste sends no event. In a `text` scene each printable ASCII character goes to the payload-bearing `text` fallback, even when that character has an exact shortcut. The terminal waits for each event to settle before the next dispatch. | [Shared contract suite](test/contract.mjs) exercises both policies with identical bindings and a synthetic chart |
| Native Brick runner | Enables Vty bracketed-paste mode. At a usable size one `EvPaste bytes` reaches the callback as one `Paste bytes`. The runner preserves the bytes. A pasted interrupt byte is data. An ordinary Ctrl+C key still exits. | Run `bash brick/test/paste.sh` from the kit checkout. A neutral callback records the payload, call count and next real key. The probe also pastes below the minimum size. |

The player contract concerns printable input and scene dispatch. Brick’s contract
concerns delivery of the original bytes. SEC/EDGAR owns the form alphabet, the
draft limit, the effect of editing after a miss and the selected filing. Ollama
owns the decision to ignore paste in every scene, including Pause where typed
`x` drops the connection. Those outcomes are checked in the demos. Both paths
rely on the terminal to mark a paste; ordinary unmarked typing follows the key
bindings.

Both demos verified kit revision `e981da42e769e226e9c8b5475718761ef61f322b`.
The shared player suite passed with the archived and generated filing bundles
and the generated replay bundle. Both demos passed `bash ci/verify.sh`, the
generated-player tmux scenarios and the native scenarios at all three sizes.
[Filing paste checks](https://github.com/black-belt-badger/sec-edgar-brick-demo/blob/359c1068679f5c7db73a8ac0cfac130506439fff/docs/binding-manifest.md#paste-in-browse-and-find) · [Replay paste checks](https://github.com/black-belt-badger/ollama-brick-demo/blob/6cdf71eb92a7e0b7bbf5b4cdb610595382d38e8a/docs/binding-manifest.md#paste-throughout-replay)

## Resizing below the minimum

The player derives a common minimum from the smallest authored viewport in every scene.
On a terminal resize it clears and redraws using the current SCXML session.
`project` chooses the first view that fits both dimensions and returns `null`
when none fits. The terminal then draws the resize and interrupt hints, clipped
to the available cells. It checks `fitsPreview` when input arrives, before
queueing an ordinary key or pasted character. Direct calls to `press` have no
terminal dimensions. [Player](player/preview.mjs) · [Terminal driver](player/terminal.mjs)

Brick reads the display bounds at startup. An `EvResize` updates only the stored
bounds. The runner uses the same inclusive `fits` predicate for drawing and
input. Below either limit it draws the hint and skips the app callback for
ordinary keys and paste. Ctrl+C is handled before this guard. At the exact
minimum, both runners draw the existing session and accept the next key.
[Brick runner](brick/src/TUI/Mockup/Brick.hs)

The [player contract suite](test/contract.mjs) compares the input threshold
with projection at the viewport boundaries. The [tmux checks](test/tmux.sh)
start with a settled frame at the exact minimum, take away one column and
then one row in separate round trips, send keys and paste at each warning,
and compare the complete restored frame. The demos supply input meaningful
on their current screen. They also launch the player undersized and check
Ctrl+C, status 130 and tty restoration. The [neutral Brick probe](brick/test/paste.sh)
runs the same round trips with observable key and paste callbacks. Native demo
traces use [`checkResizeRecovery`](test/brick.mjs) with the reference bundle’s
minimum. Each demo supplies its keys, pasted text and recovered-screen check.
The helper sends suppressed input only to the native terminal and leaves the
reference session on the active scene.

Find's query and selected filing belong in the filing tests. The paused route,
partial reply, ending progress and next user-selected ending belong in the
replay tests. Neither reducer receives a resize action.

Both demos verified this contract with kit revision `f1ed3f9e1baa3d1e4ce82a14c38f0e0450dbe249`.
Local CI regenerated all four artifacts byte for byte in each demo. The
generated-player tmux runs and all six filing and nine native replay scenarios
passed in color and monochrome. [Filing recovery](https://github.com/black-belt-badger/sec-edgar-brick-demo/blob/f8a696d872c5c3af951129aece89951c1de75e35/docs/binding-manifest.md#resizing-with-a-find-draft) · [Replay recovery](https://github.com/black-belt-badger/ollama-brick-demo/blob/21d0e929d4d92fab867573646a60193b542470b1/docs/binding-manifest.md#resizing-a-paused-replay)

## Normal quit and Ctrl+C

| Exit | Common player | Brick runner | Process status |
| --- | --- | --- | --- |
| Normal quit | The scene binds a key to an event. After dispatch settles, reaching the chart’s top-level final state gives the session status `done` and the driver calls `close()`. | An application callback returns `Nothing`. The runner calls `halt`, Brick/Vty shuts down, and `runTerminal` returns to the executable. | 0 in both demos |
| Ctrl+C key | Outside bracketed paste the driver intercepts Ctrl+C before the size check and calls `close(130)`. | The runner intercepts the Vty Ctrl+C key before checking size or calling the reducer. It records the interrupt, halts, then exits with 130 after `defaultMain` returns. | 130, including below the minimum |

The player’s close handler runs once. It stops pending redraws, detaches
keyboard and resize listeners, restores raw mode, resets styling, disables
bracketed paste, shows the cursor, leaves the alternate screen and disposes
the SCXML session. Pasted Ctrl+C remains paste input in both runners.
[Player driver](player/terminal.mjs) · [Brick runner](brick/src/TUI/Mockup/Brick.hs)

The [shared tty probe](test/tty-run.sh) runs either executable inside a private
tmux pane. It records the child’s actual exit status and compares `stty -g`
before and after. Separately it compares tmux’s screen-buffer and cursor flags,
and the bytes received by a plain shell read from a bracket-aware tmux paste.
The tests start from a fresh pane. This exercises the return to a shell with
ordinary tty settings. The parent stays alive so tmux cannot hide a cleanup
failure by destroying the pane.

Use `terminal_wait_for_exit CODE` in shell scenarios and `waitForExit(code,
description)` in native traces. The [kit player test](test/contract.mjs) binds
`!` to completion in a synthetic chart. The [neutral Brick probe](brick/test/paste.sh)
checks a callback-requested quit and physical Ctrl+C at usable and undersized
bounds. Each demo owns which keys quit in which scenes and which keys edit,
cancel, go back or choose an ending.

Both demos verified kit revision `d4a2288c28020c07b56f4d01985ff9046a3f3bba`.
Their local CI and generated-player terminal suites passed. In Brick all six
filing scenarios and nine route/ending combinations passed at three sizes in
color and monochrome. The exit probe also detected deliberately disabled echo,
a hidden cursor and enabled bracketed paste in separate disposable tmux panes.
[Filing quit checks](https://github.com/black-belt-badger/sec-edgar-brick-demo/blob/39a9f35ea3ad2a3f59ea3936599a95fae9474896/docs/binding-manifest.md#quitting-browse-and-find) · [Replay quit checks](https://github.com/black-belt-badger/ollama-brick-demo/blob/b8bda3e4fcf76d4d5f91122c5bd7e4074bef1e8a/docs/binding-manifest.md#quitting-the-replay)

## Startup and the first frame

| Stage | Generated player | Native Brick runner |
| --- | --- | --- |
| Before taking the tty | `./play` selects the bundle and handles help and setup errors. The player reads the manifest, compiles the chart, starts a temporary session and validates the bindings and views. `--check` exits here with status 0 for a valid bundle, including with redirected streams. | Each demo handles its overview, help and argument errors. Its interactive option calls `runTerminal`, which checks stdin, stdout and `TERM` before invoking Vty. |
| Taking ownership | With two ttys and `TERM` other than `dumb`, the player starts the live SCXML session, installs cleanup and input handlers, enables raw input, enters the alternate screen, hides the cursor, enables bracketed paste and draws at the current dimensions. | Brick creates a Vty handle. In `appStartEvent` the runner reads the actual display bounds and enables bracketed paste. The first draw receives the demo’s initial state and uses the configured monochrome or color attributes. |
| Failure | Invalid bundles, redirected interactive input or output, and `TERM=dumb` exit 1 before takeover. A first-frame exception uses the driver's error exit, restores the shell and exits 1. | The same tty preflight rejects unsupported interactive launches with status 1. The kit shuts down an acquired handle if its startup hook throws. Brick 2.9 shuts down the Vty context when the render loop throws, including an exception in the first draw. |

The old native runner could wait for input with redirected stdout or a dumb
terminal. The shared preflight prevents both cases. An undersized **interactive**
terminal is a successful startup in either runner. The first frame displays the
resize prompt, and the domain session is already initialized.
[Player launcher](cli/play) · [Player driver](player/terminal.mjs) · [Brick runner](brick/src/TUI/Mockup/Brick.hs) · [Brick 2.9 lifecycle](https://github.com/jtdaugherty/brick/blob/2.9/src/Brick/Main.hs)

The kit tests terminal eligibility, takeover modes, preflight errors and
restoration after an injected first-frame failure. From a configured demo,
run `bash mockup/node_modules/@black-belt-badger/tui-mockup-kit/test/player-startup.sh`.
From the kit, run `bash brick/test/paste.sh` for the neutral native probe.
These checks use private tmux panes with a connected tty. Failures inside a
platform backend before it returns a Vty handle are backend-specific.
Each demo owns its native launch option, initial selection or route, fixture
labels and first-frame assertions.

Both demos verified kit revision `bd2e66e9aafc9ada47c3aaccacbdcaab84e0d20a`.
Local CI regenerated all four artifacts byte for byte. The generated-player
terminal tests and the six native filing scenarios and nine replay route/ending
combinations passed in color and monochrome. [Filing startup](https://github.com/black-belt-badger/sec-edgar-brick-demo/blob/25c952f362a7bfe712dc383e2d9eb44fd7416134/docs/binding-manifest.md#starting-the-filing-browser) · [Replay startup](https://github.com/black-belt-badger/ollama-brick-demo/blob/c6644edc0ae547bae157f50d6c597ed524f5cad6/docs/binding-manifest.md#starting-the-offline-replay)

## Input and redraw failures after startup

| Failure after a working frame | Generated player | Native Brick runner |
| --- | --- | --- |
| Input handler throws | The keypress listener catches synchronous decoding errors. Dispatch through `press` runs on a promise queue. A thrown exception or rejected dispatch reaches `close(1, error)`. | A thrown `onInput` exception unwinds Brick’s event loop. Brick 2.9 shuts down the Vty context and rethrows. An uncaught exception in either demo exits with status 1. |
| A later view fails to draw | A key schedules a coalesced redraw. A resize calls the same draw function immediately. Projection, rendering and synchronous frame writes share its error handler. | A key can install a state that fails on the next draw, or a resize can select a view that fails. Both draws run inside Brick’s event-loop exception handler. |

The player’s close guard cancels the scheduled draw and prevents queued input
from dispatching after closure. It restores the tty, releases the SCXML session,
prints the error to stderr and sets exit status 1. A chart action can instead
raise the SCXML platform event `error.execution` internally. The contract test
exercises a bad assignment that settles, retains the previous field value and
accepts the next key. [Player](player/terminal.mjs) · [Player contracts](test/contract.mjs) · [Brick 2.9 event loop](https://github.com/jtdaugherty/brick/blob/2.9/src/Brick/Main.hs)

The kit owns the [player fault fixtures](test/runtime) and the [Brick callback
probe](brick/test/PasteProbe.hs). Each terminal case waits for takeover, sends
a successful key, observes its new frame and only then triggers the fault.
The resize cases first render the updated state successfully at the smaller
width. Each fatal case checks stderr, status 1, equal before/after `stty -g`,
screen buffer, cursor visibility and bracketed paste. These checks use a
connected tmux pane whose output still accepts cleanup sequences. Physical
terminal loss is outside this test. [Player terminal suite](test/player-runtime.sh) · [Native terminal suite](brick/test/paste.sh)

From a configured demo, run
`bash mockup/node_modules/@black-belt-badger/tui-mockup-kit/test/player-runtime.sh`.
From the kit, run `bash brick/test/paste.sh`. The filing demo owns the Find
miss and subsequent edit or cancel. The replay demo owns Stopped, Incomplete,
their usage evidence and reset. Those are ordinary interactive states.

Both demos verified kit revision `4e5cdecd4ffa869c5d84ecc5e2e4207171f9672c`.
All four player and three native fatal probes passed. Local CI regenerated
the four artifacts byte for byte in each demo. The six filing and nine replay
route/ending scenarios passed in Brick at three sizes, in color and monochrome.
[Filing miss](https://github.com/black-belt-badger/sec-edgar-brick-demo/blob/9406cb9fc6f9496a43e8ed32724015f9376bf68a/docs/binding-manifest.md#find-misses-and-runtime-exceptions) · [Incomplete replay](https://github.com/black-belt-badger/ollama-brick-demo/blob/1a1484d297a456df7e0066927a67de8e6497e316/docs/binding-manifest.md#incomplete-replay-and-runtime-exceptions)

## EOF, SIGHUP and SIGTERM after takeover

A supervisor can signal a process while its terminal still works. Closing the
last PTY master is different: the slave loses its peer, the kernel can send the
foreground group SIGHUP and SIGCONT, and input can end before a signal handler
runs. These are the observed outcomes on Linux after a first frame and a key.

| Trigger | Common player | Brick runner | Observable restoration |
|---|---|---|---|
| SIGHUP with a live tty | Exits 129 | Exits 129 | Original termios, main screen, visible cursor and ordinary paste |
| SIGTERM with a live tty | Exits 143 | Exits 143 | Same four checks |
| Zero-byte read on a live tty | stdin ends, exits 0 | Vty emits no EOF event. A subsequent key works and ordinary quit exits 0 | The tty remains available for restoration on exit |
| Only the input PTY master closes, no signal | Exits 129 | Exits 129 | The surviving output receives the screen, cursor and paste resets. The vanished input cannot be restored |
| Only the output PTY master closes | Exits 129 | Exits 129 | The surviving input regains its exact original termios. The disconnected display cannot receive resets |
| Both separate PTY masters close | Exits 129 | Exits 129 | Independent stderr and the parent wait status survive. Neither tty is available for a post-exit restoration check |
| Shared input/output master closes | Exits 129 | Exits 129 | An independent parent can verify the exit. There is no surviving display or termios snapshot |

Ctrl+D during raw input is a byte. To exercise a genuine zero-byte read while
keeping the terminal attached, the test supervisor enables canonical input and
sends VEOF on an empty line. For physical disconnect it closes the actual
master, both with and without a controlling terminal. It checks the child's
wait status directly and bounds the wait.

The player handles signals and stream end in its existing close path. A fresh
`isatty` check distinguishes an attached EOF from a disconnected input descriptor.
The POSIX Brick runner sends signals and terminal hangups into Brick's event channel.
A blocking `poll` watches hangup without reading keys, and a pipe wakes it on
ordinary exit. Vty 6.4 shuts down input before releasing output. If restoring a
disconnected input fails, the runner releases a surviving display separately.
The Linux runner also handles a late Vty resume callback on a disconnected
input. The POSIX signal path has no Windows counterpart in this suite.
[Player](player/terminal.mjs) · [Brick lifetime](brick/src/TUI/Mockup/Brick/Lifetime.hs)

The kit owns the [Linux PTY fixture](test/terminal-loss.rb) and the [attached
tmux check](test/tmux.sh). Run `bash test/player-runtime.sh` with the player's
dependencies installed and `bash brick/test/paste.sh` for the native probe.
The Linux fixture uses Ruby's standard library, `stty` and `/proc`.
tmux checks emulator state and pastes into the returned shell. The split-PTY
fixture checks the reset bytes on the output wire. Filing selection, Find
drafts, replay routes and endings remain in their demo suites. Neither demo
defines an application action for terminal loss.

Both demos pin kit `b77d4a4c2db93de774e3359473cc75c32cf9a2a8` for Stack
and npm. Their local CI rebuilt all four generated artifacts byte-for-byte.
Both launchers and both native executables passed the attached signal checks.
The six filing scenarios and nine replay route/ending combinations passed
against the generated reference at three sizes in color and monochrome.
[SEC/EDGAR verification](https://github.com/black-belt-badger/sec-edgar-brick-demo/blob/e159b31d905420353918bfbbb77fc601f6e4cb19/docs/binding-manifest.md#losing-the-terminal) · [Ollama verification](https://github.com/black-belt-badger/ollama-brick-demo/blob/8daa5191540e6b252004633e8ade64011a990f00/docs/binding-manifest.md#losing-the-terminal)

### Output-only disconnect after takeover

A Linux supervisor put stdin and stdout on separate PTYs and captured stderr
in a file. It closed only the output master after observing a rendered key.
With kit `e8dac97`, both runners sat idle for the two-second observation
window with stdin still in raw mode. When a redraw followed disconnect,
`strace` showed Node’s terminal write and Vty’s `fdWriteBuf` fail with
`EIO`. Both processes restored stdin on exit, printed the write error and
exited 1. Node classified the output error using stdin’s tty status. Brick’s
watcher polled stdin and its cancellation pipe, so it missed stdout hangup.

On Linux the player now checks stdout every 250 ms, without writing a frame.
Its stdout error listener checks the output descriptor and gives a write
`EIO` the same short confirmation window used for reads. The POSIX Brick
watcher includes stdout in its blocking poll. On Linux the runner records
which endpoint owns the controlling PTY so teardown can account for the
kernel SIGHUP even when the other endpoint closes first.
Vty can reach a failed redraw or display release before the watcher’s event
is handled. The runner accepts `fdWriteBuf` / `EIO` from these Vty operations
only when stdout reports `POLLHUP`. The normal input cleanup still runs.

Run `bash test/player-runtime.sh` with the player's dependencies installed
and `bash brick/test/paste.sh`. Both suites exercise idle output loss with
and without a controlling terminal. A pipe also lets the supervisor pause a
redraw at the write boundary, close the real output master, then release the
writer. The live control injects a single write error at the same boundary
while leaving the display connected. Each case checks the raw parent wait
status and compares `stty -g` before takeover and after exit, starting with
echo disabled. Disconnect expects a normal 129 and empty stderr. The live
control expects exit 1, the original diagnostic, and display resets.
[Split-PTY supervisor](test/terminal-loss.rb) · [Player](player/terminal.mjs) · [Brick lifetime](brick/src/TUI/Mockup/Brick/Lifetime.hs)

On Linux 6.12, each runner passed 25 repetitions of each of the three
disconnect cases and 25 attached-display controls. All 150 disconnects gave
the parent raw wait status 33024, empty stderr and restored input termios.
SEC/EDGAR `c783c2b` and Ollama `8160273` used the preceding kit revision
`e8dac97` when these shared probes ran.

### Closing both separate PTYs

On Linux 6.12, the supervisor drove a real key through the common player and
the Brick probe, waited for the updated frame, then closed both masters. It
ran each close pattern with no controlling tty, with stdin controlling, and
with stdout controlling. The ordered cases close the masters back-to-back.
For concurrent closure two worker processes each own one final master
reference. A single pipe barrier releases both, leaving the order to the kernel.

| Check | Common player | Brick runner |
|---|---:|---:|
| Input first, across the three controlling-tty configurations | 120/120 | 120/120 |
| Output first, across the same configurations | 120/120 | 120/120 |
| Concurrent close, across the same configurations | 120/120 | 120/120 |
| Second close during cleanup of the surviving endpoint, both directions | 50/50 | 50/50 |
| Controlling endpoint closes second during cleanup with inherited SIGHUP blocked | — | 50/50 |

Every pass required a child exit within eight seconds and a parent wait status
of `WIFEXITED` with code 129. Ordinary probes required empty stderr. In the
blocked-signal probe the caller writes one marker to independent stderr after
checking its restored signal disposition and unblocking SIGHUP. Once both masters
have closed, neither a termios snapshot nor display reset bytes can be verified.

Two timing windows mattered. With kit `f8190e3`, Vty could fail to restore
the lost input, select the still-live output for cleanup, then get
`fdWriteBuf` / `EIO` when the output closed. The syscall trace showed both
reset writes failing and `exit_group(1)`. The fallback now guards each write
with the same stdout `POLLHUP` check as a redraw. In the other failure, the
non-controlling master woke the watcher and the controlling master closed
during cleanup. Unmasking the pending kernel SIGHUP in the caller killed the
old probe. Brick now checks the controlling descriptor at teardown and, on
confirmed hangup, allows SIGHUP delivery on a bound OS thread before restoring
the caller’s mask and disposition. The fixed trace ends with the caller’s
marker and a normal exit of 129.

The JavaScript player already handled these interleavings. In an input-first
trace both terminal checks failed with `EIO` and the parent observed 129.
To reproduce the cleanup windows, the test pauses the real display reset
write or input-mode restore, closes the remaining master, and releases the
operation. Run `bash test/player-runtime.sh` with player dependencies installed
and `bash brick/test/paste.sh`. At verification time, SEC/EDGAR `dd682c5`
and Ollama `c649e30` both pinned kit `f8190e3`.
[Shared PTY tests](test/terminal-loss.rb) · [Brick teardown](brick/src/TUI/Mockup/Brick/Lifetime.hs) · [Player teardown](player/terminal.mjs)

### Controlling stdout closes after Brick teardown

With kit `c51473e`, closing stdin and then controlling stdout back-to-back
killed the kit probe with SIGHUP in 3 of 1,500 launches on Linux 6.12.
The other 1,497 exited normally with 129. A syscall trace with the second
close held until caller cleanup showed the final poll of stdout
returning zero. Brick then restored `SIG_DFL`, the parent closed the stdout master,
and the kernel delivered SIGHUP (`SI_KERNEL`). The parent recorded
`WIFSIGNALED` and signal 1. Waiting for an already-pending SIGHUP cannot
cover a master that is still open.

For executables, `runTerminal` now changes an inherited default SIGHUP
disposition directly from its handler to `SIG_IGN` when unwinding exit 129
after a confirmed peer hangup with the session leader's controlling PTY
still live. This also covers a controlling stdin and a disconnected stdout.
The disposition lasts through process exit, including caller finalizers.
An existing custom handler is restored. Callers that catch `ExitCode` and
continue should use `runTerminalSession` to restore their signal policy on
every path. Both entry points perform the same terminal cleanup.

Run `bash brick/test/paste.sh` on Linux. After a rendered keypress the supervisor
closes the non-controlling master. The caller signals from its `finally` over a
separate socket and waits there while the supervisor closes the controlling
master. This works in either order, including when stdout is already gone.
Each case requires a completion marker on independent stderr and a parent
wait status of `WIFEXITED` with code 129 within eight seconds. Both orders
also run with a custom SIGHUP handler and with a scoped session.
[Regression supervisor](test/terminal-loss.rb) · [Native probe](brick/test/PasteProbe.hs)

The fixed probe passed 1,500/1,500 back-to-back closes and 100/100 forced late
closes. Temporary builds of SEC/EDGAR `9737ff5` in Find and Ollama `9e8cbc0`
in paused Local replay each passed 500/500 back-to-back closes against this
kit source. Their checked-in dependency pins at verification were `c51473e`.

The reverse regression passed 100/100 forced stdout-first disconnects with
stdin controlling on Linux 6.12. A traced run ended with `exit_group(129)`.
In a temporary build with only the controlling-stdin safeguard disabled, the
same test observed `WIFSIGNALED` and SIGHUP. The existing runner handles both
directions. [Reverse regression #35](https://github.com/black-belt-badger/tui-mockup-kit/issues/35)

### Inherited SIGHUP on Brick disconnect

On Linux, both `runTerminal` and `runTerminalSession` preserve the caller
thread's signal mask. The controlling PTY can close first, while Brick owns
the signal handler, or second, during caller cleanup. The table gives the
SIGHUP disposition observed in the caller's `finally` for either choice of
controlling endpoint (stdin or stdout).

| Inherited SIGHUP | Controlling PTY closes first, either runner | Controlling PTY closes second, executable | Controlling PTY closes second, scoped session |
|---|---|---|---|
| Blocked, default | Default | Ignore | Default |
| Unblocked, ignored | Ignore | Ignore | Ignore |
| Blocked and ignored | Ignore | Ignore | Ignore |

When the controlling PTY closes first, Brick lets its handler receive the
kernel HUP before restoring the caller's policy. When it closes second in a
scoped session with SIGHUP blocked and default, the signal is pending for the
caller. These trials left it blocked through process exit. Unblocking it
under the default disposition would terminate the process by signal.

In `63dd7a9`, the Haskell handler table could report Default for an ignore
disposition inherited across exec. Scoped cleanup then restored the default,
and the late controlling close killed the probe in both orders when SIGHUP
was unblocked. Brick now reads the native disposition with `sigaction`
before installing its handler and preserves the inherited ignore on cleanup.

Run `bash brick/test/paste.sh` on Linux with GNU coreutils. The test sets the
policy before exec, drives a key through Brick and closes two real PTY masters.
A separate socket lets the supervisor inspect the caller's kernel mask,
disposition and pending HUP before takeover, during cleanup and after the
second close. All 24 combinations passed 20 repetitions each on Linux 6.12,
with normal exit 129 within eight seconds. At verification the SEC/EDGAR
and Ollama checkouts pinned kit `63dd7a9`.
[Supervisor](test/terminal-loss.rb) · [Brick signal lifetime](brick/src/TUI/Mockup/Brick/Lifetime.hs)

### Caller-installed Haskell SIGHUP handler

With a Haskell `Catch` callback installed before takeover, both
`runTerminalSession` and `runTerminal` restore that callback and the calling
thread's original signal mask **before the caller's outer `finally` begins**.
The kernel sends SIGHUP when the controlling PTY's master closes. Either
stdin or stdout can be the controlling terminal in this test.

| Which master closes first? | Who handles the kernel SIGHUP? | What the caller observes |
|---|---|---|
| Controlling PTY | Brick, before unwinding exit 129 | No pending HUP at entry to `finally`. A fresh HUP sent there reaches the original callback. |
| Other PTY | Caller, when the controlling master closes in `finally` | With HUP unblocked, the callback runs. With HUP blocked, HUP is pending until the caller unblocks it, then the callback runs. |

For a controlling-first close, Brick temporarily unblocks SIGHUP on a bound
thread while it waits for its own handler to acknowledge delivery. It restores
that thread's mask before reinstalling the previous handler. For a peer-first
close, the PTY watcher initiates exit 129 and Brick reinstalls the custom
handler while the controlling terminal is still live.

Run `bash brick/test/paste.sh` on Linux. The probe installs its callback
after exec. The supervisor compares the full kernel mask before takeover,
on entry to caller cleanup and after the second close. SIGUSR2 is blocked
throughout so that the comparison also covers an unrelated signal. A marker
from the original callback verifies its identity and single delivery. The
parent requires a normal exit of 129 within eight seconds. On Linux 6.12.122,
all 16 combinations passed 20 repetitions each (320 normal exits).

At verification, SEC/EDGAR `319dfdd` and Ollama `108da88` both pinned
kit `ea7f8b9`. [PTY supervisor](test/terminal-loss.rb) · [Haskell caller](brick/test/PasteProbe.hs)

### One-shot SIGHUP with CatchOnce

Both `runTerminalSession` and `runTerminal` restore a caller-installed
`CatchOnce` and the caller thread's full signal mask by the time the caller's
outer `finally` begins. The controlling terminal can be stdin or stdout.

| First PTY to close | What uses the caller's one delivery? |
|---|---|
| Controlling PTY | Brick handles the kernel HUP. The caller enters cleanup with its handler still armed and no HUP pending. A fresh HUP in cleanup invokes the callback once. |
| Other PTY | The controlling master closes during caller cleanup. That kernel HUP invokes the callback once. With HUP blocked, it stays pending until the caller unblocks it. |

After the callback acknowledged delivery, the parent observed the default
SIGHUP disposition, the original mask and no pending HUP. On Linux 6.12.122,
all 320 disconnect trials exited normally with 129 within the eight-second
wait deadline. This covers both runners, both controlling endpoints, both
close orders and both starting HUP masks, repeated 20 times.

In 80 separate scoped-runner controls, the supervisor sent a second unblocked
SIGHUP after observing the reset to default. Each child then died by SIGHUP
with exactly one callback marker. Checking the raw parent wait status matters
because shells can report 129 for both outcomes.

Run `bash brick/test/paste.sh` on Linux. SEC/EDGAR `33c1681` and Ollama
`d5db5bd` pinned kit `bd38204` at verification.
[Haskell caller](brick/test/PasteProbe.hs) · [PTY assertions](test/terminal-loss.rb)

### CatchInfo and the source of SIGHUP

`runTerminalSession` restores the caller's `CatchInfo` callback and thread
signal mask by the time the caller's outer `finally` begins. The executable
runner `runTerminal` showed the same behavior. With GHC 9.10.3 and
`unix-2.8.7.0`, the callback cannot distinguish a controlling-PTY hangup
from a supervisor's `kill(pid, SIGHUP)` using `SignalInfo` alone.

| Delivery to the restored callback | Linux signal trace | Fields received by Haskell |
|---|---|---|
| Controlling master closed in caller cleanup | `si_code=SI_KERNEL` | `siginfoSignal=1`, `siginfoError=0`, `siginfoSpecific=NoSignalSpecificInfo` |
| Supervisor sent SIGHUP in caller cleanup | `si_code=SI_USER`, supervisor PID and UID | Same three values |

The native `siginfo_t` carries `si_code`. This version of the Haskell
`SignalInfo` type exposes the signal number, errno and signal-specific data.
Its PID and UID accessors belong to `SigChldInfo`. For SIGHUP the handler
receives `NoSignalSpecificInfo`.

When the controlling PTY closed first, Brick consumed its kernel HUP. The
restored callback then received two user-sent HUPs. When the peer closed
first, the same restored callback received the late kernel HUP, acknowledged
it, and then received a user-sent HUP. Waiting for the acknowledgement keeps
the two ordinary signals from coalescing. With HUP initially blocked, the
caller unblocked it for delivery and reinstated its original mask.

Run `bash brick/test/paste.sh` on Linux. The PTY regression checks both
callback records, the restored mask, the caught disposition and the parent's
normal exit status of 129. All 320 Linux trials passed, with 20 repetitions per
runner, close order, controlling endpoint and starting HUP mask. Four scoped
`strace -f` runs on Linux 6.12.122 confirmed the native codes for both close
orders with either PTY controlling. At verification SEC/EDGAR `4a93aca` and
Ollama `4e7d8de` both pinned kit `7e747c9`.
[Haskell caller](brick/test/PasteProbe.hs) · [PTY assertions](test/terminal-loss.rb)

### CatchInfoOnce on terminal disconnect

`runTerminalSession` restores the caller's `CatchInfoOnce` handler and
thread signal mask before the caller's outer `finally` begins. The probe
compares **separate one-shot sessions** to see which signal uses the
callback's single delivery. Either stdin or stdout can be the controlling PTY.

| First master closed | Signal received by the restored callback | Linux signal trace |
|---|---|---|
| Controlling PTY | Brick consumed the kernel HUP. The supervisor sent a fresh HUP in caller cleanup. | `SI_USER`, with the supervisor's PID |
| Other PTY | The controlling master closed during caller cleanup, delivering the kernel HUP. | `SI_KERNEL` |

Both callbacks reported `siginfoSignal=1`, `siginfoError=0` and
`siginfoSpecific=NoSignalSpecificInfo` with GHC 9.10.3 and `unix-2.8.7.0`.
Four scoped `strace -f` runs confirmed the native source, the recorded payload
and the parent's normal exit status. With SIGHUP initially blocked, a late
kernel hangup stayed pending until the caller unblocked it.

Run `bash brick/test/paste.sh` on Linux. On Linux 6.12.122, 320 disconnect
trials covered both runners, both close orders, both controlling endpoints
and both starting HUP masks, repeated 20 times. Every child recorded one
payload, returned to the default disposition with its original signal mask,
and exited normally with 129. In 80 separate scoped controls, a second
unblocked HUP after the reset terminated the child by signal with exactly
one payload on record. At verification SEC/EDGAR `2fd61f2` and Ollama
`0974e58` pinned kit `21e8613`.
[Haskell caller](brick/test/PasteProbe.hs) · [PTY assertions](test/terminal-loss.rb)

### Non-empty mask passed to installHandler

On Linux 6.12.122 with GHC 9.10.3 and `unix-2.8.7.0`, a caller requested
`{SIGUSR1, SIGTERM}` in the third argument to `installHandler sigHUP (Catch ...)`.
Immediately after that call, before Brick started, the native SIGHUP action
had an **empty** `sa_mask`. This version of `installHandler` ignores the
`Maybe SignalSet` argument and passes a null mask pointer to the RTS.
[Versioned unix implementation](https://hackage-content.haskell.org/package/unix-2.8.7.0/src/System/Posix/Signals.hsc)

The scoped runner restored the callback and the effective action mask by
the time the caller's outer `finally` began. A read-only `sigaction` probe
compared every signal in `sa_mask` against the pre-takeover snapshot both
on entry to caller cleanup and after callback delivery. Four scoped syscall
traces confirmed the empty mask at each point. The supervisor independently
checked the caller thread's blocked-signal mask, including an unrelated
blocked SIGUSR2. The result applies to handlers installed through the pinned
Haskell API.

| First master closed | Delivery to the restored caller |
|---|---|
| Controlling PTY | Brick consumed the kernel HUP. A fresh supervisor-sent HUP invoked the original callback. |
| Other PTY | Closing the controlling master during caller cleanup delivered the kernel HUP to the callback. With HUP blocked, delivery waited for the caller to unblock it. |

Run `bash brick/test/paste.sh` on Linux. The parent observed 320 normal exits
with status 129, with 20 repetitions per runner, controlling endpoint, close
order and initial HUP mask (blocked or unblocked).
At verification SEC/EDGAR `a6b8663` and Ollama `bde4535` pinned kit `0dd0689`.
[Mask probe](brick/test/hup-action-mask.c) · [Caller fixture](brick/test/PasteProbe.hs) · [PTY assertions](test/terminal-loss.rb)

### Native SIGHUP handler with a non-empty action mask

A C caller installed its own SIGHUP handler with `sigaction`, `SA_RESTART`
and an effective `sa_mask` of precisely `{SIGUSR1, SIGTERM}`. On kit
`9bc5449`, closing controlling stdin first left the scoped caller with
`SIG_DFL` in cleanup. The Haskell handler returned by `installHandler`
could not represent the caller's native callback or its action mask.

Both Brick entry points now save the kernel action when taking ownership
of SIGHUP and reinstall it in a single `sigaction` call. The native Brick
handler wakes the existing terminal watcher via a socket pair. The Haskell
runtime's caller callback table stays in place. SIGHUP ownership is
process-wide, so one Brick runner can hold it at a time. The executable's
late-hangup guard still applies when the original disposition was default.
[Native action and watcher](brick/cbits/input_hangup.c) · [Runner](brick/src/TUI/Mockup/Brick/Lifetime.hs)

Run `bash brick/test/paste.sh` on Linux. Before takeover, at entry to
caller cleanup, and after delivery, the fixture checks the native function
pointer, `SA_RESTART` and every signal in `sa_mask`. The callback also checks
that SIGUSR1 and SIGTERM are blocked while it executes. With the controlling
PTY closed first, a fresh supervisor-sent HUP reaches the restored callback.
With the peer closed first, closing the controlling PTY in caller cleanup
delivers the kernel HUP. The supervisor checks one callback, restoration of
the caller thread's separate signal mask, and a normal exit of 129.

The regression covers 16 combinations across both runners, controlling stdin
or stdout, both close orders, and SIGHUP initially blocked or unblocked.
On Linux 6.12.122 all 16 passed 20 times each (320 normal exits with status 129).
At verification SEC/EDGAR `abc9f42` and Ollama `1671c69` pinned kit `9bc5449`.
[Native caller](brick/test/hup-action-mask.c) · [Cleanup checkpoints](brick/test/PasteProbe.hs) · [PTY assertions](test/terminal-loss.rb)

### Native SA_SIGINFO distinguishes SIGHUP sources

A Linux caller installed a three-argument SIGHUP handler with `sigaction`.
Both Brick entry points restored the original `sa_sigaction` pointer,
`SA_SIGINFO | SA_RESTART`, and the exact action mask `{SIGUSR1, SIGTERM}`
before caller cleanup. The probe checked the action again after delivery.
On every invocation the callback checked `si_signo == SIGHUP`, read
`si_code` from its own `siginfo_t`, and verified that SIGUSR1 and SIGTERM
were blocked while it ran.

| First PTY master closed | Deliveries observed by the restored callback | Normal exit 129 |
|---|---|---:|
| Controlling terminal | Brick consumed the physical hangup. The supervisor then sent SIGHUP with `kill`, and the callback reported `SI_USER`. | 160/160 |
| Other terminal | Closing the controlling terminal in caller cleanup produced `SI_KERNEL`. After observing that callback, the supervisor sent a second SIGHUP. The same callback reported `SI_USER`. | 160/160 |

Every `SI_USER` delivery carried the supervisor's PID and real UID. With
SIGHUP initially blocked, a late kernel hangup stayed pending until the
caller enabled delivery. The supervisor checked the complete callback
record, the caller thread's restored signal mask, and the child's wait status.

Run `bash brick/test/paste.sh` on Linux. Its 16 cases cover both runners,
stdin or stdout as controlling terminal, both close orders, and SIGHUP
initially blocked or unblocked. On Linux 6.12.122 all 16 passed 20 times
each. The runner from `c91d267` handled these cases without modification.
At verification SEC/EDGAR `7e6b197` and Ollama `571ec19` pinned that revision.
[Native callback](brick/test/hup-action-mask.c) · [Caller checkpoints](brick/test/PasteProbe.hs) · [PTY assertions](test/terminal-loss.rb)

### Native one-shot SIGHUP with SA_RESETHAND

The caller requested `SA_SIGINFO | SA_RESETHAND` and an action mask of
`{SIGUSR1, SIGTERM}`. Before takeover and on return to caller cleanup, the
fixture checked the three-argument function pointer, the requested flags,
and every signal in the action mask. At callback entry, a read-only
`sigaction` query already returned `SIG_DFL`. The callback checked that
both mask members were blocked and read its signal source from `siginfo_t`.

| First PTY master closed | Single delivery to the restored caller | Normal exit 129 |
|---|---|---:|
| Controlling PTY | Brick consumed the physical hangup. The supervisor’s fresh SIGHUP produced `SI_USER`, with its PID and real UID. | 160/160 |
| Other PTY | Closing the controlling terminal in caller cleanup produced `SI_KERNEL`. With HUP initially blocked, delivery waited until the caller unblocked it. | 160/160 |

After delivery the child queried `SIG_DFL` again, and the supervisor
checked the single callback record, the original thread mask, and the
normal wait status. In 160 separate controls the supervisor sent a second
unblocked SIGHUP after the reset. All 160 children terminated by SIGHUP
with exactly one callback on record.

Run `bash brick/test/paste.sh` on Linux. Both Brick entry points were tested
with stdin or stdout controlling, both close orders, and HUP initially
blocked or unblocked. On Linux 6.12.122 each combination passed 20 times.
The second-signal controls used the initially unblocked cases. At verification
SEC/EDGAR `6cdc601` and Ollama `afde742` pinned kit `00f2caa`.
[Native caller](brick/test/hup-action-mask.c) · [Cleanup checkpoints](brick/test/PasteProbe.hs) · [PTY assertions](test/terminal-loss.rb)

### Observing the caller thread’s signal mask

On Linux 6.12.122 with GHC 9.10.3, the Ollama replay at `7cbd28b`
reproduced a failure in the `d833140` supervisor. Controlling stdin closed
first. At the second-master-closed checkpoint the supervisor read
`SigBlk=0x802` (SIGINT and SIGUSR2) from the caller’s `/proc/<pid>/status`.
The original mask was `0x800` (SIGUSR2). Brick had already returned.

In a failing replay, a monotonic-clock trace of `sigprocmask` on the process
leader placed the supervisor’s read entirely inside a 474 µs interval.
GHC’s `GarbageCollect` called `blockUserSignals` to add SIGINT, then
`unblockUserSignals` to restore `0x800`. Ten further reads at the same
held checkpoint all saw `0x800`. Waiting for a marker synchronizes the
test protocol, but the RTS can run between that marker and the acknowledgement.

The Linux probe now calls `getSignalMask` on the caller thread and sends the
complete mask with its checkpoint marker. The supervisor compares that
snapshot with the pre-takeover snapshot. It still checks kernel disposition,
pending HUP, callback records and child wait status independently.
Run `bash brick/test/paste.sh` for the regression. One case deliberately
holds SIGINT blocked during acknowledgement, after recording its checkpoint
mask. A separate negative-control run blocked SIGINT before the snapshot
and the supervisor rejected the changed mask. At verification the SEC/EDGAR
and Ollama demos both pinned `d833140`.
[Checkpoint fixture](brick/test/PasteProbe.hs) · [Supervisor](test/terminal-loss.rb)

### When the caller already blocks SIGINT

The Linux Brick regression in `bash brick/test/paste.sh` starts the process
with SIGINT and SIGUSR2 blocked. It runs each close order with stdin or stdout
as the controlling PTY, through both `runTerminal` and `runTerminalSession`.
The caller installs a native one-shot SIGHUP handler. The two columns below
give the complete signal mask recorded on the caller thread.

| Checkpoint | SIGHUP initially unblocked | SIGHUP initially blocked |
| --- | ---: | ---: |
| Before Brick takes over | `0x802` | `0x803` |
| Caller cleanup after the first PTY closes | `0x802` | `0x803` |
| Second PTY closed | `0x802` | `0x803` |
| Caller enables SIGHUP delivery | `0x802` | `0x802` |
| Callback completed | `0x802` | `0x803` |

The caller temporarily unblocks SIGHUP to receive the callback, then restores
its original mask. SIGINT and SIGUSR2 stayed blocked at all five checkpoints.
On Linux 6.12.122 with GHC 9.10.3, all 16 cases passed 20 consecutive rounds.
The parent observed 320 normal exits with status 129. In a separate negative
control, unblocking SIGINT during the delivery window changed `0x802` to
`0x800` and failed the assertion at that checkpoint.
[Checkpoint fixture](brick/test/PasteProbe.hs) · [Supervisor](test/terminal-loss.rb)

### When a blocked SIGINT is already pending

The same Linux test runs a second matrix with one process-directed SIGINT
queued before the probe starts. GNU `env` blocks SIGINT and SIGUSR2, optionally
also SIGHUP. A shell sends SIGINT to its own PID and immediately execs the
threaded probe. The caller reads both `getSignalMask` and `getPendingSignals`
at each checkpoint and sends the full mask and the SIGINT pending bit to the
supervisor. The first checkpoint verifies the starting conditions before
Brick takes over.

On Linux 6.12.122 with GHC 9.10.3, both entry points passed 20 rounds of both
close orders with either PTY controlling and either initial SIGHUP mask.
The parent observed 320 normal exits with status 129. All 1,600 checkpoints
matched the masks in the table above, and all reported SIGINT pending,
including during SIGHUP delivery and after its callback. The companion cases
that start without a queued interrupt check for a clear pending bit.

In a separate negative control, the probe consumed SIGINT with `sigtimedwait`
before reporting the second master closed. The full mask was still `0x802`.
The supervisor rejected the clear pending bit at that checkpoint. Run
`bash brick/test/paste.sh` for the regression.
[Caller snapshots](brick/test/PasteProbe.hs) · [PTY assertions](test/terminal-loss.rb)

### When SIGINT is pending on the caller thread

The Linux probe enters `runInBoundThread`, checks that SIGINT is blocked,
and calls `raiseSignal sigINT` once before starting Brick. At each of the five
checkpoints above, the caller reports its Linux TID, full signal mask and
SIGINT pending bit. While the caller waits, the supervisor reads
`/proc/<pid>/task/<tid>/status`. For SIGINT it requires `SigPnd=1` and
`ShdPnd=0` in the thread-directed case, and the reverse in the process-directed
case. These values refer to the SIGINT bit in each field.

On Linux 6.12.122 with GHC 9.10.3, both entry points passed 20 rounds of both
close orders, with either PTY controlling and SIGHUP initially blocked or
unblocked. All 320 children exited normally with status 129. Across all
1,600 checkpoints SIGINT stayed pending on the same caller thread for each
run. The full masks matched the table above, including `0x802` during SIGHUP
delivery and restoration to `0x803` when SIGHUP had started blocked.

A negative control sent SIGINT to the process while preserving the mask and
the caller’s pending bit. The check rejected the reversed private and shared
bits before takeover. Run `bash brick/test/paste.sh` for the regression.
[Caller probe](brick/test/PasteProbe.hs) · [Queue and exit checks](test/terminal-loss.rb)

The combined case queues one SIGINT for the process before exec and one on
the bound caller thread before Brick takes over. The supervisor requires the
SIGINT bit in both `SigPnd` and `ShdPnd` at each checkpoint. All 320 trials
of the same matrix exited normally with 129. All 1,600 samples matched the
full masks above and retained both bits on the same caller TID per run.
Omitting either send in separate controls failed the first checkpoint even
though the caller still reported SIGINT pending.

### Player read EIO on input-only disconnect

On Linux 6.12 with Node 24, the player sometimes printed `read EIO` and exited
1 when only the input PTY master closed. The separate output PTY stayed live.
Four independent runs reproduced the failure. In one event trace, stdin emitted
`error` while `isatty(0)` still returned true. The player chose exit 1 and
printed the read error. A follow-up probe observed `isatty(0)` turn false.
Linux wakes slave readers before finishing the hangup, so a single tty check
inside the read-error callback can be premature.
[Linux PTY close sequence](https://codebrowser.dev/linux/linux/drivers/tty/pty.c.html#pty_close)

For a Linux stdin `read EIO` on an apparently live tty, the player checks
again at 10 ms intervals, up to ten times. As soon as stdin loses tty status,
it exits normally with 129 and restores the surviving output. If stdin still
reports a tty after those checks, it reports the original error and exits 1.
The nominal 100 ms window bounds the delay in reporting a live read failure.
A hangup that becomes visible only after that window can still yield 1.

Run `bash test/player-runtime.sh` with the player dependencies installed.
The PTY supervisor checks a physical input-only disconnect with ordinary Node
reads. A second pair of cases forces the observed ordering by injecting a
read EIO while stdin is attached. After the player handles the event, the
supervisor closes the input master or leaves it open, then releases the event
loop. It checks the raw wait status, captured stderr, screen, cursor and paste
resets, and the original termios on the surviving input in the live control.
[Player](player/terminal.mjs) · [PTY supervisor](test/terminal-loss.rb) · [Read-error fixture](test/runtime/input-read-error.mjs)

The fixed player passed 2,000 physical input-only disconnects in four
parallel batches. Each parent saw a normal exit of 129 with empty stderr
and reset sequences on the output PTY. The forced disconnect and attached
error cases each passed 25 times. A syscall trace of that pair confirmed
`exit_group(129)` and `exit_group(1)` and the corresponding `wait4` results.
The generated-player terminal suites from SEC/EDGAR `b0326c3` and Ollama
`d803c9c` also passed against this checkout.

### Brick disconnect and the parent’s wait status

On Linux, closing the last PTY master wakes slave pollers before the kernel
sends SIGHUP to the controlling session leader. The previous runner could take
the poll path, release Vty and restore the caller’s default SIGHUP disposition
while that signal was still outstanding. Delivery then killed the process.
Both outcomes appear as 129 in Bash. Only normal exit gives the parent
`WIFEXITED(status)` and `WEXITSTATUS(status) == 129`.
[Linux PTY close](https://codebrowser.dev/linux/linux/drivers/tty/pty.c.html#pty_close) · [Kernel signal delivery](https://codebrowser.dev/linux/linux/drivers/tty/tty_jobctrl.c.html#tty_signal_session_leader)

The runner records which Linux PTY slave is the controlling terminal of the
session leader. The original single-endpoint fix used a cancellable `ppoll`
with SIGHUP unblocked on the watcher thread. With separate endpoints either
one can now initiate exit. Teardown confirms delivery if the controlling
endpoint has hung up before handing signal handling back to the caller.
[Watcher](brick/cbits/input_hangup.c) · [Signal and pipe lifetime](brick/src/TUI/Mockup/Brick/Lifetime.hs)

The old probe failed on the 14th ordinary disconnect. The regression blocks
SIGHUP before exec, closes the real controlling master after a rendered
keypress, and unmasks the signal when the runner unwinds. It checks the
caller’s mask and disposition, the resets and caller cleanup marker on the
surviving output PTY, and the raw parent wait status. The syscall
trace of that regression showed the following order.

| Runner | Observed shutdown order | Parent |
|---|---|---|
| Before | Poll woke, cleanup restored `SIG_DFL`, kernel SIGHUP was delivered | `WIFSIGNALED`, signal 1 |
| Fixed | Poll woke, SIGHUP was delivered during the cancellable wait, cleanup completed, `exit_group(129)` ran | `WIFEXITED`, code 129 |

Run `bash brick/test/paste.sh` for the regression and the surrounding tty
checks. The fixed runner also passed 500 consecutive ordinary controlling-PTY
disconnects and 25 consecutive deferred-delivery cases. At verification, SEC/EDGAR `03f4192` and Ollama `f46a529` both
still pinned kit `7b3c00b`; this change is confined to the kit.
[Linux PTY regression](test/terminal-loss.rb) · [Native probe](brick/test/PasteProbe.hs)

### Vty diagnostics on a disconnected input

With Vty 6.4 and vty-unix 0.2.0.0, closing the foreground Linux PTY master
delivers SIGHUP and SIGCONT. A syscall trace of SEC/EDGAR showed two failed
`TCSETS` calls. Vty’s SIGCONT callback tried to reapply raw mode. Its signal
thread received `EIO` and wrote `setTerminalAttributes` to the surviving
stderr. The shutdown thread later tried to restore shell mode on the same
descriptor. The existing shutdown path already handled that second failure.

On each Vty startup the kit wraps the installed SIGCONT and SIGWINCH callbacks,
which share the same raw-mode and redraw action in this backend. If that action
raises `setTerminalAttributes` with errno `EIO`, the wrapper polls stdin
without reading. It accepts the failure only when the descriptor reports
`POLLHUP`. On a live terminal the original error propagates, as do other
callback errors. The existing SIGHUP path still determines the exit status.

Run `bash brick/test/paste.sh` on Linux. The PTY fixture captures stderr
separately and checks for a normal exit of 129 on physical disconnect. The
live control injects the same errno into one real Vty resume callback, checks
for its diagnostic, sends another key, and verifies tty restoration on quit.
[Runner](brick/src/TUI/Mockup/Brick/Lifetime.hs) · [PTY regression](test/terminal-loss.rb) · [Live error control](brick/test/paste.sh)

With kit `af96140`, both installed demos passed 100 foreground disconnects
apiece at 132×20. Each child exited normally with 129 and left stderr empty.
A second SEC/EDGAR syscall trace recorded the resume thread's `TCSETS` failure
followed by `poll` reporting `POLLHUP|POLLERR`, then normal process exit.
[SEC/EDGAR Find](https://github.com/black-belt-badger/sec-edgar-brick-demo/blob/b0326c3a96d09de4a42c6f754ea8079a5ce57a2c/docs/binding-manifest.md#physical-disconnect-of-the-installed-executable) · [Ollama local replay](https://github.com/black-belt-badger/ollama-brick-demo/blob/d803c9cd0dd2ea3c046ca4d19acce6c6800f3a8e/docs/binding-manifest.md#physical-disconnect-of-the-installed-executable)

## Suspending a foreground job and resuming it

In the two original runners, Ctrl+Z arrived as modified input and was ignored.
An external SIGTSTP could stop the foreground job with the alternate screen
active and the cursor hidden. The shared runners now handle job control before
domain bindings, including below the minimum viewport.

| Action | Common player | POSIX Brick runner |
|---|---|---|
| Ctrl+Z or external SIGTSTP | Releases raw mode, cursor, bracketed paste and alternate screen, then stops the process. The SCXML session stays alive. | Ends the current Brick loop, shuts down Vty, restores the saved input attributes, then stops. The Haskell session stays in memory. |
| Foreground resume with `fg` | SIGCONT reacquires the terminal and clears and redraws the current scene. A window-size refresh picks up a resize delivered to the shell. | Execution continues after the stop. A fresh Vty handle reads the current bounds, reenables bracketed paste and draws the retained session. |
| SIGCONT during ordinary foreground operation | Clears and redraws the current session. | Vty's continue handler produces a resize event. At unchanged dimensions the runner explicitly refreshes Vty’s cached picture. |

Raw Ctrl+Z is handled by the runner. A bracketed paste containing byte 26
follows the existing paste policy. Both stop paths use SIGSTOP **after** releasing
the tty. A SIGSTOP sent directly by another process gives the runner no cleanup
opportunity. A suspended job has a stop status and can resume in the same PID.

Run `bash test/player-runtime.sh` and `bash brick/test/paste.sh`. The neutral
job-control tests use a private tmux pane and Bash monitor mode. The shell
compares `stty -g`, cursor and screen modes and actual pasted bytes while the
job is stopped. A bare SIGCONT must also repaint cells overwritten by the harness. The harness observes the stopped process, exercises a background
continue and then uses Bash's `fg`. It changes dimensions while stopped,
checks both the undersized and usable frames without a wake-up key, and
verifies the eventual exit status and restored shell. This evidence is from
Linux. The demos own the assertions about which draft, selection, partial reply
and endings checklist return. [Shell supervisor](test/tty-run.sh) · [Shared checks](test/tmux.sh)

Both demos pin kit `7b3c00b8926af0d9991aa49134db56ebab50f79b` in Stack and
npm. Their local CI regenerated all four artifacts byte-for-byte. The six
filing scenarios and nine replay route/ending combinations passed at three
sizes in color and monochrome. Both cross-demo generated-player runs passed.
[Find draft verification](https://github.com/black-belt-badger/sec-edgar-brick-demo/blob/03f41927edb2f32143d80a0c01d1f4506919ec32/docs/binding-manifest.md#suspend-and-resume) · [Paused replay verification](https://github.com/black-belt-badger/ollama-brick-demo/blob/f46a529b8cd6e94cfb347cee968065635123e2cf/docs/binding-manifest.md#suspend-and-resume)
