#!/usr/bin/env bash
# After do-release-upgrade, Ubuntu disables Tailscale's apt source and leaves
# a commented stub for the old codename. A harden re-run must refresh the
# official repo for the current codename without touching a joined node.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
HARDEN="$ROOT/vps-harden.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

fail() { echo "FAIL: $*" >&2; exit 1; }

extract_fns() {
    awk '
        $0 ~ "^vps_tailscale_[A-Za-z0-9_]*\\(\\)" {p=1}
        p {print}
        p && /^}$/ {print ""; p=0}
    ' "$HARDEN"
}

fns="$(extract_fns)"
[[ -n "$fns" ]] || fail "vps_tailscale_* helpers are missing from vps-harden.sh"
grep -q 'vps_tailscale_repair_apt_source()' <<<"$fns" \
    || fail "vps_tailscale_repair_apt_source was not extracted"

write_os() {
    local dest="$1" id="$2" version="$3" codename="$4" ubuntu="${5:-}"
    {
        printf 'ID=%s\n' "$id"
        printf 'VERSION_ID=%s\n' "$version"
        printf 'VERSION_CODENAME=%s\n' "$codename"
        if [[ -n "$ubuntu" ]]; then
            printf 'UBUNTU_CODENAME=%s\n' "$ubuntu"
        fi
    } > "$dest"
}

make_fakes() {
    local bin="$1"
    mkdir -p "$bin"
    cat > "$bin/curl" <<'EOF'
#!/bin/bash
url=""
out=""
args=("$@")
i=0
while [[ $i -lt ${#args[@]} ]]; do
    case "${args[$i]}" in
        -o)
            out="${args[$((i + 1))]}"
            i=$((i + 2))
            ;;
        --retry|--connect-timeout|--max-time|--retry-delay)
            i=$((i + 2))
            ;;
        -*) i=$((i + 1)) ;;
        *) url="${args[$i]}"; i=$((i + 1)) ;;
    esac
done
printf '%s\n' "$url" >> "${CURL_LOG:?}"
if [[ "$url" == *".noarmor.gpg" ]]; then
    payload="fake-tailscale-keyring"
elif [[ "$url" == *".tailscale-keyring.list" ]]; then
    family="$(sed -n 's|.*/stable/\([^/]*\)/.*|\1|p' <<<"$url")"
    suite="$(basename "$url" .tailscale-keyring.list)"
    payload="# Tailscale packages for ${family} ${suite}
deb [signed-by=/usr/share/keyrings/tailscale-archive-keyring.gpg] https://pkgs.tailscale.com/stable/${family} ${suite} main"
else
    echo "unexpected curl url: $url" >&2
    exit 1
fi
if [[ -n "$out" ]]; then
    printf '%s\n' "$payload" > "$out"
else
    printf '%s\n' "$payload"
fi
EOF
    cat > "$bin/apt-get" <<'EOF'
#!/bin/bash
echo "$*" >> "${APT_LOG:?}"
exit 0
EOF
    cat > "$bin/tailscale" <<'EOF'
#!/bin/bash
echo "$*" >> "${TS_LOG:?}"
case "${1:-}" in
    status) echo "100.64.0.1 testhost"; exit 0 ;;
    logout|up|down) echo "tailscale $1 must not run during apt repair" >&2; exit 1 ;;
esac
exit 0
EOF
    chmod +x "$bin"/*
}

make_fakes "$tmp/fake"

run_repair() {
    local body="$1"
    {
        printf '%s\n' '#!/bin/bash' 'set -euo pipefail'
        printf '%s\n' "$fns"
        printf '%s\n' "$body"
    } > "$tmp/repair.sh"
    chmod +x "$tmp/repair.sh"
    : > "$tmp/curl.log"
    : > "$tmp/apt.log"
    : > "$tmp/ts.log"
    PATH="$tmp/fake:$PATH" \
    CURL_LOG="$tmp/curl.log" \
    APT_LOG="$tmp/apt.log" \
    TS_LOG="$tmp/ts.log" \
    OS_RELEASE_FILE="$tmp/os-release" \
    VPS_TAILSCALE_APT_DIR="$tmp/sources.list.d" \
    VPS_TAILSCALE_KEYRING="$tmp/tailscale-archive-keyring.gpg" \
    INSTALL_TAILSCALE="${INSTALL_TAILSCALE:-1}" \
        bash "$tmp/repair.sh"
}

mkdir -p "$tmp/sources.list.d"
write_os "$tmp/os-release" ubuntu 26.04 resolute resolute

# Post-upgrade leftover: commented noble stub plus the disabled original.
cat > "$tmp/sources.list.d/tailscale.list" <<'EOF'
# Tailscale packages for ubuntu noble
# deb [signed-by=/usr/share/keyrings/tailscale-archive-keyring.gpg] https://pkgs.tailscale.com/stable/ubuntu noble main
EOF
cat > "$tmp/sources.list.d/tailscale.list.disabled" <<'EOF'
# Tailscale packages for ubuntu noble
deb [signed-by=/usr/share/keyrings/tailscale-archive-keyring.gpg] https://pkgs.tailscale.com/stable/ubuntu noble main
EOF

run_repair 'INSTALL_TAILSCALE=1 vps_tailscale_repair_apt_source'
grep -q 'https://pkgs.tailscale.com/stable/ubuntu/resolute.noarmor.gpg' "$tmp/curl.log" \
    || fail "repair did not fetch the resolute keyring: $(cat "$tmp/curl.log")"
grep -q 'https://pkgs.tailscale.com/stable/ubuntu/resolute.tailscale-keyring.list' "$tmp/curl.log" \
    || fail "repair did not fetch the resolute list: $(cat "$tmp/curl.log")"
grep -Eq '^[[:space:]]*deb[[:space:]].*pkgs.tailscale.com/stable/ubuntu[[:space:]]+resolute[[:space:]]' \
    "$tmp/sources.list.d/tailscale.list" \
    || fail "tailscale.list was not rewritten for resolute:
$(cat "$tmp/sources.list.d/tailscale.list")"
if grep -q 'noble' "$tmp/sources.list.d/tailscale.list"; then
    fail "rewritten tailscale.list still mentions noble"
fi
[[ ! -e "$tmp/sources.list.d/tailscale.list.disabled" ]] \
    || fail "stale tailscale.list.disabled was left behind"
[[ "$(<"$tmp/tailscale-archive-keyring.gpg")" == "fake-tailscale-keyring" ]] \
    || fail "keyring was not refreshed"
if grep -Eq 'logout|up|down' "$tmp/ts.log"; then
    fail "apt repair invoked tailscale session commands: $(cat "$tmp/ts.log")"
fi
echo "PASS: disabled noble stub is rewritten for resolute and the joined node is left alone"

first_list="$(cat "$tmp/sources.list.d/tailscale.list")"
first_key="$(cat "$tmp/tailscale-archive-keyring.gpg")"
: > "$tmp/curl.log"
run_repair 'INSTALL_TAILSCALE=1 vps_tailscale_repair_apt_source'
[[ ! -s "$tmp/curl.log" ]] || fail "idempotent re-run downloaded the repo again: $(cat "$tmp/curl.log")"
[[ "$first_list" == "$(cat "$tmp/sources.list.d/tailscale.list")" ]] \
    || fail "idempotent re-run changed tailscale.list"
[[ "$first_key" == "$(cat "$tmp/tailscale-archive-keyring.gpg")" ]] \
    || fail "idempotent re-run changed the keyring"
echo "PASS: a current resolute source is left unchanged on re-run"

# Active source pinned to the previous codename.
cat > "$tmp/sources.list.d/tailscale.list" <<'EOF'
# Tailscale packages for ubuntu noble
deb [signed-by=/usr/share/keyrings/tailscale-archive-keyring.gpg] https://pkgs.tailscale.com/stable/ubuntu noble main
EOF
run_repair 'INSTALL_TAILSCALE=1 vps_tailscale_repair_apt_source'
grep -Eq '^[[:space:]]*deb[[:space:]].*resolute' "$tmp/sources.list.d/tailscale.list" \
    || fail "active noble source was not moved to resolute"
echo "PASS: an active source pinned to the previous codename is refreshed"

# Missing source entirely.
rm -f "$tmp/sources.list.d/tailscale.list" "$tmp/sources.list.d/tailscale.sources"
run_repair 'INSTALL_TAILSCALE=1 vps_tailscale_repair_apt_source'
grep -Eq '^[[:space:]]*deb[[:space:]].*resolute' "$tmp/sources.list.d/tailscale.list" \
    || fail "missing Tailscale apt source was not restored"
echo "PASS: a missing Tailscale apt source is restored for the current codename"

# deb822 source disabled after the upgrade.
rm -f "$tmp/sources.list.d/tailscale.list"
cat > "$tmp/sources.list.d/tailscale.sources" <<'EOF'
Types: deb
URIs: https://pkgs.tailscale.com/stable/ubuntu
Suites: noble
Components: main
Enabled: no
Signed-By: /usr/share/keyrings/tailscale-archive-keyring.gpg
EOF
run_repair 'INSTALL_TAILSCALE=1 vps_tailscale_repair_apt_source'
if [[ -f "$tmp/sources.list.d/tailscale.sources" ]] && grep -qiE '^Enabled:[[:space:]]*no' "$tmp/sources.list.d/tailscale.sources"; then
    fail "disabled tailscale.sources was left Enabled: no"
fi
if [[ -f "$tmp/sources.list.d/tailscale.list" ]]; then
    grep -Eq '^[[:space:]]*deb[[:space:]].*resolute' "$tmp/sources.list.d/tailscale.list" \
        || fail "deb822 repair did not write a resolute list"
elif [[ -f "$tmp/sources.list.d/tailscale.sources" ]]; then
    grep -q 'Suites: resolute' "$tmp/sources.list.d/tailscale.sources" \
        || fail "deb822 repair did not write Suites: resolute"
else
    fail "deb822 repair left neither tailscale.list nor tailscale.sources"
fi
echo "PASS: a disabled tailscale.sources file is refreshed for the current codename"

# Debian uses VERSION_CODENAME and the debian suite.
write_os "$tmp/os-release" debian 13 trixie
rm -f "$tmp/sources.list.d/tailscale.list" "$tmp/sources.list.d/tailscale.sources"
cat > "$tmp/sources.list.d/tailscale.list" <<'EOF'
# deb [signed-by=/usr/share/keyrings/tailscale-archive-keyring.gpg] https://pkgs.tailscale.com/stable/debian bookworm main
EOF
run_repair 'INSTALL_TAILSCALE=1 vps_tailscale_repair_apt_source'
grep -q 'https://pkgs.tailscale.com/stable/debian/trixie.tailscale-keyring.list' "$tmp/curl.log" \
    || fail "Debian repair did not fetch the trixie list: $(cat "$tmp/curl.log")"
grep -Eq '^[[:space:]]*deb[[:space:]].*pkgs.tailscale.com/stable/debian[[:space:]]+trixie[[:space:]]' \
    "$tmp/sources.list.d/tailscale.list" \
    || fail "Debian tailscale.list was not rewritten for trixie"
echo "PASS: Debian bookworm leftovers are rewritten for trixie"

# INSTALL_TAILSCALE=0 must not touch apt sources.
write_os "$tmp/os-release" ubuntu 26.04 resolute resolute
cat > "$tmp/sources.list.d/tailscale.list" <<'EOF'
# commented stub
EOF
: > "$tmp/curl.log"
run_repair 'INSTALL_TAILSCALE=0 vps_tailscale_repair_apt_source'
[[ ! -s "$tmp/curl.log" ]] || fail "INSTALL_TAILSCALE=0 still refreshed the Tailscale repo"
grep -q 'commented stub' "$tmp/sources.list.d/tailscale.list" \
    || fail "INSTALL_TAILSCALE=0 rewrote tailscale.list"
echo "PASS: INSTALL_TAILSCALE=0 skips Tailscale apt repair"

grep -q 'vps_tailscale_repair_apt_source' "$HARDEN" \
    || fail "vps-harden.sh does not call the Tailscale apt repair helper"
echo "PASS: Tailscale apt source repair"
