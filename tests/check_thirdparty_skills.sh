#!/usr/bin/env bash
# Third-party skillpacks: manifest, idempotent copy, and no-clobber.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$ROOT/lib/vps-thirdparty-skills.sh"
# shellcheck disable=SC1091
source "$ROOT/lib/vps-menu.sh"

manifest="$ROOT/skillpacks/manifest.tsv"
grep -q $'^mattpocock\t1\.3\.2\t' "$manifest"
grep -q 'd1478fcb140db0b93c0c8df17bcfd311844749d0' "$manifest"
grep -q $'^ecc\t2\.2\.3\t' "$manifest"
grep -q 'c05b2d6614f62f6db0047669aa4eefb223d478f9' "$manifest"
grep -q 'MIT' "$manifest"
echo "PASS: manifest lists mattpocock v1.3.2 and ECC v2.2.3"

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
[[ "$SKILLPACK_MATTPOCOCK" == 1 && "$SKILLPACK_ECC" == 0 ]]
VPS_PRESET=full-ai vps_apply_preset full-ai
[[ "$SKILLPACK_MATTPOCOCK" == 1 && "$SKILLPACK_ECC" == 1 && "$ECC_PROFILE" == core && "$ECC_CLAUDE_HOOKS" == off ]]
echo "PASS: dev enables mattpocock; full-ai enables both packs with hooks off"
