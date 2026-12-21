# pstack

Vendored copy of [cursor/plugins pstack](https://github.com/cursor/plugins/tree/main/pstack).

- License: MIT (`LICENSE`)
- Pin: `cursor/plugins` commit `6e5454d3122958dd6a90e7299668a37cf2440ec3`, subdirectory `pstack` (plugin version `0.15.51`, no separate tag)
- Skills: 63
- Toggle: `SKILLPACK_PSTACK=1` or `pstack` in `INSTALL_SKILLPACKS`

The full `pstack` subdirectory is in [`upstream/`](upstream/), including `docs/`, `assets/`, and guide images, excluding only `.git`. [`UPSTREAM_FILES.txt`](UPSTREAM_FILES.txt) lists every vendored path. `vps-skillpacks.sh` copies only directories that contain `SKILL.md` into harness skill directories. Other upstream files stay in this pack and in `/usr/local/share/vpssetup/skillpacks/pstack`. See [README_Skillpacks.md](../../README_Skillpacks.md) for bump steps.
