#!/usr/bin/env bash
set -euo pipefail

src="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
id=com.nitorel.desktop
config="${XDG_CONFIG_HOME:-$HOME/.config}/omarchy"
dest="$config/plugins/$id"
mode="${1:-}"
if [[ -n "$mode" && "$mode" != --check ]]; then
  echo "Usage: bash scripts/install.sh [--check]" >&2
  exit 2
fi

components=(AccountPage Avatar CalendarPane CommandPalette ContourPane DailyPane DumpPane HabitPane MarksLibrary MarksPane NitorelLink
  PanelFrame PlannerPane ProviderProcess TasksPane WorkspaceButton WorkspaceEditor WorkspaceField WorkspaceSelect WorkspaceSettings)
providers=(calendar_provider common contour nitorel_mcp tasks ticktick workspace)
files=(manifest.json Panel.qml BarWidget.qml scripts/workspace.sh assets/nitorel-logo.svg)
for catalog in "$src"/i18n/*.json; do files+=("i18n/$(basename -- "$catalog")"); done
for component in "${components[@]}"; do files+=("components/$component.qml"); done
for provider in "${providers[@]}"; do files+=("providers/$provider.py"); done
for f in "${files[@]}"; do
  test -f "$src/$f" || { echo "Missing $f" >&2; exit 1; }
done
for cmd in omarchy python3; do
  command -v "$cmd" >/dev/null || { echo "Missing command: $cmd" >&2; exit 1; }
done

omarchy plugin validate "$src"
python3 - "$src" <<'PY'
import ast
import pathlib
import sys
for path in (pathlib.Path(sys.argv[1]) / "providers").glob("*.py"):
    ast.parse(path.read_text(), filename=str(path))
PY
if [[ "$mode" == --check ]]; then
  echo "Plugin manifest and Python sources validated."
  exit 0
fi

for cmd in omarchy-plugin-enable omarchy-plugin-disable omarchy-shell omarchy-restart-shell; do
  command -v "$cmd" >/dev/null || { echo "Missing command: $cmd" >&2; exit 1; }
done
if [[ -L "$dest" || ( -e "$dest" && ! -d "$dest" ) ]]; then
  echo "Refusing an unexpected plugin destination." >&2
  exit 1
fi
mkdir -p -- "$config/plugins"
staging="$(mktemp -d "$config/.nitorel-staging.XXXXXXXX")"
backup=""
placed=false
committed=false

cleanup() {
  local result=$?
  trap - EXIT
  if ! $committed && { $placed || [[ -n "$backup" ]]; }; then
    if $placed && [[ -d "$dest" ]]; then mv -- "$dest" "$staging/failed"; fi
    if [[ -n "$backup" && -d "$backup/plugin" ]]; then
      mv -- "$backup/plugin" "$dest"
      omarchy-restart-shell >/dev/null 2>&1 || true
      omarchy-shell shell rescanPlugins >/dev/null 2>&1 || true
      omarchy-plugin-enable "$id" >/dev/null 2>&1 || true
      echo "Previous plugin files restored." >&2
    fi
  fi
  rm -rf -- "$staging"
  exit "$result"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

for f in "${files[@]}"; do
  install -D -m 644 "$src/$f" "$staging/plugin/$f"
done
if [[ -d "$dest" ]]; then
  backup="$(mktemp -d "$config/nitorel-backup.XXXXXXXX")"
  omarchy-plugin-disable "$id"
  mv -- "$dest" "$backup/plugin"
fi
mv -- "$staging/plugin" "$dest"
placed=true

if ! omarchy-restart-shell; then
  echo "Waiting for Omarchy shell after restart returned an error." >&2
fi
for attempt in {1..30}; do
  if omarchy-shell shell rescanPlugins && omarchy-plugin-enable "$id"; then
    committed=true
    echo "Installed. Open the preferred workspace with:"
    printf '  bash %q\n' "$dest/scripts/workspace.sh"
    if [[ -n "$backup" ]]; then printf 'Rollback backup: %s\n' "$backup"; fi
    exit 0
  fi
  sleep 1
done
echo "Plugin activation could not be confirmed." >&2
exit 1
