"""Render the sign lettering for the 1980s mall scene. Run: uv run --with pillow tools/make_mall_atlas.py

Then run tools/make_people.py mall-1980s, which adds the people underneath.
The sheet is 1024 x 512, white on black: 32 lines of 256 x 64, four to a row. The shader knows
these numbers, so keep the order. Every word is stretched to fill its cell, but no further than
WIDEST times its natural width. All of it is made-up generic lettering: no real shop, chain or
mall name, and no logos or artwork.
"""
import subprocess
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
OUT = Path(__file__).resolve().parent.parent / "ascii-aesthetic@anthonytheinventor/files/ascii-aesthetic@anthonytheinventor" / "scenes" / "mall-1980s.png"
LINES = ["RECORDS", "ARCADE", "SHOES", "SALON", "TOYS", "STEREO", "BOOKS", "FASHIONS",          # 0-15 shops; the shader
         "PHOTO", "GIFTS", "JEWELERS", "SPORTS", "VIDEO", "PETS", "CANDY", "JEANS",              #      fits the stock to the word
         "PIZZA", "TACOS", "BURGERS", "PRETZELS", "COOKIES", "ICE CREAM", "HOT DOGS", "ORANGE DRINK",   # 16-23 food court counters
         "FOOD", "COURT", "DEPARTMENT", "STORE", "1 HOUR PHOTO", "DIRECTORY", "SALE", "TOKENS"]  # 24-31 big signs, kiosks
PAD, WIDEST = 5, 1.6
font = ImageFont.truetype(subprocess.check_output(["fc-match", "-f", "%{file}", "DejaVu Sans:style=Bold"], text=True), 160)
sheet = Image.new("L", (1024, 512), 0)
for i, text in enumerate(LINES):
    box = font.getbbox(text, anchor="ls")
    im = Image.new("L", (box[2] - box[0] + 8, box[3] - box[1] + 8), 0)
    ImageDraw.Draw(im).text((4 - box[0], 4 - box[1]), text, 255, font=font, anchor="ls")
    im = im.crop(im.getbbox())
    w, h = 256 - 2 * PAD, 64 - 2 * PAD
    fit = min(w, round(im.width * h / im.height * WIDEST))
    sheet.paste(im.resize((fit, h), Image.LANCZOS), (i % 4 * 256 + PAD + (w - fit) // 2, i // 4 * 64 + PAD))
sheet.convert("RGB").save(OUT)
print("wrote", OUT, sheet.size)
