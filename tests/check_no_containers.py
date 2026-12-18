#!/usr/bin/env python3
"""Fail if the NixOS configuration mentions a container engine or orchestrator.

The Ubuntu shell installer is out of scope. This scan covers the declarative
NixOS tree only.
"""
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]

FILES = [
    "flake.nix",
    "configuration.nix",
    "vps_configuration.nix",
    "settings.nix",
    "justfile",
    "lib/import-directory.nix",
    "docs/NIXOS-ARCHITECTURE.md",
    "secrets/README.md",
]
DIRECTORIES = ["modules", "services", "scripts"]

PATTERNS = [
    re.compile(pattern, re.IGNORECASE)
    for pattern in (
        r"virtualisation\.docker",
        r"virtualisation\.podman",
        r"virtualisation\.oci-containers",
        r"services\.k3s",
        r"services\.kubernetes",
        r"\bdocker\b",
        r"\bpodman\b",
        r"\bkubernetes\b",
        r"\bk3s\b",
        r"\bk8s\b",
        r"\bkubectl\b",
        r"\bkubelet\b",
        r"\bkubeadm\b",
        r"\bcontainerd\b",
        r"\bcri-o\b",
        r"\bnerdctl\b",
        r"\bminikube\b",
    )
]


def tracked_files():
    for relative in FILES:
        path = ROOT / relative
        if not path.is_file():
            raise SystemExit(f"missing NixOS file: {relative}")
        yield path
    for directory in DIRECTORIES:
        root = ROOT / directory
        if not root.is_dir():
            raise SystemExit(f"missing NixOS directory: {directory}")
        for path in sorted(root.rglob("*")):
            if path.is_file():
                yield path


def main():
    failures = []
    for path in tracked_files():
        text = path.read_text(errors="replace")
        for pattern in PATTERNS:
            if pattern.search(text):
                failures.append(f"{path.relative_to(ROOT)}: {pattern.pattern}")
    containers = ROOT / "modules" / "containers.nix"
    if containers.exists():
        failures.append("modules/containers.nix must not exist")
    if failures:
        print("container-runtime references found:", file=sys.stderr)
        print("\n".join(failures), file=sys.stderr)
        return 1
    print(f"no container-runtime references in {len(list(tracked_files()))} NixOS files")
    return 0


if __name__ == "__main__":
    sys.exit(main())
