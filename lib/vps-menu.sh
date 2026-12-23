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
            INSTALL_OMP=0
            INSTALL_MINI_SWE_AGENT=0
            INSTALL_PI=0
            INSTALL_PI_DURABLE=0
            INSTALL_PI_ROAM=0
            PI_ROAM_MODE=manual
            INSTALL_ICSDS=0
            INSTALL_VIBECODE_CRUSH=0
            INSTALL_TOOLS=0
            INSTALL_DOCKER=0
            INSTALL_NODE_LTS=0
            STAGE_DEEPSEEK_SUPERAGENT=0
            INSTALL_SKILLPACKS=""
            SKILLPACK_MATTPOCOCK=0
            SKILLPACK_ECC=0
            SKILLPACK_AGENCY=0
            SKILLPACK_WSHOBSON=0
            WSHOBSON_PLUGINS=starter
            SKILLPACK_DESIGN=0
            VPS_DESIGN_SKILLS=none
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
            SKILLPACK_AGENT_SKILLS=0
            SKILLPACK_SECURITY_AUDIT=0
            SKILLPACK_OBSIDIAN=0
            SKILLPACK_EGM=0
            SKILLPACK_PSTACK=0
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
            INSTALL_OMP=0
            INSTALL_MINI_SWE_AGENT=0
            INSTALL_PI=0
            INSTALL_PI_DURABLE=0
            INSTALL_PI_ROAM=0
            PI_ROAM_MODE=manual
            INSTALL_ICSDS=0
            INSTALL_VIBECODE_CRUSH=0
            INSTALL_TOOLS=0
            INSTALL_SKILLPACKS=""
            SKILLPACK_MATTPOCOCK=1
            SKILLPACK_ECC=0
            SKILLPACK_AGENCY=1
            SKILLPACK_WSHOBSON=1
            WSHOBSON_PLUGINS=starter
            SKILLPACK_DESIGN=0
            VPS_DESIGN_SKILLS=none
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
            SKILLPACK_AGENT_SKILLS=0
            SKILLPACK_SECURITY_AUDIT=0
            SKILLPACK_OBSIDIAN=0
            SKILLPACK_EGM=0
            SKILLPACK_PSTACK=0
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
            SKILLPACK_AGENCY=1
            SKILLPACK_WSHOBSON=1
            WSHOBSON_PLUGINS=starter
            SKILLPACK_DESIGN=0
            VPS_DESIGN_SKILLS=none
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
            SKILLPACK_AGENT_SKILLS=0
            SKILLPACK_SECURITY_AUDIT=0
            SKILLPACK_OBSIDIAN=0
            SKILLPACK_EGM=0
            SKILLPACK_PSTACK=0
            ECC_PROFILE="${ECC_PROFILE:-core}"
            ECC_CLAUDE_HOOKS="${ECC_CLAUDE_HOOKS:-off}"
            INSTALL_GEMINI_CLI=0
            INSTALL_OMP=0
            INSTALL_MINI_SWE_AGENT=0
            INSTALL_PI=0
            INSTALL_PI_DURABLE=0
            INSTALL_PI_ROAM=0
            PI_ROAM_MODE=manual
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
    if [[ "${VPS_MENU_ACTIVE_ENGINE:-plain}" == "whiptail" ]] && command -v whiptail >/dev/null 2>&1; then
        local -a args=()
        local on
        for i in "${!ids[@]}"; do
            on=OFF
            case " $VPS_PLAIN_STATE " in
                *" ${ids[$i]} "*) on=ON ;;
            esac
            args+=("${ids[$i]}" "${labels[$i]}" "$on")
        done
        set +e
        chosen="$(whiptail --title "VPSsetup ${VPS_SETUP_REF:-main}" --checklist "$title" 22 78 12 "${args[@]}" 3>&1 1>&2 2>&3 </dev/tty)"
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
        echo "Type numbers to toggle (a=all, n=none, b=back, Enter keeps the selection)."
    } >/dev/tty
    IFS= read -r line </dev/tty || line=""
    if [[ "$line" == "b" || "$line" == "B" ]]; then
        printf '%s' __BACK__
        return 0
    fi
    vps_plain_apply_input "$line" "${ids[@]}"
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
        INSTALL_ICSDS INSTALL_VIBECODE_CRUSH INSTALL_DOCKER INSTALL_NODE_LTS \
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
user=${VPS_USER:-} hostname=${VPS_HOSTNAME:-auto} sshid=${SSH_ID:-}
tailscale=${INSTALL_TAILSCALE:-1} tui=${INSTALL_TUI_TOOLS:-1}
brew=${INSTALL_BREW:-0} packages=${BREW_PACKAGES:-}
claude=${INSTALL_CLAUDE_CODE:-0} statusline=${INSTALL_CLAUDE_STATUSLINE:-0}
codex=${INSTALL_CODEX:-0} opencode=${INSTALL_OPENCODE:-0}
crush_cli=${INSTALL_CRUSH_CLI:-0} crush_config=${INSTALL_VIBECODE_CRUSH:-0}
tmuxai=${INSTALL_TMUXAI:-0} gemini=${INSTALL_GEMINI_CLI:-0} ollama=${INSTALL_OLLAMA:-0}
omp=${INSTALL_OMP:-0} mini_swe=${INSTALL_MINI_SWE_AGENT:-0} pi=${INSTALL_PI:-0} pi_durable=${INSTALL_PI_DURABLE:-0} pi_roam=${INSTALL_PI_ROAM:-0} harness_source=${HARNESS_SOURCE:-upstream} pi_roam_mode=${PI_ROAM_MODE:-manual}
icsds=${INSTALL_ICSDS:-0} source=${ICSDS_SOURCE:-vendored} repo=${ICSDS_REPO:-} ref=${ICSDS_REF:-}
skillpacks=${INSTALL_SKILLPACKS:-} mattpocock=${SKILLPACK_MATTPOCOCK:-0} ecc=${SKILLPACK_ECC:-0} agency=${SKILLPACK_AGENCY:-0} wshobson=${SKILLPACK_WSHOBSON:-0} wshobson_plugins=${WSHOBSON_PLUGINS:-starter} design=${SKILLPACK_DESIGN:-0} design_skills=${VPS_DESIGN_SKILLS:-none} extra_workflow=${SKILLPACK_WORKFLOW_PLUS:-0} extra_marketing=${SKILLPACK_MARKETING:-0} extra_docs=${SKILLPACK_DOCS_CREATIVE:-0} extra_motion=${SKILLPACK_DESIGN_MOTION:-0} extra_guides=${SKILLPACK_NATIVE_GUIDES:-0} agent_skills=${SKILLPACK_AGENT_SKILLS:-0} security_audit=${SKILLPACK_SECURITY_AUDIT:-0} obsidian=${SKILLPACK_OBSIDIAN:-0} egm=${SKILLPACK_EGM:-0} pstack=${SKILLPACK_PSTACK:-0} skillpack_source=${SKILLPACK_SOURCE:-vendored} profile=${ECC_PROFILE:-core} hooks=${ECC_CLAUDE_HOOKS:-off}
docker=${INSTALL_DOCKER:-0} node_lts=${INSTALL_NODE_LTS:-0} deepseek=${STAGE_DEEPSEEK_SUPERAGENT:-0}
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
            INSTALL_NODE_LTS=0
            STAGE_DEEPSEEK_SUPERAGENT=0
            for id in $selected; do
                case "$id" in
                    docker) INSTALL_DOCKER=1 ;;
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
        choice="$(whiptail --title "VPSsetup ${VPS_SETUP_REF:-main}" --inputbox "$prompt" 10 70 "$default" 3>&1 1>&2 2>&3 </dev/tty)"
        rc=$?
        set -e
        if (( rc == 255 )); then
            VPS_MENU_ACTIVE_ENGINE=plain
            return 2
        fi
        if (( rc != 0 )); then
            printf '%s' "$default"
            return 0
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
        whiptail --title "VPSsetup ${VPS_SETUP_REF:-main}" "${extra[@]}" --yesno "$prompt" 12 70 </dev/tty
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

# Returns the next screen, "install", or "cancel".
vps_menu_plain_screen() {
    local screen="$1" line result
    case "$screen" in
        0)
            if [[ "${VPS_MENU_ACTIVE_ENGINE:-plain}" == "whiptail" ]] && command -v whiptail >/dev/null 2>&1; then
                local choice rc=0
                set +e
                local preset_default="${VPS_PRESET:-saved}"
                case "$preset_default" in
                    saved|minimal|dev|full-ai|custom) ;;
                    *) preset_default=saved ;;
                esac
                choice="$(whiptail --title "VPSsetup ${VPS_SETUP_REF:-main}" --default-item "$preset_default" --menu "Preset" 18 70 6 \
                    saved "Saved choices" minimal "Minimal" dev "Dev" full-ai "Full AI" custom "Custom" \
                    3>&1 1>&2 2>&3 </dev/tty)"
                rc=$?
                set -e
                if (( rc == 255 )); then
                    VPS_MENU_ACTIVE_ENGINE=plain
                elif (( rc != 0 )); then
                    VPS_MENU_NEXT=cancel
                    return 0
                else
                    case "$choice" in
                        minimal) vps_apply_preset minimal ;;
                        dev) vps_apply_preset dev ;;
                        full-ai) vps_apply_preset full-ai ;;
                        custom|saved) ;;
                    esac
                    if [[ "${new_config:-0}" == "1" ]]; then VPS_MENU_NEXT=1; else VPS_MENU_NEXT=2; fi
                    return 0
                fi
            fi
            vps_menu_say "VPSsetup ${VPS_SETUP_REF:-main}: preset" \
                "1 Saved choices" "2 Minimal" "3 Dev" "4 Full AI" "5 Custom" \
                "Enter a number. A first install defaults to Minimal. A re-run defaults to Saved choices."
            line="$(vps_menu_read)"
            case "${line:-}" in
                1) VPS_PRESET=saved ;;
                2) VPS_PRESET=minimal; vps_apply_preset minimal ;;
                3) VPS_PRESET=dev; vps_apply_preset dev ;;
                4) VPS_PRESET=full-ai; vps_apply_preset full-ai ;;
                5) ;;
                "")
                    if [[ "${new_config:-0}" == "1" ]]; then
                        VPS_PRESET=minimal
                        vps_apply_preset minimal
                    fi
                    ;;
            esac
            if [[ "${new_config:-0}" == "1" ]]; then VPS_MENU_NEXT=1; else VPS_MENU_NEXT=2; fi
            ;;
        1)
            if vps_ui_whiptail; then
                local answer
                answer="$(vps_ui_input "Admin username" "${VPS_USER:-maha}")" || true
                [[ -n "$answer" ]] && VPS_USER="$answer"
                answer="$(vps_ui_input "Hostname (blank keeps auto)" "${VPS_HOSTNAME:-}")" || true
                [[ -n "$answer" ]] && VPS_HOSTNAME="$answer"
                answer="$(vps_ui_input "SSHID" "${SSH_ID:-mahakoala}")" || true
                [[ -n "$answer" ]] && SSH_ID="$answer"
                answer="$(vps_ui_input "GitHub key username" "${SSH_GH_USER:-}")" || true
                [[ -n "$answer" ]] && SSH_GH_USER="$answer"
                if vps_ui_whiptail; then
                    VPS_MENU_NEXT=2
                    return 0
                fi
            fi
            vps_menu_say "Admin username [${VPS_USER:-maha}]:"
            line="$(vps_menu_read)"; [[ -n "$line" ]] && VPS_USER="$line"
            vps_menu_say "Hostname [${VPS_HOSTNAME:-auto}]:"
            line="$(vps_menu_read)"; [[ -n "$line" ]] && VPS_HOSTNAME="$line"
            vps_menu_say "SSHID [${SSH_ID:-mahakoala}]:"
            line="$(vps_menu_read)"; [[ -n "$line" ]] && SSH_ID="$line"
            vps_menu_say "GitHub key username [${SSH_GH_USER:-}]:"
            line="$(vps_menu_read)"; [[ -n "$line" ]] && SSH_GH_USER="$line"
            VPS_MENU_NEXT=2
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
                vps_ui_yesno "Install ICSDS shared context for the chosen harnesses?" "$icsds_default"
                yn=$?
                set -e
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
            vps_menu_say "Install ICSDS shared context? [y/N] (current ${INSTALL_ICSDS:-0}; Enter keeps it)"
            line="$(vps_menu_read)"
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
                "node-lts|Node LTS via nvm" \
                "deepseek|Stage DeepSeek Super-Agent source")"
            if [[ "$result" == __BACK__ ]]; then VPS_MENU_NEXT=6; return 0; fi
            vps_menu_sync_from_selection extras "$result"
            VPS_MENU_NEXT=8
            ;;
        8)
            if vps_ui_whiptail; then
                local action="" rc=0
                whiptail --title "VPSsetup ${VPS_SETUP_REF:-main}" --msgbox "$(vps_menu_summary)" 24 78 </dev/tty || true
                set +e
                action="$(whiptail --title "VPSsetup ${VPS_SETUP_REF:-main}" --default-item install --menu "Confirm" 14 60 3 \
                    install "Install" back "Back" cancel "Cancel" 3>&1 1>&2 2>&3 </dev/tty)"
                rc=$?
                set -e
                if (( rc != 0 )) || [[ "$action" == "cancel" ]]; then
                    VPS_MENU_NEXT=cancel
                elif [[ "$action" == "back" ]]; then
                    VPS_MENU_NEXT=0
                else
                    VPS_MENU_NEXT=install
                fi
                return 0
            fi
            vps_menu_summary >/dev/tty
            vps_menu_say "Install, Back, or Cancel? [I/b/c]"
            line="$(vps_menu_read)"
            case "${line,,}" in
                b|back) VPS_MENU_NEXT=0 ;;
                c|cancel) VPS_MENU_NEXT=cancel ;;
                *) VPS_MENU_NEXT=install ;;
            esac
            ;;
    esac
}

vps_menu_run() {
    local engine="${1:-plain}" screen=0
    VPS_MENU_ACTIVE_ENGINE="$engine"
    if [[ "$engine" == "whiptail" ]] && ! command -v whiptail >/dev/null 2>&1; then
        echo "WARN: whiptail is not available; using plain prompts." >&2
        engine=plain
    fi
    while true; do
        # Call the screen in this shell. A command substitution would discard
        # every choice before the summary and before bootstrap.env is written.
        VPS_MENU_NEXT=""
        vps_menu_plain_screen "$screen" || return 1
        case "$VPS_MENU_NEXT" in
            cancel) return 1 ;;
            install) vps_resolve_inherit; vps_apply_brew_dependencies; return 0 ;;
            "") return 1 ;;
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
