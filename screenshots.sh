#!/bin/bash
# Remakes the pictures in docs/ using made-up readings.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build docs
swiftc -O -swift-version 5 -parse-as-library -target arm64-apple-macos14.0 \
  $(ls Sources/*.swift | grep -v App.swift) Tools/Screenshots.swift -o build/screenshots
build/screenshots docs
