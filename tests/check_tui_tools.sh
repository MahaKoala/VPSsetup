#!/usr/bin/env bash
# Default-on TUI tools, and a clean skip when INSTALL_TUI_TOOLS=0 or a CLI flag.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"

test_fail() { echo "FAIL: $*" >&2; exit 1; }

grep -q 'INSTALL_TUI_TOOLS="${INSTALL_TUI_TOOLS:-1}"' "$ROOT/bootstrap.env" \
    || test_fail "bootstrap.env must default INSTALL_TUI_TOOLS to 1"
grep -q 'INSTALL_TUI_TOOLS="1"' "$ROOT/cloud-init.yaml" \
    || test_fail "cloud-init.yaml must install TUI tools by default"
grep -q 'INSTALL_TUI_TOOLS' "$ROOT/vps-init.sh" || test_fail "vps-init.sh must know INSTALL_TUI_TOOLS"
grep -q 'INSTALL_TUI_TOOLS' "$ROOT/lib/vps-menu.sh" || test_fail "menu must record INSTALL_TUI_TOOLS"
grep -q 'Tailscale is the only toggle' "$ROOT/lib/vps-menu.sh" \
    || test_fail "core menu prompt changed"

for script in vps-init.sh vps-bootstrap.sh vps-tools.sh vps-vibecode-crush.sh vps-deepseek-superagent.sh; do
    grep -q 'INSTALL_TUI_TOOLS' "$ROOT/$script" || test_fail "$script missing INSTALL_TUI_TOOLS"
done

# Pinned direct release URLs. No GitHub API and no Cargo compile.
bootstrap_text="$(cat "$ROOT/vps-bootstrap.sh")"
case "$bootstrap_text" in
    *'https://github.com/ClementTsang/bottom/releases/download/'*) ;;
    *) test_fail "bottom download is not a pinned release URL" ;;
esac
case "$bootstrap_text" in
    *'https://github.com/orf/gping/releases/download/gping-v'*) ;;
    *) test_fail "gping download is not a pinned release URL" ;;
esac
case "$bootstrap_text" in
    *'https://github.com/lsd-rs/lsd/releases/download/v'*) ;;
    *) test_fail "lsd fallback is not a pinned release URL" ;;
esac
case "$bootstrap_text" in
    *api.github.com*) test_fail "TUI install must not call the GitHub API" ;;
esac
case "$bootstrap_text" in
    *cargo*) test_fail "TUI install must not compile with Cargo" ;;
esac
grep -q '0.15.0' "$ROOT/vps-bootstrap.sh" || test_fail "bottom pin missing"
grep -q '1.21.0' "$ROOT/vps-bootstrap.sh" || test_fail "gping pin missing"
grep -q '1.2.0' "$ROOT/vps-bootstrap.sh" || test_fail "lsd pin missing"
grep -q '02aabca9cd9dd41d3fbf3642e96b5a7b266027fd0ba9eb78a96e4c5eeabcd8c8' "$ROOT/vps-bootstrap.sh"
grep -q '1b70cef7d66fedc6df227f85d34a4238d99f3e3800cfb3fd14bafb072b6dece9' "$ROOT/vps-bootstrap.sh"
grep -q '965d4246cdc6907957199b3f2732e52e36e37a4162a6d15a86f3d26c223a01ef' "$ROOT/vps-bootstrap.sh"
grep -q '49af7566b5b3cac2b1692cc0fd12522519a362d9ce3b45daa29ecf6912d9baa6' "$ROOT/vps-bootstrap.sh"
grep -q 'b212d4c941fa0960c44d94d44039645802a5b7cc8554900e4d53bab5b2574f07' "$ROOT/vps-bootstrap.sh"
grep -q '9f799c1258b6acbefbb2135b6128ab4369ea3872fb1d402cb5375aa7184dd677' "$ROOT/vps-bootstrap.sh"

# shellcheck disable=SC1091
source "$ROOT/lib/vps-menu.sh"
unset INSTALL_TUI_TOOLS
summary="$(vps_menu_summary)"
case "$summary" in
    *tui=1*) ;;
    *) test_fail "summary should show tui=1 by default: $summary" ;;
esac
INSTALL_TUI_TOOLS=0
summary="$(vps_menu_summary)"
case "$summary" in
    *tui=0*) ;;
    *) test_fail "summary should show tui=0 when disabled" ;;
esac
echo "PASS: TUI tools default on in config, cloud-init, and the menu summary"

unset INSTALL_TUI_TOOLS
# shellcheck disable=SC1091
source "$ROOT/bootstrap.env"
[[ "$INSTALL_TUI_TOOLS" == "1" ]]
INSTALL_TUI_TOOLS=0
# shellcheck disable=SC1091
source "$ROOT/bootstrap.env"
[[ "$INSTALL_TUI_TOOLS" == "0" ]]
echo "PASS: bootstrap.env keeps an explicit INSTALL_TUI_TOOLS=0"

cli="$(awk '/^# cli-flags-begin$/,/^# cli-flags-end$/' "$ROOT/vps-init.sh")"
[[ -n "$cli" ]] || test_fail "vps_apply_cli_flags is missing"
# shellcheck disable=SC1090
eval "$cli"
unset INSTALL_TUI_TOOLS
vps_apply_cli_flags --no-tui-tools
[[ "$INSTALL_TUI_TOOLS" == "0" ]]
vps_apply_cli_flags --skip-tui-tools
[[ "$INSTALL_TUI_TOOLS" == "0" ]]
vps_apply_cli_flags --tui-tools
[[ "$INSTALL_TUI_TOOLS" == "1" ]]
vps_apply_cli_flags --unrelated
[[ "$INSTALL_TUI_TOOLS" == "1" ]]
echo "PASS: CLI flags toggle INSTALL_TUI_TOOLS"

names="$(sed -n '/^OPTION_FLAG_NAMES=(/,/^)/p' "$ROOT/vps-init.sh")"
fns="$(awk '
  /^capture_explicit_options\(\)/ {p=1}
  /^apply_explicit_options\(\)/ {p=1}
  p {print}
  p && /^}$/ {print ""; p=0}
' "$ROOT/vps-init.sh")"
env_file="$(mktemp)"
printf 'INSTALL_TUI_TOOLS=1\nKEEP=1\n' > "$env_file"
# shellcheck disable=SC2097,SC2098
bash -c "set -euo pipefail"$'\n'"$fns"$'\n'"$names"$'\n''
ENV_FILE=$1
unset INSTALL_TUI_TOOLS
INSTALL_TUI_TOOLS=0
capture_explicit_options
# shellcheck disable=SC1090
source "$ENV_FILE"
apply_explicit_options
[[ "$INSTALL_TUI_TOOLS" == 0 ]]
[[ "$KEEP" == 1 ]]
' _ "$env_file"
rm -f "$env_file"
echo "PASS: explicit INSTALL_TUI_TOOLS=0 beats a saved bootstrap.env"

tui="$(awk '/^# tui-tools-begin$/,/^# tui-tools-end$/' "$ROOT/vps-bootstrap.sh")"
[[ -n "$tui" ]] || test_fail "TUI installer functions are missing"
# shellcheck disable=SC1090
eval "$tui"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export VPS_TUI_BIN_DIR="$tmp/bin"
mkdir -p "$VPS_TUI_BIN_DIR"
export PATH="$VPS_TUI_BIN_DIR:$PATH"
export CURL_LOG="$tmp/curl.log"
export APT_LOG="$tmp/apt.log"
export SYS_LOG="$tmp/sys.log"

sha256sum() {
    if [[ "${1:-}" == "-c" ]]; then
        return 0
    fi
    printf '%s  -\n' "0000000000000000000000000000000000000000000000000000000000000000"
}
apt-get() {
    printf '%s\n' "$*" >> "$APT_LOG"
    local arg
    for arg in "$@"; do
        case "$arg" in
            lsd)
                if [[ "${LSD_APT_FAIL:-0}" == "1" ]]; then
                    return 1
                fi
                printf '%s\n' '#!/bin/sh' 'echo "lsd 1.0.0"' > "$VPS_TUI_BIN_DIR/lsd"
                chmod +x "$VPS_TUI_BIN_DIR/lsd"
                ;;
            *.deb)
                if [[ "$arg" == *bottom* || "$arg" == *btm* ]]; then
                    printf '%s\n' '#!/bin/sh' 'echo "bottom 0.15.0"' > "$VPS_TUI_BIN_DIR/btm"
                    chmod +x "$VPS_TUI_BIN_DIR/btm"
                elif [[ "$arg" == *lsd* ]]; then
                    printf '%s\n' '#!/bin/sh' 'echo "lsd 1.2.0"' > "$VPS_TUI_BIN_DIR/lsd"
                    chmod +x "$VPS_TUI_BIN_DIR/lsd"
                fi
                ;;
        esac
    done
    return 0
}
curl() {
    printf '%s\n' "$*" >> "$CURL_LOG"
    local dest="" prev="" arg
    for arg in "$@"; do
        if [[ "$prev" == "-o" ]]; then
            dest="$arg"
        fi
        prev="$arg"
    done
    [[ -n "$dest" ]]
    if [[ "$*" == *gping* ]]; then
        local pack
        pack="$(mktemp -d)"
        printf '%s\n' '#!/bin/sh' 'echo "gping 1.21.0"' > "$pack/gping"
        chmod +x "$pack/gping"
        tar -czf "$dest" -C "$pack" gping
        rm -rf "$pack"
    else
        printf 'fake-deb\n' > "$dest"
    fi
}
systemctl() {
    printf '%s\n' "$*" >> "$SYS_LOG"
    if [[ "${SYSTEMCTL_ENABLE_FAIL:-0}" == "1" && "$1" == "enable" ]]; then
        return 1
    fi
    if [[ "$1" == "cat" && "$2" == "vnstat.service" ]]; then
        return 0
    fi
    if [[ "$1" == "cat" ]]; then
        return 1
    fi
    return 0
}
export -f sha256sum apt-get curl systemctl

reset_logs() {
    : > "$CURL_LOG"
    : > "$APT_LOG"
    : > "$SYS_LOG"
    rm -f "$VPS_TUI_BIN_DIR/btm" "$VPS_TUI_BIN_DIR/gping" "$VPS_TUI_BIN_DIR/lsd"
}

run_install() {
    local rc=0
    set +e
    vps_install_tui_tools >/dev/null
    rc=$?
    set -e
    printf '%s' "$rc"
}

reset_logs
unset INSTALL_TUI_TOOLS LSD_APT_FAIL SYSTEMCTL_ENABLE_FAIL
export VPS_TUI_ARCH=amd64 VPS_ASSUME_SYSTEMD=1
rc="$(run_install)"
[[ "$rc" == "0" ]] || test_fail "default install exited $rc"
grep -q 'bmon' "$APT_LOG" || test_fail "bmon was not installed"
grep -q 'iftop' "$APT_LOG" || test_fail "iftop was not installed"
grep -q 'vnstat' "$APT_LOG" || test_fail "vnstat was not installed"
grep -q 'lsd' "$APT_LOG" || test_fail "lsd apt install was not attempted"
grep -q 'bottom_0.15.0-1_amd64.deb' "$CURL_LOG" || test_fail "bottom amd64 deb was not fetched"
grep -q 'gping-Linux-gnu-x86_64.tar.gz' "$CURL_LOG" || test_fail "gping amd64 tarball was not fetched"
grep -q 'enable --now vnstat' "$SYS_LOG" || test_fail "vnstat was not enabled"
[[ -x "$VPS_TUI_BIN_DIR/btm" && -x "$VPS_TUI_BIN_DIR/gping" && -x "$VPS_TUI_BIN_DIR/lsd" ]]
"$VPS_TUI_BIN_DIR/btm" --version | grep -q '0.15.0'
"$VPS_TUI_BIN_DIR/gping" --version | grep -q '1.21.0'
echo "PASS: default install fetches pinned amd64 artifacts and enables vnstat"

reset_logs
export VPS_TUI_ARCH=arm64 VPS_ASSUME_SYSTEMD=0
rc="$(run_install)"
[[ "$rc" == "0" ]] || test_fail "arm64 install exited $rc"
grep -q 'bottom_0.15.0-1_arm64.deb' "$CURL_LOG" || test_fail "bottom arm64 deb was not fetched"
grep -q 'gping-Linux-gnu-arm64.tar.gz' "$CURL_LOG" || test_fail "gping arm64 tarball was not fetched"
[[ ! -s "$SYS_LOG" ]] || test_fail "systemctl ran without systemd: $(cat "$SYS_LOG")"
echo "PASS: arm64 artifacts install and non-systemd skips vnstat"

reset_logs
export VPS_TUI_ARCH=amd64 VPS_ASSUME_SYSTEMD=1 SYSTEMCTL_ENABLE_FAIL=1
rc="$(run_install)"
[[ "$rc" == "0" ]] || test_fail "vnstat enable failure aborted the install ($rc)"
unset SYSTEMCTL_ENABLE_FAIL
echo "PASS: a vnstat enable failure does not abort provisioning"

reset_logs
export LSD_APT_FAIL=1 VPS_ASSUME_SYSTEMD=0
rc="$(run_install)"
[[ "$rc" == "0" ]] || test_fail "lsd fallback exited $rc"
grep -q 'lsd_1.2.0_amd64.deb' "$CURL_LOG" || test_fail "lsd deb fallback was not fetched"
"$VPS_TUI_BIN_DIR/lsd" --version | grep -q '1.2.0'
unset LSD_APT_FAIL
echo "PASS: lsd falls back to the pinned deb when apt has no package"

reset_logs
export INSTALL_TUI_TOOLS=0
rc="$(run_install)"
[[ "$rc" == "0" ]] || test_fail "disabled install exited $rc"
[[ ! -s "$APT_LOG" && ! -s "$CURL_LOG" && ! -s "$SYS_LOG" ]] || test_fail "disabled install still did work"
echo "PASS: INSTALL_TUI_TOOLS=0 installs nothing"

reset_logs
unset INSTALL_TUI_TOOLS
export VPS_TUI_ARCH=ppc64el
rc="$(run_install)"
[[ "$rc" != "0" ]] || test_fail "unsupported architecture succeeded"
[[ ! -s "$CURL_LOG" ]] || test_fail "unsupported architecture still downloaded artifacts"
echo "PASS: an unsupported architecture fails before download"

reset_logs
export VPS_TUI_ARCH=amd64 VPS_ASSUME_SYSTEMD=1
printf '%s\n' '#!/bin/sh' 'echo "bottom 0.15.0"' > "$VPS_TUI_BIN_DIR/btm"
printf '%s\n' '#!/bin/sh' 'echo "gping 1.21.0"' > "$VPS_TUI_BIN_DIR/gping"
printf '%s\n' '#!/bin/sh' 'echo "lsd 1.1.0"' > "$VPS_TUI_BIN_DIR/lsd"
chmod +x "$VPS_TUI_BIN_DIR/btm" "$VPS_TUI_BIN_DIR/gping" "$VPS_TUI_BIN_DIR/lsd"
rc="$(run_install)"
[[ "$rc" == "0" ]] || test_fail "re-run exited $rc"
[[ ! -s "$CURL_LOG" ]] || test_fail "re-run downloaded artifacts again: $(cat "$CURL_LOG")"
grep -q 'bmon' "$APT_LOG" || test_fail "re-run skipped apt packages"
echo "PASS: a re-run keeps apt idempotent and skips pinned binaries"

verify="$(awk '/^# verify-tui-begin$/,/^# verify-tui-end$/' "$ROOT/VerifyChecklist.sh")"
[[ -n "$verify" ]] || test_fail "VerifyChecklist TUI check is missing"
# shellcheck disable=SC1090
eval "$verify"
OKS=()
WARNS=()
FAILS=()
ok() { OKS+=("$*"); }
warn() { WARNS+=("$*"); }
fail() { FAILS+=("$*"); }
INSTALL_TUI_TOOLS=0
vps_verify_tui_tools
[[ "${#FAILS[@]}" -eq 0 && "${#WARNS[@]}" -eq 0 ]] || test_fail "disabled verify warned or failed"
case "${OKS[*]}" in
    *intentionally\ disabled*) ;;
    *) test_fail "disabled verify did not report the skip" ;;
esac
OKS=()
WARNS=()
FAILS=()
INSTALL_TUI_TOOLS=1
VPS_ASSUME_SYSTEMD=0
PATH="/nonexistent" vps_verify_tui_tools
[[ "${#FAILS[@]}" -eq 0 ]] || test_fail "missing tools failed the checklist"
[[ "${#WARNS[@]}" -eq 6 ]] || test_fail "expected 6 missing-tool warnings, got ${#WARNS[@]}"
case "${OKS[*]}" in
    *systemd\ is\ not\ active*) ;;
    *) test_fail "non-systemd verify did not report a clean skip" ;;
esac
OKS=()
WARNS=()
FAILS=()
for cmd in bmon iftop vnstat; do
    printf '%s\n' '#!/bin/sh' 'echo ok' > "$VPS_TUI_BIN_DIR/$cmd"
    chmod +x "$VPS_TUI_BIN_DIR/$cmd"
done
PATH="$VPS_TUI_BIN_DIR:/nonexistent" VPS_ASSUME_SYSTEMD=1 vps_verify_tui_tools
[[ "${#FAILS[@]}" -eq 0 && "${#WARNS[@]}" -eq 0 ]] || test_fail "present tools did not verify cleanly: warns=${WARNS[*]:-}"
echo "PASS: VerifyChecklist reports TUI tools and does not fail when they are disabled"

grep -q 'INSTALL_TUI_TOOLS' "$ROOT/README.md" || test_fail "README.md does not document INSTALL_TUI_TOOLS"
echo "PASS: README documents the TUI toggle"
echo "ALL TUI TOOL CHECKS PASSED"
