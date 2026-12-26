// Pass 3: full resolution. Looks up the cell's glyph and inks it, over a dim wash of its colour.
uniform vec2 u_cells;
uniform float u_dim;

vec4 glyphs(vec2 uv) {
    vec2 p = uv * u_cells;
    vec2 cell = floor(p), f = p - cell;
    vec4 c = src((cell + 0.5) / u_cells);
    float g = floor(c.a * 255.0 + 0.5);
    float ink = texture2D(cogl_sampler1, (vec2(mod(g, 16.0), floor(g / 16.0)) + f) / vec2(16.0, 6.0)).r;
    vec3 wash = src(uv).rgb;
    vec3 col = mix(wash * wash * 0.42 + vec3(0.012, 0.004, 0.030), min(c.rgb * 1.12, 1.0), ink);
    return vec4(col * u_dim, 1.0);
}
