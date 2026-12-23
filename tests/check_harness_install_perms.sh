#!/usr/bin/env bash
# Shared installer payload must stay readable under umask 077, selected
# harnesses must fail VerifyChecklist when missing, and the admin user must
# keep sudo plus ~/.local/bin on PATH.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
testuser="vpsharness$$"
home=""
lib_save=""
share_save=""
secret_dir=""

fail() {
    echo "FAIL: $*" >&2
    exit 1
}

cleanup() {
    local rc=$?
    if [[ -n "$lib_save" && -d "$lib_save" ]]; then
        sudo rm -rf /usr/local/lib/vpssetup
        sudo mv "$lib_save/vpssetup" /usr/local/lib/vpssetup || true
        sudo rm -rf "$lib_save" || true
    elif [[ -n "$lib_save" ]]; then
        sudo rm -rf /usr/local/lib/vpssetup || true
    fi
    if [[ -n "$share_save" && -d "$share_save" ]]; then
        sudo rm -rf /usr/local/share/vpssetup
        sudo mv "$share_save/vpssetup" /usr/local/share/vpssetup || true
        sudo rm -rf "$share_save" || true
    elif [[ -n "$share_save" ]]; then
        sudo rm -rf /usr/local/share/vpssetup || true
    fi
    if id "$testuser" >/dev/null 2>&1; then
        sudo userdel -r "$testuser" >/dev/null 2>&1 || true
    fi
    rm -rf "$tmp" || true
    exit "$rc"
}
trap cleanup EXIT

extract_fns() {
    local file="$1" prefix="$2"
    awk -v prefix="$prefix" '
        $0 ~ "^" prefix "[A-Za-z0-9_]*\\(\\)" {p=1}
        p {print}
        p && /^}$/ {print ""; p=0}
    ' "$file"
}

# Wiring: installer, workers, and checklist must name the repairs and checks.
grep -q 'vps_prepare_shared_payload' "$ROOT/vps-init.sh" \
    || fail "vps-init.sh does not reopen shared lib/share payload"
grep -q 'vps_prepare_shared_payload' "$ROOT/lib/vps-menu.sh" \
    || fail "lib/vps-menu.sh is missing vps_prepare_shared_payload"
grep -q 'vps_prepare_shared_payload' "$ROOT/vps-tools.sh" \
    || fail "vps-tools.sh does not reopen shared payload before user harness install"
grep -q 'vps_prepare_shared_payload' "$ROOT/vps-skillpacks.sh" \
    || fail "vps-skillpacks.sh does not reopen shared payload before skill install"
grep -q 'INSTALL_OMP' "$ROOT/VerifyChecklist.sh" \
    || fail "VerifyChecklist.sh does not check INSTALL_OMP"
grep -q 'INSTALL_MINI_SWE_AGENT' "$ROOT/VerifyChecklist.sh" \
    || fail "VerifyChecklist.sh does not check INSTALL_MINI_SWE_AGENT"
grep -q 'INSTALL_PI_DURABLE' "$ROOT/VerifyChecklist.sh" \
    || fail "VerifyChecklist.sh does not check INSTALL_PI_DURABLE"
grep -q 'INSTALL_PI_ROAM' "$ROOT/VerifyChecklist.sh" \
    || fail "VerifyChecklist.sh does not check INSTALL_PI_ROAM"
grep -q '8799' "$ROOT/VerifyChecklist.sh" \
    || fail "VerifyChecklist.sh does not check pi-roam port 8799"
grep -q 'vps_check_admin_sudo' "$ROOT/VerifyChecklist.sh" \
    || fail "VerifyChecklist.sh does not check admin sudo access"
grep -q 'vps_check_optional_harnesses' "$ROOT/VerifyChecklist.sh" \
    || fail "VerifyChecklist.sh is missing vps_check_optional_harnesses"
grep -q '\.bash_profile' "$ROOT/vps-bootstrap.sh" \
    || fail "vps-bootstrap.sh does not put ~/.local/bin on PATH when ~/.bash_profile exists"
grep -q '\.bash_profile' "$ROOT/vps-tools.sh" \
    || fail "vps-tools.sh does not put ~/.local/bin on PATH when ~/.bash_profile exists"
echo "PASS: installer and checklist wiring names shared payload, harness, and sudo checks"

sudo -n true >/dev/null 2>&1 || fail "passwordless sudo is required for this test"

if [[ -e /usr/local/lib/vpssetup ]]; then
    lib_save="$(sudo mktemp -d)"
    sudo mv /usr/local/lib/vpssetup "$lib_save/vpssetup"
else
    lib_save="created"
fi
if [[ -e /usr/local/share/vpssetup ]]; then
    share_save="$(sudo mktemp -d)"
    sudo mv /usr/local/share/vpssetup "$share_save/vpssetup"
else
    share_save="created"
fi

sudo useradd -m -s /bin/bash "$testuser"
home="$(getent passwd "$testuser" | cut -d: -f6)"
# bash login shells read ~/.bash_profile instead of ~/.profile when it exists.
# GitHub-hosted Ubuntu images ship an nvm loader in /etc/skel/.bash_profile, so
# a PATH line written only to ~/.profile never runs under `bash -lc`.
if ! sudo test -f "$home/.bash_profile"; then
    printf '%s\n' '[ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh" # This loads nvm' \
        | sudo tee "$home/.bash_profile" >/dev/null
    sudo chown "$testuser:$testuser" "$home/.bash_profile"
fi
# Match vps-bootstrap.sh: login and interactive shells must see ~/.local/bin
# even when the image skel profile does not add that directory.
local_bin_line='[ -d "$HOME/.local/bin" ] && case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) export PATH="$HOME/.local/bin:$PATH";; esac'
for rc in "$home/.profile" "$home/.bashrc"; do
    sudo touch "$rc"
    if ! sudo grep -qxF "$local_bin_line" "$rc"; then
        printf '\n%s\n' "$local_bin_line" | sudo tee -a "$rc" >/dev/null
    fi
    sudo chown "$testuser:$testuser" "$rc"
done
for rc in "$home/.bash_profile" "$home/.bash_login"; do
    sudo test -f "$rc" || continue
    if ! sudo grep -qxF "$local_bin_line" "$rc"; then
        printf '\n%s\n' "$local_bin_line" | sudo tee -a "$rc" >/dev/null
    fi
    sudo chown "$testuser:$testuser" "$rc"
done

secret_dir="$tmp/secrets"
mkdir -p "$secret_dir"
printf 'secret\n' > "$secret_dir/secrets.env"
chmod 700 "$secret_dir"
chmod 600 "$secret_dir/secrets.env"

# Reproduce the live vps-init copy under umask 077, then apply the opener.
sudo bash -c "set -euo pipefail
umask 077
mkdir -p /usr/local/lib/vpssetup /usr/local/share/vpssetup
cp -f '$ROOT/lib/vps-menu.sh' '$ROOT/lib/vps-harnesses.sh' '$ROOT/lib/vps-ui.sh' \
    /usr/local/lib/vpssetup/
cp -a '$ROOT/harnesses' '$ROOT/skillpacks' /usr/local/share/vpssetup/
source '$ROOT/lib/vps-menu.sh'
vps_prepare_shared_payload
"

[[ "$(stat -c %a /usr/local/lib/vpssetup)" == 755 ]] \
    || fail "/usr/local/lib/vpssetup mode is $(stat -c %a /usr/local/lib/vpssetup), expected 755"
[[ "$(stat -c %a /usr/local/share/vpssetup)" == 755 ]] \
    || fail "/usr/local/share/vpssetup mode is $(stat -c %a /usr/local/share/vpssetup), expected 755"
[[ "$(stat -c %a /usr/local/lib/vpssetup/vps-harnesses.sh)" == 644 ]] \
    || fail "vps-harnesses.sh mode is $(stat -c %a /usr/local/lib/vpssetup/vps-harnesses.sh), expected 644"
[[ "$(stat -c %a /usr/local/lib/vpssetup/vps-ui.sh)" == 755 ]] \
    || fail "vps-ui.sh mode is $(stat -c %a /usr/local/lib/vpssetup/vps-ui.sh), expected 755"
[[ "$(stat -c %a "$secret_dir")" == 700 ]] || fail "secret directory mode was loosened"
[[ "$(stat -c %a "$secret_dir/secrets.env")" == 600 ]] || fail "secret file mode was loosened"

sudo -u "$testuser" test -r /usr/local/lib/vpssetup/vps-harnesses.sh \
    || fail "$testuser cannot read vps-harnesses.sh"
sudo -u "$testuser" test -r /usr/local/share/vpssetup/harnesses/omp/UPSTREAM.json \
    || fail "$testuser cannot read vendored harness metadata"
sudo -u "$testuser" test -r /usr/local/share/vpssetup/skillpacks/categories.tsv \
    || fail "$testuser cannot read vendored skillpack catalog"
echo "PASS: umask 077 shared payload is readable by the admin user; secrets stay private"

# Re-run must reopen a tree that an earlier umask 077 install left closed.
sudo chmod 700 /usr/local/lib/vpssetup /usr/local/share/vpssetup
sudo chmod 600 /usr/local/lib/vpssetup/vps-harnesses.sh
sudo bash -c "set -euo pipefail
umask 077
source '$ROOT/lib/vps-menu.sh'
vps_prepare_shared_payload
"
sudo -u "$testuser" test -r /usr/local/lib/vpssetup/vps-harnesses.sh \
    || fail "re-run did not reopen vps-harnesses.sh"
echo "PASS: a previously closed shared payload is reopened"

# Category SKILL.md copies run as root under the inherited umask 077.
sudo bash -c "set -euo pipefail
umask 077
source '$ROOT/lib/vps-thirdparty-skills.sh'
source '$ROOT/lib/vps-harnesses.sh'
source '$ROOT/lib/vps-category-skills.sh'
VPS_USER='$testuser'
home='$home'
src='$ROOT/skillpacks/prompt-master'
dest='$home/.agents/skills/docs-prompt-master'
vps_prepare_user_dir \"\$home/.agents/skills\"
staged=\$(mktemp -d)
vps_category_stage \"\$src\" \"\$staged\" prompt-master
vps_category_rewrite_name \"\$staged/SKILL.md\" docs-prompt-master
rm -rf \"\$dest\"
mkdir -p \"\$dest\"
cp -a \"\$staged\"/. \"\$dest\"/
chown -R '$testuser:$testuser' \"\$dest\"
if declare -F vps_normalize_user_skill_tree >/dev/null 2>&1; then
    vps_normalize_user_skill_tree \"\$dest\"
fi
rm -rf \"\$staged\"
"
[[ "$(sudo stat -c %a "$home/.agents/skills/docs-prompt-master")" == 755 ]] \
    || fail "category skill directory mode is $(sudo stat -c %a "$home/.agents/skills/docs-prompt-master"), expected 755"
[[ "$(sudo stat -c %a "$home/.agents/skills/docs-prompt-master/SKILL.md")" == 644 ]] \
    || fail "category SKILL.md mode is $(sudo stat -c %a "$home/.agents/skills/docs-prompt-master/SKILL.md"), expected 644"
sudo -u "$testuser" test -r "$home/.agents/skills/docs-prompt-master/SKILL.md" \
    || fail "$testuser cannot read installed category SKILL.md"
echo "PASS: category SKILL.md stays readable under umask 077"

# Unchanged re-run must still repair leftover umask 077 modes.
sudo bash -c "set -euo pipefail
umask 077
source '$ROOT/lib/vps-thirdparty-skills.sh'
source '$ROOT/lib/vps-harnesses.sh'
source '$ROOT/lib/vps-category-skills.sh'
INSTALL_CLAUDE_CODE=1
INSTALL_CODEX=0
INSTALL_GEMINI_CLI=0
INSTALL_OPENCODE=0
INSTALL_CRUSH_CLI=0
INSTALL_VIBECODE_CRUSH=0
INSTALL_TMUXAI=0
INSTALL_OMP=0
INSTALL_PI=0
INSTALL_PI_ROAM=0
VPS_USER='$testuser'
VPS_SKILLPACK_STATE='$tmp/category-rerun.tsv'
VPS_SKILLPACK_SHARE='$ROOT/skillpacks'
SKILLPACK_SOURCE=vendored
SKILLPACK_NATIVE_GUIDES=1
VPS_NATIVE_GUIDES_SKILLS=vps-native-guides/motion-stack-picker
vps_install_category_skills '$home'
"
skill_dir="$home/.claude/skills/guide-motion-stack-picker"
sudo test -f "$skill_dir/SKILL.md" || fail "category installer did not write guide-motion-stack-picker"
sudo chmod 700 "$skill_dir"
sudo chmod 600 "$skill_dir/SKILL.md"
sudo bash -c "set -euo pipefail
umask 077
source '$ROOT/lib/vps-thirdparty-skills.sh'
source '$ROOT/lib/vps-harnesses.sh'
source '$ROOT/lib/vps-category-skills.sh'
INSTALL_CLAUDE_CODE=1
INSTALL_CODEX=0
INSTALL_GEMINI_CLI=0
INSTALL_OPENCODE=0
INSTALL_CRUSH_CLI=0
INSTALL_VIBECODE_CRUSH=0
INSTALL_TMUXAI=0
INSTALL_OMP=0
INSTALL_PI=0
INSTALL_PI_ROAM=0
VPS_USER='$testuser'
VPS_SKILLPACK_STATE='$tmp/category-rerun.tsv'
VPS_SKILLPACK_SHARE='$ROOT/skillpacks'
SKILLPACK_SOURCE=vendored
SKILLPACK_NATIVE_GUIDES=1
VPS_NATIVE_GUIDES_SKILLS=vps-native-guides/motion-stack-picker
vps_install_category_skills '$home'
"
[[ "$(sudo stat -c %a "$skill_dir")" == 755 ]] \
    || fail "unchanged category re-run left skill directory mode $(sudo stat -c %a "$skill_dir"), expected 755"
[[ "$(sudo stat -c %a "$skill_dir/SKILL.md")" == 644 ]] \
    || fail "unchanged category re-run left SKILL.md mode $(sudo stat -c %a "$skill_dir/SKILL.md"), expected 644"
sudo -u "$testuser" test -r "$skill_dir/SKILL.md" \
    || fail "$testuser cannot read repaired category SKILL.md"
echo "PASS: unchanged category re-run repairs leftover 0600 SKILL.md files"

# Checklist helpers: missing selected harnesses must fail, not warn.
fns="$(extract_fns "$ROOT/VerifyChecklist.sh" vps_)"
[[ -n "$fns" ]] || fail "could not extract VerifyChecklist helpers"
cat > "$tmp/checklist-harness.sh" <<EOF
#!/bin/bash
set -u
CHK_OK=0
CHK_WARN=0
CHK_FAIL=0
QUIET=1
section() { :; }
ok() { CHK_OK=\$((CHK_OK+1)); echo "ok: \$*"; }
warn() { CHK_WARN=\$((CHK_WARN+1)); echo "warn: \$*"; }
fail() { CHK_FAIL=\$((CHK_FAIL+1)); echo "fail: \$*"; }
note() { :; }
$fns
VPS_USER='$testuser'
INSTALL_OMP=1
INSTALL_MINI_SWE_AGENT=1
INSTALL_PI=1
INSTALL_PI_DURABLE=1
INSTALL_PI_ROAM=1
vps_check_optional_harnesses
printf 'tally ok=%s warn=%s fail=%s\n' "\$CHK_OK" "\$CHK_WARN" "\$CHK_FAIL"
exit \$(( CHK_FAIL > 0 ? 1 : 0 ))
EOF
chmod +x "$tmp/checklist-harness.sh"
set +e
missing_out="$(bash "$tmp/checklist-harness.sh" 2>&1)"
missing_rc=$?
set -e
[[ "$missing_rc" != 0 ]] || fail "missing selected harnesses did not fail the checklist: $missing_out"
printf '%s\n' "$missing_out" | grep -q 'fail=0' && fail "missing harnesses reported fail=0: $missing_out"
printf '%s\n' "$missing_out" | grep -Eq 'fail: .*omp' || fail "missing omp was not a checklist failure: $missing_out"
printf '%s\n' "$missing_out" | grep -Eq 'fail: .*mini' || fail "missing mini-swe-agent was not a checklist failure: $missing_out"
printf '%s\n' "$missing_out" | grep -Eq 'fail: .*pi-durable|fail: .*pi durable' \
    || fail "missing pi-durable was not a checklist failure: $missing_out"
printf '%s\n' "$missing_out" | grep -Eq 'fail: .*pi-roam' || fail "missing pi-roam was not a checklist failure: $missing_out"
echo "PASS: VerifyChecklist fails when selected harnesses are missing"

# Present harnesses pass the same helper.
sudo -u "$testuser" mkdir -p "$home/.local/bin" "$home/.local/share/pi-durable/node_modules/@earendil-works/pi-durable" \
    "$home/.config/systemd/user"
for bin in omp mini mini-swe-agent pi pi-roam; do
    printf '#!/bin/sh\nexit 0\n' | sudo tee "$home/.local/bin/$bin" >/dev/null
    sudo chmod 755 "$home/.local/bin/$bin"
done
sudo chown -R "$testuser:$testuser" "$home/.local" "$home/.config"
printf '%s\n' '[Unit]' 'Description=pi-roam' > "$tmp/pi-roam.service"
sudo cp "$tmp/pi-roam.service" "$home/.config/systemd/user/pi-roam.service"
sudo chown "$testuser:$testuser" "$home/.config/systemd/user/pi-roam.service"
set +e
present_out="$(bash "$tmp/checklist-harness.sh" 2>&1)"
present_rc=$?
set -e
[[ "$present_rc" == 0 ]] || fail "installed harnesses still failed the checklist: $present_out"
printf '%s\n' "$present_out" | grep -q 'fail=0' || fail "installed harnesses reported failures: $present_out"
echo "PASS: VerifyChecklist accepts installed optional harnesses"

# Admin sudo helper.
sudo_fns="$(extract_fns "$ROOT/VerifyChecklist.sh" vps_)"
[[ -n "$sudo_fns" ]] || fail "could not extract VerifyChecklist helpers for sudo"
cat > "$tmp/checklist-sudo.sh" <<EOF
#!/bin/bash
set -u
CHK_OK=0
CHK_WARN=0
CHK_FAIL=0
QUIET=1
section() { :; }
ok() { CHK_OK=\$((CHK_OK+1)); echo "ok: \$*"; }
warn() { CHK_WARN=\$((CHK_WARN+1)); echo "warn: \$*"; }
fail() { CHK_FAIL=\$((CHK_FAIL+1)); echo "fail: \$*"; }
note() { :; }
ENABLE_PASSWORDLESS_SUDO=1
$sudo_fns
VPS_USER="\$1"
vps_check_admin_sudo
printf 'tally ok=%s warn=%s fail=%s\n' "\$CHK_OK" "\$CHK_WARN" "\$CHK_FAIL"
exit \$(( CHK_FAIL > 0 ? 1 : 0 ))
EOF
chmod +x "$tmp/checklist-sudo.sh"
set +e
nosudo_out="$(bash "$tmp/checklist-sudo.sh" "$testuser" 2>&1)"
nosudo_rc=$?
set -e
[[ "$nosudo_rc" != 0 ]] || fail "user without sudo did not fail the checklist: $nosudo_out"
sudo usermod -aG sudo "$testuser"
printf '%s ALL=(ALL) NOPASSWD:ALL\n' "$testuser" | sudo tee "/etc/sudoers.d/90-${testuser}" >/dev/null
sudo chmod 0440 "/etc/sudoers.d/90-${testuser}"
set +e
sudo_out="$(bash "$tmp/checklist-sudo.sh" "$testuser" 2>&1)"
sudo_rc=$?
set -e
sudo rm -f "/etc/sudoers.d/90-${testuser}"
[[ "$sudo_rc" == 0 ]] || fail "sudo-capable admin user failed the checklist: $sudo_out"
echo "PASS: VerifyChecklist fails without admin sudo and passes when sudo is configured"

echo "PASS: shared payload permissions, harness checklist, and admin sudo"
