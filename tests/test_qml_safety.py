"""Static checks for Omarchy plugin UI rules.

Omarchy runs plugins inside its long-lived shell. Text from providers, files and
IPC must never reach a sink that interprets markup, and every string the plugin
shows must come from its translation catalogs.
"""
import json
import pathlib
import re
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent
QML = [ROOT / "Panel.qml", ROOT / "BarWidget.qml", *sorted((ROOT / "components").glob("*.qml"))]
QML = [path for path in QML if path.exists()]
TEXT_ELEMENTS = ("Text", "Label", "TextEdit")
# Controls whose stock content item is not guaranteed to render plain text.
STOCK_CONTROLS = ("ItemDelegate", "MenuItem", "CheckBox", "TabButton", "RadioButton", "Switch")


def blocks(source, name):
    """Yield the body of every `name {` element, matching braces."""
    for match in re.finditer(r"(?<![\w.])%s\s*\{" % re.escape(name), source):
        depth, index = 1, match.end()
        while depth and index < len(source):
            depth += {"{": 1, "}": -1}.get(source[index], 0)
            index += 1
        body = source[match.end():index - 1]
        # Only the element's own properties, not nested elements.
        own, depth = [], 0
        for char in body:
            if char == "{":
                depth += 1
            elif char == "}":
                depth -= 1
            elif depth == 0:
                own.append(char)
        yield source[:match.start()].count("\n") + 1, "".join(own), body


class QmlSafety(unittest.TestCase):
    def test_text_elements_declare_a_text_format(self):
        missing = []
        for path in QML:
            source = path.read_text(encoding="utf-8")
            for element in TEXT_ELEMENTS:
                for line, own, _ in blocks(source, element):
                    if "text:" in own and "textFormat" not in own:
                        missing.append(f"{path.name}:{line} {element}")
        self.assertEqual(missing, [], "Set textFormat explicitly (PlainText for dynamic text)")

    def test_rich_text_sinks_neutralize_markup(self):
        for path in QML:
            source = path.read_text(encoding="utf-8")
            self.assertNotIn("Text.RichText", source, path.name)
            self.assertNotIn("Text.StyledText", source, path.name)
            for line, own, _ in blocks(source, "WorkspaceEditor"):
                if "MarkdownText" in own:
                    # Markdown previews must escape HTML and turn image syntax into links.
                    expression = re.search(r"text:\s*(.+)", own).group(1)
                    self.assertTrue("markdown(" in expression or "cleanMarkdown(" in expression or
                                    ("&lt;" in expression and ("![" in expression or "!\\[" in expression)),
                                    f"{path.name}:{line} renders unescaped Markdown")

    def test_stock_controls_do_not_show_dynamic_text(self):
        flagged = []
        for path in QML:
            source = path.read_text(encoding="utf-8")
            for control in STOCK_CONTROLS:
                for line, own, _ in blocks(source, control):
                    text = re.search(r"\btext:\s*(.+)", own)
                    if text and "contentItem" not in own and re.search(r"modelData|\.name\b|\.title\b|result\.", text.group(1)):
                        flagged.append(f"{path.name}:{line} {control}")
        self.assertEqual(flagged, [], "Give these controls a PlainText contentItem")

    def test_combo_box_popups_render_plain_text(self):
        source = (ROOT / "components/WorkspaceSelect.qml").read_text(encoding="utf-8")
        self.assertIn("delegate:", source)
        self.assertGreaterEqual(source.count("Text.PlainText"), 2)


class Catalogs(unittest.TestCase):
    def setUp(self):
        self.en = json.loads((ROOT / "i18n/en.json").read_text(encoding="utf-8"))
        self.catalogs = {path.stem: json.loads(path.read_text(encoding="utf-8")) for path in (ROOT / "i18n").glob("*.json")}

    def used_keys(self):
        keys = set()
        for path in QML:
            source = path.read_text(encoding="utf-8")
            for match in re.finditer(r'strings\.tn?\("((?:[^"\\]|\\.)*)"', source):
                keys.add(json.loads('"%s"' % match.group(1)))
        return keys

    def test_every_string_has_an_english_entry(self):
        self.assertEqual(sorted(self.used_keys() - set(self.en)), [])

    def test_catalogs_have_no_unknown_keys_and_keep_placeholders(self):
        for code, catalog in self.catalogs.items():
            self.assertEqual(sorted(set(catalog) - set(self.en)), [], code)
            for key, value in catalog.items():
                forms = value.values() if isinstance(value, dict) else [value]
                source = self.en[key]
                source_forms = source.values() if isinstance(source, dict) else [source]
                expected = set(re.findall(r"%\d", " ".join(source_forms)))
                for form in forms:
                    self.assertIsInstance(form, str, f"{code}:{key}")
                    self.assertTrue(form.strip(), f"{code}:{key}")
                    self.assertEqual(set(re.findall(r"%\d", form)), expected, f"{code}:{key}")

    def test_plural_entries_cover_english_categories(self):
        for key, value in self.en.items():
            if isinstance(value, dict):
                self.assertEqual(set(value), {"one", "other"}, key)

    def test_turkish_catalog_is_complete(self):
        self.assertEqual(sorted(set(self.en) - set(self.catalogs.get("tr", {}))), [])


if __name__ == "__main__":
    unittest.main()
