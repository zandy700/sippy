#!/bin/bash
# Builds a portable Sippy.app (data in ~/Library/Application Support/Sippy, no Wine bundled;
# the app downloads Wine itself) and packs it into dist/Sippy-<version>.dmg plus dist/Sippy.dmg.
# The development app in .local/build/Sippy.app is not touched. The result is ad-hoc signed,
# not notarized.
set -euo pipefail
cd "$(dirname "$0")/.."
project_root="$PWD"
work="$project_root/.local/package"
app="$work/Sippy.app"
dist="$project_root/dist"

rm -rf "$work"
mkdir -p "$work" "$dist"
SIPPY_PORTABLE_BUILD=1 SIPPY_APP_PATH="$app" SIPPY_SCRATCH_PATH=.local/build-package bash tools/build_app.sh

plist="$app/Contents/Info.plist"
for key in OBWorkspaceDataRoot OBDevelopmentRuntime; do
    if /usr/libexec/PlistBuddy -c "Print :$key" "$plist" >/dev/null 2>&1; then
        echo "error: portable Info.plist still contains $key" >&2; exit 1
    fi
done

# Release binaries keep debug-map entries naming this Mac's object files; drop them, then re-sign.
strip -S -x "$app/Contents/MacOS/Sippy" 2>/dev/null
xattr -cr "$app"
codesign --force --sign - "$app"

if grep -rIl "/Users/" "$app" >/dev/null 2>&1 || strings -a "$app/Contents/MacOS/Sippy" | grep -q "/Users/"; then
    echo "error: the portable app contains a /Users/ path:" >&2
    grep -rIl "/Users/" "$app" >&2 || true
    strings -a "$app/Contents/MacOS/Sippy" | grep "/Users/" | head -5 >&2 || true
    exit 1
fi
codesign --verify --deep --strict "$app"

version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$plist")"
staging="$work/dmg"
mkdir -p "$staging"
ditto "$app" "$staging/Sippy.app"
ln -s /Applications "$staging/Applications"

versioned="$dist/Sippy-$version.dmg"
rm -f "$versioned" "$dist/Sippy.dmg"
hdiutil create -quiet -volname Sippy -srcfolder "$staging" -fs HFS+ -format UDZO -imagekey zlib-level=9 -ov "$versioned"
codesign --force --sign - "$versioned"
hdiutil verify -quiet "$versioned"
cp "$versioned" "$dist/Sippy.dmg"
rm -rf "$staging"

for file in "$versioned" "$dist/Sippy.dmg"; do
    bytes="$(stat -f %z "$file")"
    printf '%s\n  size: %s bytes (%s MB)\n  sha256: %s\n' "$file" "$bytes" \
        "$(awk -v b="$bytes" 'BEGIN { printf "%.1f", b / 1000000 }')" "$(shasum -a 256 "$file" | cut -d' ' -f1)"
done
echo "Not notarized: first launch needs right-click > Open (or System Settings > Privacy & Security > Open Anyway)."
