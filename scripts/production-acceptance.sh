#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CORE_REPO="${NITOREL_CORE_REPO:-$HOME/Projects/.worktrees/nitorel-desktop-integration}"
HABIT_REPO="${NITOREL_HABIT_REPO:-$HOME/Projects/.worktrees/nitorel-habit-mcp-write}"
DUMP_REPO="${NITOREL_DUMP_REPO:-$HOME/Projects/brain-dump}"
MODE="${1:-tests}"

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
run() { printf '\n==> %s\n' "$*"; "$@"; }

for repo in "$CORE_REPO" "$HABIT_REPO" "$DUMP_REPO"; do
  [[ -d "$repo" ]] || fail "Backend checkout missing: $repo (set NITOREL_*_REPO)"
done

printf 'Nitorel Desktop acceptance — mode: %s\n' "$MODE"
printf 'Desktop: %s\nCore:    %s\nHabit:   %s\nDump:    %s\n' "$ROOT" "$CORE_REPO" "$HABIT_REPO" "$DUMP_REPO"

run env PYTHONDONTWRITEBYTECODE=1 python -m unittest discover -s "$ROOT/tests" -v
run bash "$ROOT/tests/smoke_install.sh"
if command -v quickshell >/dev/null; then
  run bash "$ROOT/tests/smoke_qml.sh"
else
  printf 'BLOCKED: quickshell is not installed in this environment; QML smoke test skipped.\n'
fi
run npm test --prefix "$CORE_REPO/workers/auth"
run npm run check --prefix "$CORE_REPO/workers/auth"
run npm test --prefix "$CORE_REPO/workers/mcp"
run npm test --prefix "$HABIT_REPO" -- --run src/server/habit-sync.test.ts src/server/profile-check-in.test.ts
run npm test --prefix "$DUMP_REPO" -- --run src/server/dump-capture.test.ts

if [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] && command -v hyprctl >/dev/null; then
  if timeout 5 hyprctl -j monitors >/dev/null; then
    printf 'PASS: Hyprland IPC reachable through this process session.\n'
  elif [[ -S "${XDG_RUNTIME_DIR:-}/hypr/${HYPRLAND_INSTANCE_SIGNATURE}/.socket.sock" ]]; then
    printf 'BLOCKED: Hyprland socket exists, but IPC is denied/unreachable from this process sandbox.\n'
  else
    printf 'BLOCKED: Hyprland IPC unavailable from this process session.\n'
  fi
else
  printf 'BLOCKED: Hyprland session variables or hyprctl unavailable.\n'
fi

if command -v hermes >/dev/null; then
  printf 'Hermes CLI: present (%s); this script does not invoke an agent or shell tool.\n' "$(command -v hermes)"
  gateway="$(timeout 8 hermes gateway status 2>&1 || true)"
  if grep -q 'User gateway service is stopped' <<<"$gateway"; then
    printf 'BLOCKED: Hermes user gateway is stopped; service control is not attempted.\n'
  elif grep -q 'User gateway service is running' <<<"$gateway"; then
    printf 'Hermes user gateway: running.\n'
  else
    printf 'BLOCKED: Hermes user gateway status is unavailable from this process session.\n'
  fi
else
  printf 'Hermes CLI: unavailable in PATH.\n'
fi
if [[ -n "${WAYLAND_DISPLAY:-}" && -n "${XDG_RUNTIME_DIR:-}" ]]; then
  if [[ -S "$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY" ]]; then
    printf 'Wayland socket exists; this acceptance run does not attach a UI to the user session.\n'
  else
    printf 'BLOCKED: Wayland variables exist but their socket is unavailable here.\n'
  fi
else
  printf 'Wayland client session: unavailable in this process environment.\n'
fi

if [[ "$MODE" == "live-read" || "$MODE" == "live-write" ]]; then
  TODAY="$(date +%F)"
  printf '\n==> Live read: authorized Habit and Dump endpoints (tokens remain in Secret Service)\n'
  printf '{"date":"%s"}\n' "$TODAY" | python "$ROOT/providers/nitorel_mcp.py" habits
  printf '{}\n' | python "$ROOT/providers/nitorel_mcp.py" dump-list
fi

if [[ "$MODE" == "live-write" ]]; then
  printf '\nThis writes one Habit completion and reverses it (the audit event remains), then permanently captures one labeled Dump acceptance note.\n'
  read -r -p 'Type LIVE-WRITE to continue: ' answer
  [[ "$answer" == "LIVE-WRITE" ]] || fail "Live write not confirmed."
  python - "$ROOT" <<'PY'
import datetime, json, subprocess, sys, uuid
root = sys.argv[1]
today = datetime.date.today().isoformat()
def op(name, payload):
    r = subprocess.run([sys.executable, f"{root}/providers/nitorel_mcp.py", name], input=json.dumps(payload), text=True, capture_output=True, check=True)
    result = json.loads(r.stdout)
    if not result.get("ok"):
        raise RuntimeError("Provider operation failed")
    return result["data"]
state = op("habits", {"date": today})
candidate = next((h for h in state["habits"] if not h.get("complete") and h.get("progress", 0) < h.get("target", 0)), None)
if candidate is None:
    raise SystemExit("No incomplete Habit is available; no Habit mutation was performed.")
old = candidate["progress"]
target = old + 1 if candidate.get("duration") or candidate.get("target", 1) > 1 else candidate["target"]
first_id = "accept-habit-" + uuid.uuid4().hex
second_id = "accept-undo-" + uuid.uuid4().hex
op("habit-check-in", {"date": today, "habitId": candidate["id"], "value": target, "operationId": first_id})
op("habit-check-in", {"date": today, "habitId": candidate["id"], "value": old, "operationId": second_id})
verified = op("habits", {"date": today})
final = next(h for h in verified["habits"] if h["id"] == candidate["id"])
if final["progress"] != old:
    raise SystemExit("Habit state did not return to its original progress.")
print(f"PASS: Habit completion and undo restored progress for {candidate['id']}.")
note_id = "accept-dump-" + uuid.uuid4().hex
note = f"Nitorel Desktop production acceptance {uuid.uuid4()}"
receipt = op("dump-capture", {"text": note, "tags": ["acceptance"], "operationId": note_id})
inbox = op("dump-list", {})
if not any(item.get("id") == receipt.get("id") for item in inbox.get("items", [])):
    raise SystemExit("Dump capture receipt was not visible in the live inbox.")
print(f"PASS: Dump capture is visible in inbox (id {receipt['id']}). This acceptance note is intentionally retained.")
PY
fi

if [[ "$MODE" != "tests" && "$MODE" != "live-read" && "$MODE" != "live-write" ]]; then
  fail "Use tests, live-read, or live-write."
fi
printf '\nAcceptance phase completed. Review any BLOCKED lines above for live-session constraints.\n'
