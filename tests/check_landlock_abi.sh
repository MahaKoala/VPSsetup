#!/usr/bin/env bash
# Landlock ABI-to-message mapping and checklist severity for VerifyChecklist.sh.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

extract_fns() {
    local file="$1" prefix="$2"
    awk -v prefix="$prefix" '
        $0 ~ "^" prefix "[A-Za-z0-9_]*\\(\\)" {p=1}
        p {print}
        p && /^}$/ {print ""; p=0}
    ' "$file"
}

fail() {
    echo "FAIL: $*" >&2
    exit 1
}

assert_eq() {
    local got="$1" want="$2" label="$3"
    [[ "$got" == "$want" ]] || fail "$label: expected [$want], got [$got]"
}

assert_has() {
    local haystack="$1" needle="$2"
    grep -q -F -- "$needle" <<<"$haystack" || fail "missing [$needle] in: $haystack"
}

assert_lacks() {
    local haystack="$1" needle="$2"
    if grep -q -F -- "$needle" <<<"$haystack"; then
        fail "unexpected [$needle] in: $haystack"
    fi
}

grep -q 'vps_landlock_check' "$ROOT/VerifyChecklist.sh" \
    || fail "VerifyChecklist.sh is missing vps_landlock_check"
grep -q 'landlock_create_ruleset' "$ROOT/VerifyChecklist.sh" \
    || fail "VerifyChecklist.sh does not document the Landlock ABI syscall"
grep -q '444' "$ROOT/VerifyChecklist.sh" \
    || fail "VerifyChecklist.sh does not use Landlock syscall 444"
grep -q 'https://docs.kernel.org/userspace-api/landlock.html' "$ROOT/VerifyChecklist.sh" \
    || fail "VerifyChecklist.sh is missing the kernel Landlock docs URL"

fns="$(extract_fns "$ROOT/VerifyChecklist.sh" vps_landlock_)"
[[ -n "$fns" ]] || fail "could not extract Landlock helpers"
user_fns="$(extract_fns "$ROOT/VerifyChecklist.sh" vps_user_)"

# --- ABI-to-message mapping with mocked detected values ---------------------
# shellcheck disable=SC1090
eval "$fns"

assert_eq "$(vps_landlock_abi_meaning 1)" \
    "Landlock ABI 1: filesystem sandboxing; TCP network deny needs ABI 4+; UDP network deny needs ABI 10+" \
    "ABI 1"
assert_eq "$(vps_landlock_abi_meaning 3)" \
    "Landlock ABI 3: filesystem sandboxing; TCP network deny needs ABI 4+; UDP network deny needs ABI 10+" \
    "ABI 3"
assert_eq "$(vps_landlock_abi_meaning 4)" \
    "Landlock ABI 4: filesystem + TCP sandboxing; UDP network deny needs ABI 10+" \
    "ABI 4"
assert_eq "$(vps_landlock_abi_meaning 6)" \
    "Landlock ABI 6: filesystem + TCP sandboxing; UDP network deny needs ABI 10+" \
    "ABI 6"
assert_eq "$(vps_landlock_abi_meaning 9)" \
    "Landlock ABI 9: filesystem + TCP sandboxing; UDP network deny needs ABI 10+" \
    "ABI 9"
assert_eq "$(vps_landlock_abi_meaning 10)" \
    "Landlock ABI 10: filesystem + TCP + UDP sandboxing" \
    "ABI 10"
assert_eq "$(vps_landlock_abi_meaning 12)" \
    "Landlock ABI 12: filesystem + TCP + UDP sandboxing" \
    "ABI 12"
assert_eq "$(vps_landlock_abi_meaning "")" \
    "Landlock ABI unavailable" \
    "empty ABI"
assert_eq "$(vps_landlock_abi_meaning unavailable)" \
    "Landlock ABI unavailable" \
    "non-numeric ABI"

hint="$(vps_landlock_raise_abi_hint)"
assert_has "$hint" "Ubuntu HWE kernel or a newer distro release"
assert_has "$hint" "https://docs.kernel.org/userspace-api/landlock.html"
assert_lacks "$hint" "7.2"
assert_lacks "$hint" "kernel 6."

# --- checklist severity with a mocked ABI -----------------------------------
run_check() {
    local abi="$1" cli="$2" detect_ok="$3"
    {
        printf '%s\n' '#!/bin/bash' 'set -u'
        printf '%s\n' 'CHK_OK=0' 'CHK_WARN=0' 'CHK_FAIL=0' 'QUIET=0' 'VPS_USER=demo'
        printf '%s\n' 'section() { echo "section: $*"; }'
        printf '%s\n' 'ok() { CHK_OK=$((CHK_OK+1)); echo "ok: $*"; }'
        printf '%s\n' 'warn() { CHK_WARN=$((CHK_WARN+1)); echo "warn: $*"; }'
        printf '%s\n' 'fail() { CHK_FAIL=$((CHK_FAIL+1)); echo "fail: $*"; }'
        printf '%s\n' 'note() { echo "note: $*"; }'
        printf '%s\n' "$user_fns"
        printf '%s\n' "$fns"
        printf '%s\n' 'vps_landlock_detect_abi() {'
        if [[ "$detect_ok" == "1" ]]; then
            printf '    printf "%%s\\n" %q\n' "$abi"
            printf '%s\n' '    return 0'
        else
            printf '%s\n' '    return 1'
        fi
        printf '%s\n' '}'
        printf '%s\n' 'vps_landlock_lsm_list() { printf "%s" "capability,landlock,bpf"; }'
        printf '%s\n' 'vps_landlock_sandboxed_cli_installed() {'
        if [[ "$cli" == "1" ]]; then
            printf '%s\n' '    return 0'
        else
            printf '%s\n' '    return 1'
        fi
        printf '%s\n' '}'
        printf '%s\n' 'vps_landlock_check'
        printf '%s\n' 'printf "tally ok=%s warn=%s fail=%s\n" "$CHK_OK" "$CHK_WARN" "$CHK_FAIL"'
        printf '%s\n' 'exit 0'
    } > "$tmp/run-check.sh"
    bash "$tmp/run-check.sh"
}

low_info="$(run_check 4 0 1)"
assert_has "$low_info" "ok: Landlock ABI 4: filesystem + TCP sandboxing; UDP network deny needs ABI 10+"
assert_has "$low_info" "tally ok=1 warn=0 fail=0"
assert_lacks "$low_info" "warn:"
assert_has "$low_info" "note: kernel:"
assert_has "$low_info" "LSM: landlock is active"

low_warn="$(run_check 4 1 1)"
assert_has "$low_warn" "warn: Landlock ABI 4: filesystem + TCP sandboxing; UDP network deny needs ABI 10+"
assert_has "$low_warn" "tally ok=0 warn=1 fail=0"
assert_has "$low_warn" "full network deny needs Landlock ABI 10+"
assert_has "$low_warn" "https://docs.kernel.org/userspace-api/landlock.html"

high_ok="$(run_check 10 1 1)"
assert_has "$high_ok" "ok: Landlock ABI 10: filesystem + TCP + UDP sandboxing"
assert_has "$high_ok" "tally ok=1 warn=0 fail=0"
assert_lacks "$high_ok" "warn:"

missing="$(run_check 0 1 0)"
assert_has "$missing" "warn: Landlock unavailable (disabled, unsupported, or blocked by seccomp)"
assert_has "$missing" "tally ok=0 warn=1 fail=0"
assert_lacks "$missing" "fail:"

# Unavailable Landlock must never become a checklist failure.
assert_lacks "$low_warn" "fail:"
assert_lacks "$missing" "fail=1"

# Live probe: either a positive ABI or a clean failure. Never crash.
set +e
live_abi="$(
    # shellcheck disable=SC1090
    eval "$fns"
    vps_landlock_detect_abi
)"
live_rc=$?
set -e
if (( live_rc == 0 )); then
    [[ "$live_abi" =~ ^[1-9][0-9]*$ ]] || fail "live ABI probe returned non-numeric [$live_abi]"
    meaning="$(
        eval "$fns"
        vps_landlock_abi_meaning "$live_abi"
    )"
    assert_has "$meaning" "Landlock ABI $live_abi:"
else
    [[ -z "$live_abi" ]] || fail "failed ABI probe still printed [$live_abi]"
fi

echo "PASS: Landlock ABI mapping, warn-only severity, and portable probe"
