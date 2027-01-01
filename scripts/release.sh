#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/test.sh
./scripts/build.sh
cd build
version=$(plutil -extract CFBundleShortVersionString raw "Desk Mode.app/Contents/Info.plist")
archive="Desk-Mode-${version}-arm64.zip"
ditto -c -k --keepParent --norsrc --noextattr --noacl "Desk Mode.app" "$archive"
shasum -a 256 "$archive" > "$archive.sha256"
check=$(mktemp -d)
trap 'rm -rf "$check"' EXIT
ditto -x -k "$archive" "$check"
codesign --verify --deep --strict "$check/Desk Mode.app"
shasum -a 256 -c "$archive.sha256"
