#!/usr/bin/env bash
# Explicit VPS_SETUP_REF wins over the saved env file, and a missing worker
# names that ref instead of dying as a bare curl 404.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

fns="$(awk '
  /^persist_setup_ref\(\)/ {p=1}
  /^apply_explicit_setup_ref\(\)/ {p=1}
  /^download\(\)/ {p=1}
  p {print}
  p && /^}$/ {print ""; p=0}
' "$ROOT/vps-init.sh")"
[[ -n "$fns" ]]

ENV_FILE="$tmp/bootstrap.env"
printf 'VPS_USER=%q\nVPS_SETUP_REF=%q\n' maha old-pr-branch > "$ENV_FILE"
chmod 600 "$ENV_FILE"
VPS_SETUP_REF_EXPLICIT=1 \
VPS_SETUP_REF_REQUESTED=v1.0.0 \
VPS_SETUP_REF=old-pr-branch \
ENV_FILE="$ENV_FILE" \
bash -c "$fns"$'\n''apply_explicit_setup_ref'
grep -q "VPS_SETUP_REF=v1.0.0" "$ENV_FILE"
if grep -q 'old-pr-branch' "$ENV_FILE"; then
    echo "FAIL: saved ref was not replaced" >&2
    exit 1
fi
echo "PASS: explicit VPS_SETUP_REF replaces and is saved"

printf 'VPS_SETUP_REF=%q\n' old-pr-branch > "$ENV_FILE"
VPS_SETUP_REF_EXPLICIT=0 \
VPS_SETUP_REF=old-pr-branch \
ENV_FILE="$ENV_FILE" \
bash -c "$fns"$'\n''apply_explicit_setup_ref'
grep -q "VPS_SETUP_REF=old-pr-branch" "$ENV_FILE"
echo "PASS: without an explicit ref the saved value is kept"

mkdir -p "$tmp/bin"
cat > "$tmp/bin/curl" <<'EOF'
#!/bin/bash
exit 22
EOF
chmod 755 "$tmp/bin/curl"
set +e
msg="$(PATH="$tmp/bin:$PATH" VPS_SETUP_REF=old-pr-branch BASE="https://example.invalid/old-pr-branch" ENV_FILE="$ENV_FILE" \
    bash -c "$fns"$'\n''download missing.sh "$ENV_FILE.download"' 2>&1)"
rc=$?
set -e
[[ "$rc" -ne 0 ]]
printf '%s\n' "$msg" | grep -q "VPS_SETUP_REF='old-pr-branch'"
printf '%s\n' "$msg" | grep -q 'sudo env VPS_SETUP_REF='
echo "PASS: missing worker names the ref and how to change it"

# The effective ref is printed only after saved settings are applied.
init_text="$(cat "$ROOT/vps-init.sh")"
print_at="$(printf '%s\n' "$init_text" | awk '/echo "=== VPSsetup:/{print NR; exit}')"
apply_at="$(printf '%s\n' "$init_text" | awk '/^apply_explicit_setup_ref$/{print NR; exit}')"
[[ -n "$print_at" && -n "$apply_at" && "$print_at" -gt "$apply_at" ]]
echo "PASS: effective ref is printed after it is loaded"
