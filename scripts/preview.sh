#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p docs build/cache
echo 'let controllerSHA256 = "not-executed"' > build/PreviewIdentity.swift
# Link the actual controls and delegate, omitting the entry point that starts the service client.
sed '/^MainActor.assumeIsolated {$/,$d' Sources/main.swift > build/PreviewEntry.swift
xcrun swiftc -module-cache-path build/cache -swift-version 5 Sources/{Modes,Helper,ChargeSettings,PairSymbol,Glass,DisplayPair}.swift \
    build/{PreviewEntry,PreviewIdentity}.swift Tests/Preview.swift -o build/preview
build/preview
