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

# Offline source-mode checks against local git repositories.
SKILLPACK_SOURCE=vendored
[[ "$(vps_skillpack_source)" == vendored ]]
SKILLPACK_SOURCE=upstream
[[ "$(vps_skillpack_source)" == upstream ]]
SKILLPACK_SOURCE=upstream-latest
[[ "$(vps_skillpack_source)" == upstream-latest ]]
if SKILLPACK_SOURCE=elsewhere vps_skillpack_source >/dev/null 2>&1; then
    fail "invalid skillpack source was accepted"
fi
echo "PASS: skillpack source accepts vendored, upstream, and upstream-latest"

git_env=(
    GIT_AUTHOR_NAME=skillpack
    GIT_AUTHOR_EMAIL=skillpack@example.invalid
    GIT_COMMITTER_NAME=skillpack
    GIT_COMMITTER_EMAIL=skillpack@example.invalid
)
upstream_repo="$tmp/upstream-agent"
mkdir -p "$upstream_repo/skills/demo-skill" "$upstream_repo/bench"
printf 'pinned\n' > "$upstream_repo/skills/demo-skill/SKILL.md"
printf 'fixture\n' > "$upstream_repo/bench/note.txt"
git -C "$upstream_repo" init -q
env "${git_env[@]}" git -C "$upstream_repo" add skills bench
env "${git_env[@]}" git -C "$upstream_repo" commit -q -m pinned
pinned_commit="$(git -C "$upstream_repo" rev-parse HEAD)"
printf 'latest\n' > "$upstream_repo/skills/demo-skill/SKILL.md"
env "${git_env[@]}" git -C "$upstream_repo" add skills/demo-skill/SKILL.md
env "${git_env[@]}" git -C "$upstream_repo" commit -q -m latest

pstack_repo="$tmp/upstream-plugins"
mkdir -p "$pstack_repo/pstack/skills/demo-pstack" "$pstack_repo/other"
printf 'pstack-pinned\n' > "$pstack_repo/pstack/skills/demo-pstack/SKILL.md"
printf 'ignore\n' > "$pstack_repo/other/README.md"
git -C "$pstack_repo" init -q
env "${git_env[@]}" git -C "$pstack_repo" add pstack other
env "${git_env[@]}" git -C "$pstack_repo" commit -q -m pinned
pstack_commit="$(git -C "$pstack_repo" rev-parse HEAD)"
printf 'pstack-latest\n' > "$pstack_repo/pstack/skills/demo-pstack/SKILL.md"
env "${git_env[@]}" git -C "$pstack_repo" add pstack/skills/demo-pstack/SKILL.md
env "${git_env[@]}" git -C "$pstack_repo" commit -q -m latest

versions="$tmp/VERSIONS.tsv"
{
    printf 'pack\tpack_version\tupstream_url\tupstream_subdir\tupstream_commit\tupstream_tag\tlicense\tskill_count\tlean_skill_count\tvendored_date\n'
    printf 'agent-skills\ttest\tfile://%s\t-\t%s\t-\tMIT\t1\t1\t2026-12-21\n' "$upstream_repo" "$pinned_commit"
    printf 'pstack\ttest\tfile://%s\tpstack\t%s\t-\tMIT\t1\t1\t2026-12-21\n' "$pstack_repo" "$pstack_commit"
} > "$versions"

share="$tmp/share"
mkdir -p "$share"
export VPS_SKILLPACK_SHARE="$share"
export VPS_SKILLPACK_VERSIONS="$versions"
export SKILLPACK_SOURCE=upstream
vps_sync_skillpack agent-skills
vps_sync_skillpack pstack
grep -qx pinned "$share/agent-skills/skills/demo-skill/SKILL.md"
[[ -f "$share/agent-skills/bench/note.txt" ]]
[[ ! -e "$share/agent-skills/.git" ]]
grep -qx pstack-pinned "$share/pstack/skills/demo-pstack/SKILL.md"
[[ ! -e "$share/pstack/other" ]]
grep -qx "commit=${pinned_commit}" "$share/agent-skills/.vps-skillpack-source"
echo "PASS: upstream mode fetches the pinned local commit and keeps the full tree"

lean_home="$tmp/upstream-home"
mkdir -p "$lean_home/.claude/skills"
vps_install_lean_pack agent-skills "$lean_home/.claude/skills" upstream
[[ -f "$lean_home/.claude/skills/demo-skill/SKILL.md" ]]
[[ ! -e "$lean_home/.claude/skills/bench" ]]
[[ ! -e "$lean_home/.claude/skills/note.txt" ]]
echo "PASS: upstream lean install copies skill directories and leaves bench in the share"

export SKILLPACK_SOURCE=upstream-latest
vps_sync_skillpack agent-skills
vps_sync_skillpack pstack
grep -qx latest "$share/agent-skills/skills/demo-skill/SKILL.md"
grep -qx pstack-latest "$share/pstack/skills/demo-pstack/SKILL.md"
echo "PASS: upstream-latest fetches the local default-branch HEAD"

export SKILLPACK_SOURCE=upstream
export VPS_SKILLPACK_VERSIONS="$versions"
# Point the pin at a missing repository. The previous pinned tree must stay.
{
    printf 'pack\tpack_version\tupstream_url\tupstream_subdir\tupstream_commit\tupstream_tag\tlicense\tskill_count\tlean_skill_count\tvendored_date\n'
    printf 'agent-skills\ttest\tfile://%s/missing\t-\t%s\t-\tMIT\t1\t1\t2026-12-21\n' "$tmp" "$pinned_commit"
} > "$versions"
# Restore the pinned tree first, then simulate an offline fetch.
{
    printf 'pack\tpack_version\tupstream_url\tupstream_subdir\tupstream_commit\tupstream_tag\tlicense\tskill_count\tlean_skill_count\tvendored_date\n'
    printf 'agent-skills\ttest\tfile://%s\t-\t%s\t-\tMIT\t1\t1\t2026-12-21\n' "$upstream_repo" "$pinned_commit"
} > "$versions"
vps_sync_skillpack agent-skills
{
    printf 'pack\tpack_version\tupstream_url\tupstream_subdir\tupstream_commit\tupstream_tag\tlicense\tskill_count\tlean_skill_count\tvendored_date\n'
    printf 'agent-skills\ttest\tfile://%s/missing\t-\t%s\t-\tMIT\t1\t1\t2026-12-21\n' "$tmp" "$pinned_commit"
} > "$versions"
vps_sync_skillpack agent-skills
grep -qx pinned "$share/agent-skills/skills/demo-skill/SKILL.md"
echo "PASS: upstream mode keeps a matching pinned tree when the fetch is offline"

rm -rf "$share/agent-skills"
if vps_sync_skillpack agent-skills >/dev/null 2>&1; then
    fail "offline upstream fetch succeeded with no local tree"
fi
echo "PASS: upstream mode errors when offline and no pinned tree is present"

if command -v nix >/dev/null 2>&1; then
    for mode in vendored upstream upstream-latest; do
        nix eval --impure --json --expr "
          let
            flake = builtins.getFlake (\"path:$ROOT\");
            cfg = (flake.nixosConfigurations.vps.extendModules {
              modules = [{ custom.vps.skillpacks.source = \"$mode\"; }];
            }).config;
          in cfg.custom.vps.skillpacks.source
        " | grep -qx "\"$mode\""
    done
    echo "PASS: NixOS evaluates skillpacks.source vendored, upstream, and upstream-latest"
fi
