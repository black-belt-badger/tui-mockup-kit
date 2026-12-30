#!/usr/bin/env bash
# The invoking demo supplies its installation. The peer supplies data and a trusted test.
set -euo pipefail
if [[ $# != 2 ]]; then echo 'Usage: bash mockup/check-shared.sh OTHER_CHECKOUT' >&2; exit 2; fi
root=$(cd -- "$1" && pwd -P)
other=$(cd -- "$2" && pwd -P)
if [[ "$other" == "$root" ]]; then echo 'Choose the other demo.' >&2; exit 2; fi
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/mockup" "$tmp/docs/generated"
cp "$root/play" "$tmp/"
ln -s "$root/mockup/node_modules" "$tmp/mockup/node_modules"
ln -s "$root/mockup/.studio" "$tmp/mockup/.studio"
bundle="$other/docs/generated"
"$root/play" --manifest "$bundle/bindings.json" --check
# The player validated the two sibling filenames. Copy only this bundle,
# even if the source directory contains extra boards or reviewed screenshots.
node --input-type=module - "$bundle" "$tmp/docs/generated" <<'JS'
import { copyFileSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
const [source, dest] = process.argv.slice(2);
const { board, chart } = JSON.parse(readFileSync(join(source, 'bindings.json'), 'utf8'));
for (const name of ['bindings.json', board, chart, 'guide.md']) {
  copyFileSync(join(source, name), join(dest, name));
}
JS
cp "$other/mockup/terminal-test.sh" "$tmp/mockup/"
bash "$tmp/mockup/terminal-test.sh" --generated --mono
