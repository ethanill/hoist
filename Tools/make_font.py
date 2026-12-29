# Makes the website's own Bodoni, for devices without the Bodoni 72 that comes with iPhones and Macs. It is Bodoni Moda, cut to the size and
# spacing of Bodoni 72, so that every page is laid out the same with either.
# usage: python3 Tools/make_font.py "path/to/BodoniModa[opsz,wght].ttf"      (needs: pip install fonttools brotli)
# The font is from https://github.com/google/fonts/tree/main/ofl/bodonimoda. Its licence is in web/fonts/OFL.txt.
import sys
from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont

CUT = 18        # the size it is drawn for: sturdy enough for small titles, and still fine in large ones
SCALE = 0.927   # the capitals of Bodoni 72 are this much lower
CLOSER = 0.037  # and its letters this much closer, in ems
RISE, DROP = 0.936, 0.266  # the room it has above and below the line

font = instantiateVariableFont(TTFont(sys.argv[1]), {'opsz': CUT, 'wght': 400})
options = subset.Options()
options.layout_features, options.hinting, options.name_IDs = ['kern', 'liga', 'mark', 'mkmk', 'ccmp', 'locl'], False, ['*']
cutter = subset.Subsetter(options)
# Latin with its accents, Romanian and Vietnamese letters, and the marks that text needs.
cutter.populate(unicodes=[*range(0x20, 0x7f), *range(0xa0, 0x180), *range(0x218, 0x21c), 0x2bb, *range(0x1ea0, 0x1efa), 0x2013, 0x2014, 0x2018, 0x2019, 0x201c, 0x201d, 0x2026])
cutter.subset(font)

em = font['head'].unitsPerEm = round(font['head'].unitsPerEm / SCALE)
side, glyphs, sizes = round(CLOSER * em / 2), font['glyf'], font['hmtx']
for name in font.getGlyphOrder():
    wide, left = sizes[name]
    if name == 'space' or wide <= 2 * side:
        continue
    # A letter made of others moves when they do.
    if glyphs[name].numberOfContours > 0:
        glyphs[name].coordinates.translate((-side, 0))
        glyphs[name].recalcBounds(glyphs)
    sizes[name] = (wide - 2 * side, left - side)

head, os2 = font['hhea'], font['OS/2']
head.ascent, head.descent, head.lineGap = round(RISE * em), -round(DROP * em), 0
os2.sTypoAscender, os2.sTypoDescender, os2.sTypoLineGap = head.ascent, head.descent, 0
os2.usWinAscent, os2.usWinDescent = round(1.05 * em), round(0.32 * em)
os2.fsSelection |= 1 << 7
for r in list(font['name'].names):
    if r.nameID in (1, 3, 4, 6, 16, 25):
        font['name'].setName('HoistBodoni-Regular' if r.nameID == 6 else 'Hoist Bodoni', r.nameID, r.platformID, r.platEncID, r.langID)
font.flavor = 'woff2'
font.save('web/fonts/bodoni.woff2')
