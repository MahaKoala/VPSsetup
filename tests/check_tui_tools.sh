#!/usr/bin/env bash
# TUI tools are installed by default and can be turned off by env or CLI.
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

write_script() {
    local dest="$1" fns="$2" body="$3"
    {
        printf '%s\n' '#!/bin/bash' 'set -euo pipefail'
        printf '%s\n' "$fns"
        printf '%s\n' "$body"
    } > "$dest"
    chmod +x "$dest"
}

grep -q 'INSTALL_TUI_TOOLS="${INSTALL_TUI_TOOLS:-1}"' "$ROOT/bootstrap.env"
grep -q 'INSTALL_TUI_TOOLS="1"' "$ROOT/cloud-init.yaml"
grep -q 'INSTALL_TUI_TOOLS' "$ROOT/vps-init.sh"
grep -q -- '--no-tui-tools' "$ROOT/vps-init.sh"
grep -q 'INSTALL_TUI_TOOLS' "$ROOT/lib/vps-menu.sh"
grep -q 'bmon iftop vnstat' "$ROOT/vps-bootstrap.sh"
grep -q 'ClementTsang/bottom/releases/download' "$ROOT/vps-bootstrap.sh"
grep -q 'orf/gping/releases/download' "$ROOT/vps-bootstrap.sh"
grep -q 'lsd-rs/lsd/releases/download' "$ROOT/vps-bootstrap.sh"
grep -q '0.15.0' "$ROOT/vps-bootstrap.sh"
grep -q '1.21.0' "$ROOT/vps-bootstrap.sh"
grep -q '1.2.0' "$ROOT/vps-bootstrap.sh"
grep -q 'vnstatd' "$ROOT/vps-bootstrap.sh"
grep -q 'vps_tui_check' "$ROOT/VerifyChecklist.sh"
echo "PASS: TUI tools default on in bootstrap.env, cloud-init, menu, and installer"

# shellcheck disable=SC1091
source "$ROOT/lib/vps-menu.sh"
state="$(vps_menu_state_for core)"
case " $state " in
    *" tailscale "*|*" tui-tools "*) ;;
    *) echo "FAIL: core menu state missing a default-on toggle: $state" >&2; exit 1 ;;
esac
case " $state " in
    *" tui-tools "*) ;;
    *) echo "FAIL: TUI tools are not on in the core menu by default" >&2; exit 1 ;;
esac
INSTALL_TUI_TOOLS=0
state="$(vps_menu_state_for core)"
case " $state " in
    *" tui-tools "*) echo "FAIL: INSTALL_TUI_TOOLS=0 still shows tui-tools" >&2; exit 1 ;;
esac
INSTALL_TUI_TOOLS=1
vps_apply_preset minimal
[[ "$INSTALL_TUI_TOOLS" == 1 ]]
INSTALL_TUI_TOOLS=0
vps_apply_preset full-ai
[[ "$INSTALL_TUI_TOOLS" == 0 ]]
unset INSTALL_TUI_TOOLS
echo "PASS: menu defaults TUI tools on and presets do not override an explicit value"

parser="$(extract_fns "$ROOT/vps-init.sh" vps_parse_init_args)"
[[ -n "$parser" ]]
write_script "$tmp/parse.sh" "$parser" '
unset INSTALL_TUI_TOOLS
vps_parse_init_args --no-tui-tools
printf "no=%s\n" "$INSTALL_TUI_TOOLS"
INSTALL_TUI_TOOLS=1
vps_parse_init_args --skip-tui-tools
printf "skip=%s\n" "$INSTALL_TUI_TOOLS"
vps_parse_init_args --tui-tools --ignored
printf "on=%s\n" "$INSTALL_TUI_TOOLS"
'
out="$(bash "$tmp/parse.sh")"
[[ "$out" == $'no=0\nskip=0\non=1' ]]
echo "PASS: --no-tui-tools and --skip-tui-tools disable; --tui-tools enables"

bootstrap_fns="$(extract_fns "$ROOT/vps-bootstrap.sh" vps_tui_)"
[[ -n "$bootstrap_fns" ]]

make_fakes() {
    local bin="$1"
    mkdir -p "$bin" "$tmp/work"
    cat > "$bin/dpkg" <<'EOF'
#!/bin/bash
if [[ "${1:-}" == "--print-architecture" ]]; then
    printf '%s\n' "${FAKE_ARCH:-amd64}"
    exit 0
fi
if [[ "${1:-}" == "-i" ]]; then
    echo "dpkg $*" >> "${DPKG_LOG:?}"
    exit "${DPKG_RC:-1}"
fi
exit 0
EOF
    cat > "$bin/apt-get" <<'EOF'
#!/bin/bash
echo "$*" >> "${APT_LOG:?}"
if [[ "$*" == *lsd* ]]; then
    if [[ "${APT_PROVIDE_LSD:-0}" == 1 ]]; then
        cat > "${LSD_BIN:?}" <<'SH'
#!/bin/bash
echo "lsd 1.0.0-apt"
SH
        chmod +x "${LSD_BIN}"
        exit 0
    fi
    exit 1
fi
exit 0
EOF
    cat > "$bin/curl" <<'CURL_EOF'
#!/bin/bash
url=""
out=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        -o) out="$2"; shift 2 ;;
        -*) shift ;;
        *) url="$1"; shift ;;
    esac
done
echo "$url" >> "${CURL_LOG:?}"
if [[ "${CURL_FAIL_DEB:-0}" == 1 && "$url" == *.deb ]]; then
    exit 1
fi
mkdir -p "${FAKE_STAGE:?}"
if [[ "$url" == *.deb ]]; then
    printf 'not-a-real-deb\n' > "$out"
    exit 0
fi
name="btm"
ver="0.15.0"
if [[ "$url" == *gping* ]]; then
    name="gping"
    ver="1.21.0"
elif [[ "$url" == *lsd* ]]; then
    name="lsd"
    ver="1.2.0"
fi
stage="$(mktemp -d)"
cat > "$stage/$name" <<EOF
#!/bin/bash
if [[ "$name" == btm ]]; then
    echo "bottom $ver"
else
    echo "$name $ver"
fi
EOF
    chmod +x "$stage/$name"
    tar -czf "$out" -C "$stage" "$name"
    rm -rf "$stage"
CURL_EOF
    cat > "$bin/systemctl" <<'EOF'
#!/bin/bash
echo "$*" >> "${SYSTEMCTL_LOG:?}"
if [[ "${1:-}" == cat ]]; then
    case "${2:-}" in
        vnstat.service) [[ "${HAVE_VNSTAT_UNIT:-1}" == 1 ]] ;;
        vnstatd.service) [[ "${HAVE_VNSTATD_UNIT:-0}" == 1 ]] ;;
        *) exit 1 ;;
    esac
    exit
fi
if [[ "${1:-}" == is-active ]]; then
    case "${2:-}" in
        vnstat.service|vnstatd.service) [[ "${VNSTAT_ACTIVE:-1}" == 1 ]] ;;
        *) exit 1 ;;
    esac
    exit
fi
exit 0
EOF
    cat > "$bin/ps" <<'EOF'
#!/bin/bash
    if [[ "$*" == *-p\ 1* ]]; then
        printf '%s\n' "${FAKE_PID1:-tini}"
        exit 0
    fi
exec /bin/ps "$@"
EOF
    chmod +x "$bin/dpkg" "$bin/apt-get" "$bin/curl" "$bin/systemctl" "$bin/ps"
}

make_fakes "$tmp/fake"

run_tui() {
    local bindir="$1" body="$2"
    write_script "$tmp/tui-run.sh" "$bootstrap_fns" "$body"
    mkdir -p "$bindir" "$tmp/systemd"
    APT_LOG="$tmp/apt.log"
    CURL_LOG="$tmp/curl.log"
    DPKG_LOG="$tmp/dpkg.log"
    SYSTEMCTL_LOG="$tmp/systemctl.log"
    : > "$APT_LOG"
    : > "$CURL_LOG"
    : > "$DPKG_LOG"
    : > "$SYSTEMCTL_LOG"
    PATH="$tmp/fake:$bindir:$PATH" \
    VPS_TUI_BIN_DIR="$bindir" \
    VPS_SYSTEMD_RUN_DIR="$tmp/systemd" \
    APT_LOG="$APT_LOG" \
    CURL_LOG="$CURL_LOG" \
    DPKG_LOG="$DPKG_LOG" \
    SYSTEMCTL_LOG="$SYSTEMCTL_LOG" \
    LSD_BIN="$bindir/lsd" \
    FAKE_STAGE="$tmp/work" \
        bash "$tmp/tui-run.sh"
}

run_tui "$tmp/off" 'INSTALL_TUI_TOOLS=0 vps_tui_install'
[[ ! -s "$tmp/apt.log" ]]
[[ ! -s "$tmp/curl.log" ]]
echo "PASS: INSTALL_TUI_TOOLS=0 skips apt and GitHub downloads"

run_tui "$tmp/on" 'unset INSTALL_TUI_TOOLS; APT_PROVIDE_LSD=1 vps_tui_install'
grep -q 'bmon iftop vnstat' "$tmp/apt.log"
grep -q 'install -y --no-install-recommends lsd' "$tmp/apt.log"
grep -q 'bottom/releases/download/0.15.0/bottom_x86_64-unknown-linux-gnu.tar.gz' "$tmp/curl.log"
grep -q 'gping/releases/download/gping-v1.21.0/gping-Linux-gnu-x86_64.tar.gz' "$tmp/curl.log"
if grep -q 'lsd-rs/lsd' "$tmp/curl.log"; then
    echo "FAIL: apt lsd success still downloaded a GitHub lsd artifact" >&2
    exit 1
fi
[[ "$(PATH="$tmp/on:$PATH" "$tmp/on/btm" --version)" == "bottom 0.15.0" ]]
[[ "$(PATH="$tmp/on:$PATH" "$tmp/on/gping" --version)" == "gping 1.21.0" ]]
[[ "$(PATH="$tmp/on:$PATH" "$tmp/on/lsd" --version)" == "lsd 1.0.0-apt" ]]
[[ ! -s "$tmp/systemctl.log" ]]
echo "PASS: default install uses apt for monitors and lsd, and pinned GitHub builds for btm and gping"

run_tui "$tmp/on" 'unset INSTALL_TUI_TOOLS; APT_PROVIDE_LSD=1 vps_tui_install'
if grep -q 'ClementTsang/bottom\|orf/gping' "$tmp/curl.log"; then
    echo "FAIL: re-run downloaded bottom or gping again" >&2
    cat "$tmp/curl.log" >&2
    exit 1
fi
echo "PASS: pinned btm and gping are not downloaded again"

run_tui "$tmp/fallback" 'unset INSTALL_TUI_TOOLS; APT_PROVIDE_LSD=0 CURL_FAIL_DEB=1 vps_tui_install'
grep -q 'lsd-rs/lsd/releases/download/v1.2.0/lsd-v1.2.0-x86_64-unknown-linux-gnu.tar.gz' "$tmp/curl.log"
[[ "$(PATH="$tmp/fallback:$PATH" "$tmp/fallback/lsd" --version)" == "lsd 1.2.0" ]]
echo "PASS: lsd falls back to the pinned tarball when apt and the .deb are unavailable"

run_tui "$tmp/arm" 'unset INSTALL_TUI_TOOLS; FAKE_ARCH=arm64 APT_PROVIDE_LSD=1 vps_tui_install'
grep -q 'bottom_aarch64-unknown-linux-gnu.tar.gz' "$tmp/curl.log"
grep -q 'gping-Linux-gnu-arm64.tar.gz' "$tmp/curl.log"
echo "PASS: arm64 selects the aarch64 bottom archive and the arm64 gping archive"

write_script "$tmp/arch.sh" "$bootstrap_fns" 'vps_tui_arch'
if PATH="$tmp/fake:$PATH" FAKE_ARCH=i386 bash "$tmp/arch.sh" >/dev/null 2>"$tmp/arch.err"; then
    echo "FAIL: unsupported architecture was accepted" >&2
    exit 1
fi
grep -q 'amd64 and arm64' "$tmp/arch.err"
echo "PASS: architectures other than amd64 and arm64 are refused"

mkdir -p "$tmp/systemd"
write_script "$tmp/svc.sh" "$bootstrap_fns" '
: > "$SYSTEMCTL_LOG"
vps_tui_enable_vnstat
'
PATH="$tmp/fake:$PATH" \
VPS_SYSTEMD_RUN_DIR="$tmp/systemd" \
SYSTEMCTL_LOG="$tmp/systemctl.log" \
FAKE_PID1=systemd \
HAVE_VNSTAT_UNIT=1 \
HAVE_VNSTATD_UNIT=0 \
    bash "$tmp/svc.sh"
grep -q 'enable --now vnstat.service' "$tmp/systemctl.log"
if grep -q 'vnstatd.service' "$tmp/systemctl.log"; then
    echo "FAIL: vnstatd was enabled when vnstat.service exists" >&2
    exit 1
fi
PATH="$tmp/fake:$PATH" \
VPS_SYSTEMD_RUN_DIR="$tmp/systemd" \
SYSTEMCTL_LOG="$tmp/svc2.log" \
FAKE_PID1=systemd \
HAVE_VNSTAT_UNIT=0 \
HAVE_VNSTATD_UNIT=1 \
    bash "$tmp/svc.sh"
grep -q 'enable --now vnstatd.service' "$tmp/svc2.log"
PATH="$tmp/fake:$PATH" \
VPS_SYSTEMD_RUN_DIR="$tmp/no-such-systemd" \
SYSTEMCTL_LOG="$tmp/svc3.log" \
FAKE_PID1=tini \
    bash "$tmp/svc.sh"
[[ ! -s "$tmp/svc3.log" ]]
echo "PASS: vnstat service starts only when systemd is active"

check_fns="$(extract_fns "$ROOT/VerifyChecklist.sh" vps_tui_)"
[[ -n "$check_fns" ]]
write_script "$tmp/check.sh" "$check_fns" '
section() { printf "SECTION %s\n" "$*"; }
ok() { CHK_OK=$((CHK_OK+1)); printf "OK %s\n" "$*"; }
fail() { CHK_FAIL=$((CHK_FAIL+1)); printf "FAIL %s\n" "$*"; }
CHK_OK=0
CHK_FAIL=0
vps_tui_check
printf "tally ok=%s fail=%s\n" "$CHK_OK" "$CHK_FAIL"
'
checklist_run() {
    PATH="$1" \
    VPS_SYSTEMD_RUN_DIR="$tmp/no-such-systemd" \
    INSTALL_TUI_TOOLS="${2-}" \
        /bin/bash "$tmp/check.sh"
}

disabled="$(checklist_run "$tmp/fake" 0)"
grep -q 'intentionally disabled' <<<"$disabled"
grep -q 'tally ok=1 fail=0' <<<"$disabled"
echo "PASS: checklist does not fail when INSTALL_TUI_TOOLS=0"

missing="$(checklist_run "$tmp/fake" 1)"
grep -q 'tally ok=1 fail=6' <<<"$missing"
echo "PASS: checklist reports each missing TUI tool when installation is on"

present_bin="$tmp/present"
mkdir -p "$present_bin"
for cmd in bmon iftop vnstat btm gping lsd; do
    printf '#!/bin/bash\nexit 0\n' > "$present_bin/$cmd"
    chmod +x "$present_bin/$cmd"
done
present="$(checklist_run "$present_bin:$tmp/fake" 1)"
grep -q 'tally ok=7 fail=0' <<<"$present"
grep -q 'systemd is not active' <<<"$present"
echo "PASS: checklist passes when the TUI tools are present and systemd is inactive"

echo "ALL TUI TOOL CHECKS PASSED"
