#!/usr/bin/env python3
"""Read-only adapter for the installed @ticktick/ticktick-cli."""
import json
import os
from pathlib import Path
import shutil
import subprocess

def normalize(raw):
    if isinstance(raw, dict):
        if raw.get("ok") is False or raw.get("success") is False:
            raise ValueError("TickTick reported an error")
        raw = raw.get("data", raw.get("tasks", raw.get("items")))
        if isinstance(raw, dict):
            raw = raw.get("tasks", raw.get("items"))
    if not isinstance(raw, list):
        raise ValueError("Unsupported TickTick JSON response")
    items = []
    for task in raw:
        if not isinstance(task, dict) or not isinstance(task.get("title"), str):
            raise ValueError("Unexpected task record")
        if task.get("status", 0) not in (0, "0", None):
            continue
        items.append({"id": str(task.get("id", "")), "title": task["title"],
                      "due": str(task.get("dueDate") or ""), "priority": task.get("priority", 0)})
    return items

def main():
    try:
        binary = shutil.which("ticktick")
        if not binary or "/mise/shims/" in binary:
            def version_key(p):
                return tuple(int(x) for x in p.parent.parent.name.split(".") if x.isdigit())
            candidates = sorted((Path.home()/".local/share/mise/installs/node").glob("*/bin/ticktick"), key=version_key, reverse=True)
            binary = next((str(p) for p in candidates if p.is_file() and os.access(p, os.X_OK) and (p.parent/"node").is_file()), binary)
        if not binary:
            raise ValueError("TickTick CLI not found")
        env = dict(os.environ)
        env["PATH"] = str(Path(binary).parent) + os.pathsep + env.get("PATH", "")
        proc = subprocess.run([binary,"task","filter","--status","0","--json"], capture_output=True, text=True, timeout=30, env=env)
        if proc.returncode:
            raise ValueError(f"TickTick CLI failed (exit {proc.returncode}); check Node/mise and authentication in terminal")
        try:
            raw = json.loads(proc.stdout)
        except json.JSONDecodeError:
            raw = [json.loads(line) for line in proc.stdout.splitlines() if line.strip()]
            if not raw:
                raise ValueError("Empty CLI response")
        print(json.dumps({"ok":True,"items":normalize(raw)},ensure_ascii=False))
    except (OSError, ValueError, subprocess.TimeoutExpired) as exc:
        print(json.dumps({"ok":False,"error":str(exc)}))
        return 1
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
