#!/usr/bin/env bash
# grep -q under pipefail must not treat a live listener as a closed port.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin"

fn="$(awk '
  /^    ssh_port_listening\(\)/ {p=1}
  p && /^    \}$/ {print; exit}
  p {print}
' "$ROOT/vps-harden.sh")"
[[ "$fn" == *ssh_port_listening* ]]

cat > "$tmp/bin/ss" <<'EOF'
#!/bin/bash
# Enough output that grep -q closes the pipe before this process finishes.
i=0
while (( i < 20000 )); do
    printf '%s\n' 'LISTEN 0 128 0.0.0.0:22 0.0.0.0:*'
    i=$((i + 1))
done
EOF
chmod 755 "$tmp/bin/ss"

set +e
( set -o pipefail; "$tmp/bin/ss" | grep -q . )
pipe_rc=$?
set -e
if [[ "$pipe_rc" -eq 0 ]]; then
    echo "FAIL: expected pipefail + grep -q to fail on a large ss listing" >&2
    exit 1
fi
echo "PASS: reproduced pipefail SIGPIPE failure (exit ${pipe_rc})"

SSH_PORT=22 SSH_PORT_RECHECK_SLEEP=0 PATH="$tmp/bin:$PATH" \
    bash -c "$fn"$'\n''ssh_port_listening'
echo "PASS: ssh_port_listening treats captured ss output as up"

cat > "$tmp/bin/ss" <<'EOF'
#!/bin/bash
state="${SS_STATE:?}"
n=0
[[ -f "$state" ]] && n="$(cat "$state")"
n=$((n + 1))
printf '%s' "$n" > "$state"
if (( n == 1 )); then
    exit 0
fi
printf '%s\n' 'LISTEN 0 128 0.0.0.0:22 0.0.0.0:*'
EOF
export SS_STATE="$tmp/ss-count"
SSH_PORT=22 SSH_PORT_RECHECK_SLEEP=0 PATH="$tmp/bin:$PATH" SS_STATE="$SS_STATE" \
    bash -c "$fn"$'\n''ssh_port_listening'
echo "PASS: empty first sample is rechecked before declaring the port down"

cat > "$tmp/bin/ss" <<'EOF'
#!/bin/bash
exit 0
EOF
set +e
SSH_PORT=22 SSH_PORT_RECHECK_SLEEP=0 PATH="$tmp/bin:$PATH" \
    bash -c "$fn"$'\n''ssh_port_listening'
down_rc=$?
set -e
[[ "$down_rc" -ne 0 ]]
echo "PASS: two empty samples report the port down"
