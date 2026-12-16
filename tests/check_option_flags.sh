#!/usr/bin/env bash
# Explicit install flags survive a saved bootstrap.env, implied Homebrew
# deps are persisted once, and a cut-off installer does not exit 0.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

fns="$(awk '
  /^capture_explicit_options\(\)/ {p=1}
  /^apply_explicit_options\(\)/ {p=1}
  /^persist_env_assignment\(\)/ {p=1}
  /^persist_option_flags\(\)/ {p=1}
  /^cleanup_init\(\)/ {p=1}
  p {print}
  p && /^}$/ {print ""; p=0}
' "$ROOT/vps-init.sh")"
[[ -n "$fns" ]]

ENV_FILE="$tmp/bootstrap.env"
cat > "$ENV_FILE" <<'EOF'
# saved by an earlier install
INSTALL_BREW=0
INSTALL_BREW_PACKAGES=0
INSTALL_TOOLS=0
INSTALL_VIBECODE_CRUSH=0
CRUSH_CONFIG_ONLY=0
INSTALL_BREW=0
EOF
cp "$ENV_FILE" "$tmp/before"

bash -c "set -euo pipefail"$'\n'"$fns"$'\n''
OPTION_FLAG_NAMES=(
    INSTALL_BREW INSTALL_BREW_PACKAGES INSTALL_TOOLS
    INSTALL_VIBECODE_CRUSH CRUSH_CONFIG_ONLY STAGE_DEEPSEEK_SUPERAGENT
)
ENV_FILE=$1
unset INSTALL_BREW INSTALL_BREW_PACKAGES INSTALL_VIBECODE_CRUSH CRUSH_CONFIG_ONLY STAGE_DEEPSEEK_SUPERAGENT
INSTALL_TOOLS=1
capture_explicit_options
# shellcheck disable=SC1090
source "$ENV_FILE"
[[ "$INSTALL_TOOLS" == 0 ]]
[[ "$INSTALL_BREW" == 0 ]]
apply_explicit_options
[[ "$INSTALL_TOOLS" == 1 ]]
[[ "$INSTALL_BREW" == 1 ]]
[[ "$INSTALL_BREW_PACKAGES" == 1 ]]
persist_option_flags "$ENV_FILE"
' _ "$ENV_FILE"

[[ "$(grep -c '^INSTALL_BREW=' "$ENV_FILE")" == 1 ]]
[[ "$(grep -c '^INSTALL_BREW_PACKAGES=' "$ENV_FILE")" == 1 ]]
[[ "$(grep -c '^INSTALL_TOOLS=' "$ENV_FILE")" == 1 ]]
grep -q '^INSTALL_BREW=1$' "$ENV_FILE"
grep -q '^INSTALL_BREW_PACKAGES=1$' "$ENV_FILE"
grep -q '^INSTALL_TOOLS=1$' "$ENV_FILE"
sourced="$(bash -c 'set -euo pipefail; source "$1"; printf "%s %s %s\n" "$INSTALL_BREW" "$INSTALL_BREW_PACKAGES" "$INSTALL_TOOLS"' _ "$ENV_FILE")"
[[ "$sourced" == "1 1 1" ]]
echo "PASS: explicit INSTALL_TOOLS replaces duplicate saved lines and implies Homebrew"

cat > "$ENV_FILE" <<'EOF'
INSTALL_BREW=0
INSTALL_BREW_PACKAGES=0
INSTALL_VIBECODE_CRUSH=0
CRUSH_CONFIG_ONLY=0
EOF
bash -c "set -euo pipefail"$'\n'"$fns"$'\n''
OPTION_FLAG_NAMES=(INSTALL_BREW INSTALL_BREW_PACKAGES INSTALL_VIBECODE_CRUSH CRUSH_CONFIG_ONLY INSTALL_TOOLS)
ENV_FILE=$1
unset INSTALL_BREW INSTALL_BREW_PACKAGES INSTALL_TOOLS
INSTALL_VIBECODE_CRUSH=1
CRUSH_CONFIG_ONLY=0
capture_explicit_options
# shellcheck disable=SC1090
source "$ENV_FILE"
apply_explicit_options
[[ "$INSTALL_VIBECODE_CRUSH" == 1 ]]
[[ "$INSTALL_BREW" == 1 ]]
[[ "$INSTALL_BREW_PACKAGES" == 0 ]]
' _ "$ENV_FILE"
echo "PASS: Crush implies Homebrew but not the package list"

bash -c "set -euo pipefail"$'\n'"$fns"$'\n''
OPTION_FLAG_NAMES=(INSTALL_BREW INSTALL_VIBECODE_CRUSH CRUSH_CONFIG_ONLY INSTALL_TOOLS)
ENV_FILE=$1
unset INSTALL_BREW INSTALL_TOOLS
INSTALL_VIBECODE_CRUSH=1
CRUSH_CONFIG_ONLY=1
capture_explicit_options
# shellcheck disable=SC1090
source "$ENV_FILE"
apply_explicit_options
[[ "$INSTALL_BREW" == 0 ]]
' _ "$ENV_FILE"
echo "PASS: config-only Crush does not turn Homebrew on"

stage="$(mktemp -d)"
set +e
bash -c "set -euo pipefail"$'\n'"$fns"$'\n''
WORKER_STAGE=$1
template=""
VPS_INIT_DONE=0
trap cleanup_init EXIT
true
' _ "$stage"
rc=$?
set -e
[[ "$rc" == 1 ]]
[[ ! -e "$stage" ]]
echo "PASS: a finished-looking run without the completion marker exits 1"

stage="$(mktemp -d)"
set +e
bash -c "set -euo pipefail"$'\n'"$fns"$'\n''
WORKER_STAGE=$1
template=""
VPS_INIT_DONE=1
trap cleanup_init EXIT
true
' _ "$stage"
rc=$?
set -e
[[ "$rc" == 0 ]]
[[ ! -e "$stage" ]]
echo "PASS: completion marker keeps a successful exit"

stage="$(mktemp -d)"
set +e
bash -c "set -euo pipefail"$'\n'"$fns"$'\n''
WORKER_STAGE=$1
template=""
VPS_INIT_DONE=0
trap cleanup_init EXIT
exit 7
' _ "$stage"
rc=$?
set -e
[[ "$rc" == 7 ]]
[[ ! -e "$stage" ]]
echo "PASS: a real failure keeps its status"
