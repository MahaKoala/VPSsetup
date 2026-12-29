#!/usr/bin/env bash
# vps-dashboard.sh — OPTIONAL read-only Tailscale status dashboard.
# Off by default. Requires Tailscale HTTPS certificates and MagicDNS.
# Never prints or stores the plaintext dashboard password.
set -Eeuo pipefail
[[ "$EUID" -eq 0 ]] || { echo "ERROR: Run with sudo/root" >&2; exit 1; }

preserve_option_flags() {
    local phase="$1" name i
    local -a names=(
        INSTALL_BREW INSTALL_BREW_PACKAGES INSTALL_TOOLS INSTALL_VIBECODE_CRUSH
        STAGE_DEEPSEEK_SUPERAGENT INSTALL_TAILSCALE INSTALL_TUI_TOOLS INSTALL_NODE_LTS INSTALL_DOCKER
        INSTALL_DASHBOARD
        CRUSH_MCP_PROFILE CRUSH_LSP_PROFILE CRUSH_INSTALL_ROOT CRUSH_CONFIG_ONLY
        CRUSH_OVERWRITE_COMMANDS CRUSH_INSTALL_BIN CRUSH_SETUP_REF \
        SKILLPACK_MATTPOCOCK MATTPOCOCK_SKILLS_REF SKILLPACK_ECC ECC_PROFILE \
        SKILLPACK_AGENCY AGENCY_AGENTS_REF \
        SKILLPACK_WSHOBSON WSHOBSON_AGENTS_REF WSHOBSON_PLUGINS \
        SKILLPACK_DESIGN VPS_DESIGN_SKILLS \
        SKILLPACK_WORKFLOW_PLUS VPS_WORKFLOW_PLUS_SKILLS \
        SKILLPACK_MARKETING VPS_MARKETING_SKILLS \
        SKILLPACK_DOCS_CREATIVE VPS_DOCS_CREATIVE_SKILLS \
        SKILLPACK_DESIGN_MOTION VPS_DESIGN_MOTION_SKILLS \
        SKILLPACK_NATIVE_GUIDES VPS_NATIVE_GUIDES_SKILLS \
        SKILLPACK_AGENT_SKILLS SKILLPACK_SECURITY_AUDIT SKILLPACK_OBSIDIAN \
        SKILLPACK_EGM SKILLPACK_PSTACK SKILLPACK_SOURCE \
        ECC_REF ECC_CLAUDE_HOOKS VPS_MENU VPS_MENU_UI INSTALL_GEMINI_CLI \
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
}

ENV_FILE="${ENV_FILE:-/etc/vps/bootstrap.env}"
preserve_option_flags capture
if [[ -r "$ENV_FILE" ]]; then
  # shellcheck disable=SC1090
  source "$ENV_FILE"
fi
preserve_option_flags restore
# Direct invocation always installs. vps-init.sh is what gates on INSTALL_DASHBOARD.
: "${INSTALL_DASHBOARD:=1}"
: "${VPS_SETUP_REF:=main}"
: "${DASHBOARD_SETUP_REF:=$VPS_SETUP_REF}"
persist_env_assignment "$ENV_FILE" INSTALL_DASHBOARD 1

log=/var/log/vps-bootstrap.log
exec > >(tee -a "$log") 2>&1
status() { printf '[STATUS] %s|dashboard %s|%s\n' "$1" "$2" "${3:-}"; }

ASSET_FILES=(
  server.py collector.py index.html app.js details.html details.js copy.js
  login.html sources.html install.sh README.md RULEBOOK.md
  systemd/vps-dashboard.service
  systemd/vps-dashboard-collector.service
  systemd/vps-dashboard-collector.timer
)

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" 2>/dev/null && pwd || true)"
stage="$(mktemp -d)"
trap 'rc=$?; rm -rf "$stage" || true; exit "$rc"' EXIT

# Prefer a local checkout (dev / archive install). Otherwise fetch from GitHub.
local_assets=""
if [[ -n "$script_dir" && -f "$script_dir/vps-dashboard/install.sh" ]]; then
  local_assets="$script_dir/vps-dashboard"
elif [[ -f /usr/local/share/vpssetup/vps-dashboard/install.sh ]]; then
  local_assets=/usr/local/share/vpssetup/vps-dashboard
fi

if [[ -n "$local_assets" ]]; then
  status ok "assets" "using $local_assets"
  cp -a "$local_assets/." "$stage/"
else
  base="https://raw.githubusercontent.com/MahaKoala/VPSsetup/$DASHBOARD_SETUP_REF"
  echo "=== Optional dashboard worker (ref=$DASHBOARD_SETUP_REF) ==="
  for item in "${ASSET_FILES[@]}"; do
    target="$stage/$item"
    mkdir -p "$(dirname "$target")"
    curl -fsSL --retry 3 --connect-timeout 10 --max-time 120 \
      "$base/vps-dashboard/$item" -o "$target" </dev/null
    [[ -s "$target" ]] || { status fail "download" "$item empty"; exit 1; }
  done
  status ok "assets" "downloaded"
fi

bash -n "$stage/install.sh"
python3 -m py_compile "$stage/server.py" "$stage/collector.py"
status ok "syntax" "shell and Python checked"

# Password handling: never echo plaintext. Prefer stdin / existing env / prompt
# inside install.sh. Do not put DASHBOARD_PASSWORD on any command argv
# (sudo and env both expose argv in process listings).
echo "=== Installing dashboard into /opt/vps-dashboard ==="
bash "$stage/install.sh"

status ok "install" "dashboard active on 127.0.0.1:8088 behind Tailscale Serve"
echo "See /opt/vps-dashboard/README.md and README_Dashboard.md."
