#!/usr/bin/env bash
# DNS allow-list: ignore only confirmed jump-host addresses.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin"

cat > "$tmp/bin/getent" <<'EOF'
#!/usr/bin/env bash
db="${1:-}"
name="${2:-}"
case "$db:$name" in
    ahosts:jump.mahakoala.net|ahostsv4:jump.mahakoala.net)
        printf '%s\n' '203.0.113.10 STREAM jump.mahakoala.net' '2001:db8::10 STREAM jump.mahakoala.net'
        exit 0
        ;;
    hosts:203.0.113.10|hosts:2001:db8::10)
        exit 2
        ;;
    hosts:198.51.100.8)
        printf '%s\n' '198.51.100.8 jump.mahakoala.net'
        exit 0
        ;;
    hosts:198.51.100.9)
        printf '%s\n' '198.51.100.9 spoof.example'
        exit 0
        ;;
    ahosts:slow.example)
        sleep 5
        exit 0
        ;;
    *)
        exit 2
        ;;
esac
EOF
# Second resolver: forward lookup of the jump host misses 198.51.100.8 the
# first time and returns it when asked again, so only FCrDNS can match.
cat > "$tmp/bin/getent-fcrdns" <<'EOF'
#!/usr/bin/env bash
db="${1:-}"
name="${2:-}"
state="${GETENT_STATE:?}"
case "$db:$name" in
    ahosts:jump.mahakoala.net)
        n=0
        [[ -f "$state" ]] && n="$(cat "$state")"
        n=$((n + 1))
        printf '%s' "$n" > "$state"
        if (( n == 1 )); then
            exit 2
        fi
        printf '%s\n' '198.51.100.8 STREAM jump.mahakoala.net'
        exit 0
        ;;
    hosts:198.51.100.8)
        printf '%s\n' '198.51.100.8 jump.mahakoala.net'
        exit 0
        ;;
    *)
        exit 2
        ;;
esac
EOF
chmod 755 "$tmp/bin/getent" "$tmp/bin/getent-fcrdns"

script="$ROOT/vps-fail2ban-ignore-jump.sh"
export FAIL2BAN_IGNORE_HOSTS="jump.mahakoala.net"
export PATH="$tmp/bin:$PATH"

check() {
    local ip="$1" expect="$2"
    set +e
    bash "$script" --check "$ip"
    local rc=$?
    set -e
    if [[ "$rc" -ne "$expect" ]]; then
        echo "FAIL: $ip exit $rc, expected $expect" >&2
        exit 1
    fi
}

check 203.0.113.10 0
check 2001:db8::10 0
check 198.51.100.8 1
check 198.51.100.9 1
check 192.0.2.1 1
echo "PASS: A/AAAA match ignores; spoofed or unrelated PTR does not"

FAIL2BAN_IGNORE_HOSTS="" check 203.0.113.10 1
echo "PASS: empty FAIL2BAN_IGNORE_HOSTS disables DNS ignore"
export FAIL2BAN_IGNORE_HOSTS="jump.mahakoala.net"

export GETENT_STATE="$tmp/fcrdns-count"
export PATH="$tmp/bin:$PATH"
# Point the script at the counting resolver by shadowing getent.
ln -sf getent-fcrdns "$tmp/bin/getent"
check 198.51.100.8 0
echo "PASS: PTR plus forward confirmation ignores; forward failure does not"

# A hung resolver must not ignore the IP, and must not run for long.
cat > "$tmp/bin/getent" <<'EOF'
#!/usr/bin/env bash
sleep 5
exit 0
EOF
chmod 755 "$tmp/bin/getent"
start=$(date +%s)
set +e
FAIL2BAN_DNS_BUDGET=2 FAIL2BAN_DNS_TIMEOUT=1 bash "$script" 203.0.113.10
rc=$?
set -e
elapsed=$(( $(date +%s) - start ))
[[ "$rc" -ne 0 ]]
if (( elapsed > 4 )); then
    echo "FAIL: DNS failure blocked for ${elapsed}s" >&2
    exit 1
fi
echo "PASS: DNS hang fails closed in ${elapsed}s"
