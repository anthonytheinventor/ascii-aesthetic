"""Render the sign lettering for the Scenic Drive. Run: uv run --with pillow tools/make_drive_atlas.py

The sheet is 512 x 512, white on black: eight lines of 512 x 64, top to bottom. The shader knows
the order. Every line is stretched to fill its cell. Plain lettering only: no logos or artwork.
"""
import subprocess
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
OUT = Path(__file__).resolve().parent.parent / "ascii-aesthetic@anthonytheinventor/files/ascii-aesthetic@anthonytheinventor" / "scenes" / "scenic-drive.png"
LINES = ["LAKE SHORE", "COVERED BRIDGE", "DUNE", "SCENIC DRIVE", "PICNIC AREA", "9", "OVERLOOK", "13 FT 6 IN"]
PAD = 6
font = ImageFont.truetype(subprocess.check_output(["fc-match", "-f", "%{file}", "DejaVu Sans:style=Bold"], text=True), 160)
sheet = Image.new("L", (512, 512), 0)
for i, text in enumerate(LINES):
    box = font.getbbox(text, anchor="ls")
    im = Image.new("L", (box[2] - box[0] + 8, box[3] - box[1] + 8), 0)
    ImageDraw.Draw(im).text((4 - box[0], 4 - box[1]), text, 255, font=font, anchor="ls")
    im = im.crop(im.getbbox())
    w = min(512 - 2 * PAD, round(im.width * (64 - 2 * PAD) / im.height * 1.5))
    sheet.paste(im.resize((w, 64 - 2 * PAD), Image.LANCZOS), ((512 - w) // 2, i * 64 + PAD))
sheet.convert("RGB").save(OUT)
print("wrote", OUT, sheet.size)
