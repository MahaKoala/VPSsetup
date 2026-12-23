#!/usr/bin/env python3
"""Fail if a relative Markdown file link does not resolve."""
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
LINK = re.compile(r"\[[^\]]*\]\(([^)]+)\)")
SKIP_PREFIXES = ("http://", "https://", "mailto:", "#")
# Upstream skill copies keep example links and plugin-root placeholders.
# Each pack README.md is the upstream README after the pack-root layout.
VENDORED_UPSTREAM_PACKS = {
    "agent-skills",
    "security-audit",
    "obsidian-skills",
    "elephant-goldfish",
    "pstack",
    "superpowers",
    "ponytail",
    "planning-with-files",
    "i-have-adhd",
    "prompt-master",
    "marketingskills",
    "anthropic-skills",
    "stitch-skills",
    "brag",
    "understand-anything",
}

missing = []
for path in sorted(ROOT.rglob("*.md")):
    rel = path.relative_to(ROOT)
    if any(part.startswith(".") for part in rel.parts):
        continue
    if (
        len(rel.parts) >= 2
        and rel.parts[0] == "skillpacks"
        and rel.parts[1] in VENDORED_UPSTREAM_PACKS
    ):
        continue
    # Vendored harness snapshots keep upstream relative links.
    if rel.parts and rel.parts[0] == "harnesses":
        continue
    text = path.read_text(encoding="utf-8")
    for raw in LINK.findall(text):
        target = raw.strip().split()[0].strip("<>")
        if not target or target.startswith(SKIP_PREFIXES):
            continue
        file_part = target.split("#", 1)[0]
        if not file_part:
            continue
        resolved = (path.parent / file_part).resolve()
        try:
            resolved.relative_to(ROOT.resolve())
        except ValueError:
            missing.append(f"{path.relative_to(ROOT)} -> {target} (escapes repo)")
            continue
        if not resolved.exists():
            missing.append(f"{path.relative_to(ROOT)} -> {target}")

if missing:
    print("Broken relative Markdown links:", file=sys.stderr)
    for item in missing:
        print(f"  {item}", file=sys.stderr)
    sys.exit(1)

print("PASS: every relative Markdown file link resolves")
