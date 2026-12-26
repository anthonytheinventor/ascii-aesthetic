"""Check that the graphics chip draws a scene like the software renderer does (a chip can turn bad maths black).
Run only after gputest.py has passed: SCENE=name uv run --with moderngl,pillow,numpy tools/picture_check.py"""
import os, subprocess, sys, tempfile
from pathlib import Path
import numpy as np
HERE = Path(__file__).resolve().parent
TIMES = [3 + i * 27.3 for i in range(110)] + [20000 + i * 31.7 for i in range(10)]
if len(sys.argv) > 1:        # one renderer: draw the scene pass and save it
    src = (HERE / "preview.py").read_text().split("\nout, times = ")[0]
    exec(compile(src, str(HERE / "preview.py"), "exec"), globals())
    out = []
    for t in TIMES:
        draw(t); ctx.finish()
        out.append(np.frombuffer(fb[0].read(components=3, alignment=1), np.uint8).reshape(sizes[0][1], sizes[0][0], 3).copy())
    np.save(sys.argv[1], np.array(out)); sys.exit()
with tempfile.TemporaryDirectory() as d:
    pics = []
    for name, env in (("software", {"SOFTWARE": "1"}), ("chip", {})):
        e = {k: v for k, v in os.environ.items() if k != "SOFTWARE"} | env
        subprocess.run([sys.executable, __file__, f"{d}/{name}.npy"], env=e, check=True, timeout=100, stderr=subprocess.DEVNULL)
        pics.append(np.load(f"{d}/{name}.npy").astype(int))
sw, hw = pics
differ = (np.abs(sw - hw).max(3) > 40).mean((1, 2)); black = ((hw.max(3) < 10) & (sw.max(3) > 40)).mean((1, 2))
print(f"{os.environ.get('SCENE', 'tokyo')}: points that differ, mean {differ.mean():.4f}, worst {differ.max():.4f} at t = {TIMES[int(differ.argmax())]:.1f}; black only on the chip, worst {black.max():.5f}")
ok = differ.mean() < 0.04 and black.max() < 0.001
print("PICTURE OK" if ok else "PICTURE WRONG"); sys.exit(not ok)
