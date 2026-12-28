#!/bin/sh
# Paints the flags, figures and map for the globe into FlagData/globe. Run it after changing a flag, the figure or the map.
# usage: Tools/build_globe.sh        (needs a Mac with Xcode's command line tools, and Python with Pillow)
set -e
cd "$(dirname "$0")/.."
WORK=build/globe-tool OUT=FlagData/globe
mkdir -p "$WORK/out" "$OUT"
cp Tools/build_globe.swift "$WORK/main.swift"
swiftc -O -o "$WORK/build_globe" "$WORK/main.swift" Hoist/Model/Atlas.swift Hoist/Model/Globe.swift Hoist/Model/Mixer.swift Hoist/Rendering/PaintSheet.swift \
  Hoist/Rendering/FlagArt.swift Hoist/Painting/Brush.swift Hoist/Painting/Painter.swift Hoist/Painting/Figure.swift Hoist/Painting/World.swift Hoist/Painting/WorldCamera.swift Hoist/Painting/WorldInk.swift
"$WORK/build_globe" "$WORK/out"
python3 - "$WORK/out" "$OUT" <<'PY'
import os, shutil, sys
from PIL import Image
src, out = sys.argv[1:]
for name, how in {'flags': dict(quality=50, alpha_quality=60), 'flags-dark': dict(quality=50, alpha_quality=60), 'figures': dict(quality=82), 'pole': dict(quality=85), 'land': dict(quality=88), 'small': dict(quality=92), 'small-dark': dict(quality=92)}.items():
    Image.open(f'{src}/{name}.png').save(f'{out}/{name}.webp', 'WEBP', method=6, **how)
shutil.copy(f'{src}/places.json', out)
print('FlagData/globe:', ', '.join(f'{f} {os.path.getsize(f"{out}/{f}") // 1024} KB' for f in sorted(os.listdir(out)) if not f.startswith('.')))
PY
