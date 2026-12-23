#!/usr/bin/env bash
# Vendored optional harnesses: pins, hashes, installer wiring, HARNESS_SOURCE
# fallback, and PI_ROAM_MODE manual/auto localhost user units.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$ROOT/lib/vps-harnesses.sh"
# shellcheck disable=SC1091
source "$ROOT/lib/vps-menu.sh"
# shellcheck disable=SC1091
source "$ROOT/lib/vps-thirdparty-skills.sh"

fail() {
    echo "FAIL: $*" >&2
    exit 1
}

versions="$ROOT/harnesses/VERSIONS.tsv"
[[ -f "$versions" ]] || fail "harnesses/VERSIONS.tsv is missing"

declare -A expect_commit=(
    [omp]=6259f6795b7c0f28665ff973957047270044e850
    [mini-swe-agent]=eea7bc9f9c5eed05a176203c4eb8734c95d26e1e
    [pi]=968e93846beaa5c881d32ed95dd8b7be072e323f
    [pi-durable]=968e93846beaa5c881d32ed95dd8b7be072e323f
    [pi-roam]=968e93846beaa5c881d32ed95dd8b7be072e323f
)
declare -A expect_flag=(
    [omp]=INSTALL_OMP
    [mini-swe-agent]=INSTALL_MINI_SWE_AGENT
    [pi]=INSTALL_PI
    [pi-durable]=INSTALL_PI_DURABLE
    [pi-roam]=INSTALL_PI_ROAM
)
declare -A expect_mode=(
    [omp]=metadata
    [mini-swe-agent]=full
    [pi]=metadata-only
    [pi-durable]=metadata-only
    [pi-roam]=metadata-only
)

harnesses=(omp mini-swe-agent pi pi-durable pi-roam)

hash_tree() {
    python3 - "$1" "$2" <<'PY'
import hashlib, os, sys
from pathlib import Path

root = Path(sys.argv[1])
skip_upstream = sys.argv[2] == "1"
entries = []
for dirpath, dirnames, filenames in os.walk(root, followlinks=False):
    dirnames[:] = [d for d in dirnames if d != ".git"]
    rel_dir = os.path.relpath(dirpath, root)
    for name in dirnames:
        path = Path(dirpath) / name
        rel = name if rel_dir == "." else f"{rel_dir}/{name}"
        if path.is_symlink():
            entries.append(("L", rel.replace("\\", "/"), os.readlink(path)))
    for name in filenames:
        if skip_upstream and name == "UPSTREAM.json" and rel_dir == ".":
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
print(f"{file_count} {hashlib.sha256(blob.encode()).hexdigest()}")
PY
}

for harness in "${harnesses[@]}"; do
    grep -q $'^'"$harness"$'\t' "$versions" || fail "VERSIONS.tsv is missing $harness"
    meta="$ROOT/harnesses/$harness/UPSTREAM.json"
    [[ -f "$meta" ]] || fail "harnesses/$harness/UPSTREAM.json is missing"
    [[ -f "$ROOT/harnesses/$harness/LICENSE" ]] || fail "harnesses/$harness/LICENSE is missing"
    python3 - "$meta" "$harness" "${expect_commit[$harness]}" "${expect_mode[$harness]}" "$versions" <<'PY'
import json, sys
path, harness, commit, mode, versions_path = sys.argv[1:6]
data = json.load(open(path, encoding="utf-8"))
required = (
    "harness", "version", "tag", "commit", "upstream_url", "fork_url",
    "license", "snapshot_mode", "file_count", "tree_sha256", "snapshot_date",
)
missing = [key for key in required if key not in data]
if missing:
    raise SystemExit(f"{path} missing {missing}")
if data["harness"] != harness:
    raise SystemExit(f"{harness} harness is {data['harness']}")
if data["commit"] != commit:
    raise SystemExit(f"{harness} commit is {data['commit']}, expected {commit}")
if data["license"] != "MIT":
    raise SystemExit(f"{harness} license is {data['license']}")
if data["snapshot_mode"] != mode:
    raise SystemExit(f"{harness} snapshot_mode is {data['snapshot_mode']}, expected {mode}")
if not str(data["upstream_url"]).startswith("https://github.com/"):
    raise SystemExit(f"{harness} upstream_url is not a GitHub URL")
if not str(data["fork_url"]).startswith("https://github.com/MahaKoala/"):
    raise SystemExit(f"{harness} fork_url is not a MahaKoala GitHub URL")
versions = open(versions_path, encoding="utf-8").read()
if commit not in versions or data["tree_sha256"] not in versions:
    raise SystemExit(f"VERSIONS.tsv does not pin {harness}")
print(f"PASS: {harness} UPSTREAM.json matches the pin")
PY
    grep -q "${expect_flag[$harness]}" "$ROOT/bootstrap.env" || fail "bootstrap.env is missing ${expect_flag[$harness]}"
    grep -q "${expect_flag[$harness]}" "$ROOT/vps-init.sh" || fail "vps-init.sh is missing ${expect_flag[$harness]}"
    grep -q "${expect_flag[$harness]}" "$ROOT/vps-tools.sh" || fail "vps-tools.sh is missing ${expect_flag[$harness]}"
    grep -q "${expect_flag[$harness]}" "$ROOT/lib/vps-menu.sh" || fail "menu is missing ${expect_flag[$harness]}"
done

[[ -f "$ROOT/harnesses/omp/SHA256SUMS.txt" ]] || fail "omp SHA256SUMS.txt is missing"
[[ ! -d "$ROOT/harnesses/omp/src" ]] || fail "omp must stay a metadata snapshot"
[[ -f "$ROOT/harnesses/mini-swe-agent/pyproject.toml" ]] || fail "mini-swe-agent snapshot is incomplete"
[[ -f "$ROOT/harnesses/mini-swe-agent/tests/test_data/github_issue.traj.json" ]] \
    || fail "mini-swe-agent tracked traj fixture is missing"
[[ -f "$ROOT/harnesses/pi/SHA256SUMS" ]] || fail "pi SHA256SUMS is missing"
[[ -f "$ROOT/harnesses/pi/LICENSE" ]] || fail "pi LICENSE is missing"
[[ -f "$ROOT/harnesses/pi/UPSTREAM.json" ]] || fail "pi UPSTREAM.json is missing"
[[ ! -d "$ROOT/harnesses/pi/packages" ]] || fail "pi source packages must not be vendored"
[[ ! -d "$ROOT/harnesses/pi/apps" ]] || fail "pi source apps must not be vendored"
[[ ! -d "$ROOT/harnesses/pi/.git" ]] || fail "pi snapshot still contains .git"
pi_files="$(find "$ROOT/harnesses/pi" -type f | wc -l)"
[[ "$pi_files" == 3 ]] || fail "harnesses/pi must contain only LICENSE, SHA256SUMS, and UPSTREAM.json"
if find "$ROOT/harnesses" -name 'client-identity.ts' | grep -q .; then
    fail "vendored harness trees must not contain client-identity.ts"
fi
[[ ! -d "$ROOT/harnesses/mini-swe-agent/.git" ]] || fail "mini-swe-agent snapshot still contains .git"

read -r omp_count omp_hash < <(hash_tree "$ROOT/harnesses/omp" 1)
read -r mini_count mini_hash < <(hash_tree "$ROOT/harnesses/mini-swe-agent" 1)
read -r pi_count pi_hash < <(hash_tree "$ROOT/harnesses/pi" 1)
read -r durable_count durable_hash < <(hash_tree "$ROOT/harnesses/pi-durable" 1)
read -r roam_count roam_hash < <(hash_tree "$ROOT/harnesses/pi-roam" 1)

python3 - "$ROOT" "$omp_count" "$omp_hash" "$mini_count" "$mini_hash" \
    "$pi_count" "$pi_hash" "$durable_count" "$durable_hash" "$roam_count" "$roam_hash" <<'PY'
import json, sys
from pathlib import Path
root = Path(sys.argv[1])
got = {
    "omp": (int(sys.argv[2]), sys.argv[3]),
    "mini-swe-agent": (int(sys.argv[4]), sys.argv[5]),
    "pi": (int(sys.argv[6]), sys.argv[7]),
    "pi-durable": (int(sys.argv[8]), sys.argv[9]),
    "pi-roam": (int(sys.argv[10]), sys.argv[11]),
}
for name, (count, digest) in got.items():
    data = json.load(open(root / "harnesses" / name / "UPSTREAM.json", encoding="utf-8"))
    if int(data["file_count"]) != count:
        raise SystemExit(f"{name} file_count is {data['file_count']}, tree has {count}")
    if data["tree_sha256"] != digest:
        raise SystemExit(f"{name} tree_sha256 does not match the vendored tree")
print("PASS: harness hashes match UPSTREAM.json")
PY

grep -q 'HARNESS_SOURCE' "$ROOT/bootstrap.env" || fail "bootstrap.env is missing HARNESS_SOURCE"
grep -q 'HARNESS_SOURCE="${HARNESS_SOURCE:-upstream}"' "$ROOT/bootstrap.env" \
    || fail "HARNESS_SOURCE default is not upstream"
grep -q 'PI_ROAM_MODE' "$ROOT/bootstrap.env" || fail "bootstrap.env is missing PI_ROAM_MODE"
grep -q 'PI_ROAM_MODE="${PI_ROAM_MODE:-manual}"' "$ROOT/bootstrap.env" \
    || fail "PI_ROAM_MODE default is not manual"
grep -q 'HARNESS_SOURCE' "$ROOT/README.md" || fail "README.md does not document HARNESS_SOURCE"
grep -q 'PI_ROAM_MODE' "$ROOT/README.md" || fail "README.md does not document PI_ROAM_MODE"
grep -q 'pi install npm:pi-roam' "$ROOT/README.md" || fail "README.md does not warn against pi install npm:pi-roam"
grep -q '127.0.0.1:8799' "$ROOT/README.md" || fail "README.md does not document localhost bind"
grep -q 'systemctl --user enable --now pi-roam' "$ROOT/README.md" \
    || fail "README.md does not document switching pi-roam to auto"
grep -q 'systemctl --user disable --now pi-roam' "$ROOT/README.md" \
    || fail "README.md does not document switching pi-roam to manual"
grep -q 'HARNESS_SOURCE' "$ROOT/README_InstallerMenu.md" || fail "menu docs omit HARNESS_SOURCE"
grep -q 'PI_ROAM_MODE' "$ROOT/README_InstallerMenu.md" || fail "menu docs omit PI_ROAM_MODE"
grep -q 'vps-harnesses.sh' "$ROOT/vps-init.sh" || fail "vps-init.sh does not install lib/vps-harnesses.sh"
grep -q 'harnesses' "$ROOT/vps-init.sh" || fail "vps-init.sh does not copy harness snapshots"
grep -q 'vps_install_selected_harnesses' "$ROOT/vps-tools.sh" || fail "vps-tools.sh does not install selected harnesses"
grep -q 'INSTALL_PI_ROAM' "$ROOT/vps-tools.sh" || fail "vps-tools.sh does not pass INSTALL_PI_ROAM"
if grep -R --exclude-dir=.git -nE '(^|[[:space:]])pi install npm:pi-roam' "$ROOT/lib" "$ROOT/vps-tools.sh" "$ROOT/vps-init.sh"; then
    fail "installer scripts must not run pi install npm:pi-roam"
fi
vps_harness_source_ok upstream || fail "upstream is not an accepted harness source"
vps_harness_source_ok fork || fail "fork is not an accepted harness source"
vps_harness_source_ok snapshot || fail "snapshot is not an accepted harness source"
vps_harness_source_ok vendored && fail "vendored should not be an accepted harness source"
vps_pi_roam_mode_ok manual || fail "manual is not an accepted PI_ROAM_MODE"
vps_pi_roam_mode_ok auto || fail "auto is not an accepted PI_ROAM_MODE"
vps_pi_roam_mode_ok always && fail "always should not be an accepted PI_ROAM_MODE"
echo "PASS: harness metadata, flags, docs, and source modes are wired"

VPS_PRESET=minimal vps_apply_preset minimal
[[ "${INSTALL_OMP:-0}" == 0 && "${INSTALL_MINI_SWE_AGENT:-0}" == 0 && "${INSTALL_PI:-0}" == 0 \
    && "${INSTALL_PI_DURABLE:-0}" == 0 && "${INSTALL_PI_ROAM:-0}" == 0 ]] \
    || fail "minimal preset enabled an optional harness"
VPS_PRESET=dev vps_apply_preset dev
[[ "${INSTALL_OMP:-0}" == 0 && "${INSTALL_PI_ROAM:-0}" == 0 ]] || fail "dev preset enabled an optional harness"
VPS_PRESET=full-ai vps_apply_preset full-ai
[[ "${INSTALL_OMP:-0}" == 0 && "${INSTALL_PI:-0}" == 0 && "${INSTALL_PI_ROAM:-0}" == 0 ]] \
    || fail "full-ai preset enabled an optional harness"
echo "PASS: presets leave omp, mini-swe-agent, pi, pi-durable, and pi-roam off"

INSTALL_OMP=1
INSTALL_PI=1
INSTALL_PI_ROAM=1
INSTALL_MINI_SWE_AGENT=0
INSTALL_PI_DURABLE=0
INSTALL_CLAUDE_CODE=0
INSTALL_CODEX=0
INSTALL_GEMINI_CLI=0
INSTALL_OPENCODE=0
INSTALL_CRUSH_CLI=0
INSTALL_VIBECODE_CRUSH=0
INSTALL_TMUXAI=0
home="/tmp/vps-harness-skill-home"
mapfile -t selected < <(vps_selected_harnesses "$home")
[[ " ${selected[*]} " == *" omp "* ]] || fail "INSTALL_OMP=1 did not select omp"
[[ " ${selected[*]} " == *" pi "* ]] || fail "INSTALL_PI=1 did not select pi"
[[ " ${selected[*]} " == *" pi-roam "* ]] || fail "INSTALL_PI_ROAM=1 did not select pi-roam"
mapfile -t dirs < <(vps_harness_skill_dirs "$home")
[[ " ${dirs[*]} " == *"$home/.omp/agent/skills"* ]] || fail "omp skill dir is missing"
[[ " ${dirs[*]} " == *"$home/.pi/agent/skills"* ]] || fail "pi skill dir is missing"
[[ " ${dirs[*]} " == *"$home/.agents/skills"* ]] || fail "pi shared ~/.agents/skills is missing"
[[ " ${dirs[*]} " == *"$home/.config/pi/skills"* ]] || fail "pi-roam skill dir is missing"
echo "PASS: selected harness skill directories match omp, pi, and pi-roam"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fake="$tmp/bin"
mkdir -p "$fake" "$tmp/home" "$tmp/share/omp" "$tmp/log"
cp "$ROOT/harnesses/omp/SHA256SUMS.txt" "$tmp/share/omp/SHA256SUMS.txt"
mkdir -p "$tmp/share/pi" "$tmp/pi-release/pi"
cp "$ROOT/harnesses/pi/SHA256SUMS" "$tmp/share/pi/SHA256SUMS"
printf '#!/bin/sh\necho pi-release\n' > "$tmp/pi-release/pi/pi"
chmod 755 "$tmp/pi-release/pi/pi"
tar -czf "$tmp/pi-linux-x64.tar.gz" -C "$tmp/pi-release" pi
tar -czf "$tmp/pi-linux-arm64.tar.gz" -C "$tmp/pi-release" pi
pi_x64_sha="$(sha256sum "$tmp/pi-linux-x64.tar.gz" | awk '{print $1}')"
pi_arm_sha="$(sha256sum "$tmp/pi-linux-arm64.tar.gz" | awk '{print $1}')"
awk -v x64="$pi_x64_sha" -v arm="$pi_arm_sha" '
    $2=="pi-linux-x64.tar.gz" {$1=x64}
    $2=="pi-linux-arm64.tar.gz" {$1=arm}
    {print}
' "$tmp/share/pi/SHA256SUMS" > "$tmp/share/pi/SHA256SUMS.new"
mv "$tmp/share/pi/SHA256SUMS.new" "$tmp/share/pi/SHA256SUMS"
# Tests verify a tiny stand-in binary against a rewritten sums file.
printf 'omp-fake-binary\n' > "$tmp/omp-linux-x64"
fake_sha="$(sha256sum "$tmp/omp-linux-x64" | awk '{print $1}')"
awk -v sha="$fake_sha" 'BEGIN{OFS="  "} $2=="omp-linux-x64"{$1=sha} {print}' \
    "$tmp/share/omp/SHA256SUMS.txt" > "$tmp/share/omp/SHA256SUMS.txt.new"
mv "$tmp/share/omp/SHA256SUMS.txt.new" "$tmp/share/omp/SHA256SUMS.txt"

cat > "$fake/curl" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
log="${VPS_HARNESS_TEST_LOG:?}"
url=""
dest=""
args=("$@")
i=0
while [[ $i -lt ${#args[@]} ]]; do
    case "${args[$i]}" in
        -o) dest="${args[$((i+1))]}"; i=$((i+2)); continue ;;
        -fsSL|-fLsS|-f|-s|-S|-L) i=$((i+1)); continue ;;
        --retry|--connect-timeout|--max-time) i=$((i+2)); continue ;;
        --retry) i=$((i+2)); continue ;;
        http*|https*) url="${args[$i]}" ;;
    esac
    i=$((i+1))
done
printf 'curl %s\n' "$url" >> "$log"
fail_pat="${VPS_HARNESS_CURL_FAIL:-}"
if [[ -n "$fail_pat" && "$url" == *"$fail_pat"* ]]; then
    exit 22
fi
if [[ -n "${VPS_HARNESS_CURL_FAIL2:-}" && "$url" == *"${VPS_HARNESS_CURL_FAIL2}"* ]]; then
    exit 22
fi
if [[ "$url" == *"/MahaKoala/"* && "${VPS_HARNESS_FORK_OK:-0}" != 1 ]]; then
    exit 22
fi
body=""
case "$url" in
    *omp.sh/install*)
        body='#!/bin/sh
mkdir -p "$HOME/.local/bin"
printf "#!/bin/sh\\necho omp-official\\n" > "$HOME/.local/bin/omp"
chmod 755 "$HOME/.local/bin/omp"
'
        ;;
    *pi.dev/roam/install.sh*)
        body='#!/bin/sh
mkdir -p "$HOME/.local/bin"
printf "#!/bin/sh\\necho pi-roam\\n" > "$HOME/.local/bin/pi-roam"
chmod 755 "$HOME/.local/bin/pi-roam"
'
        ;;
    *pi.dev/install.sh*)
        body='#!/bin/sh
mkdir -p "$HOME/.local/bin"
printf "#!/bin/sh\\necho pi\\n" > "$HOME/.local/bin/pi"
chmod 755 "$HOME/.local/bin/pi"
'
        ;;
    *omp-linux-x64*|*omp-linux-arm64*|*omp-linux-musl-x64*|*omp-linux-musl-arm64*)
        if [[ -n "$dest" && "$dest" != /dev/null ]]; then
            cat "${VPS_HARNESS_OMP_BIN:?}" > "$dest"
            exit 0
        fi
        cat "${VPS_HARNESS_OMP_BIN:?}"
        exit 0
        ;;
    *pi-linux-x64.tar.gz*)
        if [[ -n "$dest" && "$dest" != /dev/null ]]; then
            cat "${VPS_HARNESS_PI_X64:?}" > "$dest"
            exit 0
        fi
        cat "${VPS_HARNESS_PI_X64:?}"
        exit 0
        ;;
    *pi-linux-arm64.tar.gz*)
        if [[ -n "$dest" && "$dest" != /dev/null ]]; then
            cat "${VPS_HARNESS_PI_ARM:?}" > "$dest"
            exit 0
        fi
        cat "${VPS_HARNESS_PI_ARM:?}"
        exit 0
        ;;
    *github.com/MahaKoala/*|*github.com/SWE-agent/*|*github.com/earendil-works/*|*github.com/can1357/*)
        body="ok"
        ;;
    *)
        body="ok"
        ;;
esac
if [[ -n "$dest" && "$dest" != /dev/null ]]; then
    printf '%s' "$body" > "$dest"
elif [[ -z "$dest" ]]; then
    printf '%s' "$body"
fi
exit 0
EOF

cat > "$fake/npm" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf 'npm %s\n' "$*" >> "${VPS_HARNESS_TEST_LOG:?}"
if [[ "${VPS_HARNESS_NPM_FAIL:-0}" == 1 ]]; then
    exit 1
fi
prefix=""
spec=""
args=("$@")
i=0
while [[ $i -lt ${#args[@]} ]]; do
    case "${args[$i]}" in
        --prefix) prefix="${args[$((i+1))]}"; i=$((i+2)); continue ;;
        --ignore-scripts|-g|install|i) i=$((i+1)); continue ;;
        *) spec="${args[$i]}" ;;
    esac
    i=$((i+1))
done
mkdir -p "$HOME/.local/bin"
if [[ "$spec" == *"pi-coding-agent"* || "$spec" == *"coding-agent"* || "$spec" == *"/pi.git"* ]]; then
    printf '#!/bin/sh\necho pi\n' > "$HOME/.local/bin/pi"
    chmod 755 "$HOME/.local/bin/pi"
fi
if [[ "$spec" == *"pi-durable"* || "$spec" == *"packages/durable"* ]]; then
    dest="${prefix:-$HOME/.local/share/pi-durable}"
    mkdir -p "$dest/node_modules/@earendil-works/pi-durable"
    printf '{}\n' > "$dest/node_modules/@earendil-works/pi-durable/package.json"
fi
if [[ "$spec" == *"pi-roam"* || "$spec" == *"apps/roam"* ]]; then
    printf '#!/bin/sh\necho pi-roam\n' > "$HOME/.local/bin/pi-roam"
    chmod 755 "$HOME/.local/bin/pi-roam"
fi
exit 0
EOF

cat > "$fake/uv" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf 'uv %s\n' "$*" >> "${VPS_HARNESS_TEST_LOG:?}"
if [[ "${VPS_HARNESS_UV_FAIL:-0}" == 1 ]]; then
    exit 1
fi
mkdir -p "$HOME/.local/bin"
printf '#!/bin/sh\necho mini\n' > "$HOME/.local/bin/mini"
printf '#!/bin/sh\necho mini-swe-agent\n' > "$HOME/.local/bin/mini-swe-agent"
chmod 755 "$HOME/.local/bin/mini" "$HOME/.local/bin/mini-swe-agent"
exit 0
EOF

cat > "$fake/pipx" <<'EOF'
#!/usr/bin/env bash
printf 'pipx %s\n' "$*" >> "${VPS_HARNESS_TEST_LOG:?}"
exit 1
EOF

cat > "$fake/systemctl" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf 'systemctl %s\n' "$*" >> "${VPS_HARNESS_TEST_LOG:?}"
if [[ "${VPS_HARNESS_SYSTEMD:-1}" != 1 ]]; then
    exit 1
fi
exit 0
EOF

cat > "$fake/node" <<'EOF'
#!/usr/bin/env bash
echo v22.24.0
EOF

chmod +x "$fake/curl" "$fake/npm" "$fake/uv" "$fake/pipx" "$fake/systemctl" "$fake/node"

run_install() {
    local home="$1"
    shift
    env -i \
        HOME="$home" \
        PATH="$fake:/usr/bin:/bin" \
        USER=tester \
        VPS_HARNESS_SHARE="$tmp/share" \
        VPS_HARNESS_TEST_LOG="$tmp/log/install.log" \
        VPS_HARNESS_OMP_BIN="$tmp/omp-linux-x64" \
        VPS_HARNESS_PI_X64="$tmp/pi-linux-x64.tar.gz" \
        VPS_HARNESS_PI_ARM="$tmp/pi-linux-arm64.tar.gz" \
        "$@" \
        bash -c 'set -euo pipefail; source "$1"; vps_install_selected_harnesses' _ "$ROOT/lib/vps-harnesses.sh"
}

# Default source is upstream. Official omp installer succeeds.
rm -rf "$tmp/home" "$tmp/log"
mkdir -p "$tmp/home" "$tmp/log"
: > "$tmp/log/install.log"
out="$(run_install "$tmp/home" INSTALL_OMP=1 HARNESS_SOURCE=upstream)"
printf '%s\n' "$out" | grep -q '\[STATUS\] ok|omp|installed from upstream' \
    || fail "upstream omp install did not succeed: $out"
[[ -x "$tmp/home/.local/bin/omp" ]] || fail "omp binary was not installed from upstream"
echo "PASS: HARNESS_SOURCE=upstream installs omp from the official provider"

# Upstream fails, fork is missing, snapshot/binary fallback warns.
rm -rf "$tmp/home" "$tmp/log"
mkdir -p "$tmp/home" "$tmp/log"
: > "$tmp/log/install.log"
out="$(run_install "$tmp/home" INSTALL_OMP=1 HARNESS_SOURCE=upstream \
    VPS_HARNESS_CURL_FAIL=omp.sh VPS_HARNESS_CURL_FAIL2=can1357/oh-my-pi VPS_HARNESS_FORK_OK=1)"
printf '%s\n' "$out" | grep -q '\[STATUS\] warn|omp|upstream failed; falling back to fork' \
    || fail "omp did not warn before fork fallback: $out"
printf '%s\n' "$out" | grep -q '\[STATUS\] ok|omp|installed from fork' \
    || fail "omp fork fallback did not succeed: $out"
echo "PASS: omp falls back from upstream to the MahaKoala fork with a warning"

rm -rf "$tmp/home" "$tmp/log"
mkdir -p "$tmp/home" "$tmp/log"
: > "$tmp/log/install.log"
out="$(run_install "$tmp/home" INSTALL_OMP=1 HARNESS_SOURCE=snapshot)"
printf '%s\n' "$out" | grep -q '\[STATUS\] ok|omp|installed from snapshot' \
    || fail "omp snapshot install did not succeed: $out"
echo "PASS: HARNESS_SOURCE=snapshot installs the checksum-verified omp binary"

rm -rf "$tmp/home" "$tmp/log"
mkdir -p "$tmp/home" "$tmp/log"
: > "$tmp/log/install.log"
out="$(run_install "$tmp/home" INSTALL_OMP=1 HARNESS_SOURCE=upstream \
    VPS_HARNESS_CURL_FAIL=omp.sh VPS_HARNESS_CURL_FAIL2=can1357/oh-my-pi \
    VPS_HARNESS_FORK_OK=0)"
printf '%s\n' "$out" | grep -q 'falling back to fork' \
    || fail "omp did not warn before fork fallback: $out"
printf '%s\n' "$out" | grep -q 'falling back to snapshot' \
    || fail "omp did not warn before snapshot fallback: $out"
echo "PASS: omp warns while falling back from upstream to fork to snapshot"

# mini-swe-agent: upstream PyPI spec, then snapshot path.
rm -rf "$tmp/home" "$tmp/log"
mkdir -p "$tmp/home" "$tmp/log" "$tmp/share/mini-swe-agent"
printf 'name = "mini-swe-agent"\n' > "$tmp/share/mini-swe-agent/pyproject.toml"
: > "$tmp/log/install.log"
out="$(run_install "$tmp/home" INSTALL_MINI_SWE_AGENT=1 HARNESS_SOURCE=upstream)"
printf '%s\n' "$out" | grep -q '\[STATUS\] ok|mini-swe-agent|installed from upstream' \
    || fail "mini-swe-agent upstream install failed: $out"
grep -q 'mini-swe-agent==3.1.0' "$tmp/log/install.log" || fail "mini-swe-agent did not request the pinned upstream version"
echo "PASS: mini-swe-agent installs from upstream by default"

rm -rf "$tmp/home" "$tmp/log"
mkdir -p "$tmp/home" "$tmp/log"
: > "$tmp/log/install.log"
out="$(run_install "$tmp/home" INSTALL_MINI_SWE_AGENT=1 HARNESS_SOURCE=snapshot)"
printf '%s\n' "$out" | grep -q '\[STATUS\] ok|mini-swe-agent|installed from snapshot' \
    || fail "mini-swe-agent snapshot install failed: $out"
grep -q "$tmp/share/mini-swe-agent" "$tmp/log/install.log" || fail "snapshot mini-swe-agent did not install from the share path"
echo "PASS: HARNESS_SOURCE=snapshot installs mini-swe-agent from the vendored tree"

# pi npm pin
rm -rf "$tmp/home" "$tmp/log"
mkdir -p "$tmp/home" "$tmp/log"
: > "$tmp/log/install.log"
out="$(run_install "$tmp/home" INSTALL_PI=1 HARNESS_SOURCE=upstream)"
printf '%s\n' "$out" | grep -q '\[STATUS\] ok|pi|installed from upstream' \
    || fail "pi upstream install failed: $out"
grep -q '@earendil-works/pi-coding-agent@1.11.0' "$tmp/log/install.log" \
    || fail "pi did not install the pinned npm package"
echo "PASS: pi installs the pinned upstream npm package"

rm -rf "$tmp/home" "$tmp/log"
mkdir -p "$tmp/home" "$tmp/log"
: > "$tmp/log/install.log"
out="$(run_install "$tmp/home" INSTALL_PI=1 HARNESS_SOURCE=snapshot)"
printf '%s\n' "$out" | grep -q '\[STATUS\] ok|pi|installed from snapshot' \
    || fail "pi snapshot install failed: $out"
[[ -x "$tmp/home/.local/bin/pi" ]] || fail "pi snapshot did not install the release binary"
grep -q 'pi-linux-' "$tmp/log/install.log" || fail "pi snapshot did not download a pinned release asset"
echo "PASS: HARNESS_SOURCE=snapshot installs the checksum-verified pi release"

rm -rf "$tmp/home" "$tmp/log"
mkdir -p "$tmp/home" "$tmp/log"
: > "$tmp/log/install.log"
out="$(run_install "$tmp/home" INSTALL_PI_DURABLE=1 HARNESS_SOURCE=upstream)"
printf '%s\n' "$out" | grep -q '\[STATUS\] ok|pi-durable|installed from upstream' \
    || fail "pi-durable upstream install failed: $out"
echo "PASS: pi-durable installs as a local library"

# pi-roam manual: unit written, disable --now, never enable.
rm -rf "$tmp/home" "$tmp/log"
mkdir -p "$tmp/home" "$tmp/log"
: > "$tmp/log/install.log"
out="$(run_install "$tmp/home" INSTALL_PI_ROAM=1 HARNESS_SOURCE=upstream PI_ROAM_MODE=manual)"
printf '%s\n' "$out" | grep -q '\[STATUS\] ok|pi-roam|installed from upstream' \
    || fail "pi-roam upstream install failed: $out"
printf '%s\n' "$out" | grep -q 'manual mode' || fail "pi-roam manual mode was not reported: $out"
unit="$tmp/home/.config/systemd/user/pi-roam.service"
[[ -f "$unit" ]] || fail "pi-roam user unit was not written"
grep -q 'pi-roam server --port 8799' "$unit" || fail "pi-roam unit does not start the server on 8799"
grep -q '127.0.0.1' "$unit" || fail "pi-roam unit does not document the localhost bind"
grep -q 'systemctl --user disable --now pi-roam.service' "$tmp/log/install.log" \
    || fail "manual mode did not disable the user unit"
if grep -q 'systemctl --user enable --now pi-roam.service' "$tmp/log/install.log"; then
    fail "manual mode enabled the user unit"
fi
grep -q 'pi.dev/roam/install.sh' "$tmp/log/install.log" || fail "pi-roam did not use the official roam installer"
if grep -q 'npm:pi-roam' "$tmp/log/install.log"; then
    fail "pi-roam install used the unrelated npm:pi-roam package"
fi
echo "PASS: PI_ROAM_MODE=manual writes a localhost unit and leaves it stopped"

# pi-roam auto: enable --now
rm -rf "$tmp/home" "$tmp/log"
mkdir -p "$tmp/home" "$tmp/log"
: > "$tmp/log/install.log"
out="$(run_install "$tmp/home" INSTALL_PI_ROAM=1 HARNESS_SOURCE=upstream PI_ROAM_MODE=auto)"
printf '%s\n' "$out" | grep -q 'auto mode' || fail "pi-roam auto mode was not reported: $out"
grep -q 'systemctl --user daemon-reload' "$tmp/log/install.log" || fail "auto mode did not daemon-reload"
grep -q 'systemctl --user enable --now pi-roam.service' "$tmp/log/install.log" \
    || fail "auto mode did not enable the user unit"
echo "PASS: PI_ROAM_MODE=auto enables and starts the localhost user service"

# systemd user bus unavailable
rm -rf "$tmp/home" "$tmp/log"
mkdir -p "$tmp/home" "$tmp/log"
: > "$tmp/log/install.log"
out="$(run_install "$tmp/home" INSTALL_PI_ROAM=1 HARNESS_SOURCE=upstream PI_ROAM_MODE=auto VPS_HARNESS_SYSTEMD=0)"
printf '%s\n' "$out" | grep -q 'systemd user bus unavailable' \
    || fail "missing systemd user bus did not warn: $out"
[[ -f "$tmp/home/.config/systemd/user/pi-roam.service" ]] || fail "unit missing when systemd is unavailable"
echo "PASS: pi-roam warns and keeps the unit when the systemd user bus is unavailable"

# default PI_ROAM_MODE is manual
rm -rf "$tmp/home" "$tmp/log"
mkdir -p "$tmp/home" "$tmp/log"
: > "$tmp/log/install.log"
out="$(run_install "$tmp/home" INSTALL_PI_ROAM=1 HARNESS_SOURCE=upstream)"
printf '%s\n' "$out" | grep -q 'manual mode' || fail "default PI_ROAM_MODE is not manual: $out"
echo "PASS: PI_ROAM_MODE defaults to manual"

echo "PASS: vendored harness snapshots, fallbacks, and pi-roam start modes"
