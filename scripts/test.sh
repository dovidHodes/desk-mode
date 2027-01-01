#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/cache
xcrun clang -Wall -Wextra -Werror Tests/ControllerTests.c -o build/controller-tests
build/controller-tests
xcrun clang -Wall -Wextra -Werror Tests/SessionTests.c -o build/session-tests
build/session-tests
echo 'let controllerSHA256 = "not-executed"' > build/TestIdentity.swift
xcrun swiftc -swift-version 5 -module-cache-path build/cache Sources/Helper.swift Sources/Modes.swift \
    build/TestIdentity.swift Tests/ModeTests.swift -o build/mode-tests
build/mode-tests
xcrun swiftc -swift-version 5 -module-cache-path build/cache Sources/Helper.swift Sources/Modes.swift \
    build/TestIdentity.swift Tests/InstallTests.swift -o build/install-tests
build/install-tests
xcrun swiftc -swift-version 5 -module-cache-path build/cache Sources/{Helper,Modes,ChargeSettings}.swift \
    build/TestIdentity.swift Tests/LimitTests.swift -o build/limit-tests
build/limit-tests
