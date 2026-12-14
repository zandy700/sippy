#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
project_root="$PWD"
export CLANG_MODULE_CACHE_PATH="$project_root/.local/ModuleCache"
mkdir -p .local/ModuleCache .local/build
# SIPPY_SCRATCH_PATH and SIPPY_APP_PATH let tools/package_dmg.sh build elsewhere without
# replacing the development app in .local/build.
scratch_path="${SIPPY_SCRATCH_PATH:-.build}"
# One universal binary, so the app runs on Apple Silicon and Intel Macs.
arch_flags=(--arch arm64 --arch x86_64)
swift build --disable-sandbox --configuration release "${arch_flags[@]}" --scratch-path "$scratch_path" -Xswiftc -module-cache-path -Xswiftc "$CLANG_MODULE_CACHE_PATH"
binary_dir="$(swift build --disable-sandbox --configuration release "${arch_flags[@]}" --scratch-path "$scratch_path" --show-bin-path)"
app_path="${SIPPY_APP_PATH:-$project_root/.local/build/Sippy.app}"
mkdir -p "$app_path/Contents/MacOS" "$app_path/Contents/Resources"
# Interface strings and the tutorial are per language. Bundle lookups prefer a top-level file over
# the .lproj copies, so no TUTORIAL.md is kept at the top level.
rm -rf "$app_path/Contents/Resources/TUTORIAL.md" "$app_path/Contents/Resources/"*.lproj "$app_path/Contents/Resources/tutorial-images"
for language in en zh-Hans; do
    mkdir -p "$app_path/Contents/Resources/$language.lproj"
    cp "Sources/Sippy/Localization/$language.lproj/Localizable.strings" "$app_path/Contents/Resources/$language.lproj/"
done
cp docs/TUTORIAL.md "$app_path/Contents/Resources/en.lproj/TUTORIAL.md"
cp docs/TUTORIAL.zh-Hans.md "$app_path/Contents/Resources/zh-Hans.lproj/TUTORIAL.md"
cp -R docs/tutorial-images "$app_path/Contents/Resources/tutorial-images"
# The icon is drawn by tools/make_icon.swift; run tools/make_icon.sh after changing it.
cp assets/Sippy.icns "$app_path/Contents/Resources/Sippy.icns"
# Windows program Sippy copies into bottles to start Epic games; built by tools/epic-parent/build.sh.
cp assets/EpicGamesLauncher.exe "$app_path/Contents/Resources/EpicGamesLauncher.exe"
cp assets/forza/d3d12-fh6.dll assets/forza/sippy-wine-hooks.dylib "$app_path/Contents/Resources/"
cp "$binary_dir/Sippy" "$app_path/Contents/MacOS/Sippy.next"
mv -f "$app_path/Contents/MacOS/Sippy.next" "$app_path/Contents/MacOS/Sippy"
python3 - "$app_path" "$project_root" <<'PY'
import plistlib,sys,pathlib
app,root=map(pathlib.Path,sys.argv[1:])
info={"CFBundleIdentifier":"org.sippy.desktop", "CFBundleName":"Sippy",
      "CFBundleExecutable":"Sippy", "CFBundleIconFile":"Sippy", "CFBundlePackageType":"APPL",
      "CFBundleShortVersionString":"0.5.0", "CFBundleVersion":"6",
      "LSMinimumSystemVersion":"13.0", "NSHighResolutionCapable":True,
      "NSPrincipalClass":"NSApplication",
      "CFBundleDevelopmentRegion":"en", "CFBundleLocalizations":["en","zh-Hans"],
      "CFBundleURLTypes":[{"CFBundleURLName":"org.sippy.play","CFBundleURLSchemes":["sippy"]}]}
if not __import__('os').environ.get('SIPPY_PORTABLE_BUILD'):
    info['OBWorkspaceDataRoot']=str(root/'.local/data')
    staged_runtime=root/'.local/runtime/sikarugir-10.0_8/launch/wine'
    info['OBDevelopmentRuntime']=str(staged_runtime if staged_runtime.is_file() else root/'.local/runtime/Wine Devel.app')
(app/'Contents/Info.plist').write_bytes(plistlib.dumps(info))
PY
# Copied files can carry extended attributes (such as com.apple.provenance) that codesign rejects.
xattr -cr "$app_path"
codesign --force --sign - "$app_path"
printf 'Built: %s\n' "$app_path"
