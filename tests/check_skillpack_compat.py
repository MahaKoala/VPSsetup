#!/usr/bin/env python3
"""Validate skillpack SKILL.md files for portable, multi-model use.

Zero external dependencies. Native VPSsetup skills are checked strictly.
Vendored upstream skills produce warnings for hooks and model-specific text.
"""
from __future__ import annotations

import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SKILLPACKS = ROOT / "skillpacks"
NATIVE_PACKS = {"icsds-core", "vps-ops", "vps-native-guides"}
SKIP_DIR_NAMES = {
    ".git",
    "bench",
    "containers",
    "site",
    "evals",
    "fixtures",
    "tests",
    "test",
    "node_modules",
    "homepage",
    "docs",
}
ALLOWED_FRONTMATTER = {
    "name",
    "description",
    "license",
    "compatibility",
    "metadata",
    "allowed-tools",
    "argument-hint",
    "disable-model-invocation",
    "user-invocable",
    "version",
}
MODEL_PATTERNS = [
    re.compile(p, re.I)
    for p in (
        r"\bclaude\b",
        r"\bgpt-[0-9]",
        r"\bgemini\b",
        r"\bgrok\b",
        r"\bopenai\b",
        r"\banthropic\b",
        r"\bsonnet\b",
        r"\bopus\b",
        r"\bcursor\b",
        r"\bcodex\b",
    )
]
HOOK_PATTERNS = [
    re.compile(p, re.I)
    for p in (
        r"\bhooks?\b",
        r"sessionstart",
        r"pretooluse",
        r"posttooluse",
    )
]
NATIVE_LOCKIN = [
    re.compile(p, re.I)
    for p in (
        r"only works with",
        r"claude code only",
        r"requires claude",
        r"requires cursor",
        r"you are claude",
        r"you are gpt",
    )
]
SECRET_PATTERNS = [
    re.compile(p)
    for p in (
        r"-----BEGIN (RSA |OPENSSH |EC )?PRIVATE KEY-----",
        r"\bAKIA[0-9A-Z]{16}\b",
        r"\bsk-[A-Za-z0-9]{20,}\b",
        r"\bghp_[A-Za-z0-9]{20,}\b",
        r"\bxox[baprs]-[A-Za-z0-9-]{10,}\b",
    )
]
LICENSE_OK = re.compile(
    r"MIT License|Apache License|Version 2\.0, January 2004|"
    r"BSD 2-Clause|BSD 3-Clause|Redistribution and use in source and binary|"
    r"repository license|VPSsetup",
    re.I,
)
LINK_RE = re.compile(r"\[[^\]]*\]\(([^)]+)\)")
errors: list[str] = []
warnings: list[str] = []


def parse_frontmatter(text: str) -> tuple[dict[str, str], str, str | None]:
    if not text.startswith("---\n") and not text.startswith("---\r\n"):
        return {}, text, "missing YAML frontmatter"
    lines = text.splitlines()
    end = None
    for i, line in enumerate(lines[1:], start=1):
        if line.strip() == "---":
            end = i
            break
    if end is None:
        return {}, text, "unterminated YAML frontmatter"
    data: dict[str, str] = {}
    current = None
    folded: list[str] = []
    for raw in lines[1:end]:
        if not raw.strip() or raw.strip().startswith("#"):
            continue
        if raw.startswith(" ") or raw.startswith("\t"):
            if current:
                folded.append(raw.strip().lstrip("- ").strip("\"'"))
            continue
        if current and folded:
            data[current] = " ".join(folded).strip()
            folded = []
        if ":" not in raw:
            return {}, text, f"invalid frontmatter line: {raw}"
        key, value = raw.split(":", 1)
        current = key.strip()
        value = value.strip()
        if value in {">", "|", ">-", "|-"}:
            folded = []
            data[current] = ""
            continue
        data[current] = value.strip("\"'")
        folded = []
        current = current
    if current and folded:
        data[current] = " ".join(folded).strip()
    body = "\n".join(lines[end + 1 :])
    return data, body, None


def pack_license_ok(pack_dir: Path, skill_dir: Path) -> bool:
    candidates = [
        skill_dir / "LICENSE",
        skill_dir / "LICENSE.txt",
        pack_dir / "LICENSE",
        pack_dir / "LICENSE.txt",
    ]
    for path in candidates:
        if path.is_file() and LICENSE_OK.search(path.read_text(encoding="utf-8", errors="replace")):
            return True
    return False


def should_skip(path: Path) -> bool:
    parts = set(path.parts)
    return bool(parts & SKIP_DIR_NAMES)


def check_links(skill_md: Path, body: str) -> None:
    skill_dir = skill_md.parent
    for raw in LINK_RE.findall(body):
        target = raw.strip().split()[0].strip("<>")
        if not target or target.startswith(("http://", "https://", "mailto:", "#")):
            continue
        file_part = target.split("#", 1)[0]
        if not file_part:
            continue
        resolved = (skill_dir / file_part).resolve()
        if file_part.startswith(("references/", "scripts/", "./references/", "./scripts/")):
            if not resolved.exists():
                errors.append(f"{skill_md.relative_to(ROOT)} -> missing {file_part}")


def check_skill(skill_md: Path) -> None:
    rel = skill_md.relative_to(ROOT)
    pack = rel.parts[1] if len(rel.parts) > 1 else ""
    native = pack in NATIVE_PACKS
    text = skill_md.read_text(encoding="utf-8")
    data, body, problem = parse_frontmatter(text)
    if problem:
        errors.append(f"{rel}: {problem}")
        return
    name = data.get("name", "").strip()
    description = data.get("description", "").strip()
    if not name:
        errors.append(f"{rel}: frontmatter name is required")
    if not description:
        errors.append(f"{rel}: frontmatter description is required")
    elif not (1 <= len(description) <= 1024):
        message = f"{rel}: description length {len(description)} is outside 1..1024"
        if native:
            errors.append(message)
        else:
            warnings.append(message)
    unknown = sorted(key for key in data if key not in ALLOWED_FRONTMATTER)
    if unknown and native:
        errors.append(f"{rel}: native skill has non-standard frontmatter fields {unknown}")
    elif unknown:
        warnings.append(f"{rel}: upstream frontmatter fields {unknown}")
    body_lines = body.count("\n") + (1 if body else 0)
    body_bytes = len(body.encode("utf-8"))
    if body_lines > 500 or body_bytes > 20 * 1024:
        warnings.append(
            f"{rel}: progressive disclosure warning ({body_lines} lines, {body_bytes} bytes)"
        )
    check_links(skill_md, body)
    for pattern in SECRET_PATTERNS:
        if pattern.search(text):
            errors.append(f"{rel}: possible secret material")
            break
    pack_dir = SKILLPACKS / pack
    if pack_dir.is_dir() and not pack_license_ok(pack_dir, skill_md.parent):
        # Existing first-party packs may rely on repository distribution.
        if native and pack == "vps-native-guides":
            errors.append(f"{rel}: native pack is missing a LICENSE file")
        elif not native:
            errors.append(f"{rel}: missing MIT, Apache-2.0, or BSD license")
    haystack = f"{name}\n{description}\n{body}"
    model_hit = any(pattern.search(haystack) for pattern in MODEL_PATTERNS)
    hook_hit = any(pattern.search(haystack) for pattern in HOOK_PATTERNS)
    if native:
        if any(pattern.search(haystack) for pattern in NATIVE_LOCKIN):
            errors.append(f"{rel}: native skill locks itself to one model or harness")
        if hook_hit:
            errors.append(f"{rel}: native skill mentions hooks")
        if name and not re.fullmatch(r"[a-z0-9][a-z0-9-]{0,63}", name):
            errors.append(f"{rel}: native skill name {name!r} is not portable kebab-case")
    else:
        if model_hit:
            warnings.append(f"{rel}: upstream skill mentions a specific model or harness")
        if hook_hit:
            warnings.append(f"{rel}: upstream skill mentions hooks")


def iter_skill_files() -> list[Path]:
    found: list[Path] = []
    if not SKILLPACKS.is_dir():
        return found
    for dirpath, dirnames, filenames in os.walk(SKILLPACKS):
        dirnames[:] = [d for d in dirnames if d not in SKIP_DIR_NAMES and not d.startswith(".")]
        if "SKILL.md" in filenames:
            path = Path(dirpath) / "SKILL.md"
            if not should_skip(path.relative_to(SKILLPACKS)):
                found.append(path)
    return sorted(found)


def main() -> int:
    skills = iter_skill_files()
    if not skills:
        print("FAIL: no SKILL.md files found under skillpacks/", file=sys.stderr)
        return 1
    native_found = 0
    for skill_md in skills:
        rel = skill_md.relative_to(ROOT)
        if len(rel.parts) > 1 and rel.parts[1] in NATIVE_PACKS:
            native_found += 1
        check_skill(skill_md)
    if native_found < 2:
        errors.append("native guides motion-stack-picker and multi-model-prompting were not found")
    for item in warnings:
        print(f"WARN: {item}")
    if errors:
        print("Skillpack compatibility errors:", file=sys.stderr)
        for item in errors:
            print(f"  {item}", file=sys.stderr)
        return 1
    print(
        f"PASS: checked {len(skills)} SKILL.md files "
        f"({len(warnings)} warnings, native skills strict)"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
