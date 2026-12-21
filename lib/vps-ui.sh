#!/usr/bin/env bash
# ANSI colorization and formatted installer output for VPSsetup.
# Safe to source from tests and workers. Honors NO_COLOR, TERM=dumb,
# non-TTY stdout, FORCE_COLOR=1, and VPS_NO_COLOR=1 / --no-color.

vps_ui_color_enabled() {
    if [[ "${VPS_NO_COLOR:-0}" == "1" ]]; then
        return 1
    fi
    if [[ -n "${NO_COLOR:-}" ]]; then
        return 1
    fi
    if [[ "${FORCE_COLOR:-}" == "1" || "${CLICOLOR_FORCE:-}" == "1" ]]; then
        return 0
    fi
    if [[ ! -t 1 ]]; then
        return 1
    fi
    if [[ -z "${TERM:-}" || "${TERM}" == "dumb" ]]; then
        return 1
    fi
    return 0
}

vps_ui_paint() {
    local code="$1"
    shift
    if vps_ui_color_enabled; then
        printf '\033[%sm%s\033[0m' "$code" "$*"
    else
        printf '%s' "$*"
    fi
}

vps_ui_banner() {
    local title="${1:-VPSsetup}"
    printf '\n%s\n' "$(vps_ui_paint '1;36' "======== ${title} ========")"
}

vps_ui_step() {
    printf '%s\n' "$(vps_ui_paint '1;34' "=== $* ===")"
}

vps_ui_ok() {
    printf '%s %s\n' "$(vps_ui_paint '0;32' '[OK]')" "$*"
}

vps_ui_warn() {
    printf '%s %s\n' "$(vps_ui_paint '0;33' '[WARN]')" "$*" >&2
}

vps_ui_fail() {
    printf '%s %s\n' "$(vps_ui_paint '0;31' '[FAIL]')" "$*" >&2
}

vps_ui_info() {
    printf '%s %s\n' "$(vps_ui_paint '0;36' '[INFO]')" "$*"
}

vps_ui_cmd() {
    printf '    %s\n' "$(vps_ui_paint '1;37' "$*")"
}

vps_ui_load() {
    local candidate
    for candidate in \
        "${VPS_LIB_DIR:-/usr/local/lib/vpssetup}/vps-ui.sh" \
        "$(dirname "${BASH_SOURCE[0]}")/vps-ui.sh" \
        "$(dirname "${BASH_SOURCE[0]}")/../lib/vps-ui.sh"; do
        if [[ -f "$candidate" ]]; then
            # shellcheck disable=SC1090
            source "$candidate"
            return 0
        fi
    done
    return 1
}
