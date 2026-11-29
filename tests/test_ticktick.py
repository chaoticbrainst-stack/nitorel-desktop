import unittest
from providers.ticktick import normalize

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

if __name__=="__main__":
    unittest.main()
