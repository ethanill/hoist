#!/bin/sh
# Sews the embroidered patches into FlagData/levels and FlagData/games, and the parts of the beast into FlagData/gauntlet.
# Run it after changing make_patches.swift.
# usage: Tools/make_patches.sh        (needs a Mac with Xcode's command line tools, and Python with Pillow)
set -e
cd "$(dirname "$0")/.."
WORK=build/patches-tool
mkdir -p "$WORK/sewn/levels" "$WORK/sewn/games" "$WORK/sewn/gauntlet"
swiftc -O -o "$WORK/make_patches" Tools/make_patches.swift
"$WORK/make_patches" "$WORK/sewn"
# As WebP they look the same and are a fifth of the size.
python3 - "$WORK/sewn" FlagData <<'PY'
import sys
from pathlib import Path
from PIL import Image
src, out = map(Path, sys.argv[1:])
for f in sorted(src.glob('*/*.png')):
    to = (out / f.relative_to(src)).with_suffix('.webp')
    to.parent.mkdir(exist_ok=True)
    i = Image.open(f).convert('RGBA')
    if f.match('gauntlet/cleared.png'): i = i.crop(i.getbbox()) # it is made to go on a patch, and is wanted by itself here
    i.save(to, 'WEBP', method=6, quality=88, alpha_quality=90)
for d in ('levels', 'games', 'gauntlet'):
    print(f'FlagData/{d}:', ', '.join(f'{f.stem} {f.stat().st_size // 1024} KB' for f in sorted((out / d).glob('*.webp'))))
PY
