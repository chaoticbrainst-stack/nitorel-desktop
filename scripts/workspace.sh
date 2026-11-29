#!/usr/bin/env bash
# P1: opt-in runtime rule, no persistent Hyprland edits.
set -euo pipefail
config="${XDG_CONFIG_HOME:-$HOME/.config}/nitorel-desktop/workspace"
ws=""
wait_for_shell=false
focus=false
# --wait: login autostart, wait for the shell. --focus: also switch to the workspace (bar button, keybinding).
case "${1:-}" in
  --wait) wait_for_shell=true; ws="${2:-}" ;;
  --focus) focus=true; ws="${2:-}" ;;
  "") ;;
  *) ws="$1" ;;
esac
if [[ -z "$ws" ]]; then
  if [[ -f "$config" ]]; then read -r ws < "$config"; else ws=9; fi
fi
[[ "$ws" =~ ^[1-9][0-9]?$ ]] || { echo "Workspace must be 1–99" >&2; exit 2; }
command -v hyprctl >/dev/null
command -v jq >/dev/null
command -v omarchy-shell >/dev/null
if $wait_for_shell; then
  for _ in {1..30}; do
    if hyprctl clients -j >/dev/null 2>&1 && omarchy-shell shell rescanPlugins >/dev/null 2>&1; then break; fi
    sleep 1
  done
fi
rule="hl.window_rule({ name = \"nitorel-desktop-workspace\", match = { initial_title = \"^Nitorel Desktop$\" }, workspace = \"$ws silent\", float = false })"
result="$(hyprctl eval "$rule")"
[[ "$result" == ok ]] || { printf '%s\n' "$result" >&2; exit 1; }
count="$(hyprctl clients -j | jq '[.[] | select(.title == "Nitorel Desktop")] | length')"
if (( count > 0 )); then
  if ! hyprctl clients -j | jq -e --argjson ws "$ws" '[.[] | select(.title == "Nitorel Desktop")] | length == 1 and all(.[]; .workspace.id == $ws)' >/dev/null; then
    echo "Existing Nitorel window is on another workspace or duplicated. Close it first, then retry." >&2
    exit 1
  fi
else
  omarchy-shell shell summon com.nitorel.desktop '{}'
fi
for i in {1..20}; do
  if hyprctl clients -j | jq -e --argjson ws "$ws" '[.[] | select(.title == "Nitorel Desktop")] | length == 1 and all(.[]; .workspace.id == $ws and .floating == false)' >/dev/null; then
    mkdir -p "$(dirname "$config")"
    tmp="$(mktemp "$(dirname "$config")/.workspace.XXXXXX")"
    printf '%s\n' "$ws" > "$tmp"
    mv -f -- "$tmp" "$config"
    if $focus; then
      hyprctl dispatch "hl.dsp.focus({ workspace = \"$ws\" })" >/dev/null
    fi
    echo "Verified: one tiled Nitorel window on workspace $ws (preference saved)"
    exit 0
  fi
  sleep .5
done
echo "Workspace verification failed; inspect scripts/diagnose.sh" >&2
exit 1
