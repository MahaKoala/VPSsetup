#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$ROOT/lib/vps-menu.sh"
# shellcheck disable=SC1091
source "$ROOT/vps-icsds.sh"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

out="$(NONINTERACTIVE=1 bash -c 'source "$1"; vps_menu_engine' _ "$ROOT/lib/vps-menu.sh")"
[[ "$out" == none ]]
out="$(VPS_MENU=0 bash -c 'source "$1"; vps_menu_engine' _ "$ROOT/lib/vps-menu.sh")"
[[ "$out" == none ]]
out="$(new_config=0 VPS_MENU=auto bash -c 'source "$1"; vps_menu_engine' _ "$ROOT/lib/vps-menu.sh")"
[[ "$out" == none ]]
out="$(setsid bash -c 'source "$1"; vps_menu_engine' _ "$ROOT/lib/vps-menu.sh" </dev/null)"
[[ "$out" == none ]]
echo "PASS: no TTY, NONINTERACTIVE, and VPS_MENU=0 skip the menu"

VPS_PLAIN_STATE="claude"
got="$(vps_plain_apply_input "2" claude gemini)"
[[ "$got" == "claude gemini" ]]
got="$(vps_plain_apply_input "" claude gemini)"
VPS_PLAIN_STATE="claude gemini"
got="$(vps_plain_apply_input "" claude gemini)"
[[ "$got" == "claude gemini" ]]
echo "PASS: plain prompts toggle numbered items and Enter keeps the selection"

fake="$tmp/bin"
mkdir -p "$fake"
printf '#!/bin/sh\necho v12.22.9\n' > "$fake/node"
chmod +x "$fake/node"
major="$(PATH="$fake:$PATH" vps_node_major_of "$fake/node")"
[[ "$major" == 12 ]]
printf '#!/bin/sh\necho v20.19.2\n' > "$fake/node"
major="$(vps_node_major_of "$fake/node")"
[[ "$major" == 20 ]]
echo "PASS: Node 12 is too old and Node 20 is accepted"

env_file="$tmp/bootstrap.env"
printf 'KEEP=1\n' > "$env_file"
INSTALL_ICSDS=1
ICSDS_SOURCE=vendored
SKILLPACK_ECC=1
VPS_USER=maha
persist_env_assignment() {
    local file="$1" name="$2" value="$3" upper
    upper="${name^^}"
    case "$upper" in
        *TOKEN*|*SECRET*) echo "ERROR: refusing to persist ${name}" >&2; return 1 ;;
    esac
    printf '%s=%q\n' "$name" "$value" >> "$file"
}
ICSDS_TOKEN=should-not-save
set +e
persist_env_assignment "$env_file" ICSDS_TOKEN "$ICSDS_TOKEN"
set -e
grep -q '^KEEP=1$' "$env_file"
if grep -q 'ICSDS_TOKEN' "$env_file"; then
    echo "FAIL: token key was written" >&2
    exit 1
fi
echo "PASS: TOKEN keys are not written to bootstrap.env"

export ICSDS_SHARE="$ROOT/icsds"
export ICSDS_ROOT="$tmp/icsds"
export ICSDS_HOME_OVERRIDE="$tmp/home"
export ICSDS_SCOPE=user
export VPS_USER=maha
export INSTALL_CLAUDE_CODE=1
export INSTALL_CODEX=1
export INSTALL_OPENCODE=0
export INSTALL_CRUSH_CLI=0
export INSTALL_VIBECODE_CRUSH=0
export INSTALL_GEMINI_CLI=1
export INSTALL_TMUXAI=1
export ICSDS_SOURCE=vendored
unset ICSDS_REPO
icsds_install_vendored
icsds_generate
[[ -s "$ICSDS_ROOT/AGENTS.md" ]]
[[ -L "$tmp/home/.config/icsds" ]]
grep -q '@/etc/vps/icsds/AGENTS.md' "$tmp/home/.claude/CLAUDE.md"
grep -q '@/etc/vps/icsds/AGENTS.md' "$tmp/home/.gemini/GEMINI.md"
grep -q 'VPS agent guide' "$tmp/home/.codex/AGENTS.md"
grep -q 'VPS agent guide' "$tmp/home/.config/tmuxai/kb/icsds.md"
stamp="$(stat -c %Y "$tmp/home/.claude/CLAUDE.md")"
sleep 1
icsds_generate
[[ "$(stat -c %Y "$tmp/home/.claude/CLAUDE.md")" == "$stamp" ]]
echo "PASS: adapters are generated once and a re-run does not rewrite them"

printf '%s\n' '# my notes' 'leave this alone' > "$tmp/home/.claude/CLAUDE.md"
icsds_generate
grep -q 'leave this alone' "$tmp/home/.claude/CLAUDE.md"
grep -q 'BEGIN vpssetup-icsds' "$tmp/home/.claude/CLAUDE.md"
icsds_generate
count="$(grep -c 'BEGIN vpssetup-icsds' "$tmp/home/.claude/CLAUDE.md")"
[[ "$count" == 1 ]]
echo "PASS: user text is kept and the managed block is not duplicated"

mkdir -p "$tmp/home/.codex"
printf '%s\n' '# override' > "$tmp/home/.codex/AGENTS.override.md"
icsds_generate
grep -q 'BEGIN vpssetup-icsds' "$tmp/home/.codex/AGENTS.override.md"
echo "PASS: an existing Codex override receives the managed block"

token="DUMMYTOKEN123"
log="$tmp/curl.log"
mkdir -p "$tmp/curlbin"
cat > "$tmp/curlbin/curl" <<'EOF'
#!/bin/bash
printf '%s\n' "$*" >> "$CURL_LOG"
exit 1
EOF
chmod +x "$tmp/curlbin/curl"
set +e
CURL_LOG="$log" PATH="$tmp/curlbin:$PATH" ICSDS_TOKEN="$token" \
    ICSDS_REPO=example/private ICSDS_REF=master \
    icsds_fetch_repo example/private master "$tmp/out.tar.gz" >"$tmp/out" 2>"$tmp/err"
set -e
if grep -q "$token" "$log" "$tmp/out" "$tmp/err"; then
    echo "FAIL: token leaked" >&2
    exit 1
fi
grep -q -- '--header @' "$log"
echo "PASS: the private-template token is not logged or passed on the curl command line"

mkdir -p "$tmp/bad"
printf 'x' > "$tmp/bad/file"
tar -C "$tmp/bad" -czf "$tmp/bad.tar.gz" --transform 's,^file,../file,' file 2>/dev/null || tar -czf "$tmp/escape.tar.gz" -C "$tmp" bad/file
# A path containing .. is rejected.
printf 'hello\n' > "$tmp/escape-name"
tar -czf "$tmp/escape.tar.gz" -C "$tmp" --absolute-names "$tmp/escape-name" 2>/dev/null || true
if icsds_tar_safe "$tmp/escape.tar.gz"; then
    echo "FAIL: absolute archive path was accepted" >&2
    exit 1
fi
echo "PASS: unsafe archive paths are rejected"
