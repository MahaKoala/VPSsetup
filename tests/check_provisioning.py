#!/usr/bin/env python3
"""Static provisioning parity checks: safe to run without root or a VPS."""
from pathlib import Path
import subprocess
import json
import re

import yaml

ROOT = Path(__file__).resolve().parents[1]
cloud_path = ROOT / "cloud-init.yaml"
cloud = cloud_path.read_bytes()
assert cloud.startswith(b"#cloud-config\n"), "cloud-init must start on line one"
assert len(cloud) < 32 * 1024, "Hetzner user-data exceeds 32 KiB"
parsed = yaml.safe_load(cloud)
assert isinstance(parsed["write_files"], list)
assert "runcmd" in parsed
files = {entry["path"]: entry["content"] for entry in parsed["write_files"]}
assert "/etc/vps/bootstrap.env" in files
assert "/usr/local/sbin/hetzner-firstboot.sh" in files

config = files["/etc/vps/bootstrap.env"]
for setting in (
    "VPS_USER=", "VPS_HOSTNAME=", "SSH_ID=", "SSH_ID_TYPED_KEYS=",
    "FIRST_LOGIN_PASSWORD_PROMPT=", "SWAP_MODE=", "SWAP_PERCENT=",
    "TAILNET_SSH_VERIFIED=", "VPS_SETUP_REF=",
):
    assert setting in config, setting

worker_names = (
    "vps-init.sh",
    "vps-swap.sh", "vps-bootstrap.sh", "vps-harden.sh",
    "vps-finalize-lockdown.sh", "vps-fail2ban-allowlist-expire.sh",
    "vps-fail2ban-ignore-jump.sh",
    "vps-tools.sh", "vps-skillpacks.sh", "vps-icsds.sh", "VerifyChecklist.sh",
)
installer = (ROOT / "vps-init.sh").read_text()
for worker in worker_names:
    assert (ROOT / worker).exists(), worker
    assert worker in installer, f"installer must fetch {worker}"
    subprocess.run(["bash", "-n", str(ROOT / worker)], check=True)

for entrypoint in ("vps-init.sh", "firstrun.sh", "addnew-sshid-key.sh", "addupdate-sshid-key.sh"):
    subprocess.run(["bash", "-n", str(ROOT / entrypoint)], check=True)

assert "vps-init.sh" in files["/usr/local/sbin/hetzner-firstboot.sh"]
assert "vps-bootstrap.sh" not in files["/usr/local/sbin/hetzner-firstboot.sh"]
assert "vps-init.sh" in (ROOT / "firstrun.sh").read_text()
assert "BOOTSTRAP_EOF" not in installer, "do not embed duplicate workers"
assert "HARDEN_EOF" not in installer
assert "Protocol 2" not in (ROOT / "vps-harden.sh").read_text()
assert "ufw --force reset" not in (ROOT / "vps-harden.sh").read_text()
assert "TAILNET_SSH_VERIFIED" in (ROOT / "vps-harden.sh").read_text()
# Regression: OpenSSH may report "without-password" for "prohibit-password".
harden_text = (ROOT / "vps-harden.sh").read_text()
start = harden_text.index("    canonical_root_login() {")
end = harden_text.index("\n    }", start) + len("\n    }")
normalize_fn = harden_text[start:end]
for original, expected in (
    ("without-password", "prohibit-password"),
    ("prohibit-password", "prohibit-password"),
    ("no", "no"),
    ("yes", "yes"),
):
    output = subprocess.check_output(
        ["bash", "-c", normalize_fn + '\ncanonical_root_login "$1"', "_", original],
        text=True,
    )
    assert output == expected, f"{original}: expected {expected}, got {output}"
assert harden_text.index('systemctl mask ssh.socket') > harden_text.index('EFFECTIVE="$(sshd -T)"'), "Do not mask socket before validating SSH policy"
assert "disable --now ssh.socket" not in harden_text, "disable --now ssh.socket orphans the listener"
assert "systemctl disable ssh.socket" in harden_text
assert "systemctl restart ssh.service" not in harden_text, "restarting ssh.service while the socket holds port 22 drops SSH"
assert "reload-or-restart" not in harden_text, "reload-or-restart starts ssh when the unit looks inactive and kills the live listener"
assert "systemctl reload ssh.service" in harden_text
assert 'sport = :' in harden_text
assert "kill -HUP" in harden_text
finalize_text = (ROOT / "vps-finalize-lockdown.sh").read_text()
assert "systemctl restart" not in finalize_text
assert "reload-or-restart" not in finalize_text
assert "systemctl reload" in finalize_text
assert 'sport = :' in finalize_text
assert "kill -HUP" in finalize_text
assert "FIRST_LOGIN_PASSWORD_PROMPT" in (ROOT / "vps-bootstrap.sh").read_text()
assert "ECDSA-SK" in (ROOT / "vps-bootstrap.sh").read_text()
subprocess.run(["bash", str(ROOT / "tests" / "check_finalize_no_login.sh")], check=True)
subprocess.run(["bash", str(ROOT / "tests" / "check_fail2ban_allowlist.sh")], check=True)
subprocess.run(["bash", str(ROOT / "tests" / "check_fail2ban_ignore_jump.sh")], check=True)
subprocess.run(["bash", str(ROOT / "tests" / "check_vps_init_ref.sh")], check=True)
subprocess.run(["bash", str(ROOT / "tests" / "check_option_flags.sh")], check=True)
subprocess.run(["bash", str(ROOT / "tests" / "check_brew_names.sh")], check=True)
subprocess.run(["bash", str(ROOT / "tests" / "check_thirdparty_skills.sh")], check=True)
subprocess.run(["bash", str(ROOT / "tests" / "check_vendored_skillpacks.sh")], check=True)
subprocess.run(["bash", str(ROOT / "tests" / "check_vendored_harnesses.sh")], check=True)
subprocess.run(["bash", str(ROOT / "tests" / "check_harness_install_perms.sh")], check=True)
subprocess.run(["bash", str(ROOT / "tests" / "check_menu_and_icsds.sh")], check=True)
subprocess.run(["bash", str(ROOT / "tests" / "check_preset_menu.sh")], check=True)
subprocess.run(["bash", str(ROOT / "tests" / "check_vm13.sh")], check=True)
subprocess.run(["bash", str(ROOT / "tests" / "check_statusline_install.sh")], check=True)
subprocess.run(["bash", str(ROOT / "tests" / "check_ssh_port_listening.sh")], check=True)
subprocess.run(["bash", str(ROOT / "tests" / "check_tui_tools.sh")], check=True)
subprocess.run(["bash", str(ROOT / "tests" / "check_docker.sh")], check=True)
subprocess.run(["bash", str(ROOT / "tests" / "check_bootstrap_run_logs.sh")], check=True)
subprocess.run(["bash", str(ROOT / "tests" / "check_ui_color.sh")], check=True)
subprocess.run(["bash", str(ROOT / "tests" / "check_landlock_abi.sh")], check=True)
subprocess.run(["python3", str(ROOT / "tests" / "check_markdown_links.py")], check=True)
subprocess.run(["python3", str(ROOT / "tests" / "check_sbin_install_docs.py")], check=True)
subprocess.run(["python3", str(ROOT / "tests" / "check_skillpack_compat.py")], check=True)

bootstrap_text = (ROOT / "vps-bootstrap.sh").read_text()
tools_text = (ROOT / "vps-tools.sh").read_text()
assert "sudo -Hiu" not in bootstrap_text
assert "sudo -Hiu" not in tools_text
assert "tealdeer" in (ROOT / "bootstrap.env").read_text()
assert " tldr " not in (ROOT / "bootstrap.env").read_text()
installer_lines = [line.strip() for line in installer.splitlines() if line.strip()]
assert installer_lines[-1] == 'run_vps_init "$@"', installer_lines[-1]
assert "VPS_INIT_DONE=1" in installer
heredoc = tools_text.split("<<'INNER_EOF'", 1)[1].split("\nINNER_EOF\n", 1)[0]
after_user = tools_text.split("\nINNER_EOF\n", 1)[1]
assert "statusline" not in heredoc
assert '_st ok "tmuxai" "already installed"' in heredoc
assert heredoc.index('_st ok "tmuxai" "already installed"') < heredoc.index("get.tmuxai.dev")
assert "HOME=/root" in after_user
assert "${VPS_SETUP_REF}" in after_user
for script_name in (
    "vps-bootstrap.sh", "vps-tools.sh", "vps-vibecode-crush.sh", "vps-deepseek-superagent.sh",
):
    body = (ROOT / script_name).read_text()
    for line in body.splitlines():
        stripped = line.strip()
        if stripped.startswith("#") or stripped.startswith("echo ") or stripped.startswith("printf "):
            continue
        if re.search(
            r"(^|[;&|(]|then |elif )(brew install |npm i |npm install |git clone )",
            stripped,
        ):
            assert "</dev/null" in stripped, f"{script_name}: {stripped}"
        if "| bash" in stripped or "|bash" in stripped:
            raise AssertionError(f"{script_name} still pipes an installer into bash: {stripped}")

script = ROOT / "tests" / "_firstboot_extracted.sh"
try:
    script.write_text(files["/usr/local/sbin/hetzner-firstboot.sh"])
    subprocess.run(["bash", "-n", str(script)], check=True)
finally:
    script.unlink(missing_ok=True)

# Reference documentation must accompany portable provisioning.
assert (ROOT / "docs" / "HETZNER.md").exists()
policy_text = (ROOT / "tailscale.json").read_text()
policy = json.loads("\n".join(
    line for line in policy_text.splitlines()
    if not line.lstrip().startswith("//")
))
assert any("tcp:22" in grant["ip"] for grant in policy["grants"])
assert any("maha" in rule["users"] for rule in policy["ssh"])
assert "vps-init.sh" in (ROOT / "cloud-init.yaml").read_text()
assert "BASE must be a directory" not in installer
print(f"PASS: cloud-init {len(cloud)} bytes, independent workers, shell syntax and safety invariants")
