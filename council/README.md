# Council layer for VPSsetup (branch `council/vps-setup`)

This branch adds a `council/` folder for the Aetherian Council and the MahaKoala group's client enclaves.
**No original file is changed**: `git diff main -- . ':!council' ':!tests/check_council.py' ':!.github/workflows/council-validate.yml'` is empty.
The original workers do the OS layer; this folder adds the application layer and the group's Tailscale policies.

## Can the original scripts be used? Verdict per script

| Original | Use for Council? | Why |
| --- | --- | --- |
| `vps-init.sh`, `cloud-init.yaml` flow | **Yes, pinned** | Idempotent, lockout-safe, downloads the shared workers. Council pins `VPS_SETUP_REF` to a reviewed SHA instead of `main` |
| `vps-swap.sh` | **Yes** | RAM-aware swap is right for CLI agent bursts |
| `vps-bootstrap.sh` | **Yes** (Docker and Homebrew off) | User, hostname, SSH keys from sshid.io. Its Docker option installs `docker.io` and adds the admin user to the `docker` group, which is root-equivalent; Council installs Docker CE with userns-remap instead |
| `vps-harden.sh` | **Yes** | SSH lockdown, UFW deny-incoming, fail2ban, unattended upgrades, sysctl, Tailscale join with tagged key and Tailscale SSH. Its `TAILNET_SSH_VERIFIED` / `PUBLIC_SSH_ALLOWED` guard is reused by `council-lockdown.sh` |
| `VerifyChecklist.sh` | **Yes** | Run after every build |
| `addnew-sshid-key.sh`, `addupdate-sshid-key.sh` | Yes, for humans | Not used for agents |
| `vps-tools.sh` | **No** | Installs every CLI under the one admin user via Homebrew and `curl | bash`. Council needs one Linux user per subscription plan, nothing from unpinned installers, and no ollama on cloud boxes |
| `vps-vibecode-crush.sh`, `vps-deepseek-superagent.sh` | **No** | Personal dev tooling, out of scope |
| `tailscale.json` | **Replaced** for Council | One `tag:vps` for everything; Council needs per-company, per-role tags and three tailnets (`council/tailscale/`) |

## What this folder adds

| Path | What |
| --- | --- |
| `roles/common.env` + `roles/<role>.env` | Settings for the original `bootstrap.env` plus `COUNCIL_ROLE` |
| `cloud-init/council-node.yaml` | One cloud-init for every Council or enclave server (Hetzner, Vultr, DigitalOcean) |
| `council-stack.sh` | Docker CE (signed repo, userns-remap, log limits), Bitwarden Secrets Manager CLI (`bws`, pinned + checksum), Node 22, one Linux user per plan (`h-claude`, `h-codex`, `h-kimi`, `h-glm`, `h-minimax`, `h-agy`, `h-grok`), seat folders, compose files, Paperclip unit, nightly backups |
| `council-lockdown.sh` | Removes public SSH using the original guard, after Tailscale SSH is proven |
| `compose/` | `data.yml` (Postgres, Redis, LiteLLM, all bound to 127.0.0.1), `ops.yml` (Uptime Kuma), `hermes.yml` (one locked-down container per API seat) |
| `systemd/` | Paperclip service (version pinned, ≥ 2026.416.0), backup service + timer |
| `bin/render-seat-files.py` | Renders each seat's SOUL.md + CLAUDE.md / AGENTS.md from the Notion SOUL export and the roster |
| `bin/council-backup.sh` | `pg_dumpall` + restic, 14 daily / 8 weekly / 12 monthly |
| `tailscale/*.hujson` | Policies for the three tailnets: group, Sparkle Tax, AnchorGarden |

## Build a server (any provider)

1. In the provider console create Ubuntu 24.04, add your SSH key, attach a firewall that allows **only TCP 22 from your current IP**, and paste `cloud-init/council-node.yaml` (edit the REPLACE lines) as user data.
2. Wait for `/var/log/council-firstboot.log` to finish. SSH in as `maha`.
3. Join Tailscale with a **single-use, pre-approved, tagged** key: `sudo tailscale up --auth-key=tskey-... --ssh --accept-dns=true`.
4. Open a second terminal: `ssh maha@<server>` over the tailnet. Then `sudo council-lockdown.sh`, and delete the provider firewall's SSH rule.
5. Put the server's Bitwarden machine-account token in `/etc/council/bws.token` (0600), run `council/bin/council-secrets.sh <project-id> /srv/council/compose/.env`, then start what the role needs (`docker compose -f /srv/council/compose/data.yml up -d`, `systemctl enable --now paperclip`).
6. Run `sudo /usr/local/sbin/VerifyChecklist.sh`.

Manual installs flagged by the script (no stable package found): Kimi Code CLI (`h-kimi`) and the Antigravity CLI `agy` (`h-agy`, sign in inside agy only; use it as a subagent from Hermes, never as a model proxy, per Antigravity terms section 6).

Everything marked VERIFY (image tags, Paperclip start command, Hermes image and env names, ports) must be checked against the installed versions before production.

## Secrets: Bitwarden Secrets Manager (replaces 1Password, 1 Dec 2026)
- One Bitwarden **organization per tailnet**: MahaKoala Group, Sparkle Tax, AnchorGarden. Never share a project across them.
- Secrets Manager Free (2 users, 3 projects, 3 machine accounts) covers each org for the pilot. The Group org moves to Teams (20 machine accounts) at Phase 3 when it has 5 servers.
- One machine account per server, read-only on that server's project. Rotate its access token every 90 days and when anyone leaves.
- Put the token on the server by hand over Tailscale SSH into `/etc/council/bws.token` (0600). It is never in cloud-init user data, git, or shell history.
