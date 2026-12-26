"""Render one scene as a looping WebP animation for the README. The processor does all the drawing.
Run: SCENE=tokyo uv run --with moderngl,pillow,numpy tools/make_animation.py docs/tokyo.webp

Without a start time it uses the one in STARTS. The scenes never repeat, so the last second fades
into the second before the start, and the loop has no jump. Options: --start, --seconds, --fps,
--columns (characters across), --quality.
"""
import argparse, os, sys
from pathlib import Path
os.environ["SOFTWARE"] = "1"   # preview.py then refuses to draw on the graphics chip
STARTS = {"tokyo": 160, "detroit": 119, "tunnel-of-trees": 745, "scenic-drive": 17.5, "snowy-suburb": 505, "mall-1980s": 85, "magic-waterfall": 54, "northern-lights": 18.5, "back-seat": 20, "dune-sunset": 84, "solar-system": 17, "enchanted-forest": 22.5}
scene_name = os.environ.setdefault("SCENE", "tokyo")
a = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
a.add_argument("out", type=Path)
a.add_argument("--start", type=float, default=STARTS.get(scene_name, 20))
a.add_argument("--seconds", type=float, default=5)
a.add_argument("--fps", type=int, default=12)
a.add_argument("--columns", type=int, default=132)
a.add_argument("--quality", type=int, default=45, help="0 to 100")
a = a.parse_args()

# the drawing code is the part of preview.py above its command line, at a smaller size
size = f"{a.columns * 6}, {round(a.columns * 6 * 9 / 16 / 12) * 12}"
preview = Path(__file__).resolve().parent / "preview.py"
src = preview.read_text().split("\nout, times = ")[0]
assert "SW, SH, CW, CH = 1366, 768," in src, "preview.py has changed: set its picture size here"
g = {"__file__": str(preview), "__name__": "preview"}
exec(compile(src.replace("SW, SH, CW, CH = 1366, 768,", f"SW, SH, CW, CH = {size},"), str(preview), "exec"), g)
Image = g["Image"]

def picture(t):
    g["draw"](t)
    return Image.frombytes("RGB", g["sizes"][2], g["fb"][2].read(components=3, alignment=1))

count, fade = round(a.seconds * a.fps), a.fps
shots = [picture(a.start + (i - fade) / a.fps) for i in range(count + fade)]
lead, frames = shots[:fade], shots[fade:]
for i in range(fade):
    k = count - fade + i
    frames[k] = Image.blend(frames[k], lead[i], (i + 1) / (fade + 1))

a.out.parent.mkdir(parents=True, exist_ok=True)
frames[0].save(a.out, save_all=True, append_images=frames[1:], duration=round(1000 / a.fps), loop=0, quality=a.quality, method=6)
print(f"{a.out}: {scene_name} from t = {a.start:g}, {a.seconds:g} s at {a.fps} fps, "
      f"{frames[0].width}x{frames[0].height}, {a.out.stat().st_size / 1e6:.2f} MB, drawn by {g['ctx'].info['GL_RENDERER']}")
