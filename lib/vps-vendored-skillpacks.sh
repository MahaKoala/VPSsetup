#!/usr/bin/env bash
# Vendored upstream skillpacks: full trees stay in the share path.
# Harness directories receive only lean skill folders (a skills/ tree).

VPS_UPSTREAM_SKILLPACKS=(
    agent-skills
    security-audit
    obsidian-skills
    elephant-goldfish
    pstack
)

vps_upstream_skillpack_flag() {
    case "$1" in
        agent-skills) printf '%s\n' SKILLPACK_AGENT_SKILLS ;;
        security-audit) printf '%s\n' SKILLPACK_SECURITY_AUDIT ;;
        obsidian-skills) printf '%s\n' SKILLPACK_OBSIDIAN ;;
        elephant-goldfish) printf '%s\n' SKILLPACK_EGM ;;
        pstack) printf '%s\n' SKILLPACK_PSTACK ;;
        *) return 1 ;;
    esac
}

vps_upstream_skillpack_enabled() {
    local pack="$1" flag
    flag="$(vps_upstream_skillpack_flag "$pack")" || return 1
    [[ "${!flag:-0}" == "1" ]] && return 0
    case " ${INSTALL_SKILLPACKS:-} " in
        *" $pack "*) return 0 ;;
    esac
    return 1
}

vps_any_upstream_skillpack_enabled() {
    local pack
    for pack in "${VPS_UPSTREAM_SKILLPACKS[@]}"; do
        vps_upstream_skillpack_enabled "$pack" && return 0
    done
    return 1
}

# Print skill directories for one pack root.
# Flattened packs keep <pack>/<skill>/SKILL.md.
# Full upstream trees install only SKILL.md folders under a skills/ directory.
vps_pack_skill_dirs() {
    local root="$1" dir
    [[ -d "$root" ]] || return 0
    if find "$root" -type f -path '*/skills/*/SKILL.md' -print -quit | grep -q .; then
        while IFS= read -r dir; do
            [[ -n "$dir" ]] || continue
            printf '%s\n' "$dir"
        done < <(find "$root" -type f -path '*/skills/*/SKILL.md' -printf '%h\n' | LC_ALL=C sort -u)
        return 0
    fi
    find "$root" -mindepth 2 -maxdepth 2 -type f -name SKILL.md -printf '%h\n' | LC_ALL=C sort -u
}

vps_skillpack_share() {
    if [[ -n "${VPS_SKILLPACK_SHARE:-}" ]]; then
        printf '%s\n' "$VPS_SKILLPACK_SHARE"
    elif [[ -d /etc/vpssetup/skillpacks ]]; then
        printf '%s\n' /etc/vpssetup/skillpacks
    elif [[ -d /usr/local/share/vpssetup/skillpacks ]]; then
        printf '%s\n' /usr/local/share/vpssetup/skillpacks
    else
        printf '%s\n' "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/skillpacks"
    fi
}

# Copy lean skill directories from share into dest_root.
# Does not copy bench/, containers/, site/, docs/, or other repo files.
vps_install_lean_pack() {
    local pack="$1" dest_root="$2" ref="${3:-vendored}"
    local share skill rc=0
    share="$(vps_skillpack_share)"
    [[ -d "$share/$pack" ]] || {
        echo "WARN: skillpack $pack is not in $share" >&2
        return 1
    }
    while IFS= read -r skill; do
        [[ -n "$skill" ]] || continue
        vps_install_owned_skill "$pack" "$skill" "$dest_root" "$ref" || rc=$?
    done < <(vps_pack_skill_dirs "$share/$pack")
    [[ "$rc" == "2" ]] && rc=0
    return "$rc"
}
