"""The pop-out button's glyph: a box open at its top right corner with an
arrow leaving it there, white on clear, tinted in game.

Drawn in the button's own units (18 x 18, origin at its middle, y up) at 16x
and taken down to a 32 x 32 TGA, so every edge is antialiased; the shapes
are the strokes the button drew before, the arrowhead's corner closed and
the whole glyph centered.

    python3 tools/popout_glyph.py   (needs Pillow)
"""
import os
import struct

from PIL import Image, ImageDraw

UNITS, SIZE, SS = 18, 32, 16
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "textures", "popout.tga")

# Rectangles (x0, y0, x1, y1) in units, 2 units thick, before centering.
BOX = [(-7, -7, -5, 4), (-7, -7, 4, -5), (-7, 2, -1, 4), (2, -7, 4, -1)]
HEAD = [(1, 6, 8, 8), (6, 1, 8, 8)]
SHAFT = ((-1, -1), (7, 7))   # centerline, square ends
SHIFT = -0.5                  # ink spans -7..8: centered


def main():
    px = SIZE * SS / UNITS
    big = SIZE * SS
    img = Image.new("L", (big, big), 0)
    draw = ImageDraw.Draw(img)

    def pt(x, y):
        return ((x + SHIFT + UNITS / 2) * px, (UNITS / 2 - (y + SHIFT)) * px)

    for x0, y0, x1, y1 in BOX + HEAD:
        (ax, ay), (bx, by) = pt(x0, y1), pt(x1, y0)
        draw.rectangle((ax, ay, bx, by), fill=255)
    (sx, sy), (ex, ey) = SHAFT
    half = 1 / 2 ** 0.5   # a 2-unit stroke across the 45 degree line
    draw.polygon([pt(sx + half, sy - half), pt(ex + half, ey - half),
                  pt(ex - half, ey + half), pt(sx - half, sy + half)], fill=255)

    alpha = img.resize((SIZE, SIZE), Image.LANCZOS)
    rgba = Image.new("RGBA", (SIZE, SIZE), (255, 255, 255, 0))
    rgba.putalpha(alpha)
    # Uncompressed 32-bit TGA, top-left origin.
    header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, SIZE, SIZE, 32, 0x28)
    r, g, b, a = rgba.split()
    with open(OUT, "wb") as f:
        f.write(header + Image.merge("RGBA", (b, g, r, a)).tobytes())
    print("wrote", os.path.normpath(OUT))


if __name__ == "__main__":
    main()
