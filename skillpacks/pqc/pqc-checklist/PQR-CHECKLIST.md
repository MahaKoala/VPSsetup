# Post-Quantum Readiness (PQR) Checklist — sanitized, cross-platform

> Public, sanitized copy of a post-quantum readiness checklist. Personal and business details have been removed. Server-side steps are written for **Linux (Ubuntu, Debian, and other distros)**, with **macOS** and **Windows** steps beside them where they apply, so the same guide works on a VPS, a Mac, or a Windows PC.
>
> **Execution rule for agents:** this checklist is **read-only**. An agent audits, fills in the scorecard, and writes a fix plan. It **never** applies OS, SSH, TLS, certificate, firewall, or key changes itself. Fix commands are listed for the engineer to review and run. This matches the `pq-migrate` skill from [disler/post-quantum-cryptography-migrator](https://github.com/disler/post-quantum-cryptography-migrator).
>
> **Algorithm rule:** where the original checklist and `pq-migrate` disagreed, this copy follows `pq-migrate` defaults: `X25519MLKEM768` hybrid first for TLS, `mlkem768x25519-sha256` first for SSH **with** `curve25519-sha256` kept as a fallback so older clients are not locked out, and Ed25519 SSH keys kept until the hybrid post-quantum key type `ssh-mldsa44-ed25519` is supported on **both** ends. ECDSA P-521 login or host keys are **not** forced now.

## How an agent should use this file

1. Read the whole checklist, then ask which scope to cover (this machine, this repo, hosts the user names). Run nothing before the user answers.
2. If the `pq-migrate` skill is installed, run its sweep (`/pq-migrate sweep`) and use its scorecard. Otherwise use the read-only audit commands in each guide.
3. For each of the 20 items, record a status: 🟢 done/verified, 🔴 needs attention (you control the fix), 🟡 vendor-controlled, ⚪ unknown (check could not finish), or ➖ not applicable / user-side.
4. Items tagged **[User-side / Manual]** are personal-device or account tasks. List them for the user; do not try to perform them.
5. Write a fix plan for every 🔴 item: the exact commands, the rollback, and the verify command. Label OS-level steps "engineer runs this".
6. Change nothing. Save a report only if the user asks for one. Reports name hosts and paths, so keep them out of git.

### Readiness report

`vps-pqc-readiness` prints the stage from the live `ssh` and `openssl` on `PATH`. It is installed at `/usr/local/bin/vps-pqc-readiness` when this pack is selected, at `scripts/pqc-readiness.sh` in this skill, and as `vps-pqc-readiness.sh` in a VPSsetup checkout. `--json` prints the same facts for a later drift audit or fleet count. The stage is `non-PQC`, `hybrid`, or `pure`.

The stage comes from the binaries, not from the distro name. `sntrup761x25519-sha512` or `sntrup761x25519-sha512@openssh.com` without `mlkem768x25519-sha256`, or OpenSSL older than 3.5, is `non-PQC` for the ML-KEM hybrid gate (Ubuntu 24.04 OpenSSH 9.6 lists only the `@openssh.com` name, with OpenSSL 3.0). Ubuntu 26.04 LTS, Ubuntu 26.10, and Debian 13 measure as `hybrid` when OpenSSH lists `mlkem768x25519-sha256` and `openssl version` is 3.5 or newer. Ed25519 stays until `ssh -Q key` lists `ssh-mldsa44-ed25519`. `pure` also needs that exact key name, OpenSSL 3.5+, and a FIPS 140-3 validated module. The experimental `ssh-mldsa44-ed25519@openssh.com` name does not count. The report does not install packages, edit SSH or TLS configuration, or read private keys.

Windows / Win32-OpenSSH: this report is a shell script for Linux and macOS. On Windows, record `ssh -V`, `ssh -Q kex`, and `ssh -Q key` in PowerShell. The standard hybrid key type was not in the newest Win32-OpenSSH build at the time of writing (10.4 Preview). Watch [Win32-OpenSSH releases](https://github.com/PowerShell/Win32-OpenSSH/releases). Schannel hybrid TLS is a separate Microsoft note. Do not install a source-built OpenSSL into the system loader.

### Safety rules for every SSH or TLS change (engineer)

- Back up the config first.
- Keep the current SSH session **open** and have the provider's web/serial console ready.
- Run the config test (`sudo sshd -t`, `nginx -t`, ...) before reloading.
- Open a **new** session to confirm access before closing the old one.
- Never replace system binaries or libraries with source builds wired into the system loader.

---

## Background (plain words)

On **Dec 1–2, 2026**, the NSA published *Immediate Actions to Push Toward Post-Quantum* and a press release saying AI ("frontier SI") companies **disclosed recent discoveries that affect some cryptography in use today**. The advisory tells organizations to flag **every elliptic curve except P-384 and P-521, and EdDSA (Ed25519)**. That covers the 256-bit curves (Ed25519, X25519, P-256) that most SSH keys, VPNs, and websites use. On **Dec 3**, OpenSSH's developers and Google Chrome both responded.

> **Confirmed by the sources**
> - NSA: inventory and replace DSA, curves other than P-384/P-521, EdDSA, and old Diffie-Hellman groups; move TLS to 1.3 with post-quantum hybrids (RFC 10024); use RSA 3072 or P-384 roots if ML-DSA isn't possible yet.
> - OpenSSH development code (not released yet): `ssh-keygen` default → ECDSA P-384; signature preference → ML-DSA-44/Ed25519 hybrid, then P-384.
> - OpenSSH **10.6** (Oct 2026) supports the hybrid `ssh-mldsa44-ed25519` key type.
> - Chrome stops trusting **P-256 CA keys on Mar 15, 2027**.

> **Not confirmed**
> - What exactly the AI labs found. The NSA says it's "not an immediate and widespread threat," and no technical details are public.
> - Whether RSA or P-384 are affected (the NSA still lists them as interim options).
> - That OpenSSH made its change *because of* the NSA advisory.
> - Windows OpenSSH does not support the standard hybrid key type yet (newest build at the time: 10.4 Preview).

**Sources:** [NSA advisory (PDF)](https://media.defense.gov/2026/Dec/01/2004039413/-1/-1/0/CSA_Immediate_Actions_Push_Toward_PQC.PDF) · [NSA press release](https://www.nsa.gov/Press-Room/Press-Releases-Statements/Press-Release-View/Article/4662430/nsa-advises-immediate-transition-to-post-quantum-cryptography-to-protect-nation/) · [OpenSSH commit: P-384 default](https://marc.info/?l=openbsd-cvs&m=179629061268047&w=2) · [OpenSSH commit: hybrid-first](https://marc.info/?l=openbsd-cvs&m=179629067868097&w=2) · [Chrome blog](https://blog.google/security/keeping-https-connections-safe-in-chrome/) · [OpenSSH release notes](https://www.openssh.org/releasenotes.html) · [Win32-OpenSSH releases](https://github.com/PowerShell/Win32-OpenSSH/releases) · [Filippo Valsorda's analysis](https://words.filippo.io/nsa-advisory/)

## Algorithm defaults used in this copy (aligned with pq-migrate)

| Area | Default | Notes |
| --- | --- | --- |
| TLS key exchange | **`X25519MLKEM768` hybrid first** | OpenSSL 3.5+ prefers it by default. Keep classical groups after it as fallbacks for old clients unless every client is known to support the hybrid. `SecP384r1MLKEM1024` is optional and mainly for National Security Systems work or when browsers offer it. |
| SSH key exchange | **`mlkem768x25519-sha256` first**, then `sntrup761x25519-sha512`, with **`curve25519-sha256` kept as fallback** | Default since OpenSSH 10.0. Drop the fallback only once every client is on OpenSSH 9.0 or later. |
| SSH login and host keys | **Keep Ed25519** (or RSA 3072+) for now; move to **`ssh-mldsa44-ed25519`** once client and server both list it in `ssh -Q key` | Do not force ECDSA P-521 keys now. Never use the experimental `ssh-mldsa44-ed25519@openssh.com` name. |
| Certificates (public) | No ECDSA **P-256 CA** in the chain before Mar 15, 2027; site keys P-384 or RSA 3072+ recommended | Chrome requirement. |
| Private CA / signing | ML-DSA-87 (or LMS/XMSS for firmware) where supported; interim P-384 or RSA 3072+ with SHA-384 | |
| Data at rest / hashing | AES-256 (GCM/XTS), SHA-384/512 | Avoid AES-128 and SHA-1. |

Legend: 🔴 Critical (now) · 🟠 High (1–3 months) · 🟡 Ongoing · 🔵 Watch. Difficulty ⭐ Easy · ⭐⭐ Medium · ⭐⭐⭐ Advanced.

Tags: **[VPS-auditable]** = can be checked on the server with `pq-migrate` or read-only commands. **[User-side / Manual]** = personal device or account task for the user. **[Mixed]** = has both parts.

---

## Phase 1 — 🔴 Now

> Stop harvest-now-decrypt-later and make sure hybrid post-quantum key exchange is actually negotiated.

- [ ] **1. Update OpenSSH on the server and clients** — [VPS-auditable] — Check `ssh -V` and `ssh -Q kex`; upgrade through the package manager if `mlkem768x25519-sha256` is missing. → [Guide 1](#guide-1)
- [ ] **2. Prefer post-quantum key exchange for SSH** — [VPS-auditable] — Confirm the negotiated KEX is `mlkem768x25519-sha256`; if a pinned `KexAlgorithms` puts a classical method first, plan to put the PQ hybrids first and keep `curve25519-sha256` as fallback. → [Guide 2](#guide-2)
- [ ] **3. SSH login keys** — [VPS-auditable] — Inventory login key types; keep Ed25519 for now; plan the move to `ssh-mldsa44-ed25519` when both ends support it. → [Guide 3](#guide-3)
- [ ] **4. SSH host keys** — [VPS-auditable] — Inventory host key types and fingerprints; keep existing host keys; plan a hybrid host key when both ends support it. → [Guide 4](#guide-4)
- [ ] **5. Post-quantum TLS for services you run** — [VPS-auditable] — TLS 1.3 with `X25519MLKEM768` negotiated on the wire. → [Guide 5](#guide-5)
- [ ] **6. Certificate chains before Chrome's P-256 cutoff (Mar 15, 2027)** — [VPS-auditable] — No ECDSA P-256 CA in the chain. → [Guide 6](#guide-6)
- [ ] **7. Updates: OS, packages, browsers, apps, firmware** — [Mixed] — Server: pending security updates and unattended upgrades [VPS-auditable]. Browsers, personal devices, router/BIOS firmware [User-side / Manual]. → [Guide 7](#guide-7)
- [ ] **8. Post-quantum VPN protection** — [Mixed] — Server: Tailscale/WireGuard/IPsec configuration [VPS-auditable]. Commercial VPN apps on personal devices [User-side / Manual]. → [Guide 8](#guide-8)

## Phase 2 — 🟠 Next: 1–3 months

> Certificates, signatures, accounts and vendors.

- [ ] **9. Build a crypto inventory** — [Mixed] — Server inventory [VPS-auditable]; personal accounts, Wi-Fi, wallets [User-side / Manual]. → [Guide 9](#guide-9)
- [ ] **10. Automate and verify certificate renewals** — [VPS-auditable] — ACME timer/cron present, dry run passes, live certificate matches. → [Guide 10](#guide-10)
- [ ] **11. Private CA (only if you run one)** — [VPS-auditable] — Report the CA key algorithm; plan ML-DSA-87 or interim P-384 / RSA 3072+. → [Guide 11](#guide-11)
- [ ] **12. Code, script and firmware signing** — [Mixed] — Git signing configuration on the server [VPS-auditable]; personal signing certificates and firmware [User-side / Manual]. → [Guide 12](#guide-12)
- [ ] **13. Passkeys and phishing-resistant MFA** — [User-side / Manual]. → [Guide 13](#guide-13)
- [ ] **14. Email and encrypted messages** — [Mixed] — Mail server TLS on the VPS [VPS-auditable]; PGP/S/MIME keys and messengers [User-side / Manual]. → [Guide 14](#guide-14)
- [ ] **15. Password manager and vendor PQC questions** — [User-side / Manual]. → [Guide 15](#guide-15)
- [ ] **16. Backups and data at rest (AES-256, SHA-384)** — [Mixed] — Server backup tooling and disk encryption [VPS-auditable]; personal disks and USB drives [User-side / Manual]. → [Guide 16](#guide-16)
- [ ] **17. Banking and crypto wallets** — [User-side / Manual]. → [Guide 17](#guide-17)

## Phase 3 — 🟡 Ongoing

> Contain, monitor, prepare.

- [ ] **18. Isolate old devices and watch for weak crypto** — [Mixed] — Server logs, firewall exposure, monthly SSH/TLS checks [VPS-auditable]; home router and IoT [User-side / Manual]. → [Guide 18](#guide-18)
- [ ] **19. Crypto-break emergency runbook** — [Mixed] — The agent can draft the server part; the user owns and rehearses it. → [Guide 19](#guide-19)
- [ ] **20. Watch list: upgrades coming soon** — [Mixed] — Monthly version checks [VPS-auditable]; vendor and browser news [User-side / Manual]. → [Guide 20](#guide-20)

## Summary table

| # | Item | Phase | Tag | Difficulty |
| --- | --- | --- | --- | --- |
| 1 | Update OpenSSH | Now | [VPS-auditable] | ⭐⭐ |
| 2 | Prefer post-quantum SSH key exchange | Now | [VPS-auditable] | ⭐⭐ |
| 3 | SSH login keys | Now | [VPS-auditable] | ⭐⭐ |
| 4 | SSH host keys | Now | [VPS-auditable] | ⭐⭐⭐ |
| 5 | Post-quantum TLS | Now | [VPS-auditable] | ⭐⭐⭐ |
| 6 | Certificate chains / Chrome P-256 cutoff | Now | [VPS-auditable] | ⭐⭐ |
| 7 | Updates | Now | [Mixed] | ⭐ |
| 8 | VPN protection | Now | [Mixed] | ⭐⭐ |
| 9 | Crypto inventory | Next | [Mixed] | ⭐⭐ |
| 10 | Certificate renewal automation | Next | [VPS-auditable] | ⭐⭐ |
| 11 | Private CA | Next | [VPS-auditable] | ⭐⭐⭐ |
| 12 | Signing | Next | [Mixed] | ⭐⭐⭐ |
| 13 | Passkeys / MFA | Next | [User-side / Manual] | ⭐ |
| 14 | Email and encrypted messages | Next | [Mixed] | ⭐⭐ |
| 15 | Password manager and vendors | Next | [User-side / Manual] | ⭐ |
| 16 | Backups and data at rest | Next | [Mixed] | ⭐ |
| 17 | Banking and wallets | Next | [User-side / Manual] | ⭐ |
| 18 | Isolate and monitor | Ongoing | [Mixed] | ⭐⭐ |
| 19 | Emergency runbook | Ongoing | [Mixed] | ⭐⭐ |
| 20 | Watch list | Ongoing | [Mixed] | ⭐ |

---

## Deadlines

| Date | What happens | Who sets it | Status | Items |
| --- | --- | --- | --- | --- |
| 2026-03-15 | Public TLS certificates issued from now on may last 200 days max (in force) | CA/Browser Forum (SC-081v3) | ✅ Confirmed | 6, 10 |
| 2026-10-06 | OpenSSH 10.6 released with hybrid `ssh-mldsa44-ed25519` (10.6p2 on Nov 5) | OpenSSH | ✅ Confirmed | 1, 3, 4, 20 |
| 2026-10-27 | NIST IR 8547 (final): quantum-vulnerable public-key crypto deprecated after 2030, disallowed after 2035 | NIST | ✅ Confirmed | 9, 20 |
| 2026-12-01/02 | NSA advisory "Immediate Actions to Push Toward Post-Quantum" (no deadline of its own) | NSA | ✅ Confirmed | 1–5, 8, 9, 18 |
| 2026-12-03 | OpenSSH development code: P-384 default keys, hybrid-first signatures (not released) | OpenSSH | ✅ Confirmed | 3, 20 |
| 2026-12-03 | Chrome announces it will distrust P-256 CA keys and urges X25519MLKEM768 | Google | ✅ Confirmed | 5, 6 |
| 2027-02-10 | Let's Encrypt default certificates become 64 days | Let's Encrypt | ✅ Confirmed | 10 |
| Early 2027 | Merkle Tree Certificates expected in Chrome | Google + CAs | ⚠️ No exact date | 20 |
| 2027-03-15 | **Chrome stops trusting P-256 CA keys**; public certificates 100 days max | Google; CA/Browser Forum | ✅ Confirmed | 5, 6, 10 |
| 2028-02-16 | Let's Encrypt default certificates become 45 days | Let's Encrypt | ✅ Confirmed | 10 |
| 2029-03-15 | Public TLS certificates 47 days max | CA/Browser Forum | ✅ Confirmed | 10 |
| 2030-12-31 | US federal high-value systems must use PQC for key establishment | US government | ✅ Confirmed (federal only) | 9, 20 |
| After 2030 / 2035 | NIST deprecates, then disallows, quantum-vulnerable public-key algorithms | NIST | ✅ Confirmed | 9 |

---

# Guides

Each guide has: why it matters, read-only **audit** commands, a **fix plan** for the engineer (never run by the agent), how to verify, and rollback. Platform steps are shown side by side.

---

<a id="guide-1"></a>

## Guide 1. Update OpenSSH — [VPS-auditable]

> 🔴 Critical · ⭐⭐ Medium · Affects: SSH logins, Git over SSH, SFTP/SCP

**Why:** Post-quantum SSH protection arrives through updates. `mlkem768x25519-sha256` was added in OpenSSH 9.9 and became the default in 10.0. The hybrid key type `ssh-mldsa44-ed25519` needs 10.6+ on both ends.

| OpenSSH version | What changed |
| --- | --- |
| 9.0 | `sntrup761x25519-sha512@openssh.com` becomes the default KEX |
| 9.9 | Adds `mlkem768x25519-sha256` |
| 10.0 | `mlkem768x25519-sha256` becomes the default |
| 10.1 | Client warns on non-PQ connections (`WarnWeakCrypto`) |
| 10.6 | Enables `ssh-mldsa44-ed25519` host and user keys |

Typical distro versions (check with `ssh -V`, don't assume): Ubuntu 22.04 ships 8.9, Ubuntu 24.04 ships 9.6 (`sntrup761` in OpenSSH), Ubuntu 26.04 LTS ships 10.2, Ubuntu 26.10 ships 10.5, Debian 12 ships 9.2, Debian 13 ships 10.0. `ssh-mldsa44-ed25519` needs OpenSSH 10.6. On Debian 13 that package is in `trixie-backports`. Ubuntu 26.04 LTS and 26.10 do not ship it. macOS ships Apple's build. Windows uses Win32-OpenSSH.

### Audit (read-only)

Linux / macOS (server or client):

```bash
ssh -V
ssh -Q kex | grep -Ei 'mlkem|sntrup'      # empty = no PQ key exchange available
ssh -Q key | grep -i mldsa                # lists ssh-mldsa44-ed25519 on 10.6+
command -v ssh                            # which ssh binary runs
```

Linux server, which sshd is running:

```bash
sudo sshd -T 2>/dev/null | head -1 >/dev/null; sshd -V 2>&1 || ssh -V
systemctl is-active ssh sshd 2>/dev/null   # Debian/Ubuntu use ssh.service (ssh.socket may be used); RHEL/Fedora/Arch use sshd
```

macOS client, check for a Homebrew OpenSSH ahead of Apple's:

```bash
which -a ssh
/usr/bin/ssh -V
brew list --versions openssh 2>/dev/null
```

Windows (PowerShell), client or server. `vps-pqc-readiness` does not run here; record the same queries. Win32-OpenSSH had not shipped the standard hybrid key type in the newest build at the time of writing (10.4 Preview). Watch [Win32-OpenSSH releases](https://github.com/PowerShell/Win32-OpenSSH/releases). Schannel hybrid TLS is a separate Microsoft note.

```powershell
ssh -V
Get-Command ssh | Select-Object Source
ssh -Q kex
ssh -Q key
(Get-CimInstance Win32_Service -Filter "Name='sshd'").PathName
```

**Decision:** if `mlkem768x25519-sha256` is listed, the minimum is covered. If it is missing but `sntrup761x25519-sha512` or `sntrup761x25519-sha512@openssh.com` is listed (OpenSSH 9.6 prints only the `@openssh.com` name), that hybrid is an acceptable stopgap for peers that speak it (note: GitLab and Bitbucket refuse sntrup from some client versions). It is not the ML-KEM hybrid stage. `vps-pqc-readiness` labels that host `non-PQC` until `mlkem768x25519-sha256` is listed and `openssl version` is 3.5 or newer. If neither PQ key exchange is listed, the fix plan is an upgrade.

### Fix plan (engineer runs this)

| Platform | Command |
| --- | --- |
| Ubuntu / Debian | `sudo apt update && sudo apt install --only-upgrade openssh-server openssh-client`. If the release's package is older than 9.9 (Ubuntu 22.04 and 24.04, Debian 12), plan a release upgrade with a snapshot first. Ubuntu 26.04 LTS ships OpenSSH 10.2 and Ubuntu 26.10 ships OpenSSH 10.5, both with hybrid key exchange by default. Debian 13 ships OpenSSH 10.0. `ssh-mldsa44-ed25519` needs OpenSSH 10.6, which on Debian 13 is in `trixie-backports` and is not in Ubuntu 26.04 or 26.10. |
| RHEL / Fedora / Rocky / Alma | `sudo dnf upgrade openssh-server openssh-clients` |
| Arch | `sudo pacman -Syu openssh` |
| macOS | Update macOS. For 10.6 features on the client side, `brew install openssh` puts a newer `ssh` in `/opt/homebrew/bin` next to Apple's `/usr/bin/ssh`; see the pq-migrate openssh cookbook for PATH and Keychain caveats. |
| Windows | Windows Update, then `winget search OpenSSH` and install the Microsoft package if needed. Restart with `Restart-Service sshd`. |

Before upgrading a server: take a snapshot or back up `/etc/ssh` (`sudo cp -a /etc/ssh /etc/ssh.bak-$(date +%Y%m%d-%H%M)`), keep the session open.

### Verify

```bash
ssh -V && ssh -Q kex | grep mlkem768x25519-sha256
systemctl is-active ssh || systemctl is-active sshd
```

### Common mistakes and rollback

- Two OpenSSH copies, with the old one first on PATH.
- Restarting the server before testing the client.
- Leaving experimental `@openssh.com` hybrid key names in configs; an unknown name can stop sshd after an upgrade.
- Rollback: reinstall the previous package version from the package cache, or restore the provider snapshot.

---

<a id="guide-2"></a>

## Guide 2. Prefer post-quantum key exchange for SSH — [VPS-auditable]

> 🔴 Critical · ⭐⭐ Medium

**Why:** Key exchange protects the session key. If a classical method (X25519, P-256, old DH) is negotiated, recorded traffic could be decrypted later. A newer OpenSSH can still negotiate a classical method if a config pins one first, or if macOS's `/etc/ssh/crypto/apple.conf` puts `ecdh-sha2-nistp256` first. **Always check the effective order and the negotiated algorithm, not just the version.**

**Target (pq-migrate default):** hybrids first, classical fallback kept:

```txt
KexAlgorithms mlkem768x25519-sha256,sntrup761x25519-sha512,sntrup761x25519-sha512@openssh.com,curve25519-sha256
```

### Audit (read-only)

Server (Linux, macOS server):

```bash
sudo sshd -T | grep -i '^kexalgorithms'                      # effective server order
sudo grep -rniE '^[[:space:]]*(Include|KexAlgorithms)' /etc/ssh/sshd_config /etc/ssh/sshd_config.d/ 2>/dev/null
```

Client (Linux / macOS):

```bash
ssh -G <host> | grep -i '^kexalgorithms'                     # effective client order after all Include lines
grep -rniE '^[[:space:]]*KexAlgorithms' ~/.ssh/config /etc/ssh/ssh_config /etc/ssh/ssh_config.d/ /etc/ssh/crypto/ 2>/dev/null
ssh -v -o BatchMode=yes -o ConnectTimeout=5 <host> exit 2>&1 | grep 'kex: algorithm'
```

Windows (PowerShell), server or client:

```powershell
sshd -T | Select-String -Pattern '^kexalgorithms'
Select-String -Path C:\ProgramData\ssh\sshd_config -Pattern 'KexAlgorithms'
ssh -G <host> | Select-String -Pattern '^kexalgorithms'
ssh -v <host> exit 2>&1 | Select-String "kex: algorithm"
```

`pq` = `mlkem768x25519-sha256` or `sntrup761x25519-sha512` negotiated. `classical` = `curve25519-sha256`, `ecdh-sha2-*`, `diffie-hellman-*`.

### Fix plan (engineer runs this)

Only needed when the negotiated KEX is classical or a pin puts a classical method first.

1. Back up: `sudo cp -a /etc/ssh/sshd_config /etc/ssh/sshd_config.bak-$(date +%Y%m%d-%H%M)` (Linux). Windows: copy `C:\ProgramData\ssh\sshd_config`.
2. Server, Linux: create a drop-in (only if the main file has `Include /etc/ssh/sshd_config.d/*.conf`, which Ubuntu and Debian do by default):

```bash
printf '%s\n' 'KexAlgorithms mlkem768x25519-sha256,sntrup761x25519-sha512,sntrup761x25519-sha512@openssh.com,curve25519-sha256' | sudo tee /etc/ssh/sshd_config.d/60-pqc-kex.conf
sudo sshd -t && sudo systemctl reload ssh    # or: sudo systemctl reload sshd
```

   Note: the **first** obtained value wins for most sshd keywords, so a `KexAlgorithms` line earlier in `sshd_config` overrides the drop-in. Check with `sudo sshd -T | grep -i kexalgorithms`.
3. Server, Windows: add the same line near the top of `C:\ProgramData\ssh\sshd_config`, above any `Match` block; run `sshd -t`; `Restart-Service sshd`.
4. Client, macOS where Apple's defaults put P-256 first: in `~/.ssh/config`:

```txt
Host *
  KexAlgorithms ^mlkem768x25519-sha256,sntrup761x25519-sha512
```

5. Client, any OS: if `~/.ssh/config` (Windows: `C:\Users\<user>\.ssh\config`) pins `KexAlgorithms` to a classical list, remove the pin or put the hybrids first.

Do **not** set the server to hybrids only while old clients may still connect; that locks them out.

### Verify

```bash
ssh -v <host> exit 2>&1 | grep 'kex: algorithm'     # expect mlkem768x25519-sha256
sudo sshd -T | grep -i '^kexalgorithms'              # hybrids first, curve25519-sha256 still present
```

### Rollback

Delete the drop-in (or restore the backup), run `sudo sshd -t`, reload.

---

<a id="guide-3"></a>

## Guide 3. SSH login keys — [VPS-auditable]

> 🔴 Listed under Now · ⭐⭐ Medium

**Guidance (pq-migrate default):** keep existing **Ed25519** login keys (with a strong passphrase) for now. Move to the hybrid post-quantum type **`ssh-mldsa44-ed25519`** only when `ssh -Q key` lists it on **both** the client and the server (OpenSSH 10.6+) and the Git host or other services accept it. **Do not force ECDSA P-521 keys now.** The original checklist suggested P-521 as an interim step; this copy does not, because the hybrid type is the post-quantum target and a forced key swap adds lock-out risk without post-quantum signatures.

### Audit (read-only)

Linux / macOS client:

```bash
for f in ~/.ssh/*.pub; do [ -f "$f" ] && ssh-keygen -lf "$f"; done    # bits and type only; no key material printed
ssh -Q key | grep -i mldsa
```

Server, which key types are accepted and which are installed (types only):

```bash
sudo sshd -T | grep -iE '^(pubkeyacceptedalgorithms|pubkeyacceptedkeytypes)'
sudo awk '{print $1}' /root/.ssh/authorized_keys 2>/dev/null | sort | uniq -c
for u in $(ls /home 2>/dev/null); do sudo awk '{print $1}' "/home/$u/.ssh/authorized_keys" 2>/dev/null | sort | uniq -c | sed "s|^|$u: |"; done
```

Windows:

```powershell
Get-ChildItem C:\Users\<user>\.ssh\*.pub | ForEach-Object { ssh-keygen -lf $_.FullName }
ssh -Q key
```

### Fix plan (engineer runs this, later)

When both ends list `ssh-mldsa44-ed25519`:

```bash
ssh-keygen -t mldsa44-ed25519 -f ~/.ssh/id_mldsa44_ed25519 -C "<comment>"
```

1. Add the new public key **alongside** the existing key in `authorized_keys`.
2. Test in a new session with `ssh -i ~/.ssh/id_mldsa44_ed25519 -o IdentitiesOnly=yes <user>@<host>`.
3. Only after the new key works, and only if the user wants it, remove the old key line.
4. Keys made with the experimental `ssh-mldsa44-ed25519@openssh.com` type (OpenSSH 10.4/10.5) must be regenerated.

Standing project rule: root login stays enabled until a key login as the admin user is confirmed.

### Verify

```bash
ssh -v <user>@<host> exit 2>&1 | grep -E 'Server accepts key|Authenticated'
```

### Rollback

The old key stays in place until the new one is confirmed, so nothing is lost. If locked out, use the provider console to restore the old `authorized_keys` line.

---

<a id="guide-4"></a>

## Guide 4. SSH host keys — [VPS-auditable]

> 🔴 Listed under Now · ⭐⭐⭐ Advanced

**Guidance (pq-migrate default):** inventory the host keys and record their fingerprints. Keep the existing host keys for now. Add a hybrid **`ssh-mldsa44-ed25519`** host key when the server and the clients both support it (OpenSSH 10.6+). **Do not replace host keys with ECDSA P-521 now**, and do not restrict `HostKeyAlgorithms` in a way that locks out clients.

### Audit (read-only)

Linux / macOS server:

```bash
for f in /etc/ssh/ssh_host_*_key.pub; do ssh-keygen -lf "$f"; done
sudo sshd -T | grep -iE '^(hostkey|hostkeyalgorithms) '
```

Windows server:

```powershell
Get-ChildItem C:\ProgramData\ssh\ssh_host_*.pub | ForEach-Object { ssh-keygen -lf $_.FullName }
```

Client side, what the server offers:

```bash
ssh -vv -o BatchMode=yes <host> exit 2>&1 | grep -E 'Server host key|server-sig-algs'
```

### Fix plan (engineer runs this, later)

When both ends support it:

```bash
sudo ssh-keygen -t mldsa44-ed25519 -N '' -f /etc/ssh/ssh_host_mldsa44_ed25519_key
# add: HostKey /etc/ssh/ssh_host_mldsa44_ed25519_key   (keep the existing HostKey lines too)
sudo sshd -t && sudo systemctl reload ssh
ssh-keygen -lf /etc/ssh/ssh_host_mldsa44_ed25519_key.pub    # publish the fingerprint out of band
```

Windows path: `C:\ProgramData\ssh\ssh_host_mldsa44_ed25519_key`.

If a host key changes, clients see a warning. Compare the new fingerprint through a trusted channel (provider console) before accepting it.

### Verify

`ssh -v <host> exit 2>&1 | grep 'Server host key'` shows the expected type and fingerprint.

### Rollback

Remove the added `HostKey` line, `sshd -t`, reload. Old host key files stay on disk.

---

<a id="guide-5"></a>

## Guide 5. Post-quantum TLS for services you run — [VPS-auditable]

> 🔴 Critical · ⭐⭐⭐ Advanced

**Why:** TLS key exchange is exposed to harvest-now-decrypt-later. Target: **TLS 1.3 with `X25519MLKEM768` negotiated** (pq-migrate default, and what Chrome recommends). OpenSSL 3.5+ enables the hybrid by default.

### Audit (read-only)

What serves TLS:

```bash
sudo ss -tlnp | grep -E ':(443|8443|465|587|993|995)\b'
openssl version
nginx -V 2>&1 | grep -o 'OpenSSL [0-9.]*'      # which OpenSSL nginx was built with
```

Windows: `Get-NetTCPConnection -State Listen | Where-Object LocalPort -in 443,8443,993,995,465,587`

On the wire (needs OpenSSL 3.5+ locally; on macOS use Homebrew OpenSSL, since `/usr/bin/openssl` is LibreSSL):

```bash
# 1. Does the server support the hybrid? Offer only the hybrid.
openssl s_client -connect <host>:443 -servername <host> -tls1_3 -groups X25519MLKEM768 -brief </dev/null
# 2. What does a normal client get? Offer the hybrid first, then X25519.
openssl s_client -connect <host>:443 -servername <host> -tls1_3 -groups X25519MLKEM768:X25519 -brief </dev/null
```

`pq` needs both probes to show `X25519MLKEM768` (or another PQ hybrid). Check each hostname and port separately, including services behind a CDN or reverse proxy (Caddy, Traefik, HAProxy, nginx).

### Fix plan (engineer runs this)

| Situation | Fix |
| --- | --- |
| System OpenSSL older than 3.5 (stock Ubuntu 22.04 and 24.04, Debian 12) | Check `openssl version` before probing. Ubuntu 26.04 LTS ships OpenSSL 3.5, Ubuntu 26.10 ships OpenSSL 4.0, and Debian 13 ships OpenSSL 3.5. Ubuntu 24.04 OpenSSL 3.5 backports are in progress, so a 24.04 host is probeable only after `openssl version` reports 3.5 or newer. Plan a release upgrade with a snapshot when the release package is still 3.0. Package upgrade only: `sudo apt install --only-upgrade openssl libssl3t64` on Ubuntu 26.04 and Debian 13, or the `libssl4` package on Ubuntu 26.10, where that package exists. RHEL family: `sudo dnf upgrade openssl openssl-libs`. |
| nginx with OpenSSL 3.5+ but a pinned classical group list | In `http` or `server`: `ssl_protocols TLSv1.2 TLSv1.3;` and, if groups are pinned, `ssl_ecdh_curve X25519MLKEM768:X25519:secp256r1:secp384r1;`. Then `sudo nginx -t && sudo systemctl reload nginx`. |
| Apache httpd 2.4.64+ with OpenSSL 3.5+ | Usually default; if pinned, `SSLOpenSSLConfCmd Groups X25519MLKEM768:X25519:secp256r1:secp384r1`. |
| Caddy / Traefik | Current builds prefer the hybrid by default; check the version and its curve settings. |
| RHEL 9 family | `sudo update-crypto-policies --set DEFAULT:PQ` if the policy keeps OpenSSL classical. |
| Containers | Move the `FROM` line to an image based on Debian 13 or a current release, then rebuild. |
| Windows IIS / Schannel | Depends on the Windows build; check Microsoft's documentation. |

Never install a source-built OpenSSL into the system loader path.

### Verify

Repeat both probes; both must negotiate the hybrid. In a browser: DevTools → Security → Connection shows TLS 1.3 and X25519MLKEM768.

### Rollback

Restore the saved config (`sudo cp -a nginx.conf.bak nginx.conf`), test, reload.

---

<a id="guide-6"></a>

## Guide 6. Certificate chains before Chrome's P-256 cutoff (Mar 15, 2027) — [VPS-auditable]

> 🔴 Critical · ⭐⭐ Medium · Hard deadline **Mar 15, 2027**

**Why:** From Mar 15, 2027, Chrome intends to stop trusting CA keys that use ECDSA P-256. Visitors then see a full-page warning. Google also recommends moving site keys off P-256 to P-384.

### Audit (read-only, Linux / macOS / Windows with OpenSSL)

```bash
# Print every certificate the server sends, with subject, issuer and public key type (no files written)
openssl s_client -connect <host>:443 -servername <host> -showcerts </dev/null 2>/dev/null \
  | openssl crl2pkcs7 -nocrl -certfile /dev/stdin \
  | openssl pkcs7 -print_certs -text -noout \
  | grep -E 'Subject:|Issuer:|Public Key Algorithm|Public-Key:|ASN1 OID|NIST CURVE'
```

| Result | Meaning |
| --- | --- |
| Any **CA** certificate in the chain uses ECDSA P-256 | 🔴 Replace before Mar 15, 2027 |
| The site's own key is ECDSA P-256 or RSA 2048 | 🟠 Recommended: move to P-384 or RSA 3072+ |
| All ECDSA P-384 or RSA 3072+ | 🟢 Fine for this deadline |

Check every hostname (www, api, mail) separately.

### Fix plan (engineer runs this)

- certbot: `sudo certbot certonly --nginx -d <host> --key-type ecdsa --elliptic-curve secp384r1` (or `--force-renewal` for an existing lineage).
- acme.sh: `acme.sh --issue -d <host> --keylength ec-384 --server letsencrypt`.
- Caddy: check the Caddy documentation for the certificate key-type option in your version, or supply a P-384 certificate.
- If the CA chain itself uses P-256, ask the CA or switch to a CA whose chain uses P-384 or RSA 3072+.

### Verify

Re-run the audit; no P-256 CA in the chain, and the live server serves the new certificate.

### Rollback

Keep the previous certificate and key until the new one has worked for a few days.

---

<a id="guide-7"></a>

## Guide 7. Updates: OS, packages, browsers, apps, firmware — [Mixed]

> 🔴 Critical · ⭐ Easy

**Why:** Most post-quantum protection arrives through normal updates. Current browsers already use `X25519MLKEM768` with servers that support it.

### Audit (read-only) — server [VPS-auditable]

| Platform | Command |
| --- | --- |
| Ubuntu / Debian | `apt list --upgradable 2>/dev/null`; `cat /etc/apt/apt.conf.d/20auto-upgrades 2>/dev/null`; `systemctl is-enabled unattended-upgrades`; `[ -f /var/run/reboot-required ] && cat /var/run/reboot-required` |
| RHEL / Fedora | `dnf -q check-update`; `systemctl is-enabled dnf-automatic.timer` |
| Arch | `checkupdates` (pacman-contrib) |
| macOS | `softwareupdate -l`; `brew outdated` |
| Windows | `winget upgrade` |

### Server fix plan (engineer runs this)

- Ubuntu / Debian: `sudo apt update && sudo apt upgrade`, then reboot if `/var/run/reboot-required` exists. Enable unattended security upgrades if off.
- RHEL / Fedora: `sudo dnf upgrade`. Arch: `sudo pacman -Syu`. macOS: `sudo softwareupdate -ia`.
- Take a provider snapshot before large upgrades.

### User-side / Manual — personal devices

- Windows: Settings → Windows Update; `winget upgrade --all`.
- macOS: System Settings → General → Software Update; `brew upgrade`.
- Linux desktop: the distro's update tool or the commands above.
- Browsers: Chrome `chrome://settings/help`, Edge `edge://settings/help`, Firefox ☰ → Help → About Firefox.
- Router, BIOS/UEFI and phone firmware from the vendor.

### Verify

No pending security updates; browser connection to a large site shows X25519MLKEM768.

---

<a id="guide-8"></a>

## Guide 8. Post-quantum VPN protection — [Mixed]

> 🔴 Critical · ⭐⭐ Medium

**Why:** WireGuard uses Curve25519. Its protection against harvest-now-decrypt-later is a **pre-shared key (PSK)** per peer pair. Tailscale is WireGuard-based. IPsec/IKEv2 should drop IKE groups 22–24 and prefer a post-quantum additional key exchange where supported.

### Audit (read-only) — server [VPS-auditable]

```bash
tailscale version 2>/dev/null
tailscale status 2>/dev/null | head -20
sudo wg show 2>/dev/null | grep -E '^(interface|peer|preshared key)'    # shows only whether a PSK is set, never its value
sudo grep -ciE '^[[:space:]]*PresharedKey' /etc/wireguard/*.conf 2>/dev/null
sudo ipsec statusall 2>/dev/null | head -20; sudo swanctl --list-conns 2>/dev/null | head -40
```

Check the Tailscale and WireGuard cookbooks in `pq-migrate` for the current post-quantum status of each product.

### Fix plan (engineer runs this)

- WireGuard: generate a PSK with `wg genpsk` (store it privately), add the same `PresharedKey = ...` under the matching `[Peer]` on **both** ends, one PSK per peer pair, then `sudo wg syncconf <if> <(sudo wg-quick strip <if>)`. Windows: `& "C:\Program Files\WireGuard\wg.exe" genpsk` and edit the tunnel in the app.
- If the WireGuard tunnel is the only way in, keep another way in open.
- strongSwan: remove DH groups 22–24; prefer ML-KEM additional key exchange if supported, otherwise group 20 (P-384) with AES-256-GCM.

### User-side / Manual

Commercial VPN apps on personal devices: look for a "post-quantum" setting, or ask the provider whether it supports ML-KEM.

### Verify

Tunnel reconnects and shows a recent handshake. A PSK on only one side makes the handshake fail, which proves it is in use.

### Rollback

Remove the `PresharedKey` line on both sides.

---

<a id="guide-9"></a>

## Guide 9. Build a crypto inventory — [Mixed]

> 🟠 High · ⭐⭐ Medium

**Why:** NSA step 1 is "inventory where cryptography is currently used", looking for DSA, curves other than P-384/P-521, EdDSA, deprecated DH groups, and RSA under 3072.

### Audit (read-only) — server [VPS-auditable]

Run the `pq-migrate` sweep if installed. A VPS host audit is `bash <skill-dir>/scripts/detect.sh --machine` only. Pass `--repo <project-dir>` only for that project directory, never for `$HOME`, and never run the script with no flags. Otherwise:

```bash
ssh -V; openssl version
for f in /etc/ssh/ssh_host_*_key.pub; do ssh-keygen -lf "$f"; done
sudo grep -rhoE '^(ssh-|ecdsa-|sk-)[a-z0-9@.-]+' /home/*/.ssh/authorized_keys /root/.ssh/authorized_keys 2>/dev/null | sort | uniq -c
sudo find /etc/ssl /etc/letsencrypt/live /etc/nginx /etc/caddy -name '*.crt' -o -name 'cert*.pem' -o -name 'fullchain.pem' 2>/dev/null | sort -u
git config --global --get gpg.format; git config --global --get user.signingkey >/dev/null && echo "git signing configured"
lsblk -o NAME,TYPE,FSTYPE | grep -i crypt   # LUKS volumes
```

macOS: `security find-identity -v` lists identities; `fdesetup status` shows FileVault.
Windows: `Get-ChildItem Cert:\LocalMachine\My` and `Get-BitLockerVolume`.

Inventory table columns: System | Where | Algorithm and key size | Flagged? | Owner | Target date | Status.

### User-side / Manual

Add rows for personal SSH keys, websites and domains, VPN, Wi-Fi (WPA3 preferred, long random password), password manager, email/PGP/S/MIME keys, passkeys and security keys, backups, code signing, wallets, and IoT devices.

### Verify

Every row has an owner, a target date and a status; no flagged row lacks a plan.

---

<a id="guide-10"></a>

## Guide 10. Automate and verify certificate renewals — [VPS-auditable]

> 🟠 High · ⭐⭐ Medium

**Why:** Certificate lifetimes keep shrinking (200 → 100 → 47 days; Let's Encrypt defaults to 64 days on Feb 10, 2027, then 45 days on Feb 16, 2028). Automatic, verified renewal makes algorithm swaps quick.

### Audit (read-only)

```bash
systemctl list-timers --all | grep -Ei 'certbot|acme|renew'
crontab -l 2>/dev/null | grep -Ei 'certbot|acme|renew'; sudo ls /etc/cron.d 2>/dev/null
certbot certificates 2>/dev/null
echo | openssl s_client -connect <host>:443 -servername <host> 2>/dev/null | openssl x509 -noout -enddate -issuer
```

Windows: check Task Scheduler for the ACME client (for example win-acme). macOS: `launchctl list | grep -i acme`.

### Fix plan (engineer runs this)

- Install or enable the renewal timer: `sudo systemctl enable --now certbot.timer` (or snap's `snap.certbot.renew.timer`).
- Dry run: `sudo certbot renew --dry-run`.
- Make renewal reload the web server (deploy hook), for example `--deploy-hook "systemctl reload nginx"`.
- P-384 keys if the user chooses: see Guide 6.
- Turn on failure alerts (ACME client email or an expiry monitor).

### Verify

Dry run succeeds; after a real renewal the live expiry date moves forward and the server serves the new certificate.

---

<a id="guide-11"></a>

## Guide 11. Private CA (only if you run one) — [VPS-auditable]

> 🟠 High · ⭐⭐⭐ Advanced · N/A if there is no private CA

**Why:** A chain is only as strong as its weakest certificate. NSA: stand up PQC CAs and roots; if ML-DSA is not possible, roots should be RSA 3072 or P-384.

### Audit (read-only)

```bash
for f in <ca-cert-paths>; do openssl x509 -in "$f" -noout -subject -text | grep -E 'Subject:|Public Key Algorithm|Public-Key|Signature Algorithm'; done
step version 2>/dev/null; vault status 2>/dev/null | head -5
```

Windows AD CS: check the CA certificate's public key in the Certification Authority console; ML-DSA support depends on the Windows Server version.

### Fix plan (engineer runs this)

Needs OpenSSL 3.5+ for ML-DSA. Create keys on a trusted offline machine; the agent never generates keys.

```bash
openssl genpkey -algorithm ML-DSA-87 -out root-mldsa87.key
openssl req -x509 -new -key root-mldsa87.key -subj "/CN=Example Private Root CA (ML-DSA-87)" -days 3650 -out root-mldsa87.crt
openssl x509 -in root-mldsa87.crt -noout -text | grep 'Signature Algorithm'
```

Fallback where clients cannot use ML-DSA: P-384 or RSA 3072+ with SHA-384.

Windows fallback (PowerShell): `New-SelfSignedCertificate -Type Custom -Subject "CN=Example Private Root CA (P-384)" -KeyAlgorithm ECDSA_nistP384 -HashAlgorithm SHA384 -KeyUsage CertSign,CRLSign -CertStoreLocation Cert:\CurrentUser\My`

Keep the root key offline, use an intermediate for daily issuing, run old and new roots side by side, and remove the old root only after every client works.

### Verify

Internal certificates chain to the new root; the old root is gone from trust stores.

---

<a id="guide-12"></a>

## Guide 12. Code, script and firmware signing — [Mixed]

> 🟠 High · ⭐⭐⭐ Advanced

**Why:** Forged signatures could make malware look legitimate. CNSA 2.0 allows ML-DSA-87, and LMS/XMSS for firmware. Interim: ECDSA P-384 or RSA 3072+ with SHA-384.

### Audit (read-only) — [VPS-auditable] for Git signing config

```bash
git config --global --get gpg.format
git config --global --get commit.gpgsign
git config --global --get user.signingkey >/dev/null && echo "signing key configured"
gpg --list-secret-keys --keyid-format long 2>/dev/null | grep -E '^(sec|ssb)'   # key IDs and algorithms only
```

For an SSH signing key, show its type: `ssh-keygen -lf <public-key-file>`.

Windows: `Get-ChildItem Cert:\CurrentUser\My -CodeSigningCert`.

### Fix plan (engineer runs this)

- Prefer a **separate** key for signing.
- Keep the current signing key until the hybrid post-quantum type is supported by the signing tool and the Git host; GitHub did not accept `ssh-mldsa44-ed25519` as of Dec 9, 2026 (pq-migrate, [reported]).
- Interim stronger classical option where verifiers require it: ECDSA P-384 or RSA 3072+.
- Windows Authenticode: `Set-AuthenticodeSignature -FilePath C:\path\to\script.ps1 -Certificate $cert -HashAlgorithm SHA384`.
- Linux packages: `dpkg-sig`/`debsigs`, `rpm --addsign`, or `cosign`; check each tool's PQC support.

### User-side / Manual

Personal code-signing certificates, published apps, and firmware signing.

### Verify

Signatures validate; new commits show as verified; the signing algorithm matches the plan.

---

<a id="guide-13"></a>

## Guide 13. Passkeys and phishing-resistant MFA — [User-side / Manual]

> 🟠 High · ⭐ Easy

**Why:** Strong MFA still protects accounts if one algorithm breaks, and it defends against "your crypto is broken" phishing. Most passkeys and security keys today use P-256 or Ed25519; there is no post-quantum passkey to buy yet, but passkeys are far safer than passwords plus SMS.

1. List your 10 most important accounts, starting with primary email and the password manager, plus the VPS provider, domain registrar, GitHub and bank.
2. Add a passkey to each (Windows Hello, macOS/iOS passkeys in iCloud Keychain, Android/Google password manager) and a hardware security key as backup.
3. Remove SMS as a sign-in method where possible; update recovery contacts.
4. Save recovery codes in the password manager and on paper.
5. Turn on new sign-in alerts.

**Check:** each top account has at least two strong methods and saved recovery codes. Add new methods before removing old ones.

---

<a id="guide-14"></a>

## Guide 14. Email and encrypted messages — [Mixed]

> 🟠 High · ⭐⭐ Medium

**Why:** Email stored on servers for years is a harvest-now-decrypt-later target. Many PGP keys use Curve25519/Ed25519; S/MIME certificates are often P-256 or RSA 2048.

### Audit (read-only) — mail server on the VPS [VPS-auditable]

```bash
sudo ss -tlnp | grep -E ':(25|465|587|993|995)\b'
for p in 465 993; do echo | openssl s_client -connect <mail-host>:$p -tls1_3 -groups X25519MLKEM768 -brief 2>&1 | grep -E 'Protocol|group|alert'; done
```

Fix plan: apply Guide 5 to the mail server's TLS ports.

### User-side / Manual — PGP/S/MIME and messengers

```bash
gpg --version
gpg --list-keys --keyid-format long
```

- `ed25519` / `cv25519` or `rsa2048` is flagged; `rsa3072`+ or `nistp384` is an acceptable interim.
- Best: post-quantum or composite options if your GnuPG version supports them. Interim: `gpg --expert --full-generate-key` → RSA 4096 or ECC P-384.
- Sign the new key with the old one, share it, set the old key to expire, and **keep the old private key** to read old mail.
- S/MIME renewal: ask for P-384 or RSA 3072+.
- Keep Signal, iMessage and other messengers updated; they have added post-quantum protection.
- Back up the new private key and revocation certificate encrypted and offline.

---

<a id="guide-15"></a>

## Guide 15. Password manager and vendor PQC questions — [User-side / Manual]

> 🟠 High · ⭐ Easy

**Why:** Much of your security is controlled by vendors. NSA: contact vendors to assess PQC readiness.

Send each vendor (password manager, VPS host, VPN, cloud storage, bank, registrar):

```txt
Subject: Post-quantum cryptography readiness

Hi,
Following the NSA's Dec 2026 advisory "Immediate Actions to Push Toward Post-Quantum", could you tell me:
1. Do your connections (web, app, API) use hybrid post-quantum key exchange (e.g. X25519MLKEM768)?
2. What algorithms protect my stored data and sharing (e.g. AES-256)? Any Ed25519/X25519/P-256 or RSA-2048 in use?
3. When will you support ML-DSA signatures / post-quantum authentication?
4. Have your CA certificates moved off ECDSA P-256 ahead of Chrome's March 15, 2027 change?
5. Where can I follow your PQC roadmap?
Thanks!
```

Record answers and dates in the inventory. Use a long master password plus a passkey or hardware key; prefer AES-256 vault encryption and strong KDF settings. Ask for algorithm names, and re-ask every 6 months.

---

<a id="guide-16"></a>

## Guide 16. Backups and data at rest (AES-256, SHA-384) — [Mixed]

> 🟠 High · ⭐ Easy

**Why:** AES-256 stays strong against quantum computers; CNSA 2.0 requires AES-256 and SHA-384/512.

### Audit (read-only) — server [VPS-auditable]

```bash
lsblk -o NAME,TYPE,FSTYPE,MOUNTPOINTS | grep -iE 'crypt|luks'
sudo cryptsetup luksDump /dev/<luks-device> 2>/dev/null | grep -Ei 'cipher|Cipher key'
systemctl list-timers --all | grep -Ei 'backup|restic|borg'
restic version 2>/dev/null; borg --version 2>/dev/null    # restic and borg use AES-256 by default
```

LUKS2 default is `aes-xts-plain64` with a 512-bit key (AES-256). Flag anything using AES-128.

macOS: `fdesetup status` (FileVault uses XTS-AES-128 on many Macs; check Apple's documentation for your model).
Windows: `Get-BitLockerVolume | Select-Object MountPoint, VolumeStatus, EncryptionMethod` — `XtsAes256` is the target.

### Fix plan (engineer runs this)

- Server: no in-place cipher change for LUKS; re-encrypting means a backup, then `cryptsetup reencrypt` or a new volume. Plan it with a snapshot.
- Use AES-256 for backup repositories; verify integrity with `sha384sum <file>` (Linux), `shasum -a 384 <file>` (macOS), `Get-FileHash <file> -Algorithm SHA384` (Windows).

### User-side / Manual

- BitLocker: choose XTS-AES-256 when encrypting; decrypting and re-encrypting needs a backup first. Save recovery keys in two places.
- 7-Zip archives: 7z format, AES-256, encrypt file names, long password. Avoid legacy ZipCrypto.

---

<a id="guide-17"></a>

## Guide 17. Banking and crypto wallets — [User-side / Manual]

> 🟠 High · ⭐ Easy

- Banks and brokerages: passkey or the strongest MFA, transaction alerts, updated apps and phone OS, ask about their post-quantum plans.
- Exchanges: passkey or hardware-key MFA, withdrawal allow-lists and confirmation emails, keep only what you need there.
- Self-custody wallets: update firmware and apps only from the official source, don't reuse addresses, follow the wallet maker's official migration announcements.
- Seed phrases: offline only (paper or metal), never typed into a website.
- Ignore "quantum migration" links from email or social media; they are scams.

---

<a id="guide-18"></a>

## Guide 18. Isolate old devices and watch for weak crypto — [Mixed]

> 🟡 Ongoing · ⭐⭐ Medium

**Why:** NSA steps 5–6: configure upgraded products to use only the approved crypto profile, triage non-upgradable systems, and detect residual weak crypto.

### Audit (read-only) — server [VPS-auditable]

```bash
sudo journalctl -u ssh -u sshd --since '7 days ago' --no-pager | grep -Ei 'Accepted|Failed|Disconnected' | tail -50
sudo sshd -T | grep -iE '^(kexalgorithms|ciphers|macs|hostkeyalgorithms|pubkeyaccepted)'
sudo ufw status verbose 2>/dev/null; sudo nft list ruleset 2>/dev/null | head -60; sudo firewall-cmd --list-all 2>/dev/null
sudo fail2ban-client status sshd 2>/dev/null
```

Windows: `Get-WinEvent -LogName OpenSSH/Operational -MaxEvents 50` and `Get-NetFirewallRule -DisplayName "*OpenSSH*"`.
macOS: `log show --predicate 'process == "sshd"' --last 7d` and `/usr/libexec/ApplicationFirewall/socketfilterfw --getglobalstate`.

On OpenSSH 10.1+ clients and 10.6+ servers, weak-crypto warnings show non-PQ connections.

### Fix plan (engineer runs this)

- Monthly: repeat the SSH (Guide 2) and TLS (Guides 5–6) checks.
- Remove weak defaults left in configs after upgrades.
- Firewall restrictions only with the provider console available; a too-strict rule can lock you out.

### User-side / Manual

Home router and IoT: list non-upgradable devices with a plan (replace, isolate, retire); put IoT on a guest or IoT network.

---

<a id="guide-19"></a>

## Guide 19. Crypto-break emergency runbook — [Mixed]

> 🟡 Ongoing · ⭐⭐ Medium

**Why:** If a practical break of 256-bit curves (or later RSA) is confirmed, a pre-written plan lets you rotate quickly and in the right order.

The agent may **draft** this runbook as text for the user to review. It does not execute any step.

```txt
TRIGGER: confirmed public break of [P-256 / X25519 / Ed25519 / RSA-2048 / P-384]
FIRST HOUR
 1. Confirm from 2+ trusted sources (NSA/CISA, OpenSSH, Google, NIST) — NOT from an email link.
 2. SSH: confirm hybrid PQ key exchange (mlkem768x25519-sha256) is negotiated; switch login keys to the strongest type both ends support.
 3. Websites: re-issue certificates with an unaffected algorithm (P-384, or ML-DSA if available); reload servers.
 4. VPN: confirm PQ mode / WireGuard PSKs are on; rotate PSKs.
FIRST DAY
 5. Rotate any key/cert using the broken algorithm (see inventory).
 6. Change passwords + review sessions on top accounts; check for unknown sign-ins.
 7. Re-sign scripts/software with unaffected algorithms.
FIRST WEEK
 8. Ask vendors for status; isolate anything that can't be fixed.
 9. Update this runbook with what worked.
CONTACTS: VPS provider support, domain registrar, bank fraud line, VPN provider
```

- Pre-stage replacements where safe (a spare login key already added, with a passphrase) and know the ACME re-issue command.
- Practise once: rotate an SSH login key with the runbook and time it.
- Review quarterly. Keep a copy somewhere other than the machine you might be locked out of.

---

<a id="guide-20"></a>

## Guide 20. Watch list: upgrades coming soon — [Mixed]

> 🔵 Watch · ⭐ Easy · check monthly

1. **Hybrid SSH keys (`ssh-mldsa44-ed25519`)** — `ssh -Q key | grep -i mldsa` on server and clients. Windows: watch [Win32-OpenSSH releases](https://github.com/PowerShell/Win32-OpenSSH/releases). macOS: Apple's bundled OpenSSH may lag; Homebrew `openssh` can be newer. When both ends support it, plan Guides 3 and 4.
2. **OpenSSH defaults** — development code moved to P-384 default keys and hybrid-first signatures (Dec 3, 2026); watch the [release notes](https://www.openssh.org/releasenotes.html).
3. **Stronger PQ options** — ML-KEM-1024 key exchange in SSH (`ssh -Q kex`), higher ML-DSA levels, browsers offering `SecP384r1MLKEM1024`.
4. **Web certificates** — Chrome P-256 CA cutoff on Mar 15, 2027; Merkle Tree Certificates expected in 2027; Let's Encrypt lifetime changes.
5. **Official guidance** — NSA, CISA and NIST advisories.

Avoid experimental or preview algorithm names in production configs. Keep a "last checked" date for each watch item.
