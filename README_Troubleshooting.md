# Troubleshooting

**Docs:** [Home](README.md) · [Installer](README_SingleFileVPSinit.md) · [Sample run](README_SampleExperience.md) · [Scripts](README_VPSscripts.md) · [Skillpacks](README_Skillpacks.md) · [Skillpack workflow](docs/SKILLPACK-WORKFLOW.md)

A symptom-first guide to recovering from common VPS-setup failures. Each entry is **what you see → why it happens → how to fix**.

```mermaid
flowchart TD
    A[Install or login failed] --> B{Can you still SSH as root?}
    B -->|yes| C[Keep that session open]
    C --> D[VerifyChecklist.sh --report]
    D --> E[Fix the failing worker and re-run it]
    B -->|no| F[Provider console or rescue]
    F --> G[Restore SSH drop-in or authorized_keys]
    G --> C
```

For what a *successful* run looks like (so you can recognise when something has actually gone wrong vs. is normal output), see [README_SampleExperience.md](README_SampleExperience.md).

## Quick lookup — symptom → section

| Symptom | Section |
|---|---|
| `systemd[1]: Caught <ABRT>` / `Freezing execution` (broadcast message) | [§1 catastrophic systemd freeze](#systemd1-caught-abrt--freezing-execution-the-box-is-dead) — power-cycle required |
| Connection refused / can't SSH back in after harden | [§1 SSH lockout](#1-ssh-lockout--cant-get-back-in) |
| `Address already in use` from `ssh.service` | [§1 orphan listener](#sshservice-failed-to-start-with-address-already-in-use-on-port-22) |
| `Missing privilege separation directory: /run/sshd` | [§1 missing privsep dir](#missing-privilege-separation-directory-runsshd) |
| `WARN: SSH'd in as '<x>' but new AllowUsers will be: <y>` | [§1 AllowUsers warning](#warn-sshd-in-as-x-but-new-allowusers-will-be-y) |
| `ufw is installed but not active` | [§2 UFW](#2-firewall-ufw) |
| `'tailscale up' failed` with tag/key error | [§3 Tailscale](#3-tailscale) |
| `Error: The current working directory must be readable to <user>` | [§4 brew CWD](#error-the-current-working-directory-must-be-readable-to-user-to-run-brew) |
| `WARN: failed bun` | [§4 bun install](#warn-failed-bun) |
| `claude: command not found` from root | [§5 AI tools](#claude-command-not-found-from-root-but-claude-installed-for-user) |
| `tmuxai: No AI configuration found` from root | [§5 tmuxai per-user config](#tmuxai-no-ai-configuration-found-from-root) |
| `tmuxai: insufficient_quota` (OpenAI) | [§5 OpenAI billing](#tmuxai-insufficient_quota-openai-models) |
| `tmuxai: Missing Authentication header` (Anthropic 401) | [§5 Anthropic-direct workaround](#tmuxai-missing-authentication-header-anthropic-models-401-error) |
| `tmuxai: <model> is not a valid model ID` | [§5 fix model slug](#tmuxai-model-is-not-a-valid-model-id-400-error) |
| `<var>: unbound variable` | [§6 partial env file](#var-unbound-variable-eg-disable_ipv6_ssh) |
| `bash: -c: line 1: syntax error near unexpected token 'then'` | [§6 heredoc/argv](#bash--c-line-1-syntax-error-near-unexpected-token-then) |
| `bash: /dev/fd/63: No such file or directory` | [§6 sudo+process-sub race](#bash-devfd63-no-such-file-or-directory--curl-23-failure-writing-output) |
| `sudo: /usr/local/sbin/vps-init.sh: command not found` | [§6 missing installed installer](#sudo-usrlocalsbinvps-initsh-command-not-found) |
| Verify shows ✗ for sshd-T or UFW | [§7 reading verify output](#7-reading-verifychecklistsh-output) |
| `Landlock ABI 10 or later is required to deny all network access` or checklist `UDP network deny needs ABI 10+` | [§7 Landlock ABI warning](#landlock-abi-warning) |
| Enabled skillpack missing from the harness | [Skillpacks Troubleshooting](#skillpacks-troubleshooting) |
| Upstream skillpack fetch failed | [Skillpacks Troubleshooting](#skillpacks-troubleshooting) |
| Root SSH stopped after first admin key login | [Root SSH finalize lockdown](#root-ssh-finalize-lockdown-permitrootlogin-no) |
| `$VPS_USER` cannot read `/opt/vps` or ECC/Node fails | [`/opt/vps` permissions / umask](#optvps-mode-700--admin-user-cannot-traverse-node-or-ecc) |
| Truly stuck — nothing on this list works | [§8 recovery / nuclear options](#8-recovery-scripts) and [rebuild from cloud panel](#last-resort-rebuild-the-vps) |

If you're not sure where to start, run the audit first — the script's output points at the broken section directly:

```bash
# Read the install report from your last run:
sudo bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/VPSsetup/main/VerifyChecklist.sh) --report

# Full audit (cron-friendly: exits 1 on any failure):
sudo bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/VPSsetup/main/VerifyChecklist.sh)
```

---

## 1. SSH lockout / can't get back in

**This is the highest-priority section.** If you're SSH'd in *right now* and a harden run failed, **don't log out** until you've verified you can open a *new* SSH session.

### `ssh.service failed to start` with `Address already in use` on port 22

You'll see something like:

```
sshd[…]: error: Bind to port 22 on 0.0.0.0 failed: Address already in use.
sshd[…]: fatal: Cannot bind any address.
ssh.service: Found left-over process 862 (sshd) in control group while starting unit.
```

**Cause:** Ubuntu's `ssh.service` defaults to `KillMode=process` — a failed start leaves the master listener `sshd` alive but unparented in the unit's cgroup, blocking the next start because the port is still bound.

**Fix in current scripts:** `vps-harden.sh` writes a systemd override (`/etc/systemd/system/ssh.service.d/00-vps-killmode.conf`) that switches to `KillMode=mixed`. If the SSH port is already open it does not start or restart `ssh.service`, even when that unit looks inactive after the socket is masked. It disables and masks `ssh.socket` without stopping it, then reloads the unit or sends SIGHUP to the listening sshd.

> ⚠️ **Do NOT** use raw `kill -KILL` against sshd PIDs that systemd is tracking — earlier versions of this script tried that, and on at least one Hetzner Ubuntu 24.04 image it triggered PID-1 systemd to abort and freeze the entire box (recovery required power-cycle from cloud panel). The current scripts avoid this; if you're recovering manually, prefer the systemd-native commands below.

**Manual recovery (systemd-native, safe):**

```bash
# Apply the KillMode override if you don't have it yet
sudo mkdir -p /etc/systemd/system/ssh.service.d
sudo tee /etc/systemd/system/ssh.service.d/00-vps-killmode.conf <<'EOF'
[Service]
KillMode=mixed
TimeoutStopSec=15
EOF
sudo systemctl daemon-reload

# Now systemctl stop will properly clean the cgroup
sudo systemctl reset-failed ssh.service
sudo systemctl stop ssh.service
sleep 2
sudo systemctl start ssh.service
sudo systemctl is-active ssh.service     # → active
sudo ss -tlnp | grep ':22'                # → new sshd listener
```

**If `systemctl stop` doesn't free the port** (rare, indicates the listener is outside systemd's tracking entirely):

```bash
sudo pkill -KILL -f 'sshd: /usr/sbin/sshd -D \[listener\]'
sudo systemctl reset-failed ssh.service
sudo systemctl start ssh.service
```

`pkill -f 'sshd: … \[listener\]'` only matches the master listener (per-connection sshds have args like `sshd: maha [priv]` and don't have the `[listener]` marker), so it won't kill your live SSH session — but DO open a second SSH window first to verify, since this still bypasses systemd.

### `systemd[1]: Caught <ABRT>` / `Freezing execution` (the box is dead)

If you ever see broadcast messages like:

```
Broadcast message from systemd-journald@<host>:
systemd[1]: Caught <ABRT>, from our own process.
systemd[1]: Caught <ABRT>, dumped core as pid <N>.
systemd[1]: Freezing execution.
```

…**PID 1 has crashed.** The init system is gone. Nothing inside the VPS can recover from this — services can't start, SSH can't bind, console (KVM web) may be the last thing that works because it bypasses systemd.

**Recovery: power-cycle from the cloud panel.**

For Hetzner Cloud:
1. [console.hetzner.cloud](https://console.hetzner.cloud) → select VPS → **Power** → **Power off** (force) → **Power on**, OR **Reset** for a hard reset
2. After reboot: if you'd previously masked `ssh.socket`, SSH won't be listening. Use the cloud panel's web **Console** (KVM/VNC) to log in as `root` (use the saved password or "Reset root password" in the panel), then:

   ```bash
   systemctl unmask ssh.socket
   systemctl enable --now ssh.socket
   ss -tlnp | grep ':22'    # confirm sshd listening via socket activation
   ```

3. Now SSH back from your laptop, then re-run the latest `vps-harden.sh` — the new version uses systemd-native cleanup and won't trigger this again.

### `Missing privilege separation directory: /run/sshd`

**Cause:** `/run` is a tmpfs; `/run/sshd` is normally created by `ssh.service`'s `RuntimeDirectory=sshd` at start time. But `sshd -t` runs *before* the service starts, so the dir isn't there yet.

**Fix:**
```bash
sudo mkdir -p /run/sshd
sudo chmod 0755 /run/sshd
sudo sshd -t                # should now complete silently
```

The current scripts run `mkdir -p /run/sshd` before `sshd -t` automatically.

### `ssh.service` won't start after `systemctl mask ssh.socket`

If the harden run masked `ssh.socket` and the original socket-activated `sshd` was still serving connections:

```bash
# Show what's currently in the ssh.service cgroup
sudo systemctl status ssh.service

# Kill any orphan listener (see above), reset, restart
sudo systemctl reset-failed ssh.service
sudo systemctl unmask ssh.socket    # only if you need to revert
sudo systemctl mask ssh.socket      # mask again after fix (recommended)
sudo systemctl start ssh.service
```

Mask is preferred over plain `disable` because apt operations can re-enable a disabled unit; mask makes it a `/dev/null` symlink that survives.

### `WARN: SSH'd in as '<x>' but new AllowUsers will be: <y>`

The harden script printed this and continued. **Don't log out.** The new SSH config will reject your username on next login.

**Fix:** before logging out, open a *new* SSH window as one of the listed users (`<user>` or `root`):

```bash
ssh maha@<server-ip>      # or root, if PermitRootLogin allows
```

If that succeeds, you can close the original session safely. If not, the new config never reloaded and you can edit `/etc/vps/bootstrap.env` to add your user to the allowed list, then re-run harden.

### `ERROR: refusing to disable password auth — neither <user> nor /root/.ssh/authorized_keys has any keys`

Pre-flight check tripping. Either no SSH key sources resolved during bootstrap, or the keys never got written.

**Fix:** add at least one key to either path before re-running harden:

```bash
# Option A: re-run bootstrap with key sources
sudo SSH_ID=mahakoala SSH_GH_USER=mahakoala /usr/local/sbin/vps-bootstrap.sh

# Option B: paste a key directly
echo 'ssh-ed25519 AAAAC3… your@laptop' | sudo tee -a /root/.ssh/authorized_keys
sudo chmod 600 /root/.ssh/authorized_keys
```

Then re-run `vps-harden.sh`.

### `WARN: PermitRootLogin=… but /root/.ssh/authorized_keys is empty`

sshd allows root key-login but no key is installed for root.

**Fix:** mirror your laptop's key into root's `authorized_keys` (the bootstrap script does this from `<user>`'s keys, but only if `<user>` has any).

```bash
# Mirror from <user> to root (matches what bootstrap does)
sudo cat /home/maha/.ssh/authorized_keys >> /root/.ssh/authorized_keys
sudo chmod 600 /root/.ssh/authorized_keys
sudo sort -u -o /root/.ssh/authorized_keys /root/.ssh/authorized_keys
```

---

## 2. Firewall (UFW)

### `ufw is installed but not active`

The most common cause: a previous harden run aborted at §2 (SSH hardening) before reaching §3 (UFW). UFW config never ran.

**Fix:** finish whatever blocked §2, then re-run:

```bash
sudo /usr/local/sbin/vps-harden.sh
```

It's idempotent; no-op for steps that already completed.

### `ERROR: PUBLIC_SSH_ALLOWED=0 but Tailscale is not connected. Refusing to enable UFW`

The lockout-prevention guard is doing its job. You set `PUBLIC_SSH_ALLOWED=0` (intending tailnet-only SSH) but Tailscale isn't up, so enabling UFW would lock you out.

**Fix:** revert to public SSH, finish Tailscale, *then* lock down:

```bash
# 1. Allow public SSH again (default state)
sudo sed -i 's/^PUBLIC_SSH_ALLOWED=.*/PUBLIC_SSH_ALLOWED="1"/' /etc/vps/bootstrap.env
sudo /usr/local/sbin/vps-harden.sh
# 2. Verify Tailscale works (in a new terminal):
tailscale status
ssh maha@<tailscale-hostname>
# 3. Now lock down:
sudo sed -i 's/^PUBLIC_SSH_ALLOWED=.*/PUBLIC_SSH_ALLOWED="0"/' /etc/vps/bootstrap.env
sudo /usr/local/sbin/vps-harden.sh
```

### `WARN: tailnet SSH rule not visible in 'ufw status'`

`tailscaled` didn't bring up `tailscale0`, or it's up but the rule didn't apply.

**Fix:**
```bash
sudo journalctl -u tailscaled --no-pager -n 30
sudo tailscale status        # check the daemon's view
sudo ip -brief addr show tailscale0    # interface should have an IP
```

If the interface is missing, run `sudo tailscale up --auth-key=<key>` to re-establish.

### Confirming port 22 is allowed

After a successful harden run with default config:

```bash
sudo ufw status verbose | grep -E '(Status|22/tcp|tailscale)'
# Status: active
# 22/tcp                     ALLOW IN    Anywhere
# 22/tcp (v6)                ALLOW IN    Anywhere (v6)
# Anywhere on tailscale0     ALLOW IN    Anywhere
# 41641/udp                  ALLOW IN    Anywhere
```

---

## 3. Tailscale

### `'tailscale up' failed (exit N)` with `requested tags … are invalid or not permitted`

**Cause:** A tag in `TAILSCALE_TAGS` (or `--advertise-tags`) isn't declared in `tagOwners` in your Tailscale ACL (`tailscale.json`), OR isn't within the auth-key's allowed tag set.

**Fix:** the safe path is to **not** override tags — let the auth-key's own tags speak for themselves:

```bash
# Clear the override (default: empty = use key's tags)
sudo sed -i 's/^TAILSCALE_TAGS=.*/TAILSCALE_TAGS=""/' /etc/vps/bootstrap.env
sudo /usr/local/sbin/vps-harden.sh
```

If you genuinely need to override, add the tag to `tagOwners` in your Tailscale admin's Access Controls and re-publish the policy first.

### `'tailscale up' failed` with `auth key … exhausted` / `expired`

Auth key is single-use and already consumed, or past its TTL.

**Fix:** generate a new ephemeral, tagged auth key at [login.tailscale.com/admin/settings/keys](https://login.tailscale.com/admin/settings/keys) and update `bootstrap.env`:

```bash
# Edit the env file (mode 600, must be root)
sudo sed -i "s|^TAILSCALE_AUTHKEY=.*|TAILSCALE_AUTHKEY=\"tskey-auth-NEWKEY\"|" /etc/vps/bootstrap.env
sudo /usr/local/sbin/vps-harden.sh
```

The wizard and harden script both accept either the bare key OR the full `curl … && sudo tailscale up --auth-key=…` one-liner — paste whichever the admin web shows you and the `--auth-key=` portion is extracted automatically.

### Tailscale joined but `tailscale ssh` rejects `<user>`

Your `tailscale.json` SSH ACL `users` list doesn't include `<user>`.

**Fix:** edit `tailscale.json` in the Tailscale admin (Access Controls), add `<user>` to the `users` array, save:

```json
"ssh": [
  {
    "action": "accept",
    "src":    ["autogroup:admin"],
    "dst":    ["tag:vps"],
    "users":  ["root", "maha"]   // add your user here
  }
]
```

No VPS-side action needed; the change applies on the next connection attempt.

### `tailscale up` itself succeeds but the script reports failure

Capture stderr to see the real reason:

```bash
sudo tailscale up --auth-key="$TAILSCALE_AUTHKEY" --hostname="$(hostname)" --accept-dns=false 2>&1 | tee /tmp/ts-up.log
```

Common causes the script's failure-message lists:
- key expired / single-use
- tag not in tagOwners
- key tag set ≠ requested tag set
- controlplane unreachable (firewall blocks `*.tailscale.com:443`)
- existing state conflict — try `sudo tailscale logout` then re-run

---

## 4. Homebrew & brew packages

### `Error: The current working directory must be readable to <user> to run brew`

**Cause:** A sub-shell ran as the user from `/root` (which the user can't read). Brew refuses to start when CWD is unreadable.

**Fix:** the current scripts always `cd "$HOME"` first inside every `sudo -Hu user` block, including the persistent `eval "$(brew shellenv bash)"` line in `~/.bashrc` and `~/.profile`. If you're hitting this, you're running an old copy — re-pull `vps-bootstrap.sh` and re-run.

Quick manual fix to the dotfiles:
```bash
# Replace the bad line with the cd-protected version
sudo -u maha sed -i -E '/^eval "\$\(\/home\/linuxbrew\/\.linuxbrew\/bin\/brew shellenv( bash)?\)"$/d' \
    /home/maha/.bashrc /home/maha/.profile
echo 'eval "$(cd "$HOME" 2>/dev/null && /home/linuxbrew/.linuxbrew/bin/brew shellenv bash)"' \
    | sudo -u maha tee -a /home/maha/.bashrc /home/maha/.profile
```

### `WARN: failed bun`

**Cause:** `bun` isn't in homebrew-core under that bare name. The default `BREW_PACKAGES` now uses `oven-sh/bun/bun` (the official tap form).

**Fix:** edit `BREW_PACKAGES` in `/etc/vps/bootstrap.env` to replace `bun` with `oven-sh/bun/bun`, then re-run bootstrap:

```bash
sudo sed -i 's| bun | oven-sh/bun/bun |g' /etc/vps/bootstrap.env
sudo /usr/local/sbin/vps-bootstrap.sh
```

Or install just bun manually:

```bash
sudo -Hu maha bash -lc 'cd "$HOME" && eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv bash)" && brew install oven-sh/bun/bun && bun --version'
```

### `WARN: <pkg> install failed` for any other formula

The `[STATUS] warn` line tells you exactly which package. Re-attempt manually for diagnostics:

```bash
sudo -Hu maha bash -lc 'cd "$HOME" && brew install <pkg>'
```

If brew complains about post-install steps (e.g. `libthai`), those are usually warnings — the formula was actually installed; brew just couldn't run a non-essential post-install hook. Verify with `brew list --formula <pkg>`.

---

## 5. AI tools (Claude / opencode / codex / tmuxai / ollama)

### `claude: command not found` from root (but Claude installed for `<user>`)

**Cause:** Claude Code's installer drops the binary in `~/.local/bin/claude` — only on `<user>`'s PATH, not root's.

**Fix:** the current `vps-tools.sh` creates `/usr/local/bin/claude` as a symlink during install. If missing on an older install:

```bash
sudo ln -sf /home/maha/.local/bin/claude /usr/local/bin/claude
which claude && claude --version
```

Each user gets their own state under `$HOME/.config/claude` regardless of which symlink they invoked.

### `tmuxai: command not found`

The tmuxai installer puts itself in `/usr/local/bin/tmuxai` (with sudo prompt). If missing, re-run the installer:

```bash
sudo -Hu maha bash -c 'cd ~ && curl -fsSL https://get.tmuxai.dev | bash'
which tmuxai
```

### `codex: command not found`

`codex` is installed as a global npm package using Linuxbrew node, so it lands in `/home/linuxbrew/.linuxbrew/bin/codex` (already on every user's PATH via `/etc/profile.d/homebrew.sh`).

If missing:

```bash
sudo -Hu maha bash -lc 'cd "$HOME" && eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv bash)" && npm i -g @openai/codex && codex --version'
```

### `opencode` / `crush: command not found`

Both are brew taps. Re-install:

```bash
sudo -Hu maha bash -lc '
cd "$HOME"
eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv bash)"
brew install sst/tap/opencode charmbracelet/tap/crush
'
```

### tmuxai: `No AI configuration found` from root

**Cause:** tmuxai reads `$HOME/.config/tmuxai/config.yaml`. The wizard writes that for `<user>` (e.g. `/home/maha/.config/tmuxai/config.yaml`); root has no equivalent until `vps-tools.sh` runs to mirror it to `/root/.config/tmuxai/config.yaml`.

**Fix:** either run as `<user>` (recommended) or create root's config from the user's:

```bash
sudo install -d -m 0700 /root/.config/tmuxai
sudo install -m 0600 /home/maha/.config/tmuxai/config.yaml /root/.config/tmuxai/config.yaml
tmuxai     # now works as root
```

Current `vps-tools.sh` does this mirroring automatically; if you're hitting it on an old install, re-run the script.

### tmuxai: `insufficient_quota` (OpenAI models)

**Cause:** Your OpenAI account has no billing credits. OpenAI's API requires top-up before any non-trial usage; the API key alone is not enough.

**Fix:** Add credits at [platform.openai.com/account/billing](https://platform.openai.com/account/billing). Minimum top-up is usually $5. Then retry — no config changes needed.

**Workaround if you don't want to top up OpenAI:** switch to an OpenRouter equivalent that fronts OpenAI's models with one billing account:

```
TmuxAI » /model openrouter-fast
```

OpenRouter has a $5 minimum top-up too, but one OpenRouter key gets you OpenAI + Anthropic + Google + DeepSeek + Llama, etc.

### tmuxai: `Missing Authentication header` (Anthropic models, 401 error)

**Cause:** tmuxai's direct-Anthropic provider doesn't always set the `x-api-key` header that Anthropic's API requires. This is a tmuxai-side bug that varies across versions.

**Fix:** Switch to the equivalent OpenRouter preset — OpenRouter routes to the same Claude models and works reliably with tmuxai:

```
TmuxAI » /model openrouter-best   # was: anthropic-best
TmuxAI » /model openrouter-fast   # was: anthropic-fast
```

Same Claude Opus 4.7 / Sonnet 4.6 / Haiku 4.5, just routed via OpenRouter using your OpenRouter key.

If you want to fix the direct path properly: edit `~/.config/tmuxai/config.yaml`, find the `anthropic-*` entries, and check whether tmuxai's release notes mention a config-key change (some versions want `auth_token` instead of `api_key` for non-OpenAI providers).

### tmuxai: `<model> is not a valid model ID` (400 error)

**Cause:** The model slug doesn't exist on the provider. Common with OpenRouter where slugs change as new versions ship; older configs reference deprecated names like `deepseek/deepseek-chat-v3.5`.

**Fix:** Check the current model list at [openrouter.ai/models](https://openrouter.ai/models) and update the slug. Known-good cheap options:

```yaml
  openrouter-cheap:
    provider: "openrouter"
    model: "google/gemini-2.5-flash-lite"   # very cheap, very fast
    # alternatives: google/gemini-2.5-flash, mistralai/mistral-small-3.2-24b-instruct,
    #               meta-llama/llama-3.3-70b-instruct
```

Edit `~/.config/tmuxai/config.yaml` (the `models.openrouter-cheap.model` field), save, restart tmuxai.

### tmuxai: `/model <name>` switching, useful commands

```
/model                      # list available models with current marked
/model openrouter-best      # switch to a specific preset
/help                       # full command list
/exit                       # quit
```

The presets `vps-tools.sh` writes are: `openrouter-{best,fast,cheap}`, `openai-{best,fast,cheap}`, `anthropic-{best,fast,cheap}` (whichever providers' keys you supplied), plus `local-ollama` always. Test each one to confirm it works:

```bash
# As maha (recommended) or root:
tmuxai
TmuxAI » /model openrouter-fast
TmuxAI » hi                       # confirm response
TmuxAI » /model openrouter-best
TmuxAI » hi
TmuxAI » /model openai-fast       # only if you topped up OpenAI
TmuxAI » /exit
```

A working preset means: provider auth is correct, model slug exists, and your account has credit. A failing one usually points at one of those three.

### Ollama service not active

```bash
sudo systemctl status ollama
sudo journalctl -u ollama --no-pager -n 30
sudo systemctl restart ollama
```

If the daemon installer never ran successfully:

```bash
sudo curl -fsSL https://ollama.com/install.sh | sh
sudo systemctl enable --now ollama
```

---

## 6. Script execution

### `bash: -c: line 1: syntax error near unexpected token 'then'`

**Cause:** Old `bash -lc "$multi-line"` form collapsed newlines through argv on some sudo/kernel combos, fusing `if … then` onto one line.

**Fix:** the current `vps-tools.sh` uses `bash -l -s` heredoc-via-stdin which is immune. Re-pull the latest.

### `/etc/vps/bootstrap.env: Permission denied`

**Cause:** You ran `vps-tools.sh` (or another root-only script) as a regular user. The env file is mode 600 and aborts the script before the friendly "must run as root" error.

**Fix:** prefix with `sudo`:

```bash
sudo bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/VPSsetup/main/vps-tools.sh)
```

### `<var>: unbound variable` (e.g. `DISABLE_IPV6_SSH`)

**Cause:** Older `/etc/vps/bootstrap.env` is missing a var that the latest harden script references. With `set -u`, that aborts.

**Fix:** the current `vps-harden.sh` has a defaults block that backstops every optional var. Re-pull it. Or add the missing var to your env file:

```bash
echo 'DISABLE_IPV6_SSH="0"' | sudo tee -a /etc/vps/bootstrap.env
```

### `bash: /dev/fd/63: No such file or directory` / `curl: (23) Failure writing output`

**Cause:** Race between `sudo` and process substitution closing the FD too early. Particularly affects `sudo bash <(curl …)`.

**Fix:** use one of these forms instead:

```bash
# Option 1: pipe through sudo
curl -fsSL <url> | sudo bash

# Option 2: become root first, then process-sub works
sudo -i
bash <(curl -fsSL <url>)
```

### `sudo: /usr/local/sbin/vps-init.sh: command not found`

**Cause:** Older installers downloaded the worker scripts into `/usr/local/sbin` and left `vps-init.sh` itself uninstalled. A one-line `bash <(curl …)` run has no file on disk to copy, so the README report commands fail even though `VerifyChecklist.sh` is present.

**Workaround on an older install:**

```bash
sudo /usr/local/sbin/VerifyChecklist.sh --report
sudo /usr/local/sbin/VerifyChecklist.sh --list-runs
sudo /usr/local/sbin/VerifyChecklist.sh --report --log /var/log/vps-bootstrap/latest.log
```

**Fix:** re-run the installer from a ref that installs `vps-init.sh` into `/usr/local/sbin`:

```bash
sudo env VPS_SETUP_REF=main bash -c "bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/VPSsetup/main/vps-init.sh)"
```

After that, `sudo /usr/local/sbin/vps-init.sh --report`, `--list-runs`, and `--log` work. Those flags still call `VerifyChecklist.sh`.

### `Refusing to use reserved username`

`VPS_USER` is `root` / `linuxbrew` / a UID < 1000. The bootstrap refuses to clobber system users or the Linuxbrew install user.

**Fix:** pick a different name in `bootstrap.env`:

```bash
sudo sed -i 's/^VPS_USER=.*/VPS_USER="maha"/' /etc/vps/bootstrap.env
sudo /usr/local/sbin/vps-bootstrap.sh
```

---

## 7. Reading `VerifyChecklist.sh` output

Run it after every install / change:

```bash
sudo bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/VPSsetup/main/VerifyChecklist.sh)
```

### Three exit states

| Result | Meaning | Action |
|---|---|---|
| `Result: PASS` | All checks ok | Done |
| `Result: PASS with warnings` | Some `!` items, no `✗` | Review the warnings — usually optional improvements (e.g. tailnet rule absent because tailnet wasn't joined yet). Acceptable in most flows. |
| `Result: FAIL` | At least one `✗` | Must fix before locking SSH to tailnet. Each `✗` line tells you which check failed and a recovery command |

Exit code is `0` for PASS / PASS-with-warnings, `1` for FAIL — usable in cron / CI pipelines.

### Useful flags

```bash
# Latest run's [STATUS] tally, then a short summary of prior runs:
sudo bash VerifyChecklist.sh --report

# The same report for one saved run (repeat --log for more than one file):
sudo bash VerifyChecklist.sh --report --log /var/log/vps-bootstrap/latest.log
sudo /usr/local/sbin/vps-init.sh --report
sudo /usr/local/sbin/vps-init.sh --list-runs

# Saved per-run logs, newest first, with ok/warn/fail counts:
sudo bash VerifyChecklist.sh --list-runs

# Hide prior runs (default is 5):
sudo bash VerifyChecklist.sh --report --history 0

# Suppress ok lines, only show warn/fail/summary (cron-friendly):
sudo bash VerifyChecklist.sh --quiet
```

### What each section verifies

| Section | What ✓ means | Common ✗ |
|---|---|---|
| Hostname / OS | `hostnamectl` works, OS is recognised | rare |
| Landlock | ABI number plus filesystem/TCP/UDP meaning; LSM list and kernel reported | never a ✗; low ABI warns only when a sandboxed AI CLI is installed |
| Disk space | `> 2GB` free on `/`, `/home`, `/var` | tiny VPS, fails under 500MB |
| SSH config (effective) | `sshd -T` parses; each field validated | missing host keys (`ssh-keygen -A`), corrupted drop-in |
| `authorized_keys` per user | Key file exists and has lines | empty file → bootstrap key sources didn't resolve |
| UFW | `Status: active`, SSH path visible | harden didn't reach §3 (re-run) |
| fail2ban | service active, sshd jail tracked | service missing — re-run harden |
| unattended-upgrades | service active | service missing — re-run harden |
| Tailscale | self IP + name + tailscale0 interface | not joined — `sudo tailscale up --auth-key=…` |
| Homebrew | `brew --version` works as `<user>` | brew install didn't complete; re-run bootstrap |
| Tool resolution | `claude` / `eza` / `bat` / etc. resolve | PATH issue — re-run bootstrap; check `~/.bashrc` |

If multiple sections fail, fix in the order they're checked. Earlier failures often cause later ones (e.g. UFW failing because SSH config never finished).

### Landlock ABI warning

A sandboxed tool may print:

```
Warning: Landlock ABI 10 or later is required to deny all network access; found ABI 4. Applying the network restrictions supported by this kernel.
```

`VerifyChecklist.sh` reports the same fact, for example:

```
Landlock ABI 4: filesystem + TCP sandboxing; UDP network deny needs ABI 10+
```

This is harmless. The kernel still applies the Landlock restrictions it supports. ABI 4 can restrict TCP bind and connect. Denying UDP as well needs ABI 10 or later. The checklist warns about a low ABI only when an optional sandboxed AI CLI is installed for `$VPS_USER`. Otherwise it records the ABI as information. Landlock that is disabled, unreadable, or blocked by container seccomp is a warning, never a failure, and does not change the checklist exit code.

To raise the ABI, boot a newer kernel, for example an Ubuntu HWE kernel or a newer distro release, then re-run the checklist. Kernel Landlock documentation: [https://docs.kernel.org/userspace-api/landlock.html](https://docs.kernel.org/userspace-api/landlock.html).

```bash
uname -r
sudo /usr/local/sbin/VerifyChecklist.sh
```

---

## 8. Recovery scripts

### Wholesale re-install (idempotent)

```bash
# Re-fetch the latest from the repo (assumes you've pushed your fixes):
sudo bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/VPSsetup/main/vps-bootstrap.sh)
sudo bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/VPSsetup/main/vps-harden.sh)
sudo bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/VPSsetup/main/vps-tools.sh)
```

### Apply only the SSH-config drop-in changes

```bash
# Edit /etc/vps/bootstrap.env to change SSH_PORT / PERMIT_ROOT_LOGIN / etc.
sudo /usr/local/sbin/vps-harden.sh
# The script reloads ssh.service via SIGHUP — existing sessions survive.
```

### Add SSH keys after the fact

```bash
# Pull a key from sshid.io (uses sshid identifier you set up at https://sshid.io)
sudo bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/VPSsetup/main/addupdate-sshid-key.sh) -i mahakoala -u maha -t ALL

# Or from GitHub
curl -fsSL https://github.com/<gh-user>.keys | sudo tee -a /home/maha/.ssh/authorized_keys
sudo chmod 600 /home/maha/.ssh/authorized_keys
sudo chown maha:maha /home/maha/.ssh/authorized_keys
```

### Lock SSH to Tailscale-only (after verifying tailnet works)

```bash
sudo sed -i 's/^PUBLIC_SSH_ALLOWED=.*/PUBLIC_SSH_ALLOWED="0"/' /etc/vps/bootstrap.env
sudo /usr/local/sbin/vps-harden.sh
# Refuses to apply if tailscale isn't connected — see §2 if blocked.
```

### Undo the public-SSH lockdown (allow public SSH again)

This restores the UFW public SSH rule. It is separate from root SSH finalize lockdown.

```bash
sudo sed -i 's/^PUBLIC_SSH_ALLOWED=.*/PUBLIC_SSH_ALLOWED="1"/' /etc/vps/bootstrap.env
sudo /usr/local/sbin/vps-harden.sh
```

### Root SSH finalize lockdown (`PermitRootLogin no`)

After the first successful public-key login as `$VPS_USER`, `vps-finalize-lockdown.timer` (about once a minute) sets `PermitRootLogin no`, drops `root` from `AllowUsers` in `/etc/ssh/sshd_config.d/01-vps-hardening.conf`, writes `/var/lib/vps/root-ssh-locked`, and disables the timer. That is expected.

```bash
# Status
sudo /usr/local/sbin/vps-finalize-lockdown.sh --check
ls -l /var/lib/vps/root-ssh-locked

# Force the step after you have already logged in as $VPS_USER with a key
sudo /usr/local/sbin/vps-finalize-lockdown.sh
```

**Recover root SSH from the provider console or rescue image** (not over a guess at public SSH):

```bash
sudo nano /etc/ssh/sshd_config.d/01-vps-hardening.conf
# Set: PermitRootLogin prohibit-password
# Ensure AllowUsers includes root (and $VPS_USER)
sudo rm -f /var/lib/vps/root-ssh-locked
sudo sshd -t && sudo systemctl reload ssh
```

A legacy file named `99-vps-hardening.conf` is migrated to `01-vps-hardening.conf` on harden; edit `01-` on current installs.

### `/opt/vps` mode 700 — admin user cannot traverse Node or ECC

`vps-init.sh` sets `umask 077`. On Ubuntu 26.04, uutils `install -d` applies that umask to parent directories, so `/opt/vps` can end up mode `700` and `$VPS_USER` cannot clone ECC or run `/opt/vps/node`. Current workers call `vps_prepare_opt_vps` to force mode `755`.

```bash
stat -c '%a %n' /opt/vps
sudo chmod 755 /opt/vps
# Or re-run the worker that needs it:
sudo /usr/local/sbin/vps-tools.sh
sudo /usr/local/sbin/vps-skillpacks.sh
```

`VerifyChecklist.sh` also warns when git reports dubious ownership under skillpack checkouts owned by root; that is informational when the pack was installed correctly.

---

## When all else fails

The cumulative install log is `/var/log/vps-bootstrap.log`. Each `vps-bootstrap.sh` run also writes `/var/log/vps-bootstrap/run-YYYYMMDD-HHMMSS.log`, and `/var/log/vps-bootstrap/latest.log` points at the current run. `VerifyChecklist.sh --report` and `vps-init.sh --report` tally that latest run so warnings from earlier runs do not linger after they are fixed. On a host that only has the cumulative log, the report uses the last `===== vps-bootstrap @ ` segment. Run logs stay plain text; installer colors are disabled when stdout is not a TTY.

```bash
# Latest run
sudo tail -100 /var/log/vps-bootstrap/latest.log

# Cumulative log
sudo tail -100 /var/log/vps-bootstrap.log

# [STATUS] lines from the latest run file
sudo grep -E '^\[STATUS\]' /var/log/vps-bootstrap/latest.log

# Errors and warnings in the cumulative log
sudo grep -E '(ERROR|WARN|fail\|)' /var/log/vps-bootstrap.log | tail -30
```

For Hetzner specifically: if you've completely locked yourself out, the **rescue console** (Hetzner Cloud panel → Rescue) boots a recovery image with full filesystem access. From there you can edit `/etc/ssh/sshd_config.d/01-vps-hardening.conf` (or a leftover `99-vps-hardening.conf`), add a key to `/root/.ssh/authorized_keys`, remove `/var/lib/vps/root-ssh-locked` if you are restoring root SSH, or undo any UFW rule.

---

## Last resort: rebuild the VPS

When the box is wedged badly enough that no in-VM recovery works (systemd frozen, multiple cascading failures, you've made too many half-fixes and lost track of state), the cleanest answer is often **rebuild the image**. The whole point of `vps-init.sh` is that this is fast and cheap.

### Pre-rebuild checklist

Before you click rebuild:

1. **Save anything off the VPS you don't have elsewhere.** The disk is wiped on rebuild. Common things to grab: `/etc/vps/bootstrap.env` (so you can re-use the same `VPS_USER` / `VPS_HOSTNAME_PREFIX` / `VPS_ROLE`), any custom config you've added.
2. **Revoke the previous Tailscale auth key** (admin → Settings → Keys) and **generate a fresh one** (ephemeral, tagged, single-use, 1-hour TTL).
3. **Verify your laptop SSH key is in the cloud panel** (Hetzner → SSH Keys) so it gets auto-injected into `/root/.ssh/authorized_keys` on first boot.
4. **Confirm `tailscale.json` ACL** has every tag you'll use in `tagOwners`, and the `users` list in the SSH ACL includes your `VPS_USER`.

### Rebuild flow

1. Hetzner Cloud panel → select VPS → **Rebuild** → a supported Ubuntu or Debian image → confirm SSH keys checked → confirm
2. Wait ~30 seconds for the new image
3. Run the install (interactive wizard works over SSH with `-t`):

```bash
ssh -t root@<server-ip> "bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/VPSsetup/main/vps-init.sh)"
```

For what each prompt looks like and what to enter, see [README_SampleExperience.md](README_SampleExperience.md).

### After the install

```bash
# Open a SECOND SSH window first, verify access works:
ssh maha@<server-ip>

# Then audit:
sudo bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/VPSsetup/main/VerifyChecklist.sh)
```

If verify passes, you're done. If verify fails, the failed lines point at the section in this doc. Don't make the mistake (we've all done it) of "fixing it manually" — usually re-running the relevant script picks up where it left off.

---

## 9. Portable/cloud-init parity (new installer)

### Cloud-init `scripts_user` / `runcmd` error

The file was parsed and execution failed. Check `sudo tail -n 100 /var/log/hetzner-firstboot.log` and `/var/log/vps-bootstrap.log`. Do **not** `cloud-init clean` on a working instance merely to erase the historical error. Cloud-init runs the same `vps-init.sh` used by non-cloud-init providers.

### `curl: (22) ... 404` after swap setup

The old script could construct a download URL using `BASE=https://raw.githubusercontent.com/.../cloud-init.yaml` and then append `/vps-bootstrap.sh`. `BASE` must be a **repository directory**. The revised installer uses `VPS_SETUP_REF` and downloads worker filenames directly. To test:

```bash
curl -fLsS -o /dev/null -w '%{http_code}\n' \
  https://raw.githubusercontent.com/MahaKoala/VPSsetup/main/vps-bootstrap.sh
```

### SSHID RSA/ECDSA-SK endpoint returned unexpected data

Typed SSHID responses sometimes differ from a single strict `ssh-rsa ...` line. The worker now validates **each** returned OpenSSH key, ignores malformed/HTML entries, and preserves the base `sshid.io/<id>` keys. Validate fingerprints in `/home/$VPS_USER/.ssh/authorized_keys` with `ssh-keygen -lf` and compare to your laptop's public keys. A successful download does not prove the client has the matching private key.

### SSH client requests a password for the new account

No default Linux password exists. `FIRST_LOGIN_PASSWORD_PROMPT=0` disables the old first-login prompt, and the hardener disables SSH password authentication. Your client is probably not offering the correct key; diagnose with `ssh -vvv -o PasswordAuthentication=no USER@HOST`. Keep the provider console available.

### Re-run creates password prompt

Re-run the **new** standalone `vps-bootstrap.sh` after setting `FIRST_LOGIN_PASSWORD_PROMPT=0` in `/etc/vps/bootstrap.env`; it removes its own old password hook. The main installer no longer contains an embedded bootstrap copy.

### Public SSH cannot be disabled with `PUBLIC_SSH_ALLOWED=0`

First successfully open a **new** SSH session via Tailscale. Then set `TAILNET_SSH_VERIFIED=1` in the env file and rerun `vps-harden.sh`. A joined tailnet is not proof of SSH authorization. See [Hetzner guide](docs/HETZNER.md).

### Script installed but a single worker needs rerunning

```bash
sudo /usr/local/sbin/vps-swap.sh
sudo /usr/local/sbin/vps-bootstrap.sh
sudo /usr/local/sbin/vps-harden.sh
sudo /usr/local/sbin/VerifyChecklist.sh
```

Each independently reads `/etc/vps/bootstrap.env` and does not depend on cloud-init.

---

## 10. `ERROR: SSH effective configuration differs from requested values`

On Ubuntu/OpenSSH, `sshd -T` can normalize `PermitRootLogin prohibit-password` to its equivalent legacy spelling `without-password`. Earlier VPSsetup versions compared the literal text and could reject a secure configuration.

The current hardening worker treats those two values as equivalent, **but it still rejects actual mismatches** in `PasswordAuthentication`, `PubkeyAuthentication`, and `PermitRootLogin`. On a mismatch it prints the requested and effective values and restores the previous project-managed SSH drop-in without applying the invalid configuration.

Check the actual policy safely from the existing root console:

```bash
sudo sshd -T | grep -E '^(passwordauthentication|pubkeyauthentication|permitrootlogin|kbdinteractiveauthentication|allowusers) '
sudo grep -RniE '^[[:space:]]*(PasswordAuthentication|PubkeyAuthentication|PermitRootLogin|Include|Match)' \
  /etc/ssh/sshd_config /etc/ssh/sshd_config.d/ 2>/dev/null
sudo grep -E '^(ALLOW_PASSWORD_AUTH|PERMIT_ROOT_LOGIN|VPS_USER)=' /etc/vps/bootstrap.env
```

Do **not** disable the safety check or blindly delete cloud/provider SSH drop-ins. The corrected worker reports which setting conflicts. To repair just SSH hardening after reviewing the configuration, update the worker and run `sudo bash -n /usr/local/sbin/vps-harden.sh && sudo /usr/local/sbin/vps-harden.sh`. Keep the current console open until a second SSH login succeeds.

### Failed hardening left `ssh.socket` masked

Older versions switched off socket activation before verifying `sshd -T`. After a failed run, check **before rebooting**:

```bash
systemctl is-active ssh.service
systemctl is-enabled ssh.service
systemctl is-enabled ssh.socket
```

If `ssh.service` is not enabled, keep the root console open and run `sudo systemctl enable --now ssh.service`, then `sudo sshd -t`. Only reboot after checking that at least one SSH startup path is enabled and testing a separate login. Updated hardening defers the socket transition until SSH validation passes.

## Skillpacks Troubleshooting

Workflow, pack selection, and source modes are in [docs/SKILLPACK-WORKFLOW.md](docs/SKILLPACK-WORKFLOW.md). Pins and harness destinations are in [README_Skillpacks.md](README_Skillpacks.md). Model coverage is in [docs/SKILLPACK-MODEL-COMPATIBILITY.md](docs/SKILLPACK-MODEL-COMPATIBILITY.md).

### Enabled pack not showing up in the harness

**What you see:** the flag or menu item is on, but `~/.claude/skills`, `~/.agents/skills`, or another harness skills directory has no new skill folders.

**Why it happens:** `vps-skillpacks.sh` copies skills only into harnesses that were actually selected. A same-named skill you already created is skipped with a warning. A failed destination is a line in `/var/lib/vps/skillpack.warn`. `icsds-core` and `vps-ops` install only when they are listed in `INSTALL_SKILLPACKS`. The five vendored upstream packs stay off unless their flag, the menu, or `INSTALL_SKILLPACKS` selects them.

**Fix:**

```bash
sudo grep -E '^(SKILLPACK_|INSTALL_SKILLPACKS|INSTALL_CLAUDE_CODE|INSTALL_CODEX|INSTALL_GEMINI_CLI|INSTALL_OPENCODE|INSTALL_CRUSH_CLI|INSTALL_TMUXAI)=' /etc/vps/bootstrap.env
sudo cat /var/lib/vps/skillpack.warn
sudo cat /var/lib/vps/skillpacks/installed.tsv
sudo cat /var/lib/vps/skillpacks/sources.tsv
sudo /usr/local/sbin/vps-skillpacks.sh
sudo /usr/local/sbin/VerifyChecklist.sh
```

Confirm at least one harness flag is `1`. If a custom skill already occupies the directory name, rename or remove that custom skill, then re-run.

### Upstream fetch failures and falling back to `vendored`

**What you see:** `WARN: skillpack <pack> could not be fetched from <url>` during `vps-skillpacks.sh`, or a NixOS activation error that the pack could not be fetched.

**Why it happens:** `SKILLPACK_SOURCE=upstream` and `upstream-latest` clone the provider. Network loss, a missing `git`, or a moved commit stops that fetch. On Ubuntu and Debian the worker warns and skips that pack for this run. It does not silently rewrite the mode. On NixOS, `upstream` keeps a previously fetched tree when the share already holds that pin; otherwise activation stops. `upstream-latest` keeps a previously fetched tree when one exists.

**Fix:** fall back to the dated copy in this repository, then re-run:

```bash
sudo sed -i 's/^SKILLPACK_SOURCE=.*/SKILLPACK_SOURCE="vendored"/' /etc/vps/bootstrap.env
sudo /usr/local/sbin/vps-skillpacks.sh --source vendored
sudo cat /var/lib/vps/skillpacks/sources.tsv
```

On NixOS, set `skillpacks.source = "vendored";` in `settings.nix` and rebuild. After the network is healthy you can switch back to `upstream` if you want the recorded pin fetched again.

### `upstream-latest` drift

**What you see:** two hosts, or two rebuilds, install different skill text from the same pack name. `sources.tsv` shows a commit that is not the pin in `skillpacks/VERSIONS.tsv`.

**Why it happens:** `upstream-latest` shallow-clones the provider default branch at install or activation time. That branch moves. The vendored pin does not.

**Fix:** treat `upstream-latest` as an inspection mode. When the tree looks right, either vendor the new pin or switch the host back to `vendored` or `upstream`:

```bash
sudo /usr/local/sbin/vps-skillpacks.sh --source vendored
awk -F '\t' '{print $1, $2, $3}' /var/lib/vps/skillpacks/sources.tsv
```

Compare the commit column with [`skillpacks/VERSIONS.tsv`](skillpacks/VERSIONS.tsv).

### Agent context bloat and unwanted auto-triggering

**What you see:** the agent loads unrelated skills, starts a full spec for a one-line change, or the session fills with skill text before the task begins.

**Why it happens:** every installed skill is something the agent has to consider. ECC `full` is about 1000 skills. Enabling Matt Pocock, `agent-skills`, `pstack`, Agency, and wshobson together is usually more ceremony than the task needs.

**Fix:** turn unused packs off, re-run the skillpack worker, and match ceremony to the task. A small tweak needs no pack. A small feature can use `/grill-me`. Production, security, and irreversible work can take `agent-skills`, `pstack`, and `security-audit`. See the ceremony ladder in [docs/SKILLPACK-WORKFLOW.md](docs/SKILLPACK-WORKFLOW.md).

```bash
sudo nano /etc/vps/bootstrap.env   # set unused SKILLPACK_* flags to 0
sudo /usr/local/sbin/vps-skillpacks.sh
```

The share directory can keep the full upstream trees. Only lean `SKILL.md` folders belong in harness directories. Extra category packs stay off until `extra-skillpacks` is checked and the operator picks skills.

### Stitch skills need the Stitch MCP server and an API key

**What you see:** `motion-generate-design` or another `motion-` Stitch skill is installed, but the agent cannot create or upload a Stitch design.

**Why it happens:** VPSsetup copies the portable Stitch `SKILL.md` directories. Runtime use needs the Stitch MCP server and an API key in the harness. This installer does not install that server or write the key.

**Fix:** configure the Stitch MCP server in the selected harness, put the API key in the harness secret store, then retry the skill. Leave the skill unchecked if that runtime is not available.

### Held or excluded skill sources

These sources are not vendored: unlicensed `anthropics/skills` `doc-coauthoring`, `remotion-dev/skills`, `googleworkspace/cli`, Claude-BugHunter, Hermes-only plugins (`limbic`, `bibliotheque` / `mediarag`, `advanced-delegation`), and `claude-mem`. Do not copy them into a harness by hand on a shared VPS.

### Why `security-audit`'s `bench/` fixture stays in the share directory

**What you see:** `/usr/local/share/vpssetup/skillpacks/security-audit/bench/audit-variants/lean/SKILL.md` exists, but the harness skills directory contains only `security-audit`.

**Why it happens:** the vendored tree is the full Cloudflare repository, including `bench/` and `containers/`. The installer copies lean skill directories and skips `bench/`, `tests/`, `containers/`, `site/`, `evals/`, and `fixtures/`. The bench fixture is a benchmark input, not a harness skill.

**Fix:** leave the fixture in the share. Confirm the harness copy:

```bash
ls /usr/local/share/vpssetup/skillpacks/security-audit/skills/security-audit/SKILL.md
ls /usr/local/share/vpssetup/skillpacks/security-audit/bench/audit-variants/lean/SKILL.md
ls ~/.claude/skills/security-audit/SKILL.md
```

On NixOS the share path is `/etc/vpssetup/skillpacks/security-audit`.

## Optional harnesses

`INSTALL_OMP`, `INSTALL_MINI_SWE_AGENT`, `INSTALL_PI`, `INSTALL_PI_DURABLE`, and `INSTALL_PI_ROAM` stay `0` unless you set them or check them in the menu. `HARNESS_SOURCE` defaults to `upstream`. A `[STATUS] warn` line that names a fallback means the previous source failed and the installer continued. `harnesses/pi/` is metadata-only: LICENSE, `UPSTREAM.json`, and the `v1.11.0` `SHA256SUMS`. The pi source tree is not stored in this repository.

`pi-roam` listens on `127.0.0.1:8799` only. Do not open port 8799 in UFW. Never run `pi install npm:pi-roam`.

Switch start mode after install:

```bash
# auto-start the localhost user service
systemctl --user enable --now pi-roam
# leave it installed and start it yourself
systemctl --user disable --now pi-roam
# or re-run tools with a mode
sudo env INSTALL_PI_ROAM=1 PI_ROAM_MODE=auto /usr/local/sbin/vps-tools.sh
sudo env INSTALL_PI_ROAM=1 PI_ROAM_MODE=manual /usr/local/sbin/vps-tools.sh
```

If `systemctl --user` cannot reach the user bus, the unit is still written. Start the server with `pi-roam` or `~/.local/bin/pi-roam server --port 8799`.

```bash
bash tests/check_vendored_harnesses.sh
```

### Running `bash tests/check_vendored_skillpacks.sh`

Run this from a repository checkout after bumping a pin, changing `SKILLPACK_SOURCE` wiring, or editing the vendored trees:

```bash
bash tests/check_vendored_skillpacks.sh
```

The script checks pack-root layout, `UPSTREAM.json`, `VERSIONS.tsv`, licenses, lean harness copies, and the three source modes, including an offline upstream mock. A failure names the pack or the missing file. Do not "fix" a hash mismatch by editing `VERSIONS.tsv` unless the tree itself was intentionally replaced.

### NixOS opt-in behavior in `settings.nix`

On `main-nixos`, the five vendored upstream packs default to off:

```nix
skillpacks = {
  source = "vendored";
  agent-skills.enable = false;
  security-audit.enable = false;
  obsidian-skills.enable = false;
  elephant-goldfish.enable = false;
  pstack.enable = false;
};
```

**What you see:** a NixOS host has no skill folders after rebuild.

**Why it happens:** activation installs a pack only when its `enable` flag is true. `source = "vendored"` keeps the flake offline. Enabling a pack places the full tree in `/etc/vpssetup/skillpacks/<pack>` and copies only lean skill directories into the admin harness folders.

**Fix:** set the packs you want to `true`, keep `source` on `"vendored"` unless you intend to fetch, and rebuild. Then inspect `~/.claude/skills` and `/etc/vpssetup/skillpacks`.

---

**Docs:** [Home](README.md) · [Installer](README_SingleFileVPSinit.md) · [Sample run](README_SampleExperience.md) · [Scripts](README_VPSscripts.md) · [Skillpacks](README_Skillpacks.md) · [Skillpack workflow](docs/SKILLPACK-WORKFLOW.md) · [Hetzner](docs/HETZNER.md)
