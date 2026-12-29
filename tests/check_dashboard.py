#!/usr/bin/env python3
"""Non-destructive checks for the optional Tailscale status dashboard."""
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
DASH = ROOT / "vps-dashboard"

installer = (ROOT / "vps-init.sh").read_text()
defaults = (ROOT / "bootstrap.env").read_text()
cloud_init = (ROOT / "cloud-init.yaml").read_text()
worker = (ROOT / "vps-dashboard.sh").read_text()
menu = (ROOT / "lib" / "vps-menu.sh").read_text()

assert 'INSTALL_DASHBOARD="${INSTALL_DASHBOARD:-0}"' in defaults
assert "INSTALL_DASHBOARD" not in cloud_init, "dashboard must stay out of cloud-init"
assert 'if [[ "${INSTALL_DASHBOARD:-0}" == "1" ]]' in installer
assert "worker_scripts+=(vps-dashboard.sh)" in installer
assert "--dashboard) INSTALL_DASHBOARD=1 ;;" in installer
assert "--no-dashboard) INSTALL_DASHBOARD=0 ;;" in installer
assert "INSTALL_DASHBOARD" in installer.split("OPTION_FLAG_NAMES=(")[1].split(")")[0]
assert "minimal|INSTALL_DASHBOARD|0" in menu
assert "dev|INSTALL_DASHBOARD|0" in menu
assert "full-ai|INSTALL_DASHBOARD|0" in menu
assert "dashboard|Tailscale status dashboard" in menu

subprocess.run(["bash", "-n", str(ROOT / "vps-dashboard.sh")], check=True)
subprocess.run(["bash", "-n", str(DASH / "install.sh")], check=True)
subprocess.run(
    ["python3", "-m", "py_compile", str(DASH / "server.py"), str(DASH / "collector.py")],
    check=True,
)

required = [
    "server.py", "collector.py", "index.html", "app.js", "details.html", "details.js",
    "copy.js", "login.html", "sources.html", "install.sh", "README.md", "RULEBOOK.md",
    "systemd/vps-dashboard.service",
    "systemd/vps-dashboard-collector.service",
    "systemd/vps-dashboard-collector.timer",
]
for rel in required:
    path = DASH / rel
    assert path.is_file() and path.stat().st_size > 0, rel

server = (DASH / "server.py").read_text()
assert "crush-solistry-art" not in server
assert "tail46a5aa" not in server
assert 'os.environ.get("VPS_DASHBOARD_DNS")' in server or 'os.environ["VPS_DASHBOARD_DNS"]' in server
assert 'COOKIE = "vps_session"' in server
assert '"127.0.0.1:' in server and "localhost:" in server

install = (DASH / "install.sh").read_text()
assert "VPS_DASHBOARD_DNS" in install
assert "DASHBOARD_PASSWORD_STDIN" in install
assert "tailscale status --json" in install
assert "scrypt" in install
# Never echo the plaintext password variable.
assert not re.search(r'echo\s+"?\$\{?DASHBOARD_PASSWORD', install)
assert 'printf \'%s\' "$DASHBOARD_PASSWORD"' in install

# Repo must not ship secrets, host IPs, or tailnet names.
# (install.sh embeds an scrypt hashing template; that is not a stored hash.)
forbidden = re.compile(
    r"crush-solistry-art|tail46a5aa|crush\.solistry\.art|"
    r"session\.key\s*=\s*[0-9a-f]{32}|"
    r'"hash"\s*:\s*"[A-Za-z0-9+/=]{20,}"|'
    r'"salt"\s*:\s*"[A-Za-z0-9+/=]{8,}"',
    re.I,
)
for path in DASH.rglob("*"):
    if not path.is_file():
        continue
    text = path.read_text(encoding="utf-8", errors="replace")
    assert not forbidden.search(text), f"forbidden host/secret pattern in {path.relative_to(ROOT)}"

docs = (ROOT / "README_Dashboard.md").read_text()
assert (ROOT / "README_Dashboard.md").exists()
assert "sudo argv" in docs or "sudo command line" in docs
assert "INSTALL_DASHBOARD" in docs and "RULEBOOK.md" in docs

# Worker must refuse to persist password-like names.
assert "*PASSWORD*" in worker
assert "refusing to persist" in worker

# Compact, read-only Fail2ban panel: last on the Details page.
detail_html = (DASH / "details.html").read_text()
main_html = detail_html[detail_html.index("<main"):detail_html.index("</main>")]
f2b_start = main_html.index('<article class="card panel" id="fail2ban"')
assert main_html.count('id="fail2ban"') == 1
assert main_html.rfind("<article") == f2b_start, "Fail2ban must be the last Details panel"
assert main_html.rfind("<section", 0, f2b_start) < main_html.rfind("</section>") < f2b_start
assert re.fullmatch(r"\s*<footer>.*</footer>\s*", main_html[main_html.index("</article>", f2b_start) + len("</article>"):], re.S)
detail_js = (DASH / "details.js").read_text()
panel_src = detail_js[detail_js.index("// ---- Fail2ban panel"):detail_js.index("function render(d){")]
assert "f2bmore" in panel_src and "f2bip" in panel_src and "<details" in panel_src
assert "b.unban_command" not in panel_src and "pwcmd" not in panel_src
assert panel_src.count("cmdBlock(") == 3  # two shared commands, plus inactive fallback
assert "sudo fail2ban-client set <jail> unbanip <ip>" in panel_src
assert "sudo fail2ban-client set <jail> unbanip <ip>" in docs
assert "Each address has a Copy button" not in docs
assert not re.search(r"method:\s*['\"](?:POST|PUT|DELETE)|XMLHttpRequest|/api/unban", detail_js)

import shutil
node = shutil.which("node")
if node and subprocess.run([node, "--version"], capture_output=True).returncode != 0:
    node = None
if not node and Path("/usr/local/lib/nodejs/node").is_file():
    node = "/usr/local/lib/nodejs/node"
if node:
    subprocess.run([node, str(ROOT / "tests" / "check_fail2ban_panel.js"), str(DASH)], check=True)

print("PASS: dashboard assets, syntax, Host allow-list, opt-in wiring, no committed secrets")
sys.exit(0)
