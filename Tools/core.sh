#!/bin/bash
# Source this from the project root.
set -euo pipefail
build="$PWD/.build"
mkdir -p "$build/cache"
target="arm64-apple-macosx14.0"
swift=(xcrun swiftc -module-cache-path "$build/cache" -sdk "$(xcrun --sdk macosx --show-sdk-path)" -target "$target" -parse-as-library)
core=CSVCore/Sources/CSVCore
if [[ ! -f "$build/CSVCore.o" || ! -f "$build/CSVCore.swiftmodule" || -n "$(find "$core" Tools/core.sh -newer "$build/CSVCore.o" -name '*.swift' -print -quit)" || Tools/core.sh -nt "$build/CSVCore.o" ]]; then
    "${swift[@]}" -swift-version 6 -O -whole-module-optimization -module-name CSVCore -D DIRECT_BUILD -enable-testing -emit-module -emit-module-path "$build/CSVCore.swiftmodule" -emit-object "$core"/*.swift -o "$build/CSVCore.o"
fi
