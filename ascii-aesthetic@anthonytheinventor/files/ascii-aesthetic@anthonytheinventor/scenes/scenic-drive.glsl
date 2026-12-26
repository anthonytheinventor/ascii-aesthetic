// drift: summer
// Pass 1: a scenic drive through woods and dunes, late on a summer day.
// 2x3 samples per character cell. A one-way road climbs and drops through beech and maple,
// green and dappled. Every so often the trees stop: on the right the bluff falls away to a
// wide lake far below, with islands on the horizon; or the road runs out onto the
// pale dunes, with a smaller lake far off to the left. In between, the wooden covered bridge,
// which we drive through. Also: brown signs, the overlook boardwalk with a row of people, a cyclist.
// The places are not where a map puts them: the drive never ends, so they come round again.
//
// Same method as the Tunnel of Trees: the land is a stack of flat cut-outs, one every LS metres,
// laid over each other front to back, slid sideways and up or down by the bends and hills.
// The road is cut into stretches of SEC cut-outs. Each stretch crests a hill, and in half of
// them the view opens just past the crest. Distances are kept relative to the camera, so the
// picture stays steady however long u_time has been running.
// rgb = colour, a = how strongly the surface glows (used for the bloom).
uniform float u_time;
uniform float u_aspect;

#define LS 3.0           // metres between cut-outs
#define NS 24            // how many are drawn
#define FAR 72.0         // LS * NS: everything has melted into the haze by here
#define SEC 42.0         // cut-outs in one stretch of road (126 m)
#define FOC 0.78         // focal length
#define HORIZON 0.60
#define PS 0.0055        // width of one sample at one metre
#define SPEED 2.6        // metres a second: a slow roll, so the characters stay calm
#define CAMH 1.25        // eye height in the car
#define CAMX -0.5        // we keep left of the cycle lane
#define RW 2.6           // half width of the tarmac
#define LA 10.0          // the camera looks at the road this far ahead
#define TAU 6.2831853
#define WAVES vec4(173.0, 71.0, 126.0, 47.0)  // lengths of the bends (two) and the hills (two); the third is LS * SEC
#define SUNX 0.70        // where the sun is, to the right of the way the road runs on average
#define RAILX 2.95       // the rails by the covered bridge stand this far from the middle of the road
#define BW 3.05          // the covered bridge: half width inside, height inside, length
#define BH 4.1
#define BL 13.0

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
    return vec2(s.x * (6.0 + 4.5 * sin(pm + z * TAU / 463.0)) + 2.4 * s.y, 4.2 * s.z + 1.0 * s.w);
}

// What kind of stretch the s-th one is. They come in sixes, in one of two orders:
// 0 forest, 1 and 2 the bluff above the big lake,
// 3 forest with the covered bridge, 4 and 5 the dunes. The open ones run two stretches long.
float kindOf(float s) { return mod(s + 3.0 * floor(2.0 * h1(floor(s / 6.0) * 1.3 + 2.0)), 6.0); }

// How open the land is at cut-out p (it need not be a whole number).
// x = the right side, y = the left, z = how much of that is dune, w = a grassy drop on the left (not used now).
vec4 zoneq(float u, float j, float r) {
    float a = 0.25 + 0.08 * r, b = 0.45 + 0.38 * r;
    if (j < 0.5) return vec4(0.0);
    float lake = step(abs(j - 1.5), 1.0), dune = step(abs(j - 4.5), 1.0);
    float o = mod(j, 3.0) < 1.5 ? smoothstep(0.03, a, u) : 1.0 - smoothstep(b, b + 0.15, u);
    return o * vec4(lake + dune, dune, dune, 0.0);
}
vec4 zone(float p) {
    float s = floor(p / SEC);
    return zoneq(p / SEC - s, kindOf(s), h1(s * 1.7 + 9.0));
}

// How high the dunes stand at cut-out sl, ax metres out from the road: big on the left, low towards the lake.
float duneH(float sl, float ax, float sd) {
    float h = sd > 0.5 ? 0.7 + 0.7 * sin(sl * 0.13 + 1.0) : 7.5 + 3.5 * sin(sl * 0.09 + 0.5 * sin(sl * 0.031));
    return h * smoothstep(3.5, sd > 0.5 ? 20.0 : 14.0, ax) * (0.78 + 0.22 * sin(ax * 0.11 + sl * 0.05));
}

vec3 leaf(float r) {
    return r < 0.34 ? vec3(0.36, 0.84, 0.22) : r < 0.62 ? vec3(0.28, 0.70, 0.26) : r < 0.86 ? vec3(0.56, 0.92, 0.24) : vec3(0.14, 0.54, 0.34);
}

// The lettering sheet (tools/make_drive_atlas.py): eight lines. p is 0..1 inside the line, y down.
float ink(float line, vec2 p) { return smoothstep(0.30, 0.62, texture2D(cogl_sampler1, vec2(clamp(p.x, 0.0, 1.0), (line + clamp(p.y, 0.0, 1.0)) * 0.125)).r) * step(abs(p.x - 0.5), 0.5) * step(abs(p.y - 0.5), 0.5); }

// The sky. b = which way we look: x to the right, y up, as slopes. mood 0 bright afternoon, 1 golden evening.
vec4 sky(vec2 b, float mood, float suny) {
    vec3 lo = mix(vec3(0.56, 0.88, 0.90), vec3(0.98, 0.66, 0.56), mood);
    vec3 mi = mix(vec3(0.30, 0.80, 0.98), vec3(0.56, 0.66, 0.96), mood);
    vec3 hi = mix(vec3(0.08, 0.36, 0.90), vec3(0.14, 0.26, 0.78), mood);
    float glow = 0.0;
    float v = (floor(b.y * 20.0) + 0.5) / 20.0;       // flat stripes
    vec3 c = mix(lo, mi, smoothstep(0.0, 0.26, v));
    c = mix(c, hi, smoothstep(0.20, 0.85, v));
    // long flat clouds, lit pink underneath
    float cl = vnoise(vec2(b.x * 1.3 + u_time * 0.004, v * 9.0 + 2.0));
    c = mix(c, mix(vec3(0.92, 0.96, 1.0), vec3(1.0, 0.74, 0.80), mood), 0.60 * smoothstep(0.62, 0.70, cl) * smoothstep(0.10, 0.22, v) * (1.0 - smoothstep(0.50, 0.80, v)));
    vec2 q = b - vec2(SUNX, suny);
    float r = length(q);
    c += mix(vec3(1.0, 0.95, 0.70), vec3(1.0, 0.55, 0.30), mood) * 0.28 * exp(-max(r - 0.12, 0.0) * 8.0);
    if (r < 0.12) {
        // the sun, with slats sliding through its lower half
        float u = q.y / 0.12;
        if (fract(u * 4.0 + u_time * 0.08) > clamp(0.30 - u * 0.6, 0.0, 0.75)) {
            c = mix(mix(vec3(1.0, 0.80, 0.50), vec3(1.0, 0.30, 0.46), mood), vec3(1.0, 0.97, 0.72), smoothstep(-0.7, 0.7, u));
            glow = 0.40;
        }
    }
    return vec4(c, glow);
}

// The big lake from the top of the bluff: dark blue far out, turquoise over the sand bars, pale at the shore.
vec4 water(vec2 b, float mood, float suny) {
    float d = -b.y, glow = 0.0;
    float v = (floor(d * 26.0) + 0.5) / 26.0;
    vec3 c = mix(vec3(0.05, 0.24, 0.66), vec3(0.06, 0.52, 0.84), smoothstep(0.0, 0.10, v));
    c = mix(c, vec3(0.16, 0.88, 0.82), smoothstep(0.10, 0.21, v));
    c = mix(c, vec3(0.50, 0.92, 0.80), smoothstep(0.21, 0.27, v));
    c = mix(c, c * vec3(1.0, 0.82, 0.86), 0.5 * mood);
    // the sun's path across the water, breaking into bars towards us
    float bars = mix(0.5, step(0.5, fract(0.9 / (0.03 + d) + u_time * 0.25)), vis(d * d + 0.001, 0.0045));
    float path = (1.0 - smoothstep(0.0, max(0.05 + 0.3 * d, 0.02), abs(b.x - SUNX))) * bars;
    c = mix(c, vec3(1.0, 0.95, 0.74), 0.65 * path);
    glow = 0.30 * path;
    // far below: the surf, the beach, and the scrub at the foot of the bluff
    float sh = d - 0.29 - 0.012 * sin(b.x * 7.0 + 1.0) - 0.004 * sin(b.x * 23.0 + u_time * 0.6);
    if (sh > 0.0) { c = sh < 0.020 ? vec3(1.0) : sh < 0.075 ? vec3(0.95, 0.84, 0.60) : vec3(0.42, 0.62, 0.30); glow *= 0.0; }
    // a lake freighter, far out, in no hurry
    vec2 f = vec2(b.x - SUNX + 0.52 - 0.0009 * mod(u_time, 900.0), d - 0.012);
    if (abs(f.x) < 0.045 && f.y > 0.0 && f.y < 0.007 + 0.008 * step(0.035, f.x)) c = vec3(0.20, 0.12, 0.16);
    return vec4(c, glow);
}

// A brown park sign: two lines of white letters. p is metres from the foot of its middle.
vec4 board(float top, float second, vec2 p, float fp, vec3 light, out float glow) {
    glow = 0.0;
    vec2 q = vec2((p.x + 1.5) / 3.0, (2.75 - p.y) / 1.55);
    if (q.x > 0.0 && q.x < 1.0 && q.y > 0.0 && q.y < 1.0) {
        float e = min(min(q.x, 1.0 - q.x) * 3.0, min(q.y, 1.0 - q.y) * 1.55);
        float row = floor(q.y * 2.0);
        float txt = mix(0.34, ink(row < 0.5 ? top : second, vec2(q.x * 1.10 - 0.05, fract(q.y * 2.0) * 1.36 - 0.18)), vis(0.16, fp));
        if (e < 0.07) txt = 0.9;
        glow = 0.45 * txt;
        return vec4(mix(vec3(0.34, 0.19, 0.10) * light, vec3(1.0, 0.98, 0.92), txt), 1.0);
    }
    return vec4(vec3(0.36, 0.26, 0.18) * light, cover(0.08, abs(abs(p.x) - 1.2), fp) * step(p.y, 1.3) * step(0.0, p.y));
}

// The overlook: a weathered boardwalk running out from the road to a platform on tall stilts at the edge
// of the bluff, a row of people along its rail, and a post with a plain 9 where it starts.
// p from the floor, 12 m out from the middle of the road.
vec4 deck(vec2 p, float fp, float id, vec3 light) {
    if (p.x < -8.3 || p.x > 4.2 || p.y > 2.0) return vec4(0.0);
    vec3 wood = vec3(0.60, 0.53, 0.45) * light;
    if (p.x < -7.7) {
        if (p.y < -0.3 || p.y > 1.45) return vec4(0.0);
        vec2 q = vec2((p.x + 8.3) / 0.6, (1.45 - p.y) / 0.55);
        if (q.y < 1.0) return vec4(mix(vec3(0.95, 0.93, 0.86) * light, vec3(0.08), ink(5.0, vec2(0.5 + (q.x - 0.5) * 0.13, q.y)) * vis(0.25, fp)), 1.0);
        return vec4(wood * 0.8, step(abs(p.x + 8.0), 0.11));
    }
    // the people: small and mostly dark against the water, a bright jacket here and there
    float k = floor(p.x / 0.95 + 0.5), r = h1(k * 3.1 + id);
    vec2 m = vec2(p.x - k * 0.95 - 0.2 * (r - 0.5), p.y);
    if (r > 0.25 && p.x > -2.2 && p.x < 3.9) {
        if (length(m - vec2(0.0, 1.62)) < 0.13) return vec4(vec3(0.70, 0.50, 0.40) * light, 1.0);
        if (abs(m.x) < 0.21 && m.y > 0.80 && m.y < 1.48) return vec4((r < 0.62 ? vec3(0.13, 0.15, 0.26) : r < 0.75 ? vec3(1.0, 0.30, 0.40) : r < 0.88 ? vec3(1.0, 0.95, 0.90) : vec3(1.0, 0.80, 0.16)) * light, 1.0);
        if (abs(abs(m.x) - 0.09) < 0.07 && m.y > 0.0 && m.y <= 0.80) return vec4(vec3(0.12, 0.14, 0.24) * light, 1.0);
    }
    if (p.y > 0.0) {
        // top rail, a lower rail, and posts
        float a = max(max(cover(0.06, abs(p.y - 1.05), fp), cover(0.04, abs(p.y - 0.55), fp)), cover(0.06, abs(fract(p.x / 1.4) - 0.5) * 1.4, fp) * step(p.y, 1.05));
        return vec4(wood, a);
    }
    if (p.y > -0.24) return vec4(wood * 1.15, 1.0);
    // the stilts, long where the sand has fallen away
    return vec4(wood * 0.55, cover(0.10, abs(fract(p.x / 1.7) - 0.5) * 1.7, fp) * step(p.x > -2.5 ? -6.0 : -1.2, p.y));
}

// Someone on a bicycle, seen from behind, pedalling up the hill. p from where the back tyre meets the road.
vec4 cyclist(vec2 p, float fp, float id, vec3 light) {
    float ax = abs(p.x), r = h1(id * 5.3 + 1.0);
    if (ax > 0.45 || p.y > 1.85 || p.y < 0.0) return vec4(0.0);
    float sw = sin(u_time * 4.0 + id);
    if (length(p - vec2(0.0, 1.66)) < 0.14) return vec4((p.y > 1.64 ? vec3(0.95, 0.95, 1.0) : vec3(0.78, 0.56, 0.42)) * light, 1.0);    // a white helmet
    if (ax < 0.24 - 0.06 * step(p.y, 1.1) && p.y > 0.92 && p.y < 1.52) return vec4((r < 0.4 ? vec3(1.0, 0.86, 0.10) : r < 0.7 ? vec3(1.0, 0.28, 0.42) : vec3(0.20, 0.90, 0.95)) * light, 1.0);
    // legs going up and down
    if (p.y > 0.30 && p.y <= 0.95 && abs(ax - 0.13) < 0.065 && p.y > 0.42 + 0.12 * sw * sign(p.x)) return vec4(vec3(0.14, 0.14, 0.22) * light, 1.0);
    return vec4(vec3(0.10, 0.10, 0.12) * light, cover(0.035, ax, fp) * step(p.y, 0.70));     // the back wheel
}

vec4 scene(vec2 uv) {
    // ---- where we are along the road
    float cs = u_time * (SPEED / LS);
    float k0 = floor(cs), fr = cs - k0;
    vec4 ph = TAU * fract(u_time * (SPEED / WAVES));
    ph.z = TAU * (fract(cs / SEC) - 0.03);       // the big hill crests at 0.28 of every stretch, just before any opening
    float pm = TAU * fract(u_time * (SPEED / 463.0));
    vec2 r0 = road(0.0, ph, pm);
    vec2 slp = (road(LA, ph, pm) - r0) / LA;      // the camera turns to follow the road, and tips part of the way
    slp.y *= 0.35;
    float camx = CAMX + 0.15 * sin(u_time * 0.11);
    float sx = (uv.x - 0.5) * u_aspect / FOC + 0.02 * sin(u_time * 0.07);
    float sy = (HORIZON - uv.y) / FOC;

    // ---- the light: bright afternoon, then gold, and back
    float mood = 0.5 + 0.5 * sin(u_time * 0.017);
    float suny = mix(0.34, 0.13, mood);
    vec3 sunc = mix(vec3(1.25, 1.16, 0.88), vec3(1.30, 0.98, 0.62), mood);
    vec3 amb = mix(vec3(0.26, 0.42, 0.62), vec3(0.34, 0.36, 0.62), mood);
    vec2 bd = vec2(sx, sy) + slp;                 // which way this sample looks, in the world's frame
    vec2 sq = bd - vec2(SUNX, suny);
    float back = exp(-1.5 * length(sq));         // leaves between us and the sun glow

    // ---- what is behind everything
    vec4 z0 = zone(cs + 2.0);
    vec4 zf = max(max(zone(cs + float(NS)), zone(cs + 12.0)), z0);
    float opc = max(z0.x, z0.y);            // how far out in the open we are ourselves
    float sidef = smoothstep(-6.0, 6.0, sx * FAR + camx - (road(FAR, ph, pm).x - r0.x - slp.x * FAR));
    float openf = smoothstep(0.0, 0.35, mix(zf.y, zf.x, sidef));
    vec3 hazef = mix(vec3(0.62, 0.90, 0.46), vec3(0.86, 0.86, 0.44), mood) * (0.70 + 0.40 * back);      // the haze among the trees
    vec3 hazec = mix(hazef, mix(vec3(0.50, 0.76, 0.86), vec3(0.90, 0.68, 0.64), mood), max(zf.x, zf.y));
    vec3 hazet = mix(hazef * (1.0 - 0.45 * opc), hazec, 0.3);       // what far trees fade into
    vec4 bg = sky(bd, mood, suny);
    {
        // far hills on the landward side: wooded round the small lake, bare sand in the dunes
        float ridge = 0.085 + 0.040 * sin(bd.x * 3.1 + 1.0) + 0.020 * sin(bd.x * 7.3);
        float lump = 0.012 * sin(bd.x * 41.0) + 0.008 * sin(bd.x * 67.0 + 2.0);
        vec3 hills = mix(vec3(0.10, 0.40, 0.34), vec3(0.30, 0.70, 0.40), step(0.0, sin(bd.x * 13.0 + (ridge - bd.y) * 60.0)) * 0.6 + 0.4 * step(ridge - 0.03, bd.y));
        // the small lake, turquoise with a paler bar, and the dark woods on this shore
        if (bd.y < ridge - 0.075) hills = bd.y > ridge - 0.27 + lump ? (abs(bd.y - ridge + 0.15) < 0.012 ? vec3(0.55, 0.95, 0.90) : vec3(0.10, 0.80, 0.86)) : vec3(0.08, 0.36, 0.24) * (1.0 + 0.6 * step(0.0, sin(bd.x * 29.0)));
        hills = mix(hills, vec3(0.85, 0.76, 0.56), zf.z * 0.6);
        vec4 land = bd.y < ridge ? vec4(hills, 0.0) : bg;
        // the big lake on the other side, with islands lying on the horizon
        vec4 lake = bg;
        vec2 isl = (vec2(bd.x - SUNX) + vec2(1.02, 0.66)) / vec2(0.20, 0.11);
        if (bd.y < 0.0) lake = water(bd, mood, suny);
        else if (bd.y < max(0.020 * (1.0 - isl.x * isl.x), 0.014 * (1.0 - isl.y * isl.y))) lake = vec4(0.30, 0.44, 0.66, 0.0);
        vec3 woods = hazec * (bd.y < 0.0 ? 0.55 : 1.0 - 0.5 * smoothstep(0.05, 0.5, bd.y));
        bg = mix(vec4(mix(woods, bg.rgb, smoothstep(0.30, 0.65, bd.y)), 0.0), mix(land, lake, sidef), openf);
    }

    // ---- the nearest of the things that come and go
    vec3 spc = vec3(0.0);
    float spz = 1e9, spa = 0.0, spg = 0.0;
    float bz = -1e4;         // where the covered bridge starts, if there is one
    {
        float se = floor(cs / SEC + 0.15);           // the stretch whose things we are drawing: they change over well before its start
        float j = kindOf(se);
        vec3 light = amb * 1.2 + sunc * 0.75;
        // a sign beside the road, saying what is coming
        float z = ((se + 0.20) * SEC - cs) * LS;
        if (z > 0.4 && j > 0.5 && abs(j - 2.0) > 0.5 && j < 4.5) {
            vec2 o = road(z, ph, pm) - r0 - slp * z;
            float g;
            vec4 c = board(j < 1.5 ? 0.0 : j < 3.5 ? 1.0 : 2.0, j > 2.5 && j < 3.5 ? 7.0 : 6.0, vec2(sx * z + camx - o.x - 4.6, CAMH + sy * z - o.y), PS * z, light, g);
            c.a *= 1.0 - smoothstep(32.0, 41.0, z);
            if (c.a > 0.0) { spc = mix(c.rgb, hazec, (1.0 - exp(-z * 0.030)) * (1.0 - 0.5 * g)); spz = z; spa = c.a; spg = g; }
        }
        z = ((se + (abs(j - 2.5) > 1.0 && abs(j - 2.5) < 2.0 ? 0.62 : 0.50)) * SEC - cs) * LS;
        if (abs(j - 3.0) < 0.5) {
            // ---- the covered bridge: its front, then its walls and roof from inside. It is treated as straight.
            bz = z;
            vec2 o0 = road(z, ph, pm) - r0 - slp * z, o1 = (road(z + BL, ph, pm) - r0 - slp * (z + BL) - o0) / BL;
            float xa = camx - o0.x + o1.x * z, xb = sx - o1.x, ya = CAMH - o0.y + o1.y * z, yb = sy - o1.y;
            xb = abs(xb) < 1e-4 ? 1e-4 : xb; yb = abs(yb) < 1e-4 ? 1e-4 : yb;
            float t = 1e9, part = 0.0;
            vec2 hit = vec2(0.0);
            // the front
            vec2 f = vec2(xa + xb * z, ya + yb * z);
            float roofy = 4.55 + (4.7 - abs(f.x)) * 0.46;        // a broad low gable; the roof overhangs the boards
            if (z > 0.05 && f.y > -1.0 && f.y < roofy && (abs(f.x) < 3.75 ? abs(f.x) > BW || f.y > BH || abs(f.x) + f.y > BW + BH - 0.95 : abs(f.x) < 4.7 && f.y > roofy - 0.5)) { t = z; part = 1.0; hit = f; }
            // a wall
            float zw = ((xb > 0.0 ? BW : -BW) - xa) / xb, yw = ya + yb * zw;
            if (zw > max(z, 0.05) && zw < min(z + BL, t) && yw > -1.0 && yw < 5.0 && abs(yw - 1.95) > 0.38) { t = zw; part = 2.0; hit = vec2(zw - z, yw); }
            // the roof
            float zc = (BH - ya) / yb;
            if (zc > max(z, 0.05) && zc < min(z + BL, t) && abs(xa + xb * zc) < BW) { t = zc; part = 3.0; hit = vec2(zc - z, xa + xb * zc); }
            if (part > 0.5) {
                float fp = PS * t;
                vec3 c;
                if (part < 1.5) {
                    // weathered red-brown boards glowing in the sun, a dark roof edge, posts and corner braces round the way in
                    c = vec3(0.64, 0.27, 0.15) * (0.70 + 0.30 * mix(0.5, step(0.25, fract(hit.x / 0.32)), vis(0.32, fp) * smoothstep(2.0, 7.0, t))) * light;
                    if (4.55 + (4.7 - abs(hit.x)) * 0.46 - hit.y < 0.5) c = vec3(0.26, 0.19, 0.21) * light;
                    else if (abs(hit.x) < BW + 0.30 && hit.y < BH + 0.30) c = vec3(0.42, 0.20, 0.13) * light;
                } else {
                    // inside: dim timber, brighter towards each end, rafters overhead
                    float ends = 0.20 + 0.80 * exp(-min(hit.x, BL - hit.x) * 0.45);
                    float lines = part < 2.5 ? step(0.2, fract(hit.x / 0.6)) : step(0.3, fract(hit.x / 1.3));
                    c = vec3(0.62, 0.32, 0.20) * (0.45 + 0.55 * mix(0.6, lines, vis(0.6, fp) * smoothstep(2.5, 8.0, t))) * (amb * 0.6 + sunc * (0.05 + 0.55 * ends));
                    if (part < 2.5 && abs(hit.y - 1.95) < 0.52) c *= 1.7;        // light round the long window
                }
                spc = mix(c, hazec, 1.0 - exp(-t * 0.030)); spz = t; spa = 1.0 - smoothstep(60.0, 68.0, t); spg = 0.0;
            }
        } else if (z > 0.4) {
            vec2 o = road(z, ph, pm) - r0 - slp * z;
            vec4 c = vec4(0.0);
            float zz = z;
            if (abs(j - 1.0) < 0.5 || abs(j - 4.0) < 0.5) c = deck(vec2(sx * z + camx - o.x - 12.0, CAMH + sy * z - o.y - 0.25), PS * z, se, light);
            else if (j > 4.5 || j < 0.5) {
                // the cyclist climbs more slowly than we do
                zz = z * 0.66;
                o = road(zz, ph, pm) - r0 - slp * zz;
                c = cyclist(vec2(sx * zz + camx - o.x - 2.05, CAMH + sy * zz - o.y), PS * zz, se, light);
            }
            c.a *= 1.0 - smoothstep(48.0, 60.0, zz);
            if (c.a > 0.0 && zz < spz) { spc = mix(c.rgb, hazec, 1.0 - exp(-zz * 0.030)); spz = zz; spa = c.a; spg = 0.0; }
        }
    }

    // ---- the cut-outs, nearest first
    vec3 acc = vec3(0.0);
    float aa = 0.0, ag = 0.0;
    float zp = 0.0, dp = CAMH, zg = -1.0;
    float ep = abs(camx) - RAILX, hp = CAMH;
    for (int i = 0; i < NS; i++) {
        float z = (float(i) + 1.0 - fr) * LS;
        float id = k0 + float(i) + 1.0;
        if (spz < z) { float w = spa * (1.0 - aa); acc += w * spc; ag += w * spg; aa += w; spz = 1e9; }
        vec2 o = road(z, ph, pm) - r0 - slp * z;
        float px = sx * z + camx - o.x, py = CAMH + sy * z - o.y;
        float sd = step(0.0, px), ax = abs(px), fp = PS * z;
        // the low timber rails that lead up to the covered bridge and on beyond it, where this ray passes over their line
        float er = ax - RAILX;
        if (ep < 0.0 && er >= 0.0 && bz > -1e3) {
            float tt = ep / (ep - er), zr = zp + (z - zp) * tt, h = mix(hp, py, tt);
            float along = abs(zr - bz - 0.5 * BL) - 0.5 * BL;
            float post = cover(0.11, abs(fract((zr - bz) / 2.4) - 0.5) * 2.4, PS * zr + 0.02 * zr) * step(h, 0.72);
            float ra2 = max(cover(0.13, abs(h - 0.62), PS * zr), post) * step(0.0, h) * step(0.6, along) * (1.0 - smoothstep(22.0, 27.0, along));
            float w = ra2 * (1.0 - aa);
            acc += w * mix(vec3(0.60, 0.47, 0.36) * (amb * 1.1 + sunc * (0.35 + 0.5 * step(0.62, h))), hazec, 1.0 - exp(-zr * 0.030));
            aa += w;
        }
        ep = er; hp = py;
        float sid = id * 2.0 + sd;
        float ra = h1(sid * 1.37 + 3.0), rb = h1(id * 0.731 + 11.0);
        vec4 zn = zone(id);
        float os = mix(zn.y, zn.x, sd);                        // how open this side is here
        float bluff = (zn.x - zn.z) * sd;

        // the ground: banks in the forest, the bluff falling to the lake, the drop to the small lake, rolling dunes
        float belt = 3.5 + 72.0 * (1.0 - os) * (1.0 - os) * (1.0 - os);       // the trees stand this far out from the road
        float run = max(ax - 3.5, 0.0), out2 = max(ax - belt, 0.0);
        float shw = 5.0 + 7.0 * (1.0 + sin(id * 0.10));          // the sand shelf before the bluff falls away: headlands and bays
        float g = (sd > 0.5 ? 0.02 + 0.22 * fract(ra * 5.3) : 0.16 + 0.30 * fract(ra * 5.3)) * (1.0 - os) * (run - out2)
                - bluff * (0.04 * out2 + 0.80 * max(out2 - shw, 0.0))
                + zn.z * (duneH(id, ax, sd) + 0.5 * sin(id * 0.29 + ax * 0.21 + sd * 2.0) * min(run * 0.3, 1.0));
        float d = py - g;
        if (d < 0.0) { zg = zp + (z - zp) * dp / (dp - d); break; }
        dp = d; zp = z;
        if ((ax > max(belt + 1.0, 10.5) || os > 0.95) && d > 1.3) continue;      // open air: nothing stands here

        float n = vnoise(vec2(px, py) * 0.8 + vec2(rb * 61.0, fract(rb * 9.7) * 47.0));
        float n2 = vnoise(vec2(px, py) * 2.3 + vec2(rb * 83.0, id));
        // the finest leaf clusters: only near enough to hold steady, and not where they rush past the car
        float n3 = (vnoise(vec2(px, py) * 4.0 + vec2(rb * 29.0, id * 3.0)) - 0.5) * vis(0.12, fp) * smoothstep(3.0, 7.0, z);
        float foot = 1.0 + 0.9 * exp(-2.2 * max(py - g, 0.0));       // trunks flare where they meet the ground
        float yard = step(3.0, abs(z - bz - 0.5 * BL) - 0.5 * BL);      // 0 beside the covered bridge
        // trees thin out one by one as the land opens; on the dunes a few cottonwoods stay

        // the tree at the roadside, leaning in, and its bough over the road
        float x0 = 3.0 + 2.2 * fract(ra * 7.1) * fract(ra * 7.1);
        float has = step(0.28, ra) * yard * step(os * 1.15, fract(ra * 53.0) + 0.01);
        float t3 = fract(ra * 13.3);
        float hw = (0.10 + 0.22 * t3 * t3 * t3) * foot;
        float tx = x0 - (0.02 + 0.05 * fract(ra * 29.0)) * py - 0.006 * py * py;
        float e1 = (ax - tx) / hw;
        float t1 = has * cover(hw, abs(ax - tx), fp);
        // the trees behind it, one to a strip
        float u = (ax - 5.4) / 2.3 + fract(ra * 3.3);
        float rc = h2(vec2(floor(u), sid));
        float c3 = fract(rc * 11.0);
        float hw2 = (0.07 + 0.24 * c3 * c3) * foot;
        float du = (fract(u) - 0.5 - 0.6 * (rc - 0.5)) * 2.3;
        float t2 = step(5.4, ax) * step(ax, belt) * step(0.22, rc) * cover(hw2, abs(du), fp);
        // limbs: each trunk forks, and the forks show under the leaves and through them
        float lh = py - 2.6 - 2.0 * fract(ra * 19.0), la = ax - tx;        // height above the first fork, and how far from the trunk
        float limb = has * step(abs(lh - 2.25), 2.25) * cover(max(0.075 - 0.009 * lh, 0.03),
                         min(abs(abs(la) - lh * (la > 0.0 ? 0.42 : 0.27)), abs(abs(la) - (lh - 1.6) * 0.15) + 9.0 * step(lh, 1.6)), fp);
        lh = py - 2.4 - 2.4 * c3;
        limb = max(limb, step(5.4, ax) * step(ax, belt) * step(0.22, rc) * step(abs(lh - 1.6), 1.6) * cover(0.05, abs(abs(du) - lh * (du > 0.0 ? 0.22 : 0.36)), fp));
        limb *= vis(0.11, fp) * smoothstep(5.0, 10.0, z) * 0.85;
        float ee = (t1 > t2 ? e1 : du / hw2) * (sd * 2.0 - 1.0);      // -1 the flank away from the sun, 1 the flank towards it
        float tr = max(t1, t2);
        // beech is smooth and grey with dark eyes; maple is darker and furrowed; patches of sun lie on both
        float maple = step(0.5, fract((t1 > t2 ? ra : rc) * 17.0));
        float marks = maple > 0.5 ? 0.40 * step(0.45, fract(ee * 1.6 + 0.3 * sin(py * 1.3 + sid))) * vis(0.12, fp)
                                  : 0.38 * step(0.70, h1(floor(py * 2.5) + sid * 7.0)) * step(fract(py * 2.5), 0.4) * step(abs(ee + 0.5 * sin(py * 2.5 + sid)), 0.6) * vis(0.40, fp);
        vec3 bark = mix(vec3(0.47, 0.48, 0.47), vec3(0.32, 0.22, 0.17), maple) * (1.0 - 0.6 * marks * smoothstep(3.0, 8.0, z));
        vec3 trc = bark * (amb * 1.25 + sunc * (0.05 + 0.9 * smoothstep(0.35, 1.0, ee) + 0.55 * smoothstep(0.52, 0.70, n2) * vis(0.4, fp) + 0.35 * back));

        // the crowns: closed overhead, hanging lower at the sides, ragged underneath
        float hc = 4.0 + 1.6 * fract(rb * 5.9) + 0.7 * max(g, 0.0);
        float q = ax / x0;
        float hb = hc + (2.5 + 3.5 * fract(rb * 3.1)) * max(1.0 - q * q, 0.0);
        float osm = smoothstep(0.0, 0.3, os);
        float rh = h2(vec2(floor(px / 3.3 + n * 0.55 + rb * 9.0), id));
        float sp = step(0.5, fract(rh * 7.0));          // 0 beech: fine sprays; 1 maple: broader, darker masses
        float fa = edge(py - hb + (n - 0.5) * mix(2.6, 1.0, osm) + n3 * 0.7, fp) * mix(0.93, smoothstep(0.13, 0.21, n), vis(0.6, fp));
        fa *= 1.0 - 0.15 * smoothstep(0.23, 0.30, -n3 - 0.3 * (n2 - 0.5));       // small gaps between the sprays
        fa *= max(edge(belt - 2.0 + mix(3.0, 1.2, osm) * n - ax, fp) * (1.0 - smoothstep(0.55, 0.95, os)), has * step(0.3, os) * edge(3.0 + 0.9 * n - abs(ax - x0), fp));
        float top = 15.0 + 2.6 * sin(px * 0.23 + rb * 40.0) + 1.8 * sin(px * 0.61 + id * 1.3) + 2.0 * n;
        fa *= edge(top - py, fp);          // the canopy has a top, seen from out in the open
        fa *= 1.0 - (1.0 - yard) * step(ax, 4.9) * step(py, 7.0);
        // leaves in three clear tones: full sun, half light, and the blue-green dark between
        float dn = n + mix(0.22, 0.32, sp) * (n2 - 0.5) * vis(0.38, fp) + mix(0.20, 0.10, sp) * n3
                 + 0.07 * (1.0 - sp) * sin(py * 4.4 + n * 6.0 + rb * 20.0) * vis(0.5, fp);       // beech leaves lie in flat layers
        float tone = 0.40 * smoothstep(0.34, 0.39, dn) + 0.60 * smoothstep(0.54, 0.59, dn);
        // within a crown: clusters of leaves, darker pockets between them, and a few sprays that catch the sun.
        // The half-metre clusters carry this close to the car; the finer ones join in a little further off.
        float loc = ((n2 - 0.5) * vis(0.38, fp) + 0.7 * n3) * (1.0 - 0.7 * smoothstep(8.0, 20.0, z));     // strongest in the near crowns
        tone *= 1.0 - 0.35 * smoothstep(0.07, 0.12, -loc) - 0.40 * smoothstep(0.18, 0.23, -loc);
        float tip = smoothstep(0.20, 0.25, loc) * step(0.5, tone);
        vec3 fc = mix(vec3(0.04, 0.18, 0.26) * (0.7 + 0.8 * n), (leaf(rh) * (1.0 - 0.16 * sp) + vec3(0.16, 0.14, 0.0) * tip) * sunc * (0.70 + 0.40 * fract(rb * 23.0)) * (0.45 + 0.75 * tone + 0.5 * back + 0.18 * tip), 0.12 + 0.88 * tone)
                * (1.0 - 0.5 * opc * (1.0 - smoothstep(top - 8.0, top - 1.5, py))) * mix(0.74, 1.0, smoothstep(hb - 0.5, hb + 3.0, py));
        float lt = has * cover(0.05 + 0.11 * q, abs(py - hb + 0.25), fp) * step(fract(ra * 41.0) * 0.9, q) * step(q, 1.0);
        tr = max(tr * (1.0 - 0.9 * fa * smoothstep(hc + 0.5, hc + 2.5, py)), max(lt, limb * (1.0 - 0.5 * fa))) * step(py, top - 1.0);

        // ferns under the trees, beach grass on the sand, and a few flowers; the face of the bluff is bare
        float br = edge(g + (n + 0.5 * n2 - 0.72) * (1.5 - 0.5 * os - 0.3 * zn.z) * clamp((ax - 2.8) * 1.5, 0.0, 1.0) - py, fp) * step(2.8, ax) * yard * (1.0 - bluff * step(belt, ax) * (0.75 + 0.25 * step(shw + 0.5, out2) - 0.75 * step(shw - 1.5, out2) * step(out2, shw + 0.5)));
        vec3 brc = mix(mix(vec3(0.20, 0.52, 0.16), vec3(0.46, 0.80, 0.22), rh), vec3(0.62, 0.74, 0.40), os) * (amb * 0.9 + sunc * (0.25 + 0.75 * n2) * (0.45 + 0.55 * os));
        brc = mix(brc, vec3(0.10, 0.34, 0.16) * (amb + sunc * (0.3 + 0.9 * n2)), bluff * step(shw - 1.5, out2));      // the dark fringe of shrubs along the top of the bluff
        // saplings and arching fern fronds here and there under the trees
        float uu = ax / 1.5 + fract(rb * 3.7) * 7.0, rs = h2(vec2(floor(uu), sid + 5.0));
        float dx = (fract(uu) - 0.5) * 1.5, hy = py - g;
        float sap = step(rs, 0.16) * max(cover(0.03, abs(dx), fp) * step(hy, 1.2 + 4.0 * rs), step(abs(dx - 0.14 * sign(fract(hy * 0.8 + rs * 4.5) - 0.5)) / 0.17 + abs(fract(hy * 1.6 + rs * 9.0) - 0.5) / 0.36, 1.0) * step(0.5, hy) * step(hy, 1.4 + 4.0 * rs));
        float fern = step(0.30, rs) * step(rs, 0.56) * max(cover(0.07, abs(hy - 0.95 * (1.0 - dx * dx / 0.36)), fp), cover(0.06, abs(hy - 0.55 * (1.0 - dx * dx / 0.14)), fp)) * step(abs(dx), 0.6);
        float ug = max(sap, fern) * vis(0.30, fp) * smoothstep(2.0, 6.0, z) * step(3.3, ax) * step(0.0, hy) * yard * (1.0 - osm);
        brc = mix(vec3(0.42, 0.86, 0.24) * (amb * 0.9 + sunc * (0.45 + 0.5 * n2)), brc, br / max(max(br, ug), 1e-3));
        br = max(br, ug);
        float fl = h2(floor(vec2(px, py) / 0.16) + id);
        if (fl > 0.955) brc = mix(brc, fl > 0.985 ? vec3(1.0, 0.96, 0.90) : fl > 0.97 ? vec3(1.0, 0.42, 0.70) : vec3(1.0, 0.84, 0.16), vis(0.16, fp));

        float wt = tr * (1.0 - br), wf = fa * (1.0 - br) * (1.0 - tr);
        float al = br + wt + wf;
        float f = 1.0 - exp(-z * 0.030 * (1.0 - 0.6 * max(mix(zn.y, zn.x, smoothstep(-3.0, 3.0, px)), opc)));
        float w = (1.0 - aa) * (1.0 - smoothstep(FAR - 4.0 * LS, FAR, z));
        acc += w * mix(br * brc + wt * trc + wf * fc, hazet * al, f);
        ag += w * wf * 0.15 * back * tone;
        aa += w * al;
        if (aa > 0.995) break;
    }
    if (spz < 1e8 && (zg < 0.0 || spz < zg)) { float w = spa * (1.0 - aa); acc += w * spc; ag += w * spg; aa += w; }

    if (zg > 0.0) {
        // ---- the ground: tarmac with a cycle lane marked off, forest floor, sand, or grass
        vec2 o = road(zg, ph, pm) - r0 - slp * zg;
        float px = sx * zg + camx - o.x, ax = abs(px), sd = step(0.0, px);
        float wz = (k0 + fr) * LS + zg;
        vec4 zn = zone(cs + zg / LS);
        float os = mix(zn.y, zn.x, smoothstep(-2.6, 2.6, px));
        // what rushes past close to the car blurs: fine detail starts a little way ahead
        float fx = PS * zg, fz = min(PS * zg * zg / CAMH, 50.0), fm = max(max(fx, fz), 0.14 - 0.02 * zg);
        float rw = RW + (vnoise(vec2(wz * 0.30, sd * 7.0 + 2.0)) - 0.5) * 0.4;
        float off = edge(ax - rw, fx);
        float grain = mix(0.5, vnoise(vec2(px, wz) * vec2(2.2, 1.5)), vis(0.5, fm));
        vec3 alb = vec3(0.34, 0.35, 0.42) * (0.88 + 0.24 * vnoise(vec2(px * 1.5, wz * 0.4)));
        alb = mix(alb, vec3(0.95, 0.95, 0.90), cover(0.06, abs(px - 1.40), fx) * 0.9);      // the line along the cycle lane
        vec3 floorc = mix(vec3(0.27, 0.20, 0.14), vec3(0.26, 0.50, 0.17), smoothstep(0.35, 0.65, grain + 0.4 * (vnoise(vec2(px, wz) * 0.6) - 0.5)));
        // sand: cream in the sun, blue-violet in the shade of each dune, with wind ripples
        float sl = cs + zg / LS;
        float face = sd > 0.5 ? cos(sl * 0.13 + 1.0) : cos(sl * 0.09 + 0.5 * sin(sl * 0.031));
        float lit = mix(1.0, 1.0 - smoothstep(-0.12, 0.12, face - 1.6 * (vnoise(vec2(px * 0.07, wz * 0.05) + 3.0) - 0.5)), zn.z * smoothstep(4.0, 9.0, ax));
        vec3 sand = mix(vec3(0.50, 0.45, 0.56), vec3(0.82, 0.69, 0.50) * (0.80 + 0.20 * mix(0.5, sin(wz * 2.6 + px * 1.3 + 3.0 * sin(px * 0.4)) * 0.5 + 0.5, vis(1.2, fm))), lit);
        sand *= 1.0 - 0.22 * (zn.x - zn.z) * sd * step(8.5 + 7.0 * (1.0 + sin(sl * 0.10)), ax) * vec3(0.3, 1.0, 1.2);       // the face of the bluff, pinker and in less light
        vec3 vergec = mix(floorc, mix(sand, vec3(0.26, 0.62, 0.16) * (0.6 + 0.8 * grain), zn.w * (1.0 - sd) / max(os, 1e-3)), os);
        alb = mix(alb, vergec, off);
        // sun comes through the leaves in patches; in the open it is everywhere
        float sun = mix(mix(0.36, smoothstep(0.50, 0.60, vnoise(vec2(px, wz) * 0.42 + 9.0)), vis(1.6, fz)), 0.62, os);
        // inside the covered bridge: plank floor, dim, with a line of light from the long windows
        float inb = step(abs(zg - bz - 0.5 * BL), 0.5 * BL) * step(ax, BW);
        alb = mix(alb, vec3(0.50, 0.33, 0.24) * (0.8 + 0.2 * mix(0.5, step(0.2, fract(wz / 0.4)), vis(0.4, fz) * smoothstep(3.0, 8.0, zg))), inb);
        sun = mix(sun, 0.25 + 0.50 * exp(-max(min(zg - bz, bz + BL - zg), 0.0) * 0.5) + 0.35 * step(1.6, ax), inb);
        vec3 light = amb * 1.25 + sunc * sun * 1.05;
        float f = 1.0 - exp(-zg * 0.030 * (1.0 - 0.6 * os));
        vec3 c = mix(alb * light, hazec, f);
        float ds = 1.0 - smoothstep(FAR - 4.0 * LS, FAR, zg);
        acc += (1.0 - aa) * mix(bg.rgb, c, ds);
        ag += (1.0 - aa) * bg.a * (1.0 - ds);
    } else {
        acc += (1.0 - aa) * bg.rgb;
        ag += (1.0 - aa) * bg.a;
    }

    // ---- shafts of light from the sun, in the air between the trees
    vec2 sr = vec2(sx, sy) + slp - vec2(SUNX, mix(0.34, 0.13, 0.5 + 0.5 * sin(u_time * 0.017)));
    float ray = vnoise(vec2(sr.y / (abs(sr.x) + 0.25) * 4.0 + u_time * 0.05, 3.0));
    acc += sunc * (0.035 + 0.105 * (1.0 - openf)) * smoothstep(0.50, 0.85, ray) * exp(-length(sr) * 1.1);       // faint out in the open
    // deepen the shade so the lit leaves, the sand and the water stand out in characters
    acc *= 0.62 + 1.0 * dot(acc, vec3(0.35, 0.50, 0.15));
    return vec4(acc / (1.0 + 0.6 * max(max(acc.r, max(acc.g, acc.b)) - 0.75, 0.0)), ag);
}
