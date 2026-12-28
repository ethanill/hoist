#!/bin/sh
# Draws the maps of Orienteering into FlagData/maps, from Natural Earth's 1:50m map of countries, which is in the public domain. Run it after
# changing Tools/regions.txt. Get ne_50m_admin_0_countries.zip from naturalearthdata.com and unpack it first.
# usage: Tools/build_regions.sh path/to/ne_50m_admin_0_countries        (no .shp; needs a Mac with Xcode's command line tools, and Python with Pillow)
set -e
FROM=${1:?"say where ne_50m_admin_0_countries is"}
FROM=$(cd "$(dirname "$FROM")" && pwd)/$(basename "$FROM" .shp)
cd "$(dirname "$0")/.."
WORK=build/regions-tool
mkdir -p "$WORK" FlagData/maps
cp Tools/build_regions.swift "$WORK/main.swift"
swiftc -O -o "$WORK/build_regions" "$WORK/main.swift" Tools/natural_earth.swift
"$WORK/build_regions" "$FROM" Tools/regions.txt FlagData/flags.json FlagData/maps "$WORK/sea.png"
python3 -c "import sys; from PIL import Image; Image.open(sys.argv[1]).save(sys.argv[2], method=6, quality=40, alpha_quality=50)" "$WORK/sea.png" FlagData/maps/sea.webp
du -sh FlagData/maps
