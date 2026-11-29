#!/usr/bin/env bash
set -euo pipefail

repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
scratch="$(mktemp -d)"
trap 'rm -rf -- "$scratch"' EXIT
mkdir -p "$scratch"/{bin,config/nitorel-desktop,runtime,vault/Daily,cache}
chmod 700 "$scratch/runtime"
ln -s "$repo" "$scratch/plugin"
ln -s /usr/share/omarchy/shell/Commons "$scratch/Commons"
ln -s /usr/share/omarchy/shell/Ui "$scratch/Ui"
cp -- "$repo/tests/workspace_smoke.qml" "$scratch/shell.qml"

printf '{"vault":"%s","dailyFolder":"Daily","dailyFormat":"yyyy-MM-dd"}\n' "$scratch/vault" > "$scratch/config/nitorel-desktop/vault.json"
printf '# Fixture note\n\nA note for the workspace smoke test.\n' > "$scratch/vault/Fixture.md"
printf '# Daily note\n\n- [ ] Review today\n' > "$scratch/vault/Daily/$(date +%F).md"
# NITOREL_SMOKE_LANGUAGE=tr runs the workspace with the Omarchy language set to that code.
if [[ -n "${NITOREL_SMOKE_LANGUAGE:-}" ]]; then
  mkdir -p "$scratch/config/omarchy"
  printf '%s\n' "$NITOREL_SMOKE_LANGUAGE" > "$scratch/config/omarchy/language"
fi
export OMARCHY_PATH="${OMARCHY_PATH:-/usr/share/omarchy}"
export NITOREL_FIXTURE_DAY="$(date +%F)"
export NITOREL_FIXTURE_DUMP="$scratch/dump-capture.json"
export NITOREL_FIXTURE_HABIT="$scratch/habit-checked"
export NITOREL_SCREENSHOT_PATH="${1:-}"
if [[ -n "$NITOREL_SCREENSHOT_PATH" ]]; then
  NITOREL_SCREENSHOT_PATH="$(realpath -m -- "$NITOREL_SCREENSHOT_PATH")"
  # Avoid capturing the first-use dialog in the requested dashboard screenshot.
  printf '[General]\nonboarded=true\ntaskProvider=todoist\nwindowWidth=1920\nwindowHeight=1040\n' > "$scratch/config/nitorel-desktop-layout.ini"
fi
cat > "$scratch/bin/python3" <<'PY'
#!/usr/bin/python3
import json
import os
import sys

script = os.path.basename(sys.argv[1])
day = os.environ["NITOREL_FIXTURE_DAY"]
operation = sys.argv[-1]
if script == "calendar_provider.py" and operation == "list":
    data = {"connected": ["google"], "calendars": [{"id": "work", "provider": "google", "name": "Work", "writable": True, "color": "#9e82dd"}], "errors": {},
            "events": [{"id": "review", "provider": "google", "calendar": "work", "calendarName": "Work", "title": "Weekly review", "start": day+"T11:00:00", "end": day+"T12:00:00", "allDay": False, "color": "#9e82dd", "writable": True}]}
elif script == "tasks.py" and operation == "list":
    data = {"items": [{"id": "1", "title": "Review release checklist", "due": day, "projectId": "design", "priority": 3},
                      {"id": "2", "title": "Prepare afternoon notes", "due": day+"T15:30:00", "projectId": "design", "priority": 1}],
            "projects": [{"id": "design", "name": "Product"}], "capabilities": {"create": True, "undo": True}}
elif script == "nitorel_mcp.py" and operation == "account":
    data = {"data": {"name": "Fixture", "capabilities": {"habitRead": True, "habitWrite": True, "dumpRead": True, "dumpWrite": True}}}
elif script == "nitorel_mcp.py" and operation == "dump-list":
    import time
    name = json.loads(sys.stdin.read() or "{}").get("list", "")
    now = int(time.time() * 1000)
    notes = {"": [{"id": "i1", "text": "Inbox thought #idea", "createdAt": now - 120000}],
             "Work": [{"id": "w1", "text": "Ship release [[Work]]", "createdAt": now - 7200000}]}
    if os.path.exists(os.environ["NITOREL_FIXTURE_DUMP"]):
        with open(os.environ["NITOREL_FIXTURE_DUMP"]) as saved:
            capture = json.load(saved)
        notes.setdefault(capture["list"], []).insert(0, {"id": "new", "text": capture["text"], "createdAt": now})
    items = notes.get(name, [])
    data = {"data": {"list": name, "count": len(items), "items": items, "lists": ["Work", "Reading", "Yapılacak", "Fikir", "27in27", "Öğren", "Podcast", "Kitap", "Seyahat", "Alışveriş"], "tags": ["idea"]}}
elif script == "nitorel_mcp.py" and operation == "dump-capture":
    payload = json.loads(sys.stdin.read())
    with open(os.environ["NITOREL_FIXTURE_DUMP"], "w") as saved:
        json.dump(payload, saved)
    data = {"data": {"id": "new", "operation_id": payload["operationId"], "list": payload["list"]}}
elif script == "nitorel_mcp.py" and operation == "habits":
    done = os.path.exists(os.environ["NITOREL_FIXTURE_HABIT"])
    data = {"data": {"date": day, "habits": [{"id": "habit", "name": "Read", "progress": 20 if done else 10, "target": 20, "complete": done}]}}
elif script == "nitorel_mcp.py" and operation == "habit-check-in":
    payload = json.loads(sys.stdin.read())
    open(os.environ["NITOREL_FIXTURE_HABIT"], "w").close()
    data = {"data": {"operation_id": payload["operationId"]}}
elif script == "hermes.py" and operation == "list":
    data = {"sessions": []}
else:
    os.execv("/usr/bin/python3", ["/usr/bin/python3", *sys.argv[1:]])
print(json.dumps({"ok": True, **data}))
PY
chmod +x "$scratch/bin/python3"
env -u DISPLAY -u WAYLAND_DISPLAY -u DBUS_SESSION_BUS_ADDRESS   QT_QPA_PLATFORM=offscreen QT_QPA_PLATFORMTHEME= QT_QUICK_BACKEND=software XDG_CURRENT_DESKTOP=   XDG_CACHE_HOME="$scratch/cache" XDG_CONFIG_HOME="$scratch/config" XDG_RUNTIME_DIR="$scratch/runtime"   PATH="$scratch/bin:$PATH" timeout 15s quickshell -p "$scratch/shell.qml"
