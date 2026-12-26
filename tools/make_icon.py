"""Draw the extension's icon: a striped sun made of characters. Run: uv run --with pillow,numpy tools/make_icon.py"""
import subprocess
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
OUT = Path(__file__).resolve().parent.parent / "ascii-aesthetic@anthonytheinventor/files/ascii-aesthetic@anthonytheinventor" / "icon.png"
FONT = subprocess.run(["fc-match", "-f", "%{file}", "JetBrains Mono:bold"], capture_output=True, text=True).stdout
N = 1024
Y, X = np.mgrid[0:N, 0:N] / N


def ramp(t, stops):
    pos, cols = zip(*stops)
    return np.stack([np.interp(t, pos, [c[i] for c in cols]) for i in range(3)], -1)


def text_rows(rows, cw, size):
    """A mask of character rows: (top, height, character) each filling the width."""
    im = Image.new("L", (N, N)); d = ImageDraw.Draw(im); font = ImageFont.truetype(FONT, size)
    for top, height, ch in rows:
        for x in range(cw // 2, N + cw, cw): d.text((x, top + height // 2), ch, 255, font=font, anchor="mm", stroke_width=3, stroke_fill=255)
    return np.asarray(im) / 255


HORIZON, CX, CY, R = 0.70, 0.5, 0.50, 0.335
img = ramp(Y, [(0.0, (18, 10, 52)), (0.40, (70, 18, 110)), (HORIZON, (120, 18, 104)), (HORIZON + 0.001, (22, 10, 58)), (1.0, (10, 6, 34))])
dist = np.hypot(X - CX, Y - CY)
img += (np.exp(-np.maximum(dist - R, 0) * 9) * (Y < HORIZON) * 0.34)[..., None] * np.array([255, 60, 120])

# the sun: rows of characters, thinner and sparser towards the horizon
rows, y = [], int((CY - R) * N) - 6
for ch, h, gap in (("@", 92, 0), ("#", 92, 0), ("%", 88, 10), ("%", 80, 18), ("x", 66, 26), ("=", 44, 34)):
    rows.append((y, h, ch)); y += h + gap
sun = np.clip((R - dist) * N / 2, 0, 1) * (Y < HORIZON)
band = np.zeros((N, N))
for top, h, _ in rows: band[max(top, 0):top + h] = 1
glyph = text_rows(rows, 66, 96) * band
colour = ramp(Y, [(CY - R, (255, 236, 96)), (CY, (255, 150, 74)), (HORIZON, (255, 84, 130))])
a = (sun * (0.62 * band + 0.38 * glyph))[..., None]
img = img * (1 - a) + colour * a
hot = (sun * glyph)[..., None] * 0.45
img = img * (1 - hot) + (colour * 0.45 + 255 * 0.55) * hot

# its light on the ground, broken into dashes
for i, (yy, w, h) in enumerate(((0.738, 9, 0.018), (0.788, 7, 0.022), (0.846, 5, 0.026), (0.908, 3, 0.028))):
    m = (np.abs(X - CX) < w * 0.0645 / 2) * (np.abs(Y - yy) < h / 2) * (np.abs(np.mod((X - CX) / 0.0645 + 0.5, 1) - 0.5) < 0.40)
    img = img * (1 - m[..., None]) + ramp(np.full_like(Y, i / 3), [(0, (255, 84, 170)), (1, (60, 220, 255))]) * m[..., None]
img[(np.abs(Y - HORIZON) < 0.006)] = (120, 240, 255)

im = Image.fromarray(np.clip(img, 0, 255).astype("uint8")).convert("RGB")
im = Image.blend(im, Image.fromarray(np.clip(np.asarray(im) + 0.55 * np.asarray(im.filter(ImageFilter.GaussianBlur(26))), 0, 255).astype("uint8")), 0.6)
mask = Image.new("L", (N, N)); d = ImageDraw.Draw(mask); d.rounded_rectangle((32, 32, N - 33, N - 33), 200, fill=255)
edge = Image.new("L", (N, N)); ImageDraw.Draw(edge).rounded_rectangle((32, 32, N - 33, N - 33), 200, outline=110, width=12)
im.paste((190, 150, 255), mask=edge); im.putalpha(mask)
im.resize((256, 256), Image.LANCZOS).save(OUT, optimize=True); print("wrote", OUT)
