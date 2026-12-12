#!/usr/bin/env python3
"""Fetch a pinned public Wine package locally. Does not change macOS security settings."""
import hashlib
import pathlib
import sys
import tarfile
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parents[1]
NAME = "wine-devel-11.17-osx64.tar.xz"
URL = f"https://github.com/Gcenx/macOS_Wine_builds/releases/download/11.17/{NAME}"
SHA256 = "c2b3a8274dbc594deaa64e40469b607cbc4aa8ef5656dec4c5f6f3dac0da770c"


def main():
    if sys.version_info < (3, 12):
        raise SystemExit("Use Python 3.12 or newer for safe archive extraction.")
    local = ROOT / ".local"
    local.mkdir(exist_ok=True)
    archive = local / NAME
    if not archive.exists():
        temporary = archive.with_suffix(".partial")
        print("Downloading Wine 11.17 from its upstream release…", flush=True)
        urllib.request.urlretrieve(URL, temporary)
        temporary.replace(archive)
    with archive.open("rb") as stream:
        digest = hashlib.file_digest(stream, "sha256").hexdigest()
    if digest != SHA256:
        raise SystemExit("Wine archive checksum does not match. Nothing was extracted.")
    runtime = local / "runtime"
    app = runtime / "Wine Devel.app"
    if app.exists():
        print(f"Runtime already present at {app}; archive checksum verified.")
        return
    runtime.mkdir(exist_ok=True)
    with tarfile.open(archive, "r:xz") as package:
        package.extractall(runtime, filter="data")
    print(f"Runtime extracted: {app}")


if __name__ == "__main__":
    main()
