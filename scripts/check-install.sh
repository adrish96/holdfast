#!/bin/bash
# Installs Holdfast and checks the installed product, the way out first. Takes about 12 minutes. You only type your password.
# Run: scripts/check-install.sh
# Never run it with sudo. macOS asks for the password itself, and this script never sees it.
# Everything is in main(), called on the last line: a script that is changed while it runs cannot slip in new commands.
main() {
cd "$(dirname "$0")/.." || exit 1
[ "$(id -u)" = 0 ] && { echo "Run this without sudo: scripts/check-install.sh"; exit 1; }

LIB=/usr/local/libexec/holdfast
DATA="/Library/Application Support/Holdfast"
LABEL=system/local.holdfast.daemon
report=build/installed-checks-$(date +%Y-%m-%d-%H%M).txt
passed=0
failed=0
work=

say() { echo; echo "$1" | tee -a "$report"; }
good() { echo "  PASS  $1" | tee -a "$report"; passed=$((passed + 1)); }
bad() { echo "  FAIL  $1" | tee -a "$report"; failed=$((failed + 1)); }
check() { # <name and words> <command...>
  local words=$1; shift
  if "$@" >/dev/null 2>&1; then good "$words"; else bad "$words"; fi
}
hosts_sum() { cksum </etc/hosts; }
service_pid() { launchctl print $LABEL 2>/dev/null | sed -n 's/^.pid = //p'; }
has_service() { [ -n "$(service_pid)" ]; }
is_blocking() { grep -q '^0\.0\.0\.0 x\.com # holdfast' /etc/hosts; }
is_open() { ! grep -q holdfast /etc/hosts; }
# What macOS itself answers for a name.
leads_nowhere() { dscacheutil -q host -a name "$1" | grep -q '^ip_address: 0\.0\.0\.0'; }
start_short() { holdfast start --for 2m >/dev/null 2>&1; is_blocking; }
wait_for() { # <seconds> <command...>, prints how long it took
  local limit=$1 start; shift; start=$(date +%s)
  until "$@"; do [ $(($(date +%s) - start)) -ge "$limit" ] && return 1; sleep 0.5; done
  took=$(($(date +%s) - start))
}

finish() {
  # Whatever happened, no block is left behind.
  if [ -e $LIB/holdfastd.away ] && [ ! -e $LIB/holdfastd ]; then sudo mv $LIB/holdfastd.away $LIB/holdfastd; fi
  if [ -e "$DATA/current.json" ] || grep -q '# holdfast' /etc/hosts; then echo; echo "Ending the test block."; sudo $LIB/rescue.sh; fi
  case "${work:-}" in /private/tmp/holdfast-limits.*) sudo rm -rf "$work" ;; esac
  [ -n "${keeper:-}" ] && kill "$keeper" 2>/dev/null
  sudo -k
  say "$passed passed, $failed failed. The details are in $report"
  # "Finish setup" is in the menu only until Brave has connected, so name the way that is always there.
  [ "$failed" = 0 ] && echo "Next: click the hand in the menu bar and choose Status. It shows what is left to do. Open setup is there too."
}

echo "This installs Holdfast and then checks it for about 12 minutes."
echo "macOS will ask for your password twice: once to install, and once for the checks that only an administrator can do."
echo "During the checks, X, Reddit and LinkedIn are blocked for a minute or two at a time. Your open tabs stay open."
echo "Press Return to start, or Control-C to stop."
read -r _
mkdir -p build || exit 1
{ echo "Holdfast installed checks"; echo "macOS $(sw_vers -productVersion), commit $(git rev-parse --short HEAD 2>/dev/null || echo unknown), $(date +%Y-%m-%d)"; } >"$report"

if [ -e "$DATA/current.json" ]; then echo "A block is running. Run this again after it ends."; exit 1; fi
before=$(hosts_sum)

echo "Preparing. This takes about a minute."
swift build --build-tests -Xswiftc -plugin-path -Xswiftc /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing >/dev/null 2>&1 || { echo "The test program could not be built. Please report it: see CONTRIBUTING.md."; exit 1; }
probe=$(swift build --show-bin-path)/Probe

say "1. Install. This puts Holdfast's files where only an administrator can change them."
echo "Setup will open at the end, under the hand in the menu bar. Leave it for later: this script says when."
make install || { echo "The install did not finish, so nothing was checked."; exit 1; }

say "2. The way out. This is checked before anything else, so you can always end a block."
sudo -v || exit 1
trap finish EXIT
trap 'exit 1' INT TERM
(while sudo -n -v 2>/dev/null; do sleep 50; done) &
keeper=$!

start=$(date +%s)
holdfast start --for 2m | tee -a "$report"
is_blocking && good "E101 the block started within $(($(date +%s) - start)) s" || bad "E101 the block did not start"
check "E101 macOS sends x.com nowhere" wait_for 3 leads_nowhere x.com
check "E101 macOS sends www.linkedin.com nowhere" wait_for 3 leads_nowhere www.linkedin.com
sudo $LIB/rescue.sh | tee -a "$report"
[ "$(hosts_sum)" = "$before" ] && good "E108a rescue: the hosts file is exactly as before" || bad "E108a rescue: the hosts file differs"
leads_nowhere x.com && bad "E108a x.com is still blocked" || good "E108a macOS finds x.com again"

holdfast start --for 2m >/dev/null; is_blocking || bad "E108b the block did not start"
sudo mv $LIB/holdfastd $LIB/holdfastd.away
sudo $LIB/rescue.sh >/dev/null
[ "$(hosts_sum)" = "$before" ] && good "E108b rescue works with the service program gone" || bad "E108b rescue failed with the service program gone"
sudo mv $LIB/holdfastd.away $LIB/holdfastd

# macOS waits up to 10 seconds before it tries a program again.
wait_for 25 start_short || bad "E108c the block did not start after the program came back"
sudo sh -c "echo damaged > '$DATA/state.json'"
sudo $LIB/rescue.sh >/dev/null
[ "$(hosts_sum)" = "$before" ] && good "E108c rescue works with a damaged record" || bad "E108c rescue failed with a damaged record"

if [ "$failed" -gt 0 ]; then say "The way out has a problem, so the other checks are left out. Please report it: see CONTRIBUTING.md."; exit 1; fi

say "3. A real block: refusals, damaged lines, and stopping the service by force."
holdfast start --for 4m >/dev/null
is_blocking || { bad "the block did not start, so the rest is left out"; exit 1; }
end=$(holdfast status --json)
for words in "stop" "start --for 1m" "extend --by -5m" "remove x.com" "erase"; do
  # shellcheck disable=SC2086
  holdfast $words >/dev/null 2>&1 && bad "E107a 'holdfast $words' was allowed" || good "E107a 'holdfast $words' is refused"
done
[ "$(holdfast status --json)" = "$end" ] && good "E107a nothing changed" || bad "E107a something changed"
is_blocking && sudo $LIB/uninstall.sh >/dev/null 2>&1 && bad "E111a uninstalling was allowed during a block" || good "E111a uninstalling is refused during a block"
sudo sed -i '' '/holdfast/d;/HOLDFAST/d' /etc/hosts
wait_for 6 is_blocking && good "E106 deleted lines came back in $took s" || bad "E106 deleted lines did not come back"
sudo sed -i '' 's/^0\.0\.0\.0 x\.com/1.2.3.4 x.com/' /etc/hosts
wait_for 6 is_blocking && good "E106 a changed line came back in $took s" || bad "E106 a changed line did not come back"

seen=$(sudo lsof -nP -a -i -p "$(service_pid)" 2>/dev/null)
[ -z "$seen" ] && good "V01a the service has no network connection" || bad "V01a the service has a network connection"
for _ in 1 2 3 4 5; do
  wait_for 15 has_service; sudo kill -9 "$(service_pid)" 2>/dev/null; is_blocking || bad "B05 the lines were gone after a kill"; sleep 1
done
wait_for 60 has_service && good "B05 the service came back after five kills, $took s after the last" || bad "B05 the service did not come back"
sleep 1
[ "$(holdfast status --json)" = "$end" ] && good "E105a the end time is the same after the kills" || bad "E105a the end time changed"

say "4. Files that only an administrator may change."
for file in $LIB/holdfastd $LIB/holdfastd.sb $LIB/trust.json $LIB/rescue.sh $LIB/holdfast-bridge /usr/local/bin/holdfast "$DATA/Extension/"worker-*.js "$DATA/page/blocked.html" "$DATA/state.json" \
  /Library/LaunchDaemons/local.holdfast.daemon.plist /Library/LaunchAgents/local.holdfast.app.plist $LIB/Holdfast.app/Contents/MacOS/Holdfast; do
  if [ -w "$file" ] || [ "$(stat -f %u "$file")" != 0 ]; then bad "V05 $file can be changed without a password"; fi
done
good "V05 checked 12 files"
[ -r "$DATA/state.json" ] && bad "V05 the block's record can be read" || good "V05 only the service can read the block's record"
ps -axo user=,command= | grep -E "$LIB/holdfastd( |$)" | grep -v grep | grep -qv '^root' && bad "V05 the service has the wrong user" || good "V05 the service runs as administrator"
ps -axo user=,command= | grep -E 'Holdfast\.app|holdfast-bridge' | grep -v grep | grep -q '^root' && bad "V05 the app or helper runs as administrator" || good "V05 the app and the helper run as you"

say "5. The limits, tried as administrator by a stand-in for a hijacked service."
# The folder belongs to root and nobody else can open it, so nothing in it can be swapped.
work=$(sudo mktemp -d /private/tmp/holdfast-limits.XXXXXX) && [ -n "$work" ] || { bad "V11 no work folder could be made"; exit 1; }
sudo sh -c 'cd "$1" && mkdir data && for f in hosts hosts2 trust.json trust2.json command data/list.json data/other.json; do echo x >"$f"; done' sh "$work"
sudo install -m 755 "$probe" "$work/holdfastd"
sleep 60 & a=$!; sleep 60 & b=$!; sleep 60 & c=$!
sudo sandbox-exec -D "SERVICE=$work/holdfastd" -D "TRUST=$work/trust.json" -D "COMMAND=$work/command" -D "APP=$work/App.app" -D "HOSTS=$work/hosts" -D "DATA=$work/data" \
  -f $LIB/holdfastd.sb "$work/holdfastd" "$work" $a "$HOME" $b $c 2>/dev/null | tee "$report.limits" | sed 's/^/  /'
grep -E '^(connect|send a packet|listen|look up|read a home|read another|read the password|talk|write to the system|write another|write next|write the trust|write its own program|run a shell|stop a|kill a)' "$report.limits" | grep -q yes && bad "V11 something was allowed that should not be" || good "V11 macOS refused everything that it should"
[ "$(grep -c ': ' "$report.limits")" -ge 20 ] || bad "V11 the stand-in did not run"
cat "$report.limits" >>"$report"; rm -f "$report.limits"; kill $a $b $c 2>/dev/null

say "6. The end of the block. Please wait, up to 3 minutes."
due=$(sed -n 's/.*"end":\([0-9]*\).*/\1/p' "$DATA/current.json")
while is_blocking && [ "$(date +%s)" -lt $((due + 20)) ]; do sleep 0.5; done
late=$(($(date +%s) - due))
is_open && [ "$late" -le 5 ] && good "E104 the block ended $late s after its time" || bad "E104 the block did not end on time"
[ "$(hosts_sum)" = "$before" ] && good "E104 the hosts file is exactly as before" || bad "E104 the hosts file differs"
leads_nowhere x.com && bad "E104 x.com is still blocked" || good "E104 macOS finds x.com again"
[ -z "$(ls -A "$DATA" | grep -E 'state|current')" ] && good "V02 the block's files are gone" || bad "V02 the block's files are still there"
for _ in $(seq 1 60); do [ -z "$(service_pid)" ] && break; sleep 2; done
[ -z "$(service_pid)" ] && good "V10 the service stopped by itself" || bad "V10 the service is still running after 2 minutes"
}
main "$@"; exit
