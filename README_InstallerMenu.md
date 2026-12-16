# Installer menu

`v1.2.0` is not tagged yet. The snippet applies once that tag is released. Until then, use the newest existing tag.

```bash
TAG="${TAG:-v1.2.0}"
sudo env VPS_SETUP_REF="$TAG" VPS_MENU=1 bash -c "bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/VPSsetup/$TAG/vps-init.sh)"
```

The menu reads `/dev/tty`. It uses whiptail when a terminal exists, and installs whiptail if it is missing. If whiptail cannot run, the same screens are numbered prompts: type numbers to toggle, `a` for all, `n` for none, Enter to keep the current selection.

Screens, in order: preset, identity (first install only), core hardening (Tailscale is the only toggle), Homebrew packages, AI harnesses (Gemini CLI is off unless you check it), ICSDS source, skillpacks, extras, then a summary with Install, Back, and Cancel. Cancel writes nothing. A re-run with `VPS_MENU=1` preselects the saved flags. Unchecking an item does not uninstall it.

`NONINTERACTIVE=1` and `VPS_MENU=0` never open the menu. Presets are `minimal`, `dev`, `full-ai`, and `saved`. Explicit environment flags win over a preset.

Context files are taken from the GitHub archive of `VPS_SETUP_REF`, not from a second committed tarball, so they cannot drift from the script at that ref. The archive is rejected if it contains an absolute path, `..`, or a symlink that escapes the tree.
