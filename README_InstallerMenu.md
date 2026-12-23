# Installer menu

**Docs:** [Home](README.md) · [Installer](README_SingleFileVPSinit.md) · [Skillpacks](README_Skillpacks.md) · [ICSDS](README_ICSDS.md)

`v1.3.0` is the current stable release. The menu can toggle Tailscale, the six default TUI tools, and optional Docker Engine.

```bash
TAG=v1.3.0
sudo env VPS_SETUP_REF="$TAG" VPS_MENU=1 bash -c "bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/vpssetup/$TAG/vps-init.sh)"
```

Without the menu:

```bash
TAG=v1.3.0
sudo env VPS_SETUP_REF="$TAG" bash -c "bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/vpssetup/$TAG/vps-init.sh)"
```

The menu reads `/dev/tty`. It uses whiptail when a terminal exists, and installs whiptail if it is missing. If whiptail cannot run, the same screens are numbered prompts: type numbers to toggle, `a` for all, `n` for none, Enter to keep the current selection.

Screens, in order: preset, identity (first install only), core hardening (Tailscale and the TUI tools are the toggles; both default on), Homebrew packages, AI harnesses (Gemini CLI, omp, mini-swe-agent, pi, pi-durable, and pi-roam are off unless you check them), ICSDS source, skillpacks (Matt Pocock, ECC, The Agency, wshobson/agents, design skills, extra skillpacks by category, and the vendored `agent-skills`, `security-audit`, `obsidian-skills`, `elephant-goldfish`, and `pstack` packs; after one of those five, or `extra-skillpacks`, is checked, the menu asks for `SKILLPACK_SOURCE` as `vendored`, `upstream`, or `upstream-latest`; checking `extra-skillpacks` then asks for categories and then packs or skills, and nothing in those lists starts checked; dev and full-ai turn on The Agency and the wshobson starter set, design skills, extra category packs, and the five vendored upstream packs stay unchecked), extras, then a summary with Install, Back, and Cancel. When one of omp, mini-swe-agent, pi, pi-durable, or pi-roam is checked, the menu asks for `HARNESS_SOURCE` as `upstream` (default), `fork`, or `snapshot`. When pi-roam is checked, the menu also asks for `PI_ROAM_MODE` as `manual` (default) or `auto`. When whiptail can draw, every screen uses it. Cancel writes nothing. `VPS_MENU` is a per-run switch and is not saved. A Tailscale auth key, and any variable whose name contains KEY, TOKEN, SECRET, or PASSWORD, is not written to `bootstrap.env`. Unchecking a skillpack, a design skill, or a wshobson plugin removes the files that item installed when they still match the install record. Other unchecked items stay installed. An edited file is left in place. Checking Gemini CLI installs `@google/gemini-cli` for the admin user. Checking pi-roam writes a localhost-only user unit on `127.0.0.1:8799`.

`NONINTERACTIVE=1` and `VPS_MENU=0` never open the menu. Presets are `minimal`, `dev`, `full-ai`, and `saved`. Explicit environment flags win over a preset.

Context files are taken from the GitHub archive of `VPS_SETUP_REF`, not from a second committed tarball, so they cannot drift from the script at that ref. The archive is rejected if a member has an absolute path, a `..` component, a hard link, a device file, or a symlink that resolves outside the tree.

---

**Docs:** [Home](README.md) · [Installer](README_SingleFileVPSinit.md) · [Skillpacks](README_Skillpacks.md) · [Sample run](README_SampleExperience.md) · [Troubleshooting](README_Troubleshooting.md)
