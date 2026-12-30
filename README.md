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
