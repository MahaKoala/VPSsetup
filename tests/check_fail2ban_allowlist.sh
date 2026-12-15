#!/usr/bin/env bash
# Allow-list is written only while today is strictly before UNTIL.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

fn="$(awk '
  /^sync_fail2ban_owner_allowlist\(\)/ {p=1}
  p {print}
  p && /^}$/ {exit}
' "$ROOT/vps-harden.sh")"
[[ -n "$fn" ]]

run_sync() {
    FAIL2BAN_ALLOWLIST_FILE="$tmp/00-owner-allowlist.conf" \
    FAIL2BAN_ALLOWLIST_STATE="$tmp/state.env" \
    FAIL2BAN_CRON_FILE="$tmp/cron" \
    FAIL2BAN_UNIT_DIR="$tmp/units" \
    FAIL2BAN_EXPIRE_SCRIPT="$tmp/expire-installed.sh" \
    FAIL2BAN_IGNOREIP="108.227.210.79" \
    FAIL2BAN_IGNOREIP_UNTIL="2027-03-15" \
    FAIL2BAN_NOW="$1" \
    FAIL2BAN_SKIP_EXPIRY_JOB=1 \
    FAIL2BAN_SKIP_SYSTEMCTL=1 \
    bash -c "$fn"$'\n''sync_fail2ban_owner_allowlist'
}

run_sync 2026-12-15
grep -q '^\[DEFAULT\]$' "$tmp/00-owner-allowlist.conf"
grep -q '^ignoreip = 127.0.0.1/8 ::1 108.227.210.79$' "$tmp/00-owner-allowlist.conf"
echo "PASS: allow-list written before 2027-03-15"

run_sync 2027-03-14
grep -q '108.227.210.79' "$tmp/00-owner-allowlist.conf"
echo "PASS: allow-list still present on 2027-03-14"

run_sync 2027-03-15
[[ ! -e "$tmp/00-owner-allowlist.conf" ]]
echo "PASS: allow-list removed on 2027-03-15"

run_sync 2026-12-15
[[ -f "$tmp/00-owner-allowlist.conf" ]]
run_sync 2027-03-16
[[ ! -e "$tmp/00-owner-allowlist.conf" ]]
echo "PASS: allow-list removed after the until date"

# Expiry job: before the date it leaves the file; on the date it deletes it and itself.
cp "$ROOT/vps-fail2ban-allowlist-expire.sh" "$tmp/expire.sh"
chmod 700 "$tmp/expire.sh"
printf '%s\n' '[DEFAULT]' 'ignoreip = 127.0.0.1/8 ::1 108.227.210.79' > "$tmp/00-owner-allowlist.conf"
mkdir -p "$tmp/units"
printf '%s\n' 'timer' > "$tmp/units/vps-fail2ban-allowlist.timer"
printf '%s\n' '15 0 * * * root /usr/local/sbin/vps-fail2ban-allowlist-expire.sh' > "$tmp/cron"
FAIL2BAN_ALLOWLIST_FILE="$tmp/00-owner-allowlist.conf" \
FAIL2BAN_ALLOWLIST_STATE="$tmp/state.env" \
FAIL2BAN_CRON_FILE="$tmp/cron" \
FAIL2BAN_UNIT_DIR="$tmp/units" \
FAIL2BAN_IGNOREIP_UNTIL="2027-03-15" \
FAIL2BAN_NOW="2027-03-14" \
FAIL2BAN_SKIP_SYSTEMCTL=1 \
bash "$tmp/expire.sh"
[[ -f "$tmp/00-owner-allowlist.conf" ]]
[[ -f "$tmp/expire.sh" ]]
[[ -f "$tmp/cron" ]]
echo "PASS: expiry job is a no-op before the until date"

FAIL2BAN_ALLOWLIST_FILE="$tmp/00-owner-allowlist.conf" \
FAIL2BAN_ALLOWLIST_STATE="$tmp/state.env" \
FAIL2BAN_CRON_FILE="$tmp/cron" \
FAIL2BAN_UNIT_DIR="$tmp/units" \
FAIL2BAN_IGNOREIP_UNTIL="2027-03-15" \
FAIL2BAN_NOW="2027-03-15" \
FAIL2BAN_SKIP_SYSTEMCTL=1 \
FAIL2BAN_EXPIRE_REMOVE_SELF=1 \
bash "$tmp/expire.sh"
[[ ! -e "$tmp/00-owner-allowlist.conf" ]]
[[ ! -e "$tmp/cron" ]]
[[ ! -e "$tmp/units/vps-fail2ban-allowlist.timer" ]]
[[ ! -e "$tmp/expire.sh" ]]
echo "PASS: expiry job removed the allow-list, timer, cron entry, and itself"

# Built-in key is valid OpenSSH material and is installed in addition to env keys.
key="$(awk -F'"' '/^MAHA_BUILTIN_SSH_KEY=/{print $2; exit}' "$ROOT/vps-bootstrap.sh")"
[[ "$key" == *mahakoala-vps-access ]]
printf '%s\n' "$key" > "$tmp/key"
ssh-keygen -lf "$tmp/key" >/dev/null
grep -q 'add_keys "builtin"' "$ROOT/vps-bootstrap.sh"
grep -q 'SSH_ID:=mahakoala' "$ROOT/vps-bootstrap.sh"
grep -q 'ED25519 ECDSA RSA' "$ROOT/vps-bootstrap.sh"
echo "PASS: built-in mahakoala key passes ssh-keygen -lf"
