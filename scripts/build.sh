#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ $(uname -m) != arm64 ]]; then
    echo "Build on an Apple silicon Mac with the macOS 26 SDK." >&2
    exit 1
fi
app="build/Desk Mode.app"
bundle="$app/Contents"
mkdir -p "$bundle/MacOS" "$bundle/Resources" build/cache
cp Assets/Info.plist "$bundle/Info.plist"
cp Assets/Desk.icns "$bundle/Resources/Desk.icns"
controller="$bundle/Resources/dockcharge"
xcrun clang -arch arm64 -mmacosx-version-min=26.0 -O2 -Wall -Wextra -Werror \
    -framework CoreFoundation -framework IOKit Sources/Controller/charge.c -o "$controller"
codesign --force --sign - "$controller"
digest=$(shasum -a 256 "$controller" | cut -d ' ' -f1)
printf 'let controllerSHA256 = "%s"\n' "$digest" > build/ControllerIdentity.swift
xcrun swiftc -swift-version 5 -target arm64-apple-macosx26.0 -module-cache-path build/cache -O \
    Sources/*.swift build/ControllerIdentity.swift -o "$bundle/MacOS/DeskMode"
codesign --force --sign - "$app"
codesign --verify --strict --deep "$app"
echo "Built $app"
