#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
service_dir="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
service_file="$service_dir/codex-honcho-sync.service"
bun_bin="$(command -v bun || true)"

if [[ -z "$bun_bin" ]]; then
  echo "bun is required but was not found in PATH" >&2
  exit 1
fi
[[ "$bun_bin" == /* ]] || bun_bin="$PWD/$bun_bin"

# A git checkout has no built commands yet; the published package does.
if [[ -f "$repo_dir/scripts/build.ts" ]]; then
  bun_version="$("$bun_bin" --version)"
  if [[ "$(printf '%s\n' 1.2.0 "$bun_version" | sort -V | head -n 1)" != 1.2.0 ]]; then
    echo "building from a git checkout needs bun 1.2.0 or newer, found $bun_version" >&2
    exit 1
  fi
  (cd "$repo_dir" && "$bun_bin" install --frozen-lockfile && "$bun_bin" run build)
fi

# Sets `quoted` to a path quoted for ExecStart, where \, ", % and $ are special.
unit_quote() {
  quoted="${1//\\/\\\\}"
  quoted="${quoted//\"/\\\"}"
  quoted="${quoted//%/%%}"
  quoted="\"${quoted//\$/\$\$}\""
}

# The service runs the built command in place. A global install of a local folder would add its dev dependencies.
# systemd allows quotes and dollar signs only in arguments, so a shell starts bun. In a unit, $$ is a plain $.
unit_quote "$bun_bin"
exec_start="/bin/sh -c 'exec \"\$\$0\" \"\$\$@\"' $quoted"
unit_quote "$repo_dir/dist/sync-codex-sessions.js"
exec_start+=" $quoted"

mkdir -p "$service_dir"
cat > "$service_file" <<SERVICE
[Unit]
Description=Sync Codex session transcripts into Honcho
After=network-online.target

[Service]
Type=simple
ExecStart=$exec_start --watch --recent 50
Restart=on-failure
RestartSec=10

[Install]
WantedBy=default.target
SERVICE

systemctl --user daemon-reload
systemctl --user enable --now codex-honcho-sync.service
systemctl --user status codex-honcho-sync.service --no-pager
