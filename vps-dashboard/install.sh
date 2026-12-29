#!/usr/bin/env bash
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
  echo "Run with sudo: sudo bash install.sh" >&2
  exit 1
fi
SRC=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)

for cmd in python3 tailscale ss ip systemctl curl; do
  command -v "$cmd" >/dev/null || { echo "Missing required command: $cmd" >&2; exit 1; }
done

# Prefer an explicit DNS (systemd drop-in / operator override), else MagicDNS.
if [[ -n ${VPS_DASHBOARD_DNS:-} ]]; then
  DNS="${VPS_DASHBOARD_DNS%.}"
else
  DNS=$(tailscale status --json | python3 -c 'import sys,json; d=json.load(sys.stdin); print(((d.get("Self") or {}).get("DNSName") or "").rstrip("."))')
fi
HTTPS=$(tailscale status --json | python3 -c 'import sys,json; d=json.load(sys.stdin); print("yes" if d.get("CertDomains") else "no")')
if [[ $HTTPS != yes || -z $DNS ]]; then
  echo "Tailscale HTTPS certificates are not enabled. Enable HTTPS and MagicDNS in the tailnet and rerun." >&2
  exit 1
fi

# Refuse to overwrite an unrelated Tailscale Serve configuration.
tailscale serve status --json | python3 -c '
import sys,json
d=json.load(sys.stdin)
expected="http://127.0.0.1:8088"
if d:
  web=d.get("Web") or {}
  handlers=[h for v in web.values() for h in (v.get("Handlers") or {}).values()]
  if not handlers or any(h.get("Proxy") != expected for h in handlers) or d.get("AllowFunnel"):
    sys.exit("Existing Tailscale Serve configuration differs; leaving it unchanged.")
  dns=sys.argv[1]
  if set(web) != {dns+":443"}:
    sys.exit("Existing Tailscale Serve endpoint differs; leaving it unchanged.")
' "$DNS"

if ! getent passwd vps-dashboard >/dev/null; then
  useradd --system --user-group --no-create-home --home-dir /nonexistent --shell /usr/sbin/nologin vps-dashboard
fi

install -d -o root -g root -m 0755 /opt/vps-dashboard
for f in server.py collector.py index.html app.js details.html details.js copy.js login.html sources.html install.sh README.md RULEBOOK.md; do
  if [[ "$SRC/$f" != "/opt/vps-dashboard/$f" ]]; then
    install -o root -g root -m 0644 "$SRC/$f" "/opt/vps-dashboard/$f"
  fi
done
install -d -o root -g root -m 0755 /opt/vps-dashboard/systemd
for f in vps-dashboard.service vps-dashboard-collector.service vps-dashboard-collector.timer; do
  if [[ "$SRC/systemd/$f" != "/opt/vps-dashboard/systemd/$f" ]]; then
    install -o root -g root -m 0644 "$SRC/systemd/$f" "/opt/vps-dashboard/systemd/$f"
  fi
  install -o root -g root -m 0644 "$SRC/systemd/$f" "/etc/systemd/system/$f"
done

install -d -o root -g root -m 0755 /etc/systemd/system/vps-dashboard.service.d
printf '[Service]\nEnvironment=VPS_DASHBOARD_DNS=%s\n' "$DNS" > /etc/systemd/system/vps-dashboard.service.d/tailscale.conf
chmod 0644 /etc/systemd/system/vps-dashboard.service.d/tailscale.conf

# ---- Password login -------------------------------------------------------
# The password is read from $DASHBOARD_PASSWORD, from stdin when
# DASHBOARD_PASSWORD_STDIN=1, or from a hidden prompt on a terminal.
# Only a salted scrypt hash is stored. Rerunning without a new password keeps
# the existing hash.
install -d -o root -g vps-dashboard -m 0750 /etc/vps-dashboard

PW_SOURCE=keep
PW_FILE=$(mktemp)
chmod 600 "$PW_FILE"
trap 'rm -f "$PW_FILE"' EXIT
if [[ -n ${DASHBOARD_PASSWORD:-} ]]; then
  printf '%s' "$DASHBOARD_PASSWORD" > "$PW_FILE"
  unset DASHBOARD_PASSWORD
  PW_SOURCE=set
elif [[ ${DASHBOARD_PASSWORD_STDIN:-} == 1 ]]; then
  cat > "$PW_FILE"
  PW_SOURCE=set
elif [[ ! -s /etc/vps-dashboard/auth ]]; then
  if [[ -t 0 ]]; then
    read -r -s -p "New dashboard password: " pw1 < /dev/tty; echo > /dev/tty
    read -r -s -p "Repeat dashboard password: " pw2 < /dev/tty; echo > /dev/tty
    [[ $pw1 == "$pw2" ]] || { echo "Passwords do not match." >&2; exit 1; }
    printf '%s' "$pw1" > "$PW_FILE"
    unset pw1 pw2
    PW_SOURCE=set
  else
    echo "No dashboard password is configured. Set DASHBOARD_PASSWORD or DASHBOARD_PASSWORD_STDIN=1 and rerun." >&2
    exit 1
  fi
fi

if [[ $PW_SOURCE == set ]]; then
  [[ -s $PW_FILE ]] || { echo "The dashboard password is empty; nothing changed." >&2; exit 1; }
  python3 - "$PW_FILE" <<'PY'
import base64, json, os, secrets, sys, tempfile, hashlib, grp
with open(sys.argv[1], "rb") as f:
    pw = f.read().decode("utf-8").rstrip("\r\n")
if not pw:
    sys.exit("empty password")
salt = secrets.token_bytes(16)
n, r, p = 2 ** 15, 8, 1
dk = hashlib.scrypt(pw.encode(), salt=salt, n=n, r=r, p=p, dklen=32, maxmem=128 * 1024 * 1024)
rec = {"algo": "scrypt", "n": n, "r": r, "p": p,
       "salt": base64.b64encode(salt).decode(), "hash": base64.b64encode(dk).decode(),
       "generation": secrets.token_hex(8)}
fd, tmp = tempfile.mkstemp(dir="/etc/vps-dashboard", prefix=".auth-")
with os.fdopen(fd, "w") as f:
    json.dump(rec, f)
os.chmod(tmp, 0o640)
os.chown(tmp, 0, grp.getgrnam("vps-dashboard").gr_gid)
os.replace(tmp, "/etc/vps-dashboard/auth")
PY
  echo "Dashboard password hash updated (existing sessions signed out)."
else
  echo "Dashboard password unchanged."
fi
rm -f "$PW_FILE"
chown root:vps-dashboard /etc/vps-dashboard/auth
chmod 0640 /etc/vps-dashboard/auth

if [[ ! -s /etc/vps-dashboard/session.key || ${DASHBOARD_ROTATE_SECRET:-} == 1 ]]; then
  (umask 027; python3 -c 'import secrets; print(secrets.token_hex(32))' > /etc/vps-dashboard/session.key)
  echo "Session signing secret generated."
fi
chown root:vps-dashboard /etc/vps-dashboard/session.key
chmod 0640 /etc/vps-dashboard/session.key

systemctl daemon-reload
systemctl enable --now vps-dashboard-collector.timer
systemctl start vps-dashboard-collector.service
systemctl enable vps-dashboard.service
systemctl restart vps-dashboard.service

# Without a session the dashboard answers with the login page (401), which proves it is up.
code=""
for _ in $(seq 1 20); do
  code=$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:8088/ || true)
  [[ $code == 401 || $code == 200 ]] && break
  sleep 0.5
done
[[ $code == 401 ]] || { echo "Dashboard did not come up behind the login (HTTP $code)." >&2; exit 1; }

tailscale serve --bg --yes --https=443 http://127.0.0.1:8088
echo "Dashboard: https://$DNS/"
