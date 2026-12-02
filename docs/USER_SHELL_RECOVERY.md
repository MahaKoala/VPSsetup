# User-shell audit and recovery

## Findings

Audited the standalone shell scripts, `cloud-init.yaml`, the first-run launcher,
and shell scripts inside the bundled statusline archive at base commit
`37e0049a78692dd694860f46a2ad3fa3e5d4f74f`.

| Location | Finding and treatment |
| --- | --- |
| `vps-bootstrap.sh` | Four `sudo -Hiu` sites: the helper, Homebrew installer, package loop, and nvm installer. All now use one `sudo -Hu ... env ... bash -l -s` helper and quoted heredocs. Configuration is passed as distinct environment arguments. |
| `vps-tools.sh` | Its main user block already uses stdin and no `sudo -i`. Corrected the explanation, made failure to enter HOME fatal, and enabled pipeline failure reporting while retaining best-effort optional installs. |
| `VerifyChecklist.sh` | Both checks already omit `sudo -i`. Quote HOME, stop checks when `cd` fails, and pass tool names as positional arguments. |
| `vps-vibecode-crush.sh` | Already uses a quoted heredoc, explicit environment arguments, and `set -Eeuo pipefail` before `cd "$HOME"`. No change needed. |
| `vps-deepseek-superagent.sh` | Uses direct `runuser ... git clone` argv, without a shell command string. No change needed. |
| Other scripts, cloud-init, and bundled statusline scripts | No `sudo -Hiu` command wrappers. Interactive `sudo -iu USER` help text remains valid. |

The reported `cd: too many arguments` and collapsed package loop are consistent
with the extra parsing introduced by `sudo -i`. The
[upstream sudo manual](https://github.com/sudo-project/sudo/blob/main/docs/sudo.man.in)
documents that `-i` constructs a command string for the target login shell. This
does **not** mean ordinary direct `bash -lc` or the kernel strips newlines.
The attachment is a conversation transcript, not a complete raw trace or a
record of the VPS's current state. There is no evidence here that HOME needs
changing, and no reason to delete `cd "$HOME"` throughout `/usr/local/sbin`.

The new bootstrap blocks retain a checked change into HOME. Essential download,
installer, shellenv, and nvm failures now propagate; failed optional brew packages
still produce warnings and allow later packages to run. Package lists split on
whitespace without filename expansion.

Separate pre-existing finding: the tools statusline section is inside the
unprivileged heredoc but describes itself as running as root and uses a nested
`sudo -Hu "$VPS_USER"` without explicitly passing VPS_USER to that shell. It can
misreport the root installation or warn on the second installation. This optional
statusline behavior is outside the bootstrap parsing fix and is not repaired here.

## Validation

Run from the repository root on Linux:

```bash
python3 tests/check_provisioning.py
python3 tests/check_vibecode_crush.py
python3 tests/check_user_shells.py
sudo bash tests/check_user_shells_sudo.sh "$(id -un)"
shellcheck --severity=error ./*.sh
cloud-init schema -c cloud-init.yaml --annotate
```

The mocked suite executes the actual extracted bootstrap helper and heredocs,
redirecting only the absolute brew executable to a fixture. It tests HOME with
spaces, preserved multiline scripts and environment values, empty/multiple/tapped
packages, disabled globbing, optional failures, failed HOME, failed/partial
downloads, installer errors, failed shellenv, nvm reuse and errors, tools pipeline
reporting, and verification quoting. Host profiles are deliberately bypassed in
the mocks. The separate Ubuntu CI integration check uses real sudo and login
Bash from `/root`, verifies identity/HOME/arguments, and checks exit propagation;
it installs nothing and changes no accounts. These are not full VPS provisioning
or live upstream installer tests.

## Resume an interrupted installation

Keep an existing root/provider console open until a second key-based SSH login
works. Review `/etc/vps/bootstrap.env` locally, especially SSH/Tailscale settings
before resuming hardening. Do not publish that file or its contents.

Use the **full tested PR commit SHA** in place of `TESTED_COMMIT_SHA` below. This
downloads and syntax-checks every recovery worker before replacing any installed
worker, backs up the current configuration and workers with private permissions,
then resumes bootstrap, hardening, enabled optional stages, and verification.
It stops at the first failed stage. Swap is not rerun. This deliberately avoids
`vps-init.sh`: existing persisted `VPS_SETUP_REF=main` could otherwise overwrite
the PR workers. The configuration file is reused, not rewritten.

```bash
sudo bash -s -- TESTED_COMMIT_SHA <<'RECOVER'
set -Eeuo pipefail
umask 077
ref="$1"
[[ "$ref" =~ ^[0-9a-f]{40}$ ]] || { echo 'Use the full tested commit SHA' >&2; exit 1; }
config=/etc/vps/bootstrap.env
[[ -r "$config" ]] || { echo "Missing $config" >&2; exit 1; }
stage="$(mktemp -d)"
trap 'rm -rf -- "$stage"' EXIT
base="https://raw.githubusercontent.com/MahaKoala/VPSsetup/$ref"
workers=(vps-bootstrap.sh vps-harden.sh vps-tools.sh VerifyChecklist.sh
         vps-vibecode-crush.sh vps-deepseek-superagent.sh)
for script in "${workers[@]}"; do
    curl -fLsS --retry 3 --connect-timeout 10 --max-time 120 \
        "$base/$script" -o "$stage/$script"
    [[ -s "$stage/$script" ]]
    bash -n "$stage/$script"
done
backup="$(mktemp -d /var/backups/vpssetup-recovery.XXXXXX)"
cp -p -- "$config" "$backup/bootstrap.env"
for script in "${workers[@]}"; do
    if [[ -e "/usr/local/sbin/$script" ]]; then
        cp -p -- "/usr/local/sbin/$script" "$backup/$script"
    fi
done
for script in "${workers[@]}"; do
    install -o root -g root -m 700 "$stage/$script" "/usr/local/sbin/$script"
done
printf 'Saved previous configuration and workers in %s\n' "$backup"
export ENV_FILE="$config"
source "$config"
bash /usr/local/sbin/vps-bootstrap.sh
if [[ "${RUN_HARDEN:-1}" == 1 ]]; then bash /usr/local/sbin/vps-harden.sh; fi
if [[ "${INSTALL_TOOLS:-0}" == 1 ]]; then bash /usr/local/sbin/vps-tools.sh; fi
if [[ "${INSTALL_VIBECODE_CRUSH:-0}" == 1 ]]; then bash /usr/local/sbin/vps-vibecode-crush.sh; fi
if [[ "${STAGE_DEEPSEEK_SUPERAGENT:-0}" == 1 ]]; then bash /usr/local/sbin/vps-deepseek-superagent.sh; fi
bash /usr/local/sbin/VerifyChecklist.sh
RECOVER
```

Do not run the ordinary `main` one-liner again before the fix is merged. Backups
restore script/config files only; they do not undo package or hardening changes.
