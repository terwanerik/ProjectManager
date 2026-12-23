import base64
import importlib.util
import tempfile
import unittest
from pathlib import Path

HAVE_CRYPTO = importlib.util.find_spec("cryptography") is not None
if HAVE_CRYPTO:
    import sparkle_sign

SEED = bytes.fromhex(
    "9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60")
PUB = bytes.fromhex(
    "d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a")
SIG = bytes.fromhex(
    "e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e06522490155"
    "5fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b")


def b64(b):
    return base64.b64encode(b).decode()


@unittest.skipUnless(HAVE_CRYPTO, "cryptography not installed")
class SparkleSignTests(unittest.TestCase):
    def setUp(self):
        d = tempfile.TemporaryDirectory()
        self.addCleanup(d.cleanup)
        self.empty = Path(d.name) / "empty"
        self.empty.write_bytes(b"")

    def test_seed(self):
        self.assertEqual(
            sparkle_sign.sign(self.empty, b64(SEED), b64(PUB)),
            (b64(SIG), 0))

    def test_seed_plus_public(self):
        self.assertEqual(
            sparkle_sign.sign(self.empty, b64(SEED + PUB), b64(PUB)),
            (b64(SIG), 0))

    def test_wrong_public_half(self):
        with self.assertRaises(ValueError):
            sparkle_sign.sign(self.empty, b64(SEED + SEED), b64(PUB))

    def test_mismatching_public_key(self):
        with self.assertRaises(ValueError):
            sparkle_sign.sign(self.empty, b64(SEED), b64(SEED))

    def test_bad_length(self):
        with self.assertRaises(ValueError):
            sparkle_sign.private_key(b64(b"x" * 40))


if __name__ == "__main__":
    unittest.main()
