#!/bin/zsh
# Runs the tests with the Command Line Tools, which keep the Testing framework outside the usual search path.
# No test touches Bluetooth.
set -e
cd "${0:A:h}/.."
developer=$(xcode-select -p)
frameworks=$developer/Library/Developer/Frameworks
flags=()
[[ -d $frameworks/Testing.framework ]] && flags=(-Xswiftc -F$frameworks -Xlinker -F$frameworks
    -Xlinker -rpath -Xlinker $frameworks -Xlinker -rpath -Xlinker $developer/Library/Developer/usr/lib)
swift test $flags "$@"
