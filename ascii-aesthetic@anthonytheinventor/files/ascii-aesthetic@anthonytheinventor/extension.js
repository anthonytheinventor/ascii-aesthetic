// Shows an ASCII-art scene in place of the lock screen's darkened wallpaper.
//
// Three nested actors, each with a shader. Clutter paints an actor that has an off-screen effect
// into a texture of the actor's own unscaled size, then draws that texture through the effect's
// shader. So the scale on each actor sets how many pixels the shader inside it has to fill:
//   scene  (2x3 samples per character) -> cells (1 pixel per character) -> glyphs (full resolution)
//
// The lock screen keeps its wallpaper in an actor named screenShieldBackground. When a wallpaper is
// added there, a scene goes on top of it. When the wallpapers are gone, so is the scene. Nothing else
// in the lock screen is touched: no function is replaced, and the password box is left alone.
//
// Files are read without blocking the desktop. The screen is black until they are ready, and then the
// scene fades in. If anything here fails, the normal wallpaper is shown instead.

const Clutter = imports.gi.Clutter;
const Cogl = imports.gi.Cogl;
const Cinnamon = imports.gi.Cinnamon;
const GdkPixbuf = imports.gi.GdkPixbuf;
const Gio = imports.gi.Gio;
const GLib = imports.gi.GLib;
const GObject = imports.gi.GObject;
const Main = imports.ui.main;
const Settings = imports.ui.settings;

const DEFAULT_SCENE = 'tokyo';
const CELL_W = 6, CELL_H = 12;   // size of a character in glyphs.png
const DIM_UNLOCK = 0.38;         // brightness behind the password box

// Clutter makes the off-screen texture 3 pixels larger than the actor, with 2 of them at the top left
// (_clutter_actor_box_enlarge_for_effects). Each pass must undo that or the characters don't line up.
const PADDING = `
uniform vec2 u_size;
vec4 src(vec2 p) { return texture2D(cogl_sampler0, (p * u_size + 2.0) / (u_size + 3.0)); }
`;

// Runs in front of every scene: a band of the picture slips sideways for a moment, like a worn tape
const TAPE = `
uniform float u_glitch;
float tape_hash(float n) { n = fract(mod(n, 4096.0) * 0.1031); n *= n + 33.33; n *= n + n; return fract(n); }
vec2 tape(vec2 uv) {
    float band = tape_hash(floor(u_time / 7.0) + 3.0);
    if (u_glitch > 0.5 && fract(u_time / 7.0) < 0.035 && abs(uv.y - band) < 0.07)
        uv.x += (tape_hash(floor(uv.y * 64.0) * 17.0 + floor(u_time * 14.0)) - 0.5) * 0.10;
    return uv;
}
`;

let dir = null;
let uuid = null;
let settings = null;
let options = {};        // filled in from the settings window, see settings-schema.json
let power = null;        // UPower, which knows whether the computer runs on battery
let loading = null;      // cancels what enable() started
let layer = null;        // the lock screen's wallpaper actor
let layerSignals = [];   // pairs of an object and a signal on it
let show = null;         // what is on the lock screen now
let scenes = new Set();

// Call one of Gio's asynchronous functions and wait for its result
function finish(start, end) {
    return new Promise((resolve, reject) => {
        start((source, result) => {
            try {
                resolve(end(source, result));
            } catch (e) {
                reject(e);
            }
        });
    });
}

async function readFile(name, cancellable) {
    let file = Gio.File.new_for_path(`${dir}/${name}`);
    let [, bytes] = await finish(done => file.load_contents_async(cancellable, done),
        (_, result) => file.load_contents_finish(result));
    return new TextDecoder().decode(bytes);
}

async function loadTexture(name, cancellable) {
    let file = Gio.File.new_for_path(`${dir}/${name}`);
    let stream = await finish(done => file.read_async(GLib.PRIORITY_DEFAULT, cancellable, done),
        (_, result) => file.read_finish(result));
    let picture = await finish(done => GdkPixbuf.Pixbuf.new_from_stream_async(stream, cancellable, done),
        (_, result) => GdkPixbuf.Pixbuf.new_from_stream_finish(result));
    stream.close_async(GLib.PRIORITY_DEFAULT, null, null);
    return Cogl.Texture.new_from_data(picture.get_width(), picture.get_height(),
        Cogl.TextureFlags.NO_ATLAS | Cogl.TextureFlags.NO_SLICING,
        picture.get_has_alpha() ? Cogl.PixelFormat.RGBA_8888 : Cogl.PixelFormat.RGB_888,
        Cogl.PixelFormat.RGBA_8888_PRE, picture.get_rowstride(), picture.read_pixel_bytes().toArray());
}

const Pass = GObject.registerClass({
    GTypeName: `AsciiAestheticPass_${GLib.get_monotonic_time()}`,
}, class Pass extends Cinnamon.GLSLEffect {
    setup(texture, filter, inputFilter, uniforms) {
        let pipeline = this.get_pipeline();
        // Write the shader's result as it is: the alpha channel carries data between passes
        pipeline.set_blend('RGBA = ADD(SRC_COLOR, 0)');
        this._inputFilter = inputFilter;
        if (texture) {
            pipeline.set_layer_texture(1, texture);
            pipeline.set_layer_filters(1, filter, filter);
            pipeline.set_layer_wrap_mode(1, Cogl.PipelineWrapMode.CLAMP_TO_EDGE);
        }
        this._uniforms = {};
        for (let name in uniforms)
            this.set(name, uniforms[name]);
    }

    set(name, values) {
        this._uniforms[name] ??= this.get_uniform_location(name);
        this.set_uniform_float(this._uniforms[name], values.length, values);
    }

    vfunc_paint_target(...args) {
        this.get_pipeline().set_layer_filters(0, this._inputFilter, this._inputFilter);
        this.get_pipeline().set_layer_wrap_mode(0, Cogl.PipelineWrapMode.CLAMP_TO_EDGE);
        super.vfunc_paint_target(...args);
    }
});

// GLSLEffect keeps one shader per class, so each pass and each scene needs its own
let classes = {};

function passClass(file, source, call, extra = '') {
    classes[file] ??= GObject.registerClass({
        GTypeName: `AsciiAesthetic_${file.replace(/\W/g, '_')}_${GLib.get_monotonic_time()}`,
    }, class extends Pass {
        vfunc_build_pipeline() {
            this.add_glsl_snippet(Cinnamon.SnippetHook.FRAGMENT, PADDING + source + extra,
                `vec2 uv = (cogl_tex_coord_in[0].st * (u_size + 3.0) - 2.0) / u_size;
                 cogl_color_out = (uv == clamp(uv, 0.0, 1.0)) ? ${call} : vec4(0.0);`, true);
        }
    });
    return classes[file];
}

// Every file in the scenes folder
async function listFiles(cancellable) {
    let folder = Gio.File.new_for_path(`${dir}/scenes`);
    let files = await finish(done => folder.enumerate_children_async('standard::name', Gio.FileQueryInfoFlags.NONE,
        GLib.PRIORITY_DEFAULT, cancellable, done), (_, result) => folder.enumerate_children_finish(result));
    let names = [];
    for (;;) {
        let some = await finish(done => files.next_files_async(100, GLib.PRIORITY_DEFAULT, cancellable, done),
            (_, result) => files.next_files_finish(result));
        if (some.length === 0)
            break;
        names.push(...some.map(info => info.get_name()));
    }
    files.close_async(GLib.PRIORITY_DEFAULT, null, null);
    return names;
}

function chooseScene(names) {
    if (options.scene === 'random') {
        // the playlist: every scene that has no "play-<name>" switch, or has it on
        let playlist = names.filter(name => settings.settingsData?.[`play-${name}`]?.value !== false);
        if (playlist.length > 0)
            names = playlist;
        return names[GLib.random_int_range(0, names.length)];
    }
    return names.includes(options.scene) ? options.scene : DEFAULT_SCENE;
}

// Everything a scene needs from the disk
async function loadScene(cancellable) {
    let files = await listFiles(cancellable);
    let name = chooseScene(files.filter(file => file.endsWith('.glsl')).map(file => file.slice(0, -5)));
    // a scene can bring its own sheet of lettering, scenes/<name>.png
    let signs = files.includes(`${name}.png`) ? `scenes/${name}.png` : 'signs.png';
    let [scene, cells, glyphs, signSheet, glyphSheet] = await Promise.all([
        readFile(`scenes/${name}.glsl`, cancellable), readFile('cells.glsl', cancellable), readFile('glyphs.glsl', cancellable),
        loadTexture(signs, cancellable), loadTexture('glyphs.png', cancellable)
    ]);
    return { name, scene, cells, glyphs, signSheet, glyphSheet };
}

class Scene {
    constructor(isAwake, monitor, files) {
        this._isAwake = isAwake;
        this._name = files.name;
        // What drifts through the air: a line such as "// drift: snow" in the scene, or else cherry blossom
        let drift = files.scene.match(/^\/\/ drift: (none|snow|leaves|quiet snow|summer)$/m);
        this._drift = drift ? { none: 0, snow: 2, leaves: 3, 'quiet snow': 4, summer: 5 }[drift[1]] : 1;
        // whole character sizes on high-resolution screens
        let size = Math.max(1, Math.round(monitor.height / 900));
        let cols = Math.ceil(monitor.width / (CELL_W * size));
        let rows = Math.ceil(monitor.height / (CELL_H * size));

        this.actor = new Clutter.Actor({
            width: monitor.width, height: monitor.height,
            clip_to_allocation: true, reactive: false
        });
        this._glyphs = new Clutter.Actor({ width: cols, height: rows, scale_x: CELL_W * size, scale_y: CELL_H * size });
        this._cells = new Clutter.Actor({ width: cols * 2, height: rows * 3, scale_x: 1 / 2, scale_y: 1 / 3 });
        this._scene = new Clutter.Actor({ width: cols * 2, height: rows * 3 });
        this.actor.add_child(this._glyphs);
        this._glyphs.add_child(this._cells);
        this._cells.add_child(this._scene);

        const { LINEAR, NEAREST } = Cogl.PipelineFilter;
        this._fxScene = new (passClass(`scenes/${files.name}.glsl`, files.scene, 'scene(tape(uv))', TAPE))();
        this._fxScene.setup(files.signSheet, LINEAR, NEAREST,
            { u_size: [cols * 2, rows * 3], u_aspect: [cols * CELL_W / (rows * CELL_H)] });
        this._fxCells = new (passClass('cells.glsl', files.cells, 'cells(uv)'))();
        this._fxCells.setup(null, null, LINEAR, { u_size: [cols * 2, rows * 3], u_cells: [cols, rows] });
        this._fxGlyphs = new (passClass('glyphs.glsl', files.glyphs, 'glyphs(uv) * cogl_color_in.a'))();
        this._fxGlyphs.setup(files.glyphSheet, NEAREST, LINEAR, { u_size: [cols, rows], u_cells: [cols, rows], u_dim: [0] });
        // the last pass follows the lock screen's opacity, so the picture fades in and out with it
        this._fxGlyphs.get_pipeline().set_blend('RGBA = ADD(SRC_COLOR, DST_COLOR * (1 - SRC_COLOR[A]))');
        this._scene.add_effect(this._fxScene);
        this._cells.add_effect(this._fxCells);
        this._glyphs.add_effect(this._fxGlyphs);

        this._dim = 0;   // fades in
        this._time = GLib.random_double_range(0, 3000);
        this._last = GLib.get_monotonic_time();
        this._frames = 0;
        this._timer = 0;
        this._idle = 0;
        this._timeline = new Clutter.Timeline({ duration: 1000, repeat_count: -1 });
        this._timeline.connect('new-frame', () => this._onRefresh());
        this._draw();
        this.actor.connect('destroy', () => this._stop());
        scenes.add(this);
        this._setMode();
        this._modeCheck = GLib.timeout_add_seconds(GLib.PRIORITY_DEFAULT, 2, () => {
            this._setMode();
            return GLib.SOURCE_CONTINUE;
        });
    }

    // Follow the screen refresh when plugged in, and a timer on battery, which lets the processor rest
    _setMode() {
        let onBattery = power?.get_cached_property('OnBattery')?.get_boolean() ?? false;
        let fps = onBattery ? options.fpsBattery : options.fpsPlugged;
        if (onBattery === this._onBattery && fps === this._fps)
            return;
        this._logRate();
        this._onBattery = onBattery;
        this._fps = fps;
        this._next = GLib.get_monotonic_time();
        if (this._timer)
            GLib.source_remove(this._timer);
        this._timer = 0;
        if (onBattery) {
            this._timeline.stop();
            this._schedule();
        } else {
            this._timeline.start();
        }
    }

    // Skip refreshes when the wanted rate is lower than the screen's
    _onRefresh() {
        let now = GLib.get_monotonic_time();
        if (this._idle) {
            this._timeline.stop();   // the idle callback in _draw starts it again
            return;
        }
        if (now + 4000 < this._next)
            return;
        this._next = Math.max(this._next + 1e6 / this._fps, now);
        this._draw();
    }

    // Aim at fixed points in time, so that the time spent drawing doesn't slow the rate down
    _schedule() {
        let now = GLib.get_monotonic_time();
        this._next = Math.max(this._next + 1e6 / this._fps, now);
        this._timer = GLib.timeout_add(GLib.PRIORITY_DEFAULT, Math.round((this._next - now) / 1000), () => {
            this._timer = 0;
            if (!this._idle)
                this._draw();
            this._schedule();
            return GLib.SOURCE_REMOVE;
        });
    }

    // Cinnamon loads the lock screen's clock when it has nothing else to do. On a slow computer an
    // animation can take all the time there is, so each frame waits until Cinnamon has been idle.
    _draw() {
        if (!this._idle) {
            this._idle = GLib.idle_add(GLib.PRIORITY_DEFAULT_IDLE + 10, () => {
                this._idle = 0;
                if (!this._onBattery && !this._timeline.is_playing())
                    this._timeline.start();
                return GLib.SOURCE_REMOVE;
            });
        }
        this._frames++;
        let now = GLib.get_monotonic_time();
        let seconds = (now - this._last) / 1e6;
        this._last = now;
        this._time += seconds * options.speed / 100;
        this._fxScene.set('u_time', [this._time]);
        this._fxScene.set('u_glitch', [options.glitch ? 1 : 0]);
        this._fxCells.set('u_time', [this._time]);
        this._fxCells.set('u_petals', [options.petals ? this._drift : 0]);
        let target = options.brightness / 100 * (this._isAwake() ? DIM_UNLOCK : 1);
        this._dim += (target - this._dim) * Math.min(1, seconds * 7);
        this._fxGlyphs.set('u_dim', [this._dim]);
        this._fxGlyphs.set('u_plain', [options.asciiOnly ? 1 : 0]);
        this._fxCells.set('u_plain', [options.asciiOnly ? 1 : 0]);
        this._scene.queue_redraw();
    }

    _logRate() {
        let now = GLib.get_monotonic_time();
        if (this._onBattery !== undefined) {
            let seconds = (now - this._modeStart) / 1e6;
            global.log(`ASCII Aesthetic: ${(this._frames / seconds).toFixed(1)} fps over ${seconds.toFixed(0)} s ` +
                       `(${this._onBattery ? 'battery' : 'plugged in'}, set to ${this._fps}, scene ${this._name})`);
        }
        this._frames = 0;
        this._modeStart = now;
    }

    _stop() {
        if (!scenes.delete(this))
            return;
        this._logRate();
        this._timeline.stop();
        GLib.source_remove(this._modeCheck);
        if (this._timer)
            GLib.source_remove(this._timer);
        this._timer = 0;
        if (this._idle)
            GLib.source_remove(this._idle);
        this._idle = 0;
    }
}

// The scenes on all monitors, above the wallpapers
class Show {
    constructor() {
        this._cancellable = new Gio.Cancellable();
        this.actor = new Clutter.Actor({ name: 'asciiAesthetic', reactive: false });
        this.actor.connect('destroy', () => {
            this._cancellable.cancel();
            if (show === this)
                show = null;
        });
        this._covers = Main.layoutManager.monitors.map(monitor => {
            let cover = new Clutter.Actor({
                x: monitor.x, y: monitor.y, width: monitor.width, height: monitor.height,
                background_color: new Clutter.Color({ red: 0, green: 0, blue: 0, alpha: 255 }), reactive: false
            });
            this.actor.add_child(cover);
            return [monitor, cover];
        });
        layer.add_child(this.actor);
        this._start().catch(e => this._fail(e));
    }

    async _start() {
        let files = await loadScene(this._cancellable);
        if (this._cancellable.is_cancelled())
            return;
        let shield = layer.get_parent();
        for (let [monitor, cover] of this._covers)
            cover.add_child(new Scene(() => shield.isAwake?.() ?? false, monitor, files).actor);
        // the wallpaper is fully covered, so don't spend GPU time on it
        for (let wallpaper of wallpapers())
            wallpaper.hide();
    }

    _fail(e) {
        if (this._cancellable.is_cancelled())
            return;
        global.logError(`ASCII Aesthetic: showing the normal background instead: ${e}\n${e.stack}`);
        this.actor.hide();
        for (let [, cover] of this._covers)
            cover.destroy_all_children();
        for (let wallpaper of wallpapers())
            wallpaper.show();
    }
}

function wallpapers() {
    return layer.get_children().filter(actor => actor !== show?.actor);
}

function onAdded(actor) {
    if (actor.name === 'asciiAesthetic')
        return;
    show ??= new Show();
    layer.set_child_above_sibling(show.actor, null);
}

function onRemoved() {
    if (show && wallpapers().length === 0)
        show.actor.destroy();
}

// Some drivers lose their textures when the computer sleeps
function onTexturesLost() {
    if (!show)
        return;
    show.actor.destroy();
    show = new Show();
}

function findLayer() {
    let group = global.stage.get_children().find(actor => actor.name === 'screenShieldGroup');
    return group?.get_first_child()?.get_children().find(actor => actor.name === 'screenShieldBackground') ?? null;
}

function init(metadata) {
    dir = metadata.path;
    uuid = metadata.uuid;
}

function enable() {
    settings = new Settings.ExtensionSettings(options, uuid);
    for (let [key, name] of [['scene', 'scene'], ['speed', 'speed'], ['brightness', 'brightness'],
        ['petals', 'petals'], ['glitch', 'glitch'], ['ascii-only', 'asciiOnly'], ['fps-plugged', 'fpsPlugged'], ['fps-battery', 'fpsBattery']])
        settings.bind(key, name);

    let cancellable = loading = new Gio.Cancellable();
    finish(done => Gio.DBusProxy.new_for_bus(Gio.BusType.SYSTEM, Gio.DBusProxyFlags.DO_NOT_AUTO_START, null,
        'org.freedesktop.UPower', '/org/freedesktop/UPower', 'org.freedesktop.UPower', cancellable, done),
    (_, result) => Gio.DBusProxy.new_for_bus_finish(result)).then(proxy => {
        if (!cancellable.is_cancelled())
            power = proxy;
    }).catch(() => {});   // only used to slow down on battery

    layer = findLayer();
    if (layer) {
        layerSignals = [[layer, layer.connect('actor-added', (_, actor) => onAdded(actor))],
            [layer, layer.connect('actor-removed', onRemoved)],
            [global.display, global.display.connect('gl-video-memory-purged', onTexturesLost)]];
        // under X11, Cinnamon can restart while the screen is locked
        if (layer.get_n_children() > 0)
            show = new Show();
    } else {
        global.logWarning('ASCII Aesthetic: Cinnamon\'s own lock screen is not in use, so there is nothing to show');
    }
    return Callbacks;
}

// Called by the button in the settings window
const Callbacks = {
    showNow() {
        Main.screensaverController.lockScreen(false);
    }
};

function disable() {
    loading?.cancel();
    loading = null;
    for (let [object, id] of layerSignals)
        object.disconnect(id);
    layerSignals = [];
    if (show) {
        for (let wallpaper of wallpapers())
            wallpaper.show();
        show.actor.destroy();
    }
    for (let scene of [...scenes])
        scene._stop();
    layer = null;
    power = null;
    settings?.finalize();
    settings = null;
}
