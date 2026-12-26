"""Model the car of the back seat scene and store its surfaces. Run: uv run --with moderngl --with pillow --with numpy tools/make_car.py

The car never moves relative to the viewer, so its shapes are worked out once, here, in software. The sheet
holds two pictures of 1040 x 440, one above the other: the direction each surface faces, then
what it is made of (red, number x 8, plus three finer bits of the distance), how open it is to light (green) and how far away it is (blue).
The scene lights these surfaces live. Keep the camera and the window shapes the same in both files.
"""
import os
from pathlib import Path
os.environ["LIBGL_ALWAYS_SOFTWARE"] = "1"
import moderngl, numpy as np
from PIL import Image
W, H = 1040, 440
OUT = Path(__file__).resolve().parent.parent / "ascii-aesthetic@anthonytheinventor/files/ascii-aesthetic@anthonytheinventor" / "scenes" / "back-seat.png"
VS = "#version 330\nvoid main(){ gl_Position = vec4(vec2(gl_VertexID & 1, gl_VertexID >> 1) * 4.0 - 1.0, 0.0, 1.0); }"
FS = r"""#version 330
layout(location=0) out vec4 o0; layout(location=1) out vec4 o1;
const vec3 CAM = vec3(0.0, 0.90, 0.15);
const float YAW = 0.0, PITCH = 0.165, F = 0.95;
float mt; float best;
float smin(float a, float b, float k){ float h = clamp(0.5 + 0.5*(b-a)/k, 0.0, 1.0); return mix(b, a, h) - k*h*(1.0-h); }
float smax(float a, float b, float k){ return -smin(-a, -b, k); }
float bx(vec3 p, vec3 b, float r){ vec3 q = abs(p) - b + r; return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0) - r; }
float cap(vec3 p, vec3 a, vec3 b, float ra, float rb){ vec3 d = b-a; float h = clamp(dot(p-a, d)/dot(d, d), 0.0, 1.0); return length(p-a-d*h) - mix(ra, rb, h); }
float el(vec3 p, vec3 r){ float k0 = length(p/r), k1 = length(p/(r*r)); return k0*(k0-1.0)/max(k1, 1e-4); }
mat2 R(float a){ float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
float h2(vec2 p){ return fract(sin(dot(p, vec2(12.9898, 78.233)))*43758.5453); }
float vn(vec2 p){ vec2 i = floor(p), f = fract(p); f = f*f*(3.0-2.0*f); return mix(mix(h2(i), h2(i+vec2(1,0)), f.x), mix(h2(i+vec2(0,1)), h2(i+vec2(1,1)), f.x), f.y); }
void put(float d, float m){ if (d < best) { best = d; mt = m; } }
float sideX(float y){ return 0.76 - 0.30*max(y-0.92, 0.0); }
// how far inside a window: side windows by (z, y), the windscreen by (x, y)
float rbox(vec2 p, vec2 b, float r){ vec2 q = abs(p) - b + r; return -(length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r); }
float sideWin(vec2 q){
    float rear = rbox(q - vec2(0.300, 1.190), vec2(0.370, 0.245), 0.06);
    float front = min(rbox(q - vec2(1.12, 1.190), vec2(0.37, 0.245), 0.05), (1.43 - (q.y - 0.93)*1.10 - q.x)*0.67);
    return max(rear, front);
}
float windscreen(vec2 q){ return rbox(q - vec2(0.0, 1.210), vec2(0.705 - 0.28*max(q.y-0.95, 0.0), 0.262), 0.06); }

void head(vec3 p, vec3 c, float yaw, float tilt, float s, float hm, int kind){
    p -= c; p.xy = R(tilt)*p.xy; p.xz = R(yaw)*p.xz; p /= s;      // looks along +z
    vec3 a = vec3(abs(p.x), p.yz);
    float d = el(p - vec3(0, 0.012, -0.008), vec3(0.076, 0.098, 0.094));
    d = smin(d, el(p - vec3(0, -0.055, 0.030), vec3(0.055, 0.058, 0.060)), 0.030);
    d = smin(d, cap(p, vec3(0, 0.005, 0.086), vec3(0, -0.026, 0.108), 0.009, 0.013), 0.014);
    d = smin(d, el(p - vec3(0, -0.052, 0.088), vec3(0.022, 0.011, 0.012)), 0.010);
    d = smin(d, el(p - vec3(0, -0.092, 0.070), vec3(0.022, 0.018, 0.020)), 0.018);
    d = smax(d, -el(a - vec3(0.034, 0.010, 0.094), vec3(0.020, 0.012, 0.014)), 0.012);
    d = smin(d, el(a - vec3(0.034, 0.008, 0.080), vec3(0.016, 0.011, 0.010)), 0.004);
    float ear = el(a - vec3(0.079, -0.006, -0.004), vec3(0.012, 0.030, 0.020));
    d = min(d, ear); d = min(d, cap(p, vec3(0, -0.06, -0.015), vec3(0, -0.20, -0.035), 0.050, 0.056));
    put(d*s, 4.0);
    float strand = 0.0022*sin(atan(p.x, p.z)*46.0 + p.y*20.0) + 0.0015*sin(atan(p.x, p.z)*97.0);
    float hr = 9.0;
    if (kind == 0) {                                   // short, over the ears
        hr = el(p - vec3(0, 0.026, -0.022), vec3(0.088, 0.100, 0.098));
        hr = smax(hr, -(p.y - 0.062 + 0.95*max(-p.z + 0.045, 0.0)*0.9), 0.010);
        hr = smax(hr, -(p.y + 0.062), 0.006);
    } else if (kind == 1) {                            // full, to the shoulders
        hr = el(p - vec3(0, 0.022, -0.028), vec3(0.108, 0.116, 0.112));
        hr = smin(hr, el(vec3(a.x, p.y, p.z) - vec3(0.066, -0.085, -0.040), vec3(0.054, 0.110, 0.066)), 0.035);
        hr = smin(hr, el(p - vec3(0, -0.10, -0.075), vec3(0.090, 0.110, 0.050)), 0.03);
        hr = smax(hr, -el(p - vec3(0, -0.035, 0.100), vec3(0.066, 0.098, 0.080)), 0.016);
        hr += 0.0035*sin(p.y*95.0 + 3.0*sin(p.x*40.0));
    }
    put((hr + strand)*s*0.8, hm);
}
float seat(vec3 p){
    // a front seat seen from behind: p from the middle of its foot
    vec3 q = p; q.yz = R(-0.13)*q.yz;
    float w = 0.250 - 0.030*smoothstep(0.30, 0.58, q.y);
    float d = bx(q - vec3(0, 0.27, 0.0), vec3(w, 0.330, 0.070), 0.060);
    d += 0.0035*smoothstep(0.020, 0.0, abs(abs(q.x) - w + 0.060))*step(q.z, 0.0);        // piping
    d -= 0.004*sqrt(abs(sin(q.x*36.0)))*step(abs(q.x), w - 0.065)*step(q.z, 0.0)*smoothstep(0.56, 0.50, q.y)*smoothstep(0.20, 0.24, q.y);
    // the map pocket
    float pk = bx(q - vec3(0, 0.055, -0.078), vec3(0.185, 0.115, 0.016 + 0.010*cos(q.x*7.0)), 0.014);
    return min(d, pk*0.9);
}
float map(vec3 p){
    best = 1e9; mt = 2.0;
    // ---- the shell: sides, roof, windscreen, floor
    float ax = abs(p.x);
    float side = (sideX(p.y) - ax)*0.95, roof = 1.510 + 0.018*(1.0 - p.x*p.x*2.0) - p.y;
    float scr;
    scr = (1.55 - (p.y - 0.93)*1.10 - p.z)*0.673;
    put(p.y, 2.0); put(p.z + 0.75, 1.0);
    { float d = side; float w = sideWin(p.zy);
      d -= 0.010*smoothstep(0.020, 0.0, abs(w + 0.018));                                  // the window frames
      put(d, p.y > 0.915 ? 3.0 : 2.0); }
    put(roof, 3.0); put(scr, 3.0);
    // the doors: a ledge under the glass, an armrest, a window crank, a strip of cloth
    vec3 m = vec3(ax, p.yz);
    put(bx(m - vec3(0.752, 0.905, 0.45), vec3(0.030, 0.020, 1.10), 0.014), 2.0);
    put(bx(m - vec3(0.735, 0.700, 0.36), vec3(0.055, 0.028, 0.170), 0.025), 2.0);
    put(bx(m - vec3(0.752, 0.800, 0.40), vec3(0.012, 0.050, 0.310), 0.010), 1.0);
    put(cap(m, vec3(0.735, 0.800, 0.560), vec3(0.722, 0.845, 0.490), 0.010, 0.010), 10.0);
    put(length(m - vec3(0.705, 0.848, 0.488)) - 0.017, 10.0);
    // belts on the pillars, coat hook with nothing on it
    put(bx(m - vec3(sideX(p.y) - 0.014, 1.02, 0.735), vec3(0.004, 0.330, 0.022), 0.003), 11.0);
    put(bx(m - vec3(0.660, 1.262, 0.735), vec3(0.014, 0.030, 0.020), 0.010), 2.0);
    // ---- the dashboard
    { float d = bx(p - vec3(0, 0.640, 1.55), vec3(0.76, 0.270, 0.330), 0.060);
      d = smin(d, bx(p - vec3(-0.38, 0.890, 1.340), vec3(0.200, 0.055, 0.120), 0.040), 0.030);   // the hood over the dials
      d = smax(d, -bx(p - vec3(0.40, 0.780, 1.200), vec3(0.200, 0.050, 0.020), 0.010), 0.010);
      put(d, 2.0);
      put(bx(p - vec3(0.000, 0.770, 1.225), vec3(0.150, 0.110, 0.030), 0.012), 14.0);             // the radio
      put(bx(p - vec3(0, 0.40, 1.10), vec3(0.090, 0.140, 0.25), 0.03), 2.0); }
    // ---- the steering wheel
    { vec3 q = p - vec3(-0.38, 0.930, 1.170); q.yz = R(0.42)*q.yz;
      float t = length(vec2(length(q.xy) - 0.185, q.z)) - 0.0145;
      t = min(t, bx(q - vec3(0, -0.01, 0.02), vec3(0.180, 0.022, 0.010), 0.008)); t = min(t, el(q - vec3(0, -0.01, 0.015), vec3(0.070, 0.050, 0.030)));
      put(t, 2.0); }
    // ---- the front seats: low and wide, each with a small headrest on two posts
    { vec3 q = vec3(ax - 0.405, p.y - 0.360, p.z - 0.740); q.yz = R(-0.13)*q.yz;
      float d = bx(q - vec3(0, 0.22, 0.0), vec3(0.318, 0.285, 0.070), 0.058);
      d -= 0.004*sqrt(abs(sin(q.x*30.0)))*step(abs(q.x), 0.270)*step(q.z, 0.0)*smoothstep(0.47, 0.43, q.y);
      d += 0.004*smoothstep(0.012, 0.0, abs(q.y - 0.440))*step(q.z, 0.0);
      put(d*0.8, 1.0);
      vec3 h = vec3(q.x + 0.062, q.y - 0.598, q.z - 0.012);
      d = bx(h, vec3(0.108, 0.050, 0.044), 0.038) + 0.003*smoothstep(0.010, 0.0, abs(abs(h.x) - 0.078))*step(h.z, 0.0);
      put(d, 1.0);
      put(length(vec2(abs(h.x) - 0.052, h.z)) - 0.0065 + 9.0*step(0.075, abs(h.y + 0.070)), 10.0); }
    // ---- the parents
    { vec3 p0 = p; p.z += 0.07;
      float t = cap(p, vec3(-0.560, 0.965, 0.960), vec3(-0.200, 0.965, 0.960), 0.085, 0.085);
      t = smin(t, bx(p - vec3(-0.38, 0.74, 0.98), vec3(0.245, 0.270, 0.110), 0.10), 0.05);
      t = smin(t, cap(p, vec3(-0.185, 0.950, 0.970), vec3(-0.130, 0.800, 1.130), 0.060, 0.050), 0.03);
      t = smin(t, cap(p, vec3(-0.130, 0.800, 1.130), vec3(-0.200, 0.960, 1.210), 0.050, 0.036), 0.02);
      t += 0.004*sin(p.x*38.0 + p.y*52.0)*sin(p.z*40.0);
      put(t*0.85, 7.0);
      put(smin(t, 1e3, 0.01), 7.0);
      put(length(vec2(length((p - vec3(-0.38, 1.045, 0.955)).xz) - 0.062, (p.y - 1.045)*0.8)) - 0.020, 7.0);     // his collar
      put(el(p - vec3(-0.212, 0.995, 1.225), vec3(0.036, 0.040, 0.034)), 4.0);
      head(p, vec3(-0.380, 1.185, 0.985), 0.10, 0.03, 1.02, 5.0, 0);
      t = cap(p, vec3(0.215, 0.925, 0.960), vec3(0.535, 0.925, 0.960), 0.075, 0.075);
      t = smin(t, bx(p - vec3(0.38, 0.71, 0.98), vec3(0.220, 0.260, 0.100), 0.09), 0.05);
      t += 0.0015*sin(p.y*170.0);
      put(t*0.85, 8.0);
      head(p, vec3(0.372, 1.150, 0.985), -0.08, 0.04, 0.97, 6.0, 1); p = p0; }
    // ---- the mirror
    { vec3 q = p - vec3(0.0, 1.395, 0.985); q.xz = R(-0.20)*q.xz;
      put(bx(q, vec3(0.110, 0.030, 0.012), 0.012), 2.0);
      put(bx(q - vec3(0, 0, -0.008), vec3(0.101, 0.022, 0.008), 0.004), 18.0);
      put(cap(p, vec3(0, 1.40, 0.99), vec3(0, 1.50, 0.97), 0.008, 0.010), 2.0); }
    return best;
}
vec3 nrm(vec3 p){ vec2 e = vec2(0.0012, 0); return normalize(vec3(map(p+e.xyy)-map(p-e.xyy), map(p+e.yxy)-map(p-e.yxy), map(p+e.yyx)-map(p-e.yyx))); }
void main(){
    vec2 q = (gl_FragCoord.xy - vec2(1040.0, 440.0)*0.5)/400.0; q.y = -q.y;       // the first row read back is the top
    vec3 rd = normalize(vec3(q, F));
    rd.yz = vec2(cos(PITCH)*rd.y + sin(PITCH)*rd.z, cos(PITCH)*rd.z - sin(PITCH)*rd.y);
    rd.xz = vec2(cos(YAW)*rd.x + sin(YAW)*rd.z, cos(YAW)*rd.z - sin(YAW)*rd.x);
    float t = 0.05;
    for (int i = 0; i < 260; i++) { float d = map(CAM + rd*t); if (d < 0.0004) break; t += d*0.75; if (t > 4.0) break; }
    vec3 p = CAM + rd*t; map(p); float m = mt; vec3 n = nrm(p);
    if (m == 3.0 && (abs(p.x) > sideX(p.y) - 0.013 ? sideWin(p.zy) > 0.0 : false)) m = 0.0;
    if (m == 3.0 && (1.55 - (p.y-0.93)*1.10 - p.z)*0.673 < 0.004 && windscreen(p.xy) > 0.0) m = 0.0;
    // how open the surface is: a few steps along the normal, near and far
    float ao = 0.0, w = 0.0;
    for (int i = 1; i <= 7; i++) { float s = 0.006*pow(1.75, float(i)); float k = 1.0/float(i); ao += k*clamp(map(p + n*s)/s, 0.0, 1.0); w += k; }
    ao /= w;
    o0 = vec4(n*0.5 + 0.5, 1.0);
    float z = floor(clamp(log2(t/0.25)/3.6, 0.0, 0.9999)*2048.0);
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
