# Third-party skillpacks

Both packs are off unless you turn them on in the installer menu, export the flag, or use a preset. `dev` enables Matt Pocock's skills. `full-ai` enables both. The snippet below applies once `v1.2.0` is released. That tag does not exist yet.

```bash
TAG="${TAG:-v1.2.0}"
sudo env VPS_SETUP_REF="$TAG" VPS_MENU=1 bash -c "bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/VPSsetup/$TAG/vps-init.sh)"
```

## Matt Pocock skills

- Repository: [mattpocock/skills](https://github.com/mattpocock/skills)
- License: MIT
- Pin: tag `v1.3.2`, commit `d1478fcb140db0b93c0c8df17bcfd311844749d0`
- Flag: `SKILLPACK_MATTPOCOCK=1`
- Ref override: `MATTPOCOCK_SKILLS_REF` (the v1.3.2 pin is checked only for that tag)

The installer downloads the tag tarball, checks the commit, and copies each `SKILL.md` from `skills/engineering`, `skills/productivity`, and `skills/misc`. `deprecated/` and `in-progress/` are skipped. Skills are flattened to `<name>/` and copied into every selected harness skills directory. tmuxai is included only when its skills are enabled. A same-named skill you already created is skipped with a warning. Installed paths are recorded in `/var/lib/vps/skillpacks/installed.tsv` so a second run does not rewrite them.

## Everything Claude Code (ECC)

- Repository: [affaan-m/ecc](https://github.com/affaan-m/ecc)
- License: MIT
- Pin: tag `v2.2.3`, commit `c05b2d6614f62f6db0047669aa4eefb223d478f9`
- Flags: `SKILLPACK_ECC=1`, `ECC_PROFILE` (default `core`), `ECC_REF`, `ECC_CLAUDE_HOOKS` (default `off`)
- Checkout: `/opt/vps/skillpacks/ecc@v2.2.3`

ECC's own `install.sh` is run as the admin user, not root. It installs npm dependencies with `--ignore-scripts`. Profiles are `minimal`, `opencode`, `core`, `developer`, `security`, `research`, and `full`. `full` is about 1000 skills and the menu warns before you choose it.

| Selected harness | ECC target |
|---|---|
| Claude Code | `claude` (`--no-hooks` unless `ECC_CLAUDE_HOOKS=on`) |
| Codex | `codex` |
| Gemini CLI | `gemini` |
| opencode | `opencode` |
| Crush, tmuxai | no ECC target. Skills listed by `install-plan.js --profile <profile> --json` are copied. tmuxai is skipped while its skills are disabled. |

Choosing ECC turns Homebrew on and installs the `node` formula when `node` is not already available. That install is not written back into `BREW_PACKAGES`.
