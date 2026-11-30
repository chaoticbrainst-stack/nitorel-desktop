import json
import tempfile
import unittest
from pathlib import Path

from providers import contour


def board(elements, title="Flow"):
    return {"type": "contour-board", "schemaVersion": 1, "boardId": "b", "title": title, "updatedAt": "2026-11-30T08:00:00Z",
            "engine": {"name": "excalidraw", "package": "@excalidraw/excalidraw"},
            "scene": {"elements": elements, "appState": {}, "files": {}}, "contour": {"contextVersion": 2}}


ELEMENTS = [
    {"id": "a", "type": "rectangle", "x": 0, "y": 0, "width": 100, "height": 50},
    {"id": "ta", "type": "text", "containerId": "a", "text": "Sign  in"},
    {"id": "b", "type": "diamond", "x": 300, "y": 0, "width": 100, "height": 50},
    {"id": "tb", "type": "text", "x": 310, "y": 10, "text": "Valid?"},
    {"id": "arrow", "type": "arrow", "startBinding": {"elementId": "a"}, "endBinding": {"elementId": "b"}, "endArrowhead": "arrow"},
    {"id": "tl", "type": "text", "containerId": "arrow", "text": "submit"},
    {"id": "note", "type": "text", "x": 900, "y": 900, "text": "Ask about SSO"},
    {"id": "gone", "type": "rectangle", "isDeleted": True},
]


class ContourBoards(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.folder = Path(self.dir.name)
        (self.folder / "flow.contour").write_text(json.dumps(board(ELEMENTS)), encoding="utf-8")
        (self.folder / "sketch.excalidraw").write_text(json.dumps({"type": "excalidraw", "elements": []}), encoding="utf-8")
        (self.folder / "broken.contour").write_text("{", encoding="utf-8")
        (self.folder / "notes.md").write_text("ignored", encoding="utf-8")

    def tearDown(self):
        self.dir.cleanup()

    def test_lists_boards_and_reports_unreadable_ones(self):
        result = contour.execute("list", {"folder": str(self.folder)})
        names = {b["name"]: b for b in result["boards"]}
        self.assertEqual(set(names), {"flow.contour", "sketch.excalidraw", "broken.contour"})
        self.assertEqual((names["flow.contour"]["nodes"], names["flow.contour"]["edges"]), (2, 1))
        self.assertIn("error", names["broken.contour"])

    def test_compiles_labels_edges_and_notes(self):
        result = contour.execute("read", {"folder": str(self.folder), "name": "flow.contour"})
        self.assertEqual([n["label"] for n in result["nodes"]], ["Sign in", "Valid?"])
        self.assertEqual(result["edges"][0]["from"], "Sign in")
        self.assertEqual(result["edges"][0]["label"], "submit")
        self.assertEqual(result["notes"], ["Ask about SSO"])
        self.assertIn("- Sign in → Valid?: submit", result["markdown"])
        self.assertIn('n0 -->|"submit"| n1', result["mermaid"])

    def test_rejects_paths_outside_the_folder(self):
        for name in ("../flow.contour", "notes.md", "missing.contour"):
            with self.assertRaises(ValueError):
                contour.execute("read", {"folder": str(self.folder), "name": name})

    def test_export_never_overwrites(self):
        first = contour.execute("export", {"folder": str(self.folder), "name": "flow.contour"})
        second = contour.execute("export", {"folder": str(self.folder), "name": "flow.contour"})
        self.assertEqual((first["file"], second["file"]), ("flow.context.md", "flow.context-2.md"))
        self.assertTrue((self.folder / "flow.context.md").read_text(encoding="utf-8").startswith("# Flow"))


if __name__ == "__main__":
    unittest.main()
