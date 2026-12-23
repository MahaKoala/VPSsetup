#!/usr/bin/env bash
# vps-tools.sh — install AI/agent tooling for $VPS_USER
#
# Usage:
#   sudo /usr/local/sbin/vps-tools.sh
#   TAG="${TAG:-v1.0.0}"
#   sudo bash -c "bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/VPSsetup/${TAG}/vps-tools.sh)"
#
# Idempotent. Safe to re-run.

set -Eeuo pipefail

# Root check FIRST — /etc/vps/bootstrap.env is mode 600, so a non-root run
# would fail at `source` with "Permission denied" before we get to give a
# friendly error.
[[ $EUID -eq 0 ]] || { echo "Must run as root (try: sudo $0)"; exit 1; }

# Flags passed in the environment survive `source` of a saved bootstrap.env.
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
[[ -f "$ENV_FILE" ]] || { echo "Missing $ENV_FILE — run vps-bootstrap.sh first"; exit 1; }
# shellcheck disable=SC1090
preserve_option_flags capture
source "$ENV_FILE"
preserve_option_flags restore
persist_option_flags "$ENV_FILE"

[[ -n "${VPS_USER:-}" ]] || { echo "VPS_USER not set in $ENV_FILE"; exit 1; }
id -u "$VPS_USER" &>/dev/null || { echo "User $VPS_USER does not exist; run vps-bootstrap.sh first"; exit 1; }

# Tee output into the shared log so the end-of-install report (in vps-init.sh)
# can parse [STATUS] lines from this run too.
LOG=/var/log/vps-bootstrap.log
exec > >(tee -a "$LOG") 2>&1

echo "===== vps-tools @ $(date -Is) ====="
echo "Installing AI/agent tooling for user: $VPS_USER"
_tools_home="$(getent passwd "$VPS_USER" | cut -d: -f6 || true)"
if [[ -n "$_tools_home" && -f "${VPS_LIB_DIR:-/usr/local/lib/vpssetup}/vps-thirdparty-skills.sh" ]]; then
    # shellcheck disable=SC1091
    source "${VPS_LIB_DIR:-/usr/local/lib/vpssetup}/vps-thirdparty-skills.sh"
    vps_repair_user_harness_dirs "$_tools_home"
fi
# The user-side install reads /usr/local/lib/vpssetup and
# /usr/local/share/vpssetup, and puts /opt/vps/node/bin on PATH. Reopen those
# prefixes when an earlier umask 077 run left them mode 700.
if [[ -f "${VPS_LIB_DIR:-/usr/local/lib/vpssetup}/vps-menu.sh" ]]; then
    # shellcheck disable=SC1091
    source "${VPS_LIB_DIR:-/usr/local/lib/vpssetup}/vps-menu.sh"
elif [[ -f "$(dirname "$0")/../lib/vps-menu.sh" ]]; then
    # shellcheck disable=SC1091
    source "$(dirname "$0")/../lib/vps-menu.sh"
elif [[ -f "$(dirname "$0")/lib/vps-menu.sh" ]]; then
    # shellcheck disable=SC1091
    source "$(dirname "$0")/lib/vps-menu.sh"
fi
if declare -F vps_prepare_shared_payload >/dev/null 2>&1; then
    vps_prepare_shared_payload
fi
if [[ -e /opt/vps ]] && declare -F vps_prepare_opt_vps >/dev/null 2>&1; then
    vps_prepare_opt_vps
fi

# Run the user-side install via stdin heredoc, NOT `bash -lc "$multi-line"`.
# `bash -lc` round-trips the script through argv and collapses newlines on
# some sudo/kernel combos, breaking compound statements. `bash -s` reads the
# script from stdin where newlines are inviolable.
#
# `cd "$HOME"` first because brew refuses to run when CWD is unreadable
# (e.g. /root after `sudo -Hu` without -i changing directory).
sudo -Hu "$VPS_USER" \
    INSTALL_OPENCODE="${INSTALL_OPENCODE:-0}" \
    INSTALL_CRUSH_CLI="${INSTALL_CRUSH_CLI:-0}" \
    INSTALL_CODEX="${INSTALL_CODEX:-0}" \
    INSTALL_CLAUDE_CODE="${INSTALL_CLAUDE_CODE:-0}" \
    INSTALL_CLI_TOOLS="${INSTALL_CLI_TOOLS:-0}" \
    INSTALL_TMUXAI="${INSTALL_TMUXAI:-0}" \
    INSTALL_GEMINI_CLI="${INSTALL_GEMINI_CLI:-0}" \
    INSTALL_OMP="${INSTALL_OMP:-0}" \
    INSTALL_MINI_SWE_AGENT="${INSTALL_MINI_SWE_AGENT:-0}" \
    INSTALL_PI="${INSTALL_PI:-0}" \
    INSTALL_PI_DURABLE="${INSTALL_PI_DURABLE:-0}" \
    INSTALL_PI_ROAM="${INSTALL_PI_ROAM:-0}" \
    HARNESS_SOURCE="${HARNESS_SOURCE:-upstream}" \
    PI_ROAM_MODE="${PI_ROAM_MODE:-manual}" \
    VPS_HARNESS_SHARE="${VPS_HARNESS_SHARE:-/usr/local/share/vpssetup/harnesses}" \
    bash -l -s <<'INNER_EOF'
set +e   # don't abort the whole tools run if one upstream is flaky
cd "$HOME"
export PATH="/opt/vps/node/bin:/home/linuxbrew/.linuxbrew/bin:$PATH"

# [STATUS] kind|step|detail — parsed by vps-init.sh's end-of-install report
_st() { printf '[STATUS] %s|%s|%s\n' "$1" "$2" "${3:-}"; }

if [ -x /home/linuxbrew/.linuxbrew/bin/brew ]; then
    eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv bash)"
    export PATH="/opt/vps/node/bin:$PATH"

    echo "--- code agents (brew taps) ---"
    if [ "${INSTALL_OPENCODE:-0}" = 1 ]; then
        if brew list opencode >/dev/null 2>&1; then
            _st ok "opencode" "already installed"
        elif brew install sst/tap/opencode </dev/null; then
            _st ok "opencode" "installed via tap"
        else
            _st warn "opencode" "tap install failed"
        fi
    fi
    if [ "${INSTALL_CRUSH_CLI:-0}" = 1 ]; then
        if brew list crush >/dev/null 2>&1; then
            _st ok "crush" "already installed"
        elif brew install charmbracelet/tap/crush </dev/null; then
            _st ok "crush" "installed via tap"
        else
            _st warn "crush" "tap install failed"
        fi
    fi

    echo "--- OpenAI Codex CLI ---"
    if [ "${INSTALL_CODEX:-0}" = 1 ]; then
        if command -v npm >/dev/null; then
            if npm i -g @openai/codex </dev/null; then
                _st ok "@openai/codex" "installed via npm"
            else
                _st warn "@openai/codex" "npm install failed"
            fi
        else
            _st warn "@openai/codex" "npm not found; skipped"
        fi
    fi

    echo "--- Anthropic Claude Code ---"
    if [ "${INSTALL_CLAUDE_CODE:-0}" = 1 ]; then
        if bash -c "$(curl -fsSL https://claude.ai/install.sh </dev/null)" </dev/null; then
            _st ok "claude-code" "installed"
        else
            _st warn "claude-code" "installer failed"
        fi
    fi

    echo "--- terminal niceties ---"
    if [ "${INSTALL_CLI_TOOLS:-0}" = 1 ]; then
    for pkg in lazygit glow ranger zoxide btop chafa csvlens; do
        if brew list --formula "$pkg" >/dev/null 2>&1; then
            _st ok "brew $pkg" "already installed"
        elif brew install "$pkg" </dev/null; then
            _st ok "brew $pkg" "installed"
        else
            _st warn "brew $pkg" "install failed"
        fi
    done
    fi
else
    _st fail "brew" "not found at /home/linuxbrew/.linuxbrew/bin/brew — skipping all brew tools"
fi

echo "--- Gemini CLI ---"
if [ "${INSTALL_GEMINI_CLI:-0}" = 1 ]; then
    mkdir -p "$HOME/.local/bin"
    export PATH="$HOME/.local/bin:$PATH"
    if command -v gemini >/dev/null 2>&1; then
        _st ok "gemini-cli" "already installed"
    elif command -v npm >/dev/null 2>&1; then
        # --prefix keeps the global install in the admin user's home when the
        # Node prefix is root-owned (/opt/vps/node). Homebrew npm can still
        # see the binary because ~/.local/bin is on PATH.
        if npm i -g --prefix "$HOME/.local" @google/gemini-cli </dev/null; then
            _st ok "gemini-cli" "installed via npm"
        else
            _st warn "gemini-cli" "npm install failed"
        fi
    else
        _st warn "gemini-cli" "npm not found; Node >= 18 is required"
    fi
fi

echo "--- optional harnesses ---"
mkdir -p "$HOME/.local/bin"
export PATH="$HOME/.local/bin:$PATH"
if [ -f /usr/local/lib/vpssetup/vps-harnesses.sh ]; then
    # shellcheck disable=SC1091
    . /usr/local/lib/vpssetup/vps-harnesses.sh
    vps_install_selected_harnesses
elif [ -f "$(dirname "$0")/lib/vps-harnesses.sh" ]; then
    # shellcheck disable=SC1091
    . "$(dirname "$0")/lib/vps-harnesses.sh"
    vps_install_selected_harnesses
else
    if [ "${INSTALL_OMP:-0}" = 1 ] || [ "${INSTALL_MINI_SWE_AGENT:-0}" = 1 ] \
        || [ "${INSTALL_PI:-0}" = 1 ] || [ "${INSTALL_PI_DURABLE:-0}" = 1 ] \
        || [ "${INSTALL_PI_ROAM:-0}" = 1 ]; then
        _st warn "harnesses" "lib/vps-harnesses.sh is missing"
    fi
fi

# Ensure ~/.local/bin is in PATH (Claude Code installs there). Idempotent.
# bash login shells skip ~/.profile when ~/.bash_profile or ~/.bash_login exists.
LOCAL_BIN_LINE='[ -d "$HOME/.local/bin" ] && case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) export PATH="$HOME/.local/bin:$PATH";; esac'
for rc in "$HOME/.profile" "$HOME/.bashrc"; do
    [ -f "$rc" ] || touch "$rc"
    grep -qxF "$LOCAL_BIN_LINE" "$rc" || printf '\n%s\n' "$LOCAL_BIN_LINE" >> "$rc"
done
for rc in "$HOME/.bash_profile" "$HOME/.bash_login"; do
    [ -f "$rc" ] || continue
    grep -qxF "$LOCAL_BIN_LINE" "$rc" || printf '\n%s\n' "$LOCAL_BIN_LINE" >> "$rc"
done
[ -d "$HOME/.local/bin" ] && export PATH="$HOME/.local/bin:$PATH"

if [ "${INSTALL_TMUXAI:-0}" = 1 ]; then
echo "--- tmuxai ---"
if command -v tmuxai >/dev/null 2>&1; then
    _st ok "tmuxai" "already installed"
elif bash -c "$(curl -fsSL https://get.tmuxai.dev </dev/null)" </dev/null; then
    _st ok "tmuxai" "installed"
else
    _st warn "tmuxai" "installer failed"
fi

# tmuxai multi-provider config writer — writes ~/.config/tmuxai/config.yaml.
# Schema: default_model + tmux + models map (named presets) + safety patterns.
# Three input modes:
#   1. OPENROUTER_API_KEY / OPENAI_API_KEY / ANTHROPIC_API_KEY env vars set
#      → use them directly (wizard pass-through or CI)
#   2. None set + /dev/tty reachable → prompt for each (blank skips provider)
#   3. None set + no TTY → write config with only the local-ollama entry
# Idempotent: never overwrites an existing config.yaml.
TMUXAI_CFG_DIR="$HOME/.config/tmuxai"
TMUXAI_CFG="$TMUXAI_CFG_DIR/config.yaml"

if [ -f "$TMUXAI_CFG" ]; then
    _st ok "tmuxai config" "already exists at $TMUXAI_CFG (kept)"
else
    have_env_keys=0
    [ -n "${OPENROUTER_API_KEY:-}" ] && have_env_keys=1
    [ -n "${OPENAI_API_KEY:-}" ] && have_env_keys=1
    [ -n "${ANTHROPIC_API_KEY:-}" ] && have_env_keys=1

    if (( ! have_env_keys )) && [ -r /dev/tty ] && [ -w /dev/tty ]; then
        echo
        echo "tmuxai supports multiple providers. Configure as many as you have"
        echo "keys for; the config gets 3 model presets per provider you enable"
        echo "(best / fast / cheap). Switch at runtime: tmuxai --model <name>"
        echo
        echo "  OpenRouter   one key, all models — recommended:"
        echo "                 best:  anthropic/claude-opus-4.7"
        echo "                 fast:  anthropic/claude-haiku-4.5"
        echo "                 cheap: deepseek/deepseek-chat-v3.5"
        echo "                 https://openrouter.ai/keys"
        echo
        echo "  OpenAI       direct:"
        echo "                 best:  gpt-5.1"
        echo "                 fast:  gpt-4.1-mini"
        echo "                 cheap: gpt-4.1-nano"
        echo "                 https://platform.openai.com/api-keys"
        echo
        echo "  Anthropic    direct (no markup, full Claude reliability):"
        echo "                 best:  claude-opus-4-7   (1M context)"
        echo "                 fast:  claude-sonnet-4-6"
        echo "                 cheap: claude-haiku-4-5"
        echo "                 https://console.anthropic.com/settings/keys"
        echo
        echo "A 'local-ollama' entry is added automatically. Blank input skips."
        echo
        read -r -s -p "  OpenRouter API key (hidden, blank = skip): " OPENROUTER_API_KEY </dev/tty || true
        echo
        read -r -s -p "  OpenAI API key     (hidden, blank = skip): " OPENAI_API_KEY </dev/tty || true
        echo
        read -r -s -p "  Anthropic API key  (hidden, blank = skip): " ANTHROPIC_API_KEY </dev/tty || true
        echo
    fi

    # Pick default_model: openrouter > anthropic > openai > local-ollama
    if [ -n "${OPENROUTER_API_KEY:-}" ]; then
        _tmuxai_default="openrouter-fast"
    elif [ -n "${ANTHROPIC_API_KEY:-}" ]; then
        _tmuxai_default="anthropic-fast"
    elif [ -n "${OPENAI_API_KEY:-}" ]; then
        _tmuxai_default="openai-fast"
    else
        _tmuxai_default="local-ollama"
    fi

    mkdir -p "$TMUXAI_CFG_DIR"
    umask 077
    {
        cat <<YAML_EOF
# ~/.config/tmuxai/config.yaml — generated by vps-tools.sh
# Switch model at runtime:  tmuxai --model <name>

default_model: "$_tmuxai_default"

tmux:
  exec_split_args: ["-d", "-h"]

models:
YAML_EOF
        if [ -n "${OPENROUTER_API_KEY:-}" ]; then
            cat <<YAML_EOF
  # OpenRouter — one key, access to all major models. Most reliable path.
  openrouter-best:
    provider: "openrouter"
    model: "anthropic/claude-opus-4.7"
    api_key: "$OPENROUTER_API_KEY"
  openrouter-fast:
    provider: "openrouter"
    model: "anthropic/claude-haiku-4.5"
    api_key: "$OPENROUTER_API_KEY"
  openrouter-cheap:
    provider: "openrouter"
    model: "google/gemini-2.5-flash-lite"
    api_key: "$OPENROUTER_API_KEY"
YAML_EOF
        fi
        if [ -n "${OPENAI_API_KEY:-}" ]; then
            cat <<YAML_EOF
  # OpenAI direct — requires billing credits at platform.openai.com/billing.
  # If you see 'insufficient_quota' errors, top up your OpenAI account.
  openai-best:
    provider: "openai"
    model: "gpt-5.1"
    api_key: "$OPENAI_API_KEY"
  openai-fast:
    provider: "openai"
    model: "gpt-4.1-mini"
    api_key: "$OPENAI_API_KEY"
  openai-cheap:
    provider: "openai"
    model: "gpt-4.1-nano"
    api_key: "$OPENAI_API_KEY"
YAML_EOF
        fi
        if [ -n "${ANTHROPIC_API_KEY:-}" ]; then
            cat <<YAML_EOF
  # Anthropic direct — note: some tmuxai versions don't set the x-api-key
  # header correctly and return "Missing Authentication header" (401). If
  # you hit that, switch to the equivalent openrouter-* model above. Same
  # Claude models, routed through OpenRouter — works reliably.
  anthropic-best:
    provider: "anthropic"
    model: "claude-opus-4-7"
    api_key: "$ANTHROPIC_API_KEY"
  anthropic-fast:
    provider: "anthropic"
    model: "claude-sonnet-4-6"
    api_key: "$ANTHROPIC_API_KEY"
  anthropic-cheap:
    provider: "anthropic"
    model: "claude-haiku-4-5"
    api_key: "$ANTHROPIC_API_KEY"
YAML_EOF
        fi
        # local-ollama is always emitted (no key needed; ollama runs on host)
        cat <<'YAML_EOF'
  local-ollama:
    provider: "openai"
    model: "qwen2.5-coder:7b"
    api_key: "ollama"
    base_url: "http://localhost:11434/v1"

# Safety: confirm before destructive or interactive operations
exec_confirm: true
send_keys_confirm: true
paste_multiline_confirm: true

# Commands tmuxai may run without confirmation
whitelist_patterns:
  - '^pwd\s*$'
  - '^ls(\s+.*)?$'
  - '^cat(\s+.*)?$'
  - '^find(\s+.*)?$'
  - '^grep(\s+.*)?$'
  - '^git status\s*$'
  - '^git diff(\s+.*)?$'

# Commands that always require confirmation
blacklist_patterns:
  - 'rm\s+'
  - 'mv\s+'
  - 'dd\s+'
  - 'mkfs'
  - 'shutdown'
  - 'reboot'
  - 'ufw\s+'
  - 'iptables'
  - 'chown\s+'
  - 'chmod\s+777'
  - 'userdel'
  - 'passwd'

knowledge_base:
  skills:
    enabled: false
YAML_EOF
    } > "$TMUXAI_CFG"
    chmod 600 "$TMUXAI_CFG"
    umask 022

    n_providers=0
    [ -n "${OPENROUTER_API_KEY:-}" ] && n_providers=$((n_providers+1))
    [ -n "${OPENAI_API_KEY:-}" ] && n_providers=$((n_providers+1))
    [ -n "${ANTHROPIC_API_KEY:-}" ] && n_providers=$((n_providers+1))
    _st ok "tmuxai config" "written; default=$_tmuxai_default, providers=$n_providers + local-ollama"

    unset OPENROUTER_API_KEY OPENAI_API_KEY ANTHROPIC_API_KEY _tmuxai_default n_providers have_env_keys
fi

echo "--- tmux plugin manager ---"
if [ -d "$HOME/.tmux/plugins/tpm" ]; then
    _st ok "tpm" "already cloned"
elif git clone https://github.com/tmux-plugins/tpm "$HOME/.tmux/plugins/tpm" </dev/null; then
    _st ok "tpm" "cloned"
else
    _st warn "tpm" "git clone failed"
fi
fi
INNER_EOF

# Statusline runs as root, outside the user heredoc. That heredoc is the
# user's stdin, and its installers used to consume the rest of it. install.sh
# writes to $HOME/.claude, so root and the admin user each get their own HOME.
if [[ "${INSTALL_CLAUDE_STATUSLINE:-0}" == "1" ]]; then
echo "--- Claude Code statusline (CustomConfigs) ---"
: "${VPS_SETUP_REF:=main}"
statusline_url="https://raw.githubusercontent.com/MahaKoala/VPSsetup/${VPS_SETUP_REF}/CustomConfigs/claude-statusline-export.tar.gz"
statusline_tmp="$(mktemp -d)"
statusline_script="$statusline_tmp/claude-statusline-export/install.sh"
if curl -fsSL "$statusline_url" -o "$statusline_tmp/bundle.tar.gz" </dev/null \
   && tar -xzf "$statusline_tmp/bundle.tar.gz" -C "$statusline_tmp"; then
    if env HOME=/root bash "$statusline_script" </dev/null; then
        printf '[STATUS] ok|claude-statusline|installed for root\n'
    else
        printf '[STATUS] warn|claude-statusline|install failed for root\n'
    fi
    chown -R "$VPS_USER:$VPS_USER" "$statusline_tmp"
    if sudo -Hu "$VPS_USER" bash "$statusline_script" </dev/null; then
        printf '[STATUS] ok|claude-statusline|installed for %s\n' "$VPS_USER"
    else
        printf '[STATUS] warn|claude-statusline|install failed for %s\n' "$VPS_USER"
    fi
else
    printf '[STATUS] warn|claude-statusline|download/extract failed\n'
fi
rm -rf "$statusline_tmp"
fi

# Mirror tmuxai's config to /root/.config/tmuxai/ so `tmuxai` works when
# invoked by root too (a common point of confusion: AI tool binaries are on
# every user's PATH, but tmuxai reads ~/.config/tmuxai/config.yaml — meaning
# root's empty $HOME/.config wouldn't find anything). Each user still keeps
# its own state dir (history, MCP cache, etc.) since tmuxai uses $HOME at
# runtime.
USER_HOME_CFG="$(getent passwd "$VPS_USER" | cut -d: -f6 2>/dev/null || true)/.config/tmuxai/config.yaml"
ROOT_CFG=/root/.config/tmuxai/config.yaml
if [[ -f "$USER_HOME_CFG" && ! -f "$ROOT_CFG" ]]; then
    install -d -m 700 -o root -g root /root/.config/tmuxai
    install -m 600 -o root -g root "$USER_HOME_CFG" "$ROOT_CFG"
    printf '[STATUS] ok|tmuxai config (root)|mirrored from %s\n' "$USER_HOME_CFG"
elif [[ -f "$ROOT_CFG" ]]; then
    printf '[STATUS] ok|tmuxai config (root)|already exists at %s (kept)\n' "$ROOT_CFG"
fi

# Bridge user-local AI tools into /usr/local/bin so root (and any other user)
# can invoke them. Claude Code's official installer drops the binary in
# ~/.local/bin which is per-user — root's PATH won't see it. The binary
# itself uses $HOME for state, so each user gets their own config dir.
echo "--- system-wide tool symlinks ---"
USER_HOME="$(getent passwd "$VPS_USER" | cut -d: -f6 2>/dev/null || true)"
if [[ -n "$USER_HOME" ]]; then
    for bin in claude; do
        src="$USER_HOME/.local/bin/$bin"
        dst="/usr/local/bin/$bin"
        if [[ -x "$src" ]]; then
            ln -sf "$src" "$dst"
            printf '[STATUS] ok|symlink %s|%s -> %s\n' "$bin" "$dst" "$src"
        else
            printf '[STATUS] warn|symlink %s|source not found at %s\n' "$bin" "$src"
        fi
    done
fi

# User linger lets a systemd --user unit start at boot for PI_ROAM_MODE=auto.
if [[ "${INSTALL_PI_ROAM:-0}" == "1" && "${PI_ROAM_MODE:-manual}" == "auto" ]]; then
    if command -v loginctl >/dev/null 2>&1; then
        if loginctl enable-linger "$VPS_USER" >/dev/null 2>&1; then
            printf '[STATUS] ok|pi-roam linger|enabled for %s\n' "$VPS_USER"
        else
            printf '[STATUS] warn|pi-roam linger|could not enable linger; start the user service after login\n'
        fi
    else
        printf '[STATUS] warn|pi-roam linger|loginctl not found; start pi-roam manually if the user bus is down\n'
    fi
fi

# Ollama runs as a system daemon, not under $VPS_USER
if [[ "${INSTALL_OLLAMA:-0}" == "1" ]]; then
echo "--- Ollama (system daemon) ---"
if command -v ollama &>/dev/null; then
    printf '[STATUS] ok|ollama|already installed\n'
elif bash -c "$(curl -fsSL https://ollama.com/install.sh </dev/null)" </dev/null; then
    printf '[STATUS] ok|ollama|installed\n'
else
    printf '[STATUS] warn|ollama|installer failed\n'
fi
if systemctl enable --now ollama 2>/dev/null; then
    printf '[STATUS] ok|ollama service|enabled\n'
else
    printf '[STATUS] warn|ollama service|could not enable\n'
fi
fi

echo "===== vps-tools complete @ $(date -Is) ====="
echo
echo "AI tools installed under user '$VPS_USER'."
echo
echo "$(printf '\033[1;36m%s\033[0m' 'Recommended:') run AI tools as $VPS_USER, not root:"
echo "    sudo -iu $VPS_USER         # one-shot login shell"
echo "    tmuxai / claude / opencode / crush / codex"
echo
echo "$(printf '\033[2m%s\033[0m' 'For convenience, root can also use:')"
echo "  - 'claude' (symlinked to /usr/local/bin/claude — uses \$HOME for state)"
echo "  - 'tmuxai' (config mirrored to /root/.config/tmuxai/config.yaml)"
echo
echo "$(printf '\033[2m%s\033[0m' 'Each user gets its own state dir:') /home/$VPS_USER/.config/<tool>/"
echo "$(printf '\033[2m%s\033[0m' 'and') /root/.config/<tool>/ — they don't share history/MCP cache."
echo
echo "Add per-tool API keys in /etc/vps/secrets.env (mode 0600); source from .profile."
echo
echo "$(printf '\033[1;36m%s\033[0m' 'Smoke-test tmuxai now:')"
echo "    sudo -iu $VPS_USER       # switch to the user account"
echo "    tmuxai                    # interactive REPL"
echo "    TmuxAI » /model           # list configured presets"
echo "    TmuxAI » /model openrouter-fast"
echo "    TmuxAI » hi               # confirm a model responds without error"
echo "If you hit:"
echo "  insufficient_quota         → top up at platform.openai.com/account/billing"
echo "  Missing Authentication     → switch to openrouter-* (Anthropic-direct quirk)"
echo "  not a valid model ID       → check openrouter.ai/models, edit the slug"
echo "  More: see README_Troubleshooting.md §5 (AI tools)"
