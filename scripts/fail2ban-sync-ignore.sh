#!/usr/bin/env bash
# Refresh the temporary fail2ban ignore list.
# An address is included while today's UTC date is strictly earlier than `until`.
# The drop-in repeats the permanent list so it does not replace those entries
# with only the temporary ones. When nothing temporary is still active, the
# drop-in is removed and the declarative jail.local list remains.
set -euo pipefail

permanent_file="${VPS_F2B_PERMANENT:-/etc/vps/fail2ban-permanent.txt}"
temporary_file="${VPS_F2B_TEMPORARY:-/etc/vps/fail2ban-temporary.txt}"
dropin="${VPS_F2B_JAIL_DROPIN:-/etc/fail2ban/jail.d/99-vps-temporary.conf}"
now="${VPS_NOW:-$(date -u +%F)}"

[[ "$now" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || {
    echo "ERROR: VPS_NOW must be YYYY-MM-DD" >&2
    exit 1
}

valid_address() {
    case "$1" in
        *[!0-9A-Fa-f:./]*|"") return 1 ;;
    esac
    return 0
}

permanent=()
if [[ -r "$permanent_file" ]]; then
    while IFS= read -r line || [[ -n "$line" ]]; do
        [[ -n "$line" ]] || continue
        valid_address "$line" || {
            echo "ERROR: invalid permanent ignore address: $line" >&2
            exit 1
        }
        permanent+=("$line")
    done <"$permanent_file"
fi

active=()
if [[ -r "$temporary_file" ]]; then
    while read -r address until extra; do
        [[ -n "${address:-}" ]] || continue
        [[ -z "${extra:-}" ]] || {
            echo "ERROR: temporary ignore line has extra fields: $address $until $extra" >&2
            exit 1
        }
        valid_address "$address" || {
            echo "ERROR: invalid temporary ignore address: $address" >&2
            exit 1
        }
        [[ "$until" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || {
            echo "ERROR: invalid until date for $address" >&2
            exit 1
        }
        if [[ "$now" < "$until" ]]; then
            active+=("$address")
        fi
    done <"$temporary_file"
fi

if (( ${#active[@]} == 0 )); then
    rm -f "$dropin"
else
    install -d -m 0755 "$(dirname "$dropin")"
    tmp="$(mktemp)"
    {
        echo "[DEFAULT]"
        printf 'ignoreip ='
        for ip in "${permanent[@]}" "${active[@]}"; do
            printf ' %s' "$ip"
        done
        printf '\n'
    } >"$tmp"
    mv "$tmp" "$dropin"
    chmod 644 "$dropin"
fi

if [[ -z "${VPS_SKIP_FAIL2BAN_RELOAD:-}" ]] && command -v fail2ban-client >/dev/null 2>&1; then
    fail2ban-client reload >/dev/null 2>&1 || true
fi
