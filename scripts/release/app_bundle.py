"""Unpack the notarized app zip on Linux and read what the release needs."""
import os
import plistlib
import stat
import sys
import zipfile
from pathlib import Path

INFO_KEYS = {
    "APP_VERSION": "CFBundleShortVersionString",
    "APP_BUILD": "CFBundleVersion",
    "APP_MIN_SYSTEM": "LSMinimumSystemVersion",
    "SU_PUBLIC_KEY": "SUPublicEDKey",
}


def unpack(zip_path, dest) -> Path:
    dest = Path(dest).resolve()
    dest.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(zip_path) as zf:
        for entry in zf.infolist():
            name = entry.filename
            parts = [p for p in name.split("/") if p]
            if name.startswith("/") or ".." in parts:
                raise ValueError(f"unsafe path in zip: {name}")
            if parts and (parts[0] == "__MACOSX" or parts[-1].startswith("._")):
                continue
            if not parts:
                continue
            target = dest.joinpath(*parts)
            mode = entry.external_attr >> 16
            if entry.is_dir():
                target.mkdir(parents=True, exist_ok=True)
                continue
            target.parent.mkdir(parents=True, exist_ok=True)
            if stat.S_ISLNK(mode):
                link = zf.read(entry).decode()
                resolved = Path(os.path.normpath(target.parent / link))
                if os.path.isabs(link) or not resolved.is_relative_to(dest):
                    raise ValueError(f"unsafe symlink {name} -> {link}")
                os.symlink(link, target)
                continue
            target.write_bytes(zf.read(entry))
            # keep permission bits, and always readable by the owner
            target.chmod((mode & 0o777) | 0o600 if mode else 0o644)
    apps = []
    for root, dirs, _ in os.walk(dest):
        depth = len(Path(root).relative_to(dest).parts)
        for d in list(dirs):
            if d.endswith(".app"):
                apps.append(Path(root) / d)
                dirs.remove(d)  # don't look inside apps
        if depth >= 3:
            dirs.clear()
    if len(apps) != 1:
        raise ValueError(f"expected exactly one .app, found {len(apps)}")
    return apps[0]


def check_notarized(app) -> None:
    contents = Path(app) / "Contents"
    if not (contents / "_CodeSignature" / "CodeResources").is_file():
        raise ValueError("app has no code signature")
    ticket = contents / "CodeResources"
    if not ticket.is_file() or ticket.stat().st_size == 0:
        raise ValueError("app has no stapled notarization ticket")


def info(app) -> dict:
    with open(Path(app) / "Contents" / "Info.plist", "rb") as f:
        plist = plistlib.load(f)
    result = {}
    for key, plist_key in INFO_KEYS.items():
        if plist_key not in plist:
            raise ValueError(f"Info.plist is missing {plist_key}")
        result[key] = str(plist[plist_key])
    return result


def main(argv) -> int:
    if len(argv) != 3:
        print("usage: app_bundle.py <zip> <dest>", file=sys.stderr)
        return 2
    try:
        app = unpack(argv[1], argv[2])
        check_notarized(app)
        values = info(app)
    except (ValueError, OSError, zipfile.BadZipFile) as e:
        print(f"error: {e}", file=sys.stderr)
        return 1
    print(f"APP_PATH={app}")
    for key, value in values.items():
        print(f"{key}={value}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
