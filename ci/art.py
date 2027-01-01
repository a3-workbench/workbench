# SPDX-License-Identifier: MPL-2.0
"""Regenerate apps/desktop/art/ui.gray using Pillow 13 and Adwaita Sans.

Run python3 ci/art.py /path/to/AdwaitaSans-Regular.ttf > apps/desktop/art/ui.gray
Font SHA-256: 8381c33b9a44f066f2b99dba3d416a2342891e28c956a35dfd8d16ee2987e6d4
"""

import sys

from PIL import Image, ImageDraw, ImageFont

SCALE = 16
STROKE = 22
COLS, WIDTH, HEIGHT = 32, 24, 20
RANGES = [(32, 128), (160, 384), (0x370, 0x530), (0x2000, 0x2080)]


def icons():
    """Each yielded tile follows the Icon enumeration in ui_assets.odin."""
    canvas = Image.new("L", (16 * SCALE, 16 * SCALE))
    draw = ImageDraw.Draw(canvas)

    def tile():
        icon = canvas.resize((16, 16), Image.Resampling.LANCZOS)
        canvas.paste(0, (0, 0, *canvas.size))
        return icon

    def pt(x, y):
        return round(x * SCALE), round(y * SCALE)

    def dot(x, y, r=STROKE / 2 / SCALE):
        draw.ellipse((pt(x - r, y - r), pt(x + r, y + r)), fill=255)

    def line(*points):
        draw.line([pt(*xy) for xy in points], fill=255, width=STROKE, joint="curve")
        dot(*points[0])
        dot(*points[-1])

    def rect(x1, y1, x2, y2, r=1.3):
        pad = STROKE / 2 / SCALE
        draw.rounded_rectangle(
            (pt(x1 - pad, y1 - pad), pt(x2 + pad, y2 + pad)),
            radius=(r + pad) * SCALE,
            outline=255,
            width=STROKE,
        )

    def ring(x, y, r):
        rect(x - r, y - r, x + r, y + r, r)

    def lens():
        ring(6.7, 6.7, 5)
        line((10.5, 10.5), (14.2, 14.2))

    # Folder, save, undo, redo.
    line(
        (1.5, 6), (1.5, 3), (6, 3), (7.8, 5), (14.5, 5), (14.5, 13), (1.5, 13), (1.5, 6)
    )
    yield tile()
    line((2, 2), (11, 2), (14, 5), (14, 14), (2, 14), (2, 2))
    line((5, 14), (5, 9), (11, 9), (11, 14))
    line((5, 2), (5, 5.5), (10, 5.5), (10, 2))
    yield tile()
    for reverse in (False, True):
        line((5.5, 3), (2, 6.5), (5.5, 10))
        line((2, 6.5), (9, 6.5), (11, 7), (12.8, 8.5), (13.6, 10.5), (14, 13))
        result = tile()
        yield result.transpose(Image.Transpose.FLIP_LEFT_RIGHT) if reverse else result

    # Pointer, move, focus and grid.
    line(
        (2, 1.6),
        (13.8, 8.1),
        (9.2, 9),
        (11.8, 13.4),
        (9.5, 14.5),
        (7, 10),
        (4.1, 13.3),
        (2, 1.6),
    )
    yield tile()
    line((8, 1.4), (8, 14.6))
    line((1.4, 8), (14.6, 8))
    for sign in (-1, 1):
        end, base = 8 + sign * 6.6, 8 + sign * 4.4
        line((5.8, base), (8, end), (10.2, base))
        line((base, 5.8), (end, 8), (base, 10.2))
    yield tile()
    for a, b in ((2, 5.5), (14, 10.5)):
        for c, d in ((2, 5.5), (14, 10.5)):
            line((a, d), (a, c), (b, c))
    ring(8, 8, 2.4)
    yield tile()
    rect(2, 2, 14, 14)
    for i in (6, 10):
        line((i, 2), (i, 14))
        line((2, i), (14, i))
    yield tile()

    # Map, search, settings and layers.
    line(
        (1.5, 4),
        (6, 2),
        (10, 4),
        (14.5, 2),
        (14.5, 12),
        (10, 14),
        (6, 12),
        (1.5, 14),
        (1.5, 4),
    )
    for i in (6, 10):
        line((i, 2 if i == 6 else 4), (i, 12 if i == 6 else 14))
    yield tile()
    lens()
    yield tile()
    for x, y in ((6, 3), (11, 8), (5, 13)):
        line((1.5, y), (x - 1.8, y))
        ring(x, y, 1.7)
        line((x + 1.8, y), (14.5, y))
    yield tile()
    line((1.5, 5), (8, 1.8), (14.5, 5), (8, 8.2), (1.5, 5))
    for y in (8, 11):
        line((1.5, y), (8, y + 3.2), (14.5, y))
    yield tile()

    # Box, flag, pin and eye.
    line((8, 1.4), (14, 4.6), (14, 11.4), (8, 14.6), (2, 11.4), (2, 4.6), (8, 1.4))
    line((2, 4.6), (8, 8), (14, 4.6))
    line((8, 8), (8, 14.6))
    yield tile()
    line(
        (3, 14.5),
        (3, 2),
        (8, 2),
        (9.5, 3.5),
        (14, 3.5),
        (14, 10),
        (9.5, 10),
        (8, 8.5),
        (3, 8.5),
    )
    yield tile()
    draw.arc((pt(2.3, 1), pt(13.7, 12.4)), 145, 395, fill=255, width=STROKE)
    line((3.9, 9.6), (8, 14.6), (12.1, 9.6))
    ring(8, 6.6, 1.7)
    yield tile()
    line(
        (1, 8),
        (3.2, 5.4),
        (5.4, 4),
        (8, 3.5),
        (10.6, 4),
        (12.8, 5.4),
        (15, 8),
        (12.8, 10.6),
        (10.6, 12),
        (8, 12.5),
        (5.4, 12),
        (3.2, 10.6),
        (1, 8),
    )
    ring(8, 8, 2.1)
    yield tile()

    # Chevron, cross, zoom and panel controls.
    line((6, 3.8), (10.2, 8), (6, 12.2))
    yield tile()
    line((3.5, 3.5), (12.5, 12.5))
    line((3.5, 12.5), (12.5, 3.5))
    yield tile()
    for plus in (True, False):
        lens()
        line((4.4, 6.7), (9, 6.7))
        if plus:
            line((6.7, 4.4), (6.7, 9))
        yield tile()
    for x in (6, 10):
        rect(1.5, 2.5, 14.5, 13.5)
        line((x, 2.5), (x, 13.5))
        yield tile()

    # Magnet, ruler, camera and arithmetic.
    draw.arc((pt(1.3, 1.4), pt(14.7, 14.8)), 0, 180, fill=255, width=STROKE)
    draw.arc((pt(4.8, 4.9), pt(11.2, 11.3)), 0, 180, fill=255, width=STROKE)
    for x in (2, 10.5):
        line((x, 8), (x, 2), (x + 3.5, 2), (x + 3.5, 8))
        line((x, 5), (x + 3.5, 5))
    yield tile()
    line((1.5, 10.5), (10.5, 1.5), (14.5, 5.5), (5.5, 14.5), (1.5, 10.5))
    for x in (4, 6, 8):
        line((x, 12 - x), (x + 1.5, 13.5 - x))
    yield tile()
    line(
        (1.5, 4.5),
        (5, 4.5),
        (6.2, 2.5),
        (9.8, 2.5),
        (11, 4.5),
        (14.5, 4.5),
        (14.5, 13),
        (1.5, 13),
        (1.5, 4.5),
    )
    ring(8, 8.5, 2.5)
    yield tile()
    for plus in (True, False):
        line((3, 8), (13, 8))
        if plus:
            line((8, 3), (8, 13))
        yield tile()

    # Sun, check, file, image and layout.
    ring(8, 8, 3.2)
    for x, y in (
        (1, 0),
        (0, 1),
        (-1, 0),
        (0, -1),
        (0.7, 0.7),
        (-0.7, 0.7),
        (0.7, -0.7),
        (-0.7, -0.7),
    ):
        line((8 + 5.6 * x, 8 + 5.6 * y), (8 + 7 * x, 8 + 7 * y))
    yield tile()
    line((2.2, 8.2), (6.2, 12), (14, 4))
    yield tile()
    line((3, 1.5), (9, 1.5), (13, 5.5), (13, 14.5), (3, 14.5), (3, 1.5))
    line((9, 1.5), (9, 5.5), (13, 5.5))
    yield tile()
    rect(1.5, 2, 14.5, 14)
    dot(5, 5.5, 1.1)
    line((2, 12), (5, 9), (7, 11), (11, 7), (14, 10))
    yield tile()
    rect(1.5, 2, 14.5, 14)
    line((1.5, 6), (14.5, 6))
    line((6, 6), (6, 14))
    yield tile()

    # Help, globe, command, target and home.
    ring(8, 8, 6.5)
    line((6.2, 6.1), (7, 5), (8.6, 4.8), (9.8, 5.8), (9.7, 7.2), (8, 8.4), (8, 9))
    dot(8, 11.5, 0.9)
    yield tile()
    ring(8, 8, 6.5)
    draw.ellipse((pt(5, 1), pt(11, 15)), outline=255, width=STROKE)
    line((1.5, 8), (14.5, 8))
    yield tile()
    for x in (4, 12):
        for y in (4, 12):
            ring(x, y, 2)
    rect(6, 6, 10, 10, 0)
    yield tile()
    ring(8, 8, 5.3)
    dot(8, 8, 1.2)
    for a, b in ((1, 4), (15, 12)):
        line((a, 8), (b, 8))
        line((8, a), (8, b))
    yield tile()
    line((1.5, 7), (8, 1.6), (14.5, 7))
    line((3, 6), (3, 14), (6.5, 14), (6.5, 9), (9.5, 9), (9.5, 14), (13, 14), (13, 6))
    yield tile()

    # Copy, rotate, trash and maximize.
    rect(5.5, 5.5, 14, 14)
    line((2.5, 10), (2, 10), (2, 2), (10, 2), (10, 2.5))
    yield tile()
    draw.arc((pt(1.3, 1.3), pt(14.7, 14.7)), -157, 147, fill=255, width=STROKE)
    line((1.8, 2.4), (1.8, 6.4), (5.8, 6.4))
    yield tile()
    line((2, 4), (14, 4))
    line((6, 3), (6, 1.8), (10, 1.8), (10, 3))
    line((3.5, 4), (4, 14), (12, 14), (12.5, 4))
    for x in (6.5, 9.5):
        line((x, 6.7), (x, 11.5))
    yield tile()
    rect(2, 2, 14, 14, 0.7)
    yield tile()

    # Character and playable unit. Keep the silhouette clear at 16 pixels.
    ring(8, 4.5, 2.85)
    line(
        (2, 14),
        (2, 12.5),
        (3, 10.5),
        (5.5, 9.5),
        (10.5, 9.5),
        (13, 10.5),
        (14, 12.5),
        (14, 14),
    )
    yield tile()
    dot(6, 4, 3)
    line((1.5, 14), (1.5, 12), (3, 10), (5, 9), (8.5, 9))
    line((8, 12), (10.3, 14), (14.8, 8.8))
    yield tile()

    # Film camera with lens hood, used for the terrain viewport on the overview.
    draw.rounded_rectangle((pt(0.7, 3.3), pt(10.3, 12.7)), radius=1.5 * SCALE, fill=255)
    draw.polygon(
        [pt(11.6, 6.1), pt(15.4, 3.7), pt(15.4, 12.3), pt(11.6, 9.9)], fill=255
    )
    yield tile()


def generate(font_path):
    glyphs = [chr(c) for first, end in RANGES for c in range(first, end)]
    atlas = Image.new("L", (WIDTH * COLS, HEIGHT * 58))
    metrics = bytearray()
    for weight in (450, 620):
        font = ImageFont.truetype(font_path, 14, layout_engine=ImageFont.Layout.BASIC)
        font.set_variation_by_axes([14, weight])
        for glyph in glyphs:
            row, col = divmod(len(metrics), COLS)
            tile = Image.new("L", (WIDTH, HEIGHT))
            ImageDraw.Draw(tile).text((3, 15), glyph, anchor="ls", font=font, fill=255)
            atlas.paste(tile, (col * WIDTH, row * HEIGHT))
            metrics.append(round(font.getlength(glyph)))
    assert len(metrics) == 1792
    shapes = list(icons())
    assert len(shapes) == 44
    for i, tile in enumerate(shapes):
        row, col = divmod(i, COLS)
        atlas.paste(tile, (col * WIDTH, (56 + row) * HEIGHT))
    return metrics + atlas.tobytes()


if __name__ == "__main__":
    sys.stdout.buffer.write(generate(sys.argv[1]))
