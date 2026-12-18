---
description: Read-only post-quantum readiness checklist (20 items plus a pq-migrate sweep)
---

Follow the `pqc-checklist` skill. Read its `SKILL.md` and the `PQR-CHECKLIST.md` beside it, then do that workflow.

This command is read-only. Do not change OS packages, SSH, TLS, certificates, the firewall, or keys. Score each item and write a fix plan the engineer can run.

Before scoring a host, run `vps-pqc-readiness` (or `bash scripts/pqc-readiness.sh` in the installed `pqc-checklist` skill, or `bash vps-pqc-readiness.sh` in a VPSsetup checkout). Use `--json` when the machine-readable `stage` is needed. The stage is `non-PQC`, `hybrid`, or `pure`, from the `ssh` and `openssl` binaries on `PATH`. Do not treat `ssh-mldsa44-ed25519@openssh.com` as `ssh-mldsa44-ed25519`. A `non-PQC` result is a finding to plan. It is not a change to apply.

TLS hybrid probes (`X25519MLKEM768`) need OpenSSL 3.5+. Decide from `openssl version` and `ssh -V`. Ubuntu 26.04 LTS (OpenSSL 3.5, OpenSSH 10.2), Ubuntu 26.10 (OpenSSL 4.0, OpenSSH 10.5), and Debian 13 (OpenSSL 3.5, OpenSSH 10.0) can run the probe. Debian 12 and stock Ubuntu 22.04 and 24.04 cannot until `openssl version` is 3.5 or newer. Ubuntu 24.04 supports `sntrup761` in OpenSSH, and OpenSSL 3.5 backports are in progress. `ssh-mldsa44-ed25519` needs OpenSSH 10.6, which on Debian 13 is in `trixie-backports` and is not in Ubuntu 26.04 or 26.10. Do not install a source-built OpenSSL.

Keep `pq-migrate` defaults: `X25519MLKEM768` first for TLS, `mlkem768x25519-sha256` first for SSH with `curve25519-sha256` kept, and Ed25519 login and host keys until `ssh-mldsa44-ed25519` works on both ends.

For a VPS host audit, run `pq-migrate`'s `scripts/detect.sh --machine` only. The file is mode `0755`; invoke it directly or with `bash`. Pass `--repo <project-dir>` only when auditing that repository. Never run `detect.sh` with no flags, and never run it from `$HOME`. No flags means `--machine --repo "$PWD"`, which walks `~/.cache` when the current directory is home.
