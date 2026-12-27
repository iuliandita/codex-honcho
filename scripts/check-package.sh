#!/usr/bin/env bash
# Installs the packed package in an empty project and starts both commands.
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
work_dir="$(mktemp -d)"
trap 'rm -rf "$work_dir"' EXIT

cd "$repo_dir"
npm pack --silent --pack-destination "$work_dir" >/dev/null
mkdir -p "$work_dir/app" "$work_dir/home/.honcho"
cd "$work_dir/app"
echo '{"private":true}' > package.json
npm install --silent --no-fund "$work_dir"/codex-honcho-*.tgz
npm audit

installed="$(find node_modules -mindepth 1 -maxdepth 1 ! -name '.*' -printf '%f\n')"
if [[ "$installed" != codex-honcho ]]; then
  printf 'unexpected runtime dependencies:\n%s\n' "$installed" >&2
  exit 1
fi

export HOME="$work_dir/home"
cat > "$HOME/.honcho/config.json" <<'JSON'
{"apiKey":"test","peerName":"test","endpoint":{"baseUrl":"http://127.0.0.1:9/v3"},"hosts":{"codex":{"workspace":"test","aiPeer":"codex"}}}
JSON
version="$(node -p "require('./node_modules/codex-honcho/package.json').version")"
reply="$(printf '%s\n' \
  '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"check","version":"0"}}}' \
  '{"jsonrpc":"2.0","method":"notifications/initialized"}' \
  '{"jsonrpc":"2.0","id":2,"method":"tools/list"}' \
  | timeout 20 node_modules/.bin/codex-honcho)"
grep -q "\"version\":\"$version\"" <<< "$reply" || { printf 'server did not report %s: %s\n' "$version" "$reply" >&2; exit 1; }
grep -q '"name":"search"' <<< "$reply" || { printf 'server listed no tools: %s\n' "$reply" >&2; exit 1; }
timeout 20 node_modules/.bin/codex-honcho-sync --recent 1 --dry-run
echo "package check passed for $version"
