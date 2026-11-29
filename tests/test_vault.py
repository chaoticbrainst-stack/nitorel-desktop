import json
import os
from unittest.mock import patch
import tempfile
import unittest
from pathlib import Path
from providers.vault import execute

class VaultTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.cache = tempfile.TemporaryDirectory()
        self.addCleanup(self.cache.cleanup)
        environment = patch.dict(os.environ, {"XDG_CACHE_HOME": self.cache.name})
        environment.start()
        self.addCleanup(environment.stop)
    def test_capture_and_edit(self):
        path = execute(self.root, "capture", "hello")["path"]
        self.assertIn(path, execute(self.root, "list")["items"])
        old = execute(self.root, "read", path)
        self.assertEqual(old["content"], "hello\n")
        payload = {"path":path,"revision":old["revision"],"content":"updated"}
        execute(self.root, "edit", json.dumps(payload))
        self.assertEqual((self.root/path).read_text(), "updated")
        with self.assertRaises(ValueError):
            execute(self.root, "edit", json.dumps(payload))
        self.assertEqual((self.root/path).read_text(), "updated")
    def test_named_note_is_searchable_and_cannot_overwrite(self):
        (self.root / "Notes").mkdir()
        path = "Notes/İstanbul.md"
        payload = json.dumps({"path": path, "content": "first"})
        created = execute(self.root, "create", payload)
        self.assertEqual(execute(self.root, "list", "STANBUL")["items"], [path])
        self.assertEqual(execute(self.root, "read", path)["revision"], created["revision"])
        with self.assertRaises(FileExistsError):
            execute(self.root, "create", json.dumps({"path": path, "content": "second"}))
        self.assertEqual((self.root / path).read_text(), "first")

    def test_named_note_rejects_symlink_directory(self):
        with tempfile.TemporaryDirectory() as outside:
            (self.root / "elsewhere").symlink_to(outside, target_is_directory=True)
            with self.assertRaises(ValueError):
                execute(self.root, "create", json.dumps({"path": "elsewhere/note.md", "content": "test"}))
            self.assertFalse((Path(outside) / "note.md").exists())

    def test_daily(self):
        data = {"folder":"Daily","day":"2026-11-29"}
        old = execute(self.root, "daily-read", json.dumps(data))
        data.update(revision=old["revision"], content="today")
        execute(self.root,"daily-save",json.dumps(data))
        self.assertEqual(execute(self.root,"daily-read",json.dumps(data))["content"],"today")
        with self.assertRaises(ValueError):
            execute(self.root,"daily-save",json.dumps(data))
    def test_custom_daily_format_and_wikilink_resolution(self):
        day = {"folder": "Daily", "day": "2026-11-29", "format": "yyyy.MM.dd - Daily"}
        result = execute(self.root, "daily-read", json.dumps(day))
        self.assertEqual(result["path"], "Daily/2026.11.29 - Daily.md")
        execute(self.root, "daily-save", json.dumps({**day, "content": "text", "revision": "missing"}))
        source = "Daily/Other.md"
        self.assertEqual(execute(self.root, "resolve", json.dumps({"source": source, "target": "2026.11.29 - Daily#heading"}))["path"], result["path"])

    def test_wikilink_ambiguity_and_traversal_fail(self):
        for folder in ("First", "Second"):
            (self.root / folder).mkdir()
            (self.root / folder / "Same.md").write_text("text", encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "ambiguous"):
            execute(self.root, "resolve", json.dumps({"source": "Root.md", "target": "Same"}))
        with self.assertRaisesRegex(ValueError, "Invalid Markdown path"):
            execute(self.root, "resolve", json.dumps({"source": "Root.md", "target": "../Outside"}))

    def test_path_rejection(self):
        for path in ["../outside.md","/tmp/outside.md",".hidden.md"]:
            with self.assertRaises(ValueError):
                execute(self.root,"read",path)
        (self.root/"real.md").write_text("safe")
        (self.root/"link.md").symlink_to(self.root/"real.md")
        with self.assertRaises(ValueError):
            execute(self.root,"read","link.md")

if __name__ == "__main__":
    unittest.main()
