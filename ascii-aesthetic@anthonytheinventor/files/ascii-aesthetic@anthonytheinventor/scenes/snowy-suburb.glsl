// drift: quiet snow
// Pass 1: a suburban street on a winter night, long after everyone has gone to bed.
// 2x3 samples per character cell. Snow lies over everything and is still coming down. The only
// light is the sodium lamps on the utility poles down the left side: orange pools on the snow,
// a soft glow in the falling flakes, blue-black between them. Houses set back behind their lawns,
// bare trees that throw their shadows across the snow, a car or two buried at the kerb, mailboxes,
// now and then a snowman or a tyre on a rope.
// Almost nothing happens. A lamp near the end of its life drops out and slowly strikes again;
// a television flickers behind a curtain; here and there a porch lamp was left on. One line of
// footprints leaves a dark house, follows the road, and turns in at the only house with a light on.
// Everything is intersected analytically, so there is no ray marching.
// rgb = colour, a = how strongly the surface glows (used for the bloom).
//
// Distances along the street are kept relative to the plot the camera is in, so the
// picture stays steady however long u_time has been running.
uniform float u_time;
uniform float u_aspect;

#define L 20.0           // length of one house plot
#define CELLS 8          // how many plots ahead are drawn
#define FOC 1.00         // focal length
#define HORIZON 0.47
#define PSD 0.0046       // width of one sample at one metre of depth
#define SPEED 0.30       // a very slow glide
#define KERB 4.3         // half width of the road
#define TREEX 6.5        // the trees stand in the verge
#define POLEX 5.3        // the utility poles, on the left only
#define LAMPX 3.3        // each carries a lamp on an arm out over the road
#define LAMPH 8.2
#define SPAN 40.0        // from one pole to the next: two plots
#define SOD vec3(1.00, 0.43, 0.06)      // sodium light
#define AMB vec3(0.085, 0.150, 0.430)   // what comes down from the sky
#define AMBW vec3(0.235, 0.255, 0.400)  // the same on a wall, greyer, so that paint keeps a little of its colour
#define SNOW vec3(0.90, 0.92, 0.97)
#define FOGC vec3(0.038, 0.038, 0.066)  // falling snow closes the far end of the street
#define ROOM vec3(1.00, 0.70, 0.36)
#define TVC vec3(0.38, 0.50, 0.85)
#define PORCH vec3(1.00, 0.78, 0.46)

float g_zl;   // depth of lamp 0, the one at or just behind the camera
float g_J;    // and its number

float h1(float n) { n = fract(mod(n, 4096.0) * 0.1031); n *= n + 33.33; n *= n + n; return fract(n); }
float h2(vec2 p) { vec3 q = fract(vec3(mod(p, 4096.0).xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float vnoise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(h2(i), h2(i + vec2(1.0, 0.0)), f.x), mix(h2(i + vec2(0.0, 1.0)), h2(i + vec2(1.0, 1.0)), f.x), f.y);
}

// How much of a detail of the given size survives when one sample covers fp of it.
// Fine patterns melt into their average with distance instead of shimmering.
float vis(float size, float fp) { return clamp(1.6 - 1.6 * fp / size, 0.0, 1.0); }
// Coverage of a thin shape (half width hw) by a sample of width fp, at distance d from its middle.
float cover(float hw, float d, float fp) { return clamp((hw - d) / fp + 0.5, 0.0, 1.0) * min(1.0, 2.0 * hw / fp + 0.25); }

// How brightly lamp J burns. No two are quite alike, and in most runs of five one is near the end of its
// life: it wavers, drops out, stays dark while it cools, then strikes again and warms up slowly.
float lampI(float J) {
    float r = h1(J * 3.7 + 11.0), g = floor(J / 5.0), gr = h1(g * 7.3 + 5.0);
    float I = 0.80 + 0.20 * fract(r * 17.0);
    if (J - g * 5.0 == floor(fract(gr * 9.0) * 5.0) && gr > 0.15) {
        float ph = fract(u_time / (150.0 + 110.0 * fract(r * 53.0)) + r * 31.0);
        float up = smoothstep(0.0, 0.30, ph);
        float waver = smoothstep(0.50, 0.62, ph) * (0.5 + 0.5 * sin(u_time * 4.3 + 2.0 * sin(u_time * 1.3)));
        I *= up * up * (1.0 - 0.22 * waver) * (1.0 - smoothstep(0.62, 0.635, ph));
    }
    return I;
}
// a lamp that is still warming up is redder
vec3 lampC(float I) { return mix(vec3(1.0, 0.20, 0.10), SOD, smoothstep(0.0, 0.55, I)) * I; }

// Light from the two nearest lamps on a surface at p (x across the street, y up, z depth from the camera).
vec3 lampLight(vec3 p, vec3 n) {
    float j = floor((p.z - g_zl) / SPAN);
    vec3 sum = vec3(0.0);
    for (int i = 0; i < 2; i++) {
        float jj = j + float(i);
        vec3 v = vec3(-LAMPX, LAMPH, g_zl + jj * SPAN) - p;
        float d2 = dot(v, v);
        sum += lampC(lampI(g_J + jj)) * (max(dot(n, v), 0.0) * inversesqrt(d2) * 110.0 / (d2 + 25.0));
    }
    return sum;
}

// A bare tree, flat in its own plane. p is metres from the foot of the trunk, fp the width of one sample.
// Each limb forks in two; folding the plane along the limb draws both halves at once.
// Returns how much of the sample is covered, and how much snow lies along the nearest limb.
vec2 tree(vec2 p, float id, float fp) {
    float len = 2.3 + 1.0 * h1(id * 1.7 + 0.3), w = 0.17 + 0.06 * h1(id * 2.3), code = h1(id * 9.7), th = 0.0, m = 1.0;
    vec2 best = vec2(0.0);
    for (int i = 0; i < 6; i++) {
        float t = clamp(p.y, 0.0, len);
        // the trunk and the main limbs never get thinner than a sample, so that far off they still draw as lines
        float c = cover(max(w * (1.0 - 0.25 * t / len), (i < 3 ? 0.55 : i < 5 ? 0.38 : 0.0) * fp), length(vec2(p.x, p.y - t)), fp);
        if (c > best.x) best = vec2(c, i == 0 ? 0.25 : 0.50 + 0.50 * abs(sin(th)));
        p.y -= len;
        float sg = p.x < 0.0 ? -1.0 : 1.0;
        // one of the two carries on as the leader, the other strikes out sideways
        float side = i == 0 ? 0.45 : step(0.0, sg * (h1(code * 613.0) - 0.5));
        code = fract(code * 3.71 + sg * 0.137 + 0.21);
        float r = h1(code * 977.0);
        float a = mix(0.08 + 0.20 * r, 0.50 + 0.45 * r, side);
        m *= sg; th += m * a;
        p.x *= sg;
        float cs = cos(a), sn = sin(a);
        p = vec2(cs * p.x - sn * p.y, sn * p.x + cs * p.y);
        len *= mix(0.80, 0.60, side) + 0.08 * fract(r * 7.0); w *= mix(0.74, 0.52, side);
    }
    return best;
}
#define TREEZ(id) (4.0 + 4.5 * h1((id) * 3.3 + 0.7))
#define TREEXX(id) (TREEX + 0.8 * h1((id) * 6.1))
#define TREEON(id) step(h1((id) * 5.1 + 4.0), 0.95)
#define TREESC 0.66                     // the street trees are half as big again as the pattern
#define TREEAMB vec3(0.200, 0.290, 0.600)  // snow along a bough catches more of the sky than the ground does
#define CARON(id) step(h1((id) * 7.7 + 2.0), 0.14)

// Paint and brick: cream, pale yellow, sage, barn red, slate blue, brown brick.
vec3 siding(float r) {
    r = fract(r) * 6.0;
    if (r < 1.0) return vec3(0.82, 0.76, 0.62);
    if (r < 2.0) return vec3(0.84, 0.72, 0.40);
    if (r < 3.0) return vec3(0.46, 0.62, 0.46);
    if (r < 4.0) return vec3(0.66, 0.21, 0.16);
    if (r < 5.0) return vec3(0.36, 0.48, 0.72);
    return vec3(0.54, 0.34, 0.25);
}

// The house on plot k, side sd (0 left, 1 right).
// a = how far back its front wall stands, where it starts along the plot, its width along the street, its depth.
// b = height of the walls, pitch of the roof, 0 for a ridge along the street or 1 for a gable facing it, a random number.
// Plots come in runs of twelve. In each run someone has walked from the door of the third house (sp = 1)
// to the ninth (sp = 2), where a light is still on. Those two are the same size, so the path knows its way.
void houseOf(float k, float sd, out vec4 a, out vec4 b, out float sp) {
    float id = k * 2.0 + sd;
    float r = h1(id * 1.31 + 3.0), r2 = h1(id * 2.77 + 9.0), r3 = h1(id * 4.19 + 1.0);
    float run = floor(k / 12.0), m = k - run * 12.0;
    sp = 0.0;
    if (m == 2.0 && sd == step(0.5, h1(run * 2.3 + 1.0))) sp = 1.0;
    if (m == 8.0 && sd == step(0.5, h1(run * 3.1 + 2.0))) sp = 2.0;
    float kind = step(0.62, fract(r * 5.0));
    vec2 wd = vec2(9.5 + 4.0 * fract(r * 13.0), 7.5 + 2.5 * fract(r2 * 9.0));
    if (kind > 0.5) wd = wd.yx;
    a = vec4(10.0 + 3.0 * r2, 2.5 + 2.5 * r3, wd);
    if (sp > 0.5) { a = vec4(11.0, 4.0, 11.0, 8.5); kind = 0.0; }
    b = vec4(r3 > 0.62 ? 5.5 : 2.9, 0.48 + 0.30 * fract(r3 * 5.0), kind, r);
}

// The one light a house may show at this hour: x = which bay of the front wall, y = which floor,
// z = 0 a lamp left on in a room, 1 a television, 2 a porch lamp by the door, w = how bright (0 for a dark house).
// Most houses are dark. A few have a dim lamp on somewhere, upstairs if there is one.
// In the house the footprints lead to, the downstairs light goes out after a while and another comes on.
vec4 lightOf(float k, float r, float sp, float two, float nb, float nd) {
    vec4 q = vec4(mod(nd + 1.0, nb), 0.0, 0.0, 0.0);
    if (sp > 1.5) {
        float ph = fract(u_time / 310.0 + h1(floor(k / 12.0) * 5.7));
        float A = smoothstep(0.0, 0.006, ph) * (1.0 - smoothstep(0.52, 0.526, ph));
        float B = smoothstep(0.60, 0.606, ph) * (1.0 - smoothstep(0.90, 0.906, ph));
        q.w = A + B;
        if (B > A) q.xy = two > 0.5 ? vec2(nd, 1.0) : vec2(mod(nd + 2.0, nb), 0.0);
    } else if (sp < 0.5) {
        if (r < 0.06) q.zw = vec2(1.0, 0.30 + 0.70 * vnoise(vec2(u_time * 1.7, k)));
        else if (r < 0.115) q.zw = vec2(2.0, 1.0);
        else if (r < 0.175) q = vec4(mod(nd + 2.0, nb), two, 0.0, 0.50);
    }
    return q;
}

// Where a ray from o (z = 0) along d meets the house: depth, and which face (0 the front wall, 1 the wall that
// faces down the street, 2 the roof). x here runs outwards from the middle of the road, whichever side it is.
vec2 hitHouse(vec2 o, vec3 d, vec4 a, vec4 b, float zs) {
    float z0 = zs + a.y, z1 = z0 + a.z, x1 = a.x + a.w;
    float tx = (a.x - o.x) / d.x;
    float tn = max(tx, z0), tf = min((x1 - o.x) / d.x, z1);
    float face = tx > z0 ? 0.0 : 1.0;
    // the two slopes of the roof: n . p <= c
    vec3 nA = b.z < 0.5 ? vec3(-b.y, 1.0, 0.0) : vec3(0.0, 1.0, -b.y);
    float cA = b.x - b.y * (b.z < 0.5 ? a.x : z0), cB = b.x + b.y * (b.z < 0.5 ? x1 : z1);
    vec3 nB = vec3(-nA.x, 1.0, -nA.z);
    float dn = dot(nA, d), t = (cA - nA.x * o.x - o.y) / (abs(dn) < 1e-5 ? 1e-5 : dn);
    if (dn > 0.0) tf = min(tf, t); else if (t > tn) { tn = t; face = 2.0; }
    dn = dot(nB, d); t = (cB - nB.x * o.x - o.y) / (abs(dn) < 1e-5 ? 1e-5 : dn);
    if (dn > 0.0) tf = min(tf, t); else if (t > tn) { tn = t; face = 2.0; }
    return vec2(tn < tf && tn > 0.05 ? tn : 1e9, face);
}

// A parked car under its snow: two rounded lumps, the body and the cabin. c = its middle on the ground.
// Returns depth, and 1 if it is the cabin that was hit.
vec2 hitCar(vec3 o, vec3 d, vec3 c) {
    vec3 R = vec3(0.98, 0.62, 2.35);
    vec3 q = (o - c - vec3(0.0, 0.40, 0.0)) / R, e = d / R;
    float A = dot(e, e), B = dot(q, e), D = B * B - A * (dot(q, q) - 1.0);
    float t = D > 0.0 ? (-B - sqrt(D)) / A : 1e9;
    R = vec3(0.80, 0.52, 1.25);
    q = (o - c - vec3(0.0, 0.96, 0.20)) / R; e = d / R;
    A = dot(e, e); B = dot(q, e); D = B * B - A * (dot(q, q) - 1.0);
    float t2 = D > 0.0 ? (-B - sqrt(D)) / A : 1e9;
    if (t < 0.05) t = 1e9;
    if (t2 < 0.05) t2 = 1e9;
    return t2 < t ? vec2(t2, 1.0) : vec2(t, 0.0);
}

vec3 fog(vec3 c, float depth) {
    return mix(c, FOGC, max(1.0 - exp(-depth * 0.008), smoothstep(95.0, 138.0, depth)));
}

vec3 sky(vec3 d) {
    float h = max(d.y, 0.0);
    // low cloud holding a little of the town's light, slowly passing
    float cl = vnoise(vec2(d.x * 2.2 + u_time * 0.004, d.y * 6.0 - u_time * 0.0013));
    vec3 c = mix(vec3(0.070, 0.034, 0.022) * (0.70 + 0.60 * cl), vec3(0.0010, 0.0018, 0.0050) * (0.3 + 1.4 * cl), smoothstep(0.0, 0.50, sqrt(h)));
    // along the horizon the falling snow hides everything, as it hides the far end of the street
    return mix(FOGC, c, smoothstep(0.058, 0.13, d.y));
}

vec4 scene(vec2 uv) {
    float cz = u_time * SPEED;
    float k0 = floor(cz / L);
    // walking pace is far too fast for this hour: the camera drifts, and looks slowly about
    vec3 ro = vec3(0.62 * sin(u_time * 0.0190) + 0.22 * sin(u_time * 0.0071 + 1.0), 1.62, cz - k0 * L);
    vec3 d = vec3((uv.x - 0.5) * u_aspect / FOC + 0.050 * sin(u_time * 0.0123) + 0.020 * sin(u_time * 0.0311),
                  (HORIZON - uv.y) / FOC + 0.012 * sin(u_time * 0.0087), 1.0);
    float kE = 2.0 * floor(k0 * 0.5);
    g_zl = (kE - k0) * L + 2.0 - ro.z;
    g_J = kE * 0.5;

    float tg = d.y < -0.002 ? -ro.y / d.y : 1e9;
    // everything but the ground is on one side of the road or the other, so a ray only meets its own side
    float s = d.x < 0.0 ? -1.0 : 1.0, sd = step(0.0, d.x);
    float rox = s * ro.x, dX = max(abs(d.x), 1e-4);
    vec3 dm = vec3(dX, d.y, 1.0);

    // ---- down the street, plot by plot. Thin things (trees, poles) are laid over the picture
    // nearest first; the first house and the first car met are kept for later.
    vec4 over = vec4(0.0);
    float tH = 1e9, iH = 0.0, fH = 0.0, tC = 1e9, iC = 0.0, pC = 0.0, open = 1.0;
    for (int i = 0; i < CELLS; i++) {
        float fi = float(i), k = k0 + fi, zs = fi * L - ro.z, id = k * 2.0 + sd;

        // a utility pole with its crossarm and the arm that holds the lamp
        float zt = zs + 2.0;
        if (s < 0.0 && mod(k, 2.0) < 0.5 && zt > 0.5) {
            float X = rox + dX * zt, y = ro.y + d.y * zt, fp = PSD * zt;
            float c = cover(0.13, abs(X - POLEX), fp) * step(y, 9.3);
            c = max(c, cover(0.07, abs(y - 8.95), fp) * step(abs(X - POLEX), 0.85));
            float e = clamp((POLEX - X) / (POLEX - LAMPX), 0.0, 1.0);
            c = max(c, cover(0.06, length(vec2(X - POLEX + e * (POLEX - LAMPX), y - 7.7 - 0.62 * sqrt(e))), fp));
            c *= step(0.0, y) * open * (1.0 - smoothstep(100.0, 138.0, zt));
            vec3 pc = fog(vec3(0.060, 0.055, 0.075) + vec3(0.10, 0.05, 0.02) * lampI(g_J + floor((k - kE) * 0.5 + 0.5)) * smoothstep(3.0, 9.0, y), zt);
            over += (1.0 - over.a) * c * vec4(pc, 1.0);
        }

        // three trees: two old ones in the verge, whose limbs reach out over the road, and often one in the front garden
        for (int j = 0; j < 3; j++) {
            float idj = id + 0.25 * float(j), sc = j == 2 ? 0.95 : TREESC, tx = TREEXX(idj), on = TREEON(idj);
            zt = zs + TREEZ(id);
            if (j == 1) { zt = zs + 13.6 + 4.6 * h1(id * 2.7 + 9.0); on = step(h1(id * 4.3 + 6.0), 0.85); }
            if (j == 2) { zt = zs + 10.5 + 5.5 * h1(id * 2.1 + 5.0); tx = 9.4 + 0.9 * h1(id * 7.3); on = step(h1(id * 6.7 + 1.0), 0.60); }
            float X = rox + dX * zt, y = ro.y + d.y * zt;
            if (zt > 0.5 && zt < 138.0 && on > 0.5 && abs(X - tx) * sc < 4.6 && y > 0.0 && y * sc < 12.5) {
                vec2 tr = tree(vec2(X - tx, y) * sc, idj, PSD * zt * sc);
                // lit by the nearest lamp, which shines downwards
                float jn = floor((zt - g_zl) / SPAN + 0.5);
                vec3 v = vec3(-LAMPX, LAMPH, g_zl + jn * SPAN) - vec3(s * X, y, zt);
                vec3 lit = lampC(lampI(g_J + jn)) * (60.0 / (dot(v, v) + 10.0)) * clamp(v.y * 0.5 + 0.7, 0.0, 1.0);
                vec3 tc = mix(vec3(0.30, 0.25, 0.24), SNOW, 0.80 * tr.y) * (lit + TREEAMB * (0.5 + 0.6 * tr.y) / (1.0 + 2.5 * lit.r));
                float c = tr.x * smoothstep(0.25, 0.75, X) * open * (1.0 - smoothstep(100.0, 138.0, zt));
                over += (1.0 - over.a) * c * vec4(fog(tc, zt), 1.0);
            }
        }
        zt = zs + TREEZ(id);
        if (zt > 0.5 && TREEON(id) > 0.5) {
            float X = rox + dX * zt, y = ro.y + d.y * zt, tx = TREEXX(id);
            // now and then an old tyre hangs from a bough on a rope. It is never quite still
            if (h1(id * 4.7 + 8.0) < 0.10 && zt < 80.0) {
                float sw = 0.045 * sin(u_time * 1.68 + id) * (0.45 + 0.55 * sin(u_time * 0.043 + id * 3.0));
                vec2 q = vec2(X - tx + 0.8, y - 5.6), e = vec2(sin(sw), -cos(sw)) * 4.55;
                float fp = PSD * zt, c = cover(0.022, length(q - e * clamp(dot(q, e) / dot(e, e), 0.0, 1.0)), fp);
                q -= e;
                float ring = cover(0.10, abs(length(q) - 0.27), fp);
                vec3 lit = lampLight(vec3(s * X, y, zt), vec3(0.0, 0.7, -0.7));
                vec3 tc = mix(vec3(0.10, 0.10, 0.12), SNOW, step(0.25, q.y) * step(c, ring)) * (lit + AMB / (1.0 + 2.5 * lit.r));
                over += (1.0 - over.a) * open * (1.0 - smoothstep(55.0, 80.0, zt)) * max(c, ring) * vec4(fog(tc, zt), 1.0);
            }
        }

        // a car at the kerb
        if (CARON(id) > 0.5) {
            vec2 hc = hitCar(vec3(rox, ro.y, 0.0), dm, vec3(3.25, 0.0, zs + 13.0));
            if (hc.x < tC) { tC = hc.x; iC = fi; pC = hc.y; open = 0.0; }
        }

        // somebody built a snowman
        zt = zs + 16.3;
        if (h1(id * 8.9 + 5.0) < 0.045 && zt > 0.5 && zt < 90.0) {
            float X = rox + dX * zt - 7.7 - 1.2 * h1(id * 2.9), y = ro.y + d.y * zt, fp = PSD * zt;
            vec3 bl = y < 0.82 ? vec3(0.44, 0.48, 0.0) : y < 1.36 ? vec3(1.10, 0.34, 0.0) : vec3(1.58, 0.23, 0.0);
            vec2 q = vec2(X, y - bl.x);
            float r = length(q), c = clamp((bl.y - r) / fp + 0.5, 0.0, 1.0) * step(0.0, y);
            vec2 e = vec2(0.62, 0.36), w = vec2(abs(X) - 0.26, y - 1.12);
            float arm = cover(0.025, length(w - e * clamp(dot(w, e) / dot(e, e), 0.0, 1.0)), fp);
            vec3 nn = normalize(vec3(s * q.x, q.y, -0.75 * bl.y));
            vec3 lit = lampLight(vec3(s * (X + 8.3), y, zt), nn);
            vec3 tc = mix(vec3(0.10, 0.08, 0.07), SNOW * (lit + AMB * (0.75 + 0.25 * nn.y) / (1.0 + 2.5 * lit.r)), step(arm, c));
            over += (1.0 - over.a) * open * (1.0 - smoothstep(65.0, 90.0, zt)) * max(c, arm) * vec4(fog(tc, zt), 1.0);
        }

        // a mailbox on its post, with a cap of snow
        zt = zs + 17.6;
        if (zt > 0.5) {
            float X = abs(rox + dX * zt - 4.85), y = ro.y + d.y * zt, fp = PSD * zt;
            float c = max(cover(0.05, X, fp) * step(y, 1.05), cover(0.13, X, fp) * cover(0.13, abs(y - 1.16), fp)) * step(0.0, y);
            float cap = cover(0.15, X, fp) * cover(0.05, abs(y - 1.34), fp);
            if (max(c, cap) > 0.0) {
                vec3 lit = lampLight(vec3(s * 4.85, 1.2, zt), vec3(0.0, 1.0, 0.0)) + AMB;
                over += (1.0 - over.a) * open * (1.0 - smoothstep(60.0, 90.0, zt)) * max(c, cap) * vec4(fog(mix(vec3(0.10, 0.09, 0.09), SNOW, step(c, cap)) * lit, zt), 1.0);
            }
        }

        // between the houses, here and there, a fir with its boughs weighed down
        zt = zs + 19.3;
        if (h1(id * 9.3 + 3.0) < 0.27 && zt > 0.5) {
            float hc = 3.6 + 3.0 * h1(id * 3.7 + 6.0), fp = PSD * zt;
            float X = rox + dX * zt - 8.0 - 1.6 * h1(id * 5.9), y = ro.y + d.y * zt;
            if (abs(X) < 3.0 && y > 0.0 && y < hc) {
                // a ragged cone: the boughs droop and no two sides match
                float f = y / hc, wob = vnoise(vec2(y * 1.1 + id * 3.0, sign(X) * 2.0 + id)) * vis(0.9, fp) + 0.5 * (1.0 - vis(0.9, fp));
                float tf = fract(f * 2.6 + 0.35 * wob + 0.5 * h1(id));
                float hwc = pow(1.0 - f, 0.85) * 0.25 * hc * (0.62 + 0.20 * (1.0 - tf) + 0.36 * wob) + 0.06;
                float cc = clamp((hwc - abs(X)) / fp + 0.5, 0.0, 1.0) * open * (1.0 - smoothstep(100.0, 138.0, zt));
                if (cc > 0.0) {
                    vec3 lit = lampLight(vec3(s * (X + 8.8), y, zt), normalize(vec3(-0.5 * s, 0.7, -0.5)));
                    float sn = mix(0.5, 0.20 + 0.80 * smoothstep(0.15, 0.75, tf * (0.6 + 0.8 * wob)) * smoothstep(0.0, 0.6, 1.0 - abs(X) / hwc), vis(0.4, fp));
                    vec3 tc = mix(vec3(0.12, 0.20, 0.15), SNOW, 0.85 * sn) * (lit + AMB * (0.6 + 0.5 * sn) / (1.0 + 2.5 * lit.r));
                    over += (1.0 - over.a) * cc * vec4(fog(tc, zt), 1.0);
                }
            }
        }

        // the house
        vec4 a, b; float sp;
        houseOf(k, sd, a, b, sp);
        vec2 hh = hitHouse(vec2(rox, ro.y), dm, a, b, zs);
        if (hh.x < tH) { tH = hh.x; iH = fi; fH = hh.y; }
    }

    // ---- the nearest solid thing: where it is, which way it faces, what it is made of
    vec3 P = vec3(0.0), n = vec3(0.0, 1.0, 0.0), alb = vec3(0.0), emis = vec3(0.0), more = vec3(0.0), ambc = AMB;
    float T = 1e5, sh = 1.0, glow = 0.0, amb = 1.0;
    if (tC < 1e8) {
        T = tC;
        vec3 pm = vec3(rox, ro.y, 0.0) + dm * T;
        vec3 q = pm - vec3(3.25, 0.0, iC * L - ro.z + 13.0);
        vec3 nm = normalize(pC > 0.5 ? (q - vec3(0.0, 0.96, 0.20)) / vec3(0.64, 0.27, 1.56) : (q - vec3(0.0, 0.40, 0.0)) / vec3(0.96, 0.38, 5.52));
        P = vec3(s * pm.x, pm.y, pm.z); n = vec3(s * nm.x, nm.y, nm.z);
        // snow wherever it can lie and drifted up its sides; between, a strip of paint, dark glass, two dull red lamps
        float idc = (k0 + iC) * 2.0 + sd;
        vec3 paint = mix(vec3(0.46, 0.20, 0.17), vec3(0.20, 0.29, 0.42), step(0.5, h1(idc * 3.9)));
        float lie = smoothstep(0.02, 0.30, nm.y + 0.12 * pC) + step(q.y, 0.40 + 0.12 * sin(q.z * 2.3 + q.x * 3.0 + idc));
        alb = mix(pC > 0.5 ? vec3(0.06, 0.07, 0.10) : paint, SNOW, min(lie, 1.0));
        if (pC < 0.5 && lie < 0.5 && nm.z < -0.25 && abs(abs(q.x) - 0.58) < 0.20) alb = vec3(0.60, 0.06, 0.04);
        amb = 0.8 + 0.4 * nm.y;
    } else if (tH < tg) {
        T = tH;
        vec3 pm = vec3(rox, ro.y, 0.0) + dm * T;
        vec4 a, b; float sp;
        float k = k0 + iH;
        houseOf(k, sd, a, b, sp);
        P = vec3(s * pm.x, pm.y, pm.z);
        if (fH > 1.5) {
            // the roof, deep in snow
            n = normalize(b.z < 0.5 ? vec3(-s * b.y, 1.0, 0.0) : vec3(0.0, 1.0, -b.y));
            alb = SNOW; amb = 1.15;
        } else {
            float id = k * 2.0 + sd;
            float front = 1.0 - fH;
            float u = front > 0.5 ? pm.z - (iH * L - ro.z + a.y) : pm.x - a.x, wl = front > 0.5 ? a.z : a.w;
            float v = pm.y, fv = PSD * T, fu = front > 0.5 ? min(fv / dX, 4.0) : fv;
            // tilted up a little, to take some of the light the snow throws back
            n = front > 0.5 ? vec3(-0.90 * s, 0.44, 0.0) : vec3(0.0, 0.44, -0.90);
            // bays along the wall: a window in each on every floor, the door in one of them
            float nb = max(2.0, floor(wl / 3.2)), bw = wl / nb, bi = min(floor(u / bw), nb - 1.0), uc = (bi + 0.5) * bw;
            float nd = sp > 0.5 ? 1.0 : floor(fract(b.w * 41.0) * nb);
            float fl = b.x > 4.0 && v > 2.9 ? 1.0 : 0.0;
            float door = front * (1.0 - fl) * step(abs(bi - nd), 0.5);
            float hw = mix(0.50 + 0.32 * h1(id * 3.3 + bi * 7.1 + fl * 13.0), 0.48, door), hv = mix(0.62, 1.03, door), vc = mix(1.62 + 2.75 * fl, 1.23, door);
            float win = cover(hw, abs(u - uc), fu) * cover(hv, abs(v - vc), fv);
            // a small window under the gable
            float gable = (front > 0.5 ? b.z : 1.0 - b.z) * cover(0.36, abs(u - wl * 0.5), fu) * cover(0.36, abs(v - b.x - 0.75), fv);
            alb = siding(b.w * 29.0);
            alb = mix(alb, vec3(dot(alb, vec3(0.33))), 0.25);
            // shutters on most, the door in a colour of its own, white trim round the gable window
            vec3 dark = mix(vec3(0.10, 0.20, 0.14), vec3(0.34, 0.08, 0.07), step(0.5, fract(b.w * 67.0)));
            float shut = step(fract(b.w * 53.0), 0.65) * (1.0 - door) * cover(0.14, abs(abs(u - uc) - hw - 0.16), fu) * cover(hv, abs(v - vc), fv);
            alb = mix(alb, dark, shut);
            if (v > b.x - 0.28 && v < b.x) alb *= 0.55;                       // the shadow under the eaves
            vec3 glass = mix(vec3(0.035, 0.040, 0.060), mix(dark * 1.5, vec3(0.55, 0.50, 0.42), step(0.6, fract(b.w * 83.0))), door);
            vec4 lt = lightOf(k, b.w, sp, step(4.0, b.x), nb, nd);
            if (lt.w > 0.0 && front > 0.5) {
                if (lt.z > 1.5) {
                    // the porch lamp, and the wall around it
                    vec2 q = vec2(u - (nd + 0.5) * bw - 0.85, v - 2.15);
                    float r2 = dot(q, q), rr = max(0.11, 0.8 * fv);
                    more += PORCH * 0.9 / (1.0 + r2 * 1.6);
                    float c = exp(-r2 / (rr * rr)) * min(1.0, 0.11 / rr + 0.25);
                    emis += PORCH * 1.2 * c; glow += c;
                } else if (bi == lt.x && fl == lt.y && door < 0.5) {
                    // a lit room behind a thin curtain, or the blue of a television left on
                    vec3 lc = lt.z > 0.5 ? TVC * 0.85 : ROOM * (1.05 - 0.20 * abs(v - vc) / hv) * mix(1.0, 0.45, cover(0.05, abs(u - uc), fu));
                    emis += lc * lt.w * win; glow += (0.70 - 0.40 * lt.z) * lt.w * win;
                    glass *= 1.0 - lt.w;
                }
            }
            alb = mix(alb, glass, max(win, gable));
            // one house in a long while still has its string of coloured lights up along the eaves
            if (front > 0.5 && b.z < 0.5 && sp < 0.5 && fract(b.w * 71.0) < 0.06) {
                float bu = u / 0.45, bi2 = floor(bu), br = fract(bi2 * 0.25 + 0.1) * 4.0;
                vec3 bc = br < 1.0 ? vec3(1.0, 0.16, 0.10) : br < 2.0 ? vec3(0.15, 0.85, 0.30) : br < 3.0 ? vec3(1.0, 0.70, 0.15) : vec3(0.20, 0.40, 1.0);
                float rr = max(0.07, 0.8 * fv), bd = length(vec2((bu - bi2 - 0.5) * 0.45, v - b.x + 0.36));
                float one = exp(-bd * bd / (rr * rr)) * min(1.0, 0.07 / rr + 0.2);
                float band = 0.30 * exp(-(v - b.x + 0.36) * (v - b.x + 0.36) / (rr * rr)) * min(1.0, 0.07 / rr + 0.2);
                float fade = vis(0.45, fu);
                emis += mix(vec3(0.60, 0.50, 0.40) * band, bc * one, fade) * 1.2;
                glow += 0.5 * mix(band, one, fade);
            }
            // snow on the sills, and banked against the wall over whatever grows there
            alb = mix(alb, SNOW, cover(hw + 0.10, abs(u - uc), fu) * cover(0.06, abs(v - vc + hv + 0.06), fv) * (1.0 - door));
            float bank = 0.20 + 0.50 * smoothstep(-0.1, 0.9, sin(u * 1.2 + id * 2.0)) * (1.0 - door * step(abs(u - uc), 0.9));
            alb = mix(alb, SNOW, clamp((bank - v) / fv + 0.5, 0.0, 1.0));
            amb = 1.0; ambc = AMBW;
        }
    } else if (tg < 1e8) {
        T = tg;
        P = vec3(ro.x + d.x * tg, 0.0, tg);
        float sg = P.x < 0.0 ? -1.0 : 1.0, ax = abs(P.x), zl = tg + ro.z, kk = floor(zl / L), k = k0 + kk, zin = zl - kk * L, zw = mod(k, 512.0) * L + zin;
        float fx = PSD * tg, fz = min(PSD * tg * tg / ro.y, 50.0);
        vec4 a, b; float sp;
        houseOf(k, step(0.0, P.x), a, b, sp);

        // the lie of the snow: the bank the plough left along each kerb, gentle drifts on the lawns
        float e = (ax - KERB - 0.6) / 0.75, soft = vis(6.0, fz);
        float gx = -sg * 1.0 * e * exp(-e * e) * vis(0.8, fx);
        float w1 = 0.63 * P.x + 0.31 * zw, w2 = 0.57 * zw - 0.41 * P.x + 1.3, da = 0.15 * soft * (0.35 + 0.65 * smoothstep(KERB - 1.5, KERB + 1.5, ax));
        gx += da * (0.63 * cos(w1) - 0.41 * cos(w2));
        float gz = da * (0.31 * cos(w1) + 0.57 * cos(w2));
        // the surface is never quite even
        alb = SNOW * (0.91 + 0.13 * vnoise(vec2(P.x * 1.8, zw * 0.45)) * vis(2.2, fz) * vis(0.55, fx));
        // one car came through a while ago; its tracks are filling in
        float xt = 0.85 + 0.35 * sin(zw * 0.045) + 0.15 * sin(zw * 0.11), fill = (0.60 + 0.40 * sin(zw * 0.021)) * vis(0.22, fx);
        for (int i = 0; i < 2; i++) {
            float q = (P.x - xt - 0.78 * (float(i) * 2.0 - 1.0)) / 0.15, g = exp(-q * q) * fill;
            gx += 0.40 * q * g;
            alb *= 1.0 - 0.14 * g;
        }
        // footprints: out of one door, along the road, in at another
        float run = floor(k / 12.0), zr = (k - run * 12.0) * L + zin;
        float sa = step(0.5, h1(run * 2.3 + 1.0)) * 2.0 - 1.0, sb = step(0.5, h1(run * 3.1 + 2.0)) * 2.0 - 1.0;
        if (zr > 49.5 && zr < 169.5) {
            float px = -1.45 + 0.20 * sin(zr * 0.13);
            px += (sa * 11.0 - px) * clamp((61.5 - zr) / 12.0, 0.0, 1.0) + (sb * 11.0 - px) * clamp((zr - 157.5) / 12.0, 0.0, 1.0);
            float st = zr / 0.5, ni = floor(st);
            float qx = (P.x - px - (mod(ni, 2.0) - 0.5) * 0.26) / 0.11, qz = (st - ni - 0.5) * 0.5 / 0.15;
            float ql = (P.x - px) / 0.20, one = exp(-qx * qx - qz * qz), line = 0.30 * exp(-ql * ql);
            float pr = mix(line, one, vis(0.5, fz)) * vis(0.25, fx);
            alb *= 1.0 - 0.55 * pr; sh *= 1.0 - 0.5 * pr;
        }
        n = normalize(vec3(-gx, 1.0, -gz));
        amb = clamp(1.0 - 3.0 * gz - 1.6 * gx * sg, 0.50, 1.6);

        // the shadow of the tree that stands between here and the nearest lamp
        float jn = floor((tg - g_zl) / SPAN + 0.5), zL = g_zl + jn * SPAN, dz = tg - zL;
        float st = step(-1.0, P.x), kt = kE + 2.0 * jn - step(dz, 0.0), idt = kt * 2.0 + st;
        float ztr = (kt - k0) * L - ro.z + TREEZ(idt);
        float f = (tg - ztr) / (abs(dz) < 0.01 ? 0.01 : dz);
        if (f > 0.0 && f < 1.0 && TREEON(idt) > 0.5) {
            vec2 q = vec2((st * 2.0 - 1.0) * mix(P.x, -LAMPX, f) - TREEXX(idt), LAMPH * f);
            float c = tree(q * TREESC, idt, (0.05 + 0.30 * f + fx * (1.0 - f)) * TREESC).x;
            sh *= 1.0 - 0.88 * c * smoothstep(20.0, 13.0, abs(dz)) * vis(1.2, fz * (1.0 - f));
        }
        // the lamps do not reach round the back of the houses
        sh *= 1.0 - 0.85 * smoothstep(a.x - 0.5, a.x + 2.5, ax);
        // it is darker under a car
        if (CARON(k * 2.0 + step(0.0, P.x)) > 0.5) {
            vec2 q = vec2((ax - 3.25) / 1.05, (zin - 13.0) / 2.5);
            float c = exp(-dot(q, q) * 1.4);
            sh *= 1.0 - 0.8 * c; amb *= 1.0 - 0.6 * c;
        }
        // light from a window or a porch lamp lies on the snow in front of it
        float nb = max(2.0, floor(a.z / 3.2)), bw = a.z / nb, nd = sp > 0.5 ? 1.0 : floor(fract(b.w * 41.0) * nb);
        vec4 lt = lightOf(k, b.w, sp, step(4.0, b.x), nb, nd);
        if (lt.w > 0.0 && ax < a.x) {
            vec3 lp = lt.z > 1.5 ? vec3(a.x - 0.2, 2.15, a.y + (nd + 0.5) * bw + 0.85) : vec3(a.x - 0.2, 1.6 + 2.75 * lt.y, a.y + (lt.x + 0.5) * bw);
            vec3 v = lp - vec3(ax, 0.0, zin);
            float d2 = dot(v, v);
            more = (lt.z > 1.5 ? PORCH * 3.2 : lt.z > 0.5 ? TVC * 1.6 : ROOM * 4.5) * lt.w * v.y * inversesqrt(d2) / (1.5 + d2);
        }
    } else {
        emis = sky(d);
        // behind the houses the back gardens are full of old trees, a dark wall with snow along every bough
        float zb = (25.0 - rox) / dX, yb = ro.y + d.y * zb;
        if (yb > 0.0 && yb < 21.0) {
            float zq = zb + ro.z + mod(k0, 512.0) * L + 37.0 * sd, fp = PSD * zb;
            // rounded crowns of different heights, standing close
            float top = 11.0 + 5.0 * vnoise(vec2(zq * 0.10, 3.0)) + 4.0 * vnoise(vec2(zq * 0.36, 7.0)) * vis(2.8, fp);
            float tw = vnoise(vec2(zq * 1.5, yb * 0.7)) * vis(0.9, fp) + 0.5 * (1.0 - vis(0.9, fp));
            float cb = smoothstep(top, top - 1.2 - fp, yb + 1.6 * tw);
            // dark below, where it is all trunks, and pale along the top, where the snow lies on the outer twigs
            float tip = smoothstep(top - 6.0, top - 0.5, yb + 1.6 * tw);
            vec3 tc = mix(vec3(0.016, 0.020, 0.040), SNOW * TREEAMB * (0.10 + 0.34 * tw * tw), tip * tip + 0.10 * tw);
            emis = mix(emis, mix(tc, FOGC, smoothstep(70.0, 138.0, zb)), cb);
        }
    }

    vec3 c = emis;
    if (T < 1e4) {
        // the eye only finds the blue of the night where the lamps do not reach
        vec3 ll = lampLight(P, n) * sh;
        ll = ll / (1.0 + 0.30 * ll.r) + more;
        c = fog(emis + alb * (ll + ambc * amb / (1.0 + 2.5 * ll.r)), T);
    }

    // ---- the air is full of snow, and every lamp lights the flakes around and below it
    vec3 o3 = vec3(ro.x, ro.y, 0.0);
    float dd = dot(d, d), dl = sqrt(dd);
    float Ta = min(T, 138.0);
    for (int i = 0; i < 5; i++) {
        float zj = g_zl + float(i) * SPAN;
        vec3 lp = vec3(-LAMPX, LAMPH, zj) - o3;
        float tc = dot(lp, d) / dd;
        vec3 v = d * tc - lp;
        float soft = 0.5 * PSD * abs(zj);
        float hq = dot(v, v) + 0.03 + soft * soft, h = sqrt(hq);
        // the light scattered towards us along the ray, as far as the surface it ends on
        float x1 = (Ta - tc) * dl / h, x0 = tc * dl / h;
        float air = (x1 / (1.0 + abs(x1)) + x0 / (1.0 + abs(x0))) * 1.5708 / h;
        float down = 0.22 + 0.78 * smoothstep(-0.35, 0.55, -v.y / h);
        float I = lampI(g_J + float(i));
        vec3 lc = lampC(I) * exp(-0.008 * max(zj, 0.0)) * smoothstep(160.0, 125.0, zj);
        c += lc * air * down * 0.20 * exp(-0.14 * h);
        // and the flakes themselves, falling through the light under it
        vec2 q = d.xy * zj - lp.xy;
        float fp = PSD * abs(zj), rf = max(0.05, 0.75 * fp);
        vec2 gq = vec2(q.x + 0.12 * sin(u_time * 0.31 + q.y * 0.9), q.y + u_time * 2.0) / 0.55, gi = floor(gq);
        float fr = h2(gi + float(i) * 17.0);
        float fd = length((gq - gi - 0.5 - 0.6 * (vec2(fr, fract(fr * 7.3)) - 0.5)) * 0.55);
        float cone = smoothstep(0.0, 1.0, (-q.y * 1.15 + 0.4 - abs(q.x)) * 0.6) / (1.0 + dot(q, q) * 0.10);
        c += lc * (smoothstep(rf, rf * 0.35, fd) * min(1.0, 0.0030 / (rf * rf)) * cone * smoothstep(4.0, 9.0, zj) * step(zj, T) * 0.85);
        // the lamp itself
        float rr = max(0.33, soft * 1.5), core = exp(-(hq - 0.03 - soft * soft) / (rr * rr)) * min(1.0, 0.33 / rr + 0.3) * step(0.0, tc);
        c += (lc + vec3(0.25, 0.32, 0.22) * I) * core * 1.3;
        glow += core * min(I * 1.5, 1.0);
    }

    // ---- the wires from pole to pole, sagging under their snow; the lamps shine downwards and only reach the lowest
    float zw = (POLEX - rox) / dX;
    if (s < 0.0 && zw > 0.5 && zw < 150.0) {
        float y = ro.y + d.y * zw, f = fract((zw - g_zl) / SPAN), fv = PSD * zw;
        f = 4.0 * f * (1.0 - f);
        float cw = max(max(cover(0.020, abs(y - 8.95 + 0.85 * f), fv), cover(0.020, abs(y - 8.40 + 1.00 * f), fv)), cover(0.030, abs(y - 6.70 + 1.25 * f), fv));
        vec3 wl = lampLight(vec3(-POLEX, y, zw), vec3(0.0, 1.0, 0.0));
        c = mix(c, fog(SNOW * 0.8 * (wl + AMB / (1.0 + 2.5 * wl.r)), zw), cw * step(zw, T));
    }
    c = over.rgb + (1.0 - over.a) * c;
    // characters cannot show a dark tone as anything but a few dim marks, so the dark is lifted, as an eye used to the night would
    c = max(c, 0.0);
    c = mix(c, sqrt(c), 0.60);
    return vec4(c, (1.0 - over.a) * min(glow, 1.0));
}
