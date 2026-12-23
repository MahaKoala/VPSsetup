#!/usr/bin/env bash
# Optional categorized skillpacks. Each row in skillpacks/categories.tsv is one
# pack. Packs stay off until the operator sets the category flag and picks
# skills. The installer copies lean SKILL.md directories only, with a category
# prefix, and honors SKILLPACK_SOURCE. It does not install hooks, evals, plugin
# manifests, or duplicate translated copies.
# Sourced by vps-skillpacks.sh, the menu, and tests.

SKILLPACK_WORKFLOW_PLUS="${SKILLPACK_WORKFLOW_PLUS:-0}"
VPS_WORKFLOW_PLUS_SKILLS="${VPS_WORKFLOW_PLUS_SKILLS:-none}"
SKILLPACK_MARKETING="${SKILLPACK_MARKETING:-0}"
VPS_MARKETING_SKILLS="${VPS_MARKETING_SKILLS:-none}"
SKILLPACK_DOCS_CREATIVE="${SKILLPACK_DOCS_CREATIVE:-0}"
VPS_DOCS_CREATIVE_SKILLS="${VPS_DOCS_CREATIVE_SKILLS:-none}"
SKILLPACK_DESIGN_MOTION="${SKILLPACK_DESIGN_MOTION:-0}"
VPS_DESIGN_MOTION_SKILLS="${VPS_DESIGN_MOTION_SKILLS:-none}"
SKILLPACK_NATIVE_GUIDES="${SKILLPACK_NATIVE_GUIDES:-0}"
VPS_NATIVE_GUIDES_SKILLS="${VPS_NATIVE_GUIDES_SKILLS:-none}"

if ! declare -F vps_agency_warn >/dev/null 2>&1; then
    vps_agency_warn() { echo "WARN: $*" >&2; }
fi

vps_category_catalog_file() {
    if [[ -n "${VPS_CATEGORY_CATALOG:-}" && -f "${VPS_CATEGORY_CATALOG}" ]]; then
        printf '%s\n' "$VPS_CATEGORY_CATALOG"
        return 0
    fi
    if [[ -f /usr/local/share/vpssetup/skillpacks/categories.tsv ]]; then
        printf '%s\n' /usr/local/share/vpssetup/skillpacks/categories.tsv
        return 0
    fi
    local here
    here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
    printf '%s\n' "$here/skillpacks/categories.tsv"
}

vps_category_share() {
    if [[ -n "${VPS_SKILLPACK_SHARE:-}" ]]; then
        printf '%s\n' "$VPS_SKILLPACK_SHARE"
        return 0
    fi
    if [[ -d /usr/local/share/vpssetup/skillpacks ]]; then
        printf '%s\n' /usr/local/share/vpssetup/skillpacks
        return 0
    fi
    local here
    here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
    printf '%s\n' "$here/skillpacks"
}

# category, pack, prefix, flag, skills_var, source, title
vps_category_catalog() {
    local file
    file="$(vps_category_catalog_file)"
    [[ -f "$file" ]] || return 0
    awk -F '\t' 'NF && $1 !~ /^#/ {print}' "$file"
}

vps_category_ids() {
    vps_category_catalog | awk -F '\t' '{print $1}' | awk 'NF && !seen[$0]++'
}

vps_category_flag_for() {
    case "$1" in
        workflow-plus) printf '%s\n' SKILLPACK_WORKFLOW_PLUS ;;
        marketing-business) printf '%s\n' SKILLPACK_MARKETING ;;
        docs-creative) printf '%s\n' SKILLPACK_DOCS_CREATIVE ;;
        design-motion) printf '%s\n' SKILLPACK_DESIGN_MOTION ;;
        native-guides) printf '%s\n' SKILLPACK_NATIVE_GUIDES ;;
        *) return 1 ;;
    esac
}

vps_category_skills_var_for() {
    case "$1" in
        workflow-plus) printf '%s\n' VPS_WORKFLOW_PLUS_SKILLS ;;
        marketing-business) printf '%s\n' VPS_MARKETING_SKILLS ;;
        docs-creative) printf '%s\n' VPS_DOCS_CREATIVE_SKILLS ;;
        design-motion) printf '%s\n' VPS_DESIGN_MOTION_SKILLS ;;
        native-guides) printf '%s\n' VPS_NATIVE_GUIDES_SKILLS ;;
        *) return 1 ;;
    esac
}

vps_category_prefix_for_pack() {
    local pack="$1" row
    while IFS=$'\t' read -r _category row_pack prefix _rest; do
        [[ "$row_pack" == "$pack" ]] || continue
        printf '%s\n' "$prefix"
        return 0
    done < <(vps_category_catalog)
    return 1
}

vps_category_choice() {
    local category="$1" var
    var="$(vps_category_skills_var_for "$category")" || {
        printf '%s\n' none
        return 0
    }
    printf '%s\n' "${!var:-none}"
}

vps_category_enabled() {
    local category="$1" flag choice
    flag="$(vps_category_flag_for "$category")" || return 1
    choice="$(vps_category_choice "$category")"
    [[ "${!flag:-0}" == "1" ]] && return 0
    [[ -n "$choice" && "$choice" != "none" ]]
}

vps_category_any_enabled() {
    local category
    while IFS= read -r category; do
        [[ -n "$category" ]] || continue
        vps_category_enabled "$category" && return 0
    done < <(vps_category_ids)
    return 1
}

vps_category_reset() {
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
}

vps_category_pack_dir() {
    local pack="$1" share
    if [[ -n "${CATEGORY_SKILLS_SRC:-}" && -d "${CATEGORY_SKILLS_SRC}/${pack}" ]]; then
        printf '%s\n' "${CATEGORY_SKILLS_SRC}/${pack}"
        return 0
    fi
    share="$(vps_category_share)"
    printf '%s\n' "$share/$pack"
}

vps_category_apache_license() {
    local file="$1"
    [[ -f "$file" ]] || return 1
    grep -q 'Apache License' "$file" && grep -q 'Version 2.0' "$file"
}

# Print skill directories that this pack is allowed to install.
vps_category_pack_skill_dirs() {
    local pack="$1" pack_dir="$2" skill_md skill_dir name
    [[ -d "$pack_dir" ]] || return 0
    case "$pack" in
        prompt-master)
            [[ -f "$pack_dir/SKILL.md" ]] && printf '%s\n' "$pack_dir"
            return 0
            ;;
        planning-with-files)
            [[ -f "$pack_dir/skills/planning-with-files/SKILL.md" ]] \
                && printf '%s\n' "$pack_dir/skills/planning-with-files"
            return 0
            ;;
        i-have-adhd)
            [[ -f "$pack_dir/skills/i-have-adhd/SKILL.md" ]] \
                && printf '%s\n' "$pack_dir/skills/i-have-adhd"
            return 0
            ;;
        ponytail)
            for skill_dir in "$pack_dir"/skills/*; do
                [[ -f "$skill_dir/SKILL.md" ]] && printf '%s\n' "$skill_dir"
            done
            return 0
            ;;
        anthropic-skills)
            for skill_dir in "$pack_dir"/skills/*; do
                [[ -f "$skill_dir/SKILL.md" ]] || continue
                name="$(basename "$skill_dir")"
                [[ "$name" == "doc-coauthoring" ]] && continue
                vps_category_apache_license "$skill_dir/LICENSE.txt" || continue
                printf '%s\n' "$skill_dir"
            done
            return 0
            ;;
        stitch-skills)
            while IFS= read -r skill_md; do
                [[ -n "$skill_md" ]] || continue
                printf '%s\n' "$(dirname "$skill_md")"
            done < <(find "$pack_dir/plugins" -type f -name SKILL.md | sort)
            return 0
            ;;
        understand-anything)
            for skill_dir in "$pack_dir"/understand-anything-plugin/skills/*; do
                [[ -f "$skill_dir/SKILL.md" ]] && printf '%s\n' "$skill_dir"
            done
            return 0
            ;;
        vps-native-guides)
            for skill_dir in "$pack_dir"/*; do
                [[ -f "$skill_dir/SKILL.md" ]] && printf '%s\n' "$skill_dir"
            done
            return 0
            ;;
        *)
            if [[ -d "$pack_dir/skills" ]]; then
                for skill_dir in "$pack_dir"/skills/*; do
                    [[ -f "$skill_dir/SKILL.md" ]] && printf '%s\n' "$skill_dir"
                done
            fi
            ;;
    esac
}

vps_category_skill_id() {
    local pack="$1" skill_dir="$2"
    if [[ "$pack" == "prompt-master" ]]; then
        printf '%s\n' "prompt-master/prompt-master"
        return 0
    fi
    printf '%s\n' "${pack}/$(basename "$skill_dir")"
}

vps_category_install_name() {
    local pack="$1" skill_dir="$2" prefix stem
    prefix="$(vps_category_prefix_for_pack "$pack")" || return 1
    if [[ "$pack" == "prompt-master" ]]; then
        stem="prompt-master"
    else
        stem="$(basename "$skill_dir")"
    fi
    stem="${stem//[:_]/-}"
    printf '%s\n' "${prefix}${stem}"
}

# id|title rows for packs and skills in one category.
vps_category_menu_items() {
    local category="$1" row_category pack prefix flag skills_var source title
    local pack_dir skill_dir skill_id
    while IFS=$'\t' read -r row_category pack prefix flag skills_var source title; do
        [[ "$row_category" == "$category" ]] || continue
        printf '%s|%s\n' "$pack" "$title"
        pack_dir="$(vps_category_pack_dir "$pack")"
        while IFS= read -r skill_dir; do
            [[ -n "$skill_dir" ]] || continue
            skill_id="$(vps_category_skill_id "$pack" "$skill_dir")"
            printf '%s|%s / %s\n' "$skill_id" "$pack" "$(basename "$skill_dir")"
        done < <(vps_category_pack_skill_dirs "$pack" "$pack_dir")
    done < <(vps_category_catalog)
}

vps_category_skill_wanted() {
    local category="$1" pack="$2" skill_id="$3" choice token
    choice="$(vps_category_choice "$category")"
    [[ "$choice" == "none" || -z "$choice" ]] && return 1
    [[ "$choice" == "all" ]] && return 0
    choice="${choice//,/ }"
    for token in $choice; do
        [[ "$token" == "$pack" || "$token" == "$skill_id" || "$token" == "all" ]] && return 0
    done
    return 1
}

vps_category_file_ok() {
    local file="$1" rel="$2" base
    base="$(basename "$file")"
    case "/$rel/" in
        */hooks/*|*/evals/*|*/tests/*|*/test/*|*/fixtures/*|*/i18n/*|*/node_modules/*|*/.git/*)
            return 1
            ;;
    esac
    case "$base" in
        plugin.json|plugin.yaml|hooks.json|*.exe|*.dll|*.so|*.dylib)
            return 1
            ;;
        *hook*)
            return 1
            ;;
    esac
    return 0
}

vps_category_rewrite_name() {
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

vps_category_stage() {
    local src="$1" dest="$2" pack="$3" rel file
    mkdir -p "$dest"
    if [[ "$pack" == "prompt-master" ]]; then
        [[ -f "$src/SKILL.md" ]] || return 1
        cp "$src/SKILL.md" "$dest/SKILL.md"
        if [[ -d "$src/references" ]]; then
            mkdir -p "$dest/references"
            cp -a "$src/references/." "$dest/references/"
        fi
        return 0
    fi
    while IFS= read -r -d '' file; do
        rel="${file#"$src"/}"
        if ! vps_category_file_ok "$file" "$rel"; then
            continue
        fi
        mkdir -p "$dest/$(dirname "$rel")"
        cp "$file" "$dest/$rel"
    done < <(find "$src" -type f -print0)
    [[ -f "$dest/SKILL.md" ]]
}

vps_category_prepare_pack() {
    local pack="$1" mode="${SKILLPACK_SOURCE:-vendored}"
    local share pack_dir meta meta_keep commit origin dated
    share="$(vps_category_share)"
    pack_dir="$share/$pack"
    mkdir -p "$share"
    if [[ "$pack" == "vps-native-guides" || "$mode" == "vendored" ]]; then
        [[ -d "$pack_dir" ]] || return 1
        commit="local"
        dated="$(date -u +%Y-%m-%d)"
        origin="vendored:$pack_dir"
        if [[ -f "$pack_dir/UPSTREAM.json" ]] && declare -F vps_upstream_json_field >/dev/null 2>&1; then
            commit="$(vps_upstream_json_field "$pack_dir/UPSTREAM.json" upstream_commit)"
            dated="$(vps_upstream_json_field "$pack_dir/UPSTREAM.json" vendored_date)"
        fi
        if declare -F vps_record_skillpack_source >/dev/null 2>&1; then
            vps_record_skillpack_source "$pack" vendored "$commit" "$origin" "$dated"
        fi
        return 0
    fi
    meta="$pack_dir/UPSTREAM.json"
    if [[ ! -f "$meta" ]]; then
        meta="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/skillpacks/$pack/UPSTREAM.json"
    fi
    [[ -f "$meta" ]] || return 1
    if ! declare -F vps_fetch_upstream_pack >/dev/null 2>&1; then
        return 1
    fi
    origin="$(vps_skillpack_upstream_url "$pack" "$meta")"
    meta_keep="$(mktemp)"
    cp "$meta" "$meta_keep"
    if ! commit="$(vps_fetch_upstream_pack "$pack" "$pack_dir" "$mode" "$meta_keep")"; then
        rm -f "$meta_keep"
        return 1
    fi
    cp "$meta_keep" "$pack_dir/UPSTREAM.json"
    rm -f "$meta_keep"
    dated="$(date -u +%Y-%m-%d)"
    if declare -F vps_record_skillpack_source >/dev/null 2>&1; then
        vps_record_skillpack_source "$pack" "$mode" "$commit" "$origin" "$dated"
    fi
}

vps_category_skill_kept() {
    local pack="$1" skill="$2" category prefix pack_dir skill_dir skill_id install_name
    while IFS=$'\t' read -r category pack_name prefix _rest; do
        [[ "$pack_name" == "$pack" ]] || continue
        vps_category_enabled "$category" || return 1
        pack_dir="$(vps_category_pack_dir "$pack")"
        while IFS= read -r skill_dir; do
            [[ -n "$skill_dir" ]] || continue
            skill_id="$(vps_category_skill_id "$pack" "$skill_dir")"
            install_name="$(vps_category_install_name "$pack" "$skill_dir")"
            if [[ "$skill" == "$install_name" ]] && vps_category_skill_wanted "$category" "$pack" "$skill_id"; then
                return 0
            fi
        done < <(vps_category_pack_skill_dirs "$pack" "$pack_dir")
        return 1
    done < <(vps_category_catalog)
    return 1
}

vps_prune_category_skills() {
    local pack skill dest row
    local -a rows=()
    [[ -f "${VPS_SKILLPACK_STATE:-}" ]] || return 0
    mapfile -t rows < <(awk -F '\t' 'NF >= 3 {print $1 "\t" $2 "\t" $3}' "$VPS_SKILLPACK_STATE")
    for row in "${rows[@]}"; do
        pack="${row%%$'\t'*}"
        skill="${row#*$'\t'}"
        skill="${skill%%$'\t'*}"
        dest="${row##*$'\t'}"
        vps_category_prefix_for_pack "$pack" >/dev/null 2>&1 || continue
        if vps_category_skill_kept "$pack" "$skill"; then
            continue
        fi
        if declare -F vps_remove_owned_dest >/dev/null 2>&1; then
            vps_remove_owned_dest "$pack" "$dest"
        fi
    done
}

vps_install_category_skills() {
    local home="$1" category pack prefix flag skills_var source title
    local pack_dir skill_dir skill_id name dest sha staged dir recorded current
    local fails=0
    local -a stages=()
    vps_prune_category_skills
    vps_category_any_enabled || return 0
    while IFS=$'\t' read -r category pack prefix flag skills_var source title; do
        [[ -n "$pack" ]] || continue
        vps_category_enabled "$category" || continue
        pack_dir="$(vps_category_pack_dir "$pack")"
        local pack_wanted=0
        while IFS= read -r skill_dir; do
            [[ -n "$skill_dir" ]] || continue
            skill_id="$(vps_category_skill_id "$pack" "$skill_dir")"
            if vps_category_skill_wanted "$category" "$pack" "$skill_id"; then
                pack_wanted=1
                break
            fi
        done < <(vps_category_pack_skill_dirs "$pack" "$pack_dir")
        [[ "$pack_wanted" == 1 ]] || continue
        if ! vps_category_prepare_pack "$pack"; then
            vps_agency_warn "category pack $pack could not be prepared from ${SKILLPACK_SOURCE:-vendored}"
            fails=1
            continue
        fi
        pack_dir="$(vps_category_pack_dir "$pack")"
        while IFS= read -r skill_dir; do
            [[ -n "$skill_dir" ]] || continue
            skill_id="$(vps_category_skill_id "$pack" "$skill_dir")"
            vps_category_skill_wanted "$category" "$pack" "$skill_id" || continue
            name="$(vps_category_install_name "$pack" "$skill_dir")"
            if declare -F vps_skill_name_ok >/dev/null 2>&1; then
                vps_skill_name_ok "$name" || {
                    vps_agency_warn "category skill $name is not a safe name"
                    fails=1
                    continue
                }
            fi
            staged="$(mktemp -d)"
            stages+=("$staged")
            if ! vps_category_stage "$skill_dir" "$staged" "$pack"; then
                vps_agency_warn "category skill $skill_id could not be staged"
                fails=1
                continue
            fi
            vps_category_rewrite_name "$staged/SKILL.md" "$name"
            sha="$(vps_sha256_file "$staged/SKILL.md")"
            while IFS= read -r dir; do
                [[ -n "$dir" ]] || continue
                dest="$dir/$name"
                if [[ -e "$dest/SKILL.md" ]]; then
                    if ! vps_state_has "$pack" "$dest"; then
                        echo "NOTE: leaving existing $dest" >&2
                        continue
                    fi
                    recorded="$(vps_state_sha "$pack" "$dest")"
                    current="$(vps_sha256_file "$dest/SKILL.md")"
                    if [[ "$current" != "$recorded" ]]; then
                        echo "NOTE: leaving edited $dest" >&2
                        continue
                    fi
                    if [[ "$current" == "$sha" ]]; then
                        # Content is unchanged, but an earlier umask 077 run
                        # can leave SKILL.md at 0600. Repair modes in place.
                        if declare -F vps_normalize_user_skill_tree >/dev/null 2>&1; then
                            vps_normalize_user_skill_tree "$dest"
                        else
                            find -P "$dest" -type d -exec chmod 755 {} + 2>/dev/null || true
                            find -P "$dest" -type f -perm -u+x -exec chmod 755 {} + 2>/dev/null || true
                            find -P "$dest" -type f ! -perm -u+x -exec chmod 644 {} + 2>/dev/null || true
                        fi
                        continue
                    fi
                fi
                vps_prepare_user_dir "$dir"
                rm -rf "$dest"
                mkdir -p "$dest"
                cp -a "$staged"/. "$dest"/
                if [[ -n "${VPS_USER:-}" ]] && id "$VPS_USER" >/dev/null 2>&1; then
                    chown -R "$VPS_USER:$(id -gn "$VPS_USER")" "$dest" 2>/dev/null || true
                fi
                if declare -F vps_normalize_user_skill_tree >/dev/null 2>&1; then
                    vps_normalize_user_skill_tree "$dest"
                else
                    find -P "$dest" -type d -exec chmod 755 {} + 2>/dev/null || true
                    find -P "$dest" -type f -exec chmod 644 {} + 2>/dev/null || true
                fi
                vps_state_upsert "$pack" "$name" "$dest" "$sha" "${SKILLPACK_SOURCE:-vendored}"
            done < <(vps_harness_skill_dirs "$home")
        done < <(vps_category_pack_skill_dirs "$pack" "$pack_dir")
    done < <(vps_category_catalog)
    if [[ ${#stages[@]} -gt 0 ]]; then
        rm -rf "${stages[@]}"
    fi
    [[ "$fails" == "0" ]]
}

# Interactive category and skill pickers. Nothing starts checked unless a
# saved list is already present. Empty picks turn the category back off.
vps_category_menu_select() {
    local category category_result skill_result item
    local -a category_items=() skill_items=()
    local saved_state="${VPS_PLAIN_STATE:-}"
    VPS_PLAIN_STATE=""
    while IFS= read -r category; do
        [[ -n "$category" ]] || continue
        if vps_category_enabled "$category"; then
            VPS_PLAIN_STATE+="$category "
        fi
        case "$category" in
            workflow-plus) category_items+=("workflow-plus|Workflow plus: Superpowers, Ponytail, planning, ADHD, prompts") ;;
            marketing-business) category_items+=("marketing-business|Marketing and business skills") ;;
            docs-creative) category_items+=("docs-creative|Documents and creative Apache skills") ;;
            design-motion) category_items+=("design-motion|Design, Stitch, brag, and understand skills") ;;
            native-guides) category_items+=("native-guides|VPSsetup native portable guides") ;;
            *) category_items+=("${category}|${category}") ;;
        esac
    done < <(vps_category_ids)
    if ! declare -F vps_plain_checklist >/dev/null 2>&1; then
        VPS_PLAIN_STATE="$saved_state"
        return 1
    fi
    category_result="$(vps_plain_checklist "Extra skillpack categories. Nothing is installed until you check it." "${category_items[@]}")"
    if [[ "$category_result" == __BACK__ ]]; then
        VPS_PLAIN_STATE="$saved_state"
        printf '%s\n' __BACK__
        return 0
    fi
    local selected_categories=" $category_result "
    for category in workflow-plus marketing-business docs-creative design-motion native-guides; do
        local flag var
        flag="$(vps_category_flag_for "$category")"
        var="$(vps_category_skills_var_for "$category")"
        if [[ "$selected_categories" != *" $category "* ]]; then
            printf -v "$flag" '%s' 0
            printf -v "$var" '%s' none
            continue
        fi
        skill_items=()
        VPS_PLAIN_STATE=""
        local choice
        choice="$(vps_category_choice "$category")"
        if [[ "$choice" == "all" ]]; then
            while IFS= read -r item; do
                [[ -n "$item" ]] && VPS_PLAIN_STATE+="${item%%|*} "
            done < <(vps_category_menu_items "$category")
        elif [[ -n "$choice" && "$choice" != "none" ]]; then
            VPS_PLAIN_STATE="${choice//,/ }"
        fi
        while IFS= read -r item; do
            [[ -n "$item" ]] && skill_items+=("$item")
        done < <(vps_category_menu_items "$category")
        if [[ ${#skill_items[@]} -eq 0 ]]; then
            printf -v "$flag" '%s' 0
            printf -v "$var" '%s' none
            continue
        fi
        skill_result="$(vps_plain_checklist "Skills in ${category}. Nothing starts checked." "${skill_items[@]}")"
        if [[ "$skill_result" == __BACK__ ]]; then
            VPS_PLAIN_STATE="$saved_state"
            printf '%s\n' __BACK__
            return 0
        fi
        if [[ -z "$skill_result" ]]; then
            printf -v "$flag" '%s' 0
            printf -v "$var" '%s' none
        else
            printf -v "$flag" '%s' 1
            printf -v "$var" '%s' "${skill_result// /,}"
        fi
    done
    VPS_PLAIN_STATE="$saved_state"
    printf '%s\n' ok
}
