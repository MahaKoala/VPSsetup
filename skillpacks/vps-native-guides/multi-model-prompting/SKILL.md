---
name: multi-model-prompting
description: Write portable prompts and SKILL.md files that work across ten model providers and common agent harnesses. Use when adapting a skill, comparing models, or removing harness-specific instructions.
license: repo
---

# Multi-model prompting

Write instructions that any of the listed models and harnesses can follow. Prefer portable `SKILL.md` files: YAML frontmatter with `name` and `description`, then a short body. Keep automatic command runners, plugin manifests, and model-specific tool names out of the skill unless the operator asked for that harness.

## Provider matrix (December 2026)

Use the operator's chosen model. Do not assume a default vendor.

| Provider | Top models |
|---|---|
| OpenAI | GPT-6.3 Astra, GPT-6.2 Sol, GPT-6.1 Terra |
| Anthropic | Claude Fable 5.2, Claude Opus 5.6, Claude Sonnet 5.6 |
| Google Gemini | Gemini 4 Carbon, Gemini 4 Neon, Gemini Helium |
| DeepSeek | DeepSeek-V4.1-Flash-1214, DeepSeek-V4-Pro-0813 |
| Kimi (Moonshot) | Kimi K3.1 Pro, Kimi K3, Kimi K3.2 Flash |
| z.ai GLM | GLM-5.4, GLM-5.3, GLM-5.3-Flash |
| Grok (xAI) | Grok 4.7, Grok 4.6, Grok 4.5 |
| Qwen | Qwen4-Max, Qwen3.8 Max, Qwen3.8-Flash-Next; open Qwen4-35B-A3B |
| MiniMax | MiniMax M4, MiniMax M3.1 Flash, MiniMax M3 |
| Meta | Muse Wonder, Muse Ember 1.1, Muse Spark 1.2; open Llama 4 Scout / Maverick |

## Portable skill rules

1. Put trigger conditions in `description`. Keep it between 1 and 1024 characters.
2. Write steps as outcomes and checks, not as one vendor's tool names.
3. If a harness tool is required, describe the capability first (`read a file`, `run a command`) and mention the tool name only as an example.
4. Keep the body short. Link `references/` or `scripts/` for long material.
5. Do not embed secrets, tokens, or private host data.
6. Do not require a background daemon, a vendor plugin, or a translated duplicate copy of the same skill.

## Prompt shape

- Lead with the task and the acceptance check.
- Give constraints: files, commands, and things not to change.
- Ask for the result format.
- For long work, ask for a short plan, then the change, then the verification.

## Harnesses

The same `SKILL.md` directory can be copied into Claude Code, Codex, Gemini CLI, OpenCode, Crush, and Cursor skill folders. Rewrite only the installed directory `name` when a prefix is required to avoid collisions.

## When a skill is not portable

If a skill needs a vendor MCP server, an API key, or a harness-specific installer, say that in the first paragraph and keep the rest of the steps portable. Stitch skills need the Stitch MCP server and an API key at runtime.
