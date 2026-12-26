"""Render the two font atlases. Run: uv run --with pillow,numpy tools/make_atlas.py"""
import subprocess, sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFont
OUT = Path(__file__).resolve().parent.parent / "ascii-aesthetic@anthonytheinventor/files/ascii-aesthetic@anthonytheinventor"
def fc(q): return subprocess.check_output(["fc-match", "-f", "%{file}|%{index}", q], text=True).split("|")
CW, CH = 6, 12
S = 8
mono = ImageFont.truetype(fc("JetBrains Mono:style=Bold")[0], 10 * S)
def glyph(ch):
    im = Image.new("L", (CW * S, CH * S), 0)
    ImageDraw.Draw(im).text((CW * S / 2, 9.4 * S), ch, 255, font=mono, anchor="ms")
    return im.resize((CW, CH), Image.BOX)
def block(bits):
    im = Image.new("L", (CW, CH), 0); d = ImageDraw.Draw(im)
    for i in range(6):
        if bits >> i & 1: x, y = i % 2 * 3, i // 2 * 4; d.rectangle((x, y, x + 2, y + 3), fill=255)
    return im
cand = [chr(c) for c in range(33, 127)] + list("─│┌┐└┘├┤┬┴┼╱╲╳═║•■▪")
feats = {}
for ch in cand:
    a = np.asarray(glyph(ch), float) / 255
    feats[ch] = np.array([a[r*4:r*4+4, c*3:c*3+3].mean() for r in range(3) for c in range(2)])
mx = max(f.max() for f in feats.values())
glyphs, names = [], []
for bits in range(64):
    t = np.array([bits >> i & 1 for i in range(6)], float)
    if bits == 0: glyphs.append(glyph(" ")); names.append(" "); continue
    best = min(cand, key=lambda ch: ((np.clip(feats[ch] / 0.55, 0, 1) - t) ** 2).sum())
    # mix the matched letter with its solid quadrants so shapes stay crisp but typed
    g = np.maximum(np.asarray(glyph(best), float), np.asarray(block(bits), float) * 0.42)
    glyphs.append(Image.fromarray(g.astype("uint8"))); names.append(best)
for ch in " .`:-~;=+*xo%#&@": glyphs.append(glyph(ch)); names.append(ch)
for ch in "*•'*": glyphs.append(glyph(ch)); names.append(ch)
sheet = Image.new("L", (16 * CW, 6 * CH), 0)
for i, g in enumerate(glyphs): sheet.paste(g, (i % 16 * CW, i // 16 * CH))
sheet.convert("RGB").save(OUT / "glyphs.png")
print("shapes:", "".join(names[:64]))
# four-character sign words, read downwards
words = ["東京夢幻", "酒場寿司", "喫茶電気", "薬局中華", "カラオケ", "ラーメン", "ネオン街", "未来都市"]
f, idx = fc("Noto Sans CJK JP:style=Black")
cjk = ImageFont.truetype(f, 58, index=int(idx))
sheet = Image.new("L", (8 * 64, 4 * 64), 0); d = ImageDraw.Draw(sheet)
for i, ch in enumerate("".join(words)): d.text((i % 8 * 64 + 32, i // 8 * 64 + 32), ch, 255, font=cjk, anchor="mm")
sheet.convert("RGB").save(OUT / "signs.png")
