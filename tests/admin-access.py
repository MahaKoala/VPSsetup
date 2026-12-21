#!/usr/bin/env python3
"""Evaluate admin access, firewall, fail2ban, and upgrade policy with Nix."""
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
EXPRESSION = (
    'import ./tests/admin-access.nix { flake = builtins.getFlake ("path:" + toString ./.); }'
)
NON_ADMIN_USER = "maha"


def evaluate(nix, root):
    completed = subprocess.run(
        [nix, "eval", "--impure", "--json", "--expr", EXPRESSION],
        cwd=root,
        capture_output=True,
        text=True,
    )
    if completed.returncode != 0:
        sys.stderr.write(completed.stderr)
        return None, completed.returncode
    return json.loads(completed.stdout), 0


def report(payload, label):
    if payload.get("missingPackages"):
        print("missing packages:", ", ".join(payload["missingPackages"]), file=sys.stderr)
    failed = [name for name, ok in payload["results"].items() if ok is not True]
    if failed or not payload.get("ok"):
        print(f"admin access checks failed ({label}):", ", ".join(failed), file=sys.stderr)
        return 1
    print(f"admin access checks passed ({label}: {len(payload['results'])})")
    return 0


def copy_flake(destination):
    ignore = shutil.ignore_patterns(".git", "result", "result-*", "__pycache__")
    shutil.copytree(ROOT, destination, ignore=ignore, dirs_exist_ok=True)


def with_admin_user(settings_text, admin_user):
    updated, count = re.subn(
        r'adminUser = "[^"]+";',
        f'adminUser = "{admin_user}";',
        settings_text,
        count=1,
    )
    if count != 1:
        raise SystemExit("settings.nix is missing a single adminUser assignment")
    return updated


def main():
    nix = shutil.which("nix")
    if nix is None:
        print("nix is required for admin access checks", file=sys.stderr)
        return 1

    payload, status = evaluate(nix, ROOT)
    if payload is None:
        return status
    if report(payload, "configured adminUser"):
        return 1

    with tempfile.TemporaryDirectory() as scratch:
        replica = Path(scratch) / "flake"
        copy_flake(replica)
        settings = replica / "settings.nix"
        settings.write_text(with_admin_user(settings.read_text(), NON_ADMIN_USER))
        payload, status = evaluate(nix, replica)
        if payload is None:
            return status
        if report(payload, f"adminUser = {NON_ADMIN_USER}"):
            return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
