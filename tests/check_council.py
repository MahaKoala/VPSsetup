#!/usr/bin/env python3
"""Static checks for the council/ layer. No root or VPS needed."""
from pathlib import Path
import json, re, subprocess, yaml

ROOT = Path(__file__).resolve().parents[1]
C = ROOT / "council"
ci = (C / "cloud-init/council-node.yaml").read_bytes()
assert ci.startswith(b"#cloud-config\n") and len(ci) < 32 * 1024
doc = yaml.safe_load(ci)
env = {e["path"]: e["content"] for e in doc["write_files"]}["/etc/vps/bootstrap.env"]
for key in ("VPS_SETUP_REF=", "PUBLIC_SSH_ALLOWED=\"1\"", "TAILNET_SSH_VERIFIED=\"0\"", "INSTALL_DOCKER=\"0\"", "INSTALL_TOOLS=\"0\"", "COUNCIL_ROLE="):
    assert key in env, key
assert 'VPS_SETUP_REF="main"' not in env, "pin VPSsetup to a reviewed commit"
for sh in [*C.glob("*.sh"), *C.glob("bin/*.sh"), *C.glob("compose/initdb/*.sh")]:
    subprocess.run(["bash", "-n", str(sh)], check=True)
for y in C.glob("compose/*.yml"):
    d = yaml.safe_load(y.read_text())
    for name, svc in (d.get("services") or {}).items():
        for p in svc.get("ports", []):
            assert str(p).startswith("127.0.0.1:"), f"{y.name}:{name} publishes {p} beyond localhost"

def hujson(s):
    out, i, ins = [], 0, False
    while i < len(s):
        ch = s[i]
        if ins:
            out.append(ch)
            if ch == "\\":
                out.append(s[i + 1]); i += 1
            elif ch == '"':
                ins = False
        elif ch == '"':
            ins = True; out.append(ch)
        elif s.startswith("//", i):
            while i < len(s) and s[i] != "\n":
                i += 1
            continue
        else:
            out.append(ch)
        i += 1
    return json.loads(re.sub(r",(\s*[}\]])", r"\1", "".join(out)))

for f in C.glob("tailscale/*.hujson"):
    pol = hujson(f.read_text())
    declared = set(pol["tagOwners"])
    used = set(re.findall(r"tag:[a-z0-9-]+", json.dumps({k: v for k, v in pol.items() if k != "tagOwners"})))
    assert used <= declared, f"{f.name}: undeclared {used - declared}"
print("council checks passed")
