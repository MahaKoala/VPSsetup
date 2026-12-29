#!/usr/bin/env bash
# Preset flag table, generated menu labels, saved-config text, and review summary.
# No TUI is required.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$ROOT/lib/vps-menu.sh"

fail() { echo "FAIL: $*" >&2; exit 1; }

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

INSTALL_TAILSCALE=1
INSTALL_TUI_TOOLS=1
ENV_FILE="$tmp/missing-bootstrap.env"

item_desc() {
    local want="$1" line tag desc
    while IFS='|' read -r tag desc; do
        if [[ "$tag" == "$want" ]]; then
            printf '%s' "$desc"
            return 0
        fi
    done < <(vps_preset_menu_items)
    return 1
}

assert_label_matches_flags() {
    local preset="$1" label generated
    label="$(item_desc "$preset")"
    generated="$(vps_preset_description "$preset")"
    [[ "$label" == "$generated" ]] || fail "$preset menu label drifted from generated description: '$label' vs '$generated'"
    (
        INSTALL_TAILSCALE=1
        INSTALL_TUI_TOOLS=1
        vps_apply_preset "$preset"
        live="$(vps_describe_enabled_selection)"
        [[ "$live" == "$generated" ]] || fail "$preset description does not match flags after apply: '$live' vs '$generated'"
        if [[ "${INSTALL_BREW:-0}" == "1" ]]; then
            [[ "$generated" == *Homebrew* ]] || fail "$preset enables Homebrew but the label omits it: $generated"
        else
            [[ "$generated" != *Homebrew* ]] || fail "$preset leaves Homebrew off but the label mentions it: $generated"
        fi
        if vps_any_ai_cli_on; then
            [[ "$generated" == *"AI CLIs"* ]] || fail "$preset enables an AI CLI but the label omits AI CLIs: $generated"
        else
            [[ "$generated" != *"AI CLIs"* ]] || fail "$preset leaves AI CLIs off but the label mentions them: $generated"
        fi
        if [[ "${INSTALL_ICSDS:-0}" == "1" ]]; then
            [[ "$generated" == *ICSDS* ]] || fail "$preset enables ICSDS but the label omits it: $generated"
        else
            [[ "$generated" != *ICSDS* ]] || fail "$preset leaves ICSDS off but the label mentions it: $generated"
        fi
        if [[ "${SKILLPACK_ECC:-0}" == "1" ]]; then
            [[ "$generated" == *ECC* ]] || fail "$preset enables ECC but the label omits it: $generated"
        else
            [[ "$generated" != *ECC* ]] || fail "$preset leaves ECC off but the label mentions it: $generated"
        fi
        if [[ "${INSTALL_DOCKER:-0}" == "1" ]]; then
            [[ "$generated" == *Docker* ]] || fail "$preset enables Docker but the label omits it: $generated"
        else
            [[ "$generated" != *Docker* ]] || fail "$preset leaves Docker off but the label mentions it: $generated"
        fi
        if [[ "$preset" == "minimal" ]]; then
            [[ "$generated" == "Core only:"* ]] || fail "minimal label should start with Core only: $generated"
            [[ "${INSTALL_BREW:-0}" == "0" && "${INSTALL_CLAUDE_CODE:-0}" == "0" && "${SKILLPACK_MATTPOCOCK:-0}" == "0" ]] \
                || fail "minimal enabled an optional package"
        fi
        if [[ "$preset" == "dev" ]]; then
            [[ "${SKILLPACK_MATTPOCOCK:-0}" == "1" && "${SKILLPACK_AGENCY:-0}" == "1" && "${SKILLPACK_WSHOBSON:-0}" == "1" ]] \
                || fail "dev did not enable the starter skillpacks"
            [[ "$generated" == *"Matt Pocock"* && "$generated" == *Agency* && "$generated" == *wshobson* ]] \
                || fail "dev label omitted a starter skillpack: $generated"
            [[ "$generated" != *"AI CLIs"* ]] || fail "dev label claimed AI CLIs: $generated"
            [[ "${INSTALL_CLAUDE_CODE:-0}" == "0" && "${SKILLPACK_ECC:-0}" == "0" ]] \
                || fail "dev enabled a full-ai harness or ECC"
        fi
        if [[ "$preset" == "full-ai" ]]; then
            [[ "${INSTALL_CLAUDE_CODE:-0}" == "1" && "${INSTALL_CODEX:-0}" == "1" && "${INSTALL_ICSDS:-0}" == "1" && "${SKILLPACK_ECC:-0}" == "1" ]] \
                || fail "full-ai did not enable Claude, Codex, ICSDS, and ECC"
            [[ "${INSTALL_GEMINI_CLI:-0}" == "0" && "${INSTALL_DOCKER:-0}" == "0" ]] \
                || fail "full-ai enabled Gemini CLI or Docker"
        fi
        enabled="$(vps_review_enabled_line)"
        skipped="$(vps_review_skipped_line)"
        [[ "$enabled" == *core* ]] || fail "$preset review omitted core"
        if [[ "${INSTALL_CLAUDE_CODE:-0}" == "1" ]]; then
            [[ "$enabled" == *"Claude Code"* ]] || fail "$preset review omitted Claude Code"
            [[ "$skipped" != *"Claude Code"* ]] || fail "$preset review listed Claude Code as skipped"
        else
            [[ "$skipped" == *"Claude Code"* ]] || fail "$preset review did not skip Claude Code"
        fi
        if [[ "${INSTALL_DOCKER:-0}" == "1" ]]; then
            [[ "$enabled" == *Docker* ]] || fail "$preset review omitted Docker"
        else
            [[ "$skipped" == *Docker* ]] || fail "$preset review did not skip Docker"
        fi
    )
}

for preset in minimal dev full-ai; do
    assert_label_matches_flags "$preset"
done
echo "PASS: preset menu labels are generated from the same flags the preset applies"

# A table edit that turns Docker on for minimal must change the generated label.
# This is the drift check: labels are not a second handwritten string.
orig_table="$(vps_preset_table)"
vps_preset_table() {
    printf '%s\n' "$orig_table" | sed 's/^minimal|INSTALL_DOCKER|0$/minimal|INSTALL_DOCKER|1/'
}
mutated="$(vps_preset_description minimal)"
[[ "$mutated" == *Docker* ]] || fail "generated minimal label did not follow a table change that enables Docker: $mutated"
vps_preset_table() { printf '%s\n' "$orig_table"; }
echo "PASS: changing a preset flag changes the generated description"

saved_missing="$(vps_preset_description saved)"
[[ "$saved_missing" == *"Unavailable"* && "$saved_missing" == *"$ENV_FILE"* ]] \
    || fail "missing saved config was not explained: $saved_missing"
prompt_missing="$(vps_preset_menu_prompt)"
[[ "$prompt_missing" == *"Nothing installs until the final confirmation"* ]] \
    || fail "preset prompt omitted the confirmation warning"
[[ "$prompt_missing" == *"Custom lets you toggle each item"* ]] \
    || fail "preset prompt omitted the Custom explanation"
[[ "$prompt_missing" == *"unavailable until $ENV_FILE exists"* ]] \
    || fail "preset prompt did not say saved is unavailable: $prompt_missing"
echo "PASS: a fresh box explains that saved choices are unavailable"

ENV_FILE="$tmp/bootstrap.env"
printf 'VPS_SETUP_REF=main\nINSTALL_BREW=0\n' > "$ENV_FILE"
saved_present="$(vps_preset_description saved)"
[[ "$saved_present" == *"Reload $ENV_FILE"* && "$saved_present" == *"ref main"* ]] \
    || fail "saved label omitted the path or ref: $saved_present"
[[ "$saved_present" == *"saved "* ]] || fail "saved label omitted the date: $saved_present"
prompt_present="$(vps_preset_menu_prompt)"
[[ "$prompt_present" == *"Saved choices reloads $ENV_FILE"* ]] \
    || fail "preset prompt omitted the saved path: $prompt_present"
echo "PASS: saved choices shows the config path, ref, and date"

vps_apply_preset minimal
summary="$(vps_menu_summary)"
[[ "$summary" == *"Enabled:"* && "$summary" == *"Skipped:"* ]] || fail "summary omitted Enabled/Skipped"
[[ "$summary" == *"Nothing is installed until you choose Install"* ]] || fail "summary omitted the install warning"
[[ "$summary" == *"Homebrew"* ]] || fail "minimal summary did not mention Homebrew in skipped or enabled"
[[ "$summary" == *"docker=0"* ]] || fail "summary omitted docker=0"
vps_apply_preset full-ai
summary="$(vps_menu_summary)"
[[ "$summary" == *"Claude Code"* && "$summary" == *"ICSDS"* && "$summary" == *"gemini=0"* ]] \
    || fail "full-ai summary omitted an enabled harness or left Gemini on"
[[ "$summary" == *"Skipped:"*"Gemini CLI"* ]] || fail "full-ai summary did not skip Gemini CLI"
echo "PASS: review summary lists enabled and skipped groups from the current flags"

INSTALL_DOCKER=1
INSTALL_CLAUDE_CODE=0
vps_menu_snapshot
vps_apply_preset full-ai
[[ "${INSTALL_DOCKER:-0}" == "0" && "${INSTALL_CLAUDE_CODE:-0}" == "1" ]] || fail "full-ai did not rewrite flags"
vps_menu_restore_snapshot
[[ "${INSTALL_DOCKER:-0}" == "1" && "${INSTALL_CLAUDE_CODE:-0}" == "0" ]] || fail "cancel restore left a half-applied preset"
echo "PASS: restoring the menu snapshot undoes a preset without writing a config file"

help="$(vps_preset_help_text)"
[[ "$help" == *"minimal:"* && "$help" == *"full-ai:"* && "$help" == *"Nothing is installed until you confirm Install"* ]] \
    || fail "help text omitted a preset or the confirmation warning"
echo "PASS: help text describes each preset from the same flag data"

NONINTERACTIVE=1
engine="$(vps_menu_engine)"
[[ "$engine" == "none" ]] || fail "NONINTERACTIVE opened the menu: $engine"
echo "PASS: NONINTERACTIVE still skips the menu"

echo "ALL PRESET MENU CHECKS PASSED"
