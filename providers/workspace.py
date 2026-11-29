"""Nitorel-owned workspace preference and opt-in XDG autostart."""
import json
import os
import re
import sys
from pathlib import Path

if __package__:
    from .vault import atomic_write
else:
    from vault import atomic_write


MODULES = {"tasks", "calendar", "habit", "dump", "daily", "vault", "hermes"}


def layout_preferences(data):
    order = data["order"]
    hidden = data["hidden"]
    weights = data["weights"]
    shortcut = data["commandShortcut"]
    if (not isinstance(order, list) or len(order) != len(MODULES) or set(order) != MODULES
            or not isinstance(hidden, list) or not set(hidden) < MODULES
            or not isinstance(weights, dict) or any(key not in MODULES or type(value) is not int or not 1 <= value <= 6
                                                   for key, value in weights.items())
            or not isinstance(shortcut, str) or not re.fullmatch(r"[A-Za-z0-9+ -]{1,36}", shortcut)
            or data["theme"] not in {"system", "light", "dark"}
            or type(data["compact"]) is not bool
            or type(data["fontSize"]) is not int or not 12 <= data["fontSize"] <= 21):
        raise ValueError("Invalid Nitorel layout settings")
    return {key: data[key] for key in ("order", "hidden", "weights", "commandShortcut", "theme", "compact", "fontSize")}


def execute(op, payload):
    if op in {"export", "import"}:
        path = Path(payload["path"]).expanduser()
        if not path.is_absolute() or path.suffix != ".json":
            raise ValueError("Enter an absolute JSON path")
        if op == "export":
            values = {"schema": 1, **layout_preferences(payload["preferences"])}
            atomic_write(path, json.dumps(values, indent=2) + "\n", create=True)
            return {}
        if path.is_symlink() or not path.is_file() or path.stat().st_size > 32000:
            raise ValueError("Choose a Nitorel layout JSON file")
        data = json.loads(path.read_text(encoding="utf-8"))
        if type(data.get("schema")) is not int or data["schema"] != 1:
            raise ValueError("Unsupported Nitorel layout schema")
        return {"preferences": layout_preferences(data)}
    if op == "diagnose":
        import shutil
        import subprocess
        tools = {name: shutil.which(name) is not None for name in ("quickshell", "hyprctl", "secret-tool", "ticktick", "hermes")}
        try:
            result = subprocess.run(["hyprctl", "-j", "monitors"], capture_output=True, timeout=3)
            compositor = result.returncode == 0
        except (OSError, subprocess.TimeoutExpired):
            compositor = False
        return {"tools": tools, "compositor": compositor}
    config = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")
    folder = config / "nitorel-desktop"
    target = folder / "workspace"
    autostart = config / "autostart/com.nitorel.desktop.desktop"
    marker = "X-NitorelDesktop-Managed=true"

    def owned():
        return autostart.is_file() and not autostart.is_symlink() and marker in autostart.read_text(encoding="utf-8").splitlines()

    if op == "get":
        number = target.read_text(encoding="utf-8").strip() if target.is_file() and not target.is_symlink() else "9"
        return {"workspace": int(number) if re.fullmatch(r"[1-9][0-9]?", number) else 9, "autostart": owned()}
    if op != "set":
        raise ValueError("Unsupported workspace operation")
    number = payload["workspace"]
    if type(number) is not int or not 1 <= number <= 99:
        raise ValueError("Workspace number must be 1–99")
    if autostart.is_symlink() or (autostart.exists() and not owned()):
        raise ValueError("An existing autostart entry is not managed by Nitorel Desktop")
    if payload.get("autostart"):
        script = Path(__file__).resolve().parent.parent / "scripts/workspace.sh"
        installed = config / "omarchy/plugins/com.nitorel.desktop/scripts/workspace.sh"
        if script != installed.resolve() or not script.is_file():
            raise ValueError("Install the plugin before enabling autostart")
        if any(char in str(script) for char in ('\n', '\r')):
            raise ValueError("Unsupported plugin path")
        escaped = str(script).replace("\\", "\\\\\\\\").replace('"', '\\"').replace("\x60", "\\\x60").replace("$", "\\$").replace("%", "%%")
        autostart.parent.mkdir(parents=True, exist_ok=True)
        atomic_write(autostart, "[Desktop Entry]\nType=Application\nName=Nitorel Desktop\n"
                     f'Exec=bash "{escaped}" --wait\n{marker}\n')
    elif owned():
        autostart.unlink()
    folder.mkdir(parents=True, exist_ok=True)
    atomic_write(target, f"{number}\n")
    return {"workspace": number, "autostart": bool(payload.get("autostart"))}


if __name__ == "__main__":
    try:
        print(json.dumps({"ok": True, **execute(sys.argv[1], json.loads(sys.stdin.read(10_000) or "{}"))}))
    except (OSError, ValueError, KeyError, TypeError) as exc:
        print(json.dumps({"ok": False, "error": str(exc) if isinstance(exc, ValueError) else "Could not save workspace preferences"}))
        sys.exit(1)
