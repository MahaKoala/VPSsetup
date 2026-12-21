#!/usr/bin/env bash
# Vendored upstream skillpacks: on-disk trees, version metadata, licenses,
# installer wiring, and local-share install without cloning upstream.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$ROOT/lib/vps-thirdparty-skills.sh"
# shellcheck disable=SC1091
source "$ROOT/lib/vps-menu.sh"

fail() {
    echo "FAIL: $*" >&2
    exit 1
}

manifest="$ROOT/skillpacks/manifest.tsv"
versions="$ROOT/skillpacks/VERSIONS.tsv"
[[ -f "$manifest" ]] || fail "skillpacks/manifest.tsv is missing"
[[ -f "$versions" ]] || fail "skillpacks/VERSIONS.tsv is missing"

declare -A expect_commit=(
    [agent-skills]=6d9652ef3c1d10676d2bd61284e66c86cd3c6b41
    [security-audit]=ff8913ca900023b4b50b7d0db54fb9c321d7d29f
    [obsidian-skills]=43d0e1faa2c671b07264cfd5e2406d6f5745eba5
    [elephant-goldfish]=636786c9706f999006deaf9d729e50580b3ae885
    [pstack]=6e5454d3122958dd6a90e7299668a37cf2440ec3
)
declare -A expect_license=(
    [agent-skills]=MIT
    [security-audit]=MIT
    [obsidian-skills]=MIT
    [elephant-goldfish]=Apache-2.0
    [pstack]=MIT
)
declare -A expect_flag=(
    [agent-skills]=SKILLPACK_AGENT_SKILLS
    [security-audit]=SKILLPACK_SECURITY_AUDIT
    [obsidian-skills]=SKILLPACK_OBSIDIAN
    [elephant-goldfish]=SKILLPACK_EGM
    [pstack]=SKILLPACK_PSTACK
)
declare -A expect_skills=(
    [agent-skills]=26
    [security-audit]=1
    [obsidian-skills]=7
    [elephant-goldfish]=10
    [pstack]=63
)

packs=(agent-skills security-audit obsidian-skills elephant-goldfish pstack)

for pack in "${packs[@]}"; do
    grep -q $'^'"$pack"$'\t' "$manifest" || fail "manifest is missing $pack"
    grep -q $'^'"$pack"$'\t' "$versions" || fail "VERSIONS.tsv is missing $pack"
    awk -F '\t' -v pack="$pack" '$1==pack && $5=="vendored" {found=1} END {exit !found}' "$manifest" \
        || fail "$pack is not marked vendored in the manifest"
    pack_dir="$ROOT/skillpacks/$pack"
    [[ -d "$pack_dir" ]] || fail "skillpacks/$pack is missing"
    [[ -f "$pack_dir/LICENSE" ]] || fail "skillpacks/$pack/LICENSE is missing"
    [[ -f "$pack_dir/UPSTREAM.json" ]] || fail "skillpacks/$pack/UPSTREAM.json is missing"
    [[ -f "$pack_dir/README.md" ]] || fail "skillpacks/$pack/README.md is missing"
    grep -q "${expect_license[$pack]}" "$pack_dir/LICENSE" "$pack_dir/UPSTREAM.json" \
        || fail "$pack license attribution is missing"
    python3 - "$pack_dir/UPSTREAM.json" "$pack" "${expect_commit[$pack]}" "${expect_license[$pack]}" "${expect_skills[$pack]}" <<'PY'
import json, sys
path, pack, commit, license_name, skill_count = sys.argv[1:6]
data = json.load(open(path, encoding="utf-8"))
required = (
    "pack", "pack_version", "upstream_url", "upstream_subdir",
    "upstream_commit", "upstream_tag", "license", "skill_count", "vendored_date",
)
missing = [key for key in required if key not in data]
if missing:
    raise SystemExit(f"{path} missing {missing}")
if data["pack"] != pack:
    raise SystemExit(f"{path} pack is {data['pack']}, expected {pack}")
if data["upstream_commit"] != commit:
    raise SystemExit(f"{path} commit is {data['upstream_commit']}, expected {commit}")
if data["license"] != license_name:
    raise SystemExit(f"{path} license is {data['license']}, expected {license_name}")
if int(data["skill_count"]) != int(skill_count):
    raise SystemExit(f"{path} skill_count is {data['skill_count']}, expected {skill_count}")
if not str(data["upstream_url"]).startswith("https://github.com/"):
    raise SystemExit(f"{path} upstream_url is not a GitHub URL")
if pack == "pstack" and data["upstream_subdir"] != "pstack":
    raise SystemExit("pstack upstream_subdir must be pstack")
print(f"PASS: {pack} UPSTREAM.json matches the pin")
PY
    found="$(find "$pack_dir" -type f -name SKILL.md | wc -l)"
    [[ "$found" == "${expect_skills[$pack]}" ]] || fail "$pack has $found SKILL.md files, expected ${expect_skills[$pack]}"
    grep -q "${expect_commit[$pack]}" "$versions" || fail "VERSIONS.tsv does not pin $pack to ${expect_commit[$pack]}"
    grep -q "${expect_flag[$pack]}" "$ROOT/bootstrap.env" || fail "bootstrap.env is missing ${expect_flag[$pack]}"
    grep -q "${expect_flag[$pack]}" "$ROOT/vps-skillpacks.sh" || fail "vps-skillpacks.sh is missing ${expect_flag[$pack]}"
    grep -q "$pack" "$ROOT/lib/vps-menu.sh" || fail "menu does not list $pack"
    grep -q "$pack" "$ROOT/README_Skillpacks.md" || fail "README_Skillpacks.md does not document $pack"
done

if grep -E 'github.com/(addyosmani/agent-skills|cloudflare/security-audit-skill|obsidianmd/obsidian-skills|google/elephant-goldfish-model|cursor/plugins)' "$ROOT/vps-skillpacks.sh"; then
    fail "vps-skillpacks.sh still clones an unpinned upstream skill URL"
fi
grep -q 'VERSIONS.tsv' "$ROOT/README_Skillpacks.md" || fail "README_Skillpacks.md does not describe VERSIONS.tsv"
echo "PASS: five vendored packs have metadata, licenses, flags, and docs"

# Flags and INSTALL_SKILLPACKS both select a vendored pack. Presets leave them off.
SKILLPACK_AGENT_SKILLS=0
SKILLPACK_SECURITY_AUDIT=0
SKILLPACK_OBSIDIAN=0
SKILLPACK_EGM=0
SKILLPACK_PSTACK=0
INSTALL_SKILLPACKS=""
vps_vendored_upstream_enabled agent-skills && fail "agent-skills enabled with flags off"
SKILLPACK_AGENT_SKILLS=1
vps_vendored_upstream_enabled agent-skills || fail "SKILLPACK_AGENT_SKILLS=1 did not select agent-skills"
SKILLPACK_AGENT_SKILLS=0
INSTALL_SKILLPACKS="obsidian-skills pstack"
vps_vendored_upstream_enabled obsidian-skills || fail "INSTALL_SKILLPACKS did not select obsidian-skills"
vps_vendored_upstream_enabled pstack || fail "INSTALL_SKILLPACKS did not select pstack"
vps_vendored_upstream_enabled security-audit && fail "security-audit selected without a flag"
echo "PASS: vendored packs are selected by flag or INSTALL_SKILLPACKS"

VPS_PRESET=minimal vps_apply_preset minimal
[[ "${SKILLPACK_AGENT_SKILLS:-0}" == 0 && "${SKILLPACK_PSTACK:-0}" == 0 ]]
VPS_PRESET=dev vps_apply_preset dev
[[ "${SKILLPACK_SECURITY_AUDIT:-0}" == 0 && "${SKILLPACK_OBSIDIAN:-0}" == 0 ]]
VPS_PRESET=full-ai vps_apply_preset full-ai
[[ "${INSTALL_SKILLPACKS}" == "icsds-core vps-ops" ]]
[[ "${SKILLPACK_EGM:-0}" == 0 && "${SKILLPACK_AGENT_SKILLS:-0}" == 0 ]]
echo "PASS: presets leave the five vendored upstream packs off"

vps_menu_sync_from_selection packs "icsds-core agent-skills pstack"
[[ " ${INSTALL_SKILLPACKS} " == *" agent-skills "* ]]
[[ " ${INSTALL_SKILLPACKS} " == *" pstack "* ]]
[[ "${SKILLPACK_AGENT_SKILLS}" == 1 && "${SKILLPACK_PSTACK}" == 1 ]]
[[ "${SKILLPACK_SECURITY_AUDIT}" == 0 ]]
echo "PASS: the skillpack checklist can select the vendored upstream packs"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
home="$tmp/home"
mkdir -p "$home"
export VPS_SKILLPACK_STATE="$tmp/installed.tsv"
export VPS_SKILLPACK_SHARE="$ROOT/skillpacks"
INSTALL_CLAUDE_CODE=1
INSTALL_CODEX=0
INSTALL_GEMINI_CLI=0
INSTALL_OPENCODE=0
INSTALL_CRUSH_CLI=0
INSTALL_VIBECODE_CRUSH=0
INSTALL_TMUXAI=0
unset VPS_USER
INSTALL_SKILLPACKS="agent-skills security-audit obsidian-skills elephant-goldfish pstack"
# Source the installer helper by extracting the vendored install function.
# The worker itself requires root, so the test calls the same copy path.
while IFS= read -r skill; do
    [[ -n "$skill" ]] || continue
    pack="$(basename "$(dirname "$skill")")"
    # pack is the skill directory's parent only for flattened trees; walk up
    # until the skillpacks child directory.
    cursor="$skill"
    while [[ "$(dirname "$cursor")" != "$ROOT/skillpacks" ]]; do
        cursor="$(dirname "$cursor")"
    done
    pack="$(basename "$cursor")"
    vps_install_owned_skill "$pack" "$skill" "$home/.claude/skills" vendored
done < <(find "$ROOT/skillpacks/agent-skills" "$ROOT/skillpacks/security-audit" \
    "$ROOT/skillpacks/obsidian-skills" "$ROOT/skillpacks/elephant-goldfish" \
    "$ROOT/skillpacks/pstack" -type f -name SKILL.md -printf '%h\n')
[[ -f "$home/.claude/skills/using-agent-skills/SKILL.md" ]]
[[ -f "$home/.claude/skills/security-audit/SKILL.md" ]]
[[ -f "$home/.claude/skills/obsidian-markdown/SKILL.md" ]]
[[ -f "$home/.claude/skills/egm/SKILL.md" ]]
[[ -f "$home/.claude/skills/poteto-mode/SKILL.md" ]]
echo "PASS: vendored upstream skills copy from the local skillpacks tree"
