"""Render off-screen on the GPU. Run: uv run --with moderngl,pillow,numpy tools/preview.py OUT.png [times...]"""
import os, sys, time
from pathlib import Path
if os.environ.get("SOFTWARE") == "1": os.environ["LIBGL_ALWAYS_SOFTWARE"] = "1"
import moderngl
from PIL import Image
D = Path(__file__).resolve().parent.parent / "ascii-aesthetic@anthonytheinventor/files/ascii-aesthetic@anthonytheinventor"
SW, SH, CW, CH = 1366, 768, 6, 12
cols, rows = -(-SW // CW), -(-SH // CH)
ctx = moderngl.create_standalone_context(backend="egl", require=330)
# SOFTWARE=1: refuse to run unless the processor does the drawing, and skip the timing
SOFTWARE = os.environ.get("SOFTWARE") == "1"
if SOFTWARE and "llvmpipe" not in ctx.info["GL_RENDERER"]: sys.exit("Not software rendering: " + ctx.info["GL_RENDERER"])
VS = "#version 130\nin vec2 p; out vec2 uv; void main(){ uv = p; gl_Position = vec4(p*2.0-1.0,0.0,1.0); }"
def prog(name, fn):
    src = (D / f"{name}.glsl").read_text()
    return ctx.program(vertex_shader=VS, fragment_shader="#version 130\n#define texture2D texture\nuniform sampler2D cogl_sampler0;\nuniform sampler2D cogl_sampler1;\nin vec2 uv; out vec4 o;\nvec4 src(vec2 p) { return texture(cogl_sampler0, p); }\n" + src + f"\nvoid main(){{ o = {fn}(uv); }}")
quad = ctx.buffer(__import__("struct").pack("8f", 0, 0, 1, 0, 0, 1, 1, 1))
ps = [prog("scenes/" + os.environ.get("SCENE", "tokyo"), "scene"), prog("cells", "cells"), prog("glyphs", "glyphs")]
vs = [ctx.vertex_array(p, [(quad, "2f", "p")]) for p in ps]
OWN = "scenes/" + os.environ.get("SCENE", "tokyo") + ".png"
def load(n, near):
    im = Image.open(D / n).convert("RGB"); t = ctx.texture(im.size, 3, im.tobytes(), alignment=1)
    t.filter = (moderngl.NEAREST,) * 2 if near else (moderngl.LINEAR,) * 2; return t
signs, atlas = load(OWN if (D / OWN).exists() else "signs.png", False), load("glyphs.png", True)
sizes = [(cols * 2, rows * 3), (cols, rows), (cols * CW, rows * CH)]
tex = [ctx.texture(s, 4) for s in sizes]; fb = [ctx.framebuffer([t]) for t in tex]
def setu(p, **k):
    for n, v in k.items():
        if n in p: p[n].value = v
for p in ps: setu(p, cogl_sampler0=0, cogl_sampler1=1, u_aspect=cols * CW / (rows * CH), u_cells=(cols, rows), u_dim=1.0, u_petals=next((v for k, v in (("none", 0.0), ("snow", 2.0), ("leaves", 3.0), ("quiet snow", 4.0), ("summer", 5.0)) if f"// drift: {k}\n" in (D / OWN).with_suffix(".glsl").read_text()), 1.0))
def draw(t, q=None):
    for i, p in enumerate(ps):
        setu(p, u_time=t); fb[i].use()
        if i: tex[i - 1].use(0)
        (signs if i == 0 else atlas).use(1)
        if q:
            with q[i]: vs[i].render(moderngl.TRIANGLE_STRIP)
        else: vs[i].render(moderngl.TRIANGLE_STRIP)
out, times = sys.argv[1], [float(a) for a in sys.argv[2:]] or [20.0]
ims = []
for t in times:
    draw(t); ims.append(Image.frombytes("RGB", sizes[2], fb[2].read(components=3)).crop((0, 0, SW, SH)))
if len(ims) == 1: ims[0].save(out)
else:
    n = 2; h = -(-len(ims) // n); s = Image.new("RGB", (SW * n, SH * h))
    for i, im in enumerate(ims): s.paste(im, (i % n * SW, i // n * SH))
    s.save(out)
if SOFTWARE: sys.exit(print(ctx.info["GL_RENDERER"]))
qs = [ctx.query(time=True) for _ in ps]; tot = [0, 0, 0]
for i in range(60):
    draw(100 + i * 1.7, qs)
    for j in range(3): tot[j] += qs[j].elapsed / 60e6
print(ctx.info["GL_RENDERER"], f"{cols}x{rows} cells; GPU ms per frame: scene {tot[0]:.2f} cells {tot[1]:.2f} glyphs {tot[2]:.2f} total {sum(tot):.2f}")

ctx.finish(); a = time.perf_counter()
for i in range(200): draw(100 + i * 1.7)
ctx.finish(); print(f"wall clock, 200 frames: {(time.perf_counter() - a) * 5:.2f} ms per frame")
