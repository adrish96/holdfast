#!/bin/sh
# Removes Holdfast and everything it stored. Refuses during a block.
# Run: sudo /usr/local/libexec/holdfast/uninstall.sh

# --- Paths. Tests change this block and nothing else.
ROOT=
NEED_UID=0
LAUNCHCTL=/bin/launchctl
AS_USER="/usr/bin/sudo -n -H -u"
USER_HOME=
WAIT=40
# --- End of paths.

export LC_ALL=C PATH=/usr/bin:/bin:/usr/sbin:/sbin
LIB=/usr/local/libexec/holdfast
DATA="/Library/Application Support/Holdfast"
PLIST=/Library/LaunchDaemons/local.holdfast.daemon.plist
LABEL=local.holdfast.daemon
# Holdfast's lines in the hosts file: the same pattern as in rescue.sh.
BLANK=$(printf ' \t\r')
OURS="^# (BEGIN|END) HOLDFAST[$BLANK]*\$|# holdfast[$BLANK]*\$"

fail() { echo "$1" >&2; exit 1; }
running() { "$LAUNCHCTL" print "system/$LABEL" >/dev/null 2>&1; }

refuse_during_block() {
  if [ ! -e "$ROOT$DATA/state.json" ] && ! /usr/bin/grep -aqE "$OURS" "$ROOT/private/etc/hosts"; then return; fi
  if [ "$1" = stopped ]; then "$LAUNCHCTL" bootstrap system "$ROOT$PLIST" >/dev/null 2>&1; fi
  end=$(/usr/bin/sed -n 's/.*"end":\([0-9]\{1,12\}\).*/\1/p' "$ROOT$DATA/current.json" 2>/dev/null)
  if [ -n "$end" ]; then until=" until $(/bin/date -r "$(((end + 59) / 60 * 60))" +%H:%M)"; else until=; fi
  fail "A block is running$until. Nothing was removed. If Holdfast is stuck, run: sudo /usr/local/libexec/holdfast/rescue.sh"
}

main() {
  [ "$(/usr/bin/id -u)" = "$NEED_UID" ] || fail "This needs your administrator password. Run: sudo /usr/local/libexec/holdfast/uninstall.sh"
  [ -f "$ROOT$LIB/installed.txt" ] || fail "Holdfast is not installed."
  refuse_during_block
  "$LAUNCHCTL" bootout "system/$LABEL" >/dev/null 2>&1
  tries=$WAIT
  while running && [ "$tries" -gt 0 ]; do /bin/sleep 0.25; tries=$((tries - 1)); done
  if running; then fail "Nothing was removed. The service did not stop. Restart the Mac, then run this again."; fi
  # A block may have started meanwhile.
  refuse_during_block stopped

  "$LAUNCHCTL" bootout "gui/$(/usr/bin/sed -n 's/^{"uid":\([0-9]\{1,9\}\),.*/\1/p' "$ROOT$LIB/trust.json")/local.holdfast.app" >/dev/null 2>&1

  # What the user's own programs stored. Deleted as that user, never as root: they could have put links there.
  user=$(/usr/bin/sed -n 's/^{"uid":\([0-9]\{1,9\}\),.*/\1/p' "$ROOT$LIB/trust.json")
  if [ -n "$user" ]; then
    home=${USER_HOME:-$(/usr/bin/id -P "$user" 2>/dev/null | /usr/bin/cut -d : -f 9)}
    if [ -n "$home" ]; then
      $AS_USER "#$user" /bin/rm -f "$home/Library/Application Support/Holdfast/status.json" "$home/Library/Application Support/Holdfast/counts.json" 2>/dev/null
      $AS_USER "#$user" /bin/rmdir "$home/Library/Application Support/Holdfast" 2>/dev/null
      $AS_USER "#$user" /usr/bin/defaults delete local.holdfast.app >/dev/null 2>&1
      $AS_USER "#$user" /bin/rm -f "$home/Library/Preferences/local.holdfast.app.plist" 2>/dev/null
    fi
  fi

  for name in list.json state.json current.json; do /bin/rm -f "$ROOT$DATA/$name" "$ROOT$DATA/$name.tmp"; done
  folders=$(/bin/cat "$ROOT$LIB/created.txt" 2>/dev/null)
  # Everything the installer put in place, by exact name. Only names that belong to Holdfast count.
  /bin/cat "$ROOT$LIB/installed.txt" | while IFS= read -r path; do
    case "$path" in
      *..*) ;;
      /usr/local/libexec/holdfast/* | /usr/local/bin/holdfast | /Library/LaunchDaemons/local.holdfast.daemon.plist | /Library/LaunchAgents/local.holdfast.app.plist | "$DATA/page/"* | "$DATA/Extension/"* | \
        /Library/Google/Chrome/NativeMessagingHosts/local.holdfast.bridge.json) /bin/rm -f "$ROOT$path" "$ROOT$path.holdfast-new" ;;
    esac
  done
  # Only the link that the installer made. Every administrator can write to /Applications, so nothing else there is touched.
  link="$ROOT/Applications/Holdfast.app"
  if [ -L "$link" ] && [ "$(/usr/bin/readlink "$link")" = "$LIB/Holdfast.app" ]; then /bin/rm -f "$link"; fi
  # Working folders of an install that was cut short.
  for folder in "$ROOT/usr/local/libexec/holdfast.new" "$ROOT/usr/local/libexec/holdfast.old"; do
    if [ -d "$folder" ] && [ ! -L "$folder" ]; then /bin/rm -rf "$folder"; fi
  done
  app="$ROOT$LIB/Holdfast.app"
  /bin/rmdir "$app/Contents/MacOS" "$app/Contents/_CodeSignature" "$app/Contents/Resources" "$app/Contents" "$app" 2>/dev/null
  /bin/rmdir "$ROOT$DATA/page" "$ROOT$DATA/Extension" "$ROOT$LIB" "$ROOT$DATA" 2>/dev/null
  # Folders that the installer made, deepest first. rmdir leaves any that hold something else.
  printf '%s\n' "$folders" | /usr/bin/sed '1!G;h;$!d' | while IFS= read -r folder; do
    case "$folder" in /usr/local | /usr/local/bin | /usr/local/libexec | /Library/LaunchAgents | /Library/Google | /Library/Google/Chrome | /Library/Google/Chrome/NativeMessagingHosts) /bin/rmdir "$ROOT$folder" 2>/dev/null ;; esac
  done
  if [ -e "$ROOT$LIB" ] || [ -e "$ROOT$DATA" ]; then fail "Holdfast is removed, but these folders hold other files, so they were kept: $(for f in "$LIB" "$DATA"; do [ -e "$ROOT$f" ] && printf '%s ' "$f"; done)"; fi
  echo "Holdfast is removed, and your hosts file has no Holdfast lines."
}

# On the last line, because this script deletes itself.
main "$@"; exit
