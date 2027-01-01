#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p docs build/cache
echo 'let controllerSHA256 = "not-executed"' > build/PreviewIdentity.swift
xcrun swiftc -module-cache-path build/cache -swift-version 5 Sources/{Modes,Helper,ChargeSettings}.swift \
    build/PreviewIdentity.swift Tests/Preview.swift -o build/preview
build/preview
