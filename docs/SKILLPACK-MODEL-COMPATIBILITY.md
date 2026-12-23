# Skillpack model compatibility

**Docs:** [Home](../README.md) · [Skillpacks](../README_Skillpacks.md) · [Workflow](SKILLPACK-WORKFLOW.md) · [Troubleshooting](../README_Troubleshooting.md)

This note records the December 2026 top-model matrix used by VPSsetup and explains why portable `SKILL.md` directories work across providers and harnesses. The native guide [`skillpacks/vps-native-guides/multi-model-prompting/SKILL.md`](../skillpacks/vps-native-guides/multi-model-prompting/SKILL.md) is the operator-facing version of the same matrix.

## Top models by provider

The operator chooses the concrete model. VPSsetup does not pin a vendor.

| Provider | Top models |
|---|---|
| OpenAI | GPT-6.3 Astra, GPT-6.2 Sol, GPT-6.1 Terra |
| Anthropic | Claude Fable 5.2, Claude Opus 5.6, Claude Sonnet 5.6 |
| Google Gemini | Gemini 4 Carbon, Gemini 4 Neon, Gemini Helium |
| DeepSeek | DeepSeek-V4.1-Flash-1214, DeepSeek-V4-Pro-0813 |
| Kimi (Moonshot) | Kimi K3.1 Pro, Kimi K3, Kimi K3.2 Flash |
| z.ai GLM | GLM-5.4, GLM-5.3, GLM-5.3-Flash |
| Grok (xAI) | Grok 4.7, Grok 4.6, Grok 4.5 |
| Qwen | Qwen4-Max, Qwen3.8 Max, Qwen3.8-Flash-Next, plus open Qwen4-35B-A3B |
| MiniMax | MiniMax M4, MiniMax M3.1 Flash, MiniMax M3 |
| Meta | Muse Wonder, Muse Ember 1.1, Muse Spark 1.2, plus open Llama 4 Scout / Maverick |

DeepSeek currently lists two released models in this matrix.

## Why portable `SKILL.md` files travel

A skill is a directory with `SKILL.md`. The file starts with YAML frontmatter (`name`, `description`) and then the instructions. That layout is the Agent Skills shape used by Claude Code, Codex, Gemini CLI, OpenCode, Crush, and Cursor.

VPSsetup copies only those lean skill directories into the selected harness folders:

- Claude Code: `~/.claude/skills`
- Codex and Gemini CLI: `~/.agents/skills`
- OpenCode: `~/.config/opencode/skills`, unless Codex or Gemini already claimed the shared agents directory
- Crush: `~/.config/crush/skills`
- Cursor: the same portable directory layout, when the operator copies or opens the skill there

The share directory can keep the full upstream tree, including docs, evals, and plugin files. Harness folders receive the skill directory only. Category installs also add a prefix (`wf-`, `mkt-`, `docs-`, `motion-`, `guide-`) so two packs cannot overwrite each other.

Because the skill text is markdown, every model in the matrix can read it. A skill that names one vendor's tools still loads; the compatibility checker warns on those upstream mentions. Native VPSsetup skills are checked strictly: portable names, no automatic command runners, and no single-vendor lock-in.

## Extra categorized packs

These packs stay off in `minimal`, `dev`, and `full-ai`. The menu row is `extra-skillpacks`. After that row is checked, the operator picks categories and then packs or skills. Nothing starts checked until that pick.

| Category | Flag | Packs |
|---|---|---|
| `workflow-plus` | `SKILLPACK_WORKFLOW_PLUS` | `superpowers`, `ponytail`, `planning-with-files`, `i-have-adhd`, `prompt-master` |
| `marketing-business` | `SKILLPACK_MARKETING` | `marketingskills` |
| `docs-creative` | `SKILLPACK_DOCS_CREATIVE` | `anthropic-skills` (Apache-2.0 skills only) |
| `design-motion` | `SKILLPACK_DESIGN_MOTION` | `stitch-skills`, `brag`, `understand-anything` |
| `native-guides` | `SKILLPACK_NATIVE_GUIDES` | `vps-native-guides` |

`SKILLPACK_SOURCE` applies to these vendored packs: `vendored` (default), `upstream` (recorded pin), or `upstream-latest` (provider default branch). Pins live in [`skillpacks/VERSIONS.tsv`](../skillpacks/VERSIONS.tsv) and [`skillpacks/categories.tsv`](../skillpacks/categories.tsv).

Stitch skills install as portable files. Runtime use needs the Stitch MCP server and an API key. This installer does not configure that server.

## Held or excluded items

These are not vendored:

- `anthropics/skills` `doc-coauthoring` (no license file)
- `remotion-dev/skills` (no OSI license)
- `googleworkspace/cli` (needs the `gws` binary, Google OAuth, and can send email)
- Claude-BugHunter (offensive bundle)
- Hermes-only plugins (`limbic`, `bibliotheque` / `mediarag`, `advanced-delegation`)
- `claude-mem` (requires a background memory daemon)

## Compatibility check

```bash
python3 tests/check_skillpack_compat.py
```

The checker validates frontmatter, native-skill portability, progressive-disclosure size, `references/` and `scripts/` links, secret-shaped strings, and MIT / Apache-2.0 / BSD license files. CI runs the same command in the `validate` job.
