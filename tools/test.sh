#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export CLANG_MODULE_CACHE_PATH="$PWD/.local/ModuleCache"
mkdir -p "$CLANG_MODULE_CACHE_PATH"
swift run --disable-sandbox --scratch-path .build -Xswiftc -module-cache-path -Xswiftc "$CLANG_MODULE_CACHE_PATH" CoreChecks
