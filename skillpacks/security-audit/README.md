# Cloudflare security-audit skill

Vendored copy of [cloudflare/security-audit-skill](https://github.com/cloudflare/security-audit-skill).

- License: MIT (`LICENSE`)
- Pin: commit `ff8913ca900023b4b50b7d0db54fb9c321d7d29f` (no release tag)
- Skills: 2 (`skills/security-audit` and `bench/audit-variants/lean`)
- Toggle: `SKILLPACK_SECURITY_AUDIT=1` or `security-audit` in `INSTALL_SKILLPACKS`

The full upstream tree is in [`upstream/`](upstream/), including `bench/` and `containers/`, excluding only `.git`. [`UPSTREAM_FILES.txt`](UPSTREAM_FILES.txt) lists every vendored path. `vps-skillpacks.sh` copies only directories that contain `SKILL.md` into harness skill directories. `bench/`, `containers/`, and other non-skill files stay in this pack and in `/usr/local/share/vpssetup/skillpacks/security-audit`. The skills are a defensive source review workflow. See [README_Skillpacks.md](../../README_Skillpacks.md) for bump steps.
