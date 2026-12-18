#!/usr/bin/env bash
# Optional post-quantum readiness pack. Off unless SKILLPACK_PQC=1 or
# INSTALL_SKILLPACKS lists pqc. Downloads the pinned pq-migrate skill,
# checks archive member names, and copies files. It does not run upstream
# install scripts. The sanitized PQR checklist is vendored in this repo.
# Sourced by vps-skillpacks.sh and by tests.

# No GitHub release or tag. Pin is the tree this pack was reviewed against.
PQ_MIGRATE_COMMIT="9236dc11456f13b3392793523f11b7da3cb77d6c"
PQ_MIGRATE_REF="${PQ_MIGRATE_REF:-$PQ_MIGRATE_COMMIT}"

if ! declare -F vps_agency_warn >/dev/null 2>&1; then
    vps_agency_warn() { echo "WARN: $*" >&2; }
fi
if ! declare -F vps_sha256_file >/dev/null 2>&1; then
    vps_sha256_file() { sha256sum "$1" | awk '{print $1}'; }
fi

vps_pqc_enabled() {
    [[ "${SKILLPACK_PQC:-0}" == "1" ]] && return 0
    case " ${INSTALL_SKILLPACKS:-} " in
        *" pqc "*) return 0 ;;
    esac
    return 1
}

vps_pqc_share() {
    if [[ -n "${VPS_PQC_SHARE:-}" && -d "${VPS_PQC_SHARE}" ]]; then
        printf '%s\n' "$VPS_PQC_SHARE"
        return 0
    fi
    if [[ -d /usr/local/share/vpssetup/skillpacks/pqc ]]; then
        printf '%s\n' /usr/local/share/vpssetup/skillpacks/pqc
        return 0
    fi
    local here
    here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
    printf '%s\n' "$here/skillpacks/pqc"
}

# Reject a remote shell, a bulky non-markdown blob, or a symlink.
vps_pqc_file_ok() {
    local file="$1" base size
    [[ -f "$file" && ! -L "$file" ]] || return 1
    base="$(basename "$file")"
    case "$base" in
        *.exe|*.dll|*.so|*.dylib|*.bin|*.wasm) return 1 ;;
    esac
    size="$(stat -c '%s' "$file" 2>/dev/null || echo 0)"
    case "$base" in
        *.md|*.html|*.svg) ;;
        *)
            if (( size > 2000000 )); then
                return 1
            fi
            ;;
    esac
    case "$base" in
        *.sh|*.bash|*.py|*.js|*.mjs|*.cjs)
            if grep -qE 'curl[^|]*\|[[:space:]]*(ba)?sh|wget[^|]*\|[[:space:]]*(ba)?sh' "$file"; then
                return 1
            fi
            ;;
    esac
    return 0
}

vps_pqc_ensure_tar_check() {
    local menu
    if declare -F vps_tar_is_safe >/dev/null 2>&1; then
        return 0
    fi
    for menu in \
        "${VPS_LIB_DIR:-/usr/local/lib/vpssetup}/vps-menu.sh" \
        "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/vps-menu.sh"
    do
        if [[ -f "$menu" ]]; then
            # shellcheck disable=SC1090
            source "$menu"
            break
        fi
    done
    declare -F vps_tar_is_safe >/dev/null 2>&1
}

# Repo root, or a directory that already is the pq-migrate skill.
vps_pqc_migrate_dir() {
    local root="$1"
    if [[ -f "$root/SKILL.md" && -f "$root/signals.tsv" && -f "$root/scripts/detect.sh" ]]; then
        printf '%s\n' "$root"
        return 0
    fi
    if [[ -f "$root/.claude/skills/pq-migrate/SKILL.md" && -f "$root/.claude/skills/pq-migrate/scripts/detect.sh" ]]; then
        printf '%s\n' "$root/.claude/skills/pq-migrate"
        return 0
    fi
    return 1
}

# Print the extracted repository root. PQ_MIGRATE_SRC skips the network.
vps_pqc_fetch() {
    local dest archive top url expected
    if [[ -n "${PQ_MIGRATE_SRC:-}" ]]; then
        if [[ ! -d "${PQ_MIGRATE_SRC}" ]]; then
            vps_agency_warn "PQ_MIGRATE_SRC is not a directory"
            return 1
        fi
        printf '%s\n' "$PQ_MIGRATE_SRC"
        return 0
    fi
    dest="$(mktemp -d)"
    if [[ -n "${_skill_tmps+x}" ]]; then
        _skill_tmps+=("$dest")
    fi
    archive="$dest/src.tar.gz"
    url="https://github.com/disler/post-quantum-cryptography-migrator/archive/${PQ_MIGRATE_REF}.tar.gz"
    if ! curl -fLsS "$url" -o "$archive" </dev/null; then
        url="https://codeload.github.com/disler/post-quantum-cryptography-migrator/tar.gz/${PQ_MIGRATE_REF}"
        if ! curl -fLsS "$url" -o "$archive" </dev/null; then
            vps_agency_warn "pq-migrate archive ${PQ_MIGRATE_REF} could not be downloaded"
            [[ -n "${_skill_tmps+x}" ]] || rm -rf "$dest"
            return 1
        fi
    fi
    if ! vps_pqc_ensure_tar_check || ! vps_tar_is_safe "$archive"; then
        vps_agency_warn "pq-migrate archive failed the safety check"
        [[ -n "${_skill_tmps+x}" ]] || rm -rf "$dest"
        return 1
    fi
    if ! tar -xzf "$archive" -C "$dest"; then
        vps_agency_warn "pq-migrate archive could not be extracted"
        [[ -n "${_skill_tmps+x}" ]] || rm -rf "$dest"
        return 1
    fi
    if declare -F vps_open_temp_for_user >/dev/null 2>&1; then
        vps_open_temp_for_user "$dest"
    else
        chmod -R a+rX "$dest" 2>/dev/null || true
    fi
    top="$(find "$dest" -mindepth 1 -maxdepth 1 -type d -print -quit)"
    expected="post-quantum-cryptography-migrator-${PQ_MIGRATE_REF}"
    if [[ -z "$top" || "$(basename "$top")" != "$expected" ]]; then
        vps_agency_warn "pq-migrate archive was ${top:-missing}, expected ${expected}"
        [[ -n "${_skill_tmps+x}" ]] || rm -rf "$dest"
        return 1
    fi
    if ! vps_pqc_migrate_dir "$top" >/dev/null; then
        vps_agency_warn "pq-migrate archive has no SKILL.md, signals.tsv, and scripts/detect.sh"
        [[ -n "${_skill_tmps+x}" ]] || rm -rf "$dest"
        return 1
    fi
    printf '%s\n' "$top"
}

vps_pqc_copy_regular() {
    local src="$1" dest="$2"
    vps_pqc_file_ok "$src" || return 1
    mkdir -p "$(dirname "$dest")"
    cp "$src" "$dest"
}

# Repo checkout, or the copy vps-init installed for operators.
vps_pqc_readiness_src() {
    local lib_dir root candidate
    if [[ -n "${VPS_PQC_READINESS_SRC:-}" && -f "${VPS_PQC_READINESS_SRC}" ]]; then
        printf '%s\n' "$VPS_PQC_READINESS_SRC"
        return 0
    fi
    lib_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    root="$(cd "$lib_dir/.." && pwd)"
    for candidate in \
        "$root/vps-pqc-readiness.sh" \
        /usr/local/sbin/vps-pqc-readiness.sh \
        /usr/local/share/vpssetup/vps-pqc-readiness.sh
    do
        if [[ -f "$candidate" ]]; then
            printf '%s\n' "$candidate"
            return 0
        fi
    done
    return 1
}

# /usr/local/bin is on the admin user's PATH. VPS_PQC_BIN_DIR redirects tests.
# An existing unmanaged or edited file is left alone.
vps_pqc_install_readiness_bin() {
    local src="$1" dest_dir dest current recorded src_sha
    dest_dir="${VPS_PQC_BIN_DIR:-/usr/local/bin}"
    dest="$dest_dir/vps-pqc-readiness"
    [[ -f "$src" ]] || return 1
    src_sha="$(vps_sha256_file "$src")"
    if [[ -e "$dest" ]]; then
        if ! declare -F vps_state_has >/dev/null 2>&1 || ! vps_state_has pqc "$dest"; then
            echo "NOTE: leaving existing $dest" >&2
            return 0
        fi
        recorded="$(vps_state_sha pqc "$dest")"
        current="$(vps_sha256_file "$dest")"
        if [[ "$current" != "$recorded" ]]; then
            echo "NOTE: leaving edited $dest" >&2
            return 0
        fi
        if [[ "$current" == "$src_sha" ]]; then
            return 0
        fi
    elif [[ ! -d "$dest_dir" ]]; then
        if ! mkdir -p "$dest_dir" 2>/dev/null; then
            vps_agency_warn "pqc readiness command not installed; $dest_dir is not writable"
            return 0
        fi
        chmod 755 "$dest_dir" 2>/dev/null || true
    fi
    if [[ ! -w "$dest_dir" ]]; then
        vps_agency_warn "pqc readiness command not installed; $dest_dir is not writable"
        return 0
    fi
    install -m 0755 "$src" "$dest" || return 1
    if declare -F vps_state_upsert >/dev/null 2>&1; then
        vps_state_upsert pqc pqc-readiness "$dest" "$(vps_sha256_file "$dest")" vendored
    fi
}

# Copy the allowlisted pq-migrate files. Never copies install scripts.
vps_pqc_stage_migrate() {
    local root="$1" dest="$2" skill file rel
    skill="$(vps_pqc_migrate_dir "$root")" || return 1
    mkdir -p "$dest/scripts" "$dest/cookbook" "$dest/explainer"
    vps_pqc_copy_regular "$skill/SKILL.md" "$dest/SKILL.md" || return 1
    vps_pqc_copy_regular "$skill/signals.tsv" "$dest/signals.tsv" || return 1
    if ! vps_pqc_file_ok "$skill/scripts/detect.sh"; then
        vps_agency_warn "pq-migrate scripts/detect.sh failed the read-only file check"
        return 1
    fi
    cp "$skill/scripts/detect.sh" "$dest/scripts/detect.sh"
    if [[ -d "$skill/cookbook" ]]; then
        while IFS= read -r -d '' file; do
            rel="${file#"$skill"/}"
            case "$rel" in
                ../*|*/../*) continue ;;
            esac
            if vps_pqc_file_ok "$file"; then
                mkdir -p "$dest/$(dirname "$rel")"
                cp "$file" "$dest/$rel"
            else
                echo "NOTE: skipping pq-migrate file $rel" >&2
            fi
        done < <(find "$skill/cookbook" -type f -name '*.md' -print0)
    fi
    if [[ ! -f "$dest/cookbook/openssl.md" && ! -f "$dest/cookbook/openssh.md" ]]; then
        vps_agency_warn "pq-migrate cookbook markdown was not copied"
        return 1
    fi
    if [[ -d "$skill/explainer" ]]; then
        while IFS= read -r -d '' file; do
            rel="${file#"$skill"/}"
            case "$rel" in
                ../*|*/../*) continue ;;
            esac
            if vps_pqc_file_ok "$file"; then
                mkdir -p "$dest/$(dirname "$rel")"
                cp "$file" "$dest/$rel"
            else
                echo "NOTE: skipping pq-migrate file $rel" >&2
            fi
        done < <(find "$skill/explainer" -type f -print0)
    fi
    if [[ -f "$root/LICENSE" ]] && vps_pqc_file_ok "$root/LICENSE"; then
        cp "$root/LICENSE" "$dest/LICENSE"
    fi
    [[ -f "$dest/scripts/detect.sh" ]]
}

# Fold the hash of every other file into SKILL.md so a checklist or cookbook
# change updates the manifest checksum removal compares.
vps_pqc_stamp_skill() {
    local dir="$1" sum tmp
    [[ -f "$dir/SKILL.md" ]] || return 1
    sum="$(
        cd "$dir" || exit 1
        find . -type f ! -name SKILL.md -print0 \
            | LC_ALL=C sort -z \
            | while IFS= read -r -d '' file; do
                sha256sum "$file"
            done \
            | sha256sum \
            | awk '{print $1}'
    )"
    [[ -n "$sum" ]] || sum="empty"
    tmp="$(mktemp)"
    if grep -q 'content-stamp:' "$dir/SKILL.md"; then
        awk -v sum="$sum" '
            /<!-- content-stamp:/ { print "<!-- content-stamp: " sum " -->"; next }
            { print }
        ' "$dir/SKILL.md" > "$tmp"
    else
        awk -v sum="$sum" '
            { print }
            END { print "<!-- content-stamp: " sum " -->" }
        ' "$dir/SKILL.md" > "$tmp"
    fi
    cat "$tmp" > "$dir/SKILL.md"
    rm -f "$tmp"
}

# Append one install row when the destination is missing or still ours and stale.
# An unmanaged or edited file is left alone.
vps_pqc_queue() {
    local manifest="$1" name="$2" dest="$3" src="$4" mode="$5" sha="$6" ref="$7"
    local marker recorded current
    if [[ "$mode" == "d" ]]; then
        marker="$dest/SKILL.md"
    else
        marker="$dest"
    fi
    if [[ -e "$marker" ]]; then
        if ! vps_state_has pqc "$dest"; then
            echo "NOTE: leaving existing $dest" >&2
            return 0
        fi
        recorded="$(vps_state_sha pqc "$dest")"
        current="$(vps_sha256_file "$marker")"
        if [[ "$current" != "$recorded" || "$current" == "$sha" ]]; then
            if [[ "$current" != "$recorded" ]]; then
                echo "NOTE: leaving edited $dest" >&2
            fi
            return 0
        fi
    fi
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$dest" "$src" "$mode" "$name" "$sha" "$ref" >> "$manifest"
}

vps_install_pqc() {
    local home="$1" share root="" migrate_stage checklist_stage command_stage=""
    local manifest copy_sh copy_log dest src mode name sha ref fails=0 downloaded=0
    local dir kb_only=0 readiness_src=""
    local -a dirs=()
    if ! vps_pqc_enabled; then
        return 0
    fi
    if ! declare -F vps_harness_skill_dirs >/dev/null 2>&1 || ! declare -F vps_state_upsert >/dev/null 2>&1; then
        vps_agency_warn "pqc skill helpers are not loaded"
        return 1
    fi
    if [[ ! -d "$home" ]]; then
        vps_agency_warn "pqc home $home is missing"
        return 1
    fi
    while IFS= read -r dir; do
        [[ -n "$dir" ]] && dirs+=("$dir")
    done < <(vps_harness_skill_dirs "$home")
    if [[ "${INSTALL_TMUXAI:-0}" == "1" ]] && ! vps_tmuxai_skills_enabled "$home"; then
        kb_only=1
    fi
    if [[ ${#dirs[@]} -eq 0 && "${INSTALL_CLAUDE_CODE:-0}" != "1" && "$kb_only" == "0" ]]; then
        vps_agency_warn "post-quantum checklist selected but no harness is installed"
        return 1
    fi
    share="$(vps_pqc_share)"
    manifest="$(mktemp)"
    checklist_stage=""
    if readiness_src="$(vps_pqc_readiness_src)"; then
        vps_pqc_install_readiness_bin "$readiness_src" || fails=1
    else
        vps_agency_warn "pqc readiness report script was not found"
        fails=1
    fi
    migrate_stage=""
    if [[ -f "$share/pqc-checklist/SKILL.md" && -f "$share/pqc-checklist/PQR-CHECKLIST.md" ]]; then
        checklist_stage="$(mktemp -d)"
        cp -a "$share/pqc-checklist"/. "$checklist_stage"/
        if [[ -n "$readiness_src" ]]; then
            mkdir -p "$checklist_stage/scripts"
            cp "$readiness_src" "$checklist_stage/scripts/pqc-readiness.sh"
            chmod 755 "$checklist_stage/scripts/pqc-readiness.sh"
        fi
        vps_pqc_stamp_skill "$checklist_stage"
        chmod -R a+rX "$checklist_stage" 2>/dev/null || true
        sha="$(vps_sha256_file "$checklist_stage/SKILL.md")"
        for dir in "${dirs[@]}"; do
            vps_pqc_queue "$manifest" pqc-checklist "$dir/pqc-checklist" "$checklist_stage" d "$sha" vendored
        done
        if [[ "${INSTALL_TMUXAI:-0}" == "1" ]] && ! vps_tmuxai_skills_enabled "$home"; then
            vps_pqc_queue "$manifest" pqc-checklist \
                "$home/.config/tmuxai/kb/pqc/pqc-checklist.md" \
                "$checklist_stage/SKILL.md" f "$sha" vendored
            sha="$(vps_sha256_file "$checklist_stage/PQR-CHECKLIST.md")"
            vps_pqc_queue "$manifest" pqc-checklist-guide \
                "$home/.config/tmuxai/kb/pqc/PQR-CHECKLIST.md" \
                "$checklist_stage/PQR-CHECKLIST.md" f "$sha" vendored
        fi
    else
        vps_agency_warn "vendored PQR checklist is missing from $share"
        fails=1
    fi
    # The share tree is root:root mode 700. Stage the command beside the other
    # vendored files so the admin user can read it. The copy still runs as
    # that user, and the manifest still tracks the installed path.
    if [[ "${INSTALL_CLAUDE_CODE:-0}" == "1" && -f "$share/claude-command/pqc-checklist.md" ]]; then
        command_stage="$(mktemp -d)"
        cp "$share/claude-command/pqc-checklist.md" "$command_stage/pqc-checklist.md"
        chmod a+rX "$command_stage" "$command_stage/pqc-checklist.md"
        sha="$(vps_sha256_file "$command_stage/pqc-checklist.md")"
        vps_pqc_queue "$manifest" pqc-checklist-command \
            "$home/.claude/commands/pqc-checklist.md" \
            "$command_stage/pqc-checklist.md" f "$sha" vendored
    elif [[ "${INSTALL_CLAUDE_CODE:-0}" == "1" ]]; then
        vps_agency_warn "pqc-checklist Claude command is missing from $share"
        fails=1
    fi
    if [[ -z "${PQ_MIGRATE_SRC:-}" ]]; then
        downloaded=1
    fi
    if root="$(vps_pqc_fetch)"; then
        migrate_stage="$(mktemp -d)"
        if vps_pqc_stage_migrate "$root" "$migrate_stage"; then
            vps_pqc_stamp_skill "$migrate_stage"
            chmod -R a+rX "$migrate_stage" 2>/dev/null || true
            sha="$(vps_sha256_file "$migrate_stage/SKILL.md")"
            for dir in "${dirs[@]}"; do
                vps_pqc_queue "$manifest" pq-migrate "$dir/pq-migrate" "$migrate_stage" d "$sha" "$PQ_MIGRATE_REF"
            done
            if [[ "${INSTALL_TMUXAI:-0}" == "1" ]] && ! vps_tmuxai_skills_enabled "$home"; then
                vps_pqc_queue "$manifest" pq-migrate \
                    "$home/.config/tmuxai/kb/pqc/pq-migrate.md" \
                    "$migrate_stage/SKILL.md" f "$sha" "$PQ_MIGRATE_REF"
            fi
        else
            vps_agency_warn "pq-migrate files could not be staged"
            fails=1
            rm -rf "$migrate_stage"
            migrate_stage=""
        fi
    else
        fails=1
    fi
    if [[ "$downloaded" == "1" && -n "${root:-}" ]]; then
        rm -rf "$(dirname "$root")"
    fi
    if [[ ! -s "$manifest" ]]; then
        rm -f "$manifest"
        [[ -n "$checklist_stage" ]] && rm -rf "$checklist_stage"
        [[ -n "$command_stage" ]] && rm -rf "$command_stage"
        [[ -n "$migrate_stage" ]] && rm -rf "$migrate_stage"
        [[ "$fails" == "0" ]]
        return
    fi
    if declare -F vps_open_temp_for_user >/dev/null 2>&1; then
        [[ -n "$checklist_stage" ]] && vps_open_temp_for_user "$checklist_stage"
        [[ -n "$command_stage" ]] && vps_open_temp_for_user "$command_stage"
        [[ -n "$migrate_stage" ]] && vps_open_temp_for_user "$migrate_stage"
    fi
    copy_log="$(mktemp)"
    copy_sh="$(mktemp)"
    cat > "$copy_sh" <<'EOF'
cd "${HOME:?}" || exit 1
while IFS=$'\t' read -r dest src mode _name _sha _ref; do
    [[ -n "$dest" && -n "$src" ]] || continue
    case "$dest" in
        "$HOME"/*) ;;
        *) printf 'FAIL\t%s\n' "$dest"; continue ;;
    esac
    if [[ "$mode" == "d" ]]; then
        if rm -rf "$dest" && mkdir -p "$dest" && cp -a "$src"/. "$dest"/ \
            && find "$dest" -type d -exec chmod 755 {} + \
            && find "$dest" -type f -exec chmod 644 {} + \
            && { [[ ! -f "$dest/scripts/detect.sh" ]] || chmod 755 "$dest/scripts/detect.sh"; } \
            && { [[ ! -f "$dest/scripts/pqc-readiness.sh" ]] || chmod 755 "$dest/scripts/pqc-readiness.sh"; }; then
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
            vps_agency_warn "post-quantum checklist could not copy files as $VPS_USER"
            fails=1
        fi
    else
        if ! env HOME="$home" bash "$copy_sh" "$manifest" > "$copy_log"; then
            vps_agency_warn "post-quantum checklist could not copy files into $home"
            fails=1
        fi
    fi
    while IFS=$'\t' read -r dest src mode name sha ref; do
        [[ -n "$dest" && -n "$name" ]] || continue
        if awk -F '\t' -v dest="$dest" '$1=="OK" && $2==dest {found=1} END {exit !found}' "$copy_log"; then
            vps_state_upsert pqc "$name" "$dest" "$sha" "$ref"
            if [[ $EUID -eq 0 && -n "${VPS_USER:-}" ]] && id "$VPS_USER" >/dev/null 2>&1; then
                chown -R "$VPS_USER:$(id -gn "$VPS_USER")" "$dest" 2>/dev/null || true
            fi
        else
            vps_agency_warn "post-quantum checklist did not install $dest"
            fails=1
        fi
    done < "$manifest"
    rm -f "$manifest" "$copy_log" "$copy_sh"
    [[ -n "$checklist_stage" ]] && rm -rf "$checklist_stage"
    [[ -n "$command_stage" ]] && rm -rf "$command_stage"
    [[ -n "$migrate_stage" ]] && rm -rf "$migrate_stage"
    [[ "$fails" == "0" ]]
}
