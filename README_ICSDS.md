# ICSDS agent context

**Docs:** [Home](README.md) · [Skillpacks](README_Skillpacks.md) · [Vendored tree](icsds/README.md) · [Agent guide](icsds/AGENTS.md)

The canonical copy is `/etc/vps/icsds`. `vps-icsds.sh` links `~/.config/icsds` there for the admin user, and also for root when `ICSDS_SCOPE=user+root`.

Generated files start with a managed marker, or a `BEGIN`/`END` block when the file already has your text. `CLAUDE.md` always uses the block. A second run does not change the bytes. A leftover `CLAUDE.md.icsds-new` is folded into the user text outside the block and then removed. If you edit another fully managed file, it is kept and the new copy is written beside it as `.icsds-new`.

| Harness | Path |
|---|---|
| Claude Code | `~/.claude/CLAUDE.md` imports `@/etc/vps/icsds/AGENTS.md` |
| Codex | `~/.codex/AGENTS.md`, or `AGENTS.override.md` when that file already exists |
| opencode | `~/.config/opencode/AGENTS.md` |
| Crush | `~/.config/crush/CRUSH.md` |
| Gemini CLI | `~/.gemini/GEMINI.md` imports the same guide |
| tmuxai | `~/.config/tmuxai/kb/icsds.md` |

A private template uses `ICSDS_REPO` and `ICSDS_REF`. The token comes from `ICSDS_TOKEN` or root-only mode-0600 `/etc/vps/icsds.token`. It is sent with `curl --header @file` and is never written to `bootstrap.env` or the log. If the download or the archive check fails, the current tree stays in place.

`sudo /usr/local/sbin/vps-icsds.sh --remove` deletes managed files and blocks. `--remove --purge` also deletes `/etc/vps/icsds`.

Starter packs in the manifest are `icsds-core` and `vps-ops`. Vendored upstream packs and third-party packs are documented in [README_Skillpacks.md](README_Skillpacks.md).

---

**Docs:** [Home](README.md) · [Skillpacks](README_Skillpacks.md) · [Vendored tree](icsds/README.md) · [Installer](README_SingleFileVPSinit.md)
