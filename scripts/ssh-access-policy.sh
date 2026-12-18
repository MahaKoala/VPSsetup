#!/usr/bin/env bash
# Keep root SSH available until the admin user logs in with a public key,
# then prepend PermitRootLogin no. OpenSSH keeps the first value it sees,
# so the lines written above the NixOS sshd_config win.
set -euo pipefail

mode="${VPS_SSH_MODE:-bootstrap}"
admin="${VPS_ADMIN_USER:-admin}"
port="${VPS_SSH_PORT:-22}"
password_auth="${VPS_PASSWORD_AUTH:-no}"
base="${VPS_BASE_SSHD_CONFIG:-/etc/ssh/sshd_config}"
runtime="${VPS_RUNTIME_SSHD_CONFIG:-/run/sshd-vps/sshd_config}"
sentinel="${VPS_SENTINEL:-/var/lib/vps/root-ssh-locked}"

usage() {
    cat <<'EOF'
Usage: ssh-access-policy.sh apply|finalize|--check

apply     Write the runtime sshd config from the mode and sentinel.
finalize  Lock root SSH once an admin public-key login is recorded.
--check   Exit 0 when that login is already recorded, 1 otherwise.
EOF
}

die() {
    echo "ERROR: $*" >&2
    exit 1
}

[[ "$mode" == "bootstrap" || "$mode" == "locked" ]] || die "invalid VPS_SSH_MODE"
[[ "$admin" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]] || die "invalid VPS_ADMIN_USER"
[[ "$port" =~ ^[0-9]+$ ]] || die "invalid VPS_SSH_PORT"
[[ "$password_auth" == "yes" || "$password_auth" == "no" ]] || die "invalid VPS_PASSWORD_AUTH"

append_sshd_journal() {
    local journal="$1"
    shift
    journalctl --no-pager "$@" -g "Accepted publickey for ${admin} from" >>"$journal" 2>/dev/null || true
}

seen_publickey_login() {
    local phrase="Accepted publickey for ${admin} from " log journal
    local -a auth_logs=()
    if [[ -z "${VPS_SKIP_JOURNAL:-}" ]] && command -v journalctl >/dev/null 2>&1; then
        journal="$(mktemp)"
        : >"$journal"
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
        if grep -E -q "sshd(-session)?\\[[0-9]+\\]: Accepted publickey for ${admin} from " "$log"; then
            return 0
        fi
    done
    return 1
}

runtime_is_locked() {
    [[ -f "$runtime" ]] && grep -q '^# vps-ssh-policy: locked$' "$runtime"
}

effective_mode() {
    if [[ "$mode" == "locked" ]] || [[ -f "$sentinel" ]] || runtime_is_locked; then
        printf 'locked'
    else
        printf 'bootstrap'
    fi
}

reload_sshd() {
    if [[ -n "${VPS_SKIP_SSHD_RELOAD:-}" ]]; then
        return 0
    fi
    if command -v systemctl >/dev/null 2>&1; then
        systemctl reload sshd >/dev/null 2>&1 || true
    fi
}

install_config() {
    local tmp="$1"
    install -d -m 0755 "$(dirname "$runtime")"
    mv "$tmp" "$runtime"
    chmod 644 "$runtime"
}

write_config() {
    local policy="$1" permit allow pw tmp
    if [[ "$policy" == "locked" ]]; then
        permit="no"
        allow="$admin"
        pw="no"
    else
        permit="prohibit-password"
        allow="${admin} root"
        pw="$password_auth"
    fi
    tmp="$(mktemp)"
    {
        echo "# vps-ssh-policy: ${policy}"
        echo "PermitRootLogin ${permit}"
        echo "PasswordAuthentication ${pw}"
        echo "KbdInteractiveAuthentication no"
        echo "PubkeyAuthentication yes"
        echo "PermitEmptyPasswords no"
        echo "AllowUsers ${allow}"
        echo
        if [[ -r "$base" ]]; then
            cat "$base"
        fi
    } >"$tmp"
    if sshd -t -f "$tmp"; then
        install_config "$tmp"
        return 0
    fi
    rm -f "$tmp"
    echo "ERROR: sshd rejected the ${policy} access policy." >&2
    if [[ -f "$runtime" ]]; then
        echo "Previous runtime config was left unchanged." >&2
        return 1
    fi
    if [[ -r "$base" ]] && sshd -t -f "$base"; then
        tmp="$(mktemp)"
        cat "$base" >"$tmp"
        install_config "$tmp"
        echo "Installed the base sshd config so login can proceed." >&2
        return 0
    fi
    return 1
}

record_sentinel() {
    install -d -m 0755 "$(dirname "$sentinel")"
    if [[ -f "$sentinel" ]]; then
        return 0
    fi
    if [[ "$mode" == "locked" ]]; then
        printf '%s declarative locked mode for %s\n' "$(date -Is)" "$admin" >"$sentinel"
    else
        printf '%s key login for %s\n' "$(date -Is)" "$admin" >"$sentinel"
    fi
}

apply() {
    write_config "$(effective_mode)"
}

finalize() {
    local policy
    policy="$(effective_mode)"
    if [[ "$policy" == "bootstrap" ]] && seen_publickey_login; then
        policy="locked"
    fi
    if [[ "$policy" == "bootstrap" ]]; then
        echo "ssh-access-policy: ${admin} has not logged in with a key yet."
        echo "Root SSH stays allowed (PermitRootLogin prohibit-password)."
        write_config bootstrap
        return
    fi
    write_config locked || return 1
    record_sentinel
    reload_sshd
}

case "${1:-}" in
    apply) apply ;;
    finalize) finalize ;;
    --check|check)
        if seen_publickey_login; then
            exit 0
        fi
        exit 1
        ;;
    -h|--help) usage ;;
    *)
        usage >&2
        exit 2
        ;;
esac
