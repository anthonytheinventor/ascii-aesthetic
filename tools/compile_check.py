"""Compile a scene on the real Intel driver without drawing, and print its size.
Run: SCENE=tokyo uv run --with moderngl tools/compile_check.py   Look for "0:0 spills:fills"."""
import os, re, subprocess, sys
from pathlib import Path
D = Path(__file__).resolve().parent.parent / "ascii-aesthetic@anthonytheinventor/files/ascii-aesthetic@anthonytheinventor"
if "INNER" not in os.environ:
    env = {**os.environ, "INNER": "1", "MESA_SHADER_CACHE_DISABLE": "true", "INTEL_DEBUG": "wm,perf"}
    out = subprocess.run([sys.executable, __file__], env=env, capture_output=True, text=True, timeout=120)
    lines = [l[:200] for l in (out.stdout + out.stderr).splitlines() if re.search(r"spill|SIMD8 shader:|SIMD16 shader:|failed to compile|rror", l)]
    sys.exit(print("\n".join(lines) or "no statistics printed") or out.returncode)
import moderngl
tape = re.search(r"const TAPE = `(.*?)`;", (D / "extension.js").read_text(), re.S)[1]
src = (D / "scenes" / (os.environ.get("SCENE", "tokyo") + ".glsl")).read_text()
ctx = moderngl.create_standalone_context(backend="egl", require=330)
ctx.program(vertex_shader="#version 130\nin vec2 p; out vec2 uv; void main(){ uv = p; gl_Position = vec4(p*2.0-1.0,0.0,1.0); }",
    fragment_shader="#version 130\n#define texture2D texture\nuniform sampler2D cogl_sampler0;\nuniform sampler2D cogl_sampler1;\nin vec2 uv; out vec4 o;\n" + src + tape + "\nvoid main(){ o = scene(tape(uv)); }")
