#!/usr/bin/env bash
# Third-party skillpacks: mattpocock/skills, affaan-m/ecc, and
# msitarzewski/agency-agents. Sourced by vps-skillpacks.sh and by tests.
# Network calls are skipped when MATTPOCOCK_SRC, ECC_SRC, or
# AGENCY_AGENTS_SRC points at a local tree.

MATTPOCOCK_SKILLS_REF="${MATTPOCOCK_SKILLS_REF:-v1.3.2}"
MATTPOCOCK_SKILLS_COMMIT="${MATTPOCOCK_SKILLS_COMMIT:-d1478fcb140db0b93c0c8df17bcfd311844749d0}"
ECC_REF="${ECC_REF:-v2.2.3}"
ECC_COMMIT="${ECC_COMMIT:-c05b2d6614f62f6db0047669aa4eefb223d478f9}"
# No GitHub release or tag. Pin is main at 2026-12-03 (merge of PR 1345).
AGENCY_AGENTS_REF="${AGENCY_AGENTS_REF:-dca2ec4dfad654e7e0b355786aa79566ecdeb7d1}"
AGENCY_AGENTS_COMMIT="${AGENCY_AGENTS_COMMIT:-dca2ec4dfad654e7e0b355786aa79566ecdeb7d1}"
# No GitHub release or tag. Pin is main at 2026-12-14.
WSHOBSON_AGENTS_REF="${WSHOBSON_AGENTS_REF:-ec7a90c03fcb6a453bf79e14de611b23d04c1c53}"
WSHOBSON_AGENTS_COMMIT="${WSHOBSON_AGENTS_COMMIT:-ec7a90c03fcb6a453bf79e14de611b23d04c1c53}"
# starter is the README quick-start set. all installs every local plugin.
WSHOBSON_PLUGINS="${WSHOBSON_PLUGINS:-starter}"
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

# mktemp -d is mode 700. The admin user copies out of these trees, so the
# directory and every parent short of /tmp must be traversable.
vps_open_temp_for_user() {
    local path="$1" dir
    [[ -n "$path" && -e "$path" ]] || return 0
    chmod -R a+rX "$path" 2>/dev/null || true
    if [[ -d "$path" ]]; then
        dir="$path"
    else
        dir="$(dirname "$path")"
    fi
    while [[ -n "$dir" && "$dir" != "/" && "$dir" != "/tmp" && "$dir" != "/var/tmp" ]]; do
        chmod a+rx "$dir" 2>/dev/null || true
        dir="$(dirname "$dir")"
    done
}

vps_state_remove() {
    local pack="$1" dest="$2" tmp
    [[ -f "$VPS_SKILLPACK_STATE" ]] || return 0
    tmp="$(mktemp)"
    awk -F '\t' -v pack="$pack" -v dest="$dest" '!($1==pack && $3==dest)' "$VPS_SKILLPACK_STATE" > "$tmp" || true
    cat "$tmp" > "$VPS_SKILLPACK_STATE"
    rm -f "$tmp"
}

# Delete a manifest dest only when its content still matches the recorded
# checksum. An edited file stays, and the row is dropped either way.
vps_remove_owned_dest() {
    local pack="$1" dest="$2" recorded current marker="$2"
    vps_state_has "$pack" "$dest" || return 0
    recorded="$(vps_state_sha "$pack" "$dest")"
    if [[ -d "$dest" && ! -L "$dest" && -f "$dest/SKILL.md" ]]; then
        marker="$dest/SKILL.md"
    fi
    if [[ -f "$marker" && -n "$recorded" ]]; then
        current="$(vps_sha256_file "$marker")"
        if [[ "$current" == "$recorded" ]]; then
            if [[ -d "$dest" && ! -L "$dest" ]]; then
                rm -rf "$dest"
            else
                rm -f "$dest"
            fi
        else
            echo "NOTE: leaving edited $dest after it was deselected" >&2
        fi
    elif [[ ! -e "$dest" ]]; then
        :
    fi
    vps_state_remove "$pack" "$dest"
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
        "$home/.claude/agents" \
        "$home/.claude/commands" \
        "$home/.agents" \
        "$home/.agents/skills" \
        "$home/.codex" \
        "$home/.codex/agents" \
        "$home/.gemini" \
        "$home/.gemini/agents" \
        "$home/.config" \
        "$home/.config/opencode" \
        "$home/.config/opencode/skills" \
        "$home/.config/opencode/agents" \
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

vps_agency_warn() {
    if declare -F vps_skillpack_warn >/dev/null 2>&1; then
        vps_skillpack_warn "$*"
    else
        echo "WARN: $*" >&2
    fi
}

# On when the menu flag is set or INSTALL_SKILLPACKS lists agency-agents.
vps_agency_enabled() {
    [[ "${SKILLPACK_AGENCY:-0}" == "1" ]] && return 0
    case " ${INSTALL_SKILLPACKS:-} " in
        *" agency-agents "*) return 0 ;;
    esac
    return 1
}

# Divisions scripts/convert.sh reads. strategy/ and examples/ are playbooks, not agents.
vps_agency_divisions() {
    printf '%s\n' \
        academic design engineering finance game-development gis healthcare \
        marketing paid-media product project-management research sales \
        security spatial-computing specialized support testing
}

# kind<TAB>name<TAB>source  for every agent. Converted files land in $stage.
# Claude Code keeps the source markdown. Codex, Gemini, and OpenCode follow
# the field layout of scripts/convert.sh. Crush and tmuxai reuse the source
# markdown because those harnesses have no Agency agent target.
vps_agency_convert() {
    local root="$1" stage="$2" list div
    list="$(mktemp)"
    for div in $(vps_agency_divisions); do
        [[ -d "$root/$div" ]] || continue
        find "$root/$div" -maxdepth 1 -type f -name '*.md' -print >> "$list"
    done
    if [[ ! -s "$list" ]]; then
        vps_agency_warn "agency-agents tree has no division agent files"
        rm -f "$list"
        return 1
    fi
    if ! command -v python3 >/dev/null 2>&1; then
        vps_agency_warn "python3 is required to convert agency-agents"
        rm -f "$list"
        return 1
    fi
    python3 - "$stage" "$list" <<'PY'
import json, os, re, sys

stage, list_path = sys.argv[1], sys.argv[2]
os.makedirs(stage, exist_ok=True)

COLORS = {
    "cyan": "#00FFFF", "blue": "#3498DB", "green": "#2ECC71", "red": "#E74C3C",
    "purple": "#9B59B6", "orange": "#F39C12", "teal": "#008080", "indigo": "#6366F1",
    "pink": "#E84393", "gold": "#EAB308", "amber": "#F59E0B", "neon-green": "#10B981",
    "neon-cyan": "#06B6D4", "metallic-blue": "#3B82F6", "yellow": "#EAB308",
    "violet": "#8B5CF6", "rose": "#F43F5E", "lime": "#84CC16", "gray": "#6B7280",
    "fuchsia": "#D946EF", "slate": "#64748B", "navy": "#000080",
}

def slugify(name):
    return re.sub(r"-+", "-", re.sub(r"[^a-z0-9]+", "-", name.lower())).strip("-")

def field(text, key):
    if not text.startswith("---"):
        return ""
    lines = text.splitlines()
    found = False
    val = ""
    for line in lines[1:]:
        if line.strip() == "---":
            break
        if not found and line.startswith(key + ": "):
            val = line[len(key) + 2:]
            found = True
            continue
        if found and line[:1] in (" ", "\t") and line.strip():
            val += " " + line.strip()
            continue
        if found:
            break
    val = val.strip()
    if len(val) >= 2 and val[0] == val[-1] and val[0] in "\"'":
        val = val[1:-1]
    return val

def body(text):
    lines = text.splitlines(keepends=True)
    if not lines or not lines[0].startswith("---"):
        return text
    for i, line in enumerate(lines[1:], 1):
        if line.strip() == "---":
            return "".join(lines[i + 1:]).lstrip("\n")
    return text

def yaml_quote(value):
    return "'" + value.replace("'", "''") + "'"

def color_of(raw):
    c = raw.strip().lower()
    mapped = COLORS.get(c, c)
    if re.fullmatch(r"#[0-9a-fA-F]{6}", mapped):
        return "#" + mapped[1:].upper()
    if re.fullmatch(r"[0-9a-fA-F]{6}", mapped):
        return "#" + mapped.upper()
    return "#6B7280"

def ok_name(name):
    return re.fullmatch(r"[a-z0-9][a-z0-9-]{0,63}", name) and name != "synced"

# Claude Code rejects emoji and vibe. A dropped key can continue on the next
# indented line, so that line has to go with the key or the fence no longer parses.
def strip_dropped_keys(text):
    if not text.startswith("---"):
        return text
    lines = text.splitlines(keepends=True)
    out = []
    fence = 0
    skipping = False
    for line in lines:
        body = line[:-1] if line.endswith("\n") else line
        if body.endswith("\r"):
            body = body[:-1]
        if fence < 2 and body.strip() == "---":
            fence += 1
            skipping = False
            out.append(body + "\n")
            continue
        if fence == 1:
            if skipping:
                if body[:1] in (" ", "\t") or body.strip() == "":
                    continue
                skipping = False
            if body[:1] not in (" ", "\t") and ":" in body:
                key = body.split(":", 1)[0].strip().lower()
                if key in ("emoji", "vibe"):
                    skipping = True
                    continue
        out.append(body + "\n")
    return "".join(out)

index = []
seen = set()
with open(list_path, encoding="utf-8") as handle:
    paths = [line.strip() for line in handle if line.strip()]
for path in sorted(paths):
    text = open(path, encoding="utf-8", errors="replace").read()
    if not text.startswith("---"):
        continue
    stem = os.path.splitext(os.path.basename(path))[0]
    name = field(text, "name") or stem
    slug = slugify(name) or stem
    if not ok_name(stem) or not ok_name(slug) or slug in seen:
        print(f"WARN: skipping agency agent {path}", file=sys.stderr)
        continue
    seen.add(slug)
    description = field(text, "description")
    agent_body = body(text)
    codex = os.path.join(stage, "codex", slug + ".toml")
    gemini = os.path.join(stage, "gemini", slug + ".md")
    opencode = os.path.join(stage, "opencode", slug + ".md")
    os.makedirs(os.path.dirname(codex), exist_ok=True)
    os.makedirs(os.path.dirname(gemini), exist_ok=True)
    os.makedirs(os.path.dirname(opencode), exist_ok=True)
    with open(codex, "w", encoding="utf-8") as out:
        out.write(
            "name = " + json.dumps("agency-" + slug, ensure_ascii=False) + "\n"
            "description = " + json.dumps(description, ensure_ascii=False) + "\n"
            "developer_instructions = " + json.dumps(agent_body, ensure_ascii=False) + "\n"
        )
    with open(gemini, "w", encoding="utf-8") as out:
        out.write(
            "---\n"
            "name: " + yaml_quote("agency-" + slug) + "\n"
            "description: " + yaml_quote(description) + "\n"
            "---\n" + agent_body
        )
        if not agent_body.endswith("\n"):
            out.write("\n")
    with open(opencode, "w", encoding="utf-8") as out:
        out.write(
            "---\n"
            "name: " + yaml_quote("agency-" + slug) + "\n"
            "description: " + yaml_quote(description) + "\n"
            "mode: subagent\n"
            "color: '" + color_of(field(text, "color")) + "'\n"
            "---\n" + agent_body
        )
        if not agent_body.endswith("\n"):
            out.write("\n")
    claude_out = os.path.join(stage, "claude", stem + ".md")
    os.makedirs(os.path.dirname(claude_out), exist_ok=True)
    claude_text = strip_dropped_keys(text)
    if claude_text.startswith("---"):
        lines = claude_text.splitlines(keepends=True)
        rewritten = []
        fence = 0
        replaced = False
        for line in lines:
            if fence < 2 and line.strip() == "---":
                fence += 1
                rewritten.append(line if line.endswith("\n") else line + "\n")
                continue
            if fence == 1 and not replaced and line.startswith("name:"):
                rewritten.append("name: " + yaml_quote("agency-" + stem) + "\n")
                replaced = True
                continue
            rewritten.append(line)
        claude_text = "".join(rewritten)
    with open(claude_out, "w", encoding="utf-8") as out:
        out.write(claude_text)
    plain = os.path.join(stage, "plain", stem + ".md")
    os.makedirs(os.path.dirname(plain), exist_ok=True)
    with open(plain, "w", encoding="utf-8") as out:
        out.write(claude_text)
    index.append(("claude", stem, claude_out))
    index.append(("codex", slug, codex))
    index.append(("gemini", slug, gemini))
    index.append(("opencode", slug, opencode))
    index.append(("skill", slug, plain))
    index.append(("kb", slug, plain))

with open(os.path.join(stage, "index.tsv"), "w", encoding="utf-8") as out:
    for kind, name, src in index:
        out.write(f"{kind}\t{name}\t{src}\n")
print(f"NOTE: converted {len(seen)} agency agents", file=sys.stderr)
PY
    local rc=$?
    rm -f "$list"
    return "$rc"
}

# Destination for one converted kind. Empty when that harness is not selected.
# Shared directories get an agency- prefix so this pack does not replace
# mattpocock, ECC, or wshobson files that use the same stem. The tmuxai
# knowledge-base directory is already named agency-agents.
vps_agency_dest() {
    local home="$1" kind="$2" name="$3" id="agency-${name}"
    case "$kind" in
        claude)
            [[ "${INSTALL_CLAUDE_CODE:-0}" == "1" ]] || return 0
            printf '%s\n' "$home/.claude/agents/${id}.md"
            ;;
        codex)
            [[ "${INSTALL_CODEX:-0}" == "1" ]] || return 0
            printf '%s\n' "$home/.codex/agents/${id}.toml"
            ;;
        gemini)
            [[ "${INSTALL_GEMINI_CLI:-0}" == "1" ]] || return 0
            printf '%s\n' "$home/.gemini/agents/${id}.md"
            ;;
        opencode)
            [[ "${INSTALL_OPENCODE:-0}" == "1" ]] || return 0
            printf '%s\n' "$home/.config/opencode/agents/${id}.md"
            ;;
        skill)
            if [[ "${INSTALL_CRUSH_CLI:-0}" == "1" || "${INSTALL_VIBECODE_CRUSH:-0}" == "1" ]]; then
                printf '%s\n' "$home/.config/crush/skills/${id}/SKILL.md"
            fi
            ;;
        kb)
            [[ "${INSTALL_TMUXAI:-0}" == "1" ]] || return 0
            printf '%s\n' "$home/.config/tmuxai/kb/agency-agents/${name}.md"
            ;;
    esac
}

# Copy the converted pack into the admin home. A file the user already has,
# or has edited since we installed it, is left alone. Failures are warnings.
vps_install_agency_tree() {
    local root="$1" home="$2" ref="${3:-$AGENCY_AGENTS_REF}"
    local stage kind name src dest sha recorded current manifest copy_log copy_sh fails=0
    local -a pending_dest=() pending_name=() pending_sha=()
    if [[ ! -d "$home" ]]; then
        vps_agency_warn "agency-agents home $home is missing"
        return 1
    fi
    stage="$(mktemp -d)"
    if ! vps_agency_convert "$root" "$stage"; then
        vps_agency_warn "agency-agents conversion failed"
        rm -rf "$stage"
        return 1
    fi
    vps_open_temp_for_user "$root"
    vps_open_temp_for_user "$stage"
    manifest="$(mktemp)"
    while IFS=$'\t' read -r kind name src; do
        [[ -n "$kind" && -n "$name" && -n "$src" ]] || continue
        vps_skill_name_ok "$name" || continue
        dest="$(vps_agency_dest "$home" "$kind" "$name")"
        [[ -n "$dest" ]] || continue
        [[ -f "$src" ]] || continue
        sha="$(vps_sha256_file "$src")"
        if [[ -e "$dest" ]]; then
            if ! vps_state_has agency-agents "$dest"; then
                echo "NOTE: leaving existing $dest" >&2
                continue
            fi
            recorded="$(vps_state_sha agency-agents "$dest")"
            current="$(vps_sha256_file "$dest")"
            if [[ "$current" != "$recorded" ]]; then
                echo "NOTE: leaving edited $dest" >&2
                continue
            fi
            if [[ "$current" == "$sha" ]]; then
                continue
            fi
        fi
        printf '%s\t%s\n' "$dest" "$src" >> "$manifest"
        pending_dest+=("$dest")
        pending_name+=("$name")
        pending_sha+=("$sha")
    done < "$stage/index.tsv"
    if [[ ! -s "$manifest" && ${#pending_dest[@]} -eq 0 ]]; then
        local any=0
        for kind in claude codex gemini opencode skill kb; do
            dest="$(vps_agency_dest "$home" "$kind" "placeholder")"
            [[ -n "$dest" ]] && any=1
        done
        if [[ "$any" == "0" ]]; then
            vps_agency_warn "agency-agents selected but no harness is installed"
            fails=1
        fi
        rm -rf "$stage"
        rm -f "$manifest"
        [[ "$fails" == "0" ]]
        return
    fi
    copy_log="$(mktemp)"
    copy_sh="$(mktemp)"
    cat > "$copy_sh" <<'EOF'
cd "${HOME:?}" || exit 1
while IFS=$'\t' read -r dest src; do
    [[ -n "$dest" && -n "$src" ]] || continue
    if mkdir -p "$(dirname "$dest")" && cp "$src" "$dest" && chmod 644 "$dest"; then
        printf 'OK\t%s\n' "$dest"
    else
        printf 'FAIL\t%s\n' "$dest"
    fi
done < "$1"
EOF
    chmod a+r "$manifest" "$copy_sh"
    if [[ $EUID -eq 0 && -n "${VPS_USER:-}" ]] && id "$VPS_USER" >/dev/null 2>&1; then
        if ! sudo -Hu "$VPS_USER" env HOME="$home" bash "$copy_sh" "$manifest" > "$copy_log"; then
            vps_agency_warn "agency-agents could not copy files as $VPS_USER"
            fails=1
        fi
    else
        if ! env HOME="$home" bash "$copy_sh" "$manifest" > "$copy_log"; then
            vps_agency_warn "agency-agents could not copy files into $home"
            fails=1
        fi
    fi
    local i
    for i in "${!pending_dest[@]}"; do
        dest="${pending_dest[$i]}"
        if awk -F '\t' -v dest="$dest" '$1=="OK" && $2==dest {found=1} END {exit !found}' "$copy_log"; then
            vps_state_upsert agency-agents "${pending_name[$i]}" "$dest" "${pending_sha[$i]}" "$ref"
            if [[ $EUID -eq 0 && -n "${VPS_USER:-}" ]] && id "$VPS_USER" >/dev/null 2>&1; then
                chown "$VPS_USER:$(id -gn "$VPS_USER")" "$dest" 2>/dev/null || true
            fi
        else
            vps_agency_warn "agency-agents did not install $dest"
            fails=1
        fi
    done
    rm -rf "$stage"
    rm -f "$manifest" "$copy_log" "$copy_sh"
    if [[ "$fails" != "0" ]]; then
        return 1
    fi
    return 0
}

# On when the menu flag is set or INSTALL_SKILLPACKS lists wshobson.
vps_wshobson_enabled() {
    [[ "${SKILLPACK_WSHOBSON:-0}" == "1" ]] && return 0
    case " ${INSTALL_SKILLPACKS:-} " in
        *" wshobson "*) return 0 ;;
    esac
    return 1
}

# README quick start. The full catalog is WSHOBSON_PLUGINS=all.
vps_wshobson_starter_plugins() {
    printf '%s\n' python-development javascript-typescript developer-essentials security-scanning
}

# Print plugin directory names to install. Unknown names are warnings.
vps_wshobson_plugins() {
    local root="$1" choice="${WSHOBSON_PLUGINS:-starter}" plugin name
    local -a wanted=()
    if [[ "$choice" == "all" ]]; then
        find "$root/plugins" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' 2>/dev/null | sort
        return 0
    fi
    if [[ "$choice" == "starter" ]]; then
        while IFS= read -r plugin; do
            wanted+=("$plugin")
        done < <(vps_wshobson_starter_plugins)
    else
        local token
        choice="${choice//,/ }"
        for token in $choice; do
            wanted+=("$token")
        done
    fi
    for plugin in "${wanted[@]}"; do
        if [[ -d "$root/plugins/$plugin" ]]; then
            printf '%s\n' "$plugin"
        else
            vps_agency_warn "wshobson plugin $plugin is not in this checkout"
        fi
    done
}

# Build index.tsv of role, namespaced id, and source path.
# Hooks and plugin manifests are not included. They can run commands.
vps_wshobson_index() {
    local root="$1" stage="$2" list
    list="$(mktemp)"
    vps_wshobson_plugins "$root" > "$list"
    if [[ ! -s "$list" ]]; then
        vps_agency_warn "wshobson selection matched no plugins"
        : > "$stage/index.tsv"
        rm -f "$list"
        return 0
    fi
    if ! command -v python3 >/dev/null 2>&1; then
        vps_agency_warn "python3 is required to convert wshobson/agents"
        rm -f "$list"
        return 1
    fi
    python3 - "$root" "$stage" "$list" <<'PY'
import json, os, re, sys

root, stage, list_path = sys.argv[1], sys.argv[2], sys.argv[3]
os.makedirs(stage, exist_ok=True)

def ok_name(name):
    return re.fullmatch(r"[a-z0-9][a-z0-9-]{0,63}", name) and name != "synced"

def field(text, key):
    if not text.startswith("---"):
        return ""
    val = ""
    found = False
    for line in text.splitlines()[1:]:
        if line.strip() == "---":
            break
        if not found and line.startswith(key + ": "):
            val = line[len(key) + 2:]
            found = True
            continue
        if found and line[:1] in (" ", "\t") and line.strip():
            val += " " + line.strip()
            continue
        if found:
            break
    val = val.strip()
    if len(val) >= 2 and val[0] == val[-1] and val[0] in "\"'":
        val = val[1:-1]
    return val

def body(text):
    lines = text.splitlines(keepends=True)
    if not lines or not lines[0].startswith("---"):
        return text
    for i, line in enumerate(lines[1:], 1):
        if line.strip() == "---":
            return "".join(lines[i + 1:]).lstrip("\n")
    return text

def yaml_quote(value):
    return "'" + value.replace("'", "''") + "'"

def renamed(text, new_name):
    if not text.startswith("---"):
        return "---\nname: " + yaml_quote(new_name) + "\n---\n" + text
    lines = text.splitlines(keepends=True)
    out = []
    fence = 0
    replaced = False
    for line in lines:
        if fence < 2 and line.strip() == "---":
            fence += 1
            out.append(line if line.endswith("\n") else line + "\n")
            continue
        if fence == 1 and not replaced and line.startswith("name:"):
            out.append("name: " + yaml_quote(new_name) + "\n")
            replaced = True
            continue
        out.append(line)
    if not replaced:
        out.insert(1, "name: " + yaml_quote(new_name) + "\n")
    return "".join(out)

index = []
seen = set()
plugins = [line.strip() for line in open(list_path, encoding="utf-8") if line.strip()]
for plugin in plugins:
    base = os.path.join(root, "plugins", plugin)
    agents = os.path.join(base, "agents")
    if os.path.isdir(agents):
        for fn in sorted(os.listdir(agents)):
            if not fn.endswith(".md") or fn.lower() == "readme.md":
                continue
            stem = fn[:-3]
            name = f"wshobson-{plugin}-{stem}"
            path = os.path.join(agents, fn)
            if not ok_name(name) or name in seen:
                print(f"WARN: skipping wshobson agent {path}", file=sys.stderr)
                continue
            seen.add(name)
            text = open(path, encoding="utf-8", errors="replace").read()
            description = field(text, "description")
            agent_body = body(text)
            claude = os.path.join(stage, "claude", name + ".md")
            codex = os.path.join(stage, "codex", name + ".toml")
            gemini = os.path.join(stage, "gemini", name + ".md")
            opencode = os.path.join(stage, "opencode", name + ".md")
            for folder in (claude, codex, gemini, opencode):
                os.makedirs(os.path.dirname(folder), exist_ok=True)
            with open(claude, "w", encoding="utf-8") as out:
                out.write(renamed(text, name))
            with open(codex, "w", encoding="utf-8") as out:
                out.write(
                    "name = " + json.dumps(name, ensure_ascii=False) + "\n"
                    "description = " + json.dumps(description, ensure_ascii=False) + "\n"
                    "developer_instructions = " + json.dumps(agent_body, ensure_ascii=False) + "\n"
                )
            gemini_text = renamed(text, name)
            with open(gemini, "w", encoding="utf-8") as out:
                out.write(gemini_text)
            with open(opencode, "w", encoding="utf-8") as out:
                out.write(renamed(text, name))
            index.append(("claude-agent", name, claude))
            index.append(("codex-agent", name, codex))
            index.append(("gemini-agent", name, gemini))
            index.append(("opencode-agent", name, opencode))
            index.append(("crush-agent", name, claude))
            index.append(("kb-file", name, claude))
    skills = os.path.join(base, "skills")
    if os.path.isdir(skills):
        for entry in sorted(os.listdir(skills)):
            skill = os.path.join(skills, entry)
            if not os.path.isfile(os.path.join(skill, "SKILL.md")):
                continue
            name = f"wshobson-{entry}"
            if not ok_name(name) or name in seen:
                print(f"WARN: skipping wshobson skill {skill}", file=sys.stderr)
                continue
            seen.add(name)
            index.append(("skill", name, skill))
            index.append(("kb-file", name, os.path.join(skill, "SKILL.md")))
    commands = os.path.join(base, "commands")
    if os.path.isdir(commands):
        for fn in sorted(os.listdir(commands)):
            if not fn.endswith(".md") or fn.lower() == "readme.md":
                continue
            stem = fn[:-3]
            name = f"wshobson-cmd-{plugin}-{stem}"
            path = os.path.join(commands, fn)
            if not ok_name(name) or name in seen:
                print(f"WARN: skipping wshobson command {path}", file=sys.stderr)
                continue
            seen.add(name)
            index.append(("claude-command", name, path))
            index.append(("command-skill", name, path))
            index.append(("kb-file", name, path))

with open(os.path.join(stage, "index.tsv"), "w", encoding="utf-8") as out:
    for role, name, src in index:
        out.write(f"{role}\t{name}\t{src}\n")
print(f"NOTE: indexed {len(seen)} wshobson components", file=sys.stderr)
PY
    local rc=$?
    rm -f "$list"
    return "$rc"
}

# Print destination paths for one index role. A skill directory is one line
# per harness skills directory. kb-file is used only when tmuxai skills are off.
vps_wshobson_dests() {
    local home="$1" role="$2" name="$3" dir
    case "$role" in
        claude-agent)
            [[ "${INSTALL_CLAUDE_CODE:-0}" == "1" ]] && printf '%s\tf\n' "$home/.claude/agents/${name}.md"
            ;;
        codex-agent)
            [[ "${INSTALL_CODEX:-0}" == "1" ]] && printf '%s\tf\n' "$home/.codex/agents/${name}.toml"
            ;;
        gemini-agent)
            [[ "${INSTALL_GEMINI_CLI:-0}" == "1" ]] && printf '%s\tf\n' "$home/.gemini/agents/${name}.md"
            ;;
        opencode-agent)
            [[ "${INSTALL_OPENCODE:-0}" == "1" ]] && printf '%s\tf\n' "$home/.config/opencode/agents/${name}.md"
            ;;
        claude-command)
            [[ "${INSTALL_CLAUDE_CODE:-0}" == "1" ]] && printf '%s\tf\n' "$home/.claude/commands/${name}.md"
            ;;
        crush-agent)
            if [[ "${INSTALL_CRUSH_CLI:-0}" == "1" || "${INSTALL_VIBECODE_CRUSH:-0}" == "1" ]]; then
                printf '%s\ts\n' "$home/.config/crush/skills/${name}"
            fi
            ;;
        skill)
            while IFS= read -r dir; do
                [[ -n "$dir" ]] && printf '%s\td\n' "$dir/${name}"
            done < <(vps_harness_skill_dirs "$home")
            ;;
        command-skill)
            while IFS= read -r dir; do
                [[ -n "$dir" ]] && printf '%s\ts\n' "$dir/${name}"
            done < <(vps_harness_skill_dirs "$home")
            ;;
        kb-file)
            if [[ "${INSTALL_TMUXAI:-0}" == "1" ]] && ! vps_tmuxai_skills_enabled "$home"; then
                printf '%s\tf\n' "$home/.config/tmuxai/kb/wshobson/${name}.md"
            fi
            ;;
    esac
}

# Remove recorded wshobson files whose component is not in the current
# plugin index. A name still selected is kept. Files that are not in
# installed.tsv are not touched.
vps_wshobson_prune_narrowed() {
    local stage="$1" home="${2:-}" name src skill dest row
    local -A keep=()
    local -a rows=()
    [[ -f "$stage/index.tsv" ]] || return 0
    while IFS=$'\t' read -r _role name src; do
        [[ -n "$name" ]] && keep["$name"]=1
    done < "$stage/index.tsv"
    if [[ -f "${VPS_SKILLPACK_STATE:-}" ]]; then
        mapfile -t rows < <(awk -F '\t' '$1=="wshobson" && NF>=3 {print $2 "\t" $3}' "$VPS_SKILLPACK_STATE")
        for row in "${rows[@]}"; do
            [[ -n "$row" ]] || continue
            skill="${row%%$'\t'*}"
            dest="${row#*$'\t'}"
            [[ -n "${keep[$skill]:-}" ]] && continue
            vps_remove_owned_dest wshobson "$dest"
        done
    fi
    vps_prune_empty_pack_dirs "$home"
}

# Older copies created the directory and then failed. Remove only an empty
# directory whose name starts with agency- or wshobson-.
vps_prune_empty_pack_dirs() {
    local home="$1" root base
    local -A seen=()
    local -a roots=()
    [[ -n "$home" && -d "$home" ]] || return 0
    while IFS= read -r root; do
        [[ -n "$root" ]] && roots+=("$root")
    done < <(vps_harness_skill_dirs "$home")
    roots+=(
        "$home/.claude/agents" "$home/.claude/commands" "$home/.claude/skills"
        "$home/.codex/agents" "$home/.gemini/agents"
        "$home/.config/opencode/agents" "$home/.config/opencode/skills"
        "$home/.config/crush/skills" "$home/.agents/skills"
        "$home/.config/tmuxai/skills" "$home/.config/tmuxai/kb"
    )
    for root in "${roots[@]}"; do
        [[ -d "$root" && -z "${seen[$root]:-}" ]] || continue
        seen["$root"]=1
        while IFS= read -r base; do
            [[ -n "$base" ]] || continue
            rmdir "$base" 2>/dev/null || true
        done < <(find "$root" -depth -mindepth 1 -maxdepth 3 -type d \
            \( -name 'agency-*' -o -name 'wshobson-*' \) -empty 2>/dev/null)
    done
    rmdir "$home/.config/tmuxai/kb/pqc" 2>/dev/null || true
}

vps_install_wshobson_tree() {
    local root="$1" home="$2" ref="${3:-$WSHOBSON_AGENTS_REF}"
    local stage role name src dest mode sha marker recorded current
    local manifest copy_log copy_sh fails=0 i
    local -a pending_dest=() pending_name=() pending_sha=()
    if [[ ! -d "$home" ]]; then
        vps_agency_warn "wshobson home $home is missing"
        return 1
    fi
    if [[ "${WSHOBSON_PLUGINS:-starter}" == "all" ]]; then
        echo "WARN: WSHOBSON_PLUGINS=all installs 199 agents, 186 skills, and 103 commands." >&2
    fi
    stage="$(mktemp -d)"
    if ! vps_wshobson_index "$root" "$stage"; then
        vps_agency_warn "wshobson/agents conversion failed"
        rm -rf "$stage"
        return 1
    fi
    vps_open_temp_for_user "$root"
    vps_open_temp_for_user "$stage"
    vps_wshobson_prune_narrowed "$stage" "$home"
    manifest="$(mktemp)"
    while IFS=$'\t' read -r role name src; do
        [[ -n "$role" && -n "$name" && -n "$src" ]] || continue
        vps_skill_name_ok "$name" || continue
        while IFS=$'\t' read -r dest mode; do
            [[ -n "$dest" && -n "$mode" ]] || continue
            if [[ "$mode" == "d" ]]; then
                [[ -f "$src/SKILL.md" ]] || continue
                sha="$(vps_sha256_file "$src/SKILL.md")"
                marker="$dest/SKILL.md"
            elif [[ "$mode" == "s" ]]; then
                [[ -f "$src" ]] || continue
                sha="$(vps_sha256_file "$src")"
                marker="$dest/SKILL.md"
            else
                [[ -f "$src" ]] || continue
                sha="$(vps_sha256_file "$src")"
                marker="$dest"
            fi
            if [[ -e "$marker" ]]; then
                if ! vps_state_has wshobson "$dest"; then
                    echo "NOTE: leaving existing $dest" >&2
                    continue
                fi
                recorded="$(vps_state_sha wshobson "$dest")"
                current="$(vps_sha256_file "$marker")"
                if [[ "$current" != "$recorded" ]]; then
                    echo "NOTE: leaving edited $dest" >&2
                    continue
                fi
                if [[ "$current" == "$sha" ]]; then
                    continue
                fi
            fi
            printf '%s\t%s\t%s\n' "$dest" "$src" "$mode" >> "$manifest"
            pending_dest+=("$dest")
            pending_name+=("$name")
            pending_sha+=("$sha")
        done < <(vps_wshobson_dests "$home" "$role" "$name")
    done < "$stage/index.tsv"
    if [[ ${#pending_dest[@]} -eq 0 ]]; then
        if [[ "${INSTALL_CLAUDE_CODE:-0}" != "1" && "${INSTALL_CODEX:-0}" != "1" \
            && "${INSTALL_GEMINI_CLI:-0}" != "1" && "${INSTALL_OPENCODE:-0}" != "1" \
            && "${INSTALL_CRUSH_CLI:-0}" != "1" && "${INSTALL_VIBECODE_CRUSH:-0}" != "1" \
            && "${INSTALL_TMUXAI:-0}" != "1" ]]; then
            vps_agency_warn "wshobson/agents selected but no harness is installed"
            fails=1
        fi
        rm -rf "$stage"
        rm -f "$manifest"
        [[ "$fails" == "0" ]]
        return
    fi
    copy_log="$(mktemp)"
    copy_sh="$(mktemp)"
    cat > "$copy_sh" <<'EOF'
cd "${HOME:?}" || exit 1
while IFS=$'\t' read -r dest src mode; do
    [[ -n "$dest" && -n "$src" ]] || continue
    if [[ "$mode" == "d" || "$mode" == "s" ]]; then
        if [[ "$mode" == "d" ]]; then
            mkdir -p "$dest" && cp -a "$src"/. "$dest"/
        else
            mkdir -p "$dest" && cp "$src" "$dest/SKILL.md"
        fi && find "$dest" -type d -exec chmod 755 {} + \
            && find "$dest" -type f -exec chmod 644 {} + \
            && printf 'OK\t%s\n' "$dest" \
            || printf 'FAIL\t%s\n' "$dest"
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
            vps_agency_warn "wshobson/agents could not copy files as $VPS_USER"
            fails=1
        fi
    else
        if ! env HOME="$home" bash "$copy_sh" "$manifest" > "$copy_log"; then
            vps_agency_warn "wshobson/agents could not copy files into $home"
            fails=1
        fi
    fi
    for i in "${!pending_dest[@]}"; do
        dest="${pending_dest[$i]}"
        if awk -F '\t' -v dest="$dest" '$1=="OK" && $2==dest {found=1} END {exit !found}' "$copy_log"; then
            vps_state_upsert wshobson "${pending_name[$i]}" "$dest" "${pending_sha[$i]}" "$ref"
            if [[ $EUID -eq 0 && -n "${VPS_USER:-}" ]] && id "$VPS_USER" >/dev/null 2>&1; then
                chown -R "$VPS_USER:$(id -gn "$VPS_USER")" "$dest" 2>/dev/null || true
            fi
        else
            vps_agency_warn "wshobson/agents did not install $dest"
            fails=1
        fi
    done
    rm -rf "$stage"
    rm -f "$manifest" "$copy_log" "$copy_sh"
    [[ "$fails" == "0" ]]
}

# Vendored upstream packs copied into this repository. Default install reads
# the local skillpacks tree. SKILLPACK_SOURCE=upstream clones the pin, and
# upstream-latest clones the provider default branch.
vps_vendored_upstream_packs() {
    printf '%s\n' agent-skills security-audit obsidian-skills elephant-goldfish pstack
}

vps_vendored_upstream_flag() {
    case "$1" in
        agent-skills) printf '%s\n' SKILLPACK_AGENT_SKILLS ;;
        security-audit) printf '%s\n' SKILLPACK_SECURITY_AUDIT ;;
        obsidian-skills) printf '%s\n' SKILLPACK_OBSIDIAN ;;
        elephant-goldfish) printf '%s\n' SKILLPACK_EGM ;;
        pstack) printf '%s\n' SKILLPACK_PSTACK ;;
        *) return 1 ;;
    esac
}

vps_vendored_upstream_enabled() {
    local pack="$1" flag=""
    flag="$(vps_vendored_upstream_flag "$pack")" || return 1
    [[ "${!flag:-0}" == "1" ]] && return 0
    case " ${INSTALL_SKILLPACKS:-} " in
        *" $pack "*) return 0 ;;
    esac
    return 1
}

# Turn each enabled vendored-upstream flag into an INSTALL_SKILLPACKS entry
# so the existing local-share copy path installs it.
vps_apply_vendored_upstream_flags() {
    local pack
    while IFS= read -r pack; do
        [[ -n "$pack" ]] || continue
        if vps_vendored_upstream_enabled "$pack"; then
            case " ${INSTALL_SKILLPACKS:-} " in
                *" $pack "*) ;;
                *) INSTALL_SKILLPACKS="${INSTALL_SKILLPACKS:+$INSTALL_SKILLPACKS }$pack" ;;
            esac
        fi
    done < <(vps_vendored_upstream_packs)
}

# Skill directories inside a vendored pack. Full upstream trees stay in the
# share directory. Harness skill folders receive only these lean skill dirs.
# Benchmark, test, container, site, eval, and fixture SKILL.md files stay in
# the pack share and are not copied into agent harnesses.
vps_vendored_skill_dirs() {
    local pack_dir="$1" skill_md skill_dir rel parent nested name
    [[ -d "$pack_dir" ]] || return 0
    while IFS= read -r skill_md; do
        [[ -n "$skill_md" ]] || continue
        skill_dir="$(dirname "$skill_md")"
        rel="${skill_dir#"$pack_dir"/}"
        case "/$rel/" in
            */bench/*|*/tests/*|*/test/*|*/containers/*|*/site/*|*/evals/*|*/fixtures/*)
                continue
                ;;
        esac
        nested=0
        parent="$(dirname "$skill_dir")"
        while [[ "$parent" != "$pack_dir" && "$parent" != "/" && "$parent" != "." ]]; do
            if [[ -f "$parent/SKILL.md" ]]; then
                nested=1
                break
            fi
            parent="$(dirname "$parent")"
        done
        [[ "$nested" == 1 ]] && continue
        name="$(basename "$skill_dir")"
        if ! vps_skill_name_ok "$name"; then
            echo "WARN: skipping invalid skill name $name" >&2
            continue
        fi
        printf '%s\n' "$skill_dir"
    done < <(find "$pack_dir" -type f -name SKILL.md | sort)
}

VPS_SKILLPACK_SOURCE_STATE="${VPS_SKILLPACK_SOURCE_STATE:-/var/lib/vps/skillpacks/sources.tsv}"
VPS_SKILLPACK_LOG="${VPS_SKILLPACK_LOG:-/var/lib/vps/skillpacks/install.log}"

vps_skillpack_source_ok() {
    case "${1:-}" in
        vendored|upstream|upstream-latest) return 0 ;;
        *) return 1 ;;
    esac
}

# Default is the dated copy in this repository. Invalid values fail.
vps_skillpack_source_mode() {
    local mode="${SKILLPACK_SOURCE:-vendored}"
    if ! vps_skillpack_source_ok "$mode"; then
        echo "ERROR: SKILLPACK_SOURCE must be vendored, upstream, or upstream-latest" >&2
        return 1
    fi
    printf '%s\n' "$mode"
}

vps_skillpack_apply_cli() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --source)
                [[ $# -ge 2 ]] || {
                    echo "ERROR: --source needs vendored, upstream, or upstream-latest" >&2
                    return 1
                }
                SKILLPACK_SOURCE="$2"
                shift 2
                ;;
            --source=*)
                SKILLPACK_SOURCE="${1#--source=}"
                shift
                ;;
            *)
                echo "ERROR: unknown skillpack argument $1" >&2
                return 1
                ;;
        esac
    done
    vps_skillpack_source_mode >/dev/null
}

vps_skillpack_versions_file() {
    local share="${1:-}" here
    if [[ -n "${VPS_SKILLPACK_VERSIONS:-}" && -f "${VPS_SKILLPACK_VERSIONS}" ]]; then
        printf '%s\n' "$VPS_SKILLPACK_VERSIONS"
        return 0
    fi
    if [[ -n "$share" && -f "$share/VERSIONS.tsv" ]]; then
        printf '%s\n' "$share/VERSIONS.tsv"
        return 0
    fi
    if [[ -f /usr/local/share/vpssetup/skillpacks/VERSIONS.tsv ]]; then
        printf '%s\n' /usr/local/share/vpssetup/skillpacks/VERSIONS.tsv
        return 0
    fi
    here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
    if [[ -f "$here/skillpacks/VERSIONS.tsv" ]]; then
        printf '%s\n' "$here/skillpacks/VERSIONS.tsv"
        return 0
    fi
    return 1
}

# VERSIONS.tsv: pack, pack_version, upstream_url, upstream_subdir,
# upstream_commit, upstream_tag, license, skill_count, skill_md_count,
# file_count, tree_sha256, vendored_date.
vps_skillpack_meta_field() {
    local pack="$1" field="$2" share="${3:-}" file col
    file="$(vps_skillpack_versions_file "$share")" || return 1
    case "$field" in
        pack_version) col=2 ;;
        upstream_url) col=3 ;;
        upstream_subdir) col=4 ;;
        upstream_commit) col=5 ;;
        upstream_tag) col=6 ;;
        license) col=7 ;;
        vendored_date) col=12 ;;
        *) return 1 ;;
    esac
    awk -F '\t' -v pack="$pack" -v col="$col" '$1==pack {print $col; exit}' "$file"
}

vps_skillpack_clone_url() {
    local pack="$1" share="${2:-}" url
    if [[ -n "${VPS_SKILLPACK_UPSTREAM_ROOT:-}" && -d "${VPS_SKILLPACK_UPSTREAM_ROOT}/$pack" ]]; then
        printf 'file://%s\n' "${VPS_SKILLPACK_UPSTREAM_ROOT}/$pack"
        return 0
    fi
    url="$(vps_skillpack_meta_field "$pack" upstream_url "$share")" || return 1
    [[ -n "$url" ]] || return 1
    url="${url%/}"
    if [[ "$url" == *"/tree/"* ]]; then
        url="${url%%/tree/*}"
    fi
    printf '%s\n' "$url"
}

vps_copy_pack_tree() {
    local src="$1" dest="$2"
    [[ -d "$src" ]] || return 1
    rm -rf "$dest"
    mkdir -p "$dest"
    tar -C "$src" --exclude='.git' --exclude='./.git' -cf - . | tar -C "$dest" -xf -
    rm -rf "$dest/.git"
}

vps_record_pack_source() {
    local pack="$1" mode="$2" commit="$3" date="$4" url="$5" tmp
    mkdir -p "$(dirname "$VPS_SKILLPACK_SOURCE_STATE")" "$(dirname "$VPS_SKILLPACK_LOG")"
    tmp="$(mktemp)"
    if [[ -f "$VPS_SKILLPACK_SOURCE_STATE" ]]; then
        awk -F '\t' -v pack="$pack" '$1!=pack' "$VPS_SKILLPACK_SOURCE_STATE" > "$tmp" || true
    fi
    printf '%s\t%s\t%s\t%s\t%s\n' "$pack" "$mode" "$commit" "$date" "$url" >> "$tmp"
    cat "$tmp" > "$VPS_SKILLPACK_SOURCE_STATE"
    rm -f "$tmp"
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$pack" "$mode" "$commit" "$date" "$url" \
        >> "$VPS_SKILLPACK_LOG"
}

vps_clone_upstream_pack() {
    local pack="$1" mode="$2" dest="$3" share="${4:-}"
    local url commit got
    url="$(vps_skillpack_clone_url "$pack" "$share")" || return 1
    command -v git >/dev/null 2>&1 || {
        echo "ERROR: git is required for SKILLPACK_SOURCE=$mode" >&2
        return 1
    }
    rm -rf "$dest"
    if [[ "$mode" == "upstream-latest" ]]; then
        git clone --quiet --depth 1 "$url" "$dest" </dev/null
        return $?
    fi
    commit="$(vps_skillpack_meta_field "$pack" upstream_commit "$share")" || return 1
    [[ "$commit" =~ ^[0-9a-f]{40}$ ]] || {
        echo "ERROR: $pack has no pinned upstream_commit" >&2
        return 1
    }
    mkdir -p "$dest"
    git -C "$dest" init --quiet
    git -C "$dest" remote add origin "$url"
    if ! git -C "$dest" fetch --quiet --depth 1 origin "$commit" </dev/null; then
        git -C "$dest" fetch --quiet origin </dev/null || return 1
    fi
    git -C "$dest" checkout --quiet --detach "$commit" || git -C "$dest" checkout --quiet --detach FETCH_HEAD
    got="$(git -C "$dest" rev-parse HEAD)"
    if [[ "$got" != "$commit" ]]; then
        echo "ERROR: $pack checkout $got does not match pin $commit" >&2
        return 1
    fi
}

# Put the selected source tree in the pack share. Harness copies stay lean.
vps_materialize_upstream_pack() {
    local pack="$1" share="$2" mode="${3:-}"
    local commit date url subdir src clone vendored_src
    [[ -n "$mode" ]] || mode="$(vps_skillpack_source_mode)" || return 1
    vps_skillpack_source_ok "$mode" || {
        echo "ERROR: SKILLPACK_SOURCE must be vendored, upstream, or upstream-latest" >&2
        return 1
    }
    mkdir -p "$share"
    url="$(vps_skillpack_meta_field "$pack" upstream_url "$share" || true)"
    if [[ "$mode" == "vendored" ]]; then
        if [[ ! -d "$share/$pack" ]]; then
            vendored_src=""
            if [[ -n "${VPS_SKILLPACK_SHARE:-}" && -d "${VPS_SKILLPACK_SHARE}/$pack" && "${VPS_SKILLPACK_SHARE}" != "$share" ]]; then
                vendored_src="${VPS_SKILLPACK_SHARE}/$pack"
            elif [[ -d /usr/local/share/vpssetup/skillpacks/$pack && "/usr/local/share/vpssetup/skillpacks" != "$share" ]]; then
                vendored_src="/usr/local/share/vpssetup/skillpacks/$pack"
            else
                vendored_src="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/skillpacks/$pack"
            fi
            [[ -d "$vendored_src" ]] || {
                echo "ERROR: vendored pack $pack is missing" >&2
                return 1
            }
            vps_copy_pack_tree "$vendored_src" "$share/$pack" || return 1
        fi
        commit="$(vps_skillpack_meta_field "$pack" upstream_commit "$share" || true)"
        date="$(vps_skillpack_meta_field "$pack" vendored_date "$share" || true)"
        [[ -n "$commit" ]] || commit="vendored"
        [[ -n "$date" ]] || date="$(date -u +%Y-%m-%d)"
        vps_record_pack_source "$pack" vendored "$commit" "$date" "${url:-vendored}"
        VPS_SKILLPACK_LAST_COMMIT="$commit"
        return 0
    fi
    clone="$(mktemp -d)"
    if ! vps_clone_upstream_pack "$pack" "$mode" "$clone/src" "$share"; then
        rm -rf "$clone"
        return 1
    fi
    src="$clone/src"
    subdir="$(vps_skillpack_meta_field "$pack" upstream_subdir "$share" || true)"
    if [[ -n "$subdir" && "$subdir" != "-" ]]; then
        src="$clone/src/$subdir"
    fi
    if [[ ! -d "$src" ]]; then
        echo "ERROR: $pack clone is missing ${subdir:-the repository root}" >&2
        rm -rf "$clone"
        return 1
    fi
    vps_copy_pack_tree "$src" "$share/$pack" || {
        rm -rf "$clone"
        return 1
    }
    commit="$(git -C "$clone/src" rev-parse HEAD)"
    date="$(date -u +%Y-%m-%d)"
    vps_record_pack_source "$pack" "$mode" "$commit" "$date" "$(vps_skillpack_clone_url "$pack" "$share")"
    rm -rf "$clone"
    VPS_SKILLPACK_LAST_COMMIT="$commit"
}
