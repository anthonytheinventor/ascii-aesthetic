// ASCII Aesthetic as a Windows screensaver.
//
// The picture comes from the same three shaders as the Cinnamon extension, and they are used unchanged:
//   scene  (2x3 samples per character) -> cells (1 pixel per character) -> glyphs (full resolution)
// The first two are drawn into small textures and the last one onto the screen. The shaders and the
// picture sheets are stored inside this file (tools/make_windows.py), so the .scr needs nothing else.
//
// Windows starts a screensaver with one of these:
//   /s            show it on every monitor until the mouse or a key is used
//   /p <window>   show it small, inside the preview box of the Screen Saver Settings window
//   /c            show the options window (also when started with nothing)
// For testing there is also:
//   /test <out.png> [scene] [time] [width] [height]   draw one picture without a window and time 120 frames
//                                                    ("random" as the scene tries the random choice)
//
// One thread owns the windows and answers the mouse and keyboard. A second thread does all the drawing,
// so a scene that takes seconds to compile never keeps the screensaver from closing.
// The screen is black until the scene is ready, and then it fades in. If anything fails, it stays black.
// Notes and the measured frame rate go to %TEMP%\ascii-aesthetic.log.

#ifndef UNICODE
#define UNICODE
#endif
#ifndef _UNICODE
#define _UNICODE
#endif
#include <windows.h>
#include <commctrl.h>
#include <shellapi.h>
#include <wincodec.h>
#include <GL/gl.h>
#include <GL/glext.h>
#include <GL/wglext.h>
#include <atomic>
#include <cmath>
#include <cstdarg>
#include <cstdio>
#include <cstdlib>
#include <cwchar>
#include <random>
#include <string>
#include <vector>
#include "resource.h"
#include "generated.h"

struct SceneInfo {
    const wchar_t *name;    // the file name without .glsl, also used in the registry
    const wchar_t *title;   // shown in the options window
    int shader;             // resource numbers; picture is 0 when the scene uses signs.png
    int picture;
};
#include "scenes.inc"       // SCENES, DEFAULT_SCENE, TAPE and the ID_ numbers of the shared files

static const int SCENE_COUNT = (int)(sizeof(SCENES) / sizeof(SCENES[0]));
static const int CELL_W = 6, CELL_H = 12;   // size of a character in glyphs.png
static const int FPS_MAX = 240;             // the screen's own refresh rate is the real limit
static const wchar_t REG_KEY[] = L"Software\\ASCII Aesthetic";
static const wchar_t CLASS_NAME[] = L"AsciiAestheticWindow";

// ---------------------------------------------------------------------------------------------------
// Log

static void logf(const char *format, ...) {
    wchar_t path[MAX_PATH];
    DWORD n = GetTempPathW(MAX_PATH - 32, path);
    if (n == 0 || n > MAX_PATH - 32)
        return;
    wcscat(path, L"ascii-aesthetic.log");
    WIN32_FILE_ATTRIBUTE_DATA info;
    if (GetFileAttributesExW(path, GetFileExInfoStandard, &info) && info.nFileSizeLow > 256 * 1024)
        DeleteFileW(path);   // start again instead of growing without end
    FILE *file = _wfopen(path, L"a");
    if (!file)
        return;
    SYSTEMTIME t;
    GetLocalTime(&t);
    fprintf(file, "%04d-%02d-%02d %02d:%02d:%02d  ", t.wYear, t.wMonth, t.wDay, t.wHour, t.wMinute, t.wSecond);
    va_list args;
    va_start(args, format);
    vfprintf(file, format, args);
    va_end(args);
    fputc('\n', file);
    fclose(file);
}

static double now() {
    static LARGE_INTEGER frequency;
    if (!frequency.QuadPart)
        QueryPerformanceFrequency(&frequency);
    LARGE_INTEGER count;
    QueryPerformanceCounter(&count);
    return (double)count.QuadPart / (double)frequency.QuadPart;
}

// ---------------------------------------------------------------------------------------------------
// Options, kept in the registry under HKEY_CURRENT_USER\Software\ASCII Aesthetic

struct Options {
    std::wstring scene = DEFAULT_SCENE;   // a scene's name, or "random"
    int speed = 100;                      // percent
    int brightness = 100;                 // percent
    int petals = 1;
    int glitch = 0;
    int asciiOnly = 0;                    // no wash of color behind the characters
    int vsync = 1;                        // plugged in: one frame for every refresh of the screen
    int fpsPlugged = 60;                  // used when vsync is off
    int fpsBattery = 24;
    std::vector<int> play;                // for each scene: may the random choice use it?
};

// A whole number from 0 to below count. The C library's rand() starts every thread with the same seed,
// and the scene is chosen on the drawing thread, so it would give the same scene on every run.
static int randomBelow(int count) {
    static std::mt19937 generator = [] {
        LARGE_INTEGER ticks;
        QueryPerformanceCounter(&ticks);
        FILETIME clock;
        GetSystemTimeAsFileTime(&clock);
        std::seed_seq seed{ (unsigned)ticks.LowPart, (unsigned)ticks.HighPart, (unsigned)clock.dwLowDateTime,
                            (unsigned)clock.dwHighDateTime, (unsigned)GetCurrentProcessId() };
        return std::mt19937(seed);
    }();
    return (int)(generator() % (unsigned)count);
}

static int clampInt(int value, int low, int high) { return value < low ? low : value > high ? high : value; }

static int readNumber(const wchar_t *name, int fallback, int low, int high) {
    DWORD value = 0, size = sizeof(value);
    if (RegGetValueW(HKEY_CURRENT_USER, REG_KEY, name, RRF_RT_REG_DWORD, nullptr, &value, &size) != ERROR_SUCCESS)
        return fallback;
    return clampInt((int)value, low, high);
}

static void writeNumber(const wchar_t *name, int value) {
    DWORD data = (DWORD)value;
    RegSetKeyValueW(HKEY_CURRENT_USER, REG_KEY, name, REG_DWORD, &data, sizeof(data));
}

static Options loadOptions() {
    Options o;
    wchar_t text[128];
    DWORD size = sizeof(text);
    if (RegGetValueW(HKEY_CURRENT_USER, REG_KEY, L"scene", RRF_RT_REG_SZ, nullptr, text, &size) == ERROR_SUCCESS)
        o.scene = text;
    o.speed = readNumber(L"speed", 100, 25, 200);
    o.brightness = readNumber(L"brightness", 100, 30, 100);
    o.petals = readNumber(L"petals", 1, 0, 1);
    o.glitch = readNumber(L"glitch", 0, 0, 1);
    o.asciiOnly = readNumber(L"ascii-only", 0, 0, 1);
    o.vsync = readNumber(L"vsync", 1, 0, 1);
    o.fpsPlugged = readNumber(L"fps-plugged", 60, 10, FPS_MAX);
    o.fpsBattery = readNumber(L"fps-battery", 24, 5, FPS_MAX);
    for (int i = 0; i < SCENE_COUNT; i++)
        o.play.push_back(readNumber((std::wstring(L"play-") + SCENES[i].name).c_str(), 1, 0, 1));
    return o;
}

static void saveOptions(const Options &o) {
    RegSetKeyValueW(HKEY_CURRENT_USER, REG_KEY, L"scene", REG_SZ, o.scene.c_str(),
                    (DWORD)((o.scene.size() + 1) * sizeof(wchar_t)));
    writeNumber(L"speed", o.speed);
    writeNumber(L"brightness", o.brightness);
    writeNumber(L"petals", o.petals);
    writeNumber(L"glitch", o.glitch);
    writeNumber(L"ascii-only", o.asciiOnly);
    writeNumber(L"vsync", o.vsync);
    writeNumber(L"fps-plugged", o.fpsPlugged);
    writeNumber(L"fps-battery", o.fpsBattery);
    for (int i = 0; i < SCENE_COUNT; i++)
        writeNumber((std::wstring(L"play-") + SCENES[i].name).c_str(), o.play[i]);
}

static int findScene(const std::wstring &name) {
    for (int i = 0; i < SCENE_COUNT; i++)
        if (name == SCENES[i].name)
            return i;
    return -1;
}

static int chooseScene(const Options &o) {
    if (o.scene == L"random") {
        // the playlist: every scene that is switched on. With all of them off, every scene plays.
        std::vector<int> list;
        for (int i = 0; i < SCENE_COUNT; i++)
            if (o.play[i])
                list.push_back(i);
        if (list.empty())
            for (int i = 0; i < SCENE_COUNT; i++)
                list.push_back(i);
        return list[randomBelow((int)list.size())];
    }
    int found = findScene(o.scene);
    return found >= 0 ? found : (findScene(DEFAULT_SCENE) >= 0 ? findScene(DEFAULT_SCENE) : 0);
}

// ---------------------------------------------------------------------------------------------------
// Files stored inside the program, and pictures

static bool embedded(int id, const void **data, DWORD *size) {
    HRSRC found = FindResourceW(nullptr, MAKEINTRESOURCEW(id), RT_RCDATA);
    HGLOBAL loaded = found ? LoadResource(nullptr, found) : nullptr;
    *data = loaded ? LockResource(loaded) : nullptr;
    *size = found ? SizeofResource(nullptr, found) : 0;
    return *data != nullptr;
}

// A shader file as text. Drivers differ on letters outside ASCII, even in comments, so those become '?'.
static std::string embeddedText(int id) {
    const void *data;
    DWORD size;
    if (!embedded(id, &data, &size))
        return std::string();
    std::string text((const char *)data, size);
    for (char &c : text)
        if ((unsigned char)c >= 128)
            c = '?';
    return text;
}

template <class T> static void release(T *&object) {
    if (object)
        object->Release();
    object = nullptr;
}

// Decode an embedded PNG to 8-bit RGBA, first row at the top
static bool embeddedPicture(int id, std::vector<BYTE> &pixels, UINT &width, UINT &height) {
    const void *data;
    DWORD size;
    if (!embedded(id, &data, &size))
        return false;
    IWICImagingFactory *factory = nullptr;
    IWICStream *stream = nullptr;
    IWICBitmapDecoder *decoder = nullptr;
    IWICBitmapFrameDecode *frame = nullptr;
    IWICFormatConverter *converter = nullptr;
    bool ok = SUCCEEDED(CoCreateInstance(CLSID_WICImagingFactory, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&factory)))
        && SUCCEEDED(factory->CreateStream(&stream))
        && SUCCEEDED(stream->InitializeFromMemory((BYTE *)data, size))
        && SUCCEEDED(factory->CreateDecoderFromStream(stream, nullptr, WICDecodeMetadataCacheOnLoad, &decoder))
        && SUCCEEDED(decoder->GetFrame(0, &frame))
        && SUCCEEDED(factory->CreateFormatConverter(&converter))
        && SUCCEEDED(converter->Initialize(frame, GUID_WICPixelFormat32bppRGBA, WICBitmapDitherTypeNone, nullptr, 0.0,
                                           WICBitmapPaletteTypeCustom))
        && SUCCEEDED(converter->GetSize(&width, &height));
    if (ok) {
        pixels.resize((size_t)width * height * 4);
        ok = SUCCEEDED(converter->CopyPixels(nullptr, width * 4, (UINT)pixels.size(), pixels.data()));
    }
    release(converter);
    release(frame);
    release(decoder);
    release(stream);
    release(factory);
    return ok;
}

// Write 8-bit BGR pixels, first row at the top, as a PNG file
static bool writePng(const wchar_t *path, const std::vector<BYTE> &pixels, UINT width, UINT height) {
    IWICImagingFactory *factory = nullptr;
    IWICStream *stream = nullptr;
    IWICBitmapEncoder *encoder = nullptr;
    IWICBitmapFrameEncode *frame = nullptr;
    WICPixelFormatGUID format = GUID_WICPixelFormat24bppBGR;
    bool ok = SUCCEEDED(CoCreateInstance(CLSID_WICImagingFactory, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&factory)))
        && SUCCEEDED(factory->CreateStream(&stream))
        && SUCCEEDED(stream->InitializeFromFilename(path, GENERIC_WRITE))
        && SUCCEEDED(factory->CreateEncoder(GUID_ContainerFormatPng, nullptr, &encoder))
        && SUCCEEDED(encoder->Initialize(stream, WICBitmapEncoderNoCache))
        && SUCCEEDED(encoder->CreateNewFrame(&frame, nullptr))
        && SUCCEEDED(frame->Initialize(nullptr))
        && SUCCEEDED(frame->SetSize(width, height))
        && SUCCEEDED(frame->SetPixelFormat(&format))
        && IsEqualGUID(format, GUID_WICPixelFormat24bppBGR)
        && SUCCEEDED(frame->WritePixels(height, width * 3, (UINT)pixels.size(), const_cast<BYTE *>(pixels.data())))
        && SUCCEEDED(frame->Commit())
        && SUCCEEDED(encoder->Commit());
    release(frame);
    release(encoder);
    release(stream);
    release(factory);
    return ok;
}

// ---------------------------------------------------------------------------------------------------
// OpenGL. Windows' own header stops at version 1.1, so the newer functions are looked up by name.

#define GL_FUNCTIONS(X) \
    X(PFNGLCREATESHADERPROC, glCreateShader) \
    X(PFNGLSHADERSOURCEPROC, glShaderSource) \
    X(PFNGLCOMPILESHADERPROC, glCompileShader) \
    X(PFNGLGETSHADERIVPROC, glGetShaderiv) \
    X(PFNGLGETSHADERINFOLOGPROC, glGetShaderInfoLog) \
    X(PFNGLDELETESHADERPROC, glDeleteShader) \
    X(PFNGLCREATEPROGRAMPROC, glCreateProgram) \
    X(PFNGLATTACHSHADERPROC, glAttachShader) \
    X(PFNGLBINDATTRIBLOCATIONPROC, glBindAttribLocation) \
    X(PFNGLLINKPROGRAMPROC, glLinkProgram) \
    X(PFNGLGETPROGRAMIVPROC, glGetProgramiv) \
    X(PFNGLGETPROGRAMINFOLOGPROC, glGetProgramInfoLog) \
    X(PFNGLUSEPROGRAMPROC, glUseProgram) \
    X(PFNGLGETUNIFORMLOCATIONPROC, glGetUniformLocation) \
    X(PFNGLUNIFORM1IPROC, glUniform1i) \
    X(PFNGLUNIFORM1FPROC, glUniform1f) \
    X(PFNGLUNIFORM2FPROC, glUniform2f) \
    X(PFNGLACTIVETEXTUREPROC, glActiveTexture) \
    X(PFNGLVERTEXATTRIBPOINTERPROC, glVertexAttribPointer) \
    X(PFNGLENABLEVERTEXATTRIBARRAYPROC, glEnableVertexAttribArray) \
    X(PFNGLGENFRAMEBUFFERSPROC, glGenFramebuffers) \
    X(PFNGLBINDFRAMEBUFFERPROC, glBindFramebuffer) \
    X(PFNGLFRAMEBUFFERTEXTURE2DPROC, glFramebufferTexture2D) \
    X(PFNGLCHECKFRAMEBUFFERSTATUSPROC, glCheckFramebufferStatus) \
    X(PFNGLGENERATEMIPMAPPROC, glGenerateMipmap)

#define X(type, name) static type name;
GL_FUNCTIONS(X)
#undef X
static PFNWGLSWAPINTERVALEXTPROC wglSwapIntervalEXT;

static bool setPixelFormat(HDC dc) {
    PIXELFORMATDESCRIPTOR wanted = {};
    wanted.nSize = sizeof(wanted);
    wanted.nVersion = 1;
    wanted.dwFlags = PFD_DRAW_TO_WINDOW | PFD_SUPPORT_OPENGL | PFD_DOUBLEBUFFER;
    wanted.iPixelType = PFD_TYPE_RGBA;
    wanted.cColorBits = 32;
    int format = ChoosePixelFormat(dc, &wanted);
    return format && SetPixelFormat(dc, format, &wanted);
}

// Make an OpenGL context for dc and look up the functions. The shaders need OpenGL 3.0.
static HGLRC startGL(HDC dc) {
    HGLRC context = wglCreateContext(dc);
    if (!context || !wglMakeCurrent(dc, context)) {
        logf("can't start OpenGL (error %lu)", GetLastError());
        return nullptr;
    }
    const char *version = (const char *)glGetString(GL_VERSION);
    logf("OpenGL %s on %s", version ? version : "?", (const char *)glGetString(GL_RENDERER));
    bool all = true;
#define X(type, name) name = (type)(void *)wglGetProcAddress(#name); all = all && name;
    GL_FUNCTIONS(X)
#undef X
    wglSwapIntervalEXT = (PFNWGLSWAPINTERVALEXTPROC)(void *)wglGetProcAddress("wglSwapIntervalEXT");
    if (!all || !version || atoi(version) < 3) {
        logf("this graphics driver has no OpenGL 3.0, which the scenes need");
        return nullptr;
    }
    return context;
}

static const char VERTEX[] =
    "#version 130\n"
    "in vec2 p; out vec2 uv; uniform float u_flip;\n"
    "void main() { uv = p; gl_Position = vec4(p.x * 2.0 - 1.0, (p.y * 2.0 - 1.0) * u_flip, 0.0, 1.0); }\n";

// What the Cinnamon extension gives every shader: the two samplers and src(), which reads the pass before
static const char FRAGMENT_HEAD[] =
    "#version 130\n"
    "#define texture2D texture\n"
    "uniform sampler2D cogl_sampler0;\n"
    "uniform sampler2D cogl_sampler1;\n"
    "in vec2 uv; out vec4 o;\n"
    "vec4 src(vec2 p) { return texture(cogl_sampler0, p); }\n";

struct Program {
    GLuint id = 0;
    GLint time = -1, aspect = -1, glitch = -1, cells = -1, petals = -1, dim = -1, plain = -1, flip = -1;
};

static GLuint compile(GLenum type, const std::string &source, const char *what) {
    GLuint shader = glCreateShader(type);
    const char *text = source.c_str();
    glShaderSource(shader, 1, &text, nullptr);
    glCompileShader(shader);
    GLint ok = 0;
    glGetShaderiv(shader, GL_COMPILE_STATUS, &ok);
    if (!ok) {
        char info[2000] = "";
        glGetShaderInfoLog(shader, sizeof(info), nullptr, info);
        logf("%s doesn't compile: %s", what, info);
        return 0;
    }
    return shader;
}

static bool build(Program &program, const std::string &body, const char *call, const char *what) {
    GLuint vertex = compile(GL_VERTEX_SHADER, VERTEX, "the vertex shader");
    GLuint fragment = compile(GL_FRAGMENT_SHADER, FRAGMENT_HEAD + body + "\nvoid main() { o = " + call + "; }\n", what);
    if (!vertex || !fragment)
        return false;
    program.id = glCreateProgram();
    glAttachShader(program.id, vertex);
    glAttachShader(program.id, fragment);
    glBindAttribLocation(program.id, 0, "p");
    glLinkProgram(program.id);
    glDeleteShader(vertex);
    glDeleteShader(fragment);
    GLint ok = 0;
    glGetProgramiv(program.id, GL_LINK_STATUS, &ok);
    if (!ok) {
        char info[2000] = "";
        glGetProgramInfoLog(program.id, sizeof(info), nullptr, info);
        logf("%s doesn't link: %s", what, info);
        return false;
    }
    glUseProgram(program.id);
    glUniform1i(glGetUniformLocation(program.id, "cogl_sampler0"), 0);
    glUniform1i(glGetUniformLocation(program.id, "cogl_sampler1"), 1);
    program.time = glGetUniformLocation(program.id, "u_time");
    program.aspect = glGetUniformLocation(program.id, "u_aspect");
    program.glitch = glGetUniformLocation(program.id, "u_glitch");
    program.cells = glGetUniformLocation(program.id, "u_cells");
    program.petals = glGetUniformLocation(program.id, "u_petals");
    program.dim = glGetUniformLocation(program.id, "u_dim");
    program.plain = glGetUniformLocation(program.id, "u_plain");
    program.flip = glGetUniformLocation(program.id, "u_flip");
    return true;
}

static GLuint makeTexture(int width, int height, GLint filter, const void *pixels) {
    GLuint texture;
    glGenTextures(1, &texture);
    glBindTexture(GL_TEXTURE_2D, texture);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, filter);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, filter);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
    glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, width, height, 0, GL_RGBA, GL_UNSIGNED_BYTE, pixels);
    return texture;
}

static GLuint embeddedTexture(int id, GLint filter) {
    std::vector<BYTE> pixels;
    UINT width, height;
    if (!embeddedPicture(id, pixels, width, height)) {
        logf("can't read picture %d", id);
        return 0;
    }
    glPixelStorei(GL_UNPACK_ALIGNMENT, 1);
    return makeTexture((int)width, (int)height, filter, pixels.data());
}

// One scene, ready to draw: three programs and two picture sheets
struct Scene {
    int index = 0;
    Program scene, cells, glyphs, copy;
    GLuint signs = 0, glyphSheet = 0;
    float drift = 1;   // what drifts through the air, see cells.glsl
};

static bool loadScene(Scene &s, int index) {
    double start = now();
    const SceneInfo &info = SCENES[index];
    s.index = index;
    std::string source = embeddedText(info.shader);
    // What drifts through the air: a line such as "// drift: snow" in the scene, or else cherry blossom
    static const struct { const char *line; float number; } DRIFTS[] = {
        { "// drift: none", 0 }, { "// drift: snow", 2 }, { "// drift: leaves", 3 },
        { "// drift: quiet snow", 4 }, { "// drift: summer", 5 } };
    s.drift = 1;
    for (auto &drift : DRIFTS) {
        std::string line = std::string(drift.line);
        size_t at = source.find(line);
        while (at != std::string::npos) {
            char before = at == 0 ? '\n' : source[at - 1], after = at + line.size() < source.size() ? source[at + line.size()] : '\n';
            if (before == '\n' && (after == '\n' || after == '\r'))
                s.drift = drift.number;
            at = source.find(line, at + 1);
        }
    }
    char what[160];
    snprintf(what, sizeof(what), "scene %ls", info.name);
    if (!build(s.scene, source + "\n" + TAPE, "scene(tape(uv))", what)
        || !build(s.cells, embeddedText(ID_CELLS_GLSL), "cells(uv)", "cells.glsl")
        || !build(s.glyphs, embeddedText(ID_GLYPHS_GLSL), "glyphs(uv)", "glyphs.glsl")
        || !build(s.copy, "", "src(uv)", "the copy shader"))
        return false;
    // a scene can bring its own sheet of lettering
    s.signs = embeddedTexture(info.picture ? info.picture : ID_SIGNS_PNG, GL_LINEAR);
    s.glyphSheet = embeddedTexture(ID_GLYPHS_PNG, GL_NEAREST);
    if (!s.signs || !s.glyphSheet)
        return false;
    glDisable(GL_BLEND);   // the alpha channel carries data between the passes
    glDisable(GL_DEPTH_TEST);
    static const GLfloat QUAD[] = { 0, 0, 1, 0, 0, 1, 1, 1 };
    glVertexAttribPointer(0, 2, GL_FLOAT, GL_FALSE, 0, QUAD);
    glEnableVertexAttribArray(0);
    glFinish();
    logf("scene %ls ready in %.0f ms", info.name, (now() - start) * 1000);
    return true;
}

// The textures behind one picture of a given size. With "whole", the finished picture is kept in a
// texture too: the preview box shrinks it from there, and /test reads it back.
struct Target {
    int width = 0, height = 0, cols = 0, rows = 0, inkWidth = 0, inkHeight = 0;
    GLuint texture[3] = {}, buffer[3] = {};
};

static bool makeTarget(Target &t, int width, int height, bool whole) {
    t.width = width;
    t.height = height;
    int size = (int)lround(height / 900.0);   // whole character sizes on high-resolution screens
    if (size < 1)
        size = 1;
    t.cols = (width + CELL_W * size - 1) / (CELL_W * size);
    t.rows = (height + CELL_H * size - 1) / (CELL_H * size);
    t.inkWidth = t.cols * CELL_W * size;
    t.inkHeight = t.rows * CELL_H * size;
    int sizes[3][2] = { { t.cols * 2, t.rows * 3 }, { t.cols, t.rows }, { width, height } };
    for (int i = 0; i < (whole ? 3 : 2); i++) {
        t.texture[i] = makeTexture(sizes[i][0], sizes[i][1], GL_LINEAR, nullptr);
        if (i == 2)
            glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR_MIPMAP_LINEAR);
        glGenFramebuffers(1, &t.buffer[i]);
        glBindFramebuffer(GL_FRAMEBUFFER, t.buffer[i]);
        glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, t.texture[i], 0);
        if (glCheckFramebufferStatus(GL_FRAMEBUFFER) != GL_FRAMEBUFFER_COMPLETE) {
            logf("the graphics driver refuses a %d x %d texture to draw into", sizes[i][0], sizes[i][1]);
            return false;
        }
    }
    glBindFramebuffer(GL_FRAMEBUFFER, 0);
    return true;
}

static void quad(const Program &program, float flip) {
    glUniform1f(program.flip, flip);
    glDrawArrays(GL_TRIANGLE_STRIP, 0, 4);
}

// Draw one frame. In the textures the first row is the top of the picture, so only the step that
// reaches the screen turns it over. The characters start at the top left; what doesn't fit is cut off.
//   windowWidth > 0 and no whole-picture texture: straight onto the window (the screensaver)
//   windowWidth > 0 and a whole-picture texture:  into the texture, then shrunk onto the window (the preview box)
//   windowWidth = 0:                              into the texture only (/test)
static void draw(const Scene &s, const Target &t, float time, float dim, const Options &o, int windowWidth, int windowHeight) {
    glBindFramebuffer(GL_FRAMEBUFFER, t.buffer[0]);
    glViewport(0, 0, t.cols * 2, t.rows * 3);
    glUseProgram(s.scene.id);
    glUniform1f(s.scene.time, time);
    glUniform1f(s.scene.glitch, o.glitch ? 1.0f : 0.0f);
    glUniform1f(s.scene.aspect, (float)(t.cols * CELL_W) / (float)(t.rows * CELL_H));
    glActiveTexture(GL_TEXTURE1);
    glBindTexture(GL_TEXTURE_2D, s.signs);
    glActiveTexture(GL_TEXTURE0);
    glBindTexture(GL_TEXTURE_2D, 0);
    quad(s.scene, 1);

    glBindFramebuffer(GL_FRAMEBUFFER, t.buffer[1]);
    glViewport(0, 0, t.cols, t.rows);
    glUseProgram(s.cells.id);
    glUniform1f(s.cells.time, time);
    glUniform2f(s.cells.cells, (float)t.cols, (float)t.rows);
    glUniform1f(s.cells.petals, o.petals ? s.drift : 0.0f);
    glUniform1f(s.cells.plain, o.asciiOnly ? 1.0f : 0.0f);
    glBindTexture(GL_TEXTURE_2D, t.texture[0]);
    quad(s.cells, 1);

    glUseProgram(s.glyphs.id);
    glUniform2f(s.glyphs.cells, (float)t.cols, (float)t.rows);
    glUniform1f(s.glyphs.dim, dim);
    glUniform1f(s.glyphs.plain, o.asciiOnly ? 1.0f : 0.0f);
    glActiveTexture(GL_TEXTURE1);
    glBindTexture(GL_TEXTURE_2D, s.glyphSheet);
    glActiveTexture(GL_TEXTURE0);
    glBindTexture(GL_TEXTURE_2D, t.texture[1]);
    if (!t.buffer[2]) {
        glBindFramebuffer(GL_FRAMEBUFFER, 0);
        glViewport(0, windowHeight - t.inkHeight, t.inkWidth, t.inkHeight);
        quad(s.glyphs, -1);
        return;
    }
    glBindFramebuffer(GL_FRAMEBUFFER, t.buffer[2]);
    glViewport(0, 0, t.inkWidth, t.inkHeight);
    quad(s.glyphs, 1);
    if (windowWidth > 0) {
        glBindFramebuffer(GL_FRAMEBUFFER, 0);
        glViewport(0, 0, windowWidth, windowHeight);
        glUseProgram(s.copy.id);
        glBindTexture(GL_TEXTURE_2D, t.texture[2]);
        glGenerateMipmap(GL_TEXTURE_2D);
        quad(s.copy, -1);
    }
}

// ---------------------------------------------------------------------------------------------------
// The drawing thread

struct Screen {
    HWND window = nullptr;
    HDC dc = nullptr;
    int width = 0, height = 0;
    Target target;
};

static std::vector<Screen> screens;
static std::atomic<bool> quitting(false);
static std::atomic<bool> drawing(false);   // set once the first frame is on the screen
static bool previewBox = false;
static Options options;

static void sleepFor(double seconds) {
    if (seconds <= 0)
        return;
    if (seconds > 0.25)
        seconds = 0.25;
    static HANDLE timer = CreateWaitableTimerExW(nullptr, nullptr, 0x00000002 /* high resolution */, TIMER_ALL_ACCESS);
    LARGE_INTEGER due;
    due.QuadPart = -(LONGLONG)(seconds * 1e7);
    if (timer && SetWaitableTimer(timer, &due, 0, nullptr, nullptr, FALSE))
        WaitForSingleObject(timer, 1000);
    else
        Sleep((DWORD)(seconds * 1000));
}

static bool onBattery() {
    SYSTEM_POWER_STATUS status;
    return GetSystemPowerStatus(&status) && status.ACLineStatus == 0;
}

static DWORD drawAll(HGLRC &context) {
    for (Screen &screen : screens) {
        screen.dc = GetDC(screen.window);
        if (!screen.dc || !setPixelFormat(screen.dc)) {
            logf("can't prepare a window for OpenGL (error %lu)", GetLastError());
            return 1;
        }
    }
    context = startGL(screens[0].dc);
    if (!context)
        return 1;

    Scene scene;
    if (!loadScene(scene, chooseScene(options)) || quitting)
        return 1;
    bool vsync = false;
    for (size_t i = 0; i < screens.size(); i++) {
        Screen &screen = screens[i];
        if (!wglMakeCurrent(screen.dc, context)) {
            logf("can't draw on monitor %d (error %lu)", (int)i + 1, GetLastError());
            return 1;
        }
        // follow the refresh of the first monitor only: waiting for each one in turn would halve the rate
        if (wglSwapIntervalEXT && wglSwapIntervalEXT(i == 0 ? 1 : 0) && i == 0)
            vsync = true;
        // The preview box is tiny. Draw a picture about 640 pixels high and shrink it, so it looks like the real thing.
        int factor = previewBox ? (640 + screen.height - 1) / screen.height : 1;
        if (!makeTarget(screen.target, screen.width * factor, screen.height * factor, previewBox))
            return 1;
        logf("monitor %d: %d x %d pixels, %d x %d characters", (int)i + 1, screen.width, screen.height,
             screen.target.cols, screen.target.rows);
    }

    // how often the first monitor refreshes
    int refresh = 60;
    MONITORINFOEXW monitor = {};
    monitor.cbSize = sizeof(monitor);
    DEVMODEW mode = {};
    mode.dmSize = sizeof(mode);
    if (GetMonitorInfoW(MonitorFromWindow(screens[0].window, MONITOR_DEFAULTTOPRIMARY), &monitor)
        && EnumDisplaySettingsW(monitor.szDevice, ENUM_CURRENT_SETTINGS, &mode) && mode.dmDisplayFrequency > 1)
        refresh = (int)mode.dmDisplayFrequency;

    float time = (float)randomBelow(30000) / 10.0f;   // each run starts somewhere else
    float dim = 0;                                  // fades in
    double last = now(), next = last, checked = 0, modeStart = last;
    int fps = 0, frames = 0;
    bool battery = false;
    bool locked = false;   // no timer of our own: every swap waits for the screen's next refresh
    while (!quitting) {
        double t = now();
        // Slow down on battery. Looked at every two seconds.
        if (t - checked >= 2 || fps == 0) {
            checked = t;
            bool nowBattery = onBattery();
            bool nowLocked = vsync && options.vsync && !nowBattery && !previewBox;
            int wanted = previewBox ? 30 : nowBattery ? options.fpsBattery : options.vsync ? refresh : options.fpsPlugged;
            if (wanted != fps || nowBattery != battery || nowLocked != locked) {
                if (fps && t - modeStart > 1)
                    logf("%.1f fps over %.0f s (%s, %s %d, scene %ls)", frames / (t - modeStart), t - modeStart,
                         battery ? "battery" : "plugged in", locked ? "vsync at" : "set to", fps, SCENES[scene.index].name);
                fps = wanted;
                battery = nowBattery;
                locked = nowLocked;
                frames = 0;
                modeStart = t;
                next = t;
            }
        }
        // Aim at fixed points in time, so that the time spent drawing doesn't slow the rate down.
        // With the swap tied to the screen's refresh, stop a little early and let the swap do the waiting.
        if (!locked) {
            sleepFor(next - t - (vsync ? (0.5 / fps < 0.004 ? 0.5 / fps : 0.004) : 0.0));
            t = now();
            next = next + 1.0 / fps > t ? next + 1.0 / fps : t;
        }

        double seconds = t - last;
        last = t;
        time += (float)(seconds * options.speed / 100.0);
        float target = options.brightness / 100.0f;
        dim += (target - dim) * (float)(seconds * 7 < 1 ? seconds * 7 : 1);
        for (Screen &screen : screens) {
            if (screens.size() > 1 && !wglMakeCurrent(screen.dc, context))
                continue;
            draw(scene, screen.target, time, dim, options, screen.width, screen.height);
            SwapBuffers(screen.dc);
        }
        frames++;
        drawing = true;
    }
    double t = now();
    if (t - modeStart > 1)
        logf("%.1f fps over %.0f s (%s, %s %d, scene %ls)", frames / (t - modeStart), t - modeStart,
             battery ? "battery" : "plugged in", locked ? "vsync at" : "set to", fps, SCENES[scene.index].name);
    return 0;
}

// Whatever way the drawing ends, hand the windows back to Windows in order: a full-screen OpenGL window
// that vanishes while its context is still in use can leave the graphics driver in the wrong picture mode.
static DWORD WINAPI drawingThread(void *) {
    CoInitializeEx(nullptr, COINIT_MULTITHREADED);
    HGLRC context = nullptr;
    DWORD result = drawAll(context);
    glFinish();
    wglMakeCurrent(nullptr, nullptr);
    if (context)
        wglDeleteContext(context);
    for (Screen &screen : screens)
        if (screen.dc)
            ReleaseDC(screen.window, screen.dc);
    return result;
}

// ---------------------------------------------------------------------------------------------------
// The windows

static POINT mouseStart;

static void finish() {
    quitting = true;
    PostQuitMessage(0);
}

static LRESULT CALLBACK windowProc(HWND window, UINT message, WPARAM wParam, LPARAM lParam) {
    switch (message) {
    case WM_ERASEBKGND:
        if (drawing)
            return 1;
        break;   // black until the first frame
    case WM_PAINT:
        ValidateRect(window, nullptr);
        return 0;
    case WM_DESTROY:
        finish();
        return 0;
    }
    if (previewBox)
        return DefWindowProcW(window, message, wParam, lParam);

    switch (message) {
    case WM_MOUSEMOVE: {
        // a mouse on a desk shakes a little: only a real move ends the screensaver
        POINT at;
        GetCursorPos(&at);
        if (abs(at.x - mouseStart.x) > 12 || abs(at.y - mouseStart.y) > 12)
            finish();
        return 0;
    }
    case WM_LBUTTONDOWN: case WM_RBUTTONDOWN: case WM_MBUTTONDOWN: case WM_XBUTTONDOWN:
    case WM_MOUSEWHEEL: case WM_KEYDOWN: case WM_SYSKEYDOWN: case WM_TOUCH: case WM_POINTERDOWN:
    case WM_CLOSE:
        finish();
        return 0;
    case WM_ACTIVATEAPP:
        if (!wParam)
            finish();   // another program came to the front
        return 0;
    case WM_SETCURSOR:
        SetCursor(nullptr);
        return TRUE;
    case WM_SYSCOMMAND:
        if ((wParam & 0xFFF0) == SC_SCREENSAVE || (wParam & 0xFFF0) == SC_CLOSE)
            return 0;   // already running
        break;
    }
    return DefWindowProcW(window, message, wParam, lParam);
}

static bool registerClass() {
    WNDCLASSW c = {};
    c.style = CS_OWNDC;
    c.lpfnWndProc = windowProc;
    c.hInstance = GetModuleHandleW(nullptr);
    c.hIcon = LoadIconW(c.hInstance, MAKEINTRESOURCEW(IDI_APP));
    c.hbrBackground = (HBRUSH)GetStockObject(BLACK_BRUSH);
    c.lpszClassName = CLASS_NAME;
    return RegisterClassW(&c) != 0;
}

static BOOL CALLBACK addMonitor(HMONITOR, HDC, LPRECT area, LPARAM) {
    Screen screen;
    screen.width = area->right - area->left;
    screen.height = area->bottom - area->top;
    screen.window = CreateWindowExW(WS_EX_TOPMOST | WS_EX_TOOLWINDOW, CLASS_NAME, L"ASCII Aesthetic", WS_POPUP,
                                    area->left, area->top, screen.width, screen.height,
                                    nullptr, nullptr, GetModuleHandleW(nullptr), nullptr);
    if (screen.window)
        screens.push_back(screen);
    return TRUE;
}

// Show the windows, draw on them from the second thread, and stay until something ends it
static int run() {
    HANDLE thread = CreateThread(nullptr, 0, drawingThread, nullptr, 0, nullptr);
    MSG message;
    while (GetMessageW(&message, nullptr, 0, 0) > 0) {
        TranslateMessage(&message);
        DispatchMessageW(&message);
    }
    quitting = true;
    // Let the drawing thread finish its frame, note its frame rate and let go of OpenGL before the windows go.
    // It looks at "quitting" between frames. If it is busy compiling a scene, leave after three seconds anyway.
    if (thread)
        WaitForSingleObject(thread, 3000);
    if (!previewBox)
        for (Screen &screen : screens)
            ShowWindow(screen.window, SW_HIDE);
    return 0;
}

static int runFullScreen() {
    if (!registerClass())
        return 1;
    GetCursorPos(&mouseStart);
    EnumDisplayMonitors(nullptr, nullptr, addMonitor, 0);
    if (screens.empty())
        return 1;
    for (Screen &screen : screens)
        ShowWindow(screen.window, SW_SHOW);
    SetForegroundWindow(screens[0].window);
    SetFocus(screens[0].window);
    return run();
}

static int runPreviewBox(HWND parent) {
    RECT area;
    if (!IsWindow(parent) || !GetClientRect(parent, &area) || area.right < 8 || area.bottom < 8 || !registerClass())
        return 1;
    previewBox = true;
    Screen screen;
    screen.width = area.right;
    screen.height = area.bottom;
    screen.window = CreateWindowExW(0, CLASS_NAME, L"", WS_CHILD | WS_VISIBLE, 0, 0, screen.width, screen.height,
                                    parent, nullptr, GetModuleHandleW(nullptr), nullptr);
    if (!screen.window)
        return 1;
    screens.push_back(screen);
    return run();
}

// /test: one picture into a PNG file, and how long a frame takes on this graphics chip
static int runTest(int count, wchar_t **words) {
    if (count < 1)
        return 2;
    if (count > 1 && wcscmp(words[1], L"random") == 0)
        options.scene = L"random";   // the random choice, as the screensaver makes it
    else if (count > 1 && findScene(words[1]) < 0) {
        logf("test: there is no scene named %ls", words[1]);
        return 2;
    }
    int index = count > 1 && findScene(words[1]) >= 0 ? findScene(words[1]) : chooseScene(options);
    float time = count > 2 ? (float)_wtof(words[2]) : 20.0f;
    int width = count > 4 ? clampInt(_wtoi(words[3]), 64, 8192) : 1366;
    int height = count > 4 ? clampInt(_wtoi(words[4]), 64, 8192) : 768;
    CoInitializeEx(nullptr, COINIT_MULTITHREADED);
    if (!registerClass())
        return 1;
    HWND window = CreateWindowExW(0, CLASS_NAME, L"", WS_POPUP, 0, 0, 64, 64, nullptr, nullptr, GetModuleHandleW(nullptr), nullptr);
    HDC dc = window ? GetDC(window) : nullptr;
    Scene scene;
    Target target;
    if (!dc || !setPixelFormat(dc) || !startGL(dc) || !loadScene(scene, index) || !makeTarget(target, width, height, true))
        return 1;
    draw(scene, target, time, 1.0f, options, 0, 0);
    std::vector<BYTE> pixels((size_t)width * height * 3);
    glBindFramebuffer(GL_FRAMEBUFFER, target.buffer[2]);
    glPixelStorei(GL_PACK_ALIGNMENT, 1);
    glReadPixels(0, 0, width, height, GL_BGR, GL_UNSIGNED_BYTE, pixels.data());
    bool saved = writePng(words[0], pixels, (UINT)width, (UINT)height);
    // spread over time, as the scenes change along the way
    glFinish();
    double start = now(), worst = 0;
    for (int i = 0; i < 120; i++) {
        double before = now();
        draw(scene, target, time + i * 13.7f, 1.0f, options, 0, 0);
        glFinish();
        if (now() - before > worst)
            worst = now() - before;
    }
    logf("test: scene %ls at %d x %d: %.2f ms per frame, worst %.2f ms, GL error %u, picture %s",
         SCENES[index].name, width, height, (now() - start) / 120 * 1000, worst * 1000, glGetError(),
         saved ? "saved" : "NOT saved");
    return saved ? 0 : 1;
}

// ---------------------------------------------------------------------------------------------------
// The options window

static void setSpin(HWND dialog, int spin, int low, int high, int value, int step) {
    SendDlgItemMessageW(dialog, spin, UDM_SETRANGE32, low, high);
    UDACCEL speed = { 0, (UINT)step };
    SendDlgItemMessageW(dialog, spin, UDM_SETACCEL, 1, (LPARAM)&speed);
    SendDlgItemMessageW(dialog, spin, UDM_SETPOS32, 0, value);
}

static int getNumber(HWND dialog, int edit, int low, int high, int fallback) {
    BOOL ok = FALSE;
    int value = (int)GetDlgItemInt(dialog, edit, &ok, FALSE);
    return ok ? clampInt(value, low, high) : fallback;
}

// The playlist only matters for Random Each Time, which is the last entry of the list of scenes
static void enablePlaylist(HWND dialog) {
    BOOL random = SendDlgItemMessageW(dialog, IDC_SCENE, CB_GETCURSEL, 0, 0) == SCENE_COUNT;
    EnableWindow(GetDlgItem(dialog, IDC_PLAYLIST), random);
    EnableWindow(GetDlgItem(dialog, IDC_PLAY_LABEL), random);
}

// With vsync on, the screen sets the rate when plugged in, so that number is not used
static void enablePluggedRate(HWND dialog) {
    BOOL own = IsDlgButtonChecked(dialog, IDC_VSYNC) != BST_CHECKED;
    EnableWindow(GetDlgItem(dialog, IDC_FPS_AC), own);
    EnableWindow(GetDlgItem(dialog, IDC_FPS_AC_SPIN), own);
}

static void readDialog(HWND dialog, Options &o) {
    int chosen = (int)SendDlgItemMessageW(dialog, IDC_SCENE, CB_GETCURSEL, 0, 0);
    o.scene = chosen >= 0 && chosen < SCENE_COUNT ? SCENES[chosen].name : L"random";
    o.speed = getNumber(dialog, IDC_SPEED, 25, 200, o.speed);
    o.brightness = getNumber(dialog, IDC_BRIGHT, 30, 100, o.brightness);
    o.petals = IsDlgButtonChecked(dialog, IDC_PETALS) == BST_CHECKED;
    o.glitch = IsDlgButtonChecked(dialog, IDC_GLITCH) == BST_CHECKED;
    o.asciiOnly = IsDlgButtonChecked(dialog, IDC_PLAIN) == BST_CHECKED;
    o.vsync = IsDlgButtonChecked(dialog, IDC_VSYNC) == BST_CHECKED;
    o.fpsPlugged = getNumber(dialog, IDC_FPS_AC, 10, FPS_MAX, o.fpsPlugged);
    o.fpsBattery = getNumber(dialog, IDC_FPS_BAT, 5, FPS_MAX, o.fpsBattery);
    HWND list = GetDlgItem(dialog, IDC_PLAYLIST);
    for (int i = 0; i < SCENE_COUNT; i++)
        o.play[i] = ListView_GetCheckState(list, i) ? 1 : 0;
}

static INT_PTR CALLBACK dialogProc(HWND dialog, UINT message, WPARAM wParam, LPARAM) {
    switch (message) {
    case WM_INITDIALOG: {
        HICON icon = LoadIconW(GetModuleHandleW(nullptr), MAKEINTRESOURCEW(IDI_APP));
        SendMessageW(dialog, WM_SETICON, ICON_BIG, (LPARAM)icon);
        SendMessageW(dialog, WM_SETICON, ICON_SMALL, (LPARAM)icon);

        HWND list = GetDlgItem(dialog, IDC_PLAYLIST);
        ListView_SetExtendedListViewStyle(list, LVS_EX_CHECKBOXES | LVS_EX_FULLROWSELECT | LVS_EX_DOUBLEBUFFER);
        RECT area;
        GetClientRect(list, &area);
        LVCOLUMNW column = {};
        column.mask = LVCF_WIDTH;
        column.cx = area.right - GetSystemMetrics(SM_CXVSCROLL);
        ListView_InsertColumn(list, 0, &column);
        for (int i = 0; i < SCENE_COUNT; i++) {
            SendDlgItemMessageW(dialog, IDC_SCENE, CB_ADDSTRING, 0, (LPARAM)SCENES[i].title);
            LVITEMW item = {};
            item.mask = LVIF_TEXT;
            item.iItem = i;
            item.pszText = const_cast<wchar_t *>(SCENES[i].title);
            ListView_InsertItem(list, &item);
            ListView_SetCheckState(list, i, options.play[i] != 0);
        }
        SendDlgItemMessageW(dialog, IDC_SCENE, CB_ADDSTRING, 0, (LPARAM)L"Random Each Time");
        int chosen = options.scene == L"random" ? SCENE_COUNT : findScene(options.scene);
        SendDlgItemMessageW(dialog, IDC_SCENE, CB_SETCURSEL, chosen >= 0 ? chosen : chooseScene(options), 0);

        setSpin(dialog, IDC_SPEED_SPIN, 25, 200, options.speed, 5);
        setSpin(dialog, IDC_BRIGHT_SPIN, 30, 100, options.brightness, 5);
        setSpin(dialog, IDC_FPS_AC_SPIN, 10, FPS_MAX, options.fpsPlugged, 1);
        setSpin(dialog, IDC_FPS_BAT_SPIN, 5, FPS_MAX, options.fpsBattery, 1);
        CheckDlgButton(dialog, IDC_PETALS, options.petals ? BST_CHECKED : BST_UNCHECKED);
        CheckDlgButton(dialog, IDC_GLITCH, options.glitch ? BST_CHECKED : BST_UNCHECKED);
        CheckDlgButton(dialog, IDC_PLAIN, options.asciiOnly ? BST_CHECKED : BST_UNCHECKED);
        SetDlgItemTextW(dialog, IDC_ABOUT, L"ASCII Aesthetic " APP_VERSION_W L" was created by anthonytheinventor");
        CheckDlgButton(dialog, IDC_VSYNC, options.vsync ? BST_CHECKED : BST_UNCHECKED);
        enablePlaylist(dialog);
        enablePluggedRate(dialog);
        return TRUE;
    }
    case WM_COMMAND:
        switch (LOWORD(wParam)) {
        case IDC_SCENE:
            if (HIWORD(wParam) == CBN_SELCHANGE)
                enablePlaylist(dialog);
            return TRUE;
        case IDC_VSYNC:
            enablePluggedRate(dialog);
            return TRUE;
        case IDC_SHOW: {
            readDialog(dialog, options);
            saveOptions(options);
            wchar_t path[MAX_PATH];
            if (GetModuleFileNameW(nullptr, path, MAX_PATH))
                ShellExecuteW(dialog, L"open", path, L"/s", nullptr, SW_SHOWNORMAL);
            return TRUE;
        }
        case IDOK:
            readDialog(dialog, options);
            saveOptions(options);
            EndDialog(dialog, IDOK);
            return TRUE;
        case IDCANCEL:
            EndDialog(dialog, IDCANCEL);
            return TRUE;
        }
        break;
    }
    return FALSE;
}

static int runOptions(HWND parent) {
    INITCOMMONCONTROLSEX controls = { sizeof(controls), ICC_LISTVIEW_CLASSES | ICC_UPDOWN_CLASS | ICC_STANDARD_CLASSES };
    InitCommonControlsEx(&controls);
    DialogBoxParamW(GetModuleHandleW(nullptr), MAKEINTRESOURCEW(IDD_CONFIG), IsWindow(parent) ? parent : nullptr, dialogProc, 0);
    return 0;
}

// ---------------------------------------------------------------------------------------------------

// The window handle that follows /p or /c, written as "/p 1234" or "/c:1234"
static HWND handleAfter(const wchar_t *word, int count, wchar_t **words, int at) {
    const wchar_t *digits = word[2] == L':' ? word + 3 : (at + 1 < count ? words[at + 1] : L"");
    return (HWND)(UINT_PTR)_wcstoui64(digits, nullptr, 10);
}

int WINAPI wWinMain(HINSTANCE, HINSTANCE, LPWSTR, int) {
    options = loadOptions();

    int count = 0;
    wchar_t **words = CommandLineToArgvW(GetCommandLineW(), &count);
    for (int i = 1; words && i < count; i++) {
        const wchar_t *word = words[i];
        if (word[0] != L'/' && word[0] != L'-')
            continue;
        if (_wcsicmp(word + 1, L"test") == 0)
            return runTest(count - i - 1, words + i + 1);
        switch (towlower(word[1])) {
        case L's': return runFullScreen();
        case L'p': return runPreviewBox(handleAfter(word, count, words, i));
        case L'c': return runOptions(handleAfter(word, count, words, i));
        case L'a': return 0;   // "change password", from Windows 95: nothing to do
        }
    }
    return runOptions(nullptr);
}
