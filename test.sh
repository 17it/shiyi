#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

mkdir -p "$PWD/build/module-cache"
swiftc -module-cache-path "$PWD/build/module-cache" \
    Sources/Core/*.swift \
    Sources/System/*.swift \
    Tests/main.swift \
    -o "$PWD/build/test-clipboard" \
    -framework Carbon
"$PWD/build/test-clipboard"
