#!/bin/bash
# Builds Hardware Monitor and installs it in ~/Applications.
# Use --no-install to only build it, in build/.
set -euo pipefail
version="${VERSION:-1.0.0}"
cd "$(dirname "$0")"

app="build/Hardware Monitor.app"
rm -rf build
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" build/icon.iconset

swiftc -O -swift-version 5 -parse-as-library -target "arm64-apple-macos14.0" \
  Sources/*.swift -o "$app/Contents/MacOS/HardwareMonitor"
strip -S -x "$app/Contents/MacOS/HardwareMonitor"
cp LICENSE THIRD-PARTY-LICENSES.md "$app/Contents/Resources/"

swift icon.swift build/icon.png
for size in 16 32 128 256 512; do
  sips -z $size $size build/icon.png --out "build/icon.iconset/icon_${size}x${size}.png" >/dev/null
  sips -z $((size * 2)) $((size * 2)) build/icon.png --out "build/icon.iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns build/icon.iconset -o "$app/Contents/Resources/AppIcon.icns"

cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Hardware Monitor</string>
  <key>CFBundleIdentifier</key><string>io.github.purdueja.mac-hardware-monitor</string>
  <key>CFBundleExecutable</key><string>HardwareMonitor</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$version</string>
  <key>CFBundleVersion</key><string>$version</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST

# "runtime" stops other programs from injecting code into the app.
codesign --force --options runtime --sign - "$app"
[ "${1:-}" = "--no-install" ] && exit 0
mkdir -p ~/Applications
rsync -a --delete "$app/" ~/Applications/"Hardware Monitor.app/"
echo "Installed in ~/Applications"
