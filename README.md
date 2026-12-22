<div id="top"></div>

<div align="center">

# 🛡️ VPSSETUP

**Idempotent, opinionated, lockout-safe provisioning for Ubuntu and Debian VPSs.**

*From bare root SSH to fully hardened, Tailscale-meshed, AI-tooled — in one command.*

<img src="https://img.shields.io/github/last-commit/MahaKoala/VPSsetup?style=flat&logo=git&logoColor=white&color=0080ff" alt="last-commit">
<img src="https://img.shields.io/badge/Ubuntu-24.04-E95420?style=flat&logo=ubuntu&logoColor=white" alt="Ubuntu 24.04">
<img src="https://img.shields.io/badge/Ubuntu-26.04%20LTS-E95420?style=flat&logo=ubuntu&logoColor=white" alt="Ubuntu 26.04 LTS">
<img src="https://img.shields.io/badge/Ubuntu-26.10-E95420?style=flat&logo=ubuntu&logoColor=white" alt="Ubuntu 26.10">
<img src="https://img.shields.io/badge/Shell-Bash-4EAA25?style=flat&logo=gnu-bash&logoColor=white" alt="Bash">
<img src="https://img.shields.io/badge/Tailscale-meshed-blueviolet?style=flat&logo=tailscale&logoColor=white" alt="Tailscale">
<img src="https://img.shields.io/badge/Idempotent-yes-success?style=flat" alt="Idempotent">

</div>

<br>

---

## 🗺️ At a glance

```mermaid
flowchart LR
    A[Bare VPS<br/>provider gives you root] --> B{Deploy method}
    B -->|cloud-init.yaml| C[Auto-runs on first boot]
    B -->|firstrun.sh| D[Manual paste as root]
    B -->|vps-init.sh| E[Interactive wizard]
    C --> F
    D --> F
    E --> F
    F["🧱 vps-bootstrap.sh<br/>user · SSH keys<br/>Homebrew · base tools"] --> G
    G["🔒 vps-harden.sh<br/>UFW · fail2ban<br/>SSH lockdown · Tailscale"] --> H
    H["🤖 vps-tools.sh<br/>Claude Code + statusline<br/>opencode · crush · ollama"] --> I
    I["✅ VerifyChecklist.sh<br/>SSH · UFW · Tailscale<br/>per-tool PATH audit"]
```

The three worker scripts run sequentially and idempotently. Each step is independently re-runnable, and the whole pipeline is designed so a misconfigured run still leaves you with a working SSH session.

---

## 📑 Table of Contents

- [Quickstart](#-quickstart)
  - [Path A — vps-init wizard (recommended)](#path-a--vps-init-wizard-recommended)
  - [Path B — Manual / split files](#path-b--manual--split-files)
  - [Path C — Cloud-init providers](#path-c--cloud-init-providers)
  - [End-of-install report](#end-of-install-report-path-a-only)
- [Verify the result](#-verify-the-result)
- [Connect with your real user](#-connect-with-your-real-user)
- [Lock SSH to the tailnet](#-lock-ssh-to-the-tailnet)
- [SSH-key-only initial login](#-ssh-key-only-initial-login)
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

Operator guide for a brand-new Ubuntu 24.04 VPS where you can SSH in as `root` (the default state on Hetzner, DigitalOcean, Vultr, Linode, Contabo, OVH, RackNerd, Scaleway, etc.).

Supported operating systems: **Ubuntu and Debian only.** A host is accepted when `ID` or `ID_LIKE` in `/etc/os-release` contains `ubuntu` or `debian`. Tested versions: Ubuntu 20.04, 22.04, 24.04, 26.04 LTS, and 26.10; Debian 12 and 13. Debian 11 is end of life (its package repositories return 404) and is not supported. RHEL, Rocky Linux, SLES, and Fedora are not installed by this repository. Every other distribution is refused by the bootstrap OS check.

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

`FAIL2BAN_IGNOREIP` defaults to `108.227.210.79` and `FAIL2BAN_IGNOREIP_UNTIL` defaults to `2027-03-15`. This repository is public, so that address is visible on purpose. Before the until date, fail2ban ignores it (plus localhost). On that date a daily job deletes that allow-list, reloads fail2ban, and removes itself. `FAIL2BAN_IGNORE_TAILNET` defaults to `1`: while Tailscale is enabled (`INSTALL_TAILSCALE`), fail2ban also permanently ignores the Tailscale ranges `100.64.0.0/10` and `fd7a:115c:a1e0::/48`. That file does not expire. Because a later `jail.d` file replaces `ignoreip` instead of appending, each file that sets it carries the full union, so the owner address is not dropped while both files exist, and the Tailscale ranges remain after the owner list expires. Set `FAIL2BAN_IGNORE_TAILNET=0` or `INSTALL_TAILSCALE=0` to remove the Tailscale file. `FAIL2BAN_IGNORE_HOSTS` defaults to `jump.mahakoala.net` (space-separated; empty disables). It is permanent and is not removed when the owner list expires. fail2ban resolves a hostname in `ignoreip` only once at load, so this uses `ignorecommand` (`/usr/local/sbin/vps-fail2ban-ignore-jump`) instead: the IP is ignored only when it is a current A/AAAA address of one of those names, or its PTR is one of those names and that name forward-resolves back to the same IP. DNS errors are not ignored. `VerifyChecklist.sh` prints `fail2ban-client get sshd ignoreip` and `ignorecommand`.

### Path A — one-line installer (Ubuntu or Debian, cloud-init not required)

The one-line installer downloads the **shared** worker scripts, then runs swap, bootstrap, hardening, and optional tools. Unlike the old design, `vps-init.sh` does **not** embed separate worker copies.

Releases are semver tags. Pin installs to a tag instead of `main`. `v1.3.0` is the current stable release. It includes the installer menu, ICSDS agent context, the Matt Pocock and ECC skillpacks, and optional skillpacks that stay off until you select them: The Agency (`msitarzewski/agency-agents`, MIT), the wshobson/agents plugin marketplace (MIT, starter plugins by default), and a design-skills pack whose individual skills start unchecked. Later commits add an optional post-quantum checklist (`SKILLPACK_PQC=1`). It stays off in every preset, including `dev` and `full-ai`, until you select it. The audit is read-only. `vps-pqc-readiness` labels the host non-PQC, hybrid, or pure from the live `ssh` and `openssl` on `PATH`. Five vendored upstream packs (`agent-skills`, `security-audit`, `obsidian-skills`, `elephant-goldfish`, and `pstack`) are pinned in `skillpacks/VERSIONS.tsv` and stay off until you select them. `SKILLPACK_SOURCE` chooses the dated repository copy, the pinned upstream commit, or the provider default branch. See [skillpacks](README_Skillpacks.md), [the skillpack workflow](docs/SKILLPACK-WORKFLOW.md), and [the PQC roadmap](docs/PQC-ROADMAP.md).

```bash
TAG=v1.3.0
sudo env VPS_SETUP_REF="$TAG" VPS_MENU=1 bash -c "bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/vpssetup/$TAG/vps-init.sh)"
```

The same installer without the menu:

```bash
TAG=v1.3.0
sudo env VPS_SETUP_REF="$TAG" bash -c "bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/vpssetup/$TAG/vps-init.sh)"
```

Do not pipe `vps-init.sh` into bash. A child installer can read the rest of that pipe and skip later stages. Download it, or run the process substitution inside the root shell as above.

For unattended provisioning, supply a public-key source:

```bash
TAG="${TAG:-v1.3.0}"
sudo env VPS_USER=maha SSH_ID=mahakoala NONINTERACTIVE=1 RUN_VERIFY=1 VPS_SETUP_REF="$TAG" \
  bash -c "bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/VPSsetup/${TAG}/vps-init.sh)"
```

TUI tools are installed by default: `bmon`, `iftop`, `vnstat` (and its `vnstat`/`vnstatd` service when systemd is running), `bottom` (`btm` 0.15.0), `gping` 1.21.0, and `lsd`. `bmon`, `iftop`, `vnstat`, and `lsd` come from apt. If an older apt repo has no `lsd` package, the installer uses the pinned `lsd` 1.2.0 `.deb`. `btm` and `gping` are pinned GitHub release builds for `amd64` and `arm64`, not compiled on the VPS. `btop` stays on the optional Homebrew list. Set `INSTALL_TUI_TOOLS=0` or pass `--no-tui-tools` (or `--skip-tui-tools`) to skip them. A re-run is safe. Without systemd, `vnstat` is still installed and the service step is skipped.

```bash
sudo env INSTALL_TUI_TOOLS=0 NONINTERACTIVE=1 VPS_USER=maha SSH_ID=mahakoala \
  bash vps-init.sh
sudo bash vps-init.sh --no-tui-tools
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
curl -fsSL $BASE/bootstrap.env    -o /etc/vps/bootstrap.env
curl -fsSL $BASE/vps-bootstrap.sh -o /usr/local/sbin/vps-bootstrap.sh
curl -fsSL $BASE/vps-harden.sh    -o /usr/local/sbin/vps-harden.sh
curl -fsSL $BASE/vps-tools.sh     -o /usr/local/sbin/vps-tools.sh
chmod 600 /etc/vps/bootstrap.env
chmod +x /usr/local/sbin/vps-bootstrap.sh /usr/local/sbin/vps-harden.sh /usr/local/sbin/vps-tools.sh

# 2. Edit the config — at minimum fill VPS_USER, SSH_ID/SSH_GH_USER, TAILSCALE_AUTHKEY
nano /etc/vps/bootstrap.env

# 3. Run, in order
/usr/local/sbin/vps-bootstrap.sh   # user, hostname, SSH keys, Homebrew, base tooling
/usr/local/sbin/vps-harden.sh      # SSH lockdown, UFW, fail2ban, sysctl, Tailscale
/usr/local/sbin/vps-tools.sh       # Claude Code + statusline, AI/agent tooling
```

[`firstrun.sh`](firstrun.sh) is the same flow as a single copy-pasteable script — handy if your VPS console has no easy way to paste a multi-line block. As of the current revision it includes `vps-tools.sh` in the run order, so a fresh VPS via `firstrun.sh` ships fully tooled.

If you skipped `vps-tools.sh` and want to add AI tooling later (or refresh it), it's a stand-alone re-runnable step — pull the latest and run as root:

```bash
TAG="${TAG:-v1.3.0}"
sudo bash -c "bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/VPSsetup/${TAG}/vps-tools.sh)"
```

It reads the existing `/etc/vps/bootstrap.env` to find `VPS_USER` and installs everything under that user's Homebrew. **Must be run as root** — the env file is mode 600 and the script aborts with a clear error if invoked as a regular user.

### Path C — Cloud-init providers

Paste [cloud-init.yaml](cloud-init.yaml) into the provider's user-data field. Its first line must be `#cloud-config`. Edit the instance-specific hostname, user, SSH key source and optionally `VPS_SETUP_REF`.

Cloud-init writes a root-only `bootstrap.env` and calls **the same** `vps-init.sh` used by non-cloud-init providers. The standalone workers remain authoritative. Dynamic swap, SSH-key-only login, and the TUI tools (`INSTALL_TUI_TOOLS=1`) are enabled by default; Homebrew, Docker and AI tools are opt-in. Set `INSTALL_TUI_TOOLS=0` in user-data to skip `bmon`, `iftop`, `vnstat`, `bottom`, `gping`, and `lsd`.

`INSTALL_DOCKER` defaults to `0`. Set `INSTALL_DOCKER=1` or pass `vps-init.sh --docker` to install Docker Engine and containerd from the official Docker apt repository (`https://download.docker.com/linux/ubuntu` or `https://download.docker.com/linux/debian`) on Ubuntu 22.04, 24.04, and 26.04 and on Debian 12 and 13, for `amd64` and `arm64`. The packages are `docker-ce`, `docker-ce-cli`, `containerd.io`, `docker-buildx-plugin`, and `docker-compose-plugin`. Conflicting distro packages (`docker.io`, `docker-doc`, `docker-compose`, `docker-compose-v2`, `podman-docker`, `containerd`, `runc`) are removed only when they are already installed. When pid 1 is systemd, `containerd.service` and `docker.service` are enabled and started. `$VPS_USER` is added to the `docker` group. A container without systemd still installs the packages and skips the service step. Turn it off with `INSTALL_DOCKER=0` or `--no-docker` (`--skip-docker` is the same switch). Coolify and Dokploy manage this host over SSH and use the local Docker socket through that session. This installer does not publish a Docker TCP socket on port 2375 or 2376. If the containers serve public web traffic, set `ALLOW_HTTP_HTTPS=1` so UFW allows ports 80 and 443. `VerifyChecklist.sh` checks the binaries, `docker compose version`, `docker buildx version`, both services under systemd, and docker-group membership when the flag is `1`, and reports Docker as intentionally disabled when it is `0`.

See [Hetzner-specific setup and recovery instructions](docs/HETZNER.md).

### Logs and verification for all installation methods

Workers append to `/var/log/vps-bootstrap.log`. `vps-bootstrap.sh` also writes each run to `/var/log/vps-bootstrap/run-YYYYMMDD-HHMMSS.log` and points `/var/log/vps-bootstrap/latest.log` at that file. Later workers append to the current run file when `latest.log` exists. The Hetzner cloud-init wrapper also writes `/var/log/hetzner-firstboot.log`. The small portable installer prints stage markers and runs `VerifyChecklist.sh` interactively or when `RUN_VERIFY=1`; it does **not** embed or reproduce the worker scripts.

```bash
sudo /usr/local/sbin/VerifyChecklist.sh
sudo /usr/local/sbin/VerifyChecklist.sh --report
sudo /usr/local/sbin/VerifyChecklist.sh --list-runs
sudo tail -n 100 /var/log/vps-bootstrap/latest.log
sudo tail -n 100 /var/log/vps-bootstrap.log
```

`VerifyChecklist.sh` reports separately on swap, SSH-key validity, password policy, SSH, UFW, Fail2Ban, Tailscale and optional developer tools. Read warnings carefully; a successful script exit is not proof that a client can actually connect through its private key.

---

## ✅ Verify the result

```bash
TAG="${TAG:-v1.3.0}"
sudo bash -c "bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/VPSsetup/${TAG}/VerifyChecklist.sh)"
```

`vps-init.sh` already prompts to run this at the end of every install (interactive runs); for non-interactive runs, opt in with `RUN_VERIFY=1`.

The verify script does a full audit: hostname/OS, disk space (warns under 2GB, fails under 500MB), effective `sshd -T` config (per-key validated, not just dumped), per-user `authorized_keys`, UFW status + SSH-path verification, fail2ban jail counts, unattended-upgrades, Tailscale connectivity (interface + peers + self IP), per-user Homebrew, and login-shell PATH resolution for `claude`, `eza`, `bat`, `gh`, `node`, etc. (catches the *"installed but not in PATH"* class of regression).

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
| `--report` / `-r` | Print the latest run's `[STATUS]` tally (and a short prior-run summary) and exit. Prefers `/var/log/vps-bootstrap/latest.log`. On an older VM with only the cumulative log, counts the last `===== vps-bootstrap @ ` segment so fixed warnings do not linger |
| `--log <file>` | With `--report` or a full audit, print the `[STATUS]` tally for each selected file instead of the latest run. Repeat the flag for more than one file. A missing file exits 1 |
| `--list-runs` | List `/var/log/vps-bootstrap/run-*.log` newest first, with `ok` / `warn` / `fail` counts, plus the legacy segment count, and exit |
| `--history <N>` | How many prior runs to summarize under the latest run. Default 5. `0` hides the prior-run section |
| `--help` / `-h` | Usage |

You should see, among other things:

- `Status: active` from UFW
- A `tailscale0 ALLOW` rule in `ufw status`
- `tailscale status` showing your tailnet peers and a `tailscale0` IP on the interface
- `PermitRootLogin prohibit-password` and `AllowUsers <your-user> root` until you have logged in once as `<your-user>` with a public key
- After that login, `vps-finalize-lockdown.sh` sets `PermitRootLogin no` and removes `root` from `AllowUsers`
- `Result: PASS` (or `PASS with warnings`)

---

## 🔌 Connect with your real user

```bash
# Public (still allowed on first run):
ssh <your-user>@<server-ip>

# Tailnet (preferred — works even if public SSH is later locked down):
ssh <your-user>@<tailscale-hostname>
```

The host's tailnet hostname follows the pattern `<prefix>-<role>-<id>` (e.g. `deployeddigital-dev-abc12345`). Run `tailscale status` to see it.

---

## 🔒 Lock SSH to the tailnet

Once you've confirmed you can reach the VPS over Tailscale, eliminate the public SSH attack surface:

```bash
sudo sed -i 's/^PUBLIC_SSH_ALLOWED=.*/PUBLIC_SSH_ALLOWED="0"/' /etc/vps/bootstrap.env
echo 'TAILNET_SSH_VERIFIED="1"' | sudo tee -a /etc/vps/bootstrap.env
sudo /usr/local/sbin/vps-harden.sh
```

The harden script **refuses to run** if you set `PUBLIC_SSH_ALLOWED=0` before you set `TAILNET_SSH_VERIFIED=1` after testing another session, or if Tailscale is disconnected — it won't lock you out. After it succeeds, the `--- SSH access summary ---` block at the bottom shows the verified tailnet rule and confirms root key access is still available as the recovery hatch.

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
- **Drop-in rollback on validation failure.** The script backs up the existing `99-vps-hardening.conf`, writes the new one, and runs `sshd -t`. If `sshd -t` rejects the new drop-in → restore the previous one (or remove ours if there was no prior version) and exit. A broken sshd config is never left in place.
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

Each bootstrap run is saved under `/var/log/vps-bootstrap/run-YYYYMMDD-HHMMSS.log` (`latest.log` points at that run) and is also appended to `/var/log/vps-bootstrap.log`.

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
| `ERROR: sshd -t rejected new drop-in; rolling back` | Something invalidated `99-vps-hardening.conf` — typically a stray character in `SSH_PORT` / `PERMIT_ROOT_LOGIN` / `ALLOW_PASSWORD_AUTH`. The previous drop-in is restored automatically; fix the env file and re-run |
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
| [`vps-bootstrap.sh`](vps-bootstrap.sh) | Apt packages, hostname, dynamic user, validated SSH public keys, optional Homebrew and opt-in password hook |
| [`vps-harden.sh`](vps-harden.sh) | OpenSSH, UFW without reset, Fail2Ban, updates, sysctl and Tailscale installation/join; access policies are managed separately |
| [`vps-tools.sh`](vps-tools.sh) | Optional full AI tool suite (Claude, OpenCode, Crush, Codex, tmuxai, Ollama) |
| [`vps-vibecode-crush.sh`](vps-vibecode-crush.sh) | **Optional standalone Crush setup:** providers, MCP/LSP profiles and slash commands |
| [`vps-deepseek-superagent.sh`](vps-deepseek-superagent.sh) | **Experimental, explicit opt-in:** stage the research prototype source; never run it automatically |
| [`VerifyChecklist.sh`](VerifyChecklist.sh) | Post-install audit. `--quiet` for cron, `--report` to re-print last install tally |
| [`vps-swap.sh`](vps-swap.sh) | RAM-aware swap setup, independent of cloud-init |
| [`firstrun.sh`](firstrun.sh) | Compatibility launcher for the portable one-line installer |
| [`vps-init.sh`](vps-init.sh) | Small provider-neutral installer: saves config, downloads the standalone workers and runs them |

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

### Filesystem layout after a successful run

```
/etc/vps/bootstrap.env             # mode 600, sourced by all scripts
/usr/local/sbin/vps-bootstrap.sh
/usr/local/sbin/vps-harden.sh
/usr/local/sbin/vps-tools.sh
/usr/local/sbin/VerifyChecklist.sh # if you ran the verify
/var/log/vps-bootstrap.log         # cumulative log, still appended for older tools
/var/log/vps-bootstrap/latest.log  # symlink to the current run
/var/log/vps-bootstrap/run-YYYYMMDD-HHMMSS.log
/home/<user>/.vps-shell.sh         # sentinel: aliases, tool init, hook source
/home/<user>/.firstlogin-passwd.sh # one-shot password prompt
/home/<user>/.password_set         # appears once user has set a password
```

---

## 📐 Resolved design decisions

These are points worth being explicit about — non-obvious choices and *why*.

### SSH lockout safety

- **`sshd reload`, not `restart`.** The decision is whether the SSH port is already open, not whether `ssh.service` looks active. A masked `ssh.socket` often leaves sshd listening while the unit reports inactive. If the port is open, the script disables and masks the socket without stopping it, then reloads `ssh.service` when that unit is active, or sends SIGHUP to the sshd pid from `ss -Htlnp sport = :PORT`. It never starts or restarts ssh in that case. `ssh.service` is enabled so the next boot starts sshd with the socket masked. The service is started only when nothing is listening.
- **Do not start ssh over a live port.** `reload-or-restart` is a start when `ssh.service` is inactive. On Ubuntu 24.04 that start fails with `Address already in use` and systemd SIGKILLs the sshd that already holds the port. The script does not do that. If the port is open it only reloads or sends SIGHUP. `restore_ssh_listener` remains a last resort and logs loudly if it runs.
- **sshd drop-in rollback.** Snapshot `99-vps-hardening.conf` to `*.bak` before writing the new one; `sshd -t` validates; on failure restore the backup (or remove ours if there was no prior). A broken drop-in is never left in place.
- **Pre-flight key check before tightening sshd.** Verify *at least one* of `<user>`'s or `root`'s `authorized_keys` is non-empty before disabling password auth. Warn (don't abort) on empty root keys when `PermitRootLogin` is permissive.
- **Privilege-separation runtime dir.** `mkdir -p /run/sshd && chmod 0755 /run/sshd` before `sshd -t`. `/run` is a tmpfs; the directory is normally materialised by `ssh.service`'s `RuntimeDirectory=sshd` at start time, but `sshd -t` runs *before* that, so the script has to create it itself.
- **Defaults block for partial env files.** Every optional `bootstrap.env` var (≈25 of them) gets a `: "${VAR:=default}"` line at the top of `vps-harden.sh`. So `set -u` doesn't trip when an older or hand-edited env file is missing newer vars. Required vars (`VPS_USER`) use `:?` instead — clean error if absent.
- **Ubuntu 24.04 `ssh.socket`:** if something is listening on the SSH port, `systemctl disable ssh.socket` and `systemctl mask ssh.socket` without stopping it, then `systemctl reload ssh.service` when that unit is active, otherwise SIGHUP the sshd pid from `ss -Htlnp 'sport = :PORT'`. Never start or restart ssh while the port is open. `ssh.service` is enabled so the next boot starts sshd normally with the socket masked. Only when nothing is listening does the script start `ssh.service`. If the port is closed afterwards, `restore_ssh_listener` logs an error and tries to bring `ssh.socket` and `ssh.service` back before the script exits.
- **Mirror keys to root:** yes, during bootstrap, as a transitional safety net. Append+dedupe (not overwrite) so re-runs preserve any keys the cloud provider seeded or that you added by hand. The first hardening pass keeps `PermitRootLogin prohibit-password` (no passwords, key-only) and leaves `root` in `AllowUsers`.
- **Root SSH stays until the new user has logged in with a key.** Hardening does not set `PermitRootLogin no` or drop `root` from `AllowUsers` on the first pass, even if `PERMIT_ROOT_LOGIN=no`. `/usr/local/sbin/vps-finalize-lockdown.sh` and `vps-finalize-lockdown.timer` (about once a minute, on containers, pods, and VMs) wait for an sshd-tagged record of that user's key login (`journalctl -t sshd` or `-t sshd-session`, and the same `sshd[pid]:` line in `auth.log`, including ` from `). The script's own status text is not a match. Only then does it set `PermitRootLogin no`, remove `root` from `AllowUsers`, require `sshd -t` to pass, reload ssh, and disable the timer. A failed `sshd -t` restores the previous drop-in and does not reload. Run the same step by hand: `sudo /usr/local/sbin/vps-finalize-lockdown.sh`. Log in once as the new user with your key before closing the root session.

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
- **`~/.local/bin` in user PATH.** `vps-bootstrap.sh` writes an idempotent guard (`case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) export PATH=…;; esac`) into `~/.profile` and `~/.bashrc`. `[ -d "$HOME/.local/bin" ] &&` guard means non-existent dirs don't pollute PATH on a fresh box.

### AI tooling

- **Installer paths:** brew taps where they exist (`opencode`, `crush`); `npm i -g @openai/codex` for Codex (no Linux brew formula); `claude.ai/install.sh` for Claude Code (no Linux cask). Failed installs do not abort the rest of the tools step — each step emits a `[STATUS] warn` line so the operator sees what broke.
- **Claude Code system-wide symlink.** Claude's installer writes to `~/.local/bin/claude` per-user, so root has no PATH access by default. After Claude install, `vps-tools.sh` creates `/usr/local/bin/claude` as a symlink to `<user>/.local/bin/claude`. Both root and the VPS user can now run `claude`; each user gets their own state under their own `$HOME/.config/claude` dir.
- **Custom statusline (CustomConfigs).** `vps-tools.sh` fetches `CustomConfigs/claude-statusline-export.tar.gz` after Claude installs, then runs the bundled `install.sh` **twice — once as root, once as `$VPS_USER` via `sudo -Hu`** — so `~/.claude/settings.json` is configured under both `/root/.claude` and `/home/<user>/.claude`. The temp extraction dir is `chown`'d between runs so the user can read it. Settings merge via `jq` with a timestamped backup. See [CustomConfigs/README.md](CustomConfigs/README.md).

### Install reporting

- **Structured `[STATUS]` install protocol.** Every install attempt emits one line per step: `[STATUS] <ok|warn|fail>|<step>|<detail>`. Per-package brew loops, per-tap install attempts, npm/curl-installers, tailscale up, ollama daemon. Format is human-readable in the log AND `grep|awk`-able for the report. No more silent batch failures like *"some terminal tools failed"*.
- **End-of-install report.** `VerifyChecklist.sh` reads the latest run (`/var/log/vps-bootstrap/latest.log`, or the last `===== vps-bootstrap @ ` segment of the cumulative log) and prints that run's tally plus warnings and failures. Older runs stay on disk and are summarized underneath, so a warning that was fixed on a later run does not stay in the tally.
- **`VerifyChecklist.sh` as a real audit tool.** Counted, color-coded, exit-coded. Each check goes through `ok`/`warn`/`fail` helpers that tally; final summary prints `Result: PASS / PASS with warnings / FAIL` and exits non-zero on any failure (cron- and CI-usable). Validates each `sshd -T` field individually; verifies `tailscale0` interface is up *and* has an IP; spot-checks login-shell PATH resolution for `claude`, `eza`, `bat`, etc. — catches the *"installed but not in PATH"* regression.

---

## 🌍 Per-environment considerations

These are deliberately *not* automated in the scripts above because they require per-deployment policy decisions:

- **Secret injection.** Anything you put in cloud-init `user-data` lands on disk (`/var/lib/cloud/instances/*/user-data.txt`). For real secrets (Anthropic/OpenAI/OpenRouter API keys, long-lived Tailscale keys, registry credentials), use **SOPS + age**, **HashiCorp Vault**, **Doppler**, or **Infisical**. A common pattern: cloud-init installs only a short-lived bootstrap token, then the VPS pulls the rest from your secret store via Tailscale ACLs.
- **AI tool API keys.** `vps-tools.sh` deliberately doesn't write `~/.config/tmuxai/config.yaml`, `~/.config/opencode/config.json`, etc. Drop secrets into `/etc/vps/secrets.env`, mode 0600, and source it from the user's `.profile` so each tool reads `OPENROUTER_API_KEY`, `ANTHROPIC_API_KEY`, etc. from environment.
- **Re-running on long-lived VPSs.** The scripts are idempotent, but for fleets, prefer pinning to a script version (`?ref=v1.3.0` on the GitHub raw URL) and tracking which version is installed (`/etc/vps/version`). For drift detection consider a tiny periodic systemd timer that re-runs the bootstrap and reports a diff.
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
| [README_SampleExperience.md](README_SampleExperience.md) | Walkthrough of every interactive `vps-init.sh` prompt with expected output. Read alongside Quickstart on first install |
| [README_Troubleshooting.md](README_Troubleshooting.md) | Deep-dive failure modes, recovery commands, expected `VerifyChecklist.sh` output |
| [README_VPSscripts.md](README_VPSscripts.md) | Per-script overview of `vps-bootstrap.sh` / `vps-harden.sh` / `vps-tools.sh` and design constraints |
| [README_SingleFileVPSinit.md](README_SingleFileVPSinit.md) | One-line installation and standalone worker usage |
| [README_SSHIDscript.md](README_SSHIDscript.md) | `addnew-sshid-key.sh` / `addupdate-sshid-key.sh` — adding sshid.io keys post-bootstrap |
| [README_FirstLoginPassword.md](README_FirstLoginPassword.md) | SSH-key-only default and optional password prompt |
| [README_VibecodeCrush.md](README_VibecodeCrush.md) | ✨ Optional Crush worker, provider matrix, MCP and LSP profiles |
| [CustomConfigs/README.md](CustomConfigs/README.md) | Claude Code statusline bundle — install script, customization, deps |
| [README_Skillpacks.md](README_Skillpacks.md) | Optional skillpacks, including vendored upstream packs and the read-only post-quantum checklist |
| [docs/SKILLPACK-WORKFLOW.md](docs/SKILLPACK-WORKFLOW.md) | AI skillpack workflow, pack matrix, ceremony ladder, and source modes |
| [docs/PQC-ROADMAP.md](docs/PQC-ROADMAP.md) | How the sanitized PQC setup is productionized later |

---

## 🤝 Contributing

Issues and pull requests welcome at <https://github.com/MahaKoala/VPSsetup>.

**When editing the bootstrap pipeline,** keep the **standalone scripts** (`vps-bootstrap.sh`, `vps-harden.sh`, `vps-tools.sh`) as the source of truth — they are what `cloud-init.yaml` and `firstrun.sh` curl directly. `vps-init.sh` only orchestrates the standalone workers; do not reintroduce embedded worker copies. Run `bash -n *.sh` and the PR validation workflow before merging.

---

<div align="center">

<sub>Built for self-hosted infrastructure. Lockout-safe. Idempotent. Designed to be re-run.</sub>

<br>

<a href="#top">⬆ Back to top</a>

</div>
