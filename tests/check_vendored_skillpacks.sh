#!/usr/bin/env bash
# Vendored upstream skillpacks: pack-root full trees, version metadata,
# licenses, installer wiring, lean harness copies, and SKILLPACK_SOURCE modes.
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
    [[ ! -d "$pack_dir/upstream" ]] || fail "skillpacks/$pack still nests the tree under upstream/"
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
    lean_count="$(vps_vendored_skill_dirs "$pack_dir" | wc -l)"
    [[ "$lean_count" == "${expect_skills[$pack]}" ]] \
        || fail "$pack lean skill count is $lean_count, expected ${expect_skills[$pack]}"
done

[[ -d "$ROOT/skillpacks/security-audit/bench" ]] || fail "security-audit is missing bench/"
[[ -d "$ROOT/skillpacks/security-audit/containers" ]] || fail "security-audit is missing containers/"
[[ -f "$ROOT/skillpacks/security-audit/bench/audit-variants/lean/SKILL.md" ]] \
    || fail "security-audit bench fixture SKILL.md is missing"
[[ -d "$ROOT/skillpacks/elephant-goldfish/site" ]] || fail "elephant-goldfish is missing site/"
[[ -d "$ROOT/skillpacks/elephant-goldfish/docs" ]] || fail "elephant-goldfish is missing docs/"
[[ -d "$ROOT/skillpacks/elephant-goldfish/resources" ]] || fail "elephant-goldfish is missing resources/"
[[ -d "$ROOT/skillpacks/elephant-goldfish/agents" ]] || fail "elephant-goldfish is missing agents/"
[[ -d "$ROOT/skillpacks/pstack/docs/guide/images" ]] || fail "pstack is missing guide images"
[[ -f "$ROOT/skillpacks/pstack/assets/logo.png" ]] || fail "pstack is missing assets/logo.png"
[[ -d "$ROOT/skillpacks/agent-skills/evals" ]] || fail "agent-skills is missing evals/"
[[ -d "$ROOT/skillpacks/agent-skills/docs" ]] || fail "agent-skills is missing docs/"
[[ -L "$ROOT/skillpacks/agent-skills/.opencode/skills" ]] || fail "agent-skills is missing the upstream .opencode/skills symlink"
[[ -d "$ROOT/skillpacks/obsidian-skills/plugins/obsidian/skills" ]] \
    || fail "obsidian-skills is missing plugins/obsidian/skills"
echo "PASS: vendored packs keep complete upstream trees at the pack root"

# Extra categorized packs stay off by default. Their trees, pins, and lean
# install counts still have to match VERSIONS.tsv and categories.tsv.
# shellcheck disable=SC1091
source "$ROOT/lib/vps-category-skills.sh"
[[ -f "$ROOT/skillpacks/categories.tsv" ]] || fail "skillpacks/categories.tsv is missing"
declare -A category_commit=(
    [superpowers]=522986dabe61efd8bee711a6ffe30df679cf6195
    [ponytail]=4b36f09c2754e7663f93afe1ee8b79b684e59356
    [planning-with-files]=c4f7d19c38c5459c7e37c4ac66399a403963338a
    [i-have-adhd]=8347fdd7968f65f25748708f3baa59626b42dce5
    [prompt-master]=b9f82f6173b93bc6a2663c131262aa49150ca045
    [marketingskills]=52e78c716af775e50b80f72025413872aa0b09b5
    [anthropic-skills]=719bc4d770751e89b8937629f83a2f87bcdef070
    [stitch-skills]=2c93fbcf00bfde9b02b8f7322a1148cdd6cba02a
    [brag]=06379432a9243c951dfcc051153be18d2d261044
    [understand-anything]=526d0b2a29bb4d63855e4f11e1bb2d9f6d219370
)
declare -A category_license=(
    [superpowers]=MIT
    [ponytail]=MIT
    [planning-with-files]=MIT
    [i-have-adhd]=MIT
    [prompt-master]=MIT
    [marketingskills]=MIT
    [anthropic-skills]=Apache-2.0
    [stitch-skills]=Apache-2.0
    [brag]=MIT
    [understand-anything]=MIT
)
declare -A category_lean=(
    [superpowers]=15
    [ponytail]=7
    [planning-with-files]=1
    [i-have-adhd]=1
    [prompt-master]=1
    [marketingskills]=53
    [anthropic-skills]=18
    [stitch-skills]=13
    [brag]=2
    [understand-anything]=10
)
for pack in superpowers ponytail planning-with-files i-have-adhd prompt-master \
    marketingskills anthropic-skills stitch-skills brag understand-anything; do
    grep -q $'^'"$pack"$'\t' "$manifest" || fail "manifest is missing $pack"
    grep -q $'^'"$pack"$'\t' "$versions" || fail "VERSIONS.tsv is missing $pack"
    grep -q $'\t'"$pack"$'\t' "$ROOT/skillpacks/categories.tsv" || fail "categories.tsv is missing $pack"
    pack_dir="$ROOT/skillpacks/$pack"
    [[ -d "$pack_dir" ]] || fail "skillpacks/$pack is missing"
    [[ -f "$pack_dir/LICENSE" ]] || fail "skillpacks/$pack/LICENSE is missing"
    [[ -f "$pack_dir/UPSTREAM.json" ]] || fail "skillpacks/$pack/UPSTREAM.json is missing"
    [[ ! -d "$pack_dir/.git" ]] || fail "skillpacks/$pack still contains .git"
    python3 - "$pack_dir" "$pack" "${category_commit[$pack]}" "${category_license[$pack]}" "$versions" <<'PY'
import hashlib, json, os, sys
from pathlib import Path

pack_dir = Path(sys.argv[1])
pack, commit, license_name, versions_path = sys.argv[2:6]
data = json.load(open(pack_dir / "UPSTREAM.json", encoding="utf-8"))
if data["upstream_commit"] != commit:
    raise SystemExit(f"{pack} commit is {data['upstream_commit']}, expected {commit}")
if data["license"] != license_name:
    raise SystemExit(f"{pack} license is {data['license']}, expected {license_name}")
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
versions = Path(versions_path).read_text(encoding="utf-8")
if commit not in versions or tree_sha not in versions:
    raise SystemExit(f"VERSIONS.tsv does not pin {pack} to {commit} / {tree_sha}")
print(f"PASS: {pack} category pack matches the pin and vendored tree")
PY
    lean_count="$(vps_category_pack_skill_dirs "$pack" "$pack_dir" | wc -l)"
    [[ "$lean_count" == "${category_lean[$pack]}" ]] \
        || fail "$pack lean skill count is $lean_count, expected ${category_lean[$pack]}"
done
[[ ! -d "$ROOT/skillpacks/anthropic-skills/skills/doc-coauthoring" ]] \
    || fail "anthropic-skills still vendors unlicensed doc-coauthoring"
[[ -d "$ROOT/skillpacks/vps-native-guides/motion-stack-picker" ]] \
    || fail "native motion-stack-picker guide is missing"
[[ -d "$ROOT/skillpacks/vps-native-guides/multi-model-prompting" ]] \
    || fail "native multi-model-prompting guide is missing"
grep -q 'SKILLPACK_WORKFLOW_PLUS' "$ROOT/bootstrap.env" || fail "bootstrap.env is missing SKILLPACK_WORKFLOW_PLUS"
grep -q 'vps-category-skills.sh' "$ROOT/vps-init.sh" || fail "vps-init.sh does not copy vps-category-skills.sh"
echo "PASS: extra category skillpacks keep pinned trees and lean install counts"

grep -q 'SKILLPACK_SOURCE' "$ROOT/bootstrap.env" || fail "bootstrap.env is missing SKILLPACK_SOURCE"
grep -q 'SKILLPACK_SOURCE' "$ROOT/vps-init.sh" || fail "vps-init.sh is missing SKILLPACK_SOURCE"
grep -q -- '--source' "$ROOT/vps-init.sh" || fail "vps-init.sh is missing --source"
grep -q -- '--source' "$ROOT/vps-skillpacks.sh" || fail "vps-skillpacks.sh is missing --source"
grep -q 'SKILLPACK_SOURCE' "$ROOT/README_Skillpacks.md" || fail "README_Skillpacks.md does not document SKILLPACK_SOURCE"
grep -q 'SKILLPACK_SOURCE' "$ROOT/README.md" || fail "README.md does not document SKILLPACK_SOURCE"
grep -q 'upstream-latest' "$ROOT/README_Skillpacks.md" || fail "README_Skillpacks.md does not document upstream-latest"
grep -q 'VERSIONS.tsv' "$ROOT/README_Skillpacks.md" || fail "README_Skillpacks.md does not describe VERSIONS.tsv"
grep -q 'vps_vendored_skill_dirs' "$ROOT/vps-skillpacks.sh" \
    || fail "vps-skillpacks.sh does not copy lean skill directories"
vps_skillpack_source_ok vendored || fail "vendored is not an accepted source mode"
vps_skillpack_source_ok upstream || fail "upstream is not an accepted source mode"
vps_skillpack_source_ok upstream-latest || fail "upstream-latest is not an accepted source mode"
vps_skillpack_source_ok github && fail "github should not be an accepted source mode"
echo "PASS: source modes, metadata, licenses, flags, and docs are wired"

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

run_install() {
    local source_mode="$1" out="$2" err="$3"
    shift 3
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
        SKILLPACK_SOURCE="$source_mode" \
        "$@" \
        bash "$ROOT/vps-skillpacks.sh" --source "$source_mode" >"$out" 2>"$err" \
        || { cat "$out" "$err" >&2; fail "vps-skillpacks.sh failed in $source_mode mode"; }
}

assert_lean_install() {
    local skills="$home/.claude/skills"
    sudo test -f "$skills/using-agent-skills/SKILL.md" || fail "agent-skills did not install using-agent-skills"
    sudo test -f "$skills/security-audit/SKILL.md" || fail "security-audit did not install security-audit"
    if sudo test -e "$skills/lean"; then
        fail "security-audit installed the bench fixture skill lean"
    fi
    sudo test -f "$skills/obsidian-markdown/SKILL.md" || fail "obsidian-skills did not install obsidian-markdown"
    sudo test -f "$skills/egm/SKILL.md" || fail "elephant-goldfish did not install egm"
    sudo test -f "$skills/poteto-mode/SKILL.md" || fail "pstack did not install poteto-mode"
    for banned in bench containers site assets docs evals upstream references agents commands resources scripts plugins lean; do
        if sudo test -e "$skills/$banned"; then
            fail "harness skills directory contains non-skill path $banned"
        fi
    done
    sudo test -d "$share/security-audit/bench" || fail "share lost security-audit bench/"
    sudo test -d "$share/security-audit/containers" || fail "share lost security-audit containers/"
    sudo test -d "$share/elephant-goldfish/site" || fail "share lost elephant-goldfish site/"
    sudo test -f "$share/pstack/assets/logo.png" || fail "share lost pstack logo"
    sudo test -f "$share/pstack/docs/guide/images/router.jpg" || fail "share lost pstack guide images"
    sudo test -f "$share/security-audit/UPSTREAM.json" || fail "share lost security-audit UPSTREAM.json"
    if sudo find "$skills/security-audit" -path '*/bench/*' | grep -q .; then
        fail "security-audit skill directory contains bench files"
    fi
    if sudo find "$skills" -name 'logo.png' | grep -q .; then
        fail "harness skills directory contains pstack logo.png"
    fi
}

assert_source_record() {
    local mode="$1" pack commit
    sudo test -f "$tmp/sources.tsv" || fail "sources.tsv was not written"
    for pack in "${packs[@]}"; do
        sudo grep -q $'^'"$pack"$'\t'"$mode"$'\t' "$tmp/sources.tsv" \
            || fail "sources.tsv does not record $pack as $mode"
        commit="$(sudo awk -F '\t' -v pack="$pack" '$1==pack {print $3; exit}' "$tmp/sources.tsv")"
        [[ -n "$commit" ]] || fail "sources.tsv is missing a commit for $pack"
        if [[ "$mode" == "vendored" || "$mode" == "upstream" ]]; then
            [[ "$commit" == "${expect_commit[$pack]}" || "$commit" == "${mock_commit[$pack]:-}" ]] \
                || fail "$pack $mode commit is $commit"
        fi
    done
}

declare -A mock_commit=()

run_install vendored "$tmp/install.out" "$tmp/install.err"
assert_lean_install
assert_source_record vendored
echo "PASS: vendored mode copies lean skills and keeps full parity in the share"

# Offline upstream mock: bare repos of the vendored trees, with pstack under
# its recorded subdirectory. CI stays deterministic and does not contact GitHub.
mirror="$tmp/mirror"
mkdir -p "$mirror"
for pack in "${packs[@]}"; do
    work="$tmp/mock-$pack"
    mkdir -p "$work"
    if [[ "$pack" == "pstack" ]]; then
        mkdir -p "$work/pstack"
        cp -a "$ROOT/skillpacks/$pack/." "$work/pstack/"
        rm -f "$work/pstack/UPSTREAM.json"
    else
        cp -a "$ROOT/skillpacks/$pack/." "$work/"
        rm -f "$work/UPSTREAM.json"
    fi
    git -C "$work" init -q
    git -C "$work" add -A
    git -C "$work" -c user.name=vpssetup -c user.email=vpssetup@example.invalid commit -q -m "mock $pack"
    mock_commit[$pack]="$(git -C "$work" rev-parse HEAD)"
    git clone -q --bare "$work" "$mirror/$pack.git"
    python3 - "$share/$pack/UPSTREAM.json" "${mock_commit[$pack]}" <<'PY'
import json, sys
path, commit = sys.argv[1:3]
data = json.load(open(path, encoding="utf-8"))
data["upstream_commit"] = commit
json.dump(data, open(path, "w", encoding="utf-8"), indent=2)
open(path, "a", encoding="utf-8").write("\n")
PY
done

# Drop the vendored trees so upstream mode must clone the mock.
for pack in "${packs[@]}"; do
    rm -rf "$share/$pack"
    mkdir -p "$share/$pack"
    python3 - "$ROOT/skillpacks/$pack/UPSTREAM.json" "$share/$pack/UPSTREAM.json" "${mock_commit[$pack]}" <<'PY'
import json, sys
src, dest, commit = sys.argv[1:4]
data = json.load(open(src, encoding="utf-8"))
data["upstream_commit"] = commit
json.dump(data, open(dest, "w", encoding="utf-8"), indent=2)
open(dest, "a", encoding="utf-8").write("\n")
PY
done
sudo rm -rf "$home/.claude/skills"
sudo rm -f "$tmp/installed.tsv" "$tmp/sources.tsv"
: > "$tmp/installed.tsv"

run_install upstream "$tmp/upstream.out" "$tmp/upstream.err" \
    VPS_SKILLPACK_UPSTREAM_MIRROR="$mirror"
assert_lean_install
assert_source_record upstream
echo "PASS: upstream mode clones the recorded pin from the offline mock"

# A later mock commit proves upstream-latest follows HEAD, not the pin.
for pack in "${packs[@]}"; do
    work="$tmp/mock-$pack"
    marker="$work/LATEST_MARKER"
    [[ "$pack" == "pstack" ]] && marker="$work/pstack/LATEST_MARKER"
    printf 'latest\n' > "$marker"
    git -C "$work" add -A
    git -C "$work" -c user.name=vpssetup -c user.email=vpssetup@example.invalid commit -q -m "latest $pack"
    branch="$(git -C "$work" rev-parse --abbrev-ref HEAD)"
    git -C "$work" push -q "$mirror/$pack.git" "HEAD:refs/heads/$branch"
done
sudo rm -rf "$home/.claude/skills"
sudo rm -f "$tmp/installed.tsv" "$tmp/sources.tsv"
: > "$tmp/installed.tsv"
run_install upstream-latest "$tmp/latest.out" "$tmp/latest.err" \
    VPS_SKILLPACK_UPSTREAM_MIRROR="$mirror"
assert_lean_install
assert_source_record upstream-latest
for pack in "${packs[@]}"; do
    sudo test -f "$share/$pack/LATEST_MARKER" || fail "upstream-latest did not refresh $pack from HEAD"
done
echo "PASS: upstream-latest clones the mock default branch and keeps lean harness installs"
