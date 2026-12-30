#!/bin/sh
# Ends a Holdfast block and cleans the hosts file, even if the rest of Holdfast is broken or gone.
# Run: sudo /usr/local/libexec/holdfast/rescue.sh
# It uses only tools that come with macOS and reads no Holdfast file to decide what to do.

# --- Paths. Tests change this block and nothing else.
HOSTS=/private/etc/hosts
DATA="/Library/Application Support/Holdfast"
LABEL=local.holdfast.daemon
PLIST=/Library/LaunchDaemons/local.holdfast.daemon.plist
LAUNCHCTL=/bin/launchctl
KILLALL=/usr/bin/killall
AWK=/usr/bin/awk
SED=/usr/bin/sed
WAIT=20
NEED_UID=0
# --- End of paths.

export LC_ALL=C
umask 077
trap '' INT TERM HUP

if [ "$(/usr/bin/id -u)" != "$NEED_UID" ]; then
  echo "This needs your administrator password. Run: sudo /usr/local/libexec/holdfast/rescue.sh" >&2
  exit 1
fi

TMP="$HOSTS.holdfast-tmp"
result=0

# 1. Stop the service first, or it would put the lines back.
running() { "$LAUNCHCTL" print "system/$LABEL" >/dev/null 2>&1; }
wait_until_stopped() {
  tries=$((WAIT * 2))
  while running && [ "$tries" -gt 0 ]; do /bin/sleep 0.5; tries=$((tries - 1)); done
  ! running
}
"$LAUNCHCTL" bootout "system/$LABEL" >/dev/null 2>&1
stopped=yes
if ! wait_until_stopped; then
  "$LAUNCHCTL" kill SIGKILL "system/$LABEL" >/dev/null 2>&1
  /bin/sleep 1
  running && stopped=no
fi

# 2. Clean the hosts file. Holdfast's lines are: everything between the two markers, stray markers,
#    and lines that end in "# holdfast". The same rules are in Sources/HoldfastCore/HostsFile.swift.
BLANK=$(printf ' \t\r')
OURS="^# (BEGIN|END) HOLDFAST[$BLANK]*\$|# holdfast[$BLANK]*\$"

# The file without NUL bytes, which some tools take for the end of a line. Only for looking, never for writing.
view() { /usr/bin/tr '\000' '\001' <"$1"; }
has_ours() { view "$1" | /usr/bin/grep -aqE "$OURS"; }
count_lines() { view "$1" | "$AWK" 'END { print NR }'; }

# Prints which line numbers to delete, as commands for sed.
find_lines() {
  view "$HOSTS" | "$AWK" '
    function mark(n) { if (last && n == last + 1) { last = n; return } flush_range(); first = last = n }
    function flush_range() { if (last) print first "," last "d" }
    function keep_pending(i) { for (i = 1; i <= count; i++) if (tagged[i]) mark(pending[i]); count = 0 }
    { line = $0; sub(/[ \t\r]+$/, "", line) }
    line == "# BEGIN HOLDFAST" { keep_pending(); mark(NR); inside = 1; next }
    line == "# END HOLDFAST" { for (i = 1; i <= count; i++) mark(pending[i]); count = 0; mark(NR); inside = 0; next }
    inside { pending[++count] = NR; tagged[count] = (line ~ /# holdfast$/); next }
    line ~ /# holdfast$/ { mark(NR) }
    END { keep_pending(); flush_range() }'
}

# Where each of Holdfast's lines starts, in bytes, leaving out empty lines and lines that are already comments.
line_starts() {
  { printf '%s\n' "$(find_lines)" | /usr/bin/tr ',' ' ' | /usr/bin/tr -d d; echo "."; view "$HOSTS"; } | "$AWK" '
    !file && $0 == "." { file = 1; next }
    !file { if (NF == 2) { count++; from[count] = $1; to[count] = $2 }; next }
    { n++; while (at < count && to[at + 1] < n) at++
      if (at < count && from[at + 1] <= n && length($0) > 0 && $0 !~ /^[#\r]/) print bytes + 0
      bytes += length($0) + 1 }'
}

# Sets $hosts to: clean, cleaned, off, odd or failed.
clean_hosts() {
  hosts=odd
  if [ -L "$HOSTS" ] || [ ! -f "$HOSTS" ] || [ ! -r "$HOSTS" ]; then return; fi
  hosts=clean
  has_ours "$HOSTS" || return
  hosts=failed
  commands=$(find_lines)
  deleted=$(printf '%s\n' "$commands" | "$AWK" -F '[,d]' 'NF > 1 { n += $2 - $1 + 1 } END { print n + 0 }')
  before=$(count_lines "$HOSTS")
  flags=$(/usr/bin/stat -f %Sf "$HOSTS")
  /usr/bin/chflags nouchg,noschg "$HOSTS"
  /bin/rm -rf "$TMP"
  if /bin/cp -p "$HOSTS" "$TMP" 2>/dev/null && printf '%s\n' "$commands" | "$SED" -f /dev/stdin "$HOSTS" >"$TMP" 2>/dev/null; then
    after=$(count_lines "$TMP")
    # Check the result itself: none of Holdfast's lines left, and exactly the rest still there.
    if ! has_ours "$TMP" && [ -n "$before" ] && [ "$after" = "$((before - deleted))" ]; then
      /bin/mv -f "$TMP" "$HOSTS" && hosts=cleaned
    fi
  fi
  /bin/rm -rf "$TMP"
  # A full disk has no room for a copy. Then turn each line into a comment by changing its first byte. The file keeps its size,
  # and nobody else's line is written. The tags stay, so the lines can be taken out once there is room.
  if [ "$hosts" = failed ] && [ -n "$commands" ]; then
    hosts=off
    for place in $(line_starts); do
      printf '#' | /bin/dd of="$HOSTS" bs=1 seek="$place" count=1 conv=notrunc 2>/dev/null || hosts=failed
    done
    [ -z "$(line_starts)" ] || hosts=failed
  fi
  case "$flags" in *uchg*) /usr/bin/chflags uchg "$HOSTS" ;; esac
  case "$flags" in *schg*) /usr/bin/chflags schg "$HOSTS" ;; esac
}
clean_hosts

# 3. Delete the record of the block. The site list stays.
/bin/rm -rf "$TMP" "$DATA/state.json" "$DATA/state.json.tmp" "$DATA/current.json" "$DATA/current.json.tmp"

# 4. Make macOS forget the old answers, then let the service wait for the next block.
"$KILLALL" -HUP mDNSResponder >/dev/null 2>&1
if [ -f "$PLIST" ]; then "$LAUNCHCTL" bootstrap system "$PLIST" >/dev/null 2>&1; fi

# 5. Say what happened.
case "$hosts" in
  cleaned) echo "The block has ended and your hosts file is clean. Your site list is kept. Reload any page that still does not open." ;;
  clean) echo "No Holdfast lines were found in your hosts file. Nothing is blocked by Holdfast." ;;
  off) echo "The block has ended and sites open again. Holdfast's lines are still in the hosts file, switched off, because there was no room to take them out. Free some disk space, then run this again." >&2; result=1 ;;
  odd) echo "The block has been stopped, but /etc/hosts is not an ordinary file, so it was left alone. Check what it points to, then run this again." >&2; result=1 ;;
  *) echo "The hosts file could not be changed, so sites may still be blocked. Restart the Mac, then run this again." >&2; result=1 ;;
esac
if [ "$stopped" = no ]; then
  echo "The service did not stop, so blocking may come back. Restart the Mac, then run this again." >&2
  result=1
fi
if [ "$hosts" != odd ]; then
  STOPS='^(0\.0\.0\.0|127\.0\.0\.1|::1?)[[:space:]]'
  USUAL='^[^[:space:]]+[[:space:]]+(localhost|broadcasthost)[[:space:]]*$'
  left=$(view "$HOSTS" | /usr/bin/grep -aE "$STOPS" | /usr/bin/grep -avE "$USUAL|$OURS" | /usr/bin/tr -cd '[:print:]\n')
  if [ -n "$left" ]; then
    echo "These lines are still in your hosts file and stop sites from opening. Holdfast left them because they look like yours:"
    printf '%s\n' "$left" | /usr/bin/head -n 20
    total=$(printf '%s\n' "$left" | /usr/bin/grep -c '')
    if [ "$total" -gt 20 ]; then echo "and $((total - 20)) more"; fi
  fi
fi
exit "$result"
