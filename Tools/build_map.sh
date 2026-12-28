#!/bin/sh
# Reads the coasts and borders of the globe from Natural Earth's 1:50m map of countries, which is in the public domain, and puts each
# country's figure in the middle of it (Tools/globe/places.txt). Run Tools/build_globe.sh afterwards.
# Get ne_50m_admin_0_countries.zip from naturalearthdata.com and unpack it first.
# usage: Tools/build_map.sh path/to/ne_50m_admin_0_countries        (no .shp; needs a Mac with Xcode's command line tools, and Python with Pillow)
set -e
FROM=${1:?"say where ne_50m_admin_0_countries is"}
FROM=$(cd "$(dirname "$FROM")" && pwd)/$(basename "$FROM" .shp)
cd "$(dirname "$0")/.."
WORK=build/globe-tool
mkdir -p "$WORK/map" FlagData/globe
cp Tools/build_map.swift "$WORK/main.swift"
swiftc -O -o "$WORK/build_map" "$WORK/main.swift" Tools/natural_earth.swift
"$WORK/build_map" "$FROM" "$WORK/map"
python3 - "$WORK/map" FlagData/globe <<'PY'
import os, sys
from PIL import Image
src, out = sys.argv[1:]
for name in ('land', 'border-a', 'border-b'):
    # The opening waits for the coast, so it is packed smaller. Borders have to be exact, and can come later.
    how = dict(quality=93) if name == 'land' else dict(lossless=True)
    Image.open(f'{src}/{name}.png').convert('RGB').save(f'{out}/{name}.webp', 'WEBP', method=6, **how)
    print(f'{name}.webp', os.path.getsize(f'{out}/{name}.webp') // 1024, 'KB')
PY
