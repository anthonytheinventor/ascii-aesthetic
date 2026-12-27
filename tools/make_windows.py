"""Builds dist/ASCII Aesthetic.scr, the 64-bit Windows screensaver, and dist/ascii-aesthetic-windows.zip for a GitHub release.

The scenes, shaders and picture sheets come from the Cinnamon extension's folder and are stored inside the .scr.
The names of the scenes come from settings-schema.json, the tape glitch from extension.js.

Needs Python 3 and the 64-bit g++ and windres of MinGW-w64. With MSYS2, install them from its terminal:
    pacman -S mingw-w64-ucrt-x86_64-gcc
Run in the repository, from any terminal:
    python tools/make_windows.py
"""
import json, os, re, shutil, struct, subprocess, sys, zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
UUID = "ascii-aesthetic@anthonytheinventor"
FILES = ROOT / UUID / "files" / UUID
SOURCE = ROOT / "windows"
WORK = ROOT / "build" / "windows"
OUT = ROOT / "dist" / "ASCII Aesthetic.scr"
ZIP = ROOT / "dist" / "ascii-aesthetic-windows.zip"
LIBRARIES = "opengl32 gdi32 user32 advapi32 comctl32 shell32 ole32 windowscodecs uuid".split()


def tool(name):
    """A MinGW-w64 program: from the PATH, or from where MSYS2 puts it."""
    found = shutil.which(name)
    for folder in ("ucrt64", "mingw64", "clang64"):
        found = found or shutil.which(name, path=rf"C:\msys64\{folder}\bin")
    if not found:
        sys.exit(f"Error: can't find {name}. Install MinGW-w64, for example with MSYS2: pacman -S mingw-w64-ucrt-x86_64-gcc")
    return found


def run(*command, **more):
    # the compiler's own folder first, so it finds its helpers and nothing from another toolchain
    env = {**os.environ, "PATH": str(Path(command[0]).parent) + os.pathsep + os.environ["PATH"]}
    done = subprocess.run([str(c) for c in command], capture_output=True, text=True, env=env, **more)
    if done.returncode:
        sys.exit(f"Error: {Path(command[0]).name} failed:\n{done.stdout}{done.stderr}")
    return done.stdout


def c_string(text):
    return '"' + text.replace("\\", "\\\\").replace('"', '\\"') + '"'


def main():
    gxx, windres = tool("g++"), tool("windres")
    machine = run(gxx, "-dumpmachine").strip()
    if not machine.startswith("x86_64") or "mingw" not in machine:
        sys.exit(f"Error: {gxx} builds for {machine}. The screensaver needs the 64-bit MinGW-w64 compiler (x86_64-w64-mingw32).")

    version = json.loads((FILES / "metadata.json").read_text(encoding="utf-8"))["version"]
    numbers = [int(n) for n in re.findall(r"\d+", version)][:4]
    numbers += [0] * (4 - len(numbers))
    extension = (FILES / "extension.js").read_text(encoding="utf-8")
    tape = re.search(r"const TAPE = `(.*?)`;", extension, re.S)[1]
    default = re.search(r"const DEFAULT_SCENE = '([^']+)';", extension)[1]

    # The scenes in the order of the settings window. A scene that isn't listed there goes last, named after its file.
    titles = {name: title for title, name in
              json.loads((FILES / "settings-schema.json").read_text(encoding="utf-8"))["scene"]["options"].items()}
    names = sorted(path.stem for path in (FILES / "scenes").glob("*.glsl"))
    names = [n for n in titles if n in names] + [n for n in names if n not in titles]
    if not names:
        sys.exit(f"Error: no scenes in {FILES / 'scenes'}")

    WORK.mkdir(parents=True, exist_ok=True)
    OUT.parent.mkdir(exist_ok=True)

    # Every embedded file gets a number
    shared = {"ID_CELLS_GLSL": "cells.glsl", "ID_GLYPHS_GLSL": "glyphs.glsl", "ID_GLYPHS_PNG": "glyphs.png", "ID_SIGNS_PNG": "signs.png"}
    resources, defines, rows = [], [], []
    for number, (define, file) in enumerate(shared.items(), 900):
        defines.append(f"#define {define} {number}")
        resources.append((number, FILES / file))
    number = 1000
    for name in names:
        picture = FILES / "scenes" / f"{name}.png"
        resources.append((number, FILES / "scenes" / f"{name}.glsl"))
        if picture.exists():
            resources.append((number + 1, picture))
        title = titles.get(name, name.replace("-", " ").title())
        rows.append(f"    {{ L{c_string(name)}, L{c_string(title)}, {number}, {number + 1 if picture.exists() else 0} }},")
        number += 2

    (WORK / "scenes.rc").write_text("".join(f'{n} RCDATA "{path.as_posix()}"\n' for n, path in resources), encoding="utf-8")
    (WORK / "generated.h").write_text(
        f'#define APP_VERSION "{version}"\n#define APP_VERSION_W L"{version}"\n'
        f'#define APP_VERSION_COMMAS {",".join(map(str, numbers))}\n', encoding="utf-8")
    (WORK / "scenes.inc").write_text(
        "\n".join(defines) + f"\nstatic const wchar_t DEFAULT_SCENE[] = L{c_string(default)};\n"
        "static const SceneInfo SCENES[] = {\n" + "\n".join(rows) + "\n};\n"
        "// runs in front of every scene, from extension.js\n"
        "static const char TAPE[] =\n" + "\n".join("    " + c_string(line)[:-1] + '\\n"' for line in tape.splitlines()) + ";\n",
        encoding="utf-8")

    # The icon: Windows reads a PNG of up to 256 pixels inside an .ico file as it is
    png = (FILES / "icon.png").read_bytes()
    width, height = struct.unpack(">II", png[16:24])
    if max(width, height) > 256:
        sys.exit("Error: icon.png must be 256 pixels or smaller to become the screensaver's icon.")
    (WORK / "icon.ico").write_bytes(struct.pack("<HHHBBBBHHII", 0, 1, 1, width % 256, height % 256, 0, 0, 1, 32, len(png), 22) + png)

    run(windres, "--codepage=65001", "-I", SOURCE, "-I", WORK, SOURCE / "ascii-aesthetic.rc", "-O", "coff", "-o", WORK / "resources.o",
        cwd=SOURCE)
    run(gxx, "-std=c++17", "-O2", "-Wall", "-Wextra", "-municode", "-mwindows", "-static", "-s", "-I", SOURCE, "-I", WORK,
        SOURCE / "ascii-aesthetic.cpp", WORK / "resources.o", "-o", OUT, *("-l" + lib for lib in LIBRARIES))

    # Make sure of what came out: a 64-bit program
    data = OUT.read_bytes()
    pe = struct.unpack_from("<I", data, 0x3C)[0]
    if data[pe:pe + 4] != b"PE\0\0" or struct.unpack_from("<H", data, pe + 4)[0] != 0x8664:
        sys.exit(f"Error: {OUT} is not a 64-bit Windows program.")
    with zipfile.ZipFile(ZIP, "w", zipfile.ZIP_DEFLATED) as archive:
        archive.write(OUT, OUT.name)
        archive.write(ROOT / "LICENSE", "LICENSE.txt")
    print(f"{OUT.relative_to(ROOT).as_posix()}: version {version}, 64-bit, {len(names)} scenes, {len(data) / 1e6:.1f} MB")


if __name__ == "__main__":
    main()
