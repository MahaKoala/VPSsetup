# Elephant-Goldfish Model

Vendored copy of [google/elephant-goldfish-model](https://github.com/google/elephant-goldfish-model).

- License: Apache-2.0 (`LICENSE`)
- Pin: commit `636786c9706f999006deaf9d729e50580b3ae885` (plugin version `0.2.0`, no release tag)
- Skills: 10
- Toggle: `SKILLPACK_EGM=1` or `elephant-goldfish` in `INSTALL_SKILLPACKS`

The full upstream tree is in [`upstream/`](upstream/), including `site/`, `docs/`, `resources/`, `agents/`, and `scripts/`, excluding only `.git`. [`UPSTREAM_FILES.txt`](UPSTREAM_FILES.txt) lists every vendored path. `vps-skillpacks.sh` copies only directories that contain `SKILL.md` into harness skill directories. Plugin-root files stay in this pack and in `/usr/local/share/vpssetup/skillpacks/elephant-goldfish`. See [README_Skillpacks.md](../../README_Skillpacks.md) for bump steps.
