#!/bin/bash
# Redraws Sippy's icon from tools/make_icon.swift into assets/Sippy-1024.png and assets/Sippy.icns.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p assets
swift tools/make_icon.swift assets/Sippy-1024.png
iconset="$(mktemp -d)/Sippy.iconset"
mkdir -p "$iconset"
for s in 16 32 128 256 512; do
    sips -z "$s" "$s" assets/Sippy-1024.png --out "$iconset/icon_${s}x${s}.png" >/dev/null
    sips -z $((s * 2)) $((s * 2)) assets/Sippy-1024.png --out "$iconset/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$iconset" -o assets/Sippy.icns
rm -rf "$(dirname "$iconset")"
printf 'Built: assets/Sippy.icns\n'
