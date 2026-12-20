#!/bin/bash
# Build a standalone local Mac relay without requiring a developer team.
set -eu
cd "$(dirname "$0")/.."
app="$PWD/Relay/build/PsstRelay.app"
mkdir -p "$app/Contents/MacOS"
swiftc -parse-as-library -module-cache-path "$TMPDIR/psstModules" \
  -target "$(uname -m)-apple-macos14" Relay/*.swift VoiceLink/*.swift \
  -o "$app/Contents/MacOS/PsstRelay"
sed -e 's/$(EXECUTABLE_NAME)/PsstRelay/g' \
    -e 's/$(PRODUCT_NAME)/PsstRelay/g' \
    -e 's/$(PRODUCT_BUNDLE_IDENTIFIER)/place.math.psst.relay/g' \
    -e 's/$(DEVELOPMENT_LANGUAGE)/en/g' Relay/Info.plist > "$app/Contents/Info.plist"
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
