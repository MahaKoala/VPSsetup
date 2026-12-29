<div id="top"></div>

<div align="center">

# 🛡️ VPSSETUP

**Idempotent, opinionated, lockout-safe provisioning for Ubuntu and Debian VPSs.**

*From bare root SSH to fully hardened, Tailscale-meshed, AI-tooled — in one command.*

<img src="https://img.shields.io/github/last-commit/MahaKoala/VPSsetup?style=flat&logo=git&logoColor=white&color=0080ff" alt="last-commit">
<img src="https://img.shields.io/badge/Ubuntu-20.04%20%7C%2022.04%20%7C%2024.04%20%7C%2026.04-E95420?style=flat&logo=ubuntu&logoColor=white" alt="Ubuntu LTS">
<img src="https://img.shields.io/badge/Debian-12%20%7C%2013-A81D33?style=flat&logo=debian&logoColor=white" alt="Debian 12 and 13">
<img src="https://img.shields.io/badge/Shell-Bash-4EAA25?style=flat&logo=gnu-bash&logoColor=white" alt="Bash">
<img src="https://img.shields.io/badge/Tailscale-meshed-blueviolet?style=flat&logo=tailscale&logoColor=white" alt="Tailscale">
<img src="https://img.shields.io/badge/Idempotent-yes-success?style=flat" alt="Idempotent">

</div>

<br>

---

## One-command quickstart

Supported hosts: **Ubuntu 20.04, 22.04, 24.04, 26.04 LTS** and **Debian 12, 13**. Debian 11 is refused.

Interactive wizard (recommended on a TTY):

```bash
sudo env VPS_SETUP_REF=main bash -c "bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/VPSsetup/main/vps-init.sh)"
```

The wizard opens on a Preset screen. `minimal` is the hardened core plus Tailscale and the TUI tools. `dev` adds Homebrew plus Matt Pocock, Agency, and wshobson starter. `full-ai` adds the default AI CLIs, ICSDS, and ECC. Docker and the status dashboard stay off in every named preset. Each label is generated from the flags that preset applies. Nothing installs until the review screen is confirmed. Flags and defaults: [installer guide](README_SingleFileVPSinit.md#configuration-highlights). Menu details: [installer menu](README_InstallerMenu.md).

Non-interactive one-liner (supply a public-key source first):

```bash
sudo env VPS_USER=maha SSH_ID=mahakoala NONINTERACTIVE=1 RUN_VERIFY=1 VPS_SETUP_REF=main \
  bash -c "bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/VPSsetup/main/vps-init.sh)"
```

After the run, inspect saved bootstrap logs:

```bash
sudo /usr/local/sbin/vps-init.sh --report
sudo /usr/local/sbin/vps-init.sh --list-runs
sudo /usr/local/sbin/vps-init.sh --log /var/log/vps-bootstrap/latest.log
```

`vps-init.sh --report`, `--list-runs`, and `--log` call `VerifyChecklist.sh`. Colors honor `NO_COLOR`, `TERM=dumb`, non-TTY stdout, `FORCE_COLOR=1`, and `--no-color`. Pin production installs to a release tag; see [Path A](#path-a--one-line-installer-ubuntu-or-debian-cloud-init-not-required).

## 🗺️ At a glance

### Repository and script dependency graph

```mermaid
flowchart TD
    subgraph entry [Entrypoints]
        INIT[vps-init.sh]
        CI[cloud-init.yaml]
        FR[firstrun.sh]
    end
    CI --> INIT
    FR --> INIT
    INIT --> LIB["lib/*.sh + bootstrap.env"]
    LIB --> SWAP[vps-swap.sh]
    SWAP --> BOOT[vps-bootstrap.sh]
    BOOT --> HARD[vps-harden.sh]
    HARD --> TOOLS[vps-tools.sh]
    HARD --> SKILL[vps-skillpacks.sh]
    HARD --> ICSDS[vps-icsds.sh]
    HARD --> CRUSH[vps-vibecode-crush.sh]
    HARD --> DS[vps-deepseek-superagent.sh]
    HARD --> KEYS["addnew-sshid-key.sh and addupdate-sshid-key.sh"]
    HARD --> LOCK[vps-finalize-lockdown.sh]
    TOOLS --> VERIFY[VerifyChecklist.sh]
    SKILL --> VERIFY
    ICSDS --> VERIFY
    CRUSH --> VERIFY
    LOCK --> VERIFY
```

Workers stay standalone and idempotent. `vps-init.sh` downloads them; it does not embed copies.

### Security and hardening lifecycle

```mermaid
flowchart LR
    A[Bare root SSH] --> B[Bootstrap user and keys]
    B --> C[UFW default-deny + fail2ban + Tailscale]
    C --> D[Confirm admin key login]
    D --> E[Root SSH lockdown]
```

The first harden pass keeps root key-login. `vps-finalize-lockdown.sh` sets `PermitRootLogin no` only after sshd records a public-key login for the admin user.

### Branch and track comparison

```mermaid
flowchart TB
    REPO[MahaKoala/VPSsetup]
    REPO --> MAIN["main: Ubuntu and Debian installer"]
    REPO --> PQC["main-pqc: post-quantum readiness"]
    REPO --> NIX["main-nixos: declarative NixOS, no containers"]
```

| Track | Branch | What it is |
|---|---|---|
| Ubuntu / Debian | [`main`](https://github.com/MahaKoala/VPSsetup/tree/main) | This installer: swap, bootstrap, harden, optional tools |
| Post-quantum readiness | [`main-pqc`](https://github.com/MahaKoala/VPSsetup/tree/main-pqc) | Same Ubuntu/Debian pipeline plus a read-only PQC checklist and [docs/PQC-ROADMAP.md](https://github.com/MahaKoala/VPSsetup/blob/main-pqc/docs/PQC-ROADMAP.md) |
| Declarative NixOS | [`main-nixos`](https://github.com/MahaKoala/VPSsetup/tree/main-nixos) | Native NixOS modules and systemd units, no container runtime; see [docs/NIXOS-ARCHITECTURE.md](https://github.com/MahaKoala/VPSsetup/blob/main-nixos/docs/NIXOS-ARCHITECTURE.md) |

### Documentation map

```mermaid
flowchart TB
    HOME[README.md]
    HOME --> INST[README_SingleFileVPSinit.md]
    HOME --> SCR[README_VPSscripts.md]
    HOME --> MENU[README_InstallerMenu.md]
    HOME --> SAMP[README_SampleExperience.md]
    HOME --> TRB[README_Troubleshooting.md]
    HOME --> SK[README_Skillpacks.md]
    SK --> WF[docs/SKILLPACK-WORKFLOW.md]
    SK --> MC[docs/SKILLPACK-MODEL-COMPATIBILITY.md]
    HOME --> IC[README_ICSDS.md]
    HOME --> CR[README_VibecodeCrush.md]
    HOME --> DASH[README_Dashboard.md]
    HOME --> SSH[README_SSHIDscript.md]
    HOME --> PW[README_FirstLoginPassword.md]
    HOME --> HZ[docs/HETZNER.md]
    HOME --> SL[CustomConfigs/README.md]
    HOME --> ICS[icsds/README.md]
    SK --> VER[skillpacks/VERSIONS.tsv]
```

Vendored upstream skillpacks keep the full upstream tree at `skillpacks/<pack>/`, with `UPSTREAM.json` beside that tree. Pins are in [`skillpacks/VERSIONS.tsv`](skillpacks/VERSIONS.tsv). `SKILLPACK_SOURCE` chooses the install tree: `vendored` (default) copies this repository's dated pin, `upstream` clones the recorded `upstream_url` at `upstream_commit`, and `upstream-latest` shallow-clones the provider default branch. The same choice is `--source` on `vps-init.sh` and `vps-skillpacks.sh`. Every mode stores the full tree in `/usr/local/share/vpssetup/skillpacks/<pack>` and copies only lean skill directories into the selected harness skill directories. `security-audit` installs one skill; the `bench/` fixture `SKILL.md` stays in the share. For the AI-assisted workflow, pack matrix, and when to enable each pack, see [docs/SKILLPACK-WORKFLOW.md](docs/SKILLPACK-WORKFLOW.md).

Optional harnesses `omp`, `mini-swe-agent`, `pi`, `pi-durable`, and `pi-roam` stay off in `minimal`, `dev`, and `full-ai`, same as Gemini CLI. Pins live in [`harnesses/VERSIONS.tsv`](harnesses/VERSIONS.tsv). `HARNESS_SOURCE` defaults to `upstream`: try the official provider first, then the MahaKoala fork, then the in-repo snapshot, logging `[STATUS] warn` on each fallback. `HARNESS_SOURCE=fork` and `HARNESS_SOURCE=snapshot` are explicit overrides. `omp` is a metadata snapshot (LICENSE, `UPSTREAM.json`, and pinned `SHA256SUMS.txt`); the large oh-my-pi tree is not vendored. `pi`, `pi-durable`, and `pi-roam` are metadata-only as well: `harnesses/pi/` keeps LICENSE, `UPSTREAM.json`, and the upstream `v1.11.0` `SHA256SUMS` from the GitHub release. The pi source tree is not vendored. `HARNESS_SOURCE=snapshot` for `omp` and `pi` installs the pinned release after verifying those checksums, preferring the MahaKoala fork asset and then upstream. `mini-swe-agent` keeps a full dated tree and is the final snapshot fallback. Forks: [MahaKoala/oh-my-pi](https://github.com/MahaKoala/oh-my-pi), [MahaKoala/mini-swe-agent](https://github.com/MahaKoala/mini-swe-agent), [MahaKoala/pi](https://github.com/MahaKoala/pi).

`pi-roam` always writes `~/.config/systemd/user/pi-roam.service` bound to `127.0.0.1:8799` when `INSTALL_PI_ROAM=1`. Port 8799 is never opened on UFW. `PI_ROAM_MODE=manual` (default) leaves that unit disabled and stopped. `PI_ROAM_MODE=auto` runs `systemctl --user daemon-reload && systemctl --user enable --now pi-roam.service`, and warns if the systemd user bus is unavailable. Switch later with `systemctl --user enable --now pi-roam` or `systemctl --user disable --now pi-roam`, or re-run with `PI_ROAM_MODE=auto` or `PI_ROAM_MODE=manual`. Never run `pi install npm:pi-roam`; that package is an unrelated third-party tmux extension. The official roam installer is `https://pi.dev/roam/install.sh`.

```mermaid
flowchart LR
    SHARE[skillpacks vendored trees] --> INSTALL[vps-skillpacks.sh]
    INSTALL --> AS[agent-skills]
    INSTALL --> SA[security-audit]
    INSTALL --> OB[obsidian-skills]
    INSTALL --> EG[elephant-goldfish]
    INSTALL --> PS[pstack]
    AS --> HARNESS[Selected harness skill dirs]
    SA --> HARNESS
    OB --> HARNESS
    EG --> HARNESS
    PS --> HARNESS
```

| Pack | Flag | Pin |
|---|---|---|
| `agent-skills` | `SKILLPACK_AGENT_SKILLS=1` | addyosmani/agent-skills `0.6.20` `6d9652ef3c1d10676d2bd61284e66c86cd3c6b41` |
| `security-audit` | `SKILLPACK_SECURITY_AUDIT=1` | cloudflare/security-audit-skill `ff8913ca900023b4b50b7d0db54fb9c321d7d29f` |
| `obsidian-skills` | `SKILLPACK_OBSIDIAN=1` | obsidianmd/obsidian-skills `43d0e1faa2c671b07264cfd5e2406d6f5745eba5` |
| `elephant-goldfish` | `SKILLPACK_EGM=1` | google/elephant-goldfish-model `636786c9706f999006deaf9d729e50580b3ae885` |
| `pstack` | `SKILLPACK_PSTACK=1` | cursor/plugins `pstack` `6e5454d3122958dd6a90e7299668a37cf2440ec3` |

---

## 📑 Table of Contents

- [One-command quickstart](#one-command-quickstart)
- [Quickstart](#-quickstart)
  - [Path A — vps-init wizard (recommended)](#path-a--one-line-installer-ubuntu-or-debian-cloud-init-not-required)
  - [Path B — Manual / split files](#path-b--manual--split-files)
  - [Path C — Cloud-init providers](#path-c--cloud-init-providers)
  - [End-of-install report](#end-of-install-report-path-a-only)
- [Verify the result](#-verify-the-result)
- [Connect with your real user](#-connect-with-your-real-user)
- [Root SSH lockdown](#-root-ssh-lockdown)
- [Lock SSH to the tailnet](#-lock-ssh-to-the-tailnet)
- [SSH-key-only initial login](#-ssh-key-only-initial-login)
- [Optional Crush vibe-coding worker](#-optional-crush-vibe-coding-worker)
- [Optional Tailscale status dashboard](#-optional-tailscale-status-dashboard)
- [Claude Code statusline](#-claude-code-statusline)
- [Safety guarantees](#-safety-guarantees)
- [Re-running & idempotency](#-re-running--idempotency)
- [Troubleshooting](#-troubleshooting)
- [Architecture & file layout](#-architecture--file-layout)
- [Resolved design decisions](#-resolved-design-decisions)
- [Per-environment considerations](#-per-environment-considerations)
- [Related documentation](#-related-documentation)
- [Contributing](#-contributing)

---

## 🚀 Quickstart

Operator guide for a brand-new Ubuntu or Debian VPS where you can SSH in as `root` (the default state on Hetzner, DigitalOcean, Vultr, Linode, Contabo, OVH, RackNerd, Scaleway, etc.).

Supported operating systems: **Ubuntu and Debian only.** A host is accepted when `ID` or `ID_LIKE` in `/etc/os-release` contains `ubuntu` or `debian`. Tested versions: Ubuntu 20.04, 22.04, 24.04, and 26.04 LTS; Debian 12 and 13. Debian 11 is end of life (its package repositories return 404) and is not supported. Every other distribution is refused by the bootstrap OS check. Official Docker Engine packages are installed only on Ubuntu 22.04, 24.04, and 26.04 and on Debian 12 and 13.

> 💡 **First-time installer?** Read [README_SampleExperience.md](README_SampleExperience.md) alongside this — it walks through every wizard prompt with the actual output you should see, so you know what's normal vs. what indicates a problem. Failure paths are catalogued in [README_Troubleshooting.md](README_Troubleshooting.md).

### Before you begin

You will want these in hand:

- `<server-ip>` — IPv4 of the VPS (or DNS name)
- `root` SSH access — the temporary password the provider gave you, or a pre-installed root key
- An SSH key source for your real user, one or more of:
  - `sshid.io` ID (e.g. `mahakoala`) — keys fetched from `https://sshid.io/<id>`
  - GitHub username — keys fetched from `https://github.com/<u>.keys`
  - Raw `authorized_keys` content
- A Tailscale auth key *(strongly recommended)* — generate at [login.tailscale.com/admin/settings/keys](https://login.tailscale.com/admin/settings/keys). Make it **ephemeral**, **tagged** (e.g. `tag:vps`), and short-lived (1 hour is plenty). The tag(s) you choose at key generation **must already exist** in `tagOwners` in your `tailscale.json` ACL — the script defaults to using those tags as-is and *not* overriding them with `--advertise-tags`, which is the safe path.

`SSH_ID` defaults to `mahakoala` and `SSH_ID_TYPED_KEYS` defaults to `ED25519 ECDSA RSA` (a typed URL that 404s is only a warning). Bootstrap always installs the built-in `mahakoala-vps-access` public key and **adds** any `SSH_AUTHORIZED_KEYS` you set. Every line is checked with `ssh-keygen -lf`.

`FAIL2BAN_IGNOREIP` is a temporary operator allow-list. `FAIL2BAN_IGNOREIP_UNTIL` is the expiry date (about 90 days from the default window). Before that date, fail2ban ignores the configured operator address plus localhost. On that date a daily job deletes that allow-list, reloads fail2ban, and removes itself. Override both values in `/etc/vps/bootstrap.env` for your own operator address. `FAIL2BAN_IGNORE_TAILNET` defaults to `1`: while Tailscale is enabled (`INSTALL_TAILSCALE`), fail2ban also permanently ignores the Tailscale ranges `100.64.0.0/10` and `fd7a:115c:a1e0::/48`. That file does not expire. Because a later `jail.d` file replaces `ignoreip` instead of appending, each file that sets it carries the full union, so the operator address is not dropped while both files exist, and the Tailscale ranges remain after the operator list expires. Set `FAIL2BAN_IGNORE_TAILNET=0` or `INSTALL_TAILSCALE=0` to remove the Tailscale file. `FAIL2BAN_IGNORE_HOSTS` defaults to `jump.mahakoala.net` (space-separated; empty disables). It is permanent and is not removed when the operator list expires. fail2ban resolves a hostname in `ignoreip` only once at load, so this uses `ignorecommand` (`/usr/local/sbin/vps-fail2ban-ignore-jump`) instead: the IP is ignored only when it is a current A/AAAA address of one of those names, or its PTR is one of those names and that name forward-resolves back to the same IP. DNS errors are not ignored. `VerifyChecklist.sh` prints `fail2ban-client get sshd ignoreip` and `ignorecommand`.

**fail2ban hardening.** `vps-harden.sh` also writes `/etc/fail2ban/jail.d/zz-vpssetup-hardening.local`, which loads after every other `jail.d` file and never sets `ignoreip` or `ignorecommand`, so the allow-lists above stay in effect for every jail. It sets a journal match that works on Ubuntu 24.04 and 26.04, with or without socket activation: `_SYSTEMD_UNIT=ssh.service + _SYSTEMD_UNIT=sshd.service + _COMM=sshd + _COMM=sshd-session` (`+` is OR). Ubuntu 24.04's packaged sshd filter matches `sshd.service` although the unit is `ssh.service`, and Ubuntu 26.04 logs SSH failures from `sshd-session`. The `sshd` jail keeps maxretry 5, findtime 10m, bantime 1h. A second jail, `sshd-slow`, uses the same filter and journal match with maxretry 8, findtime 1d, and bantime 1w, so slow scanners that stay under the 10-minute window are still banned. Repeat bans escalate: `bantime.increment = true`, `bantime.factor = 2`, `bantime.maxtime = 4w`. The `recidive` jail bans an address from every port (`nftables[type=allports]`) for 1w after 3 bans in 1d. It reads `/var/log/fail2ban.log` with the polling backend, because fail2ban writes its Ban lines to that file and not to the journal. If an older hand-made `jail.d/termii-hardening.local` exists, the script moves it to `/root/` with a timestamped backup name, because its `[DEFAULT] ignoreip` replaced the allow-list and it lowered sshd maxretry to 3. Apply the file to a running server with `sudo fail2ban-client -t` and then `sudo fail2ban-client reload` (reload keeps current bans).

### Path A — one-line installer (Ubuntu or Debian, cloud-init not required)

The one-line installer downloads the **shared** worker scripts, then runs swap, bootstrap, hardening, and optional tools. Unlike the old design, `vps-init.sh` does **not** embed separate worker copies.

Releases are semver tags. Pin installs to a tag instead of `main`. `v1.3.0` is the current stable release. It includes the installer menu, ICSDS agent context, and optional skillpacks. Defaults leave every skillpack off. Preset `dev` turns on Matt Pocock, The Agency (`msitarzewski/agency-agents`, MIT), and wshobson/agents with `WSHOBSON_PLUGINS=starter`. Preset `full-ai` adds those plus ECC (`affaan-m/ecc`). Design skills and the five vendored upstream packs (`agent-skills`, `security-audit`, `obsidian-skills`, `elephant-goldfish`, and `pstack`) stay off in every preset until you select them. Pins live in `skillpacks/VERSIONS.tsv`. See [skillpacks](README_Skillpacks.md) and [the installer menu](README_InstallerMenu.md).

```bash
TAG=v1.3.0
sudo env VPS_SETUP_REF="$TAG" VPS_MENU=1 bash -c "bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/VPSsetup/$TAG/vps-init.sh)"
```

The same installer without the menu:

```bash
TAG=v1.3.0
sudo env VPS_SETUP_REF="$TAG" bash -c "bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/VPSsetup/$TAG/vps-init.sh)"
```

Do not pipe `vps-init.sh` into bash. A child installer can read the rest of that pipe and skip later stages. Download it, or run the process substitution inside the root shell as above.

For unattended provisioning, supply a public-key source:

```bash
TAG="${TAG:-v1.3.0}"
sudo env VPS_USER=maha SSH_ID=mahakoala NONINTERACTIVE=1 RUN_VERIFY=1 VPS_SETUP_REF="$TAG" \
  bash -c "bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/VPSsetup/${TAG}/vps-init.sh)"
```

`VPS_SETUP_REF` selects the worker scripts the installer downloads. Keep it on the same tag. An explicit `VPS_SETUP_REF` overrides every copy saved in `/etc/vps/bootstrap.env` (older files have two assignments; bash uses the last). Workers are downloaded into a temporary directory and installed into `/usr/local/sbin` only after every file is non-empty and passes `bash -n`. The saved ref is rewritten only after that install, so a ref that 404s leaves both `/usr/local/sbin` and the previous setting in place. To move an existing VPS onto a newer release:

```bash
TAG=v1.3.0
sudo env VPS_SETUP_REF="$TAG" bash -c "bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/VPSsetup/${TAG}/vps-init.sh)"
```

If a worker is missing from that ref, the installer names the ref and exits instead of a bare curl 404. See [the portable installer guide](README_SingleFileVPSinit.md). Any worker can also run independently from `/usr/local/sbin` once downloaded.

### Path B — Manual / split files

If you'd rather see and edit each file before running, or if `bash <(curl …)` is blocked by your environment:

```bash
# 1. Pull the files (run as root on the VPS)
mkdir -p /etc/vps /usr/local/sbin
TAG="${TAG:-v1.3.0}"
BASE="https://raw.githubusercontent.com/MahaKoala/VPSsetup/${TAG}"
curl -fsSL $BASE/bootstrap.env              -o /etc/vps/bootstrap.env
curl -fsSL $BASE/vps-init.sh                -o /usr/local/sbin/vps-init.sh
curl -fsSL $BASE/vps-swap.sh                -o /usr/local/sbin/vps-swap.sh
curl -fsSL $BASE/vps-bootstrap.sh           -o /usr/local/sbin/vps-bootstrap.sh
curl -fsSL $BASE/vps-harden.sh              -o /usr/local/sbin/vps-harden.sh
curl -fsSL $BASE/vps-finalize-lockdown.sh   -o /usr/local/sbin/vps-finalize-lockdown.sh
curl -fsSL $BASE/vps-tools.sh               -o /usr/local/sbin/vps-tools.sh
curl -fsSL $BASE/vps-skillpacks.sh          -o /usr/local/sbin/vps-skillpacks.sh
curl -fsSL $BASE/vps-icsds.sh               -o /usr/local/sbin/vps-icsds.sh
curl -fsSL $BASE/VerifyChecklist.sh         -o /usr/local/sbin/VerifyChecklist.sh
chmod 600 /etc/vps/bootstrap.env
chmod 755 /usr/local/sbin/vps-init.sh /usr/local/sbin/vps-swap.sh \
  /usr/local/sbin/vps-bootstrap.sh /usr/local/sbin/vps-harden.sh \
  /usr/local/sbin/vps-finalize-lockdown.sh /usr/local/sbin/vps-tools.sh \
  /usr/local/sbin/vps-skillpacks.sh /usr/local/sbin/vps-icsds.sh \
  /usr/local/sbin/VerifyChecklist.sh

# 2. Edit the config — at minimum fill VPS_USER, SSH_ID/SSH_GH_USER, TAILSCALE_AUTHKEY
nano /etc/vps/bootstrap.env

# 3. Run the core pipeline (or just: sudo /usr/local/sbin/vps-init.sh)
/usr/local/sbin/vps-swap.sh
/usr/local/sbin/vps-bootstrap.sh           # user, hostname, SSH keys, optional Homebrew
/usr/local/sbin/vps-harden.sh              # SSH, UFW, fail2ban, sysctl, Tailscale
# Optional when flags enable them:
# /usr/local/sbin/vps-tools.sh             # INSTALL_TOOLS=1 or individual CLI flags
# /usr/local/sbin/vps-skillpacks.sh        # SKILLPACK_*=1 or INSTALL_SKILLPACKS
# /usr/local/sbin/vps-icsds.sh             # INSTALL_ICSDS=1
```

Path B copies `vps-init.sh` to `/usr/local/sbin/vps-init.sh` so the report commands above work after a manual install. Prefer Path A when possible: it stages every worker (including finalize-lockdown, fail2ban helpers, skillpacks, ICSDS, and optional dashboard/Crush) from the same `VPS_SETUP_REF`.

[`firstrun.sh`](firstrun.sh) is a thin launcher: it downloads `vps-init.sh` from `VPS_SETUP_REF` and runs it with the same flags. Optional tools, skillpacks, and the dashboard install only when a preset, the menu, or an explicit flag turns them on (defaults leave Homebrew and AI tooling off).

If you skipped `vps-tools.sh` and want to add AI tooling later (or refresh it), it's a stand-alone re-runnable step — pull the latest and run as root:

```bash
TAG="${TAG:-v1.3.0}"
sudo bash -c "bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/VPSsetup/${TAG}/vps-tools.sh)"
```

It reads the existing `/etc/vps/bootstrap.env` to find `VPS_USER` and installs everything under that user's Homebrew. **Must be run as root** — the env file is mode 600 and the script aborts with a clear error if invoked as a regular user.

### Path C — Cloud-init providers

Paste [cloud-init.yaml](cloud-init.yaml) into the provider's user-data field. Its first line must be `#cloud-config`. Edit the instance-specific hostname, user, SSH key source and optionally `VPS_SETUP_REF`.

Cloud-init writes a root-only `bootstrap.env`, downloads `vps-init.sh` to `/usr/local/sbin/vps-init.sh`, and calls **the same** installer used by non-cloud-init providers. That installer then reinstalls `vps-init.sh` from the same `VPS_SETUP_REF` as the workers, so `--report`, `--list-runs`, and `--log` work from `/usr/local/sbin`. The standalone workers remain authoritative. Dynamic swap, SSH-key-only login, and the TUI tools are enabled by default; Homebrew, Docker and AI tools are opt-in.

`INSTALL_TUI_TOOLS` defaults to `1`. The bootstrap then installs `bmon`, `iftop`, and `vnstat` from apt, `bottom` (`btm` 0.15.0) and `gping` (1.21.0) from pinned GitHub release archives for `amd64` and `arm64`, and `lsd` from apt when the distro has it (otherwise the pinned 1.2.0 `.deb`, then the matching tarball). `btop` stays in the Homebrew list and is not installed again here. When pid 1 is systemd, `vnstat.service` or `vnstatd.service` is enabled and started. A container or other host without systemd still installs the packages and does not fail on the service step. Skip the set with `INSTALL_TUI_TOOLS=0` or `vps-init.sh --no-tui-tools` (`--skip-tui-tools` is the same switch). The menu's core screen exposes the same toggle. `VerifyChecklist.sh` reports each tool, and reports the set as intentionally disabled when the flag is `0`.

`INSTALL_DOCKER` defaults to `0`. Set `INSTALL_DOCKER=1` or pass `vps-init.sh --docker` to install Docker Engine and containerd from the official Docker apt repository (`https://download.docker.com/linux/ubuntu` or `https://download.docker.com/linux/debian`) on Ubuntu 22.04, 24.04, and 26.04 and on Debian 12 and 13, for `amd64` and `arm64`. The packages are `docker-ce`, `docker-ce-cli`, `containerd.io`, `docker-buildx-plugin`, and `docker-compose-plugin`. Conflicting distro packages (`docker.io`, `docker-doc`, `docker-compose`, `docker-compose-v2`, `podman-docker`, `containerd`, `runc`) are removed only when they are already installed. When pid 1 is systemd, `containerd.service` and `docker.service` are enabled and started. `$VPS_USER` is added to the `docker` group. A container without systemd still installs the packages and skips the service step. Turn it off with `INSTALL_DOCKER=0` or `--no-docker` (`--skip-docker` is the same switch). Coolify and Dokploy manage this host over SSH and use the local Docker socket through that session. This installer does not publish a Docker TCP socket on port 2375 or 2376. If the containers serve public web traffic, set `ALLOW_HTTP_HTTPS=1` so UFW allows ports 80 and 443. `VerifyChecklist.sh` checks the binaries, `docker compose version`, `docker buildx version`, both services under systemd, and docker-group membership when the flag is `1`, and reports Docker as intentionally disabled when it is `0`.

See [Hetzner-specific setup and recovery instructions](docs/HETZNER.md).

### Logs and verification for all installation methods

Workers append every run to `/var/log/vps-bootstrap.log`. `vps-bootstrap.sh` also writes `/var/log/vps-bootstrap/run-YYYYMMDD-HHMMSS.log` and points `/var/log/vps-bootstrap/latest.log` at that file. Those run logs stay free of raw ANSI codes because workers write plain text and the installer disables color when stdout is not a TTY. The Hetzner cloud-init wrapper also writes `/var/log/hetzner-firstboot.log`. The small portable installer prints colorized stage markers on a TTY and runs `VerifyChecklist.sh` interactively or when `RUN_VERIFY=1`; it does **not** embed or reproduce the worker scripts.

```bash
sudo /usr/local/sbin/VerifyChecklist.sh
sudo /usr/local/sbin/vps-init.sh --report
sudo /usr/local/sbin/vps-init.sh --list-runs
sudo /usr/local/sbin/vps-init.sh --log /var/log/vps-bootstrap/latest.log
sudo tail -n 100 /var/log/vps-bootstrap/latest.log
```

`VerifyChecklist.sh` reports separately on swap, SSH-key validity, password policy, SSH, UFW, Fail2Ban, Tailscale, TUI tools, optional Docker, `/opt/vps` Node/skillpack paths, and optional developer tools. When `INSTALL_TUI_TOOLS=0` or `INSTALL_DOCKER=0`, those sets are reported as intentionally disabled. `/opt/vps` is kept mode `755` and owned by root so the admin user can traverse Node and ECC checkouts. `vps-init.sh` sets `umask 077` for secrets under `/etc/vps`; helpers then reopen shared trees (`/opt/vps`, `/usr/local/lib/vpssetup`, `/usr/local/share/vpssetup`) because Ubuntu 26.04's uutils `install -d` applies that umask to parent directories (GNU coreutils does not). Read warnings carefully; a successful script exit is not proof that a client can actually connect through its private key.

The Landlock section reports the running kernel ABI, whether `landlock` is listed in `/sys/kernel/security/lsm` when that file is readable, and `uname -r`. ABI 4 adds TCP bind/connect sandboxing; ABI 10 adds UDP bind/connect-send. A low ABI is informational unless an optional sandboxed AI CLI is installed for `$VPS_USER`, in which case the checklist warns. Landlock that is disabled or blocked (including by container seccomp) is a warning, never a failure, and does not change the exit code. Raising the ABI means booting a newer kernel, for example an Ubuntu HWE kernel or a newer distro release. See [Landlock userspace API](https://docs.kernel.org/userspace-api/landlock.html).

---

## ✅ Verify the result

```bash
TAG="${TAG:-v1.3.0}"
sudo bash -c "bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/VPSsetup/${TAG}/VerifyChecklist.sh)"
```

`vps-init.sh` already prompts to run this at the end of every install (interactive runs); for non-interactive runs, opt in with `RUN_VERIFY=1`.

The verify script does a full audit: hostname/OS, Landlock ABI (filesystem, TCP, and UDP sandbox capability), disk space (warns under 2GB, fails under 500MB), effective `sshd -T` config (per-key validated, not just dumped), per-user `authorized_keys`, UFW status + SSH-path verification, fail2ban jail counts, unattended-upgrades, Tailscale connectivity (interface + peers + self IP), per-user Homebrew, and login-shell PATH resolution for `claude`, `eza`, `bat`, `gh`, `node`, etc. (catches the *"installed but not in PATH"* class of regression).

It tracks each check as **ok / warn / fail**, prints a 3-line tally + verdict, and **exits non-zero if any check failed** — so you can run it from cron or CI:

```
── Verify summary ──
  ✓ ok:   18
  ! warn: 2
  ✗ fail: 0

Result: PASS with warnings — review ! items, decide if action needed.
```

| Flag | Effect |
|---|---|
| `--quiet` / `-q` | Suppress `ok` lines and section headers; only print warnings, failures, summary. Cron-friendly |
| `--report` / `-r` | Print the latest run's `[STATUS]` tally (`ok`, `warn`, `fail`, plus that run's warnings and failures) and a short prior-run summary, then exit. Uses `/var/log/vps-bootstrap/latest.log` when it is readable; otherwise only the last `===== vps-bootstrap @ ` segment of `/var/log/vps-bootstrap.log`, so warnings from earlier runs are not mixed in |
| `--log <file>` | Print the full `[STATUS]` report for that file instead of the latest run. Repeat for more than one file. A missing or unreadable file exits 1 |
| `--list-runs` | List `/var/log/vps-bootstrap/run-*.log` (newest first) with timestamp, path, and `ok`/`warn`/`fail` counts, plus the legacy segment count when `/var/log/vps-bootstrap.log` exists, then exit |
| `--history <N>` | How many prior runs to summarize under the latest run. Default 5. `0` hides prior runs |
| `--help` / `-h` | Usage |

You should see, among other things:

- `Status: active` from UFW
- A `tailscale0 ALLOW` rule in `ufw status`
- `tailscale status` showing your tailnet peers and a `tailscale0` IP on the interface
- `PermitRootLogin prohibit-password` and `AllowUsers <your-user> root` until you have logged in once as `<your-user>` with a public key
- After that login, `vps-finalize-lockdown.sh` sets `PermitRootLogin no` and removes `root` from `AllowUsers`
- A Landlock line such as `Landlock ABI 4: filesystem + TCP sandboxing; UDP network deny needs ABI 10+`
- `Result: PASS` (or `PASS with warnings`)

---

## 🔌 Connect with your real user

```bash
# Public (still allowed on first run):
ssh <your-user>@<server-ip>

# Tailnet (preferred — works even if public SSH is later locked down):
ssh <your-user>@<tailscale-hostname>
```

The host's tailnet hostname follows the pattern `<prefix>-<role>-<id>` (e.g. `deployeddigital-dev-abc12345`). Run `tailscale status` to see it. Keep the original root session open until this key login succeeds.

---

## 🔐 Root SSH lockdown

Hardening is intentionally two-phase so a mistyped key cannot strand you:

1. **First harden pass.** Writes `/etc/ssh/sshd_config.d/01-vps-hardening.conf` with `PermitRootLogin prohibit-password` and keeps `root` in `AllowUsers` (even when `PERMIT_ROOT_LOGIN=no`). Password auth stays off. A legacy `99-vps-hardening.conf` is migrated to `01-` when present.
2. **Timer.** `vps-finalize-lockdown.timer` runs about once a minute (cron fallback when systemd is not pid 1).
3. **Trigger.** sshd records `Accepted publickey for $VPS_USER from …` (`journalctl -t sshd` / `-t sshd-session`, or the same line in `auth.log`).
4. **Lockdown.** `vps-finalize-lockdown.sh` sets `PermitRootLogin no`, removes `root` from `AllowUsers`, requires `sshd -t` to pass, reloads ssh, writes `/var/lib/vps/root-ssh-locked`, and disables the timer.

Check or force the step:

```bash
sudo /usr/local/sbin/vps-finalize-lockdown.sh --check
sudo /usr/local/sbin/vps-finalize-lockdown.sh
```

**Recovery (console or rescue):** edit `/etc/ssh/sshd_config.d/01-vps-hardening.conf` to restore `PermitRootLogin prohibit-password` and add `root` back to `AllowUsers`, remove `/var/lib/vps/root-ssh-locked` if you need the timer to re-arm later, then `sshd -t && systemctl reload ssh`. Prefer the provider console over guessing public SSH. See [troubleshooting](README_Troubleshooting.md).

---

## 🔒 Lock SSH to the tailnet

Once you've confirmed you can reach the VPS over Tailscale, eliminate the public SSH attack surface:

```bash
sudo sed -i 's/^PUBLIC_SSH_ALLOWED=.*/PUBLIC_SSH_ALLOWED="0"/' /etc/vps/bootstrap.env
echo 'TAILNET_SSH_VERIFIED="1"' | sudo tee -a /etc/vps/bootstrap.env
sudo /usr/local/sbin/vps-harden.sh
```

The harden script **refuses** if you set `PUBLIC_SSH_ALLOWED=0` before `TAILNET_SSH_VERIFIED=1` after testing another session, or if Tailscale is disconnected. After it succeeds, the `--- SSH access summary ---` block shows the verified tailnet rule. Root SSH remains available only until the [root SSH lockdown](#-root-ssh-lockdown) above completes.

---

## 🔑 SSH-key-only initial login

New accounts receive **no preset password**. The default is `FIRST_LOGIN_PASSWORD_PROMPT=0`; `vps-bootstrap.sh` does not install a password hook, and `vps-harden.sh` disables SSH password login. A password prompt from your client usually means it did not offer a matching private key. You can opt in to the old first-login prompt with `FIRST_LOGIN_PASSWORD_PROMPT=1`. See [password policy](README_FirstLoginPassword.md).

## ✨ Optional Crush vibe-coding worker

> **New in PR #3:** Enable Charm Crush separately from the complete AI-tool suite. **Not part of the default cloud-init provisioning.**

| What you want | Setting |
|:---|:---|
| Core VPS only | `INSTALL_VIBECODE_CRUSH=0` (default) |
| Crush + selected MCP/LSP profiles | `INSTALL_VIBECODE_CRUSH=1`, `INSTALL_BREW=1` |
| Complete legacy AI toolkit | `INSTALL_TOOLS=1` (independent option) |
| Standalone Crush on an existing VPS | `sudo /usr/local/sbin/vps-vibecode-crush.sh` |

**Non-cloud-init one-liner:**

```bash
TAG="${TAG:-v1.3.0}"
sudo env VPS_USER=maha SSH_ID=mahakoala NONINTERACTIVE=1 \
  INSTALL_BREW=1 INSTALL_VIBECODE_CRUSH=1 VPS_SETUP_REF="$TAG" \
  bash -c "bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/VPSsetup/${TAG}/vps-init.sh)"
```

Crush uses the modern `crushrc` format and supports **Anthropic, OpenAI, OpenRouter, Kimi/Moonshot, Kimi Code, GLM (Z.ai/Zhipu), Grok (xAI), and DeepSeek**, with per-user secrets at runtime and separate profiles for MCPs and LSPs. The **DeepSeek Super-Agent research prototype** is a separate, source-only, opt-in worker (`STAGE_DEEPSEEK_SUPERAGENT=1`).

[**Explore the illustrated Crush setup and provider matrix →**](README_VibecodeCrush.md)

---

## 📡 Optional Tailscale status dashboard

> **Opt-in only.** Read-only Overview / Details / Data sources UI on `127.0.0.1:8088`, published with Tailscale Serve (HTTPS, Funnel off), behind a password login. Off by default (`INSTALL_DASHBOARD=0`).

```bash
# Prefer stdin or a hidden prompt. Never put the password on a sudo argv.
printf '%s' "$DASHBOARD_PASSWORD" | sudo env DASHBOARD_PASSWORD_STDIN=1 INSTALL_DASHBOARD=1 \
  bash /usr/local/sbin/vps-dashboard.sh
```

Or pass `--dashboard` to `vps-init.sh`. See [README_Dashboard.md](README_Dashboard.md) and [`vps-dashboard/RULEBOOK.md`](vps-dashboard/RULEBOOK.md).

---

## 🤖 Claude Code statusline

`vps-tools.sh` installs Claude Code (Anthropic's CLI agent) and applies a custom statusline showing:

- Model name (color-coded by family)
- Current working directory (with `~` for `$HOME`)
- Git branch + dirty file count
- Context window usage
- 5-hour and 7-day Max-plan rate-limit windows with pace arrows and time-to-reset
- Prompt cache hit rate

The bundle ([`CustomConfigs/claude-statusline-export.tar.gz`](CustomConfigs/)) is fetched at install time and unpacked under `~/.claude/`. **Installed for both `root` and `$VPS_USER`** — since `claude` is symlinked to `/usr/local/bin/claude` either user can invoke it, and both get the same statusline. Re-runnable; settings are merged with `jq`, never blindly overwritten — any existing `settings.json` is backed up to `settings.json.bak.YYYYMMDD-HHMMSS` first.

See **[CustomConfigs/README.md](CustomConfigs/README.md)** for the full statusline spec, install-script behavior, and customization.

---

## 🛡️ Safety guarantees

The harden script has several layers of lockout protection. Worth knowing what each protects against:

- **`sshd reload`, not `restart`.** Config changes are applied via `systemctl reload ssh` (SIGHUP). Existing SSH sessions stay alive — only *new* connections see the tightened config. So you can run the harden script from your active SSH session, then open a *second* SSH window to verify the new config still lets you in *before* you log out of the first one. This is the canonical "configure-without-locking-yourself-out" pattern.
- **Pre-flight key check.** Before tightening anything, the script verifies that at least one of `/home/<user>/.ssh/authorized_keys` or `/root/.ssh/authorized_keys` is non-empty. If both are empty and password auth is being disabled → **abort** with a clear error.
- **Per-path warnings.** If `PermitRootLogin` allows root login but `/root/.ssh/authorized_keys` is empty → **warn** that the saved root key won't actually work. If `<user>` has no keys but root does → warn that only root SSH will work after hardening.
- **Current-session warning.** If the harden script is running inside an SSH session and the new `AllowUsers` list would exclude the user you're currently logged in as → **warn** explicitly: `Open a NEW shell as '<user>' (or root) BEFORE closing this session.`
- **Drop-in rollback on validation failure.** The script backs up the existing `01-vps-hardening.conf` (migrating a legacy `99-vps-hardening.conf` when present), writes the new one, and runs `sshd -t`. If `sshd -t` rejects the new drop-in → restore the previous one (or remove ours if there was no prior version) and exit. A broken sshd config is never left in place.
- **UFW lockout gate.** `PUBLIC_SSH_ALLOWED=0` requires `tailscale status` to succeed before UFW is enabled (so you can't blindly enable a firewall with no SSH path to the box).
- **Tailnet rule verification.** When the lockdown removes the public SSH rule, it first checks `ufw status` for the `tailscale0 ... ALLOW` rule. If that rule isn't visible, the public rule is left in place.

Together: even if you misconfigure something, you keep the SSH session you're running the script *from*, plus the public path stays open until the tailnet path is verifiably alive.

---

## 🔁 Re-running & idempotency

Every step is idempotent. Edit, re-run:

```bash
sudo nano /etc/vps/bootstrap.env       # change anything — add a brew package, add an SSH key source, etc.
sudo /usr/local/sbin/vps-bootstrap.sh  # re-applies user/keys/brew/shell config
sudo /usr/local/sbin/vps-harden.sh     # re-applies firewall/SSH/tailscale config
sudo /usr/local/sbin/vps-tools.sh      # re-applies AI tooling + statusline
```

Each bootstrap run appends to `/var/log/vps-bootstrap.log` and writes a new file under `/var/log/vps-bootstrap/`. `latest.log` points at the current run. `VerifyChecklist.sh` tallies that latest run, so a warning fixed on a later run does not stay in the latest tally.

**Shell config auto-converges.** Volatile shell tweaks (aliases, tool init, hooks) live in `~/.vps-shell.sh`, which the bootstrap rewrites on every run — old alias text is replaced, never appended next to. The loader in `~/.bashrc` re-sources the file via `PROMPT_COMMAND` whenever its mtime changes, so existing shells pick up updates automatically without needing `exec bash`. One-shot init (`starship init bash`, `zoxide init bash`) is guarded by an env var so it doesn't double-fire.

---

## 🧰 Troubleshooting

For deeper coverage of failure modes, recovery commands, and how to read `VerifyChecklist.sh` output, see **[README_Troubleshooting.md](README_Troubleshooting.md)**. The table below is the quick-reference index.

| Symptom | Likely cause / fix |
|---|---|
| `bash: line 1: curl: command not found` | Older minimal image; run `apt-get update && apt-get install -y curl` first |
| `ERROR: PUBLIC_SSH_ALLOWED=0 but Tailscale is not connected` | First run with lockdown enabled — leave `PUBLIC_SSH_ALLOWED=1` until tailnet is verified |
| `ERROR: refusing to disable password auth — neither <user> nor /root/.ssh/authorized_keys has any keys` | No SSH key sources were resolved during bootstrap — re-run `vps-bootstrap.sh` with `SSH_ID` / `SSH_GH_USER` / `SSH_AUTHORIZED_KEYS` set, or add a key manually before re-running harden |
| `WARN: PermitRootLogin=… but /root/.ssh/authorized_keys is empty` | sshd allows root key login but no key is installed for root. Add the key your laptop uses to `/root/.ssh/authorized_keys` (or set `PERMIT_ROOT_LOGIN=no` and rely on `<user>` only) |
| `WARN: SSH'd in as '<x>' but new AllowUsers will be: <y>` | You're running the harden script as a user who won't be allowed in after reload. **Don't log out** — open a new SSH session as `<user>` (or root) first to verify access |
| `ERROR: sshd -t rejected new drop-in; rolling back` | Something invalidated `01-vps-hardening.conf` — typically a stray character in `SSH_PORT` / `PERMIT_ROOT_LOGIN` / `ALLOW_PASSWORD_AUTH`. The previous drop-in is restored automatically; fix the env file and re-run |
| `$VPS_USER` cannot traverse `/opt/vps` / ECC install fails | An earlier `umask 077` run left `/opt/vps` mode `700`. Re-run tools/skillpacks (they call `vps_prepare_opt_vps`) or `sudo chmod 755 /opt/vps` |
| Root SSH stopped working after first admin key login | Expected: finalize lockdown. Recover from console/rescue via [Root SSH lockdown](#-root-ssh-lockdown) |
| `Missing privilege separation directory: /run/sshd` | `/run` is a tmpfs and `/run/sshd` was cleared. Current scripts run `mkdir -p /run/sshd && chmod 0755 /run/sshd` before `sshd -t`; if you see this, you're running an old copy — re-pull `vps-harden.sh` |
| `Address already in use` from `ssh.service` start | Orphan `sshd` listener from a previous failed start is holding the port (Ubuntu's `KillMode=process` leaves it around). Current scripts auto-detect and kill `[listener]` orphans before `start`. Manual fix: `sudo kill <pid>; sudo systemctl reset-failed ssh.service; sudo systemctl start ssh.service` |
| `<var>: unbound variable` (e.g. `DISABLE_IPV6_SSH`) | Your `/etc/vps/bootstrap.env` is missing a var the latest harden script references. Current `vps-harden.sh` has a defaults block that backstops every optional var; re-pull the latest harden |
| `bash: /dev/fd/63: No such file or directory` / `curl: (23) Failure writing output to destination` | `sudo bash <(curl …)` closes the process substitution before bash reads it. Run the substitution inside the root shell: `sudo env VPS_SETUP_REF="$TAG" bash -c "bash <(curl -fsSL URL)"`. Do not pipe the installer into bash. |
| `WARN: tailnet SSH rule not visible in 'ufw status'` | tailscaled didn't bring up `tailscale0`; check `journalctl -u tailscaled` and `tailscale status` |
| `ERROR: 'tailscale up' failed (exit N)` with `requested tags … are invalid or not permitted` | A tag in `TAILSCALE_TAGS` (or `--advertise-tags`) isn't in `tagOwners` in your `tailscale.json`. Either remove the tag from `TAILSCALE_TAGS` (leave blank to use the auth-key default), or add the tag to `tagOwners` and re-publish the policy |
| `ERROR: 'tailscale up' failed` with `auth key … exhausted` / `expired` | Auth key already used (single-use) or past its TTL. Generate a new ephemeral, tagged auth key, paste it into `TAILSCALE_AUTHKEY`, re-run harden |
| Tailscale joined but SSH via tailnet rejects `<user>` | Your `tailscale.json` SSH ACL `users` list doesn't include `<user>`. Add `<user>` to the `users` array, re-publish the policy |
| `Error: The current working directory must be readable to <user> to run brew.` | A sub-shell ran as the user from `/root` (which the user can't read). The current scripts always `cd "$HOME"` first; if you see this, re-pull `vps-bootstrap.sh` |
| `bash: -c: line 1: syntax error near unexpected token 'then'` (running `vps-tools.sh`) | Old `bash -lc "$multi-line"` form collapsed newlines through argv. Fixed in the current script (uses `bash -l -s` heredoc-via-stdin). Re-pull `vps-tools.sh` |
| `/etc/vps/bootstrap.env: Permission denied` | You ran `vps-tools.sh` (or another root-only script) as a regular user. Re-run with `sudo` — the env file is mode 600 |
| `Refusing to use reserved username` | Your `VPS_USER` is `root` / `linuxbrew` / a UID < 1000 — pick a new one |
| `WARN: brew not found at /home/linuxbrew/.linuxbrew/bin/brew` | First Homebrew install failed; re-run `vps-bootstrap.sh` after fixing the underlying network/disk issue |
| `WARN: failed bun` (during `vps-bootstrap.sh`) | `bun` isn't in homebrew-core under that bare name. The default `BREW_PACKAGES` now lists `oven-sh/bun/bun` (the official tap form). Edit `/etc/vps/bootstrap.env` and re-run if you see this on an older env file |
| `claude: command not found` from root (but Claude installed under `<user>`) | Claude Code installs to `~/.local/bin/claude` (per-user). `vps-tools.sh` creates `/usr/local/bin/claude` symlink. If missing on an older install: `sudo ln -sf /home/<user>/.local/bin/claude /usr/local/bin/claude` |

---

## 🏗️ Architecture & file layout

### Worker scripts (run on the VPS)

| File | Responsibility |
|---|---|
| [`vps-bootstrap.sh`](vps-bootstrap.sh) | Apt packages, default TUI tools, optional Docker Engine, hostname, dynamic user, validated SSH public keys, optional Homebrew and opt-in password hook |
| [`vps-harden.sh`](vps-harden.sh) | OpenSSH, UFW default-deny without reset, Fail2Ban, updates, sysctl and Tailscale installation/join; access policies are managed separately |
| [`vps-finalize-lockdown.sh`](vps-finalize-lockdown.sh) | After a confirmed admin key login, sets `PermitRootLogin no` and drops root from `AllowUsers` |
| [`vps-fail2ban-allowlist-expire.sh`](vps-fail2ban-allowlist-expire.sh) | Removes the temporary operator fail2ban allow-list after `FAIL2BAN_IGNOREIP_UNTIL` |
| [`vps-fail2ban-ignore-jump.sh`](vps-fail2ban-ignore-jump.sh) | fail2ban `ignorecommand` helper for `FAIL2BAN_IGNORE_HOSTS` |
| [`vps-tools.sh`](vps-tools.sh) | Optional full AI tool suite (Claude, OpenCode, Crush, Codex, tmuxai, Ollama) |
| [`vps-skillpacks.sh`](vps-skillpacks.sh) | Optional skillpacks, including vendored upstream copies; see [README_Skillpacks.md](README_Skillpacks.md) |
| [`vps-icsds.sh`](vps-icsds.sh) | Optional ICSDS agent context; see [README_ICSDS.md](README_ICSDS.md) |
| [`vps-vibecode-crush.sh`](vps-vibecode-crush.sh) | **Optional standalone Crush setup:** providers, MCP/LSP profiles and slash commands |
| [`vps-dashboard.sh`](vps-dashboard.sh) | **Optional status dashboard:** read-only Tailscale Serve UI; see [README_Dashboard.md](README_Dashboard.md) |
| [`vps-deepseek-superagent.sh`](vps-deepseek-superagent.sh) | **Experimental, explicit opt-in:** stage the research prototype source; never run it automatically |
| [`VerifyChecklist.sh`](VerifyChecklist.sh) | Post-install audit. `--quiet` for cron, `--report` for the latest run tally plus prior runs, `--log` to select a run, `--list-runs` to list saved runs, `--no-color` to disable ANSI |
| [`vps-swap.sh`](vps-swap.sh) | RAM-aware swap setup, independent of cloud-init |
| [`firstrun.sh`](firstrun.sh) | Compatibility launcher for the portable one-line installer |
| [`vps-init.sh`](vps-init.sh) | Small provider-neutral installer: saves config, downloads the standalone workers and runs them. `--report`, `--list-runs`, and `--log` forward to the checklist |
| [`lib/vps-ui.sh`](lib/vps-ui.sh) | Shared ANSI helpers. `vps-init.sh` also carries an inline fallback for the first lines of a `curl` install |

### Helper scripts

| File | Responsibility |
|---|---|
| [`addnew-sshid-key.sh`](addnew-sshid-key.sh) | Install `sshid.io` keys for a target user. Optional `--create-user` for new accounts |
| [`addupdate-sshid-key.sh`](addupdate-sshid-key.sh) | Append-only key sync (root-only target by default; safer for re-runs) |

### Configuration / data

| File | Purpose |
|---|---|
| [`bootstrap.env`](bootstrap.env) | Single source of truth. Sourced by all workers |
| [`cloud-init.yaml`](cloud-init.yaml) | Minimal provider user-data, calls common installer; **Crush is not enabled by default** |
| [`tailscale.json`](tailscale.json) | Reference Tailscale ACL: tag owners, SSH access policy |
| [`CustomConfigs/`](CustomConfigs/) | Bundle for the Claude Code statusline (downloaded by `vps-tools.sh`) |
| [`harnesses/`](harnesses/) | Optional harness pins and licenses; full mini-swe-agent snapshot; metadata-only omp and pi pins |
| [`lib/vps-harnesses.sh`](lib/vps-harnesses.sh) | Optional omp, mini-swe-agent, pi, pi-durable, and pi-roam installers |

### Filesystem layout after a successful run

```
/etc/vps/bootstrap.env             # mode 600, sourced by all scripts
/usr/local/sbin/vps-init.sh        # installer; --report / --list-runs / --log
/usr/local/sbin/vps-bootstrap.sh
/usr/local/sbin/vps-harden.sh
/usr/local/sbin/vps-tools.sh
/usr/local/sbin/VerifyChecklist.sh # if you ran the verify
/var/log/vps-bootstrap.log         # cumulative log, append-only
/var/log/vps-bootstrap/latest.log  # symlink to the current bootstrap run
/var/log/vps-bootstrap/run-*.log   # one file per bootstrap run
/opt/vps                           # mode 755; Node prefix and ECC checkouts
/opt/vps-dashboard/                # optional; only when INSTALL_DASHBOARD=1
/var/lib/vps/root-ssh-locked       # marker after root SSH finalize lockdown
/usr/local/lib/vpssetup/           # menu, skillpack, and UI helpers
/home/<user>/.vps-shell.sh         # sentinel: aliases, tool init, hook source
/home/<user>/.firstlogin-passwd.sh # only when FIRST_LOGIN_PASSWORD_PROMPT=1
/home/<user>/.password_set         # appears once that optional password is set
```

---

## 📐 Resolved design decisions

These are points worth being explicit about — non-obvious choices and *why*.

### SSH lockout safety

- **`sshd reload`, not `restart`.** The decision is whether the SSH port is already open, not whether `ssh.service` looks active. A masked `ssh.socket` often leaves sshd listening while the unit reports inactive. If the port is open, the script disables and masks the socket without stopping it, then reloads `ssh.service` when that unit is active, or sends SIGHUP to the sshd pid from `ss -Htlnp sport = :PORT`. It never starts or restarts ssh in that case. `ssh.service` is enabled so the next boot starts sshd with the socket masked. The service is started only when nothing is listening.
- **Do not start ssh over a live port.** `reload-or-restart` is a start when `ssh.service` is inactive. On Ubuntu 24.04 that start fails with `Address already in use` and systemd SIGKILLs the sshd that already holds the port. The script does not do that. If the port is open it only reloads or sends SIGHUP. `restore_ssh_listener` remains a last resort and logs loudly if it runs.
- **sshd drop-in rollback.** Snapshot `01-vps-hardening.conf` to `*.bak` before writing the new one (legacy `99-vps-hardening.conf` is migrated); `sshd -t` validates; on failure restore the backup (or remove ours if there was no prior). A broken drop-in is never left in place.
- **Pre-flight key check before tightening sshd.** Verify *at least one* of `<user>`'s or `root`'s `authorized_keys` is non-empty before disabling password auth. Warn (don't abort) on empty root keys when `PermitRootLogin` is permissive.
- **Privilege-separation runtime dir.** `mkdir -p /run/sshd && chmod 0755 /run/sshd` before `sshd -t`. `/run` is a tmpfs; the directory is normally materialised by `ssh.service`'s `RuntimeDirectory=sshd` at start time, but `sshd -t` runs *before* that, so the script has to create it itself.
- **Defaults block for partial env files.** Every optional `bootstrap.env` var (≈25 of them) gets a `: "${VAR:=default}"` line at the top of `vps-harden.sh`. So `set -u` doesn't trip when an older or hand-edited env file is missing newer vars. Required vars (`VPS_USER`) use `:?` instead — clean error if absent.
- **Ubuntu 24.04 `ssh.socket`:** if something is listening on the SSH port, `systemctl disable ssh.socket` and `systemctl mask ssh.socket` without stopping it, then `systemctl reload ssh.service` when that unit is active, otherwise SIGHUP the sshd pid from `ss -Htlnp 'sport = :PORT'`. Never start or restart ssh while the port is open. `ssh.service` is enabled so the next boot starts sshd normally with the socket masked. Only when nothing is listening does the script start `ssh.service`. If the port is closed afterwards, `restore_ssh_listener` logs an error and tries to bring `ssh.socket` and `ssh.service` back before the script exits.
- **Mirror keys to root:** yes, during bootstrap, as a transitional safety net. Append+dedupe (not overwrite) so re-runs preserve any keys the cloud provider seeded or that you added by hand. The first hardening pass keeps `PermitRootLogin prohibit-password` (no passwords, key-only) and leaves `root` in `AllowUsers`.
- **Root SSH stays until the new user has logged in with a key.** Hardening does not set `PermitRootLogin no` or drop `root` from `AllowUsers` on the first pass, even if `PERMIT_ROOT_LOGIN=no`. `/usr/local/sbin/vps-finalize-lockdown.sh` and `vps-finalize-lockdown.timer` (about once a minute, on containers, pods, and VMs) wait for an sshd-tagged record of that user's key login (`journalctl -t sshd` or `-t sshd-session`, and the same `sshd[pid]:` line in `auth.log`, including ` from `). The script's own status text is not a match. Only then does it set `PermitRootLogin no`, remove `root` from `AllowUsers`, require `sshd -t` to pass, reload ssh, write `/var/lib/vps/root-ssh-locked`, and disable the timer. A failed `sshd -t` restores the previous drop-in and does not reload. Run the same step by hand: `sudo /usr/local/sbin/vps-finalize-lockdown.sh` (or `--check`). Log in once as the new user with your key before closing the root session. Operator-facing summary: [Root SSH lockdown](#-root-ssh-lockdown).

### Tailscale

- **Auth key:** scrub from `/etc/vps/bootstrap.env` after a successful join; cloud-init `user-data` is also persisted on disk in `/var/lib/cloud/instances/*/user-data.txt`, so use **ephemeral, tagged, time-limited** auth keys (`tskey-auth-...`) issued per-environment.
- **Auth-key paste flexibility.** The wizard and `vps-harden.sh` both normalise `TAILSCALE_AUTHKEY` on load: accept either the bare `tskey-auth-…` key OR the full one-liner Tailscale's admin web hands you (`curl … | sh && sudo tailscale up --auth-key=tskey-auth-…`). The `--auth-key=` portion is extracted automatically.
- **Public SSH lockdown:** automated via `PUBLIC_SSH_ALLOWED=0` on a second run, gated on Tailscale actually being up *and* the `tailscale0 … ALLOW` rule being visible in `ufw status` before the public rule is removed — never blindly during first boot.
- **Success summary.** After a successful `tailscale up`, the script prints DNS / IPv4 / IPv6 / a ready-to-paste `ssh user@<hostname>` command — the operator doesn't have to read raw `tailscale status`.

### User & shell

- **Username collision:** explicitly refuse `root`, `linuxbrew`, or any existing system user with UID < 1000, to avoid clobbering the Linuxbrew install user.
- **Hostname generation:** prefer Hetzner metadata `instance-id` when available (deterministic, traceable), fall back to `/etc/machine-id`, then to random bytes. Format: `<prefix>-<role>-<id>` so role is encoded in the device name.
- **Optional first-login password hook.** New users have locked passwords and no hook by default. Only `FIRST_LOGIN_PASSWORD_PROMPT=1` creates the `~/.firstlogin-passwd.sh` hook to set a password on first interactive shell, self-disables on success. Reliable across `ssh`, `su`, `su -`, and console login — independent of PAM. Full notes: [README_FirstLoginPassword.md](README_FirstLoginPassword.md).
- **`~/.vps-shell.sh` sentinel + auto-resource loader.** All volatile shell tweaks live in this one file, regenerated on every bootstrap run — old alias text is replaced, never appended next to. The loader in `~/.bashrc` (between `# >>> vps-shell-loader >>>` markers) re-sources it via `PROMPT_COMMAND` when its mtime changes, so existing shells pick up updates without `exec bash`. One-shot init (`starship init bash`, `zoxide init bash`) is guarded by `VPS_SHELL_ONESHOT_DONE` so it doesn't double-fire.

### Homebrew & user-space tooling

- **Brew CWD requirement.** Every `sudo -Hu <user> bash` block that touches brew must `cd "$HOME"` first. `sudo -Hu` (without `-i`) inherits the parent CWD, typically `/root`, which the unprivileged user can't read — brew refuses to start with the "current working directory must be readable" error.
- **`brew shellenv bash`** instead of bare `brew shellenv`. Removes shell-detection ambiguity in non-interactive contexts (cron, systemd `User=`, scripts).
- **Tap-aware brew install loop.** `BREW_PACKAGES` accepts both bare formula names (`starship`, `jq`) and tap-prefixed forms (`oven-sh/bun/bun`, `charmbracelet/tap/crush`). The install loop strips the leaf for the local "already installed" check (`brew list --formula` only accepts simple names) but passes the full path to `brew install`.
- **Node.js:** install via Homebrew (`node` formula). Brew gives one consistent install path across all VPSs. The `nvm` route is left as opt-in (`INSTALL_NODE_LTS=1`) for projects that need to pin specific Node versions per-project.
- **`~/.local/bin` in user PATH.** `vps-bootstrap.sh` writes an idempotent guard (`case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) export PATH=…;; esac`) into `~/.profile` and `~/.bashrc`, and into `~/.bash_profile` or `~/.bash_login` when those login files already exist. bash skips `~/.profile` in that case, so a line written only to `~/.profile` would leave `~/.local/bin` off the login PATH. `[ -d "$HOME/.local/bin" ] &&` guard means non-existent dirs don't pollute PATH on a fresh box.

### AI tooling

- **Installer paths:** brew taps where they exist (`opencode`, `crush`); `npm i -g @openai/codex` for Codex (no Linux brew formula); `claude.ai/install.sh` for Claude Code (no Linux cask). Failed installs do not abort the rest of the tools step — each step emits a `[STATUS] warn` line so the operator sees what broke.
- **Claude Code system-wide symlink.** Claude's installer writes to `~/.local/bin/claude` per-user, so root has no PATH access by default. After Claude install, `vps-tools.sh` creates `/usr/local/bin/claude` as a symlink to `<user>/.local/bin/claude`. Both root and the VPS user can now run `claude`; each user gets their own state under their own `$HOME/.config/claude` dir.
- **Custom statusline (CustomConfigs).** `vps-tools.sh` fetches `CustomConfigs/claude-statusline-export.tar.gz` after Claude installs, then runs the bundled `install.sh` **twice — once as root, once as `$VPS_USER` via `sudo -Hu`** — so `~/.claude/settings.json` is configured under both `/root/.claude` and `/home/<user>/.claude`. The temp extraction dir is `chown`'d between runs so the user can read it. Settings merge via `jq` with a timestamped backup. See [CustomConfigs/README.md](CustomConfigs/README.md).
- **Optional harnesses.** `INSTALL_OMP`, `INSTALL_MINI_SWE_AGENT`, `INSTALL_PI`, `INSTALL_PI_DURABLE`, and `INSTALL_PI_ROAM` default to `0`. `vps-tools.sh` installs the selected ones as `$VPS_USER`. `pi-roam` stays on localhost port 8799.

### Install reporting

- **Structured `[STATUS]` install protocol.** Every install attempt emits one line per step: `[STATUS] <ok|warn|fail>|<step>|<detail>`. Per-package brew loops, per-tap install attempts, npm/curl-installers, tailscale up, ollama daemon. Format is human-readable in the log AND `grep|awk`-able for the report. No more silent batch failures like *"some terminal tools failed"*.
- **End-of-install report in `vps-init.sh`.** After all worker scripts complete, parses `/var/log/vps-bootstrap.log` for `[STATUS]` lines and prints a 3-line tally + explicit list of warnings/failures + copy-pasteable retry recipes. The operator doesn't scroll back through 1000+ lines of brew output to find what broke.
- **Latest-run report in `VerifyChecklist.sh`.** The tally uses `/var/log/vps-bootstrap/latest.log` when that symlink is readable, otherwise only the last `===== vps-bootstrap @ ` segment of the cumulative log. A short prior-run summary is printed underneath. `--log <file>` reports specific files, `--list-runs` lists saved runs, and `--history <N>` limits the prior-run list (default 5).
- **`VerifyChecklist.sh` as a real audit tool.** Counted, color-coded, exit-coded. Each check goes through `ok`/`warn`/`fail` helpers that tally; final summary prints `Result: PASS / PASS with warnings / FAIL` and exits non-zero on any failure (cron- and CI-usable). Validates each `sshd -T` field individually; verifies `tailscale0` interface is up *and* has an IP; spot-checks login-shell PATH resolution for `claude`, `eza`, `bat`, etc. — catches the *"installed but not in PATH"* regression.

---

## 🌍 Per-environment considerations

These are deliberately *not* automated in the scripts above because they require per-deployment policy decisions:

- **Secret injection.** Anything you put in cloud-init `user-data` lands on disk (`/var/lib/cloud/instances/*/user-data.txt`). For real secrets (Anthropic/OpenAI/OpenRouter API keys, long-lived Tailscale keys, registry credentials), use **SOPS + age**, **HashiCorp Vault**, **Doppler**, or **Infisical**. A common pattern: cloud-init installs only a short-lived bootstrap token, then the VPS pulls the rest from your secret store via Tailscale ACLs.
- **AI tool API keys.** `vps-tools.sh` deliberately doesn't write `~/.config/tmuxai/config.yaml`, `~/.config/opencode/config.json`, etc. Drop secrets into `/etc/vps/secrets.env`, mode 0600, and source it from the user's `.profile` so each tool reads `OPENROUTER_API_KEY`, `ANTHROPIC_API_KEY`, etc. from environment.
- **Re-running on long-lived VPSs.** The scripts are idempotent, but for fleets, prefer pinning to a script version (`VPS_SETUP_REF=v1.3.0`) and tracking which ref is installed with `grep '^VPS_SETUP_REF=' /etc/vps/bootstrap.env`. For drift detection consider a tiny periodic systemd timer that re-runs the bootstrap and reports a diff.
- **First-boot systemd unit.** If you don't want cloud-init, a `/etc/systemd/system/vps-firstboot.service` with `ConditionPathExists=!/var/lib/vps/bootstrapped` running `vps-bootstrap.sh && vps-harden.sh && touch /var/lib/vps/bootstrapped` is the equivalent.
- **IPv6.** SSH and UFW handle IPv6 by default. If you don't need it, set `DISABLE_IPV6=1` and `DISABLE_IPV6_SSH=1`. Otherwise verify `ufw status` shows v6 rules, and that your tailnet has IPv6 enabled if you want dual-stack across the mesh.
- **Backups / snapshots.** Hetzner's automated snapshots are cheap; enable them per-server via the API. For application data, set up `restic` or `borg` to a Backblaze B2 / S3 bucket. Not included by default because retention/policy varies wildly.
- **Monitoring / observability.** For a staging+production fleet, install `node_exporter` (Prometheus), or a unified agent like `vector`, `grafana-agent`, or `netdata`. Recommended pattern: the agent listens only on `tailscale0` and your Prometheus/Loki scrapes via Tailscale, with no public exposure.
- **GitOps for staging vs prod.** Maintain `bootstrap.staging.env` and `bootstrap.production.env` in your config repo; cloud-init picks the right one via the `VPS_ROLE` variable. Gate production auth keys (Tailscale, registries) behind a separate SOPS recipient so accidental staging deploys cannot pull production secrets.
- **Disaster recovery.** Keep the scripts plus `bootstrap.env` (with secrets stripped) in version control so any VPS can be reproduced from scratch by running cloud-init against a fresh image.

---

## 📚 Related documentation

| Doc | What it covers |
|---|---|
| [README_SampleExperience.md](README_SampleExperience.md) | Walkthrough of every interactive `vps-init.sh` prompt with expected output |
| [README_Troubleshooting.md](README_Troubleshooting.md) | Deep-dive failure modes, recovery commands, expected `VerifyChecklist.sh` output |
| [README_VPSscripts.md](README_VPSscripts.md) | Per-script overview and design constraints |
| [README_SingleFileVPSinit.md](README_SingleFileVPSinit.md) | One-line installation and standalone worker usage |
| [README_InstallerMenu.md](README_InstallerMenu.md) | whiptail / numbered installer menu and presets |
| [README_Skillpacks.md](README_Skillpacks.md) | Optional Matt Pocock, ECC, Agency, wshobson, design, and vendored upstream skillpacks |
| [docs/SKILLPACK-WORKFLOW.md](docs/SKILLPACK-WORKFLOW.md) | AI skillpack workflow, pack matrix, ceremony ladder, and source modes |
| [docs/SKILLPACK-MODEL-COMPATIBILITY.md](docs/SKILLPACK-MODEL-COMPATIBILITY.md) | December 2026 model matrix and portable skill rules |
| [README_ICSDS.md](README_ICSDS.md) | ICSDS agent context install and harness adapters |
| [README_SSHIDscript.md](README_SSHIDscript.md) | `addnew-sshid-key.sh` / `addupdate-sshid-key.sh` |
| [README_FirstLoginPassword.md](README_FirstLoginPassword.md) | SSH-key-only default and optional password prompt |
| [README_VibecodeCrush.md](README_VibecodeCrush.md) | Optional Crush worker, provider matrix, MCP and LSP profiles |
| [README_Dashboard.md](README_Dashboard.md) | Optional Tailscale status dashboard (password login, Serve only) |
| [CustomConfigs/README.md](CustomConfigs/README.md) | Claude Code statusline bundle |
| [docs/HETZNER.md](docs/HETZNER.md) | Hetzner cloud-init and recovery |
| [icsds/README.md](icsds/README.md) | Vendored ICSDS tree |
| [icsds/AGENTS.md](icsds/AGENTS.md) | Generic VPS agent guide installed to `/etc/vps/icsds` |

---

## 🤝 Contributing

Issues and pull requests welcome at <https://github.com/MahaKoala/VPSsetup>.

**When editing the bootstrap pipeline,** keep the **standalone workers** (`vps-bootstrap.sh`, `vps-harden.sh`, `vps-tools.sh`, `vps-skillpacks.sh`, `vps-icsds.sh`, and the rest staged by `vps-init.sh`) as the source of truth. `cloud-init.yaml` and `firstrun.sh` call the shared installer; do not reintroduce embedded worker copies. Run `bash -n *.sh` and the PR validation workflow before merging.

---

<div align="center">

<sub>Built for self-hosted infrastructure. Lockout-safe. Idempotent. Designed to be re-run.</sub>

**Docs:** [Installer](README_SingleFileVPSinit.md) · [Scripts](README_VPSscripts.md) · [Menu](README_InstallerMenu.md) · [Sample run](README_SampleExperience.md) · [Skillpacks](README_Skillpacks.md) · [Skillpack workflow](docs/SKILLPACK-WORKFLOW.md) · [ICSDS](README_ICSDS.md) · [Crush](README_VibecodeCrush.md) · [Dashboard](README_Dashboard.md) · [SSH keys](README_SSHIDscript.md) · [Passwords](README_FirstLoginPassword.md) · [Troubleshooting](README_Troubleshooting.md) · [Hetzner](docs/HETZNER.md) · [Statusline](CustomConfigs/README.md)

<br>

<a href="#top">⬆ Back to top</a>

</div>
