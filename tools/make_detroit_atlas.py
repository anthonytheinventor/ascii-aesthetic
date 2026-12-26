"""Render the sign lettering for the Detroit scene. Run: uv run --with pillow tools/make_detroit_atlas.py

The sheet is 1024 x 1024, white on black:
  lines 0-47   256 x 64 each, four to a row, in the top three quarters. The shader knows these
               numbers, so keep the order. Lines 2n and 2n+1 below 16 are the two words of a name.
  columns 0-31 32 x 256 each, along the bottom. Words read downwards: 0-7 short, 8-15 longer,
               16 the three letters on the Fox Theatre.
Every word is stretched to fill its cell, so the shader only has to know the cell.
Then run tools/make_people.py detroit, which adds the people underneath.
Place names are plain lettering only: no logos or brand artwork.
"""
import subprocess
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
OUT = Path(__file__).resolve().parent.parent / "ascii-aesthetic@anthonytheinventor/files/ascii-aesthetic@anthonytheinventor" / "scenes" / "detroit.png"
LINES = ["SHINOLA", "HOTEL", "LITTLE", "CAESARS", "MICHIGAN", "CENTRAL",                                 # 0-5 places
         "WINE", "BAR", "MODERN", "DESIGN", "FINE", "WATCHES", "COFFEE", "ROASTERS", "OYSTER", "HOUSE",  # 6-15 shop names
         "ATELIER", "GALLERY", "BISTRO", "FLORIST", "DENIM", "BOOKS", "BAKERY", "VINYL",                 # 16-23 shop words
         "WOODWARD", "MICHIGAN AVE", "TONIGHT", "LIVE MUSIC",                                             # 24-27 street signs, marquee
         "HUNTINGTON", "PLACE", "HUDSON'S", "ARENA", "FOX THEATRE", "DETROIT", "FOX"]                     # 28-34 places
DOWN = ["JAZZ", "HOTEL", "CAFE", "CLUB", "LOFT", "WINE", "GRILL", "SUSHI",
        "SHINOLA", "DETROIT", "GALLERY", "ATELIER", "COFFEE", "LOUNGE", "BISTRO", "THEATRE", "FOX"]
PAD = 4
def fc(q): return subprocess.check_output(["fc-match", "-f", "%{file}", q], text=True)
font = ImageFont.truetype(fc("DejaVu Sans:style=Bold"), 160)
def word(text, w, h, widest=1.7):
    """The word as an image w x h: full height, and as wide as the cell unless that would stretch it too far."""
    box = font.getbbox(text, anchor="ls")
    im = Image.new("L", (box[2] - box[0] + 8, box[3] - box[1] + 8), 0)
    ImageDraw.Draw(im).text((4 - box[0], 4 - box[1]), text, 255, font=font, anchor="ls")
    im = im.crop(im.getbbox())
    fit = min(w, round(im.width * h / im.height * widest))
    out = Image.new("L", (w, h), 0)
    out.paste(im.resize((fit, h), Image.LANCZOS), ((w - fit) // 2, 0))
    return out
sheet = Image.new("L", (1024, 1024), 0)
for i, text in enumerate(LINES):
    sheet.paste(word(text, 256 - 2 * PAD, 64 - 2 * PAD), (i % 4 * 256 + PAD, i // 4 * 64 + PAD))
for i, text in enumerate(DOWN):
    step = (256 - 2 * PAD) / len(text)
    for j, ch in enumerate(text):
        sheet.paste(word(ch, 32 - 2 * PAD, round(step) - 4, 1.0), (32 * i + PAD, 768 + PAD + round(j * step) + 2))
sheet.convert("RGB").save(OUT)
print("wrote", OUT, sheet.size)
