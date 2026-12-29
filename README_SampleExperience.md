# Sample Experience — portable VPSsetup (current)

**Docs:** [Home](README.md) · [Installer](README_SingleFileVPSinit.md) · [Troubleshooting](README_Troubleshooting.md)

This walkthrough illustrates the **current shared-worker installer** rather than the previous embedded 70 KB wizard. Command output is illustrative; the exact hostname and keys depend on your configuration. Supported hosts are Ubuntu 20.04, 22.04, 24.04, 26.04 LTS and Debian 12, 13.

## Entry point A — Hetzner cloud-init

1. Create a Hetzner VPS on a supported Ubuntu or Debian image, selecting a known-good public SSH key.
2. Open [cloud-init.yaml](cloud-init.yaml) and set `VPS_USER`, `VPS_HOSTNAME` and `SSH_ID`.
3. Copy the whole file (starting `#cloud-config`) into Hetzner's Cloud config field.
4. Boot; the wrapper downloads `vps-init.sh` and the shared workers.

```text
======== VPSsetup installer ========
=== VPSsetup: main ===
[INFO] Downloading shared standalone worker scripts
=== Stage 1: dynamic swap ===
[swap] RAM=3806MB; creating 1903MB at /swapfile
=== Stage 2: OS packages, user, SSH keys ===
--- User: maha ---
  + valid key from sshid.io/mahakoala
=== Stage 3: SSH, UFW, Tailscale, security ===
=== Stage 5: verification ===
[OK] VPSsetup finished
```

On a TTY the installer colorizes those banners. Logs and non-TTY output stay plain.

The exact RAM number is read from `/proc/meminfo`; it is **not hardcoded**. If an endpoint such as `sshid.io/mahakoala/RSA` returns non-key data, the bootstrap ignores invalid content and retains existing valid keys.

## Entry point B — Any Linux VPS without cloud-init

Log in as root in the provider console, then:

```bash
sudo env VPS_SETUP_REF=main bash -c "bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/VPSsetup/main/vps-init.sh)"
```

The installer asks for an admin username, SSH key source, optional hostname, Tailscale authentication, and optional Homebrew/AI packages. It creates `/etc/vps/bootstrap.env` and downloads the same workers used by Hetzner.

On a TTY the first menu screen is Preset. Each item carries a one-line description generated from the flags that preset applies. Nothing installs until the review screen is confirmed.

```text
Preset. A preset fills the install choices. Nothing installs until the final confirmation. Custom lets you toggle each item. Help describes every preset.
Saved choices is unavailable until /etc/vps/bootstrap.env exists.

1 saved    Unavailable: no saved config at /etc/vps/bootstrap.env
2 minimal  Core only: user, SSH, UFW, fail2ban, swap, Tailscale, TUI tools
3 dev      Core + Homebrew, Matt Pocock, Agency, wshobson
4 full-ai  Core + Homebrew, AI CLIs, ICSDS, ECC, skillpacks
5 custom   Toggle each item; nothing installs until you confirm
6 help     Explain each preset; nothing installs from Help
```

`minimal` keeps the hardened core, Tailscale, and the TUI tools. `dev` adds Homebrew and the Matt Pocock, Agency, and wshobson starter packs. `full-ai` adds Claude Code, Codex, OpenCode, Crush, TmuxAI, ICSDS, and ECC. Gemini CLI, Docker, the status dashboard, and the optional omp/pi harnesses stay off in every named preset. After a preset, the review screen lists Enabled and Skipped items and offers Install, Back (opens Custom with those choices), or Cancel. Cancel writes nothing.

For noninteractive operation:

```bash
sudo env VPS_USER=maha SSH_ID=mahakoala NONINTERACTIVE=1 RUN_VERIFY=1 VPS_SETUP_REF=main \
  bash -c "bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/VPSsetup/main/vps-init.sh)"
```

## Validate SSH-key-only login

The new account has **no default password**. First verify server-side keys:

```bash
sudo ssh-keygen -lf /home/maha/.ssh/authorized_keys
sudo passwd -S maha
sudo sshd -T | grep -E 'passwordauthentication|pubkeyauthentication'
```

From another machine, connect with its matching private key. In Windows PowerShell:

```powershell
ssh -o PreferredAuthentications=publickey -o PasswordAuthentication=no maha@YOUR_SERVER_IP
```

If you see a password prompt without the two `-o` flags, it is not a password the installer created. Check key fingerprints and the client-side identity selection. Do not close your root console until a **new session** succeeds.

After that first admin key login, `vps-finalize-lockdown.timer` sets `PermitRootLogin no` and drops `root` from `AllowUsers` (marker: `/var/lib/vps/root-ssh-locked`). See [Root SSH lockdown](README.md#-root-ssh-lockdown).

## Tailscale and optional lockdown

Tailscale may be installed but not authenticated if `TAILSCALE_AUTHKEY` is empty. You can join interactively:

```bash
sudo tailscale up --ssh --operator=maha --accept-routes --accept-dns=false
```

If Tailscale SSH access is denied, verify both TCP/22 network grants and SSH policy, plus device tag `tag:vps` in your active Tailscale admin policy. The example [tailscale.json](tailscale.json) does not automatically apply itself.

After a **second working tailnet SSH session**, set `PUBLIC_SSH_ALLOWED=0` and `TAILNET_SSH_VERIFIED=1` in `/etc/vps/bootstrap.env` and rerun `vps-harden.sh`.

## Optional tools and independent maintenance

Homebrew and agent tools are not installed in the lightweight cloud-init example by default. Set `INSTALL_BREW=1`, `INSTALL_BREW_PACKAGES=1` and `INSTALL_TOOLS=1` to opt in, then rerun the relevant workers.

```bash
sudo /usr/local/sbin/vps-swap.sh
sudo /usr/local/sbin/vps-bootstrap.sh
sudo /usr/local/sbin/vps-harden.sh
sudo /usr/local/sbin/vps-tools.sh            # when INSTALL_TOOLS=1 or CLI flags are set
sudo /usr/local/sbin/vps-skillpacks.sh       # when SKILLPACK_* / INSTALL_SKILLPACKS is set
sudo /usr/local/sbin/VerifyChecklist.sh
```

There is no cloud-init requirement for those commands. Logs append to `/var/log/vps-bootstrap.log`, and each bootstrap run also has a file under `/var/log/vps-bootstrap/` with `latest.log` pointing at the current one. After install, run `sudo /usr/local/sbin/vps-init.sh --report` or `--list-runs`. Hetzner's cloud-init wrapper also logs to `/var/log/hetzner-firstboot.log`. Default TUI tools are `bmon`, `iftop`, `vnstat`, `btm`, `gping`, and `lsd` unless `INSTALL_TUI_TOOLS=0`. Opt into the Tailscale status dashboard with `--dashboard` / `INSTALL_DASHBOARD=1` (see [README_Dashboard.md](README_Dashboard.md)).

For troubleshooting and recovery, see [the Hetzner deployment guide](docs/HETZNER.md) and [README_Troubleshooting.md](README_Troubleshooting.md).

---

**Docs:** [Home](README.md) · [Installer](README_SingleFileVPSinit.md) · [Menu](README_InstallerMenu.md) · [Troubleshooting](README_Troubleshooting.md) · [Hetzner](docs/HETZNER.md)
