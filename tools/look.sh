#!/usr/bin/env bash
# Same picture, chosen effects:  tools/look.sh before.png pond on=1,2     (extra args such as perf=1 pass through)
# Uses a throwaway HOME so your own save is never touched.
OUT="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"; VIEW="$2"; shift 2
cd "$(dirname "$0")/.."
H="$(mktemp -d)"; ARGS=(); for a in "$@"; do ARGS+=("--$a"); done
HOME="$H" perl -e 'alarm 60; exec @ARGV' godot --path . --fixed-fps 60 --disable-vsync --resolution 720x1280 --script res://tools/look.gd -- --out="$OUT" --view="$VIEW" "${ARGS[@]}" 2>&1 | grep -E 'SHADER|SCRIPT ERROR|Parse|PERF|error\(' | sort | uniq -c | head -${LOOK_LINES:-20}
rm -rf "$H"
