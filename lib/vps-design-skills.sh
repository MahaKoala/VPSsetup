#!/usr/bin/env bash
# Optional design-skill pack. Each row in skillpacks/design-skills.tsv is one
# skill. The installer downloads that repo's GitHub archive and copies only
# the named skill directory. It does not run upstream install scripts.
# Sourced by vps-skillpacks.sh and by tests.

VPS_DESIGN_SKILLS="${VPS_DESIGN_SKILLS:-none}"

if ! declare -F vps_agency_warn >/dev/null 2>&1; then
    vps_agency_warn() { echo "WARN: $*" >&2; }
fi
if ! declare -F vps_open_temp_for_user >/dev/null 2>&1; then
    vps_open_temp_for_user() {
        local path="$1" dir
        [[ -n "$path" && -e "$path" ]] || return 0
        chmod -R a+rX "$path" 2>/dev/null || true
        if [[ -d "$path" ]]; then dir="$path"; else dir="$(dirname "$path")"; fi
        while [[ -n "$dir" && "$dir" != "/" && "$dir" != "/tmp" && "$dir" != "/var/tmp" ]]; do
            chmod a+rx "$dir" 2>/dev/null || true
            dir="$(dirname "$dir")"
        done
    }
fi

vps_design_catalog_file() {
    if [[ -n "${VPS_DESIGN_CATALOG:-}" && -f "${VPS_DESIGN_CATALOG}" ]]; then
        printf '%s\n' "$VPS_DESIGN_CATALOG"
        return 0
    fi
    if [[ -f /usr/local/share/vpssetup/skillpacks/design-skills.tsv ]]; then
        printf '%s\n' /usr/local/share/vpssetup/skillpacks/design-skills.tsv
        return 0
    fi
    local here
    here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
    printf '%s\n' "$here/skillpacks/design-skills.tsv"
}

# id, repo, ref, commit, license, skill_path, title
vps_design_catalog() {
    local file
    file="$(vps_design_catalog_file)"
    [[ -f "$file" ]] || return 0
    awk -F '\t' 'NF && $1 !~ /^#/ {print}' "$file"
}

vps_design_enabled() {
    [[ "${SKILLPACK_DESIGN:-0}" == "1" ]] && return 0
    case " ${INSTALL_SKILLPACKS:-} " in
        *" design-skills "*) return 0 ;;
    esac
    [[ -n "${VPS_DESIGN_SKILLS:-}" && "${VPS_DESIGN_SKILLS}" != "none" ]]
}

vps_design_wanted() {
    local choice="${VPS_DESIGN_SKILLS:-none}" id
    [[ "$choice" == "none" || -z "$choice" ]] && return 0
    if [[ "$choice" == "all" ]]; then
        vps_design_catalog | awk -F '\t' '{print $1}'
        return 0
    fi
    choice="${choice//,/ }"
    for id in $choice; do
        printf '%s\n' "$id"
    done
}

# A file that fetches a remote shell, or a bulky non-markdown blob, stays out.
vps_design_file_ok() {
    local file="$1" base size
    base="$(basename "$file")"
    [[ "$file" == *"/node_modules/"* || "$file" == *"/vendor/"* || "$file" == *"/.git/"* ]] && return 1
    case "$base" in
        *.exe|*.dll|*.so|*.dylib|*.bin|*.wasm) return 1 ;;
    esac
    size="$(stat -c '%s' "$file" 2>/dev/null || echo 0)"
    if (( size > 2000000 )) && [[ "$base" != *.md ]]; then
        return 1
    fi
    case "$base" in
        *.sh|*.bash|*.py|*.js|*.mjs|*.cjs)
            if grep -qE 'curl[^|]*\|[[:space:]]*(ba)?sh|wget[^|]*\|[[:space:]]*(ba)?sh' "$file"; then
                return 1
            fi
            ;;
    esac
    return 0
}

vps_design_archive_url() {
    local repo="$1" ref="$2"
    case "$ref" in
        v*|skill-v*)
            printf 'https://github.com/%s/archive/refs/tags/%s.tar.gz\n' "$repo" "$ref"
            ;;
        *)
            printf 'https://github.com/%s/archive/%s.tar.gz\n' "$repo" "$ref"
            ;;
    esac
}

# Pick the shortest extracted directory that ends with relpath and actually
# holds a skill. A loose */archify glob also matches docs/skill-updates/archify.
vps_design_choose_extracted() {
    local dest="$1" relpath="$2" candidate found="" bestlen=999999
    while IFS= read -r candidate; do
        [[ -n "$candidate" ]] || continue
        if [[ ! -f "$candidate/SKILL.md" ]] && ! find "$candidate" -mindepth 2 -maxdepth 2 -type f -name SKILL.md -print -quit | grep -q .; then
            continue
        fi
        if (( ${#candidate} < bestlen )); then
            found="$candidate"
            bestlen=${#candidate}
        fi
    done < <(find "$dest" -type d -path "*/${relpath}" | sort)
    printf '%s\n' "$found"
}

# Print the extracted skill directory, or nothing on failure.
vps_design_fetch_skill() {
    local id="$1" repo="$2" ref="$3" commit="$4" relpath="$5"
    local dest archive top found
    if [[ -n "${DESIGN_SKILLS_SRC:-}" && -d "${DESIGN_SKILLS_SRC}/${id}" ]]; then
        printf '%s\n' "${DESIGN_SKILLS_SRC}/${id}"
        return 0
    fi
    dest="$(mktemp -d)"
    if [[ -n "${_skill_tmps+x}" ]]; then
        _skill_tmps+=("$dest")
    fi
    archive="$dest/src.tar.gz"
    curl -fLsS "$(vps_design_archive_url "$repo" "$ref")" -o "$archive" </dev/null || {
        vps_agency_warn "design skill ${id} archive ${ref} could not be downloaded"
        return 1
    }
    if declare -F vps_tar_is_safe >/dev/null 2>&1; then
        vps_tar_is_safe "$archive" || {
            vps_agency_warn "design skill ${id} archive failed the safety check"
            return 1
        }
    fi
    # The directory member brings its children. A second glob makes GNU tar
    # exit 1 even after those children are written.
    if ! tar --wildcards -xzf "$archive" -C "$dest" "*/${relpath}"; then
        vps_agency_warn "design skill ${id} archive did not contain ${relpath}"
        return 1
    fi
    vps_open_temp_for_user "$dest"
    found="$(vps_design_choose_extracted "$dest" "$relpath")"
    if [[ -z "$found" ]]; then
        vps_agency_warn "design skill ${id} archive did not contain ${relpath}"
        return 1
    fi
    if [[ ! -f "$found/SKILL.md" ]] && ! find "$found" -mindepth 2 -maxdepth 2 -type f -name SKILL.md -print -quit | grep -q .; then
        vps_agency_warn "design skill ${id} has no SKILL.md at ${relpath}"
        return 1
    fi
    top="$(find "$dest" -mindepth 1 -maxdepth 1 -type d -print -quit)"
    case "$(basename "$top")" in
        *"$(basename "$repo")"*|*"${commit}"*|*"${ref#v}"*) ;;
        *)
            vps_agency_warn "design skill ${id} archive root was $(basename "$top")"
            ;;
    esac
    printf '%s\n' "$found"
}

# Point the skill's name field at the directory we install, so a harness
# does not load two packs that share an upstream name such as "animate".
vps_design_rewrite_name() {
    local file="$1" newname="$2" tmp
    tmp="$(mktemp)"
    awk -v name="$newname" '
        BEGIN {fence=0; done=0}
        /^---$/ {fence++; print; next}
        fence==1 && !done && /^name:/ {print "name: " name; done=1; next}
        {print}
    ' "$file" > "$tmp"
    cat "$tmp" > "$file"
    rm -f "$tmp"
}

vps_design_stage() {
    local src="$1" dest="$2" rel file
    mkdir -p "$dest"
    while IFS= read -r -d '' file; do
        if ! vps_design_file_ok "$file"; then
            echo "NOTE: skipping design skill file $file" >&2
            continue
        fi
        rel="${file#"$src"/}"
        mkdir -p "$dest/$(dirname "$rel")"
        cp "$file" "$dest/$rel"
    done < <(find "$src" -type f -print0)
    [[ -f "$dest/SKILL.md" ]]
}

# A design-skills manifest name stays when its catalog id is still selected.
# emil-skills covers every design-emil-* directory.
vps_design_skill_kept() {
    local skill="$1" choice="${VPS_DESIGN_SKILLS:-none}" id
    [[ "$choice" == "all" ]] && return 0
    [[ "$choice" == "none" || -z "$choice" ]] && return 1
    choice="${choice//,/ }"
    for id in $choice; do
        if [[ "$id" == "emil-skills" && "$skill" == design-emil-* ]]; then
            return 0
        fi
        [[ "$skill" == "design-${id}" ]] && return 0
    done
    return 1
}

# Drop manifest rows for packs and design skills that are no longer selected.
# Only a dest recorded in installed.tsv is removed, and only when its bytes
# still match the recorded checksum.
vps_prune_deselected() {
    local pack skill dest row
    local -a rows=()
    [[ -f "${VPS_SKILLPACK_STATE:-}" ]] || return 0
    mapfile -t rows < <(awk -F '\t' 'NF >= 3 {print $1 "\t" $2 "\t" $3}' "$VPS_SKILLPACK_STATE")
    for row in "${rows[@]}"; do
        pack="${row%%$'\t'*}"
        skill="${row#*$'\t'}"
        skill="${skill%%$'\t'*}"
        dest="${row##*$'\t'}"
        case "$pack" in
            agency-agents)
                declare -F vps_agency_enabled >/dev/null 2>&1 && vps_agency_enabled && continue
                ;;
            wshobson)
                # Plugin narrowing needs the archive index, so a still-selected
                # pack is pruned in vps_install_wshobson_tree. Turning the pack
                # off removes every recorded wshobson file here.
                declare -F vps_wshobson_enabled >/dev/null 2>&1 && vps_wshobson_enabled && continue
                ;;
            design-skills)
                if declare -F vps_design_enabled >/dev/null 2>&1 && vps_design_enabled \
                    && [[ "${VPS_DESIGN_SKILLS:-none}" != "none" ]] && vps_design_skill_kept "$skill"; then
                    continue
                fi
                ;;
            *) continue ;;
        esac
        vps_remove_owned_dest "$pack" "$dest"
    done
}

vps_install_design_skills() {
    local home="$1" row id repo ref commit license relpath title src staged
    local name dest mode sha marker recorded current manifest copy_sh copy_log
    local fails=0 i dir
    local -a pending_dest=() pending_name=() pending_sha=() pending_ref=() design_stages=()
    local -A design_seen=()
    local -a wanted=()
    vps_prune_deselected
    if ! vps_design_enabled; then
        return 0
    fi
    if [[ "${VPS_DESIGN_SKILLS:-none}" == "none" || -z "${VPS_DESIGN_SKILLS:-}" ]]; then
        vps_agency_warn "design skills selected but VPS_DESIGN_SKILLS is none"
        return 1
    fi
    mapfile -t wanted < <(vps_design_wanted)
    if [[ ${#wanted[@]} -eq 0 ]]; then
        vps_agency_warn "design skills selection matched nothing"
        return 1
    fi
    manifest="$(mktemp)"
    while IFS=$'\t' read -r id repo ref commit license relpath title; do
        [[ -n "$id" ]] || continue
        local take=0 want
        for want in "${wanted[@]}"; do
            [[ "$want" == "$id" ]] && take=1
        done
        [[ "$take" == 1 ]] || continue
        vps_skill_name_ok "design-${id}" || {
            vps_agency_warn "design skill id ${id} is not a safe name"
            fails=1
            continue
        }
        src="$(vps_design_fetch_skill "$id" "$repo" "$ref" "$commit" "$relpath")" || {
            fails=1
            continue
        }
        local -a pieces=()
        local piece piece_name
        if [[ -f "$src/SKILL.md" ]]; then
            pieces=("$src")
        else
            while IFS= read -r piece; do
                [[ -n "$piece" ]] && pieces+=("$piece")
            done < <(find "$src" -mindepth 2 -maxdepth 2 -type f -name SKILL.md -printf '%h\n' | sort)
        fi
        if [[ ${#pieces[@]} -eq 0 ]]; then
            vps_agency_warn "design skill ${id} has no SKILL.md"
            fails=1
            continue
        fi
        for piece in "${pieces[@]}"; do
        if [[ "$id" == "emil-skills" && ${#pieces[@]} -gt 1 ]]; then
            piece_name="design-emil-$(basename "$piece")"
        elif [[ ${#pieces[@]} -gt 1 ]]; then
            piece_name="design-${id}-$(basename "$piece")"
        else
            piece_name="design-${id}"
        fi
        if ! vps_skill_name_ok "$piece_name"; then
            vps_agency_warn "design skill ${piece_name} is not a safe name"
            fails=1
            continue
        fi
        if [[ -n "${design_seen[$piece_name]:-}" ]]; then
            vps_agency_warn "design skill ${piece_name} repeats a name already queued"
            fails=1
            continue
        fi
        design_seen[$piece_name]=1
        staged="$(mktemp -d)"
        design_stages+=("$staged")
        if ! vps_design_stage "$piece" "$staged"; then
            vps_agency_warn "design skill ${piece_name} could not be staged"
            rm -rf "$staged"
            fails=1
            continue
        fi
        vps_design_rewrite_name "$staged/SKILL.md" "$piece_name"
        chmod -R a+rX "$staged" 2>/dev/null || true
        name="$piece_name"
        sha="$(vps_sha256_file "$staged/SKILL.md")"
        while IFS= read -r dir; do
            [[ -n "$dir" ]] || continue
            dest="$dir/${name}"
            marker="$dest/SKILL.md"
            if [[ -e "$marker" ]]; then
                if ! vps_state_has design-skills "$dest"; then
                    echo "NOTE: leaving existing $dest" >&2
                    continue
                fi
                recorded="$(vps_state_sha design-skills "$dest")"
                current="$(vps_sha256_file "$marker")"
                if [[ "$current" != "$recorded" ]]; then
                    echo "NOTE: leaving edited $dest" >&2
                    continue
                fi
                if [[ "$current" == "$sha" ]]; then
                    if declare -F vps_normalize_user_skill_tree >/dev/null 2>&1; then
                        vps_normalize_user_skill_tree "$dest"
                    fi
                    continue
                fi
            fi
            printf '%s\t%s\td\n' "$dest" "$staged" >> "$manifest"
            pending_dest+=("$dest")
            pending_name+=("$name")
            pending_sha+=("$sha")
            pending_ref+=("$ref")
        done < <(vps_harness_skill_dirs "$home")
        if [[ "${INSTALL_TMUXAI:-0}" == "1" ]] && ! vps_tmuxai_skills_enabled "$home"; then
            dest="$home/.config/tmuxai/kb/design-skills/${name}.md"
            if [[ ! -e "$dest" ]] || vps_state_has design-skills "$dest"; then
                recorded="$(vps_state_sha design-skills "$dest" 2>/dev/null || true)"
                if [[ -e "$dest" && "$recorded" != "$sha" && -n "$recorded" ]]; then
                    current="$(vps_sha256_file "$dest")"
                    if [[ "$current" != "$recorded" ]]; then
                        echo "NOTE: leaving edited $dest" >&2
                    fi
                elif [[ ! -e "$dest" || "$recorded" != "$sha" ]]; then
                    printf '%s\t%s\tf\n' "$dest" "$staged/SKILL.md" >> "$manifest"
                    pending_dest+=("$dest")
                    pending_name+=("$name")
                    pending_sha+=("$sha")
                    pending_ref+=("$ref")
                elif [[ -e "$dest" ]] && declare -F vps_normalize_user_skill_tree >/dev/null 2>&1; then
                    vps_normalize_user_skill_tree "$dest"
                fi
            else
                echo "NOTE: leaving existing $dest" >&2
            fi
        fi
        done
    done < <(vps_design_catalog)
    if [[ ${#pending_dest[@]} -eq 0 ]]; then
        if [[ "${INSTALL_CLAUDE_CODE:-0}" != "1" && "${INSTALL_CODEX:-0}" != "1" \
            && "${INSTALL_GEMINI_CLI:-0}" != "1" && "${INSTALL_OPENCODE:-0}" != "1" \
            && "${INSTALL_CRUSH_CLI:-0}" != "1" && "${INSTALL_VIBECODE_CRUSH:-0}" != "1" \
            && "${INSTALL_TMUXAI:-0}" != "1" && "${INSTALL_OMP:-0}" != "1" \
            && "${INSTALL_PI:-0}" != "1" && "${INSTALL_PI_ROAM:-0}" != "1" ]]; then
            vps_agency_warn "design skills selected but no harness is installed"
            fails=1
        fi
        rm -f "$manifest"
        if [[ ${#design_stages[@]} -gt 0 ]]; then
            rm -rf "${design_stages[@]}"
        fi
        [[ "$fails" == "0" ]]
        return
    fi
    copy_log="$(mktemp)"
    copy_sh="$(mktemp)"
    cat > "$copy_sh" <<'EOF'
cd "${HOME:?}" || exit 1
while IFS=$'\t' read -r dest src mode; do
    [[ -n "$dest" && -n "$src" ]] || continue
    if [[ "$mode" == "d" ]]; then
        if mkdir -p "$dest" && cp -a "$src"/. "$dest"/ \
            && find "$dest" -type d -exec chmod 755 {} + \
            && find "$dest" -type f -exec chmod 644 {} +; then
            printf 'OK\t%s\n' "$dest"
        else
            printf 'FAIL\t%s\n' "$dest"
        fi
    elif mkdir -p "$(dirname "$dest")" && cp "$src" "$dest" && chmod 644 "$dest"; then
        printf 'OK\t%s\n' "$dest"
    else
        printf 'FAIL\t%s\n' "$dest"
    fi
done < "$1"
EOF
    chmod a+r "$manifest" "$copy_sh"
    if [[ $EUID -eq 0 && -n "${VPS_USER:-}" ]] && id "$VPS_USER" >/dev/null 2>&1; then
        if ! sudo -Hu "$VPS_USER" env HOME="$home" bash "$copy_sh" "$manifest" > "$copy_log"; then
            vps_agency_warn "design skills could not copy files as $VPS_USER"
            fails=1
        fi
    else
        if ! env HOME="$home" bash "$copy_sh" "$manifest" > "$copy_log"; then
            vps_agency_warn "design skills could not copy files into $home"
            fails=1
        fi
    fi
    for i in "${!pending_dest[@]}"; do
        dest="${pending_dest[$i]}"
        if awk -F '\t' -v dest="$dest" '$1=="OK" && $2==dest {found=1} END {exit !found}' "$copy_log"; then
            vps_state_upsert design-skills "${pending_name[$i]}" "$dest" "${pending_sha[$i]}" "${pending_ref[$i]}"
            if [[ $EUID -eq 0 && -n "${VPS_USER:-}" ]] && id "$VPS_USER" >/dev/null 2>&1; then
                chown -R "$VPS_USER:$(id -gn "$VPS_USER")" "$dest" 2>/dev/null || true
            fi
        else
            vps_agency_warn "design skills did not install $dest"
            fails=1
        fi
    done
    rm -f "$manifest" "$copy_log" "$copy_sh"
    if [[ ${#design_stages[@]} -gt 0 ]]; then
        rm -rf "${design_stages[@]}"
    fi
    [[ "$fails" == "0" ]]
}
