"""Model the shore of the sunset scene and store its surfaces. Run: uv run --with moderngl --with pillow --with numpy tools/make_overlook.py

The view is from the top of a dune, 137 m above a lake, looking south-west along the shore:
past a wooded headland and a wide bay to a far point. The viewer never moves, so the land is worked
out once, here, in software. The sheet holds two pictures of 1040 x 440, one above the other: the direction
each surface faces, then what it is made of (red, number x 8, plus three finer bits of the distance), how open it is
to light (green) and how far away it is (blue). 0 is sky or water. The scene lights it live.
"""
import os
from pathlib import Path
os.environ["LIBGL_ALWAYS_SOFTWARE"] = "1"
import moderngl, numpy as np
from PIL import Image
W, H = 1040, 440
OUT = Path(__file__).resolve().parent.parent / "ascii-aesthetic@anthonytheinventor/files/ascii-aesthetic@anthonytheinventor" / "scenes" / "dune-sunset.png"
VS = "#version 330\nvoid main(){ gl_Position = vec4(vec2(gl_VertexID & 1, gl_VertexID >> 1) * 4.0 - 1.0, 0.0, 1.0); }"
FS = r"""#version 330
layout(location=0) out vec4 o0; layout(location=1) out vec4 o1;
const vec3 CAM = vec3(0.0, 138.45, 0.0); const float F = 0.85, HZ = 0.075;
float h2(vec2 p){ vec3 q = fract(vec3(p.xyx)*0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x+q.y)*q.z); }
float vn(vec2 p){ vec2 i = floor(p), f = fract(p); f = f*f*(3.0-2.0*f); return mix(mix(h2(i), h2(i+vec2(1,0)), f.x), mix(h2(i+vec2(0,1)), h2(i+vec2(1,1)), f.x), f.y); }
float fbm(vec2 p){ return 0.5*vn(p) + 0.25*vn(p*2.03+7.0) + 0.125*vn(p*4.1+3.0) + 0.0625*vn(p*8.3); }
float smin(float a, float b, float k){ float h = clamp(0.5 + 0.5*(b-a)/k, 0.0, 1.0); return mix(b, a, h) - k*h*(1.0-h); }
float ss(float a, float b, float x){ return smoothstep(a, b, x); }
// how far west the water's edge lies, u metres to the south. The scene has the same.
float shore(float u){
    return 227.0 - 260.0*ss(100.0, 1100.0, u) + 1500.0*ss(1200.0, 4300.0, u) + 200.0*ss(6500.0, 9000.0, u) + 3500.0*ss(8800.0, 14300.0, u)
         + 6000.0*ss(14000.0, 18600.0, u) - 9000.0*ss(18800.0, 23000.0, u);
}
float top(float u){
    return 137.0 - 34.0*ss(3.0, 70.0, u) - 26.0*ss(70.0, 420.0, u) - 52.0*ss(500.0, 2000.0, u) + 104.0*ss(2300.0, 4000.0, u) - 108.0*ss(6500.0, 8600.0, u) + 62.0*ss(14500.0, 16600.0, u) - 48.0*ss(17200.0, 18500.0, u);
}
vec2 land(vec2 xz, float t){                                 // height, what it is
    float u = 0.70711*(xz.y - xz.x), w = 0.70711*(xz.y + xz.x);
    float s = (shore(u + 40.0) - shore(u - 40.0))/80.0, d = (shore(u) - w)/sqrt(1.0 + s*s);
    if (d < -3.0) return vec2(-1.0, 0.0);
    float near = ss(60.0, 14.0, length(xz)), far = ss(200.0, 2500.0, t);
    // gullies and slumps in the sand
    float gul = (fbm(vec2(u/46.0, d/260.0)) - 0.46)*46.0 + (fbm(vec2(u/9.0, d/60.0 + 9.0)) - 0.46)*7.0*(1.0 - far);
    float face = 0.045*min(d, 24.0) + 0.70*max(d - 24.0 + gul*ss(24.0, 70.0, d)*(1.0 - near), 0.0);
    float H = top(u), y, m = 1.0;
    float dune = (fbm(xz/38.0) - 0.45)*9.0*(1.0 - near) + (fbm(xz/5.0) - 0.45)*0.5 + ss(300.0, 1500.0, d)*26.0*fbm(xz/900.0 + 4.0);
    y = smin(face, H + dune, 5.0);
    // woods on the tops, and patches of scrub on the face
    float edge = (H + 24.0*0.7)/0.70, wood = ss(24.0, 60.0, d - edge + 90.0*(fbm(xz/120.0) - 0.42))*ss(160.0, 420.0, length(xz));
    if (H < 60.0) wood = max(wood, ss(50.0, 80.0, d));
    if (wood > 0.3) { y += wood*(7.0 + 9.0*vn(xz/(7.0 + t*0.0035)) + 5.0*vn(xz/(19.0 + t*0.008))); m = 2.0; }
    else if (fbm(vec2(u/30.0, d/50.0) + 20.0) > 0.56 && d > 40.0) { m = 3.0; y += 0.9*vn(xz*1.7); }
    return vec2(y, m);
}
float cap(vec3 p, vec3 a, vec3 b, float ra, float rb){ vec3 d = b-a; float h = clamp(dot(p-a, d)/dot(d, d), 0.0, 1.0); return length(p-a-d*h) - mix(ra, rb, h); }
float el(vec3 p, vec3 r){ float k0 = length(p/r), k1 = length(p/(r*r)); return k0*(k0-1.0)/max(k1, 1e-4); }
// two people standing in the sand at the edge, close together, looking out
const vec2 AT = vec2(3.3, 8.6); float ground;
float couple(vec3 p){
    vec3 q = p - vec3(AT.x, ground, AT.y); q.xz = mat2(0.94, 0.34, -0.34, 0.94)*q.xz;
    if (length(q - vec3(0, 0.9, 0)) > 2.0) return length(q - vec3(0, 0.9, 0)) - 1.6;
    vec3 a = q - vec3(0.22, 0.0, 0.02);
    float h = el(a - vec3(0, 1.665, 0.02), vec3(0.082, 0.112, 0.098));
    h = min(h, cap(a, vec3(0, 1.45, 0), vec3(0, 1.58, 0), 0.055, 0.05));
    float t = smin(cap(a, vec3(-0.15, 1.40, 0), vec3(0.15, 1.40, 0), 0.075, 0.075), el(a - vec3(0, 1.12, 0), vec3(0.200, 0.34, 0.130)), 0.10);
    t = min(t, min(cap(a, vec3(0.19, 1.38, 0), vec3(0.27, 1.10, -0.02), 0.055, 0.048), cap(a, vec3(0.27, 1.10, -0.02), vec3(0.23, 0.84, 0.05), 0.045, 0.045)));
    t = min(t, min(cap(a, vec3(-0.19, 1.38, 0), vec3(-0.34, 1.20, -0.08), 0.055, 0.050), cap(a, vec3(-0.34, 1.20, -0.08), vec3(-0.52, 1.24, -0.14), 0.045, 0.045)));
    t = min(t, min(cap(a, vec3(-0.08, 0.90, 0), vec3(-0.11, -0.05, -0.03), 0.095, 0.06), cap(a, vec3(0.08, 0.90, 0), vec3(0.13, -0.05, 0.05), 0.095, 0.06)));
    h = min(h, t);
    a = q - vec3(-0.20, 0.0, 0.0); a.x -= 0.20*max(a.y - 1.2, 0.0);
    h = min(h, el(a - vec3(0.02, 1.535, 0.01), vec3(0.088, 0.112, 0.100))); h = min(h, el(a - vec3(0.01, 1.41, -0.055), vec3(0.092, 0.150, 0.060)));
    t = smin(cap(a, vec3(-0.12, 1.27, 0), vec3(0.12, 1.27, 0), 0.068, 0.068), el(a - vec3(0, 1.00, 0), vec3(0.160, 0.33, 0.120)), 0.09);
    t = smin(t, cap(a, vec3(0, 0.92, 0), vec3(0, 0.52, 0), 0.145, 0.190), 0.08);
    t = min(t, min(cap(a, vec3(-0.15, 1.26, 0), vec3(-0.23, 1.00, 0.0), 0.048, 0.042), cap(a, vec3(-0.23, 1.00, 0.0), vec3(-0.20, 0.78, 0.05), 0.040, 0.036)));
    t = min(t, min(cap(a, vec3(-0.06, 0.6, 0), vec3(-0.07, -0.05, 0), 0.055, 0.045), cap(a, vec3(0.06, 0.6, 0), vec3(0.07, -0.05, 0), 0.055, 0.045)));
    return min(h, t);
}
void main(){
    vec2 q = (gl_FragCoord.xy - vec2(1040.0, 440.0)*0.5)/400.0; q.y = -q.y;       // the first row read back is the top
    vec3 rd = normalize(vec3(q.x, q.y - HZ, F));
    float t = 0.4, tl = 1e6; vec3 p; float m = 0.0;
    for (int i = 0; i < 2600; i++) {
        p = CAM + rd*t; if (p.y > 190.0 && rd.y >= 0.0 || t > 42000.0 || p.y < 0.0) break;
        float h = p.y - land(p.xz, t).x;
        if (h < 0.0005*t) { tl = t; m = land(p.xz, t).y; break; }
        t += max(h*0.38, 0.0006*t);
    }
    ground = land(AT, 9.0).x - 0.03;
    float tb = 0.5; bool hit = false;
    for (int i = 0; i < 400; i++) { float d = couple(CAM + rd*tb); if (d < 0.0012) { hit = true; break; } tb += d*0.8; if (tb > 60.0) break; }
    vec3 n = vec3(0, 1, 0); float ao = 1.0; t = tl;
    if (hit && tb < tl) {
        t = tb; p = CAM + rd*t; m = 5.0; vec2 e = vec2(0.002, 0);
        n = normalize(vec3(couple(p+e.xyy)-couple(p-e.xyy), couple(p+e.yxy)-couple(p-e.yxy), couple(p+e.yyx)-couple(p-e.yyx)));
        ao = clamp(0.3 + 0.7*couple(p + n*0.25)/0.25, 0.0, 1.0);
    } else if (m > 0.5) {
        p = CAM + rd*t; float s = max(0.05, t*0.0018); vec2 e = vec2(s, 0);
        n = normalize(vec3(land(p.xz-e.xy, t).x-land(p.xz+e.xy, t).x, 2.0*s, land(p.xz-e.yx, t).x-land(p.xz+e.yx, t).x));
        float a = 0.0; for (int i = 0; i < 8; i++) { float an = float(i)*0.785; a += clamp((land(p.xz + s*6.0*vec2(cos(an), sin(an)), t).x - p.y)/(s*6.0), 0.0, 1.0); }
        ao = 1.0 - a/8.0;
    }
    float z = floor(clamp(log2(max(t, 0.4)/0.4)/17.0, 0.0, 0.9999)*2048.0);
    o0 = vec4(n*0.5 + 0.5, 1.0);
    o1 = vec4((m*8.0 + mod(z, 8.0) + 0.02)/255.0, ao, (floor(z/8.0) + 0.02)/255.0, 1.0);
}"""
ctx = moderngl.create_standalone_context(backend="egl")
assert "llvmpipe" in ctx.info["GL_RENDERER"], ctx.info["GL_RENDERER"]
prog = ctx.program(vertex_shader=VS, fragment_shader=FS)
fbo = ctx.framebuffer([ctx.texture((W, H), 4), ctx.texture((W, H), 4)])
fbo.use(); ctx.vertex_array(prog, []).render(moderngl.TRIANGLE_STRIP, 4)
sheet = np.concatenate([np.frombuffer(fbo.read(components=3, attachment=i, alignment=1), "u1").reshape(H, W, 3) for i in (0, 1)])
Image.fromarray(sheet).save(OUT)
print("wrote", OUT, sheet.shape, OUT.stat().st_size, "bytes")
