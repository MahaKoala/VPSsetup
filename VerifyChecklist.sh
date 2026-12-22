#!/usr/bin/env bash
# VerifyChecklist.sh — post-deploy health and security audit.
#
# Usage:
#   sudo bash VerifyChecklist.sh                  # full audit (recommended)
#   sudo bash VerifyChecklist.sh --quiet          # only show warnings, failures, summary
#   sudo bash VerifyChecklist.sh --report         # latest run [STATUS] tally and prior runs
#   sudo bash VerifyChecklist.sh --report --log <file> [--log <file>...]
#   sudo bash VerifyChecklist.sh --list-runs      # list saved run logs and exit
#   sudo bash VerifyChecklist.sh --history <N>    # prior runs to show (default 5; 0 hides)
#   sudo bash VerifyChecklist.sh --help
#
# The latest-run tally prefers /var/log/vps-bootstrap/latest.log (or the
# newest /var/log/vps-bootstrap/run-*.log). When no per-run log exists, only
# the last "===== vps-bootstrap @ " segment of /var/log/vps-bootstrap.log is
# counted, so warnings from earlier runs are not mixed in. Override those
# paths with VPS_BOOTSTRAP_LOG and VPS_BOOTSTRAP_LOG_DIR.
# A missing --log file exits 1.
# Exit code: 0 if no failures, 1 if any check failed.

set -u

# ---------- arg parsing ----------
QUIET=0
REPORT_ONLY=0
LIST_RUNS=0
HISTORY=5
SELECTED_LOGS=()
VPS_BOOTSTRAP_LOG="${VPS_BOOTSTRAP_LOG:-/var/log/vps-bootstrap.log}"
VPS_BOOTSTRAP_LOG_DIR="${VPS_BOOTSTRAP_LOG_DIR:-/var/log/vps-bootstrap}"
# Summary text still names the cumulative log. Keep LOG/LOG_DIR bound under set -u.
LOG="$VPS_BOOTSTRAP_LOG"
LOG_DIR="$VPS_BOOTSTRAP_LOG_DIR"

while [[ $# -gt 0 ]]; do
    case "$1" in
        --quiet|-q)  QUIET=1 ;;
        --report|-r) REPORT_ONLY=1 ;;
        --list-runs) LIST_RUNS=1 ;;
        --history)
            if [[ $# -lt 2 ]]; then
                echo "error: --history requires a non-negative integer" >&2
                exit 1
            fi
            shift
            HISTORY="$1"
            if [[ ! "$HISTORY" =~ ^[0-9]+$ ]]; then
                echo "error: --history requires a non-negative integer" >&2
                exit 1
            fi
            ;;
        --log)
            if [[ $# -lt 2 || -z "${2:-}" ]]; then
                echo "error: --log requires a file path" >&2
                exit 1
            fi
            shift
            SELECTED_LOGS+=("$1")
            ;;
        --help|-h)
            awk 'NR==1 { next } /^#/ { sub(/^# ?/, ""); print; next } { exit }' "$0"
            exit 0
            ;;
        *) echo "Unknown arg: $1" >&2; exit 1 ;;
    esac
    shift
done

# ---------- helpers ----------
c()       { printf '\033[%sm%s\033[0m' "$1" "$2"; }
section() { (( QUIET )) || { echo; echo "$(c '1;36' "▶ $*")"; }; }
ok()      { CHK_OK=$((CHK_OK+1));     (( QUIET )) || echo "  $(c '0;32' '✓') $*"; }
warn()    { CHK_WARN=$((CHK_WARN+1)); echo "  $(c '0;33' '!') $*"; }
fail()    { CHK_FAIL=$((CHK_FAIL+1)); echo "  $(c '0;31' '✗') $*"; }
note()    { (( QUIET )) || echo "    $*"; }

# ---------- install-log reports ----------
vps_same_file() {
    local left right
    left="$(readlink -f "$1" 2>/dev/null || true)"
    right="$(readlink -f "$2" 2>/dev/null || true)"
    [[ -n "$left" && "$left" == "$right" ]]
}

vps_run_files_newest_first() {
    local dir="$1"
    [[ -d "$dir" ]] || return 0
    find "$dir" -maxdepth 1 -type f -name 'run-*.log' -printf '%T@\t%p\n' 2>/dev/null \
        | sort -t $'\t' -k1,1nr -k2,2r \
        | cut -f2-
}

vps_status_count() {
    local file="$1" kind="$2" n
    n="$(grep -c "^\\[STATUS\\] ${kind}|" "$file" 2>/dev/null || true)"
    printf '%s\n' "${n:-0}"
}

vps_format_counts() {
    local file="$1"
    printf 'ok=%s warn=%s fail=%s\n' \
        "$(vps_status_count "$file" ok)" \
        "$(vps_status_count "$file" warn)" \
        "$(vps_status_count "$file" fail)"
}

vps_log_timestamp() {
    local file="$1" ts base d t
    ts="$(awk '/^===== vps-bootstrap @ / { print $4; exit }' "$file" 2>/dev/null || true)"
    if [[ -n "$ts" ]]; then
        printf '%s\n' "$ts"
        return 0
    fi
    base="$(basename "$file")"
    if [[ "$base" =~ ^run-([0-9]{8})-([0-9]{6}) ]]; then
        d="${BASH_REMATCH[1]}"
        t="${BASH_REMATCH[2]}"
        printf '%s\n' "${d:0:4}-${d:4:2}-${d:6:2}T${t:0:2}:${t:2:2}:${t:4:2}"
        return 0
    fi
    printf '%s\n' "-"
}

vps_print_status_lines() {
    local file="$1" kind="$2" label="$3" color="$4" mark="$5" n
    n="$(vps_status_count "$file" "$kind")"
    if (( n > 0 )); then
        echo "    $(c "$color" "$label")"
        grep "^\\[STATUS\\] ${kind}|" "$file" | awk -F'|' -v mark="$mark" '{
            if ($3 != "") printf "      %s %-32s (%s)\n", mark, $2, $3
            else          printf "      %s %s\n", mark, $2
        }'
    fi
}

vps_report_log_file() {
    local file="$1" heading="$2" rep_ok rep_warn rep_fail
    section "$heading"
    rep_ok="$(vps_status_count "$file" ok)"
    rep_warn="$(vps_status_count "$file" warn)"
    rep_fail="$(vps_status_count "$file" fail)"
    note "$(c '0;32' "ok=$rep_ok")  $(c '0;33' "warn=$rep_warn")  $(c '0;31' "fail=$rep_fail")"
    vps_print_status_lines "$file" warn 'warnings:' '1;33' '!'
    vps_print_status_lines "$file" fail 'failures:' '1;31' '✗'
}

vps_print_run_hint() {
    note "Inspect a run: VerifyChecklist.sh --report --log <file>    or: VerifyChecklist.sh --list-runs"
}

vps_report_prior_files() {
    local latest="$1" dir="$2" f shown=0 ts base counts
    if (( HISTORY == 0 )); then
        return 0
    fi
    section "Prior runs"
    while IFS= read -r f; do
        [[ -n "$f" ]] || continue
        if vps_same_file "$f" "$latest"; then
            continue
        fi
        ts="$(vps_log_timestamp "$f")"
        base="$(basename "$f")"
        counts="$(vps_format_counts "$f")"
        note "$ts  $base  $counts"
        shown=$((shown + 1))
        if (( shown >= HISTORY )); then
            break
        fi
    done < <(vps_run_files_newest_first "$dir")
    if (( shown == 0 )); then
        note "(none)"
    fi
    vps_print_run_hint
}

vps_legacy_prior_lines() {
    local log="$1"
    awk '
        /^===== vps-bootstrap @ / {
            if (seen) printf "%s\t%s\t%s\t%s\n", ts, ok, warn, fail
            seen=1
            ts=$4
            ok=0
            warn=0
            fail=0
            next
        }
        seen && /^\[STATUS\] ok\|/ { ok++ }
        seen && /^\[STATUS\] warn\|/ { warn++ }
        seen && /^\[STATUS\] fail\|/ { fail++ }
    ' "$log"
}

vps_report_prior_legacy() {
    local log="$1" ts ok warn fail shown=0 total start i
    local -a rows=()
    if (( HISTORY == 0 )); then
        return 0
    fi
    section "Prior runs"
    mapfile -t rows < <(vps_legacy_prior_lines "$log")
    total="${#rows[@]}"
    start=0
    if (( total > HISTORY )); then
        start=$((total - HISTORY))
    fi
    for (( i=total-1; i >= start; i-- )); do
        IFS=$'\t' read -r ts ok warn fail <<<"${rows[$i]}"
        note "$ts  ok=$ok warn=$warn fail=$fail"
        shown=$((shown + 1))
    done
    if (( shown == 0 )); then
        note "(none)"
    fi
    vps_print_run_hint
}

vps_write_latest_legacy_segment() {
    local log="$1" dest="$2"
    awk '
        /^===== vps-bootstrap @ / { delete line; li=0; line[++li]=$0; next }
        { line[++li]=$0 }
        END {
            for (i=1; i<=li; i++) print line[i]
        }
    ' "$log" >"$dest"
}

vps_report_default() {
    local latest="" slice
    if [[ -r "$VPS_BOOTSTRAP_LOG_DIR/latest.log" ]]; then
        latest="$VPS_BOOTSTRAP_LOG_DIR/latest.log"
    else
        latest="$(vps_run_files_newest_first "$VPS_BOOTSTRAP_LOG_DIR" | head -n 1 || true)"
    fi
    if [[ -n "$latest" && -r "$latest" ]]; then
        vps_report_log_file "$latest" "Last install: [STATUS] tally from $latest"
        vps_report_prior_files "$latest" "$VPS_BOOTSTRAP_LOG_DIR"
        return 0
    fi
    if [[ -r "$VPS_BOOTSTRAP_LOG" ]]; then
        slice="$(mktemp)"
        vps_write_latest_legacy_segment "$VPS_BOOTSTRAP_LOG" "$slice"
        vps_report_log_file "$slice" "Last install: [STATUS] tally from $VPS_BOOTSTRAP_LOG (latest run)"
        rm -f "$slice"
        vps_report_prior_legacy "$VPS_BOOTSTRAP_LOG"
    fi
}

vps_validate_selected_logs() {
    local f missing=0
    for f in "${SELECTED_LOGS[@]}"; do
        if [[ ! -f "$f" || ! -r "$f" ]]; then
            echo "error: cannot read log file: $f" >&2
            missing=1
        fi
    done
    return "$missing"
}

vps_print_selected_logs() {
    local f
    for f in "${SELECTED_LOGS[@]}"; do
        vps_report_log_file "$f" "Install report: $f"
    done
}

vps_list_runs() {
    local f ts counts n any=0
    if [[ -d "$VPS_BOOTSTRAP_LOG_DIR" ]]; then
        while IFS= read -r f; do
            [[ -n "$f" ]] || continue
            any=1
            ts="$(vps_log_timestamp "$f")"
            counts="$(vps_format_counts "$f")"
            printf '%s  %s  %s\n' "$ts" "$f" "$counts"
        done < <(vps_run_files_newest_first "$VPS_BOOTSTRAP_LOG_DIR")
    fi
    if (( any == 0 )); then
        echo "no per-run logs in $VPS_BOOTSTRAP_LOG_DIR"
    fi
    if [[ -e "$VPS_BOOTSTRAP_LOG" ]]; then
        if [[ -r "$VPS_BOOTSTRAP_LOG" ]]; then
            n="$(grep -c '^===== vps-bootstrap @ ' "$VPS_BOOTSTRAP_LOG" 2>/dev/null || true)"
            echo "legacy segments: ${n:-0}"
        else
            echo "legacy segments: unreadable"
        fi
    fi
}

vps_install_log_has_icsds_token() {
    local f
    if [[ -r "${VPS_BOOTSTRAP_LOG:-}" ]] && grep -q 'ICSDS_TOKEN=' "$VPS_BOOTSTRAP_LOG"; then
        return 0
    fi
    if [[ -d "${VPS_BOOTSTRAP_LOG_DIR:-}" ]]; then
        shopt -s nullglob
        for f in "$VPS_BOOTSTRAP_LOG_DIR"/*.log; do
            if [[ -f "$f" ]] && grep -q 'ICSDS_TOKEN=' "$f"; then
                shopt -u nullglob
                return 0
            fi
        done
        shopt -u nullglob
    fi
    return 1
}

if (( ${#SELECTED_LOGS[@]} > 0 )); then
    vps_validate_selected_logs || exit 1
fi
if (( LIST_RUNS )); then
    vps_list_runs
    exit 0
fi
if (( REPORT_ONLY )); then
    if (( ${#SELECTED_LOGS[@]} > 0 )); then
        vps_print_selected_logs
    else
        vps_report_default
    fi
    exit 0
fi

# verify-tui-begin
vps_verify_systemd_active() {
    if [[ "${VPS_ASSUME_SYSTEMD:-}" == "1" ]]; then
        return 0
    fi
    if [[ "${VPS_ASSUME_SYSTEMD:-}" == "0" ]]; then
        return 1
    fi
    [[ -d /run/systemd/system ]] && command -v systemctl >/dev/null 2>&1
}

vps_verify_tui_tools() {
    local cmd
    if [[ "${INSTALL_TUI_TOOLS:-1}" == "0" ]]; then
        ok "TUI tools intentionally disabled (INSTALL_TUI_TOOLS=0)"
        return 0
    fi
    for cmd in bmon iftop vnstat btm gping lsd; do
        if command -v "$cmd" >/dev/null 2>&1; then
            ok "$cmd is installed"
        else
            warn "$cmd is not installed"
        fi
    done
    if vps_verify_systemd_active; then
        if systemctl is-active --quiet vnstat 2>/dev/null || systemctl is-active --quiet vnstatd 2>/dev/null; then
            ok "vnstat service is active"
        else
            warn "vnstat service is not active"
        fi
    else
        ok "vnstat service not required (systemd is not active)"
    fi
}
# verify-tui-end

vps_tui_systemd_active() {
    local run_dir="${VPS_SYSTEMD_RUN_DIR:-/run/systemd/system}" comm
    command -v systemctl >/dev/null 2>&1 || return 1
    [[ -d "$run_dir" ]] || return 1
    comm="$(ps -p 1 -o comm= 2>/dev/null || true)"
    comm="${comm//[[:space:]]/}"
    [[ "$comm" == "systemd" ]]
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

CHK_OK=0
CHK_WARN=0
CHK_FAIL=0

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
INSTALL_TUI_TOOLS="${INSTALL_TUI_TOOLS:-1}"
INSTALL_DOCKER="${INSTALL_DOCKER:-0}"
INSTALL_VIBECODE_CRUSH="${INSTALL_VIBECODE_CRUSH:-0}"
BREW_PACKAGES="${BREW_PACKAGES:-}"

EUID_NOW="${EUID:-$(id -u)}"
if (( EUID_NOW != 0 )); then
    warn "not running as root — sshd, fail2ban, ufw checks will be limited (re-run with sudo)"
fi

# ============================================================
# Install report. Default and --report show the latest run, then prior runs.
# --log replaces that with the selected files. --list-runs already exited.
# ============================================================
if (( ${#SELECTED_LOGS[@]} > 0 )); then
    vps_print_selected_logs
else
    vps_report_default
fi

# ============================================================
# System
# ============================================================
section "Hostname / OS"
hn=$(hostnamectl --static 2>/dev/null || hostname)
ok "hostname: $hn"
if [[ -r /etc/os-release ]]; then
    # shellcheck disable=SC1091
    . /etc/os-release
    ok "os: ${PRETTY_NAME:-unknown}"
fi
note "kernel: $(uname -r)"
note "uptime: $(uptime -p 2>/dev/null || uptime)"

section "Swap (provider-neutral)"
if [[ "$SWAP_MODE" == "off" ]]; then
    ok "swap disabled by configuration"
elif swapon --noheadings --show=NAME 2>/dev/null | grep -q '[^[:space:]]'; then
    ok "active swap: $(swapon --noheadings --show=SIZE 2>/dev/null | tr '\n' ' ')"
else
    warn "SWAP_MODE=auto but no swap is currently active (may have been skipped due to disk size)"
fi

section "TUI tools"
vps_verify_tui_tools

vps_docker_check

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
    # Spot-check tools we expect to be installed. -lc loads .profile/.bashrc so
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
if vps_install_log_has_icsds_token; then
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

if [[ "${SKILLPACK_MATTPOCOCK:-0}" == "1" || "${SKILLPACK_ECC:-0}" == "1" || "${SKILLPACK_AGENCY:-0}" == "1" || "${SKILLPACK_WSHOBSON:-0}" == "1" || "${SKILLPACK_DESIGN:-0}" == "1" || "${SKILLPACK_PQC:-0}" == "1" || "${SKILLPACK_AGENT_SKILLS:-0}" == "1" || "${SKILLPACK_SECURITY_AUDIT:-0}" == "1" || "${SKILLPACK_OBSIDIAN:-0}" == "1" || "${SKILLPACK_EGM:-0}" == "1" || "${SKILLPACK_PSTACK:-0}" == "1" ]] || [[ " ${INSTALL_SKILLPACKS:-} " == *" agency-agents "* ]] || [[ " ${INSTALL_SKILLPACKS:-} " == *" wshobson "* ]] || [[ " ${INSTALL_SKILLPACKS:-} " == *" pqc "* ]] || [[ " ${INSTALL_SKILLPACKS:-} " == *" agent-skills "* ]] || [[ " ${INSTALL_SKILLPACKS:-} " == *" security-audit "* ]] || [[ " ${INSTALL_SKILLPACKS:-} " == *" obsidian-skills "* ]] || [[ " ${INSTALL_SKILLPACKS:-} " == *" elephant-goldfish "* ]] || [[ " ${INSTALL_SKILLPACKS:-} " == *" pstack "* ]] || [[ -n "${VPS_DESIGN_SKILLS:-}" && "${VPS_DESIGN_SKILLS}" != "none" ]]; then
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
            0) ok "$vendored_pack files are present" ;;
            2) warn "$vendored_pack selected but not recorded in $state_file" ;;
        esac
        source_file="${VPS_SKILLPACK_SOURCE_STATE:-/var/lib/vps/skillpacks/sources.tsv}"
        if [[ -f "$source_file" ]] && awk -F '\t' -v pack="$vendored_pack" '$1==pack {found=1} END {exit !found}' "$source_file"; then
            ok "$vendored_pack source $(awk -F '\t' -v pack="$vendored_pack" '$1==pack {print $2 " " $3 " " $4; exit}' "$source_file")"
        else
            warn "$vendored_pack source mode is not recorded in $source_file"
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
    if [[ "${SKILLPACK_PQC:-0}" == "1" ]] || [[ " ${INSTALL_SKILLPACKS:-} " == *" pqc "* ]]; then
        vps_pack_files_present pqc
        case "$?" in
            0) ok "post-quantum checklist files are present (${PQ_MIGRATE_REF:-9236dc11456f13b3392793523f11b7da3cb77d6c})" ;;
            2) warn "post-quantum checklist selected but not recorded in $state_file" ;;
        esac
        if [[ "${PQ_MIGRATE_REF:-9236dc11456f13b3392793523f11b7da3cb77d6c}" != "9236dc11456f13b3392793523f11b7da3cb77d6c" ]]; then
            warn "PQ_MIGRATE_REF is ${PQ_MIGRATE_REF}, pin is 9236dc11456f13b3392793523f11b7da3cb77d6c"
        fi
        if [[ ! -f "$state_file" ]] || ! grep -q $'^pqc\tpq-migrate\t' "$state_file"; then
            warn "pq-migrate skill is not recorded in $state_file"
        fi
        # Informational only. A non-PQC stage is a note, not a failed install.
        pqc_tool=""
        if command -v vps-pqc-readiness >/dev/null 2>&1; then
            pqc_tool="$(command -v vps-pqc-readiness)"
        elif [[ -f /usr/local/bin/vps-pqc-readiness ]]; then
            pqc_tool=/usr/local/bin/vps-pqc-readiness
        elif [[ -f /usr/local/sbin/vps-pqc-readiness.sh ]]; then
            pqc_tool=/usr/local/sbin/vps-pqc-readiness.sh
        else
            _pqc_here="$(cd "$(dirname "$0")" && pwd)"
            if [[ -f "$_pqc_here/vps-pqc-readiness.sh" ]]; then
                pqc_tool="$_pqc_here/vps-pqc-readiness.sh"
            fi
        fi
        if [[ -n "$pqc_tool" ]]; then
            pqc_rc=0
            pqc_report=""
            if [[ -x "$pqc_tool" ]]; then
                pqc_report="$("$pqc_tool" 2>/dev/null)" || pqc_rc=$?
            else
                pqc_report="$(bash "$pqc_tool" 2>/dev/null)" || pqc_rc=$?
            fi
            if [[ "$pqc_rc" -eq 0 && -n "$pqc_report" ]]; then
                section "PQC readiness (read-only)"
                while IFS= read -r pqc_line; do
                    [[ -n "$pqc_line" ]] && note "$pqc_line"
                done <<< "$pqc_report"
                ok "PQC readiness report is informational and does not change the result"
            else
                warn "PQC readiness report could not be read (informational)"
            fi
        else
            warn "SKILLPACK_PQC=1 but vps-pqc-readiness is not installed"
        fi
        unset pqc_tool pqc_rc pqc_report pqc_line _pqc_here
    fi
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
echo "Full install log: ${LOG:-$VPS_BOOTSTRAP_LOG}"
if [[ -e "${LOG_DIR:-$VPS_BOOTSTRAP_LOG_DIR}/latest.log" || -L "${LOG_DIR:-$VPS_BOOTSTRAP_LOG_DIR}/latest.log" ]]; then
    echo "Latest run log: ${LOG_DIR:-$VPS_BOOTSTRAP_LOG_DIR}/latest.log"
elif [[ -d "${LOG_DIR:-$VPS_BOOTSTRAP_LOG_DIR}" ]]; then
    echo "Per-run logs: ${LOG_DIR:-$VPS_BOOTSTRAP_LOG_DIR}"
fi

exit $(( CHK_FAIL > 0 ? 1 : 0 ))
