#!/usr/bin/env bash
# vps-finalize-lockdown.sh — turn off root SSH only after the admin user
# has logged in with a public key. Idempotent. Safe to run by hand or from
# vps-finalize-lockdown.timer (about once a minute).
#
# Never reloads sshd with a config that fails `sshd -t`. On failure the
# previous drop-in is restored and the timer stays enabled so the next run
# can retry.
set -Eeuo pipefail
umask 022

ENV_FILE="${ENV_FILE:-/etc/vps/bootstrap.env}"
DROPIN="${DROPIN:-/etc/ssh/sshd_config.d/01-vps-hardening.conf}"
SENTINEL="${SENTINEL:-/var/lib/vps/root-ssh-locked}"
LOG="${LOG:-/var/log/vps-bootstrap.log}"
TIMER_UNIT="vps-finalize-lockdown.timer"

usage() {
    cat <<'EOF'
Usage: vps-finalize-lockdown.sh [--check]

With no arguments, look only at sshd's own records for a successful key
login by <VPS_USER>. Until that record exists, exit 0 and leave root SSH
key-login in place. Once it exists, set PermitRootLogin no, remove root from
AllowUsers, validate with sshd -t, reload sshd, and disable this timer.

--check   Exit 0 if that sshd record is already present, 1 otherwise.
          Does not change sshd or the timer.
EOF
}

log_change() {
    printf '%s\n' "$*"
    if [[ -d /var/log ]]; then
        printf '%s vps-finalize-lockdown: %s\n' "$(date -Is)" "$*" >> "$LOG" || true
    fi
}

disable_timer() {
    if command -v systemctl >/dev/null 2>&1; then
        systemctl disable --now "$TIMER_UNIT" >/dev/null 2>&1 || true
    fi
    rm -f /etc/cron.d/vps-finalize-lockdown
}

# Only sshd's own authentication records count. A broad journal search also
# sees this script's stdout (the timer captures it), and an earlier status
# line used to match itself on the next run and lock root with no login.
append_sshd_journal() {
    local journal="$1"
    shift
    journalctl --no-pager "$@" -g "Accepted publickey for ${VPS_USER} from" >>"$journal" 2>/dev/null || true
}

seen_publickey_login() {
    local phrase="Accepted publickey for ${VPS_USER} from " log journal
    local -a auth_logs=()
    if command -v journalctl >/dev/null 2>&1; then
        journal="$(mktemp)"
        : >"$journal"
        # Ubuntu 24.04 tags the line sshd. Newer OpenSSH uses sshd-session
        # as the syslog identifier and as _COMM.
        append_sshd_journal "$journal" -t sshd
        append_sshd_journal "$journal" -t sshd-session
        append_sshd_journal "$journal" _COMM=sshd
        append_sshd_journal "$journal" _COMM=sshd-session
        if grep -F -q -- "$phrase" "$journal"; then
            rm -f "$journal"
            return 0
        fi
        rm -f "$journal"
    fi
    if [[ -n "${VPS_AUTH_LOGS:-}" ]]; then
        # shellcheck disable=SC2206
        auth_logs=( ${VPS_AUTH_LOGS} )
    else
        auth_logs=(/var/log/auth.log /var/log/auth.log.1 /var/log/secure /var/log/messages)
    fi
    for log in "${auth_logs[@]}"; do
        [[ -r "$log" ]] || continue
        # Require the sshd process tag and " from " so a copied status line
        # cannot count as a login.
        if grep -E -q "sshd(-session)?\[[0-9]+\]: Accepted publickey for ${VPS_USER} from " "$log"; then
            return 0
        fi
    done
    return 1
}

root_listed_in_allowusers() {
    local line word
    line="$(grep -E '^AllowUsers[[:space:]]' "$1" || true)"
    [[ -n "$line" ]] || return 1
    # shellcheck disable=SC2086
    for word in $line; do
        [[ "$word" == "root" ]] && return 0
    done
    return 1
}

config_locks_root() {
    [[ -f "$1" ]] || return 1
    grep -q '^PermitRootLogin no$' "$1" || return 1
    if root_listed_in_allowusers "$1"; then
        return 1
    fi
    return 0
}

hup_listening_sshd() {
    local port="${SSH_PORT:-22}" pid comm seen="" signaled=0
    command -v ss >/dev/null 2>&1 || return 1
    while read -r pid; do
        [[ -n "$pid" && "$seen" != *"|$pid|"* ]] || continue
        seen="${seen}|${pid}|"
        comm=""
        if [[ -r "/proc/${pid}/comm" ]]; then
            comm="$(tr -d '[:space:]' < "/proc/${pid}/comm")"
        fi
        case "$comm" in
            sshd|sshd-*) ;;
            *)
                echo "WARN: port ${port} listener pid ${pid} (${comm:-unknown}) is not sshd. Not signaling it." >&2
                return 1
                ;;
        esac
        kill -HUP "$pid"
        echo "Sent SIGHUP to sshd listener pid ${pid}."
        signaled=1
    done < <(ss -Htlnp "sport = :${port}" 2>/dev/null | grep -oE 'pid=[0-9]+' | cut -d= -f2 | sort -u)
    (( signaled ))
}

reload_sshd() {
    # Reload or SIGHUP only. Never start or restart: a new sshd cannot bind
    # while the existing listener still holds the port, and systemd then
    # SIGKILLs that listener.
    local unit
    if command -v systemctl >/dev/null 2>&1; then
        for unit in ssh.service sshd.service; do
            if systemctl is-active --quiet "$unit" 2>/dev/null; then
                systemctl reload "$unit"
                echo "Reloaded $unit."
                return 0
            fi
        done
    fi
    if hup_listening_sshd; then
        return 0
    fi
    if [[ -r /run/sshd.pid ]]; then
        kill -HUP "$(cat /run/sshd.pid)"
        echo "Sent SIGHUP to sshd pid $(cat /run/sshd.pid)."
        return 0
    fi
    echo "sshd is not running. Lockdown config is on disk and applies on the next start."
    return 0
}

apply_lockdown() {
    local backup tmp
    [[ -f "$DROPIN" ]] || {
        echo "ERROR: $DROPIN is missing. Run vps-harden.sh before lockdown." >&2
        return 1
    }
    backup="$(mktemp)"
    tmp="$(mktemp)"
    cp -p "$DROPIN" "$backup"
    awk '
        /^PermitRootLogin[[:space:]]/ { print "PermitRootLogin no"; next }
        /^AllowUsers[[:space:]]/ {
            printf "AllowUsers"
            for (i = 2; i <= NF; i++) if ($i != "root") printf " %s", $i
            printf "\n"
            next
        }
        { print }
    ' "$DROPIN" > "$tmp"
    if ! grep -q '^PermitRootLogin no$' "$tmp"; then
        echo "PermitRootLogin no" >> "$tmp"
    fi
    cat "$tmp" > "$DROPIN"
    chmod 644 "$DROPIN"
    rm -f "$tmp"
    if ! sshd -t; then
        cp -p "$backup" "$DROPIN"
        chmod 644 "$DROPIN"
        rm -f "$backup"
        echo "ERROR: sshd -t rejected the lockdown drop-in. Previous sshd config was restored. Root SSH is unchanged." >&2
        return 1
    fi
    rm -f "$backup"
    reload_sshd
    install -d -m 755 "$(dirname "$SENTINEL")"
    printf '%s key login for %s\n' "$(date -Is)" "$VPS_USER" > "$SENTINEL"
    disable_timer
    log_change "Locked root SSH after key login for ${VPS_USER}: PermitRootLogin no; root removed from AllowUsers; sshd -t passed."
}

[[ "${1:-}" != "--help" && "${1:-}" != "-h" ]] || { usage; exit 0; }
[[ "${1:-}" == "" || "${1:-}" == "--check" ]] || { echo "ERROR: unknown argument: $1" >&2; usage >&2; exit 2; }

[[ -r "$ENV_FILE" ]] || { echo "ERROR: missing $ENV_FILE" >&2; exit 1; }
# shellcheck disable=SC1090
source "$ENV_FILE"
: "${VPS_USER:?VPS_USER must be set in $ENV_FILE}"
[[ "$VPS_USER" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]] || {
    echo "ERROR: invalid VPS_USER: $VPS_USER" >&2
    exit 1
}

if [[ "${1:-}" == "--check" ]]; then
    if seen_publickey_login; then
        exit 0
    fi
    exit 1
fi

if [[ -f "$SENTINEL" ]]; then
    disable_timer
    echo "Root SSH is already locked (${SENTINEL})."
    exit 0
fi

if ! seen_publickey_login; then
    echo "vps-finalize-lockdown: ${VPS_USER} has not logged in with a key yet."
    echo "Root SSH stays allowed (PermitRootLogin prohibit-password; root remains in AllowUsers)."
    echo "Log in once with your key: ssh ${VPS_USER}@<this-host>"
    echo "Then run: sudo /usr/local/sbin/vps-finalize-lockdown.sh"
    exit 0
fi

if config_locks_root "$DROPIN"; then
    if ! sshd -t; then
        echo "ERROR: existing drop-in failed sshd -t. Root SSH lockdown was not recorded." >&2
        exit 1
    fi
    reload_sshd
    install -d -m 755 "$(dirname "$SENTINEL")"
    printf '%s key login for %s\n' "$(date -Is)" "$VPS_USER" > "$SENTINEL"
    disable_timer
    log_change "Root SSH was already locked. Recorded key login for ${VPS_USER} and disabled ${TIMER_UNIT}."
    exit 0
fi

apply_lockdown
