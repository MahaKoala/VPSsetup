#!/usr/bin/env bash
# Menu, presets, and flag resolution for VPSsetup.
# Sourced by vps-init.sh. Safe to source from tests.

vps_have_tty() {
    [[ -r /dev/tty && -w /dev/tty ]] || return 1
    (exec 3<>/dev/tty) 2>/dev/null || return 1
    return 0
}

# Prints none, whiptail, or plain.
vps_menu_engine() {
    local have=0
    if vps_have_tty; then
        have=1
    fi
    if [[ "${NONINTERACTIVE:-0}" == "1" || "${VPS_MENU:-auto}" == "0" || "$have" == "0" ]]; then
        printf '%s\n' none
        return 0
    fi
    # auto opens only on the first install. A re-run opens when VPS_MENU=1.
    if [[ "${VPS_MENU:-auto}" == "auto" && "${new_config:-0}" != "1" ]]; then
        printf '%s\n' none
        return 0
    fi
    if [[ "${VPS_MENU_UI:-auto}" == "plain" ]]; then
        printf '%s\n' plain
        return 0
    fi
    if [[ -z "${TERM:-}" || "${TERM}" == "dumb" ]]; then
        printf '%s\n' plain
        return 0
    fi
    if ! command -v whiptail >/dev/null 2>&1; then
        if [[ "${VPS_MENU_UI:-auto}" == "auto" || "${VPS_MENU_UI:-auto}" == "whiptail" ]]; then
            if [[ "${VPS_MENU_SKIP_APT:-0}" != "1" ]] && command -v apt-get >/dev/null 2>&1; then
                apt-get install -y whiptail </dev/null >/dev/null 2>&1 || true
            fi
        fi
    fi
    if command -v whiptail >/dev/null 2>&1; then
        printf '%s\n' whiptail
        return 0
    fi
    if [[ "${VPS_MENU_UI:-auto}" == "whiptail" ]]; then
        echo "WARN: whiptail is not available; using plain prompts." >&2
    fi
    printf '%s\n' plain
}

# Named presets write every optional flag below. Tailscale and TUI tools stay
# out of this table so an explicit INSTALL_TAILSCALE or INSTALL_TUI_TOOLS
# survives. BREW_PACKAGES=__CATALOG__ expands to the Homebrew catalog.
# Descriptions are generated from this same table.
vps_preset_table() {
    cat <<'EOF'
minimal|INSTALL_BREW|0
minimal|INSTALL_BREW_PACKAGES|0
minimal|BREW_PACKAGES|
minimal|INSTALL_CLI_TOOLS|0
minimal|INSTALL_OPENCODE|0
minimal|INSTALL_CRUSH_CLI|0
minimal|INSTALL_CODEX|0
minimal|INSTALL_CLAUDE_CODE|0
minimal|INSTALL_CLAUDE_STATUSLINE|0
minimal|INSTALL_TMUXAI|0
minimal|INSTALL_OLLAMA|0
minimal|INSTALL_GEMINI_CLI|0
minimal|INSTALL_OMP|0
minimal|INSTALL_MINI_SWE_AGENT|0
minimal|INSTALL_PI|0
minimal|INSTALL_PI_DURABLE|0
minimal|INSTALL_PI_ROAM|0
minimal|PI_ROAM_MODE|manual
minimal|INSTALL_ICSDS|0
minimal|INSTALL_VIBECODE_CRUSH|0
minimal|INSTALL_DASHBOARD|0
minimal|INSTALL_TOOLS|0
minimal|INSTALL_DOCKER|0
minimal|INSTALL_NODE_LTS|0
minimal|STAGE_DEEPSEEK_SUPERAGENT|0
minimal|INSTALL_SKILLPACKS|
minimal|SKILLPACK_MATTPOCOCK|0
minimal|SKILLPACK_ECC|0
minimal|SKILLPACK_AGENCY|0
minimal|SKILLPACK_WSHOBSON|0
minimal|WSHOBSON_PLUGINS|starter
minimal|SKILLPACK_DESIGN|0
minimal|VPS_DESIGN_SKILLS|none
minimal|SKILLPACK_WORKFLOW_PLUS|0
minimal|VPS_WORKFLOW_PLUS_SKILLS|none
minimal|SKILLPACK_MARKETING|0
minimal|VPS_MARKETING_SKILLS|none
minimal|SKILLPACK_DOCS_CREATIVE|0
minimal|VPS_DOCS_CREATIVE_SKILLS|none
minimal|SKILLPACK_DESIGN_MOTION|0
minimal|VPS_DESIGN_MOTION_SKILLS|none
minimal|SKILLPACK_NATIVE_GUIDES|0
minimal|VPS_NATIVE_GUIDES_SKILLS|none
minimal|SKILLPACK_AGENT_SKILLS|0
minimal|SKILLPACK_SECURITY_AUDIT|0
minimal|SKILLPACK_OBSIDIAN|0
minimal|SKILLPACK_EGM|0
minimal|SKILLPACK_PSTACK|0
minimal|ECC_CLAUDE_HOOKS|off
dev|INSTALL_BREW|1
dev|INSTALL_BREW_PACKAGES|1
dev|INSTALL_CLI_TOOLS|1
dev|BREW_PACKAGES|__CATALOG__
dev|INSTALL_OPENCODE|0
dev|INSTALL_CRUSH_CLI|0
dev|INSTALL_CODEX|0
dev|INSTALL_CLAUDE_CODE|0
dev|INSTALL_CLAUDE_STATUSLINE|0
dev|INSTALL_TMUXAI|0
dev|INSTALL_OLLAMA|0
dev|INSTALL_GEMINI_CLI|0
dev|INSTALL_OMP|0
dev|INSTALL_MINI_SWE_AGENT|0
dev|INSTALL_PI|0
dev|INSTALL_PI_DURABLE|0
dev|INSTALL_PI_ROAM|0
dev|PI_ROAM_MODE|manual
dev|INSTALL_ICSDS|0
dev|INSTALL_VIBECODE_CRUSH|0
dev|INSTALL_DASHBOARD|0
dev|INSTALL_TOOLS|0
dev|INSTALL_DOCKER|0
dev|INSTALL_NODE_LTS|0
dev|STAGE_DEEPSEEK_SUPERAGENT|0
dev|INSTALL_SKILLPACKS|
dev|SKILLPACK_MATTPOCOCK|1
dev|SKILLPACK_ECC|0
dev|SKILLPACK_AGENCY|1
dev|SKILLPACK_WSHOBSON|1
dev|WSHOBSON_PLUGINS|starter
dev|SKILLPACK_DESIGN|0
dev|VPS_DESIGN_SKILLS|none
dev|SKILLPACK_WORKFLOW_PLUS|0
dev|VPS_WORKFLOW_PLUS_SKILLS|none
dev|SKILLPACK_MARKETING|0
dev|VPS_MARKETING_SKILLS|none
dev|SKILLPACK_DOCS_CREATIVE|0
dev|VPS_DOCS_CREATIVE_SKILLS|none
dev|SKILLPACK_DESIGN_MOTION|0
dev|VPS_DESIGN_MOTION_SKILLS|none
dev|SKILLPACK_NATIVE_GUIDES|0
dev|VPS_NATIVE_GUIDES_SKILLS|none
dev|SKILLPACK_AGENT_SKILLS|0
dev|SKILLPACK_SECURITY_AUDIT|0
dev|SKILLPACK_OBSIDIAN|0
dev|SKILLPACK_EGM|0
dev|SKILLPACK_PSTACK|0
full-ai|INSTALL_BREW|1
full-ai|INSTALL_BREW_PACKAGES|1
full-ai|INSTALL_CLI_TOOLS|1
full-ai|BREW_PACKAGES|__CATALOG__
full-ai|INSTALL_CLAUDE_CODE|1
full-ai|INSTALL_CLAUDE_STATUSLINE|1
full-ai|INSTALL_CODEX|1
full-ai|INSTALL_OPENCODE|1
full-ai|INSTALL_CRUSH_CLI|1
full-ai|INSTALL_VIBECODE_CRUSH|1
full-ai|INSTALL_TMUXAI|1
full-ai|INSTALL_ICSDS|1
full-ai|INSTALL_SKILLPACKS|icsds-core vps-ops
full-ai|SKILLPACK_MATTPOCOCK|1
full-ai|SKILLPACK_ECC|1
full-ai|SKILLPACK_AGENCY|1
full-ai|SKILLPACK_WSHOBSON|1
full-ai|WSHOBSON_PLUGINS|starter
full-ai|SKILLPACK_DESIGN|0
full-ai|VPS_DESIGN_SKILLS|none
full-ai|SKILLPACK_WORKFLOW_PLUS|0
full-ai|VPS_WORKFLOW_PLUS_SKILLS|none
full-ai|SKILLPACK_MARKETING|0
full-ai|VPS_MARKETING_SKILLS|none
full-ai|SKILLPACK_DOCS_CREATIVE|0
full-ai|VPS_DOCS_CREATIVE_SKILLS|none
full-ai|SKILLPACK_DESIGN_MOTION|0
full-ai|VPS_DESIGN_MOTION_SKILLS|none
full-ai|SKILLPACK_NATIVE_GUIDES|0
full-ai|VPS_NATIVE_GUIDES_SKILLS|none
full-ai|SKILLPACK_AGENT_SKILLS|0
full-ai|SKILLPACK_SECURITY_AUDIT|0
full-ai|SKILLPACK_OBSIDIAN|0
full-ai|SKILLPACK_EGM|0
full-ai|SKILLPACK_PSTACK|0
full-ai|INSTALL_GEMINI_CLI|0
full-ai|INSTALL_OMP|0
full-ai|INSTALL_MINI_SWE_AGENT|0
full-ai|INSTALL_PI|0
full-ai|INSTALL_PI_DURABLE|0
full-ai|INSTALL_PI_ROAM|0
full-ai|PI_ROAM_MODE|manual
full-ai|INSTALL_OLLAMA|0
full-ai|INSTALL_DOCKER|0
full-ai|INSTALL_DASHBOARD|0
full-ai|STAGE_DEEPSEEK_SUPERAGENT|0
full-ai|INSTALL_NODE_LTS|0
full-ai|INSTALL_TOOLS|0
EOF
}

vps_preset_catalog_packages() {
    if [[ -n "${VPS_BREW_CATALOG:-}" ]]; then
        printf '%s' "$VPS_BREW_CATALOG"
        return 0
    fi
    local id out=""
    while IFS= read -r id; do
        [[ -n "$id" ]] || continue
        out+="$id "
    done < <(vps_brew_catalog)
    printf '%s' "${out% }"
}

# Apply a preset. Does not touch SSH, fail2ban, or root-lockdown settings.
# Explicit environment flags must be re-applied by the caller afterwards.
# Tailscale and TUI tools are left unchanged.
vps_apply_preset() {
    local preset="${1:-${VPS_PRESET:-}}"
    local row name value
    case "$preset" in
        ""|saved|custom) return 0 ;;
        minimal|dev|full-ai) ;;
        *)
            echo "ERROR: unknown VPS_PRESET '$preset' (minimal, dev, full-ai, saved)." >&2
            return 1
            ;;
    esac
    while IFS='|' read -r row name value; do
        [[ "$row" == "$preset" ]] || continue
        [[ -n "$name" ]] || continue
        if [[ "$name" == "BREW_PACKAGES" && "$value" == "__CATALOG__" ]]; then
            value="$(vps_preset_catalog_packages)"
        fi
        printf -v "$name" '%s' "$value"
    done < <(vps_preset_table)
    if [[ "$preset" == "full-ai" ]]; then
        ECC_PROFILE="${ECC_PROFILE:-core}"
        ECC_CLAUDE_HOOKS="${ECC_CLAUDE_HOOKS:-off}"
    fi
}

vps_flag_on() {
    [[ "${1:-0}" == "1" ]]
}

vps_any_ai_cli_on() {
    vps_flag_on "${INSTALL_CLAUDE_CODE:-0}" && return 0
    vps_flag_on "${INSTALL_CODEX:-0}" && return 0
    vps_flag_on "${INSTALL_OPENCODE:-0}" && return 0
    vps_flag_on "${INSTALL_CRUSH_CLI:-0}" && return 0
    vps_flag_on "${INSTALL_VIBECODE_CRUSH:-0}" && return 0
    vps_flag_on "${INSTALL_TMUXAI:-0}" && return 0
    vps_flag_on "${INSTALL_GEMINI_CLI:-0}" && return 0
    vps_flag_on "${INSTALL_OLLAMA:-0}" && return 0
    vps_flag_on "${INSTALL_OMP:-0}" && return 0
    vps_flag_on "${INSTALL_MINI_SWE_AGENT:-0}" && return 0
    vps_flag_on "${INSTALL_PI:-0}" && return 0
    vps_flag_on "${INSTALL_PI_DURABLE:-0}" && return 0
    vps_flag_on "${INSTALL_PI_ROAM:-0}" && return 0
    return 1
}

vps_any_skillpack_on() {
    vps_flag_on "${SKILLPACK_MATTPOCOCK:-0}" && return 0
    vps_flag_on "${SKILLPACK_ECC:-0}" && return 0
    vps_flag_on "${SKILLPACK_AGENCY:-0}" && return 0
    vps_flag_on "${SKILLPACK_WSHOBSON:-0}" && return 0
    vps_flag_on "${SKILLPACK_DESIGN:-0}" && return 0
    vps_flag_on "${SKILLPACK_AGENT_SKILLS:-0}" && return 0
    vps_flag_on "${SKILLPACK_SECURITY_AUDIT:-0}" && return 0
    vps_flag_on "${SKILLPACK_OBSIDIAN:-0}" && return 0
    vps_flag_on "${SKILLPACK_EGM:-0}" && return 0
    vps_flag_on "${SKILLPACK_PSTACK:-0}" && return 0
    [[ -n "${INSTALL_SKILLPACKS:-}" ]] && return 0
    return 1
}

# Compact one-line description of the flags currently in this shell.
# Named-preset menu labels call this after applying that preset.
# Help and Review print the expanded enabled/skipped lists.
vps_describe_enabled_selection() {
    local extras=()
    local core="user, SSH, UFW, fail2ban, swap"
    local joined="" item
    if vps_flag_on "${INSTALL_TAILSCALE:-1}"; then
        core+=", Tailscale"
    fi
    if vps_flag_on "${INSTALL_TUI_TOOLS:-1}"; then
        core+=", TUI tools"
    fi
    if vps_flag_on "${INSTALL_BREW:-0}" || vps_flag_on "${INSTALL_BREW_PACKAGES:-0}"; then
        extras+=("Homebrew")
    fi
    if vps_any_ai_cli_on; then
        extras+=("AI CLIs")
    fi
    if vps_flag_on "${INSTALL_ICSDS:-0}"; then
        extras+=("ICSDS")
    fi
    if vps_flag_on "${SKILLPACK_ECC:-0}"; then
        extras+=("ECC")
    fi
    # Keep the menu line short on 80-column terminals. Dev names its three
    # starter packs. Full-ai already lists AI CLIs, so the packs stay grouped.
    if vps_any_ai_cli_on; then
        if vps_any_skillpack_on; then extras+=("skillpacks"); fi
    else
        if vps_flag_on "${SKILLPACK_MATTPOCOCK:-0}"; then extras+=("Matt Pocock"); fi
        if vps_flag_on "${SKILLPACK_AGENCY:-0}"; then extras+=("Agency"); fi
        if vps_flag_on "${SKILLPACK_WSHOBSON:-0}"; then extras+=("wshobson"); fi
        if vps_flag_on "${SKILLPACK_DESIGN:-0}" || vps_flag_on "${SKILLPACK_AGENT_SKILLS:-0}" \
            || vps_flag_on "${SKILLPACK_SECURITY_AUDIT:-0}" || vps_flag_on "${SKILLPACK_OBSIDIAN:-0}" \
            || vps_flag_on "${SKILLPACK_EGM:-0}" || vps_flag_on "${SKILLPACK_PSTACK:-0}" \
            || [[ -n "${INSTALL_SKILLPACKS:-}" ]]; then
            extras+=("skillpacks")
        fi
    fi
    if vps_flag_on "${INSTALL_DOCKER:-0}"; then extras+=("Docker"); fi
    if vps_flag_on "${INSTALL_DASHBOARD:-0}"; then extras+=("Status dashboard"); fi
    if vps_flag_on "${INSTALL_NODE_LTS:-0}"; then extras+=("Node LTS"); fi
    if vps_flag_on "${STAGE_DEEPSEEK_SUPERAGENT:-0}"; then extras+=("DeepSeek"); fi
    if [[ ${#extras[@]} -eq 0 ]]; then
        printf 'Core only: %s' "$core"
        return 0
    fi
    for item in "${extras[@]}"; do
        if [[ -n "$joined" ]]; then
            joined+=", "
        fi
        joined+="$item"
    done
    printf 'Core + %s' "$joined"
}

vps_preset_description() {
    local preset="$1"
    case "$preset" in
        saved)
            vps_saved_preset_description
            ;;
        custom)
            printf '%s' "Toggle each item; nothing installs until you confirm"
            ;;
        help)
            printf '%s' "Explain each preset; nothing installs from Help"
            ;;
        minimal|dev|full-ai)
            (
                INSTALL_TAILSCALE="${INSTALL_TAILSCALE:-1}"
                INSTALL_TUI_TOOLS="${INSTALL_TUI_TOOLS:-1}"
                vps_apply_preset "$preset"
                vps_describe_enabled_selection
            )
            ;;
        *)
            printf '%s' "$preset"
            ;;
    esac
}

vps_saved_config_path() {
    printf '%s\n' "${ENV_FILE:-/etc/vps/bootstrap.env}"
}

vps_saved_config_exists() {
    [[ -f "$(vps_saved_config_path)" ]]
}

vps_saved_config_ref() {
    local file line value
    file="$(vps_saved_config_path)"
    [[ -f "$file" ]] || return 1
    value=""
    while IFS= read -r line || [[ -n "$line" ]]; do
        if [[ "$line" =~ ^[[:space:]]*VPS_SETUP_REF=(.*)$ ]]; then
            value="${BASH_REMATCH[1]}"
        fi
    done < "$file"
    value="${value%\"}"
    value="${value#\"}"
    value="${value%\'}"
    value="${value#\'}"
    [[ -n "$value" ]] || return 1
    printf '%s\n' "$value"
}

vps_saved_config_date() {
    local file
    file="$(vps_saved_config_path)"
    [[ -f "$file" ]] || return 1
    if date -u -r "$file" +%Y-%m-%d >/dev/null 2>&1; then
        date -u -r "$file" +%Y-%m-%d
        return 0
    fi
    stat -c %y "$file" 2>/dev/null | cut -c1-10
}

vps_saved_preset_description() {
    local path ref day
    path="$(vps_saved_config_path)"
    if ! vps_saved_config_exists; then
        printf 'Unavailable: no saved config at %s' "$path"
        return 0
    fi
    ref="$(vps_saved_config_ref || true)"
    day="$(vps_saved_config_date || true)"
    if [[ -n "$ref" && -n "$day" ]]; then
        printf 'Reload %s (ref %s, saved %s)' "$path" "$ref" "$day"
    elif [[ -n "$ref" ]]; then
        printf 'Reload %s (ref %s)' "$path" "$ref"
    elif [[ -n "$day" ]]; then
        printf 'Reload %s (saved %s)' "$path" "$day"
    else
        printf 'Reload saved choices from %s' "$path"
    fi
}

vps_preset_menu_prompt() {
    local path
    path="$(vps_saved_config_path)"
    printf '%s\n' "Preset. A preset fills the install choices. Nothing installs until the final confirmation. Custom lets you toggle each item. Help describes every preset."
    if vps_saved_config_exists; then
        printf 'Saved choices reloads %s.\n' "$path"
    else
        printf 'Saved choices is unavailable until %s exists.\n' "$path"
    fi
}

# Prints tag|description for the Preset screen. Tests compare these labels
# with vps_preset_description so the menu cannot drift from the flag table.
vps_preset_menu_items() {
    local id
    for id in saved minimal dev full-ai custom help; do
        printf '%s|%s\n' "$id" "$(vps_preset_description "$id")"
    done
}

vps_preset_help_text() {
    local id desc
    cat <<'EOF'
A preset is a named set of install flags. Core always includes the admin user,
SSH keys, SSH hardening, UFW, fail2ban, swap, unattended upgrades, and delayed
root lockdown. Tailscale and the TUI tools stay on unless you turn them off.
Nothing is installed until you confirm Install on the review screen.

EOF
    for id in saved minimal dev full-ai custom; do
        desc="$(vps_preset_description "$id")"
        printf '%s: %s\n' "$id" "$desc"
        case "$id" in
            saved)
                if vps_saved_config_exists; then
                    printf '  Reloads the last saved flags. Cancel leaves that file unchanged.\n'
                else
                    printf '  Hidden as a usable choice until the first install writes the file.\n'
                fi
                ;;
            minimal|dev|full-ai)
                (
                    vps_apply_preset "$id"
                    printf '  Enabled: %s\n' "$(vps_review_enabled_line)"
                    printf '  Skipped: %s\n' "$(vps_review_skipped_line)"
                )
                ;;
            custom)
                printf '  Walks every checklist so you can turn items on or off.\n'
                ;;
        esac
        printf '\n'
    done
    printf 'Back returns to the Preset screen. Cancel leaves the machine unchanged.\n'
}

vps_review_join() {
    local joined="" item
    for item in "$@"; do
        [[ -n "$item" ]] || continue
        if [[ -n "$joined" ]]; then
            joined+=", "
        fi
        joined+="$item"
    done
    if [[ -z "$joined" ]]; then
        printf '%s' "(none)"
    else
        printf '%s' "$joined"
    fi
}

vps_review_enabled_line() {
    local items=("core")
    vps_flag_on "${INSTALL_TAILSCALE:-1}" && items+=("Tailscale")
    vps_flag_on "${INSTALL_TUI_TOOLS:-1}" && items+=("TUI tools")
    vps_flag_on "${INSTALL_BREW:-0}" && items+=("Homebrew")
    vps_flag_on "${INSTALL_CLAUDE_CODE:-0}" && items+=("Claude Code")
    vps_flag_on "${INSTALL_CLAUDE_STATUSLINE:-0}" && items+=("statusline")
    vps_flag_on "${INSTALL_CODEX:-0}" && items+=("Codex")
    vps_flag_on "${INSTALL_OPENCODE:-0}" && items+=("OpenCode")
    vps_flag_on "${INSTALL_CRUSH_CLI:-0}" && items+=("Crush CLI")
    vps_flag_on "${INSTALL_VIBECODE_CRUSH:-0}" && items+=("Crush config")
    vps_flag_on "${INSTALL_TMUXAI:-0}" && items+=("TmuxAI")
    vps_flag_on "${INSTALL_GEMINI_CLI:-0}" && items+=("Gemini CLI")
    vps_flag_on "${INSTALL_OLLAMA:-0}" && items+=("Ollama")
    vps_flag_on "${INSTALL_OMP:-0}" && items+=("omp")
    vps_flag_on "${INSTALL_MINI_SWE_AGENT:-0}" && items+=("mini-swe-agent")
    vps_flag_on "${INSTALL_PI:-0}" && items+=("pi")
    vps_flag_on "${INSTALL_PI_DURABLE:-0}" && items+=("pi-durable")
    vps_flag_on "${INSTALL_PI_ROAM:-0}" && items+=("pi-roam")
    vps_flag_on "${INSTALL_ICSDS:-0}" && items+=("ICSDS")
    vps_flag_on "${SKILLPACK_MATTPOCOCK:-0}" && items+=("Matt Pocock")
    vps_flag_on "${SKILLPACK_ECC:-0}" && items+=("ECC")
    vps_flag_on "${SKILLPACK_AGENCY:-0}" && items+=("Agency")
    vps_flag_on "${SKILLPACK_WSHOBSON:-0}" && items+=("wshobson")
    vps_flag_on "${SKILLPACK_DESIGN:-0}" && items+=("design skills")
    [[ -n "${INSTALL_SKILLPACKS:-}" ]] && items+=("skillpacks ${INSTALL_SKILLPACKS}")
    vps_flag_on "${SKILLPACK_AGENT_SKILLS:-0}" && items+=("agent-skills")
    vps_flag_on "${SKILLPACK_SECURITY_AUDIT:-0}" && items+=("security-audit")
    vps_flag_on "${SKILLPACK_OBSIDIAN:-0}" && items+=("obsidian-skills")
    vps_flag_on "${SKILLPACK_EGM:-0}" && items+=("elephant-goldfish")
    vps_flag_on "${SKILLPACK_PSTACK:-0}" && items+=("pstack")
    vps_flag_on "${INSTALL_DOCKER:-0}" && items+=("Docker")
    vps_flag_on "${INSTALL_DASHBOARD:-0}" && items+=("Status dashboard")
    vps_flag_on "${INSTALL_NODE_LTS:-0}" && items+=("Node LTS")
    vps_flag_on "${STAGE_DEEPSEEK_SUPERAGENT:-0}" && items+=("DeepSeek")
    vps_review_join "${items[@]}"
}

vps_review_skipped_line() {
    local items=()
    vps_flag_on "${INSTALL_TAILSCALE:-1}" || items+=("Tailscale")
    vps_flag_on "${INSTALL_TUI_TOOLS:-1}" || items+=("TUI tools")
    vps_flag_on "${INSTALL_BREW:-0}" || items+=("Homebrew")
    vps_flag_on "${INSTALL_CLAUDE_CODE:-0}" || items+=("Claude Code")
    vps_flag_on "${INSTALL_CODEX:-0}" || items+=("Codex")
    vps_flag_on "${INSTALL_OPENCODE:-0}" || items+=("OpenCode")
    if ! vps_flag_on "${INSTALL_CRUSH_CLI:-0}" && ! vps_flag_on "${INSTALL_VIBECODE_CRUSH:-0}"; then
        items+=("Crush")
    fi
    vps_flag_on "${INSTALL_TMUXAI:-0}" || items+=("TmuxAI")
    vps_flag_on "${INSTALL_GEMINI_CLI:-0}" || items+=("Gemini CLI")
    vps_flag_on "${INSTALL_OLLAMA:-0}" || items+=("Ollama")
    vps_flag_on "${INSTALL_OMP:-0}" || items+=("omp")
    vps_flag_on "${INSTALL_MINI_SWE_AGENT:-0}" || items+=("mini-swe-agent")
    vps_flag_on "${INSTALL_PI:-0}" || items+=("pi")
    vps_flag_on "${INSTALL_ICSDS:-0}" || items+=("ICSDS")
    vps_flag_on "${SKILLPACK_MATTPOCOCK:-0}" || items+=("Matt Pocock")
    vps_flag_on "${SKILLPACK_ECC:-0}" || items+=("ECC")
    vps_flag_on "${SKILLPACK_AGENCY:-0}" || items+=("Agency")
    vps_flag_on "${SKILLPACK_WSHOBSON:-0}" || items+=("wshobson")
    vps_flag_on "${SKILLPACK_DESIGN:-0}" || items+=("design skills")
    vps_flag_on "${SKILLPACK_AGENT_SKILLS:-0}" || items+=("agent-skills")
    vps_flag_on "${SKILLPACK_SECURITY_AUDIT:-0}" || items+=("security-audit")
    vps_flag_on "${SKILLPACK_OBSIDIAN:-0}" || items+=("obsidian-skills")
    vps_flag_on "${SKILLPACK_EGM:-0}" || items+=("elephant-goldfish")
    vps_flag_on "${SKILLPACK_PSTACK:-0}" || items+=("pstack")
    vps_flag_on "${INSTALL_DOCKER:-0}" || items+=("Docker")
    vps_flag_on "${INSTALL_DASHBOARD:-0}" || items+=("Status dashboard")
    vps_flag_on "${INSTALL_NODE_LTS:-0}" || items+=("Node LTS")
    vps_flag_on "${STAGE_DEEPSEEK_SUPERAGENT:-0}" || items+=("DeepSeek")
    vps_review_join "${items[@]}"
}

vps_menu_snapshot_names() {
    vps_menu_managed_names
    printf '%s\n' INSTALL_TAILSCALE INSTALL_TUI_TOOLS VPS_USER VPS_HOSTNAME SSH_ID SSH_GH_USER VPS_PRESET TAILSCALE_AUTHKEY
}

vps_menu_snapshot() {
    local name
    declare -gA VPS_MENU_SNAP_SET=()
    declare -gA VPS_MENU_SNAP_VAL=()
    VPS_MENU_SNAPSHOT_READY=1
    while IFS= read -r name; do
        [[ -n "$name" ]] || continue
        if [[ -n "${!name+x}" ]]; then
            VPS_MENU_SNAP_SET["$name"]=1
            VPS_MENU_SNAP_VAL["$name"]="${!name}"
        else
            VPS_MENU_SNAP_SET["$name"]=0
        fi
    done < <(vps_menu_snapshot_names)
}

vps_menu_restore_snapshot() {
    local name
    [[ "${VPS_MENU_SNAPSHOT_READY:-0}" == "1" ]] || return 0
    while IFS= read -r name; do
        [[ -n "$name" ]] || continue
        if [[ "${VPS_MENU_SNAP_SET[$name]:-0}" == "1" ]]; then
            printf -v "$name" '%s' "${VPS_MENU_SNAP_VAL[$name]}"
        else
            unset "$name"
        fi
    done < <(vps_menu_snapshot_names)
}

vps_menu_term_cols() {
    local cols=80
    if [[ -n "${COLUMNS:-}" && "${COLUMNS}" =~ ^[0-9]+$ ]]; then
        cols="$COLUMNS"
    elif command -v tput >/dev/null 2>&1; then
        cols="$(tput cols 2>/dev/null || echo 80)"
    fi
    [[ "$cols" =~ ^[0-9]+$ ]] || cols=80
    if (( cols > 78 )); then cols=78; fi
    if (( cols < 40 )); then cols=40; fi
    printf '%s\n' "$cols"
}

vps_menu_term_lines() {
    local lines=24
    if [[ -n "${LINES:-}" && "${LINES}" =~ ^[0-9]+$ ]]; then
        lines="$LINES"
    elif command -v tput >/dev/null 2>&1; then
        lines="$(tput lines 2>/dev/null || echo 24)"
    fi
    [[ "$lines" =~ ^[0-9]+$ ]] || lines=24
    if (( lines > 22 )); then lines=22; fi
    if (( lines < 12 )); then lines=12; fi
    printf '%s\n' "$lines"
}

vps_menu_wrap() {
    local width
    width="$(vps_menu_term_cols)"
    if command -v fold >/dev/null 2>&1; then
        fold -s -w "$width"
    else
        cat
    fi
}

vps_menu_msg() {
    local text="$1" cols lines
    cols="$(vps_menu_term_cols)"
    lines="$(vps_menu_term_lines)"
    if vps_ui_whiptail; then
        whiptail --title "VPSsetup ${VPS_SETUP_REF:-main}" --scrolltext --msgbox "$text" "$lines" "$cols" </dev/tty || true
        return 0
    fi
    printf '%s\n' "$text" | vps_menu_wrap >/dev/tty
}

# inherit or unset follows INSTALL_TOOLS. Gemini and ICSDS default to 0.
vps_resolve_inherit() {
    local name val tools="${INSTALL_TOOLS:-0}"
    for name in INSTALL_CLI_TOOLS INSTALL_OPENCODE INSTALL_CRUSH_CLI INSTALL_CODEX \
        INSTALL_CLAUDE_CODE INSTALL_CLAUDE_STATUSLINE INSTALL_TMUXAI INSTALL_OLLAMA; do
        val="${!name-}"
        if [[ -z "$val" || "$val" == "inherit" ]]; then
            printf -v "$name" '%s' "$tools"
        fi
    done
    : "${INSTALL_GEMINI_CLI:=0}"
    : "${INSTALL_OMP:=0}"
    : "${INSTALL_MINI_SWE_AGENT:=0}"
    : "${INSTALL_PI:=0}"
    : "${INSTALL_PI_DURABLE:=0}"
    : "${INSTALL_PI_ROAM:=0}"
    : "${HARNESS_SOURCE:=upstream}"
    : "${PI_ROAM_MODE:=manual}"
    : "${INSTALL_ICSDS:=0}"
    : "${ICSDS_SCOPE:=user}"
    : "${ICSDS_SOURCE:=vendored}"
    : "${ICSDS_REF:=master}"
    if [[ -n "${ICSDS_REPO:-}" && "${ICSDS_SOURCE}" == "vendored" && -z "${ICSDS_SOURCE_EXPLICIT:-}" ]]; then
        ICSDS_SOURCE=repo
    fi
    INSTALL_TOOLS_EFFECTIVE=0
    for name in INSTALL_CLI_TOOLS INSTALL_OPENCODE INSTALL_CRUSH_CLI INSTALL_CODEX \
        INSTALL_CLAUDE_CODE INSTALL_CLAUDE_STATUSLINE INSTALL_TMUXAI INSTALL_OLLAMA \
        INSTALL_GEMINI_CLI INSTALL_OMP INSTALL_MINI_SWE_AGENT INSTALL_PI \
        INSTALL_PI_DURABLE INSTALL_PI_ROAM; do
        if [[ "${!name}" == "1" ]]; then
            # shellcheck disable=SC2034
            INSTALL_TOOLS_EFFECTIVE=1
        fi
    done
}

vps_apply_brew_dependencies() {
    local need_brew=0
    if [[ "${INSTALL_TOOLS:-0}" == "1" ]]; then
        INSTALL_BREW=1
        INSTALL_BREW_PACKAGES=1
        need_brew=1
    fi
    if [[ "${INSTALL_BREW_PACKAGES:-0}" == "1" || "${INSTALL_CLI_TOOLS:-0}" == "1" \
        || "${INSTALL_OPENCODE:-0}" == "1" || "${INSTALL_CRUSH_CLI:-0}" == "1" \
        || "${INSTALL_CODEX:-0}" == "1" || "${INSTALL_GEMINI_CLI:-0}" == "1" \
        || "${INSTALL_PI:-0}" == "1" || "${INSTALL_PI_DURABLE:-0}" == "1" \
        || "${INSTALL_PI_ROAM:-0}" == "1" \
        || "${SKILLPACK_ECC:-0}" == "1" ]]; then
        need_brew=1
    fi
    if [[ "${SKILLPACK_ECC:-0}" == "1" ]]; then
        # shellcheck disable=SC2034
        VPS_ENSURE_NODE=1
    fi
    if [[ "${INSTALL_VIBECODE_CRUSH:-0}" == "1" && "${CRUSH_CONFIG_ONLY:-0}" != "1" ]]; then
        need_brew=1
    fi
    if [[ "$need_brew" == "1" ]]; then
        INSTALL_BREW=1
    fi
}

# One line of plain-menu input. Items are "id". Selection is a space-separated
# list of currently on ids in $2 (nameref not required: print the result).
# $1 input line, remaining args are ids in order. Current state is $VPS_PLAIN_STATE
# as space-padded " id ".
vps_plain_apply_input() {
    local line="$1"
    shift
    local -a ids=("$@")
    local -A on=()
    local id tok
    for id in $VPS_PLAIN_STATE; do
        [[ -n "$id" ]] && on["$id"]=1
    done
    if [[ -z "${line// }" ]]; then
        :
    elif [[ "$line" == "a" || "$line" == "A" ]]; then
        on=()
        for id in "${ids[@]}"; do
            on["$id"]=1
        done
    elif [[ "$line" == "n" || "$line" == "N" ]]; then
        on=()
    else
        for tok in $line; do
            if [[ "$tok" =~ ^[0-9]+$ ]] && (( tok >= 1 && tok <= ${#ids[@]} )); then
                id="${ids[$((tok - 1))]}"
                if [[ -n "${on[$id]:-}" ]]; then
                    unset "on[$id]"
                else
                    on["$id"]=1
                fi
            fi
        done
    fi
    local out=""
    for id in "${ids[@]}"; do
        if [[ -n "${on[$id]:-}" ]]; then
            out+="$id "
        fi
    done
    printf '%s' "${out% }"
}

vps_plain_checklist() {
    local title="$1"
    shift
    local -a ids=() labels=()
    local item id label i line chosen rc
    for item in "$@"; do
        id="${item%%|*}"
        label="${item#*|}"
        ids+=("$id")
        labels+=("$label")
    done
    while true; do
        if [[ "${VPS_MENU_ACTIVE_ENGINE:-plain}" == "whiptail" ]] && command -v whiptail >/dev/null 2>&1; then
            local -a args=()
            local on
            args=()
            for i in "${!ids[@]}"; do
                on=OFF
                case " $VPS_PLAIN_STATE " in
                    *" ${ids[$i]} "*) on=ON ;;
                esac
                args+=("${ids[$i]}" "${labels[$i]}" "$on")
            done
            set +e
            chosen="$(whiptail --title "VPSsetup ${VPS_SETUP_REF:-main}" --checklist "$title" "$(vps_menu_term_lines)" "$(vps_menu_term_cols)" 12 "${args[@]}" 3>&1 1>&2 2>&3 </dev/tty)"
            rc=$?
            set -e
            if (( rc == 255 )); then
                echo "WARN: whiptail failed; using plain prompts." >&2
                VPS_MENU_ACTIVE_ENGINE=plain
            elif (( rc != 0 )); then
                printf '%s' __BACK__
                return 0
            else
                chosen="${chosen//\"/}"
                printf '%s' "$chosen"
                return 0
            fi
        fi
        {
            echo "VPSsetup: $title"
            for i in "${!ids[@]}"; do
                local mark=" "
                case " $VPS_PLAIN_STATE " in
                    *" ${ids[$i]} "*) mark="x" ;;
                esac
                printf '%d [%s] %s\n' "$((i + 1))" "$mark" "${labels[$i]}"
            done
            echo "Type numbers to toggle (a=all, n=none, b=back, ?=help, Enter keeps the selection)."
        } >/dev/tty
        IFS= read -r line </dev/tty || line=""
        if [[ "$line" == "b" || "$line" == "B" ]]; then
            printf '%s' __BACK__
            return 0
        fi
        if [[ "$line" == "?" || "$line" == "h" || "$line" == "H" ]]; then
            vps_menu_msg "$(vps_preset_help_text)"
            continue
        fi
        vps_plain_apply_input "$line" "${ids[@]}"
        return 0
    done
}

vps_tar_member_name_unsafe() {
    local name="$1" part
    local -a parts=()
    name="${name#./}"
    while [[ "$name" == */ ]]; do name="${name%/}"; done
    [[ -z "$name" ]] && return 1
    [[ "$name" == /* || "$name" == "~"* ]] && return 0
    IFS='/' read -ra parts <<< "$name"
    for part in "${parts[@]}"; do
        [[ "$part" == ".." ]] && return 0
    done
    return 1
}

vps_tar_link_escapes() {
    local member="$1" target="$2" base combined part
    local -a parts=() stack=()
    [[ "$target" == /* || "$target" == "~"* ]] && return 0
    base="${member%/*}"
    [[ "$member" != */* ]] && base=""
    if [[ -n "$base" ]]; then combined="$base/$target"; else combined="$target"; fi
    IFS='/' read -ra parts <<< "$combined"
    for part in "${parts[@]}"; do
        [[ -z "$part" || "$part" == "." ]] && continue
        if [[ "$part" == ".." ]]; then
            if [[ ${#stack[@]} -eq 0 ]]; then
                return 0
            fi
            unset 'stack[-1]'
        else
            stack+=("$part")
        fi
    done
    return 1
}

vps_tar_is_safe() {
    local tarfile="$1" line type rest member target name
    [[ -s "$tarfile" ]] || return 1
    while IFS= read -r name; do
        if vps_tar_member_name_unsafe "$name"; then
            echo "ERROR: unsafe path in archive: $name" >&2
            return 1
        fi
    done < <(LC_ALL=C tar -tzf "$tarfile")
    while IFS= read -r line; do
        [[ -z "$line" ]] && continue
        if [[ ! "$line" =~ ^([a-zA-Z-])[^[:space:]]+[[:space:]]+[^[:space:]]+[[:space:]]+[0-9,]+[[:space:]]+[0-9]{4}-[0-9]{2}-[0-9]{2}[[:space:]]+[0-9:]+[[:space:]]+(.*)$ ]]; then
            echo "ERROR: unreadable archive listing: $line" >&2
            return 1
        fi
        type="${BASH_REMATCH[1]}"
        rest="${BASH_REMATCH[2]}"
        case "$type" in
            h|b|c)
                echo "ERROR: unsafe archive member ($type): $rest" >&2
                return 1
                ;;
            l)
                member="${rest%% -> *}"
                target="${rest#* -> }"
                if [[ "$target" == "$rest" ]] || vps_tar_link_escapes "$member" "$target"; then
                    echo "ERROR: unsafe archive symlink: $member -> $target" >&2
                    return 1
                fi
                ;;
        esac
    done < <(LC_ALL=C tar -tvzf "$tarfile")
    return 0
}

# Menu-managed names. Token and secret names are refused by persist_env_assignment.
# Ask which third-party skillpacks to install. Cancel returns 1.
vps_menu_ask_skillpacks() {
    local engine="$1" result profile hooks chosen
    VPS_PLAIN_STATE=""
    [[ "${SKILLPACK_MATTPOCOCK:-0}" == "1" ]] && VPS_PLAIN_STATE+="mattpocock "
    [[ "${SKILLPACK_ECC:-0}" == "1" ]] && VPS_PLAIN_STATE+="ecc "
    [[ "${SKILLPACK_AGENCY:-0}" == "1" ]] && VPS_PLAIN_STATE+="agency-agents"
    if [[ "$engine" == "whiptail" ]] && command -v whiptail >/dev/null 2>&1; then
        local matt_on=OFF ecc_on=OFF agency_on=OFF
        [[ "${SKILLPACK_MATTPOCOCK:-0}" == "1" ]] && matt_on=ON
        [[ "${SKILLPACK_ECC:-0}" == "1" ]] && ecc_on=ON
        [[ "${SKILLPACK_AGENCY:-0}" == "1" ]] && agency_on=ON
        if ! chosen="$(whiptail --title "VPSsetup ${VPS_SETUP_REF:-}" --checklist \
            "Third-party skillpacks. ECC profile full is large." 18 78 8 \
            mattpocock "Matt Pocock skills (MIT, v1.3.2)" "$matt_on" \
            ecc "Everything Claude Code (MIT, v2.2.3)" "$ecc_on" \
            agency-agents "The Agency agents (MIT, pinned commit)" "$agency_on" \
            3>&1 1>&2 2>&3 </dev/tty)"; then
            return 1
        fi
        SKILLPACK_MATTPOCOCK=0
        SKILLPACK_ECC=0
        SKILLPACK_AGENCY=0
        [[ "$chosen" == *mattpocock* ]] && SKILLPACK_MATTPOCOCK=1
        [[ "$chosen" == *ecc* ]] && SKILLPACK_ECC=1
        [[ "$chosen" == *agency-agents* ]] && SKILLPACK_AGENCY=1
    elif [[ "$engine" == "plain" ]]; then
        result="$(vps_plain_checklist "Third-party skillpacks" \
            "mattpocock|Matt Pocock skills, MIT, tag v1.3.2" \
            "ecc|Everything Claude Code, MIT, tag v2.2.3 (profile full is large)" \
            "agency-agents|The Agency agents, MIT, pinned commit")"
        SKILLPACK_MATTPOCOCK=0
        SKILLPACK_ECC=0
        SKILLPACK_AGENCY=0
        [[ " $result " == *" mattpocock "* ]] && SKILLPACK_MATTPOCOCK=1
        [[ " $result " == *" ecc "* ]] && SKILLPACK_ECC=1
        [[ " $result " == *" agency-agents "* ]] && SKILLPACK_AGENCY=1
        if [[ "${SKILLPACK_ECC}" == "1" ]]; then
            echo "ECC profile [${ECC_PROFILE:-core}] (minimal, opencode, core, developer, security, research, full):" >/dev/tty
            IFS= read -r profile </dev/tty || profile=""
            [[ -n "${profile:-}" ]] && ECC_PROFILE="$profile"
            if [[ "$ECC_PROFILE" == "full" ]]; then
                echo "WARN: ECC profile full installs about 1000 skills." >/dev/tty
            fi
            echo "Enable ECC Claude hooks? They run commands automatically. [y/N]" >/dev/tty
            IFS= read -r hooks </dev/tty || hooks=""
            if [[ "${hooks:-}" =~ ^[Yy] ]]; then
                ECC_CLAUDE_HOOKS=on
            else
                ECC_CLAUDE_HOOKS=off
            fi
        fi
    fi
    if [[ "${ECC_PROFILE:-core}" == "full" && "${SKILLPACK_ECC:-0}" == "1" && "$engine" == "whiptail" ]]; then
        echo "WARN: ECC profile full installs about 1000 skills." >&2
    fi
}

vps_menu_managed_names() {
    printf '%s\n' \
        INSTALL_BREW INSTALL_BREW_PACKAGES INSTALL_TOOLS INSTALL_CLI_TOOLS \
        INSTALL_OPENCODE INSTALL_CRUSH_CLI INSTALL_CODEX INSTALL_CLAUDE_CODE \
        INSTALL_CLAUDE_STATUSLINE INSTALL_TMUXAI INSTALL_OLLAMA INSTALL_GEMINI_CLI \
        INSTALL_OMP INSTALL_MINI_SWE_AGENT INSTALL_PI INSTALL_PI_DURABLE INSTALL_PI_ROAM \
        HARNESS_SOURCE PI_ROAM_MODE \
        INSTALL_ICSDS INSTALL_VIBECODE_CRUSH INSTALL_DASHBOARD INSTALL_DOCKER INSTALL_NODE_LTS \
        INSTALL_TAILSCALE INSTALL_TUI_TOOLS STAGE_DEEPSEEK_SUPERAGENT INSTALL_SKILLPACKS \
        BREW_PACKAGES ICSDS_SCOPE ICSDS_SOURCE ICSDS_REPO ICSDS_REF \
        ICSDS_TOKEN_FILE ICSDS_PROJECT_SCAFFOLD_DIR \
        CRUSH_MCP_PROFILE CRUSH_LSP_PROFILE CRUSH_INSTALL_ROOT \
        VPS_MENU_UI SKILLPACKS_EXTRA_MANIFEST \
        SKILLPACK_MATTPOCOCK MATTPOCOCK_SKILLS_REF SKILLPACK_ECC \
        ECC_PROFILE ECC_REF ECC_CLAUDE_HOOKS SKILLPACK_AGENCY AGENCY_AGENTS_REF \
        SKILLPACK_WSHOBSON WSHOBSON_AGENTS_REF WSHOBSON_PLUGINS \
        SKILLPACK_DESIGN VPS_DESIGN_SKILLS \
        SKILLPACK_WORKFLOW_PLUS VPS_WORKFLOW_PLUS_SKILLS \
        SKILLPACK_MARKETING VPS_MARKETING_SKILLS \
        SKILLPACK_DOCS_CREATIVE VPS_DOCS_CREATIVE_SKILLS \
        SKILLPACK_DESIGN_MOTION VPS_DESIGN_MOTION_SKILLS \
        SKILLPACK_NATIVE_GUIDES VPS_NATIVE_GUIDES_SKILLS \
        SKILLPACK_AGENT_SKILLS SKILLPACK_SECURITY_AUDIT SKILLPACK_OBSIDIAN \
        SKILLPACK_EGM SKILLPACK_PSTACK SKILLPACK_SOURCE
}

vps_node_major_of() {
    local bin="$1" ver major
    ver="$("$bin" -v 2>/dev/null || true)"
    ver="${ver#v}"
    major="${ver%%.*}"
    [[ "$major" =~ ^[0-9]+$ ]] || return 1
    printf '%s\n' "$major"
}

# /opt/vps holds the Node prefix and ECC checkouts. The admin user runs git,
# npm, and node from those paths, so the directories must stay traversable.
# vps-init.sh sets umask 077: mkdir -p then creates mode 700, and uutils
# install -d on Ubuntu 26.04 applies that umask to parent directories.
# GNU install -d does not reopen an existing parent. Sensitive files stay
# outside this prefix (/etc/vps, SSH keys, home directories).
vps_prepare_opt_vps() {
    if [[ -L /opt/vps ]]; then
        echo "ERROR: /opt/vps is a symlink; refusing to change it." >&2
        return 1
    fi
    install -d -m 755 /opt/vps
    chown root:root /opt/vps
    chmod 755 /opt/vps
    if [[ -d /opt/vps/node && ! -L /opt/vps/node ]]; then
        chmod 755 /opt/vps/node
        # tar applies umask, so a 077 extract can leave node/npm unreadable.
        # Do not follow symlinks out of the prefix.
        find -P /opt/vps/node -type d -exec chmod 755 {} +
        find -P /opt/vps/node -type f -exec chmod a+r {} +
        find -P /opt/vps/node -type f -perm -u+x -exec chmod a+x {} +
    fi
}

# Shared installer payload under /usr/local must stay readable by the admin
# user. vps-init.sh sets umask 077, so mkdir -p leaves these trees mode 700
# and cp -f leaves scripts mode 600/700. Secrets stay in /etc/vps and home
# directories; this helper never touches those paths.
vps_open_shared_tree() {
    local path="$1"
    [[ -n "$path" && -e "$path" ]] || return 0
    if [[ -L "$path" ]]; then
        echo "ERROR: $path is a symlink; refusing to change it." >&2
        return 1
    fi
    if [[ -d "$path" ]]; then
        find -P "$path" -type d -exec chmod 755 {} +
        find -P "$path" -type f -perm -u+x -exec chmod 755 {} +
        find -P "$path" -type f ! -perm -u+x -exec chmod 644 {} +
    elif [[ -f "$path" ]]; then
        if [[ -x "$path" ]]; then
            chmod 755 "$path"
        else
            chmod 644 "$path"
        fi
    fi
}

vps_prepare_shared_payload() {
    local lib="${VPS_LIB_DIR:-/usr/local/lib/vpssetup}"
    local share="${VPS_SHARE_DIR:-/usr/local/share/vpssetup}"
    vps_open_shared_tree "$lib" || return 1
    vps_open_shared_tree "$share" || return 1
}

vps_best_node_bin() {
    if [[ -x /opt/vps/node/bin/node ]]; then
        printf '%s\n' /opt/vps/node/bin/node
        return 0
    fi
    if [[ -x /home/linuxbrew/.linuxbrew/bin/node ]]; then
        printf '%s\n' /home/linuxbrew/.linuxbrew/bin/node
        return 0
    fi
    command -v node 2>/dev/null || true
}

# ECC and other Node harnesses need Node >= 18. Homebrew node is preferred.
# Otherwise install the Node 20 tarball under /opt/vps/node and leave /usr/bin/node
# (the distro package) untouched. NodeSource is not used because it replaces that package.
vps_ensure_node_18() {
    local bin major
    bin="$(vps_best_node_bin || true)"
    major=0
    if [[ -n "$bin" ]]; then
        major="$(vps_node_major_of "$bin" || echo 0)"
    fi
    if (( major >= 18 )); then
        local npm_beside
        npm_beside="$(dirname "$bin")/npm"
        if [[ -x "$npm_beside" ]] || command -v npm >/dev/null 2>&1; then
            echo "Node $($bin -v) is new enough."
            # A previous run may have left /opt/vps mode 700.
            if [[ -e /opt/vps ]]; then
                vps_prepare_opt_vps
            fi
            return 0
        fi
        echo "Node $($bin -v) has no npm beside it."
    elif [[ -n "$bin" ]]; then
        echo "Node $($bin -v) is older than 18."
    else
        echo "Node is not installed."
    fi
    if [[ -x /home/linuxbrew/.linuxbrew/bin/brew && -n "${VPS_USER:-}" ]]; then
        echo "Installing Homebrew node. The distro nodejs package is left in place. BREW_PACKAGES is not rewritten."
        sudo -Hu "$VPS_USER" bash -s <<'EOF'
cd "$HOME"
eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv bash)"
brew install node </dev/null
EOF
        return 0
    fi
    local dest="/opt/vps/node" tmp
    echo "Homebrew is off. Installing Node.js 20.19.2 under $dest. /usr/bin/node is not replaced."
    tmp="$(mktemp -d)"
    # shellcheck disable=SC2034
    VPS_NODE_TMP="$tmp"
    if ! curl -fLsS "https://nodejs.org/dist/v20.19.2/node-v20.19.2-linux-x64.tar.xz" \
        -o "$tmp/node.tar.xz" </dev/null; then
        rm -rf "$tmp"
        unset VPS_NODE_TMP
        return 1
    fi
    vps_prepare_opt_vps
    mkdir -p "$dest"
    tar -xJf "$tmp/node.tar.xz" -C "$dest" --strip-components=1
    vps_prepare_opt_vps
    rm -rf "$tmp"
    unset VPS_NODE_TMP
    cat > /etc/profile.d/vps-node.sh <<'EOF'
if [ -x /opt/vps/node/bin/node ]; then
  case ":$PATH:" in
    *:/opt/vps/node/bin:*) ;;
    *) export PATH="/opt/vps/node/bin:$PATH" ;;
  esac
fi
EOF
    chmod 644 /etc/profile.d/vps-node.sh
}

vps_brew_catalog() {
    printf '%s\n' \
        starship eza tealdeer zoxide btop fd ripgrep bat git-delta lazygit glow \
        ranger jq yq fzf gh node oven-sh/bun/bun pnpm yarn go chafa csvlens
}

vps_menu_say() { printf '%s\n' "$@" >/dev/tty; }

vps_menu_read() {
    local line=""
    IFS= read -r line </dev/tty || true
    printf '%s' "$line"
}

vps_menu_summary() {
    cat <<EOF
VPSsetup ${VPS_SETUP_REF:-main}
preset=${VPS_PRESET:-custom}
user=${VPS_USER:-} hostname=${VPS_HOSTNAME:-auto} sshid=${SSH_ID:-}
Enabled: $(vps_review_enabled_line)
Skipped: $(vps_review_skipped_line)
tailscale=${INSTALL_TAILSCALE:-1} tui=${INSTALL_TUI_TOOLS:-1}
brew=${INSTALL_BREW:-0} packages=${BREW_PACKAGES:-}
claude=${INSTALL_CLAUDE_CODE:-0} statusline=${INSTALL_CLAUDE_STATUSLINE:-0}
codex=${INSTALL_CODEX:-0} opencode=${INSTALL_OPENCODE:-0}
crush_cli=${INSTALL_CRUSH_CLI:-0} crush_config=${INSTALL_VIBECODE_CRUSH:-0}
tmuxai=${INSTALL_TMUXAI:-0} gemini=${INSTALL_GEMINI_CLI:-0} ollama=${INSTALL_OLLAMA:-0}
omp=${INSTALL_OMP:-0} mini_swe=${INSTALL_MINI_SWE_AGENT:-0} pi=${INSTALL_PI:-0} pi_durable=${INSTALL_PI_DURABLE:-0} pi_roam=${INSTALL_PI_ROAM:-0} harness_source=${HARNESS_SOURCE:-upstream} pi_roam_mode=${PI_ROAM_MODE:-manual}
icsds=${INSTALL_ICSDS:-0} source=${ICSDS_SOURCE:-vendored} repo=${ICSDS_REPO:-} ref=${ICSDS_REF:-}
skillpacks=${INSTALL_SKILLPACKS:-} mattpocock=${SKILLPACK_MATTPOCOCK:-0} ecc=${SKILLPACK_ECC:-0} agency=${SKILLPACK_AGENCY:-0} wshobson=${SKILLPACK_WSHOBSON:-0} wshobson_plugins=${WSHOBSON_PLUGINS:-starter} design=${SKILLPACK_DESIGN:-0} design_skills=${VPS_DESIGN_SKILLS:-none} extra_workflow=${SKILLPACK_WORKFLOW_PLUS:-0} extra_marketing=${SKILLPACK_MARKETING:-0} extra_docs=${SKILLPACK_DOCS_CREATIVE:-0} extra_motion=${SKILLPACK_DESIGN_MOTION:-0} extra_guides=${SKILLPACK_NATIVE_GUIDES:-0} agent_skills=${SKILLPACK_AGENT_SKILLS:-0} security_audit=${SKILLPACK_SECURITY_AUDIT:-0} obsidian=${SKILLPACK_OBSIDIAN:-0} egm=${SKILLPACK_EGM:-0} pstack=${SKILLPACK_PSTACK:-0} skillpack_source=${SKILLPACK_SOURCE:-vendored} profile=${ECC_PROFILE:-core} hooks=${ECC_CLAUDE_HOOKS:-off}
docker=${INSTALL_DOCKER:-0} dashboard=${INSTALL_DASHBOARD:-0} node_lts=${INSTALL_NODE_LTS:-0} deepseek=${STAGE_DEEPSEEK_SUPERAGENT:-0}
Nothing is installed until you choose Install. Back returns to Custom with these choices pre-selected. Cancel writes nothing.
Unchecking a skillpack, a design skill, or a wshobson plugin removes the files that item installed when they still match the install record. Other unchecked items stay installed. An edited file is left in place. A token is never written to bootstrap.env.
EOF
}

vps_menu_sync_from_selection() {
    local kind="$1" selected="$2" id
    case "$kind" in
        brew)
            BREW_PACKAGES=""
            INSTALL_CLI_TOOLS=0
            for id in $selected; do
                BREW_PACKAGES+="$id "
                if [[ "$id" == "chafa" || "$id" == "csvlens" ]]; then
                    INSTALL_CLI_TOOLS=1
                fi
            done
            BREW_PACKAGES="${BREW_PACKAGES% }"
            if [[ -n "$BREW_PACKAGES" ]]; then
                INSTALL_BREW=1
                INSTALL_BREW_PACKAGES=1
            else
                INSTALL_BREW_PACKAGES=0
            fi
            ;;
        harness)
            INSTALL_CLAUDE_CODE=0
            INSTALL_CLAUDE_STATUSLINE=0
            INSTALL_CODEX=0
            INSTALL_OPENCODE=0
            INSTALL_CRUSH_CLI=0
            INSTALL_VIBECODE_CRUSH=0
            INSTALL_TMUXAI=0
            INSTALL_GEMINI_CLI=0
            INSTALL_OMP=0
            INSTALL_MINI_SWE_AGENT=0
            INSTALL_PI=0
            INSTALL_PI_DURABLE=0
            INSTALL_PI_ROAM=0
            INSTALL_OLLAMA=0
            for id in $selected; do
                case "$id" in
                    claude) INSTALL_CLAUDE_CODE=1; INSTALL_CLAUDE_STATUSLINE=1 ;;
                    statusline) INSTALL_CLAUDE_STATUSLINE=1 ;;
                    codex) INSTALL_CODEX=1 ;;
                    opencode) INSTALL_OPENCODE=1 ;;
                    crush-cli) INSTALL_CRUSH_CLI=1 ;;
                    crush-config) INSTALL_VIBECODE_CRUSH=1 ;;
                    tmuxai) INSTALL_TMUXAI=1 ;;
                    gemini) INSTALL_GEMINI_CLI=1 ;;
                    omp) INSTALL_OMP=1 ;;
                    mini-swe-agent) INSTALL_MINI_SWE_AGENT=1 ;;
                    pi) INSTALL_PI=1 ;;
                    pi-durable) INSTALL_PI_DURABLE=1 ;;
                    pi-roam) INSTALL_PI_ROAM=1 ;;
                    ollama) INSTALL_OLLAMA=1 ;;
                esac
            done
            ;;
        packs)
            INSTALL_SKILLPACKS=""
            SKILLPACK_MATTPOCOCK=0
            SKILLPACK_ECC=0
            SKILLPACK_AGENCY=0
            SKILLPACK_WSHOBSON=0
            SKILLPACK_DESIGN=0
            SKILLPACK_AGENT_SKILLS=0
            SKILLPACK_SECURITY_AUDIT=0
            SKILLPACK_OBSIDIAN=0
            SKILLPACK_EGM=0
            SKILLPACK_PSTACK=0
            local extra_skillpacks_on=0
            for id in $selected; do
                case "$id" in
                    icsds-core|vps-ops|agent-skills|security-audit|obsidian-skills|elephant-goldfish|pstack)
                        INSTALL_SKILLPACKS+="$id "
                        ;;
                    mattpocock) SKILLPACK_MATTPOCOCK=1 ;;
                    ecc) SKILLPACK_ECC=1 ;;
                    agency-agents) SKILLPACK_AGENCY=1 ;;
                    wshobson) SKILLPACK_WSHOBSON=1 ;;
                    design-skills) SKILLPACK_DESIGN=1 ;;
                    extra-skillpacks) extra_skillpacks_on=1 ;;
                esac
            done
            [[ " ${INSTALL_SKILLPACKS} " == *" agent-skills "* ]] && SKILLPACK_AGENT_SKILLS=1
            [[ " ${INSTALL_SKILLPACKS} " == *" security-audit "* ]] && SKILLPACK_SECURITY_AUDIT=1
            [[ " ${INSTALL_SKILLPACKS} " == *" obsidian-skills "* ]] && SKILLPACK_OBSIDIAN=1
            [[ " ${INSTALL_SKILLPACKS} " == *" elephant-goldfish "* ]] && SKILLPACK_EGM=1
            [[ " ${INSTALL_SKILLPACKS} " == *" pstack "* ]] && SKILLPACK_PSTACK=1
            INSTALL_SKILLPACKS="${INSTALL_SKILLPACKS% }"
            if [[ "${SKILLPACK_DESIGN:-0}" != "1" ]]; then
                VPS_DESIGN_SKILLS=none
            fi
            if [[ "$extra_skillpacks_on" != "1" ]]; then
                SKILLPACK_WORKFLOW_PLUS=0
                VPS_WORKFLOW_PLUS_SKILLS=none
                SKILLPACK_MARKETING=0
                VPS_MARKETING_SKILLS=none
                SKILLPACK_DOCS_CREATIVE=0
                VPS_DOCS_CREATIVE_SKILLS=none
                SKILLPACK_DESIGN_MOTION=0
                VPS_DESIGN_MOTION_SKILLS=none
                SKILLPACK_NATIVE_GUIDES=0
                VPS_NATIVE_GUIDES_SKILLS=none
            fi
            ;;
        extras)
            INSTALL_DOCKER=0
            INSTALL_DASHBOARD=0
            INSTALL_NODE_LTS=0
            STAGE_DEEPSEEK_SUPERAGENT=0
            for id in $selected; do
                case "$id" in
                    docker) INSTALL_DOCKER=1 ;;
                    dashboard) INSTALL_DASHBOARD=1 ;;
                    node-lts) INSTALL_NODE_LTS=1 ;;
                    deepseek) STAGE_DEEPSEEK_SUPERAGENT=1 ;;
                esac
            done
            ;;
    esac
}

vps_menu_state_for() {
    local kind="$1" id state=""
    case "$kind" in
        brew)
            for id in $(vps_brew_catalog); do
                case " ${BREW_PACKAGES:-} " in
                    *" $id "*) state+="$id " ;;
                esac
            done
            ;;
        harness)
            [[ "${INSTALL_CLAUDE_CODE:-0}" == 1 ]] && state+="claude "
            [[ "${INSTALL_CLAUDE_STATUSLINE:-0}" == 1 ]] && state+="statusline "
            [[ "${INSTALL_CODEX:-0}" == 1 ]] && state+="codex "
            [[ "${INSTALL_OPENCODE:-0}" == 1 ]] && state+="opencode "
            [[ "${INSTALL_CRUSH_CLI:-0}" == 1 ]] && state+="crush-cli "
            [[ "${INSTALL_VIBECODE_CRUSH:-0}" == 1 ]] && state+="crush-config "
            [[ "${INSTALL_TMUXAI:-0}" == 1 ]] && state+="tmuxai "
            [[ "${INSTALL_GEMINI_CLI:-0}" == 1 ]] && state+="gemini "
            [[ "${INSTALL_OMP:-0}" == 1 ]] && state+="omp "
            [[ "${INSTALL_MINI_SWE_AGENT:-0}" == 1 ]] && state+="mini-swe-agent "
            [[ "${INSTALL_PI:-0}" == 1 ]] && state+="pi "
            [[ "${INSTALL_PI_DURABLE:-0}" == 1 ]] && state+="pi-durable "
            [[ "${INSTALL_PI_ROAM:-0}" == 1 ]] && state+="pi-roam "
            [[ "${INSTALL_OLLAMA:-0}" == 1 ]] && state+="ollama "
            ;;
        packs)
            case " ${INSTALL_SKILLPACKS:-} " in
                *" icsds-core "*) state+="icsds-core " ;;
            esac
            case " ${INSTALL_SKILLPACKS:-} " in
                *" vps-ops "*) state+="vps-ops " ;;
            esac
            case " ${INSTALL_SKILLPACKS:-} " in
                *" agent-skills "*) state+="agent-skills " ;;
            esac
            [[ "${SKILLPACK_AGENT_SKILLS:-0}" == 1 ]] && state+="agent-skills "
            case " ${INSTALL_SKILLPACKS:-} " in
                *" security-audit "*) state+="security-audit " ;;
            esac
            [[ "${SKILLPACK_SECURITY_AUDIT:-0}" == 1 ]] && state+="security-audit "
            case " ${INSTALL_SKILLPACKS:-} " in
                *" obsidian-skills "*) state+="obsidian-skills " ;;
            esac
            [[ "${SKILLPACK_OBSIDIAN:-0}" == 1 ]] && state+="obsidian-skills "
            case " ${INSTALL_SKILLPACKS:-} " in
                *" elephant-goldfish "*) state+="elephant-goldfish " ;;
            esac
            [[ "${SKILLPACK_EGM:-0}" == 1 ]] && state+="elephant-goldfish "
            case " ${INSTALL_SKILLPACKS:-} " in
                *" pstack "*) state+="pstack " ;;
            esac
            [[ "${SKILLPACK_PSTACK:-0}" == 1 ]] && state+="pstack "
            [[ "${SKILLPACK_MATTPOCOCK:-0}" == 1 ]] && state+="mattpocock "
            [[ "${SKILLPACK_ECC:-0}" == 1 ]] && state+="ecc "
            [[ "${SKILLPACK_AGENCY:-0}" == 1 ]] && state+="agency-agents "
            case " ${INSTALL_SKILLPACKS:-} " in
                *" agency-agents "*) state+="agency-agents " ;;
            esac
            [[ "${SKILLPACK_WSHOBSON:-0}" == 1 ]] && state+="wshobson "
            case " ${INSTALL_SKILLPACKS:-} " in
                *" wshobson "*) state+="wshobson " ;;
            esac
            if [[ "${SKILLPACK_DESIGN:-0}" == 1 ]] || [[ -n "${VPS_DESIGN_SKILLS:-}" && "${VPS_DESIGN_SKILLS}" != "none" ]]; then
                state+="design-skills "
            fi
            if [[ "${SKILLPACK_WORKFLOW_PLUS:-0}" == 1 || "${SKILLPACK_MARKETING:-0}" == 1 \
                || "${SKILLPACK_DOCS_CREATIVE:-0}" == 1 || "${SKILLPACK_DESIGN_MOTION:-0}" == 1 \
                || "${SKILLPACK_NATIVE_GUIDES:-0}" == 1 \
                || ( -n "${VPS_WORKFLOW_PLUS_SKILLS:-}" && "${VPS_WORKFLOW_PLUS_SKILLS}" != "none" ) \
                || ( -n "${VPS_MARKETING_SKILLS:-}" && "${VPS_MARKETING_SKILLS}" != "none" ) \
                || ( -n "${VPS_DOCS_CREATIVE_SKILLS:-}" && "${VPS_DOCS_CREATIVE_SKILLS}" != "none" ) \
                || ( -n "${VPS_DESIGN_MOTION_SKILLS:-}" && "${VPS_DESIGN_MOTION_SKILLS}" != "none" ) \
                || ( -n "${VPS_NATIVE_GUIDES_SKILLS:-}" && "${VPS_NATIVE_GUIDES_SKILLS}" != "none" ) ]]; then
                state+="extra-skillpacks "
            fi
            ;;
        extras)
            [[ "${INSTALL_DOCKER:-0}" == 1 ]] && state+="docker "
            [[ "${INSTALL_DASHBOARD:-0}" == 1 ]] && state+="dashboard "
            [[ "${INSTALL_NODE_LTS:-0}" == 1 ]] && state+="node-lts "
            [[ "${STAGE_DEEPSEEK_SUPERAGENT:-0}" == 1 ]] && state+="deepseek "
            ;;
        core)
            [[ "${INSTALL_TAILSCALE:-1}" == 1 ]] && state+="tailscale "
            [[ "${INSTALL_TUI_TOOLS:-1}" == 1 ]] && state+="tui-tools "
            ;;
    esac
    printf '%s' "${state% }"
}

vps_ui_whiptail() {
    [[ "${VPS_MENU_ACTIVE_ENGINE:-plain}" == "whiptail" ]] && command -v whiptail >/dev/null 2>&1
}

vps_ui_input() {
    local prompt="$1" default="${2:-}" choice rc=0
    if vps_ui_whiptail; then
        set +e
        choice="$(whiptail --title "VPSsetup ${VPS_SETUP_REF:-main}" --inputbox "$prompt" 10 "$(vps_menu_term_cols)" "$default" 3>&1 1>&2 2>&3 </dev/tty)"
        rc=$?
        set -e
        if (( rc == 255 )); then
            VPS_MENU_ACTIVE_ENGINE=plain
            return 2
        fi
        if (( rc != 0 )); then
            return 1
        fi
        printf '%s' "$choice"
        return 0
    fi
    return 2
}

vps_ui_yesno() {
    local prompt="$1" default="${2:-yes}" rc=0 errexit=0
    local -a extra=()
    # set -e is global. Restore the caller's setting before returning a
    # non-zero status, or a "No" answer aborts the menu.
    [[ $- == *e* ]] && errexit=1
    if vps_ui_whiptail; then
        if [[ "$default" == "no" ]]; then
            extra=(--defaultno)
        fi
        set +e
        whiptail --title "VPSsetup ${VPS_SETUP_REF:-main}" "${extra[@]}" --yesno "$prompt" 12 "$(vps_menu_term_cols)" </dev/tty
        rc=$?
        if (( errexit )); then set -e; else set +e; fi
        if (( rc == 255 )); then
            VPS_MENU_ACTIVE_ENGINE=plain
            return 2
        fi
        return "$rc"
    fi
    return 2
}

vps_menu_preset_default() {
    local preset_default="${VPS_PRESET:-}"
    if [[ -z "$preset_default" ]]; then
        if vps_saved_config_exists && [[ "${new_config:-0}" != "1" ]]; then
            preset_default=saved
        elif [[ "${new_config:-0}" == "1" ]]; then
            preset_default=minimal
        else
            preset_default=custom
        fi
    fi
    case "$preset_default" in
        saved)
            if vps_saved_config_exists; then
                printf '%s\n' saved
            elif [[ "${new_config:-0}" == "1" ]]; then
                printf '%s\n' minimal
            else
                printf '%s\n' custom
            fi
            ;;
        minimal|dev|full-ai|custom|help) printf '%s\n' "$preset_default" ;;
        *) printf '%s\n' minimal ;;
    esac
}

vps_menu_after_preset() {
    if [[ "${new_config:-0}" == "1" ]]; then
        VPS_MENU_NEXT=1
    elif [[ "${VPS_MENU_NAMED_PRESET:-0}" == "1" ]]; then
        VPS_MENU_NEXT=8
    else
        VPS_MENU_NEXT=2
    fi
}

vps_menu_choose_preset() {
    local choice="$1"
    case "$choice" in
        help)
            vps_menu_msg "$(vps_preset_help_text)"
            VPS_MENU_NEXT=0
            ;;
        saved)
            if ! vps_saved_config_exists; then
                vps_menu_msg "No saved config at $(vps_saved_config_path). Saved choices stays unavailable until the first install writes that file. Choose Minimal, Dev, Full AI, Custom, or Help."
                VPS_MENU_NEXT=0
                return 0
            fi
            vps_menu_restore_snapshot
            VPS_PRESET=saved
            VPS_MENU_NAMED_PRESET=1
            vps_menu_after_preset
            ;;
        minimal|dev|full-ai)
            vps_menu_restore_snapshot
            VPS_PRESET="$choice"
            vps_apply_preset "$choice"
            VPS_MENU_NAMED_PRESET=1
            vps_menu_after_preset
            ;;
        custom)
            vps_menu_restore_snapshot
            VPS_PRESET=custom
            VPS_MENU_NAMED_PRESET=0
            vps_menu_after_preset
            ;;
        *)
            VPS_MENU_NEXT=0
            ;;
    esac
}

# Returns the next screen, "install", or "cancel".
vps_menu_plain_screen() {
    local screen="$1" line result
    case "$screen" in
        0)
            if [[ "${VPS_MENU_ACTIVE_ENGINE:-plain}" == "whiptail" ]] && command -v whiptail >/dev/null 2>&1; then
                local choice rc=0
                local -a menu_args=()
                local tag desc
                set +e
                while IFS='|' read -r tag desc; do
                    menu_args+=("$tag" "$desc")
                done < <(vps_preset_menu_items)
                choice="$(whiptail --title "VPSsetup ${VPS_SETUP_REF:-main}" --default-item "$(vps_menu_preset_default)" --menu "$(vps_preset_menu_prompt)" "$(vps_menu_term_lines)" "$(vps_menu_term_cols)" 6 \
                    "${menu_args[@]}" \
                    3>&1 1>&2 2>&3 </dev/tty)"
                rc=$?
                set -e
                if (( rc == 255 )); then
                    VPS_MENU_ACTIVE_ENGINE=plain
                elif (( rc != 0 )); then
                    VPS_MENU_NEXT=cancel
                    return 0
                else
                    vps_menu_choose_preset "$choice"
                    return 0
                fi
            fi
            {
                printf 'VPSsetup %s: preset\n' "${VPS_SETUP_REF:-main}"
                vps_preset_menu_prompt
                local n=1 tag desc
                while IFS='|' read -r tag desc; do
                    printf '%d %s  %s\n' "$n" "$tag" "$desc"
                    n=$((n + 1))
                done < <(vps_preset_menu_items)
                echo "Enter a number, ? for help, or b to cancel. A first install defaults to Minimal."
            } | vps_menu_wrap >/dev/tty
            line="$(vps_menu_read)"
            case "${line:-}" in
                1|saved) vps_menu_choose_preset saved ;;
                2|minimal) vps_menu_choose_preset minimal ;;
                3|dev) vps_menu_choose_preset dev ;;
                4|full-ai) vps_menu_choose_preset full-ai ;;
                5|custom) vps_menu_choose_preset custom ;;
                6|help|\?|h|H) vps_menu_choose_preset help ;;
                b|B|c|cancel) VPS_MENU_NEXT=cancel ;;
                "")
                    vps_menu_choose_preset "$(vps_menu_preset_default)"
                    ;;
                *)
                    VPS_MENU_NEXT=0
                    ;;
            esac
            ;;
        1)
            if vps_ui_whiptail; then
                local answer rc=0
                set +e
                answer="$(vps_ui_input "Admin username. Cancel goes back to Preset." "${VPS_USER:-maha}")"
                rc=$?
                set -e
                if (( rc == 1 )); then VPS_MENU_NEXT=0; return 0; fi
                [[ -n "$answer" ]] && VPS_USER="$answer"
                set +e
                answer="$(vps_ui_input "Hostname (blank keeps auto). Cancel goes back to Preset." "${VPS_HOSTNAME:-}")"
                rc=$?
                set -e
                if (( rc == 1 )); then VPS_MENU_NEXT=0; return 0; fi
                [[ -n "$answer" ]] && VPS_HOSTNAME="$answer"
                set +e
                answer="$(vps_ui_input "SSHID. Cancel goes back to Preset." "${SSH_ID:-mahakoala}")"
                rc=$?
                set -e
                if (( rc == 1 )); then VPS_MENU_NEXT=0; return 0; fi
                [[ -n "$answer" ]] && SSH_ID="$answer"
                set +e
                answer="$(vps_ui_input "GitHub key username. Cancel goes back to Preset." "${SSH_GH_USER:-}")"
                rc=$?
                set -e
                if (( rc == 1 )); then VPS_MENU_NEXT=0; return 0; fi
                [[ -n "$answer" ]] && SSH_GH_USER="$answer"
                if vps_ui_whiptail; then
                    if [[ "${VPS_MENU_NAMED_PRESET:-0}" == "1" ]]; then VPS_MENU_NEXT=8; else VPS_MENU_NEXT=2; fi
                    return 0
                fi
            fi
            vps_menu_say "Identity. Type b to go back to Preset."
            vps_menu_say "Admin username [${VPS_USER:-maha}]:"
            line="$(vps_menu_read)"; [[ "$line" == "b" || "$line" == "B" ]] && { VPS_MENU_NEXT=0; return 0; }
            [[ -n "$line" ]] && VPS_USER="$line"
            vps_menu_say "Hostname [${VPS_HOSTNAME:-auto}]:"
            line="$(vps_menu_read)"; [[ "$line" == "b" || "$line" == "B" ]] && { VPS_MENU_NEXT=0; return 0; }
            [[ -n "$line" ]] && VPS_HOSTNAME="$line"
            vps_menu_say "SSHID [${SSH_ID:-mahakoala}]:"
            line="$(vps_menu_read)"; [[ "$line" == "b" || "$line" == "B" ]] && { VPS_MENU_NEXT=0; return 0; }
            [[ -n "$line" ]] && SSH_ID="$line"
            vps_menu_say "GitHub key username [${SSH_GH_USER:-}]:"
            line="$(vps_menu_read)"; [[ "$line" == "b" || "$line" == "B" ]] && { VPS_MENU_NEXT=0; return 0; }
            [[ -n "$line" ]] && SSH_GH_USER="$line"
            if [[ "${VPS_MENU_NAMED_PRESET:-0}" == "1" ]]; then VPS_MENU_NEXT=8; else VPS_MENU_NEXT=2; fi
            ;;
        2)
            vps_menu_say "Core hardening is always installed: swap, admin user, SSH keys, SSH hardening, UFW, fail2ban, unattended upgrades, delayed root lockdown."
            VPS_PLAIN_STATE="$(vps_menu_state_for core)"
            result="$(vps_plain_checklist "Core toggles" \
                "tailscale|Install Tailscale" \
                "tui-tools|TUI tools (bmon, iftop, vnstat, btm, gping, lsd)")"
            if [[ "$result" == __BACK__ ]]; then
                if [[ "${new_config:-0}" == "1" ]]; then VPS_MENU_NEXT=1; else VPS_MENU_NEXT=0; fi
                return 0
            fi
            INSTALL_TAILSCALE=0
            INSTALL_TUI_TOOLS=0
            [[ " $result " == *" tailscale "* ]] && INSTALL_TAILSCALE=1
            [[ " $result " == *" tui-tools "* ]] && INSTALL_TUI_TOOLS=1
            if [[ "$INSTALL_TAILSCALE" == "1" ]]; then
                if vps_ui_whiptail; then
                    line="$(vps_ui_input "Optional Tailscale auth key. It is used for this run only and is never written to bootstrap.env." "")" || true
                else
                    vps_menu_say "Optional Tailscale auth key (blank to authenticate later). It is used for this run only and is never written to bootstrap.env."
                    line="$(vps_menu_read)"
                fi
                # Used by vps-harden for this run. persist refuses the name.
                # shellcheck disable=SC2034
                [[ -n "$line" ]] && TAILSCALE_AUTHKEY="$line"
            fi
            VPS_MENU_NEXT=3
            ;;
        3)
            VPS_PLAIN_STATE="$(vps_menu_state_for brew)"
            local -a items=() id
            while IFS= read -r id; do items+=("$id|$id"); done < <(vps_brew_catalog)
            result="$(vps_plain_checklist "Homebrew packages" "${items[@]}")"
            if [[ "$result" == __BACK__ ]]; then VPS_MENU_NEXT=2; return 0; fi
            vps_menu_sync_from_selection brew "$result"
            VPS_MENU_NEXT=4
            ;;
        4)
            VPS_PLAIN_STATE="$(vps_menu_state_for harness)"
            result="$(vps_plain_checklist "AI harnesses" \
                "claude|Claude Code" \
                "statusline|Claude Code statusline" \
                "codex|OpenAI Codex CLI" \
                "opencode|opencode" \
                "crush-cli|Crush CLI" \
                "crush-config|Crush vibe-coding config" \
                "tmuxai|tmuxai" \
                "gemini|Gemini CLI (off by default)" \
                "ollama|Ollama" \
                "omp|omp MIT v19.8.11 (off by default)" \
                "mini-swe-agent|mini-swe-agent MIT v3.1.0 (off by default)" \
                "pi|pi MIT v1.11.0 (off by default)" \
                "pi-durable|pi-durable library MIT v1.11.0 (off by default)" \
                "pi-roam|pi-roam MIT v1.11.0 localhost 8799 (off by default)")"
            if [[ "$result" == __BACK__ ]]; then VPS_MENU_NEXT=3; return 0; fi
            vps_menu_sync_from_selection harness "$result"
            if [[ "${INSTALL_OMP:-0}" == "1" || "${INSTALL_MINI_SWE_AGENT:-0}" == "1" || "${INSTALL_PI:-0}" == "1" || "${INSTALL_PI_DURABLE:-0}" == "1" || "${INSTALL_PI_ROAM:-0}" == "1" ]]; then
                if vps_ui_whiptail; then
                    local harness_source_choice=""
                    set +e
                    harness_source_choice="$(whiptail --title "VPSsetup ${VPS_SETUP_REF:-main}" \
                        --default-item "${HARNESS_SOURCE:-upstream}" --menu \
                        "Harness source. Default tries the official provider first." 16 78 3 \
                        upstream "official provider, then MahaKoala fork, then snapshot" \
                        fork "MahaKoala fork, then upstream, then snapshot" \
                        snapshot "vendored mini-swe-agent tree, or omp/pi release checksums" \
                        3>&1 1>&2 2>&3 </dev/tty)"
                    set -e
                    [[ -n "$harness_source_choice" ]] && HARNESS_SOURCE="$harness_source_choice"
                else
                    vps_menu_say "Harness source [${HARNESS_SOURCE:-upstream}] (upstream, fork, or snapshot). Enter keeps the current value."
                    line="$(vps_menu_read)"
                    if [[ -n "$line" ]]; then
                        case "$line" in
                            upstream|fork|snapshot) HARNESS_SOURCE="$line" ;;
                            1) HARNESS_SOURCE=upstream ;;
                            2) HARNESS_SOURCE=fork ;;
                            3) HARNESS_SOURCE=snapshot ;;
                            *) vps_menu_say "WARN: keeping HARNESS_SOURCE=${HARNESS_SOURCE:-upstream}" ;;
                        esac
                    fi
                fi
                : "${HARNESS_SOURCE:=upstream}"
            fi
            if [[ "${INSTALL_PI_ROAM:-0}" == "1" ]]; then
                if vps_ui_whiptail; then
                    local roam_mode_choice=""
                    set +e
                    roam_mode_choice="$(whiptail --title "VPSsetup ${VPS_SETUP_REF:-main}" \
                        --default-item "${PI_ROAM_MODE:-manual}" --menu \
                        "pi-roam start mode. The user service stays on 127.0.0.1:8799." 14 78 2 \
                        manual "install the localhost unit and leave it stopped" \
                        auto "enable and start the localhost user service" \
                        3>&1 1>&2 2>&3 </dev/tty)"
                    set -e
                    [[ -n "$roam_mode_choice" ]] && PI_ROAM_MODE="$roam_mode_choice"
                else
                    vps_menu_say "pi-roam start mode [${PI_ROAM_MODE:-manual}] (manual or auto). Enter keeps the current value."
                    line="$(vps_menu_read)"
                    if [[ -n "$line" ]]; then
                        case "$line" in
                            manual|auto) PI_ROAM_MODE="$line" ;;
                            1) PI_ROAM_MODE=manual ;;
                            2) PI_ROAM_MODE=auto ;;
                            *) vps_menu_say "WARN: keeping PI_ROAM_MODE=${PI_ROAM_MODE:-manual}" ;;
                        esac
                    fi
                fi
                : "${PI_ROAM_MODE:=manual}"
            fi
            VPS_MENU_NEXT=5
            ;;
        5)
            if vps_ui_whiptail; then
                local yn=1 answer icsds_default=no repo_default=no
                [[ "${INSTALL_ICSDS:-0}" == "1" ]] && icsds_default=yes
                [[ "${ICSDS_SOURCE:-vendored}" == "repo" ]] && repo_default=yes
                set +e
                vps_ui_yesno "Install ICSDS shared context for the chosen harnesses? No keeps ICSDS off. Esc goes back." "$icsds_default"
                yn=$?
                set -e
                if (( yn == 2 )) && vps_ui_whiptail; then
                    VPS_MENU_NEXT=4
                    return 0
                fi
                if vps_ui_whiptail; then
                    if (( yn == 0 )); then INSTALL_ICSDS=1; else INSTALL_ICSDS=0; fi
                    if [[ "$INSTALL_ICSDS" == "1" ]]; then
                        set +e
                        vps_ui_yesno "Use your private template repo instead of the built-in generic ICSDS?" "$repo_default"
                        yn=$?
                        set -e
                        if (( yn == 0 )); then
                            ICSDS_SOURCE=repo
                            answer="$(vps_ui_input "Repository" "${ICSDS_REPO:-MahaKoala/icsds-template}")" || true
                            [[ -n "$answer" ]] && ICSDS_REPO="$answer"
                            answer="$(vps_ui_input "Ref" "${ICSDS_REF:-master}")" || true
                            [[ -n "$answer" ]] && ICSDS_REF="$answer"
                            whiptail --title "VPSsetup ${VPS_SETUP_REF:-main}" --msgbox \
                                "Put a read-only token in /etc/vps/icsds.token (chmod 600) or export ICSDS_TOKEN. It is never saved in bootstrap.env." 12 70 </dev/tty || true
                        else
                            ICSDS_SOURCE=vendored
                        fi
                    fi
                    VPS_MENU_NEXT=6
                    return 0
                fi
            fi
            vps_menu_say "Install ICSDS shared context? [y/N] (current ${INSTALL_ICSDS:-0}; Enter keeps it, b=back)"
            line="$(vps_menu_read)"
            if [[ "$line" == "b" || "$line" == "B" ]]; then
                VPS_MENU_NEXT=4
                return 0
            fi
            if [[ -z "$line" ]]; then
                :
            elif [[ "$line" =~ ^[Yy] ]]; then
                INSTALL_ICSDS=1
            else
                INSTALL_ICSDS=0
            fi
            if [[ "$INSTALL_ICSDS" == "1" ]]; then
                vps_menu_say "Source: 1 built-in generic  2 private template repo (current ${ICSDS_SOURCE:-vendored}; Enter keeps it)"
                line="$(vps_menu_read)"
                if [[ -z "$line" ]]; then
                    :
                elif [[ "$line" == "2" ]]; then
                    ICSDS_SOURCE=repo
                    vps_menu_say "Repo [${ICSDS_REPO:-MahaKoala/icsds-template}]:"
                    line="$(vps_menu_read)"; [[ -n "$line" ]] && ICSDS_REPO="$line"
                    vps_menu_say "Ref [${ICSDS_REF:-master}]:"
                    line="$(vps_menu_read)"; [[ -n "$line" ]] && ICSDS_REF="$line"
                    vps_menu_say "Put a read-only token in /etc/vps/icsds.token (chmod 600) or export ICSDS_TOKEN. The token is never saved in bootstrap.env."
                else
                    ICSDS_SOURCE=vendored
                fi
            fi
            VPS_MENU_NEXT=6
            ;;
        6)
            VPS_PLAIN_STATE="$(vps_menu_state_for packs)"
            result="$(vps_plain_checklist "Skillpacks" \
                "icsds-core|ICSDS core" \
                "vps-ops|VPS ops" \
                "agent-skills|Addy Osmani agent skills MIT 0.6.20" \
                "security-audit|Cloudflare security audit MIT pinned commit" \
                "obsidian-skills|Obsidian skills MIT pinned commit" \
                "elephant-goldfish|Elephant-Goldfish Model Apache-2.0 0.2.0" \
                "pstack|pstack MIT plugin 0.15.51" \
                "mattpocock|Matt Pocock skills MIT v1.3.2" \
                "ecc|Everything Claude Code MIT v2.2.3" \
                "agency-agents|The Agency agents MIT pinned commit" \
                "wshobson|wshobson/agents MIT starter plugins" \
                "design-skills|Design skills, pick which, off by default" \
                "extra-skillpacks|Extra skillpacks by category (workflow, marketing, documents, motion, guides) [off]")"
            if [[ "$result" == __BACK__ ]]; then VPS_MENU_NEXT=5; return 0; fi
            vps_menu_sync_from_selection packs "$result"
            if [[ "${SKILLPACK_AGENT_SKILLS:-0}" == "1" || "${SKILLPACK_SECURITY_AUDIT:-0}" == "1" || "${SKILLPACK_OBSIDIAN:-0}" == "1" || "${SKILLPACK_EGM:-0}" == "1" || "${SKILLPACK_PSTACK:-0}" == "1" || " $result " == *" extra-skillpacks "* ]]; then
                if vps_ui_whiptail; then
                    local source_choice=""
                    set +e
                    source_choice="$(whiptail --title "VPSsetup ${VPS_SETUP_REF:-main}" \
                        --default-item "${SKILLPACK_SOURCE:-vendored}" --menu \
                        "Vendored upstream skillpack source" 16 78 3 \
                        vendored "this repository's dated copy" \
                        upstream "clone the recorded upstream pin" \
                        upstream-latest "shallow clone of the provider default branch" \
                        3>&1 1>&2 2>&3 </dev/tty)"
                    set -e
                    [[ -n "$source_choice" ]] && SKILLPACK_SOURCE="$source_choice"
                else
                    vps_menu_say "Skillpack source [${SKILLPACK_SOURCE:-vendored}] (vendored, upstream, or upstream-latest). Enter keeps the current value."
                    line="$(vps_menu_read)"
                    if [[ -n "$line" ]]; then
                        case "$line" in
                            vendored|upstream|upstream-latest) SKILLPACK_SOURCE="$line" ;;
                            1) SKILLPACK_SOURCE=vendored ;;
                            2) SKILLPACK_SOURCE=upstream ;;
                            3) SKILLPACK_SOURCE=upstream-latest ;;
                            *) vps_menu_say "WARN: keeping SKILLPACK_SOURCE=${SKILLPACK_SOURCE:-vendored}" ;;
                        esac
                    fi
                fi
                : "${SKILLPACK_SOURCE:=vendored}"
            fi
            if [[ "${SKILLPACK_ECC:-0}" == "1" ]]; then
                if vps_ui_whiptail; then
                    local profile="" hooks_rc=1
                    set +e
                    local hooks_default=no
                    [[ "${ECC_CLAUDE_HOOKS:-off}" == "on" || "${ECC_CLAUDE_HOOKS:-off}" == "1" ]] && hooks_default=yes
                    profile="$(whiptail --title "VPSsetup ${VPS_SETUP_REF:-main}" \
                        --default-item "${ECC_PROFILE:-core}" --menu \
                        "ECC profile. full is about 1000 skills." 18 70 7 \
                        minimal "minimal" opencode "opencode" core "core (default)" \
                        developer "developer" security "security" research "research" full "full" \
                        3>&1 1>&2 2>&3 </dev/tty)"
                    set -e
                    [[ -n "$profile" ]] && ECC_PROFILE="$profile"
                    [[ "$ECC_PROFILE" == "full" ]] && whiptail --title "VPSsetup" --msgbox "ECC profile full is large." 8 60 </dev/tty || true
                    set +e
                    vps_ui_yesno "Enable ECC hooks? They run commands automatically." "$hooks_default"
                    hooks_rc=$?
                    set -e
                    if (( hooks_rc == 0 )); then ECC_CLAUDE_HOOKS=on; else ECC_CLAUDE_HOOKS=off; fi
                else
                    vps_menu_say "ECC profile [${ECC_PROFILE:-core}] (minimal opencode core developer security research full). full is about 1000 skills."
                    line="$(vps_menu_read)"
                    [[ -n "$line" ]] && ECC_PROFILE="$line"
                    [[ "$ECC_PROFILE" == "full" ]] && vps_menu_say "WARN: ECC profile full is large."
                    vps_menu_say "Enable ECC Claude hooks? They run commands automatically. [y/N] (current ${ECC_CLAUDE_HOOKS:-off}; Enter keeps it)"
                    line="$(vps_menu_read)"
                    if [[ -z "$line" ]]; then
                        :
                    elif [[ "$line" =~ ^[Yy] ]]; then
                        ECC_CLAUDE_HOOKS=on
                    else
                        ECC_CLAUDE_HOOKS=off
                    fi
                fi
            fi
            if [[ "${SKILLPACK_WSHOBSON:-0}" == "1" ]]; then
                if vps_ui_whiptail; then
                    local plugins=""
                    set +e
                    plugins="$(whiptail --title "VPSsetup ${VPS_SETUP_REF:-main}" \
                        --default-item "${WSHOBSON_PLUGINS:-starter}" --menu \
                        "wshobson/agents. all is 199 agents, 186 skills, and 103 commands." 16 78 2 \
                        starter "README quick start (4 plugins)" \
                        all "every local plugin" \
                        3>&1 1>&2 2>&3 </dev/tty)"
                    set -e
                    [[ -n "$plugins" ]] && WSHOBSON_PLUGINS="$plugins"
                    [[ "$WSHOBSON_PLUGINS" == "all" ]] && whiptail --title "VPSsetup" --msgbox "wshobson/agents all installs the full local catalog." 8 70 </dev/tty || true
                else
                    vps_menu_say "wshobson plugins [${WSHOBSON_PLUGINS:-starter}] (starter or all). all is 199 agents, 186 skills, and 103 commands. Enter keeps the current value."
                    line="$(vps_menu_read)"
                    [[ -n "$line" ]] && WSHOBSON_PLUGINS="$line"
                    [[ "$WSHOBSON_PLUGINS" == "all" ]] && vps_menu_say "WARN: wshobson/agents all installs the full local catalog."
                fi
            fi
            if [[ "${SKILLPACK_DESIGN:-0}" == "1" ]]; then
                if ! declare -F vps_design_catalog >/dev/null 2>&1; then
                    local design_lib
                    design_lib="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/vps-design-skills.sh"
                    if [[ -f "$design_lib" ]]; then
                        # shellcheck disable=SC1090
                        source "$design_lib"
                    elif [[ -f /usr/local/lib/vpssetup/vps-design-skills.sh ]]; then
                        # shellcheck disable=SC1091
                        source /usr/local/lib/vpssetup/vps-design-skills.sh
                    fi
                fi
                local -a design_items=()
                local design_row design_id design_title design_result
                VPS_PLAIN_STATE=""
                if [[ "${VPS_DESIGN_SKILLS:-none}" == "all" ]]; then
                    while IFS=$'\t' read -r design_id _rest; do
                        [[ -n "$design_id" ]] && VPS_PLAIN_STATE+="$design_id "
                    done < <(vps_design_catalog)
                else
                    local design_token
                    design_token="${VPS_DESIGN_SKILLS//,/ }"
                    VPS_PLAIN_STATE="$design_token"
                fi
                while IFS=$'\t' read -r design_id _repo _ref _commit _license _path design_title; do
                    [[ -n "$design_id" ]] || continue
                    design_items+=("${design_id}|${design_title}")
                done < <(vps_design_catalog)
                if [[ ${#design_items[@]} -gt 0 ]]; then
                    design_result="$(vps_plain_checklist "Design skills. Nothing is installed until you check it." "${design_items[@]}")"
                    if [[ "$design_result" == __BACK__ ]]; then
                        VPS_MENU_NEXT=6
                        return 0
                    fi
                    if [[ -z "$design_result" ]]; then
                        SKILLPACK_DESIGN=0
                        VPS_DESIGN_SKILLS=none
                    else
                        VPS_DESIGN_SKILLS="$design_result"
                    fi
                fi
            fi
            if [[ " $result " == *" extra-skillpacks "* ]]; then
                if ! declare -F vps_category_menu_select >/dev/null 2>&1; then
                    local category_lib
                    category_lib="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/vps-category-skills.sh"
                    if [[ -f "$category_lib" ]]; then
                        # shellcheck disable=SC1090
                        source "$category_lib"
                    elif [[ -f /usr/local/lib/vpssetup/vps-category-skills.sh ]]; then
                        # shellcheck disable=SC1091
                        source /usr/local/lib/vpssetup/vps-category-skills.sh
                    fi
                fi
                if declare -F vps_category_menu_select >/dev/null 2>&1; then
                    local category_pick
                    category_pick="$(vps_category_menu_select)"
                    if [[ "$category_pick" == __BACK__ ]]; then
                        VPS_MENU_NEXT=6
                        return 0
                    fi
                fi
            fi
            VPS_MENU_NEXT=7
            ;;
        7)
            VPS_PLAIN_STATE="$(vps_menu_state_for extras)"
            result="$(vps_plain_checklist "Extras" \
                "docker|Docker Engine (Coolify/Dokploy over SSH)" \
                "dashboard|Tailscale status dashboard (password login)" \
                "node-lts|Node LTS via nvm" \
                "deepseek|Stage DeepSeek Super-Agent source")"
            if [[ "$result" == __BACK__ ]]; then VPS_MENU_NEXT=6; return 0; fi
            vps_menu_sync_from_selection extras "$result"
            VPS_MENU_NEXT=8
            ;;
        8)
            if vps_ui_whiptail; then
                local action="" rc=0
                vps_menu_msg "$(vps_menu_summary)"
                set +e
                action="$(whiptail --title "VPSsetup ${VPS_SETUP_REF:-main}" --default-item install --menu "Review. Nothing is installed until you choose Install. Back opens Custom with these choices pre-selected. Cancel writes nothing." "$(vps_menu_term_lines)" "$(vps_menu_term_cols)" 3 \
                    install "Install these choices" back "Back to Custom and adjust" cancel "Cancel and write nothing" 3>&1 1>&2 2>&3 </dev/tty)"
                rc=$?
                set -e
                if (( rc != 0 )) || [[ "$action" == "cancel" ]]; then
                    VPS_MENU_NEXT=cancel
                elif [[ "$action" == "back" ]]; then
                    VPS_PRESET=custom
                    VPS_MENU_NAMED_PRESET=0
                    VPS_MENU_NEXT=2
                else
                    VPS_MENU_NEXT=install
                fi
                return 0
            fi
            vps_menu_summary | vps_menu_wrap >/dev/tty
            vps_menu_say "Install, Back, or Cancel? [I/b/c]  Back opens Custom with these choices. ? shows Help."
            line="$(vps_menu_read)"
            case "${line,,}" in
                b|back)
                    VPS_PRESET=custom
                    VPS_MENU_NAMED_PRESET=0
                    VPS_MENU_NEXT=2
                    ;;
                c|cancel) VPS_MENU_NEXT=cancel ;;
                \?|h|help) vps_menu_msg "$(vps_preset_help_text)"; VPS_MENU_NEXT=8 ;;
                *) VPS_MENU_NEXT=install ;;
            esac
            ;;
    esac
}

vps_menu_run() {
    local engine="${1:-plain}" screen=0
    VPS_MENU_ACTIVE_ENGINE="$engine"
    VPS_MENU_NAMED_PRESET=0
    if [[ "$engine" == "whiptail" ]] && ! command -v whiptail >/dev/null 2>&1; then
        echo "WARN: whiptail is not available; using plain prompts." >&2
        engine=plain
    fi
    vps_menu_snapshot
    while true; do
        # Call the screen in this shell. A command substitution would discard
        # every choice before the summary and before bootstrap.env is written.
        VPS_MENU_NEXT=""
        vps_menu_plain_screen "$screen" || {
            vps_menu_restore_snapshot
            return 1
        }
        case "$VPS_MENU_NEXT" in
            cancel)
                vps_menu_restore_snapshot
                return 1
                ;;
            install) vps_resolve_inherit; vps_apply_brew_dependencies; return 0 ;;
            "")
                vps_menu_restore_snapshot
                return 1
                ;;
            *) screen="$VPS_MENU_NEXT" ;;
        esac
    done
}

vps_menu_persist() {
    local file="$1" name upper tmp line key
    [[ -f "$file" ]] || return 0
    tmp="$(mktemp)"
    while IFS= read -r line || [[ -n "$line" ]]; do
        if [[ "$line" =~ ^[[:space:]]*([A-Za-z_][A-Za-z0-9_]*)= ]]; then
            key="${BASH_REMATCH[1]}"
            upper="${key^^}"
            if [[ "$upper" == "VPS_MENU" ]]; then
                continue
            fi
            case "$upper" in
                *KEY*|*TOKEN*|*SECRET*|*PASSWORD*) continue ;;
            esac
        fi
        printf '%s\n' "$line" >> "$tmp"
    done < "$file"
    cat "$tmp" > "$file"
    rm -f "$tmp"
    while IFS= read -r name; do
        [[ -n "$name" ]] || continue
        upper="${name^^}"
        case "$upper" in
            *KEY*|*TOKEN*|*SECRET*|*PASSWORD*|VPS_MENU) continue ;;
        esac
        if [[ -n "${!name+x}" ]]; then
            persist_env_assignment "$file" "$name" "${!name}"
        fi
    done < <(vps_menu_managed_names)
}
