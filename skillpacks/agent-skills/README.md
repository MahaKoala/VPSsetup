# Addy Osmani agent skills

Vendored copy of [addyosmani/agent-skills](https://github.com/addyosmani/agent-skills).

- License: MIT (`LICENSE`)
- Pin: tag `0.6.20`, commit `6d9652ef3c1d10676d2bd61284e66c86cd3c6b41`
- Skills: 26
- Toggle: `SKILLPACK_AGENT_SKILLS=1` or `agent-skills` in `INSTALL_SKILLPACKS`

The full upstream tree is in [`upstream/`](upstream/), excluding only `.git`. [`UPSTREAM_FILES.txt`](UPSTREAM_FILES.txt) lists every vendored path. `vps-skillpacks.sh` copies only directories that contain `SKILL.md` into harness skill directories. Other upstream files stay in this pack and in `/usr/local/share/vpssetup/skillpacks/agent-skills`. See [README_Skillpacks.md](../../README_Skillpacks.md) for bump steps.
