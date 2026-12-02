#!/usr/bin/env bash
# council-stack.sh — Aetherian Council layer on top of an ORIGINAL VPSsetup run.
#
# Order on a new server:
#   1. VPSsetup (unchanged): vps-init.sh with /etc/vps/bootstrap.env = common.env + <role>.env
#   2. this script:          sudo COUNCIL_ROLE=<role> /usr/local/sbin/council-stack.sh
#   3. council-lockdown.sh   after a second SSH session over Tailscale works
#
# Idempotent: every step checks before it changes anything. Reads /etc/vps/bootstrap.env.
# It never edits the original workers and never opens a public port.
set -Eeuo pipefail
[[ $EUID -eq 0 ]] || { echo "Must run as root" >&2; exit 1; }
ENV_FILE="${ENV_FILE:-/etc/vps/bootstrap.env}"
# shellcheck source=/dev/null
[[ -f "$ENV_FILE" ]] && source "$ENV_FILE"
: "${COUNCIL_ROLE:?set COUNCIL_ROLE (core|ops|data|hermes|sandbox|enclave)}"
: "${COUNCIL_PILOT_ALL_IN_ONE:=1}"
: "${COUNCIL_HARNESS_USERS:=}"
: "${COUNCIL_SEATS:=}"
: "${COUNCIL_ROOT:=/srv/council}"
: "${NODE_MAJOR:=22}"
LOG=/var/log/council-stack.log
exec > >(tee -a "$LOG") 2>&1
echo "===== council-stack ($COUNCIL_ROLE) @ $(date -Is) ====="
export DEBIAN_FRONTEND=noninteractive
_st() { printf '[STATUS] %s|%s|%s\n' "$1" "$2" "${3:-}"; }

apt_repo() { # name keyurl keyring "deb line"
    local name="$1" keyurl="$2" keyring="/etc/apt/keyrings/$3" line="$4"
    install -d -m 755 /etc/apt/keyrings
    if [[ ! -s "$keyring" ]]; then
        curl -fsSL --retry 3 "$keyurl" | gpg --dearmor -o "$keyring"
        chmod 644 "$keyring"
    fi
    echo "$line" > "/etc/apt/sources.list.d/$name.list"
}

# ---------- 1. Base packages ----------
apt-get update -qq
apt-get install -y -qq ca-certificates curl gnupg jq git restic postgresql-client unzip >/dev/null
_st ok base "jq git restic psql-client"
CODENAME="$(. /etc/os-release && echo "$VERSION_CODENAME")"
ARCH="$(dpkg --print-architecture)"

# ---------- 2. Docker CE (signed apt repo), userns-remap, log limits ----------
if [[ "$COUNCIL_ROLE" != "ops" || "${COUNCIL_OPS_DOCKER:-1}" == "1" ]]; then
    apt_repo docker https://download.docker.com/linux/ubuntu/gpg docker.gpg \
        "deb [arch=$ARCH signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu $CODENAME stable"
    apt-get update -qq
    apt-get install -y -qq docker-ce docker-ce-cli containerd.io docker-compose-plugin >/dev/null
    install -d -m 755 /etc/docker
    if [[ ! -f /etc/docker/daemon.json ]]; then
        cat > /etc/docker/daemon.json <<'JSON'
{
  "userns-remap": "default",
  "no-new-privileges": true,
  "live-restore": true,
  "log-driver": "json-file",
  "log-opts": { "max-size": "20m", "max-file": "5" }
}
JSON
        systemctl restart docker
    fi
    systemctl enable --now docker >/dev/null
    # The admin user uses sudo; membership of the docker group is root-equivalent, so remove it if present.
    if id -nG "${VPS_USER:-maha}" 2>/dev/null | grep -qw docker; then
        gpasswd -d "${VPS_USER:-maha}" docker >/dev/null || true
        _st warn docker "removed ${VPS_USER:-maha} from docker group (use sudo docker)"
    fi
    _st ok docker "docker-ce with userns-remap"
fi

# ---------- 3. Bitwarden Secrets Manager CLI (bws); secrets are pulled at runtime, never written to git ----------
# Mo uses Bitwarden. Each server gets its own machine account with read access to one project only.
# Pin the release and its SHA-256 from https://github.com/bitwarden/sdk-sm/releases (asset bws-<arch>-unknown-linux-gnu-<ver>.zip).
BWS_VERSION="${BWS_VERSION:-}"
BWS_SHA256="${BWS_SHA256:-}"
if command -v bws >/dev/null; then
    _st ok bws "$(bws --version 2>/dev/null)"
elif [[ -n "$BWS_VERSION" && -n "$BWS_SHA256" ]]; then
    case "$(uname -m)" in x86_64) BWS_ARCH=x86_64 ;; aarch64) BWS_ARCH=aarch64 ;; *) BWS_ARCH="" ;; esac
    tmp="$(mktemp -d)"
    url="https://github.com/bitwarden/sdk-sm/releases/download/bws-v${BWS_VERSION}/bws-${BWS_ARCH}-unknown-linux-gnu-${BWS_VERSION}.zip"
    apt-get install -y -qq unzip >/dev/null
    if curl -fLsS --retry 3 "$url" -o "$tmp/bws.zip" && echo "$BWS_SHA256  $tmp/bws.zip" | sha256sum -c --quiet -; then
        unzip -q "$tmp/bws.zip" -d "$tmp" && install -m 755 "$tmp/bws" /usr/local/bin/bws && _st ok bws "v$BWS_VERSION (checksum verified)"
    else
        _st warn bws "download or checksum failed; bws not installed"
    fi
    rm -rf "$tmp"
else
    _st warn bws "set BWS_VERSION and BWS_SHA256 in common.env to install the Bitwarden Secrets Manager CLI"
fi
install -d -m 700 /etc/council
# The machine-account token goes in /etc/council/bws.token (0600, root). Put it there by hand over SSH; never in cloud-init.

# ---------- 4. Directory layout ----------
install -d -m 755 "$COUNCIL_ROOT" "$COUNCIL_ROOT/compose" "$COUNCIL_ROOT/seats" "$COUNCIL_ROOT/backups"
install -d -m 700 "$COUNCIL_ROOT/secrets"
SRC_DIR="${COUNCIL_SRC_DIR:-/opt/vpssetup-council}"   # where this branch was checked out

# ---------- 5. Role-specific ----------
need_node() {
    if ! command -v node >/dev/null || [[ "$(node -v | cut -c2- | cut -d. -f1)" -lt "$NODE_MAJOR" ]]; then
        apt_repo nodesource https://deb.nodesource.com/gpgkey/nodesource-repo.gpg.key nodesource.gpg \
            "deb [signed-by=/etc/apt/keyrings/nodesource.gpg] https://deb.nodesource.com/node_${NODE_MAJOR}.x nodistro main"
        apt-get update -qq && apt-get install -y -qq nodejs >/dev/null
    fi
    _st ok node "$(node -v)"
}

make_harness_user() { # one Linux user per subscription plan; holds only its own login
    local u="$1"
    if ! id -u "$u" >/dev/null 2>&1; then
        useradd --create-home --shell /bin/bash --user-group "$u"
    fi
    chmod 700 "/home/$u"
    sudo -Hu "$u" bash -c 'mkdir -p ~/.npm-global && npm config set prefix ~/.npm-global >/dev/null && grep -q npm-global ~/.profile || echo "export PATH=\$HOME/.npm-global/bin:\$HOME/.local/bin:\$PATH" >> ~/.profile'
    local pkg=""
    case "$u" in
        h-claude)  pkg="@anthropic-ai/claude-code" ;;
        h-codex)   pkg="@openai/codex" ;;
        h-glm|h-minimax) pkg="opencode-ai" ;;
        h-kimi)    pkg="" ;;   # Kimi Code CLI: install per Kimi's docs (VERIFY package name), then `kimi login`
        h-agy)     pkg="" ;;   # Antigravity CLI (agy): install per antigravity.google/docs, sign in inside agy only
        h-grok)    pkg="" ;;   # Grok Build CLI: download install.sh, review, run as h-grok, sign in inside grok only (Premium+)
    esac
    if [[ -n "$pkg" ]]; then
        sudo -Hiu "$u" npm install -g "$pkg" >/dev/null 2>&1 && _st ok "$u" "$pkg" || _st warn "$u" "$pkg install failed"
    else
        _st warn "$u" "install CLI manually (see council/README.md)"
    fi
}

make_seat_dirs() { # seat workspace = the agent's cwd in Paperclip; rendered files are root-owned, read-only
    local s
    for s in $COUNCIL_SEATS; do
        install -d -m 750 "$COUNCIL_ROOT/seats/$s" "$COUNCIL_ROOT/seats/$s/work"
    done
    _st ok seats "$(wc -w <<<"$COUNCIL_SEATS") seat directories (run bin/render-seat-files.py next)"
}

install_compose() { # $1 = compose file name in council/compose
    install -m 644 "$SRC_DIR/council/compose/$1" "$COUNCIL_ROOT/compose/$1"
    if [[ ! -f "$COUNCIL_ROOT/compose/.env" ]]; then
        install -m 600 "$SRC_DIR/council/compose/env.example" "$COUNCIL_ROOT/compose/.env"
        _st warn compose "fill $COUNCIL_ROOT/compose/.env (bin/council-secrets.sh) before 'docker compose up'"
    fi
}

case "$COUNCIL_ROLE" in
    core)
        need_node
        for u in $COUNCIL_HARNESS_USERS; do make_harness_user "$u"; done
        id -u paperclip >/dev/null 2>&1 || useradd --system --create-home --home-dir /var/lib/paperclip --shell /usr/sbin/nologin paperclip
        install -m 644 "$SRC_DIR/council/systemd/paperclip.service" /etc/systemd/system/paperclip.service
        [[ -f /etc/default/paperclip ]] || install -m 600 "$SRC_DIR/council/systemd/paperclip.default" /etc/default/paperclip
        systemctl daemon-reload
        make_seat_dirs
        if [[ "$COUNCIL_PILOT_ALL_IN_ONE" == "1" ]]; then install_compose data.yml; fi
        _st warn paperclip "set PAPERCLIP_VERSION in /etc/default/paperclip (>= 2026.416.0), then: systemctl enable --now paperclip"
        ;;
    data)    install_compose data.yml ;;
    hermes)  make_seat_dirs; install_compose hermes.yml ;;
    ops)     install_compose ops.yml ;;
    sandbox) id -u runner >/dev/null 2>&1 || useradd --create-home --shell /bin/bash runner
             apt-get install -y -qq ffmpeg >/dev/null; _st ok sandbox "runner user, ffmpeg" ;;
    enclave) need_node; make_seat_dirs; install_compose data.yml
             _st warn enclave "API keys only; no consumer-plan logins on client-data servers" ;;
    *) echo "Unknown COUNCIL_ROLE=$COUNCIL_ROLE" >&2; exit 1 ;;
esac

# ---------- 6. Backups (restic, nightly) ----------
install -m 755 "$SRC_DIR/council/bin/council-backup.sh" /usr/local/sbin/council-backup.sh
if [[ ! -f /etc/systemd/system/council-backup.timer ]]; then
    install -m 644 "$SRC_DIR/council/systemd/council-backup.service" /etc/systemd/system/
    install -m 644 "$SRC_DIR/council/systemd/council-backup.timer" /etc/systemd/system/
    systemctl daemon-reload
    _st warn backup "set RESTIC_REPOSITORY/RESTIC_PASSWORD in /etc/default/council-backup, then: systemctl enable --now council-backup.timer"
fi

echo "Done. Next: fill secrets, start services, then run council-lockdown.sh after Tailscale SSH works."
