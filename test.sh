#!/bin/bash
# Checks sensor and core handling for every M-series chip.
# Use --no-hardware to skip the checks that read this Mac's own sensors.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
swiftc -swift-version 5 -parse-as-library -target arm64-apple-macos14.0 Sources/Chips.swift Sources/Readers.swift Tests/ChipTests.swift -o build/tests
build/tests "$@"
