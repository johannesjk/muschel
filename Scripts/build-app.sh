#!/bin/zsh
# Builds build/Muschel.app. Signed ad hoc unless MUSCHEL_IDENTITY names a certificate:
# without one macOS asks for Bluetooth again after every new build.
set -euo pipefail
cd "${0:A:h}/.."
swift build -c release --product Muschel
app=build/Muschel.app
mkdir -p "$app/Contents/MacOS"
# Put beside it and then swapped in: writing over the file of a running app would crash it.
cp "$(swift build -c release --show-bin-path)/Muschel" "$app/Contents/Muschel.new"
mv -f "$app/Contents/Muschel.new" "$app/Contents/MacOS/Muschel"
cp Resources/Info.plist "$app/Contents/Info.plist"
codesign --force --sign "${MUSCHEL_IDENTITY:--}" --options runtime "$app"
echo "$PWD/$app"
