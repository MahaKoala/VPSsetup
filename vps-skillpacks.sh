#!/usr/bin/env bash
# Install third-party skillpacks for the harnesses the operator selected.
# mattpocock/skills (MIT), affaan-m/ecc (MIT), and msitarzewski/agency-agents (MIT).
# Vendored packs, including the pinned upstream copies under skillpacks/, install
# from this repository. Off unless the flag, INSTALL_SKILLPACKS, or a preset enables them.
set -Eeuo pipefail

[[ $EUID -eq 0 ]] || { echo "Must run as root" >&2; exit 1; }

while [[ $# -gt 0 ]]; do
    case "$1" in
        --source)
            shift
            [[ $# -gt 0 ]] || { echo "ERROR: --source requires vendored, upstream, or upstream-latest." >&2; exit 1; }
            SKILLPACK_SOURCE="$1"
            ;;
        --source=*)
            SKILLPACK_SOURCE="${1#--source=}"
            ;;
        -h|--help)
            echo "Usage: vps-skillpacks.sh [--source vendored|upstream|upstream-latest]"
            exit 0
            ;;
        *)
            echo "ERROR: unknown argument $1" >&2
            exit 1
            ;;
    esac
    shift
done

ENV_FILE="${ENV_FILE:-/etc/vps/bootstrap.env}"
skill_flag_names=(
    SKILLPACK_MATTPOCOCK MATTPOCOCK_SKILLS_REF SKILLPACK_ECC ECC_PROFILE
    ECC_REF ECC_CLAUDE_HOOKS SKILLPACK_AGENCY AGENCY_AGENTS_REF
    SKILLPACK_WSHOBSON WSHOBSON_AGENTS_REF WSHOBSON_PLUGINS
    SKILLPACK_DESIGN VPS_DESIGN_SKILLS
    SKILLPACK_WORKFLOW_PLUS VPS_WORKFLOW_PLUS_SKILLS
    SKILLPACK_MARKETING VPS_MARKETING_SKILLS
    SKILLPACK_DOCS_CREATIVE VPS_DOCS_CREATIVE_SKILLS
    SKILLPACK_DESIGN_MOTION VPS_DESIGN_MOTION_SKILLS
    SKILLPACK_NATIVE_GUIDES VPS_NATIVE_GUIDES_SKILLS
    SKILLPACK_AGENT_SKILLS SKILLPACK_SECURITY_AUDIT SKILLPACK_OBSIDIAN
    SKILLPACK_EGM SKILLPACK_PSTACK SKILLPACK_SOURCE
    INSTALL_CLAUDE_CODE INSTALL_CODEX INSTALL_GEMINI_CLI
    INSTALL_OMP INSTALL_PI INSTALL_PI_ROAM
    INSTALL_OPENCODE INSTALL_CRUSH_CLI INSTALL_VIBECODE_CRUSH INSTALL_TMUXAI
    TMUXAI_SKILLS_ENABLED
)
skill_flag_set=()
skill_flag_val=()
for _name in "${skill_flag_names[@]}"; do
    if [[ -n "${!_name+x}" ]]; then
        skill_flag_set+=("$_name")
        skill_flag_val+=("${!_name}")
    fi
done
if [[ -r "$ENV_FILE" ]]; then
    # shellcheck disable=SC1090
    source "$ENV_FILE"
fi
for _i in "${!skill_flag_set[@]}"; do
    printf -v "${skill_flag_set[$_i]}" '%s' "${skill_flag_val[$_i]}"
done
unset _name _i

LIB_DIR="${VPS_LIB_DIR:-/usr/local/lib/vpssetup}"
if [[ -f "$LIB_DIR/vps-thirdparty-skills.sh" ]]; then
    # shellcheck disable=SC1091
    source "$LIB_DIR/vps-thirdparty-skills.sh"
elif [[ -f "$(dirname "$0")/../lib/vps-thirdparty-skills.sh" ]]; then
    # shellcheck disable=SC1091
    source "$(dirname "$0")/../lib/vps-thirdparty-skills.sh"
else
    echo "ERROR: vps-thirdparty-skills.sh is not installed." >&2
    exit 1
fi
if [[ -f "$LIB_DIR/vps-design-skills.sh" ]]; then
    # shellcheck disable=SC1091
    source "$LIB_DIR/vps-design-skills.sh"
elif [[ -f "$(dirname "$0")/../lib/vps-design-skills.sh" ]]; then
    # shellcheck disable=SC1091
    source "$(dirname "$0")/../lib/vps-design-skills.sh"
fi
if [[ -f "$LIB_DIR/vps-category-skills.sh" ]]; then
    # shellcheck disable=SC1091
    source "$LIB_DIR/vps-category-skills.sh"
elif [[ -f "$(dirname "$0")/../lib/vps-category-skills.sh" ]]; then
    # shellcheck disable=SC1091
    source "$(dirname "$0")/../lib/vps-category-skills.sh"
fi

: "${VPS_USER:=maha}"
: "${SKILLPACK_MATTPOCOCK:=0}"
: "${SKILLPACK_ECC:=0}"
: "${SKILLPACK_AGENCY:=0}"
: "${AGENCY_AGENTS_REF:=dca2ec4dfad654e7e0b355786aa79566ecdeb7d1}"
: "${SKILLPACK_WSHOBSON:=0}"
: "${WSHOBSON_AGENTS_REF:=ec7a90c03fcb6a453bf79e14de611b23d04c1c53}"
: "${WSHOBSON_PLUGINS:=starter}"
: "${SKILLPACK_DESIGN:=0}"
: "${VPS_DESIGN_SKILLS:=none}"
: "${SKILLPACK_WORKFLOW_PLUS:=0}"
: "${VPS_WORKFLOW_PLUS_SKILLS:=none}"
: "${SKILLPACK_MARKETING:=0}"
: "${VPS_MARKETING_SKILLS:=none}"
: "${SKILLPACK_DOCS_CREATIVE:=0}"
: "${VPS_DOCS_CREATIVE_SKILLS:=none}"
: "${SKILLPACK_DESIGN_MOTION:=0}"
: "${VPS_DESIGN_MOTION_SKILLS:=none}"
: "${SKILLPACK_NATIVE_GUIDES:=0}"
: "${VPS_NATIVE_GUIDES_SKILLS:=none}"
: "${SKILLPACK_AGENT_SKILLS:=0}"
: "${SKILLPACK_SECURITY_AUDIT:=0}"
: "${SKILLPACK_OBSIDIAN:=0}"
: "${SKILLPACK_EGM:=0}"
: "${SKILLPACK_PSTACK:=0}"
: "${SKILLPACK_SOURCE:=vendored}"
if ! vps_skillpack_source_ok "$SKILLPACK_SOURCE"; then
    echo "ERROR: SKILLPACK_SOURCE must be vendored, upstream, or upstream-latest." >&2
    exit 1
fi
: "${MATTPOCOCK_SKILLS_REF:=v1.3.2}"
: "${ECC_REF:=v2.2.3}"
: "${ECC_PROFILE:=core}"
: "${ECC_CLAUDE_HOOKS:=off}"

home="$(getent passwd "$VPS_USER" | cut -d: -f6)"
[[ -n "$home" && -d "$home" ]] || { echo "ERROR: no home for $VPS_USER" >&2; exit 1; }

# This run's skillpack problems. VerifyChecklist prints each line as a warning.
# The core install still exits 0 so ICSDS and the checklist run.
rm -f /var/lib/vps/skillpack.warn
vps_skillpack_warn() {
    echo "WARN: $*" >&2
    install -d -m 755 /var/lib/vps
    printf '%s\n' "$*" >> /var/lib/vps/skillpack.warn
}

# Earlier installs left root-owned mode-700 trees inside these directories.
# Repair them before mattpocock, ECC, or the vendored packs touch them.
vps_repair_user_harness_dirs "$home"
if [[ -f "$LIB_DIR/vps-menu.sh" ]]; then
    # shellcheck disable=SC1091
    source "$LIB_DIR/vps-menu.sh"
elif [[ -f "$(dirname "$0")/../lib/vps-menu.sh" ]]; then
    # shellcheck disable=SC1091
    source "$(dirname "$0")/../lib/vps-menu.sh"
fi
if declare -F vps_prepare_shared_payload >/dev/null 2>&1; then
    vps_prepare_shared_payload
fi
if declare -F vps_prune_deselected >/dev/null 2>&1; then
    vps_prune_deselected
fi

_skill_tmps=()
cleanup_skillpacks() {
    local rc=$? d
    if [[ ${#_skill_tmps[@]} -gt 0 ]]; then
        for d in "${_skill_tmps[@]}"; do
            rm -rf "$d" || true
        done
    fi
    if [[ -n "${VPS_NODE_TMP:-}" ]]; then
        rm -rf "$VPS_NODE_TMP" || true
    fi
    exit "$rc"
}
trap cleanup_skillpacks EXIT

fetch_mattpocock() {
    if [[ -n "${MATTPOCOCK_SRC:-}" ]]; then
        printf '%s\n' "$MATTPOCOCK_SRC"
        return 0
    fi
    local remote commit dest
    remote="$(git ls-remote https://github.com/mattpocock/skills.git "refs/tags/${MATTPOCOCK_SKILLS_REF}^{}" </dev/null)"
    commit="${remote%%[[:space:]]*}"
    if [[ "$MATTPOCOCK_SKILLS_REF" == "v1.3.2" ]]; then
        vps_verify_mattpocock_commit "$commit"
    fi
    dest="$(mktemp -d)"
    _skill_tmps+=("$dest")
    curl -fLsS "https://github.com/mattpocock/skills/archive/refs/tags/${MATTPOCOCK_SKILLS_REF}.tar.gz" \
        -o "$dest/src.tar.gz" </dev/null
    tar -xzf "$dest/src.tar.gz" -C "$dest"
    find "$dest" -mindepth 1 -maxdepth 1 -type d -name 'skills-*' -print -quit
}

fetch_agency() {
    if [[ -n "${AGENCY_AGENTS_SRC:-}" ]]; then
        printf '%s\n' "$AGENCY_AGENTS_SRC"
        return 0
    fi
    local dest archive top
    dest="$(mktemp -d)"
    _skill_tmps+=("$dest")
    archive="$dest/src.tar.gz"
    curl -fLsS "https://github.com/msitarzewski/agency-agents/archive/${AGENCY_AGENTS_REF}.tar.gz" \
        -o "$archive" </dev/null || {
        vps_skillpack_warn "agency-agents archive ${AGENCY_AGENTS_REF} could not be downloaded"
        return 1
    }
    if ! declare -F vps_tar_is_safe >/dev/null 2>&1; then
        if [[ -f "$LIB_DIR/vps-menu.sh" ]]; then
            # shellcheck disable=SC1091
            source "$LIB_DIR/vps-menu.sh"
        elif [[ -f "$(dirname "$0")/../lib/vps-menu.sh" ]]; then
            # shellcheck disable=SC1091
            source "$(dirname "$0")/../lib/vps-menu.sh"
        fi
    fi
    if declare -F vps_tar_is_safe >/dev/null 2>&1; then
        vps_tar_is_safe "$archive" || {
            vps_skillpack_warn "agency-agents archive failed the safety check"
            return 1
        }
    fi
    tar -xzf "$archive" -C "$dest"
    vps_open_temp_for_user "$dest"
    top="$(find "$dest" -mindepth 1 -maxdepth 1 -type d -name 'agency-agents-*' -print -quit)"
    if [[ -z "$top" || ! -d "$top/engineering" ]]; then
        vps_skillpack_warn "agency-agents archive did not contain the agent tree"
        return 1
    fi
    if [[ "$AGENCY_AGENTS_REF" == "$AGENCY_AGENTS_COMMIT" ]]; then
        case "$(basename "$top")" in
            "agency-agents-${AGENCY_AGENTS_COMMIT}") ;;
            *)
                vps_skillpack_warn "agency-agents archive was ${top}, expected commit ${AGENCY_AGENTS_COMMIT}"
                return 1
                ;;
        esac
    fi
    printf '%s\n' "$top"
}

fetch_wshobson() {
    if [[ -n "${WSHOBSON_AGENTS_SRC:-}" ]]; then
        printf '%s\n' "$WSHOBSON_AGENTS_SRC"
        return 0
    fi
    local dest archive top
    dest="$(mktemp -d)"
    _skill_tmps+=("$dest")
    archive="$dest/src.tar.gz"
    curl -fLsS "https://github.com/wshobson/agents/archive/${WSHOBSON_AGENTS_REF}.tar.gz" \
        -o "$archive" </dev/null || {
        vps_skillpack_warn "wshobson/agents archive ${WSHOBSON_AGENTS_REF} could not be downloaded"
        return 1
    }
    if ! declare -F vps_tar_is_safe >/dev/null 2>&1; then
        if [[ -f "$LIB_DIR/vps-menu.sh" ]]; then
            # shellcheck disable=SC1091
            source "$LIB_DIR/vps-menu.sh"
        elif [[ -f "$(dirname "$0")/../lib/vps-menu.sh" ]]; then
            # shellcheck disable=SC1091
            source "$(dirname "$0")/../lib/vps-menu.sh"
        fi
    fi
    if declare -F vps_tar_is_safe >/dev/null 2>&1; then
        vps_tar_is_safe "$archive" || {
            vps_skillpack_warn "wshobson/agents archive failed the safety check"
            return 1
        }
    fi
    tar -xzf "$archive" -C "$dest"
    vps_open_temp_for_user "$dest"
    top="$(find "$dest" -mindepth 1 -maxdepth 1 -type d -name 'agents-*' -print -quit)"
    if [[ -z "$top" || ! -d "$top/plugins" ]]; then
        vps_skillpack_warn "wshobson/agents archive did not contain plugins/"
        return 1
    fi
    if [[ "$WSHOBSON_AGENTS_REF" == "$WSHOBSON_AGENTS_COMMIT" ]]; then
        case "$(basename "$top")" in
            "agents-${WSHOBSON_AGENTS_COMMIT}") ;;
            *)
                vps_skillpack_warn "wshobson/agents archive was ${top}, expected commit ${WSHOBSON_AGENTS_COMMIT}"
                return 1
                ;;
        esac
    fi
    printf '%s\n' "$top"
}

install_ecc_unmapped() {
    local src="$1" harness dir name
    local plan skills_root
    plan="$(sudo -Hu "$VPS_USER" env PATH="${ecc_path:-$PATH}" "${node_bin:-node}" "$src/scripts/install-plan.js" --profile "$ECC_PROFILE" --json </dev/null)" || {
        echo "WARN: ECC install-plan.js failed; $harness skills were not copied." >&2
        return 0
    }
    skills_root="$(mktemp -d)"
    _skill_tmps+=("$skills_root")
    printf '%s' "$plan" | "${node_bin:-node}" -e '
        const fs = require("fs");
        const plan = JSON.parse(fs.readFileSync(0, "utf8"));
        const ops = plan.operations || [];
        for (const op of ops) {
            const src = op.sourceRelativePath || "";
            if (!src.includes("/skills/") && !src.startsWith("skills/")) continue;
            process.stdout.write(src + "\n");
        }
    ' > "$skills_root/list" || true
    if [[ ! -s "$skills_root/list" ]]; then
        echo "NOTE: ECC profile $ECC_PROFILE did not list skill files to copy for harnesses without an install target." >&2
        rm -rf "$skills_root"
        return 0
    fi
    while IFS= read -r harness; do
        [[ -n "$harness" ]] || continue
        vps_ecc_copy_note "$harness"
        dir="$(vps_harness_skill_dirs "$home" | awk -v h="$harness" 'NR==1')"
        # Recompute the directory for this harness alone.
        case "$harness" in
            crush) dir="$home/.config/crush/skills" ;;
            tmuxai) dir="$home/.config/tmuxai/skills" ;;
            *) continue ;;
        esac
        while IFS= read -r rel; do
            [[ -n "$rel" ]] || continue
            local src_dir="$src/$rel"
            [[ -d "$src_dir" ]] || src_dir="$(dirname "$src/$rel")"
            [[ -f "$src_dir/SKILL.md" ]] || continue
            name="$(basename "$src_dir")"
            vps_skill_name_ok "$name" || continue
            vps_install_owned_skill ecc "$src_dir" "$dir" "$ECC_REF" || true
        done < "$skills_root/list"
    done < <(vps_ecc_unmapped_harnesses "$home")
    rm -rf "$skills_root"
}

if [[ "${SKILLPACK_MATTPOCOCK}" == "1" ]]; then
    echo "=== mattpocock/skills ${MATTPOCOCK_SKILLS_REF} (MIT) ==="
    if src="$(fetch_mattpocock)"; then
        vps_install_mattpocock_tree "$src" "$home" "$MATTPOCOCK_SKILLS_REF" \
            || vps_skillpack_warn "mattpocock/skills install failed"
    else
        vps_skillpack_warn "mattpocock/skills could not be downloaded"
    fi
fi

if [[ "${SKILLPACK_ECC}" == "1" ]]; then
    echo "=== affaan-m/ecc ${ECC_REF} profile ${ECC_PROFILE} (MIT) ==="
    if [[ -f "$LIB_DIR/vps-menu.sh" ]]; then
        # shellcheck disable=SC1091
        source "$LIB_DIR/vps-menu.sh"
        vps_ensure_node_18
    elif [[ -f "$(dirname "$0")/../lib/vps-menu.sh" ]]; then
        # shellcheck disable=SC1091
        source "$(dirname "$0")/../lib/vps-menu.sh"
        vps_ensure_node_18
    fi
    if [[ "$ECC_PROFILE" == "full" ]]; then
        echo "WARN: ECC profile full installs about 1000 skills." >&2
    fi
    node_bin="$(vps_best_node_bin || true)"
    if [[ -z "$node_bin" || ! -x "$node_bin" ]]; then
        vps_skillpack_warn "ECC requires Node >= 18 and was skipped"
        node_bin=""
    fi
    node_dir="$(dirname "$node_bin")"
    ecc_path="${node_dir}:/opt/vps/node/bin:/home/linuxbrew/.linuxbrew/bin:${PATH}"
    npm_bin="$node_dir/npm"
    [[ -x "$npm_bin" ]] || npm_bin="npm"
    vps_as_user() {
        # sudo's secure_path hides Homebrew and /opt/vps/node. Pass the resolved
        # directory on PATH and invoke that node binary by its absolute path.
        # HOME is set explicitly so install.sh's cwd is the admin home even
        # when sudo does not export it.
        sudo -Hu "$VPS_USER" env HOME="$home" PATH="$ecc_path" "$@"
    }
    ecc_ready=0
    if [[ -n "$node_bin" ]]; then
        ecc_dir="${ECC_SRC:-/opt/vps/skillpacks/ecc@${ECC_REF}}"
        if [[ -z "${ECC_SRC:-}" ]]; then
            if declare -F vps_prepare_opt_vps >/dev/null 2>&1; then
                vps_prepare_opt_vps
            else
                install -d -m 755 /opt/vps
                chmod 755 /opt/vps
            fi
            install -d -m 755 -o "$VPS_USER" -g "$(id -gn "$VPS_USER")" /opt/vps/skillpacks
            if [[ ! -d "$ecc_dir/.git" ]]; then
                rm -rf "$ecc_dir"
                if ! sudo -Hu "$VPS_USER" git clone --depth 1 --branch "$ECC_REF" \
                    https://github.com/affaan-m/ecc.git "$ecc_dir" </dev/null; then
                    vps_skillpack_warn "ECC clone of ${ECC_REF} failed"
                    ecc_dir=""
                fi
            fi
            if [[ -n "$ecc_dir" && -d "$ecc_dir/.git" ]]; then
                got="$(sudo -Hu "$VPS_USER" git -C "$ecc_dir" rev-parse HEAD 2>/dev/null || true)"
                if [[ "$ECC_REF" == "v2.2.3" && "$got" != "$ECC_COMMIT" ]]; then
                    vps_skillpack_warn "ecc $ECC_REF resolved to ${got:-missing}, expected $ECC_COMMIT"
                    ecc_dir=""
                else
                    chown -R "$VPS_USER:$(id -gn "$VPS_USER")" "$ecc_dir"
                    ecc_ready=1
                fi
            fi
        else
            ecc_ready=1
        fi
    fi
    if [[ "$ecc_ready" == 1 ]]; then
        hook_arg="$(vps_ecc_hook_args)"
        echo "Installing ECC npm dependencies with --ignore-scripts"
        if ! vps_as_user bash -c 'cd "$1" && "$2" install --ignore-scripts --no-audit --no-fund --loglevel=error' _ "$ecc_dir" "$npm_bin" </dev/null; then
            vps_skillpack_warn "ECC npm install failed in $ecc_dir"
        fi
        mapfile -t ecc_targets < <(vps_ecc_targets)
        for target in "${ecc_targets[@]}"; do
            [[ "$target" == "opencode" ]] || continue
            [[ -f "$ecc_dir/.opencode/dist/index.js" ]] && break
            echo "Building the ECC OpenCode plugin payload (node scripts/build-opencode.js)"
            if ! vps_as_user bash -c 'cd "$1" && "$2" scripts/build-opencode.js' _ "$ecc_dir" "$node_bin" </dev/null; then
                vps_skillpack_warn "ECC OpenCode plugin build failed"
            fi
            break
        done
        # Gemini's ECC target writes ./.gemini relative to the current
        # directory. Every target therefore starts in the admin home.
        for target in "${ecc_targets[@]}"; do
            [[ -n "$target" ]] || continue
            args=(--target "$target" --profile "$ECC_PROFILE" "$hook_arg")
            echo "ECC target $target in $home (${args[*]})"
            if ! vps_as_user bash -c 'cd "$1" && shift && "$1" "${@:2}"' _ \
                "$home" "$ecc_dir/install.sh" "${args[@]}" </dev/null; then
                vps_skillpack_warn "ECC target $target failed"
            fi
        done
        if [[ -z "${ECC_SKIP_UNMAPPED:-}" ]]; then
            install_ecc_unmapped "$ecc_dir" || vps_skillpack_warn "ECC skill copy for Crush/tmuxai failed"
        fi
    fi
fi

if vps_agency_enabled; then
    echo "=== msitarzewski/agency-agents ${AGENCY_AGENTS_REF} (MIT) ==="
    if src="$(fetch_agency)"; then
        # scripts/install.sh is interactive and writes project files plus
        # tools this installer does not ship. Conversion stays in the
        # archive; copies run as the admin user with cwd set to their home.
        vps_install_agency_tree "$src" "$home" "$AGENCY_AGENTS_REF" || true
    fi
fi

if vps_wshobson_enabled; then
    echo "=== wshobson/agents ${WSHOBSON_AGENTS_REF} plugins ${WSHOBSON_PLUGINS} (MIT) ==="
    if src="$(fetch_wshobson)"; then
        # make install-* needs uv and writes harness config through upstream
        # adapters. Hooks and MCP manifests are not copied.
        vps_install_wshobson_tree "$src" "$home" "$WSHOBSON_AGENTS_REF" || true
    fi
fi

if declare -F vps_design_enabled >/dev/null 2>&1 && vps_design_enabled; then
    echo "=== design skills (${VPS_DESIGN_SKILLS:-none}) ==="
    vps_install_design_skills "$home" || true
fi

if declare -F vps_install_category_skills >/dev/null 2>&1; then
    if vps_category_any_enabled; then
        echo "=== extra skillpacks by category (${SKILLPACK_SOURCE:-vendored}) ==="
    fi
    vps_install_category_skills "$home" || true
fi

install_vendored_skillpacks() {
    local share pack skill dir meta meta_keep mode commit origin dated ref
    local -a dirs=()
    mode="${SKILLPACK_SOURCE:-vendored}"
    if ! vps_skillpack_source_ok "$mode"; then
        echo "ERROR: SKILLPACK_SOURCE must be vendored, upstream, or upstream-latest." >&2
        return 1
    fi
    if [[ -n "${VPS_SKILLPACK_SHARE:-}" ]]; then
        share="$VPS_SKILLPACK_SHARE"
    elif [[ -d /usr/local/share/vpssetup/skillpacks ]]; then
        share=/usr/local/share/vpssetup/skillpacks
    else
        share="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/skillpacks"
    fi
    while IFS= read -r dir; do
        [[ -n "$dir" ]] && dirs+=("$dir")
    done < <(vps_harness_skill_dirs "$home")
    if [[ ${#dirs[@]} -eq 0 ]]; then
        echo "WARN: skillpacks selected but no harness skills directory applies." >&2
        return 0
    fi
    for dir in "${dirs[@]}"; do
        vps_prepare_user_dir "$dir"
    done
    for pack in ${INSTALL_SKILLPACKS:-}; do
        # agency-agents is fetched from GitHub, not the vendored share.
        [[ "$pack" == "agency-agents" || "$pack" == "wshobson" || "$pack" == "design-skills" ]] && continue
        meta="$share/$pack/UPSTREAM.json"
        if [[ ! -f "$meta" && -f "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/skillpacks/$pack/UPSTREAM.json" ]]; then
            meta="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/skillpacks/$pack/UPSTREAM.json"
        fi
        dated="$(date -u +%Y-%m-%d)"
        commit="local"
        origin="$share/$pack"
        ref="vendored"
        if vps_is_vendored_upstream_pack "$pack"; then
            if [[ "$mode" == "vendored" ]]; then
                [[ -d "$share/$pack" ]] || {
                    echo "WARN: skillpack $pack is not in $share" >&2
                    continue
                }
                if [[ -f "$share/$pack/UPSTREAM.json" ]]; then
                    commit="$(vps_upstream_json_field "$share/$pack/UPSTREAM.json" upstream_commit)"
                    dated="$(vps_upstream_json_field "$share/$pack/UPSTREAM.json" vendored_date)"
                    origin="vendored:$share/$pack"
                fi
            else
                [[ -f "$meta" ]] || {
                    echo "WARN: skillpack $pack has no UPSTREAM.json for $mode" >&2
                    continue
                }
                origin="$(vps_skillpack_upstream_url "$pack" "$meta")"
                meta_keep="$(mktemp)"
                cp "$meta" "$meta_keep"
                if ! commit="$(vps_fetch_upstream_pack "$pack" "$share/$pack" "$mode" "$meta_keep")"; then
                    rm -f "$meta_keep"
                    echo "WARN: skillpack $pack could not be fetched from $origin" >&2
                    continue
                fi
                cp "$meta_keep" "$share/$pack/UPSTREAM.json"
                rm -f "$meta_keep"
                dated="$(vps_upstream_json_field "$share/$pack/UPSTREAM.json" vendored_date)"
            fi
            vps_record_skillpack_source "$pack" "$mode" "$commit" "$origin" "$dated"
            ref="${mode}@${commit}"
        else
            [[ -d "$share/$pack" ]] || {
                echo "WARN: skillpack $pack is not in $share" >&2
                continue
            }
        fi
        while IFS= read -r skill; do
            [[ -n "$skill" ]] || continue
            for dir in "${dirs[@]}"; do
                vps_install_owned_skill "$pack" "$skill" "$dir" "$ref" || true
            done
        done < <(vps_vendored_skill_dirs "$share/$pack")
    done
}

if declare -F vps_apply_vendored_upstream_flags >/dev/null 2>&1; then
    vps_apply_vendored_upstream_flags
fi

if [[ -n "${INSTALL_SKILLPACKS:-}" ]]; then
    echo "=== vendored skillpacks: ${INSTALL_SKILLPACKS} ==="
    install_vendored_skillpacks
fi

vps_prune_empty_pack_dirs "$home"

echo "=== third-party skillpacks finished ==="
