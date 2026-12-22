# NixOS architecture

Declarative VPS configuration for this branch. Services are native NixOS modules and systemd units. A container engine or cluster orchestrator is not part of this configuration.

The directory layout, module discovery, sops wiring, Tailscale and Cloudflare Tunnel modules, secrets bootstrap, and the update half of `scripts/deploy.sh` are derived from [dreamsofcode-io/nixos-vps](https://github.com/dreamsofcode-io/nixos-vps) (Copyright (c) 2026 Dreams of Code). That project is MIT licensed. The license text is in [LICENSES/nixos-vps-MIT.txt](../LICENSES/nixos-vps-MIT.txt).

## Layout

| Path | Role |
| --- | --- |
| `flake.nix` | Pins nixpkgs 26.05, sops-nix, and disko. `nixosConfigurations.vps` reads `settings.nix`. |
| `settings.nix` | Host values: user, keys, password hash, disk, access mode, fail2ban, upgrades. Placeholders only. |
| `configuration.nix` | Imports the machine profile, `modules/`, and `services/`. Asserts an admin password hash and at least one SSH key before a system derivation is built. |
| `vps_configuration.nix` | Hybrid BIOS/UEFI boot, DHCP, and a single-disk disko layout for nixos-anywhere. |
| `lib/import-directory.nix` | Loads every `*.nix` sibling and every subdirectory with a `default.nix`, in filename order. |
| `modules/` | Firewall, SSH lockdown, fail2ban, sops, developer tooling, TUI tools, and optional skillpacks. |
| `skillpacks/` | Vendored first-party skills plus five optional full-parity upstream trees. Pins are in `skillpacks/VERSIONS.tsv`. |
| `services/` | Native Tailscale and Cloudflare Tunnel. |
| `scripts/deploy.sh` | First install with nixos-anywhere, later updates with `nixos-rebuild`. |
| `scripts/bootstrap-secrets.sh` | Creates `secrets/<hostname>.json` for the operator age key and the VPS host key. |
| `justfile` | `bootstrap`, `install`, and `deploy`. |

Add another host by copying `settings.nix` and adding a line next to `nixosConfigurations.vps`.

## First install

nixos-anywhere replaces the disk named in `settings.nix` (`diskDevice`). Confirm the device with `lsblk` on the running system before you install.

| Provider | Device to check |
| --- | --- |
| Hetzner Cloud | often `/dev/sda` |
| DigitalOcean | often `/dev/vda` |
| Vultr | often `/dev/vda` |
| Linode / Akamai | often `/dev/sda` |
| OVH | often `/dev/sda` or `/dev/nvme0n1` |

From a workstation with Nix:

```bash
# yescrypt hash. Paste the result into settings.nix (hashedPassword).
nix run nixpkgs#mkpasswd -- --method=yescrypt

# Put your public key in sshKeys, set diskDevice, then:
just bootstrap vps root@203.0.113.10
just install root@203.0.113.10 vps
```

`just install` runs `scripts/deploy.sh anywhere`. That SSHs to the target as root, then runs nixos-anywhere against `.#vps`. The same command works on the providers above when the machine is a KVM guest that nixos-anywhere can kexec.

`203.0.113.10` is a documentation address. Use the address your provider assigned.

After the first boot, log in as the admin user with the key from `sshKeys`:

```bash
ssh admin@203.0.113.10
```

Later updates do not repartition the disk:

```bash
just deploy admin@203.0.113.10 vps
# or a remote builder:
just deploy admin@203.0.113.10 vps ssh-ng://builder.example
```

`just deploy` matches the reference update flow: build the toplevel, copy it to the host, and `nixos-rebuild switch` there. Root targets omit `sudo`. A builder named `target` builds on the VPS and skips the extra copy.

## SSH lockdown

`ssh.mode` is `bootstrap` or `locked`.

- **bootstrap.** `PermitRootLogin` is `prohibit-password`. `AllowUsers` is the admin user and root. Root's `authorized_keys` is the admin key list, so the same key can open a recovery session. Password authentication follows `ssh.passwordAuthentication` and defaults to false.
- **confirmed login.** `vps-finalize-lockdown.timer` looks for sshd's own `Accepted publickey for <admin>` record. A copied status line does not count. After that record exists, the runtime sshd config sets `PermitRootLogin no`, drops root from `AllowUsers`, and sets `PasswordAuthentication no`. `sshd -t` has to accept the file before it is installed. A rejected file leaves the previous runtime config in place.
- **locked.** The declarative config already refuses root login and password authentication. The timer is not started.

OpenSSH keeps the first value of each keyword. The policy script writes those lines above the generated config, so a later rebuild does not reopen root while `/var/lib/vps/root-ssh-locked` or the locked runtime file is present. Delete that sentinel and set `ssh.mode = "bootstrap"` only when you mean to open root key login again.

The admin user is in `wheel` and in `nix.settings.trusted-users`, together with root. A trusted Nix user can deploy closures.

## Firewall

`networking.firewall` is default-deny on inbound traffic.

- Public access opens the SSH port plus `firewall.allowedTCPPorts`.
- Tailscale is enabled by default (`tailscale.enable = true` in `settings.nix`). Set `tailscale.enable = false` to opt out. With Tailscale enabled, the tailnet interface is trusted and UDP `41641` is open. Deploying with Tailscale on requires `just bootstrap` and a `tailscale-auth-key` in `secrets/<hostname>.json`.
- `access = "tailscale"` refuses to evaluate unless Tailscale is enabled, closes SSH on public interfaces, and trusts only `lo` and the Tailscale interface.

## fail2ban

`services.fail2ban` is enabled by default. The sshd jail uses the systemd journal. The ignore list always includes localhost. When Tailscale is enabled it also includes the Tailscale CGNAT range `100.64.0.0/10` and the Tailscale IPv6 range `fd7a:115c:a1e0::/48`.

`fail2ban.ignoreIP` is the permanent operator list. Use a documentation range in examples; do not commit a real address in a public fork unless you mean to.

`fail2ban.temporaryIgnoreIP` is a list of `{ address, until }`. `until` is a UTC `YYYY-MM-DD`. The address is ignored while today's date is strictly earlier than `until`. A daily timer rewrites `/etc/fail2ban/jail.d/99-vps-temporary.conf` with the permanent list plus any address that is still active, because a later jail file replaces `ignoreip` instead of appending. When every temporary address has expired, the file is removed and the declarative list remains.

`fail2ban.ignoreHosts` is a list of DNS names. fail2ban's own hostname support resolves once at load, so this uses `ignorecommand` instead. An address is ignored only when it is a current A/AAAA record of one of those names, or its PTR is one of those names and that name forward-resolves back to the same address. DNS failures are not ignored. The default list is `[ "jump.mahakoala.net" ]`, matching the Ubuntu installer. Replace that name, add more hosts, or set `ignoreHosts = [ ]` in `settings.nix` to clear the allow-list.

## Upgrades

`system.autoUpgrade` is wired from `autoUpgrade` in `settings.nix`. It stays off until `enable` is true and `flake` is a URI such as `github:example/vpssetup/main-nixos#vps`. `allowReboot` defaults to false. `upgradeInputs` defaults to false so the timer rebuilds the locked inputs; set it true to update inputs on each run. The timer waits a random delay of up to 30 minutes.

Nix store garbage older than 14 days is collected weekly.

## Developer tooling

With `devtools.enable` (the default), the system profile includes git, tmux, starship, eza, bat, fzf, zoxide, ripgrep, fd, gh, lazygit, jq, Node.js 22 when that attribute exists, Python 3, and a short set of operational tools (curl, wget, vim, htop, dnsutils, rsync, unzip, gnupg). Bash interactive shells start starship and zoxide. Nothing in this list is a container engine.

`icsds.enable` installs the vendored `icsds/` tree at `/etc/vps/icsds` and links it to `/home/<admin>/icsds`. It is off until you set it.

## Skillpacks

Five upstream skillpacks are vendored in full under `skillpacks/` and stay off until you enable them in `settings.nix`:

| Pack | Setting | Pin |
| --- | --- | --- |
| `agent-skills` | `skillpacks.agent-skills.enable` | tag `0.6.20`, `6d9652ef3c1d10676d2bd61284e66c86cd3c6b41` |
| `security-audit` | `skillpacks.security-audit.enable` | `ff8913ca900023b4b50b7d0db54fb9c321d7d29f` |
| `obsidian-skills` | `skillpacks.obsidian-skills.enable` | `43d0e1faa2c671b07264cfd5e2406d6f5745eba5` |
| `elephant-goldfish` | `skillpacks.elephant-goldfish.enable` | plugin `0.2.0`, `636786c9706f999006deaf9d729e50580b3ae885` |
| `pstack` | `skillpacks.pstack.enable` | plugin `0.15.51`, `6e5454d3122958dd6a90e7299668a37cf2440ec3` |

An enabled pack places the complete tree in `/etc/vpssetup/skillpacks/<pack>`. `skillpacks.source` selects the tree:

| `skillpacks.source` | Tree placed in the share path |
| --- | --- |
| `"vendored"` (default) | The dated copy in this repository. No network fetch. |
| `"upstream"` | The provider `upstream_url` at the pinned `upstream_commit`. `pstack` uses the `pstack/` subdirectory. |
| `"upstream-latest"` | A shallow clone of the provider default branch at activation time. |

Activation then copies only lean skill directories (folders under a `skills/` path that contain `SKILL.md`) into the admin harness skill folders. Reference trees such as `bench/`, `site/`, `docs/`, and images stay in the share path and are not loaded into agent context. See [README_Skillpacks.md](../README_Skillpacks.md) and the [AI skillpack workflow](SKILLPACK-WORKFLOW.md).

## TUI tools

`tuiTools.enable` defaults to true and is independent of `devtools.enable`. The profile then includes these native packages:

| Package | Command | Role |
| --- | --- | --- |
| `bmon` | `bmon` | Network bandwidth monitor with live graphs |
| `iftop` | `iftop` | Real-time network traffic by connection |
| `vnstat` | `vnstat` | Network statistics. `services.vnstat.enable` is set as well, so `vnstatd` records counters. |
| `bottom` | `btm` | Colorful system monitor |
| `gping` | `gping` | Ping utility with a graph |
| `lsd` | `lsd` | File listing |

Set `tuiTools.enable = false` in `settings.nix` to omit those packages and leave `services.vnstat` disabled.

## Secrets

Tailscale reads `tailscale-auth-key` from `secrets/<hostname>.json`. Cloudflare Tunnel reads `cloudflared-<tunnel-uuid>.json` and publishes a native `cloudflared` tunnel whose catch-all is `http_status:404`. Add routes with `services.cloudflared.tunnels.<id>.ingress` after the first deploy.

`just bootstrap` encrypts an empty JSON object to your age key and the host's SSH host key. Re-running it does not rotate recipients. sops exit 200 (editor closed with no changes) is success.

## Tests

```bash
python3 tests/check_no_containers.py
python3 tests/check_ssh_lockdown.py
python3 tests/check_fail2ban_policy.py
python3 tests/check_vendored_skillpacks.py
bash tests/check_vendored_skillpacks.sh
python3 tests/deploy.py
python3 tests/bootstrap-secrets.py
python3 tests/module-discovery.py
python3 tests/admin-access.py
shellcheck --severity=error scripts/*.sh
```

`check_no_containers.py` rejects container-engine and orchestrator option names in this NixOS tree. `module-discovery.py` and `admin-access.py` need Nix and `flake.lock`. `bootstrap-secrets.py` needs `sops`, `age-keygen`, `ssh-to-age`, and `ssh-keygen`. `deploy.py` needs `just` and, for the parser cases, `nix`.
