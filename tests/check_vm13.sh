#!/usr/bin/env bash
# Regressions from VM acceptance run 13: menu choices, ECC node/hooks,
# archive members, secret persistence, skillpack ownership, and ICSDS.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
# GitHub Actions has no ubuntu user. A failing EXIT trap also replaces the
# script's status, so cleanup keeps the real status and removes root-owned dirs.
VPS_TEST_USER=vpssetuptest
VPS_TEST_USER_CREATED=0
VPS_HIDDEN_NODE=""
if ! id "$VPS_TEST_USER" >/dev/null 2>&1; then
    sudo useradd -m -s /bin/bash "$VPS_TEST_USER"
    VPS_TEST_USER_CREATED=1
fi
opt_save=""
cleanup_vm13() {
    local rc=$?
    if [[ -n "$opt_save" && -d "$opt_save/vps" ]]; then
        sudo rm -rf /opt/vps
        sudo mv "$opt_save/vps" /opt/vps || true
        sudo rm -rf "$opt_save" || true
    fi
    if [[ -n "$VPS_HIDDEN_NODE" && -d "$VPS_HIDDEN_NODE/node" ]]; then
        sudo rm -rf /opt/vps/node
        sudo mv "$VPS_HIDDEN_NODE/node" /opt/vps/node || true
    fi
    sudo rm -rf "$tmp" || true
    sudo rm -f /tmp/optvps-ecc.log || true
    if [[ "$VPS_TEST_USER_CREATED" == 1 ]]; then
        sudo userdel -r "$VPS_TEST_USER" >/dev/null 2>&1 || true
    fi
    exit "$rc"
}
trap cleanup_vm13 EXIT

if grep -n 'vps_menu_plain_screen' "$ROOT/lib/vps-menu.sh" | grep -q '\$('; then
    echo "FAIL: menu screen still runs in a command substitution" >&2
    exit 1
fi

menu_drive() {
    local mode="$1" outdir="$2"
    mkdir -p "$outdir/bin" "$outdir/work"
    if [[ "$mode" == whiptail ]]; then
        cat > "$outdir/bin/whiptail" <<'EOF'
#!/bin/bash
args=("$@")
joined="$*"
if [[ "$joined" == *--yesno* ]]; then
    if [[ "$joined" == *"private template"* || "$joined" == *"hooks"* ]]; then
        exit 1
    fi
    exit 0
fi
if [[ "$joined" == *--msgbox* ]]; then
    exit 0
fi
if [[ "$joined" == *--inputbox* ]]; then
    exit 0
fi
    if [[ "$joined" == *--menu* ]]; then
        # whiptail writes the selection on stderr. The caller swaps fds.
        if [[ "$joined" == *"Preset"* ]]; then
            printf '%s\n' full-ai >&2
        elif [[ "$joined" == *"profile"* ]]; then
            printf '%s\n' core >&2
        else
            printf '%s\n' install >&2
        fi
        exit 0
    fi
if [[ "$joined" == *--checklist* ]]; then
    i=0
    while [[ $i -lt ${#args[@]} ]]; do
        if [[ "${args[$i]}" == --checklist ]]; then
            i=$((i + 5))
            out=""
            while [[ $i+2 -lt ${#args[@]} ]]; do
                tag="${args[$i]}"
                status="${args[$((i + 2))]}"
                if [[ "$status" == ON ]]; then
                    out+="$tag "
                fi
                i=$((i + 3))
            done
            if [[ "$joined" == *"AI harnesses"* ]]; then
                out+="gemini "
            fi
            printf '%s' "${out% }" >&2
            exit 0
        fi
        i=$((i + 1))
    done
    exit 0
fi
exit 0
EOF
        chmod +x "$outdir/bin/whiptail"
    fi
    cat > "$outdir/run.sh" <<EOF
#!/bin/bash
set -euo pipefail
cd "$ROOT"
# shellcheck disable=SC1091
source "$ROOT/lib/vps-menu.sh"
persist_env_assignment() {
    local file="\$1" name="\$2" value="\$3" upper line tmp
    upper="\${name^^}"
    case "\$upper" in
        *KEY*|*TOKEN*|*SECRET*|*PASSWORD*|VPS_MENU) return 0 ;;
    esac
    tmp=\$(mktemp)
    if [[ -f "\$file" ]]; then
        while IFS= read -r line || [[ -n "\$line" ]]; do
            [[ "\$line" =~ ^[[:space:]]*"\${name}"= ]] && continue
            printf '%s\n' "\$line" >> "\$tmp"
        done < "\$file"
    fi
    printf '%s=%q\n' "\$name" "\$value" >> "\$tmp"
    cat "\$tmp" > "\$file"
    rm -f "\$tmp"
}
new_config=1
VPS_USER=maha
SSH_ID=mahakoala
INSTALL_TAILSCALE=1
printf 'KEEP=1\nVPS_MENU=1\nTAILSCALE_AUTHKEY=%q\nSOME_PASSWORD=no\n' 'tskey-auth-old' > "$outdir/bootstrap.env"
vps_menu_run "$mode"
vps_menu_summary > "$outdir/summary"
printf 'gemini=%s\nicsds=%s\npacks=%s\nmatt=%s\necc=%s\n' \
    "\${INSTALL_GEMINI_CLI:-0}" "\${INSTALL_ICSDS:-0}" "\${INSTALL_SKILLPACKS:-}" \
    "\${SKILLPACK_MATTPOCOCK:-0}" "\${SKILLPACK_ECC:-0}" > "$outdir/flags"
vps_menu_persist "$outdir/bootstrap.env"
EOF
    chmod +x "$outdir/run.sh"
    local input=""
    if [[ "$mode" == plain ]]; then
        # The blank line before i keeps the wshobson plugin set. Enter on that
        # prompt must not consume the install confirmation.
        input=$'4\n\n\n\n\n\ntskey-auth-example\n\n8\ny\n1\n\n\n\n\n\ni\n'
    fi
    python3 - "$outdir/run.sh" "$outdir/bin" "$input" "$outdir/pty.log" <<'PY'
import os, pty, select, sys, time
script, bindir, payload, log_path = sys.argv[1:5]
env = os.environ.copy()
env["PATH"] = bindir + os.pathsep + env.get("PATH", "")
env["TERM"] = "xterm"
env["VPS_MENU_SKIP_APT"] = "1"
pid, fd = pty.fork()
if pid == 0:
    os.execve("/bin/bash", ["bash", script], env)
if payload:
    os.write(fd, payload.encode())
chunks = []
while True:
    ready, _, _ = select.select([fd], [], [], 20)
    if not ready:
        break
    try:
        data = os.read(fd, 4096)
    except OSError:
        break
    if not data:
        break
    chunks.append(data)
deadline = time.time() + 5
status = None
while time.time() < deadline:
    wpid, status = os.waitpid(pid, os.WNOHANG)
    if wpid:
        break
    time.sleep(0.1)
else:
    os.kill(pid, 15)
    _, status = os.waitpid(pid, 0)
    open(log_path, "wb").write(b"".join(chunks))
    raise SystemExit(f"menu {script} stalled")
open(log_path, "wb").write(b"".join(chunks))
if os.WEXITSTATUS(status) != 0:
    sys.stderr.write(open(log_path, "rb").read().decode("utf-8", "replace"))
    raise SystemExit(f"menu {script} exited {status}")
PY
    grep -q 'gemini=1' "$outdir/flags"
    grep -q 'icsds=1' "$outdir/flags"
    grep -q 'matt=1' "$outdir/flags"
    grep -q 'ecc=1' "$outdir/flags"
    grep -q 'icsds-core' "$outdir/flags"
    grep -q 'vps-ops' "$outdir/flags"
    grep -q 'gemini=1' "$outdir/summary"
    grep -q 'icsds=1' "$outdir/summary"
    grep -q '^KEEP=1$' "$outdir/bootstrap.env"
    if grep -q 'TAILSCALE_AUTHKEY\|VPS_MENU=\|SOME_PASSWORD' "$outdir/bootstrap.env"; then
        echo "FAIL: $mode menu persisted a forbidden name" >&2
        cat "$outdir/bootstrap.env" >&2
        exit 1
    fi
    echo "PASS: $mode menu choices survive and forbidden names are not saved"
}

menu_drive plain "$tmp/plain"
menu_drive whiptail "$tmp/whiptail"

# D-a and bug 9: explicit per-harness flags beat a preset, and secrets are stripped.
fns="$(awk '
  /^capture_explicit_options\(\)/ {p=1}
  /^apply_explicit_options\(\)/ {p=1}
  /^persist_env_assignment\(\)/ {p=1}
  /^vps_env_name_forbidden\(\)/ {p=1}
  /^vps_strip_forbidden_env\(\)/ {p=1}
  p {print}
  p && /^}$/ {print ""; p=0}
' "$ROOT/vps-init.sh")"
names="$(sed -n '/^OPTION_FLAG_NAMES=(/,/^)/p' "$ROOT/vps-init.sh")"
env_file="$tmp/flags.env"
cat > "$env_file" <<'EOF'
INSTALL_OPENCODE=1
INSTALL_CODEX=1
TAILSCALE_AUTHKEY=tskey-auth-secret
VPS_MENU=1
SOME_PASSWORD=hunter2
ICSDS_TOKEN=should-not
KEEP=1
EOF
# shellcheck disable=SC1091
source "$ROOT/lib/vps-menu.sh"
bash -c "set -euo pipefail"$'\n'"source '$ROOT/lib/vps-menu.sh'"$'\n'"$fns"$'\n'"$names"$'\n''
ENV_FILE=$1
unset INSTALL_OPENCODE INSTALL_CODEX
INSTALL_OPENCODE=0
capture_explicit_options
# shellcheck disable=SC1090
source "$ENV_FILE"
apply_explicit_options
vps_apply_preset full-ai
apply_explicit_options
[[ "$INSTALL_OPENCODE" == 0 ]]
[[ "$INSTALL_CODEX" == 1 ]]
persist_env_assignment "$ENV_FILE" TAILSCALE_AUTHKEY secret
menu_err="$(persist_env_assignment "$ENV_FILE" VPS_MENU 1 2>&1)"
[[ "$menu_err" != *ERROR* ]]
persist_env_assignment "$ENV_FILE" SOME_PASSWORD hunter2
vps_strip_forbidden_env "$ENV_FILE"
' _ "$env_file"
grep -q '^KEEP=1$' "$env_file"
if grep -Eq 'TAILSCALE_AUTHKEY|VPS_MENU=|SOME_PASSWORD|ICSDS_TOKEN' "$env_file"; then
    echo "FAIL: a secret or VPS_MENU remained in bootstrap.env" >&2
    cat "$env_file" >&2
    exit 1
fi
echo "PASS: explicit harness flags beat full-ai and secrets are stripped"

# Archive members: absolute, .., hardlink, device, escaping symlink.
mkdir -p "$tmp/tree/sub"
printf 'hi\n' > "$tmp/tree/sub/file"
ln "$tmp/tree/sub/file" "$tmp/tree/sub/hard"
ln -s ../file "$tmp/tree/sub/rel"
ln -s ../../etc/passwd "$tmp/tree/sub/escape"
ln -s /etc/passwd "$tmp/tree/sub/abs"
tar -C "$tmp/tree" -czf "$tmp/ok.tar.gz" sub/file sub/rel
tar -C "$tmp/tree" -czf "$tmp/hard.tar.gz" sub/file sub/hard
tar -C "$tmp/tree" -czf "$tmp/escape.tar.gz" sub/escape sub/abs
tar -C "$tmp/tree" -czf "$tmp/dotdot.tar.gz" --transform 's,^sub,foo/../bar,' sub/file
tar -C "$tmp" -czf "$tmp/abs.tar.gz" --absolute-names "$tmp/tree/sub/file"
python3 - "$tmp/device.tar.gz" <<'PY'
import sys, tarfile, io
info = tarfile.TarInfo("dev/nullish")
info.type = tarfile.CHRTYPE
info.devmajor = 1
info.devminor = 3
with tarfile.open(sys.argv[1], "w:gz") as tar:
    tar.addfile(info, io.BytesIO(b""))
PY
# shellcheck disable=SC1091
source "$ROOT/vps-icsds.sh"
extract_fn() {
    local file="$1" name="$2"
    awk -v name="$name" '
        $0 ~ "^"name"\\(\\)" {p=1}
        p {print}
        p && /^}$/ {exit}
    ' "$file"
}
checkers="$(extract_fn "$ROOT/vps-init.sh" vps_archive_member_name_unsafe)
$(extract_fn "$ROOT/vps-init.sh" vps_archive_link_escapes)
$(extract_fn "$ROOT/vps-init.sh" vps_archive_is_safe)
$(extract_fn "$ROOT/lib/vps-menu.sh" vps_tar_member_name_unsafe)
$(extract_fn "$ROOT/lib/vps-menu.sh" vps_tar_link_escapes)
$(extract_fn "$ROOT/lib/vps-menu.sh" vps_tar_is_safe)
$(extract_fn "$ROOT/vps-icsds.sh" icsds_member_name_unsafe)
$(extract_fn "$ROOT/vps-icsds.sh" icsds_link_escapes)
$(extract_fn "$ROOT/vps-icsds.sh" icsds_tar_safe)"
bash -c "set -euo pipefail"$'\n'"$checkers"$'\n''
ok=$1; hard=$2; escape=$3; dotdot=$4; absolute=$5; device=$6
vps_archive_is_safe "$ok"
vps_tar_is_safe "$ok"
icsds_tar_safe "$ok"
for bad in "$hard" "$escape" "$dotdot" "$absolute" "$device"; do
    if vps_archive_is_safe "$bad"; then exit 1; fi
    if vps_tar_is_safe "$bad"; then exit 1; fi
    if icsds_tar_safe "$bad"; then exit 1; fi
done
' _ "$tmp/ok.tar.gz" "$tmp/hard.tar.gz" "$tmp/escape.tar.gz" "$tmp/dotdot.tar.gz" "$tmp/abs.tar.gz" "$tmp/device.tar.gz"
echo "PASS: archives reject .., hardlinks, devices, and escaping links"

# Sourcing vps-icsds above ran because it is source-safe. Undo nothing.
# CLAUDE.md migration and vendored skill install.
export ICSDS_SHARE="$ROOT/icsds"
export ICSDS_ROOT="$tmp/icsds"
export ICSDS_HOME_OVERRIDE="$tmp/home"
export ICSDS_SCOPE=user
export VPS_USER=nosuch-vps-user
export INSTALL_CLAUDE_CODE=1
export INSTALL_GEMINI_CLI=1
export ICSDS_SOURCE=vendored
unset ICSDS_REPO
umask 077
icsds_install_vendored
icsds_generate
grep -q 'BEGIN vpssetup-icsds' "$tmp/home/.claude/CLAUDE.md"
grep -q '@/etc/vps/icsds/AGENTS.md' "$tmp/home/.claude/CLAUDE.md"
mode="$(stat -c %a "$(dirname "$tmp/home/.claude/CLAUDE.md")")"
[[ "$mode" == 755 ]]
stamp="$(stat -c %Y "$tmp/home/.claude/CLAUDE.md")"
sleep 1
icsds_generate
[[ "$(stat -c %Y "$tmp/home/.claude/CLAUDE.md")" == "$stamp" ]]
[[ ! -e "$tmp/home/.claude/CLAUDE.md.icsds-new" ]]
printf '%s\n%s\n' "$MARKER" 'old fully managed body' > "$tmp/home/.claude/CLAUDE.md"
icsds_generate
[[ ! -e "$tmp/home/.claude/CLAUDE.md.icsds-new" ]]
grep -q 'old fully managed body' "$tmp/home/.claude/CLAUDE.md"
grep -q 'BEGIN vpssetup-icsds' "$tmp/home/.claude/CLAUDE.md"
printf '%s\n' 'keep this extra line from the sidecar' "$MARKER" '@/etc/vps/icsds/AGENTS.md' > "$tmp/home/.claude/CLAUDE.md.icsds-new"
icsds_generate
[[ ! -e "$tmp/home/.claude/CLAUDE.md.icsds-new" ]]
grep -q 'keep this extra line from the sidecar' "$tmp/home/.claude/CLAUDE.md"
grep -q 'BEGIN vpssetup-icsds' "$tmp/home/.claude/CLAUDE.md"
echo "PASS: CLAUDE.md is a managed block and is not rewritten as .icsds-new"

# Private template switch keeps adapters.state and is idempotent.
mkdir -p "$ICSDS_ROOT/context" "$tmp/private/repo/context"
printf 'old\n' > "$ICSDS_ROOT/AGENTS.md"
printf 'sha-old\n' > "$ICSDS_ROOT/adapters.state"
printf 'old/repo@master\noldsha\n' > "$ICSDS_ROOT/ICSDS_SOURCE"
printf 'new agents\n' > "$tmp/private/repo/AGENTS.md"
printf 'ctx\n' > "$tmp/private/repo/context/note.md"
tar -C "$tmp/private" -czf "$tmp/private.tar.gz" repo
cat > "$tmp/curl" <<EOF
#!/bin/bash
cp "$tmp/private.tar.gz" "\$2"
exit 0
EOF
# curl -o dest. The script uses -o as a flag. Handle both.
cat > "$tmp/curl" <<EOF
#!/bin/bash
out=""
prev=""
for arg in "\$@"; do
    if [[ "\$prev" == -o ]]; then out="\$arg"; fi
    prev="\$arg"
done
cp "$tmp/private.tar.gz" "\$out"
exit 0
EOF
chmod +x "$tmp/curl"
PATH="$tmp:$PATH" ICSDS_REPO=example/private ICSDS_REF=master ICSDS_SOURCE=repo \
    icsds_install_repo
grep -q 'sha-old' "$ICSDS_ROOT/adapters.state"
grep -q 'example/private@master' "$ICSDS_ROOT/ICSDS_SOURCE"
[[ -f "$ICSDS_ROOT/ICSDS_SOURCE.prev" ]]
before="$(sha256sum "$ICSDS_ROOT/ICSDS_SOURCE" | awk '{print $1}')"
PATH="$tmp:$PATH" ICSDS_REPO=example/private ICSDS_REF=master ICSDS_SOURCE=repo \
    icsds_install_repo
after="$(sha256sum "$ICSDS_ROOT/ICSDS_SOURCE" | awk '{print $1}')"
[[ "$before" == "$after" ]]
echo "PASS: a private-template switch keeps the checksum record and is idempotent"

# Failed fetch is non-fatal and leaves a checklist warning.
mkdir -p "$tmp/failbin"
printf '#!/bin/bash\nexit 22\n' > "$tmp/failbin/curl"
chmod +x "$tmp/failbin/curl"
sudo rm -f /var/lib/vps/icsds-fetch.warn
sudo bash -c "set -euo pipefail
source '$ROOT/vps-icsds.sh'
export PATH='$tmp/failbin':\$PATH
export ICSDS_ROOT='$tmp/failroot'
export ICSDS_SOURCE=repo ICSDS_REPO=example/missing ICSDS_REF=master
export VPS_USER=nosuch-vps-user
icsds_main
"
[[ -s /var/lib/vps/icsds-fetch.warn ]]
sudo rm -f /var/lib/vps/icsds-fetch.warn
echo "PASS: a failed private-template fetch stays non-fatal and records a warning"

# Vendored packs land in the harness skills directory.
# shellcheck disable=SC1091
source "$ROOT/lib/vps-thirdparty-skills.sh"
export VPS_SKILLPACK_STATE="$tmp/installed.tsv"
export VPS_SKILLPACK_SHARE="$ROOT/skillpacks"
export INSTALL_SKILLPACKS="icsds-core vps-ops"
export INSTALL_CLAUDE_CODE=1
export INSTALL_CODEX=0
export INSTALL_GEMINI_CLI=0
export INSTALL_OPENCODE=0
export INSTALL_CRUSH_CLI=0
export INSTALL_VIBECODE_CRUSH=0
export INSTALL_TMUXAI=0
unset VPS_USER
home="$tmp/skillhome"
mkdir -p "$home"
umask 077
install_one() {
    local pack skill dir
    dir="$home/.claude/skills"
    for pack in icsds-core vps-ops; do
        while IFS= read -r skill; do
            vps_install_owned_skill "$pack" "$skill" "$dir" vendored
        done < <(find "$ROOT/skillpacks/$pack" -mindepth 2 -maxdepth 2 -type f -name SKILL.md -printf '%h\n')
    done
}
install_one
[[ -f "$home/.claude/skills/icsds-envelope/SKILL.md" ]]
[[ -f "$home/.claude/skills/vps-verify/SKILL.md" ]]
[[ "$(stat -c %a "$home/.claude/skills")" == 755 ]]
install_one
echo "PASS: icsds-core and vps-ops install without clobbering"

# Ownership under umask 077 as root, including a pre-existing root-owned directory.
sudo bash -c "set -euo pipefail
umask 077
source '$ROOT/lib/vps-thirdparty-skills.sh'
export VPS_SKILLPACK_STATE='$tmp/root-state.tsv'
export VPS_USER=$VPS_TEST_USER
home='$tmp/owned'
mkdir -p \"\$home/.claude/skills\" \"\$home/.agents\" \"\$home/.config/crush/skills\" \"\$home/.config/tmuxai/kb\"
chmod 700 \"\$home/.claude\" \"\$home/.claude/skills\" \"\$home/.agents\" \"\$home/.config\" \"\$home/.config/crush\" \"\$home/.config/crush/skills\" \"\$home/.config/tmuxai\" \"\$home/.config/tmuxai/kb\"
chown root:root \"\$home/.claude\" \"\$home/.claude/skills\" \"\$home/.agents\" \"\$home/.config/crush/skills\" \"\$home/.config/tmuxai/kb\"
src='$tmp/owned-src/demo'
mkdir -p \"\$src\"
printf '%s\n' '---' 'name: demo' '---' > \"\$src/SKILL.md\"
vps_install_owned_skill demo \"\$src\" \"\$home/.claude/skills\" vendored
vps_prepare_user_dir \"\$home/.agents\"
vps_prepare_user_dir \"\$home/.config/crush/skills\"
vps_prepare_user_dir \"\$home/.config/tmuxai/kb\"
for dir in \"\$home/.claude/skills\" \"\$home/.agents\" \"\$home/.config/crush/skills\" \"\$home/.config/tmuxai/kb\"; do
    owner=\$(stat -c %U \"\$dir\")
    mode=\$(stat -c %a \"\$dir\")
    [[ \"\$owner\" == $VPS_TEST_USER ]]
    [[ \"\$mode\" == 755 ]]
done
chown -R $VPS_TEST_USER:$VPS_TEST_USER '$tmp/owned' '$tmp/owned-src'
"
echo "PASS: skill directories are repaired to the user and mode 755"

# Nested root-owned mode-700 directories from an earlier run, including a
# symlink that must not be followed out of the tree.
sudo bash -c "set -euo pipefail
umask 077
source '$ROOT/lib/vps-thirdparty-skills.sh'
export VPS_USER=$VPS_TEST_USER
home=\$(getent passwd $VPS_TEST_USER | cut -d: -f6)
chmod 755 \"\$home\"
outside=\$(mktemp -d)
echo secret > \"\$outside/file\"
chown root:root \"\$outside\" \"\$outside/file\"
for dir in \
    \"\$home/.claude/skills/unified-memory/inner\" \
    \"\$home/.agents/skills/nested\" \
    \"\$home/.config/crush/skills/nested\" \
    \"\$home/.config/tmuxai/kb/nested\" \
    \"\$home/.codex/nested\" \
    \"\$home/.gemini/nested\" \
    \"\$home/.config/opencode/skills/nested\"
do
    mkdir -p \"\$dir\"
    echo locked > \"\$dir/file\"
done
ln -s \"\$outside\" \"\$home/.claude/skills/escape\"
chown -R root:root \"\$home/.claude\" \"\$home/.agents\" \"\$home/.config\" \"\$home/.codex\" \"\$home/.gemini\"
chmod -R 700 \"\$home/.claude\" \"\$home/.agents\" \"\$home/.config\" \"\$home/.codex\" \"\$home/.gemini\"
vps_repair_user_harness_dirs \"\$home\"
sudo -u $VPS_TEST_USER ls \"\$home/.claude/skills/unified-memory/inner\" >/dev/null
[[ \$(stat -c %U \"\$home/.claude/skills/unified-memory\") == $VPS_TEST_USER ]]
[[ \$(stat -c %U \"\$home/.agents/skills/nested/file\") == $VPS_TEST_USER ]]
[[ \$(stat -c %U \"\$home/.gemini/nested\") == $VPS_TEST_USER ]]
[[ \$(stat -c %U \"\$outside/file\") == root ]]
"
echo "PASS: nested root-owned harness directories are repaired without following symlinks"

# ECC uses the brew node, installs npm deps before the OpenCode build, and
# passes --no-hooks for every target including opencode.
ecc="$tmp/ecc"
mkdir -p "$ecc/scripts" "$ecc/.git"
cat > "$ecc/scripts/build-opencode.js" <<'EOF'
EOF
cat > "$ecc/install.sh" <<EOF
#!/bin/bash
echo "INSTALL \$*" >> "$tmp/ecc.log"
echo "PATH=\$PATH" >> "$tmp/ecc.log"
echo "PWD=\$(pwd)" >> "$tmp/ecc.log"
mkdir -p "\$(pwd)/.gemini" "\$(pwd)/.claude" "\$(pwd)/.codex" "\$(pwd)/.config/opencode"
echo ok > "\$(pwd)/.gemini/ecc-cwd-marker"
case " \$* " in
    *--no-hooks*|*--enable-hooks*) ;;
    *) echo "would enable ECC's automatic hook runtime" >&2; exit 1 ;;
esac
[[ -d "$ecc/node_modules" ]] || { echo "deps missing" >&2; exit 1; }
if [[ " \$* " == *opencode* ]]; then
    [[ -f "$ecc/.opencode/dist/index.js" ]] || { echo "OpenCode install requires the compiled plugin" >&2; exit 1; }
fi
exit 0
EOF
chmod +x "$ecc/install.sh"
# vps_best_node_bin prefers /opt/vps/node. Hide it so this fixture's
# Homebrew node is the one ECC invokes.
if [[ -e /opt/vps/node && -z "$VPS_HIDDEN_NODE" ]]; then
    VPS_HIDDEN_NODE="$(mktemp -d)"
    sudo mv /opt/vps/node "$VPS_HIDDEN_NODE/node"
fi
sudo mkdir -p /home/linuxbrew/.linuxbrew/bin
sudo tee /home/linuxbrew/.linuxbrew/bin/node >/dev/null <<EOF
#!/bin/bash
echo "NODE \$*" >> "$tmp/ecc.log"
if [[ "\${1:-}" == -v ]]; then
    echo v20.19.2
    exit 0
fi
if [[ " \$* " == *build-opencode* ]]; then
    if [[ ! -d node_modules ]]; then
        echo "TypeScript compiler not found" >&2
        exit 1
    fi
    mkdir -p .opencode/dist
    echo built > .opencode/dist/index.js
fi
exit 0
EOF
sudo tee /home/linuxbrew/.linuxbrew/bin/npm >/dev/null <<EOF
#!/bin/bash
echo "NPM \$*" >> "$tmp/ecc.log"
mkdir -p node_modules
exit 0
EOF
sudo chmod 755 /home/linuxbrew /home/linuxbrew/.linuxbrew /home/linuxbrew/.linuxbrew/bin \
    /home/linuxbrew/.linuxbrew/bin/node /home/linuxbrew/.linuxbrew/bin/npm
if [[ -e /usr/bin/node && ! -f "$tmp/usr-bin-node.bak" ]]; then
    sudo cp -a /usr/bin/node "$tmp/usr-bin-node.bak"
fi
sudo tee /usr/bin/node >/dev/null <<EOF
#!/bin/bash
echo "BAD_NODE \$*" >> "$tmp/ecc.log"
echo v12.22.9
exit 1
EOF
sudo chmod +x /usr/bin/node
touch "$tmp/ecc.log"
chmod 755 "$tmp" "$ecc" "$ecc/scripts"
chown -R "$VPS_TEST_USER:$VPS_TEST_USER" "$ecc" 2>/dev/null || sudo chown -R "$VPS_TEST_USER:$VPS_TEST_USER" "$ecc"
chmod 666 "$tmp/ecc.log"
sudo tee "$tmp/ecc.env" >/dev/null <<'EOF'
SKILLPACK_ECC=0
INSTALL_OPENCODE=0
EOF
set +e
sudo env ECC_LOG="$tmp/ecc.log" ECC_SRC="$ecc" ENV_FILE="$tmp/ecc.env" \
    VPS_LIB_DIR="$ROOT/lib" VPS_USER="$VPS_TEST_USER" \
    SKILLPACK_ECC=1 INSTALL_OPENCODE=1 INSTALL_CLAUDE_CODE=1 \
    ECC_CLAUDE_HOOKS=off ECC_SKIP_UNMAPPED=1 \
    bash "$ROOT/vps-skillpacks.sh" >"$tmp/ecc.out" 2>"$tmp/ecc.err"
ecc_rc=$?
set -e
sudo rm -f /home/linuxbrew/.linuxbrew/bin/node /home/linuxbrew/.linuxbrew/bin/npm
if [[ -f "$tmp/usr-bin-node.bak" ]]; then
    sudo cp -a "$tmp/usr-bin-node.bak" /usr/bin/node
else
    sudo rm -f /usr/bin/node
fi
if [[ "$ecc_rc" != 0 ]]; then
    echo "FAIL: fake ECC install exited $ecc_rc" >&2
    cat "$tmp/ecc.out" "$tmp/ecc.err" "$tmp/ecc.log" >&2
    exit 1
fi
if grep -q BAD_NODE "$tmp/ecc.log"; then
    echo "FAIL: ECC invoked the secure_path node" >&2
    cat "$tmp/ecc.log" >&2
    exit 1
fi
npm_line="$(grep -n '^NPM ' "$tmp/ecc.log" | head -n 1 | cut -d: -f1 || true)"
build_line="$(grep -n 'build-opencode' "$tmp/ecc.log" | head -n 1 | cut -d: -f1 || true)"
install_line="$(grep -n '^INSTALL ' "$tmp/ecc.log" | head -n 1 | cut -d: -f1 || true)"
if [[ -z "$npm_line" || -z "$build_line" || -z "$install_line" ]]; then
    echo "FAIL: ECC log did not record npm, the OpenCode build, and install.sh" >&2
    cat "$tmp/ecc.log" >&2 || true
    exit 1
fi
[[ "$npm_line" -lt "$build_line" && "$build_line" -lt "$install_line" ]]
grep -q 'PATH=/home/linuxbrew/.linuxbrew/bin' "$tmp/ecc.log"
[[ "$(grep -c -- '--no-hooks' "$tmp/ecc.log")" -ge 2 ]]
grep -q -- '--target opencode' "$tmp/ecc.log"
grep -q -- '--target claude' "$tmp/ecc.log"
test_home="$(getent passwd "$VPS_TEST_USER" | cut -d: -f6)"
grep -q "PWD=$test_home" "$tmp/ecc.log"
[[ -f "$test_home/.gemini/ecc-cwd-marker" ]]
[[ ! -e /root/.gemini/ecc-cwd-marker ]]
[[ ! -e /.gemini/ecc-cwd-marker ]]
echo "PASS: ECC uses brew node, installs deps before the OpenCode build, and passes --no-hooks"

# One failing ECC target must not stop the others or the script.
fail_ecc="$tmp/ecc-fail"
mkdir -p "$fail_ecc"
cat > "$fail_ecc/install.sh" <<'EOF'
#!/bin/bash
if [[ "$*" == *claude* ]]; then
    echo "EACCES: permission denied" >&2
    exit 1
fi
echo "OK $*"
exit 0
EOF
chmod +x "$fail_ecc/install.sh"
sudo rm -f /var/lib/vps/skillpack.warn
set +e
sudo env ECC_SRC="$fail_ecc" ENV_FILE="$tmp/ecc.env" VPS_LIB_DIR="$ROOT/lib" \
    VPS_USER="$VPS_TEST_USER" SKILLPACK_ECC=1 SKILLPACK_MATTPOCOCK=0 \
    INSTALL_OPENCODE=1 INSTALL_CLAUDE_CODE=1 ECC_CLAUDE_HOOKS=off ECC_SKIP_UNMAPPED=1 \
    bash "$ROOT/vps-skillpacks.sh" >"$tmp/fail-ecc.out" 2>"$tmp/fail-ecc.err"
fail_rc=$?
set -e
[[ "$fail_rc" == 0 ]]
grep -q 'ECC target claude failed' /var/lib/vps/skillpack.warn
grep -q 'ECC target opencode' "$tmp/fail-ecc.out"
echo "PASS: a failed ECC target is a warning and the other targets still run"

# vps-init.sh sets umask 077. mkdir -p then creates mode 700, and uutils
# install -d on Ubuntu 26.04 applies that umask to parent directories.
# The admin user clones ECC into /opt/vps/skillpacks and must traverse
# /opt/vps. Re-runs must also reopen a prefix that is already mode 700.
if [[ -e /opt/vps ]]; then
    opt_save="$(sudo mktemp -d)"
    sudo mv /opt/vps "$opt_save/vps"
fi
restore_opt_vps() {
    sudo rm -rf /opt/vps
    if [[ -n "$opt_save" && -d "$opt_save/vps" ]]; then
        sudo mv "$opt_save/vps" /opt/vps
        sudo rm -rf "$opt_save"
        opt_save=""
    fi
}
sudo mkdir -p /opt/vps/skillpacks /opt/vps/node/bin
sudo chmod 700 /opt/vps /opt/vps/node /opt/vps/node/bin
printf '#!/bin/sh\necho v20.19.2\n' | sudo tee /opt/vps/node/bin/node >/dev/null
sudo chmod 700 /opt/vps/node/bin/node
sudo chown -R root:root /opt/vps/node
secret_dir="$tmp/secret-mode"
mkdir -p "$secret_dir"
chmod 700 "$secret_dir"
if sudo -u "$VPS_TEST_USER" test -x /opt/vps; then
    echo "FAIL: mode 700 /opt/vps was already traversable" >&2
    restore_opt_vps
    exit 1
fi
sudo bash -c "set -euo pipefail
umask 077
source '$ROOT/lib/vps-menu.sh'
vps_prepare_opt_vps
"
[[ "$(stat -c %a /opt/vps)" == 755 ]]
[[ "$(stat -c %a /opt/vps/node)" == 755 ]]
[[ "$(stat -c %a "$secret_dir")" == 700 ]]
sudo -u "$VPS_TEST_USER" test -x /opt/vps
sudo -u "$VPS_TEST_USER" test -x /opt/vps/node/bin/node
echo "PASS: a mode 700 /opt/vps prefix is reopened without loosening unrelated directories"

# Fresh create under umask 077 must leave the prefix traversable, including
# the Node directory that mkdir -p would otherwise leave at mode 700.
sudo rm -rf /opt/vps
sudo bash -c "set -euo pipefail
umask 077
source '$ROOT/lib/vps-menu.sh'
vps_prepare_opt_vps
mkdir -p /opt/vps/node/bin
printf '%s\n' '#!/bin/sh' 'echo v20.19.2' > /opt/vps/node/bin/node
chmod 700 /opt/vps/node /opt/vps/node/bin /opt/vps/node/bin/node
vps_prepare_opt_vps
"
sudo -u "$VPS_TEST_USER" test -x /opt/vps/node/bin/node
echo "PASS: Node under /opt/vps stays executable by the admin user after umask 077"

# ECC clone path: existing mode 700 /opt/vps, checkout owned through skillpacks.
# Node comes from /opt/vps/node, which this block already saves and restores.
# Do not write /home/linuxbrew/.linuxbrew/bin: a host with real Homebrew
# node/npm must keep those files.
sudo rm -rf /opt/vps
ecc_opt="/opt/vps/skillpacks/ecc@optvps-test"
sudo mkdir -p "$ecc_opt/.git" "$ecc_opt/scripts" /opt/vps/node/bin
sudo bash -c "cat > '$ecc_opt/install.sh'" <<'EOF'
#!/bin/bash
echo "INSTALL $*" >> /tmp/optvps-ecc.log
exit 0
EOF
sudo chmod +x "$ecc_opt/install.sh"
sudo git -C "$ecc_opt" init -q
sudo git -C "$ecc_opt" config user.email optvps@example.test
sudo git -C "$ecc_opt" config user.name optvps
sudo git -C "$ecc_opt" add install.sh
sudo git -C "$ecc_opt" commit -q -m init
sudo tee /opt/vps/node/bin/node >/dev/null <<'EOF'
#!/bin/bash
if [[ "${1:-}" == -v ]]; then
    echo v20.19.2
    exit 0
fi
exit 0
EOF
sudo tee /opt/vps/node/bin/npm >/dev/null <<'EOF'
#!/bin/bash
exit 0
EOF
sudo chmod 755 /opt/vps/node /opt/vps/node/bin \
    /opt/vps/node/bin/node /opt/vps/node/bin/npm
sudo chown -R "$VPS_TEST_USER:$VPS_TEST_USER" /opt/vps/skillpacks
sudo chmod 700 /opt/vps
sudo rm -f /var/lib/vps/skillpack.warn
sudo touch /tmp/optvps-ecc.log
sudo chmod 666 /tmp/optvps-ecc.log
: > /tmp/optvps-ecc.log
set +e
sudo env ENV_FILE="$tmp/ecc.env" VPS_LIB_DIR="$ROOT/lib" \
    VPS_USER="$VPS_TEST_USER" SKILLPACK_ECC=1 SKILLPACK_MATTPOCOCK=0 \
    INSTALL_OPENCODE=0 INSTALL_CLAUDE_CODE=1 ECC_REF=optvps-test \
    ECC_CLAUDE_HOOKS=off ECC_SKIP_UNMAPPED=1 \
    bash "$ROOT/vps-skillpacks.sh" >"$tmp/optvps-ecc.out" 2>"$tmp/optvps-ecc.err"
optvps_rc=$?
set -e
if [[ "$optvps_rc" != 0 ]]; then
    echo "FAIL: ECC skillpacks exited $optvps_rc with a mode 700 /opt/vps" >&2
    cat "$tmp/optvps-ecc.out" "$tmp/optvps-ecc.err" >&2
    restore_opt_vps
    exit 1
fi
if [[ -f /var/lib/vps/skillpack.warn ]] && grep -q 'ECC' /var/lib/vps/skillpack.warn; then
    echo "FAIL: ECC warned after /opt/vps was mode 700" >&2
    cat /var/lib/vps/skillpack.warn "$tmp/optvps-ecc.out" "$tmp/optvps-ecc.err" >&2
    restore_opt_vps
    exit 1
fi
[[ "$(stat -c %a /opt/vps)" == 755 ]]
sudo -u "$VPS_TEST_USER" git -C "$ecc_opt" rev-parse HEAD >/dev/null
grep -q '^INSTALL ' /tmp/optvps-ecc.log
sudo rm -f /tmp/optvps-ecc.log
restore_opt_vps
echo "PASS: ECC can use a checkout under a previously mode 700 /opt/vps"

# VerifyChecklist runs as root. git refuses a $VPS_USER-owned checkout with
# "detected dubious ownership", which used to look like a missing pin.
if [[ -e /opt/vps ]]; then
    opt_save="$(sudo mktemp -d)"
    sudo mv /opt/vps "$opt_save/vps"
fi
ecc_pin="/opt/vps/skillpacks/ecc@v2.2.3"
sudo mkdir -p "$ecc_pin"
sudo git -C "$ecc_pin" init -q
sudo git -C "$ecc_pin" config user.email optvps@example.test
sudo git -C "$ecc_pin" config user.name optvps
echo pin > "$tmp/ecc-pin-file"
sudo cp "$tmp/ecc-pin-file" "$ecc_pin/README"
sudo git -C "$ecc_pin" add README
sudo git -C "$ecc_pin" commit -q -m pin
sudo chown -R "$VPS_TEST_USER:$VPS_TEST_USER" /opt/vps/skillpacks
sudo chmod 755 /opt/vps /opt/vps/skillpacks
# GitHub Actions marks every directory safe, which hides the ownership
# check a stock VPS applies. Isolate git config so this still fails there.
mkdir -p "$tmp/root-git-home"
if sudo env GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null HOME="$tmp/root-git-home" \
    git -C "$ecc_pin" rev-parse HEAD >/dev/null 2>"$tmp/root-git.err"; then
    echo "FAIL: root git unexpectedly read a user-owned ECC checkout" >&2
    restore_opt_vps
    exit 1
fi
grep -q 'dubious ownership' "$tmp/root-git.err"
grep -q 'sudo -Hu "$VPS_USER" git -C "$ecc_dir" rev-parse HEAD' "$ROOT/VerifyChecklist.sh"
ecc_head="$(sudo -Hu "$VPS_TEST_USER" git -C "$ecc_pin" rev-parse HEAD </dev/null)"
[[ "$ecc_head" =~ ^[0-9a-f]{40}$ ]]
restore_opt_vps
echo "PASS: ECC pin check reads HEAD as the admin user, not as root"

if ! grep -Eq 'npm i -g .*@google/gemini-cli' "$ROOT/vps-tools.sh"; then
    echo "FAIL: Gemini CLI is not installed" >&2
    exit 1
fi
echo "PASS: Gemini CLI install is wired"

# An old fully managed CLAUDE.md plus a sidecar that uses the older marker.
# User lines stay, the file is the admin user's, mode 600, and the marker is
# not repeated outside the block.
note_home="$(getent passwd "$VPS_TEST_USER" | cut -d: -f6)"
sudo bash -c "set -euo pipefail
source '$ROOT/vps-icsds.sh'
export VPS_USER='$VPS_TEST_USER'
export ICSDS_SHARE='$ROOT/icsds'
export ICSDS_ROOT='$tmp/icsds-note'
export ICSDS_HOME_OVERRIDE='$note_home'
export ICSDS_SCOPE=user
export ICSDS_SOURCE=vendored
export INSTALL_CLAUDE_CODE=1
export INSTALL_CODEX=0 INSTALL_OPENCODE=0 INSTALL_CRUSH_CLI=0
export INSTALL_VIBECODE_CRUSH=0 INSTALL_GEMINI_CLI=0 INSTALL_TMUXAI=0
unset ICSDS_REPO
mkdir -p '$note_home/.claude'
old='<!-- vpssetup-icsds: managed; edit /etc/vps/icsds/AGENTS.md -->'
cat > '$note_home/.claude/CLAUDE.md' <<EOF
\$old
@/etc/vps/icsds/AGENTS.md

## Claude Code bindings
Follow the canonical guide. Do not copy a second policy here.
# maha note run14 keep me
EOF
printf '%s\n%s\n' \"\$old\" '# sidecar note keep me' > '$note_home/.claude/CLAUDE.md.icsds-new'
icsds_install_vendored
icsds_generate
"
note_file="$note_home/.claude/CLAUDE.md"
[[ ! -e "${note_file}.icsds-new" ]]
sudo grep -q '# maha note run14 keep me' "$note_file"
sudo grep -q '# sidecar note keep me' "$note_file"
sudo grep -q 'BEGIN vpssetup-icsds' "$note_file"
[[ "$(sudo grep -c '<!-- vpssetup-icsds:' "$note_file")" == 1 ]]
[[ "$(sudo stat -c %U "$note_file")" == "$VPS_TEST_USER" ]]
[[ "$(sudo stat -c %a "$note_file")" == 600 ]]
echo "PASS: old CLAUDE.md notes survive migration and the file stays user-owned mode 600"

# Whiptail defaults follow the saved profile and the current yes/no answers.
mkdir -p "$tmp/menu-bin"
cat > "$tmp/menu-bin/whiptail" <<'EOF'
#!/bin/bash
printf '%s\n' "$*" >> "$WHIPTAIL_LOG"
args=("$@")
i=0
default=""
while [[ $i -lt ${#args[@]} ]]; do
    if [[ "${args[$i]}" == --default-item ]]; then
        default="${args[$((i + 1))]}"
    fi
    i=$((i + 1))
done
if [[ "$*" == *--yesno* ]]; then
    if [[ "$*" == *--defaultno* ]]; then
        exit 1
    fi
    exit 0
fi
if [[ "$*" == *--checklist* ]]; then
    i=0
    while [[ $i -lt ${#args[@]} ]]; do
        if [[ "${args[$i]}" == --checklist ]]; then
            i=$((i + 5))
            out=""
            while [[ $((i + 2)) -lt ${#args[@]} ]]; do
                tag="${args[$i]}"
                status="${args[$((i + 2))]}"
                if [[ "$status" == ON ]]; then
                    out+="$tag "
                fi
                i=$((i + 3))
            done
            printf '%s' "${out% }" >&2
            exit 0
        fi
        i=$((i + 1))
    done
fi
if [[ "$*" == *--menu* ]]; then
    printf '%s\n' "$default" >&2
    exit 0
fi
exit 0
EOF
chmod +x "$tmp/menu-bin/whiptail"
WHIPTAIL_LOG="$tmp/whiptail.log" PATH="$tmp/menu-bin:$PATH" \
    python3 - "$ROOT" "$tmp/menu.out" <<'PY'
import os, pty, select, sys
root, outp = sys.argv[1:3]
script = r'''
set -euo pipefail
source "$1/lib/vps-menu.sh"
export VPS_MENU_ACTIVE_ENGINE=whiptail
export SKILLPACK_ECC=1
export ECC_PROFILE=core
export ECC_CLAUDE_HOOKS=off
export INSTALL_ICSDS=1
export ICSDS_SOURCE=vendored
vps_menu_plain_screen 6
printf 'profile=%s hooks=%s\n' "$ECC_PROFILE" "$ECC_CLAUDE_HOOKS"
vps_menu_plain_screen 5
printf 'icsds=%s source=%s\n' "$INSTALL_ICSDS" "$ICSDS_SOURCE"
'''
pid, fd = pty.fork()
if pid == 0:
    os.execve("/bin/bash", ["bash", "-c", script, "bash", root], os.environ)
chunks = []
while True:
    ready, _, _ = select.select([fd], [], [], 15)
    if not ready:
        break
    try:
        data = os.read(fd, 4096)
    except OSError:
        break
    if not data:
        break
    chunks.append(data)
_, status = os.waitpid(pid, 0)
open(outp, "wb").write(b"".join(chunks))
if os.WEXITSTATUS(status) != 0:
    sys.stderr.write(open(outp, "rb").read().decode("utf-8", "replace"))
    raise SystemExit("whiptail default menu failed")
PY
grep -q 'profile=core hooks=off' "$tmp/menu.out"
grep -q 'icsds=1 source=vendored' "$tmp/menu.out"
grep -q -- '--default-item core' "$tmp/whiptail.log"
grep -q -- '--defaultno' "$tmp/whiptail.log"
echo "PASS: whiptail radiolist and yes/no prompts default to the saved values"

# Plain Enter keeps the current ICSDS answer and the current ECC hooks setting.
python3 - "$ROOT" "$tmp/plain-menu.out" <<'PY'
import os, pty, select, sys
root, outp = sys.argv[1:3]
script = r'''
set -euo pipefail
source "$1/lib/vps-menu.sh"
export VPS_MENU_ACTIVE_ENGINE=plain
export SKILLPACK_ECC=1
export ECC_PROFILE=core
export ECC_CLAUDE_HOOKS=on
export INSTALL_ICSDS=1
export ICSDS_SOURCE=repo
vps_menu_plain_screen 5
printf 'icsds=%s source=%s\n' "$INSTALL_ICSDS" "$ICSDS_SOURCE"
vps_menu_plain_screen 6
printf 'profile=%s hooks=%s\n' "$ECC_PROFILE" "$ECC_CLAUDE_HOOKS"
'''
pid, fd = pty.fork()
if pid == 0:
    os.execve("/bin/bash", ["bash", "-c", script, "bash", root], os.environ)
os.write(fd, b"\n\n\n\n\n")
chunks = []
while True:
    ready, _, _ = select.select([fd], [], [], 15)
    if not ready:
        break
    try:
        data = os.read(fd, 4096)
    except OSError:
        break
    if not data:
        break
    chunks.append(data)
_, status = os.waitpid(pid, 0)
open(outp, "wb").write(b"".join(chunks))
if os.WEXITSTATUS(status) != 0:
    sys.stderr.write(open(outp, "rb").read().decode("utf-8", "replace"))
    raise SystemExit("plain menu defaults failed")
PY
grep -q 'icsds=1 source=repo' "$tmp/plain-menu.out"
grep -q 'profile=core hooks=on' "$tmp/plain-menu.out"
echo "PASS: plain Enter keeps the current ICSDS and ECC answers"

echo "ALL VM13 REGRESSIONS PASSED"
