# Obsidian skills

Vendored copy of [obsidianmd/obsidian-skills](https://github.com/obsidianmd/obsidian-skills).

- License: MIT (`LICENSE`)
- Pin: commit `43d0e1faa2c671b07264cfd5e2406d6f5745eba5` (no release tag)
- Skills: 7
- Toggle: `SKILLPACK_OBSIDIAN=1` or `obsidian-skills` in `INSTALL_SKILLPACKS`

The full upstream tree is in [`upstream/`](upstream/), excluding only `.git`. Skills live at `plugins/obsidian/skills`. [`UPSTREAM_FILES.txt`](UPSTREAM_FILES.txt) lists every vendored path. `vps-skillpacks.sh` copies only directories that contain `SKILL.md` into harness skill directories. Other upstream files stay in this pack and in `/usr/local/share/vpssetup/skillpacks/obsidian-skills`. See [README_Skillpacks.md](../../README_Skillpacks.md) for bump steps.
