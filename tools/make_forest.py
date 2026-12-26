"""Model the plants, animals and trees of the enchanted forest in 3D. Run: uv run --with moderngl --with pillow --with numpy tools/make_forest.py

Each figure is worked out once, here, in software. The sheet is 1280 x 1280. The upper half holds the direction each
surface faces; the lower half what it is made of (red, number x 8), how open it is to light (green) and a pattern
(blue). 0 is empty. Each half has two rows of eight figures, 160 x 160, and one row of eight trees, 160 x 320.
The scene lights them live.
"""
import os
from pathlib import Path
os.environ["LIBGL_ALWAYS_SOFTWARE"] = "1"
import moderngl, numpy as np
from PIL import Image
W, H = 1280, 640
OUT = Path(__file__).resolve().parent.parent / "ascii-aesthetic@anthonytheinventor/files/ascii-aesthetic@anthonytheinventor" / "scenes" / "enchanted-forest.png"
VS = "#version 330\nvoid main(){ gl_Position = vec4(vec2(gl_VertexID & 1, gl_VertexID >> 1) * 4.0 - 1.0, 0.0, 1.0); }"
FS = r"""#version 330
layout(location=0) out vec4 o0; layout(location=1) out vec4 o1;
int id; float pat;
#define T 6.2831853
float h1(float n){ return fract(sin(n*127.1 + 3.7)*43758.5453); }
float h3(vec3 p){ return fract(sin(dot(p, vec3(127.1, 311.7, 74.7)))*43758.5453); }
float vn(vec3 p){ vec3 i = floor(p), f = fract(p); f = f*f*(3.0-2.0*f); vec2 e = vec2(0, 1);
    return mix(mix(mix(h3(i), h3(i+e.yxx), f.x), mix(h3(i+e.xyx), h3(i+e.yyx), f.x), f.y), mix(mix(h3(i+e.xxy), h3(i+e.yxy), f.x), mix(h3(i+e.xyy), h3(i+e.yyy), f.x), f.y), f.z); }
float smin(float a, float b, float k){ float h = clamp(0.5 + 0.5*(b-a)/k, 0.0, 1.0); return mix(b, a, h) - k*h*(1.0-h); }
float cap(vec3 p, vec3 a, vec3 b, float ra, float rb){ vec3 d = b-a; float h = clamp(dot(p-a, d)/dot(d, d), 0.0, 1.0); return length(p-a-d*h) - mix(ra, rb, h); }
float el(vec3 p, vec3 r){ float k0 = length(p/r), k1 = length(p/(r*r)); return k0*(k0-1.0)/max(k1, 1e-4); }
vec3 rx(vec3 p, float a){ float c = cos(a), s = sin(a); return vec3(p.x, c*p.y - s*p.z, s*p.y + c*p.z); }
vec3 ry(vec3 p, float a){ float c = cos(a), s = sin(a); return vec3(c*p.x + s*p.z, p.y, c*p.z - s*p.x); }
vec3 rz(vec3 p, float a){ float c = cos(a), s = sin(a); return vec3(c*p.x - s*p.y, s*p.x + c*p.y, p.z); }
vec2 U(vec2 a, float d, float m){ return d < a.x ? vec2(d, m) : a; }
// a mushroom cap: dome of size r at the origin, gills underneath. 2 cap, 4 gills
vec2 dome(vec2 o, vec3 p, vec3 r){
    float d = el(p, r), under = -p.y - 0.10*r.y + 0.35*r.y*smoothstep(1.0, 0.2, length(p.xz)/r.x);
    float a = atan(p.z, p.x); d = max(d, under - 0.02*r.x*abs(sin(a*22.0))*step(0.0, under + 0.06));
    return U(o, d*0.8, under > -0.03*r.x ? 4.0 : 2.0);
}
// a flat leaf from a to b, w wide, 7
float leaf(vec3 p, vec3 a, vec3 b, float w){ vec3 d = b-a; float h = clamp(dot(p-a, d)/dot(d, d), 0.0, 1.0); vec3 q = p - a - d*h; q.y += 0.10*sin(h*3.14)*length(d) - 0.10*length(d)*0.5; return length(q*vec3(1.0, 1.0, 1.0)) - w*pow(sin(clamp(h*0.93+0.05, 0.0, 1.0)*3.14159), 0.8) - 0.004; }
vec2 fig(vec3 p){
    vec2 o = vec2(1e3, 0.0); float d; vec3 q;
    if (id == 0) {                                                    // the great toadstool
        q = rx(p, -0.20); float b = 0.05*sin(q.y*2.2);
        d = cap(q, vec3(0, -0.1, 0), vec3(0.0, 1.25, 0), 0.24, 0.13) + 0.012*sin(atan(q.z, q.x)*14.0); d = smin(d, el(q - vec3(0, 0.03, 0), vec3(0.34, 0.16, 0.34)), 0.12); o = U(o, d, 1.0);
        o = U(o, max(el(q - vec3(0, 0.92, 0), vec3(0.33, 0.13, 0.33)), -(q.y - 0.88)), 1.0);
        o = dome(o, q - vec3(0, 1.22, 0), vec3(0.90, 0.66, 0.90));
    } else if (id == 1) {                                             // a family of little bells
        for (int i = 0; i < 9; i++) { float f = float(i), a = f*2.4, r = 0.13*sqrt(f), H = 1.62 - 0.40*sqrt(f)*0.95 + 0.25*h1(f); vec3 b = vec3(cos(a)*r, 0, sin(a)*r*0.8), t = vec3(b.x*2.1 + 0.05, H, b.z*1.8), m = mix(b, t, 0.5) + vec3(b.x*0.35, 0, 0);
            o = U(o, min(cap(p, b, m, 0.036, 0.030), cap(p, m, t, 0.030, 0.026)), 1.0); float s = 0.20 + 0.09*h1(f + 5.0);
            q = rz(p - t, -0.35*b.x); o = dome(o, q + vec3(0, 0.05, 0), vec3(s, s*1.25, s)); }
    } else if (id == 2) {                                             // a pagoda of flat caps
        q = rx(p, -0.24); o = U(o, cap(q, vec3(0, -0.1, 0), vec3(0.06, 1.75, 0), 0.13, 0.05), 1.0);
        for (int i = 0; i < 4; i++) { float f = float(i); o = dome(o, q - vec3(0.015*f, 0.62 + 0.36*f, 0), vec3(0.88 - 0.19*f, 0.26 - 0.02*f, 0.88 - 0.19*f)); }
    } else if (id == 3 || id == 4) {                                  // the snail, creeping: stretched and gathered
        float s = id == 3 ? 0.0 : 1.0; q = p;
        d = cap(q, vec3(-0.92 + 0.10*s, 0.05, 0), vec3(0.30, 0.10, 0), 0.03, 0.17); d = smin(d, cap(q, vec3(0.30, 0.12, 0), vec3(0.66 - 0.05*s, 0.40 + 0.04*s, 0), 0.17, 0.12), 0.12); d = max(d, -q.y + 0.005);
        d = smin(d, cap(q, vec3(0.64 - 0.05*s, 0.46, 0.05), vec3(0.74 - 0.10*s, 0.92, 0.12), 0.030, 0.020), 0.04); d = smin(d, cap(q, vec3(0.70 - 0.05*s, 0.44, -0.05), vec3(0.93 - 0.06*s, 0.84, -0.10), 0.030, 0.020), 0.04);
        d = smin(d, cap(q, vec3(0.74 - 0.05*s, 0.36, 0.05), vec3(0.88 - 0.05*s, 0.27, 0.10), 0.022, 0.014), 0.03); o = U(o, d, 5.0);
        o = U(o, min(length(q - vec3(0.74 - 0.10*s, 0.95, 0.12)), length(q - vec3(0.93 - 0.06*s, 0.87, -0.10))) - 0.052, 8.0);
        q = rz(ry(p - vec3(-0.18, 0.72, 0.0), 0.18), 0.10); float r = length(q.xy), a = atan(q.y, q.x), sp = fract(log(max(r, 0.02))*1.45 + a/T);
        d = el(q, vec3(0.62, 0.60, 0.36 + 0.10*(1.0 - r))) - 0.028*sin(sp*3.14159); if (d < o.x) pat = sp; o = U(o, d*0.7, 6.0);
    } else if (id == 5) {                                             // a fern
        for (int i = 0; i < 9; i++) { float f = float(i) - 4.0, a = f*0.33 + 0.08*sin(f*7.0), L = 1.60 - 0.09*abs(f), h; vec3 z = p - vec3(0, 0, 0.05*sin(f*3.0)); 
            // a frond bends over: a circle arc from the root
            float R = 1.5/max(abs(a), 0.12), sg = a < 0.0 ? -1.0 : 1.0; vec2 c = vec2(sg*R, 0.0), v = z.xy - c; float an = atan(v.y, -v.x*sg), s = an*R/L, off = length(v) - R; if (s < 0.0 || s > 1.0) continue;
            float w = 0.20*sin(3.1416*pow(s, 0.65))*(0.35 + 0.65*abs(sin(s*46.0))); d = max(abs(off) - w - 0.010, abs(z.z + 0.25*abs(off)) - 0.014)*0.45; if (d < o.x) pat = s; o = U(o, d, 7.0); }
    } else if (id == 6) {                                             // curled shoots with a light in each curl
        for (int i = 0; i < 4; i++) { float f = float(i), sg = mod(f, 2.0)*2.0 - 1.0, H = 1.40 - 0.27*f, s = 0.36 - 0.05*f; vec3 b = vec3(-0.12 + 0.11*f, 0, 0.1*sg), t = vec3((0.12 + 0.17*f)*sg, H, 0.08*sg);
            o = U(o, min(cap(p, b, mix(b, t, 0.5) + vec3(0.07*sg, 0, 0), 0.055, 0.045), cap(p, mix(b, t, 0.5) + vec3(0.07*sg, 0, 0), t, 0.045, 0.040)), 7.0);
            q = p - t - vec3(s*sg, 0.0, 0); q.x *= -sg; float r = length(q.xy), a = atan(q.y, q.x); if (a < 0.0) a += T; 
            for (int k = 0; k < 3; k++) { float th = a + T*float(k); if (th < 13.5) { float rr = s*(1.0 - th/14.2); d = length(vec2(r - rr, q.z)) - 0.042*(1.0 - th/19.0); o = U(o, d*0.8, 7.0); } }
            o = U(o, length(q) - 0.085, 8.0); }
    } else if (id == 7) {                                             // lantern flowers on a bowed stem
        vec3 a = vec3(-0.35, 0, 0), b = a; for (int i = 1; i <= 8; i++) { float s = float(i)/8.0; vec3 c = vec3(-0.35 + 1.05*s*s, 1.85*sin(s*2.05), 0.05*sin(s*5.0)); o = U(o, cap(p, b, c, 0.045 - 0.025*s, 0.042 - 0.025*s), 7.0); 
            if (i > 2 && i != 5) { float sd = mod(float(i), 2.0) < 0.5 ? 1.0 : -1.0; vec3 e = c + vec3(0.13*sd, -0.20, 0.05); o = U(o, cap(p, c, e, 0.014, 0.010), 7.0); q = p - e + vec3(0, 0.17, 0); float s2 = 0.17 + 0.02*sd;
                d = el(q, vec3(s2, 0.21, s2)); d = min(max(d, -q.y - 0.09), max(length(q.xz) - s2*(0.95 + 0.25*smoothstep(-0.05, -0.17, q.y)) - 0.02*sin(atan(q.z, q.x)*6.0), abs(q.y + 0.12) - 0.045)); if (d < o.x) pat = clamp(0.5 - q.y*2.6, 0.0, 1.0); o = U(o, d*0.8, 16.0); }
            b = c; }
        for (int i = 0; i < 5; i++) { float f = float(i) - 2.0; o = U(o, leaf(p, vec3(-0.35, 0, 0), vec3(-0.35 + 0.30*f, 0.62 - 0.10*abs(f), 0.12), 0.075), 7.0); }
    } else if (id == 8) {                                             // a star lily
        o = U(o, min(cap(p, vec3(0, 0, 0), vec3(0.08, 0.6, 0), 0.04, 0.035), cap(p, vec3(0.08, 0.6, 0), vec3(0, 1.2, 0), 0.035, 0.035)), 7.0);
        q = rx(p - vec3(0, 1.28, 0.05), 0.75);
        for (int i = 0; i < 14; i++) { float f = float(i), in2 = step(8.0, f), a = f*T/(in2 > 0.5 ? 6.0 : 8.0) + 0.4*in2; vec3 dir = vec3(cos(a), 0.42 + 0.75*in2, sin(a)); vec3 e = normalize(dir)*(0.66 - 0.18*in2); vec3 dd = e; float h = clamp(dot(q, dd)/dot(dd, dd), 0.0, 1.0); d = length(q - dd*h) - 0.135*pow(sin(clamp(h*0.95 + 0.04, 0.0, 1.0)*3.14159), 0.75); if (d < o.x) pat = h; o = U(o, d*0.8, 16.0); }
        o = U(o, length(q - vec3(0, 0.10, 0)) - 0.12, 8.0);
        for (int i = 0; i < 4; i++) { float f = float(i); o = U(o, leaf(p, vec3(0, 0.02, 0), vec3((f - 1.5)*0.50, 0.40 + 0.18*mod(f, 2.0), 0.10), 0.10), 7.0); }
    } else if (id == 9) {                                             // a fox, sitting, looking at us
        q = p; q.x = abs(q.x); d = el(p - vec3(0, 0.52, -0.05), vec3(0.30, 0.50, 0.33)); d = smin(d, el(p - vec3(0, 0.80, 0.08), vec3(0.20, 0.30, 0.20)), 0.10);
        d = smin(d, el(q - vec3(0.24, 0.20, 0.0), vec3(0.17, 0.21, 0.26)), 0.06); d = smin(d, cap(q, vec3(0.10, 0.62, 0.20), vec3(0.09, 0.04, 0.28), 0.075, 0.055), 0.04); o = U(o, d, 9.0);
        d = el(p - vec3(0, 1.20, 0.14), vec3(0.235, 0.205, 0.20)); d = smin(d, cap(p, vec3(0, 1.15, 0.26), vec3(0, 1.08, 0.50), 0.10, 0.035), 0.07); o = U(o, d, 9.0);
        d = max(cap(q, vec3(0.13, 1.30, 0.10), vec3(0.22, 1.66, 0.06), 0.105, 0.008), abs(q.z - 0.09) - 0.06); o = U(o, d, 9.0);
        o = U(o, length(q - vec3(0.092, 1.215, 0.315)) - 0.035, 13.0); o = U(o, length(p - vec3(0, 1.085, 0.52)) - 0.035, 15.0);
        d = cap(p, vec3(0.20, 0.13, -0.05), vec3(0.62, 0.22, 0.05), 0.09, 0.17); d = smin(d, cap(p, vec3(0.62, 0.22, 0.05), vec3(0.76, 0.58, 0.05), 0.17, 0.15), 0.08); o = U(o, d, 9.0); o = U(o, cap(p, vec3(0.77, 0.62, 0.05), vec3(0.68, 0.93, 0.05), 0.145, 0.02), 8.0);
    } else if (id == 10) {                                            // an owl on a stump
        d = max(length(p.xz) - 0.42 - 0.10*smoothstep(0.35, 0.0, p.y) - 0.022*sin(atan(p.z, p.x)*13.0), abs(p.y - 0.30) - 0.32); o = U(o, d*0.8, 10.0); q = p; q.x = abs(q.x);
        d = el(p - vec3(0, 1.02, 0), vec3(0.32, 0.44, 0.28)); d = smin(d, el(p - vec3(0, 1.45, 0.03), vec3(0.31, 0.24, 0.25)), 0.08); d = smin(d, cap(q, vec3(0.18, 1.58, 0.05), vec3(0.28, 1.80, 0.05), 0.07, 0.01), 0.05); if (d < o.x) pat = 0.5 + 0.5*sin(p.y*42.0)*sin(p.x*30.0); o = U(o, d, 9.0);
        o = U(o, el(q - vec3(0.27, 1.00, 0.0), vec3(0.11, 0.38, 0.22)), 15.0); o = U(o, length((q - vec3(0.125, 1.48, 0.235))*vec3(1, 1, 1.6)) - 0.095, 13.0); o = U(o, length(q - vec3(0.125, 1.48, 0.300)) - 0.040, 15.0); o = U(o, cap(p, vec3(0, 1.42, 0.27), vec3(0, 1.33, 0.32), 0.035, 0.008), 14.0);
    } else if (id == 11) {                                            // a toad with a garden on its back
        q = p; q.x = abs(q.x); d = el(rz(p - vec3(-0.05, 0.42, 0), 0.22), vec3(0.62, 0.38, 0.45)); d = smin(d, el(p - vec3(0.42, 0.62, 0.05), vec3(0.34, 0.24, 0.36)), 0.12); d = smin(d, cap(p, vec3(-0.35, 0.22, 0.32), vec3(-0.10, 0.07, 0.50), 0.17, 0.08), 0.08); d = smin(d, cap(p, vec3(0.38, 0.35, 0.33), vec3(0.50, 0.05, 0.42), 0.10, 0.07), 0.06);
        d = smin(d, length(p - vec3(0.46, 0.84, 0.22)) - 0.12, 0.04); d = smin(d, length(p - vec3(0.40, 0.84, -0.18)) - 0.12, 0.04) + 0.012*sin(p.x*31.0)*sin(p.y*29.0)*sin(p.z*27.0); d = max(d, -p.y + 0.005); o = U(o, d*0.8, 5.0); o = U(o, length(p - vec3(0.50, 0.86, 0.30)) - 0.070, 13.0);
        for (int i = 0; i < 4; i++) { float f = float(i); vec3 b = vec3(-0.45 + 0.20*f, 0.62 + 0.06*f, 0.06*sin(f*4.0)), t = b + vec3(-0.12 + 0.05*f, 0.40 + 0.18*h1(f), 0); o = U(o, cap(p, b, t, 0.035, 0.028), 1.0); float s = 0.15 + 0.05*h1(f + 9.0); o = dome(o, p - t, vec3(s, s, s)); }
    } else if (id == 12) {                                            // the stag, side on, head turned
        d = el(p - vec3(-0.18, 0.86, 0), vec3(0.44, 0.20, 0.17)); d = smin(d, el(p - vec3(0.14, 0.92, 0), vec3(0.20, 0.22, 0.16)), 0.08); d = smin(d, cap(p, vec3(0.22, 0.98, 0), vec3(0.42, 1.26, 0.02), 0.125, 0.075), 0.07); d = smin(d, el(rz(p - vec3(0.49, 1.31, 0.04), 0.35), vec3(0.155, 0.075, 0.07)), 0.04);
        for (int i = 0; i < 4; i++) { float f = float(i), bk = step(2.0, f), z = mod(f, 2.0)*0.16 - 0.08; float x = bk > 0.5 ? -0.48 : 0.18; vec3 k = vec3(x + (bk > 0.5 ? -0.05 : 0.03) + 0.05*mod(f, 2.0), 0.42, z); d = smin(d, cap(p, vec3(x, 0.80, z), k, 0.085, 0.036), 0.04); d = smin(d, cap(p, k, vec3(x + 0.02 + 0.07*mod(f, 2.0), 0.02, z), 0.034, 0.026), 0.02); }
        d = smin(d, cap(p, vec3(0.42, 1.36, -0.02), vec3(0.30, 1.41, -0.06), 0.035, 0.012), 0.02); d = smin(d, cap(p, vec3(-0.60, 0.92, 0), vec3(-0.69, 0.80, 0), 0.055, 0.02), 0.03); o = U(o, d, 9.0); o = U(o, length(p - vec3(0.50, 1.335, 0.105)) - 0.020, 13.0);
        for (int s = 0; s < 2; s++) { float g = float(s)*2.0 - 1.0; vec3 a = vec3(0.43, 1.38, 0.04*g), b = a + vec3(-0.10 - 0.06*g, 0.20, 0.08*g), c = b + vec3(-0.06 - 0.12*g, 0.26, 0.02*g), e = c + vec3(0.10 - 0.02*g, 0.12, 0);
            d = min(min(cap(p, a, b, 0.024, 0.021), cap(p, b, c, 0.021, 0.016)), cap(p, c, e, 0.016, 0.007)); d = min(d, cap(p, b, b + vec3(0.17, 0.15, 0.02), 0.017, 0.007)); d = min(d, cap(p, mix(b, c, 0.55), mix(b, c, 0.55) + vec3(0.16, 0.16, 0), 0.015, 0.007)); d = min(d, cap(p, mix(a, b, 0.3), mix(a, b, 0.3) + vec3(0.15, 0.05, 0.03), 0.015, 0.006)); d = min(d, cap(p, c, c + vec3(-0.11, 0.10, 0), 0.014, 0.006)); o = U(o, d, 14.0); }
    } else if (id == 13) {                                            // somebody lives here
        q = rx(p, -0.12); d = cap(q, vec3(0, 0.0, 0), vec3(0, 0.95, 0), 0.46, 0.34); d = max(d, -q.y); o = U(o, d, 1.0); vec3 w = q - vec3(-0.05, 0.30, 0.40); float dr = max(max(abs(w.x) - 0.145, w.y > 0.12 ? length(w.xy - vec2(0, 0.12)) - 0.145 : -w.y - 0.32), abs(w.z) - 0.10); o = U(o, dr, 10.0); o = U(o, length(w - vec3(0.09, 0.02, 0.11)) - 0.022, 8.0);
        w = q - vec3(0.22, 0.72, 0.32); d = max(length(w.xy) - 0.105, abs(w.z) - 0.10); o = U(o, d, min(abs(w.x), abs(w.y)) < 0.016 || length(w.xy) > 0.088 ? 10.0 : 12.0); w = q - vec3(-0.22, 0.80, 0.30); d = max(length(w.xy) - 0.075, abs(w.z) - 0.10); o = U(o, d, min(abs(w.x), abs(w.y)) < 0.014 ? 10.0 : 12.0);
        o = dome(o, q - vec3(0, 1.06, 0), vec3(0.86, 0.74, 0.86)); d = max(cap(q, vec3(0.42, 1.45, 0), vec3(0.47, 1.92, 0), 0.085, 0.085), q.y - 1.90); o = U(o, d, 10.0);
    } else if (id == 14) {                                            // grass with glowing buds
        for (int i = 0; i < 15; i++) { float f = float(i), x = (h1(f) - 0.5)*1.1, H = 0.55 + 0.85*h1(f + 20.0), l = (h1(f + 40.0) - 0.5)*0.9 + x*0.4; vec3 b = vec3(x, 0, (h1(f + 60.0) - 0.5)*0.4), t = b + vec3(l, H, 0), m = mix(b, t, 0.55) + vec3(-l*0.18, 0.06, 0); o = U(o, min(cap(p, b, m, 0.026, 0.020), cap(p, m, t, 0.020, 0.005)), 7.0); if (mod(f, 3.0) < 0.5) o = U(o, el(p - t, vec3(0.055, 0.085, 0.055)), 8.0); }
    } else {                                                          // a dandelion clock made of light
        o = U(o, min(cap(p, vec3(0, 0, 0), vec3(-0.08, 0.6, 0), 0.032, 0.028), cap(p, vec3(-0.08, 0.6, 0), vec3(0, 1.32, 0), 0.028, 0.024)), 7.0); q = p - vec3(0, 1.40, 0); o = U(o, length(q) - 0.10, 7.0);
        for (int i = 0; i < 64; i++) { float f = float(i) + 0.5, y = 1.0 - f/32.0, a = f*2.39996, r = sqrt(1.0 - y*y); vec3 n = vec3(cos(a)*r, y, sin(a)*r); o = U(o, cap(q, n*0.08, n*0.50, 0.006, 0.007), 14.0); o = U(o, length(q - n*0.52) - 0.036, 8.0); }
        for (int i = 0; i < 6; i++) { float f = float(i) - 2.5; o = U(o, leaf(p, vec3(0), vec3(0.28*f, 0.28 + 0.10*mod(f + 0.5, 2.0), 0.15), 0.06), 7.0); }
    }
    return o;
}
// old trees, eight different ones: 10 bark, 11 moss, 8 glowing shelves
vec2 tree(vec3 p){
    float s = float(id)*13.0; vec2 o = vec2(1e3, 0.0); float d;
    vec3 c = vec3(0.16*sin(p.y*1.3 + s) + 0.07*sin(p.y*3.1 + s*2.0), 0, 0.1*sin(p.y*1.7 + s)); vec3 q = p - c; float a = atan(q.z, q.x), r = 0.23 + 0.05*h1(s) + 0.26*exp(-p.y*3.2) + 0.05*smoothstep(2.6, 4.0, p.y);
    d = length(q.xz) - r - 0.026*sin(a*9.0 + p.y*3.0 + 2.0*sin(p.y*2.0 + s)) - 0.035*vn(vec3(q.x*7.0, p.y*2.5, q.z*7.0) + s); d *= 0.7;
    for (int i = 0; i < 6; i++) { float f = float(i), an = f*1.05 + s, L = 0.55 + 0.30*h1(f + s); vec3 e = vec3(cos(an)*L, 0.0, sin(an)*L*0.7), m = vec3(cos(an)*0.28, 0.20, sin(an)*0.2); d = smin(d, min(cap(p, m*vec3(0.5, 2.0, 0.5), m, 0.12, 0.10), cap(p, m, e, 0.10, 0.025)), 0.10); }
    for (int i = 0; i < 5; i++) { float f = float(i), y = 1.7 + 0.50*f + 0.3*h1(f + s), g = h1(f*3.0 + s) > 0.5 ? 1.0 : -1.0, L = 0.45 + 0.35*h1(f + s + 7.0); vec3 b = vec3(0.16*sin(y*1.3 + s), y, 0), m = b + vec3(g*L*0.6, 0.16, 0.12), e = m + vec3(g*L*0.45, 0.34 - 0.5*h1(f + s + 3.0), 0.05); d = smin(d, min(cap(p, b, m, 0.11, 0.065), cap(p, m, e, 0.065, 0.015)), 0.07); d = min(d, cap(p, mix(m, e, 0.4), mix(m, e, 0.4) + vec3(g*0.12, 0.26, 0), 0.03, 0.008)); }
    o = U(o, d, vn(p*4.0 + s) + 0.35*smoothstep(0.9, 0.0, p.y) > 0.66 ? 11.0 : 10.0);
    for (int i = 0; i < 6; i++) { float f = float(i), y = 0.65 + 0.30*f + 0.2*h1(f + s + 1.0), g = h1(f + s + 2.0) > 0.45 ? 1.0 : -1.0, R = 0.13 + 0.09*h1(f + s + 4.0); if (h1(s + 5.0) < 0.25) break; vec3 b = vec3(0.16*sin(y*1.3 + s) + 0.07*sin(y*3.1 + s*2.0) + g*0.26, y, 0.12); vec3 k = p - b; o = U(o, max(el(k, vec3(R*1.3, 0.09, R*1.2)), -k.y - 0.02)*0.8, 8.0); }
    return o;
}
bool tr; vec2 map(vec3 p){ return tr ? tree(p) : fig(p); }
void main(){
    vec2 px = vec2(gl_FragCoord.x, gl_FragCoord.y); tr = px.y > 320.0; vec2 cell = floor(px/vec2(160.0, 160.0)); id = tr ? int(cell.x) : int(cell.x + cell.y*8.0);
    vec2 f = vec2(px.x - cell.x*160.0, tr ? px.y - 320.0 : px.y - cell.y*160.0); vec3 ro = vec3(f.x/80.0 - 1.0, (tr ? 320.0 : 160.0)/80.0 - f.y/80.0, 2.0); vec3 p; float t = 0.0; bool hit = false; vec2 m = vec2(0);
    for (int i = 0; i < 220; i++) { p = ro - vec3(0, 0, t); pat = 0.0; m = map(p); if (m.x < 0.003) { hit = true; break; } t += max(m.x*0.75, 0.002); if (t > 4.0) break; }
    if (!hit) { o0 = vec4(0.5, 0.5, 1.0, 1.0); o1 = vec4(0, 0, 0, 1); return; }
    float pt = pat; vec2 e = vec2(0.004, 0); vec3 n = normalize(vec3(map(p+e.xyy).x-map(p-e.xyy).x, map(p+e.yxy).x-map(p-e.yxy).x, map(p+e.yyx).x-map(p-e.yyx).x));
    if (m.y == 2.0) { vec3 k = p*vec3(6.5, 8.5, 6.5) + float(id)*3.0; pt = smoothstep(0.70, 0.76, vn(k)); }
    float ao = 0.0; for (int i = 1; i <= 4; i++) { float h = 0.05*float(i*i); ao += clamp(map(p + n*h).x/h, 0.0, 1.0)*0.25; }
    o0 = vec4(n*0.5 + 0.5, 1.0); o1 = vec4((m.y*8.0 + 4.0)/255.0, ao, pt, 1.0);
}"""
ctx = moderngl.create_standalone_context(backend="egl")
assert "llvmpipe" in ctx.info["GL_RENDERER"], ctx.info["GL_RENDERER"]
prog = ctx.program(vertex_shader=VS, fragment_shader=FS)
fbo = ctx.framebuffer([ctx.texture((W, H), 4), ctx.texture((W, H), 4)])
fbo.use(); ctx.vertex_array(prog, []).render(moderngl.TRIANGLE_STRIP, 4)
sheet = np.concatenate([np.frombuffer(fbo.read(components=3, attachment=i, alignment=1), "u1").reshape(H, W, 3) for i in (0, 1)])
Image.fromarray(sheet).save(OUT)
print("wrote", OUT, sheet.shape, OUT.stat().st_size, "bytes")
