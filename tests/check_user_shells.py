#!/usr/bin/env python3
"""Execute extracted production user blocks with isolated sudo/download/tool mocks.

No root, network, package installation, or real login profiles are used. The sudo
mock clears the environment and preserves argv; the bash shim skips host profiles.
Only the fixed absolute brew path is redirected to the fixture executable.
"""
from pathlib import Path
import re
import shlex
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]
BOOTSTRAP = (ROOT / "vps-bootstrap.sh").read_text(encoding="utf-8")
HELPER = re.search(r"^run_as_user\(\).*", BOOTSTRAP, re.M).group()
BREW = "/home/linuxbrew/.linuxbrew/bin/brew"


def block(marker):
    match = re.search(
        rf"^\s*run_as_user[^\n]*<<'{marker}'\n.*?^{marker}$",
        BOOTSTRAP, re.M | re.S,
    )
    assert match, marker
    return match.group().replace(BREW, '"$MOCK_BIN/brew"')


PRELUDE = r'''set -euo pipefail
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
export MOCK_HOME="$stage/user home" MOCK_BIN="$stage/bin" TRACE="$stage/trace"
export REAL_BASH="$BASH"
mkdir -p "$MOCK_HOME" "$MOCK_BIN" "$stage/parent"
touch "$TRACE" "$MOCK_HOME/should-not-match"
cd "$stage/parent"
export PATH="$MOCK_BIN:$PATH"
VPS_USER=fixture
# Child HOME must come from the target account, not the caller.
export HOME="$stage/parent" BREW_PACKAGES=parent-poison NVM_VERSION=parent-poison
sudo() {
    [[ "$1" == -Hu && "$2" == fixture && "$3" == env ]] || return 90
    shift 2
    command env -i HOME="$MOCK_HOME" PATH="$PATH" MOCK_BIN="$MOCK_BIN" \
        MOCK_HOME="$MOCK_HOME" TRACE="$TRACE" REAL_BASH="$REAL_BASH" \
        FAIL_CURL="${FAIL_CURL:-0}" FAIL_INSTALL="${FAIL_INSTALL:-0}" \
        FAIL_SHELLENV="${FAIL_SHELLENV:-0}" FAIL_NVM="${FAIL_NVM:-0}" "$@"
}
cat > "$MOCK_BIN/bash" <<'SHIM'
#!/bin/bash
if [[ "${1:-}" == -l ]]; then
    [[ "$#" == 2 && "$2" == -s ]] || exit 91
    shift
fi
exec "$REAL_BASH" --noprofile --norc "$@"
SHIM
cat > "$MOCK_BIN/brew" <<'BREW'
#!/bin/bash
[[ "$PWD" == "$MOCK_HOME" ]] || exit 92
printf 'brew <%s>\n' "$*" >> "$TRACE"
case "$1" in
    shellenv) [[ "$FAIL_SHELLENV" == 0 ]] || exit 23; echo ':' ;;
    list) [[ "${3:-}" == installed ]] ;;
    install) [[ "$2" != fail ]] ;;
esac
BREW
cat > "$MOCK_BIN/curl" <<'CURL'
#!/bin/bash
[[ "$PWD" == "$MOCK_HOME" ]] || exit 92
printf 'curl <%s>\n' "$*" >> "$TRACE"
# Even on download failure, emit valid partial shell content. It must NOT run.
cat <<'INSTALLER'
[[ "$PWD" == "$MOCK_HOME" ]] || exit 92
echo installer-ran >> "$TRACE"
[[ "$FAIL_INSTALL" == 0 ]] || exit 24
if [[ -n "${NVM_DIR:-}" ]]; then
    mkdir -p "$NVM_DIR"
    cat > "$NVM_DIR/nvm.sh" <<'NVM'
nvm() { printf 'nvm <%s>\n' "$*" >> "$TRACE"; [[ "$FAIL_NVM" == 0 ]]; }
node() { echo node >> "$TRACE"; }
npm() { echo npm >> "$TRACE"; }
corepack() { return 1; }
NVM
else
    [[ "$NONINTERACTIVE" == 1 ]] || exit 93
fi
INSTALLER
[[ "$FAIL_CURL" == 0 ]] || exit 22
CURL
chmod +x "$MOCK_BIN/"*
'''


class UserShellTests(unittest.TestCase):
    def run_block(self, marker, setup="", expected=0):
        # Run the block in a fresh shell so errexit is not suppressed by an if/!.
        source = HELPER + "\n" + block(marker)
        script = PRELUDE + "\n" + setup + "\n"
        script += "printf '%s\\n' " + shlex.quote(source) + ' > "$stage/block.sh"\n'
        script += r'''
export -f sudo
export VPS_USER
set +e
"$REAL_BASH" "$stage/block.sh"
rc=$?
set -e
cat "$TRACE"
exit "$rc"
'''
        result = subprocess.run(["bash", "-s"], input=script, text=True,
                                capture_output=True, timeout=30)
        self.assertEqual(result.returncode, expected, result.stdout + result.stderr)
        return result.stdout

    def test_homebrew_installer_in_target_home(self):
        self.assertIn("installer-ran", self.run_block("BREW_INSTALL_EOF"))

    def test_partial_download_is_not_executed(self):
        for marker in ("BREW_INSTALL_EOF", "NVM_INSTALL_EOF"):
            with self.subTest(marker=marker):
                out = self.run_block(marker, "export FAIL_CURL=1", 22)
                self.assertNotIn("installer-ran", out)

    def test_installer_failure_propagates(self):
        for marker in ("BREW_INSTALL_EOF", "NVM_INSTALL_EOF"):
            with self.subTest(marker=marker):
                self.run_block(marker, "export FAIL_INSTALL=1", 24)

    def test_brew_setup_preserves_newlines(self):
        out = self.run_block("BREW_SETUP_EOF")
        self.assertIn("brew <analytics off>", out)
        self.assertIn("brew <update>", out)

    def test_package_list_and_optional_failure(self):
        out = self.run_block("BREW_PACKAGES_EOF",
                             "export BREW_PACKAGES='installed oven-sh/bun/bun fail after *'")
        self.assertNotIn("brew <install installed>", out)
        for pkg in ("oven-sh/bun/bun", "fail", "after", "*"):
            self.assertIn(f"brew <install {pkg}>", out)
        self.assertIn("warn|brew fail|install failed", out)
        self.assertNotIn("parent-poison", out)
        self.assertNotIn("should-not-match", out)

    def test_empty_packages(self):
        out = self.run_block("BREW_PACKAGES_EOF", "export BREW_PACKAGES=''")
        self.assertNotIn("brew <install", out)

    def test_failed_home_stops_all_blocks(self):
        for marker in ("BREW_INSTALL_EOF", "BREW_SETUP_EOF", "BREW_PACKAGES_EOF", "NVM_INSTALL_EOF"):
            with self.subTest(marker=marker):
                out = self.run_block(marker, 'export MOCK_HOME="$stage/missing home"', 1)
                self.assertNotIn("curl <", out)
                self.assertNotIn("brew <", out)

    def test_shellenv_failure_stops_brew(self):
        for marker in ("BREW_SETUP_EOF", "BREW_PACKAGES_EOF"):
            with self.subTest(marker=marker):
                out = self.run_block(marker, "export FAIL_SHELLENV=1", 23)
                self.assertNotIn("brew <install", out)
                self.assertNotIn("brew <update>", out)

    def test_nvm_version_and_commands(self):
        out = self.run_block("NVM_INSTALL_EOF", "export NVM_VERSION=v0.40.3")
        self.assertIn("nvm/v0.40.3/install.sh", out)
        self.assertIn("nvm <install --lts>", out)
        self.assertIn("nvm <alias default lts/*>", out)
        self.assertIn("npm", out)

    def test_existing_nvm_skips_download(self):
        out = self.run_block("NVM_INSTALL_EOF", r'''
mkdir -p "$MOCK_HOME/.nvm"
printf '%s\n' 'nvm() { :; }; node() { :; }; npm() { :; }; corepack() { :; }' > "$MOCK_HOME/.nvm/nvm.sh"
''')
        self.assertNotIn("curl <", out)

    def test_nvm_failure_is_not_masked_by_node_version(self):
        out = self.run_block("NVM_INSTALL_EOF", "export FAIL_NVM=1", 1)
        self.assertNotIn("nvm <alias", out)
        self.assertNotIn("\nnode\n", out)

    def test_verification_home_with_spaces(self):
        text = (ROOT / "VerifyChecklist.sh").read_text(encoding="utf-8")
        command = re.search(r"if (sudo -Hu .*?); then", text).group(1)
        script = PRELUDE + '\ntool=bash\n' + command.replace(
            'sudo -Hu "$VPS_USER" bash -lc',
            'env HOME="$MOCK_HOME" "$REAL_BASH" --noprofile --norc -c')
        result = subprocess.run(["bash", "-s"], input=script, text=True,
                                capture_output=True, timeout=30)
        self.assertEqual(result.returncode, 0, result.stderr)
        script = script.replace('tool=bash', 'MOCK_HOME="$stage/missing"\ntool=bash')
        result = subprocess.run(["bash", "-s"], input=script, text=True,
                                capture_output=True, timeout=30)
        self.assertNotEqual(result.returncode, 0)

    def test_tools_failed_home_stops_before_installers(self):
        text = (ROOT / "vps-tools.sh").read_text(encoding="utf-8")
        prefix = text.split("<<'INNER_EOF'\n", 1)[1].split("# [STATUS]", 1)[0]
        script = PRELUDE + '\nexport HOME="$stage/missing"\n' + prefix
        script += '\necho installer-ran\n'
        result = subprocess.run(["bash", "-s"], input=script, text=True,
                                capture_output=True, timeout=30)
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertNotIn("installer-ran", result.stdout)

    def test_tools_failed_pipeline_reports_warning(self):
        text = (ROOT / "vps-tools.sh").read_text(encoding="utf-8")
        prefix = text.split("<<'INNER_EOF'\n", 1)[1].split("# [STATUS]", 1)[0]
        install = re.search(r"    if curl -fsSL https://claude.ai/install.sh.*?    fi",
                            text, re.S).group()
        script = PRELUDE + '\nexport HOME="$MOCK_HOME"\n' + prefix + r'''
curl() { return 22; }
bash() { cat >/dev/null; }
_st() { printf '%s|%s|%s\n' "$@"; }
''' + install
        result = subprocess.run(["bash", "-s"], input=script, text=True,
                                capture_output=True, timeout=30)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("warn|claude-code|installer failed", result.stdout)
        self.assertNotIn("ok|claude-code", result.stdout)

    def test_no_sudo_login_command_wrappers(self):
        for path in ROOT.rglob("*.sh"):
            text = path.read_text(encoding="utf-8")
            for line in text.splitlines():
                if line.lstrip().startswith(("#", "echo ")):
                    continue
                self.assertNotRegex(line, r"\bsudo\s+-[A-Za-z]*i[A-Za-z]*\s+",
                                    str(path.relative_to(ROOT)))


if __name__ == "__main__":
    unittest.main(verbosity=2)
