#!/usr/bin/env bash
# council-lockdown.sh — remove public SSH ONLY after a second SSH session over Tailscale works.
# Uses the ORIGINAL vps-harden.sh guard (TAILNET_SSH_VERIFIED + PUBLIC_SSH_ALLOWED); nothing is reimplemented.
set -Eeuo pipefail
[[ $EUID -eq 0 ]] || { echo "Must run as root" >&2; exit 1; }
ENV_FILE=/etc/vps/bootstrap.env
tailscale ip -4 >/dev/null 2>&1 || { echo "Tailscale is not up; refusing." >&2; exit 1; }
read -r -p "Did a SECOND terminal just log in over Tailscale (ssh maha@<tailnet-name>)? Type yes: " ok
[[ "$ok" == "yes" ]] || { echo "Aborted."; exit 1; }
sed -i 's/^PUBLIC_SSH_ALLOWED=.*/PUBLIC_SSH_ALLOWED="0"/; s/^TAILNET_SSH_VERIFIED=.*/TAILNET_SSH_VERIFIED="1"/' "$ENV_FILE"
/usr/local/sbin/vps-harden.sh
echo "Now remove the temporary SSH rule from the provider firewall (Hetzner/Vultr/DO) as well."
