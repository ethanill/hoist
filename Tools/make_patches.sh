#!/bin/sh
# Sews the embroidered patches into FlagData/levels and FlagData/games, and the parts of the beast into FlagData/gauntlet. Run it after changing make_patches.swift.
# usage: Tools/make_patches.sh        (needs a Mac with Xcode's command line tools, and Python with Pillow)
set -e
cd "$(dirname "$0")/.."
WORK=build/patches-tool OUT=FlagData/gauntlet
mkdir -p "$WORK/parts" "$OUT"
swiftc -O -o "$WORK/make_patches" Tools/make_patches.swift
"$WORK/make_patches" FlagData "$WORK/parts"
python3 - "$WORK/parts" "$OUT" <<'PY'
import os, sys
from PIL import Image
src, out = sys.argv[1:]
for f in sorted(os.listdir(src)):
    if not f.endswith('.png'): continue
    i = Image.open(f'{src}/{f}').convert('RGBA')
    if f == 'cleared.png': i = i.crop(i.getbbox()) # it is made to go on a patch, and is wanted by itself here
    i.save(f'{out}/{f[:-4]}.webp', 'WEBP', method=6, quality=88, alpha_quality=90)
print('FlagData/gauntlet:', ', '.join(f'{f} {os.path.getsize(f"{out}/{f}") // 1024} KB' for f in sorted(os.listdir(out)) if f.endswith('.webp')))
PY
