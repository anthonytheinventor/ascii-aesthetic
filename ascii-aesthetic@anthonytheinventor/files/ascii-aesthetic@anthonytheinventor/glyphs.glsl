// Pass 3: full resolution. Looks up the cell's glyph and inks it, over a dim wash of its colour.
// With u_plain at 1 there is no wash: the characters stand on black. Left unset it is 0.
uniform vec2 u_cells;
uniform float u_dim;
uniform float u_plain;

vec4 glyphs(vec2 uv) {
    vec2 p = uv * u_cells;
    vec2 cell = floor(p), f = p - cell;
    vec4 c = src((cell + 0.5) / u_cells);
    float g = floor(c.a * 255.0 + 0.5);
    float ink = texture2D(cogl_sampler1, (vec2(mod(g, 16.0), floor(g / 16.0)) + f) / vec2(16.0, 6.0)).r;
    vec3 wash = src(uv).rgb;
    vec3 pen = min(c.rgb * 1.12, 1.0);
    // with no wash the characters carry all the light: lift the dim ones and keep their hue
    float top = max(pen.r, max(pen.g, pen.b));
    pen = mix(pen, pen * (pow(top, 0.4) / max(top, 0.001)), u_plain);
    vec3 col = mix((wash * wash * 0.42 + vec3(0.012, 0.004, 0.030)) * (1.0 - u_plain), pen, ink);
    return vec4(col * u_dim, 1.0);
}
