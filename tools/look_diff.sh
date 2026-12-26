#!/usr/bin/env bash
# How different are two pictures? Prints the similarity (SSIM: 1.000 = identical).   tools/look_diff.sh a.png b.png
ffmpeg -hide_banner -i "$1" -i "$2" -lavfi ssim -f null - 2>&1 | grep -oE 'All:[0-9.]+' | cut -d: -f2
