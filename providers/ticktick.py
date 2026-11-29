#!/usr/bin/env python3
"""TickTick CLI adapter: explicit, non-retried task operations."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
from datetime import datetime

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
        items.append({"id": str(task.get("id", "")), "title": task["title"], "projectId": str(task.get("projectId") or ""),
                      "due": str(task.get("dueDate") or ""), "priority": task.get("priority", 0)})
    return items

def command_for(op, payload):
    if op == "list":
        return ["task","filter","--status","0","--json"]
    if not isinstance(payload, dict):
        raise ValueError("Invalid request")
    task_id = payload.get("id", "")
    project = payload.get("projectId", "")
    for value in (task_id, project):
        if not isinstance(value, str) or value.startswith("-"):
            raise ValueError("Invalid identifier")
    if op in ("complete", "delete"):
        if not task_id or not project:
            raise ValueError("Task and project IDs are required")
        return ["task", op, project, task_id]
    if op not in ("create", "update"):
        raise ValueError("Unsupported operation")
    title = payload.get("title", "")
    if not isinstance(title, str) or not title.strip() or len(title)>500:
        raise ValueError("Title must contain 1–500 characters")
    args = ["task",op]
    if op == "update":
        if not task_id or not project:
            raise ValueError("Task and project IDs are required")
        args += [task_id, "--id="+task_id]
    if not project:
        raise ValueError("Select a TickTick project")
    args += ["--project="+project]
    args += ["--title="+title.strip()]
    priority = payload.get("priority")
    if priority is not None:
        if priority not in (0,1,3,5):
            raise ValueError("Invalid priority")
        args += ["--priority="+str(priority)]
    if "due" in payload:
        due = payload["due"]
        if not due and op == "update":
            args += ["--due-date=null"]
        elif due:
            if not isinstance(due,str):
                raise ValueError("Invalid date")
            datetime.fromisoformat(due.replace("Z","+00:00"))
            args += ["--due-date="+due]
    return args + ["--json"]

def normalize_projects(raw):
    if isinstance(raw, dict):
        raw = raw.get("data", raw.get("projects"))
    if not isinstance(raw, list):
        raise ValueError("Unexpected project response")
    return [{"id": p["id"], "name": p["name"], "color": p.get("color") or "#a0a9af"}
            for p in raw if isinstance(p, dict) and isinstance(p.get("id"), str)
            and p["id"] and isinstance(p.get("name"), str) and p.get("kind", "TASK") == "TASK"
            and not p.get("closed")]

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
        op = sys.argv[1] if len(sys.argv)>1 else "list"
        payload = json.loads(sys.argv[2]) if len(sys.argv)>2 else {}
        args = command_for(op,payload)
        proc = subprocess.run([binary,*args], capture_output=True, text=True, timeout=30, env=env)
        if proc.returncode:
            raise ValueError(f"TickTick CLI failed (exit {proc.returncode}); check Node/mise and authentication in terminal")
        if op != "list":
            if op in ("create","update"):
                raw = json.loads(proc.stdout)
                if not isinstance(raw,dict) or raw.get("ok") is False or raw.get("success") is False or raw.get("error"):
                    raise ValueError("Mutation response not confirmed; refresh before retrying")
            print(json.dumps({"ok":True,"mutation":op}))
            return 0
        try:
            raw = json.loads(proc.stdout)
        except json.JSONDecodeError:
            raw = [json.loads(line) for line in proc.stdout.splitlines() if line.strip()]
            if not raw:
                raise ValueError("Empty CLI response")
        items = normalize(raw)
        projects = []
        project_error = ""
        try:
            result = subprocess.run([binary,"project","list","--json"], capture_output=True, text=True, timeout=20, env=env)
            if result.returncode:
                raise ValueError("Project list failed")
            projects = normalize_projects(json.loads(result.stdout))
        except (OSError, ValueError, subprocess.TimeoutExpired):
            project_error = "Projects unavailable; refresh before creating tasks"
        print(json.dumps({"ok":True,"items":items,"projects":projects,"projectError":project_error},ensure_ascii=False))
    except (OSError, ValueError, TypeError, subprocess.TimeoutExpired) as exc:
        print(json.dumps({"ok":False,"error":str(exc)}))
        return 1
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
