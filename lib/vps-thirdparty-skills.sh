#!/usr/bin/env bash
# Third-party skillpacks: mattpocock/skills and affaan-m/ecc.
# Sourced by vps-skillpacks.sh and by tests. Network calls are skipped when
# MATTPOCOCK_SRC or ECC_SRC points at a local tree.

MATTPOCOCK_SKILLS_REF="${MATTPOCOCK_SKILLS_REF:-v1.3.2}"
MATTPOCOCK_SKILLS_COMMIT="${MATTPOCOCK_SKILLS_COMMIT:-d1478fcb140db0b93c0c8df17bcfd311844749d0}"
ECC_REF="${ECC_REF:-v2.2.3}"
ECC_COMMIT="${ECC_COMMIT:-c05b2d6614f62f6db0047669aa4eefb223d478f9}"
ECC_PROFILE="${ECC_PROFILE:-core}"
ECC_CLAUDE_HOOKS="${ECC_CLAUDE_HOOKS:-off}"
VPS_SKILLPACK_STATE="${VPS_SKILLPACK_STATE:-/var/lib/vps/skillpacks/installed.tsv}"

vps_skill_name_ok() {
    local name="$1"
    [[ "$name" =~ ^[a-z0-9][a-z0-9-]{0,63}$ ]] || return 1
    [[ "$name" != "synced" ]] || return 1
    return 0
}

vps_sha256_file() {
    sha256sum "$1" | awk '{print $1}'
}

vps_sha256_tree() {
    local dir="$1"
    (
        cd "$dir" || exit 1
        find . -type f -print | sort | while IFS= read -r file; do
            printf '%s  %s\n' "$(sha256sum "$file" | awk '{print $1}')" "$file"
        done | sha256sum | awk '{print $1}'
    )
}

# Selected harness ids: claude codex gemini opencode crush tmuxai
vps_selected_harnesses() {
    [[ "${INSTALL_CLAUDE_CODE:-0}" == "1" ]] && printf '%s\n' claude
    [[ "${INSTALL_CODEX:-0}" == "1" ]] && printf '%s\n' codex
    [[ "${INSTALL_GEMINI_CLI:-0}" == "1" ]] && printf '%s\n' gemini
    [[ "${INSTALL_OPENCODE:-0}" == "1" ]] && printf '%s\n' opencode
    if [[ "${INSTALL_CRUSH_CLI:-0}" == "1" || "${INSTALL_VIBECODE_CRUSH:-0}" == "1" ]]; then
        printf '%s\n' crush
    fi
    if [[ "${INSTALL_TMUXAI:-0}" == "1" ]] && vps_tmuxai_skills_enabled "$1"; then
        printf '%s\n' tmuxai
    fi
}

vps_tmuxai_skills_enabled() {
    local home="$1" cfg
    [[ "${TMUXAI_SKILLS_ENABLED:-}" == "1" ]] && return 0
    cfg="$home/.config/tmuxai/config.yaml"
    [[ -f "$cfg" ]] || return 1
    awk '
        $0 ~ /^knowledge_base:/ {kb=1}
        kb && $0 ~ /^[^ ]/ && $0 !~ /^knowledge_base:/ {kb=0}
        kb && $0 ~ /skills:/ {skills=1}
        skills && $0 ~ /enabled:[[:space:]]*true/ {found=1}
        skills && $0 ~ /^  [a-z]/ && $0 !~ /enabled:/ {skills=0}
        END {exit !found}
    ' "$cfg"
}

# Print destination skill directories for one home and the selected harnesses.
# Codex and Gemini share ~/.agents/skills. opencode uses that directory when
# either of those is selected, otherwise ~/.config/opencode/skills.
vps_harness_skill_dirs() {
    local home="$1" harness shared=0
    local -a selected=()
    while IFS= read -r harness; do
        [[ -n "$harness" ]] && selected+=("$harness")
    done < <(vps_selected_harnesses "$home")
    local have_agents=0
    for harness in "${selected[@]}"; do
        [[ "$harness" == "codex" || "$harness" == "gemini" ]] && have_agents=1
    done
    for harness in "${selected[@]}"; do
        case "$harness" in
            claude) printf '%s\n' "$home/.claude/skills" ;;
            codex|gemini)
                if [[ "$shared" == "0" ]]; then
                    printf '%s\n' "$home/.agents/skills"
                    shared=1
                fi
                ;;
            opencode)
                if [[ "$have_agents" == "0" ]]; then
                    printf '%s\n' "$home/.config/opencode/skills"
                fi
                ;;
            crush) printf '%s\n' "$home/.config/crush/skills" ;;
            tmuxai) printf '%s\n' "$home/.config/tmuxai/skills" ;;
        esac
    done
}

vps_ecc_targets() {
    [[ "${INSTALL_CLAUDE_CODE:-0}" == "1" ]] && printf '%s\n' claude
    [[ "${INSTALL_CODEX:-0}" == "1" ]] && printf '%s\n' codex
    [[ "${INSTALL_GEMINI_CLI:-0}" == "1" ]] && printf '%s\n' gemini
    [[ "${INSTALL_OPENCODE:-0}" == "1" ]] && printf '%s\n' opencode
}

vps_ecc_unmapped_harnesses() {
    if [[ "${INSTALL_CRUSH_CLI:-0}" == "1" || "${INSTALL_VIBECODE_CRUSH:-0}" == "1" ]]; then
        printf '%s\n' crush
    fi
    if [[ "${INSTALL_TMUXAI:-0}" == "1" ]] && vps_tmuxai_skills_enabled "$1"; then
        printf '%s\n' tmuxai
    elif [[ "${INSTALL_TMUXAI:-0}" == "1" ]]; then
        echo "NOTE: tmuxai is selected but its skills are disabled; ECC skills were not copied there." >&2
    fi
}

# Collect mattpocock skill directories. Skips deprecated/ and in-progress/.
vps_mattpocock_skill_dirs() {
    local root="$1" category skill
    for category in engineering productivity misc; do
        [[ -d "$root/skills/$category" ]] || continue
        for skill in "$root/skills/$category"/*; do
            [[ -d "$skill" && -f "$skill/SKILL.md" ]] || continue
            local name
            name="$(basename "$skill")"
            if ! vps_skill_name_ok "$name"; then
                echo "WARN: skipping invalid skill name $name" >&2
                continue
            fi
            printf '%s\n' "$skill"
        done
    done
}

vps_state_has() {
    local pack="$1" dest="$2"
    [[ -f "$VPS_SKILLPACK_STATE" ]] || return 1
    awk -F '\t' -v pack="$pack" -v dest="$dest" '$1==pack && $3==dest {found=1} END {exit !found}' "$VPS_SKILLPACK_STATE"
}

vps_state_sha() {
    local pack="$1" dest="$2"
    awk -F '\t' -v pack="$pack" -v dest="$dest" '$1==pack && $3==dest {print $4; exit}' "$VPS_SKILLPACK_STATE"
}

vps_state_upsert() {
    local pack="$1" skill="$2" dest="$3" sha="$4" ref="$5" tmp
    mkdir -p "$(dirname "$VPS_SKILLPACK_STATE")"
    tmp="$(mktemp)"
    if [[ -f "$VPS_SKILLPACK_STATE" ]]; then
        awk -F '\t' -v pack="$pack" -v dest="$dest" '!($1==pack && $3==dest)' "$VPS_SKILLPACK_STATE" > "$tmp" || true
    fi
    printf '%s\t%s\t%s\t%s\t%s\n' "$pack" "$skill" "$dest" "$sha" "$ref" >> "$tmp"
    cat "$tmp" > "$VPS_SKILLPACK_STATE"
    rm -f "$tmp"
}

# Repair one tree. A symlink is retargeted as a link and is not walked, so a
# link to /etc or another user's files is not chowned. Nested root-owned
# mode-700 directories from an earlier run are included.
vps_repair_harness_tree() {
    local dir="$1" user="$2" group="$3"
    [[ -n "$dir" && -n "$user" ]] || return 0
    if [[ -L "$dir" ]]; then
        chown -h "$user:$group" "$dir" 2>/dev/null || true
        return 0
    fi
    [[ -e "$dir" ]] || return 0
    chown -R --no-dereference "$user:$group" "$dir" 2>/dev/null || true
    if [[ -d "$dir" ]]; then
        find -P "$dir" -type d -exec chmod 755 {} + 2>/dev/null || true
    fi
}

# Every directory a harness or skillpack writes under the admin home.
vps_repair_user_harness_dirs() {
    local home="$1" user="${VPS_USER:-}" group dir
    [[ -n "$home" && -n "$user" ]] || return 0
    id "$user" >/dev/null 2>&1 || return 0
    group="$(id -gn "$user")"
    for dir in \
        "$home/.claude" \
        "$home/.claude/skills" \
        "$home/.agents" \
        "$home/.agents/skills" \
        "$home/.codex" \
        "$home/.gemini" \
        "$home/.config" \
        "$home/.config/opencode" \
        "$home/.config/opencode/skills" \
        "$home/.config/crush" \
        "$home/.config/crush/skills" \
        "$home/.config/tmuxai" \
        "$home/.config/tmuxai/kb" \
        "$home/.config/tmuxai/skills" \
        "$home/.config/icsds"
    do
        vps_repair_harness_tree "$dir" "$user" "$group"
    done
}

# Create or repair a directory the admin user must be able to read.
# umask 077 would otherwise leave root-owned mode 700 directories.
vps_prepare_user_dir() {
    local dir="$1" user="${VPS_USER:-}" group home p
    [[ -n "$dir" ]] || return 0
    if [[ -n "$user" ]] && id "$user" >/dev/null 2>&1; then
        group="$(id -gn "$user")"
        home="$(getent passwd "$user" | cut -d: -f6)"
        if ! install -d -m 755 -o "$user" -g "$group" "$dir" 2>/dev/null; then
            mkdir -p "$dir"
            chmod 755 "$dir" 2>/dev/null || true
        fi
        vps_repair_harness_tree "$dir" "$user" "$group"
        p="$dir"
        if [[ -n "$home" ]]; then
            while [[ "$p" == "$home/"* ]]; do
                [[ -L "$p" ]] && break
                chown "$user:$group" "$p" 2>/dev/null || true
                chmod 755 "$p" 2>/dev/null || true
                p="$(dirname "$p")"
            done
        fi
    else
        mkdir -p "$dir"
        chmod 755 "$dir" 2>/dev/null || true
    fi
}

# Copy one skill. Returns 0 on install or no-op, 2 when skipped (user skill).
vps_install_owned_skill() {
    local pack="$1" src="$2" dest_root="$3" ref="$4"
    local name dest sha current
    name="$(basename "$src")"
    dest="$dest_root/$name"
    sha="$(vps_sha256_tree "$src")"
    if [[ -e "$dest" ]] && ! vps_state_has "$pack" "$dest"; then
        echo "WARN: $dest already exists and is not a managed $pack skill; skipped." >&2
        return 2
    fi
    if vps_state_has "$pack" "$dest"; then
        current="$(vps_sha256_tree "$dest" 2>/dev/null || true)"
        local recorded
        recorded="$(vps_state_sha "$pack" "$dest")"
        if [[ "$current" == "$recorded" && "$recorded" == "$sha" ]]; then
            return 0
        fi
        if [[ -n "$current" && "$current" != "$recorded" ]]; then
            echo "WARN: $dest was edited after install; skipped." >&2
            return 2
        fi
    fi
    vps_prepare_user_dir "$dest_root"
    rm -rf "$dest"
    mkdir -p "$dest"
    cp -a "$src"/. "$dest"/
    if [[ -n "${VPS_USER:-}" ]] && id "$VPS_USER" >/dev/null 2>&1; then
        chown -R "$VPS_USER:$(id -gn "$VPS_USER")" "$dest_root" "$dest"
        chmod 755 "$dest_root" "$dest"
    fi
    vps_state_upsert "$pack" "$name" "$dest" "$sha" "$ref"
    return 0
}

vps_install_mattpocock_tree() {
    local root="$1" home="$2" ref="${3:-$MATTPOCOCK_SKILLS_REF}"
    local skill dir rc=0
    local -a dirs=()
    while IFS= read -r dir; do
        [[ -n "$dir" ]] && dirs+=("$dir")
    done < <(vps_harness_skill_dirs "$home")
    if [[ "${#dirs[@]}" -eq 0 ]]; then
        echo "WARN: mattpocock/skills selected but no harness skills directory applies." >&2
        return 0
    fi
    while IFS= read -r skill; do
        [[ -n "$skill" ]] || continue
        for dir in "${dirs[@]}"; do
            vps_install_owned_skill mattpocock "$skill" "$dir" "$ref" || rc=$?
        done
    done < <(vps_mattpocock_skill_dirs "$root")
    [[ "$rc" == "2" ]] && rc=0
    return "$rc"
}

vps_verify_mattpocock_commit() {
    local got="$1"
    [[ "$got" == "$MATTPOCOCK_SKILLS_COMMIT" ]] || {
        echo "ERROR: mattpocock/skills $MATTPOCOCK_SKILLS_REF resolved to $got, expected $MATTPOCOCK_SKILLS_COMMIT" >&2
        return 1
    }
}

vps_ecc_hook_args() {
    if [[ "${ECC_CLAUDE_HOOKS:-off}" == "on" || "${ECC_CLAUDE_HOOKS}" == "1" ]]; then
        printf '%s\n' --enable-hooks
    else
        printf '%s\n' --no-hooks
    fi
}

# Print a note for Crush/tmuxai. The caller copies skills from the plan.
vps_ecc_copy_note() {
    local harness="$1"
    echo "NOTE: ECC has no install target for $harness. Skills from profile ${ECC_PROFILE} are copied into its skills directory when the plan lists them."
}
