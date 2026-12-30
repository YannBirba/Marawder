"""Old fonts write 1 as a small I and 0 as a small o: nobody would read "10 h" there.
Gives every font digits as tall as capitals. Those of the titles come from Alegreya, as
IM Fell English has none. To run once on fonts downloaded again.

    pip install fonttools
    python tool/digits.py
"""

from pathlib import Path

from fontTools.pens.transformPen import TransformPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont

FONTS = Path(__file__).parents[1] / "assets" / "fonts"
DIGITS = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"]


def tall(font):
    for table in font["cmap"].tables:
        if table.isUnicode():
            for i, name in enumerate(DIGITS):
                table.cmap[ord("0") + i] = name + ".lf"


for file in FONTS.glob("Alegreya*.ttf"):
    font = TTFont(file)
    tall(font)
    font.save(file)

source = instantiateVariableFont(TTFont(FONTS / "Alegreya.ttf"), {"wght": 400})
shapes, widths = source.getGlyphSet(), source["hmtx"]
for file in FONTS.glob("IMFe*.ttf"):
    font = TTFont(file)
    scale = font["head"].unitsPerEm / source["head"].unitsPerEm
    # As tall as the capitals of the font.
    caps = font["glyf"]["H"].yMax / (source["glyf"]["zero.lf"].yMax * scale)
    k = scale * min(caps, 1.1)
    for name in DIGITS:
        pen = TTGlyphPen(None)
        shapes[name + ".lf"].draw(TransformPen(pen, (k, 0, 0, k, 0, 0)))
        glyph = font["glyf"][name] = pen.glyph()
        glyph.recalcBounds(font["glyf"])
        width = round(widths[name + ".lf"][0] * k)
        font["hmtx"][name] = (width, glyph.xMin)
    font.save(file)
