# Elephant-Goldfish Model

Vendored copy of [google/elephant-goldfish-model](https://github.com/google/elephant-goldfish-model).

- License: Apache-2.0 (`LICENSE`)
- Pin: commit `636786c9706f999006deaf9d729e50580b3ae885` (plugin version `0.2.0`, no release tag)
- Skills: 10
- Toggle: `SKILLPACK_EGM=1` or `elephant-goldfish` in `INSTALL_SKILLPACKS`

Skills are flattened to the pack root. `agents/`, `resources/`, `docs/`, and `scripts/` stay beside them because the skills read those plugin-root files. Upstream `site/` and image assets are omitted. After install, harness skill directories contain the skill folders; the supporting files remain in this repository pack and in `/usr/local/share/vpssetup/skillpacks/elephant-goldfish`. See [README_Skillpacks.md](../../README_Skillpacks.md) for bump steps.
