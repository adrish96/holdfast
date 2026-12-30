#!/bin/bash
# How much of the Mac Holdfast uses (R403). Run it during a block, with your usual tabs open.
# Usage: scripts/measure.sh [minutes, 30 if left out] [text that names the programs]
set -u
minutes=${1:-30}
pattern=${2:-'/usr/local/libexec/holdfast/'}

# Total processor time so far, in hundredths of a second, and memory in kB, for every Holdfast program.
look() {
  ps -axo pid=,time=,rss=,command= | grep -E "$pattern" | grep -vE 'sandbox-exec|grep|measure\.sh|Brave Browser' | while read -r pid time rss command; do
    IFS=: read -r -a parts <<<"$time"
    total=0
    for part in "${parts[@]}"; do total=$(awk -v t="$total" -v p="$part" 'BEGIN { print t * 60 + p }'); done
    awk -v p="$pid" -v t="$total" -v r="$rss" -v c="$(basename "${command%% chrome-extension*}")" 'BEGIN { printf "%s %.2f %d %s\n", p, t, r, c }'
  done
}
first=$(look)
[ -n "$first" ] || { echo "No Holdfast program is running. Start a block first."; exit 1; }
most=0
for ((i = 0; i < minutes * 4; i++)); do
  sleep 15
  now=$(look | awk '{ s += $3 } END { print s + 0 }')
  [ "$now" -gt "$most" ] && most=$now
done
last=$(look)
echo "$last" | while read -r pid total rss name; do
  before=$(echo "$first" | awk -v p="$pid" '$1 == p { print $2 }')
  awk -v n="$name" -v a="${before:-0}" -v b="$total" -v s="$((minutes * 60))" -v r="$rss" 'BEGIN { printf "%-18s %.2f%% of one core, %.0f MB\n", n, (b - a) / s * 100, r / 1024 }'
done
{ echo "$first" | sed 's/^/before /'; echo "$last" | sed 's/^/after /'; } | awk -v s="$((minutes * 60))" -v m="$most" '
  $1 == "before" { was[$2] = $3 }
  $1 == "after" { used += $3 - was[$2] }
  END { cpu = used / s * 100; mb = m / 1024
    printf "Together: %.2f%% of one core on average (limit 2%%), at most %.0f MB (limit 150 MB). %s\n", cpu, mb, (cpu < 2 && mb < 150) ? "PASS" : "FAIL" }'
