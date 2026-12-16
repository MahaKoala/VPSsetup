# Third-party skillpacks

Both packs are off unless you turn them on in the installer menu, export the flag, or use a preset. `dev` enables Matt Pocock's skills. `full-ai` enables both. `v1.2.0` is the current stable release.

```bash
TAG=v1.2.0
sudo env VPS_SETUP_REF="$TAG" VPS_MENU=1 bash -c "bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/vpssetup/$TAG/vps-init.sh)"
```

Without the menu:

```bash
TAG=v1.2.0
sudo env VPS_SETUP_REF="$TAG" bash -c "bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/vpssetup/$TAG/vps-init.sh)"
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

ECC's own `install.sh` is run as the admin user, not root, with the current directory set to that user's home. Gemini's target writes `./.gemini`, so a root cwd would put those files in `/root` or `/`. The checkout gets `npm install --ignore-scripts` before the OpenCode plugin is built. Every target that accepts hooks is passed `--no-hooks` unless `ECC_CLAUDE_HOOKS=on` (or `1`), which passes `--enable-hooks`. A failed target, clone, or npm install is recorded in `/var/lib/vps/skillpack.warn` and does not stop the other targets, ICSDS, or the checklist. VerifyChecklist shows each line as `!`. The checklist exits 0 when the only problems are warnings. Profiles are `minimal`, `opencode`, `core`, `developer`, `security`, `research`, and `full`. `full` is about 1000 skills and the menu warns before you choose it.

| Selected harness | ECC target |
|---|---|
| Claude Code | `claude` |
| Codex | `codex` |
| Gemini CLI | `gemini` |
| opencode | `opencode` |
| Crush, tmuxai | no ECC target. Skills listed by `install-plan.js --profile <profile> --json` are copied. tmuxai is skipped while its skills are disabled. |

Choosing ECC turns Homebrew on and installs Node.js 18 or newer. Homebrew `node` is preferred. If Homebrew is off, Node.js 20.19.2 is unpacked to `/opt/vps/node` and the distro `nodejs` package is left in place. Installers are run with that binary on `PATH`, because `sudo` would otherwise hide it. The Node install is not written back into `BREW_PACKAGES`.

`icsds-core` and `vps-ops` are copied into each selected harness skills directory with the same no-clobber manifest as the third-party packs. Gemini CLI itself is `npm i -g @google/gemini-cli` when `INSTALL_GEMINI_CLI=1`, using that same Node.
