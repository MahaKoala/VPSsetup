---
name: pqc-checklist
description: Read-only Post-Quantum Readiness checklist for Linux, macOS, and Windows. Runs pq-migrate detection when that skill is installed, scores the 20-item PQR checklist, and writes an engineer-runnable fix plan. Never changes SSH, TLS, certificates, the firewall, or keys.
---

# Post-quantum readiness checklist

This skill is **read-only**. Audit, fill in the scorecard, and write a fix plan. Do not apply OS, SSH, TLS, certificate, firewall, or key changes. Do not reload sshd, nginx, or a firewall. Do not generate, install, or delete keys. Fix commands are for the engineer to review and run.

The checklist beside this file is `PQR-CHECKLIST.md`. It is the public sanitized Post-Quantum Readiness guide and applies to Linux (Ubuntu, including 26.04 LTS and 26.10, Debian, RHEL, Fedora, Arch), macOS, and Windows. Personal and business details do not belong in it. VPSsetup itself installs only Ubuntu and Debian.

## Algorithm defaults

Where a guide could conflict with `pq-migrate`, follow `pq-migrate`:

- TLS key exchange: `X25519MLKEM768` hybrid first. Keep classical groups after it unless every client is known to support the hybrid.
- SSH key exchange: `mlkem768x25519-sha256` first, then `sntrup761x25519-sha512`, with `curve25519-sha256` kept as a fallback so older clients are not locked out.
- SSH login and host keys: keep Ed25519 (or RSA 3072+) until `ssh -Q key` lists `ssh-mldsa44-ed25519` on **both** ends. Do not force ECDSA P-521 keys. Never use the experimental `ssh-mldsa44-ed25519@openssh.com` name.

## TLS probes need OpenSSL 3.5+

`openssl s_client -groups X25519MLKEM768` needs OpenSSL 3.5 or newer. Decide from `openssl version` and `ssh -V`, not from the distro name alone. If OpenSSL is older than 3.5, mark the TLS wire probes ⚪ unknown, record `openssl version`, and skip them. Do not install a source-built OpenSSL into the system loader path.

Typical packages, which you still check on the host:

- Ubuntu 26.04 LTS ships OpenSSL 3.5 and OpenSSH 10.2. Hybrid key exchange is on by default. The probe can run.
- Ubuntu 26.10 ships OpenSSL 4.0 and OpenSSH 10.5. Hybrid key exchange is on by default. The probe can run.
- Ubuntu 24.04 LTS supports `sntrup761` in OpenSSH. Stock OpenSSL is 3.0, and OpenSSL 3.5 backports are in progress, so probe only when `openssl version` is 3.5 or newer.
- Ubuntu 22.04 and Debian 12 ship OpenSSL 3.0. Skip the TLS wire probes.
- Debian 13 ships OpenSSL 3.5 and OpenSSH 10.0 and negotiates `mlkem768x25519-sha256` and `X25519MLKEM768` by default. The probe can run. `ssh-mldsa44-ed25519` needs OpenSSH 10.6 from `trixie-backports`.

`ssh-mldsa44-ed25519` is not in Ubuntu 26.04 LTS (OpenSSH 10.2) or Ubuntu 26.10 (OpenSSH 10.5). Keep Ed25519 until `ssh -Q key` lists `ssh-mldsa44-ed25519` on both ends.

On macOS, `/usr/bin/openssl` is LibreSSL. A Homebrew OpenSSL 3.5+ may be used for the read-only probe. On Windows, use an OpenSSL 3.5+ the engineer already installed, or mark the probe ⚪ unknown.

## How to run

1. Read `PQR-CHECKLIST.md`. Ask which scope to cover (this machine, this repo, hosts the user names). Run nothing before the user answers.
2. Run the read-only readiness report before scoring the host. On a machine where this pack is installed, run `vps-pqc-readiness` (`/usr/local/bin/vps-pqc-readiness`). From this skill directory, `scripts/pqc-readiness.sh` is the same report, mode `0755`. In a VPSsetup checkout, run `bash vps-pqc-readiness.sh`. Add `--json` when a later drift audit or fleet count needs the machine-readable `stage`. The report runs `ssh -V`, `ssh -Q kex`, `ssh -Q key`, and `openssl version` for the binaries on `PATH`. It labels the host `non-PQC`, `hybrid`, or `pure`. `sntrup761x25519-sha512` or `sntrup761x25519-sha512@openssh.com` (the only spelling OpenSSH 9.6 lists) without `mlkem768x25519-sha256`, or OpenSSL older than 3.5, is `non-PQC` for the ML-KEM gate. `pure` also needs exact `ssh-mldsa44-ed25519` (never `ssh-mldsa44-ed25519@openssh.com`) and a FIPS 140-3 validated module. The report does not install packages, edit configuration, or read private keys. Use its stage and gap for the host inventory. A `non-PQC` result is a finding to plan, not a change to apply.
3. If the `pq-migrate` skill is installed, say what its detector reads, then run `scripts/detect.sh`. It is installed mode `0755`. Invoke it directly or with `bash`. The script is read-only and prints no file contents or key material. Use its scorecard for sweep findings. Do not run any other script from that tree.
   - A VPS host audit is `detect.sh --machine` only. Do not add `--repo`.
   - Pass `--repo <project-dir>` only when auditing that repository. `<project-dir>` is the project directory, not `$HOME`.
   - Never run `detect.sh` with no flags, and never run it from `$HOME`. With no flags it acts as `--machine --repo "$PWD"`. From `$HOME` that walks `~/.cache` and can take a long time. `--machine` by itself is the host check.
4. Walk all 20 checklist items. Checklist status: 🟢 done/verified, 🔴 needs attention (you control the fix), 🟡 vendor-controlled, ⚪ unknown (the check could not finish), ➖ not applicable or user-side.
5. Sweep findings from `pq-migrate` use its labels: 🟢 `pq` verified on the wire, 🔴 `classical` with owner `you`, 🟡 `classical` with owner `vendor`, ⚪ `unknown`.
6. Items tagged **[User-side / Manual]** are listed for the user. Do not perform them.
7. For every 🔴 item, write the exact commands, the rollback, and the verify command. Label OS, SSH, TLS, firewall, and key steps "engineer runs this".
8. Change nothing. Save a report only if the user asks. Reports name hosts and paths, so keep them out of git.

<!-- content-stamp: vendored -->
