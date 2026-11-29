#!/usr/bin/env python3
"""Local vault adapter. No network access."""
import argparse
import json
import os
import re
import sys
from pathlib import Path
import uuid
import hashlib
import heapq
import tempfile
from datetime import date
from datetime import datetime

if __package__:
    from .common import credential_lock
else:
    from common import credential_lock

def config_path():
    return Path(os.environ.get("XDG_CONFIG_HOME", str(Path.home()/".config")))/"nitorel-desktop"/"vault.json"

def atomic_write(path, body, *, create=False):
    fd, tmp = tempfile.mkstemp(prefix=".nitorel-", dir=path.parent)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(body)
            f.flush()
            os.fsync(f.fileno())
        if create:
            os.link(tmp, path)
        else:
            os.replace(tmp, path)
    finally:
        if os.path.exists(tmp):
            os.unlink(tmp)

def save_revision(path, body, expected, *, daily=False):
    if not isinstance(body, str) or len(body) > 200_000:
        raise ValueError("Invalid note content")
    key = "vault-" + hashlib.sha256(os.fsencode(path)).hexdigest()
    with credential_lock(key):
        if read_daily(path)["revision"] != expected:
            raise ValueError("Note changed outside Nitorel. Draft retained.")
        if daily:
            path.parent.mkdir(parents=True, exist_ok=True)
        atomic_write(path, body, create=expected == "missing")
    return {"revision": revision(body)}


def daily_path(root, folder, day, date_format="yyyy-MM-dd"):
    parsed = date.fromisoformat(day)
    if (not re.fullmatch(r"[A-Za-z0-9 _.-]{1,96}", date_format)
            or not all(token in date_format for token in ("yyyy", "MM", "dd"))):
        raise ValueError("Daily filename format must include yyyy, MM and dd")
    filename = date_format.replace("yyyy", f"{parsed.year:04d}").replace(
        "MM", f"{parsed.month:02d}").replace("dd", f"{parsed.day:02d}")
    if filename.startswith("."):
        raise ValueError("Daily filename cannot begin with a dot")
    p = Path(folder)
    if p.is_absolute() or ".." in p.parts:
        raise ValueError("Daily folder must be relative to vault")
    target = root/p/(filename+".md")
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

def markdown_path(root, value):
    relative = Path(value)
    if (relative.is_absolute() or relative.suffix.lower() != ".md"
            or any(part.startswith(".") for part in relative.parts)):
        raise ValueError("Invalid Markdown path")
    candidate = root / relative
    for parent in (candidate, *candidate.parents):
        if parent == root:
            break
        if parent.is_symlink():
            raise ValueError("Symlink editing not supported")
    return candidate


def execute(root, operation, value=""):
    if operation == "settings":
        p = config_path()
        if not p.exists():
            return {"vault": "", "dailyFolder": "", "dailyFormat": "yyyy-MM-dd"}
        data = json.loads(p.read_text(encoding="utf-8"))
        return {"vault": str(data.get("vault", "")), "dailyFolder": str(data.get("dailyFolder", "")),
                "dailyFormat": str(data.get("dailyFormat", "yyyy-MM-dd"))}
    root = Path(root).expanduser().resolve(strict=True)
    if not root.is_dir():
        raise ValueError("Vault is not a directory")
    if operation == "configure":
        config = json.loads(value) if value.startswith("{") else {"folder": value}
        folder = config["folder"].strip()
        date_format = config.get("format", "yyyy-MM-dd").strip()
        daily_path(root, folder, date.today().isoformat(), date_format)
        p = config_path()
        p.parent.mkdir(parents=True, exist_ok=True)
        settings = {"vault": str(root), "dailyFolder": folder, "dailyFormat": date_format}
        atomic_write(p, json.dumps(settings))
        return settings
    if operation in ("daily-read","daily-save"):
        data = json.loads(value)
        p = daily_path(root, data["folder"], data["day"], data.get("format", "yyyy-MM-dd"))
        if operation == "daily-read":
            return {**read_daily(p), "path": str(p.relative_to(root))}
        return save_revision(p, data["content"], data["revision"], daily=True)
    if operation == "resolve":
        query = json.loads(value)
        name = query["target"].partition("#")[0].strip()
        if not name:
            raise ValueError("This wikilink has no note target")
        target = name if name.lower().endswith(".md") else name + ".md"
        if "/" in target:
            path = markdown_path(root, target)
            if path.is_file():
                return {"path": target}
        source = Path(query["source"])
        relative = (source.parent / target).as_posix()
        preferred = markdown_path(root, relative)
        if preferred.is_file():
            return {"path": relative}
        root_match = markdown_path(root, target)
        if root_match.is_file():
            return {"path": target}
        matches = [path for path in execute(root, "list", target)["items"]
                   if Path(path).name.casefold() == Path(target).name.casefold()]
        if len(matches) != 1:
            raise ValueError("Wikilink is ambiguous" if matches else "Linked note was not found")
        return {"path": matches[0]}
    if operation == "list":
        query = value.strip().casefold()

        def matching_files():
            directories = [(root, "")]
            while directories:
                directory, prefix = directories.pop()
                try:
                    with os.scandir(directory) as entries:
                        for entry in entries:
                            if entry.name.startswith("."):
                                continue
                            relative = prefix + entry.name
                            if entry.is_dir(follow_symlinks=False):
                                directories.append((entry.path, relative + "/"))
                            elif (entry.name.lower().endswith(".md") and query in relative.casefold()
                                  and entry.is_file(follow_symlinks=False)):
                                yield relative
                except OSError:
                    if not prefix:
                        raise

        return {"items": heapq.nsmallest(2000, matching_files(), key=lambda path: (path.casefold(), path))}
    if operation in ("read", "edit", "create"):
        data = {"path": value} if operation == "read" else json.loads(value)
        p = markdown_path(root, data["path"])
        if operation == "create":
            body = data["content"]
            if not isinstance(body, str) or len(body) > 200000:
                raise ValueError("Invalid note content")
            if not p.parent.is_dir():
                raise ValueError("Choose an existing vault folder")
            atomic_write(p, body, create=True)
            return {"path": data["path"], "revision": revision(body)}
        if not p.is_file():
            raise ValueError("Invalid Markdown path")
        if operation == "read":
            return read_daily(p)
        if data["revision"] == "missing":
            raise ValueError("Use Create to add a new note")
        return save_revision(p, data["content"], data["revision"])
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
    parser.add_argument("operation", choices=["list","resolve","read","edit","create","capture","settings","configure","daily-read","daily-save"])
    parser.add_argument("value", nargs="?", default="")
    parser.add_argument("--stdin", action="store_true")
    args=parser.parse_args()
    value = sys.stdin.read(1_100_000) if args.stdin else args.value
    try:
        print(json.dumps({"ok":True,**execute(args.vault,args.operation,value)},ensure_ascii=False))
    except (OSError,ValueError,KeyError,TypeError) as exc:
        print(json.dumps({"ok":False,"error":str(exc)},ensure_ascii=False))
        return 1
    return 0

if __name__=="__main__":
    raise SystemExit(main())
