#!/bin/bash
set -eu
cd "$(dirname "$0")"
app="$PWD/build/Psst Check.app"
mkdir -p "$app/Contents/MacOS"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Psst Check</string>
<key>CFBundleExecutable</key><string>PsstCheck</string>
<key>CFBundleIdentifier</key><string>place.math.psst.check</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSCalendarsFullAccessUsageDescription</key><string>Count timed events and detect overlaps locally in the next 14 days. This test never edits your calendar.</string>
</dict></plist>
PLIST
swiftc -module-cache-path "$PWD/build/modules" -parse-as-library -target "$(uname -m)-apple-macos14" LocalProbe.swift -o "$app/Contents/MacOS/PsstCheck"
codesign --force --sign - "$app"
codesign --verify "$app"
