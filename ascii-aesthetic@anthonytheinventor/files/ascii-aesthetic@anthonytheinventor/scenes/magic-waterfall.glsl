// drift: summer
// Pass 1: a hidden waterfall in an enchanted forest at night. 2x3 samples per character cell.
// The camera stands still on the bank of a pool. Two ancient trees frame the glade and their
// boughs meet overhead. A waterfall drops down a mossy cliff, with smaller falls beside it,
// into a pool that mirrors everything above it. Mushrooms and flower buds glow, fireflies wander.
// The moon crosses the gap in the trees, and the light turns from blue to violet to green and gold.
// Now and then: a ring of light runs out over the pool and wakes the mushrooms as it reaches
// them, a pale deer comes down to drink, a star falls.
//
// The picture is a stack of flat layers. The pool is drawn by bending the sample point upwards
// before the far layers are drawn, so the mirror image costs nothing extra.
// All clocks wrap where the pattern repeats, so the picture stays steady however late it is.
// rgb = colour, a = how strongly the surface glows (used for the bloom).
uniform float u_time;
uniform float u_aspect;

#define PX 0.0045        // width of one sample (the picture is 1 high)
#define SHORE -0.150     // where the pool meets the foot of the cliff
#define TAU 6.2831853
#define PULSE 53.0       // seconds between the rings of light
#define VISIT 167.0      // seconds between the visits of the deer

float h1(float n) { n = fract(mod(n, 4096.0) * 0.1031); n *= n + 33.33; n *= n + n; return fract(n); }
float h2(vec2 p) { vec3 q = fract(vec3(mod(p, 4096.0).xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float vnoise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(h2(i), h2(i + vec2(1.0, 0.0)), f.x), mix(h2(i + vec2(0.0, 1.0)), h2(i + vec2(1.0, 1.0)), f.x), f.y);
}
// A clock for scrolling noise: the noise repeats every 4096 cells.
float clock(float rate) { return mod(u_time * rate, 4096.0); }
// A slow wave, n seconds long.
float wave(float n, float ph) { return sin(TAU * (fract(u_time / n) + ph)); }
// Coverage of the inside of an edge, e inside it.
float edge(float e) { return clamp(e / PX * 0.7 + 0.5, 0.0, 1.0); }
float bell(float x) { return exp(-min(x * x, 40.0)); }
// Distance from p to the line a-b; the second number says how far along it.
vec2 line(vec2 p, vec2 a, vec2 b) { vec2 d = b - a; float h = clamp(dot(p - a, d) / dot(d, d), 0.0, 1.0); return vec2(length(p - a - d * h), h); }

// The top of the near bank: higher on the left.
float bank(float x) { float s = smoothstep(0.24, 0.92, abs(x)); return -0.452 + (x < 0.0 ? 0.36 : 0.27) * s + 0.02 * sin(x * 13.0); }

// A deer at the water, facing left. p in units of its height at the shoulder. down = 0 watching, 1 drinking.
float deer(vec2 p, float down) {
    vec2 b = (p - vec2(0.08, 0.90)) / vec2(0.50, 0.19 + 0.05 * p.x);
    float d = (length(b) - 1.0) * 0.18;
    vec2 head = mix(vec2(-0.62, 1.58), vec2(-0.80, 0.22), down);
    vec2 n = line(p, vec2(-0.28, 0.95), head);
    d = min(d, n.x - mix(0.16, 0.06, n.y));
    vec2 nose = head + mix(vec2(-0.24, -0.09), vec2(-0.12, -0.12), down);
    n = line(p, head, nose);
    d = min(d, n.x - 0.105 + 0.045 * n.y);
    d = min(d, line(p, head, head + vec2(0.17, 0.20)).x - 0.035);
    // four legs and a short tail
    n = line(p, vec2(-0.30, 0.8), vec2(-0.36, 0.0)); d = min(d, n.x - mix(0.08, 0.035, n.y));
    n = line(p, vec2(-0.20, 0.8), vec2(-0.20, 0.0)); d = min(d, n.x - mix(0.07, 0.035, n.y));
    n = line(p, vec2(0.46, 0.85), vec2(0.56, 0.0)); d = min(d, n.x - mix(0.11, 0.035, n.y));
    n = line(p, vec2(0.42, 0.85), vec2(0.40, 0.0)); d = min(d, n.x - mix(0.10, 0.035, n.y));
    return min(d, line(p, vec2(0.55, 1.0), vec2(0.66, 0.88)).x - 0.04);
}

vec4 scene(vec2 uv) {
    float W = 0.5 * u_aspect;
    vec2 p = vec2((uv.x - 0.5) * u_aspect, 0.5 - uv.y);
    // the camera breathes: near things move more than far ones
    vec2 cam = vec2(0.0035 * wave(41.0, 0.0), 0.0022 * wave(29.0, 0.3));
    vec2 nr = p + cam * 2.5;                      // the foreground
    p += cam;

    // ---- the light of the hour: blue moonlight, violet dusk, green and gold morning
    float hour = 3.0 * fract(u_time / 660.0);
    vec3 m = vec3(smoothstep(1.0, 0.25, min(hour, 3.0 - hour)), smoothstep(1.0, 0.25, abs(hour - 1.0)), smoothstep(1.0, 0.25, abs(hour - 2.0)));
    m /= m.x + m.y + m.z + 0.001;
    vec3 skyc = m.x * vec3(0.10, 0.34, 0.72) + m.y * vec3(0.52, 0.22, 0.70) + m.z * vec3(0.20, 0.62, 0.52);
    vec3 beam = m.x * vec3(0.55, 0.85, 1.00) + m.y * vec3(1.00, 0.62, 0.90) + m.z * vec3(1.00, 0.84, 0.42);
    vec3 moss = m.x * vec3(0.10, 0.50, 0.42) + m.y * vec3(0.16, 0.38, 0.44) + m.z * vec3(0.24, 0.50, 0.14);

    // the ring of light on the pool: seconds since it set out
    float since = fract(u_time / PULSE) * PULSE;
    float ringr = since * 0.13, ringa = smoothstep(0.0, 0.6, since) * smoothstep(9.0, 5.0, since);

    // ---- the pool turns the sample point up into the mirrored scene
    float depth = SHORE + 0.012 * sin(p.x * 9.0 + 1.0) - p.y;
    float wet = edge(depth);
    vec2 q = p;
    float wav = 0.0, rd = 0.0;
    vec2 fl = vec2(0.0);
    if (depth > 0.0) {
        float far = 1.0 / (depth + 0.07);         // 14 at the far shore, 3 at our feet
        fl = vec2(p.x * far * 0.30, far);
        rd = length(vec2(p.x, depth * 2.6));
        // rings running out from the foot of the fall, and a breeze
        wav = sin(rd * 75.0 / (1.0 + rd) - TAU * fract(u_time * 0.55)) * exp(-rd * 2.2) * 0.8;
        wav += (vnoise(vec2(fl.x * 5.0, far * 5.0 + clock(0.7))) - 0.5) * 1.5;
        q.y = SHORE + depth * 1.45 + wav * 0.012;
        q.x += wav * 0.05 * (0.25 + depth * 1.6);
    }

    // ---- the sky in the gap, the moon, a few stars
    float mt = fract(u_time / 1500.0);
    vec2 mp = vec2(0.25 * sin(TAU * mt) + 0.05, 0.385 + 0.02 * cos(TAU * mt * 2.0));
    float md = length(q - mp);
    vec3 c = skyc * (0.55 + 0.9 * smoothstep(0.55, 0.15, q.y)) + beam * 0.55 * exp(-md * 6.0);
    float g = 0.0;
    {
        vec2 s = floor(q * 45.0);
        float r = h2(s + 200.0);
        c += (1.0 - 0.9 * m.z) * step(0.955, r) * bell(length(fract(q * 45.0) - 0.5) * 4.0) * (0.55 + 0.45 * sin(TAU * fract(u_time * 0.21 + r * 31.0))) * smoothstep(0.1, 0.2, md);
        float disc = edge(0.075 - md);
        float mare = vnoise((q - mp) * 34.0 + 7.0);
        c = mix(c, (beam * 0.45 + 0.42) * (0.84 + 0.20 * smoothstep(0.3, 0.6, mare)), disc);
        g = 0.30 * disc;
        // a falling star
        float ft = fract(u_time / 89.0) * 89.0 - 30.0;
        vec2 l = line(q, vec2(-0.32, 0.47) + vec2(0.42, -0.13) * ft, vec2(-0.32, 0.47) + vec2(0.42, -0.13) * (ft - 0.22));
        float st = step(0.0, ft) * smoothstep(1.3, 0.7, ft) * bell(l.x * 260.0) * (1.0 - l.y);
        c += st; g += st * 0.6;
    }

    // ---- two rows of far trees, sinking into the mist
    for (int i = 0; i < 2; i++) {
        float fi = float(i);
        float u = q.x * (13.0 - 4.0 * fi) + 3.3 + 7.0 * fi;
        float r = h1(floor(u) + 40.0 * fi + 100.0);
        float top = 0.325 - 0.03 * fi + 0.10 * r + 0.32 * q.x * q.x;
        float hgt = top - q.y;
        // tiers of drooping branches
        float hw = hgt * (1.9 - 0.4 * fi) * (0.62 + 0.38 * fract(hgt * (26.0 - 6.0 * fi)));
        float a = edge((min(hw, 0.62) - abs(fract(u) - 0.5)) / (13.0 - 4.0 * fi)) * step(0.0, hgt);
        c = mix(c, mix(skyc * (0.52 - 0.26 * fi), beam * 0.35, 0.35 * smoothstep(0.02, 0.20, hgt) * (1.0 - fi)), a);
        g *= 1.0 - a;
    }

    // ---- the cliff: ledges of rock with moss on top, wrapped round the pool
    float ax = abs(q.x);
    float n = vnoise(q * vec2(9.0, 8.0) + 20.0), n2 = vnoise(q * vec2(31.0, 34.0) + 50.0);
    float top = 0.262 + 0.20 * smoothstep(0.07, 0.42, ax) + 0.05 * (n - 0.5) * smoothstep(0.05, 0.12, ax);
    float ca = edge(top - q.y);
    if (ca > 0.0) {
        float ly = q.y * 11.0 + 1.6 * n + 2.0 * ax;
        float row = floor(ly), fy = ly - row;
        float bx = q.x * (6.0 + 3.0 * h1(row + 30.0)) + 9.0 * h1(row + 60.0);
        float blk = h2(vec2(floor(bx), row + 90.0)), fx = fract(bx);
        float face = 0.45 + 0.75 * blk;
        face *= smoothstep(0.0, 0.10, fx) * (0.45 + 0.55 * smoothstep(0.0, 0.55, fy));
        // the fall lights the rock beside it
        float lit = 0.50 + 0.60 * exp(-ax * 4.2);
        vec3 rock = mix(skyc, vec3(0.30, 0.34, 0.42), 0.5) * face * lit * 0.85;
        float ms = smoothstep(0.52, 0.72, fy + 0.8 * (n2 - 0.5)) * smoothstep(0.25, 0.5, blk + 0.3 * n);
        rock = mix(rock, moss * (0.45 + 1.0 * n2) * (0.55 + 0.9 * exp(-ax * 2.6)), ms * (0.35 + 0.55 * smoothstep(0.16, 0.30, ax)));
        // bushes along the rim and down the sides
        float bush = smoothstep(0.47, 0.56, n + 0.35 * (n2 - 0.5) + 0.25 * smoothstep(0.06, 0.0, top - q.y) - 0.24 + 0.55 * smoothstep(0.24, 0.55, ax)) * smoothstep(0.085, 0.14, ax);
        rock = mix(rock, moss * (0.30 + 1.6 * n2 * n2 + 0.5 * smoothstep(0.03, 0.0, top - q.y)), bush);
        // the sides of the glade melt into a pale haze, which the old trees stand out against
        float hz = smoothstep(0.30, 0.66, ax) * (0.62 + 0.25 * n);
        rock = mix(rock, skyc * 0.52 + beam * 0.16 + moss * 0.20, hz);
        // younger trees standing in it
        float u = q.x * 13.0 + 0.5 + 0.35 * sin(q.y * 7.0 + 2.0 * floor(q.x)), tr = h1(floor(u) + 333.0);
        float bole = edge((0.10 + 0.13 * fract(tr * 7.0) - abs(fract(u) - 0.5 - 0.3 * (tr - 0.5))) / 13.0) * step(0.30, tr) * step(0.40, ax);
        rock = mix(rock, skyc * 0.13 + moss * 0.10, bole * (0.55 + 0.45 * fract(tr * 19.0)));
        c = mix(c, rock, ca);
        g *= 1.0 - ca;
    }

    // ---- the falls: x of the middle, y of the lip, y of the foot, half width
    float foam = 0.0;
    for (int i = 0; i < 5; i++) {
        vec4 f = i == 0 ? vec4(-0.005, 0.276, SHORE, 0.088) : i == 1 ? vec4(0.142, 0.092, SHORE, 0.036)
               : i == 2 ? vec4(-0.143, 0.022, SHORE, 0.030) : i == 3 ? vec4(-0.318, 0.172, SHORE, 0.016) : vec4(0.292, 0.130, SHORE, 0.018);
        float fi = float(i), d = f.y - q.y, dx = q.x - f.x - (i == 0 ? 0.016 * sin(q.y * 13.0) : 0.006 * sin(q.y * 31.0 + fi));
        foam += bell(dx / (f.w * 1.5 + 0.012)) * bell((q.y - f.z - 0.012) / 0.030) * (0.4 + 5.0 * f.w);
        if (d < -0.012 || q.y < f.z - 0.015 || abs(dx) > f.w * 1.8) continue;
        float dn = d / (f.y - f.z);
        // falling water speeds up, so the streaks stretch: they follow the time since the lip
        float tau = sqrt(max(d, 0.0) + 0.012);
        float s1 = vnoise(vec2(dx * 95.0 + 17.0 * fi + 300.0, tau * 8.0 - clock(3.1)));
        float s2 = vnoise(vec2(dx * 30.0 + 31.0 * fi + 500.0, tau * 6.0 - clock(2.2)));
        // what the rock under it does: a ragged edge, and stones that part the water
        float rk = vnoise(vec2(dx * 30.0 + 13.0 * fi + 800.0, dn * 5.0 + 7.0 * fi));
        float hw = f.w * ((i < 3 ? 0.80 : 0.35 + 0.5 * smoothstep(0.0, 0.3, dn)) + 0.12 * dn + 0.42 * rk);
        float a = edge(hw * (1.0 + 0.35 * (s2 - 0.5)) - abs(dx)) * edge(d + (i == 0 ? 0.012 : 0.028) * (rk - 0.5) - 0.10 * abs(dx) * abs(dx));
        if (i == 0) a *= 1.0 - 0.85 * smoothstep(0.30, 0.22, rk) * smoothstep(0.30, 0.45, dn) * smoothstep(0.95, 0.8, dn);
        float br = smoothstep(0.32, 0.68, 0.76 * s1 + 0.24 * s2);
        br = 0.17 + 0.76 * br + 0.30 * smoothstep(0.030, 0.0, d) + 0.15 * smoothstep(0.85, 1.0, dn);
        vec3 w = mix(skyc * 0.45 + vec3(0.02, 0.14, 0.20), beam * 0.34 + vec3(0.42, 0.50, 0.54), min(br, 1.0));
        c = mix(c, w, a);
        g = mix(g, 0.10 * br * br, a);
    }

    // ---- spray and mist, rolling up from the foot of the falls
    {
        float k = vnoise(vec2(q.x * 7.0 + 60.0, q.y * 9.0 - clock(0.42)));
        k = 0.55 * k + 0.45 * vnoise(vec2(q.x * 17.0 + clock(0.13), q.y * 19.0 - clock(0.9)));
        float mist = foam * smoothstep(0.15, 0.65, k) * 1.1;
        mist += 0.50 * bell(q.x / 0.36) * bell((q.y - SHORE) / 0.12) * smoothstep(0.25, 0.75, k);
        mist = clamp(mist, 0.0, 0.80);
        c = mix(c, beam * 0.14 + vec3(0.30, 0.40, 0.45), mist);
        g += 0.06 * mist;
        // a bow in the spray
        float bd = (length(q - vec2(0.02, SHORE - 0.02)) - 0.235) / 0.030;
        vec3 bow = clamp(vec3(1.2 - abs(bd - 0.9) * 1.4, 1.2 - abs(bd) * 1.4, 1.2 - abs(bd + 0.9) * 1.4), 0.0, 1.0);
        c += bow * 0.16 * smoothstep(0.0, 0.8, wave(97.0, 0.1)) * (0.4 + k) * step(SHORE, q.y);
    }

    // ---- the deer, on the stones at the right of the pool
    {
        float vt = fract(u_time / VISIT) * VISIT;
        float here = smoothstep(20.0, 26.0, vt) * smoothstep(68.0, 62.0, vt);
        vec2 dp = (q - vec2(0.445, SHORE + 0.006)) / 0.106;
        if (here > 0.0 && abs(dp.x) < 1.6 && dp.y < 2.0) {
            float down = smoothstep(37.0, 40.0, vt) * smoothstep(53.0, 50.5, vt);
            float a = edge(-deer(dp, down) * 0.106) * here * (1.0 - 0.6 * wet);
            c = mix(c, (beam * 0.4 + 0.55) * (0.72 + 0.30 * smoothstep(0.5, 1.0, dp.y)), a);
            g += 0.20 * a;
        }
    }

    // ---- the surface of the pool
    if (wet > 0.0) {
        c = c * mix(vec3(0.62, 0.74, 0.82), vec3(0.42, 0.60, 0.72), smoothstep(0.0, 0.28, depth)) + skyc * 0.10;
        g *= 0.5;
        // crests that catch the light
        float crest = smoothstep(0.42, 0.95, wav);
        c += beam * crest * (0.12 + 0.55 * exp(-abs(p.x) * 5.0)) * exp(-depth * 2.0);
        // the ring of light
        float r = ringa * (bell((rd - ringr) / 0.028) + 0.30 * smoothstep(0.30, 0.0, ringr - rd) * step(rd, ringr));
        c += vec3(0.25, 0.95, 0.85) * r * 0.85;
        g += 0.45 * r;
    }

    // ---- shafts of light from the gap, fanning down across the glade
    {
        vec2 s = p - vec2(mp.x * 0.5 + 0.10, 0.75);
        float an = s.x / max(-s.y, 0.1);
        float ray = vnoise(vec2(an * 11.0 + 80.0 + clock(0.035), clock(0.05)));
        c += beam * 0.26 * smoothstep(0.48, 0.85, ray) * smoothstep(-0.42, 0.25, p.y) * smoothstep(0.75, 0.2, abs(an));
    }

    // ---- the near bank, the two old trees and the boughs that join them: all one dark shape with lit edges
    float sd = nr.x < 0.0 ? -1.0 : 1.0, nx = abs(nr.x);
    float fn = vnoise(nr * vec2(10.0, 11.0) + 400.0), fn2 = vnoise(nr * 38.0 + 600.0);
    float y = nr.y;
    // inner edge of the trunk: bulging, flaring into roots below and into boughs above
    float low = max(-0.16 - y, 0.0), high = max(y - 0.16, 0.0);
    float knee = low * (0.75 + 0.25 * sin(y * 70.0 + 3.0 * fn));
    float in0 = W - (sd < 0.0 ? 0.250 + 0.6 * high + 3.4 * high * high : 0.165 - 0.35 * high + 2.2 * high * high) + sd * 0.020 * sin(y * 10.0 + sd) - 3.0 * knee * knee;
    float tk = nx - in0 + 0.022 * (fn - 0.5);
    float trunk = edge(tk);
    if (trunk > 0.0) {
        // bark in long twisted ridges, lit where it turns towards the fall
        float bark = vnoise(vec2((nx - 0.5 * low * low) * 34.0 + 2.2 * sin(y * 6.0 + sd) + 700.0, y * 5.0 + 1.6 * fn));
        float rim = exp(-max(tk, 0.0) * 20.0);
        float ridge = smoothstep(0.38, 0.72, bark);
        vec3 b = mix(skyc * 0.5 + 0.05, vec3(0.30, 0.22, 0.26), 0.5) * (0.22 + 0.95 * ridge) * (0.55 + 1.4 * rim);
        b += beam * 0.50 * rim * rim * (0.35 + 0.65 * ridge);
        b = mix(b, moss * (0.30 + 1.1 * fn2) * (0.55 + 0.9 * rim), smoothstep(0.55, 0.68, fn + 0.5 * low) * 0.85);
        c = mix(c, b, trunk);
        g *= 1.0 - trunk;
    }
    // leaves overhead, ragged below, with vines hanging out of them
    {
        float side = smoothstep(0.20, W, nx);
        float hang = 0.462 - (sd < 0.0 ? 0.30 : 0.44) * side * side - 0.13 * (fn - 0.5) * (0.4 + side);
        float lf = edge((y - hang) * 0.6 + 0.045 * (fn2 - 0.5));
        float vu = nr.x * 27.0;
        float vi = floor(vu), vr = h1(vi + 210.0);
        float sway = 0.22 * sin(TAU * fract(u_time * 0.09 + vr * 5.0) + y * 6.0) * smoothstep(0.45, 0.1, y);
        float len = 0.04 + 0.26 * fract(vr * 9.7) * smoothstep(0.18, 0.45, nx);
        float vy = hang - y, vd = abs(fract(vu) - 0.5 - sway) / 27.0;
        float has = step(0.45, vr) * step(0.20, nx);
        float vine = has * step(vy, len) * step(-0.05, vy) * edge(0.0022 + 0.003 * step(0.5, fract(y * 34.0 + vr)) - vd);
        c = mix(c, moss * 0.55, vine * 0.9);
        // a bud of light at the tip of each vine
        float bud = has * bell(length(vec2(vd, vy - len)) / 0.0100) * (0.65 + 0.35 * sin(TAU * fract(u_time * 0.07 + vr * 13.0)));
        vec3 bc = fract(vr * 23.0) < 0.5 ? vec3(0.45, 0.95, 1.0) : vec3(1.0, 0.60, 0.95);
        c = mix(c, bc, bud); g += 0.7 * bud;
        vec3 lc = moss * (0.16 + 1.25 * smoothstep(0.42, 0.85, fn2) * (0.50 + 0.9 * smoothstep(0.12, 0.0, y - hang))) + skyc * 0.05;
        c = mix(c, lc, lf);
        g *= 1.0 - lf;
    }
    // the bank at our feet, with ferns against the water
    {
        float by = bank(nr.x);
        float bu = nr.x * 11.0 + 0.6 * sin(TAU * fract(u_time * 0.05)) * 0.12;
        float br = h1(floor(bu) + 810.0);
        vec2 fp = vec2((fract(bu) - 0.5) / 11.0, y - by + 0.01);
        // each fern is a fan of arching fronds
        float an = atan(fp.x, max(fp.y, 0.001)), rr = length(fp);
        float fern = edge((0.035 + 0.055 * br) * (0.45 + 0.55 * abs(cos(an * 4.5 + br * 3.0))) - rr) * step(0.0, fp.y);
        float a = max(edge(by - y + 0.03 * (fn2 - 0.5)), fern);
        vec3 b = moss * (0.14 + 0.75 * smoothstep(0.35, 0.8, fn2) * smoothstep(-0.26, 0.02, y - by) + 0.70 * fern * smoothstep(0.01, 0.07, rr));
        c = mix(c, b, a);
        g *= 1.0 - a;
    }

    // ---- glowing mushrooms on the bank and the roots, and fireflies
    vec3 halo = vec3(0.0);
    for (int i = 0; i < 9; i++) {
        float fi = float(i), r = h1(fi + 900.0), r2 = fract(r * 17.3);
        float s = i < 5 ? -1.0 : 1.0;
        float mx = s * (W - 0.09 - 0.085 * (s < 0.0 ? fi : fi - 5.0) - 0.03 * r);
        float sz = 0.026 + 0.022 * r2;
        float my = bank(mx) + 0.008;
        vec2 d = (nr - vec2(mx, my)) / sz;
        // brighter when the ring of light arrives
        float pul = 0.85 + 0.20 * sin(TAU * fract(u_time * 0.045 + r)) + 0.60 * bell((since - 5.2 - 1.4 * r) / 1.1);
        vec3 mc = r2 < 0.45 ? vec3(0.30, 0.95, 0.90) : r2 < 0.75 ? vec3(0.95, 0.45, 0.95) : vec3(0.55, 0.60, 1.0);
        float stem = edge((0.20 - abs(d.x)) * sz) * step(-0.6, d.y) * step(d.y, 1.4);
        vec2 e = vec2(d.x, (d.y - 1.15) * 1.25);
        float cap = edge((1.0 - length(e)) * sz) * step(0.0, e.y);
        halo = max(halo, mc * 0.26 * pul * exp(-min(dot(d, d) * 0.14, 30.0)) * (1.0 - cap));
        c = mix(c, mc * 0.55 * pul + 0.12, stem);
        c = mix(c, mix(mc, vec3(1.0), clamp(0.40 * pul - 0.32, 0.0, 0.28)) * (0.70 + 0.45 * e.y) * min(pul, 1.3), cap);
        g = max(g, cap * min(0.45 * pul, 0.8));
    }
    c += halo;
    for (int i = 0; i < 12; i++) {
        float fi = float(i), r = h1(fi + 950.0), r2 = fract(r * 31.7), r3 = fract(r * 77.1);
        vec2 f = vec2((r * 2.0 - 1.0) * 0.62 + 0.13 * wave(31.0 + 23.0 * r2, r3) + 0.03 * wave(9.0 + 5.0 * r3, r), -0.13 + 0.30 * (r2 - 0.5) + 0.07 * wave(23.0 + 17.0 * r3, r2) + 0.02 * wave(7.0 + 4.0 * r, r3));
        float on = smoothstep(-0.35, 0.6, wave(6.0 + 6.0 * r2, r));
        float a = on * bell(length(nr - f) / 0.0070), h = on * bell(length(nr - f) / 0.024);
        c += vec3(1.0, 0.78, 0.30) * (a * 1.1 + 0.20 * h);
        g += a * 0.9;
    }

    // deepen the shade, so that the water and the lights stand out in characters
    c = max(c, 0.0);
    return vec4(min(c * (0.85 + 0.65 * dot(c, vec3(0.30, 0.55, 0.15))), 1.0), clamp(g, 0.0, 1.0));
}
