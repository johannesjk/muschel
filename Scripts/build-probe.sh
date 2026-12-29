#!/bin/zsh
# Builds build/Buds-Test.app, the small connection test.
set -euo pipefail
cd "${0:A:h}/.."
swift build -c release --product BudsProbe
app=build/Buds-Test.app
mkdir -p "$app/Contents/MacOS"
cp "$(swift build -c release --show-bin-path)/BudsProbe" "$app/Contents/MacOS/BudsProbe"
cp Resources/Probe-Info.plist "$app/Contents/Info.plist"
codesign --force --sign - "$app"
