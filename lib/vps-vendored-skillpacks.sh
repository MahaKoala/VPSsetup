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

# vendored: dated copy in this repository.
# upstream: provider URL at the pinned upstream_commit.
# upstream-latest: provider default branch at sync time.
vps_skillpack_source() {
    local source="${SKILLPACK_SOURCE:-${VPS_SKILLPACK_SOURCE:-vendored}}"
    case "$source" in
        vendored|upstream|upstream-latest)
            printf '%s\n' "$source"
            ;;
        *)
            echo "ERROR: skillpack source must be vendored, upstream, or upstream-latest (got ${source})" >&2
            return 1
            ;;
    esac
}

vps_skillpack_versions_file() {
    local share
    if [[ -n "${VPS_SKILLPACK_VERSIONS:-}" && -f "${VPS_SKILLPACK_VERSIONS}" ]]; then
        printf '%s\n' "$VPS_SKILLPACK_VERSIONS"
        return 0
    fi
    share="$(vps_skillpack_share)"
    if [[ -f "$share/VERSIONS.tsv" ]]; then
        printf '%s\n' "$share/VERSIONS.tsv"
        return 0
    fi
    printf '%s\n' "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/skillpacks/VERSIONS.tsv"
}

# Print: url, subdir, commit. Subdir is empty when VERSIONS.tsv records "-".
vps_skillpack_pin() {
    local pack="$1" versions url subdir commit
    versions="$(vps_skillpack_versions_file)"
    [[ -f "$versions" ]] || {
        echo "ERROR: missing skillpack pins in $versions" >&2
        return 1
    }
    IFS=$'\t' read -r _ _ url subdir commit _ < <(
        awk -F '\t' -v pack="$pack" '$1 == pack { print; exit }' "$versions"
    )
    [[ -n "${url:-}" && -n "${commit:-}" ]] || {
        echo "ERROR: $pack is not pinned in $versions" >&2
        return 1
    }
    # Keep "-" for an empty subdir. Tab is IFS whitespace, so an empty
    # field would be collapsed by read.
    [[ -n "$subdir" ]] || subdir="-"
    printf '%s\t%s\t%s\n' "$url" "$subdir" "$commit"
}

vps_skillpack_stamp_path() {
    printf '%s\n' "$1/.vps-skillpack-source"
}

vps_skillpack_stamp_matches() {
    local dest="$1" source="$2" commit="$3" stamp
    stamp="$(vps_skillpack_stamp_path "$dest")"
    [[ -f "$stamp" ]] || return 1
    grep -qx "source=${source}" "$stamp" || return 1
    if [[ "$source" == "upstream" ]]; then
        grep -qx "commit=${commit}" "$stamp" || return 1
    fi
    return 0
}

vps_copy_skillpack_tree() {
    local src="$1" dest="$2"
    [[ -d "$src" ]] || return 1
    rm -rf "$dest"
    mkdir -p "$dest"
    tar -C "$src" --exclude .git -cf - . | tar -C "$dest" -xf -
}

vps_fetch_skillpack_checkout() {
    local url="$1" rev="$2" checkout="$3"
    if [[ -n "$rev" ]]; then
        git init -q "$checkout" || return 1
        git -C "$checkout" remote add origin "$url" || return 1
        git -C "$checkout" -c protocol.file.allow=always fetch -q --depth 1 origin "$rev" >/dev/null 2>&1 || return 1
        git -C "$checkout" checkout -q --detach FETCH_HEAD >/dev/null 2>&1 || return 1
        [[ "$(git -C "$checkout" rev-parse HEAD)" == "$rev" ]]
    else
        git -c protocol.file.allow=always clone -q --depth 1 "$url" "$checkout" >/dev/null 2>&1 || return 1
    fi
}

# Place the full pack tree in the share path for the selected source mode.
# Lean harness install happens afterwards and still copies only skills/.
vps_sync_skillpack() {
    local pack="$1"
    local share dest source pin url subdir commit vendored checkout tree stamp
    share="$(vps_skillpack_share)"
    dest="$share/$pack"
    source="$(vps_skillpack_source)" || return 1
    mkdir -p "$share"

    if [[ "$source" == "vendored" ]]; then
        vendored="${VPS_SKILLPACK_VENDORED:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/skillpacks}/$pack"
        if [[ -d "$vendored" ]]; then
            if [[ -e "$dest" && "$(cd "$dest" && pwd -P)" == "$(cd "$vendored" && pwd -P)" ]]; then
                return 0
            fi
            vps_copy_skillpack_tree "$vendored" "$dest"
            return 0
        fi
        [[ -d "$dest" ]] && return 0
        echo "ERROR: vendored skillpack $pack is not available" >&2
        return 1
    fi

    pin="$(vps_skillpack_pin "$pack")" || return 1
    IFS=$'\t' read -r url subdir commit <<< "$pin"
    [[ "$subdir" == "-" ]] && subdir=""
    if [[ -n "${VPS_SKILLPACK_UPSTREAM_URL:-}" ]]; then
        url="$VPS_SKILLPACK_UPSTREAM_URL"
    fi

    checkout="$(mktemp -d)"
    if [[ "$source" == "upstream" ]]; then
        if ! vps_fetch_skillpack_checkout "$url" "$commit" "$checkout"; then
            rm -rf "$checkout"
            if vps_skillpack_stamp_matches "$dest" upstream "$commit"; then
                echo "WARN: offline; keeping the previously fetched $pack pin $commit" >&2
                return 0
            fi
            echo "ERROR: could not fetch $pack at $commit from $url" >&2
            return 1
        fi
    else
        if ! vps_fetch_skillpack_checkout "$url" "" "$checkout"; then
            rm -rf "$checkout"
            if [[ -d "$dest" ]]; then
                echo "WARN: offline; keeping the previously fetched $pack tree" >&2
                return 0
            fi
            echo "ERROR: could not fetch the latest $pack tree from $url" >&2
            return 1
        fi
        commit="$(git -C "$checkout" rev-parse HEAD)"
    fi

    tree="$checkout"
    if [[ -n "$subdir" ]]; then
        tree="$checkout/$subdir"
    fi
    if [[ ! -d "$tree" ]]; then
        rm -rf "$checkout"
        echo "ERROR: $pack checkout is missing ${subdir:-the repository root}" >&2
        return 1
    fi
    vps_copy_skillpack_tree "$tree" "$dest"
    stamp="$(vps_skillpack_stamp_path "$dest")"
    {
        printf 'source=%s\n' "$source"
        printf 'commit=%s\n' "$commit"
        printf 'url=%s\n' "$url"
    } > "$stamp"
    rm -rf "$checkout"
}
