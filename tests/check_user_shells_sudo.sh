#!/usr/bin/env bash
# Linux integration check. No provisioning, downloads, or account changes.
# CI invokes this as root with its existing unprivileged runner username.
set -euo pipefail
[[ "$EUID" == 0 && "$#" == 1 ]] || { echo "Usage: sudo bash $0 USER" >&2; exit 1; }
VPS_USER="$1"
expected_uid="$(id -u "$VPS_USER")"
[[ "$expected_uid" != 0 ]]
expected_home="$(getent passwd "$VPS_USER" | cut -d: -f6)"
repo="$(cd -- "$(dirname -- "$0")/.." && pwd)"
# Load only the one-line production helper, never source the provisioning script.
helper="$(sed -n '/^run_as_user() /p' "$repo/vps-bootstrap.sh")"
[[ -n "$helper" ]]
eval "$helper"
cd /root
run_as_user EXPECTED_UID="$expected_uid" EXPECTED_HOME="$expected_home" \
    BREW_PACKAGES='one two $literal ; *' NVM_VERSION='v0.40.3' <<'CHECK'
set -euo pipefail
[[ "$EUID" == "$EXPECTED_UID" && "$HOME" == "$EXPECTED_HOME" ]]
cd "$HOME" || exit 1
[[ "$PWD" == "$EXPECTED_HOME" && -r . ]]
[[ "$BREW_PACKAGES" == 'one two $literal ; *' && "$NVM_VERSION" == v0.40.3 ]]
count=0
for pkg in one two; do
    count=$((count + 1))
done
[[ "$count" == 2 ]]
printf 'PASS: real sudo preserves user identity, HOME, multiline stdin and environment values\n'
CHECK
# Confirm the helper forwards the child shell's failure status.
set +e
run_as_user <<'CHECK'
exit 37
CHECK
rc=$?
set -e
[[ "$rc" == 37 ]]
