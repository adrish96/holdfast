#!/bin/sh
# Installs or updates Holdfast. Do not run this yourself: "make install" builds everything first, then runs it with sudo.
# Usage: install.sh <stage folder> <SHA-256 of its list>

# --- Paths. Tests change this block and nothing else.
ROOT=
OWNER=0:0
NEED_UID=0
LAUNCHCTL=/bin/launchctl
AFTER=/usr/bin/true
WAIT=40
# --- End of paths.

export LC_ALL=C PATH=/usr/bin:/bin:/usr/sbin:/sbin
umask 022

LIB=/usr/local/libexec/holdfast
DATA="/Library/Application Support/Holdfast"
PLIST=/Library/LaunchDaemons/local.holdfast.daemon.plist
LABEL=local.holdfast.daemon
# Holdfast's lines in the hosts file: the same pattern as in rescue.sh.
BLANK=$(printf ' \t\r')
OURS="^# (BEGIN|END) HOLDFAST[$BLANK]*\$|# holdfast[$BLANK]*\$"
APP=$LIB/Holdfast.app
LINK=/Applications/Holdfast.app
APP_FOLDERS="$APP $APP/Contents $APP/Contents/MacOS $APP/Contents/_CodeSignature $APP/Contents/Resources"
AGENT=/Library/LaunchAgents/local.holdfast.app.plist
SUPPORT="/Library/Application Support"
# Folders to look at, in this order. The ones with a space in their name are handled next to this list.
FOLDERS="/usr/local /usr/local/bin /usr/local/libexec $LIB $APP_FOLDERS /Library/LaunchDaemons /Library/LaunchAgents /Library/Google /Library/Google/Chrome /Library/Google/Chrome/NativeMessagingHosts"
NEW="$ROOT$LIB.new"
LOCK="$ROOT/private/var/run/holdfast-install"
OLD="$ROOT$LIB.old"
changed=no

fail() { echo "$1" >&2; exit 1; }
# Tests use this to stop the installer anywhere. In the shipped script it does nothing.
step() { "$AFTER" "$1" || fail "Nothing was installed. The step that failed: $1."; }

# A folder that only an administrator can change: real, owned by root, not writable by others, no access list that allows anything.
check_folder() {
  if [ -L "$ROOT$1" ] || [ ! -d "$ROOT$1" ]; then fail "Nothing was installed. $1 is not an ordinary folder."; fi
  [ "$(/usr/bin/stat -f %u "$ROOT$1")" = "${OWNER%%:*}" ] || fail "Nothing was installed. $1 does not belong to the system, so other programs could change Holdfast there."
  case "$(/usr/bin/stat -f %Sp "$ROOT$1")" in
    ?????w* | ????????w*) fail "Nothing was installed. Other users can change $1." ;;
  esac
  if /bin/ls -lde "$ROOT$1" | /usr/bin/grep -qE '^ [0-9]+: .* allow '; then fail "Nothing was installed. An access rule lets others change $1."; fi
}
# Makes a missing folder and remembers it, so uninstalling removes only folders that Holdfast made.
make_folder() {
  if [ ! -e "$ROOT$1" ] && [ ! -L "$ROOT$1" ]; then
    /bin/mkdir -m 755 "$ROOT$1" && /usr/sbin/chown "$OWNER" "$ROOT$1" || fail "Nothing was installed. $1 could not be made."
    made="$made$1
"
  fi
  check_folder "$1"
}

running() { "$LAUNCHCTL" print "system/$LABEL" >/dev/null 2>&1; }
stop_service() {
  "$LAUNCHCTL" bootout "system/$LABEL" >/dev/null 2>&1
  tries=$WAIT
  while running && [ "$tries" -gt 0 ]; do /bin/sleep 0.25; tries=$((tries - 1)); done
  ! running
}
start_service() { "$LAUNCHCTL" bootstrap system "$ROOT$PLIST" >/dev/null 2>&1; running; }
# During a block the service is never stopped first. launchd stops and starts it in one request, so there is no moment in which
# a killed installer would leave the block with nothing to end it.
restart_service() {
  "$LAUNCHCTL" kickstart -k "system/$LABEL" >/dev/null 2>&1 || return 1
  tries=$WAIT
  while [ "$tries" -gt 0 ]; do
    "$LAUNCHCTL" print "system/$LABEL" 2>/dev/null | /usr/bin/grep -q 'state = running' && return 0
    /bin/sleep 0.25; tries=$((tries - 1))
  done
  return 1
}
block_is_whole() { [ -e "$ROOT$DATA/state.json" ] && [ -e "$ROOT$DATA/current.json" ] && /usr/bin/grep -aq '^# BEGIN HOLDFAST' "$ROOT/private/etc/hosts"; }
end_time() {
  end=$(/usr/bin/sed -n 's/.*"end":\([0-9]\{1,12\}\).*/\1/p' "$ROOT$DATA/current.json" 2>/dev/null)
  [ -n "$end" ] && /bin/date -r "$(((end + 59) / 60 * 60))" +%H:%M
}

# The menu bar app. It is stopped and started only through its own login job.
stop_app() { "$LAUNCHCTL" bootout "gui/$user/local.holdfast.app" >/dev/null 2>&1; }
start_app() { [ -f "$ROOT$AGENT" ] && "$LAUNCHCTL" bootstrap "gui/$user" "$ROOT$AGENT" >/dev/null 2>&1; }

# A link in /Applications, so the app is easy to find. Every administrator can write there, so nothing in that folder is ever
# trusted, written into or deleted, except this one link when it is exactly ours.
is_our_link() { [ -L "$ROOT$LINK" ] && [ "$(/usr/bin/readlink "$ROOT$LINK")" = "$APP" ]; }
make_link() { if [ ! -e "$ROOT$LINK" ] && [ ! -L "$ROOT$LINK" ] && [ -d "$ROOT/Applications" ]; then /bin/ln -sh "$APP" "$ROOT$LINK" 2>/dev/null; fi; }

# Refuses when a block cannot be updated safely. With a healthy one it goes on, and notes that a block is running.
look_for_block() {
  in_block=no
  if block_is_whole && running; then
    # A restart does not read a changed launchd file, so such an update has to wait.
    if ! /usr/bin/cmp -s "$stage$PLIST" "$ROOT$PLIST"; then fail "This update has to wait until the block ends at $(end_time). Nothing was installed."; fi
    # The block belongs to whoever installed Holdfast. Someone else's install would take their emergency exit away.
    /usr/bin/grep -q "^{\"uid\":$user," "$ROOT$LIB/trust.json" || fail "A block is running for another account until $(end_time). Nothing was installed. Run make install again after it ends."
    in_block=yes
    return
  fi
  refuse_during_block
}
refuse_during_block() {
  if [ ! -e "$ROOT$DATA/state.json" ] && ! /usr/bin/grep -aqE "$OURS" "$ROOT/private/etc/hosts"; then return; fi
  [ "$service_stopped" = yes ] && start_service
  until=$(end_time)
  [ -n "$until" ] && fail "A block is running until $until. Nothing was installed. Run make install again after it ends."
  [ -f "$ROOT$LIB/rescue.sh" ] || fail "A block has not been cleaned up yet. Nothing was installed. In the Holdfast folder, run: sudo /bin/sh scripts/rescue.sh"
  fail "A block has not been cleaned up yet. Nothing was installed. Run: sudo /usr/local/libexec/holdfast/rescue.sh"
}

# Puts one file in place in one step. Never writes into an installed program: macOS would refuse to run it afterwards.
place() { # <from> <path on the Mac> <mode>
  /bin/cp -X "$1" "$ROOT$2.holdfast-new" && /usr/sbin/chown "$OWNER" "$ROOT$2.holdfast-new" && /bin/chmod "$3" "$ROOT$2.holdfast-new" &&
    /bin/mv -f "$ROOT$2.holdfast-new" "$ROOT$2"
}

# Puts the version in OLD back. Moves the files, because a full disk has no room for copies. Files that OLD did not have are
# removed, except the rescue script. Fails if any file could not be put back.
# It may be cut short and started again. So everything is removed before anything is moved: a file that was already moved out of OLD
# would otherwise look like one that OLD never had. Giving the list its other name says that the removing is done, and needs no room.
put_back() {
  bad=0
  if [ ! -f "$OLD/to-move" ]; then
    while IFS=' ' read -r _ mode path; do
      /bin/rm -f "$ROOT$path.holdfast-new"
      if [ ! -f "$OLD/files$path" ] && [ "$path" != "$LIB/rescue.sh" ]; then /bin/rm -f "$ROOT$path" || bad=1; fi
    done <"$OLD/new-files"
    # Also after a file that could not be removed: having the old version back matters more.
    /bin/mv -f "$OLD/new-files" "$OLD/to-move" || return 1
  fi
  while IFS=' ' read -r _ mode path; do
    if [ -f "$OLD/files$path" ]; then /bin/mv -f "$OLD/files$path" "$ROOT$path" || bad=1; fi
  done <"$OLD/to-move"
  return $bad
}
undo() {
  result=$?
  trap - EXIT
  trap '' INT TERM HUP
  # The new service may already be running. It must not outlive its files.
  if [ "$changed" = yes ]; then
    if [ "$in_block" = no ]; then stop_service; fi
    stop_app
    if put_back; then /bin/sync; else kept=yes; echo "Part of the old version could not be put back. Free some disk space, then run make install again." >&2; fi
    # A first install that failed leaves nothing, not even the rescue script: no block can be running.
    if [ "$kept" = no ] && [ ! -f "$ROOT$LIB/installed.txt" ]; then /bin/rm -f "$ROOT$LIB/rescue.sh"; fi
  fi
  if [ "$service_stopped" = yes ] && [ -f "$ROOT$PLIST" ]; then start_service; start_app; fi
  if [ "$changed" = yes ] && [ "$in_block" = yes ]; then
    restart_service
    start_app
    echo "The update did not finish. The block continues until $(end_time). Run make install again." >&2
  fi
  clear_folder "$NEW"
  if [ "$kept" = no ]; then clear_folder "$OLD"; fi
  /bin/rm -rf "$LOCK"
  if [ "$result" != 0 ] && [ ! -f "$ROOT$APP/Contents/Info.plist" ] && is_our_link; then /bin/rm -f "$ROOT$LINK"; fi
  # Folders that a failed run made, deepest first. rmdir leaves any that hold something.
  if [ "$result" != 0 ] && [ -n "$made" ]; then
    printf '%s' "$made" | /usr/bin/sed '1!G;h;$!d' | while IFS= read -r folder; do [ -n "$folder" ] && /bin/rmdir "$ROOT$folder" 2>/dev/null; done
  fi
  exit "$result"
}
# Only ever one of the two working folders, by its fixed name.
clear_folder() {
  case "$1" in
    # The mark goes first, so that a kill midway cannot leave a mark without the files.
    "$ROOT/usr/local/libexec/holdfast.new" | "$ROOT/usr/local/libexec/holdfast.old") if [ -d "$1" ] && [ ! -L "$1" ]; then /bin/rm -f "$1/complete"; /bin/rm -rf "$1"; fi ;;
  esac
}

main() {
  stage=$1
  wanted=$2
  made=
  service_stopped=no
  kept=no
  in_block=no
  [ "$(/usr/bin/id -u)" = "$NEED_UID" ] || fail "In the Holdfast folder, run: make install"
  user=${SUDO_UID:-0}
  case "$user" in '' | *[!0-9]*) fail "In the Holdfast folder, run: make install" ;; esac
  [ "$user" -gt 500 ] || fail "Install Holdfast from your own account. In the Holdfast folder, run: make install"
  if [ ! -d "$stage" ] || [ ${#wanted} != 64 ]; then fail "In the Holdfast folder, run: make install"; fi

  # Look at the folders that exist before trusting anything in them, then settle what a killed run left behind.
  for folder in $FOLDERS; do [ ! -e "$ROOT$folder" ] && [ ! -L "$ROOT$folder" ] || check_folder "$folder"; done
  for folder in "$SUPPORT" "$DATA" "$DATA/page" "$DATA/Extension"; do [ ! -e "$ROOT$folder" ] && [ ! -L "$ROOT$folder" ] || check_folder "$folder"; done
  if [ -L "$NEW" ] || [ -L "$OLD" ]; then fail "Nothing was installed. There is a link where Holdfast keeps its working files."; fi
  # One installer at a time. This folder is emptied when the Mac starts.
  if ! /bin/mkdir "$LOCK" 2>/dev/null; then
    other=$(/bin/cat "$LOCK/pid" 2>/dev/null)
    if [ -n "$other" ] && /bin/ps -p "$other" >/dev/null 2>&1; then fail "Nothing was installed. Another install is running."; fi
  fi
  echo $$ >"$LOCK/pid"
  trap '/bin/rm -rf "$LOCK"' EXIT
  look_for_block
  # During a block, leftovers of a first install are only cleared away: the files in place are the ones that work. Not if an old version
  # was on its way back, which is not a first install: what is still in OLD belongs in place.
  if [ "$in_block" = yes ] && [ ! -f "$OLD/files$LIB/installed.txt" ] && [ ! -f "$OLD/to-move" ]; then clear_folder "$OLD"; fi
  if [ -f "$OLD/complete" ]; then
    # From here on a failure starts the service again, and keeps the old files until they are back.
    kept=yes
    trap undo EXIT
    if [ "$in_block" = no ]; then service_stopped=yes; stop_service; fi
    put_back || fail "An earlier install was cut short, and its files could not be put back. Free some disk space, then run make install again."
    /bin/sync
    kept=no
    # The service and the app that are running may be the newer ones. Both have to match the files again.
    if [ "$in_block" = yes ]; then restart_service; stop_app; start_app; fi
  fi
  clear_folder "$OLD"
  clear_folder "$NEW"
  trap undo EXIT
  trap 'exit 1' INT TERM HUP
  # A run that was killed may have left the app stopped.
  if [ "$in_block" = yes ]; then start_app; fi
  for folder in $FOLDERS; do make_folder "$folder"; done
  for folder in "$SUPPORT" "$DATA" "$DATA/page" "$DATA/Extension"; do make_folder "$folder"; done
  step folders

  # Copy to a folder only root can open, then check the copies. The originals are never used again.
  /bin/mkdir -m 700 "$NEW" "$NEW/files" || fail "Nothing was installed. The disk may be full."
  /bin/cp -X "$stage.txt" "$NEW/list" || fail "Nothing was installed. In the Holdfast folder, run: make install"
  [ "$(/sbin/sha256sum "$NEW/list" | /usr/bin/cut -d ' ' -f 1)" = "$wanted" ] || fail "Nothing was installed. The files changed after they were built. Run make install again."
  step list
  hashes=
  : >"$NEW/paths"
  while IFS=' ' read -r sum mode kind path; do
    case "$path" in
      *..* | *//*) fail "Nothing was installed. The list of files is damaged." ;;
      /usr/local/libexec/holdfast/* | /usr/local/bin/holdfast | /Library/LaunchDaemons/local.holdfast.daemon.plist) ;;
      "$AGENT") ;;
      "$DATA/page/"* | "$DATA/Extension/"* | /Library/Google/Chrome/NativeMessagingHosts/local.holdfast.bridge.json) ;;
      *) fail "Nothing was installed. The list of files is damaged." ;;
    esac
    case "$mode" in 755 | 644) ;; *) fail "Nothing was installed. The list of files is damaged." ;; esac
    copy="$NEW/files$path"
    /bin/mkdir -p "$(/usr/bin/dirname "$copy")" && /bin/cp -X "$stage$path" "$copy" || fail "Nothing was installed. The disk may be full."
    if [ -L "$copy" ] || [ "$(/sbin/sha256sum "$copy" | /usr/bin/cut -d ' ' -f 1)" != "$sum" ]; then
      fail "Nothing was installed. The files changed after they were built. Run make install again."
    fi
    /bin/chmod "$mode" "$copy"
    case "$kind" in
      service | caller | program)
        /usr/bin/codesign --verify --strict "$copy" 2>/dev/null || fail "Nothing was installed. $path is not signed as it should be."
        details=$(/usr/bin/codesign -dvvv "$copy" 2>&1)
        case "$details" in *"(adhoc,runtime)"*) ;; *) fail "Nothing was installed. $path is not protected as it should be." ;; esac
        [ -z "$(/usr/bin/codesign -d --entitlements - --xml "$copy" 2>/dev/null)" ] || fail "Nothing was installed. $path asks for special rights."
        ;;
    esac
    if [ "$kind" = caller ]; then
      hash=$(printf '%s\n' "$details" | /usr/bin/sed -n 's/^CDHash=\([0-9a-f]\{40\}\)$/\1/p')
      [ -n "$hash" ] || fail "Nothing was installed. $path has no code hash."
      hashes="$hashes${hashes:+,}\"$hash\""
    fi
    printf 'x %s %s\n' "$mode" "$path" >>"$NEW/paths"
  done <"$NEW/list"
  /usr/bin/codesign --verify --strict "$NEW/files$APP" 2>/dev/null || fail "Nothing was installed. The app is not signed as it should be."
  details=$(/usr/bin/codesign -dvvv "$NEW/files$APP" 2>&1)
  case "$details" in *"(adhoc,runtime)"*) ;; *) fail "Nothing was installed. The app is not protected as it should be." ;; esac
  [ -z "$(/usr/bin/codesign -d --entitlements - --xml "$NEW/files$APP" 2>/dev/null)" ] || fail "Nothing was installed. The app asks for special rights."
  hash=$(printf '%s\n' "$details" | /usr/bin/sed -n 's/^CDHash=\([0-9a-f]\{40\}\)$/\1/p')
  [ -n "$hash" ] && [ -n "$hashes" ] || fail "Nothing was installed. The list of files is damaged."
  hashes="$hashes,\"$hash\""
  step copies

  # Prove that the new service starts under its limits before touching the old one.
  /usr/bin/sandbox-exec -D "SERVICE=$NEW/files$LIB/holdfastd" -D "TRUST=$NEW/t" -D "COMMAND=$NEW/c" -D "APP=$NEW/a" -D "HOSTS=$NEW/h" -D "DATA=$NEW/d" \
    -f "$NEW/files$LIB/holdfastd.sb" "$NEW/files$LIB/holdfastd" --version >/dev/null 2>&1 || fail "Nothing was installed. The new service does not start on this Mac."
  # The new service has to understand the running block, or it would end it. The launchd file is compared again, on the checked copy.
  if [ "$in_block" = yes ]; then
    /usr/bin/cmp -s "$NEW/files$PLIST" "$ROOT$PLIST" || fail "This update has to wait until the block ends at $(end_time). Nothing was installed."
    /usr/bin/sandbox-exec -D "SERVICE=$NEW/files$LIB/holdfastd" -D "TRUST=$NEW/t" -D "COMMAND=$NEW/c" -D "APP=$NEW/a" -D "HOSTS=$NEW/h" -D "DATA=$NEW/d" \
      -f "$NEW/files$LIB/holdfastd.sb" "$NEW/files$LIB/holdfastd" --check <"$ROOT$DATA/state.json" >/dev/null 2>&1 ||
      fail "This update has to wait until the block ends at $(end_time). Nothing was installed."
  fi
  printf '{"uid":%s,"hashes":[%s]}\n' "$user" "$hashes" >"$NEW/files$LIB/trust.json" && /bin/chmod 644 "$NEW/files$LIB/trust.json" || fail "Nothing was installed. The disk may be full."
  { [ -f "$ROOT$LIB/created.txt" ] && /bin/cat "$ROOT$LIB/created.txt"; printf '%s' "$made"; } >"$NEW/files$LIB/created.txt"
  for name in trust.json created.txt installed.txt; do printf 'x 644 %s\n' "$LIB/$name" >>"$NEW/paths"; done
  /usr/bin/cut -d ' ' -f 3- "$NEW/paths" >"$NEW/files$LIB/installed.txt"
  step checked

  # Stop the service, unless a block is running. One may have started meanwhile, or ended, so look again.
  if [ "$in_block" = no ]; then
    service_stopped=yes
    stop_app
    stop_service || fail "Nothing was installed. The old service did not stop. Restart the Mac, then run make install again."
    refuse_during_block
  else stop_app; fi
  step stopped

  # Keep the installed version until the new one works. "complete" is written last.
  /bin/mkdir -m 700 "$OLD" "$OLD/files" && /bin/cp "$NEW/paths" "$OLD/new-files" || fail "Nothing was installed. The disk may be full."
  if [ -f "$ROOT$LIB/installed.txt" ]; then
    while IFS= read -r path; do
      [ -f "$ROOT$path" ] || continue
      /bin/mkdir -p "$(/usr/bin/dirname "$OLD/files$path")" && /bin/cp -p "$ROOT$path" "$OLD/files$path" || fail "Nothing was installed. The disk may be full."
      # A file that only the old version has goes back too, if the update fails after it was removed.
      /usr/bin/grep -qxF "$path" "$NEW/files$LIB/installed.txt" || printf 'x 644 %s\n' "$path" >>"$OLD/new-files" || fail "Nothing was installed. The disk may be full."
    done <"$ROOT$LIB/installed.txt"
  fi
  /bin/sync
  : >"$OLD/complete"
  changed=yes
  step saved

  while IFS=' ' read -r _ mode path; do
    place "$NEW/files$path" "$path" "$mode" || fail "The update failed, and the version you had is back."
    step "placed $path"
  done <"$NEW/paths"
  make_link
  # Files that only the old version had.
  if [ -f "$OLD/files$LIB/installed.txt" ]; then
    while IFS= read -r path; do
      /usr/bin/grep -qxF "$path" "$ROOT$LIB/installed.txt" || /bin/rm -f "$ROOT$path"
    done <"$OLD/files$LIB/installed.txt"
  fi
  start_app
  if [ "$in_block" = yes ]; then
    restart_service || fail "The new service did not start."
    # Either the block goes on as it was, or it ended by itself meanwhile.
    if [ -e "$ROOT$DATA/state.json" ]; then block_is_whole || fail "The new service did not take over the block."; fi
  else start_service || fail "Nothing was installed. macOS did not accept the service. Restart the Mac, then run make install again."; fi
  step started

  /bin/sync
  changed=no
  service_stopped=no
  /bin/rm -f "$OLD/complete"
  if [ "$in_block" = yes ]; then
    echo "Holdfast is updated. The block continues until $(end_time). Brave uses the new extension the next time you open it yourself."
  else echo "Holdfast is installed. To start: holdfast start --for 50m"; fi
}

# On the last line, so a script that is edited while it runs cannot slip in new commands.
main "$@"; exit
