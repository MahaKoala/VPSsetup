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

# Apply a preset. Does not touch SSH, fail2ban, or root-lockdown settings.
# Explicit environment flags must be re-applied by the caller afterwards.
vps_apply_preset() {
    local preset="${1:-${VPS_PRESET:-}}"
    case "$preset" in
        ""|saved) return 0 ;;
        minimal)
            INSTALL_BREW=0
            INSTALL_BREW_PACKAGES=0
            INSTALL_CLI_TOOLS=0
            INSTALL_OPENCODE=0
            INSTALL_CRUSH_CLI=0
            INSTALL_CODEX=0
            INSTALL_CLAUDE_CODE=0
            INSTALL_CLAUDE_STATUSLINE=0
            INSTALL_TMUXAI=0
            INSTALL_OLLAMA=0
            INSTALL_GEMINI_CLI=0
            INSTALL_ICSDS=0
            INSTALL_VIBECODE_CRUSH=0
            INSTALL_TOOLS=0
            INSTALL_DOCKER=0
            INSTALL_NODE_LTS=0
            STAGE_DEEPSEEK_SUPERAGENT=0
            INSTALL_SKILLPACKS=""
            SKILLPACK_MATTPOCOCK=0
            SKILLPACK_ECC=0
            ECC_CLAUDE_HOOKS=off
            ;;
        dev)
            INSTALL_BREW=1
            INSTALL_BREW_PACKAGES=1
            INSTALL_CLI_TOOLS=1
            BREW_PACKAGES="${VPS_BREW_CATALOG:-${BREW_PACKAGES:-}}"
            INSTALL_OPENCODE=0
            INSTALL_CRUSH_CLI=0
            INSTALL_CODEX=0
            INSTALL_CLAUDE_CODE=0
            INSTALL_CLAUDE_STATUSLINE=0
            INSTALL_TMUXAI=0
            INSTALL_OLLAMA=0
            INSTALL_GEMINI_CLI=0
            INSTALL_ICSDS=0
            INSTALL_VIBECODE_CRUSH=0
            INSTALL_TOOLS=0
            INSTALL_SKILLPACKS=""
            SKILLPACK_MATTPOCOCK=1
            SKILLPACK_ECC=0
            ;;
        full-ai)
            INSTALL_BREW=1
            INSTALL_BREW_PACKAGES=1
            INSTALL_CLI_TOOLS=1
            BREW_PACKAGES="${VPS_BREW_CATALOG:-${BREW_PACKAGES:-}}"
            INSTALL_CLAUDE_CODE=1
            INSTALL_CLAUDE_STATUSLINE=1
            INSTALL_CODEX=1
            INSTALL_OPENCODE=1
            INSTALL_CRUSH_CLI=1
            INSTALL_VIBECODE_CRUSH=1
            INSTALL_TMUXAI=1
            INSTALL_ICSDS=1
            INSTALL_SKILLPACKS="icsds-core vps-ops"
            SKILLPACK_MATTPOCOCK=1
            SKILLPACK_ECC=1
            ECC_PROFILE="${ECC_PROFILE:-core}"
            ECC_CLAUDE_HOOKS="${ECC_CLAUDE_HOOKS:-off}"
            INSTALL_GEMINI_CLI=0
            INSTALL_OLLAMA=0
            INSTALL_DOCKER=0
            STAGE_DEEPSEEK_SUPERAGENT=0
            INSTALL_NODE_LTS=0
            ;;
        *)
            echo "ERROR: unknown VPS_PRESET '$preset' (minimal, dev, full-ai, saved)." >&2
            return 1
            ;;
    esac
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
        INSTALL_GEMINI_CLI; do
        if [[ "${!name}" == "1" ]]; then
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
        || "${SKILLPACK_ECC:-0}" == "1" ]]; then
        need_brew=1
    fi
    if [[ "${SKILLPACK_ECC:-0}" == "1" ]]; then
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
    local item id label i line
    for item in "$@"; do
        id="${item%%|*}"
        label="${item#*|}"
        ids+=("$id")
        labels+=("$label")
    done
    {
        echo "VPSsetup: $title"
        for i in "${!ids[@]}"; do
            local mark=" "
            case " $VPS_PLAIN_STATE " in
                *" ${ids[$i]} "*) mark="x" ;;
            esac
            printf '%d [%s] %s\n' "$((i + 1))" "$mark" "${labels[$i]}"
        done
        echo "Type numbers to toggle (a=all, n=none, Enter keeps the selection)."
    } >/dev/tty
    IFS= read -r line </dev/tty || line=""
    vps_plain_apply_input "$line" "${ids[@]}"
}

vps_tar_is_safe() {
    local tarfile="$1" line name target
    [[ -f "$tarfile" ]] || return 1
    while IFS= read -r name; do
        name="${name#./}"
        name="${name%/}"
        [[ -z "$name" ]] && continue
        if [[ "$name" == /* || "$name" == ".." || "$name" == ../* || "$name" == */.. || "$name" == */../* ]]; then
            echo "ERROR: unsafe path in archive: $name" >&2
            return 1
        fi
    done < <(tar -tzf "$tarfile")
    while IFS= read -r line; do
        [[ "$line" == l* ]] || continue
        target="${line##* -> }"
        if [[ "$target" == /* || "$target" == ../* || "$target" == */../* || "$target" == ".." ]]; then
            echo "ERROR: unsafe symlink in archive: $target" >&2
            return 1
        fi
    done < <(tar -tvzf "$tarfile")
    return 0
}

# Menu-managed names. Token and secret names are refused by persist_env_assignment.
# Ask which third-party skillpacks to install. Cancel returns 1.
vps_menu_ask_skillpacks() {
    local engine="$1" result profile hooks chosen
    VPS_PLAIN_STATE=""
    [[ "${SKILLPACK_MATTPOCOCK:-0}" == "1" ]] && VPS_PLAIN_STATE+="mattpocock "
    [[ "${SKILLPACK_ECC:-0}" == "1" ]] && VPS_PLAIN_STATE+="ecc"
    if [[ "$engine" == "whiptail" ]] && command -v whiptail >/dev/null 2>&1; then
        local matt_on=OFF ecc_on=OFF
        [[ "${SKILLPACK_MATTPOCOCK:-0}" == "1" ]] && matt_on=ON
        [[ "${SKILLPACK_ECC:-0}" == "1" ]] && ecc_on=ON
        if ! chosen="$(whiptail --title "VPSsetup ${VPS_SETUP_REF:-}" --checklist \
            "Third-party skillpacks. ECC profile full is large." 18 78 6 \
            mattpocock "Matt Pocock skills (MIT, v1.3.2)" "$matt_on" \
            ecc "Everything Claude Code (MIT, v2.2.3)" "$ecc_on" \
            3>&1 1>&2 2>&3 </dev/tty)"; then
            return 1
        fi
        SKILLPACK_MATTPOCOCK=0
        SKILLPACK_ECC=0
        [[ "$chosen" == *mattpocock* ]] && SKILLPACK_MATTPOCOCK=1
        [[ "$chosen" == *ecc* ]] && SKILLPACK_ECC=1
    elif [[ "$engine" == "plain" ]]; then
        result="$(vps_plain_checklist "Third-party skillpacks" \
            "mattpocock|Matt Pocock skills, MIT, tag v1.3.2" \
            "ecc|Everything Claude Code, MIT, tag v2.2.3 (profile full is large)")"
        SKILLPACK_MATTPOCOCK=0
        SKILLPACK_ECC=0
        [[ " $result " == *" mattpocock "* ]] && SKILLPACK_MATTPOCOCK=1
        [[ " $result " == *" ecc "* ]] && SKILLPACK_ECC=1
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
        INSTALL_ICSDS INSTALL_VIBECODE_CRUSH INSTALL_DOCKER INSTALL_NODE_LTS \
        INSTALL_TAILSCALE STAGE_DEEPSEEK_SUPERAGENT INSTALL_SKILLPACKS \
        BREW_PACKAGES ICSDS_SCOPE ICSDS_SOURCE ICSDS_REPO ICSDS_REF \
        ICSDS_TOKEN_FILE ICSDS_PROJECT_SCAFFOLD_DIR \
        CRUSH_MCP_PROFILE CRUSH_LSP_PROFILE CRUSH_INSTALL_ROOT \
        VPS_MENU VPS_MENU_UI SKILLPACKS_EXTRA_MANIFEST \
        SKILLPACK_MATTPOCOCK MATTPOCOCK_SKILLS_REF SKILLPACK_ECC \
        ECC_PROFILE ECC_REF ECC_CLAUDE_HOOKS
}
