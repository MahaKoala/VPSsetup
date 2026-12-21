#!/usr/bin/env bash
# Color helpers honor NO_COLOR, TERM=dumb, non-TTY stdout, FORCE_COLOR, and --no-color.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$ROOT/lib/vps-ui.sh"

fail() {
    echo "FAIL: $*" >&2
    exit 1
}

has_ansi() {
    grep -q $'\033\\[' <<<"$1"
}

plain="$(NO_COLOR=1 FORCE_COLOR=1 vps_ui_ok "ready")"
has_ansi "$plain" && fail "NO_COLOR still emitted ANSI: $plain"
[[ "$plain" == "[OK] ready" ]] || fail "unexpected NO_COLOR output: $plain"

plain="$(env -u FORCE_COLOR -u CLICOLOR_FORCE -u NO_COLOR TERM=dumb bash -c 'source "$1"; vps_ui_warn "careful"' _ "$ROOT/lib/vps-ui.sh" 2>&1)"
has_ansi "$plain" && fail "TERM=dumb or non-TTY emitted ANSI: $plain"

colored="$(env -u NO_COLOR FORCE_COLOR=1 bash -c 'source "$1"; vps_ui_fail "broken"' _ "$ROOT/lib/vps-ui.sh" 2>&1)"
has_ansi "$colored" || fail "FORCE_COLOR=1 did not emit ANSI: $colored"

nocolor_flag="$(env -u NO_COLOR FORCE_COLOR=1 VPS_NO_COLOR=1 bash -c 'source "$1"; vps_ui_banner "VPSsetup"' _ "$ROOT/lib/vps-ui.sh")"
has_ansi "$nocolor_flag" && fail "--no-color / VPS_NO_COLOR still emitted ANSI: $nocolor_flag"

# Installer fallback must exist before lib/ is fetched, and --help must not need root.
help_out="$(bash "$ROOT/vps-init.sh" --help)"
grep -q -- '--no-color' <<<"$help_out" || fail "vps-init.sh --help missing --no-color"
grep -q -- '--report' <<<"$help_out" || fail "vps-init.sh --help missing --report"
grep -q 'vps_ui_color_enabled' "$ROOT/vps-init.sh" || fail "inline color fallback missing from vps-init.sh"
grep -q 'lib/vps-ui.sh' "$ROOT/vps-init.sh" || fail "vps-init.sh does not install lib/vps-ui.sh"

# Checklist report on a non-TTY must stay free of ANSI even without --no-color.
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/runs"
printf '%s\n' '===== vps-bootstrap @ 2026-01-01T00:00:00+00:00 =====' '[STATUS] ok|demo|fine' > "$tmp/runs/run-20260101-000000.log"
ln -sfn run-20260101-000000.log "$tmp/runs/latest.log"
: > "$tmp/legacy.log"
report="$(env -u FORCE_COLOR -u CLICOLOR_FORCE VPS_BOOTSTRAP_LOG="$tmp/legacy.log" VPS_BOOTSTRAP_LOG_DIR="$tmp/runs" \
    bash "$ROOT/VerifyChecklist.sh" --report --history 0)"
has_ansi "$report" && fail "VerifyChecklist --report wrote ANSI on non-TTY: $report"

report_nocolor="$(env -u NO_COLOR FORCE_COLOR=1 VPS_BOOTSTRAP_LOG="$tmp/legacy.log" VPS_BOOTSTRAP_LOG_DIR="$tmp/runs" \
    bash "$ROOT/VerifyChecklist.sh" --report --history 0 --no-color)"
has_ansi "$report_nocolor" && fail "VerifyChecklist --no-color wrote ANSI: $report_nocolor"

echo "PASS: colorization respects NO_COLOR, TERM=dumb, non-TTY, FORCE_COLOR, and --no-color"
