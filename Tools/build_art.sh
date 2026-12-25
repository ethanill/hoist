#!/bin/bash
# Rebuilds FlagData/ from a folder of SVG flags (github.com/hampusborgos/country-flags, svg/).
# usage: Tools/build_art.sh <svg-dir> [work-dir]
set -euo pipefail
cd "$(dirname "$0")/.."
WORK="${2:-$(mktemp -d)}"; SVG="$WORK/svg"
mkdir -p "$WORK/bin" "$SVG"
cp "$1"/*.svg "$SVG/"
cp Tools/patches/*.svg "$SVG/"   # designs newer than the source set
python3 -I Tools/convert_flags.py "$SVG" "$WORK/raw"
cp Tools/build_art.swift "$WORK/bin/main.swift"
swiftc -O -o "$WORK/bin/build_art" "$WORK/bin/main.swift" Hoist/Rendering/FlagArt.swift
"$WORK/bin/build_art" "$WORK/raw" "$SVG" Tools/overrides.json FlagData/art FlagData/thumbs "$WORK/report"
python3 -I Tools/build_content.py Tools/content Tools/search Tools/populations.txt FlagData/art "$WORK/report" FlagData/flags.json
python3 -I Tools/build_sources.py Tools/sources.txt FlagData/flags.json FlagData/sources.json
echo "contact sheets: $WORK/report"
