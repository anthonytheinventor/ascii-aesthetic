// drift: leaves
// Pass 1: the Tunnel of Trees, a narrow road along a lake shore, on an
// October evening. 2x3 samples per character cell. A narrow road with no centre line and no
// shoulders winds and dips along the bluff under maple, beech, birch and oak that meet overhead.
// We drive south, so the lake and the low sun are on the right, seen between the trunks.
// Now and then: a mailbox with a cottage behind it, a curve sign, a deer, a car coming the other
// way, and once in a while Trillium Woods Coffee, a dark log building with green trim.
// The places are not where a map puts them: the drive never ends.
//
// The forest is a stack of flat cut-outs, one every LS metres, each with a hole where the road
// goes through. They are laid over each other front to back, so there is no ray marching.
// Bends and hills slide each cut-out sideways and up or down. Distances are kept relative to
// the camera, so the picture stays steady however long u_time has been running.
// rgb = colour, a = how strongly the surface glows (used for the bloom).
uniform float u_time;
uniform float u_aspect;

#define LS 3.0           // metres between cut-outs
#define NS 24            // how many are drawn
#define FAR 72.0         // LS * NS: everything has melted into the haze by here
#define FOC 0.78         // focal length
#define HORIZON 0.62
#define PS 0.0055        // width of one sample at one metre
#define SPEED 2.3        // metres a second: a slow roll, so the characters stay calm
#define CAMH 1.25        // eye height in the car
#define RW 2.6           // half width of the tarmac
#define LA 10.0          // the camera looks at the road this far ahead
#define LE 90.0          // one roadside event in each stretch of this length
#define TAU 6.2831853
#define WAVES vec4(173.0, 71.0, 97.0, 41.0)   // lengths of the bends (two) and the hills (two)
#define SUNX 0.74        // where the sun is, to the right of the way the road runs on average

float h1(float n) { n = fract(mod(n, 4096.0) * 0.1031); n *= n + 33.33; n *= n + n; return fract(n); }
float h2(vec2 p) { vec3 q = fract(vec3(mod(p, 4096.0).xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float vnoise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(h2(i), h2(i + vec2(1.0, 0.0)), f.x), mix(h2(i + vec2(0.0, 1.0)), h2(i + vec2(1.0, 1.0)), f.x), f.y);
}
// How much of a detail of the given size survives when one sample covers fp of it.
float vis(float size, float fp) { return clamp(1.6 - 1.6 * fp / size, 0.0, 1.0); }
// Coverage of a thin shape (half width hw) by a sample of width fp, at distance d from its middle.
float cover(float hw, float d, float fp) { return clamp((hw - d) / fp + 0.5, 0.0, 1.0) * min(1.0, 2.0 * hw / fp + 0.25); }
// Coverage of the inside of an edge, e metres in.
float edge(float e, float fp) { return clamp(e / (2.0 * fp + 0.03) + 0.5, 0.0, 1.0); }

// Where the road is z metres ahead: x to the right, y up. ph and pm say where we are along it.
vec2 road(float z, vec4 ph, float pm) {
    vec4 s = sin(ph + z * TAU / WAVES);
    return vec2(s.x * (6.0 + 4.5 * sin(pm + z * TAU / 463.0)) + 2.4 * s.y, 1.5 * s.z + 0.55 * s.w);
}

vec3 leaf(float r) {
    return r < 0.28 ? vec3(1.00, 0.56, 0.12) : r < 0.58 ? vec3(1.00, 0.84, 0.24) : r < 0.72 ? vec3(0.95, 0.18, 0.26)
         : r < 0.84 ? vec3(0.74, 0.36, 0.12) : r < 0.93 ? vec3(0.64, 0.78, 0.20) : vec3(0.12, 0.42, 0.28);
}

// The lettering sheet (tools/make_trees_atlas.py): four lines. p is 0..1 inside the line, y down.
float ink(float line, vec2 p) { return smoothstep(0.30, 0.62, texture2D(cogl_sampler1, vec2(clamp(p.x, 0.0, 1.0), (line + clamp(p.y, 0.0, 1.0)) * 0.25)).r); }

// Sunset over the lake. b = which way we look: x to the right, y up, as slopes. mood 0 gold, 1 pink.
vec4 sky(vec2 b, float mood, float suny) {
    vec3 lo = mix(vec3(1.00, 0.62, 0.22), vec3(1.00, 0.42, 0.40), mood);
    vec3 mi = mix(vec3(0.96, 0.34, 0.44), vec3(0.62, 0.30, 0.66), mood);
    vec3 hi = mix(vec3(0.16, 0.38, 0.66), vec3(0.12, 0.20, 0.58), mood);
    float glow = 0.0;
    // the sky in flat stripes; the lake gives them back, darker and bluer
    float v = (floor(abs(b.y) * 22.0) + 0.5) / 22.0;
    vec3 c = mix(lo, mi, smoothstep(0.0, 0.30, v));
    c = mix(c, hi, smoothstep(0.22, 0.80, v)) * 0.86;
    vec2 q = vec2(b.x - SUNX, abs(b.y) - suny);
    float r = length(q);
    c += vec3(1.0, 0.45, 0.18) * 0.45 * exp(-max(r - 0.20, 0.0) * 5.0);
    if (b.y > 0.0) {
        // the sun, with slats sliding through its lower half
        if (r < 0.20) {
            float u = q.y / 0.20;
            if (fract(u * 4.0 + u_time * 0.08) > clamp(0.30 - u * 0.6, 0.0, 0.75)) {
                c = mix(vec3(1.0, 0.22, 0.42), vec3(1.0, 0.80, 0.34), smoothstep(-0.6, 0.8, u));
                glow = 0.40;
            }
        }
        // an island lying low on the horizon
        float isl = (b.x - SUNX + 0.80) / 0.30;
        if (b.y < 0.014 * (1.0 - isl * isl)) c = vec3(0.16, 0.10, 0.24);
    } else {
        c = mix(c * 0.62, vec3(0.04, 0.26, 0.40), 0.42);
        // the sun's path across the water, breaking into bars towards us
        float bars = mix(0.5, step(0.5, fract(0.9 / (0.03 - b.y) + u_time * 0.25)), vis(b.y * b.y + 0.001, 0.0045));
        float path = smoothstep(0.07 - 0.5 * b.y, 0.0, abs(q.x)) * bars;
        c = mix(c, vec3(1.0, 0.72, 0.40), 0.85 * path);
        glow = 0.30 * path;
    }
    return vec4(c, glow);
}

// A car coming the other way. p is metres from the middle of its front, at road level.
vec4 car(vec2 p, float id, vec3 amb, out float glow) {
    float ax = abs(p.x);
    glow = 0.0;
    // the glare of the headlamps
    vec2 hq = vec2(ax - 0.64, p.y - 0.72);
    float glare = exp(-dot(hq, hq) * 5.0);
    if (p.y < 0.0 || p.y > 1.55 || ax > 0.95) { glow = glare; return vec4(1.0, 0.96, 0.86, 0.75 * glare); }
    float r = h1(id * 3.0 + 2.0);
    vec3 bc = r < 0.3 ? vec3(0.62, 0.64, 0.68) : r < 0.55 ? vec3(0.06, 0.06, 0.08) : r < 0.8 ? vec3(0.50, 0.07, 0.09) : vec3(0.08, 0.22, 0.42);
    vec3 c = bc * amb * (0.6 + 0.8 * smoothstep(0.4, 1.0, p.y));
    if (p.y > 0.98) {
        if (ax > 0.86 - 0.22 * (p.y - 0.98) / 0.57) { glow = glare; return vec4(1.0, 0.96, 0.86, 0.75 * glare); }
        c = ax < 0.74 - 0.2 * (p.y - 0.98) && p.y < 1.48 ? mix(vec3(0.03, 0.04, 0.08), amb * 0.5, smoothstep(1.0, 1.5, p.y)) : c * 1.3;
    } else if (p.y < 0.22) c = ax > 0.5 ? vec3(0.02) : vec3(0.0);
    else if (abs(p.y - 0.72) < 0.10 && ax > 0.40 && ax < 0.88) { c = vec3(1.0, 0.98, 0.90); glow = 1.0; }
    else if (p.y < 0.62 && p.y > 0.36 && ax < 0.45) c = vec3(0.03);
    glow = max(glow, glare * 0.8);
    return vec4(mix(c, vec3(1.0, 0.96, 0.86), glare * 0.7), 1.0);
}

// The thing beside the road. kind: 0 the coffee shop's sign, 1 a mailbox, 2 a deer, 3 a curve sign.
// p is metres from its foot, x towards the road. fp = the width of a sample.
vec4 thing(float kind, vec2 p, float fp, vec3 amb, vec3 sun, out float glow) {
    glow = 0.0;
    float ax = abs(p.x);
    if (kind < 0.5) {
        // a painted board on two posts, lit from above: cream letters on dark green
        vec2 q = vec2((p.x + 1.45) / 2.9, (2.95 - p.y) / 1.9);
        if (q.x > 0.0 && q.x < 1.0 && q.y > 0.0 && q.y < 1.0) {
            float e = min(min(q.x, 1.0 - q.x) * 2.9, min(q.y, 1.0 - q.y) * 1.9);
            float row = floor(q.y * 3.0);
            vec2 w = vec2(q.x * 1.10 - 0.05, fract(q.y * 3.0) * 1.30 - 0.15);
            if (row > 0.5) w.x = (w.x - 0.5) * 1.5 + 0.5;
            float txt = mix(0.34, ink(row, w) * step(abs(w.x - 0.5), 0.5) * step(abs(w.y - 0.5), 0.5), vis(0.16, fp));
            vec3 c = mix(vec3(0.03, 0.15, 0.09), vec3(1.0, 0.93, 0.74), txt);
            if (e < 0.07) { c = vec3(0.80, 0.70, 0.50); txt = 0.5; }
            glow = 0.75 * txt;
            return vec4(c, 1.0);
        }
        return vec4(vec3(0.20, 0.13, 0.09) * (amb + sun * 0.4), cover(0.07, abs(ax - 1.20), fp) * step(p.y, 1.2) * step(0.0, p.y));
    }
    if (kind < 1.5) {
        // a mailbox on a post, its flag up
        vec3 c = vec3(0.22, 0.15, 0.11);
        float a = cover(0.05, ax, fp) * step(p.y, 1.05);
        vec2 b = vec2(p.x - 0.14, p.y - 1.19);
        if (abs(b.x) < 0.30 && abs(b.y) < 0.15 + 0.03 * step(abs(b.x), 0.24)) { c = vec3(0.70, 0.72, 0.78); a = 1.0; }
        if (abs(b.x - 0.16) < 0.03 && b.y > 0.0 && b.y < 0.36) { c = vec3(0.90, 0.12, 0.10); a = 1.0; }
        return vec4(c * (amb * 1.3 + sun * 0.7), a * step(0.0, p.y));
    }
    if (kind < 2.5) {
        // a white-tailed deer, standing with its head up, watching
        vec3 c = vec3(0.40, 0.27, 0.17);
        vec2 b = (p - vec2(-0.03, 1.00)) / vec2(0.50, 0.27);
        float a = step(dot(b, b), 1.0);
        // hind legs, bent at the hock, and straight forelegs
        float hind = min(abs(p.x + 0.40 + 0.10 * abs(p.y - 0.45)), abs(p.x + 0.30 + 0.10 * abs(p.y - 0.45)));
        float fore = min(abs(p.x - 0.36), abs(p.x - 0.27));
        a = max(a, cover(0.04, min(hind, fore), fp) * step(p.y, 1.0));
        // neck, head, muzzle, ears
        if (p.y > 1.0 && p.y < 1.72) a = max(a, cover(0.10 - 0.03 * (p.y - 1.0), abs(p.x - 0.40 - (p.y - 1.0) * 0.30), fp));
        b = (p - vec2(0.70, 1.74)) / vec2(0.20, 0.10);
        if (dot(b, b) < 1.0) a = 1.0;
        float ear = 0.14 + 0.04 * step(0.9, sin(u_time * 1.3));
        if (abs(p.x - 0.56 + (p.y - 1.80) * 0.5) < 0.04 && p.y > 1.78 && p.y < 1.82 + ear) a = 1.0;
        if (p.x < -0.44 && p.y > 0.98 && p.y < 1.22) c = vec3(0.90, 0.88, 0.82);       // the white tail
        if (p.y < 0.86 && p.y > 0.74 && ax < 0.40) c *= 1.4;
        return vec4(c * (amb * 1.2 + sun * (0.20 + 0.35 * smoothstep(0.9, 1.3, p.y))), a * step(0.0, p.y));
    }
    // a yellow diamond with a bending arrow
    float dm = ax + abs(p.y - 2.20);
    vec3 c = vec3(0.30, 0.31, 0.33);
    float a = cover(0.04, ax, fp) * step(p.y, 2.2);
    if (dm < 0.52) {
        c = vec3(1.0, 0.78, 0.08) * 1.5;
        a = 1.0;
        float bend = p.y < 2.22 ? abs(p.x + 0.08) : abs(p.x + 0.08 - (p.y - 2.22) * 0.9);
        if ((dm > 0.42 && dm < 0.47) || (bend < 0.05 && abs(p.y - 2.2) < 0.26)) c = vec3(0.03);
    }
    return vec4(c * (amb + sun * 0.5), a * step(0.0, p.y));
}

// A building back among the trees. kind 0 the coffee shop, otherwise a cottage. p from the middle of its foot.
vec4 house(float kind, vec2 p, float fp, vec3 amb, out float glow) {
    glow = 0.0;
    float ax = abs(p.x);
    float cafe = step(kind, 0.5);
    float hwid = 3.3 + 1.7 * cafe, wall = 2.9;
    float roof = wall + (hwid + 0.4 - ax) * (0.50 - 0.16 * cafe);
    vec3 lamp = vec3(1.0, 0.72, 0.36);
    // the shop's chimney, of rounded lake stones
    if (cafe > 0.5 && abs(p.x - 3.3) < 0.55 && p.y > 0.0 && p.y < 5.6)
        return vec4(vec3(0.44, 0.42, 0.44) * (0.75 + 0.4 * h2(floor(p / 0.32))) * (amb * 1.5 + lamp * 0.25), 1.0);
    if (p.y < 0.0 || ax > hwid + 0.4 || p.y > roof) return vec4(0.0);
    if (p.y > wall - 0.12 * step(hwid, ax)) {
        // the roof, with a trim board along the eaves
        vec3 c = vec3(0.10, 0.09, 0.11) * amb * 2.0;
        if (p.y < wall + 0.22) c = mix(vec3(0.20, 0.17, 0.15), vec3(0.06, 0.30, 0.16), cafe) * (amb + lamp * 0.5);
        return vec4(c, 1.0);
    }
    if (ax > hwid) return vec4(0.0);
    // log walls, dark; the lamp over the door warms them
    float dl = length(p - vec2(-0.2, 2.3));
    vec3 c = mix(vec3(0.34, 0.22, 0.16), vec3(0.26, 0.16, 0.11), cafe) * (0.75 + 0.25 * mix(0.5, step(0.3, fract(p.y / 0.34)), vis(0.34, fp)));
    c *= amb * 1.4 + lamp * 1.6 / (1.0 + dl * dl);
    // windows either side of the door
    float wx = abs(ax - 0.55 * hwid - 0.1), wy = abs(p.y - 1.60);
    float ww = 0.70 + 0.75 * cafe, wh = 0.62 + 0.18 * cafe;
    if (wx < ww + 0.12 && wy < wh + 0.12) {
        c = mix(vec3(0.45, 0.14, 0.10), vec3(0.06, 0.34, 0.18), cafe) * (amb + lamp * 0.6);
        if (wx < ww && wy < wh) {
            float bars = max(cover(0.04, abs(fract(wx / ww * (1.0 + cafe) + 0.5) - 0.5) * ww / (1.0 + cafe), fp), cover(0.04, abs(wy - 0.1), fp));
            c = lamp * (1.15 - 0.3 * wy / wh) * (1.0 - 0.7 * bars);
            glow = 0.85 * (1.0 - bars);
        }
    } else if (abs(p.x + 0.2) < 0.5 && p.y < 2.05) {
        c = mix(vec3(0.30, 0.10, 0.08), vec3(0.06, 0.30, 0.16), cafe) * (amb + lamp * 0.8);
        if (cafe > 0.5 && p.y > 1.0 && p.y < 1.8 && abs(p.x + 0.2) < 0.32) { c = lamp; glow = 0.7; }
    } else if (dl < 0.14) { c = vec3(1.0, 0.90, 0.66); glow = 1.0; }
    return vec4(c, 1.0);
}

vec4 scene(vec2 uv) {
    // ---- where we are along the road
    float cs = u_time * (SPEED / LS);
    float k0 = floor(cs), fr = cs - k0;
    vec4 ph = TAU * fract(u_time * (SPEED / WAVES));
    float pm = TAU * fract(u_time * (SPEED / 463.0));
    vec2 r0 = road(0.0, ph, pm);
    vec2 slp = (road(LA, ph, pm) - r0) / LA;      // the camera turns and tips to follow the road
    float camx = 0.85 + 0.15 * sin(u_time * 0.11);
    float sx = (uv.x - 0.5) * u_aspect / FOC + 0.02 * sin(u_time * 0.07);
    float sy = (HORIZON - uv.y) / FOC + 0.008 * sin(u_time * 0.23);

    // ---- the evening: gold, then pink, and back
    float mood = 0.5 + 0.5 * sin(u_time * 0.019);
    float suny = mix(0.115, 0.045, mood);
    vec3 sunc = mix(vec3(1.25, 1.00, 0.60), vec3(1.25, 0.80, 0.62), mood);
    vec3 amb = mix(vec3(0.36, 0.28, 0.62), vec3(0.32, 0.20, 0.66), mood);
    vec2 bd = vec2(sx, sy) + slp;                 // which way this sample looks, in the world's frame
    vec2 sq = bd - vec2(SUNX, suny);
    float back = exp(-1.5 * length(sq));         // leaves between us and the sun glow
    vec3 hazec = mix(vec3(1.00, 0.66, 0.32), vec3(1.00, 0.50, 0.44), mood) * (0.68 + 0.40 * back);

    // ---- what is behind everything: the lake and sky on the right, more forest elsewhere
    vec4 bg = sky(bd, mood, suny);
    {
        float pxf = sx * FAR + camx - (road(FAR, ph, pm).x - r0.x - slp.x * FAR);
        vec3 woods = hazec * (bd.y < 0.0 ? 0.55 : 1.0 - 0.5 * smoothstep(0.05, 0.5, bd.y));
        float lake = smoothstep(4.0, 10.0, pxf);
        bg = mix(vec4(mix(woods, bg.rgb, smoothstep(0.30, 0.65, bd.y)), 0.0), bg, lake);
    }

    // ---- the nearest of the things that come and go: a car, something by the road, a building
    vec3 spc = vec3(0.0);
    float spz = 1e9, spa = 0.0, spg = 0.0;
    float carz = 1e9, clz = -1e4;       // where the car is; where the trees stand back for a building
    {
        float ce = u_time * (SPEED / LE);
        float cid = floor(ce), fe = ce - cid;
        float ze = 10.0 + 20.0 * h1(cid * 1.7 + 5.0) - fe * LE;
        if (ze < -9.5) { cid += 1.0; ze = 10.0 + 20.0 * h1(cid * 1.7 + 5.0) + (1.0 - fe) * LE; }
        float er = h1(cid * 3.3 + 1.0);
        // 0 the coffee shop, 1 a mailbox and its cottage, 2 a deer, 3 a curve sign, 4 a mailbox alone, 5 nothing
        float kind = er < 0.18 ? 0.0 : er < 0.34 ? 1.0 : er < 0.48 ? 2.0 : er < 0.62 ? 3.0 : er < 0.72 ? 4.0 : 5.0;
        float g;
        if (kind < 1.5) clz = ze + 3.0;
        // the building, 8 m further on and back from the road on the landward side
        float z = ze + 8.0;
        if (kind < 1.5 && z > 1.0) {
            vec2 o = road(z, ph, pm) - r0 - slp * z;
            vec4 c = house(kind, vec2(sx * z + camx - o.x + 11.5, CAMH + sy * z - o.y - 0.45), PS * z, amb, g);
            c.a *= smoothstep(68.0, 54.0, z);
            if (c.a > 0.0) { spc = mix(c.rgb, hazec, 1.0 - exp(-z * 0.034)); spz = z; spa = c.a; spg = g; }
        }
        if (kind < 4.5 && ze > 0.4) {
            float right = kind > 2.5 && kind < 3.5 ? 1.0 : kind > 1.5 && kind < 2.5 ? step(0.5, fract(er * 37.0)) : 0.0;
            float xs = right > 0.5 ? 3.15 : kind < 0.5 ? -3.9 : kind > 1.5 && kind < 2.5 ? -3.7 : -3.05;
            vec2 o = road(ze, ph, pm) - r0 - slp * ze;
            vec2 p = vec2(sx * ze + camx - o.x - xs, CAMH + sy * ze - o.y);
            if (right > 0.5) p.x = -p.x;
            vec4 c = thing(min(kind, 3.0) - 2.0 * step(3.5, kind), p, PS * ze, amb, sunc * (0.3 + 0.7 * right), g);
            c.a *= smoothstep(60.0, 48.0, ze);
            if (c.a > 0.0) { spc = mix(c.rgb, hazec, (1.0 - exp(-ze * 0.034)) * (1.0 - 0.5 * g)); spz = ze; spa = c.a; spg = g; }
        }
        // the car: one in most minutes
        float ct = u_time / 53.0, cn = floor(ct);
        z = 100.0 - (ct - cn) * 53.0 * (SPEED + 6.5);
        if (h1(cn * 1.9 + 7.0) > 0.35 && z > 0.5 && z < FAR) {
            carz = z;
            vec2 o = road(z, ph, pm) - r0 - slp * z;
            vec4 c = car(vec2(sx * z + camx - o.x + 1.45, CAMH + sy * z - o.y), cn, amb * 1.4 + sunc * 0.25, g);
            c.a *= smoothstep(FAR, FAR - 14.0, z);
            if (c.a > 0.0 && z < spz) { spc = mix(c.rgb, hazec, (1.0 - exp(-z * 0.034)) * (1.0 - g)); spz = z; spa = c.a; spg = g; }
        }
    }

    // ---- the cut-outs, nearest first
    vec3 acc = vec3(0.0);
    float aa = 0.0, ag = 0.0, air = 0.0;
    float zp = 0.0, dp = CAMH, zg = -1.0;
    for (int i = 0; i < NS; i++) {
        float z = (float(i) + 1.0 - fr) * LS;
        float id = k0 + float(i) + 1.0;
        if (spz < z) { float w = spa * (1.0 - aa); acc += w * spc; ag += w * spg; aa += w; spz = 1e9; }
        vec2 o = road(z, ph, pm) - r0 - slp * z;
        float px = sx * z + camx - o.x, py = CAMH + sy * z - o.y;
        float sd = step(0.0, px), ax = abs(px), fp = PS * z;
        float sid = id * 2.0 + sd;
        float ra = h1(sid * 1.37 + 3.0), rb = h1(id * 0.731 + 11.0);

        // the ground here: a bank rising inland (level where a building stands), the bluff falling to the lake
        float yard = 1.0 - (1.0 - sd) * step(abs(z - clz), 10.0);
        float g = (sd > 0.5 ? -0.85 : (0.16 + 0.30 * fract(ra * 5.3)) * (0.12 + 0.88 * yard)) * max(ax - 3.5, 0.0);
        float d = py - g;
        if (d < 0.0) { zg = zp + (z - zp) * dp / (dp - d); break; }
        dp = d; zp = z;

        float n = vnoise(vec2(px, py) * 0.8 + vec2(rb * 61.0, fract(rb * 9.7) * 47.0));
        // how far the trees go on down the bluff: now and then they stop, and the lake is open
        float op = 0.5 + 0.5 * sin(id * 0.21 + 1.7 * sin(id * 0.083));
        float lim = mix(1.0, edge(5.5 + 12.0 * smoothstep(0.85, 0.55, op) + 3.0 * n - ax, fp), sd);

        // the tree at the roadside, leaning in, and its bough over the road
        float x0 = 3.0 + 2.2 * fract(ra * 7.1) * fract(ra * 7.1);
        float has = step(0.28, ra) * yard;
        float t3 = fract(ra * 13.3);
        float hw = 0.10 + 0.22 * t3 * t3 * t3 * (1.0 - 0.6 * step(0.84, fract(ra * 17.0)));
        float tx = x0 - (0.02 + 0.05 * fract(ra * 29.0)) * py - 0.006 * py * py;
        float e1 = (ax - tx) / hw;
        float t1 = has * cover(hw, abs(ax - tx), fp);
        // the trees behind it, one to a strip
        float u = (ax - 5.4) / 2.3 + fract(ra * 3.3);
        float rc = h2(vec2(floor(u), sid));
        float c3 = fract(rc * 11.0);
        float hw2 = 0.07 + 0.24 * c3 * c3;
        float du = (fract(u) - 0.5 - 0.6 * (rc - 0.5)) * 2.3;
        float t2 = step(5.4, ax) * step(0.22, rc) * cover(hw2, abs(du), fp) * lim * yard;
        float e2 = du / hw2;
        float birch = step(0.84, fract((t1 > t2 ? ra : rc) * 17.0));
        float ee = (t1 > t2 ? e1 : e2) * (sd * 2.0 - 1.0);      // -1 the flank away from the sun, 1 the flank towards it
        float tr = max(t1, t2);
        vec3 bark = mix(vec3(0.10, 0.07, 0.08), vec3(0.80, 0.76, 0.72) * (1.0 - 0.6 * vis(0.3, fp) * step(0.78, h1(floor(py * 3.0) + sid))), birch);
        vec3 trc = vec3(0.04, 0.015, 0.08) + bark * (amb * 1.2 + birch * vec3(0.45, 0.40, 0.20) + sunc * (smoothstep(0.75 - 0.6 * (1.0 - sd), 1.0, ee) * (1.4 - 0.5 * sd) + 0.35 * back));

        // the crowns: closed overhead, hanging lower at the sides, ragged underneath
        float hc = 4.0 + 1.6 * fract(rb * 5.9) + 0.7 * max(g, 0.0);
        float q = ax / x0;
        float hb = hc + (2.5 + 3.5 * fract(rb * 3.1)) * max(1.0 - q * q, 0.0);
        float fa = edge(py - hb + (n - 0.5) * 2.6, fp) * lim * mix(0.93, smoothstep(0.13, 0.21, n), vis(0.6, fp));
        float rh = h2(vec2(floor(px / 3.3 + n * 0.55 + rb * 9.0), id));
        vec3 lc = leaf(fract(rh + 0.25 * sin(id * 0.043)));
        // sprays of leaves catch the light; the gaps between them stay dark
        float n2 = vnoise(vec2(px, py) * 2.3 + vec2(rb * 83.0, id));
        float spk = 0.85 + 1.1 * (n2 - 0.5) * vis(0.38, fp) * smoothstep(1.0, 9.0, z);
        float deep = mix(0.40, 1.0, smoothstep(4.0, 40.0, z));      // the leaves close overhead are in their own shade
        float lit = deep * spk * ((1.0 - sd) * 0.90 * smoothstep(0.45, 0.72, n) + 0.16 + 0.26 * n) + spk * (0.5 + 0.5 * deep) * 1.0 * back * (0.45 + 0.75 * n);
        vec3 fc = lc * sunc * lit * (0.70 + 0.45 * fract(rb * 23.0)) + vec3(0.17, 0.06, 0.27) * (0.35 + 0.85 * n) * deep;
        float lt = has * cover(0.05 + 0.11 * q, abs(py - hb + 0.25), fp) * step(fract(ra * 41.0) * 0.9, q) * step(q, 1.0);
        tr = max(tr * (1.0 - 0.9 * fa * smoothstep(hc + 0.5, hc + 2.5, py)), lt);

        // brush and ferns up to the edge of the road
        float br = edge(g + (n + 0.5 * n2 - 0.72) * 1.5 * clamp((ax - 2.8) * 1.5, 0.0, 1.0) - py, fp) * step(2.8, ax) * lim * yard;
        vec3 brc = mix(vec3(0.60, 0.30, 0.10), vec3(0.50, 0.58, 0.16), rh) * (amb * 0.9 + sunc * 0.75 * n2 * (1.3 - sd));

        float wt = tr * (1.0 - br), wf = fa * (1.0 - br) * (1.0 - tr);
        float al = br + wt + wf;
        float f = 1.0 - exp(-z * 0.034);
        float w = (1.0 - aa) * smoothstep(FAR, FAR - 4.0 * LS, z);
        acc += w * mix(br * brc + wt * trc + wf * fc, hazec * al, f);
        ag += w * wf * 0.22 * back;
        air += w * al * f;
        aa += w * al;
        if (aa > 0.995) break;
    }
    if (spz < 1e8 && (zg < 0.0 || spz < zg)) { float w = spa * (1.0 - aa); acc += w * spc; ag += w * spg; aa += w; }

    if (zg > 0.0) {
        // ---- the ground: old tarmac with no line down it, leaves blown to its edges, leaf litter beyond
        vec2 o = road(zg, ph, pm) - r0 - slp * zg;
        float px = sx * zg + camx - o.x, ax = abs(px), sd = step(0.0, px);
        float wz = (k0 + fr) * LS + zg;
        // what rushes past close to the car blurs: fine detail starts a little way ahead
        float fx = PS * zg, fz = min(PS * zg * zg / CAMH, 50.0), fm = max(max(fx, fz), 0.14 - 0.02 * zg);
        float rw = RW + (vnoise(vec2(wz * 0.30, sd * 7.0 + 2.0)) - 0.5) * 0.8;
        float off = edge(ax - rw, fx);
        float cell = h2(floor(vec2(px, wz) / vec2(0.10, 0.16)));
        float near = smoothstep(rw - 1.3, rw, ax);
        float lv = mix(0.05 + 0.40 * near, step(0.95 - 0.40 * near, cell), vis(0.12, fm));
        vec3 leafc = mix(vec3(0.82, 0.46, 0.11), leaf(fract(cell * 7.0) * 0.84), vis(0.12, fm));
        vec3 alb = mix(vec3(0.21, 0.20, 0.29) * (0.85 + 0.3 * vnoise(vec2(px * 1.5, wz * 0.4))), leafc * 0.50, lv);
        alb = mix(alb, mix(vec3(0.40, 0.19, 0.07), leafc, 0.25 + 0.5 * cell) * 0.75, off);
        // the low sun comes through the trunks in bars across the road
        float sun = mix(0.34, smoothstep(0.47, 0.64, vnoise(vec2((wz + px * 0.7) * 0.20, px * 0.10 + 5.0))), vis(3.0, fz));
        vec3 light = amb * 1.45 + sunc * sun * 1.25;
        // our own lamps, and the lamps of the car ahead reaching towards us
        light += vec3(0.80, 0.82, 0.90) * 0.22 * smoothstep(2.0, 6.0, zg) * exp(-zg * 0.07 - (px - camx) * (px - camx) * 0.10);
        float dz = carz - zg, dx = px + 1.45, wd = 1.0 + 0.14 * dz;
        if (dz > 0.0) light += vec3(0.95, 0.97, 1.0) * 2.4 * smoothstep(0.0, 1.5, dz) * exp(-dz * 0.13 - dx * dx / (wd * wd)) * smoothstep(FAR, FAR - 14.0, carz);
        float f = 1.0 - exp(-zg * 0.034);
        vec3 c = mix(alb * light, hazec, f);
        float ds = smoothstep(FAR, FAR - 4.0 * LS, zg);
        acc += (1.0 - aa) * mix(bg.rgb, c, ds);
        ag += (1.0 - aa) * bg.a * (1.0 - ds);
        air += (1.0 - aa) * f;
    } else {
        acc += (1.0 - aa) * bg.rgb;
        ag += (1.0 - aa) * bg.a;
        air += 1.0 - aa;
    }

    // ---- shafts of light from the sun, in the air between the trees
    float ray = vnoise(vec2(sq.y / (abs(sq.x) + 0.25) * 4.0 + u_time * 0.05, 3.0));
    acc += sunc * 0.30 * smoothstep(0.50, 0.85, ray) * exp(-length(sq) * 1.1) * (0.15 + 0.85 * air);
    // deepen the shade so the lit leaves, the sky and the lamps stand out in characters
    return vec4(acc * (0.60 + 1.55 * dot(acc, vec3(0.35, 0.50, 0.15))), ag);
}
