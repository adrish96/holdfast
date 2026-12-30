#!/bin/bash
# Checks that nothing in Holdfast uses the network: first the code and the built programs, then a real one-minute block.
# Run: make verify-privacy
# Usage: verify-privacy.sh <project folder> [scan]    "scan" leaves out the block.
set -u
cd "$1" || exit 2
problems=0
note() { echo "  $1"; }
problem() { echo "  PROBLEM: $1"; problems=$((problems + 1)); }

echo "1. Code"
folders=()
for folder in Sources Extension Resources scripts; do [ -d "$folder" ] && folders+=("$folder"); done
[ -d Sources ] || { echo "Could not check: there is no code here."; exit 2; }
words='URLSession|NSURLConnection|URLRequest|CFNetwork|import Network|NWConnection|NWListener|NWPathMonitor|CFSocket|CFStream|getaddrinfo|gethostby|(^|[^a-zA-Z_.])socket\(|(^|[^a-zA-Z_.])connect\(|(^|[^a-zA-Z_.])bind\(|(^|[^a-zA-Z_.])listen\(|sendto\(|WKWebView|XMLHttpRequest|(^|[^a-zA-Z])fetch\(|WebSocket|EventSource|sendBeacon|importScripts\(|WebTransport|RTCPeer|/usr/bin/curl|/usr/bin/nc |/usr/bin/ssh|wget'
found=$(grep -rnE "$words" "${folders[@]}" --include='*' --exclude=verify-privacy.sh || true)
if [ -n "$found" ]; then problem "words for using the network:"; echo "$found" | cut -c1-200; else note "No words for using the network."; fi

# Every web address in the code, with the reason it is there. None is opened by Holdfast.
allowed='^(http://www\.apple\.com/DTDs/PropertyList-1\.0\.dtd)$'
addresses=$(grep -rhoE "(https?|wss?|ftp)://[^\"' <>)\`]*" "${folders[@]}" --exclude=verify-privacy.sh | sort -u || true)
while IFS= read -r address; do
  [ -z "$address" ] && continue
  if [[ $address =~ $allowed ]]; then note "$address: names Apple's file format, never opened.";
  elif [[ $address == 'https://' ]]; then note "$address: put in front of a typed site name to read it, never opened.";
  elif [[ $address == 'https://${block.site}/' ]]; then note "$address: the link on the block page after a block, opened only if the user clicks it.";
  elif [[ $address == 'https://${domain}/' ]]; then note "$address: where a tab goes back to when its block has already ended.";
  else problem "unexplained web address $address"; fi
done <<<"$addresses"

echo "2. Built programs"
signed=.build/signed/release
count=0
for program in "$signed"/*; do
  [ -d "$program" ] && program=$program/Contents/MacOS/Holdfast
  [ -f "$program" ] || continue
  count=$((count + 1))
  calls=$(nm -u "$program" 2>/dev/null | grep -E '^ *_(socket|connect|bind|listen|sendto|sendmsg|getaddrinfo|gethostbyname.*|res_.*|nw_.*|CFSocket.*|CFStream.*|CFHTTP.*|CFURLConnection.*)$|NSURLSession|NSURLConnection|WKWebView' || true)
  libraries=$(otool -L "$program" | grep -E 'CFNetwork|/Network\.framework|WebKit|libcurl|libresolv' || true)
  if [ -n "$calls$libraries" ]; then problem "$(basename "$program") can use the network:"; echo "$calls$libraries"; else note "$(basename "$program"): no network functions."; fi
done
if [ "$count" -lt 2 ]; then echo "Could not check: the programs are not built. Run: make verify-privacy"; exit 2; fi

if [ "${2:-}" = scan ]; then
  if [ "$problems" -gt 0 ]; then echo "FAIL: $problems problem(s) in the scan."; exit 1; fi
  echo "PASS (scan only)"; exit 0
fi

echo "3. A real one-minute block, watched once a second"
work=$(mktemp -d /private/tmp/holdfast-privacy.XXXXXX)
name=local.holdfast.privacy.$$
domain=gui/$(id -u)
clean_up() {
  launchctl bootout "$domain/$name" 2>/dev/null
  [ -n "${control:-}" ] && kill "$control" 2>/dev/null
  case "$work" in /private/tmp/holdfast-privacy.*) rm -rf "$work" ;; esac
}
trap clean_up EXIT
sockets() { ${LSOF:-/usr/sbin/lsof} -nP -a -i -p "$1" 2>/dev/null; }

# First prove that this check would see a connection, with a program that listens on this Mac only.
/usr/bin/nc -l 127.0.0.1 0 </dev/null >/dev/null 2>&1 &
control=$!
sleep 0.5
if [ -z "$(sockets "$control")" ]; then echo "Could not check: this Mac does not let the check see open connections."; exit 2; fi
note "The check sees a program with an open socket."

mkdir "$work/data"
printf '127.0.0.1\tlocalhost\n' >"$work/hosts"
cp "$work/hosts" "$work/hosts.before"
cp .build/signed/debug/holdfastd .build/signed/debug/holdfast Resources/holdfastd.sb "$work/"
hash=$(codesign -dvvv "$work/holdfast" 2>&1 | sed -n 's/^CDHash=//p')
printf '{"uid":%s,"hashes":["%s"]}\n' "$(id -u)" "$hash" >"$work/trust.json"
sed -e "s#local.holdfast.daemon#$name#g; s#/usr/local/bin/holdfast#$work/holdfast#; s#/private/etc/hosts#$work/hosts#; s#/Library/Application Support/Holdfast#$work/data#; s#/usr/local/libexec/holdfast/#$work/#g" \
  -e "s#<key>RunAtLoad</key>#<key>EnvironmentVariables</key><dict><key>HOLDFAST_TEST_ROOT</key><string>$work</string><key>HOLDFAST_TEST_SERVICE</key><string>$name</string></dict><key>RunAtLoad</key>#" \
  Resources/local.holdfast.daemon.plist >"$work/job.plist"
launchctl bootstrap "$domain" "$work/job.plist" || { echo "Could not check: the test service did not start."; exit 2; }
export HOLDFAST_TEST_ROOT="$work" HOLDFAST_TEST_SERVICE="$name"
"$work/holdfast" start --for 1m >/dev/null || { echo "Could not check: the test block did not start."; exit 2; }
looks=0
while [ -f "$work/data/state.json" ] && [ "$looks" -lt 90 ]; do
  pid=$(launchctl print "$domain/$name" 2>/dev/null | sed -n 's/^.pid = //p')
  if [ -n "$pid" ]; then
    seen=$(sockets "$pid")
    [ -n "$seen" ] && problem "the service opened a connection: $seen"
    looks=$((looks + 1))
  fi
  sleep 1
done
if [ "$looks" -lt 40 ]; then echo "Could not check: the service was seen only $looks times."; exit 2; fi
cmp -s "$work/hosts" "$work/hosts.before" || problem "the test hosts file did not go back to how it was."
note "Looked $looks times. A connection shorter than a second could be missed, but the service's limits refuse all of them (test V11)."

if [ "$problems" -gt 0 ]; then echo "FAIL: $problems problem(s)."; exit 1; fi
echo "PASS"
