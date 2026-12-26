// Draws the people of the mall and the two streets for tools/make_people.py: one figure in three dimensions, in metres, feet at
// y = 0 and facing -z. pose() puts it in mid-stride, standing or sitting, body() is the distance to it, and main()
// walks a ray to it from a camera 4 m away at eye height.
// Out: red = how brightly it is lit (over 1.6), green = what it is made of (over 15), blue = neon along its edge.
#version 330
in vec2 uv; out vec4 o;
uniform float u_ph, u_am, u_sit, u_tab, u_yaw, u_off, u_warm;
uniform float g_fem, g_vol, g_len, g_open, g_tee, g_skirt, g_bag;
// city clothes: a coat to the knee, a knitted hat, a scarf, a suit and tie, a backpack, a briefcase or tote for the bag,
// no stripe on the top, a quilted jacket; u_arm = 1 a phone, 2 an umbrella, 3 a paper cup in the raised right hand
uniform float u_coat, u_hat, u_scarf, u_suit, u_pack, u_case, u_plain, u_puff, u_arm;
float g_m;
// The joints, as height and depth: how far out they sit is the same for everyone. xy is the left side, zw the right.
vec4 b_kn, b_an, b_to, b_el, b_wr;
float b_up;              // what puts the lower foot on the floor

float sdE(vec3 p, vec3 r) { float a = length(p / r), b = length(p / (r * r)); return a * (a - 1.0) / max(b, 1e-3); }
float limb(vec3 p, vec3 a, vec3 b, float ra, float rb) { vec3 q = p - a, d = b - a; float h = clamp(dot(q, d) / max(dot(d, d), 1e-4), 0.0, 1.0); return length(q - d * h) - mix(ra, rb, h); }
float smin(float a, float b, float k) { float h = max(k - abs(a - b), 0.0) / k; return min(a, b) - h * h * k * 0.25; }

// am is the reach of the stride (0 stands still), sit = 1 on a chair, tab = 1 with the arms on a table
void pose(float ph, float am, float sit, float tab) {
    float sp = sin(ph), cp = cos(ph), w = am * 2.8;
    vec2 a = vec2(-sp, sp), b = vec2(-cp, cp);        // left, right
    vec2 th = mix(am * a + 0.04, vec2(1.45), sit), sh = th - mix(0.08 + w * (0.80 * max(b, 0.0) + 0.22 * max(-a, 0.0)), 1.50 - 0.25 * a, sit);
    vec2 ky = 0.92 - 0.42 * cos(th), kz = -0.42 * sin(th), ay = ky - 0.42 * cos(sh), az = kz - 0.42 * sin(sh);
    vec2 ft = (0.75 * min(sh + 0.12, 0.0) + 0.35 * max(sh, 0.0)) * (1.0 - sit);           // heel up behind, toe up in front
    vec2 ty = ay - 0.040 + 0.15 * sin(ft), tz = az - 0.150 * cos(ft);
    vec2 held = step(0.5, vec2(-1.0, 1.0) * g_bag);          // the arm with the bag hardly swings
    vec2 ua = mix(-1.05 * am * a * (1.0 - 0.7 * held) + 0.03, vec2(0.30 + 0.40 * tab), sit), fa = ua + mix(0.16 + w * (0.20 + 0.25 * max(-a, 0.0)) * (1.0 - held), vec2(0.95), sit);
    if (u_arm > 0.5) { ua.y = 0.30; fa.y = u_arm > 1.5 && u_arm < 2.5 ? 2.5 : 1.95; }
    vec2 ey = 1.385 - 0.271 * cos(ua), ez = 0.015 - 0.271 * sin(ua), wy = ey - 0.245 * cos(fa), wz = ez - 0.245 * sin(fa);
    b_kn = vec4(ky.x, kz.x, ky.y, kz.y); b_an = vec4(ay.x, az.x, ay.y, az.y); b_to = vec4(ty.x, tz.x, ty.y, tz.y);
    b_el = vec4(ey.x, ez.x, ey.y, ez.y); b_wr = vec4(wy.x, wz.x, wy.y, wz.y);
    b_up = 0.085 - min(ay.x, ay.y);
}

// The distance to the figure, and in g_m which part of it is nearest: 1 legs, 2 shoes, 3 skirt, 4 body, 5 sleeves, 6 skin, 7 hair, 8 bag.
// The two sides are mirrored: this measures against the arm and leg of one side only, and at() asks for both.
float body(vec3 p, bool rt) {
    float s = rt ? 1.0 : -1.0, d = 9.0, q;
    p.x *= s;
    g_m = 1.0;
    if (p.y < 1.16) {
        vec3 kn = vec3(0.090, rt ? b_kn.zw : b_kn.xy), an = vec3(0.078, rt ? b_an.zw : b_an.xy), to = vec3(0.103, rt ? b_to.zw : b_to.xy);
        q = smin(limb(p, vec3(0.080, 0.90, 0.0), kn, 0.087, 0.060), limb(p, kn, an + vec3(0.0, 0.02, 0.0), 0.062, 0.045), 0.03);
        q = smin(q, sdE(p - mix(kn, an, 0.28) - vec3(0.0, 0.0, 0.022), vec3(0.050, 0.11, 0.048)), 0.03);       // the calf
        d = smin(q, sdE(p - vec3(0.0, 0.93, 0.012), vec3(0.148 + 0.010 * g_fem, 0.125, 0.116)), 0.035);
        vec3 he = an + vec3(0.0, -0.040, 0.025);
        q = min(limb(p, he, to, 0.044, 0.037), limb(p, he, an + vec3(0.0, 0.01, 0.0), 0.043, 0.040));
        if (q < d) { d = q; g_m = 2.0; }
        if (g_skirt > 0.5) {
            q = max((length(p.xz * vec2(1.0, 1.15)) - mix(0.240, 0.158, smoothstep(0.56, 0.98, p.y))) * 0.85, max(0.56 - p.y, p.y - 1.0));
            if (q < d) { d = q; g_m = 3.0; }
        }
        if (u_coat > 0.5) {
            q = max((length(p.xz * vec2(1.0, 1.2)) - mix(0.228, 0.168, smoothstep(0.50, 0.98, p.y))) * 0.8, max(0.50 - p.y, p.y - 1.02));
            if (q < d) { d = q; g_m = 9.0; }
        }
    } else d = p.y - 1.02;
    if (p.y > 0.24) {
        float sh = 0.012 * (1.0 - g_fem);
        vec3 el = vec3(0.225 + sh, rt ? b_el.zw : b_el.xy), wr = vec3(0.212 + sh, rt ? b_wr.zw : b_wr.xy);
        if (s * g_bag > 0.5) {
            vec3 e = p - wr - vec3(0.015, -0.34, 0.0);
            vec2 k = vec2(length(vec2(e.z, (e.y - 0.155) * 0.62)) - 0.060, abs(e.x) - 0.020);
            float hd = max(length(k) - 0.006, 0.155 - e.y);
            e = abs(e) - mix(vec3(0.055, 0.155, 0.125), vec3(0.040, 0.140, 0.180), u_case);
            q = min(hd, length(max(e, 0.0)) + min(max(e.x, max(e.y, e.z)), 0.0));
            if (q < d) { d = q; g_m = 8.0; }
        }
        // the body: hips, waist, chest; loose and gathered at the hem, unless it is a T-shirt
        float y = p.y;
        float r = 0.012 * u_puff + mix(0.150, 0.172 - 0.016 * g_tee, smoothstep(0.975, 1.06, y)) + (0.012 + sh) * smoothstep(1.10, 1.34, y);
        r = r * (1.0 - 0.72 * smoothstep(1.34, 1.50, y)) + 0.004 * sin(y * 62.0 + p.x * 21.0) * smoothstep(1.24, 1.12, y);
        q = max((length(vec2(p.x, (p.z - 0.006) * 1.40)) - r) * 0.72, max(0.965 - y, y - 1.475));
        vec3 so = vec3(0.162 + sh, 1.392, 0.012);
        float slim = 0.012 * g_tee, dn = min(limb(p, so, el, 0.065 - 0.5 * slim, 0.052 - slim), limb(p, el, wr, 0.052 - slim, 0.040 - slim));
        float tr = smin(q, dn, 0.035);
        if (tr < d) { d = tr; g_m = dn < q ? 5.0 : 4.0; }
        vec3 dir = (wr - el) * 4.0;
        q = sdE(p - wr - dir * 0.055, vec3(0.022, 0.046, 0.036));
        q = smin(q, limb(p, wr + dir * 0.03 + vec3(0.0, 0.0, -0.02), wr + dir * 0.075 + vec3(-0.012, 0.0, -0.036), 0.011, 0.009), 0.015);       // thumb
        if (q < d) { d = q; g_m = 6.0; }
        if (u_arm > 0.5 && s > 0.0) {
            vec3 e = p - wr - vec3(-0.015, 0.100, -0.045);
            q = u_arm < 1.5 ? length(max(abs(e) - vec3(0.034, 0.066, 0.006), 0.0)) - 0.004 : u_arm < 2.5 ? 9.0 : max(length(e.xz) - 0.036 - 0.10 * e.y, abs(e.y) - 0.060) * 0.9;
            if (q < d) { d = q; g_m = 12.0; }
        }
        if (u_pack > 0.5) {
            q = length(max(abs(p - vec3(0.0, 1.215, 0.200)) - vec3(0.105, 0.165, 0.050), 0.0)) - 0.032;
            if (q < d) { d = q; g_m = 11.0; }
        }
        if (u_scarf > 0.5) {
            q = length(vec2(length(p.xz - vec2(0.0, 0.012)) - 0.072, p.y - 1.462)) - 0.037;
            if (s > 0.0) q = smin(q, limb(p, vec3(0.045, 1.44, -0.105), vec3(0.055, 1.17, -0.142), 0.028, 0.032), 0.02);
            if (q < d) { d = q; g_m = 10.0; }
        }
        if (y > 1.18) {
            // neck, skull, jaw, nose
            vec3 h = p - vec3(0.0, 1.585, -0.005);
            q = smin(sdE(h - vec3(0.0, 0.020, 0.010), vec3(0.070, 0.088, 0.088)), sdE(h - vec3(0.0, -0.040, -0.024), vec3(0.046 + 0.5 * sh, 0.064, 0.056)), 0.04);
            q = smin(q, length(h - vec3(0.0, -0.082, -0.050)) - 0.013, 0.03);                             // chin
            q = smin(q, sdE(h - vec3(0.036, -0.018, -0.050), vec3(0.022, 0.018, 0.018)), 0.02);          // cheekbones
            q = -smin(-q, length(h - vec3(0.030, 0.010, -0.098)) - 0.013, 0.014);                        // eye sockets
            q = smin(q, limb(h, vec3(0.0, 0.012, -0.078), vec3(0.0, -0.020, -0.093), 0.006, 0.009), 0.012);
            q = smin(q, limb(p, vec3(0.0, 1.53, 0.022), vec3(0.0, 1.40, 0.030), 0.046 + 0.5 * sh, 0.054), 0.02);
            if (q < d) { d = q; g_m = 6.0; }
            // hair: the crown and a fringe, down the back, and for her at both sides
            float v = g_vol, l = g_len;
            q = sdE(h - vec3(0.0, 0.050, 0.022), vec3(0.084 + 0.022 * v, 0.076 + 0.018 * v, 0.092 + 0.016 * v));
            q = smin(q, sdE(h - vec3(0.0, -0.010 - 0.055 * l, 0.066 + 0.018 * v), vec3(0.074 + 0.046 * v, 0.070 + 0.080 * l, 0.040 + 0.026 * v)), 0.04);
            q = smin(q, sdE(h - vec3(0.0, 0.074, -0.062), vec3(0.064, 0.020 + 0.010 * v, 0.030)), 0.03);
            if (g_fem + v > 0.8) q = smin(q, sdE(h - vec3(0.072 + 0.018 * v, -0.022 - 0.050 * l, 0.026), vec3(0.024 + 0.030 * v, 0.070 + 0.085 * l, 0.046 + 0.024 * v)), 0.04);
            q = (q + 0.0060 * v * sin(h.x * 95.0 + 2.0 * sin(h.y * 40.0)) * sin(h.y * 70.0) * sin(h.z * 80.0 + 1.0)) * 0.8;
            if (q < d) { d = q; g_m = 7.0; }
            if (u_hat > 0.5) {
                q = max(sdE(h - vec3(0.0, 0.050, 0.006), vec3(0.101, 0.100, 0.124)), 0.030 - h.y);
                q = min(q, max(length((h.xz - vec2(0.0, 0.004)) * vec2(1.0, 0.84)) - 0.107, abs(h.y - 0.046) - 0.020));
                if (q < d) { d = q; g_m = 10.0; }
            }
        } else d = min(d, max(1.30 - y, 0.10));
    } else d = min(d, 0.40 - p.y);
    return d;
}


// What the part m is made of at p, which faces n: x = 1 skin, 2 hair, 3 top, 4 its trim, 5 white, 6 trousers, 7 shoes,
// 8 dark, 9 skirt or bag, 10 lips, 11 a lit phone; y = its own shading
vec2 stuff(vec3 p, float m, vec3 n) {
    float ax = abs(p.x), front = step(n.z, 0.1);
    float quilt = 1.0 - u_puff * 0.34 * pow(abs(cos(p.y * 42.0)), 6.0);
    if (m > 8.5) {
        if (m < 9.5) return vec2(3.0, quilt * (1.0 - 0.45 * front * step(ax, 0.007)));
        if (m < 10.5) return vec2(4.0, 0.92 + 0.14 * sin(p.y * 170.0) * step(p.y, 1.55));
        if (m < 11.5) return vec2(9.0, 1.0 - 0.35 * step(abs(p.y - 1.27), 0.007));
        return u_arm > 2.5 ? vec2(p.y > b_wr.z + 0.145 ? 8.0 : 5.0, 1.0) : vec2(11.0, 1.0);
    }
    if (m < 1.5) {
        if (g_skirt > 0.5 && p.y > 0.60) return vec2(9.0, 0.9);
        if (g_skirt > 0.5) return p.y < 0.40 && u_warm > 0.5 ? vec2(4.0, 0.90 + 0.12 * sin(p.y * 220.0)) : vec2(1.0, 1.06);
        if (p.y > 0.955) return ax < 0.022 && front > 0.5 ? vec2(5.0, 0.9) : vec2(8.0, 1.6);
        float worn = 0.5 + 0.5 * sin(p.x * 61.0 + 3.0 * sin(p.y * 23.0)) * sin(p.y * 37.0 + 2.0 * sin(p.x * 31.0));
        float kn = p.x > 0.0 ? b_kn.z : b_kn.x, seam = front * step(0.84, p.y) * step(ax, 0.004);
        return vec2(6.0, (0.86 + 0.20 * worn + 0.08 * smoothstep(0.08, 0.0, abs(p.y - kn))) * (1.0 - 0.10 * (0.5 + 0.5 * sin(p.y * 80.0 + p.x * 50.0)) * smoothstep(0.12, 0.0, min(abs(p.y - 0.84), abs(p.y - kn)))) * (1.0 - 0.3 * seam));
    }
    if (m < 2.5) return p.y < 0.026 + min(p.x > 0.0 ? b_an.z : b_an.x, 9.0) - 0.085 ? vec2(5.0, 0.85) : vec2(7.0, 1.0);
    if (m < 3.5) return vec2(9.0, 0.90 + 0.14 * sin(atan(p.z, p.x) * 26.0));
    if (m < 5.5) {
        float torso = 5.0 - m;
        if (g_tee > 0.5 && m > 4.5 && length(vec3(ax, p.yz) - vec3(0.165, 1.392, 0.012)) > 0.19) return vec2(1.0, 1.0);
        if (u_pack * torso * front > 0.5 && p.y > 1.15 && abs(ax - 0.112) < 0.017) return vec2(9.0, 0.8);
        if (u_suit * torso * front > 0.5) {
            float v = (p.y - 1.17) * 0.30;
            if (ax < v) return ax < 0.019 ? vec2(4.0, 1.0) : vec2(5.0, 1.0);
            if (ax < v + 0.035 && p.y > 1.12) return vec2(3.0, 1.45);        // the lapels
        }
        float op = 0.028 + 0.062 * smoothstep(1.02, 1.42, p.y);
        if (g_open * torso * front > 0.5) {
            if (ax < op) return vec2(5.0, 1.0 - 0.30 * smoothstep(op - 0.016, op, ax));
            if (ax < op + 0.028 && p.y > 1.25) return vec2(4.0, 1.15);        // the turned-back collar
        }
        if (u_puff > 0.5) return vec2(3.0, quilt * (1.0 - 0.45 * torso * front * step(ax, 0.007)));
        if (g_tee + u_plain < 0.5 && abs(p.y - 1.215 - 0.10 * ax * torso) < 0.032) return vec2(4.0, 1.0);        // a band across the chest and sleeves
        if (torso > 0.5 && p.y < 1.02 && g_tee + u_suit + u_coat < 0.5) return vec2(3.0, 0.78 + 0.12 * sin(atan(p.x, -p.z) * 70.0));
        return vec2(3.0, 1.0);
    }
    if (m < 6.5) {
        vec3 h = p - vec3(0.0, 1.585, -0.005);
        float hx = abs(h.x);
        if (h.y > -0.11 && h.z < -0.02) {
            if (length(vec2((hx - 0.031) * 0.72, h.y - 0.007)) < 0.0105) return length(vec2(hx - 0.031, h.y - 0.007)) < 0.0095 ? vec2(8.0, 0.7) : vec2(5.0, 1.0);
            if (abs(h.y - 0.0185 + 6.0 * (hx - 0.031) * (hx - 0.031)) < 0.0035 && abs(hx - 0.032) < 0.018) return vec2(8.0, 0.6);
            if (abs(h.y - 0.036 + 5.0 * (hx - 0.034) * (hx - 0.034)) < 0.0045 && abs(hx - 0.034) < 0.020) return vec2(2.0, 0.55);
            if (length(vec2(h.x * 0.42, h.y + 0.052)) < 0.0095) return vec2(g_fem > 0.5 ? 10.0 : 1.0, abs(h.y + 0.052) < 0.002 ? 0.5 : g_fem > 0.5 ? 1.0 : 0.74);
        }
        return vec2(1.0, 1.0);
    }
    if (m < 7.5) return vec2(2.0, 0.92 + 0.24 * sin(p.x * 200.0 + 8.0 * sin(p.y * 45.0)) * sin(p.y * 90.0 + 5.0 * sin(p.x * 60.0)));
    float yb = p.y - (p.x > 0.0 ? b_wr.z : b_wr.x) + 0.34;
    return yb > 0.158 ? vec2(8.0, 1.0) : u_case > 0.5 ? vec2(9.0, yb > 0.07 && yb < 0.085 ? 0.6 : 1.0) : vec2(abs(yb) < 0.055 ? 9.0 : 5.0, 1.0);
}

float at(vec3 p) {
    p.y -= b_up;
    float a = body(p, true), m = g_m, b = body(p, false);
    if (a < b) g_m = m;
    return min(a, b);
}

void main() {
    pose(u_ph, u_am, u_sit, u_tab);
    // the sprite is 1 m wide and 2 m high, from 0.14 m under the floor, because a foot in front is seen lower; its rays start 4 m in front, turned round the figure by u_yaw
    vec3 q = vec3(uv.x - 0.5 + u_off, 1.86 - uv.y * 2.0, 0.0), e = vec3(0.0, 1.6, -4.0), d = normalize(q - e);
    float cy = cos(u_yaw), sy = sin(u_yaw);
    mat2 R = mat2(cy, sy, -sy, cy);
    vec3 ro = e, rd = d, key = normalize(vec3(-0.50, 0.62, -0.75));
    ro.xz = R * ro.xz; rd.xz = R * rd.xz; key.xz = R * key.xz;
    float t = 3.0, near = 9.0, dist = 9.0, m = 0.0;
    for (int i = 0; i < 160; i++) {
        dist = at(ro + rd * t); near = min(near, dist);
        if (dist < 0.0008) { m = g_m; break; }
        t += max(dist, 0.0008) * 0.7;
        if (t > 5.2) break;
    }
    if (m < 0.5) { o = vec4(0.0, near < 0.035 ? 13.0 / 15.0 : 0.0, 0.0, 1.0); return; }
    vec3 p = ro + rd * t;
    vec2 k = vec2(1.0, -1.0) * 0.0015;
    vec3 n = normalize(k.xyy * at(p + k.xyy) + k.yyx * at(p + k.yyx) + k.yxy * at(p + k.yxy) + k.xxx * at(p + k.xxx));
    float occ = 1.0, sh = 1.0;
    for (int i = 1; i < 6; i++) { float h = 0.03 * float(i); occ -= 0.9 * max(h - at(p + n * h), 0.0) / float(i); }
    occ = clamp(0.45 + 0.55 * occ, 0.0, 1.0);
    float tt = 0.02;
    for (int i = 0; i < 40; i++) { float h = at(p + n * 0.004 + key * tt); sh = min(sh, clamp(0.5 + 9.0 * h / tt, 0.0, 1.0)); tt += clamp(h, 0.01, 0.06); if (tt > 0.9) break; }
    vec3 pb = p; pb.y -= b_up;
    vec2 st = stuff(pb, m, n);
    // skylight from above and in front, the shops from both sides
    float side = dot(n.xz, R * vec2(1.0, 0.0)), face = -dot(n.xz, R * vec2(0.0, 1.0));
    float light = 0.60 + 0.16 * n.y + 0.62 * clamp(dot(n, key), 0.0, 1.0) * mix(0.35, 1.0, sh) + 0.14 * clamp(side * 0.6 + face * 0.6, 0.0, 1.0);
    if (m == 7.0) light += 0.35 * pow(clamp(dot(reflect(rd, n), key), 0.0, 1.0), 10.0) * sh;
    float rim = pow(clamp(1.0 + dot(n, rd), 0.0, 1.0), 3.0) * occ;
    o = vec4(clamp(st.y * light * occ / 1.6, 0.0, 1.0), st.x / 15.0, rim, 1.0);
}
