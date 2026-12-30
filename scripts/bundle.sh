#!/bin/sh
# Puts the menu bar app together without Xcode and signs it as a whole.
# Usage: bundle.sh <built program> <Holdfast.app to make>
set -eu
program=$1
app=$2
/bin/mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
/usr/bin/install -m 644 Resources/App-Info.plist "$app/Contents/Info.plist"
/usr/bin/install -m 755 "$program" "$app/Contents/MacOS/Holdfast"
/usr/bin/install -m 644 Resources/Holdfast.icns "$app/Contents/Resources/Holdfast.icns"
# The whole folder, not only the program, so that Info.plist and the icon are protected too. Never --preserve-metadata (see sign.sh).
/usr/bin/codesign --force --sign - --options runtime --identifier local.holdfast.app "$app" 2>/dev/null
