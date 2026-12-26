"""Render the sign lettering for the Tunnel of Trees scene. Run: uv run --with pillow tools/make_trees_atlas.py

The sheet is 512 x 256, white on black: four lines of 512 x 64, top to bottom. The shader knows
the order. Every word is stretched to fill its line. Plain lettering only: no logos or artwork.
"""
import subprocess
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
OUT = Path(__file__).resolve().parent.parent / "ascii-aesthetic@anthonytheinventor/files/ascii-aesthetic@anthonytheinventor" / "scenes" / "tunnel-of-trees.png"
LINES = ["TRILLIUM", "WOODS", "COFFEE", "TRILLIUM WOODS COFFEE"]
PAD = 6
font = ImageFont.truetype(subprocess.check_output(["fc-match", "-f", "%{file}", "DejaVu Sans:style=Bold"], text=True), 160)
sheet = Image.new("L", (512, 256), 0)
for i, text in enumerate(LINES):
    box = font.getbbox(text, anchor="ls")
    im = Image.new("L", (box[2] - box[0] + 8, box[3] - box[1] + 8), 0)
    ImageDraw.Draw(im).text((4 - box[0], 4 - box[1]), text, 255, font=font, anchor="ls")
    sheet.paste(im.crop(im.getbbox()).resize((512 - 2 * PAD, 64 - 2 * PAD), Image.LANCZOS), (PAD, i * 64 + PAD))
sheet.convert("RGB").save(OUT)
print("wrote", OUT, sheet.size)
