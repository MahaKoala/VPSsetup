#!/usr/bin/env python3
"""Catch drift between documented /usr/local/sbin commands and the installer."""
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
INSTALLER = (ROOT / "vps-init.sh").read_text()
SBIN_REF = re.compile(r"/usr/local/sbin/([A-Za-z0-9._-]+)")


def installed_worker_names(text: str) -> set[str]:
    names: set[str] = set()
    in_array = False
    for raw in text.splitlines():
        line = raw.strip()
        if line.startswith("worker_scripts=("):
            in_array = True
            continue
        if in_array:
            if line == ")":
                in_array = False
                continue
            if line and not line.startswith("#"):
                names.add(line)
            continue
        extra = re.fullmatch(r"worker_scripts\+=\(([^)]+)\)", line)
        if extra:
            names.add(extra.group(1).strip())
    return names


def referenced_sbin_names() -> dict[str, list[str]]:
    found: dict[str, list[str]] = {}
    sources = sorted(ROOT.glob("README*.md"))
    sources.append(ROOT / "vps-init.sh")
    for path in sources:
        for lineno, line in enumerate(path.read_text().splitlines(), 1):
            if path.name == "vps-init.sh" and "vps_ui_cmd" not in line and "vps_ui_info" not in line:
                continue
            for name in SBIN_REF.findall(line):
                found.setdefault(name, []).append(f"{path.name}:{lineno}")
    return found


def is_installed(name: str, workers: set[str]) -> bool:
    if name in workers:
        return True
    # fail2ban ignorecommand is installed as the worker without the .sh suffix.
    if f"{name}.sh" in workers:
        return True
    return False


def main() -> int:
    workers = installed_worker_names(INSTALLER)
    errors: list[str] = []

    if "vps-init.sh" not in workers:
        errors.append("vps-init.sh is missing from the installed worker set")

    if "stage_workers" not in INSTALLER or "install_staged_workers" not in INSTALLER:
        errors.append("installer must keep the staged download and install path")

    refs = referenced_sbin_names()
    if "vps-init.sh" not in refs:
        errors.append("docs or installer hints no longer mention /usr/local/sbin/vps-init.sh")

    for name, locations in sorted(refs.items()):
        if not is_installed(name, workers):
            errors.append(
                f"/usr/local/sbin/{name} is referenced in {', '.join(locations)} "
                "but is not installed by vps-init.sh"
            )

    checklist = (ROOT / "VerifyChecklist.sh").read_text()
    if "/usr/local/sbin/vps-init.sh" not in checklist:
        errors.append("VerifyChecklist.sh does not check /usr/local/sbin/vps-init.sh")
    if not re.search(
        r'warn "/usr/local/sbin/vps-init\.sh is missing or not executable',
        checklist,
    ):
        errors.append("VerifyChecklist.sh must warn, not fail, when vps-init.sh is missing")

    if errors:
        print("FAIL: installed sbin scripts drifted from docs/hints:", file=sys.stderr)
        for item in errors:
            print(f"  {item}", file=sys.stderr)
        return 1

    print(
        "PASS: vps-init.sh is installed and every documented "
        "/usr/local/sbin command is in the installer worker set"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
