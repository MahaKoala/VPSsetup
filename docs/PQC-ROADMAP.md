# Post-quantum readiness roadmap

This branch installs an opt-in, read-only post-quantum checklist. The sections below are the later work that would make that setup something you can run across a fleet. None of these phases change a host by themselves. Remediation stays opt-in, and an engineer runs it.

The checklist in `skillpacks/pqc/pqc-checklist/PQR-CHECKLIST.md` is the public sanitized guide. It covers Linux (Ubuntu, Debian, RHEL, Fedora, Arch), macOS, and Windows. It does not contain personal, business, or machine-specific details.

## What this branch already does

- Menu item `pqc` in the whiptail checklist and the numbered fallback. `SKILLPACK_PQC` defaults to `0`. `minimal`, `dev`, and `full-ai` set it to `0`. An exported value wins over the preset and over a saved `bootstrap.env`.
- `SKILLPACK_PQC` and `PQ_MIGRATE_REF` are written to `bootstrap.env`. A variable whose name contains KEY, TOKEN, SECRET, or PASSWORD is not.
- `pq-migrate` is downloaded from `disler/post-quantum-cryptography-migrator` at commit `9236dc11456f13b3392793523f11b7da3cb77d6c`. That repository has no tag and no release. The archive member names are checked before extract. Files are copied. Upstream install scripts are not run.
- The copied skill is `SKILL.md`, `signals.tsv`, `scripts/detect.sh`, `cookbook/`, and `explainer/` when those files are small enough and do not pipe a download into a shell. The MIT `LICENSE` is copied with them.
- `pqc-checklist` plus `/pqc-checklist` for Claude Code walk the 20 items. The agent scores and writes a fix plan. It does not change SSH, TLS, certificates, the firewall, or keys.
- Installs are recorded in `/var/lib/vps/skillpacks/installed.tsv`. A file that is not in that record is not touched. Turning the pack off removes a recorded file only when its checksum still matches. A failed destination is a line in `/var/lib/vps/skillpack.warn`.
- Copies run as the admin user with the current directory set to that user's home.
- Algorithm defaults match `pq-migrate`: `X25519MLKEM768` first for TLS, `mlkem768x25519-sha256` first for SSH with `curve25519-sha256` kept, and Ed25519 login and host keys kept until `ssh-mldsa44-ed25519` works on both ends.
- TLS hybrid probes need OpenSSL 3.5+, decided from `openssl version` and `ssh -V`. Ubuntu 26.04 LTS (OpenSSL 3.5, OpenSSH 10.2), Ubuntu 26.10 (OpenSSL 4.0, OpenSSH 10.5), and Debian 13 (OpenSSL 3.5, OpenSSH 10.0) can run them. Debian 12 and stock Ubuntu 22.04 and 24.04 cannot until OpenSSL is 3.5 or newer. A source-built OpenSSL is not installed into the system loader.
- `vps-init.sh` installs Ubuntu (tested through 26.04 LTS and 26.10) and Debian 12 and 13. It does not install RHEL, Rocky Linux, SLES, or Fedora.

## Linux PQC distribution matrix

This table is the current picture of Linux post-quantum stacks. VPSsetup's installer stays on Ubuntu, including 26.04 LTS and 26.10, and on Debian 12 and 13. Installer and tooling work for RHEL, Rocky Linux, SLES, and Fedora is planned for a separate follow-up branch. This branch does not add those package managers, crypto-policy commands, or install paths.

| Distribution | Version(s) | PQC Status | Key Cryptographic Stack & Details |
| --- | --- | --- | --- |
| Red Hat Enterprise Linux (RHEL) | 10.1+ (Default), 9.7 (Opt-in) | Production Ready | Ships OpenSSL 3.5 with native ML-KEM, ML-DSA, and SLH-DSA. Managed via `crypto-policies` (`DEFAULT` enables hybrid PQC in 10.1+; `FUTURE` enforces hybrid ML-KEM in 10.2+). |
| Rocky Linux (CIQ RLC Pro) | RLC Pro LTS 9.6 & 10.3 | FIPS 140-3 Validated | CIQ RLC Pro LTS 9.6 holds NIST FIPS 140-3 certificate #5601 for its NSS module (covering ML-KEM and ML-DSA). Standard Rocky 10.3 includes PQC for IKEv2, SSH, and Sequoia PGP. |
| [Ubuntu](https://ubuntu.com/) | 26.04 LTS & 26.10 (Default), 24.04 LTS (Partial/Backport) | Production Ready | [Ubuntu 26.04 LTS](https://ubuntu.com/blog/ubuntu-post-quantum-cryptography) enables hybrid PQC key exchange by default using OpenSSL 3.5 and OpenSSH 10.2. Ubuntu 26.10 upgrades to OpenSSL 4.0 and OpenSSH 10.5. Ubuntu 24.04 supports `sntrup761` in OpenSSH, with OpenSSL 3.5 backports in progress. |
| Debian | 13 (Trixie) | Hybrid KEX Ready | Includes OpenSSL 3.5 and OpenSSH 10.0. Negotiates hybrid key exchange (`mlkem768x25519-sha256` and `X25519MLKEM768`) by default, while post-quantum SSH authentication keys (`ssh-mldsa44-ed25519`) require OpenSSH 10.6 from `trixie-backports`. |
| SUSE Linux Enterprise (SLES) | 16.1 (Default), 16.0 & 15 SP7 (Opt-in) | Production Ready | [SLES 16.1](https://www.suse.com/news/suse-statement-on-international-guidance-on-post-quantum-cryptography/) enables hybrid ML-KEM and pure ML-DSA by default across system crypto policies. Older SP6/SP7 releases rely on `liboqs` providers. |
| Fedora | 41+ (Default) | Early Adopter | Introduced experimental `liboqs` in Fedora 39/40 and moved to standardized NIST algorithms (ML-KEM/ML-DSA) starting in Fedora 41. |

`ssh-mldsa44-ed25519` landed in OpenSSH 10.6. Ubuntu 26.04 LTS (OpenSSH 10.2) and Ubuntu 26.10 (OpenSSH 10.5) do not ship it. Keep Ed25519 login and host keys until `ssh -Q key` lists that type on both ends.

## Phase 1 — Cross-OS tooling readiness

Check the installed versions. Do not assume a distro string. The rows below are what this installer is tested against. The matrix above is the wider picture, and it is not an install target.

| System | What to expect | Gap this phase closes |
|---|---|---|
| Ubuntu 22.04 | OpenSSH 8.9, OpenSSL 3.0 | No `mlkem768x25519-sha256`, no TLS hybrid. Plan a release upgrade with a snapshot. |
| Ubuntu 24.04 LTS | OpenSSH 9.6 with `sntrup761`, stock OpenSSL 3.0 | ML-KEM SSH needs OpenSSH 9.9+. TLS probes run only after `openssl version` reports 3.5 or newer. OpenSSL 3.5 backports are in progress. |
| Ubuntu 26.04 LTS | OpenSSH 10.2, OpenSSL 3.5 | Hybrid key exchange is the default. TLS probes can run. `ssh-mldsa44-ed25519` is not in this OpenSSH. |
| Ubuntu 26.10 | OpenSSH 10.5, OpenSSL 4.0 | Hybrid key exchange is the default. TLS probes can run. `ssh-mldsa44-ed25519` still needs OpenSSH 10.6. |
| Debian 12 | OpenSSH 9.2, OpenSSL 3.0 | Same stopgap as stock Ubuntu 24.04. Skip TLS probes until OpenSSL is 3.5 or newer. |
| Debian 13 | OpenSSH 10.0, OpenSSL 3.5 | Hybrid SSH key exchange and `X25519MLKEM768` are the default. `ssh-mldsa44-ed25519` needs OpenSSH 10.6 from `trixie-backports`. |
| Arch | Rolling `openssh` and `openssl` | Re-check after `pacman -Syu`. Do not pin a partial upgrade. The checklist can describe Arch. This installer does not target it. |
| macOS | Apple's OpenSSH and LibreSSL at `/usr/bin/openssl` | Homebrew `openssh` and `openssl@3` can be newer. They stay off the system loader. The checklist names the PATH and Keychain caveats. |
| Windows | Win32-OpenSSH | The sanitized checklist records that the standard hybrid key type was not in the newest build at the time of writing (10.4 Preview). Watch [Win32-OpenSSH releases](https://github.com/PowerShell/Win32-OpenSSH/releases). Schannel hybrid TLS is a separate Microsoft note. |

Ship a small read-only version report, not an upgrade. The report lists `ssh -V`, `ssh -Q kex`, `ssh -Q key`, and `openssl version` for each OS the operator cares about. An upgrade remains an engineer step with a snapshot, an open session, and `sshd -t` before reload.

## Phase 2 — Scheduled read-only drift audits

Add a timer that runs the same audit this pack already describes. It does not apply fixes.

- Linux: a systemd user timer, or a system timer that runs as the admin user, calls `bash ~/.claude/skills/pq-migrate/scripts/detect.sh --machine` and writes a scorecard under `/var/lib/vps/pqc/` with mode `0700`. The path is root-owned state, not a git repo.
- macOS: a LaunchAgent with the same command, if the skill directory exists.
- Windows: a scheduled task that runs the agent pass from the checklist, because `detect.sh` does not cover native Windows settings.
- CI: a job that runs `detect.sh --repo` on the repository and fails the job only when a committed scorecard regresses from `pq` to `classical` for a technology the repo owns. It does not SSH to production and it does not change files.

Each run keeps the previous scorecard. The diff is the drift report: new 🔴, a probe that flipped to ⚪ because OpenSSL is still older than 3.5, or a cookbook `As of` date older than 60 days. Alerts name the host and the item number. They do not include key material.

The timer is off until the operator enables it. A missing skill directory is a warning, not a package install.

## Phase 3 — Optional private checklist overlay

Org-specific items do not go in this public repository. Follow the ICSDS private-template pattern:

- `PQC_OVERLAY_REPO` and `PQC_OVERLAY_REF` name a private git repo.
- The token comes from `PQC_OVERLAY_TOKEN` or a root-only mode `0600` file such as `/etc/vps/pqc-overlay.token`.
- The token is sent with `curl --header @file`. It is not written to `bootstrap.env`, not logged, and not placed on the curl command line.
- The overlay archive gets the same member-name check as `pq-migrate` and as ICSDS. A bad archive leaves the current checklist in place.
- Overlay files are extra checklist rows. They do not replace `PQR-CHECKLIST.md`. A row that disagrees with `pq-migrate` defaults is ignored, and the report says so.
- Turning the overlay off removes only the recorded overlay files.

## Phase 4 — Safe opt-in remediation playbooks

Playbooks are text the engineer runs. This phase does not add a script that rewrites `sshd_config`, reloads ssh, or rotates a key.

Each playbook has:

1. A pre-flight that refuses to continue unless the provider console is available, a second session is open, and `sudo sshd -t` (or `nginx -t`) passes on a copy of the config.
2. A backup of the file it would change, with the timestamp in the name.
3. The change itself, labeled "engineer runs this".
4. A verify command (`ssh -v` shows `mlkem768x25519-sha256`, or both OpenSSL 3.5+ probes show `X25519MLKEM768`).
5. A rollback that restores the backup, tests the config, and reloads.
6. A root-lockdown check: root login stays available until a key login as the admin user has succeeded. This matches `vps-finalize-lockdown.sh`. A playbook that would lock root out is refused.

SSH key exchange keeps `curve25519-sha256` until every client is known to speak the hybrid. Login and host keys stay Ed25519 until both ends list `ssh-mldsa44-ed25519`. The experimental `@openssh.com` name is not written.

TLS playbooks do nothing on Debian 12 or stock Ubuntu 22.04 and 24.04 beyond telling the engineer that OpenSSL is older than 3.5, unless `openssl version` already reports 3.5 or newer. Ubuntu 26.04 LTS, Ubuntu 26.10, and Debian 13 already meet that bar. They do not compile OpenSSL or add it to `ld.so.conf.d`.

## Phase 5 — Multi-host inventory and scorecard aggregation

One host's scorecard is not a fleet view. A later collector:

- Reads the scorecard files produced in phase 2. It does not SSH out and run fixes.
- Groups rows by host, item number, status, and owner (`you` or `vendor`).
- Publishes a table: how many hosts are 🟢, 🔴, 🟡, ⚪, or ➖ for each of the 20 items.
- Treats ⚪ on Debian 12 and stock Ubuntu 22.04 and 24.04 TLS probes as "tooling gap", not as a failed hybrid. Ubuntu 26.04 LTS, Ubuntu 26.10, and Debian 13 are scored from the probe result.
- Stores the aggregate where the operator already keeps ops notes. It does not commit hostnames or paths into this public repo.

The collector is read-only. A host that did not report is ⚪, with the missing timer named.

## Phase 6 — Hybrid key rotation lifecycle

Rotation waits until both ends support the new type. The lifecycle is:

1. Inventory. `ssh -Q key` on the client and the server, and `ssh-keygen -lf` on public keys only. No private key material in the report.
2. Add `ssh-mldsa44-ed25519` beside the existing Ed25519 key. Do not remove the old `authorized_keys` line.
3. Test in a new session with `IdentitiesOnly`. Keep the original session open.
4. Publish a changed host-key fingerprint out of band before anyone accepts it.
5. Remove the old key only after the operator says the new one works.
6. Keys made with `ssh-mldsa44-ed25519@openssh.com` (OpenSSH 10.4/10.5) are regenerated. They are not renamed in place.

TLS certificates follow the checklist's Chrome date: no ECDSA P-256 CA in the chain before 15 March 2027. Re-issue with P-384 or RSA 3072+ is an engineer ACME command, with the previous cert kept until the new one has served traffic. A private CA moves to ML-DSA-87 only where OpenSSL 3.5+ and the clients can verify it. Until then the interim is P-384 or RSA 3072+ with SHA-384. The agent does not generate the root key.

## Phase 7 — Release and pin governance

`pq-migrate` has no tags. The pin is the full commit in `PQ_MIGRATE_REF`, `lib/vps-pqc-skills.sh`, `skillpacks/manifest.tsv`, and `VerifyChecklist.sh`. Those four copies must move together.

To take a newer upstream commit:

1. Read the diff from the current pin. Reject a tree that adds an install script the pack would execute, a hook, or a file that pipes `curl` or `wget` into a shell.
2. Confirm the archive root is `post-quantum-cryptography-migrator-<commit>` and that `vps_tar_is_safe` accepts every member.
3. Re-run `tests/check_pqc.sh`, including the real archive download. Confirm `scripts/detect.sh`, `cookbook/openssl.md`, and `explainer/index.html` are present, and that `install.sh` and `justfile` are not copied.
4. Check the algorithm defaults. If upstream moves off `X25519MLKEM768` or drops the `curve25519-sha256` fallback, the checklist and this roadmap change in the same commit, or the pack stays on the old pin.
5. Do not create a tag in this repository as part of a pin bump. VPSsetup tags stay semver releases cut on purpose. Do not push the pin to `main` except through a pull request.

A `PQ_MIGRATE_REF` that is not the reviewed commit is a VerifyChecklist warning. The installer still checks the archive. It still does not run upstream scripts.
