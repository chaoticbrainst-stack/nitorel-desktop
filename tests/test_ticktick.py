import unittest
from providers.ticktick import normalize, command_for, normalize_projects

class NormalizeTests(unittest.TestCase):
    def test_list(self):
        self.assertEqual(normalize([{"id":"a","title":"Task","status":0}])[0]["title"],"Task")
    def test_envelope(self):
        self.assertEqual(normalize({"data":{"tasks":[{"title":"Done","status":2}]}}),[])
    def test_error(self):
        with self.assertRaises(ValueError):
            normalize({"ok":False,"data":[]})
    def test_unknown_shape(self):
        with self.assertRaises(ValueError):
            normalize({"unexpected":[]})

class CommandTests(unittest.TestCase):
    def test_create(self):
        self.assertEqual(command_for("create",{"title":"Example","projectId":"p","priority":3}),["task","create","--project=p","--title=Example","--priority=3","--json"])
    def test_create_requires_project(self):
        with self.assertRaises(ValueError):
            command_for("create",{"title":"Example"})
    def test_projects(self):
        self.assertEqual(normalize_projects([{"id":"p","name":"Project","kind":"TASK"},{"id":"n","name":"Notes","kind":"NOTE"}])[0]["id"],"p")
        self.assertEqual(len(normalize_projects([{"id":"n","name":"Notes","kind":"NOTE"}])),0)
    def test_update(self):
        args=command_for("update",{"id":"t","projectId":"p","title":"Example","due":""})
        self.assertIn("--due-date=null",args)
        self.assertIn("--id=t",args)
    def test_complete(self):
        self.assertEqual(command_for("complete",{"id":"t","projectId":"p"}),["task","complete","p","t"])
    def test_delete_requires_project(self):
        with self.assertRaises(ValueError):
            command_for("delete",{"id":"t"})
    def test_project_identity(self):
        self.assertEqual(normalize([{"id":"t","projectId":"p","title":"Example"}])[0]["projectId"],"p")

if __name__=="__main__":
    unittest.main()
