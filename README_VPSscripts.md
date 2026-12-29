# VPSsetup scripts and architecture

**Docs:** [Home](README.md) · [Installer](README_SingleFileVPSinit.md) · [Menu](README_InstallerMenu.md) · [Troubleshooting](README_Troubleshooting.md)

**One pipeline, three entry points** for Ubuntu and Debian only. Tested: Ubuntu 20.04, 22.04, 24.04, and 26.04 LTS; Debian 12 and 13. Debian 11 is end of life (its package repositories return 404) and is not supported. Other distributions are refused.

```mermaid
flowchart TD
    INIT[vps-init.sh] --> LIB["lib/*.sh and bootstrap.env"]
    CI[cloud-init.yaml] --> INIT
    FR[firstrun.sh] --> INIT
    LIB --> SWAP[vps-swap.sh]
    SWAP --> BOOT[vps-bootstrap.sh]
    BOOT --> HARD[vps-harden.sh]
    HARD --> OPT[optional workers]
    OPT --> VERIFY[VerifyChecklist.sh]
    HARD --> LOCK[vps-finalize-lockdown.sh]
    LOCK --> VERIFY
```

| Entry point | Purpose |
|---|---|
| [`cloud-init.yaml`](cloud-init.yaml) | Provider cloud user-data, writes `bootstrap.env` then calls the common installer |
| [`vps-init.sh`](vps-init.sh) | One-line interactive/noninteractive installer on any provider with shell/network access |
| [`firstrun.sh`](firstrun.sh) | Thin compatibility launcher for `vps-init.sh` |

Both cloud-init and one-line installation download the **same standalone worker files**, rather than embedding parallel copies of their implementations.

## Independent workers

```bash
sudo /usr/local/sbin/vps-swap.sh
sudo /usr/local/sbin/vps-bootstrap.sh
sudo /usr/local/sbin/vps-harden.sh
sudo /usr/local/sbin/vps-finalize-lockdown.sh   # after the new user's first publickey login
sudo /usr/local/sbin/vps-tools.sh             # full legacy AI suite; optional
sudo /usr/local/sbin/vps-vibecode-crush.sh   # standalone Crush setup; optional
sudo /usr/local/sbin/vps-dashboard.sh        # optional Tailscale status dashboard
sudo /usr/local/sbin/VerifyChecklist.sh
```

| Worker | Responsibility |
|---|---|
| `vps-swap.sh` | 50% of detected RAM by default; bounded, disk-space-aware, preserves existing swap |
| `vps-bootstrap.sh` | Installs base packages, default TUI tools, optional Docker Engine, creates configurable user, fetches and validates keys, optional Homebrew |
| `vps-harden.sh` | Enforces effective OpenSSH configuration (`01-vps-hardening.conf`), keeps root key-login until the new user has logged in, manages project UFW rules without resetting unrelated ones, Fail2Ban, unattended upgrades, sysctl, Tailscale |
| `vps-finalize-lockdown.sh` | After sshd records a key login for the new user, sets `PermitRootLogin no`, drops root from `AllowUsers`, checks `sshd -t`, reloads ssh, writes `/var/lib/vps/root-ssh-locked`, and disables its timer |
| `vps-fail2ban-allowlist-expire.sh` | Expires the temporary operator fail2ban allow-list after `FAIL2BAN_IGNOREIP_UNTIL` |
| `vps-fail2ban-ignore-jump.sh` | `ignorecommand` helper for permanent `FAIL2BAN_IGNORE_HOSTS` |
| `vps-tools.sh` | Optional complete AI/dev suite; use `INSTALL_TOOLS=1` or per-CLI flags |
| `vps-skillpacks.sh` | Optional third-party and vendored skillpacks (`SKILLPACK_*`, `INSTALL_SKILLPACKS`); see [README_Skillpacks.md](README_Skillpacks.md) |
| `vps-icsds.sh` | Optional ICSDS agent context; see [README_ICSDS.md](README_ICSDS.md) |
| `vps-vibecode-crush.sh` | Optional Crush provider profiles, MCP/LSP setup, and slash commands; `INSTALL_VIBECODE_CRUSH=1` |
| `vps-dashboard.sh` | Optional Tailscale status dashboard; `INSTALL_DASHBOARD=1` or `--dashboard`; see [README_Dashboard.md](README_Dashboard.md) |
| `vps-deepseek-superagent.sh` | Optional research source staging only; `STAGE_DEEPSEEK_SUPERAGENT=1`, never runs it |
| `VerifyChecklist.sh` | Validates keys, SSH, password policy, swap, UFW, services, Tailscale, `/opt/vps`, and optional tooling |

Each worker reads the saved `/etc/vps/bootstrap.env`, and **none requires cloud-init**. For use on a completely fresh provider, generate/edit this config and download the necessary worker, or use the one-liner to do it.

## Configuration and defaults

All defaults are defined in [`bootstrap.env`](bootstrap.env). Particularly important:

- `VPS_USER` and `VPS_HOSTNAME` set user and optional explicit FQDN.
- `SSH_ID` defaults to `mahakoala`. `SSH_ID_TYPED_KEYS` defaults to `ED25519 ECDSA RSA` (typed fetches warn on 404). `SSH_GH_USER` is optional. `SSH_AUTHORIZED_KEYS` adds extra keys; bootstrap always also installs the built-in `mahakoala-vps-access` key and validates every line with `ssh-keygen -lf`.
- `FAIL2BAN_IGNOREIP` is a temporary operator allow-list. `FAIL2BAN_IGNOREIP_UNTIL` expires that list after about 90 days. Before that date, harden writes a fail2ban `ignoreip` jail that also keeps localhost. On that date a daily timer or cron job deletes that jail, reloads fail2ban, and removes itself. Override both values for your own operator address. `FAIL2BAN_IGNORE_TAILNET` defaults to `1` and, while `INSTALL_TAILSCALE` is on, writes a separate non-expiring jail for `100.64.0.0/10` and `fd7a:115c:a1e0::/48`. Later `jail.d` files replace `ignoreip`, so each file carries the full union. After the operator date, the Tailscale ranges stay. `FAIL2BAN_IGNORE_TAILNET=0` or `INSTALL_TAILSCALE=0` removes the Tailscale file. `FAIL2BAN_IGNORE_HOSTS` defaults to `jump.mahakoala.net` (space-separated; empty disables) and is also permanent. It is an `ignorecommand`, not an `ignoreip` hostname: the helper ignores an IP only when it is a current A/AAAA record, or the PTR name is one of those hosts and forward-confirms back to that IP.
- `FIRST_LOGIN_PASSWORD_PROMPT=0` means a **new** admin has no preset password and no first-login prompt. Password auth over SSH is disabled separately.
- `SWAP_MODE=auto`, `SWAP_PERCENT=50`, `SWAP_MIN_MB=512`, `SWAP_MAX_MB=4096` and disk reserve control swap on any RAM size.
- `INSTALL_BREW=0`, `INSTALL_TOOLS=0`, `INSTALL_VIBECODE_CRUSH=0`, `INSTALL_DASHBOARD=0`: optional AI tools and the status dashboard are opt-in.
- `INSTALL_OMP=0`, `INSTALL_MINI_SWE_AGENT=0`, `INSTALL_PI=0`, `INSTALL_PI_DURABLE=0`, `INSTALL_PI_ROAM=0`: optional harnesses stay off in every preset. `HARNESS_SOURCE=upstream` tries the official provider, then the MahaKoala fork, then the snapshot. For `mini-swe-agent` the snapshot is the vendored tree. For `omp` and `pi` the snapshot is pinned metadata plus a checksum-verified release. `PI_ROAM_MODE=manual` writes a localhost user unit on `127.0.0.1:8799` and leaves it stopped. `PI_ROAM_MODE=auto` enables and starts that unit.
- `INSTALL_TUI_TOOLS=1`: `bmon`, `iftop`, `vnstat`, `bottom` (`btm`), `gping`, and `lsd` install by default. Set `INSTALL_TUI_TOOLS=0` or pass `--no-tui-tools` to skip them. `vnstat`/`vnstatd` is enabled only when systemd is pid 1.
- `INSTALL_DOCKER=0`: official Docker Engine stays off. `INSTALL_DOCKER=1` or `--docker` installs `docker-ce`, `docker-ce-cli`, `containerd.io`, `docker-buildx-plugin`, and `docker-compose-plugin` from `https://download.docker.com/linux/{ubuntu,debian}` for Ubuntu 22.04/24.04/26.04 and Debian 12/13 (`amd64`/`arm64`). `--no-docker` turns it off. Coolify and Dokploy connect over SSH. Ports 2375 and 2376 are never opened. Set `ALLOW_HTTP_HTTPS=1` when public web traffic needs ports 80 and 443.
- `CRUSH_MCP_PROFILE=core` and `CRUSH_LSP_PROFILE=web,python`: configure lightweight Crush MCP/LSP profiles only when the Crush worker is explicitly called.
- `STAGE_DEEPSEEK_SUPERAGENT=0`: experimental research source is neither installed nor run by default.
- `PUBLIC_SSH_ALLOWED=1` preserves public SSH during initial setup. To close it after verifying a **new** SSH session over Tailscale, also set `TAILNET_SSH_VERIFIED=1`.
- `VPS_SETUP_REF` selects the revision to download; prefer a known release/tag/SHA for production.
- `TAILSCALE_AUTHKEY` may be blank; joining the tailnet and authorizing Tailscale SSH are separate operations.

## Key design constraints

1. **No lockout:** Register a recovery public key in the cloud provider, keep the root console open, and verify a second working user SSH connection before disabling public SSH. `vps-harden.sh` validates its OpenSSH effective settings with `sshd -T` before reloading.
2. **No blind UFW reset:** Re-runs preserve application-specific allow/deny rules. Project public SSH rules are managed according to the config; the tailnet-only transition is explicitly gated.
3. **No duplicate embedded workers:** Changes to SSH, swap or hardening belong in their respective worker files, not copy-pasted into cloud-init or the main installer.
4. **Script reruns:** Workers are designed to preserve existing authorized keys, swap and configuration. They can reapply managed settings; test before production.
5. **Secrets:** Cloud-init user-data is persisted in `/var/lib/cloud`. Do not commit or paste persistent auth keys, private keys, API tokens, or registry credentials.
6. **Tailscale permissions:** [`tailscale.json`](tailscale.json) is an *example*. It requires a `tag:vps` device and network TCP/22 grant plus SSH authorization. It must be applied in the Tailscale admin console separately.

`/opt/vps` is mode `755` so the admin user can run Node and ECC from that prefix. `vps-init.sh` sets `umask 077` for secrets; helpers reopen `/opt/vps` and the shared `/usr/local/{lib,share}/vpssetup` trees because Ubuntu 26.04 uutils `install -d` otherwise leaves parents mode `700`. Per-run logs live in `/var/log/vps-bootstrap/run-*.log` with `latest.log` pointing at the current run. `vps-init.sh --report`, `--list-runs`, and `--log` forward to `VerifyChecklist.sh`.

## Related guides

- [Home](README.md)
- [One-line installer](README_SingleFileVPSinit.md)
- [Installer menu](README_InstallerMenu.md)
- [Skillpacks](README_Skillpacks.md)
- [ICSDS](README_ICSDS.md)
- [Modular Crush providers and profiles](README_VibecodeCrush.md)
- [Hetzner setup and recovery](docs/HETZNER.md)
- [SSHID helper scripts](README_SSHIDscript.md)
- [Password policy](README_FirstLoginPassword.md)
- [Troubleshooting](README_Troubleshooting.md)

---

**Docs:** [Home](README.md) · [Installer](README_SingleFileVPSinit.md) · [Menu](README_InstallerMenu.md) · [Skillpacks](README_Skillpacks.md) · [Troubleshooting](README_Troubleshooting.md)
