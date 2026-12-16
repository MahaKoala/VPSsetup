#!/usr/bin/env bash
# The statusline installer must not write a new settings backup when the
# statusLine block is already the one it would install, and it keeps only
# the newest backup when it does rewrite.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

command -v jq >/dev/null 2>&1 || { echo "jq is required" >&2; exit 1; }
if ! command -v bc >/dev/null 2>&1; then
    mkdir -p "$tmp/bin"
    printf '#!/bin/sh\nexit 0\n' > "$tmp/bin/bc"
    chmod +x "$tmp/bin/bc"
    PATH="$tmp/bin:$PATH"
fi

tar -xzf "$ROOT/CustomConfigs/claude-statusline-export.tar.gz" -C "$tmp"
install="$tmp/claude-statusline-export/install.sh"
bash -n "$install"
home="$tmp/home"
mkdir -p "$home/.claude"
cat > "$home/.claude/settings.json" <<'EOF'
{
  "theme": "dark",
  "statusLine": {
    "type": "command",
    "command": "echo old"
  }
}
EOF
touch "$home/.claude/settings.json.bak.20000101-000000"
touch "$home/.claude/settings.json.bak.20000102-000000"

HOME="$home" bash "$install" >/dev/null
mapfile -t backups < <(find "$home/.claude" -maxdepth 1 -name 'settings.json.bak.*' | sort)
[[ "${#backups[@]}" == 1 ]]
[[ "$(basename "${backups[0]}")" != settings.json.bak.20000101-000000 ]]
[[ "$(basename "${backups[0]}")" != settings.json.bak.20000102-000000 ]]
jq -e '.theme == "dark"' "$home/.claude/settings.json" >/dev/null
jq -e '.statusLine.command == "bash ~/.claude/statusline-command.sh"' "$home/.claude/settings.json" >/dev/null
kept="$(basename "${backups[0]}")"
echo "PASS: a changed statusLine keeps only the newest backup"

HOME="$home" bash "$install" >/dev/null
mapfile -t backups < <(find "$home/.claude" -maxdepth 1 -name 'settings.json.bak.*' | sort)
[[ "${#backups[@]}" == 1 ]]
[[ "$(basename "${backups[0]}")" == "$kept" ]]
echo "PASS: an identical statusLine is not backed up again"
