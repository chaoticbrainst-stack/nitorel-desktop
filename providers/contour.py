"""Local Contour boards: list .contour / .excalidraw files in one folder and compile their context.

Read-only except `export`, which writes a new Markdown file beside the board and never overwrites.
Boards are parsed as data; labels are returned as plain text for the QML layer to render.
"""
import json
import os
import sys
from datetime import datetime, timezone
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from common import atomic_write  # noqa: E402

EXTENSIONS = (".contour", ".excalidraw")
MAX_BYTES = 50 * 1024 * 1024
MAX_BOARDS = 500
SHAPES = {"rectangle", "ellipse", "diamond", "image", "embeddable", "iframe"}
LABEL_LIMIT = 400


def folder_path(payload):
    raw = payload.get("folder")
    if not isinstance(raw, str) or not raw.strip() or "\0" in raw:
        raise ValueError("Choose a Contour folder")
    path = Path(os.path.expanduser(raw.strip()))
    if not path.is_absolute():
        raise ValueError("Use an absolute folder path")
    if not path.is_dir():
        raise ValueError("Contour folder does not exist")
    return path.resolve()


def board_path(payload):
    folder = folder_path(payload)
    name = payload.get("name")
    if not isinstance(name, str) or not name or "/" in name or name in {".", ".."} or not name.endswith(EXTENSIONS):
        raise ValueError("Invalid board name")
    path = folder / name
    if path.is_symlink() or not path.is_file() or path.resolve().parent != folder:
        raise ValueError("Board is not in the Contour folder")
    return path


def clean(value, limit=LABEL_LIMIT):
    if not isinstance(value, str):
        return ""
    return " ".join(value.split())[:limit]


def load(path):
    if path.stat().st_size > MAX_BYTES:
        raise ValueError("Board is larger than 50 MB")
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError):
        raise ValueError("Board is not valid JSON") from None
    if not isinstance(data, dict):
        raise ValueError("Board is not a Contour or Excalidraw file")
    if data.get("type") == "contour-board":
        if data.get("schemaVersion") != 1:
            raise ValueError("Unsupported Contour file version")
        scene = data.get("scene") if isinstance(data.get("scene"), dict) else {}
        title, updated = clean(data.get("title"), 160), clean(data.get("updatedAt"), 40)
    elif data.get("type") == "excalidraw":
        scene, title, updated = data, "", ""
    else:
        raise ValueError("Board is not a Contour or Excalidraw file")
    elements = scene.get("elements")
    if not isinstance(elements, list):
        raise ValueError("Board has no elements")
    if not updated:
        updated = datetime.fromtimestamp(path.stat().st_mtime, timezone.utc).isoformat()
    return title or path.stem, updated, [e for e in elements if isinstance(e, dict) and not e.get("isDeleted")]


def compile_context(elements):
    by_id = {e.get("id"): e for e in elements if isinstance(e.get("id"), str)}
    bound_text = {}
    free_text = []
    for e in elements:
        if e.get("type") != "text":
            continue
        text = clean(e.get("originalText") or e.get("text"))
        if not text:
            continue
        container = e.get("containerId")
        if isinstance(container, str) and container in by_id:
            bound_text[container] = text
        else:
            free_text.append(e)
    frames = {e["id"]: clean(e.get("name"), 160) or "Frame" for e in elements if e.get("type") in {"frame", "magicframe"} and isinstance(e.get("id"), str)}

    nodes, labels = [], {}
    for e in elements:
        if e.get("type") not in SHAPES or not isinstance(e.get("id"), str):
            continue
        label = bound_text.get(e["id"]) or clean((e.get("link") or "")) or ""
        labels[e["id"]] = label or e["type"].capitalize()
        nodes.append({"id": e["id"], "label": labels[e["id"]], "shape": e["type"], "frame": frames.get(e.get("frameId"), ""), "labelled": bool(label)})

    # A free text element sitting on top of a shape labels it too, as Contour's context engine does.
    notes = []
    for e in free_text:
        text = clean(e.get("originalText") or e.get("text"))
        x, y = e.get("x", 0), e.get("y", 0)
        host = next((n for n in nodes if not n["labelled"] and inside(by_id[n["id"]], x, y)), None)
        if host:
            host["label"], host["labelled"] = text, True
            labels[host["id"]] = text
        else:
            notes.append(text)

    edges = []
    for e in elements:
        if e.get("type") not in {"arrow", "line"}:
            continue
        start = (e.get("startBinding") or {}).get("elementId")
        end = (e.get("endBinding") or {}).get("elementId")
        if start not in labels and end not in labels:
            continue
        edges.append({"from": labels.get(start, "?"), "to": labels.get(end, "?"), "label": bound_text.get(e.get("id"), ""),
                      "fromId": start or "", "toId": end or "", "directed": e.get("type") == "arrow" and e.get("endArrowhead") is not None})
    for n in nodes:
        n.pop("labelled", None)
    return {"nodes": nodes, "edges": edges, "notes": notes[:200], "frames": sorted(set(frames.values()))}


def inside(shape, x, y):
    try:
        return shape["x"] <= x <= shape["x"] + shape["width"] and shape["y"] <= y <= shape["y"] + shape["height"]
    except (KeyError, TypeError):
        return False


def markdown(title, context):
    lines = [f"# {title}", ""]
    if context["frames"]:
        lines += ["## Frames", *[f"- {name}" for name in context["frames"]], ""]
    nodes = [f"- {n['label']}" + (f" ({n['frame']})" if n["frame"] else "") for n in context["nodes"]]
    lines += ["## Nodes", *(nodes or ["- (none)"]), ""]
    if context["edges"]:
        lines += ["## Connections", *[f"- {e['from']} {'→' if e['directed'] else '—'} {e['to']}" + (f": {e['label']}" if e["label"] else "") for e in context["edges"]], ""]
    if context["notes"]:
        lines += ["## Notes", *[f"- {note}" for note in context["notes"]], ""]
    return "\n".join(lines).rstrip() + "\n"


def mermaid(context):
    ids = {n["id"]: f"n{i}" for i, n in enumerate(context["nodes"])}
    quote = lambda text: '"' + text.replace('"', "'") + '"'  # noqa: E731
    lines = ["flowchart LR", *[f"  {ids[n['id']]}[{quote(n['label'])}]" for n in context["nodes"]]]
    for e in context["edges"]:
        if e["fromId"] in ids and e["toId"] in ids:
            arrow = "-->" if e["directed"] else "---"
            label = f"|{quote(e['label'])}|" if e["label"] else ""
            lines.append(f"  {ids[e['fromId']]} {arrow}{label} {ids[e['toId']]}")
    return "\n".join(lines) + "\n"


def execute(op, payload):
    if op == "list":
        folder = folder_path(payload)
        boards = []
        for path in sorted(folder.iterdir()):
            if len(boards) >= MAX_BOARDS:
                break
            if path.is_symlink() or not path.is_file() or not path.name.endswith(EXTENSIONS):
                continue
            entry = {"name": path.name, "kind": "contour" if path.suffix == ".contour" else "excalidraw", "size": path.stat().st_size}
            try:
                title, updated, elements = load(path)
                context = compile_context(elements)
                entry.update(title=title, updatedAt=updated, nodes=len(context["nodes"]), edges=len(context["edges"]))
            except ValueError as exc:
                entry.update(title=path.stem, updatedAt="", error=str(exc))
            boards.append(entry)
        boards.sort(key=lambda b: b.get("updatedAt", ""), reverse=True)
        return {"folder": str(folder), "boards": boards}
    if op == "read":
        path = board_path(payload)
        title, updated, elements = load(path)
        context = compile_context(elements)
        return {"name": path.name, "title": title, "updatedAt": updated, **context,
                "markdown": markdown(title, context), "mermaid": mermaid(context)}
    if op == "export":
        path = board_path(payload)
        title, _, elements = load(path)
        body = markdown(title, compile_context(elements))
        for index in range(100):
            target = path.with_name(f"{path.stem}.context{'' if index == 0 else f'-{index + 1}'}.md")
            try:
                atomic_write(target, body, create=True)
                return {"file": target.name}
            except FileExistsError:
                continue
        raise ValueError("Too many exported context files")
    raise ValueError("Unsupported Contour operation")


if __name__ == "__main__":
    try:
        print(json.dumps({"ok": True, **execute(sys.argv[1], json.loads(sys.stdin.read(10_000) or "{}"))}, ensure_ascii=False))
    except ValueError as exc:
        print(json.dumps({"ok": False, "error": str(exc)}))
        sys.exit(1)
    except OSError:
        print(json.dumps({"ok": False, "error": "Could not read the Contour folder"}))
        sys.exit(1)
