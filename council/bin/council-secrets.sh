#!/usr/bin/env bash
# council-secrets.sh: write an env file from one Bitwarden Secrets Manager project.
# Usage: council-secrets.sh <project-id> <output-file>
# Needs /etc/council/bws.token (machine account access token, read-only on that project).
set -Eeuo pipefail
[[ $EUID -eq 0 ]] || { echo "Run as root" >&2; exit 1; }
project="${1:?project id}" out="${2:?output file}"
token_file=/etc/council/bws.token
[[ -s "$token_file" ]] || { echo "Missing $token_file" >&2; exit 1; }
[[ "$(stat -c %a "$token_file")" == "600" ]] || { echo "$token_file must be mode 600" >&2; exit 1; }
umask 077
tmp="$(mktemp "${out}.XXXXXX")"
trap 'rm -f "$tmp"' EXIT
BWS_ACCESS_TOKEN="$(cat "$token_file")" bws secret list "$project" --output env > "$tmp"
[[ -s "$tmp" ]] || { echo "No secrets returned for project $project" >&2; exit 1; }
mv "$tmp" "$out"
trap - EXIT
echo "Wrote $(grep -c '=' "$out") secrets to $out"
