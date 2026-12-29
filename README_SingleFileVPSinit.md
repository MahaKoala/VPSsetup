# One-line VPSsetup: providers without cloud-init

**Docs:** [Home](README.md) · [Scripts](README_VPSscripts.md) · [Menu](README_InstallerMenu.md) · [Sample run](README_SampleExperience.md) · [Troubleshooting](README_Troubleshooting.md)

**The same worker scripts power every setup method.** The one-line installer is a small *orchestrator*, not a second embedded copy of the workers. It downloads each worker from the same repository ref and stores them in `/usr/local/sbin`. You can later run any worker individually. Network access to GitHub is needed on the first installation.

Supported hosts: Ubuntu 20.04, 22.04, 24.04, 26.04 LTS and Debian 12, 13. Debian 11 is refused.

```mermaid
flowchart TD
    A[vps-init.sh] --> B[Save bootstrap.env]
    B --> C[Fetch lib/*.sh]
    C --> D[Stage standalone workers]
    D --> E[vps-swap.sh]
    E --> F[vps-bootstrap.sh]
    F --> G[vps-harden.sh]
    G --> H[Optional tools / skillpacks / ICSDS / Crush]
    H --> I[VerifyChecklist.sh]
```

## One-command quickstart

Interactive wizard:

```bash
sudo env VPS_SETUP_REF=main bash -c "bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/VPSsetup/main/vps-init.sh)"
```

Non-interactive:

```bash
sudo env VPS_USER=maha SSH_ID=mahakoala NONINTERACTIVE=1 RUN_VERIFY=1 VPS_SETUP_REF=main \
  bash -c "bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/VPSsetup/main/vps-init.sh)"
```

Reports after install:

```bash
sudo /usr/local/sbin/vps-init.sh --report
sudo /usr/local/sbin/vps-init.sh --list-runs
sudo /usr/local/sbin/vps-init.sh --log /var/log/vps-bootstrap/latest.log
```

Installer colors honor `NO_COLOR`, `TERM=dumb`, non-TTY stdout, `FORCE_COLOR=1`, and `--no-color`.

## Interactive one-liner

Log in through SSH or the provider console, then:

```bash
TAG="${TAG:-v1.3.0}"
sudo env VPS_SETUP_REF="$TAG" bash -c "bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/VPSsetup/${TAG}/vps-init.sh)"
```

Do not pipe the installer into bash. A package installer started from that pipe can read the rest of the script and skip later stages. The command above downloads inside the root shell.

The installer asks for admin username, optional hostname, SSHID/GitHub key source, Homebrew, optional AI tools, and Tailscale. On a TTY it starts with a Preset screen whose labels describe `minimal`, `dev`, `full-ai`, `saved`, and `custom`, then a review screen with Install, Back, and Cancel. Nothing installs until Install is confirmed. The fresh account has no password by default. Never close your existing root session before a new SSH-key login succeeds. See [the installer menu](README_InstallerMenu.md).

## Noninteractive one-liner

Supply a key source *before* running. Set `VPS_SETUP_REF` to a reviewed release/tag/SHA for reproducibility, or omit to use `main`.

```bash
TAG="${TAG:-v1.3.0}"
sudo env VPS_USER=maha SSH_ID=mahakoala VPS_SETUP_REF="$TAG" \
  VPS_HOSTNAME=hel4.deployed.digital NONINTERACTIVE=1 RUN_VERIFY=1 \
  bash -c "bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/VPSsetup/${TAG}/vps-init.sh)"
```

The `VPS_SETUP_REF` value selects the worker versions. New configuration is saved at `/etc/vps/bootstrap.env` with mode `0600`. An existing configuration is preserved unless `OVERWRITE_CONFIG=1` is deliberately supplied.

## What the installer actually does

1. Downloads the shared `bootstrap.env` defaults when no saved configuration exists (or applies a `VPS_PRESET` / menu choices).
2. Saves a shell-escaped configuration and stages workers into `/usr/local/sbin`: `vps-init.sh`, `vps-swap.sh`, `vps-bootstrap.sh`, `vps-harden.sh`, `vps-finalize-lockdown.sh`, fail2ban helpers, `vps-tools.sh`, `vps-skillpacks.sh`, `vps-icsds.sh`, `VerifyChecklist.sh`, plus optional `vps-vibecode-crush.sh`, `vps-dashboard.sh`, and `vps-deepseek-superagent.sh` when those flags are on.
3. Runs swap, base bootstrap, and hardening, in that order. Hardening enables the root-SSH finalize timer; lockdown itself waits for the admin user's first key login.
4. Runs the optional full tools worker when `INSTALL_TOOLS=1` or individual CLI flags are set. `INSTALL_TOOLS=1` also turns Homebrew and its package list on.
5. Runs skillpacks and ICSDS when their flags or a preset enable them.
6. **Separately**, runs the modular Crush worker only if `INSTALL_VIBECODE_CRUSH=1`, and the status dashboard only if `INSTALL_DASHBOARD=1` / `--dashboard`.
7. Optionally stages (but never executes) the DeepSeek Super-Agent research source with `STAGE_DEEPSEEK_SUPERAGENT=1`.
8. Runs verification with `RUN_VERIFY=1` or for interactive installations.

Cloud-init calls **this same** `vps-init.sh` with its prewritten environment file. It does not contain or run a separate copy of bootstrap/harden logic.

## Independent workers

```bash
sudo /usr/local/sbin/vps-init.sh --report         # latest bootstrap tally
sudo /usr/local/sbin/vps-swap.sh                  # RAM-aware swap only
sudo /usr/local/sbin/vps-bootstrap.sh             # packages, user, validated SSH keys
sudo /usr/local/sbin/vps-harden.sh                # SSH/UFW/Tailscale security
sudo /usr/local/sbin/vps-finalize-lockdown.sh     # after admin key login
sudo /usr/local/sbin/vps-tools.sh                 # optional developer tools
sudo /usr/local/sbin/vps-skillpacks.sh            # optional skillpacks
sudo /usr/local/sbin/vps-icsds.sh                 # optional ICSDS
sudo /usr/local/sbin/vps-dashboard.sh             # optional Tailscale dashboard
sudo /usr/local/sbin/VerifyChecklist.sh           # audit
```

All workers read `/etc/vps/bootstrap.env` when present; they do not depend on any cloud-init execution history. To run a single worker before the main installer, copy `bootstrap.env` to `/etc/vps/bootstrap.env`, edit the settings, and download just the requested worker.

## Configuration highlights

| Setting | Default | Meaning |
|---|---|---|
| `VPS_PRESET` | empty | `minimal`, `dev`, `full-ai`, or `saved` (noninteractive); menu offers the same plus `custom` |
| `FIRST_LOGIN_PASSWORD_PROMPT` | `0` | SSH-key-only initial user; never invents a password |
| `SSH_ID_TYPED_KEYS` | `ED25519 ECDSA RSA` | Additional typed SSHID fetches; a 404 does not remove valid base keys |
| `SWAP_MODE` | `auto` | Independent RAM-aware swap worker; `off` skips |
| `SWAP_PERCENT` | `50` | 50% of detected RAM, bounded by configured minimum/maximum |
| `INSTALL_BREW` | `0` | Optional Homebrew |
| `INSTALL_TOOLS` | `0` | Optional complete agent suite; requires Homebrew |
| `INSTALL_TUI_TOOLS` | `1` | `bmon`, `iftop`, `vnstat`, `bottom`/`btm`, `gping`, `lsd`. Skip with `INSTALL_TUI_TOOLS=0` or `--no-tui-tools` |
| `INSTALL_DOCKER` | `0` | Official Docker Engine (`docker-ce`, `containerd.io`, Buildx, Compose v2) for Coolify/Dokploy over SSH. Enable with `INSTALL_DOCKER=1` or `--docker` |
| `INSTALL_DASHBOARD` | `0` | Optional Tailscale status dashboard. Enable with `INSTALL_DASHBOARD=1` or `--dashboard` |
| `INSTALL_TAILSCALE` | `1` | Install and join Tailscale when an auth key is present |
| `INSTALL_VIBECODE_CRUSH` | `0` | **Optional Crush worker only**, separate from full agent suite |
| `CRUSH_MCP_PROFILE` | `core` | `none`, `core`, or `extended` MCPs |
| `CRUSH_LSP_PROFILE` | `web,python` | Selected language servers: `web,python,go,rust,none` |
| `CRUSH_INSTALL_ROOT` | `0` | Root Crush profile is opt-in; user account default |
| `STAGE_DEEPSEEK_SUPERAGENT` | `0` | Clone research prototype only; no build or execution |
| `SKILLPACK_SOURCE` | `vendored` | Skillpack tree: `vendored`, `upstream`, or `upstream-latest` (also `--source`) |
| `ENABLE_UFW` / `ENABLE_FAIL2BAN` / `ENABLE_UNATTENDED` | `1` | Firewall, fail2ban, and unattended upgrades (auto-reboot default `03:30`) |
| `PUBLIC_SSH_ALLOWED` | `1` | Leave public SSH available initially |
| `TAILNET_SSH_VERIFIED` | `0` | Must be `1` **after** a successful separate tailnet SSH login to disable public SSH |
| `TAILSCALE_AUTHKEY` | empty | Installs Tailscale; authenticate later without storing a permanent key in user-data |

CLI flags on `vps-init.sh`: `--tui-tools` / `--no-tui-tools`, `--docker` / `--no-docker`, `--dashboard` / `--no-dashboard`, `--source vendored|upstream|upstream-latest`, `--no-color`, plus post-install `--report`, `--list-runs`, `--log`, `--history`, `--quiet`.

## Optional modular AI setup (without cloud-init)

To install Crush **without** the full AI toolkit, select it explicitly at first boot:

```bash
TAG="${TAG:-v1.3.0}"
sudo env VPS_USER=maha SSH_ID=mahakoala NONINTERACTIVE=1 VPS_SETUP_REF="$TAG" \
  INSTALL_BREW=1 INSTALL_VIBECODE_CRUSH=1 \
  CRUSH_MCP_PROFILE=core CRUSH_LSP_PROFILE=web,python \
  bash -c "bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/VPSsetup/${TAG}/vps-init.sh)"
```

This opt-in is independent of the minimal `cloud-init.yaml` defaults. If the user already exists, you can run just `vps-vibecode-crush.sh` instead. [See the Crush guide](README_VibecodeCrush.md).

## Tailscale and public SSH lockdown

Tailscale network access and **Tailscale SSH** are different permissions; the sample `tailscale.json` must be applied in your Tailscale admin portal and the VPS must have `tag:vps` for its policy to match.

After you have opened a second SSH session over Tailscale:

```bash
sudo sed -i 's/^PUBLIC_SSH_ALLOWED=.*/PUBLIC_SSH_ALLOWED="0"/' /etc/vps/bootstrap.env
echo 'TAILNET_SSH_VERIFIED="1"' | sudo tee -a /etc/vps/bootstrap.env
sudo /usr/local/sbin/vps-harden.sh
```

The hardener preserves unrelated UFW rules and manages the project SSH rules. Keep your original console session until new access works.

## Logs and recovery

```bash
sudo tail -n 100 /var/log/vps-bootstrap/latest.log
sudo /usr/local/sbin/vps-init.sh --report
sudo /usr/local/sbin/vps-init.sh --list-runs
sudo tail -n 100 /var/log/hetzner-firstboot.log    # cloud-init only
sudo /usr/local/sbin/VerifyChecklist.sh
```

See [Hetzner deployment guide](docs/HETZNER.md) and [troubleshooting](README_Troubleshooting.md).

---

**Docs:** [Home](README.md) · [Scripts](README_VPSscripts.md) · [Menu](README_InstallerMenu.md) · [Sample run](README_SampleExperience.md) · [Skillpacks](README_Skillpacks.md) · [Troubleshooting](README_Troubleshooting.md) · [Hetzner](docs/HETZNER.md)
