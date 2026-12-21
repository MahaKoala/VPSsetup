#!/usr/bin/env bash
# Lean harness installation for the five vendored upstream skillpacks.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$ROOT/lib/vps-thirdparty-skills.sh"
# shellcheck disable=SC1091
source "$ROOT/lib/vps-vendored-skillpacks.sh"
# shellcheck disable=SC1091
source "$ROOT/lib/vps-menu.sh"

fail() {
    echo "FAIL: $*" >&2
    exit 1
}

python3 "$ROOT/tests/check_vendored_skillpacks.py"

SKILLPACK_AGENT_SKILLS=0
SKILLPACK_SECURITY_AUDIT=0
SKILLPACK_OBSIDIAN=0
SKILLPACK_EGM=0
SKILLPACK_PSTACK=0
INSTALL_SKILLPACKS=""
vps_upstream_skillpack_enabled agent-skills && fail "agent-skills enabled with flags off"
SKILLPACK_AGENT_SKILLS=1
vps_upstream_skillpack_enabled agent-skills || fail "SKILLPACK_AGENT_SKILLS=1 did not select agent-skills"
SKILLPACK_AGENT_SKILLS=0
INSTALL_SKILLPACKS="obsidian-skills pstack"
vps_upstream_skillpack_enabled obsidian-skills || fail "INSTALL_SKILLPACKS did not select obsidian-skills"
vps_upstream_skillpack_enabled pstack || fail "INSTALL_SKILLPACKS did not select pstack"
vps_upstream_skillpack_enabled security-audit && fail "security-audit selected without a flag"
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
touch "$VPS_SKILLPACK_STATE"

mapfile -t agent_skills < <(vps_pack_skill_dirs "$ROOT/skillpacks/agent-skills")
[[ "${#agent_skills[@]}" == 26 ]]
mapfile -t audit_skills < <(vps_pack_skill_dirs "$ROOT/skillpacks/security-audit")
[[ "${#audit_skills[@]}" == 1 ]]
[[ "$(basename "${audit_skills[0]}")" == "security-audit" ]]
mapfile -t pstack_skills < <(vps_pack_skill_dirs "$ROOT/skillpacks/pstack")
[[ "${#pstack_skills[@]}" == 63 ]]
mapfile -t core_skills < <(vps_pack_skill_dirs "$ROOT/skillpacks/icsds-core")
[[ "${#core_skills[@]}" == 2 ]]
echo "PASS: lean discovery keeps flattened packs and skips bench SKILL.md files"

dest="$home/.claude/skills"
mkdir -p "$dest"
for pack in agent-skills security-audit obsidian-skills elephant-goldfish pstack; do
    vps_install_lean_pack "$pack" "$dest" vendored
done
[[ -f "$dest/using-agent-skills/SKILL.md" ]]
[[ -f "$dest/security-audit/SKILL.md" ]]
[[ -f "$dest/obsidian-markdown/SKILL.md" ]]
[[ -f "$dest/egm/SKILL.md" ]]
[[ -f "$dest/egm-in-chat/SKILL.md" ]]
[[ -f "$dest/poteto-mode/SKILL.md" ]]
[[ -f "$dest/setup-benny/SKILL.md" ]]
[[ ! -e "$dest/security-audit/bench" ]]
[[ ! -e "$dest/bench" ]]
[[ ! -e "$dest/containers" ]]
[[ ! -e "$dest/site" ]]
[[ ! -e "$dest/docs" ]]
[[ ! -e "$home/.claude/skills/logo.png" ]]
[[ -d "$ROOT/skillpacks/security-audit/bench" ]]
[[ -d "$ROOT/skillpacks/security-audit/containers" ]]
[[ -d "$ROOT/skillpacks/elephant-goldfish/site" ]]
[[ -f "$ROOT/skillpacks/pstack/assets/logo.png" ]]
echo "PASS: harness install copies lean skills and leaves reference trees in the pack share"

# NixOS helper copies into the admin harness folders from a share path.
nix_home="$tmp/nix-home"
mkdir -p "$nix_home"
VPS_SKILLPACK_SHARE="$ROOT/skillpacks" \
VPS_ADMIN_HOME="$nix_home" \
VPS_ADMIN_USER="$(id -un)" \
VPS_SKILLPACK_STATE_DIR="$tmp/nix-state" \
VPS_ENABLED_SKILLPACKS="pstack security-audit" \
VPS_VENDORED_LIB="$ROOT/lib/vps-vendored-skillpacks.sh" \
VPS_THIRDPARTY_LIB="$ROOT/lib/vps-thirdparty-skills.sh" \
bash "$ROOT/lib/vps-nixos-skillpacks.sh"
[[ -f "$nix_home/.claude/skills/poteto-mode/SKILL.md" ]]
[[ -f "$nix_home/.agents/skills/security-audit/SKILL.md" ]]
[[ ! -e "$nix_home/.claude/skills/security-audit/bench" ]]
[[ ! -e "$nix_home/.config/opencode/skills/logo.png" ]]
[[ ! -e "$nix_home/.claude/skills/using-agent-skills/SKILL.md" ]]
echo "PASS: NixOS helper installs only enabled lean skills"
