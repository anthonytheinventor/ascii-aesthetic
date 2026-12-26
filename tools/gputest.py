"""Guarded run on the real GPU: small targets first, stops at the first slow draw or kernel-reported hang."""
import subprocess, sys, time
from pathlib import Path
src = (Path(__file__).resolve().parent / "preview.py").read_text().split("out, times = sys.argv")[0]
g = {"__file__": str(Path(__file__).resolve().parent / "preview.py"), "__name__": "p"}
exec(compile(src, "preview.py", "exec"), g)
ctx, ps, vs, fb, tex, signs, atlas, sizes, draw, setu, mgl = (g[k] for k in "ctx ps vs fb tex signs atlas sizes draw setu moderngl".split())
def hangs(): return subprocess.run(["journalctl", "-k", "-b", "--no-pager"], capture_output=True, text=True).stdout.count("GPU HANG")
base = hangs(); print("renderer:", ctx.info["GL_RENDERER"], "| hangs so far:", base, flush=True)
def timed(f, *a):
    t = time.perf_counter(); f(*a); ctx.finish(); ms = (time.perf_counter() - t) * 1000
    if ms > 400: print(f"STOP: a draw took {ms:.0f} ms; hangs now {hangs()}", flush=True); sys.exit(2)
    return ms
def stage(name, runs):
    m = [timed(f, *a) for f, a in runs]
    n = hangs()
    print(f"{name}: {len(m)} draws, mean {sum(m)/len(m):.2f} ms, worst {max(m):.2f} ms, new hangs {n-base}", flush=True)
    if n != base: sys.exit(3)
W, H = sizes[0]
def part(t, x, y, w, h):
    setu(ps[0], u_time=t); fb[0].use(); signs.use(1); fb[0].scissor = (x, y, w, h); vs[0].render(mgl.TRIANGLE_STRIP); fb[0].scissor = None
# the first draw makes the driver compile the shader: judge it by processor time, on 2x2 pixels
w, c = time.perf_counter(), time.process_time(); part(93.0, 0, 0, 2, 2); ctx.finish()
w, c = time.perf_counter() - w, time.process_time() - c; time.sleep(1)
print(f"first 2x2 draw: {w*1000:.0f} ms, of which processor {c*1000:.0f} ms, new hangs {hangs()-base}", flush=True)
if w - c > 0.4 or hangs() != base: sys.exit("STOP: slow for a reason other than compiling")
stage("tiny pieces", [(part, (93.0, x, y, 32, 32)) for y in range(0, H, 32) for x in range(0, W, 64)])
stage("quarter tiles", [(part, (t, x, y, W // 4, H // 4)) for t in (93.0, 212.0) for y in range(0, H, H // 4) for x in range(0, W, W // 4)])
def scene(t): part(t, 0, 0, W, H)
stage("full scene x2", [(scene, (93.0,)), (scene, (93.04,))])
stage("full scene x40", [(scene, (20 + i * 9.7,)) for i in range(40)])
stage("all passes, consecutive frames", [(draw, (93 + i / 24,)) for i in range(240)])
stage("all passes, spread over time", [(draw, (i * 13.7,)) for i in range(400)])
stage("all passes, late times", [(draw, (20000 + i * 7.3,)) for i in range(200)])
print("PASSED")
