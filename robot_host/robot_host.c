/*
 * robot_host: run one Space Rangers HD planetary battle (MatrixGame.dll) outside the game.
 *
 * Experiment for the co-op plan: prove the battle DLL works in its own process when the
 * host supplies a window, a Direct3D 9 device and the 16 Rangers callbacks.
 * Interface layout follows source/game/Robot.pas (HD build) and the archived MatrixGame
 * source (Programm/MatrixGame/src/MatrixGameDll.hpp).
 *
 * Usage: robot_host.exe <game dir> [map|-] [lang] [width] [height]
 *   map   "-" lets the DLL pick its configured default map; otherwise e.g. Atoll.cmap
 *   lang  cfg sub-folder with robots.dat (Rus, Eng). Default Rus.
 * Writes robot_host.log and robot_result.txt next to the executable.
 * Build: robot_host/build.ps1. Run: tools/coop/run-battle.ps1. Facts: docs/coop/RESEARCH.md section 5.
 */
#define WIN32_LEAN_AND_MEAN
#ifndef UNICODE
#define UNICODE
#endif
#ifndef _UNICODE
#define _UNICODE
#endif
#include <windows.h>
#include <d3d9.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <wchar.h>
#include <stdarg.h>

/* ---------- interface (matches Robot.pas offsets) ---------- */

typedef struct {
    void *Buffer;   /* $00 host-owned allocation, returned to FreeText */
    void *Pixels;   /* $04 */
    int Pitch;      /* $08 */
    int Width;      /* $0C */
    int Height;     /* $10 */
} RobotTextImage;

typedef struct {
    void (__stdcall *PlaySound)(const wchar_t *name);
    void *(__stdcall *CreateSound)(const wchar_t *name, int group, int looping);
    void (__stdcall *FreeSound)(void *sound);
    void (__stdcall *StartSound)(void *sound);
    int (__stdcall *IsSoundPlaying)(void *sound);
    void (__stdcall *SetSoundVolume)(void *sound, float value);
    void (__stdcall *SetSoundPan)(void *sound, float value);
    float (__stdcall *GetSoundVolume)(void *sound);
    float (__stdcall *GetSoundPan)(void *sound);
    void (__stdcall *RenderText)(const wchar_t *text, const wchar_t *font, DWORD color,
                                 int width, int height, int alignx, int aligny, int wrap,
                                 int offx, int offy, RECT *clip, RobotTextImage *image);
    void (__stdcall *FreeText)(RobotTextImage *image);
    void (__stdcall *SetProgress)(float fraction);
    void (__stdcall *PlayMusic)(void);
    void (__stdcall *ReleaseTextures)(void);
    float (__stdcall *GetMusicVolume)(void);
    void (__stdcall *SetMusicVolume)(float value);
} RobotCallbacks; /* $40 */

#pragma pack(push, 4)
typedef struct {
    void *Direct3D;                 /* $00 borrowed */
    void *Device;                   /* $04 borrowed */
    unsigned char ShowStencilShadows; /* $08 */
    unsigned char ShowProjShadows;  /* $09 */
    unsigned char SelectEx;         /* $0A */
    unsigned char LandTexturesGloss;/* $0B */
    unsigned char ObjTexturesGloss; /* $0C */
    unsigned char SoftwareCursor;   /* $0D */
    unsigned char Sky;              /* $0E */
    unsigned char RobotShadow;      /* $0F */
    int ColorDepth;                 /* $10 */
    int ScreenWidth;                /* $14 */
    int ScreenHeight;               /* $18 */
    int RefreshRate;                /* $1C zero in windowed mode */
    float Brightness;               /* $20 */
    float Contrast;                 /* $24 */
    int FSAASamples;                /* $28 */
    int Anisotropy;                 /* $2C */
    float MaxDistance;              /* $30 */
    unsigned char VSync;            /* $34 */
    unsigned char Pad[3];
} RobotDisplaySettings; /* $38 */

typedef struct {
    int TimeMs, RobotsBuilt, RobotsDestroyed, TurretsBuilt, TurretsDestroyed, BuildingsDestroyed;
} RobotBattleStatistics;
#pragma pack(pop)

typedef struct {
    void (__stdcall *Initialize)(RobotCallbacks *callbacks);
    void (__stdcall *Finalize)(void);
    int (__stdcall *Support)(void);
    int (__stdcall *Run)(HINSTANCE instance, HWND window, const wchar_t *map,
                         RobotDisplaySettings *settings, const wchar_t *language,
                         const wchar_t *startText, const wchar_t *winText, const wchar_t *lossText,
                         const wchar_t *planet, RobotBattleStatistics *statistics);
} RobotInterface;

typedef RobotInterface *(__cdecl *GetRobotInterfaceFn)(void);

_Static_assert(sizeof(RobotTextImage) == 0x14, "text image size");
_Static_assert(sizeof(RobotCallbacks) == 0x40, "callbacks size");
_Static_assert(sizeof(RobotDisplaySettings) == 0x38, "settings size");
_Static_assert(sizeof(RobotBattleStatistics) == 0x18, "statistics size");

/* ---------- logging ---------- */

static FILE *g_log;
static wchar_t g_exeDir[MAX_PATH];

static void log_line(const char *fmt, ...)
{
    if (!g_log) return;
    SYSTEMTIME t;
    GetLocalTime(&t);
    fprintf(g_log, "%02d:%02d:%02d.%03d ", t.wHour, t.wMinute, t.wSecond, t.wMilliseconds);
    va_list ap;
    va_start(ap, fmt);
    vfprintf(g_log, fmt, ap);
    va_end(ap);
    fputc('\n', g_log);
    fflush(g_log);
}

static void logw(const char *prefix, const wchar_t *text)
{
    char buf[512];
    if (!text) { log_line("%s(null)", prefix); return; }
    WideCharToMultiByte(CP_UTF8, 0, text, -1, buf, sizeof buf, NULL, NULL);
    buf[sizeof buf - 1] = 0;
    log_line("%s%s", prefix, buf);
}

static LONG WINAPI crash_filter(EXCEPTION_POINTERS *e)
{
    log_line("CRASH: exception 0x%08lX at %p", e->ExceptionRecord->ExceptionCode,
         e->ExceptionRecord->ExceptionAddress);
    return EXCEPTION_EXECUTE_HANDLER;
}

/* ---------- callbacks ---------- */

static LONG g_soundCount, g_textCount, g_progressCount;

/* Sounds are stubs for the experiment: valid non-null handles, never playing. */
typedef struct { float volume, pan; } StubSound;

static void __stdcall cb_PlaySound(const wchar_t *name) { (void)name; }
static void *__stdcall cb_CreateSound(const wchar_t *name, int group, int looping)
{
    if (InterlockedIncrement(&g_soundCount) <= 3) logw("CreateSound: ", name);
    (void)group; (void)looping;
    StubSound *s = calloc(1, sizeof *s);
    s->volume = 1.0f;
    return s;
}
static void __stdcall cb_FreeSound(void *s) { free(s); }
static void __stdcall cb_StartSound(void *s) { (void)s; }
static int __stdcall cb_IsSoundPlaying(void *s) { (void)s; return 0; }
static void __stdcall cb_SetSoundVolume(void *s, float v) { if (s) ((StubSound *)s)->volume = v; }
static void __stdcall cb_SetSoundPan(void *s, float v) { if (s) ((StubSound *)s)->pan = v; }
static float __stdcall cb_GetSoundVolume(void *s) { return s ? ((StubSound *)s)->volume : 0.0f; }
static float __stdcall cb_GetSoundPan(void *s) { return s ? ((StubSound *)s)->pan : 0.0f; }

/* Text: rendered with GDI instead of the game's bitmap fonts. Markup tags <...> are dropped. */
static HFONT g_font;

static wchar_t *strip_tags(const wchar_t *text)
{
    size_t n = wcslen(text);
    wchar_t *out = malloc((n + 1) * sizeof *out), *o = out;
    int inTag = 0;
    for (const wchar_t *p = text; *p; p++) {
        if (*p == L'<') { inTag = 1; continue; }
        if (inTag) { if (*p == L'>') inTag = 0; continue; }
        *o++ = *p;
    }
    *o = 0;
    return out;
}

static void __stdcall cb_RenderText(const wchar_t *text, const wchar_t *font, DWORD color,
                                    int width, int height, int alignx, int aligny, int wrap,
                                    int offx, int offy, RECT *clip, RobotTextImage *image)
{
    LONG n = InterlockedIncrement(&g_textCount);
    if (n <= 5) {
        logw("RenderText font=", font);
        log_line("  color=%08lX size=%dx%d align=%d,%d wrap=%d", color, width, height, alignx, aligny, wrap);
    }
    memset(image, 0, sizeof *image);
    wchar_t *plain = strip_tags(text ? text : L"");

    HDC dc = CreateCompatibleDC(NULL);
    HGDIOBJ oldFont = SelectObject(dc, g_font);
    UINT base = DT_NOPREFIX | (wrap ? DT_WORDBREAK : 0);
    RECT measure = {0, 0, wrap && width > 4 ? width - 4 : 4096, 0};
    DrawTextW(dc, plain, -1, &measure, base | DT_CALCRECT);
    int textW = measure.right - measure.left, textH = measure.bottom - measure.top;
    if (width <= 0) width = textW + 4;
    if (height <= 0) height = textH + 4;

    BITMAPINFO bi = {0};
    bi.bmiHeader.biSize = sizeof bi.bmiHeader;
    bi.bmiHeader.biWidth = width;
    bi.bmiHeader.biHeight = -height; /* top-down */
    bi.bmiHeader.biPlanes = 1;
    bi.bmiHeader.biBitCount = 32;
    void *bits = NULL;
    HBITMAP dib = CreateDIBSection(dc, &bi, DIB_RGB_COLORS, &bits, NULL, 0);
    HGDIOBJ oldBmp = SelectObject(dc, dib);
    memset(bits, 0, (size_t)width * height * 4);

    SetBkMode(dc, TRANSPARENT);
    SetTextColor(dc, RGB(255, 255, 255));
    if (clip) IntersectClipRect(dc, clip->left, clip->top, clip->right, clip->bottom);
    RECT r = {2 + offx, 2 + offy, width - 2 + offx, height - 2 + offy};
    UINT flags = base;
    if (alignx == 1) flags |= DT_CENTER;
    else if (alignx == 2) flags |= DT_RIGHT;
    if (aligny == 1) r.top = (height - textH) / 2 + offy;
    else if (aligny == 2) r.top = height - textH - 2 + offy;
    DrawTextW(dc, plain, -1, &r, flags);
    GdiFlush();

    /* GDI gives coverage in RGB; turn it into straight ARGB in the requested color. */
    unsigned colorA = (color >> 24) ? (color >> 24) : 255;
    unsigned char *pixels = malloc((size_t)width * height * 4);
    const unsigned char *src = bits;
    for (int i = 0; i < width * height; i++) {
        unsigned cov = src[i * 4 + 0];
        if (src[i * 4 + 1] > cov) cov = src[i * 4 + 1];
        if (src[i * 4 + 2] > cov) cov = src[i * 4 + 2];
        unsigned a = cov * colorA / 255;
        unsigned px = (a << 24) | (color & 0x00FFFFFF);
        memcpy(pixels + i * 4, &px, 4);
    }

    SelectObject(dc, oldBmp);
    SelectObject(dc, oldFont);
    DeleteObject(dib);
    DeleteDC(dc);
    free(plain);

    image->Buffer = pixels;
    image->Pixels = pixels;
    image->Pitch = width * 4;
    image->Width = width;
    image->Height = height;
}

static void __stdcall cb_FreeText(RobotTextImage *image)
{
    if (image && image->Buffer) free(image->Buffer);
    if (image) memset(image, 0, sizeof *image);
}

static void __stdcall cb_SetProgress(float f)
{
    LONG n = InterlockedIncrement(&g_progressCount);
    if (n <= 3 || f >= 0.999f) log_line("SetProgress %.3f", f);
}
static LONG g_musicCalls;
/* Called every frame (the archived source's m_Takt); log only the first call. */
static void __stdcall cb_PlayMusic(void) { if (InterlockedIncrement(&g_musicCalls) == 1) log_line("PlayMusic (first frame)"); }
static void __stdcall cb_ReleaseTextures(void) { log_line("ReleaseTextures"); }
static float g_musicVolume = 1.0f;
static float __stdcall cb_GetMusicVolume(void) { return g_musicVolume; }
static void __stdcall cb_SetMusicVolume(float v) { g_musicVolume = v; }

/* ---------- window ---------- */

static LRESULT CALLBACK host_wndproc(HWND w, UINT m, WPARAM wp, LPARAM lp)
{
    if (m == WM_DESTROY) { PostQuitMessage(0); return 0; }
    return DefWindowProcW(w, m, wp, lp);
}

static void write_result(int code, const char *status, const RobotBattleStatistics *s)
{
    wchar_t path[MAX_PATH];
    swprintf(path, MAX_PATH, L"%ls\\robot_result.txt", g_exeDir);
    FILE *f = _wfopen(path, L"w");
    if (!f) return;
    fprintf(f, "status=%s\nresult=%d\ntime_ms=%d\nrobots_built=%d\nrobots_destroyed=%d\n"
               "turrets_built=%d\nturrets_destroyed=%d\nbuildings_destroyed=%d\n",
            status, code, s->TimeMs, s->RobotsBuilt, s->RobotsDestroyed, s->TurretsBuilt,
            s->TurretsDestroyed, s->BuildingsDestroyed);
    fclose(f);
}

int wmain(int argc, wchar_t **argv)
{
    GetModuleFileNameW(NULL, g_exeDir, MAX_PATH);
    wchar_t *slash = wcsrchr(g_exeDir, L'\\');
    if (slash) *slash = 0;
    wchar_t logPath[MAX_PATH];
    swprintf(logPath, MAX_PATH, L"%ls\\robot_host.log", g_exeDir);
    g_log = _wfopen(logPath, L"w");
    SetUnhandledExceptionFilter(crash_filter);

    if (argc < 2) {
        log_line("usage: robot_host <game dir> [map|-] [lang] [width] [height]");
        return 2;
    }
    const wchar_t *gameDir = argv[1];
    const wchar_t *map = (argc > 2 && wcscmp(argv[2], L"-") != 0) ? argv[2] : NULL;
    const wchar_t *lang = argc > 3 ? argv[3] : L"Rus";
    int width = argc > 4 ? _wtoi(argv[4]) : 1280;
    int height = argc > 5 ? _wtoi(argv[5]) : 720;
    logw("game dir: ", gameDir);
    logw("map: ", map ? map : L"(default from robots.dat)");
    logw("lang: ", lang);

    RobotBattleStatistics stats = {0};
    if (!SetCurrentDirectoryW(gameDir)) { log_line("cannot enter game dir (%lu)", GetLastError()); return 3; }
    SetDllDirectoryW(gameDir);

    HMODULE dll = LoadLibraryW(L"MatrixGame.dll");
    if (!dll) { log_line("LoadLibrary MatrixGame.dll failed (%lu)", GetLastError()); write_result(-1, "load_failed", &stats); return 4; }
    GetRobotInterfaceFn getInterface = (GetRobotInterfaceFn)GetProcAddress(dll, "GetRobotInterface");
    if (!getInterface) { log_line("GetRobotInterface export missing"); return 5; }
    RobotInterface *ri = getInterface();
    log_line("interface %p: Initialize=%p Finalize=%p Support=%p Run=%p", (void *)ri,
         (void *)ri->Initialize, (void *)ri->Finalize, (void *)ri->Support, (void *)ri->Run);
    int support = ri->Support();
    log_line("Support() = %d (0 = hardware OK)", support);

    static RobotCallbacks cb = {
        cb_PlaySound, cb_CreateSound, cb_FreeSound, cb_StartSound, cb_IsSoundPlaying,
        cb_SetSoundVolume, cb_SetSoundPan, cb_GetSoundVolume, cb_GetSoundPan,
        cb_RenderText, cb_FreeText, cb_SetProgress, cb_PlayMusic, cb_ReleaseTextures,
        cb_GetMusicVolume, cb_SetMusicVolume};
    g_font = CreateFontW(-16, 0, 0, 0, FW_NORMAL, 0, 0, 0, DEFAULT_CHARSET, OUT_DEFAULT_PRECIS,
                         CLIP_DEFAULT_PRECIS, ANTIALIASED_QUALITY, DEFAULT_PITCH, L"Tahoma");
    ri->Initialize(&cb);
    log_line("Initialize done");

    HINSTANCE inst = GetModuleHandleW(NULL);
    WNDCLASSW wc = {0};
    wc.lpfnWndProc = host_wndproc;
    wc.hInstance = inst;
    wc.hCursor = LoadCursor(NULL, IDC_ARROW);
    wc.lpszClassName = L"RobotHostWindow";
    RegisterClassW(&wc);
    RECT wr = {0, 0, width, height};
    AdjustWindowRect(&wr, WS_OVERLAPPEDWINDOW, FALSE);
    HWND wnd = CreateWindowW(wc.lpszClassName, L"Robot battle host", WS_OVERLAPPEDWINDOW | WS_VISIBLE,
                             CW_USEDEFAULT, CW_USEDEFAULT, wr.right - wr.left, wr.bottom - wr.top,
                             NULL, NULL, inst, NULL);
    ShowWindow(wnd, SW_SHOW);
    UpdateWindow(wnd);

    IDirect3D9 *d3d = Direct3DCreate9(D3D_SDK_VERSION);
    if (!d3d) { log_line("Direct3DCreate9 failed"); return 6; }
    D3DPRESENT_PARAMETERS pp = {0};
    pp.Windowed = TRUE;
    pp.SwapEffect = D3DSWAPEFFECT_DISCARD;
    pp.BackBufferWidth = width;
    pp.BackBufferHeight = height;
    pp.BackBufferFormat = D3DFMT_X8R8G8B8;
    pp.BackBufferCount = 1;
    pp.EnableAutoDepthStencil = TRUE;
    pp.AutoDepthStencilFormat = D3DFMT_D24S8;
    pp.hDeviceWindow = wnd;
    pp.PresentationInterval = D3DPRESENT_INTERVAL_ONE;
    IDirect3DDevice9 *dev = NULL;
    HRESULT hr = IDirect3D9_CreateDevice(d3d, D3DADAPTER_DEFAULT, D3DDEVTYPE_HAL, wnd,
                                         D3DCREATE_MULTITHREADED | D3DCREATE_HARDWARE_VERTEXPROCESSING, &pp, &dev);
    if (FAILED(hr))
        hr = IDirect3D9_CreateDevice(d3d, D3DADAPTER_DEFAULT, D3DDEVTYPE_HAL, wnd,
                                     D3DCREATE_MULTITHREADED | D3DCREATE_SOFTWARE_VERTEXPROCESSING, &pp, &dev);
    if (FAILED(hr) || !dev) { log_line("CreateDevice failed 0x%08lX", hr); return 7; }
    log_line("D3D9 device %p created (%dx%d windowed)", (void *)dev, width, height);

    RobotDisplaySettings set = {0};
    set.Direct3D = d3d;
    set.Device = dev;
    set.ShowStencilShadows = 1;
    set.ShowProjShadows = 1;
    set.SelectEx = 0;
    set.LandTexturesGloss = 1;
    set.ObjTexturesGloss = 1;
    set.SoftwareCursor = 0;
    set.Sky = 2;
    set.RobotShadow = 1;
    set.ColorDepth = 32;
    set.ScreenWidth = width;
    set.ScreenHeight = height;
    set.RefreshRate = 0;
    set.Brightness = 0.5f;
    set.Contrast = 0.5f;
    set.FSAASamples = 0;
    set.Anisotropy = 0;
    set.MaxDistance = 1.0f;
    set.VSync = 1;

    /* Same shape as FRun: "6" + difficulty tier (1..4) + "1" + text. */
    const wchar_t *start = L"621Тестовий бій поза грою: знищіть базу противника.";
    const wchar_t *win = L"Перемога! Хост боїв працює.";
    const wchar_t *loss = L"Поразка. Хост боїв працює.";

    log_line("Run: starting battle");
    DWORD t0 = GetTickCount();
    int result = ri->Run(inst, wnd, map, &set, lang, start, win, loss, L"Тестова планета", &stats);
    log_line("Run returned %d after %lu s (%ld frames)", result, (GetTickCount() - t0) / 1000, g_musicCalls);

    const char *status = "ok";
    if (result >= 100) { status = "dll_error"; result -= 100; }
    log_line("result=%d (%s): time=%d ms, robots built %d / destroyed %d, turrets built %d / destroyed %d, buildings destroyed %d",
         result, status, stats.TimeMs, stats.RobotsBuilt, stats.RobotsDestroyed, stats.TurretsBuilt,
         stats.TurretsDestroyed, stats.BuildingsDestroyed);
    write_result(result, status, &stats);

    ri->Finalize();
    IDirect3DDevice9_Release(dev);
    IDirect3D9_Release(d3d);
    DestroyWindow(wnd);
    FreeLibrary(dll);
    log_line("clean exit");
    if (g_log) fclose(g_log);
    return result;
}
