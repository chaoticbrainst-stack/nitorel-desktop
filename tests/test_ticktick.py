import unittest
from providers.ticktick import normalize, command_for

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
        self.assertEqual(command_for("create",{"title":"Example","priority":3}),["task","create","--title=Example","--priority=3","--json"])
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
