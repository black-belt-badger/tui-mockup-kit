#!/usr/bin/env bash
# Verify the shipped entry point against the installed package, then use a cold fixture.
set -euo pipefail
kit=$(cd "$(dirname "$0")/.." && pwd)
demo=$(cd -- "${1:?Supply the demo root}" && pwd)
cmp "$kit/cli/play" "$demo/play"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
root="$tmp/demo with spaces"
mkdir -p "$root/docs/generated" "$root/docs/mockups" "$tmp/other bundle"
cp "$demo/play" "$root/"
echo 'generated guide' > "$root/docs/generated/guide.md"
echo 'original guide' > "$root/docs/mockups/guide.md"
echo 'external guide' > "$tmp/other bundle/guide.md"
cd "$tmp"
"$root/play" -h | grep -Fx 'generated guide'
touch "$root/docs/mockups/bindings.json"
"$root/play" --help | grep -Fx 'original guide'
"$root/play" --help --generated | grep -Fx 'generated guide'
"$root/play" --generated --manifest 'other bundle/bindings.json' --mono -h | grep -Fx 'external guide'
reject() {
  local expected=$1 status=0
  shift
  "$root/play" "$@" >"$tmp/output" 2>&1 || status=$?
  test "$status" = "$expected"
}
reject 2 --manifest
reject 2 --unknown
reject 1 --generated --check
grep -Fq 'mockup/setup.sh' "$tmp/output"
