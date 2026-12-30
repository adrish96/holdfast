#!/bin/sh
# Lays out everything to install in build/stage, exactly as it will be on the Mac, and lists it in build/stage.txt:
# SHA-256, mode, kind and path of each file, in the order they are put in place. Runs as the user, before the password.
# Usage: stage.sh <signed programs folder> <stage folder>
set -eu
signed=$1
stage=$2
list=$stage.txt

/bin/mkdir -p "$stage"
: >"$list"
add() { # <mode> <kind> <source> <path on the Mac>
  /bin/mkdir -p "$stage$(/usr/bin/dirname "$4")"
  /bin/cp -X "$3" "$stage$4"
  /bin/chmod "$1" "$stage$4"
  printf '%s %s %s %s\n' "$(/sbin/sha256sum "$stage$4" | /usr/bin/cut -d ' ' -f 1)" "$1" "$2" "$4" >>"$list"
}

lib=/usr/local/libexec/holdfast
# The way out comes first, so that no moment is without it.
add 755 script scripts/rescue.sh $lib/rescue.sh
add 755 script scripts/uninstall.sh $lib/uninstall.sh
add 644 file Resources/holdfastd.sb $lib/holdfastd.sb
add 755 service "$signed/holdfastd" $lib/holdfastd
add 755 caller "$signed/holdfast" /usr/local/bin/holdfast
add 755 program "$signed/holdfast-bridge" $lib/holdfast-bridge
support="/Library/Application Support/Holdfast"
for name in blocked.html blocked.css blocked.js; do add 644 file "Extension/page/$name" "$support/page/$name"; done
for name in hop.html core.js "$(/usr/bin/basename Extension/worker-*.js)" popup.html popup.css popup.js icon-16.png icon-32.png icon-48.png icon-128.png manifest.json; do add 644 file "Extension/$name" "$support/Extension/$name"; done
add 644 file Resources/local.holdfast.bridge.json /Library/Google/Chrome/NativeMessagingHosts/local.holdfast.bridge.json
# The app lives where only an administrator can write. /Applications gets a link to it, made by the installer.
app=$lib/Holdfast.app/Contents
add 644 app "$signed/Holdfast.app/Contents/Info.plist" $app/Info.plist
add 644 app "$signed/Holdfast.app/Contents/Resources/Holdfast.icns" $app/Resources/Holdfast.icns
add 644 app "$signed/Holdfast.app/Contents/_CodeSignature/CodeResources" $app/_CodeSignature/CodeResources
add 755 app "$signed/Holdfast.app/Contents/MacOS/Holdfast" $app/MacOS/Holdfast
add 644 file Resources/local.holdfast.app.plist /Library/LaunchAgents/local.holdfast.app.plist
add 644 file Resources/local.holdfast.daemon.plist /Library/LaunchDaemons/local.holdfast.daemon.plist
echo "$list"
