import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import appcast  # noqa: E402

NS = {"sparkle": appcast.SPARKLE}


class AppcastTests(unittest.TestCase):
    def test_item(self):
        tree = appcast.build_appcast(
            "1.2.0", "42", "26.0", "https://x/y.dmg", 1234, "SIG==",
            "https://x/notes", "Thu, 01 Jan 2026 00:00:00 GMT",
        )
        item = tree.getroot().find("channel/item")
        self.assertEqual(item.find("sparkle:version", NS).text, "42")
        self.assertEqual(item.find("sparkle:shortVersionString", NS).text, "1.2.0")
        self.assertEqual(item.find("sparkle:minimumSystemVersion", NS).text, "26.0")
        self.assertEqual(item.find("pubDate").text, "Thu, 01 Jan 2026 00:00:00 GMT")
        enc = item.find("enclosure")
        self.assertEqual(enc.get("url"), "https://x/y.dmg")
        self.assertEqual(enc.get("length"), "1234")
        self.assertEqual(enc.get(f"{{{appcast.SPARKLE}}}edSignature"), "SIG==")


if __name__ == "__main__":
    unittest.main()
