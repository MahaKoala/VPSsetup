#!/usr/bin/env bash
# vps-bootstrap.sh — first-boot provisioning for Ubuntu and Debian
# Idempotent. Safe to re-run.
set -Eeuo pipefail

# Ubuntu and Debian only. A derivative is accepted when ID or any ID_LIKE
# token is ubuntu or debian. Debian 11 is end of life (repos 404).
# OS_RELEASE_FILE overrides /etc/os-release for tests.
supported_os() {
    local release="${OS_RELEASE_FILE:-/etc/os-release}"
    local line key val token
    local os_id="" os_like="" os_version="" os_codename="" family=0
    local tested="Tested: Ubuntu 20.04, 22.04, 24.04, and 26.04 LTS; Debian 12 and 13."
    if [[ ! -r "$release" ]]; then
        echo "ERROR: cannot read ${release}." >&2
        echo "       Supported: Ubuntu and Debian only. ${tested}" >&2
        echo "       Debian 11 is end of life (its package repositories return 404) and is not supported." >&2
        return 1
    fi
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
            VERSION_ID) os_version="$val" ;;
            VERSION_CODENAME) os_codename="$val" ;;
        esac
    done < "$release"

    # shellcheck disable=SC2086
    for token in $os_id $os_like; do
        token="${token//\"/}"
        token="${token//\'/}"
        case "$token" in
            ubuntu|debian) family=1 ;;
        esac
    done

    if [[ "$os_id" == "debian" && ( "$os_version" == 11 || "$os_version" == 11.* || "$os_codename" == "bullseye" ) ]]; then
        echo "ERROR: Debian 11 is end of life (its package repositories return 404) and is not supported." >&2
        echo "       Supported: Ubuntu and Debian only. ${tested}" >&2
        return 1
    fi
    if (( family == 0 )); then
        echo "ERROR: unsupported operating system (ID=${os_id:-unknown}${os_like:+, ID_LIKE=${os_like}})." >&2
        echo "       Supported: Ubuntu and Debian only (ID or ID_LIKE must contain ubuntu or debian)." >&2
        echo "       ${tested}" >&2
        echo "       Debian 11 is end of life (its package repositories return 404) and is not supported." >&2
        return 1
    fi
}

if [[ "${1:-}" == "--check-os" ]]; then
    supported_os
    exit
fi
supported_os || exit 1

umask 022

# Cumulative log stays append-only for existing tooling. Each run also gets
# its own file so a later verify can ignore warnings from earlier runs.
# VPS_BOOTSTRAP_LOG and VPS_BOOTSTRAP_LOG_DIR override the defaults (tests).
LOG="${VPS_BOOTSTRAP_LOG:-/var/log/vps-bootstrap.log}"
LOG_DIR="${VPS_BOOTSTRAP_LOG_DIR:-/var/log/vps-bootstrap}"
RUN_LOG=""

vps_bootstrap_prepare_run_log() {
    local stamp base candidate seq
    RUN_LOG=""
    mkdir -p -- "$LOG_DIR" || return 1
    chmod 0755 "$LOG_DIR" || return 1
    stamp="$(date +%Y%m%d-%H%M%S)"
    base="${LOG_DIR}/run-${stamp}"
    candidate="${base}.log"
    if [[ -e "$candidate" || -L "$candidate" ]]; then
        candidate="${base}-$$.log"
    fi
    seq=0
    while [[ -e "$candidate" || -L "$candidate" ]]; do
        seq=$((seq + 1))
        if (( seq > 1000 )); then
            echo "ERROR: could not allocate a per-run log under ${LOG_DIR}" >&2
            return 1
        fi
        candidate="${base}-$$-${seq}.log"
    done
    : > "$candidate" || return 1
    ln -sfn "$(basename "$candidate")" "$LOG_DIR/latest.log" || return 1
    RUN_LOG="$candidate"
}

if vps_bootstrap_prepare_run_log; then
    exec > >(tee -a "$LOG" "$RUN_LOG") 2>&1
else
    exec > >(tee -a "$LOG") 2>&1
fi
trap 'echo "[ERROR] line $LINENO: $BASH_COMMAND" >&2' ERR
echo "===== vps-bootstrap @ $(date -Is) ====="

[[ $EUID -eq 0 ]] || { echo "Must run as root"; exit 1; }

# Flags passed in the environment survive `source` of a saved bootstrap.env,
# and implied Homebrew deps are written back so later workers see them.
preserve_option_flags() {
    local phase="$1" name i
    local -a names=(
        INSTALL_BREW INSTALL_BREW_PACKAGES INSTALL_TOOLS INSTALL_VIBECODE_CRUSH
        STAGE_DEEPSEEK_SUPERAGENT INSTALL_TAILSCALE INSTALL_TUI_TOOLS INSTALL_NODE_LTS INSTALL_DOCKER
        CRUSH_MCP_PROFILE CRUSH_LSP_PROFILE CRUSH_INSTALL_ROOT CRUSH_CONFIG_ONLY
        CRUSH_OVERWRITE_COMMANDS CRUSH_INSTALL_BIN CRUSH_SETUP_REF \
        SKILLPACK_MATTPOCOCK MATTPOCOCK_SKILLS_REF SKILLPACK_ECC ECC_PROFILE \
        ECC_REF ECC_CLAUDE_HOOKS SKILLPACK_AGENCY AGENCY_AGENTS_REF \
        SKILLPACK_WSHOBSON WSHOBSON_AGENTS_REF WSHOBSON_PLUGINS \
        SKILLPACK_DESIGN VPS_DESIGN_SKILLS \
        SKILLPACK_WORKFLOW_PLUS VPS_WORKFLOW_PLUS_SKILLS \
        SKILLPACK_MARKETING VPS_MARKETING_SKILLS \
        SKILLPACK_DOCS_CREATIVE VPS_DOCS_CREATIVE_SKILLS \
        SKILLPACK_DESIGN_MOTION VPS_DESIGN_MOTION_SKILLS \
        SKILLPACK_NATIVE_GUIDES VPS_NATIVE_GUIDES_SKILLS \
        SKILLPACK_AGENT_SKILLS SKILLPACK_SECURITY_AUDIT SKILLPACK_OBSIDIAN \
        SKILLPACK_EGM SKILLPACK_PSTACK SKILLPACK_SOURCE \
        VPS_MENU VPS_MENU_UI INSTALL_GEMINI_CLI \
        INSTALL_OMP INSTALL_MINI_SWE_AGENT INSTALL_PI INSTALL_PI_DURABLE INSTALL_PI_ROAM \
        HARNESS_SOURCE PI_ROAM_MODE \
        INSTALL_CLI_TOOLS INSTALL_OPENCODE INSTALL_CRUSH_CLI INSTALL_CODEX \
        INSTALL_CLAUDE_CODE INSTALL_CLAUDE_STATUSLINE INSTALL_TMUXAI INSTALL_OLLAMA \
        ICSDS_SCOPE ICSDS_SOURCE ICSDS_REPO ICSDS_REF ICSDS_TOKEN_FILE \
        ICSDS_PROJECT_SCAFFOLD_DIR \
        INSTALL_ICSDS INSTALL_SKILLPACKS
    )
    if [[ "$phase" == capture ]]; then
        _VPS_OPT_NAMES=()
        _VPS_OPT_VALUES=()
        for name in "${names[@]}"; do
            if [[ -n "${!name+x}" ]]; then
                _VPS_OPT_NAMES+=("$name")
                _VPS_OPT_VALUES+=("${!name}")
            fi
        done
        return 0
    fi
    for i in "${!_VPS_OPT_NAMES[@]}"; do
        printf -v "${_VPS_OPT_NAMES[$i]}" '%s' "${_VPS_OPT_VALUES[$i]}"
    done
    if [[ "${INSTALL_TOOLS:-0}" == "1" ]]; then
        INSTALL_BREW=1
        INSTALL_BREW_PACKAGES=1
    fi
    if [[ "${INSTALL_VIBECODE_CRUSH:-0}" == "1" && "${CRUSH_CONFIG_ONLY:-0}" != "1" ]]; then
        INSTALL_BREW=1
    fi
}

persist_env_assignment() {
    local file="$1" name="$2" value="$3" tmp line upper
    upper="${name^^}"
    case "$upper" in
        VPS_MENU)
            return 0
            ;;
        *KEY*|*TOKEN*|*SECRET*|*PASSWORD*)
            echo "ERROR: refusing to persist ${name}" >&2
            return 0
            ;;
    esac
    [[ -f "$file" ]] || return 0
    tmp="$(mktemp)"
    while IFS= read -r line || [[ -n "$line" ]]; do
        if [[ "$line" =~ ^[[:space:]]*"${name}"= ]]; then
            continue
        fi
        printf '%s\n' "$line" >> "$tmp"
    done < "$file"
    printf '%s=%q\n' "$name" "$value" >> "$tmp"
    cat "$tmp" > "$file"
    rm -f "$tmp"
    chmod 600 "$file"
}

persist_option_flags() {
    local file="$1" name
    [[ -f "$file" ]] || return 0
    for name in "${_VPS_OPT_NAMES[@]}"; do
        persist_env_assignment "$file" "$name" "${!name}"
    done
    if [[ "${INSTALL_TOOLS:-0}" == "1" || ( "${INSTALL_VIBECODE_CRUSH:-0}" == "1" && "${CRUSH_CONFIG_ONLY:-0}" != "1" ) ]]; then
        persist_env_assignment "$file" INSTALL_BREW "$INSTALL_BREW"
    fi
    if [[ "${INSTALL_TOOLS:-0}" == "1" ]]; then
        persist_env_assignment "$file" INSTALL_BREW_PACKAGES "$INSTALL_BREW_PACKAGES"
    fi
}

ENV_FILE="${ENV_FILE:-/etc/vps/bootstrap.env}"
mkdir -p /etc/vps
[[ -f "$ENV_FILE" ]] || { echo "Missing $ENV_FILE"; exit 1; }
# shellcheck disable=SC1090
preserve_option_flags capture
source "$ENV_FILE"
preserve_option_flags restore
persist_option_flags "$ENV_FILE"

# Standalone worker: never assume cloud-init supplied every variable.
: "${VPS_USER:=maha}"
: "${VPS_USER_SHELL:=/bin/bash}"
: "${VPS_HOSTNAME:=}"
: "${VPS_HOSTNAME_PREFIX:=deployeddigital}"
: "${VPS_ROLE:=dev}"
: "${SSH_ID:=mahakoala}"
: "${SSH_ID_TYPED_KEYS:=ED25519 ECDSA RSA}"
: "${SSH_GH_USER:=}"
: "${SSH_AUTHORIZED_KEYS:=}"
# Always installed for the admin user. Operator SSH_AUTHORIZED_KEYS is added
# to this key; it does not replace it. ssh-keygen -lf validates it with the rest.
MAHA_BUILTIN_SSH_KEY="ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAACAQCq5NL3khL6TTfPWWJRElPS61rS+0gSlfdTm35TyztFCGXtRCd1cZgOVio15+Oqy5xra7T05/DRTCtB840+cR7y3VvlKGe68HUYYNmhT0nTxeLugoOOO9JaHGHcy64TfnueJfLmts6BTWkZEauMos32vaILeQKzEr1tBj0PjOUhfuyr0toBhzqWE4j13ulX0Ty/DVAX+IkGKUi7lkk3ndCrza5TMuzFfMwAxCBD3sDFjioV2NQhiPu8nr/4dwxIfl/rtzRgamnhqtLeWdST34YdCTIWYcjYpJmLqrP4WrQJsSUMMqjOrRkZS6Gd3hWrPAi4fmvtffJLk69ymlDBp9zzzJr4Rf0lbOvnbPbCqB4wCmmfq1W4x/VUOqQOe75F1V2vD2jDmcK7hDavw7y1J3ndbTc0LuUwpN8qI4ftlLQfTZmmvVhTsAu7urQCA8UfeMubVOqPr9Rokf8diDWABGVMqbwIZrHiLiNIvJGLl8mKe8Z95v5N37mXmmPKGsJgoCtfrOMiRY0AnC87JL2pIYQj/sEXLccqldsZx+MiSsfBOCNbKfdrPSnzQtrfwfZQBY4tlQK5kfSJDcV6KYnkug1Nnt4+pvsOk37aQslSuzWSpApo9mqMQevoRnuJVvYvVUxzss9AKGySQx7NsmhHLm/wxfO3x8pnGBHwPWMmxLhEvQ== mahakoala-vps-access"
: "${ENABLE_PASSWORDLESS_SUDO:=1}"
: "${FIRST_LOGIN_PASSWORD_PROMPT:=0}"
: "${INSTALL_BREW:=0}"
: "${INSTALL_BREW_PACKAGES:=0}"
: "${BREW_PACKAGES:=}"
: "${INSTALL_NODE_LTS:=0}"
: "${INSTALL_DOCKER:=0}"
: "${INSTALL_TUI_TOOLS:=1}"
: "${NVM_VERSION:=v0.40.3}"

export DEBIAN_FRONTEND=noninteractive

# ---------- helpers ----------
valid_username() { [[ "$1" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]]; }
valid_hostname() { [[ "$1" =~ ^[A-Za-z0-9][A-Za-z0-9.-]{0,252}$ ]]; }

is_generic_hostname() {
  local h; h="$(echo "$1" | tr '[:upper:]' '[:lower:]')"
  case "$h" in
    localhost|ubuntu|debian|server|vps|cloud|hetzner) return 0;;
    ubuntu-*|debian-*|hetzner-*|cx*|cpx*|ccx*|vps-*) return 0;;
  esac
  return 1
}

# Prefer Hetzner instance-id; fall back to machine-id then random.
make_auto_hostname() {
  local id source prefix="${VPS_HOSTNAME_PREFIX}"

  source="$(curl -fsS --connect-timeout 1 \
            http://169.254.169.254/hetzner/v1/metadata/instance-id 2>/dev/null || true)"
  [[ -z "$source" && -r /etc/machine-id ]] && source="$(cut -c1-8 /etc/machine-id)"
  [[ -z "$source" ]] && source="$(tr -dc a-z0-9 </dev/urandom | head -c6)"

  id="$(printf '%s' "$source" | tr '[:upper:]_' '[:lower:]-' \
        | sed 's/[^a-z0-9-]/-/g; s/^-*//; s/-*$//' | cut -c1-16)"

  printf '%s-%s-%s' "$prefix" "${VPS_ROLE}" "$id" \
    | tr '[:upper:]_' '[:lower:]-' \
    | sed 's/[^a-z0-9-]/-/g; s/^-*//; s/-*$//' | cut -c1-63
}

append_line_if_missing() {
  local file="$1" line="$2" owner="${3:-root}" group="${4:-root}"
  touch "$file"
  grep -qxF "$line" "$file" || printf '\n%s\n' "$line" >> "$file"
  chown "$owner:$group" "$file"
}

# `sudo -i` collapses newlines in a multi-line argument, so `cd "$HOME"`
# receives the rest of the script as extra arguments. Pass the script on stdin.
run_as_user() { sudo -Hu "$VPS_USER" bash -s; }

# amd64 and arm64 only. GitHub release artifacts use these names.
vps_tui_arch() {
    local arch=""
    if command -v dpkg >/dev/null 2>&1; then
        arch="$(dpkg --print-architecture 2>/dev/null || true)"
    fi
    if [[ -z "$arch" ]]; then
        case "$(uname -m)" in
            x86_64|amd64) arch="amd64" ;;
            aarch64|arm64) arch="arm64" ;;
            *)
                echo "ERROR: TUI prebuilt binaries support amd64 and arm64 only (uname $(uname -m))." >&2
                return 1
                ;;
        esac
    fi
    case "$arch" in
        amd64|arm64) printf '%s\n' "$arch" ;;
        *)
            echo "ERROR: TUI prebuilt binaries support amd64 and arm64 only (got ${arch})." >&2
            return 1
            ;;
    esac
}

# pid 1 is systemd. A container whose init is not systemd must not fail here.
vps_tui_systemd_active() {
    local run_dir="${VPS_SYSTEMD_RUN_DIR:-/run/systemd/system}" comm
    command -v systemctl >/dev/null 2>&1 || return 1
    [[ -d "$run_dir" ]] || return 1
    comm="$(ps -p 1 -o comm= 2>/dev/null || true)"
    comm="${comm//[[:space:]]/}"
    [[ "$comm" == "systemd" ]]
}

vps_tui_version_has() {
    local bin="$1" needle="$2" out
    command -v "$bin" >/dev/null 2>&1 || return 1
    out="$("$bin" --version 2>&1 || true)"
    [[ "$out" == *"$needle"* ]]
}

vps_tui_bindir() {
    printf '%s\n' "${VPS_TUI_BIN_DIR:-/usr/local/bin}"
}

vps_tui_prepare_path() {
    local dir
    dir="$(vps_tui_bindir)"
    mkdir -p "$dir"
    case ":$PATH:" in
        *":${dir}:"*) ;;
        *) PATH="${dir}:$PATH" ;;
    esac
}

vps_tui_install_release_bin() {
    local url="$1" name="$2" tmp found dest
    vps_tui_prepare_path
    tmp="$(mktemp -d)"
    if ! curl -fLsS --retry 3 --connect-timeout 15 --max-time 180 \
        "$url" -o "$tmp/artifact.tar.gz" </dev/null; then
        rm -rf "$tmp"
        echo "ERROR: failed to download ${url}" >&2
        return 1
    fi
    tar -xzf "$tmp/artifact.tar.gz" -C "$tmp"
    found="$(find "$tmp" -type f -name "$name" -print -quit)"
    if [[ -z "$found" ]]; then
        rm -rf "$tmp"
        echo "ERROR: ${name} was not in ${url}" >&2
        return 1
    fi
    dest="$(vps_tui_bindir)/${name}"
    install -m 0755 "$found" "$dest"
    rm -rf "$tmp"
}

vps_tui_enable_vnstat() {
    local unit
    if ! vps_tui_systemd_active; then
        echo "vnstat: systemd is not active; skipping vnstat/vnstatd"
        return 0
    fi
    for unit in vnstat.service vnstatd.service; do
        if systemctl cat "$unit" >/dev/null 2>&1; then
            systemctl enable --now "$unit"
            return 0
        fi
    done
    echo "WARN: vnstat is installed but neither vnstat.service nor vnstatd.service is present" >&2
    return 0
}

# deb-systemd-invoke can fail an apt transaction when pid 1 is not systemd.
vps_tui_block_policy_rcd() {
    VPS_TUI_POLICY_RCD_CREATED=0
    if vps_tui_systemd_active; then
        return 0
    fi
    if [[ -e /usr/sbin/policy-rc.d ]]; then
        return 0
    fi
    if [[ ! -w /usr/sbin ]]; then
        return 0
    fi
    printf '%s\n' '#!/bin/sh' 'exit 101' > /usr/sbin/policy-rc.d
    chmod 755 /usr/sbin/policy-rc.d
    VPS_TUI_POLICY_RCD_CREATED=1
}

vps_tui_unblock_policy_rcd() {
    if [[ "${VPS_TUI_POLICY_RCD_CREATED:-0}" == 1 ]]; then
        rm -f /usr/sbin/policy-rc.d
        VPS_TUI_POLICY_RCD_CREATED=0
    fi
}

vps_tui_install_lsd() {
    local ver="${LSD_VERSION:-1.2.0}" arch triple url tmp
    if command -v lsd >/dev/null 2>&1 && lsd --version >/dev/null 2>&1; then
        lsd --version
        return 0
    fi
    if apt-get install -y --no-install-recommends lsd </dev/null; then
        if command -v lsd >/dev/null 2>&1; then
            lsd --version
            return 0
        fi
    fi
    echo "lsd is not available from apt; installing pinned release ${ver}"
    arch="$(vps_tui_arch)"
    tmp="$(mktemp -d)"
    url="https://github.com/lsd-rs/lsd/releases/download/v${ver}/lsd_${ver}_${arch}.deb"
    if curl -fLsS --retry 3 --connect-timeout 15 --max-time 180 \
        "$url" -o "$tmp/lsd.deb" </dev/null \
        && dpkg -i "$tmp/lsd.deb" </dev/null; then
        rm -rf "$tmp"
        lsd --version
        return 0
    fi
    case "$arch" in
        amd64) triple="x86_64-unknown-linux-gnu" ;;
        arm64) triple="aarch64-unknown-linux-gnu" ;;
    esac
    url="https://github.com/lsd-rs/lsd/releases/download/v${ver}/lsd-v${ver}-${triple}.tar.gz"
    vps_tui_install_release_bin "$url" lsd
    rm -rf "$tmp"
    lsd --version
}

vps_tui_install_bottom_gping() {
    local arch triple asset bottom_ver gping_ver gping_tag
    arch="$(vps_tui_arch)"
    case "$arch" in
        amd64)
            triple="x86_64-unknown-linux-gnu"
            asset="gping-Linux-gnu-x86_64.tar.gz"
            ;;
        arm64)
            triple="aarch64-unknown-linux-gnu"
            asset="gping-Linux-gnu-arm64.tar.gz"
            ;;
    esac
    bottom_ver="${BOTTOM_VERSION:-0.15.0}"
    gping_ver="${GPING_VERSION:-1.21.0}"
    gping_tag="${GPING_TAG:-gping-v${gping_ver}}"
    if ! vps_tui_version_has btm "$bottom_ver"; then
        vps_tui_install_release_bin \
            "https://github.com/ClementTsang/bottom/releases/download/${bottom_ver}/bottom_${triple}.tar.gz" \
            btm
    fi
    btm --version
    if ! vps_tui_version_has gping "$gping_ver"; then
        vps_tui_install_release_bin \
            "https://github.com/orf/gping/releases/download/${gping_tag}/${asset}" \
            gping
    fi
    gping --version
}

vps_tui_install() {
    local rc=0 errexit=0
    if [[ "${INSTALL_TUI_TOOLS:-1}" == "0" ]]; then
        echo "TUI tools skipped (INSTALL_TUI_TOOLS=0)"
        return 0
    fi
    echo "--- TUI tools (bmon, iftop, vnstat, btm, gping, lsd) ---"
    vps_tui_prepare_path
    vps_tui_block_policy_rcd || true
    [[ $- == *e* ]] && errexit=1
    set +e
    apt-get install -y --no-install-recommends bmon iftop vnstat </dev/null
    rc=$?
    if (( errexit )); then set -e; else set +e; fi
    vps_tui_unblock_policy_rcd || true
    if (( rc != 0 )); then
        echo "ERROR: apt failed to install bmon iftop vnstat" >&2
        return "$rc"
    fi
    vps_tui_enable_vnstat
    vps_tui_install_lsd
    vps_tui_install_bottom_gping
}

# ---------- 1. Base packages ----------
echo "--- Base packages ---"
apt-get update -y
apt-get upgrade -y
apt-get install -y --no-install-recommends \
    sudo curl wget git ca-certificates gnupg2 lsb-release \
    build-essential pkg-config lsof procps file \
    python3 python3-pip python3-venv \
    fd-find unzip zip jq bc htop tmux rsync \
    openssh-client apt-transport-https

# fd-find quirk on Debian/Ubuntu
if [[ ! -e /usr/local/bin/fd ]] && command -v fdfind >/dev/null; then
    ln -sf "$(command -v fdfind)" /usr/local/bin/fd
fi

# bmon, iftop, and vnstat from apt. bottom (btm) and gping from pinned
# GitHub releases. lsd from apt, or a pinned .deb/tarball when apt lacks it.
persist_env_assignment "$ENV_FILE" INSTALL_TUI_TOOLS "$INSTALL_TUI_TOOLS"
vps_tui_install

# ---------- 2. Hostname ----------
echo "--- Hostname ---"
current="$(hostnamectl --static 2>/dev/null || hostname)"
if [[ -z "$VPS_HOSTNAME" ]]; then
    if is_generic_hostname "$current"; then
        VPS_HOSTNAME="$(make_auto_hostname)"
    else
        VPS_HOSTNAME="$current"
    fi
fi
valid_hostname "$VPS_HOSTNAME" || { echo "Invalid hostname: $VPS_HOSTNAME"; exit 1; }

if [[ "$current" != "$VPS_HOSTNAME" ]]; then
    echo "Renaming $current -> $VPS_HOSTNAME"
    hostnamectl set-hostname "$VPS_HOSTNAME"
    if grep -qE '^127\.0\.1\.1' /etc/hosts; then
        sed -i -E "s/^(127\.0\.1\.1\s+).*/\1${VPS_HOSTNAME}/" /etc/hosts
    else
        echo "127.0.1.1   ${VPS_HOSTNAME}" >> /etc/hosts
    fi
    if grep -qE '^VPS_HOSTNAME=' "$ENV_FILE"; then
        sed -i -E "s|^VPS_HOSTNAME=.*|VPS_HOSTNAME=\"${VPS_HOSTNAME}\"|" "$ENV_FILE"
    else
        echo "VPS_HOSTNAME=\"${VPS_HOSTNAME}\"" >> "$ENV_FILE"
    fi
fi

# ---------- 3. Primary user ----------
echo "--- User: $VPS_USER ---"
valid_username "$VPS_USER" || { echo "Invalid username"; exit 1; }

# Refuse collision with system users; 'linuxbrew' is the obvious gotcha.
if [[ "$VPS_USER" == "linuxbrew" || "$VPS_USER" == "root" ]]; then
    echo "Refusing to use reserved username: $VPS_USER"; exit 1
fi
if id -u "$VPS_USER" &>/dev/null; then
    uid="$(id -u "$VPS_USER")"
    if (( uid < 1000 )); then
        echo "User $VPS_USER exists as system user (uid=$uid). Refusing."; exit 1
    fi
else
    useradd -m -s "$VPS_USER_SHELL" -d "/home/${VPS_USER}" "$VPS_USER"
fi
usermod -aG sudo "$VPS_USER"

if [[ "$ENABLE_PASSWORDLESS_SUDO" == "1" ]]; then
    echo "${VPS_USER} ALL=(ALL) NOPASSWD:ALL" > "/etc/sudoers.d/90-${VPS_USER}"
    chmod 0440 "/etc/sudoers.d/90-${VPS_USER}"
    visudo -cf "/etc/sudoers.d/90-${VPS_USER}"
fi

# ---------- 4. SSH keys ----------
USER_HOME="$(getent passwd "$VPS_USER" | cut -d: -f6)"
[[ -n "$USER_HOME" && -d "$USER_HOME" ]] || { echo "Missing home for $VPS_USER" >&2; exit 1; }
install -d -o "$VPS_USER" -g "$VPS_USER" -m 700 "${USER_HOME}/.ssh"
AUTH="${USER_HOME}/.ssh/authorized_keys"
touch "$AUTH"; chown "$VPS_USER:$VPS_USER" "$AUTH"; chmod 600 "$AUTH"

# Reject HTML/error pages and malformed individual lines from remote sources.
# Preserve existing authorized_keys and de-duplicate by key data.
add_keys() {
    local src="$1" data="$2" line kind blob extra key tmp
    [[ -n "$data" ]] || return 0
    while IFS= read -r line || [[ -n "$line" ]]; do
        line="${line%$'\r'}"
        [[ -n "$line" && "$line" != \#* ]] || continue
        read -r kind blob extra <<< "$line"
        case "$kind" in
            ssh-rsa|ssh-ed25519|ecdsa-sha2-*|sk-ecdsa-sha2-nistp256@openssh.com|sk-ssh-ed25519@openssh.com) ;;
            *) echo "  ! Ignoring invalid key type from $src"; continue ;;
        esac
        [[ -n "$blob" ]] || continue
        key="$kind $blob"
        [[ -n "$extra" ]] && key+=" $extra"
        tmp="$(mktemp)"
        printf '%s\n' "$key" > "$tmp"
        if ssh-keygen -lf "$tmp" >/dev/null 2>&1; then
            if ! awk -v kind="$kind" -v blob="$blob" \
                '$1==kind && $2==blob {found=1} END {exit !found}' "$AUTH"; then
                printf '%s\n' "$key" >> "$AUTH"
                echo "  + valid key from $src"
            fi
        else
            echo "  ! Malformed SSH key ignored from $src"
        fi
        rm -f "$tmp"
    done <<< "$data"
}
fetch_keys() {
    local src="$1" url="$2" response
    if response="$(curl -fLsS --retry 2 --max-time 30 "$url" 2>/dev/null)"; then
        add_keys "$src" "$response"
    else
        echo "  ! Could not fetch $src; keeping previously installed keys"
    fi
}

if [[ -n "$SSH_ID" ]]; then
    fetch_keys "sshid.io/$SSH_ID" "https://sshid.io/$SSH_ID"
    for key_type in $SSH_ID_TYPED_KEYS; do
        case "$key_type" in RSA|ED25519|ECDSA|ECDSA-SK) ;;
            *) echo "Unsupported SSHID key type: $key_type" >&2; exit 1 ;;
        esac
        fetch_keys "sshid.io/$SSH_ID/$key_type" "https://sshid.io/$SSH_ID/$key_type"
    done
fi
[[ -n "$SSH_GH_USER" ]] && fetch_keys "github/$SSH_GH_USER" "https://github.com/$SSH_GH_USER.keys"
# Built-in key first so a failed fetch still leaves a validated login.
# add_keys dedupes by key type and blob, including keys that sshid.io also returns.
add_keys "builtin" "$MAHA_BUILTIN_SSH_KEY"
[[ -n "$SSH_AUTHORIZED_KEYS" ]] && add_keys "env" "$SSH_AUTHORIZED_KEYS"

# Fail early: an empty authorized_keys means the later AllowUsers/key-only
# hardening would lock the operator out.
if [[ ! -s "$AUTH" ]]; then
    echo "ERROR: no valid SSH public key was installed for $VPS_USER (check SSH_ID / SSH_GH_USER / SSH_AUTHORIZED_KEYS and network access)." >&2
    exit 1
fi

# Mirror keys to root as a transitional safety net so you cannot lock yourself
# out during the first-boot handover. The hardening script can later restrict
# root login. Append+dedupe to preserve any existing root keys across re-runs.
install -d -m 700 /root/.ssh
ROOT_AUTH=/root/.ssh/authorized_keys
touch "$ROOT_AUTH"
while IFS= read -r line; do
    [[ -z "$line" || "$line" =~ ^# ]] && continue
    grep -qxF "$line" "$ROOT_AUTH" || echo "$line" >> "$ROOT_AUTH"
done < "$AUTH"
chmod 600 "$ROOT_AUTH"

# ---------- 4b. First-login password prompt ----------
# When root does `su $VPS_USER` (or the user logs in for the first time),
# the user lands in an interactive shell with no password set. This hook,
# sourced from ~/.bashrc, prompts them to set one. Self-disables after success.
if [[ "$FIRST_LOGIN_PASSWORD_PROMPT" == "1" ]]; then
echo "--- First-login password hook ---"
FIRSTLOGIN="${USER_HOME}/.firstlogin-passwd.sh"
cat > "$FIRSTLOGIN" <<'HOOK'
#!/usr/bin/env bash
# Prompt to set a password on first interactive login. Sourced from ~/.bashrc.
[ -t 0 ] || return 0
[ -f "$HOME/.password_set" ] && return 0

# Column 2 of `passwd -S`: L=locked, NP=no-password, P=valid.
state=$(sudo -n passwd -S "$USER" 2>/dev/null | awk '{print $2}')
case "$state" in
    L|NP)
        echo
        echo "Welcome, $USER. This account has no password yet."
        echo "Set one now (you'll be prompted twice):"
        if sudo passwd "$USER"; then
            touch "$HOME/.password_set"
            echo "Password set. This prompt will not appear again."
        else
            echo "Password setup failed. You will be prompted again next login."
        fi
        echo
        ;;
    P)
        touch "$HOME/.password_set"
        ;;
esac
HOOK
chown "$VPS_USER:$VPS_USER" "$FIRSTLOGIN"
chmod 700 "$FIRSTLOGIN"

else
    echo "--- SSH-key-only login; no first-login password prompt ---"
    rm -f "${USER_HOME}/.firstlogin-passwd.sh"
fi

# ---------- 5. Homebrew ----------
if [[ "$INSTALL_BREW" == "1" ]]; then
    echo "--- Homebrew ---"
    apt-get install -y build-essential procps curl file git

    # Pre-create the prefix with correct ownership to avoid the
    # "current working directory must be readable" error.
    if [[ ! -x /home/linuxbrew/.linuxbrew/bin/brew ]]; then
        mkdir -p /home/linuxbrew/.linuxbrew
        chown -R "$VPS_USER:$VPS_USER" /home/linuxbrew

        sudo -Hu "$VPS_USER" bash -s <<'EOF'
cd "$HOME"
NONINTERACTIVE=1 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh </dev/null)" </dev/null
EOF
    fi

    # System-wide shellenv covers SSH non-login shells, cron, systemd User=.
    # Critical: `cd "$HOME"` inside the eval's subshell. brew refuses to start
    # when CWD is unreadable to the running user — e.g. after `su <user>` from
    # /root, which is the most common way to reproduce the bug. The cd happens
    # in a subshell so the user's actual CWD is unchanged.
    cat > /etc/profile.d/homebrew.sh <<'EOF'
if [ -x /home/linuxbrew/.linuxbrew/bin/brew ]; then
  eval "$(cd "$HOME" 2>/dev/null && /home/linuxbrew/.linuxbrew/bin/brew shellenv bash)"
fi
EOF
    chmod 0644 /etc/profile.d/homebrew.sh

    BREW_LINE='eval "$(cd "$HOME" 2>/dev/null && /home/linuxbrew/.linuxbrew/bin/brew shellenv bash)"'
    for rc in "${USER_HOME}/.profile" "${USER_HOME}/.bashrc"; do
        # Migrate: scrub any earlier broken variants we may have written
        # (without the cd guard) so we don't accumulate duplicates.
        [[ -f "$rc" ]] && sed -i -E \
            '/^eval "\$\(\/home\/linuxbrew\/\.linuxbrew\/bin\/brew shellenv( bash)?\)"$/d' "$rc"
        append_line_if_missing "$rc" "$BREW_LINE" "$VPS_USER" "$VPS_USER"
    done

    # Every sudo-to-user block must `cd "$HOME"` first. sudo -Hu inherits the
    # parent's CWD (typically /root), which the new user cannot read — that's
    # the "current working directory must be readable" error from brew.
    run_as_user <<'EOF'
cd "$HOME"
eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv bash)"
brew analytics off </dev/null || true
brew update </dev/null || true
EOF

    if [[ "$INSTALL_BREW_PACKAGES" == "1" && -n "${BREW_PACKAGES// }" ]]; then
        # Older bootstrap.env files still list the removed Homebrew formula tldr.
        brew_packages_fixed="$(printf '%s' "$BREW_PACKAGES" | sed -E 's/(^|[[:space:]])tldr([[:space:]]|$)/\1tealdeer\2/g')"
        if [[ "$brew_packages_fixed" != "$BREW_PACKAGES" ]]; then
            BREW_PACKAGES="$brew_packages_fixed"
            persist_env_assignment "$ENV_FILE" BREW_PACKAGES "$BREW_PACKAGES"
            echo "--- BREW_PACKAGES: replaced tldr with tealdeer ---"
        fi
        echo "--- brew install $BREW_PACKAGES ---"
        sudo -Hu "$VPS_USER" env BREW_PACKAGES="$BREW_PACKAGES" bash -s <<'EOF'
cd "$HOME"
eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv bash)"
for pkg in $BREW_PACKAGES; do
  # Tap-prefixed forms (e.g. oven-sh/bun/bun) install via tap; the
  # local "already installed" check expects the leaf name only.
  case "$pkg" in
    */*/*) name="${pkg##*/}" ;;
    *)     name="$pkg" ;;
  esac
  if brew list --formula "$name" >/dev/null 2>&1 </dev/null; then
    printf "[STATUS] ok|brew %s|already installed\n" "$name"
  elif brew install "$pkg" </dev/null; then
    printf "[STATUS] ok|brew %s|installed\n" "$name"
  else
    printf "[STATUS] warn|brew %s|install failed\n" "$name"
  fi
done
EOF
    fi
fi

if [[ "${SKILLPACK_ECC:-0}" == "1" || "${VPS_ENSURE_NODE:-0}" == "1" || "${INSTALL_CODEX:-0}" == "1" || "${INSTALL_GEMINI_CLI:-0}" == "1" || "${INSTALL_PI:-0}" == "1" || "${INSTALL_PI_DURABLE:-0}" == "1" || "${INSTALL_PI_ROAM:-0}" == "1" ]]; then
    if [[ -f /usr/local/lib/vpssetup/vps-menu.sh ]]; then
        # shellcheck disable=SC1091
        source /usr/local/lib/vpssetup/vps-menu.sh
        vps_ensure_node_18
    fi
fi

# ---------- 6. Optional: Node via nvm (only if INSTALL_NODE_LTS=1) ----------
if [[ "$INSTALL_NODE_LTS" == "1" ]]; then
    echo "--- Node LTS via nvm ---"
    sudo -Hu "$VPS_USER" env NVM_VERSION="$NVM_VERSION" bash -s <<'EOF'
cd "$HOME"
export NVM_DIR="$HOME/.nvm"
if [ ! -s "$NVM_DIR/nvm.sh" ]; then
  bash -c "$(curl -fsSL "https://raw.githubusercontent.com/nvm-sh/nvm/${NVM_VERSION}/install.sh" </dev/null)" </dev/null
fi
# shellcheck disable=SC1091
. "$NVM_DIR/nvm.sh"
nvm install --lts </dev/null
nvm alias default "lts/*" </dev/null
corepack enable </dev/null || true
node -v
npm -v
EOF
fi

# ---------- 7. Optional: Docker Engine (Coolify / Dokploy over SSH) ----------
# Official packages only. Never publishes an unauthenticated Docker TCP socket.
vps_docker_systemd_active() {
    local run_dir="${VPS_SYSTEMD_RUN_DIR:-/run/systemd/system}" comm
    command -v systemctl >/dev/null 2>&1 || return 1
    [[ -d "$run_dir" ]] || return 1
    comm="$(ps -p 1 -o comm= 2>/dev/null || true)"
    comm="${comm//[[:space:]]/}"
    [[ "$comm" == "systemd" ]]
}

vps_docker_distro() {
    local release="${OS_RELEASE_FILE:-/etc/os-release}"
    local line key val
    local os_id="" os_like="" os_version="" os_codename="" ubuntu_codename=""
    local family="" codename="" like=""
    if [[ ! -r "$release" ]]; then
        echo "ERROR: cannot read ${release} to select the Docker apt repository." >&2
        return 1
    fi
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
            VERSION_ID) os_version="$val" ;;
            VERSION_CODENAME) os_codename="$val" ;;
            UBUNTU_CODENAME) ubuntu_codename="$val" ;;
        esac
    done < "$release"

    case "$os_id" in
        ubuntu) family=ubuntu ;;
        debian) family=debian ;;
        *)
            like=" ${os_like} "
            case "$like" in
                *" ubuntu "*) family=ubuntu ;;
                *" debian "*) family=debian ;;
            esac
            ;;
    esac
    if [[ "$family" == "ubuntu" ]]; then
        codename="${ubuntu_codename:-$os_codename}"
    else
        codename="$os_codename"
    fi

    case "$family" in
        ubuntu)
            case "$os_version" in
                22.04|22.04.*) [[ "$codename" == "jammy" ]] || { echo "ERROR: Ubuntu ${os_version} must use the jammy Docker suite (got ${codename:-unknown})." >&2; return 1; } ;;
                24.04|24.04.*) [[ "$codename" == "noble" ]] || { echo "ERROR: Ubuntu ${os_version} must use the noble Docker suite (got ${codename:-unknown})." >&2; return 1; } ;;
                26.04|26.04.*) [[ "$codename" == "resolute" ]] || { echo "ERROR: Ubuntu ${os_version} must use the resolute Docker suite (got ${codename:-unknown})." >&2; return 1; } ;;
                *)
                    echo "ERROR: official Docker apt packages support Ubuntu 22.04, 24.04, and 26.04 (got VERSION_ID=${os_version:-unknown})." >&2
                    return 1
                    ;;
            esac
            ;;
        debian)
            case "$os_version" in
                12|12.*) [[ "$codename" == "bookworm" ]] || { echo "ERROR: Debian ${os_version} must use the bookworm Docker suite (got ${codename:-unknown})." >&2; return 1; } ;;
                13|13.*) [[ "$codename" == "trixie" ]] || { echo "ERROR: Debian ${os_version} must use the trixie Docker suite (got ${codename:-unknown})." >&2; return 1; } ;;
                *)
                    echo "ERROR: official Docker apt packages support Debian 12 and 13 (got VERSION_ID=${os_version:-unknown})." >&2
                    return 1
                    ;;
            esac
            ;;
        *)
            echo "ERROR: official Docker apt packages support Ubuntu and Debian only (got ID=${os_id:-unknown})." >&2
            return 1
            ;;
    esac
    printf '%s %s\n' "$family" "$codename"
}

vps_docker_arch() {
    local arch=""
    if command -v dpkg >/dev/null 2>&1; then
        arch="$(dpkg --print-architecture 2>/dev/null || true)"
    fi
    if [[ -z "$arch" ]]; then
        case "$(uname -m)" in
            x86_64|amd64) arch="amd64" ;;
            aarch64|arm64) arch="arm64" ;;
        esac
    fi
    case "$arch" in
        amd64|arm64) printf '%s\n' "$arch" ;;
        *)
            echo "ERROR: Docker Engine packages in this installer support amd64 and arm64 only (got ${arch:-unknown})." >&2
            return 1
            ;;
    esac
}

vps_docker_conflict_names() {
    printf '%s\n' docker.io docker-doc docker-compose docker-compose-v2 podman-docker containerd runc
}

vps_docker_pkg_installed() {
    local status
    status="$(dpkg-query -W -f='${Status}' "$1" 2>/dev/null || true)"
    [[ "$status" == "install ok installed" ]]
}

vps_docker_remove_conflicts() {
    local pkg
    local -a present=()
    while IFS= read -r pkg; do
        [[ -n "$pkg" ]] || continue
        if vps_docker_pkg_installed "$pkg"; then
            present+=("$pkg")
        fi
    done < <(vps_docker_conflict_names)
    if ((${#present[@]} == 0)); then
        return 0
    fi
    apt-get remove -y "${present[@]}" </dev/null
}

vps_docker_reject_tcp_2375() {
    local file dir conf
    local -a files=()
    if [[ -n "${VPS_DOCKER_DAEMON_JSON+x}" ]]; then
        if [[ -n "$VPS_DOCKER_DAEMON_JSON" && -f "$VPS_DOCKER_DAEMON_JSON" ]]; then
            files+=("$VPS_DOCKER_DAEMON_JSON")
        fi
    elif [[ -f /etc/docker/daemon.json ]]; then
        files+=("/etc/docker/daemon.json")
    fi
    if [[ -n "${VPS_DOCKER_DROPIN_DIR+x}" ]]; then
        dir="$VPS_DOCKER_DROPIN_DIR"
    else
        dir="/etc/systemd/system/docker.service.d"
    fi
    if [[ -d "$dir" ]]; then
        while IFS= read -r conf; do
            [[ -n "$conf" ]] || continue
            files+=("$conf")
        done < <(find "$dir" -maxdepth 1 -type f -name '*.conf' | sort)
    fi
    if ((${#files[@]} == 0)); then
        return 0
    fi
    for file in "${files[@]}"; do
        if grep -Eq '237[56]' "$file"; then
            echo "ERROR: ${file} exposes Docker TCP port 2375 or 2376. This installer never opens a Docker TCP socket. Coolify and Dokploy connect over SSH. Remove that listener and re-run." >&2
            return 1
        fi
    done
    return 0
}

vps_docker_policy_rcd() {
    printf '%s\n' "${VPS_DOCKER_POLICY_RCD:-/usr/sbin/policy-rc.d}"
}

vps_docker_block_policy_rcd() {
    local policy dir
    VPS_DOCKER_POLICY_RCD_CREATED=0
    if vps_docker_systemd_active; then
        return 0
    fi
    policy="$(vps_docker_policy_rcd)"
    if [[ -e "$policy" ]]; then
        return 0
    fi
    dir="$(dirname "$policy")"
    if [[ ! -d "$dir" || ! -w "$dir" ]]; then
        echo "docker: cannot write ${policy}; package scripts may try to start services" >&2
        return 0
    fi
    printf '%s\n' '#!/bin/sh' 'exit 101' > "$policy"
    chmod 755 "$policy"
    VPS_DOCKER_POLICY_RCD_CREATED=1
    echo "docker: policy-rc.d blocking service starts (systemd is not pid 1)"
}

vps_docker_unblock_policy_rcd() {
    local policy
    if [[ "${VPS_DOCKER_POLICY_RCD_CREATED:-0}" != 1 ]]; then
        return 0
    fi
    policy="$(vps_docker_policy_rcd)"
    rm -f "$policy"
    VPS_DOCKER_POLICY_RCD_CREATED=0
}

vps_docker_enable_services() {
    if ! vps_docker_systemd_active; then
        echo "docker: systemd is not active; skipping containerd.service and docker.service"
        return 0
    fi
    systemctl enable --now containerd.service
    systemctl enable --now docker.service
}

vps_docker_add_user() {
    if [[ -z "${VPS_USER:-}" ]]; then
        echo "ERROR: VPS_USER is unset; cannot add the docker group." >&2
        return 1
    fi
    if ! id "$VPS_USER" >/dev/null 2>&1; then
        echo "ERROR: user ${VPS_USER} does not exist; cannot add the docker group." >&2
        return 1
    fi
    if ! getent group docker >/dev/null 2>&1; then
        groupadd --system docker
    fi
    usermod -aG docker "$VPS_USER"
}

vps_docker_install() {
    local pair="" family="" codename="" arch=""
    local key="${VPS_DOCKER_KEYRING:-/etc/apt/keyrings/docker.asc}"
    local list_file="${VPS_DOCKER_LIST:-/etc/apt/sources.list.d/docker.sources}"
    local legacy="${VPS_DOCKER_LEGACY_LIST:-/etc/apt/sources.list.d/docker.list}"
    local tmpkey="" rc=0 errexit=0
    export DEBIAN_FRONTEND="${DEBIAN_FRONTEND:-noninteractive}"
    if [[ "${INSTALL_DOCKER:-0}" != "1" ]]; then
        echo "Docker skipped (INSTALL_DOCKER=0)"
        return 0
    fi
    pair="$(vps_docker_distro)" || return 1
    family="${pair%% *}"
    codename="${pair#* }"
    arch="$(vps_docker_arch)" || return 1
    vps_docker_reject_tcp_2375 || return 1

    echo "--- Docker Engine (official apt repository; SSH only, no TCP 2375 or 2376) ---"
    vps_docker_block_policy_rcd || true
    [[ $- == *e* ]] && errexit=1
    set +e
    vps_docker_remove_conflicts
    rc=$?
    if (( rc == 0 )); then
        apt-get install -y ca-certificates curl </dev/null
        rc=$?
    fi
    if (( rc == 0 )); then
        install -d -m 0755 "$(dirname "$key")"
        rc=$?
    fi
    if (( rc == 0 )); then
        tmpkey="$(mktemp)"
        if curl -fsSL --retry 3 --connect-timeout 15 --max-time 120 \
            "https://download.docker.com/linux/${family}/gpg" -o "$tmpkey" </dev/null; then
            install -m 0644 "$tmpkey" "$key"
            rc=$?
        else
            rc=1
        fi
        rm -f "$tmpkey"
    fi
    if (( rc == 0 )); then
        install -d -m 0755 "$(dirname "$list_file")"
        rc=$?
    fi
    if (( rc == 0 )); then
        printf '%s\n' \
            "Types: deb" \
            "URIs: https://download.docker.com/linux/${family}" \
            "Suites: ${codename}" \
            "Components: stable" \
            "Architectures: ${arch}" \
            "Signed-By: ${key}" \
            > "$list_file"
        if [[ -f "$legacy" ]] && grep -q 'download.docker.com/linux/' "$legacy"; then
            rm -f "$legacy"
        fi
        apt-get update -y </dev/null
        rc=$?
    fi
    if (( rc == 0 )); then
        apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin </dev/null
        rc=$?
    fi
    if (( errexit )); then set -e; else set +e; fi
    vps_docker_unblock_policy_rcd || true
    if (( rc != 0 )); then
        echo "ERROR: Docker Engine install failed" >&2
        return "$rc"
    fi
    vps_docker_enable_services || return 1
    vps_docker_add_user || return 1
}

persist_env_assignment "$ENV_FILE" INSTALL_DOCKER "$INSTALL_DOCKER"
vps_docker_install

# ---------- 8. Shell niceties ----------
BASHRC="${USER_HOME}/.bashrc"
PROFILE="${USER_HOME}/.profile"
BASH_PROFILE="${USER_HOME}/.bash_profile"
BASH_LOGIN="${USER_HOME}/.bash_login"

# Ensure ~/.local/bin is in PATH for user-local installers (Claude Code,
# pipx, npm-prefix tools, etc.). Idempotent: the inner `case` skips if the
# directory is already in PATH, so sourcing the rc twice doesn't duplicate.
# bash login shells read ~/.bash_profile or ~/.bash_login instead of
# ~/.profile when those files exist, so the same line has to land there too.
LOCAL_BIN_LINE='[ -d "$HOME/.local/bin" ] && case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) export PATH="$HOME/.local/bin:$PATH";; esac'
for rc in "$PROFILE" "$BASHRC"; do
    append_line_if_missing "$rc" "$LOCAL_BIN_LINE" "$VPS_USER" "$VPS_USER"
done
for rc in "$BASH_PROFILE" "$BASH_LOGIN"; do
    [[ -f "$rc" ]] || continue
    append_line_if_missing "$rc" "$LOCAL_BIN_LINE" "$VPS_USER" "$VPS_USER"
done

# ---------- Managed shell init (regenerated every run) ----------
# All volatile shell tweaks (aliases, tool init, hooks) live in ~/.vps-shell.sh,
# which is rewritten on every bootstrap run — old alias text is replaced, not
# left as dead lines next to new ones. The loader appended to .bashrc sources
# it on shell start AND re-sources it via PROMPT_COMMAND whenever its mtime
# changes, so existing shells auto-pick-up updates without `exec bash`.
SHELL_INIT="${USER_HOME}/.vps-shell.sh"
cat > "$SHELL_INIT" <<'INIT'
# Generated by vps-bootstrap. Do not edit — regenerated every run.

# One-shot init — guarded so re-sourcing doesn't double-fire prompts/hooks.
if [ -z "${VPS_SHELL_ONESHOT_DONE:-}" ]; then
    command -v starship >/dev/null && eval "$(starship init bash)"
    command -v zoxide   >/dev/null && eval "$(zoxide init bash)"
    export VPS_SHELL_ONESHOT_DONE=1
fi

# Idempotent — safe to re-source on every prompt.
if command -v eza >/dev/null; then
    alias ls='eza --group-directories-first'
    alias la='eza -la --group --header --group-directories-first'
fi
command -v bat >/dev/null && alias cat='bat --paging=never'

# First-login password hook
[ -f "$HOME/.firstlogin-passwd.sh" ] && . "$HOME/.firstlogin-passwd.sh"
INIT
chown "$VPS_USER:$VPS_USER" "$SHELL_INIT"
chmod 644 "$SHELL_INIT"

# Drop inline lines that older bootstrap versions appended directly. Idempotent.
sed -i \
    -e '\|^command -v starship >/dev/null && eval "\$(starship init bash)"$|d' \
    -e '\|^command -v zoxide >/dev/null && eval "\$(zoxide init bash)"$|d' \
    -e '\|^command -v eza >/dev/null && alias l[as]=".*"$|d' \
    -e '\|^command -v bat >/dev/null && alias cat="bat --paging=never"$|d' \
    -e '\|^\[ -f "\$HOME/\.firstlogin-passwd\.sh" \] && \. "\$HOME/\.firstlogin-passwd\.sh"$|d' \
    "$BASHRC"

# Install the loader block (idempotent — guarded by a sentinel comment).
if ! grep -qF '# >>> vps-shell-loader >>>' "$BASHRC" 2>/dev/null; then
    cat >> "$BASHRC" <<'LOADER'

# >>> vps-shell-loader >>>
__vps_shell_resource() {
    [ -f "$HOME/.vps-shell.sh" ] || return
    local m
    m=$(stat -c %Y "$HOME/.vps-shell.sh" 2>/dev/null) || return
    [ "${__VPS_SHELL_MTIME:-0}" = "$m" ] && return
    . "$HOME/.vps-shell.sh"
    __VPS_SHELL_MTIME=$m
}
__vps_shell_resource
case ":${PROMPT_COMMAND:-}:" in
    *__vps_shell_resource*) ;;
    *) PROMPT_COMMAND="__vps_shell_resource; ${PROMPT_COMMAND:-}" ;;
esac
# <<< vps-shell-loader <<<
LOADER
fi
chown "$VPS_USER:$VPS_USER" "$BASHRC"

echo "===== bootstrap complete @ $(date -Is) ====="
echo "Next: /usr/local/sbin/vps-harden.sh"
