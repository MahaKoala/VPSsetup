#!/usr/bin/env bash
# Regression: finalize must not lock root when nobody has logged in.
# A broad journal search used to match the script's own status text on the
# second timer run. Scoped sshd queries stay empty here; an unscoped query
# is fed a lookalike line that would lock root if it were trusted.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

mkdir -p "$tmp/bin"
cat > "$tmp/bin/journalctl" <<'EOF'
#!/bin/bash
printf '%s\n' "$*" >> "${JOURNAL_ARGS_LOG:?}"
joined=" $* "
case "$joined" in
    *" -t sshd "*|*" -t sshd-session "*|*" _COMM=sshd "*|*" _COMM=sshd-session "*)
        exit 0
        ;;
esac
# Unscoped search: the old self-log, plus a lookalike that includes " from "
# but is not an sshd record.
echo "vps-finalize-lockdown: no Accepted publickey for maha yet."
echo "vps-finalize-lockdown: Accepted publickey for maha from nowhere"
exit 0
EOF
cat > "$tmp/bin/sshd" <<'EOF'
#!/bin/bash
exit 0
EOF
cat > "$tmp/bin/systemctl" <<'EOF'
#!/bin/bash
exit 0
EOF
chmod 755 "$tmp/bin/journalctl" "$tmp/bin/sshd" "$tmp/bin/systemctl"

printf 'VPS_USER=%q\n' maha > "$tmp/env"
cat > "$tmp/dropin" <<'EOF'
PermitRootLogin prohibit-password
AllowUsers maha root
EOF
cat > "$tmp/auth.log" <<'EOF'
vps-finalize-lockdown: no Accepted publickey for maha yet.
sshd[99]: Accepted publickey for maha port 22 ssh2
Accepted publickey for maha from 203.0.113.8 port 22 ssh2: ED25519 SHA256:abc
EOF

export PATH="$tmp/bin:$PATH"
export JOURNAL_ARGS_LOG="$tmp/journal-args"
export ENV_FILE="$tmp/env"
export DROPIN="$tmp/dropin"
export SENTINEL="$tmp/sentinel"
export LOG="$tmp/run.log"
export VPS_AUTH_LOGS="$tmp/auth.log"
: > "$JOURNAL_ARGS_LOG"

script="$ROOT/vps-finalize-lockdown.sh"
stdout="$tmp/stdout"
: > "$stdout"
for _ in 1 2 3; do
    bash "$script" >>"$stdout"
done
if bash "$script" --check; then
    echo "FAIL: --check reported a key login when none happened" >&2
    exit 1
fi

grep -q '^PermitRootLogin prohibit-password$' "$DROPIN"
grep -q '^AllowUsers maha root$' "$DROPIN"
if [[ -e "$SENTINEL" ]]; then
    echo "FAIL: sentinel written without a real sshd login" >&2
    exit 1
fi
if grep -F -q 'Accepted publickey' "$stdout"; then
    echo "FAIL: finalize printed the sshd auth phrase" >&2
    cat "$stdout" >&2
    exit 1
fi
grep -F -q -- '-t sshd ' "$JOURNAL_ARGS_LOG"
grep -F -q -- '-t sshd-session ' "$JOURNAL_ARGS_LOG"
grep -F -q -- '_COMM=sshd ' "$JOURNAL_ARGS_LOG"
grep -F -q -- '_COMM=sshd-session ' "$JOURNAL_ARGS_LOG"
echo "PASS: three runs with no sshd login left root allowed"

# A real sshd auth line must still lock root, including the sshd-session form.
cat > "$tmp/auth.log" <<'EOF'
2026-01-01T00:00:00 host sshd-session[4321]: Accepted publickey for maha from 203.0.113.9 port 22 ssh2: ED25519 SHA256:abc
EOF
bash "$script" --check >/dev/null
bash "$script" >>"$stdout"
grep -q '^PermitRootLogin no$' "$DROPIN"
grep -q '^AllowUsers maha$' "$DROPIN"
[[ -s "$SENTINEL" ]]
bash "$script" >>"$stdout"
echo "PASS: sshd-session login locked root, and a later run stayed idempotent"
