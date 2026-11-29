import json
import tempfile
import unittest
from pathlib import Path
from providers.vault import execute

class VaultTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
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
    def test_daily(self):
        data = {"folder":"Daily","day":"2026-11-29"}
        old = execute(self.root, "daily-read", json.dumps(data))
        data.update(revision=old["revision"], content="today")
        execute(self.root,"daily-save",json.dumps(data))
        self.assertEqual(execute(self.root,"daily-read",json.dumps(data))["content"],"today")
        with self.assertRaises(ValueError):
            execute(self.root,"daily-save",json.dumps(data))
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
