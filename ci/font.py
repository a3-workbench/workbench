"""Regenerate the ASCII atlas with Pillow and DejaVu Sans Mono 2.37."""

import sys

from PIL import Image, ImageDraw, ImageFont

font = ImageFont.truetype(sys.argv[1], 13)
strip = Image.new("L", (95 * 8, 16))
draw = ImageDraw.Draw(strip)
for i in range(95):
    draw.text((8 * i, 12), chr(i + 32), font=font, anchor="ls", fill=255)
sys.stdout.buffer.write(strip.tobytes())
