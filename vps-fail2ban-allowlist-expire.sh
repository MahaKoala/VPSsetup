#!/usr/bin/env bash
# Remove the owner fail2ban allow-list on or after FAIL2BAN_IGNOREIP_UNTIL.
# Idempotent. After it expires the list, it reloads fail2ban and deletes
# its timer, cron entry, and itself.
set -Eeuo pipefail

ALLOWLIST="${FAIL2BAN_ALLOWLIST_FILE:-/etc/fail2ban/jail.d/00-owner-allowlist.conf}"
TAILNET_FILE="${FAIL2BAN_TAILNET_FILE:-/etc/fail2ban/jail.d/01-tailnet-allowlist.conf}"
STATE="${FAIL2BAN_ALLOWLIST_STATE:-/etc/vps/fail2ban-allowlist.env}"
CRON_FILE="${FAIL2BAN_CRON_FILE:-/etc/cron.d/vps-fail2ban-allowlist}"
UNIT_DIR="${FAIL2BAN_UNIT_DIR:-/etc/systemd/system}"
TIMER_NAME="vps-fail2ban-allowlist.timer"
TAILNET_RANGES="100.64.0.0/10 fd7a:115c:a1e0::/48"

env_until="${FAIL2BAN_IGNOREIP_UNTIL-}"
env_tailnet="${FAIL2BAN_IGNORE_TAILNET-}"
env_ip="${FAIL2BAN_IGNOREIP-}"
if [[ -r "$STATE" ]]; then
    # shellcheck disable=SC1090
    source "$STATE"
fi
[[ -n "$env_until" ]] && FAIL2BAN_IGNOREIP_UNTIL="$env_until"
[[ -n "$env_tailnet" ]] && FAIL2BAN_IGNORE_TAILNET="$env_tailnet"
[[ -n "$env_ip" ]] && FAIL2BAN_IGNOREIP="$env_ip"
UNTIL="${FAIL2BAN_IGNOREIP_UNTIL:-2027-03-15}"
TODAY="${FAIL2BAN_NOW:-$(date +%Y-%m-%d)}"
KEEP_TAILNET=0
[[ "${FAIL2BAN_IGNORE_TAILNET:-0}" == "1" || "${FAIL2BAN_IGNORE_TAILNET:-0}" == "true" || "${FAIL2BAN_IGNORE_TAILNET:-0}" == "yes" ]] && KEEP_TAILNET=1

[[ "$UNTIL" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || {
    echo "ERROR: FAIL2BAN_IGNOREIP_UNTIL must be YYYY-MM-DD (got ${UNTIL})" >&2
    exit 1
}
[[ "$TODAY" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || {
    echo "ERROR: FAIL2BAN_NOW must be YYYY-MM-DD (got ${TODAY})" >&2
    exit 1
}

if [[ "$TODAY" < "$UNTIL" ]]; then
    echo "fail2ban owner allow-list still valid until ${UNTIL} (today ${TODAY})."
    exit 0
fi

echo "fail2ban owner allow-list expired on ${UNTIL} (today ${TODAY}). Removing it."
marker="${FAIL2BAN_OWNER_EXPIRED_MARKER:-/var/lib/vps/fail2ban-owner-allowlist-expired}"
mkdir -p "$(dirname "$marker")"
{
    printf 'FAIL2BAN_IGNOREIP=%q\n' "${FAIL2BAN_IGNOREIP:-}"
    printf 'FAIL2BAN_IGNOREIP_UNTIL=%q\n' "$UNTIL"
} > "$marker"
chmod 644 "$marker"
rm -f "$ALLOWLIST"
if (( KEEP_TAILNET )); then
    mkdir -p "$(dirname "$TAILNET_FILE")"
    printf '[DEFAULT]\nignoreip = 127.0.0.1/8 ::1 %s\n' "$TAILNET_RANGES" > "$TAILNET_FILE"
    chmod 644 "$TAILNET_FILE"
    echo "fail2ban tailnet allow-list kept after owner expiry: 127.0.0.1/8 ::1 ${TAILNET_RANGES}"
else
    rm -f "$TAILNET_FILE"
fi
rm -f "$STATE"

if [[ "${FAIL2BAN_SKIP_SYSTEMCTL:-}" != "1" ]] && command -v systemctl >/dev/null 2>&1; then
    if systemctl is-active --quiet fail2ban 2>/dev/null; then
        systemctl reload fail2ban >/dev/null 2>&1 || systemctl restart fail2ban >/dev/null 2>&1 || true
    fi
    systemctl disable --now "$TIMER_NAME" >/dev/null 2>&1 || true
    systemctl daemon-reload >/dev/null 2>&1 || true
fi
rm -f "$CRON_FILE" \
    "${UNIT_DIR}/vps-fail2ban-allowlist.service" \
    "${UNIT_DIR}/${TIMER_NAME}" || true

self="$(readlink -f "$0" 2>/dev/null || printf '%s' "$0")"
if [[ "$self" == /usr/local/sbin/vps-fail2ban-allowlist-expire.sh || "${FAIL2BAN_EXPIRE_REMOVE_SELF:-}" == "1" ]]; then
    rm -f "$self"
fi
echo "fail2ban owner allow-list expiry job removed."
