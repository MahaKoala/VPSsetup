#!/usr/bin/env bash
# fail2ban ignorecommand helper. Exit 0 means "ignore this IP".
# Exit non-zero means do not ignore (fail closed).
#
# Ignore only when the IP is a current A/AAAA address of a configured host,
# or the IP's PTR name is one of those hosts and that name forward-resolves
# back to the same IP. A PTR alone is not enough.
#
# Hostnames come from FAIL2BAN_IGNORE_HOSTS or one name per line in
# FAIL2BAN_IGNORE_HOSTS_FILE. There is no built-in hostname.
set -u

budget="${FAIL2BAN_DNS_BUDGET:-3}"
self="${BASH_SOURCE[0]}"
if [[ "${1:-}" != "--check" ]]; then
    [[ $# -ge 1 && -n "${1:-}" ]] || exit 1
    if [[ -z "${FAIL2BAN_IGNORE_INNER:-}" ]]; then
        export FAIL2BAN_IGNORE_INNER=1
        timeout --signal=KILL "$budget" bash "$self" --check "$1" >/dev/null 2>&1
        rc=$?
        [[ "$rc" -eq 0 ]] && exit 0
        exit 1
    fi
    exit 1
fi

ip="${2:-}"
[[ -n "$ip" ]] || exit 1

hosts_file="${FAIL2BAN_IGNORE_HOSTS_FILE:-/etc/vps/fail2ban-ignore-hosts}"
if [[ -z "${FAIL2BAN_IGNORE_HOSTS+x}" && -r "$hosts_file" ]]; then
    FAIL2BAN_IGNORE_HOSTS="$(tr '\n' ' ' <"$hosts_file")"
fi
if [[ -z "${FAIL2BAN_IGNORE_HOSTS+x}" ]]; then
    exit 1
fi
# Trim so a blank file does not count as configured.
FAIL2BAN_IGNORE_HOSTS="${FAIL2BAN_IGNORE_HOSTS#"${FAIL2BAN_IGNORE_HOSTS%%[![:space:]]*}"}"
FAIL2BAN_IGNORE_HOSTS="${FAIL2BAN_IGNORE_HOSTS%"${FAIL2BAN_IGNORE_HOSTS##*[![:space:]]}"}"
[[ -n "${FAIL2BAN_IGNORE_HOSTS}" ]] || exit 1

command -v getent >/dev/null 2>&1 || exit 1
command -v timeout >/dev/null 2>&1 || exit 1

case "$ip" in
    *[!0-9A-Fa-f:.]*|"") exit 1 ;;
esac
if [[ "$ip" != *.* && "$ip" != *:* ]]; then
    exit 1
fi

dns_timeout="${FAIL2BAN_DNS_TIMEOUT:-1}"
deadline=$((SECONDS + budget))

norm_host() {
    local name="${1,,}"
    name="${name%.}"
    printf '%s' "$name"
}

run_getent() {
    local remain=$((deadline - SECONDS))
    (( remain > 0 )) || return 1
    if (( remain > dns_timeout )); then
        remain="$dns_timeout"
    fi
    timeout --signal=KILL "$remain" getent "$@" 2>/dev/null
}

ip_equal() {
    local left="$1" right="$2"
    [[ "${left,,}" == "${right,,}" ]] && return 0
    command -v python3 >/dev/null 2>&1 || return 1
    python3 - "$left" "$right" <<'PY'
import ipaddress, sys
try:
    same = ipaddress.ip_address(sys.argv[1]) == ipaddress.ip_address(sys.argv[2])
except ValueError:
    sys.exit(1)
sys.exit(0 if same else 1)
PY
}

resolve_forward() {
    local host="$1" line addr out
    out="$(run_getent ahosts "$host" || true)"
    if [[ -z "$out" ]]; then
        out="$(run_getent hosts "$host" || true)"
    fi
    while IFS= read -r line; do
        [[ -n "$line" ]] || continue
        addr="${line%%[[:space:]]*}"
        [[ "$addr" =~ ^[0-9A-Fa-f:.]+$ ]] || continue
        printf '%s\n' "$addr"
    done <<<"$out"
}

host_has_ip() {
    local host="$1" addr
    while IFS= read -r addr; do
        [[ -n "$addr" ]] || continue
        ip_equal "$ip" "$addr" && return 0
    done < <(resolve_forward "$host" | sort -u)
    return 1
}

hosts_norm=()
# shellcheck disable=SC2086
for raw in $FAIL2BAN_IGNORE_HOSTS; do
    name="$(norm_host "$raw")"
    [[ -n "$name" ]] || continue
    hosts_norm+=("$name")
    if host_has_ip "$name"; then
        exit 0
    fi
done
(( ${#hosts_norm[@]} )) || exit 1

ptr_line="$(run_getent hosts "$ip" || true)"
ptr_name="$(printf '%s\n' "$ptr_line" | awk 'NF >= 2 {print $2; exit}')"
[[ -n "$ptr_name" ]] || exit 1
ptr_name="$(norm_host "$ptr_name")"
matched=0
for name in "${hosts_norm[@]}"; do
    [[ "$ptr_name" == "$name" ]] && matched=1 && break
done
(( matched )) || exit 1
host_has_ip "$ptr_name" && exit 0
exit 1
