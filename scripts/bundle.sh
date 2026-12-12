#!/bin/bash
# Builds a release binary and wraps it into dist/TopicScope.app (ad-hoc signed).
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="$(cat VERSION)"
APP="dist/TopicScope.app"

swift build -c release --product TopicScope
BINARY="$(swift build -c release --show-bin-path)/TopicScope"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BINARY" "$APP/Contents/MacOS/TopicScope"
strip -x "$APP/Contents/MacOS/TopicScope"
sed "s/__VERSION__/$VERSION/g" Resources/Info.plist > "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

codesign --force --sign - "$APP"
echo "Built $APP ($VERSION)"
