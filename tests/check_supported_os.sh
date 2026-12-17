#!/usr/bin/env bash
# Official installer OS gate: Ubuntu through 26.04 LTS and 26.10, Debian 12 and 13.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

grep -q '26.04 LTS, and 26.10' "$ROOT/vps-bootstrap.sh"
grep -q '26.04 LTS, and 26.10' "$ROOT/vps-init.sh"
grep -q 'Debian 12/13' "$ROOT/vps-init.sh"
grep -q 'RHEL, Rocky, SLES, and Fedora are' "$ROOT/vps-init.sh"

write_release() {
    local file="$1" id="$2" version="$3" codename="$4" like="${5:-}"
    {
        printf 'ID=%s\n' "$id"
        printf 'VERSION_ID=%s\n' "$version"
        printf 'VERSION_CODENAME=%s\n' "$codename"
        if [[ -n "$like" ]]; then
            printf 'ID_LIKE=%s\n' "$like"
        fi
    } > "$file"
}

accept() {
    local file="$1" label="$2"
    if ! OS_RELEASE_FILE="$file" bash "$ROOT/vps-bootstrap.sh" --check-os; then
        echo "FAIL: $label was refused" >&2
        exit 1
    fi
}

refuse() {
    local file="$1" label="$2"
    if OS_RELEASE_FILE="$file" bash "$ROOT/vps-bootstrap.sh" --check-os >/dev/null 2>&1; then
        echo "FAIL: $label was accepted" >&2
        exit 1
    fi
}

write_release "$tmp/u2204" ubuntu 22.04 jammy debian
write_release "$tmp/u2404" ubuntu 24.04 noble debian
write_release "$tmp/u2604" ubuntu 26.04 resolute debian
write_release "$tmp/u2610" ubuntu 26.10 stonking debian
write_release "$tmp/d12" debian 12 bookworm
write_release "$tmp/d13" debian 13 trixie
write_release "$tmp/d11" debian 11 bullseye
write_release "$tmp/rhel" rhel 10.1 "" fedora

accept "$tmp/u2204" "Ubuntu 22.04"
accept "$tmp/u2404" "Ubuntu 24.04"
accept "$tmp/u2604" "Ubuntu 26.04 LTS"
accept "$tmp/u2610" "Ubuntu 26.10"
accept "$tmp/d12" "Debian 12"
accept "$tmp/d13" "Debian 13"
refuse "$tmp/d11" "Debian 11"
refuse "$tmp/rhel" "RHEL 10.1"
echo "PASS: Ubuntu 22.04, 24.04, 26.04 LTS, and 26.10 and Debian 12 and 13 are accepted"
