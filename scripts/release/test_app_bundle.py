import os
import plistlib
import stat
import tempfile
import unittest
import zipfile
from pathlib import Path

import app_bundle


def add(zf, name, data=b"", mode=0o100644):
    zi = zipfile.ZipInfo(name)
    zi.external_attr = mode << 16
    zf.writestr(zi, data)


class Base(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self._tmp.cleanup)
        self.tmp = Path(self._tmp.name)
        self.zip = self.tmp / "a.zip"
        self.dest = self.tmp / "out"

    def make(self, fn):
        with zipfile.ZipFile(self.zip, "w") as zf:
            fn(zf)


class UnpackTests(Base):
    def test_symlink_and_exec(self):
        def fn(zf):
            add(zf, "P.app/Contents/MacOS/p", b"x", 0o100755)
            add(zf, "P.app/Contents/Frameworks/A/Current", b"B", 0o120755)
        self.make(fn)
        app = app_bundle.unpack(self.zip, self.dest)
        link = app / "Contents/Frameworks/A/Current"
        self.assertTrue(link.is_symlink())
        self.assertEqual(os.readlink(link), "B")
        mode = (app / "Contents/MacOS/p").stat().st_mode
        self.assertTrue(mode & stat.S_IXUSR)

    def test_skips_junk(self):
        def fn(zf):
            add(zf, "P.app/Contents/Info.plist", b"x")
            add(zf, "__MACOSX/P.app/._Info.plist", b"x")
            add(zf, "P.app/Contents/._x", b"x")
        self.make(fn)
        app = app_bundle.unpack(self.zip, self.dest)
        self.assertFalse((app / "Contents/._x").exists())
        self.assertFalse((self.dest / "__MACOSX").exists())

    def test_rejects_bad_paths(self):
        for name in ("../evil", "/abs"):
            with self.subTest(name=name):
                self.make(lambda zf: add(zf, name, b"x"))
                with self.assertRaises(ValueError):
                    app_bundle.unpack(self.zip, self.dest)

    def test_rejects_outside_symlink(self):
        def fn(zf):
            add(zf, "P.app/Contents/a", b"x")
            add(zf, "P.app/Contents/l", b"../../../etc", 0o120755)
        self.make(fn)
        with self.assertRaises(ValueError):
            app_bundle.unpack(self.zip, self.dest)

    def test_rejects_two_apps(self):
        def fn(zf):
            add(zf, "A.app/Contents/x", b"x")
            add(zf, "B.app/Contents/x", b"x")
        self.make(fn)
        with self.assertRaises(ValueError):
            app_bundle.unpack(self.zip, self.dest)


class AppTests(Base):
    def test_check_notarized(self):
        app = self.tmp / "P.app"
        (app / "Contents/_CodeSignature").mkdir(parents=True)
        with self.assertRaises(ValueError):
            app_bundle.check_notarized(app)
        (app / "Contents/_CodeSignature/CodeResources").write_text("x")
        with self.assertRaises(ValueError):
            app_bundle.check_notarized(app)
        (app / "Contents/CodeResources").write_bytes(b"ticket")
        app_bundle.check_notarized(app)

    def test_info(self):
        app = self.tmp / "P.app"
        (app / "Contents").mkdir(parents=True)
        plist = {
            "CFBundleShortVersionString": "1.2.3",
            "CFBundleVersion": "45",
            "LSMinimumSystemVersion": "26.0",
            "SUPublicEDKey": "abc=",
        }
        with open(app / "Contents/Info.plist", "wb") as f:
            plistlib.dump(plist, f)
        self.assertEqual(
            app_bundle.info(app),
            {"APP_VERSION": "1.2.3", "APP_BUILD": "45",
             "APP_MIN_SYSTEM": "26.0", "SU_PUBLIC_KEY": "abc="},
        )
        del plist["SUPublicEDKey"]
        with open(app / "Contents/Info.plist", "wb") as f:
            plistlib.dump(plist, f)
        with self.assertRaises(ValueError):
            app_bundle.info(app)


if __name__ == "__main__":
    unittest.main()
