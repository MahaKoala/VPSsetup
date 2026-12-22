#!/usr/bin/env python3
"""Verify full-parity vendored skillpacks, pins, licenses, and lean skill discovery."""
from __future__ import annotations

import hashlib
import json
import os
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
PACKS = {
    "agent-skills": {
        "commit": "6d9652ef3c1d10676d2bd61284e66c86cd3c6b41",
        "license": "MIT",
        "url": "https://github.com/addyosmani/agent-skills",
        "markers": ["LICENSE", "skills/using-agent-skills/SKILL.md", "evals", "docs"],
    },
    "security-audit": {
        "commit": "ff8913ca900023b4b50b7d0db54fb9c321d7d29f",
        "license": "MIT",
        "url": "https://github.com/cloudflare/security-audit-skill",
        "markers": [
            "LICENSE",
            "skills/security-audit/SKILL.md",
            "bench",
            "containers",
            "bench/audit-variants/lean/SKILL.md",
        ],
    },
    "obsidian-skills": {
        "commit": "43d0e1faa2c671b07264cfd5e2406d6f5745eba5",
        "license": "MIT",
        "url": "https://github.com/obsidianmd/obsidian-skills",
        "markers": [
            "LICENSE",
            "plugins/obsidian/skills/obsidian-markdown/SKILL.md",
            "plugins/obsidian/assets/icon.png",
        ],
    },
    "elephant-goldfish": {
        "commit": "636786c9706f999006deaf9d729e50580b3ae885",
        "license": "Apache-2.0",
        "url": "https://github.com/google/elephant-goldfish-model",
        "markers": [
            "LICENSE",
            "skills/egm/SKILL.md",
            "openai/skills/egm-in-chat/SKILL.md",
            "site",
            "docs",
            "resources",
            "agents",
            "scripts",
        ],
    },
    "pstack": {
        "commit": "6e5454d3122958dd6a90e7299668a37cf2440ec3",
        "license": "MIT",
        "url": "https://github.com/cursor/plugins",
        "markers": [
            "LICENSE",
            "skills/poteto-mode/SKILL.md",
            "automations/benny/skills/setup-benny/SKILL.md",
            "docs/guide/images/router.jpg",
            "assets/logo.png",
        ],
    },
}


def fail(message: str) -> None:
    print(f"FAIL: {message}", file=sys.stderr)
    raise SystemExit(1)


def tree_digest(pack_dir: Path) -> tuple[str, int]:
    # Sort the finished rows. os.walk follows filesystem listing order, which
    # differs between machines and made the recorded digest fail in CI.
    rows = []
    files = 0
    for dirpath, dirnames, filenames in os.walk(pack_dir, followlinks=False):
        dirnames[:] = sorted(name for name in dirnames if name != ".git")
        base = Path(dirpath)
        for name in dirnames:
            path = base / name
            if path.is_symlink():
                rel = path.relative_to(pack_dir).as_posix()
                rows.append(f"link {rel} {os.readlink(path)}")
        for name in sorted(filenames):
            if name == "UPSTREAM.json" and base == pack_dir:
                continue
            path = base / name
            rel = path.relative_to(pack_dir).as_posix()
            if path.is_symlink():
                rows.append(f"link {rel} {os.readlink(path)}")
            elif path.is_file():
                digest = hashlib.sha256(path.read_bytes()).hexdigest()
                rows.append(f"file {rel} {digest}")
                files += 1
    rows.sort()
    tree = hashlib.sha256(("\n".join(rows) + "\n").encode()).hexdigest()
    return tree, files


def lean_skills(pack_dir: Path) -> list[Path]:
    found = []
    for skill in pack_dir.rglob("SKILL.md"):
        if not skill.is_file() or skill.is_symlink():
            continue
        rel = skill.parent.relative_to(pack_dir)
        if "skills" in rel.parts:
            found.append(skill.parent)
    return found


def main() -> int:
    versions = (ROOT / "skillpacks" / "VERSIONS.tsv").read_text(encoding="utf-8")
    settings = (ROOT / "settings.nix").read_text(encoding="utf-8")
    for pack, expect in PACKS.items():
        pack_dir = ROOT / "skillpacks" / pack
        if not pack_dir.is_dir():
            fail(f"missing skillpacks/{pack}")
        if (pack_dir / ".git").exists():
            fail(f"{pack} still contains .git")
        meta_path = pack_dir / "UPSTREAM.json"
        if not meta_path.is_file():
            fail(f"{pack} is missing UPSTREAM.json")
        meta = json.loads(meta_path.read_text(encoding="utf-8"))
        if meta.get("upstream_commit") != expect["commit"]:
            fail(f"{pack} commit is {meta.get('upstream_commit')}")
        if meta.get("license") != expect["license"]:
            fail(f"{pack} license is {meta.get('license')}")
        if meta.get("upstream_url") != expect["url"]:
            fail(f"{pack} url is {meta.get('upstream_url')}")
        if meta.get("full_parity") is not True:
            fail(f"{pack} is not marked full_parity")
        license_text = (pack_dir / "LICENSE").read_text(encoding="utf-8", errors="replace")
        if expect["license"] == "MIT" and "MIT License" not in license_text:
            fail(f"{pack} LICENSE is not MIT")
        if expect["license"] == "Apache-2.0" and "Apache License" not in license_text:
            fail(f"{pack} LICENSE is not Apache-2.0")
        for marker in expect["markers"]:
            if not (pack_dir / marker).exists():
                fail(f"{pack} is missing upstream path {marker}")
        digest, files = tree_digest(pack_dir)
        if digest != meta.get("tree_sha256"):
            fail(
                f"{pack} tree_sha256 does not match the vendored files "
                f"(recorded {meta.get('tree_sha256')}, computed {digest})"
            )
        if files != meta.get("file_count"):
            fail(f"{pack} file_count is {meta.get('file_count')}, found {files}")
        skills = list(pack_dir.rglob("SKILL.md"))
        skills = [path for path in skills if path.is_file() and not path.is_symlink()]
        if len(skills) != meta.get("skill_count"):
            fail(f"{pack} skill_count is {meta.get('skill_count')}, found {len(skills)}")
        lean = lean_skills(pack_dir)
        if len(lean) != meta.get("lean_skill_count"):
            fail(f"{pack} lean_skill_count is {meta.get('lean_skill_count')}, found {len(lean)}")
        if expect["commit"] not in versions:
            fail(f"VERSIONS.tsv does not pin {pack}")
        if f"{pack}.enable = false;" not in settings:
            fail(f"settings.nix does not default {pack} to disabled")
        if 'source = "vendored";' not in settings:
            fail("settings.nix does not default skillpacks.source to vendored")
        print(f"PASS: {pack} full tree, pin, license, and lean skill count")
    if "6d9652ef3c1d10676d2bd61284e66c86cd3c6b41" not in versions:
        fail("VERSIONS.tsv is missing the agent-skills pin")
    print("PASS: VERSIONS.tsv records the five pinned upstream commits")
    return 0


if __name__ == "__main__":
    sys.exit(main())
