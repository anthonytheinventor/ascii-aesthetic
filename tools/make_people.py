"""Draw the people of a scene into the lower part of its picture sheet, under the lettering.
Run after the tool that draws the lettering: uv run --with moderngl,pillow,numpy tools/make_people.py mall-1980s|tokyo|detroit
Each cell is 96x128: the figure at 64x128, then at half, quarter and eighth size beside it.
Mall: six people, for each 20 steps of the walk from three sides; then standing and sitting.
Streets: five people who walk towards us, then five who walk away, for each 20 steps from three sides.
The scene adds the colours."""
import os, struct, sys
from pathlib import Path
os.environ["LIBGL_ALWAYS_SOFTWARE"] = "1"
import moderngl, numpy as np
from PIL import Image
HERE = Path(__file__).resolve().parent
SCENE = sys.argv[1]
OUT = HERE.parent / f"ascii-aesthetic@anthonytheinventor/files/ascii-aesthetic@anthonytheinventor/scenes/{SCENE}.png"
COLS, STEPS, SS = 21, 20, 4
TOP, WIDE, LETTERS = {"mall-1980s": (512, 1024, OUT), "detroit": (1024, 1024, OUT), "tokyo": (256, 512, HERE.parent / "ascii-aesthetic@anthonytheinventor/files/ascii-aesthetic@anthonytheinventor/signs.png")}[SCENE]
#          fem  vol   len  open tee skirt bag warm
PEOPLE = [(1, 1.00, 1.00, 1, 0, 0, 1, 0), (1, 0.25, 1.00, 0, 0, 0, 0, 0), (1, 0.85, 0.35, 0, 0, 1, -1, 1),
          (0, 0.12, 0.00, 0, 0, 0, 0, 0), (0, 0.15, 0.70, 1, 0, 0, 0, 0), (0, 0.90, 0.00, 0, 1, 0, 1, 0)]
R = np.radians
# (yaw, stride, sit, table): seen from the front, more from the side, and from behind; then the still ones
WALKS = [(R(-10), 0.32, 0, 0), (R(-34), 0.32, 0, 0), (R(168), 0.32, 0, 0)]
STILLS = [(R(-8), 0, 0, 0), (R(172), 0, 0, 0), (R(-62), 0, 0, 0), (R(-12), 0, 1, 0), (R(-78), 0, 1, 1)]
SHIFT = 0.22        # those at a table lean out of the middle of their cell
# the streets: what differs from a man with short hair, a plain top and trousers
STREETS = {
 "tokyo": ([dict(u_suit=1, g_bag=-1, u_case=1), dict(g_fem=1, g_vol=.2, g_len=1, g_skirt=1, g_open=1, g_bag=-1, u_case=1, u_arm=1), dict(g_fem=1, g_vol=.25, g_len=.3, u_coat=1, u_scarf=1, u_arm=2),
            dict(g_vol=.35, g_len=.3, u_pack=1, g_open=1), dict(g_fem=1, g_vol=.2, g_len=.25, g_skirt=1, u_scarf=1, g_bag=1)],
           [dict(u_suit=1, g_bag=-1, u_case=1, u_arm=2), dict(g_fem=1, g_vol=.2, g_len=1, u_coat=1, g_bag=1, u_case=1), dict(g_vol=.35, g_len=.3, u_pack=1),
            dict(u_coat=1, u_scarf=1, g_bag=1, u_case=1), dict(g_fem=1, g_vol=.25, g_len=.3, g_skirt=1, g_bag=-1)]),
 "detroit": ([dict(g_fem=1, g_vol=.25, g_len=1, u_puff=1, u_hat=1, u_scarf=1, u_arm=3), dict(u_coat=1, u_scarf=1, g_bag=1, u_case=1), dict(u_puff=1, u_hat=1, u_arm=1),
              dict(g_fem=1, g_vol=.7, g_len=1, u_coat=1, u_scarf=1, g_bag=1), dict(g_vol=.8, u_pack=1, g_open=1, u_scarf=1)],
             [dict(u_puff=1, u_hat=1, g_bag=-1), dict(g_fem=1, g_vol=.25, g_len=1, u_coat=1, u_hat=1, g_bag=1), dict(u_coat=1, u_scarf=1),
              dict(g_fem=1, g_vol=1, g_len=.6, u_puff=1, u_scarf=1, g_bag=1, u_case=1), dict(u_hat=1, u_pack=1)])}
TOWARDS, AWAY = [(R(a), 0.32, 0, 0) for a in (-10, -28, -46)], [(R(a), 0.32, 0, 0) for a in (170, 152, 134)]
CLOTHES = ("g_fem", "g_vol", "g_len", "g_open", "g_tee", "g_skirt", "g_bag", "u_warm", "u_coat", "u_hat", "u_scarf", "u_suit", "u_pack", "u_case", "u_plain", "u_puff", "u_arm")
ctx = moderngl.create_standalone_context(backend="egl", require=330)
if "llvmpipe" not in ctx.info["GL_RENDERER"]: sys.exit("Not software rendering: " + ctx.info["GL_RENDERER"])
src = (HERE / "people.glsl").read_text(); i = src.index("#version")
p = ctx.program(vertex_shader="#version 330\nin vec2 p; out vec2 uv; void main(){ uv = p; gl_Position = vec4(p*2.0-1.0,0.0,1.0); }", fragment_shader=src[i:])
va = ctx.vertex_array(p, [(ctx.buffer(struct.pack("8f", 0, 0, 1, 0, 0, 1, 1, 1)), "2f", "p")])
W, H = 64 * SS, 128 * SS
fb = ctx.framebuffer([ctx.texture((W, H), 4)])
def draw(person, ph, view):
    vals = dict.fromkeys(CLOTHES, 0) | (person if isinstance(person, dict) else dict(zip(CLOTHES, person))) | dict(zip(("u_yaw", "u_am", "u_sit", "u_tab"), view)) | {"u_ph": ph, "u_off": SHIFT * view[3]}
    if view[2]: vals["g_skirt"] = 0
    if not view[1]: vals["g_bag"] = 0
    for k, v in vals.items():
        if k in p: p[k].value = float(v)
    fb.use(); va.render(moderngl.TRIANGLE_STRIP)
    return np.frombuffer(fb.read(components=3, alignment=1), np.uint8).reshape(H, W, 3)
def shrink(a, n):
    """n x n samples to one: the commonest stuff wins, and a third of a cell is enough to be there"""
    h, w = a.shape[0] // n, a.shape[1] // n
    b = a.reshape(h, n, w, n, 3).transpose(0, 2, 1, 3, 4).reshape(h, w, n * n, 3).astype(np.float32)
    m = np.rint(b[..., 1] / 17).astype(int)
    cnt = np.stack([(m == k).sum(2) for k in range(1, 12)], -1)
    solid = cnt.sum(-1) >= 0.34 * n * n
    best = cnt.argmax(-1) + 1
    same = m == best[..., None]; k = np.maximum(same.sum(2), 1)
    out = np.zeros((h, w, 3), np.uint8)
    out[..., 0] = ((b[..., 0] * same).sum(2) / k).round(); out[..., 2] = ((b[..., 2] * same).sum(2) / k).round()
    out[..., 1] = best * 17
    out[~solid] = 0
    halo = ~solid & ((m == 13).sum(2) + cnt.sum(-1) >= 0.5 * n * n)
    out[halo] = (0, 13 * 17, 0)
    return out
cells = [(pp, 2 * np.pi * s / STEPS, v) for pp in PEOPLE for v in WALKS for s in range(STEPS)] + [(pp, 0.6, v) for pp in PEOPLE for v in STILLS]
if SCENE in STREETS:
    cells = [(pp | {"u_plain": 1}, 2 * np.pi * s / STEPS, v) for people, views in zip(STREETS[SCENE], (TOWARDS, AWAY)) for pp in people for v in views for s in range(STEPS)]
rows = -(-len(cells) // COLS)
sheet = np.zeros((TOP + rows * 128, 2048, 3), np.uint8)
sheet[:TOP, :WIDE] = np.asarray(Image.open(LETTERS).convert("RGB"))[:TOP, :WIDE]
pick = [int(a) for a in os.environ.get("ONLY", "").split(",") if a]
for c, (pp, ph, v) in enumerate(cells):
    if pick and c not in pick: continue
    a = draw(pp, ph, v); y, x = TOP + c // COLS * 128, c % COLS * 96
    sheet[y:y+128, x:x+64] = shrink(a, SS); sheet[y:y+64, x+64:x+96] = shrink(a, SS*2)
    sheet[y+64:y+96, x+64:x+80] = shrink(a, SS*4); sheet[y+64:y+80, x+80:x+88] = shrink(a, SS*8)
out = Path(sys.argv[2]) if len(sys.argv) > 2 else OUT
Image.fromarray(sheet).save(out, optimize=True)
print(out.name, sheet.shape, len(cells), "cells", out.stat().st_size, "bytes")
