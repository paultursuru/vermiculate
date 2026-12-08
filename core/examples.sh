#!/bin/sh
# Régénère les exemples A2 dans out/
set -e
cd "$(dirname "$0")"
swift build -c release
mkdir -p out
for p in "4 0.50" "6 0.40" "6 0.50" "6 0.60" "10 0.50"; do
  set -- $p
  ./.build/release/vermiculate --width 420 --height 594 --spacing "$1" --black "$2" --seed 1 \
    --out "out/A2_espacement-${1}mm_noir-$(echo "$2" | cut -c3-4).svg"
done
