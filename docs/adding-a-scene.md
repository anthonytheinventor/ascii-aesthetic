# Adding a scene

A scene is one GLSL file. This page explains how to write it, how to list it in the settings and how to make its animation. The [README](../README.md#add-a-scene) gives the test order. Follow it before you lock the screen with a new scene, because a heavy shader can hang an older graphics chip and freeze the desktop.

## 1. Write the shader

Create `ascii-aesthetic@anthonytheinventor/files/ascii-aesthetic@anthonytheinventor/scenes/my-scene.glsl` with this function:

```glsl
uniform float u_time;
uniform float u_aspect;

vec4 scene(vec2 uv) {
    vec3 color = vec3(uv, 0.5 + 0.5 * sin(u_time));
    float glow = 0.0;
    return vec4(color, glow);
}
```

- `uv` runs from 0 to 1. Its y axis points down.
- The first three numbers of the result set the color. The fourth sets how strongly the point glows, from 0 to 1.

The scene can read these inputs:

| Input | What it holds |
|---|---|
| `u_time` | The time in seconds. Every scene must declare and use it. |
| `u_aspect` | The width of the picture divided by its height. Declare it if you use it. |
| `cogl_sampler1` | The sheet of sign lettering. The extension declares it for you. |

The lettering comes from `signs.png`. To use your own sheet, save it as `scenes/my-scene.png`.

## 2. Choose what drifts through the air

Cherry blossom drifts through a scene by default. To change it, put one of these lines in the scene file:

| Line | Effect |
|---|---|
| `// drift: snow` | Snow |
| `// drift: quiet snow` | Thicker snow that falls almost straight down |
| `// drift: leaves` | Autumn leaves |
| `// drift: summer` | Floating seeds |
| `// drift: none` | Clear air |

## 3. List it in the settings

Add the scene to the `scene` options in `ascii-aesthetic@anthonytheinventor/files/ascii-aesthetic@anthonytheinventor/settings-schema.json`:

```json
"My Scene": "my-scene"
```

The Windows screensaver takes its list of scenes from the same file and from the `scenes` folder. Run `python tools/make_windows.py` again to put the new scene into it.

"Random Each Time" finds the file by itself. To let people leave the scene out, add a switch next to the others in the playlist:

```json
"play-my-scene": {
    "type": "switch",
    "description": "My Scene",
    "default": true,
    "tooltip": "Turn off to leave this scene out. With every scene off, all of them play"
}
```

## 4. Test it

Run the three tests in the [README](../README.md#add-a-scene), in order: the software preview, `gputest.py` and `picture_check.py`.

On Intel graphics, `compile_check.py` gives you an early hint. It compiles the scene without drawing it and prints the size of the result. Look for `0:0 spills:fills`.

```sh
SCENE=my-scene uv run --with moderngl tools/compile_check.py
```

When the tests pass, copy the extension into place again, log out and log back in.

## 5. Make its animation

This tool makes the looping pictures in the README. The processor does the drawing.

```sh
SCENE=my-scene uv run --with moderngl,pillow,numpy tools/make_animation.py docs/my-scene.webp --start 20
```

`--start` sets the time in seconds where the animation begins. Try a few times with `preview.py` first, and pick the best one. The scenes in the README have their start times in the tool, so they need no `--start`.

## Lettering and icon

These tools redraw the picture files. Each one names its command in its first line.

| Tool | What it draws | Font |
|---|---|---|
| `make_atlas.py` | `glyphs.png` and `signs.png` | JetBrains Mono, Noto Sans CJK JP |
| `make_detroit_atlas.py` | Detroit's signs | DejaVu Sans Bold |
| `make_trees_atlas.py` | The coffee shop's sign in the Tunnel of Trees | DejaVu Sans Bold |
| `make_drive_atlas.py` | The signs on the Scenic Drive | DejaVu Sans Bold |
| `make_mall_atlas.py` | The shop signs in the 1980s Mall | DejaVu Sans Bold |
| `make_people.py` | The people in the mall, Tokyo and Detroit, as 3D figures in every step of their walk | |
| `make_car.py` | The inside of the car in the Back Seat, modelled in 3D | |
| `make_icon.py` | The icon | JetBrains Mono |
