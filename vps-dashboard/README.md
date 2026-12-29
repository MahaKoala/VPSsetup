# VPS status dashboard

Read-only realtime server dashboard. Accessible only through Tailscale Serve (HTTPS on the tailnet; Funnel off) and protected by a password login. It listens on loopback only.

- **Pages:** Overview (`/`), Details (`/details`, including User activity & sessions), and Data sources (`/sources`, renders [`RULEBOOK.md`](RULEBOOK.md)).
- **Backend:** `vps-dashboard.service` as unprivileged user `vps-dashboard` on `127.0.0.1:8088`.
- **Collector:** `vps-dashboard-collector.timer` (~15 s) writes `/run/vps-dashboard/snapshot.json`. Slow details cache ~5 minutes.
- **Suggested commands** are display-only, with Copy buttons. The dashboard never runs them.
- **Allowed Host:** derived at install time from `tailscale status --json` and written as `VPS_DASHBOARD_DNS` in a systemd drop-in. Override with that env var if needed.

## Login and secrets

Every route except the login page needs a signed session cookie (`vps_session`, HttpOnly, Secure, SameSite=Strict, 7 days).

- Password hash only: `/etc/vps-dashboard/auth` (salted scrypt, `0640` root:vps-dashboard). Plaintext is never stored or printed.
- Session signing secret: `/etc/vps-dashboard/session.key` (`0640` root:vps-dashboard).
- Lockout: 5 failures per client / 15 minutes → 15 minute lock; 30 failures overall / 15 minutes → 5 minute global lock.
- Changing the password signs out existing sessions.

**Never put the password on a `sudo` command line.** `sudo` logs argv. Prefer a hidden prompt, stdin, or an already-exported env var in the current shell (not on the sudo argv).

## Install or rebuild

From this directory on the VPS (Tailscale HTTPS + MagicDNS required):

```bash
sudo bash install.sh
```

First install sets the password via:

- hidden prompt on a terminal, or
- `DASHBOARD_PASSWORD_STDIN=1` with the password on stdin, or
- `DASHBOARD_PASSWORD` already set in the environment (not on the sudo argv).

Later runs keep the existing hash unless a new password is supplied. The installer is idempotent.

Safe password rotation:

```bash
cd /opt/vps-dashboard && sudo bash -c 'read -r -s -p "New dashboard password: " p; echo; printf "%s" "$p" | DASHBOARD_PASSWORD_STDIN=1 bash install.sh'
```

## Via VPSsetup

Opt-in only (`INSTALL_DASHBOARD=0` by default). See [README_Dashboard.md](../README_Dashboard.md).

```bash
# Example: pipe the password; do not put it on the sudo argv.
printf '%s' "$DASHBOARD_PASSWORD" | sudo env DASHBOARD_PASSWORD_STDIN=1 INSTALL_DASHBOARD=1 \
  bash /usr/local/sbin/vps-dashboard.sh
```

Or: `sudo bash vps-init.sh --dashboard` (prompts or uses the env/stdin methods above).

## Maintenance

```bash
systemctl status vps-dashboard vps-dashboard-collector.timer
journalctl -u vps-dashboard -u vps-dashboard-collector
tailscale serve status
```

Stop without changing other config:

```bash
sudo systemctl disable --now vps-dashboard.service vps-dashboard-collector.timer
sudo tailscale serve --https=443 off
```
