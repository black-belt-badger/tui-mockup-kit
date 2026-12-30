#!/usr/bin/env bash
# Build the upstream renderer separately. It isn't published on npm.
set -euo pipefail
cd -- "${1:?Supply the demo mockup directory}"
node -e 'const [major, minor] = process.versions.node.split(".").map(Number)
if (major < 22 || (major === 22 && minor < 12)) {
  console.error("Use Node.js 22.12 or newer."); process.exit(1)
}'
revision=001147d099c9cede141bc9468d344c679a4ffe71
if [[ ! -d .studio/.git ]]; then
  git init -q .studio
fi
if ! git -C .studio cat-file -e "$revision^{commit}" 2>/dev/null; then
  git -C .studio fetch --depth 1 https://github.com/marcus/tui-studio.git "$revision"
fi
git -C .studio checkout -q --detach "$revision"
(
  cd .studio
  npm ci --no-fund --no-audit --ignore-scripts
  npm run build
)
echo 'Ready. Run ./play from the repository root.'
