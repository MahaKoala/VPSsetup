#!/usr/bin/env bash
# Provider-neutral, one-line VPS installer.
# Download, then run. Do not pipe this script into bash: a child installer can
# read the rest of the pipe and skip the remaining stages.
#   TAG="${TAG:-v1.0.0}"
#   sudo env VPS_SETUP_REF="$TAG" bash -c "bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/VPSsetup/${TAG}/vps-init.sh)"
# Noninteractive: VPS_USER=maha SSH_ID=mahakoala NONINTERACTIVE=1 bash vps-init.sh
# Skip the default TUI tools: INSTALL_TUI_TOOLS=0 or bash vps-init.sh --no-tui-tools
# Docker Engine is opt-in: INSTALL_DOCKER=1 or bash vps-init.sh --docker (--no-docker turns it off)
# Every worker is a standalone, re-runnable script; no cloud-init required.
# Color flags: --no-color, NO_COLOR, TERM=dumb, FORCE_COLOR=1.
# Report flags (after install): --report, --list-runs, --log <file>
set -Eeuo pipefail

# Inline fallback so `curl | sudo bash` can color the first lines before lib/ exists.
# Replaced by lib/vps-ui.sh once that file is on disk.
if [[ -z "${VPS_UI_INLINE:-}" ]]; then
    VPS_UI_INLINE=1
    vps_ui_color_enabled() {
        if [[ "${VPS_NO_COLOR:-0}" == "1" ]]; then return 1; fi
        if [[ -n "${NO_COLOR:-}" ]]; then return 1; fi
        if [[ "${FORCE_COLOR:-}" == "1" || "${CLICOLOR_FORCE:-}" == "1" ]]; then return 0; fi
        [[ -t 1 ]] || return 1
        [[ -n "${TERM:-}" && "${TERM}" != "dumb" ]] || return 1
        return 0
    }
    vps_ui_paint() {
        local code="$1"; shift
        if vps_ui_color_enabled; then printf '\033[%sm%s\033[0m' "$code" "$*"; else printf '%s' "$*"; fi
    }
    vps_ui_banner() { printf '\n%s\n' "$(vps_ui_paint '1;36' "======== ${1:-VPSsetup} ========")"; }
    vps_ui_step() { printf '%s\n' "$(vps_ui_paint '1;34' "=== $* ===")"; }
    vps_ui_ok() { printf '%s %s\n' "$(vps_ui_paint '0;32' '[OK]')" "$*"; }
    vps_ui_warn() { printf '%s %s\n' "$(vps_ui_paint '0;33' '[WARN]')" "$*" >&2; }
    vps_ui_fail() { printf '%s %s\n' "$(vps_ui_paint '0;31' '[FAIL]')" "$*" >&2; }
    vps_ui_info() { printf '%s %s\n' "$(vps_ui_paint '0;36' '[INFO]')" "$*"; }
    vps_ui_cmd() { printf '    %s\n' "$(vps_ui_paint '1;37' "$*")"; }
fi

vps_init_usage() {
    cat <<'EOF'
VPSsetup one-line installer

Usage:
  sudo bash vps-init.sh [options]
  sudo env VPS_SETUP_REF=main bash -c "bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/VPSsetup/main/vps-init.sh)"

Install options:
  --tui-tools / --no-tui-tools     Install or skip bmon, iftop, vnstat, btm, gping, lsd
  --docker / --no-docker           Install or skip official Docker Engine
  --dashboard / --no-dashboard     Install or skip the Tailscale status dashboard
  --no-color                       Disable ANSI colors (also NO_COLOR, TERM=dumb)
  --source vendored|upstream|upstream-latest
                                   Skillpack tree: this repo's dated copy (default),
                                   the recorded upstream pin, or the provider HEAD

After a run, report on saved bootstrap logs:
  --report                         Latest [STATUS] tally
  --list-runs                      Saved run-*.log files, newest first
  --log <file>                     Report one saved run (repeatable)
  --history <N>                    Prior runs to summarize with --report
  --quiet                          Checklist warnings and failures only

  -h, --help                       Show this help
EOF
}

# An explicit VPS_SETUP_REF must survive sourcing a saved bootstrap.env.
# Capture it before this script defaults the variable or reads the file.
VPS_SETUP_REF_EXPLICIT=0
if [[ -n "${VPS_SETUP_REF+x}" ]]; then
    VPS_SETUP_REF_EXPLICIT=1
    VPS_SETUP_REF_REQUESTED="$VPS_SETUP_REF"
fi

# Saved INSTALL_* / CRUSH_* lines must not override flags passed in the
# environment. Capture them before any `source` of bootstrap.env.
OPTION_FLAG_NAMES=(
    INSTALL_BREW
    INSTALL_BREW_PACKAGES
    INSTALL_TOOLS
    INSTALL_VIBECODE_CRUSH
    INSTALL_DASHBOARD
    STAGE_DEEPSEEK_SUPERAGENT
    INSTALL_TAILSCALE
    INSTALL_TUI_TOOLS
    INSTALL_NODE_LTS
    INSTALL_DOCKER
    CRUSH_MCP_PROFILE
    CRUSH_LSP_PROFILE
    CRUSH_INSTALL_ROOT
    CRUSH_CONFIG_ONLY
    CRUSH_OVERWRITE_COMMANDS
    CRUSH_INSTALL_BIN
    CRUSH_SETUP_REF
    INSTALL_CLI_TOOLS
    INSTALL_OPENCODE
    INSTALL_CRUSH_CLI
    INSTALL_CODEX
    INSTALL_CLAUDE_CODE
    INSTALL_CLAUDE_STATUSLINE
    INSTALL_TMUXAI
    INSTALL_OLLAMA
    SKILLPACK_MATTPOCOCK
    MATTPOCOCK_SKILLS_REF
    SKILLPACK_ECC
    ECC_PROFILE
    ECC_REF
    ECC_CLAUDE_HOOKS
    SKILLPACK_AGENCY
    AGENCY_AGENTS_REF
    SKILLPACK_WSHOBSON
    WSHOBSON_AGENTS_REF
    WSHOBSON_PLUGINS
    SKILLPACK_DESIGN
    VPS_DESIGN_SKILLS
    SKILLPACK_WORKFLOW_PLUS
    VPS_WORKFLOW_PLUS_SKILLS
    SKILLPACK_MARKETING
    VPS_MARKETING_SKILLS
    SKILLPACK_DOCS_CREATIVE
    VPS_DOCS_CREATIVE_SKILLS
    SKILLPACK_DESIGN_MOTION
    VPS_DESIGN_MOTION_SKILLS
    SKILLPACK_NATIVE_GUIDES
    VPS_NATIVE_GUIDES_SKILLS
    SKILLPACK_AGENT_SKILLS
    SKILLPACK_SECURITY_AUDIT
    SKILLPACK_OBSIDIAN
    SKILLPACK_EGM
    SKILLPACK_PSTACK
    SKILLPACK_SOURCE
    VPS_MENU
    VPS_MENU_UI
    INSTALL_GEMINI_CLI
    INSTALL_OMP
    INSTALL_MINI_SWE_AGENT
    INSTALL_PI
    INSTALL_PI_DURABLE
    INSTALL_PI_ROAM
    HARNESS_SOURCE
    PI_ROAM_MODE
    INSTALL_ICSDS
    ICSDS_SCOPE
    ICSDS_SOURCE
    ICSDS_REPO
    ICSDS_REF
    ICSDS_TOKEN_FILE
    ICSDS_PROJECT_SCAFFOLD_DIR
    INSTALL_SKILLPACKS
)
OPTION_FLAG_EXPLICIT=()
OPTION_FLAG_VALUES=()

for _ui_arg in "$@"; do
    case "$_ui_arg" in
        --no-color) VPS_NO_COLOR=1 ;;
        -h|--help)
            vps_init_usage
            exit 0
            ;;
    esac
done
unset _ui_arg

[[ $EUID -eq 0 ]] || { vps_ui_fail "Run as root (e.g. curl ... | sudo bash)"; exit 1; }

ENV_FILE="${ENV_FILE:-/etc/vps/bootstrap.env}"
SBIN_DIR="${SBIN_DIR:-/usr/local/sbin}"
NONINTERACTIVE="${NONINTERACTIVE:-0}"
RUN_VERIFY="${RUN_VERIFY:-0}"
RUN_HARDEN="${RUN_HARDEN:-1}"
OVERWRITE_CONFIG="${OVERWRITE_CONFIG:-0}"
export DEBIAN_FRONTEND=noninteractive

mkdir -p /etc/vps "$SBIN_DIR"
umask 077

# Staging is removed on every exit, including a failed download, so a bad ref
# cannot leave a half-applied set of workers behind.
WORKER_STAGE="$(mktemp -d)"
template=""
# A false [[ ]] && cmd returns 1. With set -e that status becomes the script's
# exit code, so an existing install (empty template) would fail after success.
# Capture the real status first and exit with it after cleanup.
cleanup_init() {
    local rc=$?
    if [[ -n "$WORKER_STAGE" ]]; then
        rm -rf "$WORKER_STAGE" || true
    fi
    if [[ -n "$template" ]]; then
        rm -f "$template" || true
    fi
    if [[ -n "${_top:-}" ]]; then
        rm -rf "$_top" || true
    fi
    if [[ -n "${_archive:-}" ]]; then
        rm -f "$_archive" || true
    fi
    if [[ -n "${VPS_NODE_TMP:-}" ]]; then
        rm -rf "$VPS_NODE_TMP" || true
    fi
    # Unset means this process is not the installer (unit tests call the trap
    # directly). The installer sets the marker to 0 until the body finishes.
    if [[ "${VPS_INIT_DONE:-1}" != 1 && "$rc" -eq 0 ]]; then
        echo "ERROR: vps-init.sh ended before the completion marker. The script was truncated or its stdin was consumed." >&2
        rc=1
    fi
    exit "$rc"
}
trap cleanup_init EXIT

# Drop every saved assignment and write one. Bash uses the last assignment,
# so rewriting only the first line leaves a stale ref in charge.
persist_setup_ref() {
    local file="$1" ref="$2" tmp line
    [[ -f "$file" ]] || return 0
    tmp="$(mktemp)"
    while IFS= read -r line || [[ -n "$line" ]]; do
        [[ "$line" =~ ^[[:space:]]*VPS_SETUP_REF= ]] && continue
        printf '%s\n' "$line" >> "$tmp"
    done < "$file"
    printf 'VPS_SETUP_REF=%q\n' "$ref" >> "$tmp"
    cat "$tmp" > "$file"
    rm -f "$tmp"
    chmod 600 "$file"
}

# Saved VPS_SETUP_REF loses to a value passed in the environment. The file
# is updated only after every staged worker has been installed.
apply_explicit_setup_ref() {
    if (( VPS_SETUP_REF_EXPLICIT )); then
        VPS_SETUP_REF="$VPS_SETUP_REF_REQUESTED"
    fi
    : "${VPS_SETUP_REF:=main}"
    BASE="https://raw.githubusercontent.com/MahaKoala/VPSsetup/${VPS_SETUP_REF}"
}

# Remember flags that were already set, then put them back after `source`.
# INSTALL_TOOLS and Crush (unless config-only) turn Homebrew on, matching
# the interactive prompts.
capture_explicit_options() {
    local name
    OPTION_FLAG_EXPLICIT=()
    OPTION_FLAG_VALUES=()
    for name in "${OPTION_FLAG_NAMES[@]}"; do
        if [[ -n "${!name+x}" ]]; then
            OPTION_FLAG_EXPLICIT+=("$name")
            OPTION_FLAG_VALUES+=("${!name}")
        fi
    done
}

apply_explicit_options() {
    local i name
    for i in "${!OPTION_FLAG_EXPLICIT[@]}"; do
        name="${OPTION_FLAG_EXPLICIT[$i]}"
        printf -v "$name" '%s' "${OPTION_FLAG_VALUES[$i]}"
    done
    if [[ "${INSTALL_TOOLS:-0}" == "1" ]]; then
        INSTALL_BREW=1
        INSTALL_BREW_PACKAGES=1
    fi
    if [[ "${INSTALL_VIBECODE_CRUSH:-0}" == "1" && "${CRUSH_CONFIG_ONLY:-0}" != "1" ]]; then
        INSTALL_BREW=1
    fi
}

# Names that must never be stored in bootstrap.env. VPS_MENU is a per-run switch.
# The match is the variable name, so TAILSCALE_AUTHKEY and any KEY, TOKEN,
# SECRET, or PASSWORD name is dropped and stripped again on the next run.
vps_env_name_forbidden() {
    local upper="${1^^}"
    [[ "$upper" == "VPS_MENU" ]] && return 0
    case "$upper" in
        *KEY*|*TOKEN*|*SECRET*|*PASSWORD*) return 0 ;;
    esac
    return 1
}

vps_strip_forbidden_env() {
    local file="$1" tmp line key upper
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
    chmod 600 "$file"
}

# Replace every assignment of one name and append a single shell-quoted value.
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
    for name in "${OPTION_FLAG_EXPLICIT[@]}"; do
        persist_env_assignment "$file" "$name" "${!name}"
    done
    if [[ "${INSTALL_TOOLS:-0}" == "1" || ( "${INSTALL_VIBECODE_CRUSH:-0}" == "1" && "${CRUSH_CONFIG_ONLY:-0}" != "1" ) ]]; then
        persist_env_assignment "$file" INSTALL_BREW "$INSTALL_BREW"
    fi
    if [[ "${INSTALL_TOOLS:-0}" == "1" ]]; then
        persist_env_assignment "$file" INSTALL_BREW_PACKAGES "$INSTALL_BREW_PACKAGES"
    fi
}

# Reject absolute paths, any ".." path component, hard links, device files,
# and symlinks whose target resolves outside the archive tree.
vps_archive_member_name_unsafe() {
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

vps_archive_link_escapes() {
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

vps_archive_is_safe() {
    local tarfile="$1" name line type rest member target
    [[ -s "$tarfile" ]] || return 1
    while IFS= read -r name; do
        if vps_archive_member_name_unsafe "$name"; then
            echo "ERROR: unsafe archive path: $name" >&2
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
                if [[ "$target" == "$rest" ]] || vps_archive_link_escapes "$member" "$target"; then
                    echo "ERROR: unsafe archive symlink: $member -> $target" >&2
                    return 1
                fi
                ;;
        esac
    done < <(LC_ALL=C tar -tvzf "$tarfile")
    return 0
}

download() {
    local remote="$1" local_file="$2" rc=0
    curl -fLsS --retry 3 --connect-timeout 10 --max-time 120 \
        "$BASE/$remote" -o "$local_file" </dev/null || rc=$?
    if [[ "$rc" -ne 0 || ! -s "$local_file" ]]; then
        rm -f "$local_file"
        echo "ERROR: could not download ${remote} from VPS_SETUP_REF='${VPS_SETUP_REF}'." >&2
        echo "       URL: ${BASE}/${remote}" >&2
        if [[ "$rc" -eq 22 || "$rc" -eq 0 ]]; then
            echo "       That ref does not contain this file (curl exit ${rc:-22})." >&2
        else
            echo "       curl failed with exit ${rc}." >&2
        fi
        echo "       Choose a ref that has the worker and pass it explicitly, for example:" >&2
        echo "         sudo env VPS_SETUP_REF=main bash vps-init.sh" >&2
        echo "       An explicit VPS_SETUP_REF replaces the value saved in ${ENV_FILE}." >&2
        exit 1
    fi
}

# Fetch every worker before touching the installed copies. download() already
# rejects a missing or empty file. bash -n runs only after the whole set is
# present, and a failure here does not install anything.
stage_workers() {
    local dest_dir="$1"
    shift
    local script
    mkdir -p "$dest_dir"
    for script in "$@"; do
        download "$script" "$dest_dir/$script"
    done
    for script in "$@"; do
        if [[ ! -s "$dest_dir/$script" ]]; then
            echo "ERROR: ${script} from VPS_SETUP_REF='${VPS_SETUP_REF}' is empty." >&2
            exit 1
        fi
        if ! bash -n "$dest_dir/$script"; then
            echo "ERROR: ${script} from VPS_SETUP_REF='${VPS_SETUP_REF}' failed bash -n." >&2
            exit 1
        fi
    done
}

# install -m 0755 writes a new file, then rename replaces the installed path.
# Temps stay in the destination directory so the rename is on one filesystem.
# Nothing is renamed until every staged file has been copied.
install_staged_workers() {
    local stage="$1" dest_dir="$2"
    shift 2
    local script tmp
    local -a pending=()
    mkdir -p "$dest_dir"
    for script in "$@"; do
        if [[ ! -s "$stage/$script" ]]; then
            echo "ERROR: staged ${script} is missing or empty." >&2
            rm -f "${pending[@]}"
            exit 1
        fi
        tmp="$(mktemp -p "$dest_dir")"
        if ! install -m 0755 "$stage/$script" "$tmp"; then
            rm -f "$tmp" "${pending[@]}"
            exit 1
        fi
        pending+=("$tmp")
    done
    local i=0
    for script in "$@"; do
        mv -f "${pending[$i]}" "$dest_dir/$script"
        i=$((i + 1))
    done
}

# --no-tui-tools and --skip-tui-tools set INSTALL_TUI_TOOLS=0.
# --docker sets INSTALL_DOCKER=1. --no-docker and --skip-docker set it to 0.
# --dashboard sets INSTALL_DASHBOARD=1. --no-dashboard turns it off.
# --report, --list-runs, and --log are handled before provisioning.
# Other arguments are ignored so a future flag does not make an older caller fail.
vps_parse_init_args() {
    local arg
    VPS_INIT_REPORT=0
    VPS_INIT_LIST_RUNS=0
    VPS_INIT_CHECKLIST_ARGS=()
    while [[ $# -gt 0 ]]; do
        arg="$1"
        case "$arg" in
            --no-tui-tools|--skip-tui-tools) INSTALL_TUI_TOOLS=0 ;;
            --tui-tools) INSTALL_TUI_TOOLS=1 ;;
            --docker) INSTALL_DOCKER=1 ;;
            --no-docker|--skip-docker) INSTALL_DOCKER=0 ;;
            --dashboard) INSTALL_DASHBOARD=1 ;;
            --no-dashboard) INSTALL_DASHBOARD=0 ;;
            --no-color) VPS_NO_COLOR=1 ;;
            --source)
                shift
                [[ $# -gt 0 ]] || { vps_ui_fail "--source requires vendored, upstream, or upstream-latest"; exit 1; }
                SKILLPACK_SOURCE="$1"
                ;;
            --source=*)
                SKILLPACK_SOURCE="${arg#--source=}"
                ;;
            --report|-r)
                VPS_INIT_REPORT=1
                VPS_INIT_CHECKLIST_ARGS+=(--report)
                ;;
            --list-runs)
                VPS_INIT_LIST_RUNS=1
                VPS_INIT_CHECKLIST_ARGS+=(--list-runs)
                ;;
            --quiet|-q) VPS_INIT_CHECKLIST_ARGS+=(--quiet) ;;
            --history)
                shift
                [[ $# -gt 0 ]] || { vps_ui_fail "--history requires a non-negative integer"; exit 1; }
                VPS_INIT_CHECKLIST_ARGS+=(--history "$1")
                ;;
            --history=*) VPS_INIT_CHECKLIST_ARGS+=("$arg") ;;
            --log)
                shift
                [[ $# -gt 0 ]] || { vps_ui_fail "--log requires a file path"; exit 1; }
                VPS_INIT_REPORT=1
                VPS_INIT_CHECKLIST_ARGS+=(--report --log "$1")
                ;;
            --log=*)
                VPS_INIT_REPORT=1
                VPS_INIT_CHECKLIST_ARGS+=(--report "$arg")
                ;;
        esac
        shift
    done
}

vps_init_run_report() {
    local checklist=""
    if [[ -x "${SBIN_DIR}/VerifyChecklist.sh" ]]; then
        checklist="${SBIN_DIR}/VerifyChecklist.sh"
    elif [[ -x "$(dirname "${BASH_SOURCE[0]}")/VerifyChecklist.sh" ]]; then
        checklist="$(dirname "${BASH_SOURCE[0]}")/VerifyChecklist.sh"
    fi
    if [[ -z "$checklist" ]]; then
        vps_ui_fail "VerifyChecklist.sh is not installed. Run the installer first."
        exit 1
    fi
    if (( ${#VPS_INIT_CHECKLIST_ARGS[@]} == 0 )); then
        VPS_INIT_CHECKLIST_ARGS=(--report)
    fi
    if [[ "${VPS_NO_COLOR:-0}" == "1" ]]; then
        VPS_INIT_CHECKLIST_ARGS+=(--no-color)
    fi
    exec bash "$checklist" "${VPS_INIT_CHECKLIST_ARGS[@]}"
}

# The whole run is one function so `curl | bash` cannot execute a prefix and
# then let a child read the rest of this script. The call is the last line.
run_vps_init() {
vps_parse_init_args "$@"
if (( VPS_INIT_REPORT || VPS_INIT_LIST_RUNS )); then
    vps_init_run_report
fi
vps_ui_banner "VPSsetup installer"
capture_explicit_options
new_config=0
if [[ -f "$ENV_FILE" && "$OVERWRITE_CONFIG" != "1" ]]; then
    vps_ui_info "Using existing $ENV_FILE; edit this file to change settings."
    # shellcheck source=/dev/null
    source "$ENV_FILE"
    apply_explicit_setup_ref
    apply_explicit_options
else
    if (( VPS_SETUP_REF_EXPLICIT )); then
        VPS_SETUP_REF="$VPS_SETUP_REF_REQUESTED"
    else
        VPS_SETUP_REF="main"
    fi
    BASE="https://raw.githubusercontent.com/MahaKoala/VPSsetup/${VPS_SETUP_REF}"
    template="$(mktemp)"
    download bootstrap.env "$template"
    # Source template defaults; variables explicitly passed by the operator win.
    # shellcheck source=/dev/null
    source "$template"
    apply_explicit_options
    new_config=1
fi
: "${SKILLPACK_SOURCE:=vendored}"
case "$SKILLPACK_SOURCE" in
    vendored|upstream|upstream-latest) ;;
    *)
        vps_ui_fail "SKILLPACK_SOURCE must be vendored, upstream, or upstream-latest"
        exit 1
        ;;
esac
: "${HARNESS_SOURCE:=upstream}"
case "$HARNESS_SOURCE" in
    snapshot|fork|upstream) ;;
    *)
        vps_ui_fail "HARNESS_SOURCE must be snapshot, fork, or upstream"
        exit 1
        ;;
esac
: "${PI_ROAM_MODE:=manual}"
case "$PI_ROAM_MODE" in
    manual|auto) ;;
    *)
        vps_ui_fail "PI_ROAM_MODE must be manual or auto"
        exit 1
        ;;
esac
: "${INSTALL_OMP:=0}"
: "${INSTALL_MINI_SWE_AGENT:=0}"
: "${INSTALL_PI:=0}"
: "${INSTALL_PI_DURABLE:=0}"
: "${INSTALL_PI_ROAM:=0}"
: "${VPS_USER:=maha}"
: "${SSH_ID:=mahakoala}"
: "${SSH_ID_TYPED_KEYS:=ED25519 ECDSA RSA}"
: "${SSH_GH_USER:=}"
: "${SSH_AUTHORIZED_KEYS:=}"
: "${INSTALL_BREW:=0}"
: "${INSTALL_TOOLS:=0}"
: "${INSTALL_VIBECODE_CRUSH:=0}"
: "${INSTALL_DASHBOARD:=0}"
: "${VPS_SETUP_REF:=main}"
: "${INSTALL_TAILSCALE:=1}"
: "${INSTALL_TUI_TOOLS:=1}"
: "${TAILSCALE_AUTHKEY:=}"

interactive=0
if [[ "$NONINTERACTIVE" != "1" && "$new_config" == "1" && -r /dev/tty && -w /dev/tty ]]; then
    interactive=1
fi

# The menu asks these questions itself. The older plain prompts stay only
# when the menu is turned off, so a whiptail run is not mixed with read -p.
if (( interactive )) && [[ "${VPS_MENU:-auto}" == "0" ]]; then
    echo "Press Enter to keep defaults. All actions are confirmed before execution."
    read -r -p "Linux admin username [$VPS_USER]: " answer </dev/tty
    VPS_USER="${answer:-$VPS_USER}"
    read -r -p "Hostname [auto-detect]: " answer </dev/tty
    # shellcheck disable=SC2034
    [[ -n "$answer" ]] && VPS_HOSTNAME="$answer"
    read -r -p "SSHID identifier [$SSH_ID]: " answer </dev/tty
    SSH_ID="${answer:-$SSH_ID}"
    read -r -p "GitHub SSH-key username [$SSH_GH_USER]: " answer </dev/tty
    SSH_GH_USER="${answer:-$SSH_GH_USER}"
    read -r -p "Install Homebrew? [y/N]: " answer </dev/tty
    if [[ "$answer" =~ ^[Yy] ]]; then INSTALL_BREW=1; INSTALL_BREW_PACKAGES=1; fi
    read -r -p "Install AI coding tools? [y/N]: " answer </dev/tty
    if [[ "$answer" =~ ^[Yy] ]]; then INSTALL_TOOLS=1; INSTALL_BREW=1; INSTALL_BREW_PACKAGES=1; fi
    read -r -p "Configure optional Crush vibe-coding tools? [y/N]: " answer </dev/tty
    if [[ "$answer" =~ ^[Yy] ]]; then
        INSTALL_VIBECODE_CRUSH=1
        INSTALL_BREW=1
    fi
    read -r -p "Stage DeepSeek Super-Agent research source (no execution)? [y/N]: " answer </dev/tty
    [[ "$answer" =~ ^[Yy] ]] && STAGE_DEEPSEEK_SUPERAGENT=1
    read -r -p "Install Tailscale? [Y/n]: " answer </dev/tty
    [[ "$answer" =~ ^[Nn] ]] && INSTALL_TAILSCALE=0
    read -r -p "Install TUI tools (bmon, iftop, vnstat, btm, gping, lsd)? [Y/n]: " answer </dev/tty
    [[ "$answer" =~ ^[Nn] ]] && INSTALL_TUI_TOOLS=0
    if [[ "$INSTALL_TAILSCALE" == "1" ]]; then
        read -r -s -p "Optional Tailscale auth key (blank to authenticate later): " answer </dev/tty
        echo
        [[ -n "$answer" ]] && TAILSCALE_AUTHKEY="$answer"
        unset answer
    fi
    read -r -p "Proceed with provisioning as $VPS_USER? [y/N]: " answer </dev/tty
    [[ "$answer" =~ ^[Yy] ]] || { echo "Cancelled"; exit 1; }
fi

if [[ "$new_config" == "1" && -z "$SSH_ID$SSH_GH_USER$SSH_AUTHORIZED_KEYS" ]]; then
    vps_ui_fail "Configure SSH_ID, SSH_GH_USER or SSH_AUTHORIZED_KEYS before first bootstrap."
    exit 1
fi

# Reuse the persisted settings for subsequent worker invocations.
# A first install has no file yet; it is written only after workers install.
if [[ -f "$ENV_FILE" ]]; then
    # shellcheck source=/dev/null
    source "$ENV_FILE"
    apply_explicit_setup_ref
    apply_explicit_options
else
    apply_explicit_setup_ref
fi
vps_ui_step "VPSsetup: $VPS_SETUP_REF"
if [[ "${INSTALL_VIBECODE_CRUSH:-0}" == "1" && "${INSTALL_BREW:-0}" != "1" && "${CRUSH_CONFIG_ONLY:-0}" != "1" ]]; then
    vps_ui_fail "Crush needs Homebrew. Set INSTALL_BREW=1 or CRUSH_CONFIG_ONLY=1."
    exit 1
fi
if [[ "${INSTALL_TOOLS:-0}" == "1" && "${INSTALL_BREW:-0}" != "1" ]]; then
    vps_ui_fail "INSTALL_TOOLS=1 requires INSTALL_BREW=1."
    exit 1
fi

_vps_lib_dir="${VPS_LIB_DIR:-/usr/local/lib/vpssetup}"
mkdir -p "$_vps_lib_dir"
_script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" 2>/dev/null && pwd || true)"
if [[ -f "$_script_dir/lib/vps-menu.sh" ]]; then
    cp -f "$_script_dir/lib/vps-menu.sh" "$_script_dir/lib/vps-thirdparty-skills.sh" \
        "$_script_dir/lib/vps-design-skills.sh" "$_script_dir/lib/vps-category-skills.sh" \
        "$_script_dir/lib/vps-ui.sh" \
        "$_script_dir/lib/vps-harnesses.sh" \
        "$_vps_lib_dir/" 2>/dev/null || true
    if [[ -d "$_script_dir/icsds" ]]; then
        mkdir -p /usr/local/share/vpssetup
        rm -rf /usr/local/share/vpssetup/icsds /usr/local/share/vpssetup/skillpacks \
            /usr/local/share/vpssetup/harnesses /usr/local/share/vpssetup/vps-dashboard
        cp -a "$_script_dir/icsds" "$_script_dir/skillpacks" /usr/local/share/vpssetup/
        if [[ -d "$_script_dir/harnesses" ]]; then
            cp -a "$_script_dir/harnesses" /usr/local/share/vpssetup/
        fi
        if [[ -d "$_script_dir/vps-dashboard" ]]; then
            cp -a "$_script_dir/vps-dashboard" /usr/local/share/vpssetup/
        fi
    fi
else
    # The context files ride in the GitHub archive of this same ref. A separate
    # committed tarball would be a second copy that can drift from these files.
    # The archive is still checked for absolute paths, "..", hard links,
    # device files, and symlinks that resolve outside the tree.
    _archive="$(mktemp)"
    if curl -fLsS "https://github.com/MahaKoala/VPSsetup/archive/refs/heads/${VPS_SETUP_REF}.tar.gz" \
        -o "$_archive" </dev/null || \
       curl -fLsS "https://github.com/MahaKoala/VPSsetup/archive/refs/tags/${VPS_SETUP_REF}.tar.gz" \
        -o "$_archive" </dev/null || \
       curl -fLsS "https://github.com/MahaKoala/VPSsetup/archive/${VPS_SETUP_REF}.tar.gz" \
        -o "$_archive" </dev/null || \
       curl -fLsS "https://codeload.github.com/MahaKoala/VPSsetup/tar.gz/${VPS_SETUP_REF}" \
        -o "$_archive" </dev/null; then
        if vps_archive_is_safe "$_archive"; then
            _top="$(mktemp -d)"
            tar -xzf "$_archive" -C "$_top"
            _root="$(find "$_top" -mindepth 1 -maxdepth 1 -type d -print -quit)"
            mkdir -p "$_vps_lib_dir" /usr/local/share/vpssetup
            cp -f "$_root/lib/"*.sh "$_vps_lib_dir/" 2>/dev/null || true
            rm -rf /usr/local/share/vpssetup/icsds /usr/local/share/vpssetup/skillpacks \
                /usr/local/share/vpssetup/harnesses /usr/local/share/vpssetup/vps-dashboard
            cp -a "$_root/icsds" "$_root/skillpacks" /usr/local/share/vpssetup/ 2>/dev/null || true
            cp -a "$_root/harnesses" /usr/local/share/vpssetup/ 2>/dev/null || true
            cp -a "$_root/vps-dashboard" /usr/local/share/vpssetup/ 2>/dev/null || true
            rm -rf "$_top"
        else
            echo "WARN: context archive for ${VPS_SETUP_REF} failed the path check." >&2
        fi
    else
        echo "WARN: context archive for ${VPS_SETUP_REF} was not downloaded. Menu and ICSDS stay on built-in prompts." >&2
    fi
    rm -f "$_archive"
    for _lib in lib/vps-menu.sh lib/vps-thirdparty-skills.sh lib/vps-design-skills.sh lib/vps-category-skills.sh lib/vps-ui.sh lib/vps-harnesses.sh; do
        curl -fLsS --retry 3 --connect-timeout 10 --max-time 120 \
            "$BASE/$_lib" -o "$_vps_lib_dir/${_lib##*/}" </dev/null \
            || echo "WARN: $_lib is not at ${VPS_SETUP_REF}; continuing without it." >&2
    done
fi
# umask 077 leaves the copied lib and share trees unreadable by $VPS_USER.
# Reopen them before any worker runs harness or skillpack installs as that user.
if [[ -f "$_vps_lib_dir/vps-menu.sh" ]]; then
    # shellcheck disable=SC1091
    source "$_vps_lib_dir/vps-menu.sh"
fi
if declare -F vps_prepare_shared_payload >/dev/null 2>&1; then
    vps_prepare_shared_payload
else
    chmod 755 "$_vps_lib_dir" /usr/local/share/vpssetup 2>/dev/null || true
    if [[ -d "$_vps_lib_dir" ]]; then
        find -P "$_vps_lib_dir" -type d -exec chmod 755 {} + 2>/dev/null || true
        find -P "$_vps_lib_dir" -type f -perm -u+x -exec chmod 755 {} + 2>/dev/null || true
        find -P "$_vps_lib_dir" -type f ! -perm -u+x -exec chmod 644 {} + 2>/dev/null || true
    fi
    if [[ -d /usr/local/share/vpssetup ]]; then
        find -P /usr/local/share/vpssetup -type d -exec chmod 755 {} + 2>/dev/null || true
        find -P /usr/local/share/vpssetup -type f -perm -u+x -exec chmod 755 {} + 2>/dev/null || true
        find -P /usr/local/share/vpssetup -type f ! -perm -u+x -exec chmod 644 {} + 2>/dev/null || true
    fi
fi
if [[ -f "$_vps_lib_dir/vps-ui.sh" ]]; then
    # shellcheck disable=SC1091
    source "$_vps_lib_dir/vps-ui.sh"
fi
if [[ -f "$_vps_lib_dir/vps-menu.sh" ]]; then
    # shellcheck disable=SC1091
    source "$_vps_lib_dir/vps-menu.sh"
    vps_apply_preset "${VPS_PRESET:-}"
    apply_explicit_options
    _menu_engine="$(vps_menu_engine)"
    if [[ "$_menu_engine" != none ]]; then
        vps_menu_run "$_menu_engine" || exit 1
        VPS_MENU_INSTALLED=1
    fi
    vps_resolve_inherit
    vps_apply_brew_dependencies
fi

worker_scripts=(
    vps-init.sh
    vps-swap.sh
    vps-bootstrap.sh
    vps-harden.sh
    vps-finalize-lockdown.sh
    vps-fail2ban-allowlist-expire.sh
    vps-fail2ban-ignore-jump.sh
    vps-tools.sh
    vps-skillpacks.sh
    vps-icsds.sh
    VerifyChecklist.sh
)
if [[ "${INSTALL_VIBECODE_CRUSH:-0}" == "1" ]]; then
    worker_scripts+=(vps-vibecode-crush.sh)
fi
if [[ "${INSTALL_DASHBOARD:-0}" == "1" ]]; then
    worker_scripts+=(vps-dashboard.sh)
fi
if [[ "${STAGE_DEEPSEEK_SUPERAGENT:-0}" == "1" ]]; then
    worker_scripts+=(vps-deepseek-superagent.sh)
fi

vps_ui_info "Downloading shared standalone worker scripts from $BASE"
stage_workers "$WORKER_STAGE" "${worker_scripts[@]}"
install_staged_workers "$WORKER_STAGE" "$SBIN_DIR" "${worker_scripts[@]}"
if [[ "$new_config" == "1" ]]; then
    # Write shell-safe values, not interpolated or unescaped double-quoted secrets.
    # VPS_SETUP_REF is written once. The template also defines it, and writing
    # both leaves two assignments; bash keeps the last one.
    printf '# Generated by VPSsetup; permissions 0600\n' > "$ENV_FILE"
    while IFS= read -r name; do
        [[ -n "$name" ]] || continue
        [[ "$name" == "VPS_SETUP_REF" ]] && continue
        if vps_env_name_forbidden "$name"; then
            continue
        fi
        printf '%s=%q\n' "$name" "${!name}" >> "$ENV_FILE"
    done < <(awk -F= '/^[A-Z][A-Z0-9_]*=/{print $1}' "$template")
    printf 'VPS_SETUP_REF=%q\n' "$VPS_SETUP_REF" >> "$ENV_FILE"
    chmod 600 "$ENV_FILE"
fi
if (( VPS_SETUP_REF_EXPLICIT )); then
    persist_setup_ref "$ENV_FILE" "$VPS_SETUP_REF"
fi
persist_option_flags "$ENV_FILE"
for _persist_name in SKILLPACK_MATTPOCOCK MATTPOCOCK_SKILLS_REF SKILLPACK_ECC \
    ECC_PROFILE ECC_REF ECC_CLAUDE_HOOKS SKILLPACK_AGENCY AGENCY_AGENTS_REF \
    SKILLPACK_WSHOBSON WSHOBSON_AGENTS_REF WSHOBSON_PLUGINS \
    SKILLPACK_DESIGN VPS_DESIGN_SKILLS \
    SKILLPACK_WORKFLOW_PLUS VPS_WORKFLOW_PLUS_SKILLS \
    SKILLPACK_MARKETING VPS_MARKETING_SKILLS \
    SKILLPACK_DOCS_CREATIVE VPS_DOCS_CREATIVE_SKILLS \
    SKILLPACK_DESIGN_MOTION VPS_DESIGN_MOTION_SKILLS \
    SKILLPACK_NATIVE_GUIDES VPS_NATIVE_GUIDES_SKILLS \
    SKILLPACK_AGENT_SKILLS SKILLPACK_SECURITY_AUDIT SKILLPACK_OBSIDIAN \
    SKILLPACK_EGM SKILLPACK_PSTACK SKILLPACK_SOURCE \
    INSTALL_BREW INSTALL_GEMINI_CLI \
    INSTALL_OMP INSTALL_MINI_SWE_AGENT INSTALL_PI INSTALL_PI_DURABLE INSTALL_PI_ROAM \
    HARNESS_SOURCE PI_ROAM_MODE \
    INSTALL_ICSDS ICSDS_SCOPE ICSDS_SOURCE ICSDS_REPO ICSDS_REF ICSDS_TOKEN_FILE \
    INSTALL_SKILLPACKS VPS_MENU_UI; do
    upper="${_persist_name^^}"
    case "$upper" in
        *KEY*|*TOKEN*|*SECRET*|*PASSWORD*|VPS_MENU) continue ;;
    esac
    if [[ -n "${!_persist_name+x}" ]]; then
        persist_env_assignment "$ENV_FILE" "$_persist_name" "${!_persist_name}"
    fi
done
unset _persist_name upper
if declare -F vps_menu_persist >/dev/null 2>&1; then
    vps_menu_persist "$ENV_FILE"
fi
vps_strip_forbidden_env "$ENV_FILE"

vps_ui_step "Stage 1: dynamic swap"
"$SBIN_DIR/vps-swap.sh" || vps_ui_warn "swap setup failed (unsupported filesystem or container?); continuing without swap"
vps_ui_step "Stage 2: OS packages, user, SSH keys"
"$SBIN_DIR/vps-bootstrap.sh"
if [[ "$RUN_HARDEN" == "1" ]]; then
    vps_ui_step "Stage 3: SSH, UFW, Tailscale, security"
    "$SBIN_DIR/vps-harden.sh"
fi
if [[ "${INSTALL_TOOLS:-0}" == "1" || "${INSTALL_TOOLS_EFFECTIVE:-0}" == "1" \
    || "${INSTALL_OPENCODE:-0}" == "1" || "${INSTALL_CRUSH_CLI:-0}" == "1" \
    || "${INSTALL_CODEX:-0}" == "1" || "${INSTALL_CLAUDE_CODE:-0}" == "1" \
    || "${INSTALL_CLAUDE_STATUSLINE:-0}" == "1" || "${INSTALL_TMUXAI:-0}" == "1" \
    || "${INSTALL_OLLAMA:-0}" == "1" || "${INSTALL_GEMINI_CLI:-0}" == "1" \
    || "${INSTALL_OMP:-0}" == "1" || "${INSTALL_MINI_SWE_AGENT:-0}" == "1" \
    || "${INSTALL_PI:-0}" == "1" || "${INSTALL_PI_DURABLE:-0}" == "1" \
    || "${INSTALL_PI_ROAM:-0}" == "1" \
    || "${INSTALL_CLI_TOOLS:-0}" == "1" ]]; then
    vps_ui_step "Stage 4: optional development tools"
    "$SBIN_DIR/vps-tools.sh"
fi
if [[ "${INSTALL_VIBECODE_CRUSH:-0}" == "1" ]]; then
    vps_ui_step "Optional stage: Crush vibe coding"
    "$SBIN_DIR/vps-vibecode-crush.sh"
fi
if [[ "${INSTALL_DASHBOARD:-0}" == "1" ]]; then
    vps_ui_step "Optional stage: Tailscale status dashboard"
    # Password via prompt / DASHBOARD_PASSWORD / DASHBOARD_PASSWORD_STDIN only.
    # Never put the password on a sudo argv.
    "$SBIN_DIR/vps-dashboard.sh"
fi
if [[ "${STAGE_DEEPSEEK_SUPERAGENT:-0}" == "1" ]]; then
    vps_ui_step "Optional stage: DeepSeek Super-Agent source only"
    "$SBIN_DIR/vps-deepseek-superagent.sh"
fi
if [[ "${SKILLPACK_MATTPOCOCK:-0}" == "1" || "${SKILLPACK_ECC:-0}" == "1" || "${SKILLPACK_AGENCY:-0}" == "1" || "${SKILLPACK_WSHOBSON:-0}" == "1" || "${SKILLPACK_DESIGN:-0}" == "1" || "${SKILLPACK_AGENT_SKILLS:-0}" == "1" || "${SKILLPACK_SECURITY_AUDIT:-0}" == "1" || "${SKILLPACK_OBSIDIAN:-0}" == "1" || "${SKILLPACK_EGM:-0}" == "1" || "${SKILLPACK_PSTACK:-0}" == "1" || "${SKILLPACK_WORKFLOW_PLUS:-0}" == "1" || "${SKILLPACK_MARKETING:-0}" == "1" || "${SKILLPACK_DOCS_CREATIVE:-0}" == "1" || "${SKILLPACK_DESIGN_MOTION:-0}" == "1" || "${SKILLPACK_NATIVE_GUIDES:-0}" == "1" || -n "${INSTALL_SKILLPACKS:-}" || ( -n "${VPS_DESIGN_SKILLS:-}" && "${VPS_DESIGN_SKILLS}" != "none" ) || ( -n "${VPS_WORKFLOW_PLUS_SKILLS:-}" && "${VPS_WORKFLOW_PLUS_SKILLS}" != "none" ) || ( -n "${VPS_MARKETING_SKILLS:-}" && "${VPS_MARKETING_SKILLS}" != "none" ) || ( -n "${VPS_DOCS_CREATIVE_SKILLS:-}" && "${VPS_DOCS_CREATIVE_SKILLS}" != "none" ) || ( -n "${VPS_DESIGN_MOTION_SKILLS:-}" && "${VPS_DESIGN_MOTION_SKILLS}" != "none" ) || ( -n "${VPS_NATIVE_GUIDES_SKILLS:-}" && "${VPS_NATIVE_GUIDES_SKILLS}" != "none" ) ]]; then
    vps_ui_step "Skillpacks"
    # A skillpack or one ECC target must not skip ICSDS, the checklist, or
    # the rest of the install. Failures are warnings in VerifyChecklist.
    if ! "$SBIN_DIR/vps-skillpacks.sh"; then
        vps_ui_warn "skillpacks exited non-zero. Later stages still run."
        install -d -m 755 /var/lib/vps
        printf '%s\n' "skillpacks exited non-zero" >> /var/lib/vps/skillpack.warn
    fi
fi
if [[ "${INSTALL_ICSDS:-0}" == "1" || -n "${INSTALL_SKILLPACKS:-}" || "${INSTALL_GEMINI_CLI:-0}" == "1" ]]; then
    vps_ui_step "ICSDS agent context"
    if ! "$SBIN_DIR/vps-icsds.sh"; then
        vps_ui_warn "ICSDS exited non-zero. The checklist still runs."
        install -d -m 755 /var/lib/vps
        printf '%s\n' "ICSDS exited non-zero" >> /var/lib/vps/icsds-fetch.warn
    fi
fi
# First interactive installs, menu installs, and every re-run that installs
# get the checklist. NONINTERACTIVE first installs still wait for RUN_VERIFY=1.
if [[ "$RUN_VERIFY" == "1" || "$interactive" == "1" || "${VPS_MENU_INSTALLED:-0}" == "1" || "$new_config" != "1" ]]; then
    vps_ui_step "Stage 5: verification"
    "$SBIN_DIR/VerifyChecklist.sh"
fi

vps_ui_ok "VPSsetup finished; configuration: $ENV_FILE"
vps_ui_info "Connect using: ssh $VPS_USER@<server-ip-or-hostname>"
vps_ui_info "Keep an existing root console open until the new SSH key login works."
if [[ "$RUN_HARDEN" == "1" ]]; then
    vps_ui_info "Root SSH stays key-only until that login succeeds. It is not disabled early."
    vps_ui_info "Log in ONCE as ${VPS_USER} with your public key:"
    vps_ui_cmd "ssh ${VPS_USER}@<server-ip-or-hostname>"
    vps_ui_info "After sshd accepts a key login for ${VPS_USER}, root login is removed"
    vps_ui_info "(PermitRootLogin no, root dropped from AllowUsers). The check runs about once"
    vps_ui_info "a minute via vps-finalize-lockdown.timer on every target (container, pod, or VM)."
    vps_ui_info "To apply it immediately after the login:"
    vps_ui_cmd "sudo /usr/local/sbin/vps-finalize-lockdown.sh"
    vps_ui_info "Review the latest bootstrap run:"
    vps_ui_cmd "sudo /usr/local/sbin/vps-init.sh --report"
    vps_ui_cmd "sudo /usr/local/sbin/vps-init.sh --list-runs"
    vps_ui_cmd "sudo /usr/local/sbin/vps-init.sh --log /var/log/vps-bootstrap/latest.log"
fi
VPS_INIT_DONE=1
}

VPS_INIT_DONE=0
run_vps_init "$@"
