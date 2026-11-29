#!/usr/bin/env bash
set -euo pipefail

id=com.nitorel.desktop
config="${XDG_CONFIG_HOME:-$HOME/.config}/omarchy"
dest="$config/plugins/$id"
backup="${1:-}"
if [[ -z "$backup" ]]; then
  echo "Usage: bash scripts/rollback.sh <backup-directory>" >&2
  exit 2
fi
resolved="$(realpath -e -- "$backup")"
parent="$(realpath -e -- "$config")"
if [[ "$resolved" != "$parent"/nitorel-backup.* || "$(dirname -- "$resolved")" != "$parent" ||
      ! -f "$resolved/plugin/manifest.json" || -L "$resolved/plugin" || -L "$dest" ]]; then
  echo "Choose a backup produced by the Nitorel Desktop installer." >&2
  exit 2
fi
omarchy plugin validate "$resolved/plugin"
staging="$(mktemp -d "$config/.nitorel-rollback.XXXXXXXX")"
original=""
finished=false
placed=false

cleanup() {
  local result=$?
  trap - EXIT
  if ! $finished && $placed && [[ -d "$dest" ]]; then mv -- "$dest" "$staging/failed"; fi
  if ! $finished && [[ -n "$original" && -d "$original/plugin" ]]; then
    mv -- "$original/plugin" "$dest"
    omarchy-restart-shell >/dev/null 2>&1 || true
    omarchy-shell shell rescanPlugins >/dev/null 2>&1 || true
    omarchy-plugin-enable "$id" >/dev/null 2>&1 || true
  fi
  rm -rf -- "$staging"
  exit "$result"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

cp -a -- "$resolved/plugin" "$staging/plugin"
if [[ -d "$dest" ]]; then
  original="$(mktemp -d "$config/nitorel-backup.XXXXXXXX")"
  omarchy-plugin-disable "$id"
  mv -- "$dest" "$original/plugin"
fi
mv -- "$staging/plugin" "$dest"
placed=true
omarchy-restart-shell || true
for attempt in {1..30}; do
  if omarchy-shell shell rescanPlugins && omarchy-plugin-enable "$id"; then
    finished=true
    echo "Previous Nitorel Desktop plugin files restored."
    exit 0
  fi
  sleep 1
done
exit 1
