#!/usr/bin/env bash
# NixOS activation helper. Vendored mode uses the trees already in the share
# path. upstream and upstream-latest fetch the full tree into that path first.
# Harness folders receive only lean skill directories.
set -euo pipefail

share="${VPS_SKILLPACK_SHARE:?}"
home="${VPS_ADMIN_HOME:?}"
user="${VPS_ADMIN_USER:?}"
state_dir="${VPS_SKILLPACK_STATE_DIR:-/var/lib/vpssetup/skillpacks}"
enabled="${VPS_ENABLED_SKILLPACKS:-}"

# shellcheck disable=SC1091
source "${VPS_VENDORED_LIB:?}"
# vps_install_owned_skill lives in the third-party helper.
# shellcheck disable=SC1091
source "${VPS_THIRDPARTY_LIB:?}"

source_mode="$(vps_skillpack_source)"

install -d -m 755 "$state_dir"
VPS_USER="$user"
export VPS_USER
VPS_SKILLPACK_STATE="$state_dir/installed.tsv"
export VPS_SKILLPACK_STATE
touch "$VPS_SKILLPACK_STATE"

harness_dirs=(
    "$home/.claude/skills"
    "$home/.agents/skills"
    "$home/.config/opencode/skills"
    "$home/.config/crush/skills"
)

wanted=()
if [[ -n "$enabled" ]]; then
    # shellcheck disable=SC2206
    wanted=($enabled)
fi

is_wanted() {
    local pack="$1" item
    for item in "${wanted[@]}"; do
        [[ "$item" == "$pack" ]] && return 0
    done
    return 1
}

# Drop previously managed skills for packs that are no longer enabled.
if [[ -f "$VPS_SKILLPACK_STATE" ]]; then
    tmp_state="$(mktemp)"
    while IFS=$'\t' read -r pack name dest sha ref; do
        [[ -n "${pack:-}" ]] || continue
        if is_wanted "$pack"; then
            printf '%s\t%s\t%s\t%s\t%s\n' "$pack" "$name" "$dest" "$sha" "$ref" >> "$tmp_state"
            continue
        fi
        if [[ -d "$dest" ]]; then
            current="$(vps_sha256_tree "$dest" 2>/dev/null || true)"
            if [[ -n "$current" && "$current" == "$sha" ]]; then
                rm -rf "$dest"
            fi
        fi
    done < "$VPS_SKILLPACK_STATE"
    mv "$tmp_state" "$VPS_SKILLPACK_STATE"
fi

for pack in "${wanted[@]}"; do
    if [[ "$source_mode" != "vendored" ]]; then
        vps_sync_skillpack "$pack"
    fi
    [[ -d "$share/$pack" ]] || {
        echo "ERROR: skillpack $pack is not in $share" >&2
        exit 1
    }
    for dir in "${harness_dirs[@]}"; do
        vps_prepare_user_dir "$dir"
        vps_install_lean_pack "$pack" "$dir" "$source_mode" || true
    done
done

if id "$user" >/dev/null 2>&1; then
    chown -R "$user:$(id -gn "$user")" "$home/.claude" "$home/.agents" \
        "$home/.config/opencode" "$home/.config/crush" 2>/dev/null || true
fi
