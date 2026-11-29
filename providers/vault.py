#!/usr/bin/env python3
"""Local vault adapter. No network access."""
import argparse
import json
import os
from pathlib import Path
import uuid
import hashlib
import tempfile
from datetime import date
from datetime import datetime

def config_path():
    return Path(os.environ.get("XDG_CONFIG_HOME", str(Path.home()/".config")))/"nitorel-desktop"/"vault.json"

def atomic_write(path, body):
    fd, tmp = tempfile.mkstemp(prefix=".nitorel-", dir=path.parent)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(body)
            f.flush()
            os.fsync(f.fileno())
        os.replace(tmp, path)
    finally:
        if os.path.exists(tmp):
            os.unlink(tmp)

def daily_path(root, folder, day):
    date.fromisoformat(day)
    p = Path(folder)
    if p.is_absolute() or ".." in p.parts:
        raise ValueError("Daily folder must be relative to vault")
    target = root/p/(day+".md")
    if not target.resolve().is_relative_to(root) or target.is_symlink():
        raise ValueError("Unsafe daily note path")
    return target

def revision(body):
    return hashlib.sha256(body.encode("utf-8")).hexdigest()

def read_daily(p):
    if not p.exists():
        return {"content":"","revision":"missing"}
    with p.open("r",encoding="utf-8",newline="") as f:
        body = f.read(200001)
    if len(body)>200000:
        raise ValueError("Daily note too large")
    return {"content":body,"revision":revision(body)}

def execute(root, operation, value=""):
    if operation == "settings":
        p = config_path()
        if not p.exists():
            return {"vault":"","dailyFolder":""}
        data = json.loads(p.read_text(encoding="utf-8"))
        return {"vault":str(data.get("vault","")),"dailyFolder":str(data.get("dailyFolder",""))}
    root = Path(root).expanduser().resolve(strict=True)
    if not root.is_dir():
        raise ValueError("Vault is not a directory")
    if operation == "configure":
        folder = value.strip()
        daily_path(root,folder,date.today().isoformat())
        p = config_path()
        p.parent.mkdir(parents=True,exist_ok=True)
        atomic_write(p,json.dumps({"vault":str(root),"dailyFolder":folder}))
        return {"vault":str(root),"dailyFolder":folder}
    if operation in ("daily-read","daily-save"):
        data = json.loads(value)
        p = daily_path(root,data["folder"],data["day"])
        current = read_daily(p)
        if operation == "daily-read":
            return current
        body = data["content"]
        if len(body)>200000:
            raise ValueError("Daily note too large")
        if current["revision"] != data["revision"]:
            raise ValueError("Note changed outside Nitorel. Copy your draft before reloading.")
        p.parent.mkdir(parents=True,exist_ok=True)
        if current["revision"] == "missing":
            with p.open("x",encoding="utf-8") as f:
                f.write(body)
        else:
            atomic_write(p,body)
        return {"revision":revision(body)}
    if operation == "list":
        items = []
        for directory, dirs, files in os.walk(root, followlinks=False):
            dirs[:] = [d for d in dirs if not d.startswith(".") and not (Path(directory)/d).is_symlink()]
            for name in files:
                p = Path(directory)/name
                if p.suffix.lower() == ".md" and not p.is_symlink():
                    items.append(str(p.relative_to(root)))
        return {"items": sorted(items, key=str.casefold)[:2000]}
    if operation in ("read","edit"):
        data = json.loads(value) if operation == "edit" else {"path":value}
        relative = Path(data["path"])
        if relative.is_absolute() or ".." in relative.parts or any(x.startswith(".") for x in relative.parts):
            raise ValueError("Invalid Markdown path")
        candidate = root/relative
        if any((root/Path(*relative.parts[:i])).is_symlink() for i in range(1,len(relative.parts)+1)):
            raise ValueError("Symlink editing not supported")
        p = candidate.resolve(strict=True)
        if not p.is_relative_to(root) or p.suffix.lower() != ".md" or not p.is_file():
            raise ValueError("Invalid Markdown path")
        current = read_daily(p)
        if operation == "read":
            return current
        body = data["content"]
        if not isinstance(body,str) or len(body)>200000:
            raise ValueError("Invalid note content")
        if current["revision"] != data["revision"]:
            raise ValueError("Note changed outside Nitorel. Draft retained.")
        atomic_write(p,body)
        return {"revision":revision(body)}
    if operation == "capture":
        if not value.strip() or len(value)>100000:
            raise ValueError("Invalid capture length")
        inbox = root/"Nitorel Desktop"
        inbox.mkdir(exist_ok=True)
        if inbox.is_symlink() or not inbox.resolve().is_relative_to(root):
            raise ValueError("Unsafe inbox path")
        p = inbox/(datetime.now().strftime("%Y-%m-%d_%H%M%S")+"_"+uuid.uuid4().hex[:8]+".md")
        with p.open("x", encoding="utf-8") as f:
            f.write(value+"\n")
        return {"path":str(p.relative_to(root))}
    raise ValueError("Unsupported operation")

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("vault")
    parser.add_argument("operation", choices=["list","read","edit","capture","settings","configure","daily-read","daily-save"])
    parser.add_argument("value", nargs="?", default="")
    args=parser.parse_args()
    try:
        print(json.dumps({"ok":True,**execute(args.vault,args.operation,args.value)},ensure_ascii=False))
    except (OSError,ValueError,KeyError,TypeError) as exc:
        print(json.dumps({"ok":False,"error":str(exc)},ensure_ascii=False))
        return 1
    return 0

if __name__=="__main__":
    raise SystemExit(main())
