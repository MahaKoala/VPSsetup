#!/usr/bin/env bash
# Optional research-only staging of DeepSeek Super-Agent prototype.
# This DOES NOT install/run the agent, install dependencies, or grant credentials.
set -Eeuo pipefail
[[ "$EUID" -eq 0 ]] || { echo "Run as root (sudo)" >&2; exit 1; }
preserve_option_flags() {
    local phase="$1" name i
    local -a names=(
        INSTALL_BREW INSTALL_BREW_PACKAGES INSTALL_TOOLS INSTALL_VIBECODE_CRUSH
        STAGE_DEEPSEEK_SUPERAGENT INSTALL_TAILSCALE INSTALL_TUI_TOOLS INSTALL_NODE_LTS INSTALL_DOCKER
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
preserve_option_flags capture
if [[ -r "$ENV_FILE" ]]; then
  # shellcheck disable=SC1090
  source "$ENV_FILE"
fi
preserve_option_flags restore
persist_option_flags "$ENV_FILE"
: "${VPS_USER:=maha}"
: "${DEEPSEEK_SUPERAGENT_REF:=main}"
id -u "$VPS_USER" >/dev/null 2>&1 || { echo "No user: $VPS_USER" >&2; exit 1; }
[[ "$VPS_USER" != root ]] || { echo "Stage under an unprivileged user" >&2; exit 1; }
home="$(getent passwd "$VPS_USER" | cut -d: -f6)"
target="${DEEPSEEK_SUPERAGENT_DIR:-$home/workspaces/dsh-superagent-prototype}"
[[ "$target" == "$home/"* ]] || { echo "Stage directory must be under $home" >&2; exit 1; }
command -v git >/dev/null 2>&1 || { echo "git required; run vps-bootstrap.sh" >&2; exit 1; }
if [[ -e "$target" ]]; then
  echo "[STATUS] ok|deepseek-superagent|existing checkout preserved: $target"
  exit 0
fi
install -d -m 700 -o "$VPS_USER" -g "$(id -gn "$VPS_USER")" "$(dirname "$target")"
runuser -u "$VPS_USER" -- git clone --depth 1 --branch "$DEEPSEEK_SUPERAGENT_REF" \
  https://github.com/deepseek-ai/dsh-superagent-prototype.git "$target" </dev/null
echo "[STATUS] ok|deepseek-superagent|source staged, NOT built or executed"
echo "Review upstream README, SETUP.md, license, security and permissions first:"
echo "  $target"
echo "No GitHub token, background service, Docker container or agent was started."
