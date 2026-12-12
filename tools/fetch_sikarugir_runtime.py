#!/usr/bin/env python3
"""Stage a pinned Wine engine and selected supporting libraries locally."""
import hashlib
import argparse
import json
import pathlib
import shlex
import sys
import tarfile
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parents[1]
PACKAGES = [
    ("WS12WineSikarugir10.0_8.tar.xz", "https://github.com/Sikarugir-App/Engines/releases/download/v1.0/WS12WineSikarugir10.0_8.tar.xz",
     "2a6bcf2a3bf13cddf825599b6bc1e3659cbf71e1282c6d77141a92f6ac8d4c68"),
    # Upstream replaced Template-1.0.11 with 1.0.30 in the same release (1.0.11 now returns 404).
    # Keep in sync with RuntimePackage.sikarugirTemplate in Sources/SippyCore/RuntimeInstaller.swift.
    ("Template-1.0.30.tar.xz", "https://github.com/Sikarugir-App/Template/releases/download/v1.0/Template-1.0.30.tar.xz",
     "addfb59e7eebf19a8a5cd119f968c73c6ab81ef0b3f6b47d4ebc74383e920eca"),
]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dxmt", action="store_true", help="Experimentally stage DXMT in a separate adapter; actual renderer activation is unverified.")
    parser.add_argument("--qt-software", action="store_true", help="Use software rendering for Qt Quick and Qt WebEngine in a separate adapter.")
    args = parser.parse_args()
    if sys.version_info < (3, 12):
        raise SystemExit("Use Python 3.12 or newer for safe archive extraction.")
    local = ROOT / ".local"
    local.mkdir(exist_ok=True)
    # Verify both archives before extracting or changing any runtime files.
    for name, url, expected in PACKAGES:
        archive = local / name
        if not archive.exists():
            temporary = archive.with_suffix(".partial")
            urllib.request.urlretrieve(url, temporary)
            temporary.replace(archive)
        with archive.open("rb") as stream:
            actual = hashlib.file_digest(stream, "sha256").hexdigest()
        if actual != expected:
            raise SystemExit(f"Checksum mismatch for {name}; nothing was extracted.")
    runtime = local / "runtime/sikarugir-10.0_8"
    runtime.mkdir(parents=True, exist_ok=True)
    if not (runtime / "wswine.bundle/bin/wine").is_file():
        with tarfile.open(local / PACKAGES[0][0], "r:xz") as package:
            package.extractall(runtime, filter="data")
    frameworks = "Template-1.0.30.app/Contents/Frameworks/"
    drivers = "Template-1.0.30.app/Contents/Resources/vulkan/icd.d/"
    dependencies = runtime / "dependencies" / frameworks
    if not dependencies.exists():
        with tarfile.open(local / PACKAGES[1][0], "r:xz") as package:
            # Only immediate supporting dylibs (including the Vulkan loader and MoltenVK) and the
            # Vulkan driver manifests; no wrapper executable, GStreamer or D3DMetal.
            libraries = [member for member in package.getmembers()
                         if (member.name.startswith(frameworks)
                             and "/" not in member.name[len(frameworks):]
                             and member.name.endswith(".dylib"))
                         or (member.name.startswith(drivers)
                             and "/" not in member.name[len(drivers):]
                             and member.name.endswith(".json"))]
            package.extractall(runtime / "dependencies", members=libraries, filter="data")
    for name in ["libgnutls.30.dylib", "libinotify.0.dylib", "libvulkan.1.dylib", "libMVK.dylib"]:
        if not (dependencies / name).is_file():
            raise SystemExit(f"Missing required supporting library: {name}")
    # The template's Vulkan loader finds MoltenVK through this manifest (library_path is relative).
    vulkan_driver = runtime / "dependencies" / drivers / "MoltenVK_icd.json"
    if not vulkan_driver.is_file():
        raise SystemExit("Missing the MoltenVK Vulkan driver manifest.")
    shared_support = "Template-1.0.30.app/Contents/SharedSupport/"
    graphics = runtime / "dependencies" / shared_support / "renderer/dxmt"
    if args.dxmt and not (graphics / "LICENSE").is_file():
        with tarfile.open(local / PACKAGES[1][0], "r:xz") as package:
            members = [member for member in package.getmembers()
                       if member.name.startswith(shared_support + "renderer/dxmt/")]
            package.extractall(runtime / "dependencies", members=members, filter="data")
    if args.dxmt:
        for relative in ["wine/x86_64-windows/d3d11.dll", "wine/i386-windows/d3d11.dll", "wine/x86_64-unix/winemetal.so"]:
            if not (graphics / relative).is_file():
                raise SystemExit(f"Missing DXMT component: {relative}")
    profile = "launch" + ("-dxmt" if args.dxmt else "") + ("-qt-software" if args.qt_software else "")
    launch = runtime / profile
    launch.mkdir(exist_ok=True)
    for name in ["wine", "wineserver"]:
        target = runtime / "wswine.bundle/bin" / name
        libraries = str(dependencies)
        extra = "export VK_DRIVER_FILES=" + shlex.quote(str(vulkan_driver)) + "\n"
        if args.dxmt:
            libraries += ":" + str(runtime / "wswine.bundle/lib/wine/x86_64-unix") + ":" + str(graphics / "wine/x86_64-unix")
            extra += ("export WINEDLLPATH=" + shlex.quote(str(graphics / "wine") + ":" + str(runtime / "wswine.bundle/lib/wine"))
                     + '\nexport WINEDLLOVERRIDES="d3d11,dxgi,d3d10core=b"\n')
        if args.qt_software:
            extra += 'export QT_QUICK_BACKEND="software"\nexport QTWEBENGINE_CHROMIUM_FLAGS="--disable-gpu"\n'
        script = ("#!/bin/sh\nexport DYLD_FALLBACK_LIBRARY_PATH=" + shlex.quote(libraries)
                  + "\n" + extra + "exec " + shlex.quote(str(target)) + ' "$@"\n')
        temporary = launch / (name + ".next")
        temporary.write_text(script)
        temporary.chmod(0o700)
        temporary.replace(launch / name)
    provenance = [{"archive": name, "url": url, "sha256": digest} for name, url, digest in PACKAGES]
    (runtime / "PROVENANCE.json").write_text(json.dumps(provenance, indent=2) + "\n")
    print("Checksum-verified runtime files:", launch / "wine")
    if args.dxmt:
        print("DXMT files are staged; renderer activation remains unverified. See docs/APP_TESTS.md.")
    print("Select this Wine file in Runtime for new bottles. Existing bottles keep their engine.")


if __name__ == "__main__":
    main()
