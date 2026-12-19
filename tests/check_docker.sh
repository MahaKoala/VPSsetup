#!/usr/bin/env bash
# Official Docker Engine is opt-in, idempotent, and never opens TCP 2375.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

extract_fns() {
    local file="$1" prefix="$2"
    awk -v prefix="$prefix" '
        $0 ~ "^" prefix "[A-Za-z0-9_]*\\(\\)" {p=1}
        p {print}
        p && /^}$/ {print ""; p=0}
    ' "$file"
}

write_script() {
    local dest="$1" fns="$2" body="$3"
    {
        printf '%s\n' '#!/bin/bash' 'set -euo pipefail'
        printf '%s\n' "$fns"
        printf '%s\n' "$body"
    } > "$dest"
    chmod +x "$dest"
}

fail() {
    echo "FAIL: $*" >&2
    exit 1
}

grep -q 'INSTALL_DOCKER="${INSTALL_DOCKER:-0}"' "$ROOT/bootstrap.env"
grep -q 'INSTALL_DOCKER="0"' "$ROOT/cloud-init.yaml"
grep -q -- '--docker' "$ROOT/vps-init.sh"
grep -q -- '--no-docker' "$ROOT/vps-init.sh"
grep -q 'download.docker.com/linux' "$ROOT/vps-bootstrap.sh"
grep -q 'docker-ce-cli' "$ROOT/vps-bootstrap.sh"
grep -q 'containerd.io' "$ROOT/vps-bootstrap.sh"
grep -q 'docker-buildx-plugin' "$ROOT/vps-bootstrap.sh"
grep -q 'docker-compose-plugin' "$ROOT/vps-bootstrap.sh"
grep -q 'vps_docker_install' "$ROOT/vps-bootstrap.sh"
grep -q 'vps_docker_check' "$ROOT/VerifyChecklist.sh"
grep -q 'intentionally disabled' "$ROOT/VerifyChecklist.sh"
if grep -E 'apt(-get)?[[:space:]]+install[[:space:]]+.*docker\.io' "$ROOT/vps-bootstrap.sh"; then
    fail "bootstrap still installs distro docker.io"
fi
if grep -RInE '0\.0\.0\.0:237[56]|tcp://[^[:space:]]*:237[56]|-H[[:space:]]+tcp://' \
    "$ROOT"/*.sh "$ROOT"/lib/*.sh "$ROOT"/bootstrap.env "$ROOT"/cloud-init.yaml; then
    fail "a Docker TCP listener is configured"
fi
grep -q 'Coolify' "$ROOT/README.md"
grep -q 'Dokploy' "$ROOT/README.md"
grep -q 'ALLOW_HTTP_HTTPS' "$ROOT/README.md"
grep -q '2375' "$ROOT/README.md"
echo "PASS: Docker defaults off, official packages are named, and TCP 2375 is not configured"

parser="$(extract_fns "$ROOT/vps-init.sh" vps_apply_cli_flags)"
[[ -n "$parser" ]]
write_script "$tmp/parse.sh" "$parser" '
unset INSTALL_DOCKER
vps_apply_cli_flags --docker
printf "on=%s\n" "$INSTALL_DOCKER"
vps_apply_cli_flags --no-docker
printf "off=%s\n" "$INSTALL_DOCKER"
vps_apply_cli_flags --skip-docker
printf "skip=%s\n" "$INSTALL_DOCKER"
vps_apply_cli_flags --no-docker --docker --ignored
printf "last=%s\n" "$INSTALL_DOCKER"
unset INSTALL_DOCKER
vps_apply_cli_flags --ignored
if [[ -n "${INSTALL_DOCKER+x}" ]]; then
    echo "unknown flag set INSTALL_DOCKER" >&2
    exit 1
fi
printf "unknown=unset\n"
'
out="$(bash "$tmp/parse.sh")"
[[ "$out" == $'on=1\noff=0\nskip=0\nlast=1\nunknown=unset' ]]
echo "PASS: --docker enables, --no-docker and --skip-docker disable, unknown flags are ignored"

bootstrap_fns="$(extract_fns "$ROOT/vps-bootstrap.sh" vps_docker_)"
[[ -n "$bootstrap_fns" ]]
if ! grep -q 'vps_docker_install()' <<<"$bootstrap_fns"; then
    fail "vps_docker_install was not extracted"
fi

make_fakes() {
    local bin="$1"
    mkdir -p "$bin"
    cat > "$bin/dpkg" <<'EOF'
#!/bin/bash
if [[ "${1:-}" == "--print-architecture" ]]; then
    printf '%s\n' "${FAKE_ARCH:-amd64}"
    exit 0
fi
exit 0
EOF
    cat > "$bin/dpkg-query" <<'EOF'
#!/bin/bash
pkg="${*: -1}"
case " ${DOCKER_INSTALLED_CONFLICTS:-} " in
    *" ${pkg} "*) printf 'install ok installed\n'; exit 0 ;;
esac
exit 1
EOF
    cat > "$bin/apt-get" <<'EOF'
#!/bin/bash
echo "$*" >> "${APT_LOG:?}"
if [[ "${APT_FAIL:-0}" == 1 && "$*" == *docker-ce* ]]; then
    exit 1
fi
exit 0
EOF
    cat > "$bin/curl" <<'EOF'
#!/bin/bash
url=""
out=""
args=("$@")
i=0
while [[ $i -lt ${#args[@]} ]]; do
    case "${args[$i]}" in
        -o)
            out="${args[$((i + 1))]}"
            i=$((i + 2))
            ;;
        --retry|--connect-timeout|--max-time|--retry-delay)
            i=$((i + 2))
            ;;
        -*) i=$((i + 1)) ;;
        *) url="${args[$i]}"; i=$((i + 1)) ;;
    esac
done
printf '%s\n' "$url" >> "${CURL_LOG:?}"
[[ -n "$out" ]] || exit 1
printf 'fake-docker-gpg\n' > "$out"
EOF
    cat > "$bin/systemctl" <<'EOF'
#!/bin/bash
if [[ -n "${SYSTEMCTL_LOG:-}" ]]; then
    echo "$*" >> "$SYSTEMCTL_LOG"
fi
if [[ "${1:-}" == "is-active" ]]; then
    unit="${2:-}"
    [[ "$unit" == "--quiet" ]] && unit="${3:-}"
    case "$unit" in
        containerd.service) [[ "${CONTAINERD_ACTIVE:-1}" == 1 ]] ;;
        docker.service) [[ "${DOCKER_ACTIVE:-1}" == 1 ]] ;;
        *) exit 1 ;;
    esac
    exit
fi
exit 0
EOF
    cat > "$bin/ps" <<'EOF'
#!/bin/bash
if [[ "$*" == *-p\ 1* ]]; then
    printf '%s\n' "${FAKE_PID1:-tini}"
    exit 0
fi
exec /bin/ps "$@"
EOF
    cat > "$bin/id" <<'EOF'
#!/bin/bash
user="${VPS_USER:-maha}"
if [[ "${1:-}" == "-nG" ]]; then
    [[ "${2:-}" == "$user" ]] || exit 1
    printf '%s\n' "${FAKE_GROUPS:-$user sudo}"
    exit 0
fi
[[ "${1:-}" == "$user" ]] || exit 1
exit 0
EOF
    cat > "$bin/getent" <<'EOF'
#!/bin/bash
if [[ "${1:-}" == "group" && "${2:-}" == "docker" ]]; then
    if [[ -n "${DOCKER_GROUP_FILE:-}" && -f "$DOCKER_GROUP_FILE" ]]; then
        printf 'docker:x:999:\n'
        exit 0
    fi
    if [[ "${FAKE_DOCKER_GROUP:-1}" == 1 ]]; then
        printf 'docker:x:999:\n'
        exit 0
    fi
    exit 2
fi
exit 2
EOF
    cat > "$bin/groupadd" <<'EOF'
#!/bin/bash
echo "$*" >> "${GROUPADD_LOG:?}"
[[ -n "${DOCKER_GROUP_FILE:-}" ]] || exit 1
printf 'created\n' > "$DOCKER_GROUP_FILE"
EOF
    cat > "$bin/usermod" <<'EOF'
#!/bin/bash
echo "$*" >> "${USERMOD_LOG:?}"
exit 0
EOF
    cat > "$bin/docker" <<'EOF'
#!/bin/bash
if [[ "${1:-}" == "compose" && "${2:-}" == "version" ]]; then
    [[ "${DOCKER_COMPOSE_OK:-1}" == 1 ]] || exit 1
    echo "Docker Compose version v2.0.0"
    exit 0
fi
if [[ "${1:-}" == "buildx" && "${2:-}" == "version" ]]; then
    [[ "${DOCKER_BUILDX_OK:-1}" == 1 ]] || exit 1
    echo "github.com/docker/buildx v0.0.0"
    exit 0
fi
echo "Docker version 29.0.0"
EOF
    cat > "$bin/containerd" <<'EOF'
#!/bin/bash
echo "containerd github.com/containerd/containerd"
EOF
    cat > "$bin/ss" <<'EOF'
#!/bin/bash
printf '%s\n' "${FAKE_SS:-LISTEN 0 128 0.0.0.0:22 0.0.0.0:*}"
EOF
    cat > "$bin/tr" <<'EOF'
#!/bin/bash
exec /usr/bin/tr "$@"
EOF
    cat > "$bin/grep" <<'EOF'
#!/bin/bash
exec /usr/bin/grep "$@"
EOF
    chmod +x "$bin"/*
}

make_fakes "$tmp/fake"

write_os() {
    local dest="$1" id="$2" version="$3" codename="$4" like="${5:-}" ubuntu="${6:-}"
    {
        printf 'ID=%s\n' "$id"
        printf 'VERSION_ID=%s\n' "$version"
        printf 'VERSION_CODENAME=%s\n' "$codename"
        if [[ -n "$like" ]]; then
            printf 'ID_LIKE=%s\n' "$like"
        fi
        if [[ -n "$ubuntu" ]]; then
            printf 'UBUNTU_CODENAME=%s\n' "$ubuntu"
        fi
    } > "$dest"
}

run_docker() {
    local body="$1"
    write_script "$tmp/docker-run.sh" "$bootstrap_fns" "$body"
    : > "$tmp/apt.log"
    : > "$tmp/curl.log"
    : > "$tmp/systemctl.log"
    : > "$tmp/groupadd.log"
    : > "$tmp/usermod.log"
    PATH="$tmp/fake:$PATH" \
    APT_LOG="$tmp/apt.log" \
    CURL_LOG="$tmp/curl.log" \
    SYSTEMCTL_LOG="$tmp/systemctl.log" \
    GROUPADD_LOG="$tmp/groupadd.log" \
    USERMOD_LOG="$tmp/usermod.log" \
    DOCKER_GROUP_FILE="$tmp/docker-group" \
    VPS_DOCKER_KEYRING="$tmp/docker.asc" \
    VPS_DOCKER_LIST="$tmp/docker.sources" \
    VPS_DOCKER_LEGACY_LIST="$tmp/docker.list" \
    VPS_DOCKER_DAEMON_JSON="$tmp/daemon.json" \
    VPS_DOCKER_DROPIN_DIR="$tmp/dropin" \
    VPS_DOCKER_POLICY_RCD="$tmp/policy-rc.d" \
    VPS_SYSTEMD_RUN_DIR="${VPS_SYSTEMD_RUN_DIR:-$tmp/no-such-systemd}" \
    OS_RELEASE_FILE="${OS_RELEASE_FILE:-$tmp/os-release}" \
    VPS_USER="${VPS_USER:-maha}" \
    FAKE_ARCH="${FAKE_ARCH:-amd64}" \
    FAKE_PID1="${FAKE_PID1:-tini}" \
    FAKE_DOCKER_GROUP="${FAKE_DOCKER_GROUP:-0}" \
    DOCKER_INSTALLED_CONFLICTS="${DOCKER_INSTALLED_CONFLICTS:-}" \
    APT_FAIL="${APT_FAIL:-0}" \
        bash "$tmp/docker-run.sh"
}

write_os "$tmp/os-release" ubuntu 24.04 noble
run_docker 'INSTALL_DOCKER=0 vps_docker_install'
[[ ! -s "$tmp/apt.log" ]]
[[ ! -s "$tmp/curl.log" ]]
[[ ! -e "$tmp/docker.sources" ]]
echo "PASS: INSTALL_DOCKER=0 skips apt, the Docker repo, and service changes"

expect_repo() {
    local id="$1" version="$2" codename="$3" arch="$4" family="$5" like="${6:-}" ubuntu="${7:-}"
    local suite="$codename"
    if [[ -n "$ubuntu" ]]; then
        suite="$ubuntu"
    fi
    mkdir -p "$tmp/systemd-on"
    rm -f "$tmp/docker.sources" "$tmp/docker.asc" "$tmp/docker-group"
    write_os "$tmp/os-release" "$id" "$version" "$codename" "$like" "$ubuntu"
    FAKE_ARCH="$arch" \
    VPS_SYSTEMD_RUN_DIR="$tmp/systemd-on" \
    FAKE_PID1=systemd \
        run_docker 'INSTALL_DOCKER=1 vps_docker_install'
    grep -qx "https://download.docker.com/linux/${family}/gpg" "$tmp/curl.log"
    grep -q "install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin" "$tmp/apt.log"
    grep -q "URIs: https://download.docker.com/linux/${family}" "$tmp/docker.sources"
    grep -q "Suites: ${suite}" "$tmp/docker.sources"
    grep -q "Architectures: ${arch}" "$tmp/docker.sources"
    grep -q "Signed-By: $tmp/docker.asc" "$tmp/docker.sources"
    [[ "$(<"$tmp/docker.asc")" == "fake-docker-gpg" ]]
    grep -qx 'enable --now containerd.service' "$tmp/systemctl.log"
    grep -qx 'enable --now docker.service' "$tmp/systemctl.log"
    grep -q -- '-aG docker maha' "$tmp/usermod.log"
    [[ ! -e "$tmp/policy-rc.d" ]]
}

mkdir -p "$tmp/systemd-on"
expect_repo ubuntu 22.04 jammy amd64 ubuntu
echo "PASS: Ubuntu 22.04 jammy amd64 uses the official Ubuntu Docker repo"
expect_repo ubuntu 24.04 noble amd64 ubuntu
echo "PASS: Ubuntu 24.04 noble amd64 uses the official Ubuntu Docker repo"
expect_repo ubuntu 26.04 resolute arm64 ubuntu
echo "PASS: Ubuntu 26.04 resolute arm64 uses the official Ubuntu Docker repo"
expect_repo debian 12 bookworm amd64 debian
echo "PASS: Debian 12 bookworm amd64 uses the official Debian Docker repo"
expect_repo debian 13 trixie arm64 debian
echo "PASS: Debian 13 trixie arm64 uses the official Debian Docker repo"
expect_repo linuxmint 24.04 virginia amd64 ubuntu ubuntu noble
grep -q 'Suites: noble' "$tmp/docker.sources"
grep -q 'linux/ubuntu/gpg' "$tmp/curl.log"
echo "PASS: an Ubuntu derivative uses UBUNTU_CODENAME and the Ubuntu Docker repo"

write_os "$tmp/os-release" ubuntu 24.04 noble
printf 'deb [arch=amd64] https://download.docker.com/linux/ubuntu noble stable\n' > "$tmp/docker.list"
FAKE_ARCH=amd64 VPS_SYSTEMD_RUN_DIR="$tmp/systemd-on" FAKE_PID1=systemd \
    run_docker 'INSTALL_DOCKER=1 vps_docker_install'
[[ ! -e "$tmp/docker.list" ]]
first="$(cat "$tmp/docker.sources")"
FAKE_ARCH=amd64 VPS_SYSTEMD_RUN_DIR="$tmp/systemd-on" FAKE_PID1=systemd FAKE_DOCKER_GROUP=1 \
    run_docker 'INSTALL_DOCKER=1 vps_docker_install'
[[ "$first" == "$(cat "$tmp/docker.sources")" ]]
echo "PASS: re-running replaces a legacy docker.list and writes the same deb822 source"

rm -f "$tmp/docker-group"
: > "$tmp/groupadd.log"
write_os "$tmp/os-release" ubuntu 24.04 noble
FAKE_ARCH=amd64 VPS_SYSTEMD_RUN_DIR="$tmp/no-such-systemd" FAKE_PID1=tini FAKE_DOCKER_GROUP=0 \
    run_docker 'INSTALL_DOCKER=1 vps_docker_install' | tee "$tmp/nosystemd.out"
grep -q 'systemd is not active' "$tmp/nosystemd.out"
grep -q 'policy-rc.d' "$tmp/nosystemd.out"
[[ ! -s "$tmp/systemctl.log" ]]
[[ ! -e "$tmp/policy-rc.d" ]]
[[ "$(grep -c . "$tmp/groupadd.log")" == 1 ]]
FAKE_ARCH=amd64 VPS_SYSTEMD_RUN_DIR="$tmp/no-such-systemd" FAKE_PID1=tini FAKE_DOCKER_GROUP=0 \
    run_docker 'INSTALL_DOCKER=1 vps_docker_install'
[[ ! -s "$tmp/groupadd.log" ]]
echo "PASS: without systemd, services are skipped, policy-rc.d is not left behind, and the docker group is created once"

write_os "$tmp/os-release" ubuntu 24.04 noble
DOCKER_INSTALLED_CONFLICTS="docker.io docker-doc docker-compose docker-compose-v2 podman-docker containerd runc" \
FAKE_ARCH=amd64 VPS_SYSTEMD_RUN_DIR="$tmp/systemd-on" FAKE_PID1=systemd FAKE_DOCKER_GROUP=1 \
    run_docker 'INSTALL_DOCKER=1 vps_docker_install'
remove_line="$(grep 'remove -y' "$tmp/apt.log")"
for pkg in docker.io docker-doc docker-compose docker-compose-v2 podman-docker containerd runc; do
    [[ "$remove_line" == *"$pkg"* ]] || fail "conflict $pkg was not removed"
done
echo "PASS: installed legacy packages are removed before Docker Engine"

write_os "$tmp/os-release" ubuntu 24.04 noble
FAKE_ARCH=amd64 VPS_SYSTEMD_RUN_DIR="$tmp/systemd-on" FAKE_PID1=systemd FAKE_DOCKER_GROUP=1 \
    run_docker 'INSTALL_DOCKER=1 vps_docker_install'
if grep -q 'remove -y' "$tmp/apt.log"; then
    fail "apt-get remove ran when no conflicting package was installed"
fi
echo "PASS: absent conflicting packages are not removed and do not fail the run"

rm -f "$tmp/docker.sources" "$tmp/docker.asc"
write_os "$tmp/os-release" ubuntu 20.04 focal
set +e
FAKE_ARCH=amd64 run_docker 'INSTALL_DOCKER=1 vps_docker_install' >"$tmp/old.out" 2>"$tmp/old.err"
rc=$?
set -e
[[ "$rc" != 0 ]]
grep -q '22.04' "$tmp/old.err"
[[ ! -e "$tmp/docker.sources" ]]
echo "PASS: Ubuntu 20.04 is refused for the official Docker repo"

rm -f "$tmp/docker.sources"
write_os "$tmp/os-release" debian 11 bullseye
set +e
FAKE_ARCH=amd64 run_docker 'INSTALL_DOCKER=1 vps_docker_install' >"$tmp/deb11.out" 2>"$tmp/deb11.err"
rc=$?
set -e
[[ "$rc" != 0 ]]
grep -q 'Debian 12' "$tmp/deb11.err"
echo "PASS: Debian 11 is refused for the official Docker repo"

rm -f "$tmp/docker.sources"
write_os "$tmp/os-release" ubuntu 24.04 noble
set +e
FAKE_ARCH=i386 run_docker 'INSTALL_DOCKER=1 vps_docker_install' >"$tmp/arch.out" 2>"$tmp/arch.err"
rc=$?
set -e
[[ "$rc" != 0 ]]
grep -q 'amd64 and arm64' "$tmp/arch.err"
echo "PASS: architectures other than amd64 and arm64 are refused"

printf '%s\n' '{"hosts":["unix:///var/run/docker.sock","tcp://0.0.0.0:2375"]}' > "$tmp/daemon.json"
write_os "$tmp/os-release" ubuntu 24.04 noble
set +e
FAKE_ARCH=amd64 run_docker 'INSTALL_DOCKER=1 vps_docker_install' >"$tmp/tcp.out" 2>"$tmp/tcp.err"
rc=$?
set -e
[[ "$rc" != 0 ]]
grep -q '2375' "$tmp/tcp.err"
if grep -q 'docker-ce' "$tmp/apt.log"; then
    fail "Docker packages were installed while TCP 2375 was configured"
fi
rm -f "$tmp/daemon.json"
mkdir -p "$tmp/dropin"
printf '%s\n' '[Service]' 'ExecStart=' 'ExecStart=/usr/bin/dockerd -H tcp://127.0.0.1:2375' > "$tmp/dropin/tcp.conf"
set +e
FAKE_ARCH=amd64 run_docker 'INSTALL_DOCKER=1 vps_docker_install' >"$tmp/drop.out" 2>"$tmp/drop.err"
rc=$?
set -e
[[ "$rc" != 0 ]]
grep -q '2375' "$tmp/drop.err"
rm -rf "$tmp/dropin"
printf '%s\n' '{"hosts":["tcp://0.0.0.0:2376"]}' > "$tmp/daemon.json"
set +e
FAKE_ARCH=amd64 run_docker 'INSTALL_DOCKER=1 vps_docker_install' >"$tmp/tls.out" 2>"$tmp/tls.err"
rc=$?
set -e
[[ "$rc" != 0 ]]
grep -q '2376' "$tmp/tls.err"
if grep -q 'docker-ce' "$tmp/apt.log"; then
    fail "Docker packages were installed while TCP 2376 was configured"
fi
rm -f "$tmp/daemon.json"
echo "PASS: an existing TCP 2375 or 2376 listener aborts the install before packages change"

check_fns="$(extract_fns "$ROOT/VerifyChecklist.sh" vps_docker_)"
check_fns+=$'\n'"$(extract_fns "$ROOT/VerifyChecklist.sh" vps_tui_systemd_active)"
[[ -n "$check_fns" ]]
write_script "$tmp/check.sh" "$check_fns" '
section() { printf "SECTION %s\n" "$*"; }
ok() { CHK_OK=$((CHK_OK+1)); printf "OK %s\n" "$*"; }
fail() { CHK_FAIL=$((CHK_FAIL+1)); printf "FAIL %s\n" "$*"; }
warn() { CHK_WARN=$((CHK_WARN+1)); printf "WARN %s\n" "$*"; }
CHK_OK=0
CHK_FAIL=0
CHK_WARN=0
vps_docker_check
printf "tally ok=%s warn=%s fail=%s\n" "$CHK_OK" "$CHK_WARN" "$CHK_FAIL"
'

checklist_run() {
    PATH="$1" \
    VPS_SYSTEMD_RUN_DIR="${2}" \
    INSTALL_DOCKER="${3-}" \
    VPS_USER="${4:-maha}" \
    FAKE_PID1="${5:-tini}" \
    FAKE_GROUPS="${6:-maha sudo}" \
    DOCKER_COMPOSE_OK="${7:-1}" \
    DOCKER_BUILDX_OK="${8:-1}" \
    CONTAINERD_ACTIVE="${9:-1}" \
    DOCKER_ACTIVE="${10:-1}" \
    FAKE_SS="${11:-}" \
        /bin/bash "$tmp/check.sh"
}

disabled="$(checklist_run "$tmp/fake" "$tmp/no-such-systemd" 0)"
grep -q 'intentionally disabled' <<<"$disabled"
grep -q 'tally ok=1 warn=0 fail=0' <<<"$disabled"
if grep -q '^FAIL ' <<<"$disabled"; then
    fail "INSTALL_DOCKER=0 reported a failure"
fi
unset_out="$(PATH="$tmp/fake" VPS_SYSTEMD_RUN_DIR="$tmp/no-such-systemd" VPS_USER=maha /bin/bash "$tmp/check.sh")"
grep -q 'intentionally disabled' <<<"$unset_out"
grep -q 'tally ok=1 warn=0 fail=0' <<<"$unset_out"
echo "PASS: checklist reports Docker as intentionally disabled when INSTALL_DOCKER is 0 or unset"

mkdir -p "$tmp/empty"
missing="$(checklist_run "$tmp/empty" "$tmp/no-such-systemd" 1)"
grep -q 'FAIL docker missing' <<<"$missing"
grep -q 'FAIL containerd missing' <<<"$missing"
grep -q 'docker compose version failed' <<<"$missing"
grep -q 'docker buildx version failed' <<<"$missing"
grep -q 'tally ok=1 warn=0 fail=5' <<<"$missing"
echo "PASS: checklist fails missing Docker tools when INSTALL_DOCKER=1 and skips services without systemd"

present="$(
    PATH="$tmp/fake" \
    VPS_SYSTEMD_RUN_DIR="$tmp/systemd-on" \
    INSTALL_DOCKER=1 \
    VPS_USER=maha \
    FAKE_PID1=systemd \
    FAKE_GROUPS="maha sudo docker" \
    CONTAINERD_ACTIVE=1 \
    DOCKER_ACTIVE=1 \
        /bin/bash "$tmp/check.sh"
)"
grep -q 'OK docker present' <<<"$present"
grep -q 'OK containerd present' <<<"$present"
grep -q 'docker compose version works' <<<"$present"
grep -q 'docker buildx version works' <<<"$present"
grep -q 'containerd.service active' <<<"$present"
grep -q 'docker.service active' <<<"$present"
grep -q 'maha is in the docker group' <<<"$present"
grep -q '2375 and 2376 are closed' <<<"$present"
grep -q 'tally ok=8 warn=0 fail=0' <<<"$present"
echo "PASS: checklist passes binaries, compose, buildx, both services, and group membership"

nogroup="$(checklist_run "$tmp/fake" "$tmp/systemd-on" 1 maha systemd "maha sudo")"
grep -q 'not in the docker group' <<<"$nogroup"
grep -q 'fail=1' <<<"$nogroup"
echo "PASS: checklist fails when the admin user is outside the docker group"

down="$(
    PATH="$tmp/fake" \
    VPS_SYSTEMD_RUN_DIR="$tmp/systemd-on" \
    INSTALL_DOCKER=1 \
    VPS_USER=maha \
    FAKE_PID1=systemd \
    FAKE_GROUPS="maha sudo docker" \
    CONTAINERD_ACTIVE=0 \
    DOCKER_ACTIVE=0 \
        /bin/bash "$tmp/check.sh"
)"
grep -q 'containerd.service is not active' <<<"$down"
grep -q 'docker.service is not active' <<<"$down"
echo "PASS: checklist fails when containerd or docker is inactive under systemd"

ssbin="$tmp/ssbin"
mkdir -p "$ssbin"
cp "$tmp/fake/ss" "$ssbin/ss"
open_port="$(
    PATH="$ssbin:$tmp/fake" \
    VPS_SYSTEMD_RUN_DIR="$tmp/no-such-systemd" \
    INSTALL_DOCKER=1 \
    VPS_USER=maha \
    FAKE_GROUPS="maha sudo docker" \
    FAKE_SS="LISTEN 0 128 0.0.0.0:2375 0.0.0.0:*" \
        /bin/bash "$tmp/check.sh"
)"
grep -q '2375 or 2376 is listening' <<<"$open_port"
tls_port="$(
    PATH="$ssbin:$tmp/fake" \
    VPS_SYSTEMD_RUN_DIR="$tmp/no-such-systemd" \
    INSTALL_DOCKER=1 \
    VPS_USER=maha \
    FAKE_GROUPS="maha sudo docker" \
    FAKE_SS="LISTEN 0 128 0.0.0.0:2376 0.0.0.0:*" \
        /bin/bash "$tmp/check.sh"
)"
grep -q '2375 or 2376 is listening' <<<"$tls_port"
closed_port="$(
    PATH="$ssbin:$tmp/fake" \
    VPS_SYSTEMD_RUN_DIR="$tmp/no-such-systemd" \
    INSTALL_DOCKER=1 \
    VPS_USER=maha \
    FAKE_GROUPS="maha sudo docker" \
    FAKE_SS="LISTEN 0 128 0.0.0.0:22 0.0.0.0:*" \
        /bin/bash "$tmp/check.sh"
)"
grep -q '2375 and 2376 are closed' <<<"$closed_port"
if grep -q 'is listening' <<<"$closed_port"; then
    fail "port 22 was treated as a Docker TCP socket"
fi
echo "PASS: checklist fails an open Docker TCP 2375 or 2376 listener and accepts a closed port"

echo "ALL DOCKER CHECKS PASSED"
