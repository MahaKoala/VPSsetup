#!/usr/bin/env bash
# Latest-run bootstrap logs: stale [STATUS] lines from earlier runs must not
# leak into the latest tally, and operators can list or select run files.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERIFY="$ROOT/VerifyChecklist.sh"
BOOT="$ROOT/vps-bootstrap.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

fail() { echo "FAIL: $*" >&2; exit 1; }

strip_ansi() { sed $'s/\033\\[[0-9;]*m//g'; }

extract_fn() {
    local name="$1" file="$2"
    awk -v name="$name" '
        $0 == name "() {" { grab=1 }
        grab { print }
        grab && $0 == "}" { exit }
    ' "$file"
}

assert_contains() {
    local haystack="$1" needle="$2"
    grep -F -q -- "$needle" <<<"$haystack" || fail "missing [$needle] in:
$haystack"
}

assert_absent() {
    local haystack="$1" needle="$2"
    if grep -F -q -- "$needle" <<<"$haystack"; then
        fail "unexpected [$needle] in:
$haystack"
    fi
}

run_verify() {
    local log="$1" dir="$2"
    shift 2
    VPS_BOOTSTRAP_LOG="$log" VPS_BOOTSTRAP_LOG_DIR="$dir" \
        bash "$VERIFY" "$@" 2>&1 | strip_ansi
}

write_run() {
    local path="$1" ts="$2" mtime="$3"
    shift 3
    {
        printf '===== vps-bootstrap @ %s =====\n' "$ts"
        printf '%s\n' "$@"
    } >"$path"
    touch -d "$mtime" "$path"
}

# ---------------------------------------------------------------- legacy log
legacy="$tmp/legacy-only.log"
legacy_dir="$tmp/legacy-only.d"
mkdir -p "$legacy_dir"
cat >"$legacy" <<'EOF'
===== vps-bootstrap @ 2026-12-16T08:00:00+00:00 =====
[STATUS] warn|brew tldr|install failed
[STATUS] ok|base packages|installed
===== vps-bootstrap @ 2026-12-17T09:30:00+00:00 =====
[STATUS] warn|claude-statusline|install failed
[STATUS] fail|ollama|installer failed
[STATUS] ok|tmuxai|already installed
===== vps-bootstrap @ 2026-12-18T23:00:00+00:00 =====
[STATUS] ok|brew jq|already installed
[STATUS] ok|brew eza|installed
[STATUS] ok|hostname|set
EOF

out="$(run_verify "$legacy" "$legacy_dir" --report)"
assert_contains "$out" "ok=3  warn=0  fail=0"
assert_contains "$out" "(latest run)"
assert_absent "$out" "brew tldr"
assert_absent "$out" "claude-statusline"
assert_contains "$out" "Prior runs"
assert_contains "$out" "2026-12-17T09:30:00+00:00  ok=1 warn=1 fail=1"
assert_contains "$out" "2026-12-16T08:00:00+00:00  ok=1 warn=1 fail=0"
assert_contains "$out" "VerifyChecklist.sh --report --log <file>"
assert_contains "$out" "VerifyChecklist.sh --list-runs"
line17="$(grep -n '2026-12-17T09:30:00' <<<"$out" | head -n 1 | cut -d: -f1)"
line16="$(grep -n '2026-12-16T08:00:00' <<<"$out" | head -n 1 | cut -d: -f1)"
[[ "$line17" -lt "$line16" ]] || fail "prior legacy runs are not newest-first"
echo "PASS: legacy log reports only the latest segment and summarizes older ones"

out="$(run_verify "$legacy" "$legacy_dir" --report --history 1)"
assert_contains "$out" "2026-12-17T09:30:00+00:00  ok=1 warn=1 fail=1"
assert_absent "$out" "2026-12-16T08:00:00+00:00"
echo "PASS: --history 1 keeps the newest prior legacy segment"

out="$(run_verify "$legacy" "$legacy_dir" --report --history 0)"
assert_contains "$out" "ok=3  warn=0  fail=0"
assert_absent "$out" "Prior runs"
assert_absent "$out" "2026-12-17T09:30:00+00:00"
echo "PASS: --history 0 hides prior runs"

# ---------------------------------------------------------------- per-run files
runs="$tmp/runs"
mkdir -p "$runs"
cumulative="$tmp/runs-cumulative.log"
cp "$legacy" "$cumulative"
write_run "$runs/run-20261219-010000.log" "2026-12-19T01:00:00+00:00" "2026-12-19 01:00:00" \
    "[STATUS] warn|brew tldr|install failed" \
    "[STATUS] ok|base packages|installed"
write_run "$runs/run-20261218-230000.log" "2026-12-18T23:00:00+00:00" "2026-12-18 23:05:00" \
    "[STATUS] ok|brew jq|already installed" \
    "[STATUS] fail|tailscale up|exit 1"
write_run "$runs/run-20261217-090000.log" "2026-12-17T09:00:00+00:00" "2026-12-17 09:00:00" \
    "[STATUS] warn|claude-statusline|install failed"
ln -s "run-20261218-230000.log" "$runs/latest.log"
# Six older files plus the latest, so the default history of 5 drops the oldest.
for i in 1 2 3 4; do
    write_run "$runs/run-2026120${i}-000000.log" "2026-12-0${i}T00:00:00+00:00" "2026-12-0${i} 00:00:00" \
        "[STATUS] ok|old ${i}|kept"
done

out="$(run_verify "$cumulative" "$runs" --report)"
assert_contains "$out" "tally from ${runs}/latest.log"
assert_contains "$out" "ok=1  warn=0  fail=1"
assert_contains "$out" "tailscale up"
assert_absent "$out" "brew tldr"
assert_absent "$out" "claude-statusline"
assert_contains "$out" "Prior runs"
assert_contains "$out" "run-20261219-010000.log  ok=1 warn=1 fail=0"
assert_contains "$out" "run-20261217-090000.log  ok=0 warn=1 fail=0"
assert_absent "$out" "2026-12-16T08:00:00+00:00  ok=1 warn=1 fail=0"
assert_absent "$out" "run-20261201-000000.log"
line19="$(grep -n 'run-20261219-010000.log' <<<"$out" | head -n 1 | cut -d: -f1)"
line17="$(grep -n 'run-20261217-090000.log' <<<"$out" | head -n 1 | cut -d: -f1)"
[[ "$line19" -lt "$line17" ]] || fail "prior run files are not newest-first"
echo "PASS: per-run latest.log is the tally and older run files are summarized"

# ---------------------------------------------------------------- selected files
out="$(run_verify "$cumulative" "$runs" --report \
    --log "$runs/run-20261219-010000.log" \
    --log "$runs/run-20261217-090000.log")"
assert_contains "$out" "Install report: ${runs}/run-20261219-010000.log"
assert_contains "$out" "Install report: ${runs}/run-20261217-090000.log"
assert_contains "$out" "brew tldr"
assert_contains "$out" "claude-statusline"
assert_absent "$out" "tailscale up"
assert_absent "$out" "Prior runs"
echo "PASS: --log reports each selected file"

# ---------------------------------------------------------------- list-runs
out="$(run_verify "$cumulative" "$runs" --list-runs)"
assert_contains "$out" "${runs}/run-20261218-230000.log  ok=1 warn=0 fail=1"
assert_contains "$out" "${runs}/run-20261219-010000.log  ok=1 warn=1 fail=0"
assert_contains "$out" "${runs}/run-20261201-000000.log  ok=1 warn=0 fail=0"
assert_contains "$out" "legacy segments: 3"
first="$(grep 'run-.*\.log' <<<"$out" | head -n 1)"
# run-20261219 is newer by mtime than latest.log's target, so the listing
# follows mtime while the default tally still prefers latest.log.
grep -F -q "run-20261219-010000.log" <<<"$first" || fail "newest mtime was not first: $first"
echo "PASS: --list-runs lists every saved run and the legacy segment count"

# ---------------------------------------------------------------- missing --log
set +e
out="$(run_verify "$cumulative" "$runs" --report --log "$tmp/does-not-exist.log")"
rc=$?
set -e
[[ "$rc" -ne 0 ]] || fail "missing --log exited 0"
assert_contains "$out" "cannot read log file: ${tmp}/does-not-exist.log"
echo "PASS: missing --log fails cleanly"

# ---------------------------------------------------------------- help
help_out="$(bash "$VERIFY" --help 2>&1 | strip_ansi)"
assert_contains "$help_out" "--list-runs"
assert_contains "$help_out" "--history"
assert_contains "$help_out" "--log"
echo "PASS: usage text documents the run-log flags"

# ---------------------------------------------------------------- token leak check
token_fn="$(extract_fn vps_install_log_has_icsds_token "$VERIFY")"
[[ -n "$token_fn" ]] || fail "vps_install_log_has_icsds_token is missing"
# shellcheck disable=SC1090
source /dev/stdin <<<"$token_fn"
clean_log="$tmp/clean.log"
token_log="$tmp/token.log"
token_dir="$tmp/token.d"
mkdir -p "$token_dir"
printf '%s\n' '[STATUS] ok|base packages|installed' >"$clean_log"
printf '%s\n' 'ICSDS_TOKEN=redacted-test' >"$token_log"
printf '%s\n' '[STATUS] ok|base packages|installed' >"$token_dir/run-20261218-230000.log"
VPS_BOOTSTRAP_LOG="$clean_log" VPS_BOOTSTRAP_LOG_DIR="$token_dir" \
    vps_install_log_has_icsds_token && fail "clean logs reported a token"
printf '%s\n' 'ICSDS_TOKEN=redacted-test' >"$token_dir/run-20261218-230000.log"
VPS_BOOTSTRAP_LOG="$clean_log" VPS_BOOTSTRAP_LOG_DIR="$token_dir" \
    vps_install_log_has_icsds_token || fail "per-run log token was not detected"
printf '%s\n' '[STATUS] ok|base packages|installed' >"$token_dir/run-20261218-230000.log"
VPS_BOOTSTRAP_LOG="$token_log" VPS_BOOTSTRAP_LOG_DIR="$token_dir" \
    vps_install_log_has_icsds_token || fail "cumulative log token was not detected"
echo "PASS: ICSDS_TOKEN check covers the cumulative log and per-run logs"

# ---------------------------------------------------------------- run file creation
prep_fn="$(extract_fn vps_prepare_run_log "$BOOT")"
[[ -n "$prep_fn" ]] || fail "vps_prepare_run_log is missing"
# shellcheck disable=SC1090
source /dev/stdin <<<"$prep_fn"
prep_dir="$tmp/prep"
mkdir -p "$tmp/datebin"
cat >"$tmp/datebin/date" <<'EOF'
#!/bin/sh
if [ "$1" = "+%Y%m%d-%H%M%S" ]; then
    printf '%s\n' "20261218-230000"
    exit 0
fi
exec /bin/date "$@"
EOF
chmod +x "$tmp/datebin/date"
LOG="$tmp/prep-cumulative.log"
RUN_DIR="$prep_dir"
PATH="$tmp/datebin:$PATH" vps_prepare_run_log
[[ "$(stat -c %a "$prep_dir")" == "755" ]] || fail "run dir mode is $(stat -c %a "$prep_dir")"
[[ -f "$RUN_LOG" ]] || fail "run log was not created"
[[ "$(readlink "$prep_dir/latest.log")" == "$(basename "$RUN_LOG")" ]] || fail "latest.log does not point at the run file"
stamp="20261218-230000"
[[ "$(basename "$RUN_LOG")" == "run-${stamp}.log" ]] || fail "unexpected run name $(basename "$RUN_LOG")"
# Force a same-second collision, then a PID collision.
rm -f "$prep_dir/latest.log"
: >"$prep_dir/run-${stamp}.log"
LOG="$tmp/prep-cumulative.log"
RUN_DIR="$prep_dir"
PATH="$tmp/datebin:$PATH" vps_prepare_run_log
[[ "$(basename "$RUN_LOG")" == "run-${stamp}-$$.log" ]] || fail "PID collision name was $(basename "$RUN_LOG")"
rm -f "$prep_dir/latest.log"
: >"$prep_dir/run-${stamp}-$$.log"
PATH="$tmp/datebin:$PATH" vps_prepare_run_log
[[ "$(basename "$RUN_LOG")" == "run-${stamp}-$$-1.log" ]] || fail "sequence collision name was $(basename "$RUN_LOG")"
grep -F -q 'tee -a "$LOG" "$RUN_LOG"' "$BOOT" || fail "bootstrap does not tee to the cumulative log and the run log"
grep -F -q '===== vps-bootstrap @ $(date -Is) =====' "$BOOT" || fail "bootstrap run header changed"
echo "PASS: bootstrap opens a per-run log, latest.log, and avoids same-second collisions"

# Later workers append to the current run file so their [STATUS] lines are
# part of latest.log instead of only the cumulative log.
for worker in vps-harden.sh vps-tools.sh vps-vibecode-crush.sh; do
    grep -F -q 'latest.log' "$ROOT/$worker" || fail "$worker does not append to latest.log"
done
echo "PASS: later workers append to the current run log"

echo "PASS: bootstrap run logs"
