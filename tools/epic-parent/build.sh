#!/bin/sh
# Rebuilds assets/EpicGamesLauncher.exe, the Epic launcher stand-in Sippy copies into bottles.
# Needs mingw-w64 (brew install mingw-w64). The built file is committed so app builds don't need it.
set -eu
cd "$(dirname "$0")/../.."
x86_64-w64-mingw32-gcc -O2 -s -municode -mwindows -Wall -Wextra \
  -o assets/EpicGamesLauncher.exe tools/epic-parent/EpicGamesLauncher.c
shasum -a 256 assets/EpicGamesLauncher.exe
