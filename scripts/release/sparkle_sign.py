"""Sign a DMG for Sparkle (Ed25519 over the file bytes) without Sparkle's tools."""
import argparse
import base64
import binascii
import os
import sys

from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey


def _raw_public(key: Ed25519PrivateKey) -> bytes:
    return key.public_key().public_bytes(
        serialization.Encoding.Raw, serialization.PublicFormat.Raw
    )


def private_key(encoded: str) -> Ed25519PrivateKey:
    try:
        raw = base64.b64decode("".join(encoded.split()), validate=True)
    except binascii.Error:
        raise ValueError("unsupported Sparkle private key format") from None
    if len(raw) not in (32, 64):
        raise ValueError("unsupported Sparkle private key format")
    key = Ed25519PrivateKey.from_private_bytes(raw[:32])
    if len(raw) == 64 and _raw_public(key) != raw[32:]:
        raise ValueError("Sparkle private key halves do not match")
    return key


def sign(path, private_key_b64: str, public_key_b64: str) -> tuple[str, int]:
    key = private_key(private_key_b64)
    if _raw_public(key) != base64.b64decode(public_key_b64):
        raise ValueError(
            "private key does not match SUPublicEDKey in the app"
        )
    with open(path, "rb") as f:
        data = f.read()
    return base64.b64encode(key.sign(data)).decode(), len(data)


def main(argv) -> int:
    p = argparse.ArgumentParser()
    p.add_argument("file")
    p.add_argument("--public-key", required=True)
    args = p.parse_args(argv[1:])
    secret = os.environ.get("SPARKLE_PRIVATE_KEY")
    if not secret:
        print("error: SPARKLE_PRIVATE_KEY is not set", file=sys.stderr)
        return 1
    try:
        sig, length = sign(args.file, secret, args.public_key)
    except (ValueError, OSError) as e:
        print(f"error: {e}", file=sys.stderr)
        return 1
    print(f"ED_SIGNATURE={sig}")
    print(f"DMG_LENGTH={length}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
