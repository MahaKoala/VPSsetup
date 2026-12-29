# AI Skillpack Workflow

**Docs:** [Home](../README.md) · [Skillpacks](../README_Skillpacks.md) · [Model compatibility](SKILLPACK-MODEL-COMPATIBILITY.md) · [Troubleshooting](../README_Troubleshooting.md) · [Installer](../README_SingleFileVPSinit.md)

This guide is the operator workflow for VPSsetup skillpacks. It is grounded in Rob Shocks' comparison [*Pocock vs Pstack vs Osmani: Which Skill Pack Wins?*](https://www.youtube.com/watch?v=sU9MW8Ycq2M) (Switch Dimension, 7 October 2026) and in the live installer flags on this branch.

The short version: the three well-known packs answer different questions, ceremony should match the stakes, and every pack in this repository stays opt-in so the agent context window stays lean.

## Three packs, three questions

Matt Pocock, Addy Osmani, and pstack are three angles on the same craft. They overlap because software engineers keep rediscovering the same practices. They are not interchangeable.

![Three Packs, Three Questions](images/three-packs-three-questions.svg)

<details>
<summary>Mermaid source / diagram</summary>

```mermaid
flowchart TB
    subgraph cols ["Lifecycle moment"]
        direction LR
        BEFORE["Before Code"]
        DURING["During"]
        AFTER["After Code"]
    end

    subgraph pocock ["Matt Pocock"]
        PQ["Do we agree on what we're building?"]
    end
    subgraph osmani ["Addy Osmani"]
        OQ["Did we follow the whole process?"]
    end
    subgraph pstack ["pstack"]
        SQ["Can you prove it works?"]
    end

    PQ --> BEFORE
    OQ --> BEFORE
    OQ --> DURING
    OQ --> AFTER
    SQ --> AFTER

    classDef pocock fill:#134e4a,stroke:#5eead4,color:#ecfeff
    classDef osmani fill:#7c4a12,stroke:#fbbf24,color:#fffbeb
    classDef pstack fill:#4c1d95,stroke:#c4b5fd,color:#f5f3ff
    classDef stage fill:#1e293b,stroke:#94a3b8,color:#f8fafc
    class PQ pocock
    class OQ osmani
    class SQ pstack
    class BEFORE,DURING,AFTER stage
```

</details>

| Pack | Core question | Strongest moment | VPSsetup id |
|---|---|---|---|
| Matt Pocock | Do we agree on what we're building? | Before code | `mattpocock` |
| Addy Osmani | Did we follow the whole process? | Before, during, and after code | `agent-skills` |
| pstack | Can you prove it works? | After code | `pstack` |

Pocock's most useful first skill is `/grill-me`: the agent interrogates the request before it writes anything. Osmani's pack is the traditional software development lifecycle, with a slash command per stage. pstack puts the weight on investigation, verification, and multi-model review. A green build is not evidence.

## Spot the old friends

Osmani's skills are *Software Engineering at Google* written as agent instructions. Reading them is useful even if you never install the pack.

![Spot The Old Friends](images/spot-the-old-friends.svg)

<details>
<summary>Mermaid source / diagram</summary>

```mermaid
flowchart TB
    TITLE["Software Engineering at Google, as agent instructions"]

    subgraph hyrum ["Hyrum's Law"]
        H1["Every observable behaviour of your API will eventually be depended on by somebody"]
        H2["api-and-interface-design"]
    end
    subgraph beyonce ["The Beyonce Rule"]
        B1["If you liked it, you should have put a test on it"]
        B2["test-driven-development"]
    end
    subgraph fence ["Chesterton's Fence"]
        C1["Don't delete the fence until you know why it's there"]
        C2["code-simplification"]
    end

    TITLE --> H1
    TITLE --> B1
    TITLE --> C1
    H1 --> H2
    B1 --> B2
    C1 --> C2

    subgraph pills ["Standing habits"]
        direction LR
        T["TRUNK-BASED DEV"]
        A["ATOMIC COMMITS"]
        L["CODE IS A LIABILITY"]
    end
    H2 --> T
    B2 --> A
    C2 --> L

    classDef title fill:#1e293b,stroke:#94a3b8,color:#f8fafc
    classDef hyrum fill:#0c4a6e,stroke:#38bdf8,color:#e0f2fe
    classDef beyonce fill:#831843,stroke:#f472b6,color:#fce7f3
    classDef fence fill:#064e3b,stroke:#34d399,color:#d1fae5
    classDef pill fill:#334155,stroke:#94a3b8,color:#f8fafc
    class TITLE title
    class H1,H2 hyrum
    class B1,B2 beyonce
    class C1,C2 fence
    class T,A,L pill
```

</details>

Those three rules live in the vendored `agent-skills` tree:

- Hyrum's Law: [`skillpacks/agent-skills/skills/api-and-interface-design/SKILL.md`](../skillpacks/agent-skills/skills/api-and-interface-design/SKILL.md)
- The Beyonce Rule: [`skillpacks/agent-skills/skills/test-driven-development/SKILL.md`](../skillpacks/agent-skills/skills/test-driven-development/SKILL.md)
- Chesterton's Fence: [`skillpacks/agent-skills/skills/code-simplification/SKILL.md`](../skillpacks/agent-skills/skills/code-simplification/SKILL.md)

## Doubt-driven development

Doubt belongs during the build, while a wrong decision is still cheap to reverse. `/review` is a verdict on a finished artifact. Doubt-driven development is an in-flight posture.

![Doubt-Driven Development](images/doubt-driven-development.svg)

<details>
<summary>Mermaid source / diagram</summary>

```mermaid
flowchart LR
    CLAIM["Claim<br/>Name The Decision"]
    EXTRACT["Extract<br/>Artifact + Contract Only"]
    DOUBT["Doubt<br/>Find What's Wrong"]
    RECONCILE["Reconcile<br/>Classify Every Finding"]
    STOP["Stop<br/>Clean, Or 3 Cycles Max"]
    DOUBTER["Doubter Agent<br/>Fresh Context<br/>Biased To Disprove"]
    RELOOP["Re-Loop"]

    CLAIM --> EXTRACT --> DOUBT --> RECONCILE --> STOP
    DOUBTER --> DOUBT
    RECONCILE -.-> RELOOP
    RELOOP -.-> CLAIM

    classDef step fill:#1e3a5f,stroke:#60a5fa,color:#f8fafc
    classDef doubt fill:#7c2d12,stroke:#fb923c,color:#fff7ed
    classDef stop fill:#14532d,stroke:#4ade80,color:#f0fdf4
    classDef loop fill:#422006,stroke:#fbbf24,color:#fde68a
    class CLAIM,EXTRACT,RECONCILE step
    class DOUBT,DOUBTER doubt
    class STOP stop
    class RELOOP loop
```

</details>

The vendored skill is [`skillpacks/agent-skills/skills/doubt-driven-development/SKILL.md`](../skillpacks/agent-skills/skills/doubt-driven-development/SKILL.md). The cycle is:

1. **Claim.** Name the decision in two or three lines.
2. **Extract.** Hand the reviewer the artifact and the contract only. Strip the reasoning.
3. **Doubt.** A fresh-context agent, biased to disprove, looks for what is wrong.
4. **Reconcile.** Classify every finding: contract misread, valid and actionable, valid trade-off, or noise.
5. **Stop.** Stop when the next pass is clean, after three cycles, or when the user says ship it.

Use this on non-trivial decisions: branching logic, module boundaries, irreversible operations, production auth, and high-stakes migrations. Skip it for a button-color change.

## Six stages, six commands

Osmani's pack is the software development lifecycle done with an agent. Each stage has a slash command.

![Six Stages, Six Commands](images/six-stages-six-commands.svg)

<details>
<summary>Mermaid source / diagram</summary>

```mermaid
flowchart LR
    DEFINE["Define<br/>/spec"]
    PLAN["Plan<br/>/plan"]
    BUILD["Build<br/>/build"]
    VERIFY["Verify<br/>/test"]
    REVIEW["Review<br/>/review"]
    SHIP["Ship<br/>/ship"]

    DEFINE --> PLAN --> BUILD --> VERIFY --> REVIEW --> SHIP

    classDef stage fill:#1e3a5f,stroke:#60a5fa,color:#f8fafc
    classDef ship fill:#14532d,stroke:#4ade80,color:#f0fdf4
    class DEFINE,PLAN,BUILD,VERIFY,REVIEW stage
    class SHIP ship
```

</details>

| Stage | Command | What the agent should produce |
|---|---|---|
| Define | `/spec` | A PRD covering objectives, structure, style, tests, and boundaries |
| Plan | `/plan` | Small atomic tasks with acceptance criteria |
| Build | `/build` | One thin vertical slice at a time |
| Verify | `/test` | Proof that the slice works |
| Review | `/review` | A quality gate before merge |
| Ship | `/ship` | A launch checklist, including rollback |

Related commands in the same pack: `/constraints`, `/webperf`, `/a11y`, `/code-simplify`. `/build auto` still verifies every task. VPSsetup copies the 26 lean skill directories. It does not install the upstream plugin commands into every harness.

## When to reach for each

![When To Reach For Each](images/when-to-reach-for-each.svg)

<details>
<summary>Mermaid source / diagram</summary>

```mermaid
flowchart TB
    subgraph pocock ["Matt Pocock"]
        P0["Install First: /grill-me"]
        P1["Fuzzy Requirements"]
        P2["Long-Lived Codebase"]
        P3["You Want Control"]
        P0 --> P1 --> P2 --> P3
    end
    subgraph osmani ["Addy Osmani"]
        O1["Teams"]
        O2["Production"]
        O3["Predictable Process"]
        O4["Quality Gates Built In"]
        O1 --> O2 --> O3 --> O4
    end
    subgraph pstack ["pstack"]
        S1["Gnarly Bugs"]
        S2["Migrations"]
        S3["Overnight Runs"]
        S4["Multi-Model In Cursor"]
        S1 --> S2 --> S3 --> S4
    end

    classDef pocock fill:#134e4a,stroke:#5eead4,color:#ecfeff
    classDef osmani fill:#7c4a12,stroke:#fbbf24,color:#fffbeb
    classDef pstack fill:#4c1d95,stroke:#c4b5fd,color:#f5f3ff
    class P0,P1,P2,P3 pocock
    class O1,O2,O3,O4 osmani
    class S1,S2,S3,S4 pstack
```

</details>

- Reach for **Matt Pocock** when the problem is fuzzy, the codebase will live for years, or you want small composable skills you can edit. Install `/grill-me` first.
- Reach for **Addy Osmani** when a team is shipping to production and you want a predictable process with quality gates already written down.
- Reach for **pstack** when the bug is gnarly, a migration is in flight, an overnight run has to be trustworthy, or Cursor is running several models.

You do not need all three on every project. Overlap is expected. Pick the opinion that matches the job.

## Full VPSsetup skillpack matrix

Every pack below is off unless a preset, the installer menu, `INSTALL_SKILLPACKS`, or its flag selects it. `dev` turns on Matt Pocock, The Agency, and wshobson (`WSHOBSON_PLUGINS=starter`). `full-ai` adds those plus ECC (`ECC_PROFILE=core`), `icsds-core`, and `vps-ops`. The five vendored upstream packs stay off in every preset.

| Pack | Lifecycle stage | Core question | Source type | When to enable | Flag / selector |
|---|---|---|---|---|---|
| `icsds-core` | Before and during | Can the next agent pick up this handoff? | `vendored` | Shared VPS agent context, `full-ai` | `icsds-core` in `INSTALL_SKILLPACKS` |
| `vps-ops` | After | Did this host stay lockout-safe? | `vendored` | Verify, harden, and troubleshoot this VPS | `vps-ops` in `INSTALL_SKILLPACKS` |
| `mattpocock` | Before code | Do we agree on what we're building? | `git` | Fuzzy requirements, long-lived code, `/grill-me` | `SKILLPACK_MATTPOCOCK=1` |
| `agent-skills` | Before, during, after | Did we follow the whole process? | `vendored` | Teams, production, predictable process | `SKILLPACK_AGENT_SKILLS=1` |
| `pstack` | After code | Can you prove it works? | `vendored` | Gnarly bugs, migrations, overnight runs | `SKILLPACK_PSTACK=1` |
| `security-audit` | After / review | Where can this system be abused? | `vendored` | Production, security review, irreversible change | `SKILLPACK_SECURITY_AUDIT=1` |
| `obsidian-skills` | During / docs | Can the agent write this vault correctly? | `vendored` | Obsidian markdown, canvas, bases, CLI | `SKILLPACK_OBSIDIAN=1` |
| `elephant-goldfish` | Before and review | Does this design still match the docs? | `vendored` | Design docs, drift reports, review loops | `SKILLPACK_EGM=1` |
| `ecc` | During | Does this harness have a working skill catalog? | `git` | Claude Code / Codex / Gemini / opencode catalogs | `SKILLPACK_ECC=1` |
| `agency-agents` | During | Which specialist persona should own this? | `git` | Multi-agent rosters, about 270 agents | `SKILLPACK_AGENCY=1` |
| `wshobson` | During | Which plugin set matches this stack? | `git` | Starter plugins for Python, JS/TS, essentials, scanning | `SKILLPACK_WSHOBSON=1` |
| `design-skills` | During / UI | Does this interface look and behave as intended? | `git` | UI work; nothing starts checked | `SKILLPACK_DESIGN=1` |
| `superpowers` and other `workflow-plus` packs | Before and during | Which extra workflow skill should run? | `vendored` | Optional process skills; off in every preset | `SKILLPACK_WORKFLOW_PLUS=1` |
| `marketingskills` | During / go-to-market | Which marketing skill matches this task? | `vendored` | Copy, SEO, launch, and research; off by default | `SKILLPACK_MARKETING=1` |
| `anthropic-skills` | During / docs | Can the agent write this document or canvas? | `vendored` | Apache-licensed document and creative skills | `SKILLPACK_DOCS_CREATIVE=1` |
| `stitch-skills`, `brag`, `understand-anything` | During / motion | Which design or explanation skill fits? | `vendored` | Motion and design; Stitch needs MCP + API key | `SKILLPACK_DESIGN_MOTION=1` |
| `vps-native-guides` | Before | Which motion stack or prompt shape should we use? | `vendored` | Native portable guides; off by default | `SKILLPACK_NATIVE_GUIDES=1` |
| `pqc` | After / ops | Is this host ready for post-quantum crypto? | `git` | `main-pqc` only; read-only checklist | `SKILLPACK_PQC=1` |

Pins for the five vendored upstream packs live in [`skillpacks/VERSIONS.tsv`](../skillpacks/VERSIONS.tsv) and in each pack's `UPSTREAM.json`. The catalog of ids, including the git-fetched packs, is [`skillpacks/manifest.tsv`](../skillpacks/manifest.tsv). `pqc` is listed on [`main-pqc`](https://github.com/MahaKoala/VPSsetup/blob/main-pqc/skillpacks/manifest.tsv).

`SKILLPACK_SOURCE` applies to the five vendored upstream packs (`agent-skills`, `security-audit`, `obsidian-skills`, `elephant-goldfish`, and `pstack`) and to the extra categorized packs in [`skillpacks/categories.tsv`](../skillpacks/categories.tsv). Git packs still download their recorded pin. Model coverage is in [SKILLPACK-MODEL-COMPATIBILITY.md](SKILLPACK-MODEL-COMPATIBILITY.md).

## Ceremony matches stakes

```mermaid
flowchart TB
    TWEAK["Small tweak<br/>Do it and look at it"]
    PROTO["Prototype<br/>Iterate and refresh"]
    SMALL["Small feature<br/>grill-me plus tests"]
    BIG["Big or fuzzy feature<br/>spec, plan, verify each slice"]
    PROD["Production, security, irreversible<br/>full review, doubt, hardening"]

    TWEAK --> PROTO --> SMALL --> BIG --> PROD

    classDef low fill:#14532d,stroke:#4ade80,color:#f0fdf4
    classDef mid fill:#1e3a5f,stroke:#60a5fa,color:#f8fafc
    classDef high fill:#7c2d12,stroke:#fb923c,color:#fff7ed
    class TWEAK,PROTO low
    class SMALL,BIG mid
    class PROD high
```

| Task size | Ceremony | Packs that earn their keep |
|---|---|---|
| Small tweak | Change it and look at it | None |
| Prototype | Iterate with the agent, refresh, move on | Optional design skill, one at a time |
| Small feature | Quick `/grill-me`, then tests | `mattpocock` |
| Big or fuzzy feature | Spec, plan, verify each slice | `mattpocock` plus `agent-skills` |
| Production, security, irreversible | Full review, doubt-driven development, hardening | `agent-skills`, `pstack`, `security-audit` |

### Why every pack stays opt-in

Every installed skill is something the agent has to consider. Long skill files and an excess of skills bloat the context window and can auto-trigger when you did not want them. ECC `full` is about 1000 skills; the menu warns before you choose it. The five vendored upstream packs stay off in every preset for the same reason.

Osmani's own adoption guide says the same thing: do not install 25 skills and try to run everything. On an existing codebase, start verification-first and add skills as the work needs them.

### Why the full tree stays in the share directory

`vps-init.sh` copies this repository's `skillpacks/` tree to `/usr/local/share/vpssetup/skillpacks`. On `main-nixos` the same trees land in `/etc/vpssetup/skillpacks`. Every `SKILLPACK_SOURCE` mode writes the full upstream tree there, excluding only `.git`.

Harness folders receive only lean `SKILL.md` directories:

- Claude Code: `~/.claude/skills`
- Codex and Gemini CLI: `~/.agents/skills`
- opencode: `~/.config/opencode/skills`, unless Codex or Gemini already claimed the shared agents directory
- Crush: `~/.config/crush/skills`
- tmuxai: `~/.config/tmuxai/skills` when tmuxai skills are enabled

`bench/`, `containers/`, `site/`, evals, fixtures, guide images, and other non-skill files stay in the share. `security-audit` vendors two `SKILL.md` files: `skills/security-audit` and the `bench/audit-variants/lean` fixture. Only `security-audit` is installed into a harness. Skills that look up plugin-root `docs/` or `resources/` can still read those files from the share.

That split is the anti-context-bloat rule: keep the textbook on disk, and load only the skill the agent needs.

## How to enable packs

### Ubuntu and Debian (`main` and `main-pqc`)

Interactive menu:

```bash
sudo env VPS_SETUP_REF=main VPS_MENU=1 bash -c "bash <(curl -fsSL https://raw.githubusercontent.com/MahaKoala/VPSsetup/main/vps-init.sh)"
```

Flags on an existing host, after `/etc/vps/bootstrap.env` is in place:

```bash
sudo env SKILLPACK_MATTPOCOCK=1 SKILLPACK_AGENT_SKILLS=1 SKILLPACK_SOURCE=vendored \
  /usr/local/sbin/vps-skillpacks.sh
```

Or list vendored ids:

```bash
sudo env INSTALL_SKILLPACKS="icsds-core vps-ops agent-skills" \
  /usr/local/sbin/vps-skillpacks.sh --source vendored
```

`--source` is accepted by both `vps-init.sh` and `vps-skillpacks.sh`. The same value can live in `bootstrap.env` as `SKILLPACK_SOURCE`.

On `main-pqc`, the extra pack is `SKILLPACK_PQC=1`. It stays off in every preset until you check it.

### NixOS (`main-nixos`)

Edit `settings.nix`. All five vendored upstream packs default to off:

```nix
skillpacks = {
  source = "vendored";
  agent-skills.enable = false;
  security-audit.enable = false;
  obsidian-skills.enable = false;
  elephant-goldfish.enable = false;
  pstack.enable = false;
};
```

Set `skillpacks.source` to `"vendored"`, `"upstream"`, or `"upstream-latest"`. Enable only the packs you want, then rebuild. Activation copies lean skill directories into the admin harness folders. The Ubuntu flags still work if you run the Ubuntu installer on that branch; NixOS itself uses `settings.nix`.

### Switch `SKILLPACK_SOURCE`

| Mode | Ubuntu / Debian | NixOS |
|---|---|---|
| `vendored` (default) | This repository's dated pin. No upstream clone. | Dated copy in the flake. Offline. |
| `upstream` | Clone `upstream_url` at the pinned `upstream_commit`. `pstack` uses `upstream_subdir`. | Same pin. If the fetch fails and the share already holds that pin, the existing tree is kept. |
| `upstream-latest` | Shallow-clone the provider default branch. | Same, at activation time. |

```bash
# bootstrap.env
SKILLPACK_SOURCE="vendored"

# one-shot
sudo /usr/local/sbin/vps-skillpacks.sh --source upstream
sudo /usr/local/sbin/vps-init.sh --source upstream-latest
```

Every successful install of a vendored upstream pack records pack, mode, commit, origin, and date in `/var/lib/vps/skillpacks/sources.tsv`. `VerifyChecklist.sh` prints that row when the pack is selected.

### Audit what was installed

```bash
sudo cat /var/lib/vps/skillpacks/sources.tsv
sudo cat /var/lib/vps/skillpacks/installed.tsv
sudo /usr/local/sbin/VerifyChecklist.sh
ls /usr/local/share/vpssetup/skillpacks
```

A `sources.tsv` row looks like:

```text
agent-skills	vendored	6d9652ef3c1d10676d2bd61284e66c86cd3c6b41	vendored:/usr/local/share/vpssetup/skillpacks/agent-skills	2026-12-21
```

If the pack is selected and that row is missing, the checklist warns.

### Recommended starter sets

| Situation | Enable | Leave off |
|---|---|---|
| Fresh VPS, no AI work yet | Nothing | Everything |
| Solo coding, fuzzy tasks | `mattpocock` | The other catalogs |
| Team shipping a service | `agent-skills` | `ecc` full, Agency, wshobson `all` |
| Hard bug or migration | `pstack` | Extra process packs unless the team already uses them |
| Security review | `security-audit` | Unrelated design and vault packs |
| `full-ai` preset | `icsds-core`, `vps-ops`, Matt Pocock, Agency, wshobson starter, ECC `core` | The five vendored upstream packs, design skills, `pqc` |
| `dev` preset | Matt Pocock, Agency, wshobson starter | ECC, ICSDS packs, the five vendored upstream packs, design skills |

Add one pack, run a real task, then decide whether the next pack earns its context.

### Build your own skills

The useful outcome of these packs is a house style, not a religion. After a task:

1. Notice the failure the agent repeated.
2. Write a short `SKILL.md` with a name, a description that says when to use it, and the steps you actually want.
3. Put it in the harness skills directory, for example `~/.claude/skills/<name>/SKILL.md`.
4. Keep it small. A skill that restates the whole lifecycle will auto-trigger and crowd out the work.

The installer skips a same-named skill you already created and warns. That is the no-clobber path for custom skills.

### Bump a vendored pin

1. Clone the upstream repository, or the `pstack` subdirectory of `cursor/plugins`, at the new tag or commit.
2. Replace `skillpacks/<pack>/` with the full upstream tree. Exclude only `.git`. Keep `UPSTREAM.json` at the pack root.
3. Update `skillpacks/<pack>/UPSTREAM.json`, [`skillpacks/VERSIONS.tsv`](../skillpacks/VERSIONS.tsv), and the matching row in [`skillpacks/manifest.tsv`](../skillpacks/manifest.tsv) with the new commit, tag or version, license, skill count, file count, tree hash, and vendored date.
4. Run `bash tests/check_vendored_skillpacks.sh` and the other checks in [README.md](../README.md).

`upstream-latest` is a temporary look at the provider default branch. It is not a pin bump. After you inspect the new tree, vendor it if you want the next install to stay reproducible.

## FAQ

**Which pack should I install first?**  
If requirements are fuzzy, install Matt Pocock and start with `/grill-me`. If a team needs a shared process, install `agent-skills`. If the work is a hard bug or a migration, install `pstack`.

**What is the difference between `vendored`, `upstream`, and `upstream-latest`?**  
`vendored` installs this repository's dated copy and needs no network clone. `upstream` clones the recorded pin. `upstream-latest` clones whatever the provider default branch is today. Prefer `vendored` on production hosts.

**Is the vendored tree a 1:1 copy of upstream?**  
Yes for the five upstream packs. Each lives at `skillpacks/<pack>/` with the full upstream tree except `.git`, plus `UPSTREAM.json`. `pstack` is the `pstack/` subtree of `cursor/plugins`. Harness install is intentionally not 1:1: only lean skill directories are copied.

**What licenses apply?**  
`agent-skills`, `security-audit`, `obsidian-skills`, `pstack`, Matt Pocock, ECC, The Agency, and wshobson are MIT. `elephant-goldfish` is Apache-2.0. Design skills are MIT except `impeccable` and `archify`, which are Apache-2.0. `pqc` on `main-pqc` is MIT. Each vendored pack keeps its upstream `LICENSE`.

**Which branches carry which packs?**  
`main` has the Ubuntu/Debian installer and the packs in the matrix except `pqc`. `main-pqc` adds the post-quantum checklist. `main-nixos` vendors the same five upstream packs and enables them from `settings.nix`.

**Does enabling a pack change SSH, the firewall, or packages?**  
No. Skillpacks write agent instruction files. `pqc` is a read-only checklist and does not change SSH, TLS, or keys. `security-audit` is a defensive review skill. ECC hooks stay off unless `ECC_CLAUDE_HOOKS=on`. wshobson plugin hooks and MCP manifests are not copied.

**Why is my harness missing a pack I enabled?**  
The pack flag is not enough. At least one harness must be selected, `vps-skillpacks.sh` must have run, and the skill must not have been skipped because a same-named directory already existed. Check `/var/lib/vps/skillpack.warn` and [Skillpacks Troubleshooting](../README_Troubleshooting.md#skillpacks-troubleshooting).

## Related documentation

- [README_Skillpacks.md](../README_Skillpacks.md) — pins, harness destinations, and bump steps
- [SKILLPACK-MODEL-COMPATIBILITY.md](SKILLPACK-MODEL-COMPATIBILITY.md) — December 2026 model matrix and portable skill rules
- [README_Troubleshooting.md](../README_Troubleshooting.md) — install and skillpack recovery
- [README.md](../README.md) — installer overview and documentation map
- [skillpacks/VERSIONS.tsv](../skillpacks/VERSIONS.tsv) — vendored upstream pins
- [skillpacks/manifest.tsv](../skillpacks/manifest.tsv) — pack ids, source type, and defaults
