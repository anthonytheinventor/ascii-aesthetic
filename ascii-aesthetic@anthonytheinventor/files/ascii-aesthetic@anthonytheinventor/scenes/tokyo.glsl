// Pass 1: a ray-cast Tokyo street at dusk, 2x3 samples per character cell.
// Everything is intersected analytically, so there is no ray marching.
// rgb = colour, a = how strongly the surface glows (used for the neon bloom).
//
// Surfaces are lit rather than painted: walls, pavement and people take their colour from
// the sky, the shop windows, the signs and the street lamps around them.
// Distances along the street are kept relative to the plot the camera is in, so the
// picture stays steady however long u_time has been running.
uniform float u_time;
uniform float u_aspect;

#define W 5.6            // half width of the street, to the nearest building line
#define L 9.0            // length of one building plot
#define CELLS 10         // how many plots ahead are drawn
#define FAR 80.0         // everything has faded into the sky by this distance
#define FOC 0.78         // focal length
#define HORIZON 0.60
#define KERB 3.0         // half width of the carriageway
#define LANE 1.6
#define POLE 3.3         // utility poles and their wires
#define PS 0.0040        // width of one sample at unit depth
#define SPEED 1.15
#define BRIDGE 14.0      // a railway bridge every so many plots
#define PSP 7.0          // room along the pavement for each walker
#define AMB vec3(0.56, 0.38, 0.78)
#define STREET vec3(0.62, 0.36, 0.56)   // the mixed glow of the whole street, strongest low down   // light from the dusk sky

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
    if (r < 1.0) return vec3(1.00, 0.30, 0.78);  // pink
    if (r < 2.0) return vec3(0.00, 0.85, 1.00);  // cyan
    if (r < 3.0) return vec3(0.72, 0.36, 1.00);  // violet
    if (r < 4.0) return vec3(0.05, 1.00, 0.66);  // mint
    if (r < 5.0) return vec3(1.00, 0.60, 0.32);  // peach
    if (r < 6.0) return vec3(1.00, 0.16, 0.46);  // hot rose
    if (r < 7.0) return vec3(1.00, 0.93, 0.48);  // lemon
    return vec3(0.38, 0.48, 1.00);               // periwinkle
}

// One of the 32 characters in the sign atlas (8 x 4). p is 0..1 with y down.
float kanji(float id, vec2 p) {
    if (p.x < 0.0 || p.y < 0.0 || p.x > 1.0 || p.y > 1.0) return 0.0;
    id = floor(mod(id, 32.0));
    vec2 c = vec2(mod(id, 8.0), floor(id / 8.0));
    return smoothstep(0.30, 0.62, texture2D(cogl_sampler1, (c + 0.03 + p * 0.94) / vec2(32.0, 62.0)).r);
}

vec3 skyLow() { return mix(vec3(1.00, 0.56, 0.46), vec3(1.00, 0.42, 0.74), 0.5 + 0.5 * sin(u_time * 0.021)); }

vec3 fog(vec3 c, float depth, float glow) {
    float f = 1.0 - exp(-max(depth - 9.0, 0.0) * 0.017);
    return mix(c, skyLow() * 0.50, f * (1.0 - 0.45 * glow));
}

vec4 sky(vec3 rd) {
    vec2 p = rd.xy / rd.z;
    float mood = 0.5 + 0.5 * sin(u_time * 0.021);
    vec3 lo = skyLow();
    vec3 mi = mix(vec3(0.86, 0.20, 0.66), vec3(0.42, 0.30, 0.92), mood);
    vec3 hi = mix(vec3(0.30, 0.10, 0.62), vec3(0.06, 0.26, 0.62), mood);
    vec3 c = mix(lo, mi, smoothstep(0.0, 0.38, p.y));
    c = mix(c, hi, smoothstep(0.28, 1.05, p.y)) * 0.74;
    float glow = 0.0;

    // stars
    vec2 sp = floor(p * 158.0);
    float st = h2(sp + 7.0);
    if (st > 0.988 && p.y > 0.40) c += vec3(0.75, 0.85, 1.0) * (0.45 + 0.45 * sin(u_time * 2.0 + st * 9000.0));

    // the sun, with slats sliding down through it
    vec2 q = p - vec2(0.0, 0.37);
    float r = length(q);
    c += vec3(1.0, 0.25, 0.55) * 0.42 * exp(-max(r - 0.31, 0.0) * 6.0);
    if (r < 0.31) {
        float v = q.y / 0.31;
        float slat = fract(v * 5.0 + u_time * 0.10);
        float cut = clamp(0.32 - v * 0.55, 0.0, 0.72);
        if (slat > cut) {
            c = mix(vec3(1.0, 0.12, 0.58), vec3(1.0, 0.88, 0.34), smoothstep(-0.7, 0.75, v));
            glow = 0.35;
        }
    }

    // Mount Fuji, far away
    float ridge = 0.215 - 0.42 * max(abs(p.x + 0.03) - 0.035, 0.0) + 0.006 * sin(p.x * 90.0);
    if (p.y < ridge) {
        float snow = step(0.150 + 0.018 * sin(p.x * 75.0), p.y);
        c = mix(mix(vec3(0.40, 0.16, 0.56), vec3(0.24, 0.10, 0.44), p.y * 5.0), vec3(0.80, 0.78, 1.0), snow);
        glow = 0.0;
    }

    // the rest of the city: distant towers, a few lit floors, red lamps on the tall ones
    float bx = p.x * 8.0 + 40.0;
    float bi = floor(bx), bf = fract(bx);
    float br = h1(bi * 1.3 + 5.0);
    float away = smoothstep(0.08, 0.55, abs(p.x));
    float bh = (0.035 + 0.21 * br * br * step(bf, 0.35 + 0.6 * h1(bi * 2.9))) * (0.30 + 0.70 * away);
    if (p.y < bh) {
        c = mix(lo * 0.50, vec3(0.17, 0.09, 0.32), smoothstep(-0.02, 0.10, p.y));
        float wr = h2(floor(vec2(p.x * 110.0, p.y * 70.0)) + 3.0);
        c += step(0.80, wr) * mix(vec3(1.0, 0.75, 0.50), vec3(0.55, 0.80, 1.0), fract(wr * 7.0)) * 0.30 * smoothstep(0.0, 0.05, p.y);
        glow = 0.0;
    } else if (br > 0.55 && p.y < bh + 0.012 && bf < 0.10) {
        float on = 0.5 + 0.5 * sin(u_time * 1.6 + bi);
        c = mix(c, vec3(1.0, 0.12, 0.15), on); glow = 0.6 * on;
    }

    // Tokyo Tower
    vec2 t = p - vec2(0.115, 0.0);
    float hgt = 0.60;
    if (t.y < hgt && t.y > 0.0) {
        float f = t.y / hgt;
        float w = 0.0065 + 0.095 * pow(1.0 - f, 2.3);
        float deck = step(abs(f - 0.42), 0.022) + step(abs(f - 0.68), 0.014);
        w += deck * 0.014;
        if (abs(t.x) < w) {
            float e = abs(t.x) / w;
            float lat = abs(fract(t.y * 26.0 + t.x / w * 0.5) - 0.5);
            float solid = max(max(step(0.62, e), step(lat, 0.17)), max(deck, step(0.62, f)));
            vec3 tc = mix(vec3(0.95, 0.10, 0.20), vec3(0.98, 0.92, 1.0), step(0.5, fract(f * 5.0)));
            c = mix(c * 0.22 + vec3(0.06, 0.0, 0.14), mix(tc, vec3(0.35, 1.0, 1.0), min(deck, 1.0)), min(solid, 1.0));
            glow = 0.30 * min(solid, 1.0);
        }
    }
    return vec4(c, glow);
}

// ---------------------------------------------------------------- the plots

float isBridge(float k) { return step(abs(mod(k, BRIDGE) - 9.0), 0.5); }
float setback(float id) { return W + 0.9 * h1(id * 1.9); }
// ground floor and sign 4.35, then floors of 3 m, then a parapet
float bheight(float id, float bridge) {
    float r = h1(id * 2.7 + 6.0);
    return bridge > 0.5 ? 5.25 : 7.85 + 3.0 * floor(r * r * 6.99);
}
float gapOf(float id) { return h1(id * 4.3 + 2.0) > 0.72 ? 1.5 : 0.35; }

// What a shop throws out onto the street: rgb = colour and strength, a = the kind of shop.
// Below 0.14 the shutter is down, to 0.42 a bar behind a wooden front, to 0.80 a bright glazed shop, then an arcade.
vec4 shopLight(float uid) {
    float ty = h1(uid * 1.37 + 11.0);
    float c = h1(uid * 2.11 + 5.0);
    if (ty < 0.14) return vec4(0.10, 0.06, 0.10, ty);
    if (ty < 0.42) return vec4(mix(vec3(1.0, 0.66, 0.34), vec3(1.0, 0.48, 0.28), c) * 0.85, ty);
    if (ty < 0.80) return vec4((c < 0.45 ? vec3(0.78, 0.95, 1.0) : c < 0.8 ? vec3(1.0, 0.88, 0.70) : vec3(0.75, 1.0, 0.80)) * 1.25, ty);
    return vec4(mix(neon(c), vec3(1.0), 0.30) * 1.25, ty);
}

// The j-th hanging sign of a plot: where along the plot, how many characters, their size, its top.
vec4 bladeGeom(float sid, float j, float height) {
    float n = h1(sid * 1.7) > 0.45 ? 4.0 : 2.0;
    float sz = 1.15 + 0.50 * h1(sid * 3.1);
    return vec4(1.4 + 4.2 * j + 1.4 * h1(sid), n, sz, min(4.75 + 1.6 * h1(sid * 2.9) + n * sz, height + 0.8));
}
float buzz(float sid) { return h1(sid * 6.1) < 0.14 ? 1.0 - 0.75 * step(0.82, h2(vec2(sid, floor(u_time * 11.0)))) : 1.0; }

// What the J-th shop along one side throws onto the ground, ax metres out from the middle of the road.
vec3 shopGlow(float J, float sd, float ax) {
    float uid = J * 2.0 + sd;
    vec4 sl = shopLight(uid);
    float dx = max(setback(floor(J * 0.5) * 2.0 + sd + 40.0) - ax, 0.0);
    return sl.rgb * 1.15 * exp(-dx * 0.50) + neon(h1(uid * 7.3 + 4.0)) * step(0.14, sl.a) * 0.30 * exp(-dx * 0.30);
}

vec3 wallAlbedo(float a, float b) {
    vec3 c = a < 0.30 ? vec3(0.50, 0.48, 0.55) : a < 0.55 ? vec3(0.62, 0.46, 0.46) : a < 0.80 ? vec3(0.36, 0.47, 0.58) : vec3(0.62, 0.57, 0.50);
    return c * (0.70 + 0.45 * b);
}

// Light arriving on the street wall of a plot, zl metres along it and y up.
vec3 wallLight(float k, float sd, float id, float zl, float y, float height, float bridge) {
    vec3 l = AMB * (0.42 + 0.58 * smoothstep(1.0, 22.0, y)) + STREET * 0.55 * exp(-y * 0.10);
    float u0 = k * 4.0 + sd, u1 = u0 + 2.0;
    vec4 s0 = shopLight(u0), s1 = shopLight(u1);
    float m = smoothstep(2.5, 6.5, zl);
    // the shops and the wet pavement in front of them light the wall from below
    l += mix(s0.rgb, s1.rgb, m) * 0.60 * exp(-max(y - 2.6, 0.0) * 0.30);
    // the lit board over each shop
    vec3 f0 = neon(h1(u0 * 7.3 + 4.0)) * step(0.14, s0.a), f1 = neon(h1(u1 * 7.3 + 4.0)) * step(0.14, s1.a);
    l += mix(f0, f1, m) * 0.55 * exp(-max(y - 4.35, 0.0) * 0.55) * step(3.0, y);
    // the hanging signs
    if (bridge < 0.5) for (int j = 0; j < 2; j++) {
        float sid = id * 2.0 + float(j) + 300.0;
        vec4 g = bladeGeom(sid, float(j), height);
        float dz = zl - g.x, dy = max(max(g.w - g.y * g.z - y, y - g.w), 0.0);
        l += neon(h1(sid * 11.3 + 3.0)) * buzz(sid) * 1.0 / (1.0 + 0.8 * (dz * dz + dy * dy));
    }
    return l;
}

// A lit room seen through a shop front. q is the point on the glass, d the ray (along, up, inwards).
vec3 room(vec2 q, vec3 d, float wdt, vec3 lc, float uid, float arcade, float fu) {
    float D = 3.4, H = 2.75;
    float tn = D / d.z;
    float tu = (d.x > 0.0 ? wdt - q.x : q.x) / max(abs(d.x), 1e-3);
    float tv = (d.y > 0.0 ? H - q.y : q.y) / max(abs(d.y), 1e-3);
    float tm = min(tn, min(tu, tv));
    vec3 h = vec3(q + d.xy * tm, d.z * tm);
    vec3 c;
    if (tm == tn) {
        // back wall: shelves of goods, or rows of game cabinets
        vec2 g = floor(vec2(h.x / 0.40, h.y / 0.46));
        float r = h2(g + uid * 3.0);
        float shelf = step(0.18, fract(h.y / 0.46));
        vec3 item = arcade > 0.5 ? neon(r + floor(u_time * 0.7 + r * 8.0) * 0.125) * 1.1 : mix(neon(r * 3.0), lc, 0.40) * (0.45 + 0.55 * step(0.25, r));
        c = mix(lc * 0.50, item * mix(0.30, 1.0, shelf), vis(0.40, fu));
    } else if (tm == tv) {
        if (d.y > 0.0) c = lc * (0.75 + 0.55 * step(0.5, fract(h.z / 1.1 + 0.2)));   // ceiling with strip lights
        else c = lc * (0.40 + 0.10 * step(0.5, fract(h.z / 1.1 + 0.2)));             // polished floor
    } else c = lc * 0.58 * mix(0.9, 0.70 + 0.30 * step(0.2, fract(h.y / 0.46)), vis(0.5, fu));
    c *= 1.0 - 0.40 * h.z / D;
    // someone browsing
    if (h1(uid * 4.1 + 9.0) > 0.35) {
        float tp = 1.4 / d.z;
        if (tp < tm) {
            vec2 f = q + d.xy * tp;
            f.x -= wdt * (0.5 + 0.28 * sin(u_time * 0.11 + uid));
            if ((abs(f.x) < 0.20 && f.y < 1.42) || length(f - vec2(0.0, 1.56)) < 0.125) c = lc * vec3(0.10, 0.08, 0.14);
        }
    }
    return c;
}

// The street wall of a building. d is the ray in the wall's frame, fu and fv the sample footprint along and up.
vec4 facade(float k, float s, float zl, float y, float height, float Lb, vec3 d, float fu, float fv, float bridge) {
    float sd = s > 0.0 ? 1.0 : 0.0, id = k * 2.0 + sd + 40.0;
    float a = h1(id * 3.7 + 1.0), b = h1(id * 5.1 + 2.0), bt = h1(id * 8.3 + 3.0);
    float u = s < 0.0 ? zl : Lb - zl;      // left to right as the viewer sees it
    float Lu = Lb * 0.5;
    float uid = (k * 2.0 + step(Lu, zl)) * 2.0 + sd;
    float uu = u - Lu * step(Lu, u);
    vec3 alb = wallAlbedo(a, b);
    vec3 light = wallLight(k, sd, id, zl, y, height, bridge);
    vec3 c = alb * light;
    float glow = 0.0;

    if (y < 4.35) {
        vec4 sl = shopLight(uid);
        float ty = sl.a;
        vec3 uc = neon(h1(uid * 7.3 + 4.0));
        float pil = min(uu, Lu - uu);
        float ao = 0.50 + 0.50 * smoothstep(0.0, 0.6, y);     // where the wall meets the pavement
        if (pil < 0.22) {
            c *= ao;
        } else if (y >= 3.05) {
            // the board over the shop
            float v = (4.35 - y) / 1.30;
            float bxx = (uu - 0.30) / (Lu - 0.60);
            if (bxx > 0.0 && bxx < 1.0) {
                float n = bxx * 4.0;
                float txt = kanji(floor(h1(uid * 3.3 + 1.0) * 8.0) * 4.0 + floor(n), vec2(fract(n), (v - 0.12) / 0.76));
                txt = mix(0.34, txt, vis(0.15, max(fu, fv)));
                float st = h1(uid * 9.1 + 6.0);
                if (st > 0.66) { c = mix(uc * 0.95, vec3(0.08, 0.02, 0.16), txt); glow = 0.50 * (1.0 - txt); }
                else if (st > 0.33) { c = mix(uc * 0.12, mix(uc, vec3(1.0), 0.35), txt); glow = 0.90 * txt; }
                else { c = mix(vec3(0.95, 0.93, 0.86), uc * 0.55, txt); glow = 0.42 * (1.0 - txt); }
                float edge = max(step(v, 0.07), step(0.93, v));
                c = mix(c, mix(uc, vec3(1.0), 0.3), edge); glow = max(glow, edge * 0.6);
                if (ty < 0.14) { c = (0.25 + 0.5 * c) * light * 0.7; glow = 0.0; }     // closed for the night
                else { float fl = 1.0 - 0.65 * step(0.93, h2(vec2(uid, floor(u_time * 9.0)))) * step(0.78, st); c *= fl; glow *= fl; }
            }
        } else if (y >= 2.75) {
            // awning
            float stripe = mix(0.5, step(0.5, fract(uu * 1.4)), vis(0.7, fu));
            c = mix(uc * 0.8, vec3(0.92, 0.88, 0.94), stripe) * (light * 0.85 + sl.rgb * 0.30) * (0.75 + 0.25 * (y - 2.75) / 0.3);
        } else if (ty < 0.14) {
            // roller shutter
            c = vec3(0.50, 0.52, 0.58) * light * ao * mix(0.86, 0.72 + 0.28 * step(0.35, fract(y * 5.5)), vis(0.18, fv));
        } else if (ty < 0.42) {
            // a bar: wooden front, a curtain over the door, a paper window
            float cx = uu - Lu * 0.5;
            c = vec3(0.34, 0.20, 0.13) * mix(0.86, 0.72 + 0.28 * step(0.3, fract(uu * 5.0)), vis(0.2, fu)) * (light + sl.rgb * 0.45) * ao;
            if (abs(cx) < 0.62 && y < 2.10) {
                if (y > 1.30) {
                    vec3 nor = mix(vec3(0.10, 0.13, 0.46), vec3(0.66, 0.10, 0.15), step(0.5, bt));
                    float slit = mix(0.9, step(0.10, fract(cx / 0.413 + 0.5)), vis(0.41, fu));
                    float crest = step(length(vec2(cx, y - 1.72)), 0.15);
                    c = mix(nor, vec3(0.92, 0.90, 0.86), crest) * (light * 0.9 + sl.rgb * 0.5) * slit;
                } else { c = sl.rgb * (0.80 + 0.55 * y / 1.3); glow = 0.30; }
            } else if (cx > 0.95 && uu < Lu - 0.45 && y > 0.95 && y < 2.05) {
                float lat = max(step(fract((cx - 0.95) / 0.33), 0.15), step(fract((y - 0.95) / 0.3667), 0.13)) * vis(0.33, fu);
                c = sl.rgb * 1.45 * (1.0 - 0.72 * lat); glow = 0.30 * (1.0 - lat);
            } else if (cx < -0.95 && uu > 0.50 && y > 0.25 && y < 1.45) {
                // menu board on an easel
                c = mix(vec3(0.10, 0.12, 0.10), vec3(0.80, 0.78, 0.70), 0.35 * step(0.5, fract(y * 6.0)) * vis(0.17, fv)) * (light + sl.rgb * 0.6);
            }
        } else {
            // glass front, or the open front of an arcade
            float arc = step(0.80, ty);
            float gx = uu - 0.22, gw = Lu - 0.44;
            if (y < 0.20 && arc < 0.5) c *= 0.6 * ao;
            else {
                c = room(vec2(gx, y), d, gw, sl.rgb, uid, arc, fu);
                glow = 0.22;
                if (arc < 0.5) {
                    float pane = gx / gw * 3.0, pf = fract(pane);
                    float pr = h2(vec2(floor(pane) + uid, 2.0));
                    // posters stuck on the glass, the light behind them
                    if (pr > 0.42 && abs(pf - 0.5) < 0.30 && y > 0.70 && y < 0.95 + 0.9 * pr) { c = mix(neon(pr * 9.0), vec3(1.0), 0.25) * (0.35 + 0.40 * sl.rgb); glow = 0.12; }
                    c = mix(c, vec3(0.09, 0.09, 0.13), cover(0.04, min(pf, 1.0 - pf) * gw / 3.0, fu));
                } else {
                    // bulbs chasing round the entrance
                    float e = min(min(gx, gw - gx), 2.75 - y);
                    if (e < 0.24) {
                        float run = mix(0.5, step(0.5, fract((gx - y) * 1.5 - u_time * 1.3)), vis(0.5, max(fu, fv)));
                        c = mix(uc * 0.25, mix(uc, vec3(1.0), 0.5), run); glow = 0.2 + 0.6 * run;
                    }
                }
            }
        }
    } else {
        // upper floors: each floor has its own tenant, so its windows share a light
        float ft = (y - 4.35) / 3.0, fl = floor(ft), fy = fract(ft);
        float nm = floor((Lb - 0.6) / (1.5 + 0.7 * b));
        float mw = (Lb - 0.6) / nm;
        float cu = (u - 0.3) / mw, ci = floor(cu), fx = fract(cu);
        float inx = step(0.0, cu) * step(cu, nm);
        float tr = h2(vec2(id * 3.0 + 11.0, fl));
        float wr = h2(vec2(ci + id * 17.0, fl + 5.0));
        float sharp = vis(mw, fu);
        float flats = step(0.36, bt) * step(bt, 0.68);
        vec3 tcol = tr < 0.55 ? vec3(0.78, 0.92, 1.0) : tr < 0.85 ? vec3(1.0, 0.76, 0.50) : mix(neon(tr * 37.0), vec3(1.0), 0.15);
        float lit = tr < 0.30 ? step(0.90, wr) : step(0.22, wr);
        float litAvg = tr < 0.30 ? 0.10 : 0.78;
        if (flats > 0.5) {
            tcol = mix(vec3(1.0, 0.72, 0.45), vec3(0.80, 0.90, 1.0), step(0.78, fract(wr * 5.3)));
            lit = step(0.52, wr); litAvg = 0.48;
        }
        c *= 0.84 + 0.30 * vnoise(vec2(u * 2.0 + id * 13.0, y * 0.35));     // weathering
        vec3 wall = c;
        vec2 wx = bt < 0.36 ? vec2(0.04, 0.96) : flats > 0.5 ? vec2(0.10, 0.90) : vec2(0.20, 0.80);
        vec2 wy = bt < 0.36 ? vec2(0.30, 0.84) : flats > 0.5 ? vec2(0.36, 0.86) : vec2(0.32, 0.80);
        float inwx = mix(wx.y - wx.x, step(wx.x, fx) * step(fx, wx.y), sharp);
        float win = inx * inwx * step(wy.x, fy) * step(fy, wy.y);
        float wv = (fy - wy.x) / (wy.y - wy.x);
        float blind = step(1.0 - 0.75 * fract(wr * 7.3), wv);          // a blind pulled part of the way down
        vec3 on = tcol * (0.55 + 0.45 * fract(wr * 3.1)) * mix(0.55 + 0.45 * wv, 0.60, blind);
        vec3 off = vec3(0.030, 0.035, 0.08) + AMB * 0.16 * wv + light * 0.04;
        float l2 = mix(litAvg, lit, sharp);
        on = mix(tcol * 0.62, on, sharp);

        if (flats > 0.5) {
            // balconies: a solid front, a shaded recess behind it
            if (fy < 0.36) {
                c = wall * 1.25 * (fy > 0.31 ? 1.25 : fy < 0.05 ? 0.55 : 1.0);
            } else c = wall * mix(0.62, 0.36, (fy - 0.36) / 0.64);
            if (inx > 0.5 && fx < 0.05 && mod(ci, 2.0) < 0.5 && sharp > 0.5) c = wall * 1.1;
        } else if (bt >= 0.68) {
            // punched windows, some with an air conditioner under them
            if (fy > wy.x - 0.04 && fy < wy.x && inwx > 0.5) c = wall * 1.3;
            if (sharp > 0.3 && h2(vec2(ci + id, fl + 9.0)) > 0.55 && inx > 0.5 && abs(fx - 0.5) < 0.22) {
                if (fy > 0.05 && fy < 0.22) {
                    c = vec3(0.56, 0.57, 0.60) * light;
                    if (length(vec2((fx - 0.5) * mw, (fy - 0.135) * 3.0)) < 0.18) c *= 0.35;
                } else if (fy <= 0.05) c = wall * 0.55;
            }
        } else if (tr > 0.62 && fy > 0.05 && fy < 0.23 && inx > 0.5) {
            // a lit strip of lettering under some floors
            float marks = step(0.45, h2(vec2(floor(u / 0.36), fl + id))) * step(abs(fy - 0.14), 0.05) * vis(0.36, fu);
            vec3 sc = neon(tr * 53.0);
            c = mix(sc * 0.85, vec3(0.06, 0.02, 0.12), marks); glow = 0.42;
        }
        if (win > 0.0) { c = mix(c, mix(off, on, l2), win); glow = mix(glow, 0.17 * l2, win); }
        // drain pipe down the corner
        c *= 1.0 - 0.45 * cover(0.05, abs(u - 0.16), fu);
        // parapet, sometimes with a neon tube along it
        if (height - y < 0.5) {
            c = alb * (AMB * 1.15 + light * 0.2); glow = 0.0;
            if (b > 0.62 && height - y > 0.12 && height - y < 0.34 && bridge < 0.5) { c = neon(h1(id * 7.3 + 4.0)); glow = 0.75; }
        }
    }
    return vec4(c, glow);
}

// The blank wall of a building that faces down the street. p.x is metres in from the street corner.
vec4 endwall(float k, float sd, vec2 p, float height, float nbh, float fp) {
    float id = k * 2.0 + sd + 40.0;
    float a = h1(id * 3.7 + 1.0), b = h1(id * 5.1 + 2.0), r = h1(id * 6.3 + 7.0);
    vec3 alb = wallAlbedo(a, b) * 0.9;
    vec3 light = AMB * (0.45 + 0.55 * smoothstep(1.0, 22.0, p.y)) + STREET * 0.35 * exp(-p.y * 0.10);
    light += shopLight(k * 4.0 + sd).rgb * 0.35 * exp(-p.x * 0.5 - max(p.y - 2.6, 0.0) * 0.3);
    // below the neighbour's roof this wall is the end of a dark alley
    light *= mix(0.55, 1.0, smoothstep(nbh - 0.3, nbh + 1.2, p.y));
    vec3 c = alb * light * (0.82 + 0.32 * vnoise(vec2(p.x * 0.7 + id * 5.0, p.y * 0.3)));
    float glow = 0.0;
    float banner = step(0.55, r) * step(16.0, height);
    if (banner > 0.5) {
        // a tall lit banner
        vec2 q = vec2((p.x - 1.0) / 2.0, (height - 1.2 - p.y) / 2.0);
        if (q.x > 0.0 && q.x < 1.0 && q.y > 0.0 && q.y < 4.0) {
            vec3 nc = neon(r * 23.0);
            float txt = mix(0.34, kanji(floor(r * 97.0) * 4.0 + floor(q.y), (vec2(q.x, fract(q.y)) - 0.10) / 0.80), vis(0.16, fp / 2.0));
            c = b > 0.5 ? mix(nc * 0.90, vec3(0.06, 0.02, 0.14), txt) : mix(vec3(0.94, 0.92, 0.86), nc * 0.5, txt);
            glow = 0.45 * (1.0 - txt);
        }
    } else {
        // a kitchen duct climbing the wall
        float dx = abs(p.x - 2.4);
        if (p.y < height - 1.5 && dx < 0.22 + fp * 0.5) c = mix(c, vec3(0.50, 0.52, 0.56) * light * (1.3 - 2.0 * dx), cover(0.22, dx, fp));
    }
    // stairwell windows, always lit
    float fy = fract((p.y - 4.35) / 3.0);
    if (p.y > 4.35 && p.y < height - 0.6 && abs(p.x - 5.6) < 0.45 && fy > 0.35 && fy < 0.75) { c = vec3(0.70, 0.90, 0.82) * 0.8; glow = 0.15; }
    c *= 1.0 - 0.40 * cover(0.06, abs(p.x - 0.5), fp);
    if (height - p.y < 0.5) c = alb * AMB * 1.15;
    return vec4(c, glow);
}

// A sign sticking out over the pavement, facing the viewer. p.x 0..1, p.y 0..n, y down.
vec4 blade(float id, vec2 p, float n, float fp) {
    vec3 nc = neon(h1(id * 11.3 + 3.0));
    vec3 n2 = neon(h1(id * 4.9 + 8.0));
    float style = h1(id * 2.3 + 5.0);
    float edge = step(min(min(p.x, 1.0 - p.x), min(p.y, n - p.y)), 0.075);
    vec2 q = (vec2(p.x, fract(p.y)) - 0.13) / 0.74;
    float txt = mix(0.38, kanji(floor(p.y) + (n < 3.0 ? floor(h1(id * 9.7) * 8.0) * 2.0 : 16.0 + floor(h1(id * 9.7) * 4.0) * 4.0), q), vis(0.17, fp));
    vec4 r;
    if (style > 0.60) {
        r = vec4(mix(nc, vec3(0.05, 0.0, 0.14), txt), 0.55 * (1.0 - txt));
        r = mix(r, vec4(n2, 0.8), edge);
    } else if (style > 0.22) {
        r = vec4(mix(nc * 0.12 + vec3(0.03, 0.0, 0.08), mix(nc, vec3(1.0), 0.55), txt), txt);
        r = mix(r, vec4(n2, 0.9), edge);
    } else {
        r = vec4(mix(vec3(0.96, 0.94, 0.88), nc * 0.55, txt), 0.45 * (1.0 - txt));
        r = mix(r, vec4(nc, 0.7), edge);
    }
    // some signs chase, some buzz
    float ph = h1(id * 6.1);
    if (ph > 0.75) r *= 0.55 + 0.45 * step(0.4, fract(p.y * 0.25 - u_time * 0.8));
    return r * buzz(id);
}

// A big board on a roof. p.x 0..4 characters across, p.y 0..1 down.
vec4 billboard(float id, vec2 p, float fp) {
    vec3 nc = neon(h1(id * 3.9 + 1.0));
    float style = h1(id * 7.1 + 2.0);
    float edge = step(min(min(p.x, 4.0 - p.x) * 1.0, min(p.y, 1.0 - p.y) * 1.25), 0.09);
    float txt = mix(0.36, kanji(floor(h1(id * 5.7) * 8.0) * 4.0 + floor(p.x), (vec2(fract(p.x), p.y) - vec2(0.08, 0.14)) / vec2(0.84, 0.72)), vis(0.17, fp));
    vec4 r = style > 0.5 ? vec4(mix(nc * 0.10 + vec3(0.03, 0.0, 0.08), mix(nc, vec3(1.0), 0.5), txt), 0.95 * txt)
                         : vec4(mix(mix(nc, vec3(1.0), 0.15), vec3(0.05, 0.0, 0.14), txt), 0.5 * (1.0 - txt));
    return mix(r, vec4(neon(h1(id * 2.1 + 4.0)), 0.8), edge);
}

// A drinks machine. p.x 0..1 across its front, p.y metres up.
vec4 vend(vec2 p, float id, float fp) {
    float r = h1(id * 9.3 + 2.0);
    vec3 body = r < 0.4 ? vec3(0.85, 0.10, 0.14) : r < 0.7 ? vec3(0.12, 0.30, 0.85) : vec3(0.88, 0.90, 0.92);
    if (p.y > 0.78 && p.y < 1.72 && abs(p.x - 0.5) < 0.42) {
        vec2 g = vec2(p.x * 6.0, (p.y - 0.78) / 0.313);
        float can = step(abs(fract(g.x) - 0.5), 0.30) * step(0.20, fract(g.y)) * vis(0.17, fp);
        return vec4(mix(vec3(0.90, 0.97, 1.0), neon(h2(floor(g) + id) * 4.0) * 0.9, can * 0.85), 0.50);
    }
    if (abs(p.y - 0.48) < 0.10 && abs(p.x - 0.5) < 0.32) return vec4(0.03, 0.03, 0.05, 0.0);
    return vec4(body * (0.45 + 0.25 * step(1.72, p.y)), 0.12);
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
    float sc = 0.93 + 0.12 * r3, away = step(0.0, -sd * -1.0);
    p /= sc; fp /= sc;
    float who = floor(r * 4.999) + 5.0 * away, ao = abs(off);
    // which of the three sides, and the picture narrowed as they turn; it is mirrored for those on our left
    float view = step(0.344, ao) + step(0.754, ao), gx = p.x * sd / sqrt(1.0 + ao * ao);
    vec3 tint = 0.5 + 0.5 * cos(6.2832 * (r5 * 1.7 + vec3(0.0, 0.33, 0.67)));      // their own colour, turned round for each use
    if (abs(who - 3.5) < 1.6 && abs(who - 3.5) > 1.4 && pair < 0.5) {
        // an umbrella: the shaft from the raised hand, the ribbed canopy lit from above and through
        float hx = (0.235 + 0.031 * view) * (1.0 - 2.0 * away);
        vec2 u = vec2(gx - hx * 0.55, p.y - 1.84);
        float rib = u.x / sqrt(max(0.31 - u.y * u.y * 2.9, 0.02)), sag = 0.035 * abs(sin(rib * 7.85));
        if (u.y > sag && dot(u * vec2(1.0, 1.75), u * vec2(1.0, 1.75)) < 0.31) {
            vec3 uc = mix(tint.gbr * 0.85 + 0.15, vec3(0.86, 0.90, 0.95), step(0.5, r4));
            return vec4(uc * (AMB * 0.9 + lc * 0.5 + 0.20) * (0.72 + 1.1 * u.y) * (1.0 - 0.28 * step(0.86, abs(cos(rib * 7.85))) * vis(0.12, fp)), 0.05);
        }
        if (abs(gx - mix(hx, hx * 0.55, clamp((p.y - 1.30) * 1.6, 0.0, 1.0))) < max(0.010, fp * 0.5) && p.y > 1.36 && u.y < 0.05) return vec4(AMB * 0.8, 0.0);
    }
    vec2 q = vec2(gx + 0.5, (1.86 - p.y) * 0.5);
    if (min(q.x, q.y) < 0.0 || max(q.x, q.y) >= 1.0) return vec4(-1.0);
    // the size that comes nearest to one texel for each sample
    float lv = fp < 0.022 ? 0.0 : fp < 0.044 ? 1.0 : fp < 0.088 ? 2.0 : 3.0;
    vec2 org = lv < 0.5 ? vec2(0.0) : lv < 1.5 ? vec2(64.0, 0.0) : lv < 2.5 ? vec2(64.0, 64.0) : vec2(80.0, 64.0);
    float cell = who * 60.0 + view * 20.0 + floor(fract(u_time * om / (sc * 6.2832) + r2 * 7.0) * 20.0);
    vec2 at = vec2(mod(cell, 21.0) * 96.0, 256.0 + floor(cell / 21.0 + 0.001) * 128.0) + org + floor(q * vec2(64.0, 128.0) * exp2(-lv)) + 0.5;
    vec3 t = texture2D(cogl_sampler1, at / vec2(2048.0, 3968.0)).rgb;
    float m = floor(t.g * 15.0 + 0.5);
    if (m < 0.5) return vec4(-1.0);
    if (m > 12.5) return vec4(-2.0);
    float suit = step(abs(who - 2.5), 2.6) * step(mod(who, 5.0), 0.5);
    vec3 c = vec3(0.92, 0.91, 0.88);                                             // white: shirts, paper bags, soles
    if (m < 1.5) c = mix(vec3(1.0, 0.80, 0.67), vec3(0.72, 0.50, 0.37), r4 * r4);
    else if (m < 2.5) c = r6 > 0.88 ? mix(tint.brg, vec3(0.8), 0.4) : r6 > 0.70 ? vec3(0.56, 0.34, 0.18) : vec3(0.15, 0.12, 0.15);
    // navy and charcoal suits; beige, cream, navy, or their own colour for everyone else
    else if (m < 3.5) c = suit > 0.5 ? (r5 < 0.5 ? vec3(0.20, 0.23, 0.42) : vec3(0.36, 0.36, 0.42)) : r5 < 0.22 ? vec3(0.80, 0.62, 0.42) : r5 < 0.40 ? vec3(0.90, 0.86, 0.76) : r5 < 0.52 ? vec3(0.22, 0.27, 0.52) : mix(tint, vec3(0.75), 0.36);
    else if (m < 4.5) c = mix(tint.gbr, vec3(0.8), 0.15);
    else if (m > 5.5 && m < 6.5) c = suit > 0.5 ? (r5 < 0.5 ? vec3(0.18, 0.21, 0.38) : vec3(0.32, 0.32, 0.38)) : r3 < 0.55 ? vec3(0.26, 0.34, 0.60) : r3 < 0.80 ? vec3(0.20, 0.19, 0.25) : vec3(0.76, 0.69, 0.56);
    else if (m > 6.5 && m < 7.5) c = r5 > 0.60 && suit < 0.5 ? c : vec3(0.22, 0.16, 0.16);
    else if (m > 7.5 && m < 8.5) c = vec3(0.12, 0.10, 0.12);
    else if (m > 8.5 && m < 9.5) c = r4 < 0.40 ? vec3(0.32, 0.24, 0.24) : r4 < 0.70 ? vec3(0.64, 0.40, 0.21) : tint.brg * 0.85;
    else if (m > 9.5) c = vec3(0.80, 0.22, 0.32);
    // lit by the sky and from the shop side, with an edge of light from the street behind
    vec3 light = (AMB * 0.95 + lc * clamp(0.62 + 1.7 * sd * p.x, 0.10, 1.05) + 0.10) * t.r * 1.75;
    return m > 10.5 ? vec4(0.62, 0.80, 1.0, 0.45) : vec4(c * light + t.b * mix(vec3(1.0, 0.25, 0.65), vec3(0.20, 0.85, 1.0), step(0.0, p.x)) * 0.42, 0.0);
}

// A car seen head on (front = 1) or from behind (front = 0)
vec4 car(vec2 p, float id, float front) {
    float ax = abs(p.x);
    if (p.y < 0.0 || p.y > 1.66 || ax > 0.97) return vec4(-1.0);
    float r = h1(id * 3.0 + 2.0);
    float taxi = step(0.50, h1(id * 5.0 + 1.0));
    vec3 bc = taxi > 0.5 ? mix(vec3(0.90, 0.64, 0.10), vec3(0.10, 0.42, 0.32), step(0.6, r)) : mix(neon(r), vec3(0.34, 0.32, 0.40), 0.62);
    vec3 amb = AMB * 0.9 + vec3(0.28, 0.20, 0.25) * (0.3 + 0.7 * smoothstep(0.2, 0.9, ax));
    if (taxi > 0.5 && ax < 0.15 && p.y > 1.47 && p.y < 1.62) return vec4(1.0, 0.90, 0.45, 0.8);
    if (p.y > 0.90 && p.y <= 1.47) {
        float hw = 0.80 - 0.20 * (p.y - 0.90) / 0.57;
        if (ax < hw) {
            float glass = step(ax, hw - 0.07) * step(p.y, 1.40) * step(0.96, p.y);
            // the glass mirrors the sky, with the heads of the people inside against it
            vec3 g = mix(vec3(0.04, 0.03, 0.10), vec3(0.46, 0.24, 0.52), smoothstep(0.96, 1.40, p.y));
            if (length(vec2(ax - 0.36, p.y - 1.12)) < 0.125) g *= 0.25;
            return vec4(mix(bc * amb * 1.5, g, glass), 0.0);
        }
        if (p.y < 1.07 && p.y > 0.95 && ax < 0.95) return vec4(bc * amb * 0.8, 0.0);    // mirrors
        return vec4(-1.0);
    }
    if (p.y > 0.20 && p.y <= 0.90 && ax < 0.86) {
        if (abs(p.y - 0.68) < 0.10 && ax > 0.46 && ax < 0.80) return front > 0.5 ? vec4(1.0, 0.97, 0.86, 1.0) : vec4(1.0, 0.08, 0.20, 0.9);
        if (abs(p.y - 0.40) < 0.075 && ax < 0.22) return vec4(0.80, 0.84, 0.76, 0.25 - 0.2 * front);
        if (front > 0.5 && abs(p.y - 0.67) < 0.085 && ax < 0.40) return vec4(0.03, 0.03, 0.06, 0.0);
        float sh = p.y < 0.33 ? 0.35 : 0.60 + 1.0 * smoothstep(0.55, 0.90, p.y);       // the bonnet catches the sky
        return vec4(bc * amb * sh, 0.0);
    }
    if (p.y <= 0.30 && ax > 0.50 && ax < 0.84) return vec4(0.02, 0.02, 0.04, 0.0);     // tyres
    return vec4(-1.0);
}

// The side of a train. p.x is metres back from its nose, p.y metres above the bridge parapet.
vec4 train(vec2 p) {
    float cf = fract(p.x / 20.0) * 20.0;
    if (cf < 0.3 || p.y < 0.55) return vec4(0.05, 0.05, 0.09, 0.0);
    if (p.y > 3.05) return vec4(vec3(0.20, 0.20, 0.27) * (p.y > 3.25 ? 0.0 : 1.0) + vec3(0.03, 0.03, 0.06), 0.0);
    vec3 body = vec3(0.56, 0.58, 0.66) * AMB * 1.5;
    if (p.y > 1.15 && p.y < 1.42) return vec4(0.20, 0.95, 0.62, 0.25);         // the line's colour
    float wf = fract(cf / 5.0) * 5.0;
    if (p.y > 1.60 && p.y < 2.55) {
        if (wf > 0.55 && wf < 3.50) {
            float head = step(0.5, h1(floor(p.x / 0.6) + 3.0)) * step(p.y, 2.05);
            return vec4(vec3(1.0, 0.95, 0.80) * (1.0 - 0.55 * head), 0.55);
        }
        if (abs(wf - 4.25) < 0.42 && abs(abs(wf - 4.25) - 0.21) < 0.15) return vec4(1.0, 0.95, 0.80, 0.5);    // door windows
    }
    return vec4(body, 0.0);
}

// A utility pole seen face on. p.x is metres towards the buildings, p.y up. Returns colour and coverage.
vec4 pole(vec2 p, float fp, out float glow) {
    glow = 0.0;
    vec3 lit = AMB * 0.9 + vec3(0.55, 0.36, 0.50) * exp(-p.y * 0.35);
    vec3 c = vec3(0.44, 0.42, 0.46) * lit * (0.75 + 1.2 * p.x);
    float a = 0.0;
    if (p.y < 9.7) {
        a = cover(0.13, abs(p.x), fp);
        if (p.y > 0.45 && p.y < 1.55) c = mix(vec3(0.42, 0.34, 0.07), mix(vec3(0.05), vec3(0.90, 0.72, 0.10), step(0.5, fract((p.y + p.x) * 2.3))), vis(0.22, fp)) * lit * 1.2;
    }
    // transformer
    if (abs(p.y - 7.3) < 0.55) { float b = cover(0.27, abs(p.x - 0.42), fp); if (b > a) { a = b; c = vec3(0.50, 0.52, 0.56) * AMB * (1.1 - p.x); } }
    // crossarms
    if (abs(p.x) < 1.0) { float b = max(cover(0.07, abs(p.y - 8.7), fp), cover(0.07, abs(p.y - 9.3), fp)); if (b > a) { a = b; c = vec3(0.26, 0.24, 0.30) * AMB; } }
    // street lamp reaching out over the road
    if (p.x < 0.0 && p.x > -1.5) { float b = cover(0.05, abs(p.y - 5.62), fp); if (b > a) { a = b; c = vec3(0.30, 0.28, 0.34) * AMB; } }
    float lh = cover(0.34, abs(p.x + 1.30), fp) * cover(0.10, abs(p.y - 5.46), fp);
    if (lh > 0.0) { c = mix(c, vec3(0.80, 1.0, 0.98), lh); glow = lh; a = max(a, lh); }
    return vec4(c, a);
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

    // railway bridge: the girder, the train on it, the underside as we pass beneath
    float zb = mod(9.0 - k0, BRIDGE) * L + 1.0;
    if (zb - ro.z < FAR + 10.0) {
        float t = (zb - ro.z) * iz;
        float y = YAT(t);
        if (t > 0.0 && y > 5.25 && y < 6.60) {
            float x = ro.x + rd.x * t, fp = PS * t;
            vec3 lit = AMB * 0.8 + vec3(0.55, 0.36, 0.50) * (0.50 - 0.25 * (y - 5.25));
            vec3 c = vec3(0.22, 0.52, 0.50) * lit * mix(1.0, 0.78 + 0.5 * step(fract(x / 1.5), 0.10), vis(0.4, fp));
            if (y > 6.47 || y < 5.36) c *= 1.5;
            if (abs(x) < 2.7 && y > 5.36 && y < 5.68) c = mix(vec3(0.05), vec3(0.95, 0.76, 0.10), mix(0.5, step(0.5, fract((x + y) * 1.5)), vis(0.33, fp))) * (lit + 0.25);
            col = vec4(c, 0.0); dist = t;
        }
        t = (zb + 2.2 - ro.z) * iz; y = YAT(t);
        if (t > 0.0 && t < dist && y > 6.60 && y < 10.0) {
            float x = mod(u_time * 11.0, 330.0) - 110.0 - (ro.x + rd.x * t);
            if (x > 0.0 && x < 80.0) { col = train(vec2(x, y - 6.60)); dist = t; }
        }
        t = tg < 1e8 ? (5.25 + ro.y) / ry2 : (rd.y > 1e-3 ? (5.25 - ro.y) / rd.y : -1.0);
        float z = ro.z + FOC * t - zb;
        if (t > 0.0 && t < dist && z > 0.0 && z < 7.0) {
            float fz = PS * t * 8.0;
            col = vec4(vec3(0.06, 0.07, 0.10) * (1.0 + 1.2 * step(fract(z / 1.4), 0.22) * vis(1.4, fz)), 0.0);
            if (abs(fract(z / 3.5 + 0.5) - 0.5) * 3.5 < 0.10 + fz * 0.5 && fract((ro.x + rd.x * t) / 3.0 + 0.25) < 0.5) col = vec4(0.75, 1.0, 0.88, 0.6);
            dist = t;
        }
    }

    // traffic keeps left: tail lights ahead of us, headlights coming on the right
    for (int i = 0; i < 4; i++) {
        float q = u_time * ((SPEED - (s < 0.0 ? 3.4 : -5.0)) / 34.0);
        float n = floor(q) + float(i);
        float t = ((float(i) - fract(q)) * 34.0 + 14.0 * h1(n * 1.7 + s)) * iz;
        if (t < 0.6 || t > dist) continue;
        vec4 c = car(vec2(ro.x + rd.x * t - s * LANE, YAT(t)), n + s * 20.0, sd);
        if (c.x >= 0.0) { col = c; dist = t; }
    }

    // people: one stream walks towards us on the left, another away on the right
    for (int i = 0; i < 8; i++) {
        float q = u_time * ((SPEED - (s < 0.0 ? -0.75 : 0.55)) / PSP);
        float n = floor(q) + float(i);
        float zr = (float(i) - fract(q)) * PSP + 5.0 * h1(n * 1.3 + s);
        float t = zr * iz;
        if (t < 2.0 || t > dist || h1(n * 2.1 + s * 5.0) < 0.25) continue;
        float px = s * (3.70 + 1.0 * h1(n * 4.7 + s)), y = YAT(t);
        // a foot out in front is seen a little below where they stand, on the ground nearer to us
        float yf = ro.y + rd.y * t, low = step(yf, 0.0) * step(-0.13, yf);
        vec2 p = vec2(ro.x + rd.x * t - px, low > 0.5 ? yf : y);
        // now and then two walk side by side
        float two = step(h1(n * 5.9 + s), 0.30), e = two * (p.x < 0.0 ? -1.0 : 1.0);
        p.x -= 0.36 * e;
        if (abs(p.x) > 0.9 || p.y > 2.5) continue;
        vec4 c = person(p, n + s * 50.0 + e * 0.25, (px - ro.x) / zr, s < 0.0 ? 4.45 : 3.26, shopLight((k0 * 2.0 + floor((ro.z + zr) / 4.5)) * 2.0 + sd).rgb * 0.8, s, PS * t, two);
        if (c.x > -1.5 && c.x < 0.0) continue;
        if (low > 0.5) t = min(t, tg * 0.999);
        float solid = step(0.0, c.x);
        if (solid > 0.5 && zr < 34.0) { col = c; dist = t; }
        else addOver(over, og, max(c.rgb, 0.0), 0.0, smoothstep(50.0, 36.0, zr) * mix(0.45, 1.0, solid), t, tg, fres);
    }

    for (int i = 0; i < CELLS; i++) {
        float z0 = float(i) * L;
        if ((z0 - ro.z) * iz > dist) break;
        float k = k0 + float(i);
        float id = k * 2.0 + sd + 40.0;
        float bridge = isBridge(k);
        float x0 = setback(id);
        float height = bheight(id, bridge);
        float Lb = L - gapOf(id);

        if (bridge < 0.5) {
            // hanging signs
            for (int j = 0; j < 2; j++) {
                float sid = id * 2.0 + float(j) + 300.0;
                vec4 g = bladeGeom(sid, float(j), height);
                float t = (z0 + g.x - ro.z) * iz;
                if (t < 0.5 || t > dist) continue;
                vec2 p = vec2((s * (ro.x + rd.x * t) - (x0 - g.z - 0.15)) / g.z, (g.w - YAT(t)) / g.z);
                if (s < 0.0) p.x = 1.0 - p.x;
                if (p.x > 0.0 && p.x < 1.0 && p.y > 0.0 && p.y < g.y) { col = blade(sid, p, g.y, PS * t / g.z); dist = t; }
            }
            // a board on the roof
            float t = (z0 + 0.6 - ro.z) * iz;
            if (h1(id * 6.9 + 3.0) > 0.50 && t > 0.5 && t < dist) {
                float cs = 1.35 + 0.9 * h1(id * 2.2 + 8.0);
                vec2 p = vec2((s * (ro.x + rd.x * t) - x0 - 0.4) / cs, (height + 0.3 - YAT(t)) / (cs * 1.25) + 1.0);
                if (s < 0.0) p.x = 4.0 - p.x;
                if (p.x > 0.0 && p.x < 4.0 && p.y > 0.0 && p.y < 1.0) { col = billboard(id, p, PS * t / cs); dist = t; }
            }
            // a drinks machine against the wall: its front, then the side towards us
            if (h1(id * 6.7 + 1.0) > 0.45) {
                float zv = z0 + Lb * 0.5 - 0.5;
                t = (x0 - 0.65 - s * ro.x) / ax;
                float z = ro.z + FOC * t - zv, y = YAT(t);
                if (t < dist && z > 0.0 && z < 1.0 && y < 1.85 && y > 0.0) { col = vend(vec2(s < 0.0 ? z : 1.0 - z, y), id, PS * t * FOC / ax); dist = t; }
                t = (zv - ro.z) * iz;
                float x = s * (ro.x + rd.x * t) - x0; y = YAT(t);
                if (t > 0.5 && t < dist && x < 0.0 && x > -0.65 && y < 1.85 && y > 0.0) { col = vec4(vend(vec2(0.0, 0.2), id, 1.0).rgb * 0.7, 0.0); dist = t; }
            }
        }

        // the building itself: its wall along the street, then the wall facing us
        float tx = (x0 - s * ro.x) / ax;
        float zz = ro.z + FOC * tx - z0, yy = YAT(tx);
        if (tx < dist && zz > 0.0 && zz < Lb && yy < height && yy > 0.0) {
            col = facade(k, s, zz, yy, height, Lb, vec3(s < 0.0 ? FOC : -FOC, tx < tg ? rd.y : ry2, ax), PS * tx * FOC / ax, PS * tx, bridge);
            dist = tx;
        }
        float tz = (z0 - ro.z) * iz;
        float xx = s * (ro.x + rd.x * tz) - x0; yy = YAT(tz);
        if (tz > 0.3 && tz < dist && xx > 0.0 && xx < 14.0 && yy < height && yy > 0.0) {
            col = endwall(k, sd, vec2(xx, yy), height, bheight(id - 2.0, isBridge(k - 1.0)), PS * tz);
            dist = tz;
        }

        // red paper lanterns either side of a bar's door
        for (int j = 0; j < 4; j++) {
            float hz = floor(float(j) * 0.5);
            float ty = h1(((k * 2.0 + hz) * 2.0 + sd) * 1.37 + 11.0);
            float t = (z0 + (hz + 0.5) * Lb * 0.5 + (mod(float(j), 2.0) - 0.5) * 1.9 - ro.z) * iz;
            if (ty < 0.14 || ty >= 0.42 || t < 0.5 || t > dist) continue;
            vec2 p = vec2(s * (ro.x + rd.x * t) - (x0 - 0.34), YAT(t) - 2.12);
            float d = length(p * vec2(1.0, 0.72));
            float a = cover(0.21, d, PS * t);
            if (a > 0.0) addOver(over, og, mix(vec3(1.0, 0.20, 0.24), vec3(1.0, 0.72, 0.42), 1.0 - d / 0.21) * (0.78 + 0.22 * step(0.4, fract(p.y * 9.0)) * vis(0.11, PS * t)), 0.7, a, t, tg, fres);
        }

        // a string of bulbs across the street
        float t = (z0 + 7.0 - ro.z) * iz;
        if (h1(k * 3.3 + 9.0) > 0.60 && bridge < 0.5 && t > 1.0 && t < dist) {
            float x = ro.x + rd.x * t, y = YAT(t) - (5.3 + 1.0 * h1(k) + 0.03 * x * x), fp = PS * t;
            if (abs(x) < W + 0.5 && y > -0.6 && y < 0.2) {
                float a = cover(0.14, length(vec2((fract(x / 0.95) - 0.5) * 0.95, y + 0.17)), fp);
                addOver(over, og, a > 0.0 ? neon(floor(x / 0.95) * 0.125 + k * 0.37 + floor(u_time * 1.2) * 0.125) : vec3(0.08, 0.05, 0.14), a > 0.0 ? 0.85 : 0.0, max(a, cover(0.02, abs(y), fp)), t, tg, fres);
            }
        }

        // utility pole at the far corner of every third plot
        t = (z0 + L - 0.2 - ro.z) * iz;
        if (mod(k + 2.0 * sd, 3.0) < 0.5 && t > 0.5 && t < dist) {
            vec2 p = vec2(s * (ro.x + rd.x * t) - POLE, YAT(t));
            if (p.x > -1.8 && p.x < 1.1 && p.y > 0.0 && p.y < 9.8) {
                float g;
                vec4 c = pole(p, PS * t, g);
                addOver(over, og, c.rgb, g, c.a, t, tg, fres);
            }
        }
    }

    // the wires strung from pole to pole
    float tw = (POLE - s * ro.x) / ax;
    float yw = YAT(tw);
    if (tw < dist && yw > 5.5 && yw < 9.5) {
        float f = fract(((ro.z + FOC * tw + 0.2) / L - 1.0 + mod(k0 + 2.0 * sd, 3.0)) / 3.0);
        float sag = 4.0 * f * (1.0 - f), fp = PS * tw;
        float a = cover(0.03, abs(yw - 9.3 + 0.35 * sag), fp) + cover(0.03, abs(yw - 8.7 + 0.45 * sag), fp)
                + cover(0.04, abs(yw - 7.0 + 0.60 * sag), fp) + cover(0.025, abs(yw - 6.5 + 0.50 * sag), fp);
        addOver(over, og, vec3(0.06, 0.035, 0.10), 0.0, min(a, 1.0), tw, tg, fres);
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
            puddle = smoothstep(0.46, 0.60, pn + 0.22 * smoothstep(1.7, 2.9, apx) - 0.05);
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
        float x0 = setback(id);
        float fx = PS * tg, fz = PS * tg * FOC / (-rd.y);

        // light from the shops on this side, blended from one shop to the next
        float gq = zl / 4.5 - 0.5;
        float J = k0 * 2.0 + floor(gq);
        vec3 light = mix(shopGlow(J, sd, apx), shopGlow(J + 1.0, sd, apx), smoothstep(0.15, 0.85, fract(gq)));
        zl -= kk * L;
        // sky light, less of it against the walls and under the railway
        float zb = mod(9.0 - k, BRIDGE) * L + 1.0 - zl;
        float under = smoothstep(-1.0, 0.8, -zb) * smoothstep(8.0, 6.2, -zb);
        vec3 amb = (AMB * 0.62 + STREET * 0.40) * (0.40 + 0.60 * smoothstep(0.0, 1.4, x0 - apx)) * (1.0 - 0.75 * under);
        light += vec3(0.60, 0.85, 0.72) * 0.30 * under;
        // street lamps, one side then the other
        for (int i = 0; i < 2; i++) {
            float ss = float(i);
            float dz = (fract(((zl + 0.2) / L - 1.0 + mod(k + 2.0 * ss, 3.0)) / 3.0 + 0.5) - 0.5) * 3.0 * L, dx = p.x - (ss * 2.0 - 1.0) * (POLE - 1.3);
            float f = 1.0 / (1.0 + (dz * dz + dx * dx) / 26.0);
            light += vec3(0.62, 0.88, 0.90) * 0.95 * f * sqrt(f);
        }
        // the drinks machine
        if (h1(id * 6.7 + 1.0) > 0.45 && isBridge(k) < 0.5) {
            float dz = zl - (L - gapOf(id)) * 0.5, dx = x0 - 1.0 - apx;
            light += vec3(0.80, 0.94, 1.0) * 0.85 * exp(-(dz * dz + dx * dx) * 0.45);
        }
        float shadow = 1.0;
        vec3 alb;
        if (apx < KERB) {
            // headlights reaching towards us, tail lights, and the dark under each car
            float v = sg < 0.0 ? 3.4 : -5.0;
            float q = u_time * ((SPEED - v) / 34.0), fq = fract(q), m = floor(zr / 34.0 + fq);
            for (int i = 0; i < 2; i++) {
                float mm = m + float(i);
                float dz = (mm - fq) * 34.0 + 14.0 * h1((floor(q) + mm) * 1.7 + sg) - zr;
                float dx = p.x - sg * LANE, w = 0.9 + 0.13 * dz;
                if (dz > 0.0) light += sg < 0.0 ? vec3(1.0, 0.06, 0.14) * 0.9 * exp(-dz * 0.55 - dx * dx * 0.7)
                                                : vec3(1.0, 0.95, 0.80) * 2.6 * smoothstep(0.0, 1.5, dz) * exp(-dz * 0.15 - dx * dx / (w * w));
                else shadow *= 1.0 - 0.85 * smoothstep(-4.6, -3.6, dz) * smoothstep(0.25, -0.15, dz) * smoothstep(1.15, 0.80, abs(dx));
            }
            alb = vec3(0.060, 0.055, 0.075) * (0.75 + 0.5 * pn);
            float paint = max(cover(0.06, apx, fx) * step(fract(zl / 4.5 + 0.1), 0.55), cover(0.06, abs(apx - 2.70), fx));
            // zebra crossing
            if (abs(mod(k, 7.0) - 3.0) < 0.5 && zl > 2.6 && zl < 6.0 && apx < 2.55) paint = step(fract(p.x / 0.9 + 0.25), 0.5);
            alb = mix(alb, vec3(0.50, 0.50, 0.56), paint * (0.75 + 0.25 * pn));
        } else {
            // the dark at people's feet
            float v = sg < 0.0 ? -0.75 : 0.55;
            float q = u_time * ((SPEED - v) / PSP), fq = fract(q), m = floor(zr / PSP + fq);
            for (int i = 0; i < 2; i++) {
                float mm = m - float(i), n = floor(q) + mm;
                float dz = (mm - fq) * PSP + 5.0 * h1(n * 1.3 + sg) - zr;
                float dx = abs(p.x - sg * (3.70 + 1.0 * h1(n * 4.7 + sg))) - 0.33 * step(h1(n * 5.9 + sg), 0.30);
                shadow *= 1.0 - 0.62 * step(0.25, h1(n * 2.1 + sg * 5.0)) * exp(-(dx * dx + dz * dz * 2.5) * 7.0);
            }
            // paving slabs, the yellow guide strip for the blind, the kerb stones
            alb = vec3(0.21, 0.19, 0.24) * mix(1.0, 0.82 + 0.36 * h2(floor(p / 0.6)), vis(0.6, max(fx, fz)));
            alb = mix(alb, vec3(0.46, 0.34, 0.06), cover(0.15, abs(apx - 3.72), fx));
            alb = mix(alb, vec3(0.34, 0.33, 0.37), step(apx, KERB + 0.17 + fx * 0.5));
        }
        vec3 c3 = alb * (light + amb) * shadow + c.rgb * fres * (1.0 - og.y) * (0.80 + 0.6 * c.a);
        c = vec4(fog(c3, tg * FOC, 0.0), c.a * 0.30 * fres * (1.0 - og.y));
    }
    return vec4(over.rgb + (1.0 - over.a) * c.rgb, og.x + (1.0 - over.a) * c.a);
}
