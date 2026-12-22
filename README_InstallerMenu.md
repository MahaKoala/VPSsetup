# Installer menu

`v1.3.0` is the current stable release.

```bash
TAG=v1.3.0
sudo env VPS_SETUP_REF="$TAG" VPS_MENU=1 bash -c "bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/vpssetup/$TAG/vps-init.sh)"
```

Without the menu:

```bash
TAG=v1.3.0
sudo env VPS_SETUP_REF="$TAG" bash -c "bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/vpssetup/$TAG/vps-init.sh)"
```

The installer accepts Ubuntu, including 26.04 LTS and 26.10, and Debian 12 and 13. Debian 11 is refused. RHEL, Rocky Linux, SLES, and Fedora are outside this installer.

The menu reads `/dev/tty`. It uses whiptail when a terminal exists, and installs whiptail if it is missing. If whiptail cannot run, the same screens are numbered prompts: type numbers to toggle, `a` for all, `n` for none, Enter to keep the current selection.

Screens, in order: preset, identity (first install only), core hardening (Tailscale is the only toggle), Homebrew packages, AI harnesses (Gemini CLI is off unless you check it), ICSDS source, skillpacks (Matt Pocock, ECC, The Agency, wshobson/agents, design skills, the post-quantum checklist, and the vendored `agent-skills`, `security-audit`, `obsidian-skills`, `elephant-goldfish`, and `pstack` packs; dev and full-ai turn on The Agency and the wshobson starter set; design skills, the post-quantum checklist, and the five vendored upstream packs stay unchecked; if one of those five is checked, the menu asks for `SKILLPACK_SOURCE`), extras, then a summary with Install, Back, and Cancel. When whiptail can draw, every screen uses it. Cancel writes nothing. `VPS_MENU` is a per-run switch and is not saved. A Tailscale auth key, and any variable whose name contains KEY, TOKEN, SECRET, or PASSWORD, is not written to `bootstrap.env`. `SKILLPACK_PQC` is saved as `0` or `1`. The pq-migrate pin is saved. No token is saved with it. Unchecking a skillpack, a design skill, a wshobson plugin, or the post-quantum checklist removes the files that item installed when they still match the install record. Other unchecked items stay installed. An edited file is left in place. Checking Gemini CLI installs `@google/gemini-cli` for the admin user.

`NONINTERACTIVE=1` and `VPS_MENU=0` never open the menu. Presets are `minimal`, `dev`, `full-ai`, and `saved`. Explicit environment flags win over a preset.

Context files are taken from the GitHub archive of `VPS_SETUP_REF`, not from a second committed tarball, so they cannot drift from the script at that ref. The archive is rejected if a member has an absolute path, a `..` component, a hard link, a device file, or a symlink that resolves outside the tree.
