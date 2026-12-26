// drift: snow
// Pass 1: Woodward Avenue, Detroit, on a winter evening. 2x3 samples per character cell.
// Restored stone and terracotta beside new glass, lit shop windows, street trees wrapped in lights,
// the streetcar along the kerb. Along the way: the Fox Theatre with the folded-glass offices next
// door, the Shinola Hotel, the Hudson's block; across the side streets Michigan Central Station,
// Little Caesars Arena and Huntington Place under the People Mover. On the skyline the Fisher
// Building's gold roof, the Renaissance Center and the Hudson's tower.
// The places are not where a map puts them: the walk never ends, so they come round again.
// Everything is intersected analytically, so there is no ray marching.
// rgb = colour, a = how strongly the surface glows (used for the neon bloom).
//
// Distances along the street are kept relative to the plot the camera is in, so the
// picture stays steady however long u_time has been running.
uniform float u_time;
uniform float u_aspect;

#define W 8.4            // half width of the street, to the nearest building line
#define L 10.0           // length of one building plot
#define CELLS 9          // how many plots ahead are drawn
#define FAR 80.0         // everything has faded into the sky by this distance
#define FOC 0.78         // focal length
#define HORIZON 0.60
#define KERB 5.6         // half width of the carriageway
#define LANE 1.9
#define TRACK 4.3        // the streetcar runs in the kerb lane
#define LAMP 6.1         // lamp posts and trees stand at the edge of the pavement
#define PS 0.0040        // width of one sample at unit depth
#define SPEED 1.15
#define GROUND 4.4       // height of the shop floor; the floors above are 3.4 m each
#define LS 1.9           // the big buildings across the side streets are drawn this much smaller, as if further off
#define PSP 6.5          // room along the pavement for each walker
#define AMB vec3(0.38, 0.52, 0.86)      // light from the dusk sky
#define STREET vec3(0.66, 0.53, 0.44)   // the mixed glow of the whole street, strongest low down
#define WARM vec3(1.00, 0.88, 0.70)     // the street lamps and most windows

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

vec3 neon(float r) {
    r = fract(r) * 8.0;
    if (r < 1.0) return vec3(1.00, 0.80, 0.46);  // warm white
    if (r < 2.0) return vec3(0.00, 0.86, 0.80);  // teal
    if (r < 3.0) return vec3(0.22, 0.50, 1.00);  // electric blue
    if (r < 4.0) return vec3(1.00, 0.22, 0.16);  // red
    if (r < 5.0) return vec3(1.00, 0.93, 0.80);  // white
    if (r < 6.0) return vec3(1.00, 0.30, 0.62);  // pink
    if (r < 7.0) return vec3(0.40, 0.92, 1.00);  // ice
    return vec3(1.00, 0.62, 0.16);               // amber
}

// The lettering sheet (see tools/make_detroit_atlas.py). p is 0..1 inside the word, y down.
float ink(vec2 a) { return smoothstep(0.30, 0.62, texture2D(cogl_sampler1, a * vec2(0.5, 1024.0 / 4736.0)).r); }
vec2 lineUV(float i, vec2 p) { return vec2((mod(i, 4.0) + clamp(p.x, 0.0, 1.0)) * 0.25, (floor(i * 0.25) + clamp(p.y, 0.0, 1.0)) * 0.0625); }
vec2 colUV(float i, vec2 p) { return vec2((i + clamp(p.x, 0.0, 1.0)) / 32.0, 0.75 + clamp(p.y, 0.0, 1.0) * 0.25); }

vec3 skyLow() { return mix(vec3(1.00, 0.56, 0.24), vec3(1.00, 0.40, 0.46), 0.5 + 0.5 * sin(u_time * 0.021)); }

vec3 fog(vec3 c, float depth, float glow) {
    float f = 1.0 - exp(-max(depth - 9.0, 0.0) * 0.017);
    return mix(c, skyLow() * 0.46, f * (1.0 - 0.45 * glow));
}

vec4 sky(vec3 rd) {
    vec2 p = rd.xy / rd.z;
    float mood = 0.5 + 0.5 * sin(u_time * 0.021);
    vec3 lo = skyLow();
    vec3 mi = mix(vec3(0.92, 0.30, 0.46), vec3(0.50, 0.34, 0.66), mood);
    vec3 hi = mix(vec3(0.05, 0.40, 0.58), vec3(0.09, 0.22, 0.66), mood);
    vec3 c = mix(lo, mi, smoothstep(0.0, 0.34, p.y));
    c = mix(c, hi, smoothstep(0.24, 0.95, p.y)) * 0.76;
    float glow = 0.0;

    // long thin clouds, lit from below
    float cl = vnoise(vec2(p.x * 2.5 + u_time * 0.006, p.y * 30.0));
    c = mix(c, lo * 0.9, 0.5 * smoothstep(0.58, 0.85, cl) * smoothstep(0.16, 0.34, p.y) * smoothstep(0.95, 0.60, p.y));

    // stars
    float st = h2(floor(p * 158.0) + 7.0);
    if (st > 0.988 && p.y > 0.45) c += vec3(0.75, 0.85, 1.0) * (0.45 + 0.45 * sin(u_time * 2.0 + st * 9000.0));

    // the sun going down behind downtown, with slats sliding through it
    vec2 q = p - vec2(0.03, 0.12);
    float r = length(q);
    c += vec3(1.0, 0.40, 0.20) * 0.40 * exp(-max(r - 0.27, 0.0) * 6.0);
    if (r < 0.27) {
        float v = q.y / 0.27;
        float slat = fract(v * 5.0 + u_time * 0.10);
        float cut = clamp(0.32 - v * 0.55, 0.0, 0.72);
        if (slat > cut) {
            c = mix(vec3(1.0, 0.16, 0.40), vec3(1.0, 0.56, 0.22), smoothstep(-0.5, 0.80, v));
            glow = 0.35;
        }
    }

    // the rest of the city: distant blocks, a few lit floors
    float bx = p.x * 8.0 + 40.0;
    float bi = floor(bx), bf = fract(bx);
    float br = h1(bi * 1.3 + 5.0);
    float bh = 0.035 + 0.15 * br * br * step(bf, 0.35 + 0.6 * h1(bi * 2.9));
    vec2 wg = floor(vec2(p.x * 110.0, p.y * 70.0));
    float wr = h2(wg + 3.0);
    vec3 lamp = mix(vec3(1.0, 0.78, 0.48), vec3(0.60, 0.90, 1.0), step(0.75, fract(wr * 7.0)));
    if (p.y < bh) {
        c = mix(lo * 0.50, vec3(0.13, 0.12, 0.26), smoothstep(-0.02, 0.10, p.y));
        c += step(0.80, wr) * lamp * 0.30 * smoothstep(0.0, 0.05, p.y);
        glow = 0.0;
    }

    // the Fisher Building: limestone stepping up to a steep roof floodlit gold, lower wings either side
    vec2 t = vec2(abs(p.x + 0.052), p.y);
    float fw = t.y < 0.22 ? 0.075 : t.y < 0.50 ? 0.046 : t.y < 0.55 ? 0.039 : t.y < 0.67 ? 0.036 - 0.024 * (t.y - 0.55) / 0.12 : 0.0;
    if (t.x < fw) {
        c = vec3(0.80, 0.76, 0.70) * (lo * 0.45 + hi * 0.85 + 0.22) * (p.x < -0.060 ? 1.20 : 0.80) * (0.72 + 0.28 * step(0.45, fract(p.x * 65.0)));
        c += step(0.72, wr) * lamp * 0.30;
        glow = 0.0;
        if (t.y > 0.55) { c = mix(vec3(1.0, 0.62, 0.14), vec3(1.0, 0.90, 0.50), smoothstep(0.55, 0.67, t.y)) * (0.80 + 0.20 * step(0.4, fract(p.x * 110.0))); glow = 0.55; }
    }
    if (t.x < 0.003 && t.y >= 0.66 && t.y < 0.71) { c = vec3(1.0, 0.85, 0.45); glow = 0.5; }

    // the glass cylinders of the Renaissance Center by the river: one tall, four shorter round it
    t = vec2(abs(p.x - 0.085), p.y) / 0.55;
    float d1 = abs(t.x - 0.068), d2 = abs(t.x - 0.120);
    vec2 e = vec2(-1.0, 0.0);     // across the cylinder (0 middle, 1 edge) and how far below its top
    if (t.x < 0.035) e = vec2(t.x / 0.035, 0.47 - t.y);
    else if (d1 < 0.025) e = vec2(d1 / 0.025, 0.275 - t.y);
    else if (d2 < 0.022) e = vec2(d2 / 0.022, 0.255 - t.y);
    if (e.x >= 0.0 && e.y > 0.0) {
        float rnd = sqrt(1.0 - e.x * e.x);
        c = mix(vec3(0.02, 0.07, 0.13), vec3(0.08, 0.34, 0.44), rnd * rnd) + lo * 0.10 * rnd;
        c += step(0.55, h2(vec2(wg.y, floor(t.x * 20.0)))) * step(0.35, wr) * vec3(0.45, 0.95, 1.0) * 0.50 * rnd;
        glow = 0.0;
        if (e.y < 0.024) { c = vec3(0.20, 0.55, 1.0) * (0.6 + 0.4 * rnd); glow = 0.55; }
    }

    // the Hudson's tower: a tall cliff of glass, stepping in near the top, washed with slow pink and violet light
    t = vec2(p.x - 0.185, p.y);
    if (abs(t.x) < (t.y < 0.46 ? 0.028 : t.y < 0.54 ? 0.023 : 0.018) && t.y < 0.60) {
        float wave = 0.5 + 0.5 * sin(t.y * 9.0 - u_time * 0.35);
        c = mix(vec3(0.05, 0.12, 0.24), hi * 0.9, smoothstep(0.0, 0.60, t.y)) * (t.x < -0.008 ? 1.5 : 0.9);
        c += mix(vec3(1.0, 0.25, 0.62), vec3(0.55, 0.35, 1.0), wave) * (0.30 + 0.45 * step(0.5, fract(wg.y * 0.5))) * (0.45 + 0.55 * wave);
        glow = 0.30;
    }
    return vec4(c, glow);
}

// ---------------------------------------------------------------- the plots

float isCross(float k) { return step(mod(k, 7.0), 0.5); }                       // a cross street every seventh plot
// What faces us across the side street at plot k - 1: 1 Michigan Central Station (on the left),
// 2 Little Caesars Arena, 3 Huntington Place (both on the right), 0 an ordinary building.
float across(float k, float sd) {
    float ct = mod(floor((k - 1.0) / 7.0), 3.0);
    return isCross(k - 1.0) * (ct < 0.5 ? 3.0 * sd : ct < 1.5 ? 1.0 - sd : 2.0 * sd);
}
// What stands on a plot: -1 a cross street, 0 shops, 2 the Fox Theatre, 3 the Little Caesars offices
// next to it, 4 the Shinola Hotel, 5 the Hudson's block.
float kindOf(float k, float sd) {
    float m = mod(k + 6.0 * sd, 13.0);
    return isCross(k) > 0.5 ? -1.0 : abs(m - 2.5) < 1.0 ? m : abs(m - 8.5) < 1.0 ? m - 4.0 : 0.0;
}
float setback(float id) { return W + 0.5 * h1(id * 1.9); }
float bheight(float id, float pk) {
    float n = pk < -0.5 ? -1.53 : pk < 0.5 ? 2.0 + floor(h1(id * 2.7 + 6.0) * 3.99) : pk < 2.5 ? 9.0 : pk < 4.5 ? 7.0 : 11.0;
    return GROUND + 0.8 + 3.4 * n;
}
float gapOf(float id) { return h1(id * 4.3 + 2.0) > 0.72 ? 1.5 : 0.35; }

// What a shop throws out onto the street: rgb = colour and strength, a = the kind of shop.
// Below 0.10 a gallery with the lights low, to 0.42 a restaurant, to 0.90 a bright shop; 0.95 is the theatre lobby.
vec4 shopLight(float uid) {
    float pk = kindOf(floor(uid * 0.25), mod(uid, 2.0));
    if (pk < -0.5) return vec4(0.0);
    if (abs(pk - 2.0) < 0.5) return vec4(1.25, 0.98, 0.56, 0.95);
    float ty = h1(uid * 1.37 + 11.0) * 0.9;
    float c = h1(uid * 2.11 + 5.0);
    if (pk > 2.5) ty = 0.5 + 0.2 * c;
    if (ty < 0.10) return vec4(0.22, 0.20, 0.18, ty);
    if (ty < 0.42) return vec4(mix(vec3(1.0, 0.70, 0.36), vec3(1.0, 0.52, 0.30), c) * 0.95, ty);
    return vec4((c < 0.50 ? vec3(1.0, 0.90, 0.70) : c < 0.80 ? vec3(1.0, 0.96, 0.90) : vec3(0.82, 0.94, 1.0)) * 1.25, ty);
}

// The j-th sign of a plot; they all face down the street. 0 is a blade down the front, 1 a board
// over the pavement (the side of the marquee on the Fox), 2 the letters on the Fox's roof.
// g = its left edge (metres from the middle of the road), its top, its width and height.
// Returns how far along the plot it hangs, or a place behind the camera if there is none.
float signGeom(float id, float j, float pk, float height, float x0, out vec4 g) {
    float sid = id * 3.0 + j + 300.0, q = h1(sid * 3.1);
    float fox = step(abs(pk - 2.0), 0.5);
    if (j < 0.5) {
        // a letter is w wide and 1.1 w tall
        float n = fox > 0.5 ? 3.0 : pk > 3.5 || (h1(sid * 9.7) >= 0.5 && height > 16.0) ? 7.0 : 5.0;
        float w = fox > 0.5 ? 2.5 : 1.0 + 0.25 * q;
        float len = n * w * 1.1 + 0.32;
        g = vec4(x0 - 0.52 - w, pk > 0.5 ? 16.5 : min(5.0 + len + 2.0 * q, height + 1.5), w + 0.32, len);
        return pk > 4.5 || abs(pk - 3.0) < 0.5 || (pk < 0.5 && q < 0.25) ? -1e4 : 2.0 + 1.5 * h1(sid);
    }
    if (j < 1.5) {
        if (fox > 0.5) { g = vec4(x0 - 3.9, 5.4, 3.9, 1.7); return 4.0; }
        g = vec4(x0 - 2.7, 6.0 + q, 2.5, 1.35);
        return pk < 0.5 && h1(sid * 5.3) > 0.45 ? 6.0 + 1.5 * h1(sid) : -1e4;
    }
    g = vec4(x0 + 0.4, height + 4.2, 7.5, 3.4);
    return fox > 0.5 ? 0.9 : -1e4;
}

// What the J-th shop along one side throws onto the ground, ax metres out from the middle of the road.
vec3 shopGlow(float J, float sd, float ax) {
    vec4 sl = shopLight(J * 2.0 + sd);
    return sl.rgb * 1.20 * exp(-max(setback(floor(J * 0.5) * 2.0 + sd + 40.0) - ax, 0.0) * 0.40);
}

// stone, terracotta and brick, all of it cleaned
vec3 wallAlbedo(float a, float pk) {
    vec3 c = a < 0.30 ? vec3(0.80, 0.73, 0.60) : a < 0.50 ? vec3(0.62, 0.61, 0.62) : a < 0.68 ? vec3(0.72, 0.31, 0.20) : a < 0.84 ? vec3(0.40, 0.27, 0.24) : vec3(0.84, 0.83, 0.80);
    return pk < 0.5 ? c : pk < 2.5 ? vec3(0.86, 0.78, 0.62) : pk < 3.5 ? vec3(0.50, 0.52, 0.56) : pk < 4.5 ? vec3(0.82, 0.31, 0.17) : vec3(0.56, 0.52, 0.50);
}

// Light arriving on the street wall of a plot, zl metres along it and y up.
vec3 wallLight(float k, float sd, float id, float zl, float y, float height, float x0, float pk) {
    vec3 l = AMB * (0.50 + 0.55 * smoothstep(1.0, 24.0, y)) + STREET * 0.55 * exp(-y * 0.10);
    float u0 = k * 4.0 + sd;
    // the shops and the wet pavement in front of them light the wall from below
    l += mix(shopLight(u0).rgb, shopLight(u0 + 2.0).rgb, smoothstep(3.0, 7.0, zl)) * 0.70 * exp(-max(y - 2.8, 0.0) * 0.26);
    // the street lamp at the corner of every other plot
    float dz = (fract((zl + 0.2 + L * (1.0 + mod(k + sd, 2.0))) / (2.0 * L) + 0.5) - 0.5) * 2.0 * L, dy = y - 7.0;
    l += WARM * 0.80 / (1.0 + (dz * dz + dy * dy) / 16.0);
    // the blade sign
    vec4 g;
    float sid = id * 3.0 + 300.0;
    dz = zl - signGeom(id, 0.0, pk, height, x0, g);
    dy = max(max(g.y - g.w - y, y - g.y), 0.0);
    l += (pk > 0.5 ? vec3(1.0, 0.60, 0.40) : neon(h1(sid * 11.3 + 3.0))) / (1.0 + 0.8 * (dz * dz + dy * dy));
    return l;
}

// A lit room seen through a shop front. q is the point on the glass, d the ray (along, up, inwards).
vec3 room(vec2 q, vec3 d, float wdt, vec3 lc, float uid, float fu) {
    float D = 3.6, H = 2.85;
    float tn = D / d.z;
    float tu = (d.x > 0.0 ? wdt - q.x : q.x) / max(abs(d.x), 1e-3);
    float tv = (d.y > 0.0 ? H - q.y : q.y) / max(abs(d.y), 1e-3);
    float tm = min(tn, min(tu, tv));
    vec3 h = vec3(q + d.xy * tm, d.z * tm);
    vec3 c;
    if (tm == tn) {
        // back wall: rails of clothes, shelves
        float r = h2(floor(vec2(h.x / 0.40, h.y / 0.95)) + uid * 3.0);
        c = mix(lc * 0.55, mix(neon(r * 3.0), lc, 0.60) * (0.50 + 0.50 * step(0.25, r)) * mix(0.45, 1.0, step(0.14, fract(h.y / 0.95))), vis(0.40, fu));
    } else if (tm == tv) {
        c = lc * (d.y > 0.0 ? 0.75 + 0.55 * step(0.5, fract(h.z / 1.1 + 0.2)) : 0.46);   // strip lights, or the floor
    } else c = lc * 0.62;
    return c * (1.0 - 0.40 * h.z / D);
}

// The street wall of a building. d is the ray in the wall's frame, fu and fv the sample footprint along and up.
vec4 facade(float k, float s, float zl, float y, float height, float Lb, float x0, float pk, vec3 d, float fu, float fv) {
    float sd = s > 0.0 ? 1.0 : 0.0, id = k * 2.0 + sd + 40.0;
    float a = h1(id * 3.7 + 1.0), b = h1(id * 5.1 + 2.0), bt = h1(id * 8.3 + 3.0);
    float u = s < 0.0 ? zl : Lb - zl;      // left to right as the viewer sees it
    float Lu = Lb * 0.5;
    float uid = (k * 2.0 + step(Lu, zl)) * 2.0 + sd;
    float hu = step(Lu, u), uu = u - Lu * hu;
    vec3 alb = wallAlbedo(a, pk);
    vec3 light = wallLight(k, sd, id, zl, y, height, x0, pk);
    vec3 c = alb * light;
    float glow = 0.0;
    float glassy = pk > 4.5 || abs(pk - 3.0) < 0.5 || (pk < 0.5 && bt > 0.70) ? 1.0 : 0.0;

    if (y < GROUND) {
        vec4 sl = shopLight(uid);
        float ty = sl.a;
        vec3 uc = mix(neon(h1(uid * 7.3 + 4.0)), vec3(1.0, 0.92, 0.78), 0.45);
        float pil = min(uu, Lu - uu);
        float ao = 0.50 + 0.50 * smoothstep(0.0, 0.6, y);     // where the wall meets the pavement
        if (pil < 0.28) {
            c *= ao;
        } else if (y >= 3.25) {
            // the name over the shop
            float v = (GROUND - y) / 1.15;
            vec2 q = vec2((uu - 0.50) / (Lu - 1.00), (v - 0.16) / 0.68);
            float r = h1(uid * 3.3 + 1.0), st = h1(uid * 9.1 + 6.0);
            float txt = 0.0;
            if (q.x > 0.0 && q.x < 1.0 && q.y > 0.0 && q.y < 1.0)
                txt = ink(pk > 4.5 ? lineUV(30.0, q) : pk > 2.5 ? lineUV(pk * 2.0 - 4.0 - 4.0 * step(3.5, pk) + hu, q)
                        : r < 0.55 ? lineUV(16.0 + floor(r * 14.5), q) : lineUV(6.0 + floor((r - 0.55) * 11.0) * 2.0 + floor(q.x * 2.0), vec2(fract(q.x * 2.0) * 1.06 - 0.03, q.y)));
            txt = mix(0.30, txt, vis(0.16, max(fu, fv)));
            if (ty > 0.9) {
                // the Fox: bulbs running all the way along
                float run = mix(0.5, step(0.5, fract(uu * 1.6 - u_time * 1.2)) * step(0.3, fract(v * 3.0)), vis(0.6, max(fu, fv)));
                c = mix(vec3(0.30, 0.10, 0.04), vec3(1.0, 0.84, 0.48), run); glow = 0.75 * run;
            } else if (pk > 2.5 || st > 0.60) { c = mix(vec3(0.05, 0.05, 0.06), mix(uc, vec3(1.0), 0.5 + 0.5 * step(2.5, pk)), txt); glow = 0.90 * txt; }      // lit letters on black
            else if (st > 0.25) { c = mix(alb * (0.45 + 0.6 * light), vec3(0.06, 0.05, 0.05), txt); glow = 0.10 * (1.0 - txt); }     // dark letters cut into the stone
            else { c = mix(uc * 0.95, vec3(0.08, 0.05, 0.05), txt); glow = 0.50 * (1.0 - txt); }
        } else if (y >= 2.85 && ty < 0.9) {
            // awning, or the head of the glass
            c = (glassy > 0.5 ? vec3(0.10, 0.11, 0.13) : h1(uid * 4.7) < 0.5 ? vec3(0.06, 0.06, 0.07) : uc * 0.45) * (light * 0.85 + sl.rgb * 0.30) * (0.75 + 0.25 * (y - 2.85) / 0.4);
        } else if (ty > 0.9) {
            // theatre doors under the marquee: brass and glass, posters in lit frames between them
            float door = fract(uu / 1.25);
            c = sl.rgb * (y < 2.3 ? 0.50 + 0.35 * y / 2.3 : 1.25) * (1.0 - 0.6 * cover(0.05, abs(door - 0.5) * 1.25, fu));
            glow = 0.30;
            if (door < 0.36 && y > 0.7 && y < 2.2) { c = mix(neon(floor(uu / 1.25) * 0.37 + k), vec3(1.0), 0.3) * (0.55 + 0.45 * step(1.2, y)); glow = 0.2; }
        } else if (ty < 0.42) {
            // a restaurant, or a gallery with the lights low: one wide window, people at the tables, a row of small lamps
            float cx = abs(uu - Lu * 0.5);
            c = alb * (light + sl.rgb * 0.45) * ao;
            if (y > 0.75 && y < 2.65 && cx < Lu * 0.5 - 0.6) {
                c = sl.rgb * (1.05 + 0.25 * (y - 0.75) / 1.9);
                glow = 0.30;
                if (ty < 0.10) { if (abs(fract(cx * 0.7 + bt) - 0.5) < 0.22 && y > 1.1 && y < 2.2) { c = neon(floor(cx * 0.7 + bt) * 0.37 + uid) * 0.9; glow = 0.35; } }
                else if (y < 1.50 && fract(cx * 1.1 + bt) < 0.30 * vis(0.3, fu)) c *= 0.22;
                else if (abs(y - 2.30) < 0.09 && fract(cx * 2.2) < 0.45 * vis(0.2, fu)) { c = vec3(1.0, 0.93, 0.75); glow = 0.8; }
            } else if (cx > Lu * 0.5 - 0.5 && y < 2.3) { c = sl.rgb * 0.60 * (0.6 + 0.4 * step(1.0, y)); glow = 0.15; }     // the door
        } else {
            // a glass front with figures in the window
            float gx = uu - 0.28, gw = Lu - 0.56;
            if (y < 0.30) c *= 0.6 * ao;
            else {
                c = room(vec2(gx, y - 0.30), d, gw, sl.rgb, uid, fu);
                glow = 0.22;
                float pane = gx / gw * 3.0, pf = fract(pane);
                float fig = abs(pf - 0.5) * gw / 3.0, pr = h2(vec2(floor(pane) + uid, 2.0));
                if (pr > 0.30 && ((fig < 0.20 - 0.07 * step(1.05, y) * step(y, 1.25) && y > 0.55 && y < 1.62) || length(vec2(fig, y - 1.76)) < 0.115))
                    c = (y > 1.62 || y < 0.9 && pr > 0.6 ? vec3(0.80, 0.76, 0.70) : mix(neon(pr * 9.0), vec3(0.15), 0.5 * step(0.65, pr))) * (0.45 + 0.45 * sl.rgb);
                c = mix(c, vec3(0.08, 0.08, 0.09), cover(0.04, min(pf, 1.0 - pf) * gw / 3.0, fu));
            }
        }
    } else {
        float ft = (y - GROUND) / 3.4, fl = floor(ft), fy = fract(ft);
        float nm = floor((Lb - 0.6) / (1.7 + 0.7 * b));
        float mw = (Lb - 0.6) / nm;
        float cu = (u - 0.3) / mw, ci = floor(cu), fx = fract(cu);
        float inx = step(0.0, cu) * step(cu, nm);
        float wr = h2(vec2(ci + id * 17.0, fl + 5.0));
        float sharp = vis(mw, fu);
        float top = height - y;
        vec3 wall = c;
        float hue = fract(wr * 5.3);
        vec3 tcol = hue < 0.50 ? vec3(1.0, 0.78, 0.48) : hue < 0.82 ? vec3(1.0, 0.92, 0.76) : vec3(0.62, 0.84, 1.0);
        float litAvg = 0.55;
        float lit = step(1.0 - litAvg, wr);
        vec3 off = vec3(0.03, 0.06, 0.11) + AMB * 0.30 * fy + light * 0.04;

        if (glassy > 0.5) {
            // a wall of glass: the sky in it above, the street below, whole floors lit behind
            float fr = h2(vec2(id, fl));
            vec3 gl = mix(skyLow() * 0.42, AMB * 0.62, smoothstep(5.0, 26.0, y)) + light * 0.05;
            float on = mix(0.5, step(0.25, wr), sharp) * step(0.35, fr);
            c = mix(gl, tcol * (0.55 + 0.40 * fr), on * 0.80);
            glow = 0.15 * on;
            // the folded panes of the Little Caesars offices: tall triangles, alternately catching the light
            float tri = fract(u / 2.4), up = step(0.5, fract(fl * 0.5 + floor(u / 2.4) * 0.5));
            if (abs(pk - 3.0) < 0.5) c *= mix(1.0, 0.62 + 0.75 * step(up > 0.5 ? fy : 1.0 - fy, abs(tri - 0.5) * 2.0), vis(2.4, fu));
            // the frame; on the Hudson's block, fins standing off the glass
            c = mix(c, alb * light * 0.45, max(step(fy, 0.10), (pk > 4.5 ? step(fract(u / 0.9), 0.42) : step(fx, 0.07)) * sharp));
        } else {
            vec2 wx = bt < 0.35 ? vec2(0.24, 0.76) : vec2(0.14, 0.86);
            float inwx = mix(wx.y - wx.x, step(wx.x, fx) * step(fx, wx.y), sharp);
            float win = inx * inwx * step(0.22, fy) * step(fy, 0.80);
            float wv = (fy - 0.22) / 0.58;
            float blind = step(1.0 - 0.6 * fract(wr * 7.3), wv);          // a blind pulled part of the way down
            vec3 on = mix(tcol * 0.62, tcol * (0.55 + 0.45 * fract(wr * 3.1)) * mix(0.60 + 0.40 * wv, 0.66, blind), sharp);
            // stone over and under each window, a course at every floor
            if (inwx > 0.5 && (abs(fy - 0.84) < 0.04 || abs(fy - 0.185) < 0.035) && inx > 0.5) c = wall * 1.35 + 0.02;
            if (fy < 0.06) c = wall * 1.25;
            if (win > 0.0) { c = mix(c, mix(off, on, mix(litAvg, lit, sharp)), win); glow = 0.17 * mix(litAvg, lit, sharp) * win; }
        }
        // the cornice, picked out by a line of light
        if (top < 0.8) {
            c = vec3(0.70, 0.67, 0.62) * (AMB * 1.1 + light * 0.25) * (top < 0.25 ? 1.2 : 0.75 + 0.25 * mix(0.5, step(0.5, fract(u * 2.2)), vis(0.45, fu)));
            glow = 0.0;
            if ((b > 0.55 || pk > 0.5) && top > 0.30 && top < 0.52) { c = pk > 4.5 ? vec3(1.0, 0.30, 0.62) : abs(pk - 3.0) < 0.5 ? vec3(1.0, 0.50, 0.10) : WARM; glow = 0.75; }
        }
    }
    return vec4(c, glow);
}

// The wall of an ordinary building that faces down the street: clean brick or stone, often with a mural.
// p.x is metres in from the street corner.
vec4 endwall(float k, float sd, vec2 p, float height, float nbh, float pk, float fp) {
    float id = k * 2.0 + sd + 40.0;
    float a = h1(id * 3.7 + 1.0), b = h1(id * 5.1 + 2.0), r = h1(id * 6.3 + 7.0);
    vec3 alb = wallAlbedo(a, pk) * 0.9;
    float top = height - p.y;
    vec3 light = AMB * (0.46 + 0.58 * smoothstep(1.0, 24.0, p.y)) + STREET * 0.38 * exp(-p.y * 0.10);
    light += shopLight(k * 4.0 + sd).rgb * 0.35 * exp(-p.x * 0.5 - max(p.y - 2.8, 0.0) * 0.3);
    // below the neighbour's roof this wall is the end of an alley
    light *= mix(0.60, 1.0, smoothstep(nbh - 0.3, nbh + 1.2, p.y));
    // but across a side street it stands in that street's lamplight
    light += WARM * 0.50 * step(nbh, 1.0) * exp(-p.y * 0.09);
    // a mural: big flat shapes of colour and a word, lit from above
    vec2 q = vec2((p.x - 0.9) / 6.6, (top - 1.3) / 5.0);
    if (sd < 0.5) q.x = 1.0 - q.x;
    float painted = step(0.35, r) * step(0.0, q.x) * step(q.x, 1.0) * step(0.0, q.y) * step(q.y, 1.0);
    light += WARM * 0.55 * step(0.35, r) * exp(-max(top - 1.0, 0.0) * 0.22) * smoothstep(9.0, 6.5, p.x);
    vec3 c = alb * light;
    float glow = 0.0;
    if (painted > 0.5) {
        float txt = mix(0.30, ink(lineUV(r > 0.70 ? 33.0 : 16.0 + floor((r - 0.35) * 22.0), (q - vec2(0.07, 0.64)) / vec2(0.86, 0.26))), vis(0.30, fp));
        float band = floor((q.y * 1.6 + q.x * (b - 0.5) * 2.0 + 0.3 * sin(q.x * 5.0 + r * 40.0)) * 2.5);
        vec3 paint = q.y > 0.60 ? vec3(0.06, 0.07, 0.10) : neon(band * 0.125 + r * 3.0) * 0.75;
        c = mix(paint, vec3(0.96, 0.94, 0.88), txt * step(0.60, q.y)) * light;
    }
    // a few windows further along
    float wn = (p.x - 1.4) / 3.0, ft = (p.y - GROUND) / 3.4, fy = fract(ft);
    if (ft > 0.0 && top > 1.0 && wn > 0.0 && painted < 0.5 && (r < 0.35 || top > 7.0 || p.x > 8.4) && abs(fract(wn) - 0.5) < 0.18 && fy > 0.28 && fy < 0.76) {
        float lit = step(0.45, h2(vec2(floor(wn) + id, floor(ft))));
        c = mix(c, mix(vec3(0.03, 0.05, 0.09) + AMB * 0.14, WARM * (0.5 + 0.4 * fy), lit), vis(1.0, fp) * 0.9 + 0.1);
        glow = 0.15 * lit;
    }
    // along a side street, shop windows at its foot
    if (nbh < 1.0 && p.y < 3.1) {
        float fx = fract(p.x / 5.0);
        if (p.y > 2.6) c = vec3(0.07, 0.07, 0.08) * light;
        else if (p.y > 0.6 && fx > 0.12 && fx < 0.88) { c = WARM * (0.60 + 0.50 * p.y / 2.6) * (1.0 - 0.5 * cover(0.06, abs(fx - 0.5) * 5.0, fp)); glow = 0.25; }
    }
    if (top < 0.4) c = vec3(0.70, 0.67, 0.62) * AMB * 1.15;
    return vec4(c, glow);
}

// The big buildings that face us across a side street. sp as for across(); p.x is metres from the street corner.
// 1 Michigan Central Station: the low depot with three great arched windows between columns, the office tower behind,
//   all of it floodlit. 2 Little Caesars Arena: brick fronts, the bowl in its red-lit skin above them.
// 3 Huntington Place: the long glass hall of the convention centre with its screen.
vec4 landmark(float sp, vec2 p, float fp) {
    p *= LS; fp *= LS;
    vec3 c;
    float glow = 0.0;
    vec3 flood = vec3(1.0, 0.93, 0.82) * (0.50 + 0.65 * exp(-p.y * 0.05)) + AMB * 0.30;
    vec2 q;         // where the name is written
    float i0 = 28.0, n = 2.0;
    if (sp < 1.5) {
        float cx = abs(p.x - 25.0);
        c = vec3(0.86, 0.78, 0.62) * flood;
        q = vec2((36.0 - p.x) / 31.0, (29.2 - p.y) / 4.4); i0 = 4.0;
        if (cx > 21.0 || p.y < 24.0) {
            float ar = abs(mod(cx + 5.5, 11.0) - 5.5);
            if (cx < 16.5) {
                if (ar < 3.5 && p.y > 3.0 && (p.y < 15.0 || length(vec2(ar, p.y - 15.0)) < 3.5)) {
                    c = vec3(1.0, 0.80, 0.46) * (0.95 - 0.45 * max(cover(0.12, abs(fract(p.x / 1.75) - 0.5) * 1.75, fp), cover(0.12, abs(fract(p.y / 3.0) - 0.5) * 3.0, fp)));
                    glow = 0.40;
                } else if (ar > 4.2 && p.y < 20.0) c *= 0.80 + 0.40 * step(0.5, fract(p.x / 1.3)) * vis(0.65, fp);
            } else if (abs(fract(p.x / 4.0) - 0.5) < 0.22 && abs(fract(p.y / 6.5) - 0.55) < 0.25) { c = vec3(1.0, 0.80, 0.46) * 0.8; glow = 0.25; }
            if (p.y > 24.5) c *= 1.25;
        } else {
            vec2 g = vec2(p.x / 3.0, p.y / 3.6);
            float win = step(abs(fract(g.x) - 0.5), 0.26) * step(abs(fract(g.y) - 0.5), 0.27) * vis(1.5, fp);
            if (p.y > 57.0) c *= p.y > 63.5 ? 1.3 : 0.75 + 0.5 * step(0.5, fract(g.x)) * vis(1.5, fp);
            else if (p.y > 30.5) c = mix(c, h2(floor(g)) > 0.45 ? vec3(1.0, 0.82, 0.52) : vec3(0.05, 0.07, 0.12), win * 0.9);
        }
    } else if (sp < 2.5) {
        float bay = floor(p.x / 12.0);
        vec3 brick = mix(vec3(0.62, 0.26, 0.18), vec3(0.70, 0.52, 0.36), h1(bay * 3.1 + 2.0));
        c = brick * flood;
        q = vec2((p.x - 16.0) / 42.0, (17.2 - p.y) / 2.8); i0 = 2.0; n = 3.0;
        if (p.y > 17.6) {
            // the skin round the bowl
            float tri = step(fract(p.x / 3.2 + floor(p.y / 2.6) * 0.5), fract(p.y / 2.6));
            c = vec3(1.0, 0.10, 0.10) * mix(0.75, 0.50 + 0.50 * tri, vis(1.6, fp)) + vec3(0.5, 0.3, 0.3) * smoothstep(3.0, 0.0, 27.5 - 0.006 * (p.x - 38.0) * (p.x - 38.0) - p.y);
            glow = 0.50;
        } else if (abs(p.x - 60.0) < 7.0 && p.y > 5.0 && p.y < 13.0) {
            // the screen on the plaza
            c = neon(floor(p.x / 3.5) * 0.37 + floor(u_time * 0.4) * 0.125 + floor(p.y / 4.0) * 0.5) * (0.7 + 0.3 * sin(p.y * 2.0 + u_time * 3.0));
            glow = 0.55;
        } else if (p.y < 13.5 && (abs(p.x - 37.0) < 6.0 || (abs(fract(p.x / 3.0) - 0.5) < 0.34 && abs(fract(p.y / 4.5) - 0.55) < 0.30))) {
            c = mix(vec3(1.0, 0.84, 0.56), vec3(1.0, 0.45, 0.35), step(abs(p.x - 37.0), 6.0) * 0.4) * (0.75 + 0.25 * step(0.1, fract(p.y / 4.5)));
            glow = 0.30;
        }
    } else {
        // glass from the pavement to the roof, the hall lit behind it
        c = mix(vec3(1.0, 0.86, 0.60) * (1.05 - 0.035 * p.y), AMB * 0.5, smoothstep(9.0, 17.0, p.y));
        c *= 1.0 - 0.55 * max(cover(0.10, abs(fract(p.x / 2.2) - 0.5) * 2.2, fp), cover(0.12, abs(fract(p.y / 5.6) - 0.5) * 5.6, fp));
        glow = 0.30;
        q = vec2((p.x - 12.0) / 26.0, (17.4 - p.y) / 2.6);
        if (p.y > 17.8) { c = vec3(0.85, 0.90, 0.95) * AMB; glow = 0.0; }
        if (abs(p.x - 52.0) < 9.0 && p.y > 4.0 && p.y < 14.0) {
            c = mix(neon(floor(u_time * 0.25) * 0.125 + 0.2), neon(floor(u_time * 0.25) * 0.125 + 0.57), smoothstep(-1.0, 1.0, sin(p.x * 0.7 + p.y * 0.4 + u_time * 0.8)));
            glow = 0.55;
        }
    }
    if (q.x > 0.0 && q.x < 1.0 && q.y > 0.0 && q.y < 1.0) {
        float w = floor(q.x * n);
        float txt = mix(0.30, ink(lineUV(w > 1.5 ? 31.0 : i0 + w, vec2(fract(q.x * n) * 1.08 - 0.04, q.y))), vis(0.45, fp));
        c = sp < 1.5 ? mix(c, vec3(0.20, 0.15, 0.10), txt * 0.85) : mix(vec3(0.05, 0.05, 0.07), vec3(1.0), txt);
        if (sp > 1.5) glow = 0.9 * txt;
    }
    return vec4(c, glow);
}

// A sign facing down the street. kind as for signGeom, m = metres from its top left corner, sz its size.
vec4 board(float sid, float kind, float pk, vec2 m, vec2 sz, float fp) {
    float r = h1(sid * 9.7), style = h1(sid * 2.3 + 5.0);
    float fox = step(abs(pk - 2.0), 0.5);
    vec3 nc = mix(neon(h1(sid * 11.3 + 3.0)), vec3(1.0, 0.94, 0.82), 0.30), n2 = nc;
    float e = min(min(m.x, sz.x - m.x), min(m.y, sz.y - m.y));
    vec2 q = (m - 0.16) / (sz - 0.32);
    vec2 a;
    if (kind < 0.5) a = colUV(fox > 0.5 ? 16.0 : pk > 3.5 ? 8.0 : sz.y > 6.5 * sz.x ? 9.0 + floor(r * 6.99) : floor(r * 8.0), q);
    else if (kind > 1.5) a = lineUV(34.0, q);
    else if (fox > 0.5) a = lineUV(26.0 + floor(r * 2.0), q);
    else a = lineUV(6.0 + floor(r * 5.0) * 2.0 + floor(q.y * 2.0), vec2(q.x, fract(q.y * 2.0)));
    float txt = e > 0.16 ? ink(a) : 0.0;
    txt = mix(0.36, txt, vis(0.14, fp));
    if (fox > 0.5) { style = kind < 0.5 || kind > 1.5 ? 0.5 : 0.1; nc = vec3(1.0, 0.26, 0.10); n2 = vec3(1.0, 0.84, 0.48); }
    if (pk > 3.5) { style = 0.5; nc = vec3(1.0, 0.95, 0.88); }
    vec4 c;
    if (fox > 0.5 && abs(kind - 1.0) > 0.5) c = vec4(mix(vec3(0.50, 0.05, 0.04), vec3(1.0, 0.88, 0.50), txt), 0.25 + 0.75 * txt); else
    if (style > 0.66) c = vec4(mix(nc, vec3(0.06, 0.04, 0.04), txt), 0.55 * (1.0 - txt));
    else if (style > 0.22) c = vec4(mix(vec3(0.04, 0.04, 0.06), mix(nc, vec3(1.0), 0.50), txt), txt);
    else c = vec4(mix(vec3(0.97, 0.94, 0.86), vec3(0.08, 0.05, 0.05), txt), 0.48 * (1.0 - txt));
    // a line of light round the edge; on the Fox, bulbs chasing round it
    float run = fox > 0.5 ? mix(0.6, step(0.45, fract((m.x - m.y) * 1.5 - u_time * 1.6)), vis(0.33, fp)) : 1.0;
    if (e < 0.09 + 0.07 * fox) c = vec4(n2 * (0.25 + 0.75 * run), 0.85 * run);
    return c;
}

// Someone walking. They were drawn beforehand as figures in three dimensions (tools/make_people.py) and are kept in the
// picture sheet under the lettering: five who come towards us, five who walk away, 20 steps from three sides.
// A texel holds how brightly it is lit, what it is made of, and the light along its edge; the colours are added
// here from id, so they stay theirs for as long as they are in sight.
// p is metres from the point between their feet, off how far to the side of us they are for each metre ahead, om the
// pace, lc the light from the shops, which are on side sd, fp the width of one sample, pair = 1 for two side by side.
// x < 0: nobody there; x < -1.5: the breath of shadow round them.
vec4 person(vec2 p, float id, float off, float om, vec3 lc, float sd, float fp, float pair) {
    float r = h1(id * 13.0 + 1.0), r2 = h1(id * 7.7 + 2.0);
    float r3 = fract(r * 61.0), r4 = fract(r2 * 47.0), r5 = fract(r * 113.0 + r2), r6 = fract(r2 * 131.0 + r);
    float sc = 0.93 + 0.12 * r3, away = step(0.0, -sd * 1.0);
    p /= sc; fp /= sc;
    float who = floor(r * 4.999) + 5.0 * away, ao = abs(off);
    // which of the three sides, and the picture narrowed as they turn; it is mirrored for those on our left
    float view = step(0.344, ao) + step(0.754, ao), gx = p.x * sd / sqrt(1.0 + ao * ao);
    vec3 tint = 0.5 + 0.5 * cos(6.2832 * (r5 * 1.7 + vec3(0.0, 0.33, 0.67)));      // their own colour, turned round for each use
    vec2 q = vec2(gx + 0.5, (1.86 - p.y) * 0.5);
    if (min(q.x, q.y) < 0.0 || max(q.x, q.y) >= 1.0) return vec4(-1.0);
    // the size that comes nearest to one texel for each sample
    float lv = fp < 0.022 ? 0.0 : fp < 0.044 ? 1.0 : fp < 0.088 ? 2.0 : 3.0;
    vec2 org = lv < 0.5 ? vec2(0.0) : lv < 1.5 ? vec2(64.0, 0.0) : lv < 2.5 ? vec2(64.0, 64.0) : vec2(80.0, 64.0);
    float cell = who * 60.0 + view * 20.0 + floor(fract(u_time * om / (sc * 6.2832) + r2 * 7.0) * 20.0);
    vec2 at = vec2(mod(cell, 21.0) * 96.0, 1024.0 + floor(cell / 21.0 + 0.001) * 128.0) + org + floor(q * vec2(64.0, 128.0) * exp2(-lv)) + 0.5;
    vec3 t = texture2D(cogl_sampler1, at / vec2(2048.0, 4736.0)).rgb;
    float m = floor(t.g * 15.0 + 0.5);
    if (m < 0.5) return vec4(-1.0);
    if (m > 12.5) return vec4(-2.0);
    vec3 c = vec3(0.92, 0.91, 0.88);                                             // white: shirts, paper bags, cups, soles
    if (m < 1.5) c = mix(vec3(1.0, 0.77, 0.63), vec3(0.42, 0.26, 0.18), r4);
    else if (m < 2.5) c = r6 > 0.88 ? vec3(0.74, 0.73, 0.72) : r6 > 0.72 && r4 < 0.5 ? vec3(0.86, 0.66, 0.36) : mix(vec3(0.13, 0.10, 0.10), vec3(0.50, 0.30, 0.15), r6 * r6);
    // winter coats: charcoal, navy, camel, grey, red, cream, or their own colour
    else if (m < 3.5) c = r5 < 0.14 ? vec3(0.27, 0.27, 0.33) : r5 < 0.32 ? vec3(0.20, 0.30, 0.58) : r5 < 0.50 ? vec3(0.80, 0.58, 0.34) : r5 < 0.60 ? vec3(0.52, 0.55, 0.60) : r5 < 0.74 ? vec3(0.76, 0.18, 0.19) : r5 < 0.84 ? vec3(0.90, 0.86, 0.77) : mix(tint, vec3(0.55), 0.42);
    else if (m < 4.5) c = r3 < 0.30 ? vec3(0.88, 0.85, 0.78) : r3 < 0.50 ? vec3(0.95, 0.62, 0.14) : mix(tint.gbr, vec3(0.8), 0.12);     // hat and scarf
    else if (m > 5.5 && m < 6.5) c = r3 < 0.55 ? vec3(0.27, 0.36, 0.60) : r3 < 0.80 ? vec3(0.19, 0.19, 0.24) : vec3(0.58, 0.48, 0.34);
    else if (m > 6.5 && m < 7.5) c = r4 > 0.7 ? c : r4 > 0.35 ? vec3(0.62, 0.42, 0.22) : vec3(0.20, 0.16, 0.15);
    else if (m > 7.5 && m < 8.5) c = vec3(0.12, 0.10, 0.11);
    else if (m > 8.5 && m < 9.5) c = r4 < 0.40 ? vec3(0.30, 0.22, 0.20) : r4 < 0.70 ? vec3(0.62, 0.39, 0.20) : tint.brg * 0.85;
    else if (m > 9.5) c = vec3(0.76, 0.22, 0.28);
    // lit by the sky and from the shop side, with an edge of light from the street behind
    vec3 light = (AMB * 0.95 + lc * clamp(0.62 + 1.7 * sd * p.x, 0.10, 1.05) + 0.10) * t.r * 1.75;
    return m > 10.5 ? vec4(0.62, 0.80, 1.0, 0.45) : vec4(c * light + t.b * STREET * 0.55, 0.0);
}

// A car of today seen head on (front = 1) or from behind (front = 0): tall, smooth, thin strips of light
vec4 car(vec2 p, float id, float front) {
    float ax = abs(p.x);
    if (p.y < 0.0 || p.y > 1.58 || ax > 0.96) return vec4(-1.0);
    float r = h1(id * 3.0 + 2.0);
    vec3 bc = r < 0.26 ? vec3(0.80, 0.82, 0.84) : r < 0.50 ? vec3(0.07, 0.07, 0.09) : r < 0.68 ? vec3(0.36, 0.38, 0.42) : r < 0.84 ? vec3(0.62, 0.08, 0.10) : vec3(0.10, 0.26, 0.62);
    vec3 amb = AMB * 0.9 + STREET * (0.2 + 0.6 * smoothstep(0.2, 0.9, ax));
    if (p.y > 0.98) {
        float hw = 0.86 - 0.20 * (p.y - 0.98) / 0.60;
        if (ax > hw) return ax < 0.95 && p.y < 1.10 ? vec4(bc * amb, 0.0) : vec4(-1.0);     // mirrors
        float glass = step(ax, hw - 0.06) * step(p.y, 1.50) * step(1.02, p.y);
        // the glass mirrors the sky, with the heads of the people inside against it
        vec3 g = mix(vec3(0.03, 0.05, 0.10), vec3(0.50, 0.32, 0.30), smoothstep(1.02, 1.50, p.y));
        if (length(vec2(ax - 0.36, p.y - 1.20)) < 0.125) g *= 0.25;
        return vec4(mix(bc * amb * 1.4, g, glass), 0.0);
    }
    if (p.y > 0.22) {
        if (front > 0.5) {
            if (abs(p.y - 0.84) < 0.04 && ax > 0.40 && ax < 0.90) return vec4(0.95, 0.97, 1.0, 1.0);
            if (p.y < 0.72 && p.y > 0.40 && ax < 0.50) return vec4(0.03, 0.03, 0.04, 0.0);
        } else {
            if (abs(p.y - 0.90) < 0.04 && ax < 0.90) return vec4(1.0, 0.06, 0.10, 0.9);
            if (abs(p.y - 0.60) < 0.07 && ax < 0.22) return vec4(0.85, 0.85, 0.80, 0.2);
        }
        return vec4(bc * amb * (0.60 + 0.90 * smoothstep(0.50, 0.98, p.y)), 0.0);
    }
    if (ax > 0.50 && ax < 0.90) return vec4(0.02, 0.02, 0.03, 0.0);     // tyres
    return vec4(-1.0);
}

// The side of a railcar, for the streetcar (red and white) and the People Mover. p.x is metres back from its nose, p.y up from its floor.
vec4 railcar(vec2 p, vec3 stripe) {
    float cf = mod(p.x, 13.0);
    if (cf < 0.3 || p.y < 0.35) return vec4(0.04, 0.04, 0.06, 0.0);
    if (p.y > 2.85) return vec4(stripe * 0.55, 0.0);
    if (p.y < 0.95) return vec4(stripe * (AMB + STREET * 0.6), 0.15);
    float wf = mod(cf, 4.3);
    if (p.y > 1.25 && p.y < 2.50) {
        if (wf > 0.35 && wf < 3.20) return vec4(vec3(1.0, 0.95, 0.80) * (1.0 - 0.55 * step(0.5, h1(floor(p.x / 0.6) + 3.0)) * step(p.y, 1.80)), 0.55);
        if (abs(wf - 3.75) < 0.42) return vec4(vec3(1.0, 0.95, 0.80) * (abs(wf - 3.75) < 0.03 ? 0.2 : 0.9), 0.5);    // doors
    }
    return vec4(vec3(0.90, 0.90, 0.92) * (AMB * 0.9 + STREET * 0.5), 0.0);
}

// Thin things are laid over the picture rather than hit: over = colour and coverage of those in front
// of the ground, og = (their glow, coverage of those seen mirrored in the wet road).
void addOver(inout vec4 over, inout vec2 og, vec3 c, float glow, float a, float t, float tg, float fres) {
    float depth = t * FOC;
    a *= smoothstep(FAR, FAR - 16.0, depth);
    float w = a * (1.0 - over.a);
    if (t > tg) { w *= (1.0 - og.y) * fres; og.y += a * (1.0 - og.y); }
    else over.a += w;
    over.rgb += w * fog(c, depth, glow);
    og.x += w * glow;
}

// Height of the ray at t. A ray that meets the road at tg carries on as its mirror image,
// climbing at ry2, so one pass down the street finds both what is seen and what is reflected.
#define YAT(t) ((t) < tg ? ro.y + rd.y * (t) : ry2 * (t) - ro.y)

// Follows one ray down the street. k0 is the plot the camera stands in and ro.z is measured from its start.
// Returns the nearest solid thing, with dist set (1e5 for the sky).
vec4 trace(vec3 ro, vec2 rd, float ry2, float tg, float fres, float k0, out float dist, out vec4 over, out vec2 og) {
    float s = rd.x < 0.0 ? -1.0 : 1.0, sd = s > 0.0 ? 1.0 : 0.0;
    float ax = max(abs(rd.x), 1e-4);
    float iz = 1.0 / FOC;
    vec4 col = vec4(0.0);
    dist = 1e5;
    over = vec4(0.0); og = vec2(0.0);

    // the next cross street
    float ic = mod(-k0, 7.0);
    float zc = ic * L - ro.z, kc = k0 + ic;
    float ct = mod(floor(kc / 7.0), 3.0);
    // a railcar seen from the side: where on it, how far off, its colour
    vec2 rp = vec2(0.0);
    float rt = 1e5;
    vec3 rc = vec3(0.10, 0.42, 1.0);

    // by Huntington Place, the People Mover: a concrete beam on columns, a little train with nobody driving
    if (ct < 0.5) {
        float t = (zc + 4.5) * iz;
        float y = YAT(t), x = ro.x + rd.x * t;
        if (t > 0.0) {
            vec3 lit = AMB * 0.8 + STREET * (0.60 - 0.04 * y);
            float cx = abs(abs(x) - KERB - 1.0);
            if (y > 7.6 && y < 8.8) {
                col = y < 7.76 ? vec4(0.15, 0.50, 1.0, 0.7) : vec4(vec3(0.60, 0.59, 0.60) * lit * (y > 8.62 ? 1.5 : 1.0), 0.0);
                dist = t;
            } else if (y <= 7.6 && cx < 0.42 + 1.1 * max(y - 6.6, 0.0)) {
                col = vec4(vec3(0.56, 0.55, 0.56) * lit * (1.15 - 0.5 * cx), 0.0); dist = t;
            } else if (y >= 8.8 && y < 11.9) {
                float xx = mod(u_time * 8.0, 420.0) - 160.0 - x;
                if (xx > 0.0 && xx < 26.0) { rp = vec2(xx, y - 8.8); rt = t; }
            }
        }
    }

    // streetcars in the kerb lanes: the end towards us, then the side
    {
        float v = s > 0.0 ? 7.0 : -6.0, sp = s > 0.0 ? 700.0 : 640.0;
        float zr = (1.0 - fract(u_time * (SPEED - v) / sp)) * sp - 40.0;
        float t = zr * iz;
        vec2 p = vec2(abs(ro.x + rd.x * t - s * TRACK), YAT(t));
        if (t > 0.3 && t < dist && p.x < 1.25 && p.y > 0.25 && p.y < 3.4) {
            vec3 lit = AMB * 0.9 + STREET * 0.5;
            col = vec4((p.y < 1.20 ? vec3(0.85, 0.10, 0.10) : vec3(0.90, 0.90, 0.92)) * lit, 0.0);
            if (p.y > 1.40 && p.y < 2.75 && p.x < 1.10) col = sd > 0.5 ? vec4(vec3(1.0, 0.95, 0.80) * (p.y > 2.2 ? 1.0 : 0.6), 0.5) : vec4(0.04, 0.07, 0.11, 0.0);
            else if (p.y > 2.85 && p.y < 3.20 && p.x < 0.80) col = vec4(1.0, 0.70, 0.20, 0.8);
            else if (abs(p.y - 0.95) < 0.07 && abs(p.x - 0.82) < 0.26) col = sd > 0.5 ? vec4(1.0, 0.08, 0.10, 0.9) : vec4(1.0, 0.97, 0.88, 1.0);
            dist = t;
        }
        t = (TRACK - 1.25 - s * ro.x) / ax;
        float z = FOC * t - zr, y = YAT(t);
        if (t < min(dist, rt) && z > 0.0 && z < 25.7 && y > 0.25 && y < 3.4) { rp = vec2(z, y - 0.25); rt = t; rc = vec3(0.85, 0.10, 0.10); }
    }
    if (rt < dist) { col = railcar(rp, rc); dist = rt; }

    // signals hung on a wire over the far side of the crossing, and the name of the street
    {
        float t = (zc + L - 0.8) * iz;
        float x = ro.x + rd.x * t, fp = PS * t;
        float y = YAT(t) - 7.5 - 0.010 * x * x;
        if (t > 0.5 && t < dist && abs(x) < W && y > -1.9 && y < 0.1) {
            float hx = abs(abs(x) - 3.3);
            float body = cover(0.30, hx, fp) * cover(0.80, abs(y + 0.92), fp);
            float ph = fract(u_time / 36.0 + h1(kc * 1.7));
            float which = ph < 0.45 ? 2.0 : ph < 0.53 ? 1.0 : 0.0;
            float lamp = cover(0.21, length(vec2(hx, y + 0.42 + 0.50 * which)), fp);
            vec3 c = mix(vec3(0.07, 0.07, 0.08), which < 0.5 ? vec3(1.0, 0.10, 0.08) : which < 1.5 ? vec3(1.0, 0.66, 0.10) : vec3(0.10, 1.0, 0.62), lamp);
            vec2 q = vec2(x / 5.4 + 0.5, (-0.18 - y) / 1.25);
            if (q.x > 0.0 && q.x < 1.0 && q.y > 0.0 && q.y < 1.0) {
                body = 1.0;
                c = mix(vec3(0.03, 0.32, 0.20), vec3(0.94, 0.97, 0.92), mix(0.30, ink(lineUV(abs(ct - 1.0) < 0.5 ? 25.0 : 24.0, (q - vec2(0.05, 0.15)) / vec2(0.90, 0.70))), vis(0.16, fp))) * (AMB + STREET * 0.6);
            }
            addOver(over, og, c, lamp, max(body, cover(0.025, abs(y), fp) * 0.8), t, tg, fres);
        }
    }

    // traffic keeps right: tail lights ahead of us, headlights coming on the left
    for (int i = 0; i < 4; i++) {
        float q = u_time * ((SPEED - (s > 0.0 ? 3.6 : -5.0)) / 34.0);
        float n = floor(q) + float(i);
        float t = ((float(i) - fract(q)) * 34.0 + 14.0 * h1(n * 1.7 + s)) * iz;
        if (t < 0.6 || t > dist) continue;
        vec4 c = car(vec2(ro.x + rd.x * t - s * LANE, YAT(t)), n + s * 20.0, 1.0 - sd);
        if (c.x >= 0.0) { col = c; dist = t; }
    }

    // people: one stream walks towards us on the right, another away on the left
    for (int i = 0; i < 8; i++) {
        float q = u_time * ((SPEED - (s > 0.0 ? -0.75 : 0.55)) / PSP);
        float n = floor(q) + float(i);
        float zr = (float(i) - fract(q)) * PSP + 5.0 * h1(n * 1.3 + s);
        float t = zr * iz;
        if (t < 2.0 || t > dist || h1(n * 2.1 + s * 5.0) < 0.20) continue;
        float px = s * (6.85 + 1.0 * h1(n * 4.7 + s)), y = YAT(t);
        // a foot out in front is seen a little below where they stand, on the ground nearer to us
        float yf = ro.y + rd.y * t, low = step(yf, 0.0) * step(-0.13, yf);
        vec2 p = vec2(ro.x + rd.x * t - px, low > 0.5 ? yf : y);
        // now and then two walk side by side
        float two = step(h1(n * 5.9 + s), 0.30), e = two * (p.x < 0.0 ? -1.0 : 1.0);
        p.x -= 0.36 * e;
        if (abs(p.x) > 0.9 || p.y > 2.5) continue;
        vec4 c = person(p, n + s * 50.0 + e * 0.25, (px - ro.x) / zr, s < 0.0 ? 3.26 : 4.45, shopLight((k0 * 2.0 + floor((ro.z + zr) / 5.0)) * 2.0 + sd).rgb * 0.8 + WARM * 0.25, s, PS * t, two);
        if (c.x > -1.5 && c.x < 0.0) continue;
        if (low > 0.5) t = min(t, tg * 0.999);
        float solid = step(0.0, c.x);
        if (solid > 0.5 && zr < 34.0) { col = c; dist = t; }
        else addOver(over, og, max(c.rgb, 0.0), 0.0, smoothstep(50.0, 36.0, zr) * mix(0.45, 1.0, solid), t, tg, fres);
    }

    for (int i = 0; i < CELLS; i++) {
        float z0 = float(i) * L - ro.z;
        if (z0 * iz > dist) break;
        float k = k0 + float(i);
        float id = k * 2.0 + sd + 40.0;
        float pk = kindOf(k, sd);
        float x0 = setback(id);
        float height = bheight(id, pk);
        float Lb = L - gapOf(id);

        if (pk > -0.5) {
            // the signs: find the nearest one this ray meets, then draw it
            float bt = dist, bk = 0.0;
            vec2 bm = vec2(0.0), bs = vec2(1.0);
            for (int j = 0; j < 3; j++) {
                vec4 g;
                float t = (z0 + signGeom(id, float(j), pk, height, x0, g)) * iz;
                vec2 m = vec2(s * (ro.x + rd.x * t) - g.x, g.y - YAT(t));
                if (t > 0.5 && t < bt && m.x > 0.0 && m.x < g.z && m.y > 0.0 && m.y < g.w) { bt = t; bk = float(j); bm = m; bs = g.zw; }
            }
            if (bt < dist) {
                if (s < 0.0) bm.x = bs.x - bm.x;
                col = board(id * 3.0 + bk + 300.0, bk, pk, bm, bs, PS * bt); dist = bt;
            }
        }

        // the Fox's marquee: the long front with its name between two screens, and the bulbs under the canopy
        if (abs(pk - 2.0) < 0.5) {
            float t = (x0 - 3.9 - s * ro.x) / ax;
            vec2 q = vec2((FOC * t - z0 - 4.0) / 5.4, (5.4 - YAT(t)) / 1.7);
            if (t < dist && q.x > 0.0 && q.x < 1.0 && q.y > 0.0 && q.y < 1.0) {
                float fp = PS * t * FOC / ax;
                if (s > 0.0) q.x = 1.0 - q.x;
                float e = min(min(q.x, 1.0 - q.x) * 5.4, min(q.y, 1.0 - q.y) * 1.7);
                float txt = mix(0.36, ink(lineUV(32.0, (q - vec2(0.06, 0.18)) / vec2(0.88, 0.64))), vis(0.2, fp));
                float run = mix(0.6, step(0.45, fract((q.x * 5.4 - q.y * 1.7) * 1.5 - u_time * 1.6)), vis(0.33, fp));
                col = e < 0.16 ? vec4(vec3(1.0, 0.84, 0.48) * (0.25 + 0.75 * run), 0.85 * run) : vec4(mix(vec3(0.97, 0.93, 0.80), vec3(0.50, 0.04, 0.03), txt), 0.48 * (1.0 - txt));
                dist = t;
            }
            t = tg < 1e8 ? (3.7 + ro.y) / ry2 : (rd.y > 1e-3 ? (3.7 - ro.y) / rd.y : -1.0);
            vec2 p = vec2(x0 - s * (ro.x + rd.x * t), FOC * t - z0 - 4.0);
            if (t > 0.0 && t < dist && p.x > 0.0 && p.x < 3.9 && p.y > 0.0 && p.y < 5.4) {
                float on = mix(0.45, step(0.35, fract(p.x * 1.6)) * step(0.35, fract(p.y * 1.6)), vis(0.6, PS * t * 4.0));
                col = vec4(mix(vec3(0.40, 0.20, 0.08), vec3(1.0, 0.86, 0.52), on), 0.7 * on);
                dist = t;
            }
        }

        // the building itself: its wall along the street, then the wall facing us
        float tx = (x0 - s * ro.x) / ax;
        float zz = FOC * tx - z0, yy = YAT(tx);
        if (tx < dist && zz > 0.0 && zz < Lb && yy < height && yy > 0.0) {
            col = facade(k, s, zz, yy, height, Lb, x0, pk, vec3(s < 0.0 ? FOC : -FOC, tx < tg ? rd.y : ry2, ax), PS * tx * FOC / ax, PS * tx);
            dist = tx;
        }
        float tz = z0 * iz;
        float xx = s * (ro.x + rd.x * tz) - x0; yy = YAT(tz);
        float sp = across(k, sd);
        // the outline of whatever stands across a side street
        float lx = xx * LS;
        float wh = sp < 0.5 ? height : (sp < 1.5 ? (abs(lx - 25.0) < 21.0 ? 66.0 : 26.0) : sp < 2.5 ? 27.5 - 0.006 * (lx - 38.0) * (lx - 38.0) : 19.0) / LS;
        if (tz > 0.3 && tz < dist && xx > 0.0 && xx < 16.0 + 24.0 * isCross(k - 1.0) && yy < wh && yy > 0.0) {
            if (sp > 0.5) col = landmark(sp, vec2(xx, yy), PS * tz);
            else col = endwall(k, sd, vec2(xx, yy), height, bheight(id - 2.0, kindOf(k - 1.0, sd)), pk, PS * tz);
            dist = tz;
        }

        // a street tree, bare for the winter and wound with small lights
        float t = (z0 + 4.6) * iz;
        if (pk > -0.5 && abs(pk - 2.0) > 0.5 && t > 0.6 && t < dist) {
            vec2 p = vec2(s * (ro.x + rd.x * t) - LAMP, YAT(t));
            float fp = PS * t;
            vec2 e = vec2(p.x / 2.1, (p.y - 5.0) / 2.7);
            float crown = 1.0 - dot(e, e);
            if (crown > 0.0 || (abs(p.x) < 0.3 && p.y < 3.0)) {
                vec2 g = floor(p / 0.42);
                float pt = h2(g + k * 3.0 + sd * 7.0);
                float spark = step(0.50, pt) * cover(0.11, length(fract(p / 0.42) - 0.5) * 0.42, fp) * (0.65 + 0.35 * sin(u_time * 1.7 + pt * 50.0));
                float lights = step(0.0, crown) * mix(0.16, spark, vis(0.30, fp));
                float wood = max(cover(0.11, abs(p.x), fp) * step(p.y, 3.4), step(0.0, crown) * 0.30 * step(0.62, h2(g * 1.7 + 3.0)));
                addOver(over, og, mix(vec3(0.07, 0.06, 0.07), vec3(1.0, 0.90, 0.66), step(0.01, lights)), min(lights * 1.3, 1.0), max(lights, wood), t, tg, fres);
            }
        }

        // a street lamp at the far corner of every other plot
        t = (z0 + L - 0.2) * iz;
        if (mod(k + sd, 2.0) < 0.5 && t > 0.5 && t < dist) {
            vec2 p = vec2(s * (ro.x + rd.x * t) - LAMP, YAT(t));
            if (p.x > -2.0 && p.x < 0.3 && p.y < 8.6) {
                float fp = PS * t;
                float a = max(cover(0.07, abs(p.x), fp) * step(p.y, 8.3), cover(0.04, abs(p.y - 8.3), fp) * step(p.x, 0.0) * step(-1.6, p.x));
                float lh = cover(0.42, abs(p.x + 1.40), fp) * cover(0.08, abs(p.y - 8.18), fp);
                addOver(over, og, mix(vec3(0.07, 0.08, 0.09) * (AMB + STREET * exp(-p.y * 0.3)), vec3(1.0, 0.93, 0.78), lh), lh, max(a, lh), t, tg, fres);
            }
        }
    }

    float ff = 0.0;
    if (dist < 9e4) {
        col.rgb = fog(col.rgb, dist * FOC, col.a);
        ff = smoothstep(FAR, FAR - 16.0, dist * FOC);
    }
    if (ff < 1.0) col = mix(sky(vec3(rd.x, tg < 1e8 ? ry2 : rd.y, FOC)), col, ff);
    return col;
}

vec4 scene(vec2 uv) {
    float cz = u_time * SPEED;
    float k0 = floor(cz / L);
    vec3 ro = vec3(0.25 * sin(u_time * 0.13), 1.70 + 0.025 * sin(u_time * 1.9), cz - k0 * L);
    vec2 rd = vec2((uv.x - 0.5) * u_aspect + 0.03 * sin(u_time * 0.09), HORIZON - uv.y + 0.012 * sin(u_time * 0.17));

    // Where the ray meets the road, it carries on as a reflection. Rough tarmac smears that into streaks
    // towards us, standing water gives it back sharp.
    float tg = 1e9, ry2 = 0.0, fres = 0.0, pn = 0.0, puddle = 0.0;
    vec2 p = vec2(0.0);
    if (rd.y < -0.002) {
        tg = -ro.y / rd.y;
        p = vec2(ro.x + rd.x * tg, ro.z + FOC * tg + k0 * L);
        float apx = abs(p.x), wet = 0.38, rough = 1.2;
        if (apx < KERB) {
            pn = vnoise(p * 0.42);
            puddle = smoothstep(0.46, 0.60, pn + 0.22 * smoothstep(3.6, 5.0, apx) - 0.05);
            wet = mix(0.58, 1.0, puddle); rough = 1.0 - 0.9 * puddle;
        }
        float grain = vis(0.45, PS * tg * FOC / (-rd.y)) * rough;
        float rip = sin(p.y * 5.0 + u_time * 2.3) + sin(p.y * 11.0 - u_time * 3.1 + p.x * 2.0);
        ry2 = -rd.y * (1.0 + (vnoise(p * vec2(6.0, 2.2)) - 0.5) * 0.75 * grain + rip * 0.01);
        float cv = 1.0 - 1.0 / sqrt(1.0 + (rd.x * rd.x + FOC * FOC) / (rd.y * rd.y));
        cv *= cv;
        fres = (0.34 + 0.66 * cv * cv) * wet;
    }

    float d;
    vec4 over;
    vec2 og;
    vec4 c = trace(ro, rd, ry2, tg, fres, k0, d, over, og);

    if (d >= tg) {
        // ---- the ground, lit by what stands around it
        float apx = abs(p.x), sd = p.x > 0.0 ? 1.0 : 0.0, sg = p.x > 0.0 ? 1.0 : -1.0;
        float zl = ro.z + FOC * tg;
        float kk = floor(zl / L), k = k0 + kk;
        float zr = zl - ro.z;
        float id = k * 2.0 + sd + 40.0;
        float cross = isCross(k);
        float x0 = setback(id) + 40.0 * cross;
        float fx = PS * tg, fz = PS * tg * FOC / (-rd.y);

        // light from the shops on this side, blended from one shop to the next
        float gq = zl / 5.0 - 0.5;
        float J = k0 * 2.0 + floor(gq);
        vec3 light = mix(shopGlow(J, sd, apx), shopGlow(J + 1.0, sd, apx), smoothstep(0.15, 0.85, fract(gq)));
        zl -= kk * L;
        // sky light, less of it against the walls
        vec3 amb = (AMB * 0.60 + STREET * (0.30 + 0.45 * cross)) * (0.40 + 0.60 * smoothstep(0.0, 1.4, x0 - apx));
        // street lamps, one side then the other, and the glow under each tree
        for (int i = 0; i < 2; i++) {
            float ss = float(i);
            float dz = (fract((zl + 0.2 + L * (1.0 + mod(k + ss, 2.0))) / (2.0 * L) + 0.5) - 0.5) * 2.0 * L, dx = p.x - (ss * 2.0 - 1.0) * (LAMP - 1.40);
            float f = 1.0 / (1.0 + (dz * dz + dx * dx) / 30.0);
            light += WARM * 1.15 * f * sqrt(f);
        }
        float dt = zl - 4.6, dl = apx - LAMP;
        light += vec3(1.0, 0.88, 0.62) * 0.55 * (1.0 - cross) / (1.0 + (dt * dt + dl * dl) * 0.22);
        float shadow = 1.0;
        vec3 alb;
        if (apx < KERB || cross > 0.5) {
            // headlights reaching towards us, tail lights, and the dark under each car
            float v = sg > 0.0 ? 3.6 : -5.0;
            float q = u_time * ((SPEED - v) / 34.0), fq = fract(q), m = floor(zr / 34.0 + fq);
            for (int i = 0; i < 2; i++) {
                float mm = m + float(i);
                float dz = (mm - fq) * 34.0 + 14.0 * h1((floor(q) + mm) * 1.7 + sg) - zr;
                float dx = p.x - sg * LANE, w = 0.9 + 0.13 * dz;
                if (dz > 0.0) light += sg > 0.0 ? vec3(1.0, 0.06, 0.10) * 1.0 * exp(-dz * 0.50 - dx * dx * 0.6)
                                                : vec3(0.95, 0.97, 1.0) * 2.6 * smoothstep(0.0, 1.5, dz) * exp(-dz * 0.15 - dx * dx / (w * w));
                else shadow *= 1.0 - 0.85 * smoothstep(-5.2, -4.2, dz) * smoothstep(0.25, -0.15, dz) * smoothstep(1.20, 0.85, abs(dx));
            }
            alb = vec3(0.060, 0.060, 0.068) * (0.75 + 0.5 * pn);
            float tr = abs(apx - TRACK);
            // the concrete the rails are set in, the rails, a double yellow line and a broken white one
            if (tr < 1.15) alb *= 1.55;
            alb = mix(alb, vec3(0.50, 0.38, 0.06), cover(0.07, abs(apx - 0.16), fx));
            alb = mix(alb, vec3(0.48, 0.48, 0.50), cover(0.06, abs(apx - 2.95), fx) * mix(0.5, step(fract(zl / 5.0 + 0.1), 0.5), vis(2.5, fz)));
            alb = mix(alb, vec3(0.50, 0.53, 0.58), cover(0.05, abs(tr - 0.72), fx));
            // the crossing: bars across the avenue on both sides of the cross street
            if (cross > 0.5 && abs(abs(zl - 5.0) - 3.3) < 1.2 && apx < KERB - 0.3) alb = mix(alb, vec3(0.50), mix(0.5, step(fract(p.x / 1.1 + 0.25), 0.5), vis(0.55, fx)) * (0.75 + 0.25 * pn));
        } else {
            // the dark at people's feet
            float v = sg > 0.0 ? -0.75 : 0.55;
            float q = u_time * ((SPEED - v) / PSP), fq = fract(q), m = floor(zr / PSP + fq);
            for (int i = 0; i < 2; i++) {
                float mm = m - float(i), n = floor(q) + mm;
                float dz = (mm - fq) * PSP + 5.0 * h1(n * 1.3 + sg) - zr;
                float dx = abs(p.x - sg * (6.85 + 1.0 * h1(n * 4.7 + sg))) - 0.33 * step(h1(n * 5.9 + sg), 0.30);
                shadow *= 1.0 - 0.62 * step(0.20, h1(n * 2.1 + sg * 5.0)) * exp(-(dx * dx + dz * dz * 2.5) * 7.0);
            }
            // granite flags, a darker band along the kerb where the trees stand
            alb = vec3(0.27, 0.26, 0.27) * mix(1.0, 0.86 + 0.28 * h2(floor(p / 1.5)), vis(1.5, max(fx, fz)));
            if (apx < KERB + 1.2) alb *= 0.72;
            alb = mix(alb, vec3(0.40, 0.39, 0.40), step(apx, KERB + 0.20 + fx * 0.5));
        }
        vec3 c3 = alb * (light + amb) * shadow + c.rgb * fres * (1.0 - og.y) * (0.80 + 0.6 * c.a);
        c = vec4(fog(c3, tg * FOC, 0.0), c.a * 0.30 * fres * (1.0 - og.y));
    }
    return vec4(over.rgb + (1.0 - over.a) * c.rgb, og.x + (1.0 - over.a) * c.a);
}
