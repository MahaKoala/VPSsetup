#!/usr/bin/env bash
# Manual entry point when a VPS provider does not support cloud-init.
# No fixed username, hostname, SSH ID, or Tailscale key is embedded here.
set -Eeuo pipefail

if [[ -f "$(dirname "${BASH_SOURCE[0]}")/lib/vps-ui.sh" ]]; then
    # shellcheck disable=SC1091
    source "$(dirname "${BASH_SOURCE[0]}")/lib/vps-ui.sh"
elif [[ -f /usr/local/lib/vpssetup/vps-ui.sh ]]; then
    # shellcheck disable=SC1091
    source /usr/local/lib/vpssetup/vps-ui.sh
else
    vps_ui_fail() { printf '[FAIL] %s\n' "$*" >&2; }
    vps_ui_info() { printf '[INFO] %s\n' "$*"; }
    vps_ui_banner() { printf '\n======== %s ========\n' "${1:-VPSsetup}"; }
fi

[[ $EUID -eq 0 ]] || { vps_ui_fail "Run as root"; exit 1; }

vps_ui_banner "VPSsetup firstrun"
vps_ui_info "Downloading the shared installer, then running the standalone workers."

VPS_SETUP_REF="${VPS_SETUP_REF:-main}"
base="https://raw.githubusercontent.com/MahaKoala/VPSsetup/$VPS_SETUP_REF"
tmp="$(mktemp)"
trap 'rc=$?; rm -f "$tmp" || true; exit "$rc"' EXIT
curl -fLsS --retry 3 --max-time 120 "$base/vps-init.sh" -o "$tmp"
bash -n "$tmp"
bash "$tmp" "$@"
