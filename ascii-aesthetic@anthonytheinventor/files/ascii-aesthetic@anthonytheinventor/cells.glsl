// Pass 2: one pixel per character. Reads the 2x3 samples of each cell and picks a glyph.
// rgb = colour, a = glyph number / 255. Glyphs 0-63 are shapes (one bit per sample),
// 64-79 run from empty to dense.
uniform float u_time;
uniform vec2 u_cells;
uniform float u_petals;
uniform float u_plain;   // 1 = ASCII only: no wash behind the characters, see glyphs.glsl. Left unset it is 0.

float c_hash(vec2 p) { vec3 q = fract(vec3(mod(p, 4096.0).xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float c_lum(vec3 c) { return max(dot(c, vec3(0.30, 0.55, 0.15)), 0.72 * max(c.r, max(c.g, c.b))); }

vec4 cells(vec2 uv) {
    vec2 cell = floor(uv * u_cells);
    vec2 sub = 1.0 / (u_cells * vec2(2.0, 3.0));
    vec2 org = cell / u_cells + sub * 0.5;

    vec3 s0 = src(org).rgb;
    vec3 s1 = src(org + sub * vec2(1.0, 0.0)).rgb;
    vec3 s2 = src(org + sub * vec2(0.0, 1.0)).rgb;
    vec3 s3 = src(org + sub * vec2(1.0, 1.0)).rgb;
    vec3 s4 = src(org + sub * vec2(0.0, 2.0)).rgb;
    vec3 s5 = src(org + sub * vec2(1.0, 2.0)).rgb;
    float l0 = c_lum(s0), l1 = c_lum(s1), l2 = c_lum(s2), l3 = c_lum(s3), l4 = c_lum(s4), l5 = c_lum(s5);
    float mn = min(min(min(l0, l1), min(l2, l3)), min(l4, l5));
    float mx = max(max(max(l0, l1), max(l2, l3)), max(l4, l5));

    // neon bloom, gathered from the glowing samples around the cell
    vec3 bloom = vec3(0.0);
    vec2 mid = (cell + 0.5) / u_cells, asp = vec2(1.0, u_cells.x * 0.5 / u_cells.y) / u_cells.x;
    for (int i = 0; i < 14; i++) {
        float f = float(i) + 0.5, a = f * 2.39996;
        vec4 b = src(mid + vec2(cos(a), sin(a)) * asp * sqrt(f) * 1.9);
        bloom += b.rgb * b.a;
    }
    bloom /= 14.0;

    vec3 col;
    float g;
    if (mx - mn > 0.17 && mx > 0.22) {
        float th = mix(mn, mx, 0.5);
        vec3 b0 = vec3(step(th, l0), step(th, l1), step(th, l2)), b1 = vec3(step(th, l3), step(th, l4), step(th, l5));
        col = (s0 * b0.x + s1 * b0.y + s2 * b0.z + s3 * b1.x + s4 * b1.y + s5 * b1.z) / max(dot(b0 + b1, vec3(1.0)), 1.0);
        g = dot(b0, vec3(1.0, 2.0, 4.0)) + dot(b1, vec3(8.0, 16.0, 32.0));
    } else {
        col = (s0 + s1 + s2 + s3 + s4 + s5) / 6.0;
        float l = clamp(c_lum(col) * 1.12, 0.0, 1.0);
        // without the wash, dim places need denser characters to stay readable
        l = pow(l, mix(0.80, 0.36, u_plain)) * 15.0 + (c_hash(cell) - 0.5) * 0.9;
        g = 64.0 + clamp(floor(l + 0.5), 0.0, 15.0);
        // the glyph carries part of the shading, so lift the ink colour
        col *= 1.0 + 0.55 * (1.0 - l / 15.0);
    }
    col += bloom * 0.85;

    // cherry blossom (u_petals 1), snow (2), autumn leaves (3), quiet snow (4) or summer seed fluff (5) drifting across
    // quiet snow falls almost straight down, with more flakes
    float quiet = step(3.5, u_petals) * step(u_petals, 4.5), fluff = step(4.5, u_petals);
    for (int i = 0; i < 2; i++) {
        float sz = 13.0 + 9.0 * float(i);
        vec2 p = cell + u_time * mix(vec2(3.0 + 1.6 * float(i), -2.1 - 0.9 * float(i)), vec2(0.9 + 0.4 * float(i), -5.6 - 2.1 * float(i)), quiet);
        // seed fluff: few, floating sideways with a slow rise and fall
        p = mix(p, cell + vec2(u_time * (1.9 + 0.9 * float(i)), 2.5 * sin(u_time * 0.23 + 2.0 * float(i)) - 0.35 * u_time), fluff);
        vec2 k = floor(p / vec2(sz * 2.0, sz));
        float r = c_hash(k + 31.0 * float(i));
        vec2 at = floor((k + 0.15 + 0.7 * vec2(r, fract(r * 7.7))) * vec2(sz * 2.0, sz) + vec2(2.5 * sin(u_time * 1.1 + r * 40.0), 0.0));
        if (u_petals > 0.5 && r > 0.45 - 0.35 * quiet + 0.33 * fluff && floor(p) == at) { col = u_petals > 2.5 && u_petals < 3.5 ? mix(vec3(1.0, 0.22, 0.12), vec3(1.0, 0.80, 0.22), fract(r * 13.0)) : fluff > 0.5 ? vec3(1.0, 0.98, 0.88) : u_petals > 1.5 ? vec3(0.80, 0.88, 1.0) : mix(vec3(1.0, 0.62, 0.84), vec3(1.0, 0.86, 0.95), fract(r * 13.0)); g = 80.0 + floor(fract(r * 5.0 + u_time * 0.4) * 4.0); }
    }
    return vec4(min(col, 1.0), g / 255.0);
}
