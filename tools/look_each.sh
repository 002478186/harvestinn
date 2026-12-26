#!/usr/bin/env bash
# One effect at a time against everything off: writes <dir>/<n>_off.png and <n>_on.png.   tools/look_each.sh <dir> [numbers]
D="$1"; shift; mkdir -p "$D"; cd "$(dirname "$0")/.."
V=(x rocks rocks inn square square trees pond pond square fields night square); N=0
for n in ${@:-1 2 3 4 5 6 7 8 9 10 11 12}; do
  tools/look.sh "$D/$(printf %02d $n)_off.png" ${V[$n]} on= > "$D/$n.log" & tools/look.sh "$D/$(printf %02d $n)_on.png" ${V[$n]} on=$n >> "$D/$n.log" &
  N=$((N+1)); [ $((N%3)) = 0 ] && wait
done; wait
