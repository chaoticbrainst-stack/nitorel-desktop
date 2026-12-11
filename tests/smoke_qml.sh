#!/usr/bin/env bash
set -euo pipefail

repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
scratch="$(mktemp -d)"
trap 'rm -rf -- "$scratch"' EXIT
mkdir -p "$scratch"/{bin,config/nitorel-desktop,runtime,cache}
chmod 700 "$scratch/runtime"
ln -s "$repo" "$scratch/plugin"
ln -s /usr/share/omarchy/shell/Commons "$scratch/Commons"
ln -s /usr/share/omarchy/shell/Ui "$scratch/Ui"
cp -- "$repo/tests/workspace_smoke.qml" "$scratch/shell.qml"

# NITOREL_SMOKE_LANGUAGE=tr runs the workspace with the Omarchy language set to that code.
if [[ -n "${NITOREL_SMOKE_LANGUAGE:-}" ]]; then
  mkdir -p "$scratch/config/omarchy"
  printf '%s\n' "$NITOREL_SMOKE_LANGUAGE" > "$scratch/config/omarchy/language"
fi
export OMARCHY_PATH="${OMARCHY_PATH:-/usr/share/omarchy}"
export NITOREL_FIXTURE_DAY="$(date +%F)"
export NITOREL_FIXTURE_DUMP="$scratch/dump-capture.json"
export NITOREL_FIXTURE_HABIT="$scratch/habit-checked"
export NITOREL_FIXTURE_STATE="$scratch/fixture-state"
export NITOREL_FIXTURE_CONTOUR="$scratch/contour"
mkdir -p "$NITOREL_FIXTURE_CONTOUR"
python3 - "$NITOREL_FIXTURE_CONTOUR/flow.contour" <<'BOARD'
import json, sys
elements = [{"id": "a", "type": "rectangle", "x": 0, "y": 0, "width": 100, "height": 50},
            {"id": "ta", "type": "text", "containerId": "a", "text": "Sign in"},
            {"id": "b", "type": "diamond", "x": 300, "y": 0, "width": 100, "height": 50},
            {"id": "tb", "type": "text", "containerId": "b", "text": "Valid?"},
            {"id": "e", "type": "arrow", "startBinding": {"elementId": "a"}, "endBinding": {"elementId": "b"}, "endArrowhead": "arrow"}]
json.dump({"type": "contour-board", "schemaVersion": 1, "boardId": "b", "title": "Sign-in flow", "updatedAt": "2026-11-30T08:00:00Z",
           "engine": {"name": "excalidraw", "package": "@excalidraw/excalidraw"}, "scene": {"elements": elements, "appState": {}, "files": {}},
           "contour": {"contextVersion": 2}}, open(sys.argv[1], "w"))
BOARD
mkdir -p "$NITOREL_FIXTURE_STATE"
export NITOREL_SCREENSHOT_PATH="${1:-}"
if [[ -n "$NITOREL_SCREENSHOT_PATH" ]]; then
  NITOREL_SCREENSHOT_PATH="$(realpath -m -- "$NITOREL_SCREENSHOT_PATH")"
  # Avoid capturing the first-use dialog in the requested dashboard screenshot.
  printf '[General]\nonboarded=true\ntaskProvider=ticktick\nwindowWidth=1920\nwindowHeight=1040\n' > "$scratch/config/nitorel-desktop-layout.ini"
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
    data = {"data": {"name": "Deniz Yılmaz", "email": "deniz@example.com", "pro": True, "capabilities": {"habitRead": True, "habitWrite": True, "habitWriteOffered": True, "dumpOffered": True, "dumpWriteOffered": True, "dumpRead": True, "dumpWrite": True, "plannerRead": True, "marksOffered": True, "marksRead": True, "marksWrite": True, "marksLibrary": True, "marksEdit": True, "dailyRead": True, "dailyWrite": True}}}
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
elif script == "nitorel_mcp.py" and operation == "planner-list":
    payload = json.loads(sys.stdin.read())
    data = {"data": {"from": payload["from"], "to": payload["to"], "entries": [
        {"id": "p1", "title": "Pay the electricity bill", "date": day, "time": "10:00", "completed": False},
        {"id": "p2", "title": "Plan the week", "date": day, "time": None, "completed": True}]}}
elif script == "nitorel_mcp.py" and operation in {"marks-list", "marks-save", "marks-update"}:
    state_path = os.path.join(os.environ["NITOREL_FIXTURE_STATE"], "marks.json")
    marks = json.load(open(state_path)) if os.path.exists(state_path) else [
        {"id": "m1", "url": "https://example.com/article", "title": "<b>Read</b> this article", "domain": "example.com", "note": "Saved from phone",
         "tags": [], "collectionId": None, "inbox": True, "readLater": False, "read": False, "favorite": True, "createdAt": 1700000000000, "updatedAt": 1700000000000},
        {"id": "m2", "url": "https://example.org/paper.pdf", "title": "Research paper", "domain": "example.org", "note": "",
         "tags": [], "collectionId": "c1", "inbox": True, "readLater": False, "read": False, "favorite": False, "createdAt": 1700000001000, "updatedAt": 1700000001000}]
    payload = json.loads(sys.stdin.read() or "{}")
    if operation == "marks-save":
        marks.insert(0, {"id": "m3", "url": payload["url"], "title": payload["url"], "domain": "nitorel.com", "note": "", "tags": [],
                         "collectionId": None, "inbox": True, "readLater": False, "read": False, "favorite": False, "createdAt": 1700000002000, "updatedAt": 1700000002000})
        data = {"data": {"id": "m3", "operation_id": payload["operationId"], "replayed": False, "existing": False}}
    elif operation == "marks-update":
        for mark in marks:
            if mark["id"] == payload["id"]:
                mark.update({{"read_later": "readLater", "collection": "collectionId"}.get(key, key): value for key, value in payload.items() if key not in {"id", "operationId"}})
        data = {"data": {"id": payload["id"], "operation_id": payload["operationId"], "replayed": False}}
    else:
        view = payload.get("view", "inbox")
        listed = [mark for mark in marks if mark.get("archived", False) == (view == "archive")
                  and (view != "inbox" or mark["inbox"]) and (view != "favorites" or mark["favorite"])
                  and (not payload.get("tag") or payload["tag"] in mark["tags"])
                  and (not payload.get("collection") or mark["collectionId"] in {"c1": {"c1", "c2"}, "c2": {"c2"}}.get(payload["collection"], set()))]
        data = {"data": {"view": view, "collection": payload.get("collection", ""), "tag": payload.get("tag", ""), "query": payload.get("query", ""),
                         "offset": payload.get("offset", 0), "count": len(listed), "items": listed,
                         "collections": [{"id": "c1", "name": "Research", "parentId": None}, {"id": "c2", "name": "Papers", "parentId": "c1"}],
                         "tags": [{"tag": "pkm", "count": sum("pkm" in mark["tags"] for mark in marks)}]}}
    json.dump(marks, open(state_path, "w"))
elif script == "nitorel_mcp.py" and operation in {"daily-get", "daily-put"}:
    state_path = os.path.join(os.environ["NITOREL_FIXTURE_STATE"], "daily.json")
    note = json.load(open(state_path)) if os.path.exists(state_path) else {"body": "# Today\n\n- Review the plan", "updatedAt": 1}
    payload = json.loads(sys.stdin.read())
    if operation == "daily-get":
        data = {"data": {"date": payload["date"], "id": "d1", "body": note["body"], "updatedAt": note["updatedAt"]}}
    elif payload["body"] == "Edited elsewhere":
        # Simulates an edit made in Marks after the desktop loaded the note.
        data = {"data": {"status": "conflict", "date": payload["date"], "body": "Changed in Marks", "updatedAt": note["updatedAt"] + 5}}
    else:
        note = {"body": payload["body"], "updatedAt": note["updatedAt"] + 1}
        data = {"data": {"status": "saved", "date": payload["date"], "id": "d1", "updatedAt": note["updatedAt"]}}
    json.dump(note, open(state_path, "w"))
elif script == "nitorel_mcp.py":
    # Never reach the real Nitorel service from the smoke test.
    print(json.dumps({"ok": False, "error": "Unexpected fixture operation " + operation}))
    sys.exit(1)
else:
    os.execv("/usr/bin/python3", ["/usr/bin/python3", *sys.argv[1:]])
print(json.dumps({"ok": True, **data}))
PY
chmod +x "$scratch/bin/python3"
env -u DISPLAY -u WAYLAND_DISPLAY -u DBUS_SESSION_BUS_ADDRESS   QT_QPA_PLATFORM=offscreen QT_QPA_PLATFORMTHEME= QT_QUICK_BACKEND=software XDG_CURRENT_DESKTOP=   XDG_CACHE_HOME="$scratch/cache" XDG_CONFIG_HOME="$scratch/config" XDG_RUNTIME_DIR="$scratch/runtime"   PATH="$scratch/bin:$PATH" timeout 15s quickshell -p "$scratch/shell.qml"
