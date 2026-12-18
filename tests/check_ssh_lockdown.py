#!/usr/bin/env python3
"""Admin SSH lockdown: root stays available until a confirmed key login."""
from pathlib import Path
import os
import stat
import subprocess
import tempfile
import textwrap
import unittest

SCRIPT = Path(__file__).resolve().parents[1] / "scripts" / "ssh-access-policy.sh"


class SshLockdownTests(unittest.TestCase):
    def setUp(self):
        self.scratch = tempfile.TemporaryDirectory()
        self.addCleanup(self.scratch.cleanup)
        root = Path(self.scratch.name)
        self.base = root / "sshd_config"
        self.base.write_text("UsePAM yes\nPermitRootLogin prohibit-password\n")
        self.runtime = root / "run" / "sshd_config"
        self.sentinel = root / "state" / "root-ssh-locked"
        tools = root / "bin"
        tools.mkdir()
        sshd = tools / "sshd"
        sshd.write_text(textwrap.dedent(f"""\
            #!/bin/sh
            if [ "${{SSHD_TEST_FAIL:-}}" = 1 ]; then
                exit 1
            fi
            exit 0
        """))
        sshd.chmod(sshd.stat().st_mode | stat.S_IEXEC)
        self.env = dict(
            os.environ,
            PATH=str(tools) + os.pathsep + os.environ["PATH"],
            VPS_SSH_MODE="bootstrap",
            VPS_ADMIN_USER="admin",
            VPS_SSH_PORT="22",
            VPS_PASSWORD_AUTH="no",
            VPS_BASE_SSHD_CONFIG=str(self.base),
            VPS_RUNTIME_SSHD_CONFIG=str(self.runtime),
            VPS_SENTINEL=str(self.sentinel),
            VPS_SKIP_JOURNAL="1",
            VPS_SKIP_SSHD_RELOAD="1",
            VPS_AUTH_LOGS="",
        )

    def run_policy(self, *args, **env):
        merged = dict(self.env)
        merged.update(env)
        return subprocess.run(
            ["bash", str(SCRIPT), *args],
            env=merged,
            capture_output=True,
            text=True,
        )

    def test_bootstrap_keeps_root_key_login(self):
        result = self.run_policy("apply")
        self.assertEqual(result.returncode, 0, result.stderr)
        text = self.runtime.read_text()
        self.assertIn("# vps-ssh-policy: bootstrap", text)
        self.assertIn("PermitRootLogin prohibit-password", text)
        self.assertIn("PasswordAuthentication no", text)
        self.assertIn("AllowUsers admin root", text)
        self.assertFalse(self.sentinel.exists())

    def test_password_auth_can_stay_open_during_bootstrap(self):
        result = self.run_policy("apply", VPS_PASSWORD_AUTH="yes")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("PasswordAuthentication yes", self.runtime.read_text())

    def test_finalize_waits_for_a_real_sshd_key_login(self):
        log = Path(self.scratch.name) / "auth.log"
        log.write_text(
            "ssh-access-policy: Accepted publickey for admin from 203.0.113.10\n"
        )
        result = self.run_policy("finalize", VPS_AUTH_LOGS=str(log))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("has not logged in", result.stdout)
        self.assertIn("PermitRootLogin prohibit-password", self.runtime.read_text())
        self.assertFalse(self.sentinel.exists())
        check = self.run_policy("--check", VPS_AUTH_LOGS=str(log))
        self.assertEqual(check.returncode, 1)

    def test_confirmed_key_login_locks_root_and_passwords(self):
        log = Path(self.scratch.name) / "auth.log"
        log.write_text(
            "sshd[42]: Accepted publickey for admin from 203.0.113.10 port 22 ssh2\n"
        )
        result = self.run_policy(
            "finalize",
            VPS_AUTH_LOGS=str(log),
            VPS_PASSWORD_AUTH="yes",
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        text = self.runtime.read_text()
        self.assertIn("# vps-ssh-policy: locked", text)
        self.assertIn("PermitRootLogin no", text)
        self.assertIn("PasswordAuthentication no", text)
        self.assertIn("AllowUsers admin\n", text)
        self.assertNotIn("AllowUsers admin root", text)
        self.assertTrue(self.sentinel.is_file())
        self.assertIn("key login for admin", self.sentinel.read_text())

    def test_locked_mode_flips_without_waiting_for_a_login(self):
        result = self.run_policy("apply", VPS_SSH_MODE="locked", VPS_PASSWORD_AUTH="yes")
        self.assertEqual(result.returncode, 0, result.stderr)
        text = self.runtime.read_text()
        self.assertIn("PermitRootLogin no", text)
        self.assertIn("PasswordAuthentication no", text)
        self.assertNotIn("AllowUsers admin root", text)

    def test_existing_lock_is_not_reopened(self):
        self.runtime.parent.mkdir(parents=True)
        self.runtime.write_text("# vps-ssh-policy: locked\nPermitRootLogin no\n")
        result = self.run_policy("apply")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("# vps-ssh-policy: locked", self.runtime.read_text())
        self.assertIn("PermitRootLogin no", self.runtime.read_text())

    def test_rejected_sshd_config_is_left_in_place(self):
        self.runtime.parent.mkdir(parents=True)
        self.runtime.write_text("OLD\n")
        result = self.run_policy("apply", SSHD_TEST_FAIL="1")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.runtime.read_text(), "OLD\n")
        self.assertIn("rejected", result.stderr)


if __name__ == "__main__":
    unittest.main()
