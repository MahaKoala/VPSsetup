#!/usr/bin/env python3
"""Evaluate admin access, firewall, fail2ban, and upgrade policy with Nix."""
import json
from pathlib import Path
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]


def main():
    nix = shutil.which("nix")
    if nix is None:
        print("nix is required for admin access checks", file=sys.stderr)
        return 1
    expression = (
        'import ./tests/admin-access.nix { flake = builtins.getFlake ("path:" + toString ./.); }'
    )
    completed = subprocess.run(
        [nix, "eval", "--impure", "--json", "--expr", expression],
        cwd=ROOT,
        capture_output=True,
        text=True,
    )
    if completed.returncode != 0:
        sys.stderr.write(completed.stderr)
        return completed.returncode
    payload = json.loads(completed.stdout)
    if payload.get("missingPackages"):
        print("missing packages:", ", ".join(payload["missingPackages"]), file=sys.stderr)
    failed = [name for name, ok in payload["results"].items() if ok is not True]
    if failed or not payload.get("ok"):
        print("admin access checks failed:", ", ".join(failed), file=sys.stderr)
        return 1
    print(f"admin access checks passed ({len(payload['results'])})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
