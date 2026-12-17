---
description: Read-only post-quantum readiness checklist (20 items plus a pq-migrate sweep)
---

Follow the `pqc-checklist` skill. Read its `SKILL.md` and the `PQR-CHECKLIST.md` beside it, then do that workflow.

This command is read-only. Do not change OS packages, SSH, TLS, certificates, the firewall, or keys. Score each item and write a fix plan the engineer can run.

TLS hybrid probes (`X25519MLKEM768`) need OpenSSL 3.5+. Debian 13 has it. On Debian 12 and Ubuntu 24.04, mark those probes ⚪ unknown and skip them. Do not install a source-built OpenSSL.

Keep `pq-migrate` defaults: `X25519MLKEM768` first for TLS, `mlkem768x25519-sha256` first for SSH with `curve25519-sha256` kept, and Ed25519 login and host keys until `ssh-mldsa44-ed25519` works on both ends.
