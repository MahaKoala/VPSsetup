#!/usr/bin/env bash
# Per-run bootstrap logs and latest-run reporting in VerifyChecklist.sh.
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

strip_ansi() { sed -E $'s/\x1b\\[[0-9;]*m//g'; }

fail() {
    echo "FAIL: $*" >&2
    exit 1
}

assert_has() {
    local haystack="$1" needle="$2"
    if ! grep -q -F -- "$needle" <<<"$haystack"; then
        echo "FAIL: missing [$needle] in:" >&2
        printf '%s\n' "$haystack" >&2
        exit 1
    fi
}

assert_lacks() {
    local haystack="$1" needle="$2"
    if grep -q -F -- "$needle" <<<"$haystack"; then
        echo "FAIL: unexpected [$needle] in:" >&2
        printf '%s\n' "$haystack" >&2
        exit 1
    fi
}

capture() {
    local errfile="$1"
    shift
    CAP_RC=0
    CAP_OUT="$("$@" 2>"$errfile")" || CAP_RC=$?
    CAP_OUT="$(printf '%s\n' "$CAP_OUT" | strip_ansi)"
}

checklist() {
    env VPS_BOOTSTRAP_LOG="$1" VPS_BOOTSTRAP_LOG_DIR="$2" \
        bash "$ROOT/VerifyChecklist.sh" "${@:3}"
}

# --- source contracts -------------------------------------------------------
grep -F -q 'tee -a "$LOG" "$RUN_LOG"' "$ROOT/vps-bootstrap.sh"
grep -F -q '===== vps-bootstrap @ $(date -Is) =====' "$ROOT/vps-bootstrap.sh"
grep -F -q 'chmod 0755' "$ROOT/vps-bootstrap.sh"
grep -F -q 'vps_log_contains_icsds_token' "$ROOT/VerifyChecklist.sh"
grep -F -q -- '--list-runs' "$ROOT/VerifyChecklist.sh"
grep -F -q -- '--history' "$ROOT/VerifyChecklist.sh"

help_out="$(bash "$ROOT/VerifyChecklist.sh" --help)"
assert_has "$help_out" "--list-runs"
assert_has "$help_out" "--history"
assert_has "$help_out" "--log"
assert_has "$help_out" "latest.log"

# --- legacy cumulative log: last segment only ------------------------------
legacy="$tmp/vps-bootstrap.log"
cat > "$legacy" <<'EOF'
[STATUS] warn|ancient|before any header
===== vps-bootstrap @ 2026-01-01T00:00:00+00:00 =====
noise from apt
[STATUS] ok|brew jq|installed
[STATUS] warn|brew tldr|install failed
[STATUS] warn|claude-statusline|install failed
[STATUS] fail|tailscale up|exit 1
===== vps-bootstrap @ 2026-02-02T03:04:05+00:00 =====
[STATUS] ok|brew jq|installed
[STATUS] ok|brew tealdeer|installed
[STATUS] ok|claude-statusline|installed
[STATUS] warn|ollama|installer failed
===== vps-bootstrap @ 2026-03-03T06:07:08+00:00 =====
[STATUS] ok|brew jq|installed
[STATUS] ok|brew tealdeer|installed
[STATUS] ok|claude-statusline|installed
[STATUS] ok|ollama|installed
[STATUS] fail|crush package|Crush binary install failed
EOF

capture "$tmp/err" checklist "$legacy" "$tmp/no-such-runs" --report
[[ "$CAP_RC" -eq 0 ]]
latest="${CAP_OUT%%Prior runs*}"
prior="${CAP_OUT#*Prior runs}"
assert_has "$latest" "2026-03-03T06:07:08+00:00"
assert_has "$latest" "ok=4"
assert_has "$latest" "warn=0"
assert_has "$latest" "fail=1"
assert_has "$latest" "crush package"
assert_lacks "$latest" "brew tldr"
assert_lacks "$latest" "claude-statusline"
assert_lacks "$latest" "ancient"
assert_lacks "$latest" "installer failed"
assert_has "$prior" "2026-02-02T03:04:05+00:00  ok=3 warn=1 fail=0"
assert_has "$prior" "2026-01-01T00:00:00+00:00  ok=1 warn=2 fail=1"
assert_has "$prior" "VerifyChecklist.sh --report --log <file> or VerifyChecklist.sh --list-runs"
feb_line="$(grep -n -F '2026-02-02T03:04:05+00:00' <<<"$prior" | head -n 1 | cut -d: -f1)"
jan_line="$(grep -n -F '2026-01-01T00:00:00+00:00' <<<"$prior" | head -n 1 | cut -d: -f1)"
[[ "$feb_line" -lt "$jan_line" ]]

capture "$tmp/err" checklist "$legacy" "$tmp/no-such-runs" --report --history 0
[[ "$CAP_RC" -eq 0 ]]
assert_has "$CAP_OUT" "ok=4"
assert_has "$CAP_OUT" "crush package"
assert_lacks "$CAP_OUT" "Prior runs"
assert_lacks "$CAP_OUT" "2026-02-02T03:04:05+00:00"
assert_lacks "$CAP_OUT" "brew tldr"

capture "$tmp/err" checklist "$legacy" "$tmp/no-such-runs" --report --history 1
[[ "$CAP_RC" -eq 0 ]]
assert_has "$CAP_OUT" "2026-02-02T03:04:05+00:00  ok=3 warn=1 fail=0"
assert_lacks "$CAP_OUT" "2026-01-01T00:00:00+00:00"

capture "$tmp/err" checklist "$legacy" "$tmp/no-such-runs" --list-runs
[[ "$CAP_RC" -eq 0 ]]
assert_has "$CAP_OUT" "no per-run logs in $tmp/no-such-runs"
assert_has "$CAP_OUT" "legacy segments: 3"

echo "PASS: legacy log latest segment excludes stale warnings and summarizes prior runs"

# --- per-run files: latest.log wins over a newer sibling -------------------
runs="$tmp/runs"
mkdir -p "$runs"
cat > "$runs/run-20260303-060708.log" <<'EOF'
===== vps-bootstrap @ 2026-03-03T06:07:08+00:00 =====
[STATUS] ok|brew jq|installed
[STATUS] ok|brew tealdeer|installed
EOF
cat > "$runs/run-20260202-030405.log" <<'EOF'
===== vps-bootstrap @ 2026-02-02T03:04:05+00:00 =====
[STATUS] ok|brew jq|installed
[STATUS] warn|brew tldr|install failed
EOF
cat > "$runs/run-20260101-000000.log" <<'EOF'
===== vps-bootstrap @ 2026-01-01T00:00:00+00:00 =====
[STATUS] fail|tailscale up|exit 1
EOF
cat > "$runs/run-20260404-010101.log" <<'EOF'
===== vps-bootstrap @ 2026-04-04T01:01:01+00:00 =====
[STATUS] warn|decoy-newer|should not be the latest tally
EOF
echo 'not-a-run' > "$runs/notes.log"
touch -d '2026-01-01 00:00:00' "$runs/run-20260101-000000.log"
touch -d '2026-02-02 03:04:05' "$runs/run-20260202-030405.log"
touch -d '2026-03-03 06:07:08' "$runs/run-20260303-060708.log"
touch -d '2026-04-04 01:01:01' "$runs/run-20260404-010101.log"
ln -sfn run-20260303-060708.log "$runs/latest.log"

capture "$tmp/err" checklist "$legacy" "$runs" --report
[[ "$CAP_RC" -eq 0 ]]
latest="${CAP_OUT%%Prior runs*}"
prior="${CAP_OUT#*Prior runs}"
assert_has "$latest" "latest.log"
assert_has "$latest" "2026-03-03T06:07:08+00:00"
assert_has "$latest" "ok=2"
assert_has "$latest" "warn=0"
assert_has "$latest" "fail=0"
assert_lacks "$latest" "brew tldr"
assert_lacks "$latest" "decoy-newer"
assert_lacks "$latest" "crush package"
assert_lacks "$latest" "2026-04-04T01:01:01+00:00"
assert_has "$prior" "run-20260404-010101.log  2026-04-04T01:01:01+00:00  ok=0 warn=1 fail=0"
assert_has "$prior" "run-20260202-030405.log  2026-02-02T03:04:05+00:00  ok=1 warn=1 fail=0"
assert_has "$prior" "run-20260101-000000.log  2026-01-01T00:00:00+00:00  ok=0 warn=0 fail=1"
assert_lacks "$prior" "run-20260303-060708.log"
assert_has "$prior" "VerifyChecklist.sh --list-runs"
apr_line="$(grep -n -F 'run-20260404-010101.log' <<<"$prior" | head -n 1 | cut -d: -f1)"
feb_line="$(grep -n -F 'run-20260202-030405.log' <<<"$prior" | head -n 1 | cut -d: -f1)"
jan_line="$(grep -n -F 'run-20260101-000000.log' <<<"$prior" | head -n 1 | cut -d: -f1)"
[[ "$apr_line" -lt "$feb_line" && "$feb_line" -lt "$jan_line" ]]

capture "$tmp/err" checklist "$legacy" "$runs" --report --history 0
[[ "$CAP_RC" -eq 0 ]]
assert_lacks "$CAP_OUT" "Prior runs"
assert_lacks "$CAP_OUT" "decoy-newer"
assert_has "$CAP_OUT" "ok=2"

capture "$tmp/err" checklist "$legacy" "$runs" --report --history 1
[[ "$CAP_RC" -eq 0 ]]
assert_has "$CAP_OUT" "run-20260404-010101.log"
assert_lacks "$CAP_OUT" "run-20260202-030405.log"
assert_lacks "$CAP_OUT" "run-20260101-000000.log"

# Selected files, in the order given, with no prior-run section.
capture "$tmp/err" checklist "$legacy" "$runs" --report \
    --log "$runs/run-20260101-000000.log" \
    --log "$runs/run-20260202-030405.log"
[[ "$CAP_RC" -eq 0 ]]
assert_has "$CAP_OUT" "Selected run: [STATUS] tally from $runs/run-20260101-000000.log"
assert_has "$CAP_OUT" "Selected run: [STATUS] tally from $runs/run-20260202-030405.log"
assert_has "$CAP_OUT" "tailscale up"
assert_has "$CAP_OUT" "brew tldr"
assert_lacks "$CAP_OUT" "tealdeer"
assert_lacks "$CAP_OUT" "Prior runs"
assert_lacks "$CAP_OUT" "decoy-newer"
jan_sel="$(grep -n -F 'run-20260101-000000.log' <<<"$CAP_OUT" | head -n 1 | cut -d: -f1)"
feb_sel="$(grep -n -F 'run-20260202-030405.log' <<<"$CAP_OUT" | head -n 1 | cut -d: -f1)"
[[ "$jan_sel" -lt "$feb_sel" ]]

capture "$tmp/err" checklist "$legacy" "$runs" --report --log "$runs/missing.log"
[[ "$CAP_RC" -ne 0 ]]
err_txt="$(cat "$tmp/err")"
assert_has "$err_txt" "not found or unreadable"
assert_has "$err_txt" "$runs/missing.log"
assert_lacks "$CAP_OUT" "ok="

capture "$tmp/err" checklist "$legacy" "$runs" --report \
    --log "$runs/run-20260101-000000.log" \
    --log "$runs/missing.log"
[[ "$CAP_RC" -ne 0 ]]
assert_has "$(cat "$tmp/err")" "not found or unreadable: $runs/missing.log"
assert_lacks "$CAP_OUT" "tailscale up"

capture "$tmp/err" checklist "$legacy" "$runs" --report --log "$runs"
[[ "$CAP_RC" -ne 0 ]]
assert_has "$(cat "$tmp/err")" "not found or unreadable: $runs"

if [[ "$(id -u)" != 0 ]]; then
    printf '%s\n' '[STATUS] ok|hidden|secret' > "$tmp/unreadable.log"
    chmod 000 "$tmp/unreadable.log"
    capture "$tmp/err" checklist "$legacy" "$runs" --report --log "$tmp/unreadable.log"
    chmod 644 "$tmp/unreadable.log" || true
    [[ "$CAP_RC" -ne 0 ]]
    assert_has "$(cat "$tmp/err")" "not found or unreadable: $tmp/unreadable.log"
fi

capture "$tmp/err" checklist "$legacy" "$runs" --list-runs
[[ "$CAP_RC" -eq 0 ]]
assert_has "$CAP_OUT" "run-20260404-010101.log  2026-04-04T01:01:01+00:00  ok=0 warn=1 fail=0  $runs/run-20260404-010101.log"
assert_has "$CAP_OUT" "run-20260303-060708.log  2026-03-03T06:07:08+00:00  ok=2 warn=0 fail=0  $runs/run-20260303-060708.log"
assert_has "$CAP_OUT" "run-20260202-030405.log  2026-02-02T03:04:05+00:00  ok=1 warn=1 fail=0  $runs/run-20260202-030405.log"
assert_has "$CAP_OUT" "run-20260101-000000.log  2026-01-01T00:00:00+00:00  ok=0 warn=0 fail=1  $runs/run-20260101-000000.log"
assert_has "$CAP_OUT" "legacy segments: 3"
assert_lacks "$CAP_OUT" "notes.log"
assert_lacks "$CAP_OUT" "not-a-run"
assert_lacks "$CAP_OUT" "latest.log"
list_apr="$(grep -n -F 'run-20260404-010101.log' <<<"$CAP_OUT" | head -n 1 | cut -d: -f1)"
list_mar="$(grep -n -F 'run-20260303-060708.log' <<<"$CAP_OUT" | head -n 1 | cut -d: -f1)"
list_feb="$(grep -n -F 'run-20260202-030405.log' <<<"$CAP_OUT" | head -n 1 | cut -d: -f1)"
list_jan="$(grep -n -F 'run-20260101-000000.log' <<<"$CAP_OUT" | head -n 1 | cut -d: -f1)"
[[ "$list_apr" -lt "$list_mar" && "$list_mar" -lt "$list_feb" && "$list_feb" -lt "$list_jan" ]]

# Broken latest.log falls back to the newest run file.
fb="$tmp/fallback"
mkdir -p "$fb"
printf '%s\n' \
    '===== vps-bootstrap @ 2026-05-05T05:05:05+00:00 =====' \
    '[STATUS] warn|fallback-marker|yes' \
    > "$fb/run-20260505-050505.log"
ln -sfn run-does-not-exist.log "$fb/latest.log"
capture "$tmp/err" checklist "$tmp/no-legacy.log" "$fb" --report
[[ "$CAP_RC" -eq 0 ]]
assert_has "$CAP_OUT" "$fb/run-20260505-050505.log"
assert_has "$CAP_OUT" "warn=1"
assert_has "$CAP_OUT" "fallback-marker"
assert_lacks "$CAP_OUT" "latest.log"

echo "PASS: per-run logs, --log, --list-runs, and --history"

# --- bootstrap allocates a per-run file and a latest symlink ---------------
prepare_fn="$(extract_fns "$ROOT/vps-bootstrap.sh" vps_bootstrap_prepare_run_log)"
[[ -n "$prepare_fn" ]]
real_date="$(command -v date)"
mkdir -p "$tmp/bin"
cat > "$tmp/bin/date" <<EOF
#!/bin/bash
if [[ "\${1:-}" == "+%Y%m%d-%H%M%S" ]]; then
    printf '20261218-120000\n'
    exit 0
fi
exec ${real_date} "\$@"
EOF
chmod +x "$tmp/bin/date"
logdir="$tmp/bootlogs"
cat > "$tmp/prepare.sh" <<EOF
#!/bin/bash
set -euo pipefail
$prepare_fn
export PATH="$tmp/bin:\$PATH"
umask 077
LOG_DIR="$logdir"
vps_bootstrap_prepare_run_log
printf 'first=%s\n' "\$RUN_LOG"
vps_bootstrap_prepare_run_log
printf 'second=%s\n' "\$RUN_LOG"
vps_bootstrap_prepare_run_log
printf 'third=%s\n' "\$RUN_LOG"
EOF
chmod +x "$tmp/prepare.sh"
prep_out="$(bash "$tmp/prepare.sh")"
first="$(sed -n 's/^first=//p' <<<"$prep_out")"
second="$(sed -n 's/^second=//p' <<<"$prep_out")"
third="$(sed -n 's/^third=//p' <<<"$prep_out")"
[[ "$first" == "$logdir/run-20261218-120000.log" ]]
[[ "$(basename "$second")" =~ ^run-20261218-120000-[0-9]+\.log$ ]]
[[ "$(basename "$third")" =~ ^run-20261218-120000-[0-9]+-1\.log$ ]]
[[ -f "$first" && -f "$second" && -f "$third" ]]
[[ "$(readlink "$logdir/latest.log")" == "$(basename "$third")" ]]
mode="$(stat -c '%a' "$logdir")"
[[ "$mode" == "755" || "$mode" == "0755" ]]
echo "PASS: bootstrap prepares a per-run log, collision suffix, and latest symlink"

# --- ICSDS_TOKEN leak check sees both log locations ------------------------
token_fn="$(extract_fns "$ROOT/VerifyChecklist.sh" vps_log_contains_icsds_token)"
[[ -n "$token_fn" ]]
cat > "$tmp/token.sh" <<EOF
#!/bin/bash
set -euo pipefail
$token_fn
LOG="\$1"
LOG_DIR="\$2"
if vps_log_contains_icsds_token; then
    echo leak
else
    echo clean
fi
EOF
chmod +x "$tmp/token.sh"
tok_log="$tmp/token-cumulative.log"
tok_dir="$tmp/token-runs"
mkdir -p "$tok_dir"
printf '%s\n' 'ICSDS_TOKEN_FILE=/etc/vps/token' > "$tok_log"
printf '%s\n' 'nothing to see' > "$tok_dir/run-20260101-000000.log"
printf '%s\n' 'ICSDS_TOKEN=not-a-log' > "$tok_dir/notes.txt"
[[ "$(bash "$tmp/token.sh" "$tok_log" "$tok_dir")" == "clean" ]]
printf '%s\n' 'export ICSDS_TOKEN=super-secret' >> "$tok_log"
[[ "$(bash "$tmp/token.sh" "$tok_log" "$tok_dir")" == "leak" ]]
printf '%s\n' 'ICSDS_TOKEN_FILE=/etc/vps/token' > "$tok_log"
printf '%s\n' 'leaked ICSDS_TOKEN=from-a-run' > "$tok_dir/run-20260101-000000.log"
[[ "$(bash "$tmp/token.sh" "$tok_log" "$tok_dir")" == "leak" ]]
echo "PASS: ICSDS_TOKEN leak check reads the cumulative log and per-run logs"
