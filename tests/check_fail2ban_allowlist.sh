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
    FAIL2BAN_JUMP_FILE="$tmp/02-jump-ignorecommand.conf" \
    FAIL2BAN_IGNORE_HOSTS_FILE="$tmp/ignore-hosts.env" \
    FAIL2BAN_IGNORE_JUMP_BIN="$tmp/vps-fail2ban-ignore-jump" \
    FAIL2BAN_IGNORE_JUMP_SRC="$ROOT/vps-fail2ban-ignore-jump.sh" \
    FAIL2BAN_TAILNET_FILE="$tmp/01-tailnet-allowlist.conf" \
    FAIL2BAN_OWNER_EXPIRED_MARKER="$tmp/expired-marker" \
    FAIL2BAN_IGNOREIP="${FAIL2BAN_IGNOREIP:-108.227.210.79}" \
    FAIL2BAN_IGNOREIP_UNTIL="2027-03-15" \
    FAIL2BAN_IGNORE_TAILNET="${FAIL2BAN_IGNORE_TAILNET:-1}" \
    INSTALL_TAILSCALE="${INSTALL_TAILSCALE:-1}" \
    FAIL2BAN_NOW="$1" \
    FAIL2BAN_SKIP_EXPIRY_JOB=1 \
    FAIL2BAN_SKIP_SYSTEMCTL=1 \
    bash -c "$fn"$'\n''sync_fail2ban_owner_allowlist'
}
union='127.0.0.1/8 ::1 108.227.210.79 100.64.0.0/10 fd7a:115c:a1e0::/48'
tailnet_only='127.0.0.1/8 ::1 100.64.0.0/10 fd7a:115c:a1e0::/48'

run_sync 2026-12-15
grep -q '^\[DEFAULT\]$' "$tmp/00-owner-allowlist.conf"
grep -qx "ignoreip = ${union}" "$tmp/00-owner-allowlist.conf"
grep -qx "ignoreip = ${union}" "$tmp/01-tailnet-allowlist.conf"
grep -q '^ignorecommand = ' "$tmp/02-jump-ignorecommand.conf"
if grep -q '^ignoreip ' "$tmp/02-jump-ignorecommand.conf"; then
    echo "FAIL: jump ignorecommand file also sets ignoreip" >&2
    exit 1
fi
echo "PASS: owner+tailnet union written before 2027-03-15 (both jail.d files)"

run_sync 2027-03-14
grep -q '108.227.210.79' "$tmp/00-owner-allowlist.conf"
echo "PASS: allow-list still present on 2027-03-14"

run_sync 2027-03-15
[[ ! -e "$tmp/00-owner-allowlist.conf" ]]
grep -qx "ignoreip = ${tailnet_only}" "$tmp/01-tailnet-allowlist.conf"
if grep -q '108.227.210.79' "$tmp/01-tailnet-allowlist.conf"; then
    echo "FAIL: owner IP survived in the tailnet file" >&2
    exit 1
fi
echo "PASS: on 2027-03-15 the owner file is gone and the tailnet ranges stay"

run_sync 2026-12-15
[[ -f "$tmp/00-owner-allowlist.conf" ]]
run_sync 2027-03-16
[[ ! -e "$tmp/00-owner-allowlist.conf" ]]
grep -qx "ignoreip = ${tailnet_only}" "$tmp/01-tailnet-allowlist.conf"
echo "PASS: after the until date only the tailnet allow-list remains"

FAIL2BAN_IGNORE_TAILNET=0 INSTALL_TAILSCALE=0 run_sync 2027-03-16
[[ ! -e "$tmp/00-owner-allowlist.conf" ]]
[[ ! -e "$tmp/01-tailnet-allowlist.conf" ]]
echo "PASS: neither allow-list file when Tailscale and the tailnet flag are off"
unset FAIL2BAN_IGNORE_TAILNET INSTALL_TAILSCALE

printf 'FAIL2BAN_IGNOREIP=%q\nFAIL2BAN_IGNOREIP_UNTIL=%q\n' '108.227.210.79' '2027-03-15' > "$tmp/expired-marker"
rm -f "$tmp/00-owner-allowlist.conf"
run_sync 2026-12-15
[[ ! -e "$tmp/00-owner-allowlist.conf" ]]
[[ -f "$tmp/01-tailnet-allowlist.conf" ]]
[[ -f "$tmp/02-jump-ignorecommand.conf" ]]
echo "PASS: matching expiry marker does not recreate the owner allow-list"
rm -f "$tmp/expired-marker"
FAIL2BAN_IGNOREIP=203.0.113.8 run_sync 2026-12-15
grep -q '203.0.113.8' "$tmp/00-owner-allowlist.conf"
echo "PASS: a different owner IP is a new allow-list"
unset FAIL2BAN_IGNOREIP

# Expiry job: before the date it leaves the file; on the date it deletes it and itself.
cp "$ROOT/vps-fail2ban-allowlist-expire.sh" "$tmp/expire.sh"
chmod 700 "$tmp/expire.sh"
printf '%s\n' '[DEFAULT]' 'ignoreip = 127.0.0.1/8 ::1 108.227.210.79' > "$tmp/00-owner-allowlist.conf"
mkdir -p "$tmp/units"
printf '%s\n' 'timer' > "$tmp/units/vps-fail2ban-allowlist.timer"
printf '%s\n' '15 0 * * * root /usr/local/sbin/vps-fail2ban-allowlist-expire.sh' > "$tmp/cron"
FAIL2BAN_ALLOWLIST_FILE="$tmp/00-owner-allowlist.conf" \
FAIL2BAN_ALLOWLIST_STATE="$tmp/state.env" \
FAIL2BAN_OWNER_EXPIRED_MARKER="$tmp/expired-marker" \
FAIL2BAN_CRON_FILE="$tmp/cron" \
FAIL2BAN_UNIT_DIR="$tmp/units" \
FAIL2BAN_IGNOREIP_UNTIL="2027-03-15" \
FAIL2BAN_IGNOREIP="108.227.210.79" \
FAIL2BAN_NOW="2027-03-14" \
FAIL2BAN_SKIP_SYSTEMCTL=1 \
bash "$tmp/expire.sh"
[[ -f "$tmp/00-owner-allowlist.conf" ]]
[[ -f "$tmp/expire.sh" ]]
[[ -f "$tmp/cron" ]]
echo "PASS: expiry job is a no-op before the until date"

printf '%s\n' '[DEFAULT]' "ignoreip = ${union}" > "$tmp/01-tailnet-allowlist.conf"
FAIL2BAN_ALLOWLIST_FILE="$tmp/00-owner-allowlist.conf" \
FAIL2BAN_TAILNET_FILE="$tmp/01-tailnet-allowlist.conf" \
FAIL2BAN_ALLOWLIST_STATE="$tmp/state.env" \
FAIL2BAN_OWNER_EXPIRED_MARKER="$tmp/expired-marker" \
FAIL2BAN_CRON_FILE="$tmp/cron" \
FAIL2BAN_UNIT_DIR="$tmp/units" \
FAIL2BAN_IGNOREIP_UNTIL="2027-03-15" \
FAIL2BAN_IGNOREIP="108.227.210.79" \
FAIL2BAN_IGNORE_TAILNET=1 \
FAIL2BAN_NOW="2027-03-15" \
FAIL2BAN_SKIP_SYSTEMCTL=1 \
FAIL2BAN_EXPIRE_REMOVE_SELF=1 \
bash "$tmp/expire.sh"
[[ ! -e "$tmp/00-owner-allowlist.conf" ]]
[[ ! -e "$tmp/cron" ]]
[[ ! -e "$tmp/units/vps-fail2ban-allowlist.timer" ]]
[[ ! -e "$tmp/expire.sh" ]]
printf '%s\n' '[DEFAULT]' 'ignorecommand = /usr/local/sbin/vps-fail2ban-ignore-jump <ip>' > "$tmp/02-jump-ignorecommand.conf"
printf 'FAIL2BAN_IGNORE_HOSTS=%q\n' 'jump.mahakoala.net' > "$tmp/ignore-hosts.env"
# The expiry job above already ran; re-check that a sibling jump file is not
# in its delete list by running a fresh copy against the same directory.
cp "$ROOT/vps-fail2ban-allowlist-expire.sh" "$tmp/expire-keep.sh"
chmod 700 "$tmp/expire-keep.sh"
printf '%s\n' '[DEFAULT]' "ignoreip = ${union}" > "$tmp/00-owner-allowlist.conf"
FAIL2BAN_ALLOWLIST_FILE="$tmp/00-owner-allowlist.conf" \
FAIL2BAN_TAILNET_FILE="$tmp/01-tailnet-allowlist.conf" \
FAIL2BAN_ALLOWLIST_STATE="$tmp/state.env" \
FAIL2BAN_CRON_FILE="$tmp/cron" \
FAIL2BAN_UNIT_DIR="$tmp/units" \
FAIL2BAN_OWNER_EXPIRED_MARKER="$tmp/expired-marker" \
FAIL2BAN_IGNOREIP="108.227.210.79" \
FAIL2BAN_IGNOREIP_UNTIL="2027-03-15" \
FAIL2BAN_IGNORE_TAILNET=1 \
FAIL2BAN_NOW="2027-03-15" \
FAIL2BAN_SKIP_SYSTEMCTL=1 \
bash "$tmp/expire-keep.sh"
[[ -f "$tmp/02-jump-ignorecommand.conf" ]]
[[ -f "$tmp/ignore-hosts.env" ]]
grep -q '108.227.210.79' "$tmp/expired-marker"
grep -q '2027-03-15' "$tmp/expired-marker"
grep -qx "ignoreip = ${tailnet_only}" "$tmp/01-tailnet-allowlist.conf"
if grep -q '108.227.210.79' "$tmp/01-tailnet-allowlist.conf"; then
    echo "FAIL: expiry job left the owner IP in the tailnet file" >&2
    exit 1
fi
echo "PASS: expiry job removed the owner list and itself, and kept the tailnet ranges"

# Built-in key is valid OpenSSH material and is installed in addition to env keys.
key="$(awk -F'"' '/^MAHA_BUILTIN_SSH_KEY=/{print $2; exit}' "$ROOT/vps-bootstrap.sh")"
[[ "$key" == *mahakoala-vps-access ]]
printf '%s\n' "$key" > "$tmp/key"
ssh-keygen -lf "$tmp/key" >/dev/null
grep -q 'add_keys "builtin"' "$ROOT/vps-bootstrap.sh"
grep -q 'SSH_ID:=mahakoala' "$ROOT/vps-bootstrap.sh"
grep -q 'ED25519 ECDSA RSA' "$ROOT/vps-bootstrap.sh"
echo "PASS: built-in mahakoala key passes ssh-keygen -lf"
