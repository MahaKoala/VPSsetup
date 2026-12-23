#!/usr/bin/env bash
# Optional AI harness installers: omp, mini-swe-agent, pi, pi-durable, pi-roam.
# Sourced by vps-tools.sh and by tests. Runs as the admin user.
# HARNESS_SOURCE=upstream (default) tries the official provider, then the
# MahaKoala fork, then the in-repo snapshot. fork and snapshot are explicit
# overrides. PI_ROAM_MODE=manual (default) writes a localhost-only user unit
# and leaves it stopped; auto enables and starts that unit.

vps_harness_st() {
    printf '[STATUS] %s|%s|%s\n' "$1" "$2" "${3:-}"
}

vps_harness_source_ok() {
    case "${1:-}" in
        snapshot|fork|upstream) return 0 ;;
        *) return 1 ;;
    esac
}

vps_pi_roam_mode_ok() {
    case "${1:-}" in
        manual|auto) return 0 ;;
        *) return 1 ;;
    esac
}

vps_harness_share() {
    if [[ -n "${VPS_HARNESS_SHARE:-}" ]]; then
        printf '%s\n' "$VPS_HARNESS_SHARE"
        return 0
    fi
    if [[ -d /usr/local/share/vpssetup/harnesses ]]; then
        printf '%s\n' /usr/local/share/vpssetup/harnesses
        return 0
    fi
    local here
    here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
    printf '%s\n' "$here/harnesses"
}

vps_harness_meta() {
    local name="$1" share
    share="$(vps_harness_share)"
    printf '%s\n' "$share/$name/UPSTREAM.json"
}

vps_harness_json_field() {
    local file="$1" key="$2"
    python3 - "$file" "$key" <<'PY'
import json, sys
data = json.load(open(sys.argv[1], encoding="utf-8"))
value = data.get(sys.argv[2], "")
print("" if value is None else value)
PY
}

# Order of sources for the current HARNESS_SOURCE.
vps_harness_source_order() {
    local mode="${HARNESS_SOURCE:-upstream}"
    case "$mode" in
        snapshot) printf '%s\n' snapshot ;;
        fork) printf '%s\n' fork upstream snapshot ;;
        *) printf '%s\n' upstream fork snapshot ;;
    esac
}

vps_harness_warn_fallback() {
    local harness="$1" failed="$2" next="$3"
    vps_harness_st warn "$harness" "$failed failed; falling back to $next"
}

vps_harness_have_cmd() {
    command -v "$1" >/dev/null 2>&1
}

vps_harness_download() {
    local url="$1" dest="$2"
    curl -fsSL --retry 2 --connect-timeout 10 --max-time 180 "$url" -o "$dest" </dev/null
}

vps_harness_url_ok() {
    local url="$1"
    curl -fsSL --retry 1 --connect-timeout 8 --max-time 30 -o /dev/null "$url" </dev/null
}

vps_omp_asset_name() {
    local arch os musl=0
    os="$(uname -s)"
    arch="$(uname -m)"
    if [[ "$os" != "Linux" ]]; then
        return 1
    fi
    if ldd --version 2>&1 | grep -qi musl; then
        musl=1
    fi
    case "$arch" in
        x86_64|amd64)
            if [[ "$musl" == 1 ]]; then
                printf '%s\n' omp-linux-musl-x64
            else
                printf '%s\n' omp-linux-x64
            fi
            ;;
        aarch64|arm64)
            if [[ "$musl" == 1 ]]; then
                printf '%s\n' omp-linux-musl-arm64
            else
                printf '%s\n' omp-linux-arm64
            fi
            ;;
        *) return 1 ;;
    esac
}

vps_omp_expected_sha() {
    local sums="$1" asset="$2"
    awk -v asset="$asset" '$2==asset {print $1; exit}' "$sums"
}

vps_install_omp_binary_from() {
    local repo="$1" share asset sums expected tmp dest actual
    share="$(vps_harness_share)"
    sums="$share/omp/SHA256SUMS.txt"
    [[ -f "$sums" ]] || sums="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/harnesses/omp/SHA256SUMS.txt"
    [[ -f "$sums" ]] || return 1
    asset="$(vps_omp_asset_name)" || return 1
    expected="$(vps_omp_expected_sha "$sums" "$asset")"
    [[ "$expected" =~ ^[0-9a-f]{64}$ ]] || return 1
    tmp="$(mktemp)"
    if ! vps_harness_download "https://github.com/${repo}/releases/download/v19.8.11/${asset}" "$tmp"; then
        rm -f "$tmp"
        return 1
    fi
    actual="$(sha256sum "$tmp" | awk '{print $1}')"
    if [[ "$actual" != "$expected" ]]; then
        rm -f "$tmp"
        return 1
    fi
    mkdir -p "$HOME/.local/bin"
    dest="$HOME/.local/bin/omp"
    mv "$tmp" "$dest"
    chmod 755 "$dest"
    return 0
}

vps_install_omp_official() {
    local installer
    installer="$(mktemp)"
    if ! vps_harness_download "https://omp.sh/install" "$installer"; then
        rm -f "$installer"
        return 1
    fi
    if ! sh "$installer" --binary --ref v19.8.11 </dev/null; then
        rm -f "$installer"
        return 1
    fi
    rm -f "$installer"
    return 0
}

vps_omp_ready() {
    if [[ -x "$HOME/.local/bin/omp" ]]; then
        "$HOME/.local/bin/omp" --version >/dev/null 2>&1 && return 0
        return 0
    fi
    command -v omp >/dev/null 2>&1
}

vps_try_omp_source() {
    local source="$1"
    case "$source" in
        upstream)
            if vps_install_omp_official && vps_omp_ready; then
                return 0
            fi
            vps_install_omp_binary_from "can1357/oh-my-pi" && vps_omp_ready
            ;;
        fork)
            vps_install_omp_binary_from "MahaKoala/oh-my-pi" && vps_omp_ready
            ;;
        snapshot)
            # Metadata-only snapshot: download the pinned binary and verify
            # SHA256SUMS.txt. Prefer the fork asset, then upstream.
            if vps_install_omp_binary_from "MahaKoala/oh-my-pi" && vps_omp_ready; then
                return 0
            fi
            vps_install_omp_binary_from "can1357/oh-my-pi" && vps_omp_ready
            ;;
        *) return 1 ;;
    esac
}

vps_install_omp() {
    local source prev=""
    export PATH="$HOME/.local/bin:$PATH"
    if vps_omp_ready; then
        vps_harness_st ok omp "already installed"
        return 0
    fi
    for source in $(vps_harness_source_order); do
        if [[ -n "$prev" ]]; then
            vps_harness_warn_fallback omp "$prev" "$source"
        fi
        if vps_try_omp_source "$source"; then
            vps_harness_st ok omp "installed from $source"
            return 0
        fi
        prev="$source"
    done
    vps_harness_st warn omp "install failed from upstream, fork, and snapshot"
    return 1
}

vps_python_ok() {
    local bin="${1:-python3}" ver
    vps_harness_have_cmd "$bin" || return 1
    ver="$("$bin" -c 'import sys; print("%d.%d" % sys.version_info[:2])' 2>/dev/null || true)"
    python3 - "$ver" <<'PY'
import sys
text = sys.argv[1]
try:
    major, minor = [int(part) for part in text.split(".")]
except Exception:
    raise SystemExit(1)
raise SystemExit(0 if (major, minor) >= (3, 10) else 1)
PY
}

vps_mini_ready() {
    command -v mini-swe-agent >/dev/null 2>&1 || command -v mini >/dev/null 2>&1
}

vps_install_mini_from_path() {
    local path="$1"
    [[ -d "$path" && -f "$path/pyproject.toml" ]] || return 1
    if vps_harness_have_cmd uv; then
        uv tool install --from "$path" mini-swe-agent </dev/null && return 0
    fi
    if vps_harness_have_cmd pipx; then
        pipx install "$path" </dev/null && return 0
    fi
    if vps_python_ok python3; then
        mkdir -p "$HOME/.local/share/mini-swe-agent"
        python3 -m venv "$HOME/.local/share/mini-swe-agent/venv" </dev/null || return 1
        "$HOME/.local/share/mini-swe-agent/venv/bin/pip" install "$path" </dev/null || return 1
        mkdir -p "$HOME/.local/bin"
        ln -sfn "$HOME/.local/share/mini-swe-agent/venv/bin/mini-swe-agent" "$HOME/.local/bin/mini-swe-agent"
        ln -sfn "$HOME/.local/share/mini-swe-agent/venv/bin/mini" "$HOME/.local/bin/mini"
        return 0
    fi
    return 1
}

vps_install_mini_from_spec() {
    local spec="$1"
    if vps_harness_have_cmd uv; then
        uv tool install "$spec" </dev/null && return 0
    fi
    if vps_harness_have_cmd pipx; then
        pipx install "$spec" </dev/null && return 0
    fi
    if vps_python_ok python3; then
        mkdir -p "$HOME/.local/share/mini-swe-agent"
        python3 -m venv "$HOME/.local/share/mini-swe-agent/venv" </dev/null || return 1
        "$HOME/.local/share/mini-swe-agent/venv/bin/pip" install "$spec" </dev/null || return 1
        mkdir -p "$HOME/.local/bin"
        ln -sfn "$HOME/.local/share/mini-swe-agent/venv/bin/mini-swe-agent" "$HOME/.local/bin/mini-swe-agent"
        ln -sfn "$HOME/.local/share/mini-swe-agent/venv/bin/mini" "$HOME/.local/bin/mini"
        return 0
    fi
    return 1
}

vps_try_mini_source() {
    local source="$1" share
    share="$(vps_harness_share)"
    case "$source" in
        upstream)
            vps_install_mini_from_spec "mini-swe-agent==3.1.0"
            ;;
        fork)
            vps_harness_url_ok "https://github.com/MahaKoala/mini-swe-agent" || return 1
            vps_install_mini_from_spec "git+https://github.com/MahaKoala/mini-swe-agent.git@v3.1.0"
            ;;
        snapshot)
            vps_install_mini_from_path "$share/mini-swe-agent"
            ;;
        *) return 1 ;;
    esac
}

vps_install_mini_swe_agent() {
    local source prev=""
    export PATH="$HOME/.local/bin:$PATH"
    if vps_mini_ready; then
        vps_harness_st ok mini-swe-agent "already installed"
        return 0
    fi
    if ! vps_python_ok python3 && ! vps_harness_have_cmd uv && ! vps_harness_have_cmd pipx; then
        vps_harness_st warn mini-swe-agent "Python >= 3.10, uv, or pipx is required"
        return 1
    fi
    for source in $(vps_harness_source_order); do
        if [[ -n "$prev" ]]; then
            vps_harness_warn_fallback mini-swe-agent "$prev" "$source"
        fi
        if vps_try_mini_source "$source" && vps_mini_ready; then
            vps_harness_st ok mini-swe-agent "installed from $source"
            return 0
        fi
        prev="$source"
    done
    vps_harness_st warn mini-swe-agent "install failed from upstream, fork, and snapshot"
    return 1
}

vps_node_at_least() {
    local need_major="$1" need_minor="$2" ver major minor
    vps_harness_have_cmd node || return 1
    ver="$(node -v 2>/dev/null || true)"
    ver="${ver#v}"
    major="${ver%%.*}"
    minor="${ver#*.}"
    minor="${minor%%.*}"
    [[ "$major" =~ ^[0-9]+$ && "$minor" =~ ^[0-9]+$ ]] || return 1
    if (( major > need_major )); then
        return 0
    fi
    if (( major == need_major && minor >= need_minor )); then
        return 0
    fi
    return 1
}

vps_pi_ready() {
    if [[ -x "$HOME/.local/bin/pi" ]]; then
        return 0
    fi
    command -v pi >/dev/null 2>&1
}

vps_pi_asset_name() {
    local arch
    arch="$(uname -m)"
    case "$arch" in
        x86_64|amd64) printf '%s\n' pi-linux-x64.tar.gz ;;
        aarch64|arm64) printf '%s\n' pi-linux-arm64.tar.gz ;;
        *) return 1 ;;
    esac
}

vps_pi_expected_sha() {
    local sums="$1" asset="$2"
    awk -v asset="$asset" '$2==asset {print $1; exit}' "$sums"
}

vps_install_pi_binary_from() {
    local repo="$1" share asset sums expected tmp actual extract dest
    share="$(vps_harness_share)"
    sums="$share/pi/SHA256SUMS"
    [[ -f "$sums" ]] || sums="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/harnesses/pi/SHA256SUMS"
    [[ -f "$sums" ]] || return 1
    asset="$(vps_pi_asset_name)" || return 1
    expected="$(vps_pi_expected_sha "$sums" "$asset")"
    [[ "$expected" =~ ^[0-9a-f]{64}$ ]] || return 1
    tmp="$(mktemp)"
    if ! vps_harness_download "https://github.com/${repo}/releases/download/v1.11.0/${asset}" "$tmp"; then
        rm -f "$tmp"
        return 1
    fi
    actual="$(sha256sum "$tmp" | awk '{print $1}')"
    if [[ "$actual" != "$expected" ]]; then
        rm -f "$tmp"
        return 1
    fi
    extract="$(mktemp -d)"
    if ! tar -xzf "$tmp" -C "$extract"; then
        rm -rf "$extract" "$tmp"
        return 1
    fi
    rm -f "$tmp"
    if [[ ! -x "$extract/pi/pi" ]]; then
        rm -rf "$extract"
        return 1
    fi
    dest="$HOME/.local/share/pi-coding-agent"
    rm -rf "$dest"
    mkdir -p "$HOME/.local/share" "$HOME/.local/bin"
    mv "$extract/pi" "$dest"
    rm -rf "$extract"
    ln -sfn "$dest/pi" "$HOME/.local/bin/pi"
    chmod 755 "$dest/pi"
    return 0
}

vps_install_pi_npm() {
    local spec="$1"
    vps_harness_have_cmd npm || return 1
    vps_node_at_least 22 19 || return 1
    mkdir -p "$HOME/.local/bin"
    npm install -g --prefix "$HOME/.local" --ignore-scripts "$spec" </dev/null
}

vps_install_pi_official() {
    local installer
    installer="$(mktemp)"
    if ! vps_harness_download "https://pi.dev/install.sh" "$installer"; then
        rm -f "$installer"
        return 1
    fi
    # The official installer can attach to /dev/tty. Keep it noninteractive.
    if ! PI_INSTALL_ACTION=install sh "$installer" </dev/null; then
        rm -f "$installer"
        return 1
    fi
    rm -f "$installer"
    return 0
}

vps_try_pi_source() {
    local source="$1" share
    share="$(vps_harness_share)"
    case "$source" in
        upstream)
            if vps_install_pi_npm "@earendil-works/pi-coding-agent@1.11.0" && vps_pi_ready; then
                return 0
            fi
            vps_install_pi_official && vps_pi_ready
            ;;
        fork)
            vps_harness_url_ok "https://github.com/MahaKoala/pi" || return 1
            vps_install_pi_npm "git+https://github.com/MahaKoala/pi.git#v1.11.0"
            ;;
        snapshot)
            # Metadata-only snapshot: download the pinned release and verify
            # SHA256SUMS. Prefer the fork asset, then upstream.
            if vps_install_pi_binary_from "MahaKoala/pi" && vps_pi_ready; then
                return 0
            fi
            vps_install_pi_binary_from "earendil-works/pi" && vps_pi_ready
            ;;
        *) return 1 ;;
    esac
}

vps_install_pi() {
    local source prev=""
    export PATH="$HOME/.local/bin:$PATH"
    if vps_pi_ready; then
        vps_harness_st ok pi "already installed"
        return 0
    fi
    for source in $(vps_harness_source_order); do
        if [[ -n "$prev" ]]; then
            vps_harness_warn_fallback pi "$prev" "$source"
        fi
        if vps_try_pi_source "$source" && vps_pi_ready; then
            vps_harness_st ok pi "installed from $source"
            return 0
        fi
        prev="$source"
    done
    vps_harness_st warn pi "install failed from upstream, fork, and snapshot"
    return 1
}

vps_pi_durable_ready() {
    [[ -f "$HOME/.local/share/pi-durable/node_modules/@earendil-works/pi-durable/package.json" ]]
}

vps_install_pi_durable_npm() {
    local spec="$1" dest="$HOME/.local/share/pi-durable"
    vps_harness_have_cmd npm || return 1
    vps_node_at_least 22 19 || return 1
    mkdir -p "$dest"
    if [[ ! -f "$dest/package.json" ]]; then
        cat > "$dest/package.json" <<'EOF'
{
  "name": "pi-durable-local",
  "private": true,
  "description": "Local install of @earendil-works/pi-durable (no CLI)"
}
EOF
    fi
    npm install --prefix "$dest" --ignore-scripts "$spec" </dev/null
}

vps_try_pi_durable_source() {
    local source="$1" share
    share="$(vps_harness_share)"
    case "$source" in
        upstream)
            vps_install_pi_durable_npm "@earendil-works/pi-durable@1.11.0"
            ;;
        fork)
            vps_harness_url_ok "https://github.com/MahaKoala/pi" || return 1
            vps_install_pi_durable_npm "git+https://github.com/MahaKoala/pi.git#v1.11.0"
            ;;
        snapshot)
            # No vendored source tree. Install the pinned package, preferring
            # the fork tarball when that repository is reachable.
            if vps_harness_url_ok "https://github.com/MahaKoala/pi"; then
                vps_install_pi_durable_npm "git+https://github.com/MahaKoala/pi.git#v1.11.0" && return 0
            fi
            vps_install_pi_durable_npm "@earendil-works/pi-durable@1.11.0"
            ;;
        *) return 1 ;;
    esac
}

vps_install_pi_durable() {
    local source prev="" dest="$HOME/.local/share/pi-durable"
    if vps_pi_durable_ready; then
        vps_harness_st ok pi-durable "already installed at $dest"
        return 0
    fi
    for source in $(vps_harness_source_order); do
        if [[ -n "$prev" ]]; then
            vps_harness_warn_fallback pi-durable "$prev" "$source"
        fi
        if vps_try_pi_durable_source "$source" && vps_pi_durable_ready; then
            vps_harness_st ok pi-durable "installed from $source at $dest"
            return 0
        fi
        prev="$source"
    done
    vps_harness_st warn pi-durable "install failed from upstream, fork, and snapshot"
    return 1
}

vps_pi_roam_ready() {
    [[ -x "$HOME/.local/bin/pi-roam" ]] || command -v pi-roam >/dev/null 2>&1
}

vps_install_pi_roam_official() {
    local installer
    installer="$(mktemp)"
    if ! vps_harness_download "https://pi.dev/roam/install.sh" "$installer"; then
        rm -f "$installer"
        return 1
    fi
    # --yes keeps the installer noninteractive. --no-enroll skips Radius.
    # The official roam installer is the supported path. Do not use the
    # unrelated third-party tmux extension published as npm:pi-roam.
    if ! sh "$installer" --yes --no-enroll </dev/null; then
        rm -f "$installer"
        return 1
    fi
    rm -f "$installer"
    return 0
}

vps_install_pi_roam_npm() {
    local spec="$1"
    vps_harness_have_cmd npm || return 1
    mkdir -p "$HOME/.local/bin"
    npm install -g --prefix "$HOME/.local" --ignore-scripts "$spec" </dev/null
}

vps_try_pi_roam_source() {
    local source="$1" share
    share="$(vps_harness_share)"
    case "$source" in
        upstream)
            vps_install_pi_roam_official && vps_pi_roam_ready
            ;;
        fork)
            vps_harness_url_ok "https://github.com/MahaKoala/pi" || return 1
            vps_install_pi_roam_npm "git+https://github.com/MahaKoala/pi.git#v1.11.0"
            ;;
        snapshot)
            # No vendored source tree. Prefer the fork, then the official
            # roam installer pinned by the v1.11.0 metadata.
            if vps_harness_url_ok "https://github.com/MahaKoala/pi"; then
                vps_install_pi_roam_npm "git+https://github.com/MahaKoala/pi.git#v1.11.0" && vps_pi_roam_ready && return 0
            fi
            vps_install_pi_roam_official && vps_pi_roam_ready
            ;;
        *) return 1 ;;
    esac
}

vps_pi_roam_unit_path() {
    printf '%s\n' "$HOME/.config/systemd/user/pi-roam.service"
}

vps_write_pi_roam_unit() {
    local unit bindir
    unit="$(vps_pi_roam_unit_path)"
    mkdir -p "$(dirname "$unit")"
    bindir="$HOME/.local/bin"
    cat > "$unit" <<EOF
[Unit]
Description=Pi Roam localhost only on 127.0.0.1:8799
After=network.target

[Service]
Type=simple
ExecStart=${bindir}/pi-roam server --port 8799
Restart=on-failure
RestartSec=3
Environment=PATH=${bindir}:/usr/local/bin:/usr/bin:/bin

[Install]
WantedBy=default.target
EOF
    chmod 644 "$unit"
}

vps_systemctl_user() {
    local uid
    if ! vps_harness_have_cmd systemctl; then
        return 1
    fi
    uid="$(id -u)"
    if [[ -z "${XDG_RUNTIME_DIR:-}" && -d "/run/user/$uid" ]]; then
        export XDG_RUNTIME_DIR="/run/user/$uid"
    fi
    systemctl --user "$@"
}

vps_apply_pi_roam_mode() {
    local mode="${PI_ROAM_MODE:-manual}"
    vps_write_pi_roam_unit
    if ! vps_pi_roam_mode_ok "$mode"; then
        vps_harness_st warn pi-roam "PI_ROAM_MODE must be manual or auto; using manual"
        mode=manual
    fi
    if ! vps_systemctl_user daemon-reload >/dev/null 2>&1; then
        vps_harness_st warn pi-roam "systemd user bus unavailable; unit written, start pi-roam manually"
        if [[ "$mode" == "auto" ]]; then
            vps_harness_st warn pi-roam "PI_ROAM_MODE=auto could not enable the user service"
        else
            vps_harness_st ok pi-roam "manual mode; unit installed and left stopped"
        fi
        return 0
    fi
    if [[ "$mode" == "auto" ]]; then
        if vps_systemctl_user enable --now pi-roam.service >/dev/null 2>&1; then
            vps_harness_st ok pi-roam "auto mode; localhost user service enabled on 127.0.0.1:8799"
        else
            vps_harness_st warn pi-roam "could not enable pi-roam.service; start it with pi-roam"
        fi
    else
        vps_systemctl_user disable --now pi-roam.service >/dev/null 2>&1 || true
        vps_harness_st ok pi-roam "manual mode; unit installed and left stopped"
    fi
}

vps_install_pi_roam() {
    local source prev=""
    export PATH="$HOME/.local/bin:$PATH"
    if vps_pi_roam_ready; then
        vps_harness_st ok pi-roam "already installed"
        vps_apply_pi_roam_mode
        return 0
    fi
    for source in $(vps_harness_source_order); do
        if [[ -n "$prev" ]]; then
            vps_harness_warn_fallback pi-roam "$prev" "$source"
        fi
        if vps_try_pi_roam_source "$source" && vps_pi_roam_ready; then
            vps_harness_st ok pi-roam "installed from $source"
            vps_apply_pi_roam_mode
            return 0
        fi
        prev="$source"
    done
    vps_harness_st warn pi-roam "install failed from upstream, fork, and snapshot"
    return 1
}

vps_install_selected_harnesses() {
    : "${HARNESS_SOURCE:=upstream}"
    : "${PI_ROAM_MODE:=manual}"
    if ! vps_harness_source_ok "$HARNESS_SOURCE"; then
        vps_harness_st warn harness "HARNESS_SOURCE must be snapshot, fork, or upstream; using upstream"
        HARNESS_SOURCE=upstream
    fi
    if [[ "${INSTALL_OMP:-0}" == 1 ]]; then
        echo "--- omp ---"
        vps_install_omp || true
    fi
    if [[ "${INSTALL_MINI_SWE_AGENT:-0}" == 1 ]]; then
        echo "--- mini-swe-agent ---"
        vps_install_mini_swe_agent || true
    fi
    if [[ "${INSTALL_PI:-0}" == 1 ]]; then
        echo "--- pi ---"
        vps_install_pi || true
    fi
    if [[ "${INSTALL_PI_DURABLE:-0}" == 1 ]]; then
        echo "--- pi-durable ---"
        vps_install_pi_durable || true
    fi
    if [[ "${INSTALL_PI_ROAM:-0}" == 1 ]]; then
        echo "--- pi-roam ---"
        vps_install_pi_roam || true
    fi
}
