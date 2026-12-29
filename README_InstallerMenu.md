# Installer menu

**Docs:** [Home](README.md) · [Installer](README_SingleFileVPSinit.md) · [Skillpacks](README_Skillpacks.md) · [ICSDS](README_ICSDS.md)

`v1.3.0` is the current stable release. The menu can toggle Tailscale, the six default TUI tools, optional Docker Engine, and the optional Tailscale status dashboard (Extras → Status dashboard / `--dashboard`).

```bash
TAG=v1.3.0
sudo env VPS_SETUP_REF="$TAG" VPS_MENU=1 bash -c "bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/VPSsetup/$TAG/vps-init.sh)"
```

Without the menu:

```bash
TAG=v1.3.0
sudo env VPS_SETUP_REF="$TAG" bash -c "bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/VPSsetup/$TAG/vps-init.sh)"
```

The menu reads `/dev/tty`. It uses whiptail when a terminal exists, and installs whiptail if it is missing. If whiptail cannot run, the same screens are numbered prompts: type numbers to toggle, `a` for all, `n` for none, `b` to go back, `?` for help, Enter to keep the current selection. Long help and review text wraps or scrolls so it still fits an 80x24 terminal.

A preset is a named set of install flags. The Preset screen says that nothing installs until the final confirmation, and that Custom lets you toggle each item. Labels are generated from the same flag table that `vps_apply_preset` applies, so the text cannot drift from the flags.

On a fresh box the Preset screen looks like this:

```text
Preset. A preset fills the install choices. Nothing installs until the final confirmation. Custom lets you toggle each item. Help describes every preset.
Saved choices is unavailable until /etc/vps/bootstrap.env exists.

saved    Unavailable: no saved config at /etc/vps/bootstrap.env
minimal  Core only: user, SSH, UFW, fail2ban, swap, Tailscale, TUI tools
dev      Core + Homebrew, Matt Pocock, Agency, wshobson
full-ai  Core + Homebrew, AI CLIs, ICSDS, ECC, skillpacks
custom   Toggle each item; nothing installs until you confirm
help     Explain each preset; nothing installs from Help
```

After the first install, `saved` shows the path, the saved `VPS_SETUP_REF`, and the file date, for example `Reload /etc/vps/bootstrap.env (ref main, saved 2026-12-28)`. Choosing `saved` when that file is missing explains the path and returns to the Preset screen.

| Preset | What it enables |
|---|---|
| `minimal` | Core only: admin user, SSH keys, SSH hardening, UFW, fail2ban, swap, unattended upgrades, delayed root lockdown. Tailscale and the TUI tools stay on unless you turn them off. Homebrew, AI CLIs, ICSDS, skillpacks, Docker, Node LTS, and DeepSeek stay off. |
| `dev` | Minimal plus the Homebrew catalog and the Matt Pocock, Agency, and wshobson starter skillpacks. AI CLIs, ICSDS, ECC, Docker, and the vendored upstream packs stay off. |
| `full-ai` | Dev plus Claude Code, the Claude statusline, Codex, OpenCode, Crush CLI, Crush config, TmuxAI, ICSDS, `icsds-core`, `vps-ops`, and ECC (`ECC_PROFILE=core`, hooks off). Gemini CLI, omp, mini-swe-agent, pi, pi-durable, pi-roam, Ollama, Docker, the status dashboard, design skills, extra category packs, and the five vendored upstream packs stay off. |
| `saved` | Reloads `/etc/vps/bootstrap.env` when that file exists. Unavailable on a fresh box. |
| `custom` | Walks every checklist so each item can be toggled. |
| `help` | Describes each preset from the same flag table, then returns to Preset. |

Core always includes the admin user, SSH keys, SSH hardening, UFW, fail2ban, swap, unattended upgrades, and delayed root lockdown. Tailscale and the six TUI tools (`bmon`, `iftop`, `vnstat`, `btm`, `gping`, `lsd`) default on. Named presets do not override an explicit `INSTALL_TAILSCALE` or `INSTALL_TUI_TOOLS`.

Screen flow:

1. Preset, with Help available from the same list.
2. Identity on a first install only. Cancel or `b` returns to Preset.
3. A named preset (`saved`, `minimal`, `dev`, `full-ai`) then opens the review screen.
4. Custom walks core hardening, Homebrew packages, AI harnesses, ICSDS, skillpacks, and extras. Each of those screens can go Back.
5. Review lists Enabled and Skipped groups (core, Tailscale, Docker, Homebrew, TUI tools, AI harnesses, skillpacks, and the rest). Install writes the choices and continues. Back opens Custom with the current choices pre-selected. Cancel restores the flags from the start of the menu and writes nothing.

Homebrew packages, AI harnesses (Gemini CLI, omp, mini-swe-agent, pi, pi-durable, and pi-roam are off unless you check them), ICSDS source, skillpacks (Matt Pocock, ECC, The Agency, wshobson/agents, design skills, extra skillpacks by category, and the vendored `agent-skills`, `security-audit`, `obsidian-skills`, `elephant-goldfish`, and `pstack` packs; after one of those five, or `extra-skillpacks`, is checked, the menu asks for `SKILLPACK_SOURCE` as `vendored`, `upstream`, or `upstream-latest`; checking `extra-skillpacks` then asks for categories and then packs or skills, and nothing in those lists starts checked; dev and full-ai turn on The Agency and the wshobson starter set, design skills, extra category packs, and the five vendored upstream packs stay unchecked), extras, then a summary with Install, Back, and Cancel. When one of omp, mini-swe-agent, pi, pi-durable, or pi-roam is checked, the menu asks for `HARNESS_SOURCE` as `upstream` (default), `fork`, or `snapshot`. When pi-roam is checked, the menu also asks for `PI_ROAM_MODE` as `manual` (default) or `auto`. When whiptail can draw, every screen uses it. Cancel writes nothing. `VPS_MENU` is a per-run switch and is not saved. A Tailscale auth key, and any variable whose name contains KEY, TOKEN, SECRET, or PASSWORD, is not written to `bootstrap.env`. Unchecking a skillpack, a design skill, or a wshobson plugin removes the files that item installed when they still match the install record. Other unchecked items stay installed. An edited file is left in place. Checking Gemini CLI installs `@google/gemini-cli` for the admin user. Checking pi-roam writes a localhost-only user unit on `127.0.0.1:8799`.

`NONINTERACTIVE=1` and `VPS_MENU=0` never open the menu. Presets are `minimal`, `dev`, `full-ai`, and `saved`. Explicit environment flags win over a preset.

Context files are taken from the GitHub archive of `VPS_SETUP_REF`, not from a second committed tarball, so they cannot drift from the script at that ref. The archive is rejected if a member has an absolute path, a `..` component, a hard link, a device file, or a symlink that resolves outside the tree.

---

**Docs:** [Home](README.md) · [Installer](README_SingleFileVPSinit.md) · [Skillpacks](README_Skillpacks.md) · [Sample run](README_SampleExperience.md) · [Troubleshooting](README_Troubleshooting.md)
