#!/usr/bin/env bash
set -euo pipefail
src="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
id=com.nitorel.desktop
dest="$HOME/.config/omarchy/plugins/$id"
for cmd in omarchy-plugin-enable omarchy-plugin-disable omarchy-shell omarchy-restart-shell python3; do
  command -v "$cmd" >/dev/null || { echo "Missing command: $cmd" >&2; exit 1; }
done
for f in manifest.json Panel.qml WorkspaceTile.qml components/PanelFrame.qml components/CapturePane.qml components/VaultPane.qml providers/vault.py providers/ticktick.py components/TasksPane.qml components/PlannerPane.qml components/DailyPane.qml components/NitorelLink.qml providers/nitorel_mcp.py components/HabitPane.qml components/LocalCapturePane.qml; do
  test -f "$src/$f" || { echo "Missing $f" >&2; exit 1; }
done
python3 - "$src/manifest.json" <<'PY'
import json,sys
m=json.load(open(sys.argv[1]))
assert m["id"]=="com.nitorel.desktop"
assert m["entryPoints"]["panel"]=="Panel.qml"
PY
python3 - "$src" <<'PY'
import ast,pathlib,sys
for p in (pathlib.Path(sys.argv[1])/"providers").glob("*.py"):
    ast.parse(p.read_text(),filename=str(p))
PY
if [[ -L "$dest" ]]; then echo "Refusing symlink destination" >&2; exit 1; fi
mkdir -p "$(dirname "$dest")"
if [[ -e "$dest" ]]; then
  [[ -d "$dest" ]] || exit 1
  backup="$(mktemp -d "$HOME/.config/omarchy/nitorel-backup.XXXXXXXX")"
  cp -a "$dest/." "$backup/"
  echo "Backup: $backup"
  omarchy-plugin-disable "$id"
fi
mkdir -p "$dest"
install -m 644 "$src/manifest.json" "$src/Panel.qml" "$src/WorkspaceTile.qml" "$dest/"
mkdir -p "$dest/components"
install -m 644 "$src/components/PanelFrame.qml" "$src/components/CapturePane.qml" "$src/components/VaultPane.qml" "$src/components/TasksPane.qml" "$src/components/PlannerPane.qml" "$src/components/DailyPane.qml" "$src/components/NitorelLink.qml" "$src/components/HabitPane.qml" "$src/components/LocalCapturePane.qml" "$dest/components/"
mkdir -p "$dest/providers"
install -m 644 "$src/providers/vault.py" "$src/providers/ticktick.py" "$src/providers/nitorel_mcp.py" "$dest/providers/"
if ! omarchy-restart-shell; then
  echo "Warning: shell restart reported failure; checking plugin IPC readiness before continuing." >&2
fi
for attempt in {1..30}; do
  if omarchy-shell shell rescanPlugins && omarchy-plugin-enable "$id"; then
    echo "Installed. Switch to desired workspace manually, then run:"
    echo "omarchy-shell shell summon $id '{}'"
    exit 0
  fi
  sleep 1
done
echo "Plugin activation not confirmed. Run scripts/diagnose.sh; do not run workspace.sh until activation succeeds." >&2
if [[ -n "${backup:-}" ]]; then
  echo "Previous plugin files preserved at: $backup" >&2
fi
exit 1
