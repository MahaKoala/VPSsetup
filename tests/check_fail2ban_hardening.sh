#!/usr/bin/env bash
# fail2ban hardening file written by vps-harden.sh: jails, journal match,
# escalation, and no ignoreip override. Also checks the dashboard Fail2ban panel.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

fn="$(awk '
  /^install_fail2ban_hardening\(\)/ {p=1}
  p {print}
  p && /^}$/ {exit}
' "$ROOT/vps-harden.sh")"
[[ -n "$fn" ]]
grep -q '^    install_fail2ban_hardening$' "$ROOT/vps-harden.sh"

run_install() {
    FAIL2BAN_JAIL_DIR="$tmp/jail.d" FAIL2BAN_BACKUP_DIR="$tmp/backup" SSH_PORT="${PORT:-22}" \
    bash -c "$fn"$'\n''install_fail2ban_hardening' >/dev/null
}

mkdir -p "$tmp/jail.d"
printf '[DEFAULT]\nignoreip = 127.0.0.1/8 ::1 108.227.210.79\nbantime.increment = true\n\n[sshd]\nmaxretry = 3\n' > "$tmp/jail.d/termii-hardening.local"
run_install
f="$tmp/jail.d/zz-vpssetup-hardening.local"

[[ ! -e "$tmp/jail.d/termii-hardening.local" ]]
ls "$tmp/backup"/termii-hardening.local.bak-* >/dev/null
echo "PASS: legacy termii-hardening.local moved out of jail.d with a backup"

# Loads after the allow-list files, the jump file, defaults-debian.conf, and sshd.local.
last="$(printf '%s\n' 00-owner-allowlist.conf 01-tailnet-allowlist.conf 02-jump-ignorecommand.conf defaults-debian.conf sshd.local zz-vpssetup-hardening.local | LC_ALL=C sort | tail -n1)"
[[ "$last" == "zz-vpssetup-hardening.local" ]]
echo "PASS: hardening file loads last in jail.d"

if grep -Eq '^[[:space:]]*(ignoreip|ignorecommand)[[:space:]]*=' "$f"; then
    echo "FAIL: hardening file sets ignoreip or ignorecommand" >&2
    exit 1
fi
echo "PASS: hardening file never sets ignoreip or ignorecommand"

grep -qx 'bantime.increment = true' "$f"
grep -qx 'bantime.factor = 2' "$f"
grep -qx 'bantime.maxtime = 4w' "$f"
echo "PASS: escalating bans (increment, factor 2, max 4w)"

match='journalmatch = _SYSTEMD_UNIT=ssh.service + _SYSTEMD_UNIT=sshd.service + _COMM=sshd + _COMM=sshd-session'
[[ "$(grep -Fxc "$match" "$f")" == "2" ]]
echo "PASS: sshd and sshd-slow match both SSH unit names and sshd / sshd-session"

awk '/^\[sshd-slow\]/{p=1;next} /^\[/{p=0} p' "$f" > "$tmp/slow"
grep -qx 'maxretry = 8' "$tmp/slow"
grep -qx 'findtime = 1d' "$tmp/slow"
grep -qx 'bantime  = 1w' "$tmp/slow"
grep -qx 'backend  = systemd' "$tmp/slow"
grep -qx 'port     = ssh' "$tmp/slow"
awk '/^\[recidive\]/{p=1;next} /^\[/{p=0} p' "$f" > "$tmp/rec"
grep -qx 'logpath   = /var/log/fail2ban.log' "$tmp/rec"
grep -qx 'backend   = polling' "$tmp/rec"
grep -qx 'banaction = %(banaction_allports)s' "$tmp/rec"
grep -qx 'maxretry  = 3' "$tmp/rec"
grep -qx 'findtime  = 1d' "$tmp/rec"
grep -qx 'bantime   = 1w' "$tmp/rec"
echo "PASS: sshd-slow (8 / 1d / 1w) and recidive (3 / 1d / 1w, allports, log file)"

grep -q 'maxretry = 5' "$ROOT/vps-harden.sh"
if awk '/^\[sshd\]/{p=1;next} /^\[/{p=0} p' "$f" | grep -q maxretry; then
    echo "FAIL: hardening file changes the sshd jail maxretry" >&2
    exit 1
fi
echo "PASS: main sshd jail keeps maxretry 5"

PORT=2222 run_install
grep -qx 'port     = 2222' "$f"
echo "PASS: sshd-slow follows SSH_PORT"

# Idempotent rerun.
PORT=2222 run_install
[[ "$(ls "$tmp/jail.d" | wc -l)" == "1" ]]
echo "PASS: rerun keeps a single hardening file"

# Dashboard panel: data collected, rendered, documented, copy-only.
DASH="$ROOT/vps-dashboard"
grep -q 'def fail2ban_jails' "$DASH/collector.py"
grep -q '"fail2ban_jails"' "$DASH/collector.py"
grep -q 'banip", "--with-time"' "$DASH/collector.py"
grep -q 'function fail2banPanel' "$DASH/details.js"
grep -q 'fail2banPanel(d, D)' "$DASH/details.js"
grep -q '<!-- source:f2b -->' "$DASH/details.html"
grep -q '("f2b", \["firewall"\])' "$DASH/server.py"
grep -q '^| Fail2ban jails and banned addresses |' "$DASH/RULEBOOK.md"
grep -q 'sudo fail2ban-client set ' "$DASH/collector.py"
if grep -Eq 'method:[[:space:]]*.POST|XMLHttpRequest|/api/unban' "$DASH/details.js"; then
    echo "FAIL: details.js appears to send commands to the server" >&2
    exit 1
fi
grep -Fq 'id="fail2ban"' "$DASH/details.html"
python3 - "$DASH" <<'PY'
from pathlib import Path
import sys
dash = Path(sys.argv[1])
html = (dash / "details.html").read_text()
main = html[html.index("<main"):html.index("</main>")]
assert main.rindex("<article") == main.index('<article class="card panel" id="fail2ban"'), "Fail2ban must be last"
js = (dash / "details.js").read_text()
panel = js[js.index("// ---- Fail2ban panel"):js.index("function render(d){")]
assert "b.unban_command" not in panel and "pwcmd" not in panel, "no per-IP command boxes"
assert "sudo fail2ban-client set <jail> unbanip <ip>" in panel
PY
echo "PASS: dashboard Fail2ban panel is collected, rendered, and documented"

echo "ALL PASS"
