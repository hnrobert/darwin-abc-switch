#!/bin/bash
# Build build/ABC Switch.app from main.swift.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
app="$here/build/ABC Switch.app"
bin="$app/Contents/MacOS/abc-switch"

rm -rf "$here/build"
mkdir -p "$app/Contents/MacOS"

cat > "$app/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleExecutable</key>
  <string>abc-switch</string>
  <key>CFBundleIdentifier</key>
  <string>com.hnrobert.abc-switch</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>ABC Switch</string>
  <key>CFBundleDisplayName</key>
  <string>ABC Switch</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>1.0</string>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>LSBackgroundOnly</key>
  <true/>
  <key>LSUIElement</key>
  <true/>
</dict>
</plist>
EOF

swiftc -O -swift-version 5 "$here/main.swift" -o "$bin"

# Ad-hoc only: an Apple Development identity made amfid reject the binary with
# "The signature on the file is invalid" and SIGKILL it on macOS 27.3.
# An ad-hoc signature is bound to the cdhash, so every rebuild needs a fresh
# Input Monitoring grant (see README.md).
codesign --force --sign - "$app"

echo "$app"
