#!/usr/bin/env bash
# VerifyChecklist.sh — post-deploy health and security audit.
#
# Usage:
#   sudo bash VerifyChecklist.sh             # full audit (recommended)
#   sudo bash VerifyChecklist.sh --quiet     # only show warnings, failures, summary
#   sudo bash VerifyChecklist.sh --report    # latest run [STATUS] tally and prior-run summaries
#   sudo bash VerifyChecklist.sh --report --log <file> [--log <file> ...]
#                                            # full [STATUS] report for each selected file
#   sudo bash VerifyChecklist.sh --list-runs # saved run logs, newest first, then exit
#   sudo bash VerifyChecklist.sh --history <N>
#                                            # prior runs to summarize (default 5; 0 hides them)
#   sudo bash VerifyChecklist.sh --help
#   sudo bash VerifyChecklist.sh --no-color
#
# Log paths (override with VPS_BOOTSTRAP_LOG and VPS_BOOTSTRAP_LOG_DIR):
#   /var/log/vps-bootstrap.log
#   /var/log/vps-bootstrap/latest.log
#   /var/log/vps-bootstrap/run-YYYYMMDD-HHMMSS.log
#
# Exit code: 0 if no failures, 1 if any check failed.
# --list-runs exits 0. A missing or unreadable --log file exits 1.

set -u

# ---------- arg parsing ----------
QUIET=0
REPORT_ONLY=0
LIST_RUNS=0
HISTORY_N=5
SELECTED_LOGS=()
while [[ $# -gt 0 ]]; do
    case "$1" in
        --quiet|-q)  QUIET=1; shift ;;
        --report|-r) REPORT_ONLY=1; shift ;;
        --list-runs) LIST_RUNS=1; shift ;;
        --history)
            [[ $# -ge 2 ]] || { echo "ERROR: --history requires a non-negative integer" >&2; exit 1; }
            shift
            HISTORY_N="$1"
            shift
            ;;
        --history=*)
            HISTORY_N="${1#*=}"
            shift
            ;;
        --log)
            [[ $# -ge 2 ]] || { echo "ERROR: --log requires a file path" >&2; exit 1; }
            shift
            SELECTED_LOGS+=("$1")
            shift
            ;;
        --log=*)
            SELECTED_LOGS+=("${1#*=}")
            shift
            ;;
        --help|-h)
            awk 'NR==1 {next} /^#/ {print; next} {exit}' "$0"
            exit 0
            ;;
        --no-color) VPS_NO_COLOR=1; shift ;;
        *) echo "Unknown arg: $1" >&2; exit 1 ;;
    esac
done
if [[ ! "$HISTORY_N" =~ ^[0-9]+$ ]]; then
    echo "ERROR: --history requires a non-negative integer" >&2
    exit 1
fi
HISTORY_N=$((10#$HISTORY_N))

# ---------- helpers ----------
_vps_ui_loaded=0
for _vps_ui in \
    "${VPS_LIB_DIR:-/usr/local/lib/vpssetup}/vps-ui.sh" \
    "$(dirname "${BASH_SOURCE[0]}")/lib/vps-ui.sh" \
    "$(dirname "${BASH_SOURCE[0]}")/../lib/vps-ui.sh"; do
    if [[ -f "$_vps_ui" ]]; then
        # shellcheck disable=SC1090
        source "$_vps_ui"
        _vps_ui_loaded=1
        break
    fi
done
unset _vps_ui
if (( ! _vps_ui_loaded )); then
    vps_ui_color_enabled() {
        if [[ "${VPS_NO_COLOR:-0}" == "1" ]]; then return 1; fi
        if [[ -n "${NO_COLOR:-}" ]]; then return 1; fi
        if [[ "${FORCE_COLOR:-}" == "1" || "${CLICOLOR_FORCE:-}" == "1" ]]; then return 0; fi
        [[ -t 1 ]] || return 1
        [[ -n "${TERM:-}" && "${TERM}" != "dumb" ]] || return 1
        return 0
    }
fi
c() {
    if vps_ui_color_enabled; then
        printf '\033[%sm%s\033[0m' "$1" "$2"
    else
        printf '%s' "$2"
    fi
}
section() { (( QUIET )) || { echo; echo "$(c '1;36' "▶ $*")"; }; }
ok()      { CHK_OK=$((CHK_OK+1));     (( QUIET )) || echo "  $(c '0;32' '✓') $*"; }
warn()    { CHK_WARN=$((CHK_WARN+1)); echo "  $(c '0;33' '!') $*"; }
fail()    { CHK_FAIL=$((CHK_FAIL+1)); echo "  $(c '0;31' '✗') $*"; }
note()    { (( QUIET )) || echo "    $*"; }

CHK_OK=0
CHK_WARN=0
CHK_FAIL=0

# Cumulative log plus per-run directory. Tests point these at a temp dir.
LOG="${VPS_BOOTSTRAP_LOG:-/var/log/vps-bootstrap.log}"
LOG_DIR="${VPS_BOOTSTRAP_LOG_DIR:-/var/log/vps-bootstrap}"
VPS_LATEST_DISPLAY=""
VPS_LATEST_REAL=""

vps_status_counts() {
    local file="$1" start="$2" end="$3"
    awk -v start="$start" -v end="$end" '
        NR < start { next }
        end != "" && NR >= end { exit }
        /^\[STATUS\] ok\|/ { ok++ }
        /^\[STATUS\] warn\|/ { warn++ }
        /^\[STATUS\] fail\|/ { fail++ }
        END { printf "%d %d %d\n", ok + 0, warn + 0, fail + 0 }
    ' "$file"
}

vps_print_status_details() {
    local file="$1" kind="$2" start="$3" end="$4"
    if [[ "$kind" == "warn" ]]; then
        awk -v start="$start" -v end="$end" -F'|' '
            NR < start { next }
            end != "" && NR >= end { exit }
            /^\[STATUS\] warn\|/ {
                if ($3 != "") printf "      ! %-32s (%s)\n", $2, $3
                else          printf "      ! %s\n", $2
            }
        ' "$file"
    else
        awk -v start="$start" -v end="$end" -F'|' '
            NR < start { next }
            end != "" && NR >= end { exit }
            /^\[STATUS\] fail\|/ {
                if ($3 != "") printf "      ✗ %-32s (%s)\n", $2, $3
                else          printf "      ✗ %s\n", $2
            }
        ' "$file"
    fi
}

vps_print_status_body() {
    local file="$1" start="$2" end="$3" counts ok warn fail
    counts="$(vps_status_counts "$file" "$start" "$end")"
    read -r ok warn fail <<< "$counts"
    ok="${ok:-0}"
    warn="${warn:-0}"
    fail="${fail:-0}"
    note "$(c '0;32' "ok=$ok")  $(c '0;33' "warn=$warn")  $(c '0;31' "fail=$fail")"
    if (( warn > 0 )); then
        echo "    $(c '1;33' 'warnings:')"
        vps_print_status_details "$file" warn "$start" "$end"
    fi
    if (( fail > 0 )); then
        echo "    $(c '1;31' 'failures:')"
        vps_print_status_details "$file" fail "$start" "$end"
    fi
}

vps_timestamp_from() {
    local file="$1" start="$2" hdr ts
    hdr="$(awk -v start="$start" 'NR >= start && /^===== vps-bootstrap @ / { print; exit }' "$file")"
    [[ -n "$hdr" ]] || return 0
    ts="${hdr#*@ }"
    ts="${ts%% =====*}"
    printf '%s\n' "$ts"
}

vps_filename_timestamp() {
    local base="$1"
    if [[ "$base" =~ ^run-([0-9]{4})([0-9]{2})([0-9]{2})-([0-9]{2})([0-9]{2})([0-9]{2}) ]]; then
        printf '%s-%s-%sT%s:%s:%s\n' \
            "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}" "${BASH_REMATCH[3]}" \
            "${BASH_REMATCH[4]}" "${BASH_REMATCH[5]}" "${BASH_REMATCH[6]}"
        return 0
    fi
    return 1
}

vps_run_stamp() {
    local file="$1" ts label
    ts="$(vps_timestamp_from "$file" 1)"
    if [[ -n "$ts" ]]; then
        printf '%s\n' "$ts"
        return 0
    fi
    label="$(basename "$file")"
    if ts="$(vps_filename_timestamp "$label")"; then
        printf '%s\n' "$ts"
        return 0
    fi
    printf '%s\n' "$label"
}

# Newest run-*.log first. latest.log is a symlink and is not itself a run file.
vps_run_files_newest() {
    [[ -d "$LOG_DIR" ]] || return 0
    local line path
    while IFS= read -r -d '' line; do
        path="${line#*$'\t'}"
        [[ -n "$path" ]] || continue
        printf '%s\n' "$path"
    done < <(find "$LOG_DIR" -maxdepth 1 -type f -name 'run-*.log' -printf '%T@\t%p\0' | sort -z -t $'\t' -k1,1nr -k2,2r)
}

# Prefer a readable latest.log. Otherwise the newest run-*.log.
# Sets VPS_LATEST_DISPLAY (what we name in the report) and VPS_LATEST_REAL.
vps_resolve_latest_run() {
    local target candidate
    VPS_LATEST_DISPLAY=""
    VPS_LATEST_REAL=""
    if [[ -e "$LOG_DIR/latest.log" || -L "$LOG_DIR/latest.log" ]]; then
        target="$(readlink -f -- "$LOG_DIR/latest.log" 2>/dev/null || true)"
        if [[ -n "$target" && -f "$target" && -r "$target" ]]; then
            VPS_LATEST_DISPLAY="$LOG_DIR/latest.log"
            VPS_LATEST_REAL="$target"
            return 0
        fi
    fi
    candidate="$(vps_run_files_newest | head -n 1 || true)"
    if [[ -n "$candidate" && -f "$candidate" && -r "$candidate" ]]; then
        VPS_LATEST_DISPLAY="$candidate"
        VPS_LATEST_REAL="$(readlink -f -- "$candidate" 2>/dev/null || printf '%s' "$candidate")"
        return 0
    fi
    return 1
}

vps_prior_hint() {
    note "Inspect a specific run: VerifyChecklist.sh --report --log <file> or VerifyChecklist.sh --list-runs"
}

vps_header_line_numbers() {
    local file="$1"
    grep -n -E '^===== vps-bootstrap @ ' "$file" | cut -d: -f1 || true
}

vps_print_prior_files() {
    local path real shown=0 ts counts ok warn fail label
    section "Prior runs"
    while IFS= read -r path; do
        [[ -n "$path" ]] || continue
        real="$(readlink -f -- "$path" 2>/dev/null || printf '%s' "$path")"
        if [[ "$real" == "$VPS_LATEST_REAL" ]]; then
            continue
        fi
        if (( shown >= HISTORY_N )); then
            break
        fi
        label="$(basename "$path")"
        ts="$(vps_run_stamp "$path")"
        counts="$(vps_status_counts "$path" 1 "")"
        read -r ok warn fail <<< "$counts"
        note "$label  $ts  ok=${ok:-0} warn=${warn:-0} fail=${fail:-0}"
        shown=$((shown + 1))
    done < <(vps_run_files_newest)
    vps_prior_hint
}

vps_report_legacy_log() {
    local -a headers=()
    local start i shown seg_start seg_end ts counts ok warn fail
    mapfile -t headers < <(vps_header_line_numbers "$LOG")
    if (( ${#headers[@]} == 0 )); then
        start=1
    else
        start="${headers[$(( ${#headers[@]} - 1 ))]}"
    fi
    section "Latest run: [STATUS] tally from $LOG"
    ts="$(vps_timestamp_from "$LOG" "$start")"
    if [[ -n "$ts" ]]; then
        note "$ts"
    fi
    vps_print_status_body "$LOG" "$start" ""
    if (( HISTORY_N == 0 )); then
        return 0
    fi
    section "Prior runs"
    shown=0
    i=$(( ${#headers[@]} - 2 ))
    while (( i >= 0 && shown < HISTORY_N )); do
        seg_start="${headers[$i]}"
        seg_end="${headers[$((i + 1))]}"
        ts="$(vps_timestamp_from "$LOG" "$seg_start")"
        counts="$(vps_status_counts "$LOG" "$seg_start" "$seg_end")"
        read -r ok warn fail <<< "$counts"
        note "${ts:-segment}  ok=${ok:-0} warn=${warn:-0} fail=${fail:-0}"
        shown=$((shown + 1))
        i=$((i - 1))
    done
    vps_prior_hint
}

vps_report_default() {
    local ts
    if vps_resolve_latest_run; then
        section "Latest run: [STATUS] tally from $VPS_LATEST_DISPLAY"
        ts="$(vps_timestamp_from "$VPS_LATEST_REAL" 1)"
        if [[ -n "$ts" ]]; then
            note "$ts"
        fi
        vps_print_status_body "$VPS_LATEST_REAL" 1 ""
        if (( HISTORY_N > 0 )); then
            vps_print_prior_files
        fi
        return 0
    fi
    if [[ -r "$LOG" ]]; then
        vps_report_legacy_log
    fi
}

vps_report_selected_logs() {
    local f ts
    for f in "${SELECTED_LOGS[@]}"; do
        if [[ ! -f "$f" || ! -r "$f" ]]; then
            echo "ERROR: log file not found or unreadable: $f" >&2
            return 1
        fi
    done
    for f in "${SELECTED_LOGS[@]}"; do
        section "Selected run: [STATUS] tally from $f"
        ts="$(vps_timestamp_from "$f" 1)"
        if [[ -n "$ts" ]]; then
            note "$ts"
        fi
        vps_print_status_body "$f" 1 ""
    done
}

vps_list_runs() {
    local path ts counts ok warn fail n any=0
    while IFS= read -r path; do
        [[ -n "$path" ]] || continue
        any=1
        ts="$(vps_run_stamp "$path")"
        counts="$(vps_status_counts "$path" 1 "")"
        read -r ok warn fail <<< "$counts"
        printf '%s  %s  ok=%s warn=%s fail=%s  %s\n' \
            "$(basename "$path")" "$ts" "${ok:-0}" "${warn:-0}" "${fail:-0}" "$path"
    done < <(vps_run_files_newest)
    if (( any == 0 )); then
        printf 'no per-run logs in %s\n' "$LOG_DIR"
    fi
    if [[ -r "$LOG" ]]; then
        n="$(grep -c -E '^===== vps-bootstrap @ ' "$LOG" 2>/dev/null || true)"
        printf 'legacy segments: %s\n' "${n:-0}"
    elif [[ -e "$LOG" ]]; then
        printf 'legacy segments: unreadable\n'
    fi
}

# True when ICSDS_TOKEN= leaked into the cumulative log or any per-run *.log.
vps_log_contains_icsds_token() {
    local f
    if [[ -r "$LOG" ]] && grep -q 'ICSDS_TOKEN=' "$LOG" 2>/dev/null; then
        return 0
    fi
    [[ -d "$LOG_DIR" ]] || return 1
    for f in "$LOG_DIR"/*.log; do
        [[ -f "$f" && -r "$f" ]] || continue
        if grep -q 'ICSDS_TOKEN=' "$f" 2>/dev/null; then
            return 0
        fi
    done
    return 1
}

# Pull config so per-user / per-port checks know what to look for
if [[ -r /etc/vps/bootstrap.env ]]; then
    # shellcheck disable=SC1091
    source /etc/vps/bootstrap.env
fi
VPS_USER="${VPS_USER:-}"
SSH_PORT="${SSH_PORT:-22}"
FIRST_LOGIN_PASSWORD_PROMPT="${FIRST_LOGIN_PASSWORD_PROMPT:-0}"
SWAP_MODE="${SWAP_MODE:-auto}"
INSTALL_BREW="${INSTALL_BREW:-0}"
INSTALL_BREW_PACKAGES="${INSTALL_BREW_PACKAGES:-0}"
INSTALL_TOOLS="${INSTALL_TOOLS:-0}"
INSTALL_VIBECODE_CRUSH="${INSTALL_VIBECODE_CRUSH:-0}"
INSTALL_TUI_TOOLS="${INSTALL_TUI_TOOLS:-1}"
INSTALL_DOCKER="${INSTALL_DOCKER:-0}"
INSTALL_OMP="${INSTALL_OMP:-0}"
INSTALL_MINI_SWE_AGENT="${INSTALL_MINI_SWE_AGENT:-0}"
INSTALL_PI="${INSTALL_PI:-0}"
INSTALL_PI_DURABLE="${INSTALL_PI_DURABLE:-0}"
INSTALL_PI_ROAM="${INSTALL_PI_ROAM:-0}"
ENABLE_PASSWORDLESS_SUDO="${ENABLE_PASSWORDLESS_SUDO:-1}"
BREW_PACKAGES="${BREW_PACKAGES:-}"

vps_tui_systemd_active() {
    local run_dir="${VPS_SYSTEMD_RUN_DIR:-/run/systemd/system}" comm
    command -v systemctl >/dev/null 2>&1 || return 1
    [[ -d "$run_dir" ]] || return 1
    comm="$(ps -p 1 -o comm= 2>/dev/null || true)"
    comm="${comm//[[:space:]]/}"
    [[ "$comm" == "systemd" ]]
}

vps_tui_check() {
    local cmd
    section "TUI tools"
    if [[ "${INSTALL_TUI_TOOLS:-1}" == "0" ]]; then
        ok "TUI tools intentionally disabled (INSTALL_TUI_TOOLS=0)"
        return 0
    fi
    for cmd in bmon iftop vnstat btm gping lsd; do
        if command -v "$cmd" >/dev/null 2>&1; then
            ok "$cmd present"
        else
            fail "$cmd missing"
        fi
    done
    if vps_tui_systemd_active; then
        if systemctl is-active --quiet vnstat.service || systemctl is-active --quiet vnstatd.service; then
            ok "vnstat service active"
        else
            fail "vnstat service is not active"
        fi
    else
        ok "vnstat service not checked (systemd is not active)"
    fi
}

vps_docker_check() {
    local group=""
    section "Docker"
    if [[ "${INSTALL_DOCKER:-0}" != "1" ]]; then
        ok "Docker intentionally disabled (INSTALL_DOCKER=0)"
        return 0
    fi
    if command -v docker >/dev/null 2>&1; then
        ok "docker present"
    else
        fail "docker missing"
    fi
    if command -v containerd >/dev/null 2>&1; then
        ok "containerd present"
    else
        fail "containerd missing"
    fi
    if command -v docker >/dev/null 2>&1 && docker compose version >/dev/null 2>&1; then
        ok "docker compose version works"
    else
        fail "docker compose version failed"
    fi
    if command -v docker >/dev/null 2>&1 && docker buildx version >/dev/null 2>&1; then
        ok "docker buildx version works"
    else
        fail "docker buildx version failed"
    fi
    if vps_tui_systemd_active; then
        if systemctl is-active --quiet containerd.service; then
            ok "containerd.service active"
        else
            fail "containerd.service is not active"
        fi
        if systemctl is-active --quiet docker.service; then
            ok "docker.service active"
        else
            fail "docker.service is not active"
        fi
    else
        ok "docker services not checked (systemd is not active)"
    fi
    if [[ -z "${VPS_USER:-}" ]]; then
        fail "VPS_USER is unset; cannot check the docker group"
    elif ! id "$VPS_USER" >/dev/null 2>&1; then
        fail "user ${VPS_USER} is missing; cannot check the docker group"
    else
        while IFS= read -r group || [[ -n "$group" ]]; do
            [[ "$group" == "docker" ]] && break
        done < <(id -nG "$VPS_USER" 2>/dev/null | tr ' ' '\n')
        if [[ "$group" == "docker" ]]; then
            ok "${VPS_USER} is in the docker group"
        else
            fail "${VPS_USER} is not in the docker group"
        fi
    fi
    if command -v ss >/dev/null 2>&1; then
        if ss -H -lnt 2>/dev/null | grep -Eq '[:.]237[56]([^0-9]|$)'; then
            fail "Docker TCP port 2375 or 2376 is listening. Coolify and Dokploy connect over SSH; do not expose the Docker socket."
        else
            ok "Docker TCP ports 2375 and 2376 are closed"
        fi
    fi
}

vps_user_home() {
    local user="$1"
    getent passwd "$user" | cut -d: -f6
}

vps_user_has_bin() {
    local user="$1" name="$2" home
    home="$(vps_user_home "$user")"
    [[ -n "$home" ]] || return 1
    if sudo -Hu "$user" test -x "$home/.local/bin/$name"; then
        return 0
    fi
    sudo -Hu "$user" bash -lc "cd \"\$HOME\" && command -v '$name' >/dev/null" </dev/null
}

# Landlock ABI query. landlock_create_ruleset is syscall 444 on x86_64 and
# aarch64. LANDLOCK_CREATE_RULESET_VERSION is 1. No compiler is required.
vps_landlock_abi_meaning() {
    local abi="${1:-}"
    if [[ ! "$abi" =~ ^[1-9][0-9]*$ ]]; then
        printf '%s\n' "Landlock ABI unavailable"
        return 0
    fi
    if (( abi < 4 )); then
        printf 'Landlock ABI %s: filesystem sandboxing; TCP network deny needs ABI 4+; UDP network deny needs ABI 10+\n' "$abi"
    elif (( abi < 10 )); then
        printf 'Landlock ABI %s: filesystem + TCP sandboxing; UDP network deny needs ABI 10+\n' "$abi"
    else
        printf 'Landlock ABI %s: filesystem + TCP + UDP sandboxing\n' "$abi"
    fi
}

vps_landlock_detect_abi() {
    local arch out py
    arch="$(uname -m 2>/dev/null || true)"
    case "$arch" in
        x86_64|amd64|aarch64|arm64) ;;
        *) return 1 ;;
    esac
    command -v python3 >/dev/null 2>&1 || return 1
    py='
import ctypes, sys
try:
    libc = ctypes.CDLL(None, use_errno=True)
    syscall = libc.syscall
    syscall.restype = ctypes.c_long
    rc = syscall(444, None, 0, 1)
except Exception:
    sys.exit(2)
if rc < 1:
    sys.exit(1)
sys.stdout.write("%d\n" % int(rc))
'
    if command -v timeout >/dev/null 2>&1; then
        out="$(timeout 2 python3 -c "$py" 2>/dev/null)" || return 1
    else
        out="$(python3 -c "$py" 2>/dev/null)" || return 1
    fi
    out="${out//$'\r'/}"
    out="${out//$'\n'/}"
    [[ "$out" =~ ^[1-9][0-9]*$ ]] || return 1
    printf '%s\n' "$out"
}

vps_landlock_lsm_list() {
    local path="/sys/kernel/security/lsm"
    [[ -r "$path" ]] || return 1
    tr -d '\n' < "$path"
}

vps_landlock_sandboxed_cli_installed() {
    local user="${VPS_USER:-}" name
    [[ -n "$user" ]] || return 1
    id "$user" >/dev/null 2>&1 || return 1
    for name in claude codex opencode gemini crush omp mini mini-swe-agent pi pi-roam tmuxai; do
        if vps_user_has_bin "$user" "$name" >/dev/null 2>&1; then
            return 0
        fi
    done
    return 1
}

vps_landlock_raise_abi_hint() {
    printf '%s\n' "Use a newer kernel (for example an Ubuntu HWE kernel or a newer distro release). See https://docs.kernel.org/userspace-api/landlock.html"
}

vps_landlock_check() {
    local abi="" meaning kernel lsm="" lsm_state="unreadable"
    section "Landlock"
    kernel="$(uname -r 2>/dev/null || echo unknown)"
    if lsm="$(vps_landlock_lsm_list)"; then
        case ",${lsm}," in
            *,landlock,*) lsm_state="active" ;;
            *) lsm_state="inactive" ;;
        esac
    else
        lsm=""
        lsm_state="unreadable"
    fi
    if abi="$(vps_landlock_detect_abi)"; then
        meaning="$(vps_landlock_abi_meaning "$abi")"
        if (( abi < 10 )) && vps_landlock_sandboxed_cli_installed; then
            warn "$meaning"
            note "optional sandboxed AI CLI is installed for ${VPS_USER}; full network deny needs Landlock ABI 10+"
            note "$(vps_landlock_raise_abi_hint)"
        else
            ok "$meaning"
        fi
    else
        warn "Landlock unavailable (disabled, unsupported, or blocked by seccomp)"
        note "$(vps_landlock_raise_abi_hint)"
    fi
    note "kernel: $kernel"
    case "$lsm_state" in
        active) note "LSM: landlock is active ($lsm)" ;;
        inactive)
            if [[ -n "$abi" ]]; then
                note "LSM: landlock is not listed ($lsm)"
            else
                warn "Landlock is not listed in the LSM list ($lsm)"
            fi
            ;;
        *) note "LSM list unreadable (/sys/kernel/security/lsm)" ;;
    esac
}

vps_check_admin_sudo() {
    local user="${VPS_USER:-}" home groups sudoers sudoers_line
    section "Admin sudo and PATH"
    if [[ -z "$user" ]] || ! id "$user" >/dev/null 2>&1; then
        fail "VPS_USER is unset or missing; cannot check sudo access"
        return 0
    fi
    groups="$(id -nG "$user" 2>/dev/null || true)"
    if [[ " $groups " == *" sudo "* ]]; then
        ok "$user is in the sudo group"
    else
        fail "$user is not in the sudo group"
    fi
    sudoers="/etc/sudoers.d/90-${user}"
    if [[ "${ENABLE_PASSWORDLESS_SUDO:-1}" == "1" ]]; then
        sudoers_line=""
        if [[ -r "$sudoers" ]]; then
            sudoers_line="$(grep -E "^${user} ALL=\\(ALL\\) NOPASSWD:ALL" "$sudoers" || true)"
        elif command -v sudo >/dev/null 2>&1; then
            sudoers_line="$(sudo -n grep -E "^${user} ALL=\\(ALL\\) NOPASSWD:ALL" "$sudoers" 2>/dev/null || true)"
        fi
        if [[ -n "$sudoers_line" ]]; then
            ok "passwordless sudo drop-in is present for $user"
        else
            fail "ENABLE_PASSWORDLESS_SUDO=1 but $sudoers is missing"
        fi
        if sudo -Hu "$user" sudo -n true >/dev/null 2>&1; then
            ok "$user can run sudo without a password"
        else
            fail "$user cannot run sudo -n; harness and admin tasks that need root will fail"
        fi
    else
        ok "passwordless sudo is disabled; $user still needs sudo group membership"
    fi
    home="$(vps_user_home "$user")"
    if [[ -n "$home" ]] && sudo -Hu "$user" bash -lc 'cd "$HOME" && case ":$PATH:" in *":$HOME/.local/bin:"*) exit 0 ;; *) exit 1 ;; esac' </dev/null; then
        ok "$home/.local/bin is on $user login PATH"
    else
        fail "$user login PATH does not include ~/.local/bin"
    fi
}

vps_pi_roam_port_closed() {
    local ufw_out="" listen=""
    if command -v ufw >/dev/null 2>&1; then
        ufw_out="$(ufw status 2>/dev/null || true)"
        if printf '%s\n' "$ufw_out" | grep -Eq '(^|[^0-9])8799(/|[[:space:]])'; then
            fail "UFW opens pi-roam port 8799"
            return 1
        fi
        ok "UFW does not open pi-roam port 8799"
    else
        ok "ufw is not installed; pi-roam port 8799 is not opened in UFW"
    fi
    if command -v ss >/dev/null 2>&1; then
        listen="$(ss -ltnH 2>/dev/null | awk '$4 ~ /:8799$/ {print $4}')"
        if [[ -n "$listen" ]]; then
            if printf '%s\n' "$listen" | grep -Evq '^(127\.0\.0\.1|\[::1\]|::1):8799$'; then
                fail "pi-roam port 8799 is listening on a non-localhost address: $listen"
                return 1
            fi
            ok "pi-roam port 8799 is bound to localhost only"
        else
            ok "pi-roam port 8799 is not listening"
        fi
    fi
    return 0
}

vps_check_optional_harnesses() {
    local user="${VPS_USER:-}" home unit
    local any=0
    if [[ "${INSTALL_OMP:-0}" == "1" || "${INSTALL_MINI_SWE_AGENT:-0}" == "1" \
        || "${INSTALL_PI:-0}" == "1" || "${INSTALL_PI_DURABLE:-0}" == "1" \
        || "${INSTALL_PI_ROAM:-0}" == "1" ]]; then
        any=1
    fi
    section "Optional harnesses"
    if [[ "$any" == "0" ]]; then
        ok "optional harnesses intentionally disabled"
        return 0
    fi
    if [[ -z "$user" ]] || ! id "$user" >/dev/null 2>&1; then
        fail "VPS_USER is unset or missing; cannot check optional harnesses"
        return 0
    fi
    home="$(vps_user_home "$user")"
    if [[ "${INSTALL_OMP:-0}" == "1" ]]; then
        if vps_user_has_bin "$user" omp; then
            ok "omp is present and executable as $user"
        else
            fail "INSTALL_OMP=1 but omp is missing for $user"
        fi
    fi
    if [[ "${INSTALL_MINI_SWE_AGENT:-0}" == "1" ]]; then
        if vps_user_has_bin "$user" mini || vps_user_has_bin "$user" mini-swe-agent; then
            ok "mini-swe-agent is present and executable as $user"
        else
            fail "INSTALL_MINI_SWE_AGENT=1 but mini/mini-swe-agent is missing for $user"
        fi
    fi
    if [[ "${INSTALL_PI:-0}" == "1" ]]; then
        if vps_user_has_bin "$user" pi; then
            ok "pi is present and executable as $user"
        else
            fail "INSTALL_PI=1 but pi is missing for $user"
        fi
    fi
    if [[ "${INSTALL_PI_DURABLE:-0}" == "1" ]]; then
        if [[ -n "$home" ]] && sudo -Hu "$user" test -d "$home/.local/share/pi-durable/node_modules/@earendil-works/pi-durable"; then
            ok "pi-durable package is present for $user"
        else
            fail "INSTALL_PI_DURABLE=1 but pi-durable is missing for $user"
        fi
    fi
    if [[ "${INSTALL_PI_ROAM:-0}" == "1" ]]; then
        if vps_user_has_bin "$user" pi-roam; then
            ok "pi-roam is present and executable as $user"
        else
            fail "INSTALL_PI_ROAM=1 but pi-roam is missing for $user"
        fi
        unit="${home}/.config/systemd/user/pi-roam.service"
        if [[ -n "$home" ]] && sudo -Hu "$user" test -f "$unit"; then
            ok "pi-roam user systemd unit is present"
        else
            fail "INSTALL_PI_ROAM=1 but pi-roam user systemd unit is missing"
        fi
        vps_pi_roam_port_closed || true
    fi
}

if (( LIST_RUNS )); then
    vps_list_runs
    exit 0
fi

EUID_NOW="${EUID:-$(id -u)}"
if (( ! REPORT_ONLY && EUID_NOW != 0 )); then
    warn "not running as root — sshd, fail2ban, ufw checks will be limited (re-run with sudo)"
fi

# ============================================================
# Install report. Latest per-run log when one exists; otherwise only the
# last "===== vps-bootstrap @ " segment of the cumulative log.
# ============================================================
if (( ${#SELECTED_LOGS[@]} > 0 )); then
    vps_report_selected_logs || exit 1
else
    vps_report_default
fi

if (( REPORT_ONLY )); then
    exit 0
fi

# ============================================================
# System
# ============================================================
section "Hostname / OS"
hn=$(hostnamectl --static 2>/dev/null || hostname)
ok "hostname: $hn"
if [[ -x /usr/local/sbin/vps-init.sh ]]; then
    ok "/usr/local/sbin/vps-init.sh is installed and executable"
else
    warn "/usr/local/sbin/vps-init.sh is missing or not executable — older installs can use sudo /usr/local/sbin/VerifyChecklist.sh --report, or re-run the installer from a fixed ref"
fi
if [[ -r /etc/os-release ]]; then
    # shellcheck disable=SC1091
    . /etc/os-release
    ok "os: ${PRETTY_NAME:-unknown}"
fi
note "kernel: $(uname -r)"
note "uptime: $(uptime -p 2>/dev/null || uptime)"

vps_landlock_check
vps_tui_check
vps_docker_check

section "Swap (provider-neutral)"
if [[ "$SWAP_MODE" == "off" ]]; then
    ok "swap disabled by configuration"
elif swapon --noheadings --show=NAME 2>/dev/null | grep -q '[^[:space:]]'; then
    ok "active swap: $(swapon --noheadings --show=SIZE 2>/dev/null | tr '\n' ' ')"
else
    warn "SWAP_MODE=auto but no swap is currently active (may have been skipped due to disk size)"
fi

vps_check_admin_sudo

section "Admin password policy"
if [[ -n "$VPS_USER" ]] && id "$VPS_USER" >/dev/null 2>&1; then
    state="$(passwd -S "$VPS_USER" 2>/dev/null | awk '{print $2}')" 
    if [[ "$FIRST_LOGIN_PASSWORD_PROMPT" == "0" ]]; then
        case "$state" in
            L) ok "$VPS_USER has a locked password (SSH-key-only)" ;;
            *) warn "$VPS_USER password status is $state; SSH password login should still be disabled" ;;
        esac
        home="$(getent passwd "$VPS_USER" | cut -d: -f6)"
        [[ ! -e "$home/.firstlogin-passwd.sh" ]] &&
            ok "first-login password hook disabled" ||
            warn "first-login password hook still exists; re-run vps-bootstrap.sh"
    else
        note "first-login password hook explicitly enabled"
    fi
else
    warn "configured admin user missing"
fi

section "Disk space"
# Warn under 2GB free on / or /home, fail under 500MB.
while read -r mount free_kb; do
    free_gb=$(( free_kb / 1024 / 1024 ))
    if (( free_kb < 500*1024 )); then
        fail "disk: $mount has only ${free_gb}GB free (< 500MB threshold)"
    elif (( free_kb < 2*1024*1024 )); then
        warn "disk: $mount has ${free_gb}GB free (< 2GB threshold)"
    else
        ok "disk: $mount has ${free_gb}GB free"
    fi
done < <(df -P / /home /var 2>/dev/null | awk 'NR>1 {print $6, $4}' | sort -u)

# ============================================================
# SSH
# ============================================================
section "SSH config (effective)"
if ! command -v sshd >/dev/null; then
    fail "sshd not installed"
elif (( EUID_NOW != 0 )); then
    warn "sshd -T requires root — re-run with sudo to inspect effective config"
else
    # Capture both stdout and stderr so we can show the actual error if it
    # fails — `2>/dev/null` would mask a useful diagnostic.
    SSHD_T_RAW=$(sshd -T 2>&1)
    sshd_rc=$?
    if (( sshd_rc != 0 )); then
        fail "sshd -T failed (exit $sshd_rc) — output below:"
        echo "$SSHD_T_RAW" | head -8 | sed 's/^/      /'
        note "Try: sudo sshd -T   (interactive, full output)"
        note "     sudo sshd -t   (syntax check only)"
        note "     sudo ssh-keygen -A   (regenerate missing host keys)"
        SSHD_T=""
    elif [[ -z "$SSHD_T_RAW" ]]; then
        fail "sshd -T returned empty output"
        SSHD_T=""
    else
        SSHD_T="$SSHD_T_RAW"
    fi
    if [[ -n "$SSHD_T" ]]; then
        get_sshd() { echo "$SSHD_T" | grep -i "^$1 " | head -1 | awk '{print $2}'; }

        eff_port=$(get_sshd port)
        eff_root=$(get_sshd permitrootlogin)
        eff_pw=$(get_sshd passwordauthentication)
        eff_pubkey=$(get_sshd pubkeyauthentication)
        eff_kbd=$(get_sshd kbdinteractiveauthentication)
        eff_x11=$(get_sshd x11forwarding)
        eff_alive=$(get_sshd clientaliveinterval)
        eff_max=$(get_sshd maxauthtries)

        [[ "$eff_port" == "$SSH_PORT" ]]      && ok "Port = $eff_port"            || warn "Port = $eff_port (expected $SSH_PORT)"
        [[ "$eff_pw" == "no" ]]               && ok "PasswordAuthentication = no" || warn "PasswordAuthentication = $eff_pw (expected no)"
        [[ "$eff_pubkey" == "yes" ]]          && ok "PubkeyAuthentication = yes"  || fail "PubkeyAuthentication = $eff_pubkey (expected yes!)"
        [[ "$eff_kbd" == "no" ]]              && ok "KbdInteractiveAuthentication = no" || warn "KbdInteractiveAuthentication = $eff_kbd"
        [[ "$eff_x11" == "no" ]]              && ok "X11Forwarding = no"          || warn "X11Forwarding = $eff_x11"
        case "$eff_root" in
            no)                  ok "PermitRootLogin = no" ;;
            prohibit-password|without-password|forced-commands-only) ok "PermitRootLogin = $eff_root (key-only)" ;;
            *)                   warn "PermitRootLogin = $eff_root (consider 'prohibit-password' or 'no')" ;;
        esac
        note "ClientAliveInterval = ${eff_alive:-unset}"
        note "MaxAuthTries        = ${eff_max:-unset}"

        if echo "$SSHD_T" | grep -qi '^allowusers '; then
            au=$(echo "$SSHD_T" | grep -i '^allowusers ' | sed 's/^[Aa][Ll][Ll][Oo][Ww][Uu][Ss][Ee][Rr][Ss] //')
            ok "AllowUsers = $au"
        else
            warn "AllowUsers not set — any system user with a key could SSH"
        fi
    fi
fi

section "authorized_keys per user"
seen=""
check_keys_for() {
    local u="$1"
    [[ -z "$u" || "$seen" == *":$u:"* ]] && return
    seen="${seen}:$u:"
    local home f n
    home=$(getent passwd "$u" 2>/dev/null | cut -d: -f6)
    [[ -z "$home" ]] && return
    f="$home/.ssh/authorized_keys"
    if [[ -s "$f" ]]; then
        n=$(grep -cvE '^\s*(#|$)' "$f" 2>/dev/null || wc -l < "$f")
        ok "$u: $n key(s) in $f"
        if ssh-keygen -lf "$f" >/dev/null 2>&1; then
            ok "$u: authorized_keys contains valid OpenSSH key material"
        else
            fail "$u: authorized_keys does not contain parseable public keys"
        fi
    else
        if [[ "$u" == "root" || "$u" == "$VPS_USER" ]]; then
            warn "$u: $f is empty or missing"
        fi
    fi
}
check_keys_for root
check_keys_for "$VPS_USER"
while IFS= read -r u; do check_keys_for "$u"; done < <(getent passwd | awk -F: '$3>=1000 && $3<65000 {print $1}')

# ============================================================
# Firewall / fail2ban
# ============================================================
section "UFW"
if ! command -v ufw >/dev/null; then
    warn "ufw not installed"
elif (( EUID_NOW != 0 )); then
    warn "ufw status requires root — re-run with sudo"
else
    UFW_OUT=$(ufw status verbose 2>/dev/null || true)
    if echo "$UFW_OUT" | grep -q '^Status: active'; then
        ok "ufw active"
        if echo "$UFW_OUT" | grep -qE "(^| )${SSH_PORT}/tcp[[:space:]]+ALLOW"; then
            ok "ssh path: public ${SSH_PORT}/tcp allowed"
        else
            note "ssh path: public ${SSH_PORT}/tcp not allowed (tailnet-only mode)"
        fi
        if echo "$UFW_OUT" | grep -qE "tailscale0.*ALLOW"; then
            ok "ssh path: tailscale0 allowed"
        else
            warn "tailscale0 not in ufw — tailnet SSH won't work"
        fi
    else
        fail "ufw is installed but not active — re-run 'sudo /usr/local/sbin/vps-harden.sh'"
        note "(common when a previous harden run aborted before §3 UFW; harden is idempotent and safe to re-run)"
    fi
fi

section "fail2ban"
if ! command -v fail2ban-client >/dev/null; then
    warn "fail2ban not installed"
elif ! systemctl is-active --quiet fail2ban 2>/dev/null; then
    fail "fail2ban service not active"
else
    ok "fail2ban service active"
    if (( EUID_NOW == 0 )); then
        F2B=$(fail2ban-client status sshd 2>/dev/null || true)
        if [[ -n "$F2B" ]]; then
            curr=$(echo "$F2B" | grep -oE 'Currently banned:\s*[0-9]+' | grep -oE '[0-9]+' || echo "?")
            tot=$(echo  "$F2B" | grep -oE 'Total banned:\s*[0-9]+'    | grep -oE '[0-9]+' || echo "?")
            ok "sshd jail: currently_banned=$curr total_banned=$tot"
        else
            warn "sshd jail not configured in fail2ban"
        fi
        ignoreip="$(fail2ban-client get sshd ignoreip 2>/dev/null || true)"
        if [[ -n "$ignoreip" ]]; then
            ok "sshd ignoreip: ${ignoreip}"
        else
            warn "could not read sshd ignoreip (fail2ban-client get sshd ignoreip)"
        fi
        ignorecmd="$(fail2ban-client get sshd ignorecommand 2>/dev/null || true)"
        if [[ -n "$ignorecmd" && "$ignorecmd" != "None" ]]; then
            ok "sshd ignorecommand: ${ignorecmd}"
        else
            note "sshd ignorecommand unset"
        fi
        if [[ -r /etc/vps/fail2ban-ignore-hosts.env ]]; then
            note "jump-host DNS allow-list: $(grep -E '^FAIL2BAN_IGNORE_HOSTS=' /etc/vps/fail2ban-ignore-hosts.env)"
        fi
    else
        warn "skipping fail2ban-client status (need root)"
    fi
fi

section "unattended-upgrades"
if systemctl is-active --quiet unattended-upgrades 2>/dev/null; then
    ok "service active"
elif systemctl list-unit-files unattended-upgrades.service >/dev/null 2>&1; then
    fail "unattended-upgrades installed but not active"
else
    warn "unattended-upgrades not installed"
fi

# ============================================================
# Tailscale
# ============================================================
section "Tailscale"
if ! command -v tailscale >/dev/null; then
    warn "tailscale not installed"
else
    TS=$(tailscale status 2>&1 || true)
    if echo "$TS" | grep -qiE 'logged out|not logged in|not authenticated|Logged out'; then
        warn "tailscale installed but not joined (run: sudo tailscale up --auth-key=<key>)"
    elif echo "$TS" | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+'; then
        self_ip=$(echo "$TS" | head -1 | awk '{print $1}')
        self_name=$(echo "$TS" | head -1 | awk '{print $2}')
        ok "tailscale up: $self_name @ $self_ip"
        peers=$(echo "$TS" | grep -cE '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+' || echo 0)
        ok "tailnet peers visible: $peers"
        if ip -brief addr show tailscale0 >/dev/null 2>&1; then
            ts_addr=$(ip -brief addr show tailscale0 | awk '{print $3}')
            ok "tailscale0 interface up: $ts_addr"
        else
            fail "tailscale0 interface missing despite 'tailscale up' showing connected"
        fi
    else
        warn "tailscale status unparseable: $(echo "$TS" | head -1)"
    fi
fi

# ============================================================
# Homebrew & user PATH spot-check
# ============================================================
section "Homebrew (per-user)"
if [[ "$INSTALL_BREW" != "1" ]]; then
    ok "brew intentionally disabled; skipped CLI tool checks"
elif [[ ! -x /home/linuxbrew/.linuxbrew/bin/brew ]]; then
    fail "brew requested but not installed at /home/linuxbrew/.linuxbrew"
elif [[ -z "$VPS_USER" ]] || ! id -u "$VPS_USER" &>/dev/null; then
    warn "VPS_USER unset or missing — skipping per-user brew check"
else
    # Run brew --version from a CWD the user can read; capture both stdout and stderr.
    brew_v=$(sudo -Hu "$VPS_USER" bash -c \
        'cd "$HOME"; /home/linuxbrew/.linuxbrew/bin/brew --version 2>&1 | head -1' 2>&1)
    if echo "$brew_v" | grep -q '^Homebrew'; then
        ok "$brew_v (under $VPS_USER)"
    else
        fail "brew under $VPS_USER errored: $brew_v"
    fi

    section "Tool resolution in $VPS_USER's login shell"
    # Spot-check tools we expect to be installed. -lc loads the login files
    # bash actually reads (.bash_profile if present, otherwise .profile) so
    # shellenv + ~/.local/bin PATH lines apply, mirroring a real login.
    for tool in brew node npm gh starship eza bat fzf zoxide claude lazygit; do
        if sudo -Hu "$VPS_USER" bash -lc "cd \$HOME; command -v $tool >/dev/null"; then
            ok "$tool resolves"
        else
            warn "$tool NOT in PATH for $VPS_USER (or not installed)"
        fi
    done
fi

# Warn only. These run when the related install flag is on.
user_home=""
if [[ -n "$VPS_USER" ]] && id -u "$VPS_USER" &>/dev/null; then
    user_home="$(getent passwd "$VPS_USER" | cut -d: -f6)"
fi
user_has_command() {
    local cmd="$1"
    sudo -Hu "$VPS_USER" bash -c \
        'cd "$HOME" || exit 1
         if [ -x /home/linuxbrew/.linuxbrew/bin/brew ]; then
             eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv bash)"
         fi
         command -v "$1" >/dev/null' _ "$cmd" </dev/null
}
brew_leaf_command() {
    local pkg="$1" leaf="$1"
    [[ "$pkg" == */* ]] && leaf="${pkg##*/}"
    case "$leaf" in
        tealdeer) printf '%s\n' tldr ;;
        git-delta) printf '%s\n' delta ;;
        ripgrep) printf '%s\n' rg ;;
        # The other default formulas install a command of the same name.
        # oven-sh/bun/bun is reduced to its leaf, bun, above.
        *) printf '%s\n' "$leaf" ;;
    esac
}

if [[ "$INSTALL_BREW_PACKAGES" == "1" ]]; then
    section "Homebrew packages from BREW_PACKAGES"
    if [[ -z "$user_home" ]]; then
        warn "VPS_USER missing — cannot check BREW_PACKAGES"
    elif [[ -z "${BREW_PACKAGES// }" ]]; then
        warn "INSTALL_BREW_PACKAGES=1 but BREW_PACKAGES is empty"
    else
        for pkg in $BREW_PACKAGES; do
            leaf_cmd="$(brew_leaf_command "$pkg")"
            if user_has_command "$leaf_cmd"; then
                ok "$pkg resolves as $leaf_cmd"
            else
                warn "$pkg does not resolve as $leaf_cmd for $VPS_USER"
            fi
        done
    fi
fi

vps_check_optional_harnesses

if [[ "$INSTALL_TOOLS" == "1" ]]; then
    section "tmuxai"
    if [[ -z "$user_home" ]]; then
        warn "VPS_USER missing — cannot check tmuxai"
    else
        if user_has_command tmuxai; then
            ok "tmuxai resolves for $VPS_USER"
        else
            warn "tmuxai not in PATH for $VPS_USER"
        fi
        if [[ -f "$user_home/.config/tmuxai/config.yaml" ]]; then
            ok "tmuxai config present"
        else
            warn "tmuxai config missing at $user_home/.config/tmuxai/config.yaml"
        fi
    fi
    section "Claude statusline"
    if [[ -x /root/.claude/statusline-command.sh ]]; then
        ok "statusline command for root"
    else
        warn "statusline command missing for root (/root/.claude/statusline-command.sh)"
    fi
    if [[ -n "$user_home" && -x "$user_home/.claude/statusline-command.sh" ]]; then
        ok "statusline command for $VPS_USER"
    else
        warn "statusline command missing for ${VPS_USER:-user} (${user_home:-home}/.claude/statusline-command.sh)"
    fi
fi

if [[ "$INSTALL_VIBECODE_CRUSH" == "1" ]]; then
    section "Crush config"
    if [[ -n "$user_home" && -d "$user_home/.config/crush" ]] && [[ -n "$(ls -A "$user_home/.config/crush" 2>/dev/null)" ]]; then
        ok "Crush config present at $user_home/.config/crush"
    else
        warn "Crush config missing at ${user_home:-~/$VPS_USER}/.config/crush"
    fi
fi

if [[ "${INSTALL_ICSDS:-0}" == "1" || -n "${INSTALL_SKILLPACKS:-}" ]]; then
    section "Agent context (ICSDS)"
    if [[ -s /etc/vps/icsds/AGENTS.md ]]; then
        ok "ICSDS AGENTS.md is present"
    else
        warn "ICSDS AGENTS.md is missing"
    fi
    if [[ -f /etc/vps/icsds/ICSDS_SOURCE ]]; then
        ok "ICSDS source recorded"
    else
        warn "ICSDS source file is missing"
    fi
    if [[ -L "${user_home:-}/.config/icsds" ]]; then
        ok "icsds symlink is present"
    else
        warn "icsds symlink is missing for ${VPS_USER:-the admin user}"
    fi
fi
if [[ -s /var/lib/vps/icsds-fetch.warn ]]; then
    warn "ICSDS private template fetch failed: $(head -n 1 /var/lib/vps/icsds-fetch.warn)"
fi
if grep -qE '^[[:space:]]*ICSDS_TOKEN=' /etc/vps/bootstrap.env 2>/dev/null; then
    fail "ICSDS_TOKEN is present in bootstrap.env"
fi
if vps_log_contains_icsds_token; then
    fail "ICSDS_TOKEN is present in the install log"
fi

vps_pack_files_present() {
    local pack="$1" p skill dest payload rows=0 missing=0
    [[ -f "${state_file:-}" ]] || return 2
    while IFS=$'\t' read -r p skill dest _sha _ref; do
        [[ "$p" == "$pack" ]] || continue
        rows=$((rows + 1))
        if [[ -d "$dest" && ! -L "$dest" ]]; then
            payload="$dest/SKILL.md"
        else
            payload="$dest"
        fi
        if [[ ! -s "$payload" ]]; then
            warn "$pack $skill is missing or empty at $dest"
            missing=1
        fi
    done < "$state_file"
    (( rows == 0 )) && return 2
    (( missing )) && return 1
    return 0
}

if [[ "${SKILLPACK_MATTPOCOCK:-0}" == "1" || "${SKILLPACK_ECC:-0}" == "1" || "${SKILLPACK_AGENCY:-0}" == "1" || "${SKILLPACK_WSHOBSON:-0}" == "1" || "${SKILLPACK_DESIGN:-0}" == "1" || "${SKILLPACK_AGENT_SKILLS:-0}" == "1" || "${SKILLPACK_SECURITY_AUDIT:-0}" == "1" || "${SKILLPACK_OBSIDIAN:-0}" == "1" || "${SKILLPACK_EGM:-0}" == "1" || "${SKILLPACK_PSTACK:-0}" == "1" || "${SKILLPACK_WORKFLOW_PLUS:-0}" == "1" || "${SKILLPACK_MARKETING:-0}" == "1" || "${SKILLPACK_DOCS_CREATIVE:-0}" == "1" || "${SKILLPACK_DESIGN_MOTION:-0}" == "1" || "${SKILLPACK_NATIVE_GUIDES:-0}" == "1" ]] || [[ " ${INSTALL_SKILLPACKS:-} " == *" agency-agents "* ]] || [[ " ${INSTALL_SKILLPACKS:-} " == *" wshobson "* ]] || [[ " ${INSTALL_SKILLPACKS:-} " == *" agent-skills "* ]] || [[ " ${INSTALL_SKILLPACKS:-} " == *" security-audit "* ]] || [[ " ${INSTALL_SKILLPACKS:-} " == *" obsidian-skills "* ]] || [[ " ${INSTALL_SKILLPACKS:-} " == *" elephant-goldfish "* ]] || [[ " ${INSTALL_SKILLPACKS:-} " == *" pstack "* ]] || [[ -n "${VPS_DESIGN_SKILLS:-}" && "${VPS_DESIGN_SKILLS}" != "none" ]]; then
    section "Third-party skillpacks"
    state_file="${VPS_SKILLPACK_STATE:-/var/lib/vps/skillpacks/installed.tsv}"
    if [[ "${SKILLPACK_MATTPOCOCK:-0}" == "1" ]]; then
        if [[ -f "$state_file" ]] && grep -q $'^mattpocock\t' "$state_file"; then
            ok "mattpocock/skills recorded at ${MATTPOCOCK_SKILLS_REF:-v1.3.2}"
        else
            warn "mattpocock/skills selected but not recorded in $state_file"
        fi
        if [[ "${MATTPOCOCK_SKILLS_REF:-v1.3.2}" != "v1.3.2" ]]; then
            warn "MATTPOCOCK_SKILLS_REF is ${MATTPOCOCK_SKILLS_REF}, pin is v1.3.2"
        fi
    fi
    if [[ "${SKILLPACK_ECC:-0}" == "1" ]]; then
        ecc_dir="/opt/vps/skillpacks/ecc@${ECC_REF:-v2.2.3}"
        if [[ -d "$ecc_dir/.git" ]]; then
            # The checkout is owned by $VPS_USER. Root git refuses that with
            # "detected dubious ownership", which made a good pin look missing.
            # Read HEAD as the admin user, matching vps-skillpacks.sh.
            ecc_head=""
            if [[ -n "${VPS_USER:-}" ]] && id "$VPS_USER" >/dev/null 2>&1; then
                ecc_head="$(sudo -Hu "$VPS_USER" git -C "$ecc_dir" rev-parse HEAD </dev/null 2>/dev/null || true)"
            else
                ecc_head="$(git -C "$ecc_dir" rev-parse HEAD </dev/null 2>/dev/null || true)"
            fi
            if [[ "${ECC_REF:-v2.2.3}" == "v2.2.3" && "$ecc_head" == "c05b2d6614f62f6db0047669aa4eefb223d478f9" ]]; then
                ok "ECC checkout matches v2.2.3"
            else
                warn "ECC checkout ${ecc_head:-missing} does not match the v2.2.3 pin"
            fi
        else
            warn "ECC selected but $ecc_dir is not a git checkout"
        fi
        if [[ "${ECC_CLAUDE_HOOKS:-off}" != "off" && "${ECC_CLAUDE_HOOKS}" != "0" ]]; then
            warn "ECC Claude hooks are enabled; they run commands automatically"
        else
            ok "ECC Claude hooks are off"
        fi
    fi
    if [[ "${SKILLPACK_AGENCY:-0}" == "1" ]] || [[ " ${INSTALL_SKILLPACKS:-} " == *" agency-agents "* ]]; then
        vps_pack_files_present agency-agents
        case "$?" in
            0) ok "agency-agents files are present (${AGENCY_AGENTS_REF:-dca2ec4dfad654e7e0b355786aa79566ecdeb7d1})" ;;
            2) warn "agency-agents selected but not recorded in $state_file" ;;
        esac
        if [[ "${AGENCY_AGENTS_REF:-dca2ec4dfad654e7e0b355786aa79566ecdeb7d1}" != "dca2ec4dfad654e7e0b355786aa79566ecdeb7d1" ]]; then
            warn "AGENCY_AGENTS_REF is ${AGENCY_AGENTS_REF}, pin is dca2ec4dfad654e7e0b355786aa79566ecdeb7d1"
        fi
    fi
    if [[ "${SKILLPACK_WSHOBSON:-0}" == "1" ]] || [[ " ${INSTALL_SKILLPACKS:-} " == *" wshobson "* ]]; then
        vps_pack_files_present wshobson
        case "$?" in
            0) ok "wshobson/agents files are present (${WSHOBSON_AGENTS_REF:-ec7a90c03fcb6a453bf79e14de611b23d04c1c53}, ${WSHOBSON_PLUGINS:-starter})" ;;
            2) warn "wshobson/agents selected but not recorded in $state_file" ;;
        esac
        if [[ "${WSHOBSON_AGENTS_REF:-ec7a90c03fcb6a453bf79e14de611b23d04c1c53}" != "ec7a90c03fcb6a453bf79e14de611b23d04c1c53" ]]; then
            warn "WSHOBSON_AGENTS_REF is ${WSHOBSON_AGENTS_REF}, pin is ec7a90c03fcb6a453bf79e14de611b23d04c1c53"
        fi
        if [[ "${WSHOBSON_PLUGINS:-starter}" == "all" ]]; then
            warn "WSHOBSON_PLUGINS=all installs the full local catalog"
        fi
    fi
    for vendored_pack in agent-skills security-audit obsidian-skills elephant-goldfish pstack; do
        vendored_on=0
        case "$vendored_pack" in
            agent-skills) [[ "${SKILLPACK_AGENT_SKILLS:-0}" == "1" ]] && vendored_on=1 ;;
            security-audit) [[ "${SKILLPACK_SECURITY_AUDIT:-0}" == "1" ]] && vendored_on=1 ;;
            obsidian-skills) [[ "${SKILLPACK_OBSIDIAN:-0}" == "1" ]] && vendored_on=1 ;;
            elephant-goldfish) [[ "${SKILLPACK_EGM:-0}" == "1" ]] && vendored_on=1 ;;
            pstack) [[ "${SKILLPACK_PSTACK:-0}" == "1" ]] && vendored_on=1 ;;
        esac
        [[ " ${INSTALL_SKILLPACKS:-} " == *" $vendored_pack "* ]] && vendored_on=1
        [[ "$vendored_on" == 1 ]] || continue
        vps_pack_files_present "$vendored_pack"
        case "$?" in
            0) ok "$vendored_pack vendored files are present" ;;
            2) warn "$vendored_pack selected but not recorded in $state_file" ;;
        esac
        source_record="$(dirname "$state_file")/sources.tsv"
        if [[ -f "$source_record" ]] && grep -q $'^'"$vendored_pack"$'\t' "$source_record"; then
            source_line="$(awk -F '\t' -v pack="$vendored_pack" '$1==pack {print $2" "$3" "$4" "$5; exit}' "$source_record")"
            ok "$vendored_pack source $source_line"
        else
            warn "$vendored_pack selected but source mode is not recorded in $source_record"
        fi
    done
    unset vendored_pack vendored_on
    if [[ "${SKILLPACK_DESIGN:-0}" == "1" ]] || [[ "${VPS_DESIGN_SKILLS:-none}" != "none" && -n "${VPS_DESIGN_SKILLS:-}" ]]; then
        vps_pack_files_present design-skills
        case "$?" in
            0) ok "design skills files are present (${VPS_DESIGN_SKILLS:-none})" ;;
            2) warn "design skills selected (${VPS_DESIGN_SKILLS:-none}) but not recorded in $state_file" ;;
        esac
    fi
    for category_pack in superpowers ponytail planning-with-files i-have-adhd prompt-master marketingskills anthropic-skills stitch-skills brag understand-anything vps-native-guides; do
        category_on=0
        case "$category_pack" in
            superpowers|ponytail|planning-with-files|i-have-adhd|prompt-master)
                [[ "${SKILLPACK_WORKFLOW_PLUS:-0}" == "1" ]] && category_on=1
                ;;
            marketingskills) [[ "${SKILLPACK_MARKETING:-0}" == "1" ]] && category_on=1 ;;
            anthropic-skills) [[ "${SKILLPACK_DOCS_CREATIVE:-0}" == "1" ]] && category_on=1 ;;
            stitch-skills|brag|understand-anything) [[ "${SKILLPACK_DESIGN_MOTION:-0}" == "1" ]] && category_on=1 ;;
            vps-native-guides) [[ "${SKILLPACK_NATIVE_GUIDES:-0}" == "1" ]] && category_on=1 ;;
        esac
        [[ "$category_on" == 1 ]] || continue
        vps_pack_files_present "$category_pack"
        case "$?" in
            0) ok "$category_pack category skill files are present" ;;
            2) ;;
        esac
        source_record="$(dirname "$state_file")/sources.tsv"
        if [[ -f "$source_record" ]] && grep -q $'^'"$category_pack"$'\t' "$source_record"; then
            source_line="$(awk -F '\t' -v pack="$category_pack" '$1==pack {print $2" "$3" "$4" "$5; exit}' "$source_record")"
            ok "$category_pack source $source_line"
        fi
    done
    unset category_pack category_on
fi
if [[ -s /var/lib/vps/skillpack.warn ]]; then
    section "Skillpack warnings"
    while IFS= read -r line; do
        [[ -n "$line" ]] && warn "$line"
    done < /var/lib/vps/skillpack.warn
fi

# ============================================================
# Listening ports (info only)
# ============================================================
section "Listening ports (info)"
if (( EUID_NOW != 0 )); then
    note "(root needed for full process names)"
fi
if command -v ss >/dev/null; then
    if (( QUIET )); then
        :
    else
        ss -tulpnH 2>/dev/null | head -15
    fi
elif command -v netstat >/dev/null; then
    (( QUIET )) || netstat -tulpn 2>/dev/null | head -15
fi

# ============================================================
# Final tally
# ============================================================
echo
echo "$(c '1;36' '── Verify summary ──')"
echo "  $(c '0;32' "✓ ok:")   $CHK_OK"
echo "  $(c '0;33' "! warn:") $CHK_WARN"
echo "  $(c '0;31' "✗ fail:") $CHK_FAIL"
echo
if (( CHK_FAIL > 0 )); then
    echo "$(c '1;31' 'Result: FAIL') — see ✗ items above and fix before locking SSH to tailnet."
elif (( CHK_WARN > 0 )); then
    echo "$(c '1;33' 'Result: PASS with warnings') — review ! items, decide if action needed."
else
    echo "$(c '1;32' 'Result: PASS')"
fi
echo "Full install log: $LOG"
if [[ -e "$LOG_DIR/latest.log" || -L "$LOG_DIR/latest.log" ]]; then
    echo "Latest run log: $LOG_DIR/latest.log"
elif [[ -d "$LOG_DIR" ]]; then
    echo "Per-run logs: $LOG_DIR"
fi

exit $(( CHK_FAIL > 0 ? 1 : 0 ))
