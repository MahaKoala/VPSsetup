# VPS status dashboard

**Docs:** [Home](README.md) · [Installer](README_SingleFileVPSinit.md) · [Scripts](README_VPSscripts.md) · [Component README](vps-dashboard/README.md) · [Rulebook](vps-dashboard/RULEBOOK.md)

> **Optional · Read-only · Tailscale Serve only · Password login**
>
> Live Overview, Details (activity & sessions), and Data sources pages. No outbound Funnel. Suggested commands are copy-only.

| | |
|:---|:---|
| **Assets** | [`vps-dashboard/`](vps-dashboard/) |
| **Installer** | [`vps-dashboard/install.sh`](vps-dashboard/install.sh) (idempotent) |
| **Worker** | [`vps-dashboard.sh`](vps-dashboard.sh) |
| **Flag** | `INSTALL_DASHBOARD=0` (default off) |
| **CLI** | `vps-init.sh --dashboard` / `--no-dashboard` |
| **Listen** | `127.0.0.1:8088` only |
| **Publish** | `tailscale serve --bg` HTTPS to the MagicDNS name |
| **Tested on** | Ubuntu 24.04 and 26.04 (installer OS gate is broader; see [README.md](README.md)) |

## What it is

- A root collector (`collector.py`, systemd timer ~15 s, slow data cached ~5 min) writes `/run/vps-dashboard/snapshot.json`.
- An unprivileged `vps-dashboard` user runs `server.py` on loopback and streams updates every 2 s.
- Every route sits behind a password login. Only a salted scrypt hash is stored in `/etc/vps-dashboard/auth`. The signing key is `/etc/vps-dashboard/session.key`. Session cookies are HttpOnly, Secure, and SameSite=Strict, with lockout and rate limiting.
- The allowed `Host` comes from `VPS_DASHBOARD_DNS`, set at install from `tailscale status --json` (or an explicit override). No hostnames or tailnet names are committed in this repository.

The **Fail2ban** panel is the last, full-width panel on the Details page. A compact table shows one row per jail with banned now / total banned, currently failed, max retry, find time, ban time (in human units such as 10m, 1d, and 1w), and whether ban increment is on. The ignore list and journal match are in a collapsed section. Banned addresses appear as small chips grouped by jail; hover over a chip to see its ban time, ban length, and expiry in ET (`fail2ban-client get <jail> banip --with-time`, supported on fail2ban 1.0.2 and 1.1.0; without it the plain address list is shown). Up to 18 addresses are shown, with a **+N more** button for the rest. The panel has two reusable copy commands: `sudo fail2ban-client set <jail> unbanip <ip>` and `sudo fail2ban-client status <jail>`. Replace the placeholders with the jail and address. The dashboard only displays these commands and never runs them. The root collector refreshes this data on every run into `details.data.fail2ban_jails`.

Data semantics and command recipes live in [`vps-dashboard/RULEBOOK.md`](vps-dashboard/RULEBOOK.md).

## Enable it

### Standalone on an existing VPS

Requires Tailscale joined, HTTPS certificates, and MagicDNS.

```bash
# Hidden prompt (preferred when interactive):
sudo bash /path/to/vps-dashboard/install.sh

# Or pipe the password. Never put the password on the sudo argv.
printf '%s' "$DASHBOARD_PASSWORD" | sudo env DASHBOARD_PASSWORD_STDIN=1 \
  bash /path/to/vps-dashboard/install.sh
```

Via the worker (downloads assets for `DASHBOARD_SETUP_REF` / `VPS_SETUP_REF` when not next to a checkout):

```bash
printf '%s' "$DASHBOARD_PASSWORD" | sudo env DASHBOARD_PASSWORD_STDIN=1 INSTALL_DASHBOARD=1 \
  bash /usr/local/sbin/vps-dashboard.sh
```

### During `vps-init.sh`

```bash
printf '%s' "$DASHBOARD_PASSWORD" | sudo env DASHBOARD_PASSWORD_STDIN=1 INSTALL_DASHBOARD=1 \
  bash -c "bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/VPSsetup/main/vps-init.sh)" -- --dashboard
```

Or set `INSTALL_DASHBOARD=1` in the environment before an interactive run, or pass `--dashboard`. Presets leave it off. The installer menu Extras list includes **Status dashboard**.

`DASHBOARD_PASSWORD` and `DASHBOARD_PASSWORD_STDIN` are never written to `/etc/vps/bootstrap.env`.

## Set or rotate the password

```bash
cd /opt/vps-dashboard && sudo bash -c 'read -r -s -p "New dashboard password: " p; echo; printf "%s" "$p" | DASHBOARD_PASSWORD_STDIN=1 bash install.sh'
```

Do **not** run forms like `sudo DASHBOARD_PASSWORD='…' bash install.sh` or `sudo bash install.sh --password …` — sudo logs argv.

## Access model

1. Server binds `127.0.0.1:8088` only.
2. Tailscale Serve publishes HTTPS to the node’s MagicDNS name on the tailnet.
3. Funnel stays off (installer refuses an existing Serve config that allows Funnel or points elsewhere).
4. Browser login still required after reaching the Serve URL.

## Maintenance

```bash
systemctl status vps-dashboard vps-dashboard-collector.timer
journalctl -u vps-dashboard -u vps-dashboard-collector
tailscale serve status
```

```bash
sudo systemctl disable --now vps-dashboard.service vps-dashboard-collector.timer
sudo tailscale serve --https=443 off
```
