#!/usr/bin/env bash
# Run from the normal Omarchy user session to install and accept the current
# Nitorel Desktop build. Live writes remain an explicit, separate opt-in.
set -euo pipefail
umask 077

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
BACKUP=""
LOG="${TMPDIR:-/tmp}/nitorel-release-acceptance-$(date +%Y%m%d-%H%M%S).log"
ROLLBACK_ON_FAILURE=0

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
run() { printf '\n==> %s\n' "$*" | tee -a "$LOG"; "$@" 2>&1 | tee -a "$LOG"; }
rollback() {
  local rc=$?
  trap - EXIT
  if (( rc != 0 && ROLLBACK_ON_FAILURE )); then
    if [[ -n "$BACKUP" && -d "$BACKUP/plugin" ]]; then
      printf '\nActivation failed; restoring prior plugin from %s\n' "$BACKUP" | tee -a "$LOG"
      bash "$ROOT/scripts/rollback.sh" "$BACKUP" 2>&1 | tee -a "$LOG" || printf 'Automatic rollback failed; run: bash %q %q\n' "$ROOT/scripts/rollback.sh" "$BACKUP" >&2
    else
      local dest="${XDG_CONFIG_HOME:-$HOME/.config}/omarchy/plugins/com.nitorel.desktop"
      if [[ -f "$dest/manifest.json" ]] && grep -q '"id"[[:space:]]*:[[:space:]]*"com.nitorel.desktop"' "$dest/manifest.json"; then
        omarchy-plugin-disable com.nitorel.desktop >/dev/null 2>&1 || true
        rm -rf -- "$dest"
        omarchy-restart-shell >/dev/null 2>&1 || true
        omarchy-shell shell rescanPlugins >/dev/null 2>&1 || true
        printf 'Failed first install removed; no previous version existed.\n' | tee -a "$LOG"
      fi
    fi
  fi
  printf '\nAcceptance log: %s\n' "$LOG"
  exit "$rc"
}
trap rollback EXIT

for cmd in bash python3 npm omarchy omarchy-plugin-enable omarchy-plugin-disable omarchy-shell omarchy-restart-shell hyprctl jq; do
  command -v "$cmd" >/dev/null || fail "Missing required Omarchy command: $cmd"
done
[[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" && -n "${WAYLAND_DISPLAY:-}" && -S "${XDG_RUNTIME_DIR:-}/$WAYLAND_DISPLAY" ]] || fail "Run this command inside the target user's active Hyprland/Wayland session."
timeout 5 hyprctl -j monitors >/dev/null || fail "Hyprland IPC is unavailable; no install was attempted."

run bash "$ROOT/scripts/install.sh" --check
run bash "$ROOT/scripts/production-acceptance.sh" tests

install_log="$(mktemp)"
if ! bash "$ROOT/scripts/install.sh" 2>&1 | tee "$install_log" | tee -a "$LOG"; then
  rm -f "$install_log"
  fail "Omarchy plugin installation failed."
fi
BACKUP="$(sed -n 's/^Rollback backup: //p' "$install_log" | tail -n 1)"
rm -f "$install_log"
ROLLBACK_ON_FAILURE=1

workspace_file="${XDG_CONFIG_HOME:-$HOME/.config}/nitorel-desktop/workspace"
workspace="${NITOREL_WORKSPACE:-}"
if [[ -z "$workspace" && -f "$workspace_file" ]]; then read -r workspace < "$workspace_file"; fi
workspace="${workspace:-9}"
run bash "$ROOT/scripts/workspace.sh" --wait "$workspace"

printf '\nUNVERIFIED unless separately connected and checked in the live app: TickTick, Google Calendar, iCloud Calendar, Nitorel Planner, Nitorel Marks, the Marks daily note, onboarding, settings, and Command Palette.\n' | tee -a "$LOG"

if command -v grim >/dev/null; then
  output="$(hyprctl -j monitors | jq -r --argjson ws "$workspace" '.[] | select(.activeWorkspace.id == $ws) | .name')"
  if [[ -n "$output" ]]; then
    screenshot="${XDG_STATE_HOME:-$HOME/.local/state}/nitorel-desktop/acceptance-$(date +%Y%m%d-%H%M%S).png"
    mkdir -p -- "$(dirname -- "$screenshot")"
    run grim -o "$output" "$screenshot"
    printf 'Screenshot: %s\n' "$screenshot" | tee -a "$LOG"
  else
    printf 'UNVERIFIED: The Nitorel workspace is not visible; screenshot skipped.\n' | tee -a "$LOG"
  fi
else
  printf 'UNVERIFIED: grim is not installed; desktop screenshot was not captured.\n' | tee -a "$LOG"
fi

# Capture desktop evidence before checking the independent live services.
run bash "$ROOT/scripts/production-acceptance.sh" live-read

if [[ -t 0 ]]; then
  printf '\nLive writes create an audit event and retain one acceptance note in Dump inbox.\n'
  read -r -p 'Run the explicit Habit completion/undo and Dump capture checks? Type LIVE-WRITE: ' answer || answer=""
  if [[ "$answer" == LIVE-WRITE ]]; then
    run bash "$ROOT/scripts/production-acceptance.sh" live-write <<<"$answer"
  fi
else
  printf 'UNVERIFIED: interactive confirmation is unavailable; live writes were not run.\n' | tee -a "$LOG"
fi

ROLLBACK_ON_FAILURE=0
printf '\nRelease acceptance phases completed. Log: %s\n' "$LOG"
