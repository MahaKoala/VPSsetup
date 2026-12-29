# Third-party skillpacks

**Docs:** [Home](README.md) · [Installer](README_SingleFileVPSinit.md) · [Menu](README_InstallerMenu.md) · [ICSDS](README_ICSDS.md) · [Skillpack workflow](docs/SKILLPACK-WORKFLOW.md) · [Model compatibility](docs/SKILLPACK-MODEL-COMPATIBILITY.md) · [Troubleshooting](README_Troubleshooting.md)

Matt Pocock, ECC, The Agency, and wshobson/agents are off unless you turn them on in the installer menu, export the flag, or use a preset. `dev` enables Matt Pocock, The Agency, and wshobson with `WSHOBSON_PLUGINS=starter`. `full-ai` enables those plus ECC. Minimal, and a run with no preset, leave The Agency and wshobson off. The five vendored upstream packs (`agent-skills`, `security-audit`, `obsidian-skills`, `elephant-goldfish`, and `pstack`) stay off in every preset. `v1.3.0` is the current stable release and includes these packs. For the AI-assisted workflow, diagrams, pack matrix, and ceremony ladder, see [docs/SKILLPACK-WORKFLOW.md](docs/SKILLPACK-WORKFLOW.md).

```mermaid
flowchart LR
    MENU[Installer menu or flags] --> PACK[vps-skillpacks.sh]
    PACK --> MP[Matt Pocock]
    PACK --> ECC[ECC checkout in /opt/vps]
    PACK --> AG[The Agency]
    PACK --> WS[wshobson/agents]
    PACK --> DS[Design skills]
    PACK --> CORE[icsds-core and vps-ops]
    PACK --> VEND[Vendored upstream packs]
    CORE --> HARNESS[Selected harness skill dirs]
    VEND --> HARNESS
    MP --> HARNESS
    ECC --> HARNESS
    AG --> HARNESS
    WS --> HARNESS
    DS --> HARNESS
```

```bash
TAG=v1.3.0
sudo env VPS_SETUP_REF="$TAG" VPS_MENU=1 bash -c "bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/VPSsetup/$TAG/vps-init.sh)"
```

Without the menu:

```bash
TAG=v1.3.0
sudo env VPS_SETUP_REF="$TAG" bash -c "bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/VPSsetup/$TAG/vps-init.sh)"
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

## The Agency

- Repository: [msitarzewski/agency-agents](https://github.com/msitarzewski/agency-agents)
- License: MIT
- Pin: commit `dca2ec4dfad654e7e0b355786aa79566ecdeb7d1` (main on 2026-12-03). The repository has no release and no tag.
- Flags: `SKILLPACK_AGENCY=1`, or `agency-agents` in `INSTALL_SKILLPACKS`
- Ref override: `AGENCY_AGENTS_REF` (the commit pin is checked only for that SHA)
- Presets: on in `dev` and `full-ai`; off in `minimal` / no preset

The installer downloads the GitHub archive of that commit and checks the archive member names before extracting. It does not run upstream `scripts/install.sh`. That script is interactive and can write project files and tools this installer does not ship. Conversion follows `scripts/convert.sh` and only writes inside the extracted archive. Copies then run as the admin user with the current directory set to that user's home. A failed harness is a line in `/var/lib/vps/skillpack.warn` and does not stop the other harnesses. A file you already had, or edited after install, is left in place. A second run does not rewrite unchanged files.

`strategy/` and `examples/` are playbooks, not the agent roster, and upstream's converter does not install them. The roster is about 270 agents.

| Selected harness | What is installed |
|---|---|
| Claude Code | Source agent markdown in `~/.claude/agents/`. Claude Code reads that directory natively. |
| Codex | TOML agents in `~/.codex/agents/`, with `name`, `description`, and `developer_instructions`. |
| Gemini CLI | Subagent markdown in `~/.gemini/agents/`. |
| opencode | Subagent markdown in `~/.config/opencode/agents/`. Upstream installs into `./.opencode/agents` of the current project. This installer uses the user config directory so a home cwd does not create a project tree. |
| Crush | No Agency agent target. Each agent is a skill at `~/.config/crush/skills/<name>/SKILL.md`. |
| tmuxai | No agent runtime. Each agent is knowledge-base context at `~/.config/tmuxai/kb/agency-agents/<name>.md`. |

Filenames in shared directories start with `agency-` (`~/.claude/agents/agency-….md`, `~/.codex/agents/agency-….toml`, and the Crush skill directory `agency-<name>`). The tmuxai directory is already named `agency-agents`, so those files keep the upstream stem. That prefix keeps The Agency from replacing a Matt Pocock skill, an ECC file, or a wshobson component that uses the same stem. A file that already exists and is not in this pack's manifest is left alone.

## wshobson/agents

- Repository: [wshobson/agents](https://github.com/wshobson/agents)
- License: MIT. It is a Claude Code plugin marketplace: 92 local plugins, 199 agents, 186 skills, and 103 commands. Two marketplace entries are external and are not installed.
- Pin: commit `ec7a90c03fcb6a453bf79e14de611b23d04c1c53` (main on 2026-12-14). The repository has no release and no tag.
- Flags: `SKILLPACK_WSHOBSON=1`, or `wshobson` in `INSTALL_SKILLPACKS`
- Selection: `WSHOBSON_PLUGINS=starter` (default) or `all`, or a comma-separated plugin list
- Ref override: `WSHOBSON_AGENTS_REF`

`starter` installs the four plugins in the upstream quick start: `python-development`, `javascript-typescript`, `developer-essentials`, and `security-scanning` (8 agents, 36 skills, 5 commands). `all` installs every local plugin. The menu asks which one, and `all` warns before it copies the catalog. On in presets `dev` and `full-ai` (`WSHOBSON_PLUGINS=starter`); off in `minimal` and when no preset is set.

The installer downloads the GitHub archive of that commit. It does not run `make install-*`. Those targets need `uv` and Python 3.12 and write harness config through upstream adapters. Plugin hooks and MCP manifests are not copied, because hooks can run commands. Agents, skills, and commands are copied as the admin user with the current directory set to that user's home. A failed destination is a line in `/var/lib/vps/skillpack.warn`. Narrowing `WSHOBSON_PLUGINS`, or turning the pack off, removes the recorded files for plugins that are no longer selected. A file outside that record, or one you edited after install, stays.

Shared paths use a `wshobson-` prefix, including `wshobson-<plugin>-<agent>` and `wshobson-cmd-<plugin>-<command>`, so this pack does not replace The Agency, Matt Pocock, or ECC files.

| Selected harness | What is installed |
|---|---|
| Claude Code | Agent markdown in `~/.claude/agents/`, commands in `~/.claude/commands/`, and skills in `~/.claude/skills/wshobson-<skill>/`. |
| Codex | Generated TOML agents in `~/.codex/agents/`. Skills and commands land in `~/.agents/skills/wshobson-…/`, which Codex and Gemini share. |
| Gemini CLI | Agent markdown in `~/.gemini/agents/`. Skills use the shared `~/.agents/skills/` directory. |
| opencode | Agent markdown in `~/.config/opencode/agents/`. Skills go there only when Codex and Gemini are not selected; otherwise they use the shared agents skills directory. Upstream `make install-opencode` is not run. |
| Crush | No plugin runtime here. Agents, skills, and commands are skills under `~/.config/crush/skills/wshobson-…/`. |
| tmuxai | Skills when tmuxai skills are enabled. Otherwise each component is knowledge-base context at `~/.config/tmuxai/kb/wshobson/<name>.md`. |

## Design skills

One optional pack, off in every preset. The menu item is `design-skills`. After you check it, a second checklist asks which skills to copy. Nothing in that list starts checked. `VPS_DESIGN_SKILLS` is `none`, `all`, or a comma-separated list of ids. `SKILLPACK_DESIGN=1` selects the pack. `nexu-io/open-design` is not in the pack: it is a desktop design application, not a skill.

Each included repo is pinned to a tag or a commit. The installer downloads that GitHub archive, checks the member names, and copies only the skill directory. It does not run upstream `install.sh` scripts. Files that pipe `curl` or `wget` into a shell, and non-markdown files larger than 2 MB, are left out. Installed directories are named `design-<id>` so they do not replace Matt Pocock, ECC, The Agency, or wshobson files. A failed skill is a line in `/var/lib/vps/skillpack.warn`.

`emil-skills` is one checklist row. It installs every skill directory under `skills/` in that repository. Each one is copied to `design-emil-<folder>/`, and the `name` field in `SKILL.md` is rewritten to that same id so it does not collide with another pack. `ui-ux-pro-max` runs a local Python search script when the agent uses it. Python 3 is already installed by the base image; this pack does not install Node, Playwright, or a browser. `clone-website` is instructions for rebuilding a page from a URL. It does not download a browser. `archify` can be a large archive because the repository contains more than the skill; only the `archify/` skill directory is kept.

| id | Repository | Pin | License |
|---|---|---|---|
| `ui-ux-pro-max` | [nextlevelbuilder/ui-ux-pro-max-skill](https://github.com/nextlevelbuilder/ui-ux-pro-max-skill) | tag `v2.9.0`, `65e23199492fa911af32d9078e627ab4de01f4c8` | MIT |
| `impeccable` | [pbakaus/impeccable](https://github.com/pbakaus/impeccable) | tag `skill-v4.9.1`, `acb4cfe14470b1fdf51e855431af618d936b7db8` | Apache-2.0 |
| `taste-skill` | [Leonxlnx/taste-skill](https://github.com/Leonxlnx/taste-skill) | tag `v2.5.1`, `f6b76575f949707b4e3c37cd86cb44b0b98643e8` | MIT |
| `archify` | [tt-a1i/archify](https://github.com/tt-a1i/archify) | tag `v3.3.5`, `9045d28304f325409b5170198633bb653fc203b9` | Apache-2.0 |
| `hallmark` | [Nutlope/hallmark](https://github.com/Nutlope/hallmark) | commit `04977e15f3dfd6ee4b74c887dac3eb52665d6c92` | MIT |
| `diagram-design` | [cathrynlavery/diagram-design](https://github.com/cathrynlavery/diagram-design) | commit `f2013f5efdaedc65706aaf4fecedce7687c1223e` | MIT |
| `emil-skills` | [emilkowalski/skills](https://github.com/emilkowalski/skills) | commit `2f93ed7588b98677c9c7906ff60f9691dc4dd50a` | MIT |
| `clone-website` | [JCodesMore/ai-website-cloner-template](https://github.com/JCodesMore/ai-website-cloner-template) | tag `v0.6.2`, `14085f8ba2a15b5e7f509c78dfc4017dbbfced6d` | MIT |
| `frontend-slides` | [zarazhangrui/frontend-slides](https://github.com/zarazhangrui/frontend-slides) | tag `v2.1.0`, `24e420e4acef9850505142c449415ac867e43633` | MIT |

| Selected harness | What is installed |
|---|---|
| Claude Code, Codex, Gemini, opencode, Crush | `design-<id>/` in that harness's skills directory. Codex and Gemini share `~/.agents/skills`. opencode uses its own skills directory only when those two are not selected. |
| tmuxai | The same skill directory when tmuxai skills are enabled. Otherwise `SKILL.md` is knowledge-base context at `~/.config/tmuxai/kb/design-skills/<id>.md`. |

## Extra skillpacks by category

These packs stay off in every preset. The menu row is `extra-skillpacks`. Checking it opens a category list, then a pack and skill list. Nothing in those lists starts checked. `SKILLPACK_SOURCE` selects `vendored`, `upstream`, or `upstream-latest` for the vendored trees. Installed directories use the prefixes `wf-`, `mkt-`, `docs-`, `motion-`, and `guide-`.

| Category | Flag | Packs | Skills installed |
|---|---|---|---|
| `workflow-plus` | `SKILLPACK_WORKFLOW_PLUS` | `superpowers`, `ponytail`, `planning-with-files`, `i-have-adhd`, `prompt-master` | 15 + 7 (`skills/` only) + canonical planning skill + main ADHD skill + 1 prompt skill |
| `marketing-business` | `SKILLPACK_MARKETING` | `marketingskills` | 53 |
| `docs-creative` | `SKILLPACK_DOCS_CREATIVE` | `anthropic-skills` | 18 Apache-2.0 skills. `doc-coauthoring` is excluded. |
| `design-motion` | `SKILLPACK_DESIGN_MOTION` | `stitch-skills`, `brag`, `understand-anything` | 13 + 2 + 10. Stitch runtime needs the Stitch MCP server and an API key. |
| `native-guides` | `SKILLPACK_NATIVE_GUIDES` | `vps-native-guides` | `motion-stack-picker`, `multi-model-prompting` |

The stitch pin at tag `v1.0` contains 13 `SKILL.md` directories. Selection lists live in `VPS_WORKFLOW_PLUS_SKILLS`, `VPS_MARKETING_SKILLS`, `VPS_DOCS_CREATIVE_SKILLS`, `VPS_DESIGN_MOTION_SKILLS`, and `VPS_NATIVE_GUIDES_SKILLS` (`none`, `all`, or `pack/skill` ids). Catalog rows are in [`skillpacks/categories.tsv`](skillpacks/categories.tsv). Model coverage is in [docs/SKILLPACK-MODEL-COMPATIBILITY.md](docs/SKILLPACK-MODEL-COMPATIBILITY.md).

Held or excluded: unlicensed `doc-coauthoring`, `remotion-dev/skills`, `googleworkspace/cli`, Claude-BugHunter, Hermes-only plugins, and `claude-mem`.

## Vendored upstream packs

These five packs are copied into this repository. Pins, licenses, and skill counts are in [`skillpacks/VERSIONS.tsv`](skillpacks/VERSIONS.tsv) and in each pack's `UPSTREAM.json`. Every pack stays off until the menu, `INSTALL_SKILLPACKS`, or its flag selects it.

`SKILLPACK_SOURCE` chooses where `vps-skillpacks.sh` reads each of those five packs and the extra categorized packs. The same choice is `--source` on `vps-init.sh` and `vps-skillpacks.sh`, and the installer menu asks for it after one of those packs, or `extra-skillpacks`, is checked.

| `SKILLPACK_SOURCE` | What is installed |
|---|---|
| `vendored` (default) | This repository's dated, pinned copy in `skillpacks/<pack>/`. No upstream clone. |
| `upstream` | Clone the provider `upstream_url` from `UPSTREAM.json` / `VERSIONS.tsv`, using `upstream_subdir` for `pstack`, checked out at the pinned `upstream_commit`. |
| `upstream-latest` | Shallow-clone the provider default branch (`HEAD`) from that same `upstream_url`, again using `upstream_subdir` for `pstack`. |

Every mode writes the full tree to `/usr/local/share/vpssetup/skillpacks/<pack>` and copies only lean `SKILL.md` skill directories into the active harness folders. Benchmark, test, container, site, eval, and fixture `SKILL.md` files stay in the share. The installed mode, commit, origin, and date are recorded in `/var/lib/vps/skillpacks/sources.tsv`.

| Pack | Upstream | Pin | License | Skills | Flag |
|---|---|---|---|---|---|
| `agent-skills` | [addyosmani/agent-skills](https://github.com/addyosmani/agent-skills) | tag `0.6.20`, `6d9652ef3c1d10676d2bd61284e66c86cd3c6b41` | MIT | 26 | `SKILLPACK_AGENT_SKILLS=1` |
| `security-audit` | [cloudflare/security-audit-skill](https://github.com/cloudflare/security-audit-skill) | commit `ff8913ca900023b4b50b7d0db54fb9c321d7d29f` | MIT | 1 | `SKILLPACK_SECURITY_AUDIT=1` |
| `obsidian-skills` | [obsidianmd/obsidian-skills](https://github.com/obsidianmd/obsidian-skills) | commit `43d0e1faa2c671b07264cfd5e2406d6f5745eba5` | MIT | 7 | `SKILLPACK_OBSIDIAN=1` |
| `elephant-goldfish` | [google/elephant-goldfish-model](https://github.com/google/elephant-goldfish-model) | commit `636786c9706f999006deaf9d729e50580b3ae885`, plugin `0.2.0` | Apache-2.0 | 10 | `SKILLPACK_EGM=1` |
| `pstack` | [cursor/plugins `pstack`](https://github.com/cursor/plugins/tree/main/pstack) | commit `6e5454d3122958dd6a90e7299668a37cf2440ec3`, plugin `0.15.51` | MIT | 63 | `SKILLPACK_PSTACK=1` |

Each pack is the full upstream tree at `skillpacks/<pack>/`, excluding only `.git`, plus `UPSTREAM.json` at `skillpacks/<pack>/UPSTREAM.json`. That includes non-skill files such as `bench/`, `containers/`, `site/`, docs, and images. `vps-init.sh` copies the whole `skillpacks/` tree to `/usr/local/share/vpssetup/skillpacks`, so those reference files stay in the share. `vps-skillpacks.sh` copies only directories that contain a harness `SKILL.md`, and the files inside those skill directories, into the selected harness skill directories. `bench/`, `containers/`, `site/`, guide images, and other non-skill files are not copied into `.claude/skills`, `.cursor/skills`, `.codex/skills`, or the other harness skill directories.

`security-audit` keeps the full Cloudflare repository, including `bench/` and `containers/`. That tree has two `SKILL.md` files: `skills/security-audit` and the `bench/audit-variants/lean` fixture. Only `security-audit` is installed into a harness. `obsidian-skills` keeps the full repository; its skills live at `plugins/obsidian/skills`. `pstack` keeps the full `pstack` subdirectory of `cursor/plugins`, including guide images and `assets/logo.png`. `elephant-goldfish` keeps `site/`, `docs/`, `resources/`, `agents/`, and `scripts/`. Elephant-Goldfish skills that look up plugin-root `docs/` and `resources/` can read those files from `/usr/local/share/vpssetup/skillpacks/elephant-goldfish`.

### Bump a vendored pack

1. Clone the upstream repository, or the `pstack` subdirectory of `cursor/plugins`, at the new tag or commit.
2. Replace `skillpacks/<pack>/` with the full upstream tree. Exclude only `.git`. Keep `UPSTREAM.json` at the pack root.
3. Update `skillpacks/<pack>/UPSTREAM.json`, `skillpacks/VERSIONS.tsv`, and the matching row in `skillpacks/manifest.tsv` with the new commit, tag or version, license, skill count, file count, tree hash, and vendored date.
4. Run `bash tests/check_vendored_skillpacks.sh` and the other checks in [README.md](README.md).

`/opt/vps` stays mode `755` so the admin user can traverse the Node prefix and ECC checkouts. See [README_ICSDS.md](README_ICSDS.md) for the vendored agent context that is copied with the starter packs.

---

**Docs:** [Home](README.md) · [Installer](README_SingleFileVPSinit.md) · [Menu](README_InstallerMenu.md) · [ICSDS](README_ICSDS.md) · [Scripts](README_VPSscripts.md) · [Skillpack workflow](docs/SKILLPACK-WORKFLOW.md) · [Troubleshooting](README_Troubleshooting.md)
