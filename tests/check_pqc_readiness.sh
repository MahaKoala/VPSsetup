#!/usr/bin/env bash
# Stage labels for vps-pqc-readiness. Mock ssh and openssl; do not install.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
REPORT="$ROOT/vps-pqc-readiness.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mockbin="$tmp/mock"
mkdir -p "$mockbin"

if grep -E 'apt-get|apt install|dnf |pacman |brew install|s_client|sshd_config|authorized_keys|id_ed25519|id_rsa|ld\.so\.conf|LD_LIBRARY_PATH|DYLD_LIBRARY_PATH' "$REPORT"; then
    echo "FAIL: readiness report is not strictly read-only" >&2
    exit 1
fi
if awk '/PQC readiness \(read-only\)/,/unset pqc_tool/' "$ROOT/VerifyChecklist.sh" | grep -q 'fail '; then
    echo "FAIL: VerifyChecklist treats the readiness report as a failure" >&2
    exit 1
fi
grep -q 'informational and does not change the result' "$ROOT/VerifyChecklist.sh"
echo "PASS: readiness report and VerifyChecklist stay read-only and non-fatal"

cat > "$mockbin/ssh" <<'EOF'
#!/bin/bash
case "${1:-}" in
    -V) printf '%s\n' "${PQC_MOCK_SSH_V:-}" >&2 ;;
    -Q)
        case "${2:-}" in
            kex) printf '%s\n' "${PQC_MOCK_KEX:-}" ;;
            key) printf '%s\n' "${PQC_MOCK_KEY:-}" ;;
            *) printf 'unexpected ssh -Q %s\n' "${2:-}" >&2; exit 3 ;;
        esac
        ;;
    *) printf 'unexpected ssh %s\n' "$*" >&2; exit 3 ;;
esac
EOF
cat > "$mockbin/openssl" <<'EOF'
#!/bin/bash
case "${1:-}" in
    version)
        case "${2:-}" in
            "") printf '%s\n' "${PQC_MOCK_OPENSSL_V:-}" ;;
            -a) printf '%s\n' "${PQC_MOCK_OPENSSL_A-${PQC_MOCK_OPENSSL_V:-}}" ;;
            *) printf 'unexpected openssl version %s\n' "$2" >&2; exit 3 ;;
        esac
        ;;
    list)
        case "${2:-}" in
            -providers)
                case "${3:-}" in
                    ""|-verbose) printf '%s\n' "${PQC_MOCK_OPENSSL_PROVIDERS:-}" ;;
                    *) printf 'unexpected openssl list %s\n' "$*" >&2; exit 3 ;;
                esac
                ;;
            *) printf 'unexpected openssl list %s\n' "$*" >&2; exit 3 ;;
        esac
        ;;
    *) printf 'unexpected openssl %s\n' "$*" >&2; exit 3 ;;
esac
EOF
chmod 755 "$mockbin/ssh" "$mockbin/openssl"

KEX_CLASSICAL=$'curve25519-sha256\ncurve25519-sha256@libssh.org\ndiffie-hellman-group-exchange-sha256'
# OpenSSH 9.9+ prints the name without the suffix. 9.0–9.8, including
# Ubuntu 24.04's OpenSSH 9.6, prints only the @openssh.com name.
KEX_SNTRUP=$'sntrup761x25519-sha512\ncurve25519-sha256\ncurve25519-sha256@libssh.org'
KEX_SNTRUP_96=$'sntrup761x25519-sha512@openssh.com\ncurve25519-sha256\ncurve25519-sha256@libssh.org'
KEX_HYBRID=$'mlkem768x25519-sha256\nsntrup761x25519-sha512\ncurve25519-sha256\ncurve25519-sha256@libssh.org'
KEY_CLASSICAL=$'ssh-ed25519\nssh-rsa\necdsa-sha2-nistp256'
KEY_MLDSA=$'ssh-ed25519\nssh-mldsa44-ed25519\nssh-rsa'
KEY_EXPERIMENTAL=$'ssh-ed25519\nssh-mldsa44-ed25519@openssh.com\nssh-mldsa44-ed25519-cert-v01@openssh.com'
KEY_ALIAS_ONLY=$'curve25519-sha256@libssh.org\nsntrup761x25519-sha512@openssh.com'
PROVIDERS_DEFAULT=$'Providers:\n  default\n    name: OpenSSL Default Provider\n    status: active'
PROVIDERS_FIPS=$'Providers:\n  default\n    name: OpenSSL Default Provider\n    status: active\n  fips\n    name: OpenSSL FIPS Provider\n    version: 3.5.4\n    status: active\n    module: FIPS 140-3 validated'
PROVIDERS_FIPS_BARE=$'Providers:\n  fips\n    name: OpenSSL FIPS Provider\n    status: active'

osfile="$tmp/os-release"
fips_off="$tmp/fips-off"
fips_on="$tmp/fips-on"
printf '0\n' > "$fips_off"
printf '1\n' > "$fips_on"
canary="$tmp/canary"
: > "$canary"
cat > "$tmp/decoy-openssl" <<EOF
#!/bin/bash
printf '%s\n' executed >> "$canary"
exit 1
EOF
cat > "$tmp/decoy-ssh" <<EOF
#!/bin/bash
printf '%s\n' executed >> "$canary"
exit 1
EOF
chmod 755 "$tmp/decoy-openssl" "$tmp/decoy-ssh"

write_os() {
    printf 'ID=%s\nVERSION_ID=%s\nPRETTY_NAME="%s"\n' "$1" "$2" "$3" > "$osfile"
}

reset_mocks() {
    export PQC_OS_RELEASE="$osfile"
    export PQC_FIPS_PROC="$fips_off"
    export PQC_HOMEBREW_SSH_CANDIDATES=""
    export PQC_HOMEBREW_OPENSSL_CANDIDATES=""
    export PQC_MOCK_SSH_V=""
    export PQC_MOCK_KEX=""
    export PQC_MOCK_KEY=""
    export PQC_MOCK_OPENSSL_V=""
    export PQC_MOCK_OPENSSL_A=""
    export PQC_MOCK_OPENSSL_PROVIDERS="$PROVIDERS_DEFAULT"
}

assert_case() {
    local name=$1 expect=$2
    shift 2
    local human json needle
    if ! human="$(PATH="$mockbin:$PATH" bash "$REPORT")"; then
        echo "FAIL: $name human report exited non-zero" >&2
        exit 1
    fi
    if ! json="$(PATH="$mockbin:$PATH" bash "$REPORT" --json)"; then
        echo "FAIL: $name JSON report exited non-zero" >&2
        exit 1
    fi
    if [[ "$human" == "{"* ]]; then
        echo "FAIL: $name human output is JSON" >&2
        exit 1
    fi
    printf '%s\n' "$human" > "$tmp/human"
    printf '%s\n' "$json" > "$tmp/json"
    python3 - "$expect" "$tmp/json" <<'PY'
import json
import sys
expect, path = sys.argv[1], sys.argv[2]
doc = json.load(open(path))
assert doc["tool"] == "vps-pqc-readiness"
assert doc["read_only"] is True
assert doc["stage"] == expect, (expect, doc["stage"], doc["gap"])
assert doc["stage"] in ("non-PQC", "hybrid", "pure")
assert set(doc["ssh"]["kex"]) == {
    "mlkem768x25519-sha256",
    "curve25519-sha256",
    "sntrup761x25519-sha512",
}
assert set(doc["ssh"]["key"]) == {
    "ssh-mldsa44-ed25519",
    "ssh-ed25519",
    "ssh-mldsa44-ed25519@openssh.com",
}
assert doc["openssl"]["tls_group"] == "X25519MLKEM768"
assert doc["openssl"]["tls_probe_ready"] is doc["openssl"]["at_least_3_5"]
if doc["stage"] == "pure":
    assert doc["ssh"]["kex"]["mlkem768x25519-sha256"] is True
    assert doc["ssh"]["key"]["ssh-mldsa44-ed25519"] is True
    assert doc["openssl"]["at_least_3_5"] is True
    assert doc["fips"]["validated"] is True
if doc["stage"] == "hybrid":
    assert doc["ssh"]["kex"]["mlkem768x25519-sha256"] is True
    assert doc["openssl"]["at_least_3_5"] is True
    assert doc["fips"]["validated"] is False or doc["ssh"]["key"]["ssh-mldsa44-ed25519"] is False
if doc["ssh"]["key"]["ssh-mldsa44-ed25519@openssh.com"] is True:
    assert doc["stage"] != "pure" or doc["ssh"]["key"]["ssh-mldsa44-ed25519"] is True
PY
    grep -q "^stage: ${expect}$" "$tmp/human"
    for needle in "$@"; do
        if ! grep -q -F -- "$needle" "$tmp/human" && ! grep -q -F -- "$needle" "$tmp/json"; then
            echo "FAIL: $name missing text: $needle" >&2
            cat "$tmp/human" >&2
            exit 1
        fi
    done
    if [[ -s "$canary" ]]; then
        echo "FAIL: $name executed a Homebrew binary" >&2
        exit 1
    fi
    echo "PASS: $name -> $expect"
}

reset_mocks
write_os ubuntu 22.04 "Ubuntu 22.04 LTS"
PQC_MOCK_SSH_V="OpenSSH_8.9p1 Ubuntu-3ubuntu0.13, OpenSSL 3.0.2 15 Mar 2022"
PQC_MOCK_KEX="$KEX_CLASSICAL"
PQC_MOCK_KEY="$KEY_CLASSICAL"
PQC_MOCK_OPENSSL_V="OpenSSL 3.0.2 15 Mar 2022"
PQC_MOCK_OPENSSL_A="$PQC_MOCK_OPENSSL_V"
assert_case "Ubuntu 22.04" non-PQC \
    "OpenSSH 8.9" \
    "does not list mlkem768x25519-sha256" \
    "OpenSSL 3.0" \
    "X25519MLKEM768" \
    "Plan a release upgrade with a snapshot." \
    '"at_least_3_5": false' \
    '"mlkem768x25519-sha256": false' \
    '"curve25519-sha256": true'

reset_mocks
write_os ubuntu 24.04 "Ubuntu 24.04.5 LTS"
PQC_MOCK_SSH_V="OpenSSH_9.6p1 Ubuntu-3ubuntu13.20, OpenSSL 3.0.13 30 Jan 2024"
PQC_MOCK_KEX="$KEX_SNTRUP_96"
PQC_MOCK_KEY="$KEY_CLASSICAL"
PQC_MOCK_OPENSSL_V="OpenSSL 3.0.13 30 Jan 2024"
PQC_MOCK_OPENSSL_A="$PQC_MOCK_OPENSSL_V"
assert_case "Ubuntu 24.04" non-PQC \
    "non-PQC for ML-KEM" \
    "sntrup761x25519-sha512@openssh.com" \
    "kex sntrup761x25519-sha512: yes" \
    "does not list mlkem768x25519-sha256" \
    "OpenSSL 3.0" \
    "Ubuntu 24.04 OpenSSH 9.6 sntrup761 + OpenSSL 3.0" \
    "-> non-PQC" \
    '"sntrup761x25519-sha512": true' \
    '"mlkem768x25519-sha256": false' \
    '"version_id": "24.04"'

reset_mocks
write_os ubuntu 26.04 "Ubuntu 26.04 LTS"
PQC_MOCK_SSH_V="OpenSSH_10.2p1 Ubuntu-2, OpenSSL 3.5.3 16 Sep 2025"
PQC_MOCK_KEX="$KEX_HYBRID"
PQC_MOCK_KEY="$KEY_CLASSICAL"
PQC_MOCK_OPENSSL_V="OpenSSL 3.5.3 16 Sep 2025"
PQC_MOCK_OPENSSL_A="$PQC_MOCK_OPENSSL_V"
assert_case "Ubuntu 26.04" hybrid \
    "hybrid:" \
    "mlkem768x25519-sha256" \
    "OpenSSL 3.5" \
    "X25519MLKEM768" \
    "Ed25519 login and host keys stay" \
    "ssh-mldsa44-ed25519" \
    "OpenSSH 10.6" \
    '"at_least_3_5": true' \
    '"ssh-mldsa44-ed25519": false' \
    '"curve25519-sha256": true'

reset_mocks
write_os ubuntu 26.10 "Ubuntu 26.10"
PQC_MOCK_SSH_V="OpenSSH_10.5p1 Ubuntu-1, OpenSSL 4.0.0 1 Apr 2026"
PQC_MOCK_KEX="$KEX_HYBRID"
PQC_MOCK_KEY="$KEY_CLASSICAL"
PQC_MOCK_OPENSSL_V="OpenSSL 4.0.0 1 Apr 2026"
PQC_MOCK_OPENSSL_A="$PQC_MOCK_OPENSSL_V"
assert_case "Ubuntu 26.10" hybrid \
    "OpenSSL 4.0" \
    "Ed25519 login and host keys stay" \
    "ssh-mldsa44-ed25519 (OpenSSH 10.6)" \
    "OpenSSH_10.5" \
    '"at_least_3_5": true' \
    '"ssh-mldsa44-ed25519": false'

reset_mocks
write_os debian 12 "Debian GNU/Linux 12 (bookworm)"
PQC_MOCK_SSH_V="OpenSSH_9.2p1 Debian-2+deb12u7, OpenSSL 3.0.15 3 Sep 2024"
PQC_MOCK_KEX="$KEX_SNTRUP"
PQC_MOCK_KEY="$KEY_CLASSICAL"
PQC_MOCK_OPENSSL_V="OpenSSL 3.0.15 3 Sep 2024"
PQC_MOCK_OPENSSL_A="$PQC_MOCK_OPENSSL_V"
assert_case "Debian 12" non-PQC \
    "non-PQC for ML-KEM" \
    "OpenSSH 9.2" \
    "OpenSSL 3.0" \
    "X25519MLKEM768" \
    "kex sntrup761x25519-sha512: yes" \
    "Skip TLS probes until openssl version is 3.5 or newer." \
    '"sntrup761x25519-sha512": true' \
    '"mlkem768x25519-sha256": false' \
    '"version_id": "12"'

reset_mocks
write_os debian 13 "Debian GNU/Linux 13 (trixie)"
PQC_MOCK_SSH_V="OpenSSH_10.0p2 Debian-7, OpenSSL 3.5.1 1 Jul 2025"
PQC_MOCK_KEX="$KEX_HYBRID"
PQC_MOCK_KEY="$KEY_CLASSICAL"
PQC_MOCK_OPENSSL_V="OpenSSL 3.5.1 1 Jul 2025"
PQC_MOCK_OPENSSL_A="$PQC_MOCK_OPENSSL_V"
assert_case "Debian 13" hybrid \
    "hybrid:" \
    "Ed25519 login and host keys stay" \
    "ssh-mldsa44-ed25519" \
    "trixie-backports" \
    "OpenSSH_10.0" \
    "OpenSSL 3.5" \
    '"version_id": "13"'

reset_mocks
write_os macos 15.2 "macOS"
PQC_MOCK_SSH_V="OpenSSH_9.7p1, LibreSSL 3.3.6"
PQC_MOCK_KEX="$KEX_CLASSICAL"
PQC_MOCK_KEY="$KEY_CLASSICAL"
PQC_MOCK_OPENSSL_V="LibreSSL 3.3.6"
PQC_MOCK_OPENSSL_A="LibreSSL 3.3.6"
PQC_MOCK_OPENSSL_PROVIDERS=""
PQC_HOMEBREW_OPENSSL_CANDIDATES="$tmp/decoy-openssl"
PQC_HOMEBREW_SSH_CANDIDATES="$tmp/decoy-ssh"
assert_case "macOS LibreSSL" non-PQC \
    "LibreSSL 3.3.6" \
    "not OpenSSL 3.5 or newer" \
    "binary on PATH" \
    "system loader" \
    "homebrew openssl: $tmp/decoy-openssl" \
    '"implementation": "LibreSSL"' \
    '"at_least_3_5": false' \
    '"openssl_path": "'"$tmp/decoy-openssl"'"'
if grep -q 'executed' "$canary"; then
    echo "FAIL: macOS LibreSSL case executed Homebrew" >&2
    exit 1
fi

reset_mocks
write_os macos 15.2 "macOS"
PQC_MOCK_SSH_V="OpenSSH_9.8p1, LibreSSL 3.3.6"
PQC_MOCK_KEX="$KEX_CLASSICAL"
PQC_MOCK_KEY="$KEY_CLASSICAL"
PQC_MOCK_OPENSSL_V="OpenSSL 3.5.2 1 Jan 2026"
PQC_MOCK_OPENSSL_A="$PQC_MOCK_OPENSSL_V"
assert_case "macOS Homebrew OpenSSL with Apple ssh" non-PQC \
    "OpenSSL 3.5.2 is 3.5 or newer" \
    "does not list mlkem768x25519-sha256" \
    '"implementation": "OpenSSL"' \
    '"at_least_3_5": true' \
    '"mlkem768x25519-sha256": false' \
    '"version_id": "15.2"'

reset_mocks
write_os macos 15.2 "macOS"
PQC_MOCK_SSH_V="OpenSSH_10.2p1, OpenSSL 3.5.2 1 Jan 2026"
PQC_MOCK_KEX="$KEX_HYBRID"
PQC_MOCK_KEY="$KEY_CLASSICAL"
PQC_MOCK_OPENSSL_V="OpenSSL 3.5.2 1 Jan 2026"
PQC_MOCK_OPENSSL_A="$PQC_MOCK_OPENSSL_V"
assert_case "macOS Homebrew OpenSSL on PATH" hybrid \
    "hybrid:" \
    "OpenSSL 3.5.2" \
    "X25519MLKEM768" \
    "Ed25519 login and host keys stay" \
    '"implementation": "OpenSSL"' \
    '"id": "macos"'
if grep -q 'LibreSSL' "$tmp/human" || grep -q 'LibreSSL' "$tmp/json"; then
    echo "FAIL: Homebrew OpenSSL on PATH was scored as LibreSSL" >&2
    exit 1
fi

reset_mocks
write_os ubuntu 26.04 "Ubuntu 26.04 LTS"
PQC_MOCK_SSH_V="OpenSSH_10.5p1 Ubuntu-1, OpenSSL 3.5.3 16 Sep 2025"
PQC_MOCK_KEX="$KEX_HYBRID"
PQC_MOCK_KEY="$KEY_EXPERIMENTAL"
PQC_MOCK_OPENSSL_V="OpenSSL 3.5.3 16 Sep 2025"
PQC_MOCK_OPENSSL_A="$PQC_MOCK_OPENSSL_V"
assert_case "experimental key name is not pure" hybrid \
    "experimental ssh-mldsa44-ed25519@openssh.com name, which is not ssh-mldsa44-ed25519" \
    '"ssh-mldsa44-ed25519": false' \
    '"ssh-mldsa44-ed25519@openssh.com": true' \
    "key ssh-mldsa44-ed25519: no"

reset_mocks
write_os ubuntu 22.04 "Ubuntu 22.04 LTS"
PQC_MOCK_SSH_V="OpenSSH_8.9p1 Ubuntu-3ubuntu0.13, OpenSSL 3.0.2 15 Mar 2022"
PQC_MOCK_KEX="$KEY_ALIAS_ONLY"
PQC_MOCK_KEY="$KEY_EXPERIMENTAL"
PQC_MOCK_OPENSSL_V="OpenSSL 3.0.2 15 Mar 2022"
PQC_MOCK_OPENSSL_A="$PQC_MOCK_OPENSSL_V"
assert_case "sntrup alias counts and ML-DSA alias does not" non-PQC \
    "kex sntrup761x25519-sha512: yes" \
    '"mlkem768x25519-sha256": false' \
    '"curve25519-sha256": false' \
    '"sntrup761x25519-sha512": true' \
    '"ssh-mldsa44-ed25519": false' \
    "key ssh-mldsa44-ed25519: no" \
    '"ssh-mldsa44-ed25519@openssh.com": true'

reset_mocks
write_os ubuntu 26.04 "Ubuntu 26.04 LTS"
PQC_MOCK_SSH_V="OpenSSH_8.9p1 Ubuntu-3ubuntu0.13, OpenSSL 3.0.2 15 Mar 2022"
PQC_MOCK_KEX="$KEX_CLASSICAL"
PQC_MOCK_KEY="$KEY_CLASSICAL"
PQC_MOCK_OPENSSL_V="OpenSSL 3.0.2 15 Mar 2022"
PQC_MOCK_OPENSSL_A="$PQC_MOCK_OPENSSL_V"
assert_case "Ubuntu 26.04 label with old binaries" non-PQC \
    "OpenSSH 8.9" \
    "Plan a release upgrade with a snapshot." \
    '"version_id": "26.04"' \
    '"stage": "non-PQC"'

reset_mocks
write_os ubuntu 22.04 "Ubuntu 22.04 LTS"
PQC_MOCK_SSH_V="OpenSSH_10.2p1 Ubuntu-2, OpenSSL 3.5.3 16 Sep 2025"
PQC_MOCK_KEX="$KEX_HYBRID"
PQC_MOCK_KEY="$KEY_CLASSICAL"
PQC_MOCK_OPENSSL_V="OpenSSL 3.5.3 16 Sep 2025"
PQC_MOCK_OPENSSL_A="$PQC_MOCK_OPENSSL_V"
assert_case "Ubuntu 22.04 label with hybrid binaries" hybrid \
    "hybrid:" \
    '"version_id": "22.04"' \
    '"stage": "hybrid"' \
    "mlkem768x25519-sha256"
if grep -q 'Plan a release upgrade with a snapshot.' "$tmp/human"; then
    echo "FAIL: a distro string overrode measured hybrid binaries" >&2
    exit 1
fi

reset_mocks
write_os ubuntu 26.04 "Ubuntu 26.04 LTS"
PQC_FIPS_PROC="$fips_on"
PQC_MOCK_SSH_V="OpenSSH_10.2p1 Ubuntu-2, OpenSSL 3.5.3 16 Sep 2025"
PQC_MOCK_KEX="$KEX_HYBRID"
PQC_MOCK_KEY="$KEY_CLASSICAL"
PQC_MOCK_OPENSSL_V="OpenSSL 3.5.3 16 Sep 2025"
PQC_MOCK_OPENSSL_A="$PQC_MOCK_OPENSSL_V"
assert_case "kernel FIPS flag is not a validated module" hybrid \
    '"kernel_fips": true' \
    '"validated": false' \
    "Ed25519 login and host keys stay"

reset_mocks
write_os ubuntu 26.04 "Ubuntu 26.04 LTS"
PQC_MOCK_SSH_V="OpenSSH_10.6p1, OpenSSL 3.5.4 30 Sep 2025"
PQC_MOCK_KEX="$KEX_HYBRID"
PQC_MOCK_KEY="$KEY_MLDSA"
PQC_MOCK_OPENSSL_V="OpenSSL 3.5.4 30 Sep 2025"
PQC_MOCK_OPENSSL_A="$PQC_MOCK_OPENSSL_V"
PQC_MOCK_OPENSSL_PROVIDERS="$PROVIDERS_FIPS_BARE"
assert_case "ML-DSA without a validation marker" hybrid \
    "pure still needs a NIST CMVP FIPS 140-3 validated module" \
    "not a FIPS 140-3 validated module" \
    '"ssh-mldsa44-ed25519": true' \
    '"provider_active": true' \
    '"validated": false'

reset_mocks
write_os rhel 9.6 "CIQ RLC Pro LTS 9.6"
PQC_MOCK_SSH_V="OpenSSH_10.6p1, OpenSSL 3.5.4 30 Sep 2025"
PQC_MOCK_KEX="$KEX_HYBRID"
PQC_MOCK_KEY="$KEY_MLDSA"
PQC_MOCK_OPENSSL_V="OpenSSL 3.5.4 30 Sep 2025"
PQC_MOCK_OPENSSL_A=$'OpenSSL 3.5.4 30 Sep 2025\nFIPS 140-3 validated CMVP certificate'
PQC_MOCK_OPENSSL_PROVIDERS="$PROVIDERS_FIPS"
assert_case "pure with FIPS 140-3" pure \
    "pure:" \
    "ssh -Q key lists ssh-mldsa44-ed25519" \
    "FIPS 140-3 validated module" \
    "mlkem768x25519-sha256 is listed" \
    '"ssh-mldsa44-ed25519": true' \
    '"validated": true' \
    '"at_least_3_5": true' \
    '"ssh-mldsa44-ed25519@openssh.com": false'

set +e
bash "$REPORT" --not-a-flag >/dev/null 2>"$tmp/usage.err"
rc=$?
set -e
[[ "$rc" -eq 2 ]]
grep -q 'Usage:' "$tmp/usage.err"
bash "$REPORT" --help >/dev/null
echo "PASS: usage and --help"

unset PQC_OS_RELEASE PQC_FIPS_PROC PQC_HOMEBREW_SSH_CANDIDATES PQC_HOMEBREW_OPENSSL_CANDIDATES
unset PQC_MOCK_SSH_V PQC_MOCK_KEX PQC_MOCK_KEY PQC_MOCK_OPENSSL_V PQC_MOCK_OPENSSL_A PQC_MOCK_OPENSSL_PROVIDERS
live="$(bash "$REPORT")"
printf '%s\n' "$live" | grep -q '^stage: '
live_json="$(bash "$REPORT" --json)"
python3 -c 'import json,sys; doc=json.loads(sys.stdin.read()); assert doc["stage"] in ("non-PQC","hybrid","pure"); assert doc["read_only"] is True' <<< "$live_json"
echo "PASS: live PATH binaries produce a stage report"
echo "PASS: PQC readiness stage classifications"
