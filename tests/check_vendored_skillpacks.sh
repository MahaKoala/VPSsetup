#!/usr/bin/env bash
# Vendored upstream skillpacks: full on-disk trees, version metadata, licenses,
# installer wiring, and lean skill-only copies into harness directories.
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
declare -A expect_skill_md=(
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
    [[ -d "$pack_dir" ]] || fail "skillpacks/$pack is missing"
    [[ -f "$pack_dir/LICENSE" ]] || fail "skillpacks/$pack/LICENSE is missing"
    [[ -f "$pack_dir/UPSTREAM.json" ]] || fail "skillpacks/$pack/UPSTREAM.json is missing"
    [[ -f "$pack_dir/README.md" ]] || fail "skillpacks/$pack/README.md is missing"
    [[ ! -d "$pack_dir/.git" ]] || fail "skillpacks/$pack still contains .git"
    grep -q "${expect_license[$pack]}" "$pack_dir/LICENSE" "$pack_dir/UPSTREAM.json" \
        || fail "$pack license attribution is missing"
    python3 - "$pack_dir" "$pack" "${expect_commit[$pack]}" "${expect_license[$pack]}" \
        "${expect_skills[$pack]}" "${expect_skill_md[$pack]}" "$versions" <<'PY'
import hashlib, json, os, sys
from pathlib import Path

pack_dir = Path(sys.argv[1])
pack, commit, license_name, skill_count, skill_md_count, versions_path = sys.argv[2:8]
data = json.load(open(pack_dir / "UPSTREAM.json", encoding="utf-8"))
required = (
    "pack", "pack_version", "upstream_url", "upstream_subdir",
    "upstream_commit", "upstream_tag", "license", "skill_count",
    "skill_md_count", "file_count", "tree_sha256", "vendored_date",
    "full_parity",
)
missing = [key for key in required if key not in data]
if missing:
    raise SystemExit(f"{pack_dir}/UPSTREAM.json missing {missing}")
if data["pack"] != pack:
    raise SystemExit(f"{pack} pack is {data['pack']}")
if data["upstream_commit"] != commit:
    raise SystemExit(f"{pack} commit is {data['upstream_commit']}, expected {commit}")
if data["license"] != license_name:
    raise SystemExit(f"{pack} license is {data['license']}, expected {license_name}")
if int(data["skill_count"]) != int(skill_count):
    raise SystemExit(f"{pack} skill_count is {data['skill_count']}, expected {skill_count}")
if int(data["skill_md_count"]) != int(skill_md_count):
    raise SystemExit(f"{pack} skill_md_count is {data['skill_md_count']}, expected {skill_md_count}")
if data.get("full_parity") is not True:
    raise SystemExit(f"{pack} UPSTREAM.json does not record full_parity")
if not str(data["upstream_url"]).startswith("https://github.com/"):
    raise SystemExit(f"{pack} upstream_url is not a GitHub URL")
if pack == "pstack" and data["upstream_subdir"] != "pstack":
    raise SystemExit("pstack upstream_subdir must be pstack")

entries = []
for dirpath, dirnames, filenames in os.walk(pack_dir, followlinks=False):
    dirnames[:] = [d for d in dirnames if d != ".git"]
    rel_dir = os.path.relpath(dirpath, pack_dir)
    for name in dirnames:
        path = Path(dirpath) / name
        rel = name if rel_dir == "." else f"{rel_dir}/{name}"
        if path.is_symlink():
            entries.append(("L", rel.replace("\\", "/"), os.readlink(path)))
    for name in filenames:
        if name == "UPSTREAM.json" and rel_dir == ".":
            continue
        path = Path(dirpath) / name
        rel = name if rel_dir == "." else f"{rel_dir}/{name}"
        rel = rel.replace("\\", "/")
        if path.is_symlink():
            entries.append(("L", rel, os.readlink(path)))
        elif path.is_file():
            digest = hashlib.sha256(path.read_bytes()).hexdigest()
            mode = oct(path.stat().st_mode & 0o777)
            entries.append(("F", rel, f"{mode}:{digest}"))
entries.sort(key=lambda item: item[1])
blob = "".join(f"{kind}\t{rel}\t{payload}\n" for kind, rel, payload in entries)
file_count = sum(1 for kind, _, _ in entries if kind == "F")
tree_sha = hashlib.sha256(blob.encode()).hexdigest()
if int(data["file_count"]) != file_count:
    raise SystemExit(f"{pack} file_count is {data['file_count']}, tree has {file_count}")
if data["tree_sha256"] != tree_sha:
    raise SystemExit(f"{pack} tree_sha256 does not match the vendored tree")
found_md = sum(1 for path in pack_dir.rglob("SKILL.md") if path.is_file())
if found_md != int(skill_md_count):
    raise SystemExit(f"{pack} has {found_md} SKILL.md files, expected {skill_md_count}")
versions = Path(versions_path).read_text(encoding="utf-8")
if commit not in versions or tree_sha not in versions:
    raise SystemExit(f"VERSIONS.tsv does not pin {pack} to {commit} / {tree_sha}")
print(f"PASS: {pack} UPSTREAM.json matches the pin and full tree")
PY
    grep -q "${expect_commit[$pack]}" "$versions" || fail "VERSIONS.tsv does not pin $pack to ${expect_commit[$pack]}"
    grep -q "${expect_flag[$pack]}" "$ROOT/bootstrap.env" || fail "bootstrap.env is missing ${expect_flag[$pack]}"
    grep -q "${expect_flag[$pack]}" "$ROOT/vps-skillpacks.sh" || fail "vps-skillpacks.sh is missing ${expect_flag[$pack]}"
    grep -q "$pack" "$ROOT/lib/vps-menu.sh" || fail "menu does not list $pack"
    grep -q "$pack" "$ROOT/README_Skillpacks.md" || fail "README_Skillpacks.md does not document $pack"
done

# Full upstream parity: non-skill files stay in the pack share.
[[ -d "$ROOT/skillpacks/security-audit/bench" ]] || fail "security-audit is missing upstream bench/"
[[ -d "$ROOT/skillpacks/security-audit/containers" ]] || fail "security-audit is missing upstream containers/"
[[ -f "$ROOT/skillpacks/security-audit/bench/audit-variants/lean/SKILL.md" ]] \
    || fail "security-audit bench fixture SKILL.md is missing"
[[ -d "$ROOT/skillpacks/elephant-goldfish/site" ]] || fail "elephant-goldfish is missing upstream site/"
[[ -d "$ROOT/skillpacks/elephant-goldfish/docs" ]] || fail "elephant-goldfish is missing upstream docs/"
[[ -d "$ROOT/skillpacks/elephant-goldfish/resources" ]] || fail "elephant-goldfish is missing upstream resources/"
[[ -d "$ROOT/skillpacks/elephant-goldfish/agents" ]] || fail "elephant-goldfish is missing upstream agents/"
[[ -d "$ROOT/skillpacks/pstack/docs/guide/images" ]] || fail "pstack is missing guide images"
[[ -f "$ROOT/skillpacks/pstack/assets/logo.png" ]] || fail "pstack is missing assets/logo.png"
[[ -d "$ROOT/skillpacks/agent-skills/evals" ]] || fail "agent-skills is missing upstream evals/"
[[ -d "$ROOT/skillpacks/agent-skills/docs" ]] || fail "agent-skills is missing upstream docs/"
[[ -L "$ROOT/skillpacks/agent-skills/.opencode/skills" ]] || fail "agent-skills is missing the upstream .opencode/skills symlink"
[[ -d "$ROOT/skillpacks/obsidian-skills/plugins/obsidian/skills" ]] \
    || fail "obsidian-skills is missing plugins/obsidian/skills"
echo "PASS: vendored packs keep complete upstream trees"

if grep -E 'github.com/(addyosmani/agent-skills|cloudflare/security-audit-skill|obsidianmd/obsidian-skills|google/elephant-goldfish-model|cursor/plugins)' "$ROOT/vps-skillpacks.sh"; then
    fail "vps-skillpacks.sh still clones an unpinned upstream skill URL"
fi
grep -q 'VERSIONS.tsv' "$ROOT/README_Skillpacks.md" || fail "README_Skillpacks.md does not describe VERSIONS.tsv"
grep -q 'vps_vendored_skill_dirs' "$ROOT/vps-skillpacks.sh" \
    || fail "vps-skillpacks.sh does not copy lean skill directories"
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
[[ "${SKILLPACK_AGENT_SKILLS:-0}" == 0 && "${SKILLPACK_PSTACK:-0}" == 0 && "${SKILLPACK_PQC:-0}" == 0 ]]
VPS_PRESET=dev vps_apply_preset dev
[[ "${SKILLPACK_SECURITY_AUDIT:-0}" == 0 && "${SKILLPACK_OBSIDIAN:-0}" == 0 && "${SKILLPACK_PQC:-0}" == 0 ]]
VPS_PRESET=full-ai vps_apply_preset full-ai
[[ "${INSTALL_SKILLPACKS}" == "icsds-core vps-ops" ]]
[[ "${SKILLPACK_EGM:-0}" == 0 && "${SKILLPACK_AGENT_SKILLS:-0}" == 0 && "${SKILLPACK_PQC:-0}" == 0 ]]
echo "PASS: presets leave the five vendored upstream packs off"

vps_menu_sync_from_selection packs "icsds-core agent-skills pstack pqc"
[[ " ${INSTALL_SKILLPACKS} " == *" agent-skills "* ]]
[[ " ${INSTALL_SKILLPACKS} " == *" pstack "* ]]
[[ "${SKILLPACK_AGENT_SKILLS}" == 1 && "${SKILLPACK_PSTACK}" == 1 ]]
[[ "${SKILLPACK_SECURITY_AUDIT}" == 0 ]]
[[ "${SKILLPACK_PQC}" == 1 ]]
echo "PASS: the skillpack checklist can select the vendored upstream packs"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
home="$tmp/home"
mkdir -p "$home"
export VPS_SKILLPACK_STATE="$tmp/installed.tsv"
INSTALL_CLAUDE_CODE=1
INSTALL_CODEX=0
INSTALL_GEMINI_CLI=0
INSTALL_OPENCODE=0
INSTALL_CRUSH_CLI=0
INSTALL_VIBECODE_CRUSH=0
INSTALL_TMUXAI=0
unset VPS_USER

# Existing starter packs still install through the lean skill finder.
while IFS= read -r skill; do
    [[ -n "$skill" ]] || continue
    vps_install_owned_skill icsds-core "$skill" "$home/.claude/skills" vendored
done < <(vps_vendored_skill_dirs "$ROOT/skillpacks/icsds-core")
[[ -f "$home/.claude/skills/icsds-envelope/SKILL.md" ]]
echo "PASS: icsds-core still installs through the lean skill finder"

for pack in "${packs[@]}"; do
    mapfile -t skill_dirs < <(vps_vendored_skill_dirs "$ROOT/skillpacks/$pack")
    [[ "${#skill_dirs[@]}" == "${expect_skills[$pack]}" ]] \
        || fail "$pack lean skill count is ${#skill_dirs[@]}, expected ${expect_skills[$pack]}"
    for skill in "${skill_dirs[@]}"; do
        vps_install_owned_skill "$pack" "$skill" "$home/.claude/skills" vendored
    done
done
[[ -f "$home/.claude/skills/using-agent-skills/SKILL.md" ]]
[[ -f "$home/.claude/skills/security-audit/SKILL.md" ]]
[[ -f "$home/.claude/skills/obsidian-markdown/SKILL.md" ]]
[[ -f "$home/.claude/skills/egm/SKILL.md" ]]
[[ -f "$home/.claude/skills/egm-in-chat/SKILL.md" ]]
[[ -f "$home/.claude/skills/poteto-mode/SKILL.md" ]]
[[ -f "$home/.claude/skills/setup-benny/SKILL.md" ]]
echo "PASS: vendored upstream skills copy from the local skillpacks tree"

# Harness directories must stay lean: no pack-level reference trees.
for banned in bench containers site docs evals agents assets LICENSE UPSTREAM.json README.md VERSIONS.tsv lean; do
    if [[ -e "$home/.claude/skills/$banned" ]]; then
        fail "harness skills directory contains non-skill path $banned"
    fi
done
if find "$home/.claude/skills" -name logo.png -o -name '*.jpg' | grep -q .; then
    fail "harness skills directory contains pack guide images"
fi
[[ ! -d "$home/.claude/skills/security-audit/../bench" ]]
echo "PASS: harness install copies lean skill directories only"
