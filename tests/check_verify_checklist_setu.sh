#!/usr/bin/env bash
# Full VerifyChecklist.sh runs must finish under set -u. Report-only flags
# already exit before the summary; a live audit still prints the install log.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERIFY="$ROOT/VerifyChecklist.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

fail() { echo "FAIL: $*" >&2; exit 1; }

strip_ansi() { sed $'s/\033\\[[0-9;]*m//g'; }

assert_no_unbound() {
    local label="$1" err="$2"
    if grep -Eiq 'unbound variable' <<<"$err"; then
        fail "$label crashed under set -u:
$err"
    fi
}

run_verify() {
    local out_file="$1" err_file="$2"
    shift 2
    set +e
    VPS_BOOTSTRAP_LOG="$tmp/cumulative.log" VPS_BOOTSTRAP_LOG_DIR="$tmp/runs" \
        bash "$VERIFY" "$@" >"$out_file" 2>"$err_file"
    rc=$?
    set -e
}

mkdir -p "$tmp/runs"
printf '%s\n' '===== vps-bootstrap @ 2026-12-19T00:00:00+00:00 =====' \
    '[STATUS] ok|base packages|installed' >"$tmp/cumulative.log"
printf '%s\n' '===== vps-bootstrap @ 2026-12-19T00:00:00+00:00 =====' \
    '[STATUS] ok|base packages|installed' >"$tmp/runs/run-20261219-000000.log"
ln -sfn run-20261219-000000.log "$tmp/runs/latest.log"

# ---------------------------------------------------------------- full run
run_verify "$tmp/full.out" "$tmp/full.err"
assert_no_unbound "full VerifyChecklist.sh" "$(cat "$tmp/full.err")"
full_out="$(strip_ansi <"$tmp/full.out")"
grep -q 'Verify summary' <<<"$full_out" || fail "full run did not print the summary:
$full_out
$(cat "$tmp/full.err")"
grep -q 'Full install log:' <<<"$full_out" || fail "full run did not print the install log path:
$full_out"
grep -Fq "$tmp/cumulative.log" <<<"$full_out" || fail "full run did not name the cumulative log:
$full_out"
echo "PASS: full VerifyChecklist.sh finishes without an unbound LOG crash"

# ---------------------------------------------------------------- --history on a live audit
run_verify "$tmp/hist.out" "$tmp/hist.err" --history 0
assert_no_unbound "VerifyChecklist.sh --history 0" "$(cat "$tmp/hist.err")"
hist_out="$(strip_ansi <"$tmp/hist.out")"
grep -q 'Verify summary' <<<"$hist_out" || fail "--history 0 did not finish the live audit:
$hist_out
$(cat "$tmp/hist.err")"
echo "PASS: --history 0 still completes the live checklist under set -u"

# ---------------------------------------------------------------- report-only flags
run_verify "$tmp/report.out" "$tmp/report.err" --report
assert_no_unbound "VerifyChecklist.sh --report" "$(cat "$tmp/report.err")"
[[ "$rc" -eq 0 ]] || fail "--report exited $rc: $(cat "$tmp/report.err")"
echo "PASS: --report finishes under set -u"

run_verify "$tmp/log.out" "$tmp/log.err" --report --log "$tmp/runs/run-20261219-000000.log"
assert_no_unbound "VerifyChecklist.sh --report --log" "$(cat "$tmp/log.err")"
[[ "$rc" -eq 0 ]] || fail "--report --log exited $rc: $(cat "$tmp/log.err")"
echo "PASS: --report --log finishes under set -u"

run_verify "$tmp/list.out" "$tmp/list.err" --list-runs
assert_no_unbound "VerifyChecklist.sh --list-runs" "$(cat "$tmp/list.err")"
[[ "$rc" -eq 0 ]] || fail "--list-runs exited $rc: $(cat "$tmp/list.err")"
echo "PASS: --list-runs finishes under set -u"

run_verify "$tmp/reporthist.out" "$tmp/reporthist.err" --report --history 2
assert_no_unbound "VerifyChecklist.sh --report --history 2" "$(cat "$tmp/reporthist.err")"
[[ "$rc" -eq 0 ]] || fail "--report --history 2 exited $rc: $(cat "$tmp/reporthist.err")"
echo "PASS: --report --history finishes under set -u"

echo "PASS: VerifyChecklist.sh set -u audit"
