#!/usr/bin/env python3
"""Temporary ignore addresses and jump-host DNS matching."""
from pathlib import Path
import os
import stat
import subprocess
import textwrap
import unittest

ROOT = Path(__file__).resolve().parents[1]
SYNC = ROOT / "scripts" / "fail2ban-sync-ignore.sh"
IGNORE = ROOT / "scripts" / "fail2ban-ignore-hosts.sh"
SECURITY = (ROOT / "modules" / "security.nix").read_text()


class Fail2banPolicyTests(unittest.TestCase):
    def test_module_wires_tailnet_range_and_jump_hosts(self):
        self.assertIn("100.64.0.0/10", SECURITY)
        self.assertIn("fd7a:115c:a1e0::/48", SECURITY)
        self.assertIn("services.tailscale.enable", SECURITY)
        self.assertIn("temporaryIgnoreIP", SECURITY)
        self.assertIn("ignoreHosts", SECURITY)
        self.assertIn("fail2ban-ignore-hosts", SECURITY)

    def sync(self, root: Path, now: str, permanent: list[str], temporary: list[str]):
        permanent_file = root / "permanent.txt"
        temporary_file = root / "temporary.txt"
        dropin = root / "jail.d" / "99-vps-temporary.conf"
        permanent_file.write_text("".join(f"{ip}\n" for ip in permanent))
        temporary_file.write_text("".join(f"{line}\n" for line in temporary))
        env = dict(
            os.environ,
            VPS_F2B_PERMANENT=str(permanent_file),
            VPS_F2B_TEMPORARY=str(temporary_file),
            VPS_F2B_JAIL_DROPIN=str(dropin),
            VPS_NOW=now,
            VPS_SKIP_FAIL2BAN_RELOAD="1",
        )
        result = subprocess.run(
            ["bash", str(SYNC)],
            env=env,
            capture_output=True,
            text=True,
        )
        return result, dropin

    def test_temporary_address_expires_without_dropping_permanent_ranges(self):
        import tempfile
        with tempfile.TemporaryDirectory() as scratch:
            root = Path(scratch)
            permanent = ["127.0.0.1/8", "::1", "100.64.0.0/10"]
            temporary = ["203.0.113.50 2027-03-15"]
            before, dropin = self.sync(root, "2027-03-14", permanent, temporary)
            self.assertEqual(before.returncode, 0, before.stderr)
            text = dropin.read_text()
            self.assertIn("203.0.113.50", text)
            self.assertIn("100.64.0.0/10", text)
            self.assertIn("127.0.0.1/8", text)
            on_day, dropin = self.sync(root, "2027-03-15", permanent, temporary)
            self.assertEqual(on_day.returncode, 0, on_day.stderr)
            self.assertFalse(dropin.exists())

    def test_ignore_hosts_matches_forward_dns_and_rejects_ptr_only(self):
        import tempfile
        with tempfile.TemporaryDirectory() as scratch:
            root = Path(scratch)
            tools = root / "bin"
            tools.mkdir()
            getent = tools / "getent"
            getent.write_text(textwrap.dedent("""\
                #!/usr/bin/env python3
                import os, sys
                kind, query = sys.argv[1], sys.argv[2]
                forward = {
                    "jump.mahakoala.net": "203.0.113.10",
                    "ptr-only.example": "198.51.100.8",
                }
                if kind == "ahosts" and query in forward:
                    print(f"{forward[query]} STREAM {query}")
                    raise SystemExit(0)
                if kind == "hosts" and query == "203.0.113.20":
                    print("203.0.113.20 jump.mahakoala.net")
                    raise SystemExit(0)
                raise SystemExit(2)
            """))
            getent.chmod(getent.stat().st_mode | stat.S_IEXEC)
            hosts = root / "hosts"
            hosts.write_text("jump.mahakoala.net\n")
            env = dict(
                os.environ,
                PATH=str(tools) + os.pathsep + os.environ["PATH"],
                FAIL2BAN_IGNORE_HOSTS_FILE=str(hosts),
                FAIL2BAN_DNS_BUDGET="3",
            )
            env.pop("FAIL2BAN_IGNORE_HOSTS", None)

            def run(ip):
                return subprocess.run(
                    ["bash", str(IGNORE), ip],
                    env=env,
                    capture_output=True,
                    text=True,
                )

            self.assertEqual(run("203.0.113.10").returncode, 0)
            self.assertNotEqual(run("198.51.100.9").returncode, 0)
            # PTR names the jump host, but that name does not forward-resolve here.
            self.assertNotEqual(run("203.0.113.20").returncode, 0)

    def test_empty_host_list_fails_closed(self):
        env = dict(os.environ, FAIL2BAN_IGNORE_HOSTS="   ")
        result = subprocess.run(
            ["bash", str(IGNORE), "203.0.113.10"],
            env=env,
            capture_output=True,
            text=True,
        )
        self.assertNotEqual(result.returncode, 0)


if __name__ == "__main__":
    unittest.main()
