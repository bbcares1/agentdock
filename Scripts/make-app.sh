#!/usr/bin/env bash
# Wraps the SwiftPM-built AgentDock executable in a minimal .app bundle so that
# macOS notifications (UNUserNotificationCenter) work: they need a bundle identifier.
#
# Usage:  Scripts/make-app.sh                # release build -> dist/AgentDock.app
#         BUNDLE_ID=com.you.agentdock Scripts/make-app.sh
#         CONFIG=debug Scripts/make-app.sh
set -euo pipefail

cd "$(dirname "$0")/.."

CONFIG="${CONFIG:-release}"
BUNDLE_ID="${BUNDLE_ID:-dev.local.agentdock}"
VERSION="${VERSION:-0.1.0}"
APP="dist/AgentDock.app"

echo "==> swift build -c $CONFIG"
swift build -c "$CONFIG" --product AgentDock
BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"

echo "==> assembling $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/AgentDock" "$APP/Contents/MacOS/AgentDock"

# SwiftPM resource bundles of dependencies (e.g. SwiftTerm_SwiftTerm.bundle).
shopt -s nullglob
for bundle in "$BIN_DIR"/*.bundle; do
  cp -R "$bundle" "$APP/Contents/Resources/"
done
shopt -u nullglob

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleExecutable</key><string>AgentDock</string>
  <key>CFBundleIdentifier</key><string>${BUNDLE_ID}</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundleName</key><string>AgentDock</string>
  <key>CFBundleDisplayName</key><string>AgentDock</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
</dict>
</plist>
PLIST

echo "==> ad-hoc signing"
codesign --force --deep --sign - "$APP"

echo "Done: $APP"
echo "Run it with:  open $APP"
