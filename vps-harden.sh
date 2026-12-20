#!/usr/bin/env bash
# vps-harden.sh — SSH, UFW, fail2ban, unattended-upgrades, sysctl, Tailscale
set -Eeuo pipefail
umask 022

LOG="${VPS_BOOTSTRAP_LOG:-/var/log/vps-bootstrap.log}"
RUN_DIR="${VPS_BOOTSTRAP_LOG_DIR:-/var/log/vps-bootstrap}"
# Append to the cumulative log and, when bootstrap opened one, the current run.
if [[ -e "$RUN_DIR/latest.log" ]]; then
    exec > >(tee -a "$LOG" "$RUN_DIR/latest.log") 2>&1
else
    exec > >(tee -a "$LOG") 2>&1
fi
trap 'echo "[ERROR] line $LINENO: $BASH_COMMAND" >&2' ERR
echo "===== vps-harden @ $(date -Is) ====="

[[ $EUID -eq 0 ]] || { echo "Must run as root"; exit 1; }

ENV_FILE="${ENV_FILE:-/etc/vps/bootstrap.env}"
# shellcheck disable=SC1090
source "$ENV_FILE"

# Defaults for every optional var. The env file written by vps-init.sh is
# intentionally minimal — older or hand-edited copies may be missing newer
# vars. With `set -u` on, any unset reference would abort the run; defaults
# make the script tolerant of partial env files.
: "${VPS_USER:?VPS_USER must be set in $ENV_FILE}"
: "${SSH_PORT:=22}"
: "${HARDEN_SSH:=1}"
: "${ALLOW_PASSWORD_AUTH:=no}"
: "${PERMIT_ROOT_LOGIN:=prohibit-password}"
: "${LIMIT_SSH_TO_ADMIN_USER:=1}"
: "${DISABLE_IPV6_SSH:=0}"
: "${ENABLE_UFW:=1}"
: "${PUBLIC_SSH_ALLOWED:=1}"
: "${TAILNET_SSH_VERIFIED:=0}"  # operator must confirm a NEW SSH session before closing public access
: "${ALLOW_HTTP_HTTPS:=0}"
: "${EXTRA_UFW_PORTS:=}"
: "${ENABLE_FAIL2BAN:=1}"
: "${FAIL2BAN_IGNOREIP:=108.227.210.79}"
: "${FAIL2BAN_IGNOREIP_UNTIL:=2027-03-15}"
: "${FAIL2BAN_IGNORE_TAILNET:=1}"
: "${FAIL2BAN_IGNORE_HOSTS:=jump.mahakoala.net}"
: "${ENABLE_UNATTENDED:=1}"
: "${UNATTENDED_AUTOREBOOT:=true}"
: "${UNATTENDED_AUTOREBOOT_TIME:=03:30}"
: "${ENABLE_SYSCTL_HARDENING:=1}"
: "${DISABLE_IPV6:=0}"
: "${INSTALL_TAILSCALE:=1}"
: "${TAILSCALE_AUTHKEY:=}"
: "${TAILSCALE_HOSTNAME:=}"
: "${TAILSCALE_TAGS:=}"
: "${TAILSCALE_SSH:=1}"
: "${TAILSCALE_ACCEPT_DNS:=false}"
: "${TAILSCALE_ADVERTISE_ROUTES:=}"
: "${TAILSCALE_EXIT_NODE:=0}"
: "${TAILSCALE_EXTRA_ARGS:=--accept-routes}"

# Normalize TAILSCALE_AUTHKEY: accept either the bare tskey-auth-... key OR
# the full install one-liner from the Tailscale admin web (which contains
# `--auth-key=tskey-auth-...`). Extract just the key portion.
case "$TAILSCALE_AUTHKEY" in
    *"--auth-key="*) TAILSCALE_AUTHKEY="${TAILSCALE_AUTHKEY##*--auth-key=}" ;;
    *"--authkey="*)  TAILSCALE_AUTHKEY="${TAILSCALE_AUTHKEY##*--authkey=}" ;;
esac
TAILSCALE_AUTHKEY="${TAILSCALE_AUTHKEY%% *}"
TAILSCALE_AUTHKEY="${TAILSCALE_AUTHKEY%[;\"\']}"

export DEBIAN_FRONTEND=noninteractive
bool() { [[ "$1" == "1" || "$1" == "true" || "$1" == "yes" ]]; }

# Root stays key-only until vps-finalize-lockdown.sh sees an sshd record of
# a key login for $VPS_USER. These are replaced once that evidence exists,
# including on a later harden re-run.
root_login_policy="$PERMIT_ROOT_LOGIN"
include_root_in_allow=0
[[ "$PERMIT_ROOT_LOGIN" != "no" ]] && include_root_in_allow=1
lock_root_now=0
ssh_policy_applied=0

install_finalize_script() {
    local here src dest=/usr/local/sbin/vps-finalize-lockdown.sh
    here="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
    src="${here}/vps-finalize-lockdown.sh"
    install -d -m 755 /usr/local/sbin
    if [[ -f "$src" && "$src" != "$dest" ]]; then
        install -m 700 "$src" "$dest"
    elif [[ -f "$dest" ]]; then
        chmod 700 "$dest"
    else
        echo "ERROR: ${src} is missing, so root SSH cannot be locked down after the first ${VPS_USER} login." >&2
        exit 1
    fi
}

enable_finalize_timer() {
    cat > /etc/systemd/system/vps-finalize-lockdown.service <<'EOF'
[Unit]
Description=Disable root SSH after the admin user's first publickey login
ConditionPathExists=!/var/lib/vps/root-ssh-locked

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/vps-finalize-lockdown.sh
EOF
    cat > /etc/systemd/system/vps-finalize-lockdown.timer <<'EOF'
[Unit]
Description=Check every minute for the admin user's first publickey SSH login

[Timer]
OnBootSec=1min
OnCalendar=minutely
AccuracySec=15s
Persistent=true

[Install]
WantedBy=timers.target
EOF
    chmod 644 /etc/systemd/system/vps-finalize-lockdown.service \
              /etc/systemd/system/vps-finalize-lockdown.timer
    if command -v systemctl >/dev/null 2>&1 && [[ -d /run/systemd/system ]]; then
        systemctl daemon-reload || true
        systemctl enable --now vps-finalize-lockdown.timer || true
        echo "Enabled vps-finalize-lockdown.timer (runs about once a minute on this host)."
    elif [[ -d /etc/cron.d ]]; then
        echo '* * * * * root /usr/local/sbin/vps-finalize-lockdown.sh' > /etc/cron.d/vps-finalize-lockdown
        chmod 644 /etc/cron.d/vps-finalize-lockdown
        echo "systemd is not running; installed /etc/cron.d/vps-finalize-lockdown (every minute)."
    else
        echo "WARN: neither systemd nor /etc/cron.d is available." >&2
        echo "      After logging in as ${VPS_USER}, run: sudo /usr/local/sbin/vps-finalize-lockdown.sh" >&2
    fi
}

# ---------- Safety gates ----------
if ! id -u "$VPS_USER" &>/dev/null; then
    echo "ERROR: user $VPS_USER missing — run vps-bootstrap.sh first"; exit 1
fi

USER_AUTH="/home/${VPS_USER}/.ssh/authorized_keys"
ROOT_AUTH="/root/.ssh/authorized_keys"

# Pre-flight: verify at least one viable SSH login path exists. The single
# biggest cause of accidental lockout is tightening sshd while no key is in
# the right place — verify both VPS_USER and root paths up front.
have_user_keys=0
have_root_keys=0
[[ -s "$USER_AUTH" ]] && have_user_keys=1
[[ -s "$ROOT_AUTH" ]] && have_root_keys=1

# Decide the sshd policy before any warning text. The first stage always
# keeps PermitRootLogin prohibit-password and root in AllowUsers. A recorded
# publickey login (or a finished lockdown) is the only reason to write "no".
if bool "$HARDEN_SSH"; then
    install_finalize_script
    if [[ -f /var/lib/vps/root-ssh-locked ]] || /usr/local/sbin/vps-finalize-lockdown.sh --check; then
        lock_root_now=1
        root_login_policy=no
        include_root_in_allow=0
    else
        lock_root_now=0
        root_login_policy=prohibit-password
        include_root_in_allow=1
    fi
fi

if [[ "$ALLOW_PASSWORD_AUTH" == "no" ]]; then
    if (( !have_user_keys && !have_root_keys )); then
        echo "ERROR: refusing to disable password auth — neither $USER_AUTH"
        echo "       nor $ROOT_AUTH has any keys. You would lock yourself out."
        echo "       Re-run vps-bootstrap.sh with SSH_ID/SSH_GH_USER/SSH_AUTHORIZED_KEYS set."
        exit 1
    fi
    if (( !have_user_keys )); then
        if bool "$LIMIT_SSH_TO_ADMIN_USER" && bool "$HARDEN_SSH"; then
            echo "ERROR: $USER_AUTH has no keys and AllowUsers would exclude provider default users (ubuntu/opc/admin/...)." >&2
            echo "       Install a key for $VPS_USER first, or set LIMIT_SSH_TO_ADMIN_USER=0." >&2
            exit 1
        fi
        echo "WARN: $VPS_USER has no authorized_keys — only root SSH (key-only) will work."
    fi
    if (( !have_root_keys )) && [[ "$root_login_policy" != "no" ]]; then
        echo "WARN: PermitRootLogin=$root_login_policy but $ROOT_AUTH is empty;"
        echo "      root SSH login will not work even though sshd keeps it as a recovery hatch"
        echo "      until ${VPS_USER} logs in with a public key."
    fi
fi

# If running inside an SSH session, warn loudly when the new AllowUsers list
# would exclude the current user. Don't abort — operator may have a reason —
# but make sure they see it before any reload happens.
if [[ -n "${SSH_CONNECTION:-}" ]] && bool "$LIMIT_SSH_TO_ADMIN_USER"; then
    current_ssh_user="${SUDO_USER:-$(whoami)}"
    allowed="${VPS_USER}"
    (( include_root_in_allow )) && allowed="${allowed} root"
    case " $allowed " in
        *" $current_ssh_user "*) :;;
        *)  echo "WARN: current SSH session is as '$current_ssh_user' but the new"
            echo "      AllowUsers list will be: $allowed"
            echo "      Open a NEW shell as '$VPS_USER' (or root) BEFORE closing this one."
            ;;
    esac
fi
[[ -n "${SSH_CONNECTION:-}" ]] && \
    echo "NOTE: 'systemctl reload ssh' (SIGHUP) preserves existing sessions; new connections use the new config."

# ---------- 1. Packages ----------
apt-get update -y
apt-get install -y openssh-server ufw fail2ban unattended-upgrades \
                   apt-listchanges curl ca-certificates gnupg lsb-release

# ---------- 2. SSH hardening ----------
if bool "$HARDEN_SSH"; then
    echo "--- SSH hardening ---"
    mkdir -p /etc/ssh/sshd_config.d
    # OpenSSH takes the first value across included files. Prefix 01 beats
    # cloud-init's common 50-cloud-init.conf; 99 may not override it.
    DROPIN=/etc/ssh/sshd_config.d/01-vps-hardening.conf
    LEGACY=/etc/ssh/sshd_config.d/99-vps-hardening.conf
    legacy_moved=0
    if [[ -f "$LEGACY" ]]; then
        mv "$LEGACY" "$LEGACY.migrated"
        legacy_moved=1
    fi

    # Snapshot existing drop-in so we can roll back if validation fails — a
    # broken drop-in left in place would prevent sshd from starting on next boot.
    [[ -f "$DROPIN" ]] && cp -p "$DROPIN" "${DROPIN}.bak"

    {
      echo "Port ${SSH_PORT}"
      echo "PermitRootLogin ${root_login_policy}"
      echo "PasswordAuthentication ${ALLOW_PASSWORD_AUTH}"
      echo "KbdInteractiveAuthentication no"
      echo "ChallengeResponseAuthentication no"
      echo "PubkeyAuthentication yes"
      echo "PermitEmptyPasswords no"
      echo "UsePAM yes"
      echo "X11Forwarding no"
      echo "AllowAgentForwarding yes"
      echo "AllowTcpForwarding yes"
      echo "ClientAliveInterval 60"
      echo "ClientAliveCountMax 3"
      echo "MaxAuthTries 4"
      echo "LoginGraceTime 20"
      bool "$DISABLE_IPV6_SSH" && echo "AddressFamily inet"
      if bool "$LIMIT_SSH_TO_ADMIN_USER"; then
          extra=""
          (( include_root_in_allow )) && extra=" root"
          echo "AllowUsers ${VPS_USER}${extra}"
      fi
    } > "$DROPIN"
    chmod 644 "$DROPIN"

    # /run/sshd must exist for sshd -t / sshd -T (privilege-separation dir).
    # /run is a tmpfs; the directory is normally materialised by ssh.service's
    # RuntimeDirectory=sshd at start time, but `sshd -t` runs before that so
    # we have to create it ourselves.
    mkdir -p /run/sshd
    chmod 0755 /run/sshd

    # Validate. Roll back to previous drop-in (or remove ours) on failure
    # rather than leaving a broken sshd config in place.
    if ! sshd -t; then
        echo "ERROR: sshd -t rejected the new drop-in; rolling back"
        if [[ -f "${DROPIN}.bak" ]]; then
            mv "${DROPIN}.bak" "$DROPIN"
        else
            rm -f "$DROPIN"
        fi
        (( legacy_moved )) && mv "$LEGACY.migrated" "$LEGACY"
        exit 1
    fi
    EFFECTIVE="$(sshd -T)"
    # sshd -T can canonicalize the deprecated alias "without-password".
    # OpenSSH treats it exactly like "prohibit-password". Compare policy,
    # rather than requiring a byte-for-byte match of equivalent spellings.
    effective_value() {
        awk -v key="$1" '$1 == key {print $2; exit}' <<< "$EFFECTIVE"
    }
    canonical_root_login() {
        case "$1" in
            prohibit-password|without-password) printf '%s' prohibit-password ;;
            *) printf '%s' "$1" ;;
        esac
    }

    effective_password="$(effective_value passwordauthentication)"
    effective_pubkey="$(effective_value pubkeyauthentication)"
    effective_root="$(effective_value permitrootlogin)"

    if [[ "$effective_password" != "$ALLOW_PASSWORD_AUTH" ||
          "$effective_pubkey" != yes ||
          "$(canonical_root_login "$effective_root")" != "$(canonical_root_login "$root_login_policy")" ]]; then
        echo "ERROR: SSH effective configuration differs from requested values"
        echo "  PasswordAuthentication: expected=$ALLOW_PASSWORD_AUTH actual=${effective_password:-<unset>}"
        echo "  PubkeyAuthentication:   expected=yes actual=${effective_pubkey:-<unset>}"
        echo "  PermitRootLogin:        expected=$root_login_policy actual=${effective_root:-<unset>}"
        echo "  Inspect: sshd -T | grep -E '^(passwordauthentication|pubkeyauthentication|permitrootlogin) '"
        echo "  Inspect: grep -RniE '^[[:space:]]*(PasswordAuthentication|PubkeyAuthentication|PermitRootLogin)' /etc/ssh/sshd_config /etc/ssh/sshd_config.d/"
        if [[ -f "${DROPIN}.bak" ]]; then
            mv "${DROPIN}.bak" "$DROPIN"
        else
            rm -f "$DROPIN"
        fi
        (( legacy_moved )) && mv "$LEGACY.migrated" "$LEGACY"
        exit 1
    fi
    rm -f "${DROPIN}.bak"

    # Pods and other hosts without systemd still keep the drop-in. The
    # lockdown timer falls back to /etc/cron.d. A real systemd host that
    # fails to start ssh still aborts below.
    if [[ ! -d /run/systemd/system ]]; then
        echo "WARN: systemd is not running. sshd config passed sshd -t; not starting ssh.service."
    else
    # Transition from socket activation only AFTER sshd -t and the
    # effective-policy checks have passed. A failed validation must not mask
    # ssh.socket and leave an otherwise healthy server without SSH on reboot.
    #
    # Decide from the open port, not from ssh.service. After ssh.socket is
    # masked, a socket-activated sshd is often still listening while
    # ssh.service reports inactive. Starting ssh.service then launches a second
    # sshd, the bind fails, and systemd SIGKILLs the process that held the port.
    # If anything is listening: never start or restart. Mask the socket
    # without stopping it, and SIGHUP the existing sshd (or reload the unit
    # when that unit is actually active).
    ssh_port_listening() {
        local out
        if command -v ss >/dev/null 2>&1; then
            # Do not pipe ss into grep -q. Under pipefail, grep -q closes
            # early, ss dies with SIGPIPE, and the pipeline looks like failure
            # even though a listener was printed.
            out="$(ss -Htln "sport = :${SSH_PORT}" 2>/dev/null || true)"
            [[ -n "$out" ]] && return 0
            sleep "${SSH_PORT_RECHECK_SLEEP:-1}"
            out="$(ss -Htln "sport = :${SSH_PORT}" 2>/dev/null || true)"
            [[ -n "$out" ]]
            return
        fi
        systemctl is-active --quiet ssh.socket || systemctl is-active --quiet ssh.service
    }
    hup_listening_sshd() {
        local pid comm seen="" signaled=0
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
                    echo "WARN: port ${SSH_PORT} listener pid ${pid} (${comm:-unknown}) is not sshd. Not signaling it." >&2
                    return 1
                    ;;
            esac
            kill -HUP "$pid"
            echo "Sent SIGHUP to sshd listener pid ${pid}."
            signaled=1
        done < <(ss -Htlnp "sport = :${SSH_PORT}" 2>/dev/null | grep -oE 'pid=[0-9]+' | cut -d= -f2 | sort -u)
        (( signaled ))
    }
    restore_ssh_listener() {
        echo "ERROR: ============================================================" >&2
        echo "ERROR: restore_ssh_listener ran. This is a last resort." >&2
        echo "ERROR: Port ${SSH_PORT} was not listening after the SSH change." >&2
        echo "ERROR: The primary path failed. SSH was down until this fallback." >&2
        echo "ERROR: ============================================================" >&2
        systemctl unmask ssh.socket 2>/dev/null || true
        systemctl start ssh.socket 2>/dev/null || true
        systemctl start ssh.service 2>/dev/null || true
        if ssh_port_listening; then
            echo "ERROR: restore_ssh_listener brought port ${SSH_PORT} back. Investigate why the primary path dropped it." >&2
            return 0
        fi
        echo "ERROR: port ${SSH_PORT} still has no listener after restore_ssh_listener." >&2
        systemctl status ssh.socket --no-pager 2>&1 | head -15 || true
        systemctl status ssh.service --no-pager 2>&1 | head -20 || true
        ss -Htlnp "sport = :${SSH_PORT}" 2>/dev/null || echo "(none listening)"
        return 1
    }

    systemctl enable ssh.service 2>/dev/null || true

    # Override KillMode for ssh.service. Ubuntu's default is KillMode=process,
    # which leaves orphan listener processes alive when start fails — they sit
    # in the unit's cgroup blocking the port. Switching to KillMode=mixed
    # makes `systemctl stop` clean the cgroup properly. Trade-off: openssh
    # package upgrades that issue restart will now disconnect existing SSH
    # sessions. Mitigated because (a) our harden flow uses reload (SIGHUP) for
    # config changes, and (b) failed-start recovery is way more important than
    # session preservation across rare openssh upgrades.
    mkdir -p /etc/systemd/system/ssh.service.d
    cat > /etc/systemd/system/ssh.service.d/00-vps-killmode.conf <<'EOF'
# Written by vps-harden.sh — make systemctl stop fully clean the cgroup so
# failed starts don't leak the listener and block the next start.
[Service]
KillMode=mixed
TimeoutStopSec=15
EOF
    systemctl daemon-reload 2>/dev/null || true

    # Sample the port before masking. Masking plus daemon-reload can make
    # ssh.service look inactive while the original sshd still holds the port.
    if ssh_port_listening; then
        echo "Port ${SSH_PORT} is already open. Not starting or restarting ssh."
        echo "Disabling and masking ssh.socket without stopping it."
        systemctl disable ssh.socket 2>/dev/null || true
        systemctl mask ssh.socket 2>/dev/null || true
        if systemctl is-active --quiet ssh.service; then
            if ! systemctl reload ssh.service; then
                echo "WARN: systemctl reload ssh.service failed. Sending SIGHUP to the current listener." >&2
                hup_listening_sshd || echo "WARN: could not signal the sshd already listening on port ${SSH_PORT}." >&2
            fi
        else
            echo "ssh.service is not active. Sending SIGHUP to the sshd already listening on port ${SSH_PORT}."
            hup_listening_sshd || echo "WARN: could not signal that sshd. The drop-in is on disk for the next start." >&2
        fi
    else
        echo "Nothing is listening on port ${SSH_PORT}. Starting ssh.service."
        systemctl stop ssh.socket 2>/dev/null || true
        systemctl disable ssh.socket 2>/dev/null || true
        systemctl mask ssh.socket 2>/dev/null || true
        systemctl reset-failed ssh.service 2>/dev/null || true
        systemctl start ssh.service 2>/dev/null || true
    fi
    if ! ssh_port_listening; then
        restore_ssh_listener || exit 1
    fi
    fi # systemd is running
    ssh_policy_applied=1
    if (( lock_root_now )); then
        if ! /usr/local/sbin/vps-finalize-lockdown.sh; then
            echo "WARN: lockdown bookkeeping failed; leaving the timer enabled so it can retry." >&2
            enable_finalize_timer
        fi
    else
        enable_finalize_timer
    fi
fi

# ---------- 3. UFW ----------
if bool "$ENABLE_UFW"; then
    echo "--- UFW ---"

    # Lockout safety: refuse to enable UFW with no public-SSH rule unless
    # Tailscale is verifiably up. The interface-wide tailscale0 allow added
    # below depends on the interface existing — without it we'd brick SSH.
    if ! bool "$PUBLIC_SSH_ALLOWED"; then
        if ! bool "$TAILNET_SSH_VERIFIED"; then
            echo "ERROR: Set TAILNET_SSH_VERIFIED=1 only after opening a second SSH session over Tailscale." >&2
            exit 1
        fi
        if ! command -v tailscale >/dev/null || [[ -z "$(tailscale ip -4 2>/dev/null)" ]]; then
            echo "ERROR: PUBLIC_SSH_ALLOWED=0 but Tailscale is not connected."
            echo "       Refusing to enable UFW (you would be locked out)."
            echo "       Run with PUBLIC_SSH_ALLOWED=1 first, verify the tailnet,"
            echo "       then re-run with PUBLIC_SSH_ALLOWED=0 to lock down."
            exit 1
        fi
    fi

    # NEVER reset UFW: it would delete rules for unrelated applications.
    ufw default deny incoming
    ufw default allow outgoing

    if bool "$PUBLIC_SSH_ALLOWED"; then
        ufw allow "${SSH_PORT}/tcp" comment 'public ssh'
    else
        # Only remove the public SSH allow rule after verified tailnet access.
        ufw --force delete allow "${SSH_PORT}/tcp" >/dev/null 2>&1 || true
    fi

    # Tailscale direct UDP (helps NAT traversal even if not strictly required)
    ufw allow 41641/udp comment 'tailscale direct'
    ufw allow in on tailscale0 comment 'tailscale interface'

    if bool "$ALLOW_HTTP_HTTPS"; then
        ufw allow 80/tcp  comment 'http'
        ufw allow 443/tcp comment 'https'
    fi
    for p in $EXTRA_UFW_PORTS; do ufw allow "$p"; done

    ufw --force enable
fi

# Owner allow-list is active only while today's date is strictly before
# FAIL2BAN_IGNOREIP_UNTIL. The tailnet file does not expire.
# jail.d is applied in lexical order and a later ignoreip replaces the
# earlier one, so every file that sets ignoreip carries the full union.
# FAIL2BAN_NOW overrides the clock in tests.
sync_fail2ban_owner_allowlist() {
    local file tailnet_file today until ips token ignoreip expire_src expire_dst
    local state cron unit_dir owner_active tailnet_active
    local marker marker_ip marker_until marker_blocks=0
    file="${FAIL2BAN_ALLOWLIST_FILE:-/etc/fail2ban/jail.d/00-owner-allowlist.conf}"
    tailnet_file="${FAIL2BAN_TAILNET_FILE:-/etc/fail2ban/jail.d/01-tailnet-allowlist.conf}"
    state="${FAIL2BAN_ALLOWLIST_STATE:-/etc/vps/fail2ban-allowlist.env}"
    cron="${FAIL2BAN_CRON_FILE:-/etc/cron.d/vps-fail2ban-allowlist}"
    unit_dir="${FAIL2BAN_UNIT_DIR:-/etc/systemd/system}"
    today="${FAIL2BAN_NOW:-$(date +%Y-%m-%d)}"
    until="${FAIL2BAN_IGNOREIP_UNTIL:-2027-03-15}"
    ips="${FAIL2BAN_IGNOREIP:-108.227.210.79}"
    FAIL2BAN_IGNOREIP_SAVED="$ips"
    until="${FAIL2BAN_IGNOREIP_UNTIL:-2027-03-15}"
    FAIL2BAN_IGNOREIP_UNTIL_SAVED="$until"
    expire_dst="${FAIL2BAN_EXPIRE_SCRIPT:-/usr/local/sbin/vps-fail2ban-allowlist-expire.sh}"

    write_ignoreip_file() {
        local path="$1" value="$2"
        mkdir -p "$(dirname "$path")"
        printf '[DEFAULT]\nignoreip = %s\n' "$value" > "$path"
        chmod 644 "$path"
    }
    flag_on() {
        [[ "$1" == "1" || "$1" == "true" || "$1" == "yes" ]]
    }
    remove_fail2ban_allowlist_job() {
        rm -f "$file" "$state" "$cron" \
            "${unit_dir}/vps-fail2ban-allowlist.service" \
            "${unit_dir}/vps-fail2ban-allowlist.timer"
        if [[ "${FAIL2BAN_SKIP_SYSTEMCTL:-}" != "1" ]] && command -v systemctl >/dev/null 2>&1; then
            systemctl disable --now vps-fail2ban-allowlist.timer >/dev/null 2>&1 || true
            systemctl daemon-reload >/dev/null 2>&1 || true
        fi
    }

    if [[ "${1:-}" == "--off" ]]; then
        echo "fail2ban allow-lists removed (fail2ban disabled)."
        remove_fail2ban_allowlist_job
        rm -f "$tailnet_file" \
            "${FAIL2BAN_JUMP_FILE:-/etc/fail2ban/jail.d/02-jump-ignorecommand.conf}" \
            "${FAIL2BAN_IGNORE_HOSTS_FILE:-/etc/vps/fail2ban-ignore-hosts.env}"
        return 0
    fi

    [[ "$until" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || {
        echo "ERROR: FAIL2BAN_IGNOREIP_UNTIL must be YYYY-MM-DD (got ${until})" >&2
        return 1
    }
    [[ "$today" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || {
        echo "ERROR: FAIL2BAN_NOW must be YYYY-MM-DD (got ${today})" >&2
        return 1
    }

    # Same "Tailscale is set up" switch as the tailscale0 firewall rule's
    # host setup: INSTALL_TAILSCALE. FAIL2BAN_IGNORE_TAILNET can turn the
    # permanent ranges off without uninstalling Tailscale.
    owner_active=0
    tailnet_active=0
    # A matching expiry marker means this IP and until date already expired.
    # A different IP or until date is a new allow-list and may be written again.
    marker="${FAIL2BAN_OWNER_EXPIRED_MARKER:-/var/lib/vps/fail2ban-owner-allowlist-expired}"
    if [[ -r "$marker" ]]; then
        marker_ip=""
        marker_until=""
        # shellcheck disable=SC1090
        source "$marker"
        marker_ip="${FAIL2BAN_IGNOREIP-}"
        marker_until="${FAIL2BAN_IGNOREIP_UNTIL-}"
        # Sourcing the marker overwrites the live settings. Put them back.
        ips="${FAIL2BAN_IGNOREIP_SAVED:-$ips}"
        until="${FAIL2BAN_IGNOREIP_UNTIL_SAVED:-$until}"
        if [[ "$marker_ip" == "$ips" && "$marker_until" == "$until" ]]; then
            marker_blocks=1
        fi
    fi
    if [[ "$marker_blocks" == "0" && -n "$ips" && "$today" < "$until" ]]; then
        owner_active=1
    fi
    if flag_on "${FAIL2BAN_IGNORE_TAILNET:-1}" && flag_on "${INSTALL_TAILSCALE:-1}"; then
        tailnet_active=1
    fi

    ignoreip="127.0.0.1/8 ::1"
    if (( owner_active )); then
        # shellcheck disable=SC2086
        for token in $ips; do
            ignoreip+=" ${token}"
        done
    fi
    if (( tailnet_active )); then
        ignoreip+=" 100.64.0.0/10 fd7a:115c:a1e0::/48"
    fi

    if (( owner_active )); then
        write_ignoreip_file "$file" "$ignoreip"
        mkdir -p "$(dirname "$state")"
        {
            printf 'FAIL2BAN_IGNOREIP=%q\n' "$ips"
            printf 'FAIL2BAN_IGNOREIP_UNTIL=%q\n' "$until"
            printf 'FAIL2BAN_IGNORE_TAILNET=%q\n' "$tailnet_active"
        } > "$state"
        chmod 600 "$state"
        echo "fail2ban owner allow-list written until ${until}: ${ignoreip}"
    else
        echo "fail2ban owner allow-list inactive (today ${today}, until ${until})."
        remove_fail2ban_allowlist_job
    fi

    if (( tailnet_active )); then
        write_ignoreip_file "$tailnet_file" "$ignoreip"
        echo "fail2ban tailnet allow-list kept: ${ignoreip}"
    else
        rm -f "$tailnet_file"
        echo "fail2ban tailnet allow-list removed."
    fi

    # Dynamic jump-host allow. ignorecommand is not an ignoreip value, so a
    # later jail.d file can set it without replacing the union above.
    # Empty FAIL2BAN_IGNORE_HOSTS disables it. The owner expiry job does not
    # delete this file.
    local jump_file hosts_env jump_src jump_dst hosts_value
    jump_file="${FAIL2BAN_JUMP_FILE:-/etc/fail2ban/jail.d/02-jump-ignorecommand.conf}"
    hosts_env="${FAIL2BAN_IGNORE_HOSTS_FILE:-/etc/vps/fail2ban-ignore-hosts.env}"
    jump_dst="${FAIL2BAN_IGNORE_JUMP_BIN:-/usr/local/sbin/vps-fail2ban-ignore-jump}"
    if [[ -v FAIL2BAN_IGNORE_HOSTS ]]; then
        hosts_value="$FAIL2BAN_IGNORE_HOSTS"
    else
        hosts_value="jump.mahakoala.net"
    fi
    if [[ "${1:-}" != "--off" && -n "$hosts_value" ]]; then
        jump_src="${FAIL2BAN_IGNORE_JUMP_SRC:-}"
        if [[ -z "$jump_src" ]]; then
            jump_src="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)/vps-fail2ban-ignore-jump.sh"
        fi
        if [[ -f "$jump_src" ]]; then
            install -d -m 755 "$(dirname "$jump_dst")" "$(dirname "$hosts_env")" "$(dirname "$jump_file")"
            if [[ "$jump_src" != "$jump_dst" ]]; then
                install -m 755 "$jump_src" "$jump_dst"
            fi
            printf 'FAIL2BAN_IGNORE_HOSTS=%q\n' "$hosts_value" > "$hosts_env"
            chmod 600 "$hosts_env"
            cat > "$jump_file" <<'EOF'
[DEFAULT]
ignorecommand = /usr/local/sbin/vps-fail2ban-ignore-jump <ip>
EOF
            # If the binary is not in the default location (tests), point at it.
            if [[ "$jump_dst" != /usr/local/sbin/vps-fail2ban-ignore-jump ]]; then
                printf '[DEFAULT]\nignorecommand = %s <ip>\n' "$jump_dst" > "$jump_file"
            fi
            chmod 644 "$jump_file"
            echo "fail2ban jump-host ignorecommand enabled for: ${hosts_value}"
        else
            echo "ERROR: ${jump_src} is missing; jump-host ignorecommand not installed." >&2
        fi
    else
        rm -f "$jump_file" "$hosts_env"
        echo "fail2ban jump-host ignorecommand disabled."
    fi

    if (( ! owner_active )); then
        return 0
    fi
    [[ "${FAIL2BAN_SKIP_EXPIRY_JOB:-}" == "1" ]] && return 0

    expire_src="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)/vps-fail2ban-allowlist-expire.sh"
    if [[ -f "$expire_src" && "$expire_src" != "$expire_dst" ]]; then
        install -m 700 "$expire_src" "$expire_dst"
    elif [[ -f "$expire_dst" ]]; then
        chmod 700 "$expire_dst"
    else
        echo "ERROR: ${expire_src} is missing; cannot schedule allow-list expiry." >&2
        return 1
    fi

    if [[ "${FAIL2BAN_EXPIRY_MODE:-}" == "cron" ]] || [[ ! -d /run/systemd/system && "${FAIL2BAN_EXPIRY_MODE:-}" != "systemd" ]]; then
        mkdir -p "$(dirname "$cron")"
        printf '%s\n' "15 0 * * * root ${expire_dst}" > "$cron"
        chmod 644 "$cron"
        echo "Installed ${cron} to drop the allow-list on or after ${until}."
    else
        mkdir -p "$unit_dir"
        cat > "${unit_dir}/vps-fail2ban-allowlist.service" <<EOF
[Unit]
Description=Remove the owner fail2ban allow-list on or after ${until}

[Service]
Type=oneshot
ExecStart=${expire_dst}
EOF
        cat > "${unit_dir}/vps-fail2ban-allowlist.timer" <<EOF
[Unit]
Description=Daily check for owner fail2ban allow-list expiry (${until})

[Timer]
OnCalendar=daily
Persistent=true
AccuracySec=1h

[Install]
WantedBy=timers.target
EOF
        chmod 644 "${unit_dir}/vps-fail2ban-allowlist.service" \
                  "${unit_dir}/vps-fail2ban-allowlist.timer"
        if [[ "${FAIL2BAN_SKIP_SYSTEMCTL:-}" != "1" ]] && command -v systemctl >/dev/null 2>&1; then
            systemctl daemon-reload || true
            systemctl enable --now vps-fail2ban-allowlist.timer || true
        fi
        echo "Installed vps-fail2ban-allowlist.timer (daily) until ${until}."
    fi
}

# ---------- 4. fail2ban ----------
if bool "$ENABLE_FAIL2BAN"; then
    echo "--- fail2ban ---"
    cat >/etc/fail2ban/jail.d/sshd.local <<EOF
[sshd]
enabled = true
port    = ${SSH_PORT}
backend = systemd
maxretry = 5
findtime = 10m
bantime  = 1h
EOF
    sync_fail2ban_owner_allowlist
    systemctl enable --now fail2ban
    systemctl restart fail2ban
else
    sync_fail2ban_owner_allowlist --off || true
fi

# ---------- 5. Unattended upgrades ----------
if bool "$ENABLE_UNATTENDED"; then
    echo "--- unattended-upgrades ---"
    cat >/etc/apt/apt.conf.d/20auto-upgrades <<'EOF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
APT::Periodic::AutocleanInterval "7";
EOF
    cat >/etc/apt/apt.conf.d/52unattended-upgrades-local <<EOF
Unattended-Upgrade::Automatic-Reboot "${UNATTENDED_AUTOREBOOT}";
Unattended-Upgrade::Automatic-Reboot-Time "${UNATTENDED_AUTOREBOOT_TIME}";
Unattended-Upgrade::Remove-Unused-Dependencies "true";
EOF
    systemctl enable --now unattended-upgrades || true
fi

# ---------- 6. Sysctl hardening ----------
if bool "$ENABLE_SYSCTL_HARDENING"; then
    cat >/etc/sysctl.d/99-vps-hardening.conf <<'EOF'
net.ipv4.tcp_syncookies=1
net.ipv4.conf.all.rp_filter=1
net.ipv4.conf.default.rp_filter=1
net.ipv4.icmp_echo_ignore_broadcasts=1
net.ipv4.conf.all.accept_redirects=0
net.ipv4.conf.default.accept_redirects=0
net.ipv6.conf.all.accept_redirects=0
net.ipv6.conf.default.accept_redirects=0
net.ipv4.conf.all.send_redirects=0
net.ipv4.conf.default.send_redirects=0
net.ipv4.conf.all.accept_source_route=0
net.ipv6.conf.all.accept_source_route=0
net.ipv4.conf.all.log_martians=1
kernel.dmesg_restrict=1
kernel.kptr_restrict=2
kernel.yama.ptrace_scope=1
fs.protected_hardlinks=1
fs.protected_symlinks=1
fs.protected_fifos=2
fs.protected_regular=2
EOF

    if [[ -n "$TAILSCALE_ADVERTISE_ROUTES" ]] || bool "$TAILSCALE_EXIT_NODE"; then
        cat >/etc/sysctl.d/99-tailscale-routing.conf <<'EOF'
net.ipv4.ip_forward=1
net.ipv6.conf.all.forwarding=1
EOF
    fi

    if bool "$DISABLE_IPV6"; then
        cat >/etc/sysctl.d/98-disable-ipv6.conf <<'EOF'
net.ipv6.conf.all.disable_ipv6=1
net.ipv6.conf.default.disable_ipv6=1
EOF
    fi

    sysctl --system >/dev/null
fi

# Refresh Tailscale's apt source after a release upgrade. Ubuntu's
# do-release-upgrade comments out tailscale.list, saves tailscale.list.disabled,
# and leaves the previous suite name. A re-run must not skip this just because
# the tailscale binary is already installed, and it must not log the node out.
vps_tailscale_apt_dir() {
    printf '%s\n' "${VPS_TAILSCALE_APT_DIR:-/etc/apt/sources.list.d}"
}

vps_tailscale_keyring() {
    printf '%s\n' "${VPS_TAILSCALE_KEYRING:-/usr/share/keyrings/tailscale-archive-keyring.gpg}"
}

vps_tailscale_os() {
    local release="${OS_RELEASE_FILE:-/etc/os-release}"
    local line key val
    local os_id="" os_like="" os_codename="" ubuntu_codename=""
    local family="" codename="" token=""
    [[ -r "$release" ]] || return 1
    while IFS= read -r line || [[ -n "$line" ]]; do
        case "$line" in
            ''|\#*) continue ;;
        esac
        key="${line%%=*}"
        val="${line#*=}"
        val="${val%\"}"
        val="${val#\"}"
        val="${val%\'}"
        val="${val#\'}"
        case "$key" in
            ID) os_id="$val" ;;
            ID_LIKE) os_like="$val" ;;
            VERSION_CODENAME) os_codename="$val" ;;
            UBUNTU_CODENAME) ubuntu_codename="$val" ;;
        esac
    done < "$release"
    case "$os_id" in
        ubuntu) family=ubuntu ;;
        debian) family=debian ;;
        *)
            # shellcheck disable=SC2086
            for token in $os_like; do
                case "$token" in
                    ubuntu) family=ubuntu; break ;;
                    debian) family=debian; break ;;
                esac
            done
            ;;
    esac
    if [[ "$family" == "ubuntu" ]]; then
        codename="${ubuntu_codename:-$os_codename}"
    else
        codename="$os_codename"
    fi
    [[ -n "$family" && -n "$codename" ]] || return 1
    printf '%s %s\n' "$family" "$codename"
}

vps_tailscale_list_current() {
    local file="$1" family="$2" codename="$3"
    [[ -f "$file" ]] || return 1
    grep -Eq "^[[:space:]]*deb[[:space:]].*https://pkgs\\.tailscale\\.com/stable/${family}[[:space:]]+${codename}([[:space:]]|$)" "$file"
}

vps_tailscale_sources_current() {
    local file="$1" family="$2" codename="$3"
    [[ -f "$file" ]] || return 1
    if grep -Eqi '^[[:space:]]*Enabled:[[:space:]]*no[[:space:]]*$' "$file"; then
        return 1
    fi
    grep -Eq "^[[:space:]]*URIs:[[:space:]]*https://pkgs\\.tailscale\\.com/stable/${family}[[:space:]]*$" "$file" || return 1
    grep -Eq "^[[:space:]]*Suites:[[:space:]]*${codename}[[:space:]]*$" "$file" || return 1
}

vps_tailscale_source_current() {
    local family="$1" codename="$2" dir
    dir="$(vps_tailscale_apt_dir)"
    if vps_tailscale_list_current "$dir/tailscale.list" "$family" "$codename"; then
        return 0
    fi
    if vps_tailscale_sources_current "$dir/tailscale.sources" "$family" "$codename"; then
        return 0
    fi
    return 1
}

vps_tailscale_fetch() {
    local url="$1" dest="$2" tmp
    tmp="$(mktemp)"
    if curl -fsSL --retry 3 --connect-timeout 15 --max-time 120 "$url" -o "$tmp" </dev/null; then
        install -m 0644 "$tmp" "$dest"
        rm -f "$tmp"
        return 0
    fi
    rm -f "$tmp"
    return 1
}

vps_tailscale_repair_apt_source() {
    local pair="" family="" codename="" dir="" key="" list="" sources="" disabled=""
    if [[ "${INSTALL_TAILSCALE:-1}" != "1" && "${INSTALL_TAILSCALE:-}" != "true" && "${INSTALL_TAILSCALE:-}" != "yes" ]]; then
        return 0
    fi
    pair="$(vps_tailscale_os)" || return 0
    family="${pair%% *}"
    codename="${pair#* }"
    dir="$(vps_tailscale_apt_dir)"
    key="$(vps_tailscale_keyring)"
    list="$dir/tailscale.list"
    sources="$dir/tailscale.sources"
    disabled="$dir/tailscale.list.disabled"

    if vps_tailscale_source_current "$family" "$codename"; then
        rm -f "$disabled"
        return 0
    fi

    mkdir -p "$dir" "$(dirname "$key")"
    if ! vps_tailscale_fetch "https://pkgs.tailscale.com/stable/${family}/${codename}.noarmor.gpg" "$key"; then
        echo "WARN: could not refresh the Tailscale apt keyring for ${family} ${codename}" >&2
        return 1
    fi
    if ! vps_tailscale_fetch "https://pkgs.tailscale.com/stable/${family}/${codename}.tailscale-keyring.list" "$list"; then
        echo "WARN: could not refresh the Tailscale apt source for ${family} ${codename}" >&2
        return 1
    fi
    chmod 0644 "$list" "$key" 2>/dev/null || true
    rm -f "$disabled"
    if [[ -f "$sources" ]]; then
        rm -f "$sources"
    fi
    if command -v apt-get >/dev/null 2>&1; then
        apt-get update -y </dev/null || true
    fi
    echo "Tailscale apt source refreshed for ${family} ${codename}"
}

# ---------- 7. Tailscale ----------
if bool "$INSTALL_TAILSCALE"; then
    echo "--- Tailscale ---"

    if ! command -v tailscale >/dev/null; then
        echo "Installing tailscale..."
        if curl -fsSL https://tailscale.com/install.sh | sh; then
            printf '[STATUS] ok|tailscale install|installed via tailscale.com/install.sh\n'
        else
            printf '[STATUS] fail|tailscale install|installer failed (network/dns?)\n'
        fi
    else
        printf '[STATUS] ok|tailscale install|already present\n'
    fi

    if vps_tailscale_repair_apt_source; then
        printf '[STATUS] ok|tailscale apt source|ready for the current distro codename\n'
    else
        printf '[STATUS] warn|tailscale apt source|could not refresh the apt source; existing Tailscale session was left in place\n'
    fi

    if command -v tailscale >/dev/null; then
        systemctl enable --now tailscaled

        # Wait up to 5s for tailscaled to be ready before issuing `tailscale up`.
        for _ in 1 2 3 4 5; do
            tailscale status >/dev/null 2>&1 && break
            sleep 1
        done

        if [[ -n "$TAILSCALE_AUTHKEY" ]]; then
            TS_HOST="${TAILSCALE_HOSTNAME:-${VPS_HOSTNAME:-$(hostname)}}"
            args=( up
                   --auth-key="$TAILSCALE_AUTHKEY"
                   --hostname="$TS_HOST"
                   --accept-dns="$TAILSCALE_ACCEPT_DNS"
                   --operator="$VPS_USER" )
            # Only pass --advertise-tags when the operator has explicitly set
            # tags. Auth keys carry their own tag list (chosen at generation);
            # passing extra tags requires every tag to be in tagOwners AND
            # within the key's allowed set, or the request is rejected.
            [[ -n "$TAILSCALE_TAGS" ]] && args+=( --advertise-tags="$TAILSCALE_TAGS" )
            bool "$TAILSCALE_SSH"     && args+=( --ssh )
            bool "$TAILSCALE_EXIT_NODE" && args+=( --advertise-exit-node )
            [[ -n "$TAILSCALE_ADVERTISE_ROUTES" ]] && args+=( --advertise-routes="$TAILSCALE_ADVERTISE_ROUTES" )
            [[ -n "$TAILSCALE_EXTRA_ARGS" ]] && args+=( $TAILSCALE_EXTRA_ARGS )

            # Sanity-check the parsed key length so a parse error is obvious.
            # Tailscale auth keys are typically 60-65 chars and have exactly 3
            # dashes (tskey-<role>-<keyId>-<token>). Differences here suggest
            # truncation; matching values mean parsing is OK and a Tailscale
            # rejection is a key-state problem (used / expired / revoked).
            key_len="${#TAILSCALE_AUTHKEY}"
            key_dashes="$(awk -F'-' '{print NF-1}' <<< "$TAILSCALE_AUTHKEY")"
            echo "Auth key parsed: length=$key_len, dashes=$key_dashes (expect ~60+ and 3)"
            echo "Running: tailscale up --auth-key=<redacted> --hostname=$TS_HOST [...]"
            ts_out="$(tailscale "${args[@]}" 2>&1)" && ts_rc=0 || ts_rc=$?
            [[ -n "$ts_out" ]] && echo "$ts_out"

            if (( ts_rc == 0 )); then
                # Scrub the auth key from disk so VPS snapshots/images don't leak it.
                sed -i -E '/^[[:space:]]*TAILSCALE_AUTHKEY=/d' "$ENV_FILE"
                printf '[STATUS] ok|tailscale up|joined as %s\n' "$TS_HOST"

                # Show the operator their tailnet IPs so they can ssh-via-tailnet
                # immediately, without scrolling through verbose status output.
                ts_v4=$(tailscale ip -4 2>/dev/null | head -1)
                ts_v6=$(tailscale ip -6 2>/dev/null | head -1)
                ts_dns=$(tailscale status --self --json 2>/dev/null \
                    | grep -oP '"DNSName":\s*"\K[^"]+' | head -1)
                echo
                echo "✓ Joined tailnet:"
                [[ -n "$ts_dns" ]] && echo "    DNS:    $ts_dns"
                [[ -n "$ts_v4" ]]  && echo "    IPv4:   $ts_v4"
                [[ -n "$ts_v6" ]]  && echo "    IPv6:   $ts_v6"
                echo "    SSH:    ssh ${VPS_USER}@${ts_dns:-${ts_v4:-<host>}}"
            else
                printf '[STATUS] fail|tailscale up|exit %d\n' "$ts_rc"
                echo
                echo "ERROR: 'tailscale up' failed (exit $ts_rc). Common causes:"
                echo "  - the auth key is expired, already used, or marked single-use"
                echo "  - a tag in --advertise-tags is not in tagOwners (check tailscale.json)"
                echo "  - the auth key was generated with a different tag set than requested"
                echo "  - controlplane unreachable (firewall blocking *.tailscale.com:443)"
                echo "  - existing tailscale state conflicts; try: sudo tailscale logout && re-run"
                echo
                echo "  Generate a fresh key at: https://login.tailscale.com/admin/settings/keys"
                echo "  Pass a fresh key in the environment for one run. It is not saved in bootstrap.env:"
                echo "    sudo env TAILSCALE_AUTHKEY=<new-key> /usr/local/sbin/vps-harden.sh"
            fi
        else
            if [[ -n "$(tailscale ip -4 2>/dev/null)" ]]; then
                printf '[STATUS] ok|tailscale up|already joined; preserving existing session\n'
                echo "Tailscale already joined; no auth key required for this run."
            else
                printf '[STATUS] warn|tailscale up|installed but not joined (no auth key)\n'
                echo "Tailscale installed but not joined. Authenticate later using sudo tailscale up."
            fi
        fi
    else
        echo "WARN: tailscale binary missing after install attempt; skipping tailscale up"
    fi
fi

# ---------- 8. Tailnet access notice ----------
if bool "$ENABLE_UFW" && ! bool "$PUBLIC_SSH_ALLOWED"; then
    echo "Public SSH rule removed; tailnet-only SSH requires verified client access."
fi

# ---------- 9. SSH access summary ----------
echo
echo "--- SSH access summary ---"
if command -v ufw >/dev/null && ufw status >/dev/null 2>&1; then
    ufw status verbose | grep -iE "(^Status:|${SSH_PORT}|tailscale)" || true
fi
if (( ssh_policy_applied )); then
    echo "PermitRootLogin = ${root_login_policy}"
    if (( include_root_in_allow )); then
        echo "  -> root SSH stays key-only until ${VPS_USER} logs in with a public key."
    else
        echo "  -> root SSH is off. A publickey login for ${VPS_USER} was already recorded."
    fi
    if bool "$LIMIT_SSH_TO_ADMIN_USER"; then
        extra=""
        (( include_root_in_allow )) && extra=" root"
        echo "AllowUsers      = ${VPS_USER}${extra}"
    fi
    echo
    if (( include_root_in_allow )); then
        cat <<EOF
Log in ONCE as ${VPS_USER} with your SSH key before you close this root session:
    ssh ${VPS_USER}@<this-host>

After that key login, root SSH is turned off (PermitRootLogin no, and root is removed from AllowUsers).
vps-finalize-lockdown.timer checks about once a minute on this machine
(containers, pods, and VMs). To apply it yourself right after that login:
    sudo /usr/local/sbin/vps-finalize-lockdown.sh
EOF
    else
        echo "Confirm anytime with: sudo /usr/local/sbin/vps-finalize-lockdown.sh"
    fi
else
    echo "PermitRootLogin = ${PERMIT_ROOT_LOGIN} (HARDEN_SSH did not change sshd)"
fi

echo "===== harden complete @ $(date -Is) ====="
