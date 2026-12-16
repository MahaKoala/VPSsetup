#!/usr/bin/env bash
# Saved BREW_PACKAGES rewrite tldr -> tealdeer, and checklist command names.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

rewrite() {
    printf '%s' "$1" | sed -E 's/(^|[[:space:]])tldr([[:space:]]|$)/\1tealdeer\2/g'
}

grep -F 's/(^|[[:space:]])tldr([[:space:]]|$)/\1tealdeer\2/g' "$ROOT/vps-bootstrap.sh" >/dev/null
[[ "$(rewrite 'starship eza tldr zoxide')" == "starship eza tealdeer zoxide" ]]
[[ "$(rewrite 'tldr')" == "tealdeer" ]]
[[ "$(rewrite 'tldr zoxide tldr')" == "tealdeer zoxide tealdeer" ]]
[[ "$(rewrite 'tealdeer')" == "tealdeer" ]]
[[ "$(rewrite 'notldr')" == "notldr" ]]
echo "PASS: tldr is rewritten only as its own package word"

persist="$(awk '
  /^persist_env_assignment\(\)/ {p=1}
  p {print}
  p && /^}$/ {exit}
' "$ROOT/vps-bootstrap.sh")"
[[ -n "$persist" ]]
env_file="$tmp/bootstrap.env"
cat > "$env_file" <<'EOF'
# keep me
OTHER=1
BREW_PACKAGES="starship tldr go"
BREW_PACKAGES=starship\ tldr\ go
EOF
fixed="$(rewrite 'starship tldr go')"
bash -c "set -euo pipefail"$'\n'"$persist"$'\n''persist_env_assignment "$1" BREW_PACKAGES "$2"' _ "$env_file" "$fixed"
[[ "$(grep -c '^BREW_PACKAGES=' "$env_file")" == 1 ]]
grep -q '^OTHER=1$' "$env_file"
sourced="$(bash -c 'set -euo pipefail; source "$1"; printf "%s\n" "$BREW_PACKAGES"' _ "$env_file")"
[[ "$sourced" == "starship tealdeer go" ]]
echo "PASS: corrected BREW_PACKAGES is saved once"

mapper="$(awk '
  /^brew_leaf_command\(\)/ {p=1}
  p {print}
  p && /^}$/ {exit}
' "$ROOT/VerifyChecklist.sh")"
[[ -n "$mapper" ]]
map_pkg() {
    bash -c "set -euo pipefail"$'\n'"$mapper"$'\n''brew_leaf_command "$1"' _ "$1"
}

declare -A expect=(
    [starship]=starship
    [eza]=eza
    [tealdeer]=tldr
    [zoxide]=zoxide
    [btop]=btop
    [fd]=fd
    [ripgrep]=rg
    [bat]=bat
    [git-delta]=delta
    [lazygit]=lazygit
    [glow]=glow
    [ranger]=ranger
    [jq]=jq
    [yq]=yq
    [fzf]=fzf
    [gh]=gh
    [node]=node
    [oven-sh/bun/bun]=bun
    [pnpm]=pnpm
    [yarn]=yarn
    [go]=go
)
line="$(grep -E '^BREW_PACKAGES=' "$ROOT/bootstrap.env")"
inner="${line#*:-}"
inner="${inner%\"}"
inner="${inner%\}}"
for pkg in $inner; do
    [[ -n "${expect[$pkg]+x}" ]] || { echo "FAIL: $pkg has no command mapping" >&2; exit 1; }
    got="$(map_pkg "$pkg")"
    [[ "$got" == "${expect[$pkg]}" ]] || { echo "FAIL: $pkg -> $got, expected ${expect[$pkg]}" >&2; exit 1; }
done
echo "PASS: default BREW_PACKAGES commands match their formulas"
