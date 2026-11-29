#!/usr/bin/env python3
"""Local vault adapter. No network access."""
import argparse
import json
import os
from pathlib import Path
import uuid
from datetime import datetime

def execute(root, operation, value=""):
    root = Path(root).expanduser().resolve(strict=True)
    if not root.is_dir():
        raise ValueError("Vault is not a directory")
    if operation == "list":
        items = []
        for directory, dirs, files in os.walk(root, followlinks=False):
            dirs[:] = [d for d in dirs if not d.startswith(".") and not (Path(directory)/d).is_symlink()]
            for name in files:
                p = Path(directory)/name
                if p.suffix.lower() == ".md" and not p.is_symlink():
                    items.append(str(p.relative_to(root)))
        return {"items": sorted(items, key=str.casefold)[:2000]}
    if operation == "read":
        p = (root/value).resolve(strict=True)
        if not p.is_relative_to(root) or p.suffix.lower() != ".md" or not p.is_file():
            raise ValueError("Invalid Markdown path")
        with p.open("r", encoding="utf-8") as f:
            body = f.read(200001)
        if len(body)>200000:
            raise ValueError("Note exceeds preview limit")
        return {"content":body}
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
    parser.add_argument("operation", choices=["list","read","capture"])
    parser.add_argument("value", nargs="?", default="")
    args=parser.parse_args()
    try:
        print(json.dumps({"ok":True,**execute(args.vault,args.operation,args.value)},ensure_ascii=False))
    except (OSError,ValueError) as exc:
        print(json.dumps({"ok":False,"error":str(exc)},ensure_ascii=False))
        return 1
    return 0

if __name__=="__main__":
    raise SystemExit(main())
