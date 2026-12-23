#!/usr/bin/env bash
# Install the generic ICSDS context and generate per-harness adapters.
# Re-running with the same inputs does not rewrite unchanged files.
set -Eeuo pipefail

ENV_FILE="${ENV_FILE:-/etc/vps/bootstrap.env}"
icsds_saved=()
icsds_vals=()
for _name in INSTALL_ICSDS INSTALL_SKILLPACKS ICSDS_SCOPE ICSDS_SOURCE ICSDS_REPO ICSDS_REF \
    ICSDS_TOKEN_FILE ICSDS_PROJECT_SCAFFOLD_DIR ICSDS_TOKEN ICSDS_HOME_OVERRIDE \
    INSTALL_CLAUDE_CODE INSTALL_CODEX INSTALL_OPENCODE INSTALL_CRUSH_CLI \
    INSTALL_VIBECODE_CRUSH INSTALL_GEMINI_CLI INSTALL_TMUXAI VPS_USER \
    INSTALL_OMP INSTALL_PI INSTALL_PI_ROAM; do
    if [[ -n "${!_name+x}" ]]; then
        icsds_saved+=("$_name")
        icsds_vals+=("${!_name}")
    fi
done
if [[ -r "$ENV_FILE" ]]; then
    # shellcheck disable=SC1090
    source "$ENV_FILE"
fi
for _i in "${!icsds_saved[@]}"; do
    printf -v "${icsds_saved[$_i]}" '%s' "${icsds_vals[$_i]}"
done
unset _name _i

: "${VPS_USER:=maha}"
: "${ICSDS_ROOT:=/etc/vps/icsds}"
: "${ICSDS_SCOPE:=user}"
: "${ICSDS_SOURCE:=vendored}"
: "${ICSDS_REF:=master}"
: "${ICSDS_TOKEN_FILE:=/etc/vps/icsds.token}"
: "${INSTALL_ICSDS:=0}"
: "${INSTALL_SKILLPACKS:=}"

MARKER='<!-- vpssetup-icsds: managed; edit /etc/vps/icsds/AGENTS.md and run vps-icsds.sh -->'
BEGIN_MARK='<!-- BEGIN vpssetup-icsds -->'
END_MARK='<!-- END vpssetup-icsds -->'

share_dir() {
    if [[ -n "${ICSDS_SHARE:-}" ]]; then
        printf '%s\n' "$ICSDS_SHARE"
        return 0
    fi
    if [[ -d /usr/local/share/vpssetup/icsds ]]; then
        printf '%s\n' /usr/local/share/vpssetup/icsds
        return 0
    fi
    local beside
    beside="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/icsds"
    if [[ -d "$beside" ]]; then
        printf '%s\n' "$beside"
        return 0
    fi
    return 1
}

icsds_member_name_unsafe() {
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

icsds_link_escapes() {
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

icsds_tar_safe() {
    local tarfile="$1" name line type rest member target
    [[ -s "$tarfile" ]] || return 1
    while IFS= read -r name; do
        if icsds_member_name_unsafe "$name"; then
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
                if [[ "$target" == "$rest" ]] || icsds_link_escapes "$member" "$target"; then
                    echo "ERROR: unsafe archive symlink: $member -> $target" >&2
                    return 1
                fi
                ;;
        esac
    done < <(LC_ALL=C tar -tvzf "$tarfile")
    return 0
}

icsds_token() {
    if [[ -n "${ICSDS_TOKEN:-}" ]]; then
        printf '%s' "$ICSDS_TOKEN"
        return 0
    fi
    if [[ -f "$ICSDS_TOKEN_FILE" ]]; then
        local mode owner
        mode="$(stat -c %a "$ICSDS_TOKEN_FILE")"
        owner="$(stat -c %u "$ICSDS_TOKEN_FILE")"
        if [[ "$owner" != "0" || "$mode" != "600" ]]; then
            echo "ERROR: $ICSDS_TOKEN_FILE must be root-owned mode 600." >&2
            return 1
        fi
        tr -d '\n' < "$ICSDS_TOKEN_FILE"
        return 0
    fi
    return 0
}

icsds_fetch_repo() {
    local repo="$1" ref="$2" dest="$3" token hdr
    token="$(icsds_token || true)"
    hdr="$(mktemp)"
    chmod 600 "$hdr"
    if [[ -n "$token" ]]; then
        printf 'Authorization: Bearer %s\n' "$token" > "$hdr"
    fi
    printf 'Accept: application/vnd.github+json\n' >> "$hdr"
    # --location-trusted is intentionally not used, so the auth header is not
    # forwarded to a different host after a redirect. The token is only in the
    # mode-0600 header file, never on the curl argument list.
    if ! curl -fLsS --header "@${hdr}" \
        "https://api.github.com/repos/${repo}/tarball/${ref}" \
        -o "$dest" </dev/null; then
        rm -f "$hdr" "$dest"
        echo "WARN: could not download ${repo}@${ref}. The current ICSDS tree is unchanged." >&2
        return 1
    fi
    rm -f "$hdr"
    local bytes
    bytes="$(stat -c %s "$dest")"
    if (( bytes > 50000000 )); then
        rm -f "$dest"
        echo "WARN: ${repo}@${ref} is larger than 50MB. The current ICSDS tree is unchanged." >&2
        return 1
    fi
    icsds_tar_safe "$dest"
}

icsds_install_vendored() {
    local share
    share="$(share_dir)" || { echo "ERROR: vendored ICSDS tree was not found." >&2; return 1; }
    [[ -f "$share/AGENTS.md" && -d "$share/context" ]] || { echo "ERROR: ICSDS tree is incomplete." >&2; return 1; }
    mkdir -p "$ICSDS_ROOT"
    cp -a "$share/AGENTS.md" "$share/context" "$share/adapters" "$ICSDS_ROOT/"
    [[ -f "$share/LICENSE-NOTE.md" ]] && cp -a "$share/LICENSE-NOTE.md" "$ICSDS_ROOT/"
    printf 'vendored@%s\n' "${VPS_SETUP_REF:-local}" > "$ICSDS_ROOT/ICSDS_SOURCE"
    find "$ICSDS_ROOT" -type d -exec chmod 755 {} +
    find "$ICSDS_ROOT" -type f -exec chmod 644 {} +
}

icsds_install_repo() {
    local tmp top stage sha
    [[ -n "${ICSDS_REPO:-}" ]] || { echo "ERROR: ICSDS_REPO is empty." >&2; return 1; }
    tmp="$(mktemp -d)"
    if ! icsds_fetch_repo "$ICSDS_REPO" "${ICSDS_REF:-master}" "$tmp/src.tar.gz"; then
        rm -rf "$tmp"
        return 1
    fi
    if ! tar -xzf "$tmp/src.tar.gz" -C "$tmp"; then
        echo "WARN: ${ICSDS_REPO}@${ICSDS_REF} did not extract. The current ICSDS tree is unchanged." >&2
        rm -rf "$tmp"
        return 1
    fi
    top="$(find "$tmp" -mindepth 1 -maxdepth 1 -type d ! -name src.tar.gz -print -quit)"
    if [[ ! -f "$top/AGENTS.md" || ! -d "$top/context" ]]; then
        echo "WARN: ${ICSDS_REPO}@${ICSDS_REF} has no AGENTS.md or context/. The current ICSDS tree is unchanged." >&2
        rm -rf "$tmp"
        return 1
    fi
    stage="$(mktemp -d)"
    mkdir -p "$stage/root"
    cp -a "$top/AGENTS.md" "$top/context" "$stage/root/"
    [[ -d "$top/adapters" ]] && cp -a "$top/adapters" "$stage/root/"
    if [[ -d "$ICSDS_ROOT/skills" ]]; then
        cp -a "$ICSDS_ROOT/skills" "$stage/root/"
    fi
    if [[ -f "$ICSDS_ROOT/adapters.state" ]]; then
        cp -a "$ICSDS_ROOT/adapters.state" "$stage/root/"
    fi
    if [[ -f "$ICSDS_ROOT/ICSDS_SOURCE" ]]; then
        cp -a "$ICSDS_ROOT/ICSDS_SOURCE" "$stage/root/ICSDS_SOURCE.prev"
    fi
    sha="$(sha256sum "$tmp/src.tar.gz" | awk '{print $1}')"
    {
        printf '%s@%s\n' "$ICSDS_REPO" "$ICSDS_REF"
        printf '%s\n' "$sha"
    } > "$stage/root/ICSDS_SOURCE"
    if [[ -f "$ICSDS_ROOT/ICSDS_SOURCE" ]] && cmp -s "$stage/root/ICSDS_SOURCE" "$ICSDS_ROOT/ICSDS_SOURCE"; then
        rm -rf "$tmp" "$stage"
        echo "ICSDS private template unchanged (${ICSDS_REPO}@${ICSDS_REF})"
        return 0
    fi
    if [[ -d "$ICSDS_ROOT" ]]; then
        rm -rf "${ICSDS_ROOT}.prev"
        if ! mv "$ICSDS_ROOT" "${ICSDS_ROOT}.prev"; then
            echo "WARN: could not move the current ICSDS tree aside. It is unchanged." >&2
            rm -rf "$tmp" "$stage"
            return 1
        fi
    fi
    if ! mkdir -p "$(dirname "$ICSDS_ROOT")" || ! mv "$stage/root" "$ICSDS_ROOT"; then
        echo "WARN: could not install ${ICSDS_REPO}@${ICSDS_REF}. Restoring the previous tree." >&2
        if [[ -d "${ICSDS_ROOT}.prev" && ! -d "$ICSDS_ROOT" ]]; then
            mv "${ICSDS_ROOT}.prev" "$ICSDS_ROOT"
        fi
        rm -rf "$tmp" "$stage"
        return 1
    fi
    rm -rf "$tmp" "$stage"
}

icsds_homes() {
    if [[ -n "${ICSDS_HOME_OVERRIDE:-}" ]]; then
        printf '%s\n' "$ICSDS_HOME_OVERRIDE"
        if [[ "$ICSDS_SCOPE" == "user+root" && -n "${ICSDS_ROOT_HOME_OVERRIDE:-}" ]]; then
            printf '%s\n' "$ICSDS_ROOT_HOME_OVERRIDE"
        fi
        return 0
    fi
    getent passwd "$VPS_USER" | cut -d: -f6
    if [[ "$ICSDS_SCOPE" == "user+root" ]]; then
        printf '%s\n' /root
    fi
}

icsds_body_for() {
    local harness="$1"
    case "$harness" in
        claude)
            printf '%s\n' "$MARKER" "@/etc/vps/icsds/AGENTS.md" "" "## Claude Code bindings" "Follow the canonical guide. Do not copy a second policy here."
            ;;
        gemini)
            printf '%s\n' "$MARKER" "@/etc/vps/icsds/AGENTS.md" "" "## Gemini CLI bindings" "Import the canonical guide."
            ;;
        *)
            printf '%s\n' "$MARKER" ""
            cat "$ICSDS_ROOT/AGENTS.md"
            ;;
    esac
}

icsds_dest_for() {
    local home="$1" harness="$2"
    case "$harness" in
        claude) printf '%s\n' "$home/.claude/CLAUDE.md" ;;
        codex)
            if [[ -f "$home/.codex/AGENTS.override.md" ]]; then
                echo "WARN: Codex AGENTS.override.md exists; the ICSDS block is written there." >&2
                printf '%s\n' "$home/.codex/AGENTS.override.md"
            else
                printf '%s\n' "$home/.codex/AGENTS.md"
            fi
            ;;
        opencode) printf '%s\n' "$home/.config/opencode/AGENTS.md" ;;
        crush) printf '%s\n' "$home/.config/crush/CRUSH.md" ;;
        gemini) printf '%s\n' "$home/.gemini/GEMINI.md" ;;
        tmuxai) printf '%s\n' "$home/.config/tmuxai/kb/icsds.md" ;;
    esac
}

icsds_chosen_harnesses() {
    [[ "${INSTALL_CLAUDE_CODE:-0}" == 1 ]] && printf '%s\n' claude
    [[ "${INSTALL_CODEX:-0}" == 1 ]] && printf '%s\n' codex
    [[ "${INSTALL_OPENCODE:-0}" == 1 ]] && printf '%s\n' opencode
    if [[ "${INSTALL_CRUSH_CLI:-0}" == 1 || "${INSTALL_VIBECODE_CRUSH:-0}" == 1 ]]; then
        printf '%s\n' crush
    fi
    [[ "${INSTALL_GEMINI_CLI:-0}" == 1 ]] && printf '%s\n' gemini
    [[ "${INSTALL_TMUXAI:-0}" == 1 ]] && printf '%s\n' tmuxai
}

icsds_prepare_dir() {
    local dir="$1" home="$2" owner group p
    if [[ "$home" == /root ]]; then
        owner=root
        group=root
    elif id "$VPS_USER" >/dev/null 2>&1; then
        owner="$VPS_USER"
        group="$(id -gn "$VPS_USER")"
    else
        mkdir -p "$dir"
        chmod 755 "$dir" 2>/dev/null || true
        return 0
    fi
    if ! install -d -m 755 -o "$owner" -g "$group" "$dir" 2>/dev/null; then
        mkdir -p "$dir"
        chmod 755 "$dir" 2>/dev/null || true
        return 0
    fi
    p="$dir"
    while [[ "$p" == "$home/"* ]]; do
        chown "$owner:$group" "$p" 2>/dev/null || true
        chmod 755 "$p" 2>/dev/null || true
        p="$(dirname "$p")"
    done
}

# Managed lines from this installer, including the older marker that did not
# mention vps-icsds.sh. User notes are everything else.
icsds_line_is_managed() {
    local line="$1"
    [[ "$line" == "<!-- vpssetup-icsds:"* ]] && return 0
    case "$line" in
        "$BEGIN_MARK"|"$END_MARK") return 0 ;;
        "@/etc/vps/icsds/AGENTS.md") return 0 ;;
        "## Claude Code bindings"|"## Gemini CLI bindings") return 0 ;;
        "Follow the canonical guide. Do not copy a second policy here.") return 0 ;;
        "Import the canonical guide.") return 0 ;;
    esac
    return 1
}

# Lines the operator added around an old fully managed file.
icsds_user_text() {
    local file="$1" line seen=0
    [[ -f "$file" ]] || return 0
    while IFS= read -r line || [[ -n "$line" ]]; do
        if icsds_line_is_managed "$line"; then
            continue
        fi
        if [[ -z "$line" && "$seen" == 0 ]]; then
            continue
        fi
        seen=1
        printf '%s\n' "$line"
    done < "$file"
}

icsds_own_user_file() {
    local dest="$1" home="$2" owner group
    if [[ "$home" == /root ]]; then
        owner=root
        group=root
    elif id "$VPS_USER" >/dev/null 2>&1; then
        owner="$VPS_USER"
        group="$(id -gn "$VPS_USER")"
    else
        chmod 600 "$dest" 2>/dev/null || true
        return 0
    fi
    chown "$owner:$group" "$dest" 2>/dev/null || true
    chmod 600 "$dest" 2>/dev/null || true
}

icsds_write_file() {
    local dest="$1" home="$2"
    local dir tmp sha owner group claude_migrated=0 kept
    dir="$(dirname "$dest")"
    icsds_prepare_dir "$dir" "$home"
    tmp="$(mktemp)"
    cat > "$tmp"
    if [[ "$(basename "$dest")" == "CLAUDE.md" ]]; then
        if [[ ! -f "$dest" || "$(head -n 1 "$dest")" == "$MARKER" || "$(head -n 1 "$dest")" == "<!-- vpssetup-icsds:"* ]]; then
            kept="$(icsds_user_text "$dest")"
            {
                if [[ -n "$kept" ]]; then
                    printf '%s\n\n' "$kept"
                fi
                printf '%s\n' "$BEGIN_MARK"
                cat "$tmp"
                printf '%s\n' "$END_MARK"
            } > "${tmp}.block"
            mv "${tmp}.block" "$tmp"
            claude_migrated=1
        fi
    fi
    sha="$(sha256sum "$tmp" | awk '{print $1}')"
    if [[ -f "$dest" ]]; then
        local first
        first="$(head -n 1 "$dest")"
        if [[ "$first" == "$MARKER" && "$claude_migrated" != 1 ]]; then
            local recorded=""
            if [[ -f "$ICSDS_ROOT/adapters.state" ]]; then
                recorded="$(awk -F '\t' -v d="$dest" '$1==d {print $2; exit}' "$ICSDS_ROOT/adapters.state")"
            fi
            local current
            current="$(sha256sum "$dest" | awk '{print $1}')"
            if [[ -n "$recorded" && "$current" != "$recorded" ]]; then
                cp -f "$tmp" "${dest}.icsds-new"
                rm -f "$tmp"
                echo "WARN: $dest was edited; left in place and wrote ${dest}.icsds-new" >&2
                return 0
            fi
            if cmp -s "$tmp" "$dest"; then
                rm -f "$tmp"
                return 0
            fi
        elif [[ "$claude_migrated" == 1 ]]; then
            if cmp -s "$tmp" "$dest"; then
                rm -f "$tmp"
                return 0
            fi
        elif grep -qF "$BEGIN_MARK" "$dest"; then
            local merged
            merged="$(mktemp)"
            awk -v begin="$BEGIN_MARK" -v end="$END_MARK" -v repl="$tmp" '
                $0==begin {print; system("cat \"" repl "\""); skip=1; next}
                $0==end {skip=0}
                skip {next}
                {print}
            ' "$dest" > "$merged"
            if cmp -s "$merged" "$dest"; then
                rm -f "$tmp" "$merged"
                return 0
            fi
            mv "$merged" "$tmp"
        else
            {
                cat "$dest"
                printf '\n%s\n' "$BEGIN_MARK"
                cat "$tmp"
                printf '%s\n' "$END_MARK"
            } > "${tmp}.append"
            mv "${tmp}.append" "$tmp"
            sha="$(sha256sum "$tmp" | awk '{print $1}')"
        fi
    fi
    if [[ -f "$dest" ]] && cmp -s "$tmp" "$dest"; then
        rm -f "$tmp"
        return 0
    fi
    mv "$tmp" "$dest"
    if [[ "$home" == /root ]]; then
        owner=root; group=root
    elif id "$VPS_USER" >/dev/null 2>&1; then
        owner="$VPS_USER"
        group="$(id -gn "$VPS_USER")"
    else
        owner=""
        group=""
    fi
    if [[ -n "$owner" ]]; then
        chown "$owner:$group" "$dest" 2>/dev/null || true
    fi
    icsds_own_user_file "$dest" "$home"
    local state_tmp
    state_tmp="$(mktemp)"
    if [[ -f "$ICSDS_ROOT/adapters.state" ]]; then
        awk -F '\t' -v d="$dest" '$1!=d' "$ICSDS_ROOT/adapters.state" > "$state_tmp" || true
    fi
    printf '%s\t%s\n' "$dest" "$sha" >> "$state_tmp"
    mv "$state_tmp" "$ICSDS_ROOT/adapters.state"
}

# A previous run may have left CLAUDE.md.icsds-new beside a file that now has
# the managed block. Keep lines that are not already in CLAUDE.md, then remove
# the sidecar.
icsds_absorb_claude_sidecar() {
    local dest="$1" home="$2" side extra line merged
    side="${dest}.icsds-new"
    [[ -f "$side" && -f "$dest" ]] || return 0
    grep -qF "$BEGIN_MARK" "$dest" || return 0
    extra="$(mktemp)"
    while IFS= read -r line || [[ -n "$line" ]]; do
        if icsds_line_is_managed "$line" || [[ -z "$line" ]]; then
            continue
        fi
        grep -qxF "$line" "$dest" && continue
        printf '%s\n' "$line" >> "$extra"
    done < "$side"
    if [[ -s "$extra" ]]; then
        merged="$(mktemp)"
        cat "$extra" "$dest" > "$merged"
        mv "$merged" "$dest"
        icsds_own_user_file "$dest" "$home"
    fi
    rm -f "$extra" "$side"
}

icsds_generate() {
    local home harness dest
    local -a harnesses=()
    while IFS= read -r harness; do
        [[ -n "$harness" ]] && harnesses+=("$harness")
    done < <(icsds_chosen_harnesses)
    if [[ "${#harnesses[@]}" -eq 0 ]]; then
        harnesses=(claude codex opencode crush gemini tmuxai)
    fi
    while IFS= read -r home; do
        [[ -n "$home" ]] || continue
        if [[ -f "${VPS_LIB_DIR:-/usr/local/lib/vpssetup}/vps-thirdparty-skills.sh" ]]; then
            # shellcheck disable=SC1091
            source "${VPS_LIB_DIR:-/usr/local/lib/vpssetup}/vps-thirdparty-skills.sh"
            vps_repair_user_harness_dirs "$home"
        elif [[ -f "$(dirname "${BASH_SOURCE[0]}")/lib/vps-thirdparty-skills.sh" ]]; then
            # shellcheck disable=SC1091
            source "$(dirname "${BASH_SOURCE[0]}")/lib/vps-thirdparty-skills.sh"
            vps_repair_user_harness_dirs "$home"
        fi
        icsds_prepare_dir "$home/.config" "$home"
        if [[ ! -e "$home/.config/icsds" ]]; then
            ln -s "$ICSDS_ROOT" "$home/.config/icsds"
            if [[ "$home" == /root ]]; then
                chown -h root:root "$home/.config/icsds" 2>/dev/null || true
            elif id "$VPS_USER" >/dev/null 2>&1; then
                chown -h "$VPS_USER:$(id -gn "$VPS_USER")" "$home/.config/icsds" 2>/dev/null || true
            fi
        elif [[ ! -L "$home/.config/icsds" ]]; then
            echo "WARN: $home/.config/icsds exists and is not a symlink. Left unchanged." >&2
        fi
        for harness in "${harnesses[@]}"; do
            dest="$(icsds_dest_for "$home" "$harness")"
            icsds_body_for "$harness" | icsds_write_file "$dest" "$home"
            if [[ "$harness" == claude ]]; then
                icsds_absorb_claude_sidecar "$dest" "$home"
            fi
        done
    done < <(icsds_homes)
}

icsds_remove() {
    local home dest
    while IFS= read -r home; do
        [[ -n "$home" ]] || continue
        while IFS= read -r dest; do
            [[ -f "$dest" ]] || continue
            if [[ "$(head -n 1 "$dest")" == "$MARKER" ]]; then
                rm -f "$dest"
            elif grep -qF "$BEGIN_MARK" "$dest"; then
                local tmp
                tmp="$(mktemp)"
                awk -v begin="$BEGIN_MARK" -v end="$END_MARK" '
                    $0==begin {skip=1; next}
                    $0==end {skip=0; next}
                    skip {next}
                    {print}
                ' "$dest" > "$tmp"
                mv "$tmp" "$dest"
            fi
        done < <(printf '%s\n' \
            "$home/.claude/CLAUDE.md" \
            "$home/.codex/AGENTS.md" \
            "$home/.codex/AGENTS.override.md" \
            "$home/.config/opencode/AGENTS.md" \
            "$home/.config/crush/CRUSH.md" \
            "$home/.gemini/GEMINI.md" \
            "$home/.config/tmuxai/kb/icsds.md")
        [[ -L "$home/.config/icsds" ]] && rm -f "$home/.config/icsds"
    done < <(icsds_homes)
    if [[ "${1:-}" == "--purge" ]]; then
        rm -rf "$ICSDS_ROOT"
    fi
}

icsds_main() {
    [[ ${EUID:-$(id -u)} -eq 0 ]] || { echo "Must run as root" >&2; return 1; }
    if [[ "${1:-}" == "--remove" ]]; then
        icsds_remove "${2:-}"
        return 0
    fi
    if [[ "${ICSDS_SOURCE}" == "repo" || -n "${ICSDS_REPO:-}" ]]; then
        if ! icsds_install_repo; then
            install -d -m 755 /var/lib/vps
            printf 'private template %s@%s failed\n' "${ICSDS_REPO:-}" "${ICSDS_REF:-master}" \
                > /var/lib/vps/icsds-fetch.warn
            chmod 644 /var/lib/vps/icsds-fetch.warn
            echo "WARN: private ICSDS template was not installed. The overall install continues." >&2
        else
            rm -f /var/lib/vps/icsds-fetch.warn
        fi
    else
        icsds_install_vendored
        rm -f /var/lib/vps/icsds-fetch.warn
    fi
    if [[ -s "$ICSDS_ROOT/AGENTS.md" ]]; then
        icsds_generate
    else
        echo "WARN: ICSDS tree is not available; adapters were not generated." >&2
    fi
    echo "ICSDS context: $ICSDS_ROOT"
    return 0
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    icsds_main "$@"
fi
