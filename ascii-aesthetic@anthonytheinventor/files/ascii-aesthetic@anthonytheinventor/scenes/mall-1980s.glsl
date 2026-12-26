// drift: none
// Pass 1: a walk down the concourse of an American shopping mall in the 1980s, late on a busy afternoon.
// 2x3 samples per character cell. Two storeys of shops under a glazed barrel vault, galleries with glass
// and brass rails on both sides, a quarry-tile floor polished until it mirrors the neon, palms in tubs.
// Along the way, once in every lap of 192 m (about three minutes): the centre court with its tiered
// fountain, coins in the pool, a glass lift and the department store; a pair of escalators up to a bridge;
// a kiosk; the food court with its big neon sign, counters, menu boards and tables; another kiosk.
// The walk steps round whatever stands in the middle. Far ahead the mall ends in a haze with the low sun in it.
// Every name is a made-up generic word (see tools/make_mall_atlas.py): no real shop, chain or mall.
// Everything is intersected analytically, so there is no ray marching.
// rgb = colour, a = how strongly the surface glows (used for the neon bloom).
//
// Distances along the mall are kept relative to the lap and the plot the camera is in, so the
// picture stays steady however long u_time has been running.
uniform float u_time;
uniform float u_aspect;

#define L 8.0            // length of one shop unit
#define CELLS 10         // how many units ahead are drawn
#define FAR 72.0         // everything has melted into the haze by here
#define FOC 0.80         // focal length
#define HORIZON 0.60
#define PS 0.0056        // width of one sample at one metre
#define SPEED 1.05       // a stroll
#define EYE 1.60
#define WG 7.0           // half width between the shop fronts
#define GX 4.5           // the edge of the gallery
#define H1 3.5           // underside of the gallery
#define F2 4.1           // the upper floor
#define RAIL 5.15        // top of its handrail
#define H2 7.6           // the upper ceiling, where the vault springs
#define VX 3.4           // radius of the vault
#define NC 24.0          // units in one lap
#define LAP 192.0        // NC * L
#define FZ 12.0          // where things are in the lap: the fountain,
#define LZ 21.0          // the glass lift,
#define EZ 52.0          // the foot of the escalators,
#define K1 84.0          // the first kiosk,
#define CZ 105.0         // the food court's sign (the court itself is units 12 to 15),
#define K2 164.0         // the second kiosk
#define ESL 0.5775       // rise of the escalators per metre
#define PSP 8.0          // room along the mall for each walker
#define TAU 6.2831853

float g_mood;            // 0 golden afternoon, 1 dusk
vec3 g_amb;              // the light that is everywhere
vec3 g_haze;             // what the far end of the mall dissolves into, for this sample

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
float cover(float hw, float d, float fp) { fp = max(fp, 1e-4); return clamp((hw - d) / fp + 0.5, 0.0, 1.0) * min(1.0, 2.0 * hw / fp + 0.25); }

vec3 neon(float r) {
    r = fract(r) * 6.0;
    if (r < 1.0) return vec3(1.00, 0.24, 0.62);  // hot pink
    if (r < 2.0) return vec3(0.08, 0.90, 0.84);  // teal
    if (r < 3.0) return vec3(1.00, 0.58, 0.30);  // peach
    if (r < 4.0) return vec3(0.68, 0.42, 1.00);  // violet
    if (r < 5.0) return vec3(0.36, 0.74, 1.00);  // sky blue
    return vec3(1.00, 0.88, 0.36);               // yellow
}

// The lettering, at the top left of the picture sheet (see tools/make_mall_atlas.py): 32 words, four to a row. q is 0..1 inside the word, y down.
// sz is the size of a stroke in metres: smaller than a sample, the word melts into a grey band.
float word(float i, vec2 q, float sz, float fp) {
    float inside = step(abs(q.x - 0.5), 0.5) * step(abs(q.y - 0.5), 0.5);
    vec2 a = vec2((mod(i, 4.0) + clamp(q.x, 0.0, 1.0)) * 0.25, (floor(i * 0.25) + clamp(q.y, 0.0, 1.0)) * 0.125) * vec2(0.5, 512.0 / 2944.0);
    return inside * mix(0.34, smoothstep(0.30, 0.62, texture2D(cogl_sampler1, a).r), vis(sz, fp));
}

vec3 fog(vec3 c, float t, float glow) {
    return mix(c, g_haze, clamp((t - 14.0) / (FAR - 14.0), 0.0, 1.0) * (1.0 - 0.35 * glow));
}

// ---------------------------------------------------------------- the lap

// How far ahead the thing at c in the lap is; a little way behind us it comes round again.
float ahead(float c, float cu) { return mod(c - cu + 12.0, LAP) - 12.0; }
float bump(float u, float c, float r) { return smoothstep(r + 10.0, r, abs(mod(u - c + 0.5 * LAP, LAP) - 0.5 * LAP)); }
// Where the walk goes at u metres into the lap: x = how far to one side it steps round what stands in
// the middle, y = how much of the middle is taken up there.
vec2 lane(float u) {
    float a = bump(u, FZ, 4.0), b = bump(u, EZ + 5.0, 7.0), c = bump(u, K1, 2.0), d = bump(u, K2, 2.0);
    return vec2(3.2 * a - 3.2 * b + 3.1 * c - 3.1 * d, a + b + c + d);
}
// 1 inside the food court
float court(float u) { u = mod(u, LAP); return smoothstep(94.0, 98.0, u) * smoothstep(130.0, 126.0, u); }

// What a unit sells: 0-15 shops, 16-23 food counters, 26 and 27 the two halves of the department store.
// K is the unit's number since the start, kc its place in the lap, sd the side (0 left), lv the floor.
float kindOf(float K, float kc, float sd, float lv) {
    float r = h1(K * 2.0 + sd + lv * 7.0 + 3.0);
    if (lv < 0.5 && kc > 11.5 && kc < 15.5) return 16.0 + mod(K * 3.0 + sd * 4.0 + floor(r * 2.0), 8.0);
    if (sd < 0.5 && kc < 1.5) return 26.0 + kc;
    return mod(K * 7.0 + sd * 3.0 + lv * 5.0 + floor(r * 3.0), 16.0);
}
// The colour of its sign and of the light that spills out of it
vec3 shopNeon(float kind) { return kind > 25.5 ? vec3(1.0, 0.86, 0.60) : neon(kind * 0.37 + 0.05); }

// ---------------------------------------------------------------- shops

// What is on the back wall of a unit. h is the place on the wall, lc the light in the room.
vec4 stock(float kind, vec2 h, float uid, vec3 lc, float fu) {
    if (kind > 15.5 && kind < 25.5) {
        // a food counter: backlit menu boards over stainless steel
        vec3 c = vec3(0.70, 0.74, 0.80) * lc * (0.75 + 0.25 * step(0.5, fract(h.x * 1.4)));
        float glow = 0.0;
        if (h.y > 1.80 && h.y < 2.55) {
            float px = fract(h.x / 1.25), rows = mix(0.5, step(0.45, fract(h.y * 6.0)), vis(0.12, fu));
            c = mix(vec3(1.0, 0.93, 0.62), vec3(0.30, 0.12, 0.05), 0.75 * rows * step(0.12, px) * step(px, 0.62));
            if (px > 0.68 && px < 0.94) c = neon(floor(h.x / 1.25) * 0.37 + kind * 0.21) * 0.9 + 0.1;     // a picture of the food
            if (px < 0.05) c *= 0.35;
            glow = 0.55;
        }
        return vec4(c, glow);
    }
    if (abs(kind - 1.0) < 0.5) {
        // the arcade: a dark room, a row of cabinets, every screen busy
        vec2 q = vec2(fract(h.x / 0.90), h.y);
        float n = floor(h.x / 0.90) + uid * 7.0;
        vec3 c = vec3(0.10, 0.05, 0.24);
        if (q.x > 0.10 && q.x < 0.90 && q.y < 2.20) {
            c = vec3(0.07, 0.07, 0.16) + 0.10 * neon(n * 0.37);
            if (q.y > 1.90) return vec4(neon(n * 0.37 + 0.2), 0.7);
            if (q.x > 0.20 && q.x < 0.80 && q.y > 1.10 && q.y < 1.68) {
                float blk = h2(floor(vec2(q.x * 10.0, q.y * 12.0)) + floor(u_time * 5.0 + n) * 3.0);
                return vec4(mix(neon(n * 0.61 + floor(u_time * 0.7 + n) * 0.17), vec3(1.0), 0.2) * mix(0.75, 0.45 + 0.55 * blk, vis(0.10, fu)), 0.85);
            }
        }
        return vec4(c, 0.0);
    }
    if (abs(kind - 5.0) < 0.5) {
        // the stereo shop: a wall of televisions, all showing the same thing
        vec2 q = fract(h / vec2(0.78, 0.62));
        if (h.y < 0.5 || min(q.x, q.y) < 0.09) return vec4(vec3(0.12, 0.10, 0.14) * lc, 0.0);
        float bar = floor(q.x * 6.0 + u_time * 0.35);
        return vec4(neon(bar * 0.17 + floor(u_time * 0.11) * 0.23) * (0.60 + 0.40 * sin(q.y * 8.0 + u_time * 2.2)) + 0.12, 0.75);
    }
    // everything else: shelves and rails of goods, their size and colours fixed by the kind of shop
    vec2 sz = vec2(0.13 + 0.50 * h1(kind * 1.31 + 1.0), 0.32 + 0.60 * h1(kind * 2.73 + 2.0));
    float r = h2(floor(h / sz) + uid * 3.0);
    vec2 g = fract(h / sz);
    vec3 goods = mix(neon(r * 3.0 + kind * 0.13), lc, 0.30 + 0.45 * h1(kind * 4.1 + 5.0)) * (0.55 + 0.45 * step(0.22, r));
    goods *= mix(0.50, 1.0, step(0.12, g.y)) * mix(0.75, 1.0, step(0.10, g.x));
    return vec4(mix(lc * 0.60, goods, vis(sz.x, fu)), 0.0);
}

// A lit room seen through a shop front. q is the point on the front, d the ray (along the mall, up, inwards).
vec4 room(vec2 q, vec3 d, float wdt, float D, float kind, vec3 lc, float uid, float fu) {
    float H = 2.70;
    float tn = D / max(d.z, 1e-3);
    float tu = max(wdt - q.x, 0.0) / max(d.x, 1e-3);
    float tv = (d.y > 0.0 ? H - q.y : q.y) / max(abs(d.y), 1e-3);
    float tm = max(min(tn, min(tu, tv)), 0.0);
    vec3 h = vec3(q + d.xy * tm, d.z * tm);
    vec4 c;
    if (tm == tn) c = stock(kind, h.xy, uid, lc, fu * (1.0 + tm));
    else if (tm == tv) c = vec4(lc * (d.y > 0.0 ? 0.72 + 0.50 * step(0.5, fract(h.z / 1.3 + 0.2)) : 0.52), 0.0);     // strip lights, or the floor
    else c = vec4(lc * 0.64, 0.0);
    c.rgb *= 1.0 - 0.35 * clamp(h.z / D, 0.0, 1.0);
    return c;
}

// The front of a unit. zl is metres along it, y up from its floor (it is 3.5 m high), d the ray,
// fu and fv the size of a sample along the wall and up it.
vec4 facade(float K, float kc, float sd, float lv, float zl, float y, vec3 d, float fu, float fv) {
    float kind = kindOf(K, kc, sd, lv);
    float uid = K * 4.0 + sd * 2.0 + lv;
    float u = sd < 0.5 ? zl : L - zl;          // left to right as we see it
    float e = min(zl, L - zl);                 // from the party wall
    float fm = max(fu, fv);
    vec3 nc = shopNeon(kind);
    vec3 lc = mix(nc, vec3(1.0, 0.95, 0.86), 0.62) * 1.12;
    vec3 wallc = mix(vec3(0.95, 0.82, 0.72), vec3(0.82, 0.72, 0.86), h1(floor(K / 3.0) + lv * 3.0 + 9.0));
    vec3 light = g_amb * (0.80 + 0.25 * lv) + lc * 0.22;
    vec3 c = wallc * light;
    float glow = 0.0;

    if (kind > 25.5) {
        // the department store: two storeys of pale stone, its name in lit letters, one wide way in
        c = vec3(0.90, 0.84, 0.86) * light * (0.90 + 0.10 * step(0.5, fract(y / 0.875)));
        if (lv > 0.5) {
            float txt = word(kind, vec2((u - 0.35) / (L - 0.70), (2.95 - y) / 1.75), 0.30, fm);
            c = mix(c, vec3(1.0, 0.90, 0.66), txt);
            glow = 0.85 * txt;
            if (y < 0.5 || y > 3.25) { c = vec3(1.0, 0.76, 0.34) * (0.65 + 0.5 * g_amb); glow = 0.25; }      // brass bands
            return vec4(c, glow);
        }
        if (y > 2.70) return y < 2.90 ? vec4(vec3(1.0, 0.76, 0.34) * (0.65 + 0.5 * g_amb), 0.25) : vec4(c, 0.0);
        kind = 7.0;         // below, its windows are a fashion shop's
    }
    if (e < 0.30) {
        // the pier between two units, with a strip of brass down it
        c *= 0.80 + 0.20 * smoothstep(0.0, 0.5, y);
        if (abs(e - 0.15) < 0.04) c = mix(c, vec3(1.0, 0.76, 0.34) * (0.6 + 0.5 * g_amb), vis(0.08, fu));
    } else if (y > 2.70) {
        // the name over the shop
        vec2 q = vec2((u - 0.95) / (L - 1.90), (3.37 - y) / 0.56);
        float txt = word(kind, q, 0.15, fm);
        float st = h1(uid * 9.1 + 6.0);
        if (kind > 15.5 || st > 0.45) { c = mix(vec3(0.10, 0.05, 0.16), mix(nc, vec3(1.0), 0.35), txt); glow = 0.95 * txt; }       // lit letters on a dark band
        else { c = mix(mix(nc, vec3(1.0), 0.55), vec3(0.12, 0.05, 0.14), txt); glow = 0.50 * (1.0 - txt); }                     // dark letters on a light box
        if (y < 2.78) { c = neon(kind * 0.37 + 0.38); glow = 0.9; }      // a tube of neon under it
    } else if (kind > 15.5) {
        // a counter open to the court: laminate with a stripe, tills and trays, the kitchen behind
        if (y < 1.05) {
            c = mix(vec3(0.96, 0.93, 0.88), nc, 0.70) * (g_amb + 0.25) * (0.70 + 0.30 * smoothstep(0.0, 0.4, y));
            if (y > 0.50 && y < 0.72) { c = neon(kind * 0.37 + 0.55) * 0.95; glow = 0.45; }
            if (y > 0.98) c = vec3(0.85, 0.88, 0.92) * (g_amb + 0.3);
        } else {
            vec4 r = room(vec2(zl - 0.30, y), d, L - 0.60, 2.6, kind, lc, uid, fu);
            c = r.rgb; glow = max(r.a, 0.20);
            if (y < 1.36 && fract(zl / 1.9 + 0.2) < 0.22) { c = vec3(0.22, 0.20, 0.26) + 0.3 * nc; glow = 0.0; }     // a till
        }
    } else {
        // glass either side of an open door, dummies or goods in the windows
        float door = step(abs(zl - 0.5 * L), 1.30);
        if (y < 0.28 && door < 0.5) c = wallc * light * 0.62 * (0.7 + 0.3 * smoothstep(0.0, 0.25, y));
        else {
            float dim = abs(kind - 1.0) < 0.5 ? 0.30 : 1.0;
            vec4 r = room(vec2(zl - 0.30, y), d, L - 0.60, 4.6, kind, mix(vec3(0.42, 0.22, 0.75), lc, dim), uid, fu);
            c = r.rgb; glow = max(r.a, 0.22 * dim);
            if (door < 0.5) {
                float pane = (zl - 0.30) / 1.30, pf = fract(pane);
                float fig = abs(pf - 0.5) * 1.30, pr = h2(vec2(floor(pane) + uid, 2.0));
                if (mod(kind, 4.0) > 2.5) {
                    if (pr > 0.25 && ((fig < 0.20 - 0.07 * step(1.05, y) * step(y, 1.25) && y > 0.55 && y < 1.62) || length(vec2(fig, y - 1.76)) < 0.115))
                        c = (y > 1.62 ? vec3(0.92, 0.86, 0.80) : y < 0.95 ? neon(pr * 5.0 + 0.3) * 0.7 : neon(pr * 9.0)) * (0.50 + 0.45 * lc);
                } else if (fig < 0.42 && y < 0.50 + 1.10 * h2(vec2(floor(pane * 3.0) + uid, 5.0)) * vis(0.3, fu) + 0.4 * (1.0 - vis(0.3, fu)))
                    c = mix(neon(pr * 7.0 + kind * 0.11), vec3(1.0), 0.25) * (0.45 + 0.50 * lc);
                c = mix(c, vec3(1.0, 0.76, 0.34) * 0.8, cover(0.035, min(pf, 1.0 - pf) * 1.30, fu));        // brass between the panes
            }
        }
    }
    return vec4(c, glow);
}

// ---------------------------------------------------------------- people
// Everyone in the mall was drawn beforehand as a figure in three dimensions (tools/make_mall_people.py) and is
// kept in the picture sheet under the lettering: six people, 20 steps of the walk from three sides, then standing and
// sitting. A texel holds how brightly it is lit, what it is made of, and the neon along its edge; the colours are
// added here from a number, so they stay theirs for as long as they are in sight.
// p is metres from the point between their feet, cell the picture, fp the width of one sample. Less than 0: nobody
// there; less than -1.5: the breath of shadow round them.
vec3 figure(vec2 p, float cell, float id, float fp) {
    vec2 q = vec2(p.x + 0.5, (1.86 - p.y) * 0.5);
    if (min(q.x, q.y) < 0.0 || max(q.x, q.y) >= 1.0) return vec3(-1.0);
    // the size that comes nearest to one texel for each sample
    float lv = fp < 0.022 ? 0.0 : fp < 0.044 ? 1.0 : fp < 0.088 ? 2.0 : 3.0;
    vec2 org = lv < 0.5 ? vec2(0.0) : lv < 1.5 ? vec2(64.0, 0.0) : lv < 2.5 ? vec2(64.0, 64.0) : vec2(80.0, 64.0);
    vec2 at = vec2(mod(cell, 21.0) * 96.0, 512.0 + floor(cell / 21.0 + 0.001) * 128.0) + org + floor(q * vec2(64.0, 128.0) * exp2(-lv)) + 0.5;
    vec3 t = texture2D(cogl_sampler1, at / vec2(2048.0, 2944.0)).rgb;
    float m = floor(t.g * 15.0 + 0.5);
    if (m < 0.5) return vec3(-1.0);
    if (m > 12.5) return vec3(-2.0);
    float r = h1(id * 13.0 + 1.0), r2 = h1(id * 7.7 + 2.0);
    float r3 = fract(r * 61.0), r4 = fract(r2 * 47.0), r5 = fract(r * 113.0 + r2), r6 = fract(r2 * 131.0 + r);
    vec3 tint = 0.5 + 0.5 * cos(TAU * (r5 * 1.7 + vec3(0.0, 0.33, 0.67)));      // their own colour, turned round for each use
    vec3 skin = mix(vec3(1.0, 0.76, 0.63), vec3(0.50, 0.31, 0.21), r4 * r4);
    vec3 c = vec3(0.96, 0.95, 0.91);                                             // white: shirts, bags, soles
    if (m < 1.5) c = skin;
    else if (m < 2.5) c = r6 > 0.74 ? vec3(1.0, 0.84, 0.46) : r6 > 0.52 ? vec3(0.82, 0.43, 0.17) : mix(vec3(0.20, 0.13, 0.11), vec3(0.54, 0.32, 0.17), r6 * 1.9);
    // pastels and brights, a denim jacket, white, plum
    else if (m < 3.5) c = r5 < 0.30 ? mix(tint, vec3(1.0), 0.18) : r5 < 0.62 ? mix(tint, vec3(1.0), 0.42) : r5 < 0.80 ? vec3(0.44, 0.62, 0.90) : r5 < 0.90 ? c : vec3(0.52, 0.36, 0.66);
    else if (m < 4.5) c = r5 < 0.62 || r5 > 0.80 ? mix(tint.gbr, vec3(1.0), 0.12) : vec3(0.60, 0.76, 0.98);
    // stone-washed jeans, dark jeans, white trousers, khaki
    else if (m > 5.5 && m < 6.5) c = r3 < 0.50 ? vec3(0.56, 0.71, 0.93) : r3 < 0.70 ? vec3(0.32, 0.43, 0.76) : r3 < 0.82 ? c : vec3(0.80, 0.67, 0.49);
    else if (m > 6.5 && m < 7.5) c = r4 > 0.75 ? tint.brg * 0.8 : c;
    else if (m > 7.5 && m < 8.5) c = vec3(0.15, 0.11, 0.12);
    else if (m > 8.5 && m < 9.5) c = mix(tint.brg, vec3(1.0), 0.10);
    else if (m > 9.5) c = vec3(0.84, 0.18, 0.30);
    return c * (g_amb * 1.10 + 0.42) * t.r * 1.6 + t.b * mix(vec3(1.0, 0.25, 0.65), vec3(0.15, 0.85, 0.90), step(0.0, p.x)) * 0.35;
}

// ---------------------------------------------------------------- things in the mall

// A food-court table with two moulded chairs. p from the foot of the table; taken = 1 where someone sits in front of the chair.
vec4 tableset(vec2 p, float id, float taken) {
    float ax = abs(p.x), sdx = step(0.0, p.x);
    float r = h1(id * 3.7 + sdx * 1.9 + 2.0);
    vec3 chair = neon(floor(id * 0.37) * 0.17 + 0.4);
    vec3 c = vec3(0.0);
    float a = 0.0;
    float qx = ax - 0.66;      // from the middle of the chair
    if (taken < 0.5 && ((abs(qx) < 0.21 && p.y > 0.40 && p.y < 0.92 && (p.y < 0.46 || p.y > 0.52)) || (abs(abs(qx) - 0.17) < 0.022 && p.y < 0.40))) { c = chair * (p.y < 0.40 ? 0.5 : 0.95); a = 1.0; }
    if ((p.y > 0.68 && p.y < 0.76 && ax < 0.50) || (ax < 0.05 && p.y < 0.70) || (p.y < 0.05 && ax < 0.26)) { c = p.y > 0.68 ? vec3(1.0, 0.98, 0.95) : vec3(0.55, 0.56, 0.62); a = 1.0; }
    // a tray, a cup with a straw
    if (r > 0.20 && p.y >= 0.76 && p.y < 0.80 && abs(p.x - 0.04) < 0.22) { c = vec3(1.0, 0.50, 0.14); a = 1.0; }
    if (r > 0.20 && p.y >= 0.80 && p.y < 1.00 && abs(p.x - 0.14 + 0.30 * step(0.6, r)) < 0.045) { c = p.y > 0.88 && p.y < 0.93 ? vec3(1.0, 0.25, 0.20) : vec3(1.0); a = 1.0; }
    return vec4(c * (g_amb * 1.10 + 0.40), a * step(0.0, p.y));
}

// What stands along the edge of the open middle. kind: under 0.45 a palm in a tub, under 0.68 a fig
// tree in a tiled box, under 0.84 a bench and a gumball machine. p from its foot.
vec4 item(float kind, vec2 p, float id, float fp, out float glow) {
    glow = 0.0;
    vec3 c = vec3(0.0);
    float a = 0.0, ax = abs(p.x);
    float r = h1(id * 3.1 + 4.0);
    if (p.y < 0.0) return vec4(0.0);
    if (kind < 0.45) {
        float ht = 4.4 + 1.5 * r;
        float lx = (r - 0.5) * 0.9 * p.y * p.y / (ht * ht);
        // the tub, white or terracotta, a small lamp in it shining up the trunk
        if (p.y < 0.66 && ax < 0.50 + 0.12 * p.y) { c = (r < 0.5 ? vec3(0.96, 0.94, 0.92) : vec3(0.85, 0.46, 0.30)) * g_amb * (1.0 - 0.35 * ax * ax / 0.3); a = 1.0; }
        if (p.y >= 0.66 && p.y < ht) {
            a = cover(0.085, abs(p.x - lx), fp);
            c = vec3(0.62, 0.46, 0.32) * mix(0.85, 0.70 + 0.30 * step(0.5, fract(p.y * 4.0)), vis(0.12, fp)) * (g_amb + vec3(1.0, 0.8, 0.5) * 0.5 * exp(-p.y * 0.8));
        }
        vec2 q = p - vec2((r - 0.5) * 0.9, ht);
        q.y += 0.17 * q.x * q.x;                 // the fronds droop
        float rr = length(q);
        if (rr < 2.0 && rr > 0.02) {
            float f = abs(fract(atan(q.y, abs(q.x) < 1e-4 ? 1e-4 : q.x) * (9.0 / TAU) + r * 5.0) - 0.5) * (TAU / 9.0) * rr;       // metres from the nearest frond's rib
            float wd = 0.21 * sin(1.5708 * min(rr, 2.0)) + 0.015;
            float fr = cover(wd * mix(0.8, 0.55 + 0.45 * step(0.4, fract(rr * 7.0)), vis(0.10, fp)), f, fp);
            if (fr > a) { a = fr; c = mix(vec3(0.10, 0.50, 0.26), vec3(0.62, 0.98, 0.42), clamp(0.45 + 0.5 * q.y / max(rr, 0.02) + 0.25 * (1.0 - f / wd), 0.0, 1.0)) * (g_amb * 1.35 + 0.20); }
        }
    } else if (kind < 0.68) {
        // a tiled box of ferns with a fig tree in it
        float n = vnoise(vec2(p.x * 2.6 + id * 7.0, p.y * 2.6));
        vec2 q = vec2(p.x, p.y - 2.45) / vec2(1.05, 1.0);
        if (dot(q, q) < 0.55 + 0.75 * n) { c = mix(vec3(0.10, 0.46, 0.24), vec3(0.56, 0.92, 0.38), clamp(n + 0.35 * q.y, 0.0, 1.0)) * (g_amb * 1.35 + 0.20); a = mix(0.9, step(0.30, n), vis(0.35, fp)); }
        if (ax < 0.05 && p.y < 1.9 && p.y > 0.5) { c = vec3(0.50, 0.38, 0.28) * g_amb; a = max(a, cover(0.05, ax, fp)); }
        if (ax < 0.95 && p.y < 0.62 + 0.34 * vnoise(vec2(p.x * 5.0 + id, 3.0))) { c = vec3(0.22, 0.66, 0.30) * (g_amb * 1.3 + 0.2); a = 1.0; }
        if (ax < 0.95 && p.y < 0.50) { c = mix(vec3(0.08, 0.58, 0.60), vec3(0.90, 0.84, 0.78), mix(0.5, step(0.5, fract(p.x * 3.0 + floor(p.y * 6.0) * 0.5)), vis(0.16, fp))) * g_amb; a = 1.0; }
    } else if (kind < 0.84) {
        // an oak bench and a gumball machine at its end
        if (ax < 0.95 && ((p.y > 0.40 && p.y < 0.47) || (p.y > 0.62 && p.y < 0.90 && fract(p.y * 9.0) < 0.7))) { c = vec3(0.80, 0.56, 0.32) * g_amb; a = 1.0; }
        if (abs(ax - 0.85) < 0.04 && p.y < 0.90) { c = vec3(0.55, 0.38, 0.22) * g_amb; a = 1.0; }
        vec2 g = vec2(p.x - 1.30, p.y - 1.12);
        if (abs(g.x) < 0.10 && p.y < 0.98) { c = vec3(0.95, 0.12, 0.14) * (g_amb + 0.2); a = 1.0; }
        if (dot(g, g) < 0.036) { c = mix(neon(h2(floor(g * 14.0)) * 5.0), vec3(1.0), 0.25 + 0.5 * step(length(g - vec2(-0.06, 0.07)), 0.05)); a = 1.0; glow = 0.15; }
    }
    return vec4(c, a);
}

// A kiosk in the middle of the mall: p.x across it (-1.3 to 1.3), wd the word on its canopy, front = 1 the
// face with the lettering.
vec4 kiosk(vec2 p, float wd, float front, float fp) {
    float ax = abs(p.x);
    vec3 nc = neon(wd * 0.37 + 0.7), n2 = neon(wd * 0.37 + 0.2);
    if (p.y > 2.06) {
        // the canopy: a light box with the name, bulbs chasing along under it
        float txt = front * word(wd, vec2((p.x + 1.14) / 2.28, (2.70 - p.y) / 0.46), 0.11, fp);
        if (p.y < 2.16) { float b = mix(0.6, step(0.45, fract(p.x * 2.5 - u_time * 1.3)), vis(0.20, fp)); return vec4(mix(vec3(0.45, 0.25, 0.10), vec3(1.0, 0.90, 0.60), b), 0.8 * b); }
        if (min(1.3 - ax, 2.78 - p.y) < 0.05) return vec4(n2, 0.9);
        if (front < 0.5) return vec4(mix(nc, vec3(1.0, 0.96, 0.90), step(0.5, fract(p.x * 1.6))) * (g_amb + 0.25), 0.12);        // its sides are striped
        return vec4(mix(mix(vec3(1.0, 0.95, 0.78), nc, 0.30), vec3(0.42, 0.05, 0.20), txt), 0.50 * (1.0 - txt));
    }
    if (p.y < 1.0) {
        // the counter
        vec3 c = mix(vec3(0.96, 0.93, 0.90), nc, 0.65) * (g_amb + 0.2) * (0.75 + 0.25 * smoothstep(0.0, 0.4, p.y));
        if (p.y > 0.46 && p.y < 0.64) return vec4(n2, 0.5);
        return vec4(p.y > 0.94 ? vec3(1.0, 0.78, 0.36) * (g_amb + 0.2) : c, 0.0);
    }
    if (ax > 1.20) return vec4(vec3(1.0, 0.78, 0.36) * (0.5 + 0.6 * g_amb), 0.1);
    // inside: warm light, jars and racks, and whoever is minding it
    vec3 c = vec3(1.0, 0.86, 0.62) * (0.70 + 0.25 * (p.y - 1.0));
    float r = h2(floor(p / vec2(0.26, 0.30)) + wd);
    if (p.y < 1.62 && r > 0.35 && fract(p.y / 0.30) < 0.75) c = mix(neon(r * 4.0 + wd * 0.3), vec3(0.75, 0.45, 0.20), 0.45);
    vec2 q = vec2(p.x + 0.30 - 0.9 * front, p.y - 1.72) / vec2(0.10, 0.12);
    if (dot(q, q) < 1.0) c = q.y > 0.3 ? vec3(0.16, 0.10, 0.08) : vec3(0.95, 0.72, 0.58);
    else if (abs(q.x) < 1.9 && q.y < -1.1) c = n2 * 0.9;
    return vec4(c, 0.35);
}

// The glass lift. p from the foot of its shaft.
vec4 lift(vec2 p, float fp) {
    float ax = abs(p.x);
    vec3 brass = vec3(1.0, 0.78, 0.36) * (0.45 + 0.6 * g_amb);
    // it waits at each floor, then glides to the other
    float cy = 0.12 + 3.98 * smoothstep(0.22, 0.78, abs(fract(u_time / 27.0) - 0.5) * 2.0);
    float y = p.y - cy;
    if (ax < 0.80 && y > 0.0 && y < 2.45) {
        if (y < 0.22 || y > 2.23) {
            // bulbs round the top and bottom of the car
            float b = mix(0.6, step(0.4, fract(p.x * 4.0 + u_time * 1.1)), vis(0.12, fp));
            return vec4(mix(brass, vec3(1.0, 0.94, 0.70), b), 0.85 * b);
        }
        vec3 c = vec3(0.62, 0.92, 0.96) * (0.62 + 0.25 * y / 2.4);
        c = mix(c, brass, max(cover(0.03, ax, fp), cover(0.04, abs(ax - 0.78), fp)));
        return vec4(c, 0.40);
    }
    if (abs(ax - 0.90) < 0.085 && p.y < 7.4) {
        // the two rails it runs on, a line of bulbs climbing each
        float b = cover(0.045, abs(ax - 0.90), fp) * mix(0.55, step(0.5, fract(p.y * 1.6 - u_time * 0.9)), vis(0.30, fp));
        return vec4(mix(brass, vec3(1.0, 0.94, 0.70), b), 0.9 * b);
    }
    return vec4(-1.0);
}

// Thin and see-through things are laid over the picture rather than hit: over = colour and coverage of
// those in front of the floor, og = (their glow, coverage of those seen mirrored in it).
void addOver(inout vec4 over, inout vec2 og, vec3 c, float glow, float a, float t, float tg, float fres) {
    a *= smoothstep(FAR, FAR - 14.0, t);
    float w = a * (1.0 - over.a);
    if (t > tg) { w *= (1.0 - og.y) * fres; og.y += a * (1.0 - og.y); }
    else over.a += w;
    over.rgb += w * fog(c, t, glow);
    og.x += w * glow;
}

// Height of the ray at t. A ray that meets the floor at tg carries on as its mirror image,
// climbing at ry2, so one pass down the mall finds both what is seen and what is reflected.
#define YAT(t) ((t) < tg ? ro.y + sy * (t) : ry2 * (t) - ro.y)
// The climbing part of the ray: its slope, and the height it seems to start from.
#define UPS max(sy < -0.003 ? ry2 : sy, 1e-4)
#define YB (sy < -0.003 ? -ro.y : ro.y)
#define ZOFF (cu - k0 * L)
#define K0 (lapn * NC + k0)
#define WASH (0.55 + 0.45 * cos(u_time * 0.21 + vec3(0.0, 2.1, 4.2)))
#define SKYLOW mix(vec3(1.00, 0.66, 0.36), vec3(1.00, 0.42, 0.52), g_mood)
#define SKYHIGH mix(vec3(0.46, 0.66, 0.86), vec3(0.24, 0.20, 0.58), g_mood)

vec4 scene(vec2 uv) {
    // ---- where we are in the lap
    float lapf = u_time * (SPEED / LAP), lapn = floor(lapf), cu = (lapf - lapn) * LAP;
    float k0 = floor(cu / L);
    vec2 ln = lane(cu);
    vec2 ro = vec2(ln.x + 0.14 * sin(u_time * 0.11), EYE + 0.012 * sin(u_time * 1.9));
    float sx = ((uv.x - 0.5) * u_aspect + 0.02 * sin(u_time * 0.09)) / FOC - 0.10 * ln.x;
    float sy = (HORIZON - uv.y + 0.008 * sin(u_time * 0.17)) / FOC;

    // ---- the hour: gold through the roof, then pink dusk, and back
    g_mood = 0.5 + 0.5 * sin(u_time * 0.017);
    g_amb = mix(vec3(1.00, 0.88, 0.74) * 0.56, vec3(0.66, 0.52, 0.88) * 0.46, g_mood);
    {
        // the end of the mall: a glow, and in it the sun with slats sliding through its lower half
        g_haze = mix(vec3(1.00, 0.80, 0.66), vec3(0.94, 0.56, 0.80), g_mood) * (0.80 - 0.25 * clamp(abs(sy) * 3.0, 0.0, 1.0));
        vec2 q = vec2(sx, abs(sy) - 0.055);
        float r = length(q);
        g_haze += vec3(1.0, 0.45, 0.25) * 0.25 * exp(-max(r - 0.07, 0.0) * 14.0);
        if (r < 0.07) {
            float v = q.y / 0.07;
            if (fract(v * 2.5 + u_time * 0.07) > clamp(0.36 - v * 0.6, 0.0, 0.75)) g_haze = mix(vec3(1.0, 0.24, 0.50), vec3(1.0, 0.86, 0.44), smoothstep(-0.7, 0.8, v));
        }
    }

    // ---- the floor: where the ray meets it, it carries on as a reflection
    float tg = 1e9, ry2 = 0.0, fres = 0.0;
    if (sy < -0.003) {
        tg = -ro.y / sy;
        // each tile is a hair out of true, so the mirror breaks at the joints
        float fm = max(PS * tg, min(PS * tg * tg / ro.y, 50.0));
        ry2 = -sy * (1.0 + (h2(floor(vec2(ro.x + sx * tg, cu + tg) / 0.5) + vec2(0.0, lapn * 384.0)) - 0.5) * 0.07 * vis(0.5, fm));
        float cv = 1.0 - 1.0 / sqrt(1.0 + (sx * sx + 1.0) / (sy * sy));
        fres = (0.26 + 0.50 * cv * cv * cv) * (1.0 - 0.55 * court(cu + tg));       // the court's tiles are duller
    }

    // ---- the building: which of its surfaces this ray ends on. It is the same section all the way along.
    float s = sx < 0.0 ? -1.0 : 1.0, A = max(abs(sx), 1e-4);
    float what = 0.0;       // 0 a shop front, 1 under the gallery, 2 the gallery's edge, 3 the upper ceiling, 4 the vault,
    float dist;             // 9 once something other than the building is the nearest
    {
        float up = UPS, yb = YB, X0 = s * ro.x;
        float tGl = (GX - X0) / A, tW = (WG - X0) / A;
        float yG = YAT(tGl), yW = YAT(tW);
        dist = tW;
        if (yG < H1) { if (yW >= H1) { what = 1.0; dist = (H1 - yb) / up; } }
        else if (yG < F2) { what = 2.0; dist = tGl; }
        else {
            float tC = (H2 - yb) / up;
            float XC = X0 + A * tC;
            if (XC <= WG) {
                what = 3.0; dist = tC;
                if (XC <= VX) {
                    float a = max(sx * sx + up * up, 1e-6), b = ro.x * sx + (yb - H2) * up, c = ro.x * ro.x + (yb - H2) * (yb - H2) - VX * VX;
                    what = 4.0; dist = (-b + sqrt(max(b * b - a * c, 0.0))) / a;
                }
            }
        }
        dist = clamp(dist, 0.0, 1e5);
    }
    vec4 col = vec4(0.0);
    vec4 over = vec4(0.0);
    vec2 og = vec2(0.0);

    // ---- the centre court: a round pool with a fountain of two bowls, lit from under the water
    if (ahead(FZ, cu) < FAR) {
        float zf = ahead(FZ, cu);
        vec3 wash = WASH;
        float a = sx * sx + 1.0, b = ro.x * sx - zf, c = ro.x * ro.x + zf * zf - 6.25;
        float disc = b * b - a * c;
        if (disc > 0.0) {
            // the wall of the pool, in small teal tiles with a brass edge
            float t = (-b - sqrt(disc)) / a, y = YAT(t);
            if (t > 0.2 && t < dist && y > 0.0 && y < 0.5) {
                float m = mix(0.5, h2(floor(vec2((ro.x + sx * t) * 6.0, y * 8.0))), vis(0.15, PS * t));
                col = vec4(y > 0.43 ? vec3(1.0, 0.78, 0.36) * (g_amb + 0.25) : vec3(0.10, 0.80, 0.82) * (0.75 + 0.45 * m) * (g_amb * 1.2 + wash * 0.30), 0.0);
                dist = t; what = 9.0;
            }
            // the water: rings running out from the middle, foam where the sheets come down, coins on the bottom
            float tp = (0.5 - ro.y) / min(sy, -0.003);
            vec2 q = vec2(ro.x + sx * tp, tp - zf);
            float r2 = dot(q, q);
            if (sy < -0.003 && tp < dist && r2 < 6.25) {
                float rr = sqrt(r2), fp = max(PS * tp, min(PS * tp * tp, 9.0));
                float ring = sin(rr * 9.0 - u_time * 3.0) * vis(0.35, fp);
                vec3 w = mix(vec3(0.05, 0.40, 0.52), vec3(0.34, 0.86, 0.92), 0.5 + 0.5 * ring) * (g_amb * 0.9 + 0.25);
                float lamp = exp(-(rr - 1.85) * (rr - 1.85) * 5.0);
                w += wash * 0.55 * lamp;
                float coin = step(0.93, h2(floor(q / 0.13) + 3.0)) * vis(0.07, fp);
                w = mix(w, mix(vec3(0.95, 0.60, 0.30), vec3(0.95, 0.95, 0.90), step(0.5, h2(floor(q / 0.13) + 9.0))), coin * 0.85);
                float foam = clamp(exp(-(rr - 1.25) * (rr - 1.25) * 9.0) * (0.55 + 0.6 * vnoise(q * 6.0 + u_time * 1.7)), 0.0, 1.0);
                w = mix(w, vec3(1.0), foam);
                col = vec4(rr > 2.2 ? vec3(0.90, 0.64, 0.72) * (g_amb + 0.2) : w, rr > 2.2 ? 0.0 : 0.20 * lamp + 0.30 * foam);
                dist = tp; what = 9.0;
            }
        }
        if (zf > 0.3 && zf < dist) {
            vec2 p = vec2(ro.x + sx * zf, YAT(zf));
            float ax = abs(p.x), hw = 0.0, wet = 0.0;
            float top = 3.30 + 0.12 * sin(u_time * 2.3);
            if (p.y < 2.75) hw = 0.20;
            if (p.y > 0.92 && p.y < 1.25) hw = 1.25 * sqrt(clamp((p.y - 0.90) / 0.35, 0.0, 1.0));
            if (p.y > 1.84 && p.y < 2.08) hw = 0.72 * sqrt(clamp((p.y - 1.82) / 0.26, 0.0, 1.0));
            if (p.y > 0.4 && p.y <= 0.92 && ax < 1.25) { hw = 1.25; wet = 1.0; }
            if (p.y >= 1.25 && p.y <= 1.84 && ax < 0.72) { hw = 0.72; wet = 1.0; }
            if (p.y >= 2.75 && p.y < top) { hw = 0.07 + 0.30 * smoothstep(top - 0.55, top, p.y); wet = 1.0; }
            if (p.y > 0.0 && ax < hw) {
                float fall = mix(0.5, vnoise(vec2(p.x * 7.0, p.y * 2.2 + u_time * 3.4)), vis(0.20, PS * zf));
                vec3 stone = vec3(0.95, 0.88, 0.82) * (g_amb * 0.85 + wash * 0.45) * (1.0 - 0.45 * ax * ax / max(hw * hw, 1e-3));
                col = wet > 0.5 ? vec4(mix(vec3(0.50, 0.82, 0.94), vec3(1.0), smoothstep(0.30, 0.75, fall)) * (0.72 + 0.30 * wash), 0.35) : vec4(stone, 0.0);
                dist = zf; what = 9.0;
            }
        }
    }

    // ---- the escalators, side by side, and the bridge they climb to
    if (ahead(EZ, cu) < FAR - 2.0) {
        float ze = ahead(EZ, cu), z1 = ze + 1.0, zb = ze + 8.1;
        // the treads
        float td = (ro.y + ESL * z1) / max(ESL - sy, 1e-3), sl = sy;
        if (sy < -0.003 && td > tg) { td = (ESL * z1 - ro.y) / max(ESL - ry2, 1e-3); sl = ry2; }
        float x = ro.x + sx * td, u = td - z1;
        if (sl < ESL - 2e-3 && td > 0.3 && td < dist && u > 0.0 && u < 7.1 && abs(x) < 1.32) {
            float ax = abs(x), fz = PS * td * 3.0;
            float st = mix(0.5, step(0.5, fract(u / 0.40 - (x > 0.0 ? 1.0 : -1.0) * u_time * 1.1)), vis(0.20, fz));
            col = vec4(mix(vec3(0.34, 0.35, 0.46), vec3(0.88, 0.90, 0.98), st) * (g_amb + 0.30), 0.0);
            if (ax < 0.09 || ax > 1.20) col = vec4(vec3(0.16, 0.14, 0.22), 0.0);                                    // the handrails
            else if (ax < 0.16 || ax > 1.12) col = vec4(x > 0.0 ? vec3(0.08, 0.90, 0.84) : vec3(1.0, 0.24, 0.62), 0.9);       // a strip of light under each
            dist = td; what = 9.0;
        }
        // the side towards us: a clad truss with a line of neon, glass above it
        if (abs(ro.x) > 1.40) {
            float tp = ((ro.x < 0.0 ? -1.35 : 1.35) - ro.x) / (s * A), y = YAT(tp);
            float yi = clamp((tp - z1) * ESL, 0.0, F2);
            if (tp > 0.2 && tp < dist && tp > ze && tp < zb && y > 0.0) {
                float fp = PS * tp * 2.0;
                if (y < yi + 0.12 && y > yi - 0.95) {
                    col = vec4(vec3(0.84, 0.76, 0.88) * (g_amb + 0.12) * (0.80 + 0.20 * smoothstep(-0.95, 0.0, y - yi)), 0.0);
                    if (abs(y - yi + 0.30) < 0.06) col = vec4(1.0, 0.24, 0.62, 0.9);
                    dist = tp; what = 9.0;
                } else if (y >= yi + 0.12 && y < yi + 1.0) {
                    // the balustrade: smoked glass under a black handrail
                    col = vec4(y > yi + 0.92 ? vec3(0.16, 0.14, 0.22) : vec3(0.50, 0.84, 0.92) * (g_amb + 0.30) * (0.75 + 0.35 * (y - yi)), 0.0);
                    dist = tp; what = 9.0;
                }
            }
        }
        // the bridge across the mall at the top: its edge, and its underside as we pass beneath
        if (zb > 0.3 && zb < dist) {
            float xb = ro.x + sx * zb, y = YAT(zb);
            if (abs(xb) < GX && abs(xb) > 1.32) {
                if (y > H1 && y < F2) {
                    col = abs(y - 3.80) < 0.07 ? vec4(0.08, 0.90, 0.84, 0.9) : vec4(mix(vec3(0.86, 0.66, 0.80), vec3(0.98, 0.88, 0.78), step(3.80, y)) * (g_amb + 0.12), 0.0);
                    dist = zb; what = 9.0;
                } else if (y >= F2 && y < RAIL && (y > RAIL - 0.09 || fract(xb / 1.6) < 0.06)) {
                    col = vec4(vec3(1.0, 0.78, 0.36) * (0.6 + 0.6 * g_amb), 0.3);        // its brass rail and posts
                    dist = zb; what = 9.0;
                }
            }
        }
        float tS = (H1 - YB) / UPS;
        if (tS > zb && tS < zb + 3.0 && tS < dist && abs(ro.x + sx * tS) < GX) {
            float lampv = mix(0.3, step(abs(fract((ro.x + sx * tS) / 1.5) - 0.5), 0.22) * step(abs(tS - zb - 1.5), 0.5), vis(0.5, PS * tS * tS * 0.5));
            col = vec4(mix(vec3(0.80, 0.70, 0.74) * (g_amb * 0.8 + 0.1), vec3(1.0, 0.95, 0.80), lampv), 0.8 * lampv);
            dist = tS; what = 9.0;
        }
    }

    // ---- a kiosk: pretzels, cookies, photographs in an hour, or the directory
    {
        float zk1 = ahead(K1, cu), zk2 = ahead(K2, cu);
        float zk = zk1 < FAR ? zk1 : zk2, kv = h1(lapn * 2.0 + (zk1 < FAR ? 0.0 : 1.0) + 5.0);
        if (zk < FAR) {
            float t = zk, front = 1.0;
            vec2 p = vec2(ro.x + sx * t, YAT(t));
            if (t < 0.3 || abs(p.x) >= 1.3) {
                // the side towards us
                t = ((ro.x < 0.0 ? -1.3 : 1.3) - ro.x) / (s * A);
                p = vec2((t - zk - 1.0) * 1.3, YAT(t));
                front = 0.0;
            }
            if (t > 0.2 && t < dist && abs(p.x) < 1.3 && p.y > 0.0 && p.y < 2.8) {
                col = kiosk(p, kv < 0.28 ? 19.0 : kv < 0.52 ? 20.0 : kv < 0.76 ? 28.0 : 29.0, front, PS * t * (2.0 - front));
                dist = t; what = 9.0;
            }
        }
    }

    // ---- the sign of the food court, hung across the open middle at its start and again half way along
    for (int i = 0; i < 2; i++) {
        float zc = ahead(CZ + 16.0 * float(i), cu);
        vec2 p = vec2(ro.x + sx * zc, YAT(zc));
        if (zc > 0.3 && zc < dist && abs(p.x) < 3.3 && p.y > 4.35 && p.y < 7.35) {
            float fp = PS * zc;
            float t1 = word(24.0, vec2((p.x + 2.50) / 5.00, (7.10 - p.y) / 1.28), 0.22, fp);
            float t2 = word(25.0, vec2((p.x + 2.95) / 5.90, (5.82 - p.y) / 1.28), 0.22, fp);
            float e = min(3.3 - abs(p.x), min(p.y - 4.35, 7.35 - p.y));
            float hum = 0.93 + 0.07 * sin(u_time * 13.0);
            vec3 c = vec3(0.17, 0.06, 0.26);
            c = mix(c, vec3(1.0, 0.36, 0.70) * hum, t1);
            c = mix(c, vec3(1.0, 0.92, 0.40), t2);
            float tube = step(abs(e - 0.13), 0.05);
            c = mix(c, vec3(0.08, 0.92, 0.86), tube);
            col = vec4(c, max(max(t1, t2), tube) * 0.95);
            dist = zc; what = 9.0;
        }
    }

    // ---- the glass lift, in the court beyond the fountain
    {
        float zl = ahead(LZ, cu);
        vec2 p = vec2(ro.x + sx * zl + 3.5, YAT(zl));
        if (zl > 0.3 && zl < dist && abs(p.x) < 1.0 && p.y > 0.0) {
            vec4 c = lift(p, PS * zl);
            if (c.r >= 0.0) { col = c; dist = zl; what = 9.0; }
        }
    }

    // ---- people. 0-9 stroll: one stream comes towards us on the left, another walks away on the right; 10-13 are up on
    //      the gallery, 14-17 ride the escalators, 18-29 sit at the tables of the food court or on the benches,
    //      30 and 31 are in the glass lift, 32-39 serve behind the food counters
    float shade = 1.0;
    for (int i = 0; i < 40; i++) {
        float fi = float(i), st = mod(fi, 2.0), sg = st * 2.0 - 1.0, hf = floor(fi * 0.5);
        float n, zr, px, base = 0.0, alpha = 1.0, pic = 0.0, om = 0.0, off = 0.0, flip = 0.0, lim = dist, put = 0.0;
        // pic: 0 walking, 1 standing towards us, 2 standing away, 3 standing side on, 4 on a bench, 5 at a table
        if (fi < 13.5) {
            float gal = step(9.5, fi), j = hf - 5.0 * gal, sp = mix(PSP, 17.0, gal), pace = st > 0.5 ? 0.50 : 0.75;
            float q = u_time * ((SPEED - (st > 0.5 ? 0.50 : -0.75)) / sp);
            n = floor(q) + j;
            float zb = (j - fract(q)) * sp;      // where their slot is; they stand somewhere in it
            zr = zb + 0.6 * sp * h1(n * 1.3 + sg + gal * 9.0);
            if (zr < 0.9 || zr > dist) continue;
            float hh = h1(n * 4.7 + sg + gal * 3.0);
            if (h1(n * 2.1 + sg * 5.0) < 0.22 - 0.22 * gal) continue;
            if (gal < 0.5) {
                // they keep clear of whatever stands in the middle, and of us
                vec2 l2 = lane(cu + zr);
                px = mix(mix(1.35 + 1.7 * hh, 3.1 + 1.1 * hh, clamp(l2.y, 0.0, 1.0)), 0.55 + 0.55 * hh, court(cu + zr));
                px += max(1.7 - (px - sg * ro.x), 0.0) * smoothstep(10.0, 3.0, abs(zr));
                alpha = smoothstep(4.0 * PSP, 3.2 * PSP, zb) * smoothstep(1.0, 1.7, zr);
            } else {
                px = 4.95 + 0.40 * hh; base = F2;
                alpha = smoothstep(17.0, 11.0, zb);
            }
            px *= sg;
            n += sg * 50.0 + gal * 200.0;
            om = pace * 5.93;         // the stride fits the pace, so that feet do not slide
        } else if (fi < 17.5) {
            // up on the right, down on the left
            float j = hf - 7.0, ze = ahead(EZ, cu), ph = u_time * 0.065 + j * 0.5 + 0.23 * st, f = fract(ph);
            n = floor(ph) * 2.0 + j + st * 7.0 + 400.0;
            zr = ze + 1.0 + 7.1 * (st > 0.5 ? f : 1.0 - f);
            base = clamp((zr - ze - 1.0) * ESL, 0.0, F2);
            px = sg * 0.64;
            alpha = smoothstep(0.0, 0.06, f) * smoothstep(1.0, 0.94, f) * step(ze, FAR - 2.0);
            pic = 1.0 + st;
        } else if (fi < 29.5) {
            // the seat nearest to this ray in the next row of tables, or the bench there
            float un = hf - 9.0, z0 = un * L - ZOFF, K = K0 + un, kc = mod(k0 + un, NC), food = step(11.5, kc) * step(kc, 15.5);
            if (food < 0.5 && st < 0.5) continue;
            zr = z0 + mix(4.0, 2.0 + 4.0 * st, food);
            if (zr < 0.6 || zr > dist) continue;
            float x = ro.x + sx * zr, ax = abs(x), sdx = step(0.0, x), sgn = sdx * 2.0 - 1.0;
            if (food > 0.5) {
                float tx = ax < 3.05 ? 2.30 : 3.85, rs = step(0.0, ax - tx), id = K * 8.0 + st * 4.0 + sdx * 2.0 + step(3.05, ax);
                if (ax < 1.2 || h1(id * 3.7 + rs * 1.9 + 2.0) < 0.34) continue;
                px = sgn * (tx + (rs * 2.0 - 1.0) * 0.66);
                off = sgn * (rs * 2.0 - 1.0);        // which way the table is
                n = id * 2.0 + rs + 600.0; pic = 5.0; put = zr + 0.01;       // the table is laid over them
            } else {
                float id = K * 2.0 + sdx, kind = h1(id + 77.0), r = h1(id * 3.1 + 4.0);
                float busy = step(0.5, sgn * lane(cu + zr).x) + step(abs(kc - 2.0), 0.5) * (1.0 - sdx) + step(abs(kc - 6.5), 1.0);
                if (busy > 0.5 || kind < 0.68 || kind > 0.84 || r < 0.30) continue;
                px = sgn * (3.45 + (r - 0.65) * 1.2); zr -= 0.10;
                n = id + 900.0; pic = 4.0;
            }
            alpha = smoothstep(46.0, 38.0, zr);
        } else if (fi < 31.5) {
            zr = ahead(LZ, cu) - 0.02; px = -3.5 + sg * 0.32;
            base = 0.32 + 3.98 * smoothstep(0.22, 0.78, abs(fract(u_time / 27.0) - 0.5) * 2.0);
            n = floor(u_time / 27.0) * 2.0 + st + 1200.0; pic = 1.0;
        } else {
            // seen over the counter only
            float un = floor((94.0 - cu) / L) + hf - 15.0;
            float z0 = un * L - ZOFF, K = K0 + un, kc = mod(k0 + un, NC), yW = YAT((WG - sg * ro.x) / max(sg * sx, 1e-4));
            if (what > 0.5 || sg * sx < 0.0 || kc < 11.5 || kc > 15.5 || yW < 1.05 || yW > 2.70) continue;
            zr = z0 + 2.4 + 3.2 * h1(K * 3.3 + st); px = sg * 7.75; n = K * 2.0 + st + 1500.0; pic = 3.0;
            lim = zr + 2.0; put = dist;
        }
        if (zr < 0.5 || zr > lim || alpha <= 0.0) continue;
        if (put <= 0.0) put = zr;
        float away = px - ro.x, r1 = h1(n * 3.3 + 6.0), sc = h1(n * 5.1 + 8.0) < 0.10 && pic < 2.5 ? 0.72 : 0.92 + 0.13 * h1(n * 7.7 + 2.0);      // one in ten a child
        vec2 p = vec2(ro.x + sx * zr - px, YAT(zr) - base) / sc;
        // a foot out in front is seen a little below where they stand, on the floor nearer to us
        float yf = (ro.y + sy * zr) / sc;
        if (base < 0.01 && yf < 0.0 && yf > -0.14) { p.y = yf; put = min(put, tg * 0.999); }
        if (abs(p.x) > 1.0 || p.y > 1.86 || p.y < -0.14) continue;
        // they turn their side to us as they come near; the picture is mirrored for those on our left
        float cs = zr / sqrt(zr * zr + away * away), who = floor(r1 * 6.0), cell;
        if (pic < 0.5) cell = who * 60.0 + (st > 0.5 ? 40.0 : cs < 0.925 ? 20.0 : 0.0) + floor(fract(u_time * om / (sc * TAU) + n * 0.37) * 20.0);
        else cell = 359.0 + who * 5.0 + pic;
        if (pic > 4.5) p.x = -p.x * off - 0.22;
        else p.x *= cs * (away < 0.0 ? -1.0 : 1.0) * (pic > 2.5 && pic < 3.5 ? -1.0 : 1.0);
        vec3 c = figure(p, cell, n, PS * zr / sc);
        if (c.x >= 0.0) {
            if (alpha > 0.99) { col = vec4(c, 0.0); dist = put; what = 9.0; shade = 1.0; }
            else addOver(over, og, c, 0.0, alpha, put, tg, fres);
        } else if (c.x < -1.5) shade = min(shade, 1.0 - 0.45 * alpha);
    }

    // ---- the jets of the fountain
    if (ahead(FZ, cu) > 0.3 && ahead(FZ, cu) < dist) {
        float zf = ahead(FZ, cu);
        vec3 wash = WASH;
        vec2 p = vec2(abs(ro.x + sx * zf), YAT(zf));
        float fp = PS * zf;
        // arcs of water from the rim into the lower bowl, broken into beads
        float e1 = (p.x - 1.72) / 0.58, e2 = (p.x - 1.00) / 0.40;
        float a = cover(0.05, abs(p.y - 0.5 - 1.55 * (1.0 - e1 * e1)), fp) * step(abs(e1), 1.0);
        a = max(a, cover(0.045, abs(p.y - 0.5 - 1.25 * (1.0 - e2 * e2)), fp) * step(abs(e2), 1.0) * step(1.25, p.y));
        a *= mix(0.75, 0.55 + 0.45 * step(0.35, fract(p.x * 3.0 + p.y * 2.0 - u_time * 2.5)), vis(0.15, fp));
        if (a > 0.0) addOver(over, og, vec3(0.90, 0.97, 1.0) * (0.75 + 0.3 * wash), 0.35, a, zf, tg, fres);
    }

    // ---- unit by unit: columns under the gallery, tables in the food court, hanging signs, palms and benches
    for (int i = 0; i < 2 * CELLS; i++) {
        float j = mod(float(i), 2.0), fi = floor(float(i) * 0.5);       // each unit in two halves
        float z0 = fi * L - ZOFF;
        if (z0 + 4.0 * j > dist) break;
        float K = K0 + fi, kc = mod(k0 + fi, NC);
        float food = step(11.5, kc) * step(kc, 15.5);
        // a round column at the corner of each unit, cream with brass collars
        if (j < 0.5 && z0 > 0.3) {
            float x = ro.x + sx * z0;
            vec2 p = vec2(abs(x) - GX, YAT(z0));
            if (abs(p.x) < 0.30 && p.y > 0.0 && p.y < H1) {
                float nx = p.x / 0.27, fp = PS * z0;
                vec3 c = vec3(0.97, 0.90, 0.84) * (g_amb * (1.45 - 0.75 * nx * nx) + 0.16);
                if (p.y < 0.18 || p.y > H1 - 0.22 || abs(p.y - 1.1) < 0.04) c = vec3(1.0, 0.78, 0.36) * (0.50 + 0.6 * g_amb) * (1.1 - 0.5 * nx * nx);
                addOver(over, og, c, 0.0, cover(0.27, abs(p.x), fp), z0, tg, fres);
            }
        }
        {
            // the food court: rows of tables either side of the way through
            float zt = z0 + 2.0 + 4.0 * j;
            if (j > 0.5) {
                // before the second row: a sign hung out from the shop, and whatever stands by the edge of the middle
                float zs = z0 + 3.0, zm = z0 + 4.0;
                if (zs > 0.3 && zs < dist && food < 0.5) {
                    float x = ro.x + sx * zs, sdx = step(0.0, x);
                    float kind = kindOf(K, kc, sdx, 0.0);
                    vec2 m = vec2(abs(x) - 4.80, 3.40 - YAT(zs));
                    if (kind < 15.5 && h1(K * 3.0 + sdx + 300.0) > 0.42 && m.x > 0.0 && m.x < 2.1 && m.y > 0.0 && m.y < 0.72) {
                        if (sdx < 0.5) m.x = 2.1 - m.x;
                        float fp = PS * zs;
                        float txt = word(kind, (m - vec2(0.12, 0.12)) / vec2(1.86, 0.48), 0.11, fp);
                        vec3 nc = shopNeon(kind);
                        vec4 c = vec4(mix(vec3(0.10, 0.05, 0.16), mix(nc, vec3(1.0), 0.4), txt), txt);
                        if (min(min(m.x, 2.1 - m.x), min(m.y, 0.72 - m.y)) < 0.06) c = vec4(neon(kind * 0.37 + 0.38), 0.9);
                        addOver(over, og, c.rgb, c.a, 1.0, zs, tg, fres);
                    }
                }
                if (zm > 0.3 && zm < dist && food < 0.5) {
                    float x = ro.x + sx * zm, sdx = step(0.0, x);
                    vec2 p = vec2(abs(x) - 3.45, YAT(zm));
                    float kind = h1(K * 2.0 + sdx + 77.0);
                    // nothing where we, the lift or the escalators need the room
                    float busy = step(0.5, (sdx * 2.0 - 1.0) * lane(cu + zm).x) + step(abs(kc - 2.0), 0.5) * (1.0 - sdx) + step(abs(kc - 6.5), 1.0);
                    if (busy < 0.5 && abs(p.x) < 2.1 && p.y < 8.0) {
                        float g;
                        vec4 c = item(kind, p, K * 2.0 + sdx, PS * zm, g);
                        if (c.a > 0.0) addOver(over, og, c.rgb, g, c.a, zm, tg, fres);
                    }
                }
            }
            if (food > 0.5 && zt > 0.3 && zt < dist) {
                float x = ro.x + sx * zt, ax = abs(x);
                float tx = ax < 3.05 ? 2.30 : 3.85;
                vec2 p = vec2(ax - tx, YAT(zt));
                if (abs(p.x) < 0.95 && ax > 1.2 && p.y < 1.5 && p.y > 0.0) {
                    vec4 c = tableset(p, K * 8.0 + j * 4.0 + step(0.0, x) * 2.0 + step(3.05, ax), step(abs(dist - zt - 0.01), 0.002));
                    if (c.a > 0.0) addOver(over, og, c.rgb, 0.0, c.a, zt, tg, fres);
                }
            }
        }
    }

    // ---- the gallery's rail: glass panels between posts, a brass handrail
    float sd = step(0.0, sx), tGl = (GX - s * ro.x) / A, tW = (WG - s * ro.x) / A;
    float yG = YAT(tGl), yW = YAT(tW);
    if (yG >= F2 && yG < RAIL && tGl < dist) {
        float fu = PS * tGl / A;
        float rail = step(RAIL - 0.09, yG);
        float post = cover(0.05, abs(fract((cu + tGl) / 2.0) - 0.5) * 2.0, fu) * vis(0.3, fu);
        addOver(over, og, mix(vec3(0.72, 0.95, 1.0) * (g_amb + 0.25), vec3(1.0, 0.78, 0.36) * (0.6 + 0.6 * g_amb), max(rail, post)), 0.3 * rail, max(max(rail, post), 0.20), tGl, tg, fres);
    }

    // ---- the building itself, if nothing stood in front of it
    if (what < 8.5) {
        float zc = cu + dist, x = ro.x + sx * dist, X = abs(x);
        float fz = min(PS * dist * dist / 3.0, 50.0), fx = PS * dist;
        float kk = floor((ZOFF + dist) / L);
        float K = K0 + kk, kc = mod(k0 + kk, NC), zl = ZOFF + dist - kk * L;
        if (what < 0.5) {
            float lv = step(F2, yW);
            col = facade(K, kc, sd, lv, zl, clamp(yW - F2 * lv, 0.0, 3.5), vec3(1.0, tW < tg ? sy : ry2, A), PS * tW / A, PS * tW);
        } else if (what < 1.5) {
            // under the gallery: a cream ceiling with light fittings let into it, lit by the shop below
            vec3 nc = shopNeon(kindOf(K, kc, sd, 0.0));
            float lampv = mix(0.26, step(abs(X - 5.75), 0.40) * step(fract(zc * 0.375), 0.5), vis(0.9, max(fz, fx)));
            col = vec4(mix(vec3(0.92, 0.84, 0.80) * (g_amb * 0.72 + nc * 0.20 * smoothstep(GX, WG, X)), vec3(1.0, 0.96, 0.84), lampv), 0.75 * lampv);
        } else if (what < 2.5) {
            // the edge of the gallery: mauve below, cream above, a tube of neon between them
            float v = yG - H1;
            col = vec4(mix(vec3(0.84, 0.62, 0.78), vec3(0.99, 0.90, 0.80), step(0.33, v)) * (g_amb + 0.14), 0.0);
            if (abs(v - 0.33) < 0.065) col = vec4(sd > 0.5 ? vec3(0.08, 0.90, 0.84) : vec3(1.0, 0.24, 0.62), 0.95);
            // zigzags along the lower band, as was the fashion
            else if (v < 0.27) col.rgb = mix(col.rgb, vec3(0.10, 0.62, 0.66) * (g_amb + 0.2), 0.8 * vis(0.4, PS * tGl / A) * step(abs(fract(zc / 0.8) - 0.5) * 0.54, v - 0.02));
        } else if (what < 3.5) {
            // the upper ceiling, with a cove of neon where the vault springs
            float lampv = mix(0.22, step(abs(X - 5.6), 0.35) * step(fract(zc * 0.375 + 0.25), 0.45), vis(0.9, max(fz * 0.5, fx)));
            col = vec4(mix(vec3(0.90, 0.82, 0.84) * (g_amb * 0.80 + SKYLOW * 0.10), vec3(1.0, 0.96, 0.86), lampv), 0.7 * lampv);
            if (X < VX + 0.26) col = vec4(sd > 0.5 ? vec3(1.0, 0.24, 0.62) : vec3(0.08, 0.90, 0.84), 0.95);
        } else {
            // the vault: steel ribs and glazing bars, dark against the evening sky
            float a = clamp(x / VX, -1.0, 1.0);
            vec3 c = mix(SKYHIGH, SKYLOW, a * a * 0.85) * 0.95;
            float cl = vnoise(vec2(lapn * 17.0 + zc * (17.0 / LAP) + u_time * 0.02, a * 1.6 + 7.0));      // 17 to the lap, so it joins up
            c = mix(c, SKYLOW * 1.10 + 0.12, 0.70 * smoothstep(0.42, 0.75, cl));
            float fv = min(PS * dist * dist / 7.0, 50.0);
            float bars = max(cover(0.12, abs(fract(zc / 2.0) - 0.5) * 2.0, fv), cover(0.035, min(abs(a), min(abs(abs(a) - 0.50), abs(abs(a) - 0.87))), PS * dist / VX));
            col = vec4(mix(c, vec3(0.30, 0.22, 0.46) * (g_amb + 0.2), bars), 0.14 * (1.0 - bars));
        }
    }
    if (dist < 9e4) col.rgb = fog(col.rgb, dist, col.a);
    else col = vec4(g_haze, 0.0);

    if (dist >= tg) {
        // ---- the floor, lit by what stands around it
        float x = ro.x + sx * tg, zc = cu + tg, apx = abs(x), sdx = step(0.0, x);
        float fx = PS * tg, fz = min(PS * tg * tg / ro.y, 50.0), fm = max(fx, fz);
        float kk = floor((ZOFF + tg) / L);
        float K = K0 + kk, kc = mod(k0 + kk, NC), zl = ZOFF + tg - kk * L;
        // quarry tiles in two shades of terracotta; a cream band at every column, a teal lozenge in every bay
        vec3 alb = mix(vec3(0.50, 0.27, 0.20), vec3(0.64, 0.38, 0.28), mix(0.5, h2(floor(vec2(x, zc) / 0.5) + vec2(0.0, lapn * 384.0)), vis(0.5, fm)));
        float fcw = court(zc);
        // in the food court, a chequerboard of cream and teal
        alb = mix(alb, mix(vec3(0.08, 0.62, 0.64), vec3(0.98, 0.93, 0.86), mix(0.5, step(0.5, fract(floor(x / 1.0) * 0.5 + floor(zc / 1.0) * 0.5 + 0.25)), vis(1.0, fm))), fcw);
        float loz = apx / 1.3 + abs(zl - 0.5 * L) / 2.6;
        alb = mix(alb, mix(vec3(0.98, 0.92, 0.84), vec3(0.10, 0.58, 0.62), step(loz, 0.62)), step(loz, 1.0) * (1.0 - fcw) * vis(1.0, fz));
        alb = mix(alb, vec3(0.98, 0.92, 0.84), max(cover(0.22, min(zl, L - zl), fz), cover(0.16, abs(apx - GX), fx)) * (1.0 - fcw));
        // daylight down the middle, crossed by the shadows of the ribs; lamps under the gallery; the glow of each shop
        float day = smoothstep(VX + 1.6, VX - 1.4, apx) * (1.0 - 0.75 * g_mood);
        vec3 light = g_amb * (0.62 + 0.20 * smoothstep(WG, GX, apx)) + SKYLOW * 0.60 * day * mix(0.8, 0.62 + 0.38 * step(0.22, fract(zc / 2.0 + 0.3 * x)), vis(1.0, fm));
        float gq = (ZOFF + tg) / L - 0.5, gk = floor(gq);
        vec3 glowA = shopNeon(kindOf(K0 + gk, mod(k0 + gk, NC), sdx, 0.0)), glowB = shopNeon(kindOf(K0 + gk + 1.0, mod(k0 + gk + 1.0, NC), sdx, 0.0));
        light += mix(mix(glowA, glowB, smoothstep(0.25, 0.75, gq - gk)), vec3(1.0, 0.95, 0.86), 0.45) * 0.75 * exp(-max(WG - apx, 0.0) * 0.42);
        // the fountain's lamps on the tiles round it
        float zf = ahead(FZ, cu);
        light += WASH * 0.50 * exp(-max(length(vec2(x, tg - zf)) - 2.5, 0.0) * 0.7) * step(zf, FAR);
        vec3 c3 = alb * light + col.rgb * fres * (1.0 - og.y) * (0.85 + 0.6 * col.a);
        col = vec4(fog(c3, tg, 0.0), col.a * 0.30 * fres * (1.0 - og.y));
    }
    vec3 fin = over.rgb + (1.0 - over.a) * col.rgb * shade;
    // deepen the shade, so that what is lit stands out in characters
    return vec4(max(fin * (0.30 + 1.45 * dot(fin, vec3(0.30, 0.55, 0.15))), 0.0), clamp(og.x + (1.0 - over.a) * col.a, 0.0, 1.0));
}
