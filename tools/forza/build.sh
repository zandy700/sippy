#!/bin/bash
# Builds the two Forza Horizon 6 files Sippy ships, from the sources in this folder:
#   assets/forza/sippy-wine-hooks.dylib  MacGameFix's engine fixes (mgf-engine) with Sippy's
#                                        stand-in for NotProton's plugin host (host.c), x86_64
#   assets/forza/d3d12-fh6.dll           MacGameFix's FH6 D3D12 proxy, with Sippy's way into a
#                                        Proton ntdll.dll for its exception chain
# Everything here is GPL-3.0-or-later (macgamefix/LICENSE); see README.md.
# Needs Xcode's clang and a mingw-w64 C compiler (brew install mingw-w64).
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../.." && pwd)"
src="$here/macgamefix/fixes"
engine="$src/engine"
out="$root/assets/forza"
mkdir -p "$out"

/usr/bin/clang -arch x86_64 -mmacosx-version-min=14.0 -std=c17 -O2 -dynamiclib -fvisibility=hidden \
  -Wall -Wno-unused-function -install_name @rpath/sippy-wine-hooks.dylib \
  -o "$out/sippy-wine-hooks.dylib" "$here/host.c" "$engine/mgf-engine.c" \
  "$engine/low-allocations/mgf-low-allocations.c" "$engine/package-family/mgf-package-family.c" \
  "$engine/timer-overflow/mgf-timer-overflow.c" "$engine/dualstack-ipv4/mgf-dualstack-ipv4.c" \
  "$engine/rosetta-cpu/mgf-rosetta-cpu.c" "$engine/direct-syscall/mgf-direct-syscall.c" \
  "$engine/once-reentry/mgf-once-reentry.c" "$engine/enumerator-name/mgf-enumerator-name.c" \
  "$engine/mgf-signals.c" -DMGF_ENGINE "$src/d3dmetal-hookable/mgf-d3dmetal-hookable.c"
codesign --force --sign - "$out/sippy-wine-hooks.dylib" >/dev/null

cc="${MINGW_CC:-x86_64-w64-mingw32-gcc}"
"$cc" -shared -O2 -Wall -Wno-misleading-indentation -Wno-unused-function -static-libgcc -DMGF_FH6_PROFILE=1 -I"$here" \
  -o "$out/d3d12-fh6.dll" "$src/fh6-d3d12/d3d12.c" "$src/fh6-d3d12/dxil_shadingrate.c" "$src/fh6-d3d12/inspect.c" \
  "$engine/rosetta-interp/mgf-x64-interp.c" "$src/fh6-d3d12/d3d12.def" -lntdll

shasum -a 256 "$out/sippy-wine-hooks.dylib" "$out/d3d12-fh6.dll"
