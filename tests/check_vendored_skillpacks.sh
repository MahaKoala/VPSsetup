#!/usr/bin/env bash
# Vendored upstream skillpacks: full upstream parity on disk, version metadata,
# licenses, installer wiring, and a lean harness install that leaves non-skill
# files in the pack share.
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
    [security-audit]=2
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
    upstream="$pack_dir/upstream"
    [[ -d "$pack_dir" ]] || fail "skillpacks/$pack is missing"
    [[ -d "$upstream" ]] || fail "skillpacks/$pack/upstream is missing"
    [[ -f "$pack_dir/LICENSE" ]] || fail "skillpacks/$pack/LICENSE is missing"
    [[ -f "$upstream/LICENSE" ]] || fail "skillpacks/$pack/upstream/LICENSE is missing"
    [[ -f "$pack_dir/UPSTREAM.json" ]] || fail "skillpacks/$pack/UPSTREAM.json is missing"
    [[ -f "$pack_dir/README.md" ]] || fail "skillpacks/$pack/README.md is missing"
    [[ -f "$pack_dir/UPSTREAM_FILES.txt" ]] || fail "skillpacks/$pack/UPSTREAM_FILES.txt is missing"
    grep -q "${expect_license[$pack]}" "$pack_dir/LICENSE" "$pack_dir/UPSTREAM.json" \
        || fail "$pack license attribution is missing"
    python3 - "$pack_dir/UPSTREAM.json" "$pack" "${expect_commit[$pack]}" "${expect_license[$pack]}" "${expect_skills[$pack]}" <<'PY'
import json, sys
path, pack, commit, license_name, skill_count = sys.argv[1:6]
data = json.load(open(path, encoding="utf-8"))
required = (
    "pack", "pack_version", "upstream_url", "upstream_subdir",
    "upstream_commit", "upstream_tag", "license", "skill_count", "vendored_date",
    "layout", "parity",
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
if data["layout"] != "upstream" or data["parity"] != "full":
    raise SystemExit(f"{path} must record full upstream parity")
if not str(data["upstream_url"]).startswith("https://github.com/"):
    raise SystemExit(f"{path} upstream_url is not a GitHub URL")
if pack == "pstack" and data["upstream_subdir"] != "pstack":
    raise SystemExit("pstack upstream_subdir must be pstack")
print(f"PASS: {pack} UPSTREAM.json matches the pin")
PY
    found="$(find "$upstream" -type f -name SKILL.md | wc -l)"
    [[ "$found" == "${expect_skills[$pack]}" ]] || fail "$pack has $found SKILL.md files, expected ${expect_skills[$pack]}"
    grep -q "${expect_commit[$pack]}" "$versions" || fail "VERSIONS.tsv does not pin $pack to ${expect_commit[$pack]}"
    grep -q "${expect_flag[$pack]}" "$ROOT/bootstrap.env" || fail "bootstrap.env is missing ${expect_flag[$pack]}"
    grep -q "${expect_flag[$pack]}" "$ROOT/vps-skillpacks.sh" || fail "vps-skillpacks.sh is missing ${expect_flag[$pack]}"
    grep -q "$pack" "$ROOT/lib/vps-menu.sh" || fail "menu does not list $pack"
    grep -q "$pack" "$ROOT/README_Skillpacks.md" || fail "README_Skillpacks.md does not document $pack"
    if find "$pack_dir" -name .git | grep -q .; then
        fail "$pack still contains a .git directory"
    fi
    listed="$(wc -l < "$pack_dir/UPSTREAM_FILES.txt")"
    actual="$(find "$upstream" \( -type f -o -type l \) | wc -l)"
    [[ "$listed" == "$actual" ]] || fail "$pack UPSTREAM_FILES.txt lists $listed paths, tree has $actual"
    while IFS= read -r rel; do
        [[ -n "$rel" ]] || continue
        [[ -e "$upstream/$rel" || -L "$upstream/$rel" ]] || fail "$pack is missing vendored path $rel"
    done < "$pack_dir/UPSTREAM_FILES.txt"
    # Flattened skill directories must not sit at the pack root.
    if find "$pack_dir" -mindepth 2 -maxdepth 2 -type f -name SKILL.md | grep -q .; then
        fail "$pack still has flattened skill directories at the pack root"
    fi
done

[[ -d "$ROOT/skillpacks/security-audit/upstream/bench" ]] || fail "security-audit is missing upstream bench/"
[[ -d "$ROOT/skillpacks/security-audit/upstream/containers" ]] || fail "security-audit is missing upstream containers/"
[[ -d "$ROOT/skillpacks/elephant-goldfish/upstream/site" ]] || fail "elephant-goldfish is missing upstream site/"
[[ -d "$ROOT/skillpacks/elephant-goldfish/upstream/docs" ]] || fail "elephant-goldfish is missing upstream docs/"
[[ -d "$ROOT/skillpacks/elephant-goldfish/upstream/resources" ]] || fail "elephant-goldfish is missing upstream resources/"
[[ -f "$ROOT/skillpacks/pstack/upstream/assets/logo.png" ]] || fail "pstack is missing upstream assets/logo.png"
[[ -f "$ROOT/skillpacks/pstack/upstream/docs/guide/images/router.jpg" ]] || fail "pstack is missing guide images"
[[ -d "$ROOT/skillpacks/obsidian-skills/upstream/plugins" ]] || fail "obsidian-skills is missing the full plugins tree"
[[ -d "$ROOT/skillpacks/agent-skills/upstream/evals" ]] || fail "agent-skills is missing upstream evals/"
[[ -L "$ROOT/skillpacks/agent-skills/upstream/.opencode/skills" ]] || fail "agent-skills is missing the upstream .opencode/skills symlink"
echo "PASS: five vendored packs keep full upstream parity, metadata, licenses, flags, and docs"

if grep -E 'github.com/(addyosmani/agent-skills|cloudflare/security-audit-skill|obsidianmd/obsidian-skills|google/elephant-goldfish-model|cursor/plugins)' "$ROOT/vps-skillpacks.sh"; then
    fail "vps-skillpacks.sh still clones an unpinned upstream skill URL"
fi
grep -q 'VERSIONS.tsv' "$ROOT/README_Skillpacks.md" || fail "README_Skillpacks.md does not describe VERSIONS.tsv"
grep -q 'upstream/' "$ROOT/README_Skillpacks.md" || fail "README_Skillpacks.md does not describe the upstream/ layout"
echo "PASS: docs and installer stay on the local vendored trees"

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
testuser="vpspk$$"
cleanup() {
    sudo userdel -r "$testuser" >/dev/null 2>&1 || true
    sudo rm -rf "$tmp"
}
trap cleanup EXIT

share="$tmp/share"
mkdir -p "$share"
: > "$tmp/bootstrap.env"
cp -a "$ROOT/skillpacks/." "$share/"
home="$tmp/home"
sudo useradd -m -d "$home" -s /bin/bash "$testuser"
sudo env \
    ENV_FILE="$tmp/bootstrap.env" \
    VPS_LIB_DIR="$ROOT/lib" \
    VPS_USER="$testuser" \
    VPS_SKILLPACK_SHARE="$share" \
    VPS_SKILLPACK_STATE="$tmp/installed.tsv" \
    INSTALL_SKILLPACKS="agent-skills security-audit obsidian-skills elephant-goldfish pstack" \
    INSTALL_CLAUDE_CODE=1 \
    INSTALL_CODEX=0 \
    INSTALL_GEMINI_CLI=0 \
    INSTALL_OPENCODE=0 \
    INSTALL_CRUSH_CLI=0 \
    INSTALL_VIBECODE_CRUSH=0 \
    INSTALL_TMUXAI=0 \
    SKILLPACK_MATTPOCOCK=0 \
    SKILLPACK_ECC=0 \
    SKILLPACK_AGENCY=0 \
    SKILLPACK_WSHOBSON=0 \
    SKILLPACK_DESIGN=0 \
    SKILLPACK_AGENT_SKILLS=1 \
    SKILLPACK_SECURITY_AUDIT=1 \
    SKILLPACK_OBSIDIAN=1 \
    SKILLPACK_EGM=1 \
    SKILLPACK_PSTACK=1 \
    bash "$ROOT/vps-skillpacks.sh" >"$tmp/install.out" 2>"$tmp/install.err" \
    || { cat "$tmp/install.out" "$tmp/install.err" >&2; fail "vps-skillpacks.sh failed"; }

skills="$home/.claude/skills"
sudo test -f "$skills/using-agent-skills/SKILL.md" || fail "agent-skills did not install using-agent-skills"
sudo test -f "$skills/security-audit/SKILL.md" || fail "security-audit did not install security-audit"
sudo test -f "$skills/lean/SKILL.md" || fail "security-audit did not install the lean skill directory"
sudo test -f "$skills/obsidian-markdown/SKILL.md" || fail "obsidian-skills did not install obsidian-markdown"
sudo test -f "$skills/egm/SKILL.md" || fail "elephant-goldfish did not install egm"
sudo test -f "$skills/poteto-mode/SKILL.md" || fail "pstack did not install poteto-mode"

for banned in bench containers site assets docs evals upstream references agents commands resources scripts plugins; do
    if sudo test -e "$skills/$banned"; then
        fail "harness skills directory contains non-skill path $banned"
    fi
done
sudo test -d "$share/security-audit/upstream/bench" || fail "share lost security-audit bench/"
sudo test -d "$share/security-audit/upstream/containers" || fail "share lost security-audit containers/"
sudo test -d "$share/elephant-goldfish/upstream/site" || fail "share lost elephant-goldfish site/"
sudo test -f "$share/pstack/upstream/assets/logo.png" || fail "share lost pstack logo"
sudo test -f "$share/pstack/upstream/docs/guide/images/router.jpg" || fail "share lost pstack guide images"

# Installed skill folders contain the skill payload, not the rest of the upstream tree.
if sudo find "$skills/security-audit" -path '*/bench/*' | grep -q .; then
    fail "security-audit skill directory contains bench files"
fi
if sudo find "$skills" -name 'logo.png' | grep -q .; then
    fail "harness skills directory contains pstack logo.png"
fi
echo "PASS: vps-skillpacks.sh copies only lean skill directories into the harness"
