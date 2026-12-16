#!/usr/bin/env bash
# Install third-party skillpacks for the harnesses the operator selected.
# mattpocock/skills (MIT) and affaan-m/ecc (MIT). Off unless the flag or a preset enables them.
set -Eeuo pipefail

[[ $EUID -eq 0 ]] || { echo "Must run as root" >&2; exit 1; }

ENV_FILE="${ENV_FILE:-/etc/vps/bootstrap.env}"
skill_flag_names=(
    SKILLPACK_MATTPOCOCK MATTPOCOCK_SKILLS_REF SKILLPACK_ECC ECC_PROFILE
    ECC_REF ECC_CLAUDE_HOOKS INSTALL_CLAUDE_CODE INSTALL_CODEX INSTALL_GEMINI_CLI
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

: "${VPS_USER:=maha}"
: "${SKILLPACK_MATTPOCOCK:=0}"
: "${SKILLPACK_ECC:=0}"
: "${MATTPOCOCK_SKILLS_REF:=v1.3.2}"
: "${ECC_REF:=v2.2.3}"
: "${ECC_PROFILE:=core}"
: "${ECC_CLAUDE_HOOKS:=off}"

home="$(getent passwd "$VPS_USER" | cut -d: -f6)"
[[ -n "$home" && -d "$home" ]] || { echo "ERROR: no home for $VPS_USER" >&2; exit 1; }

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
    curl -fLsS "https://github.com/mattpocock/skills/archive/refs/tags/${MATTPOCOCK_SKILLS_REF}.tar.gz" \
        -o "$dest/src.tar.gz" </dev/null
    tar -xzf "$dest/src.tar.gz" -C "$dest"
    find "$dest" -mindepth 1 -maxdepth 1 -type d -name 'skills-*' -print -quit
}

install_ecc_unmapped() {
    local src="$1" harness dir skill_dir name
    local plan skills_root
    plan="$(sudo -Hu "$VPS_USER" node "$src/scripts/install-plan.js" --profile "$ECC_PROFILE" --json </dev/null)" || {
        echo "WARN: ECC install-plan.js failed; $harness skills were not copied." >&2
        return 0
    }
    skills_root="$(mktemp -d)"
    printf '%s' "$plan" | node -e '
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
    src="$(fetch_mattpocock)"
    vps_install_mattpocock_tree "$src" "$home" "$MATTPOCOCK_SKILLS_REF"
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
    if ! command -v node >/dev/null 2>&1 && ! sudo -Hu "$VPS_USER" bash -c 'command -v node >/dev/null'; then
        echo "ERROR: ECC requires Node. Install Homebrew node or set INSTALL_NODE_LTS=1." >&2
        exit 1
    fi
    ecc_dir="${ECC_SRC:-/opt/vps/skillpacks/ecc@${ECC_REF}}"
    if [[ -z "${ECC_SRC:-}" ]]; then
        install -d -o "$VPS_USER" -g "$(id -gn "$VPS_USER")" /opt/vps/skillpacks
        if [[ ! -d "$ecc_dir/.git" ]]; then
            rm -rf "$ecc_dir"
            sudo -Hu "$VPS_USER" git clone --depth 1 --branch "$ECC_REF" \
                https://github.com/affaan-m/ecc.git "$ecc_dir" </dev/null
        fi
        got="$(git -C "$ecc_dir" rev-parse HEAD)"
        if [[ "$ECC_REF" == "v2.2.3" && "$got" != "$ECC_COMMIT" ]]; then
            echo "ERROR: ecc $ECC_REF resolved to $got, expected $ECC_COMMIT" >&2
            exit 1
        fi
        chown -R "$VPS_USER:$(id -gn "$VPS_USER")" "$ecc_dir"
    fi
    hook_arg="$(vps_ecc_hook_args)"
    if vps_ecc_targets | grep -qx opencode && [[ ! -f "$ecc_dir/.opencode/dist/index.js" ]]; then
        echo "Building the ECC OpenCode plugin payload (node scripts/build-opencode.js)"
        sudo -Hu "$VPS_USER" bash -c 'cd "$1" && node scripts/build-opencode.js' _ "$ecc_dir" </dev/null
    fi
    while IFS= read -r target; do
        [[ -n "$target" ]] || continue
        args=(--target "$target" --profile "$ECC_PROFILE")
        if [[ "$target" == "claude" ]]; then
            args+=("$hook_arg")
        fi
        echo "ECC target $target (${args[*]})"
        sudo -Hu "$VPS_USER" bash -c 'cd "$HOME" && "$1" "${@:2}"' _ \
            "$ecc_dir/install.sh" "${args[@]}" </dev/null
    done < <(vps_ecc_targets)
    if [[ -z "${ECC_SKIP_UNMAPPED:-}" ]]; then
        install_ecc_unmapped "$ecc_dir"
    fi
fi

echo "=== third-party skillpacks finished ==="
