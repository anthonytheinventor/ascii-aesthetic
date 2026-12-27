<div align="center">

<img src="ascii-aesthetic@anthonytheinventor/files/ascii-aesthetic@anthonytheinventor/icon.png" width="112" alt="ASCII Aesthetic icon">

# ASCII Aesthetic

**An animated lock screen for the Cinnamon desktop, and a screensaver for Windows.**

Lock your computer or let it rest, and visit a city street, a forest road, a 1980s mall, a hidden waterfall, a lake under the northern lights, the back seat on a rainy drive home, a dune at sunset, a giant solar system or an enchanted forest.<br>
Your graphics chip draws every scene live from colored text characters.

[Scenes](#scenes) · [Install](#install) · [Windows](#windows) · [Settings](#settings) · [How it works](#how-it-works) · [Add a scene](#add-a-scene)

</div>

## Scenes

Each scene starts at a random point and goes on without end. Click a picture to see the characters up close.

<table>
  <tr>
    <td width="50%" valign="top">
      <a href="docs/tokyo.webp"><img src="docs/tokyo.webp" width="100%" alt="A walk down a neon Tokyo street toward a striped sunset"></a>
      <br><b>Tokyo Street</b><br>
      A walk past neon signs and lit shops toward a striped sun and a red and white tower.
    </td>
    <td width="50%" valign="top">
      <a href="docs/mall-1980s.webp"><img src="docs/mall-1980s.webp" width="100%" alt="A two-story 1980s mall with neon lights and a food court sign"></a>
      <br><b>1980s Mall</b><br>
      A stroll under pink and teal neon, past a fountain, escalators, an arcade and a food court.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <a href="docs/detroit.webp"><img src="docs/detroit.webp" width="100%" alt="Woodward Avenue in Detroit on a snowy evening, with the Fox Theatre sign"></a>
      <br><b>Detroit Street</b><br>
      A winter evening on Woodward Avenue, with the Fox Theatre, the streetcar and light snow.
    </td>
    <td width="50%" valign="top">
      <a href="docs/tunnel-of-trees.webp"><img src="docs/tunnel-of-trees.webp" width="100%" alt="A narrow road through autumn trees beside a lake"></a>
      <br><b>Tunnel of Trees</b><br>
      An October drive along a narrow shore road, with falling leaves and the sun low over the lake.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <a href="docs/scenic-drive.webp"><img src="docs/scenic-drive.webp" width="100%" alt="A summer forest road that leads to a wooden covered bridge"></a>
      <br><b>Scenic Drive</b><br>
      A summer drive through green woods, a covered bridge and pale dunes.
    </td>
    <td width="50%" valign="top">
      <a href="docs/snowy-suburb.webp"><img src="docs/snowy-suburb.webp" width="100%" alt="A dark suburban street under snow, lit by an orange street lamp"></a>
      <br><b>Snowy Suburb</b><br>
      A quiet street late at night, with orange street lamps, dark houses and steady snow.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <a href="docs/magic-waterfall.webp"><img src="docs/magic-waterfall.webp" width="100%" alt="A waterfall in a moonlit forest, with a pool, glowing mushrooms and a pale deer"></a>
      <br><b>Magic Waterfall</b><br>
      A hidden forest pool under the moon, with glowing mushrooms, fireflies and a deer that comes to drink.
    </td>
    <td width="50%" valign="top">
      <a href="docs/northern-lights.webp"><img src="docs/northern-lights.webp" width="100%" alt="Green and violet northern lights above a frozen lake, a log cabin and three figures with a lantern"></a>
      <br><b>Northern Lights</b><br>
      Curtains of light over a frozen lake, a log cabin with warm windows, and a family out on the ice.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <a href="docs/back-seat.webp"><img src="docs/back-seat.webp" width="100%" alt="The dark outlines of two parents against a rainy windshield, with a wiper and streetlights"></a>
      <br><b>Back Seat</b><br>
      The drive home on a rainy night in the 1980s, seen from the back seat between your parents.
    </td>
    <td width="50%" valign="top">
      <a href="docs/dune-sunset.webp"><img src="docs/dune-sunset.webp" width="100%" alt="Two people on a dune watch the sun go down over a lake"></a>
      <br><b>Dune Sunset</b><br>
      An autumn evening high above a great blue lake. The sun sinks into the water, the stars come out and a lighthouse blinks.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <a href="docs/solar-system.webp"><img src="docs/solar-system.webp" width="100%" alt="A giant Saturn and Jupiter in front of a blazing sun, with planets on glowing orbits"></a>
      <br><b>Solar System</b><br>
      A space poster come to life. You drift beside a giant Saturn while the planets race around a blazing sun.
    </td>
    <td width="50%" valign="top">
      <a href="docs/enchanted-forest.webp"><img src="docs/enchanted-forest.webp" width="100%" alt="A fox and glowing snails beside a stepping-stone path between giant toadstools"></a>
      <br><b>Enchanted Forest</b><br>
      A moonlit walk between giant toadstools. Glowing snails, a fox, an owl and a stag wait along the path.
    </td>
  </tr>
</table>

The streets in Tokyo and Detroit take their landmarks from the real cities. The scenes arrange those landmarks freely.

## Install

These steps are for Cinnamon. For Windows, see [Windows](#windows).

You install ASCII Aesthetic by hand. Cinnamon Spices, the store inside System Settings, accepts no extensions that change the lock screen.

You need Cinnamon 6.8 or newer. Run `cinnamon --version` to check yours.

1. [Download ascii-aesthetic.zip](https://github.com/anthonytheinventor/ascii-aesthetic/releases/latest/download/ascii-aesthetic.zip) and extract it.
2. Open the `ascii-aesthetic` folder, right-click an empty spot and choose **Open in Terminal**.
3. Run the install script. It copies the extension into your home folder and turns it on.

   ```sh
   bash install.sh
   ```

4. Press <kbd>Ctrl</kbd>+<kbd>Alt</kbd>+<kbd>L</kbd> to lock the screen and see it.

The scene takes the place of the wallpaper behind Cinnamon's own clock and password box. Your password works as before.

You can delete the download afterward.

### Update

Hand-installed extensions get no automatic updates. The [releases page](https://github.com/anthonytheinventor/ascii-aesthetic/releases) lists new versions. To update, repeat the install steps with the new download. The script keeps your settings.

### Uninstall

In **System Settings > Extensions**, select **ASCII Aesthetic** and click the trash button. Your normal wallpaper returns to the lock screen.

### Before you rely on it

I tested the extension on one computer: Cinnamon 6.8.7 under Wayland with an Intel HD 4000, a graphics chip from 2012. That chip draws a frame in 3 to 7 ms, and 60 frames a second leave room for 16 ms. AMD and NVIDIA chips remain untested. If you try one, please [open an issue](https://github.com/anthonytheinventor/ascii-aesthetic/issues) and tell me how it went.

> [!WARNING]
> The extension places its picture in the wallpaper layer of Cinnamon's lock screen. The Cinnamon developers don't support this, so a Cinnamon update may break it. If the extension can't load a scene's files, Cinnamon shows your normal wallpaper.
>
> If the lock screen ever sticks, press <kbd>Ctrl</kbd>+<kbd>Alt</kbd>+<kbd>F3</kbd>, log in on the text console, and run `loginctl unlock-sessions`. Then press <kbd>Ctrl</kbd>+<kbd>Alt</kbd>+<kbd>F7</kbd> or <kbd>F8</kbd> to return to your desktop.

## Windows

On Windows 10 and 11, ASCII Aesthetic is a screensaver. It is one 64-bit file with every scene inside, and it draws the same scenes with the same shaders as the Cinnamon version.

1. [Download ascii-aesthetic-windows.zip](https://github.com/anthonytheinventor/ascii-aesthetic/releases/latest/download/ascii-aesthetic-windows.zip) and extract it.
2. Move `ASCII Aesthetic.scr` to a folder where it can stay, such as Documents. Windows runs the file from where it is.
3. Right-click the file and choose **Install**. On Windows 11, choose **Show more options** first.
4. The Screen Saver Settings window opens with ASCII Aesthetic selected. Set the wait time and click **OK**.

The file has no publisher signature, so Windows may ask whether you want to run it.

The screensaver starts only while the screen is still on. If your screen turns off first, open **Settings > System > Power & battery** and set a longer time for turning off the screen than the wait time of the screensaver.

Windows shows its own sign-in screen after the screensaver. To lock the computer when the screensaver ends, check **On resume, display logon screen** in the Screen Saver Settings window.

### Options

In the Screen Saver Settings window, click **Settings**. You can also double-click `ASCII Aesthetic.scr`. The options are the same as in the [Settings](#settings) table below, and the frame rate goes up to 240 for fast screens. One more option, on at the start, matches the frame rate to the screen's refresh rate (vsync) while the computer is plugged in. The screensaver shows on every monitor.

### Update and uninstall

To update, replace the file with the new one. Your options stay.

To uninstall, choose another screensaver in the Screen Saver Settings window and delete the file.

### Build it yourself

You need Python 3 and the 64-bit MinGW-w64 compiler. With [MSYS2](https://www.msys2.org/), install the compiler from the MSYS2 terminal:

```sh
pacman -S mingw-w64-ucrt-x86_64-gcc
```

Then run this in the repository:

```sh
python tools/make_windows.py
```

It writes `dist/ASCII Aesthetic.scr` and `dist/ascii-aesthetic-windows.zip`. The Windows code is in the `windows` folder. The scenes come from the extension's folder, so both versions always show the same pictures.

If a scene stays black, look in `%TEMP%\ascii-aesthetic.log`. The screensaver writes the reason there, along with the frame rate of each run.

## Settings

Click the gear button next to the extension in **System Settings > Extensions**, or run:

```sh
xlet-settings extension ascii-aesthetic@anthonytheinventor
```

| Setting | What it does |
|---|---|
| Scene | Picks one scene, or a random one each time |
| Playlist | Chooses which scenes the random pick can use. It appears when you choose Random Each Time |
| Movement speed | Sets the pace, from 25% to 200% |
| Brightness | Dims the picture, down to 30% |
| Drifting cherry blossom, snow, leaves or seeds | Turns the drifting particles on or off in the scenes that have them |
| Tape glitch | Makes a band of the picture slip sideways for a moment every few seconds. Off until you turn it on |
| ASCII only | Leaves the screen black behind the characters, with no wash of color. Off until you turn it on |
| Frame rate | Sets one rate for wall power and one for battery |

A lower frame rate keeps the computer cooler and saves battery. The button at the bottom locks the screen and shows your choice at once.

## How it works

Three small programs, called shaders, run on the graphics chip for every frame. Each one hands its picture to the next.

| Step | File | What it does | Size of its picture |
|---|---|---|---|
| 1 | `scenes/*.glsl` | Draws the place by ray casting | 2x3 points per character |
| 2 | `cells.glsl` | Picks a character for each spot by shape and brightness, then adds glow and drifting particles | 1 pixel per character |
| 3 | `glyphs.glsl` | Draws the characters | Full screen |

On Cinnamon, `extension.js` runs the three steps inside the lock screen. On Windows, `windows/ascii-aesthetic.cpp` runs them with OpenGL.

The first two steps work on small pictures, which keeps the load low enough for older graphics chips.

## Add a scene

A scene is one shader file in `ascii-aesthetic@anthonytheinventor/files/ascii-aesthetic@anthonytheinventor/scenes`. [Adding a scene](docs/adding-a-scene.md) explains the format, the settings entry and the tools.

> [!CAUTION]
> A heavy shader can hang an older graphics chip and freeze the desktop. Test every new scene in this order before you lock the screen with it.

The tools need [uv](https://docs.astral.sh/uv/), which fetches the Python packages for you.

1. **Preview it in software.** The processor does the drawing, so the graphics chip stays safe.

   ```sh
   export SCENE=my-scene
   SOFTWARE=1 uv run --with moderngl,pillow,numpy tools/preview.py out.png 20 93
   ```

2. **Try it on the graphics chip in small steps.** This test starts with tiny pieces and stops at the first slow draw. Go on when it prints `PASSED`.

   ```sh
   uv run --with moderngl,pillow,numpy tools/gputest.py
   ```

3. **Compare the two pictures.** A chip can turn bad math black. A good scene prints `PICTURE OK`.

   ```sh
   uv run --with moderngl,pillow,numpy tools/picture_check.py
   ```

## Credits

[ascii-magic-art](https://github.com/kailashsr38/ascii-magic-art) inspired the style. This project uses none of its code or art.

The characters come from JetBrains Mono, and the signs use Noto Sans CJK JP and DejaVu Sans Bold.

## License

[GPL-2.0](LICENSE)
