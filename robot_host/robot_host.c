/*
 * robot_host: runs Space Rangers HD planetary battles (MatrixGame.dll) in their own 32-bit
 * process for the FPC port (co-op checklists rh-ipc, rh-port).
 *
 * MatrixGame.dll is 32-bit, owns its window and message loop and needs a real Direct3D 9
 * device, while the port is SDL-based and 64-bit. So the game starts this host and talks to
 * it over a loopback TCP connection (platform/RobotHostLink.pas has the other side and the
 * message list). The host supplies the window and the device; the DLL's 16 callbacks are
 * forwarded to the game, which plays the sounds and music, renders the texts with its fonts
 * and draws the loading screen, as the original game did in process.
 *
 * Link mode (started by the game; its working directory is the game folder):
 *   robot_host.exe --connect=<port> --token=<n> --parent=<pid> [--log=<file>]
 *                  [--test-play=surrender|exit|crash]
 *   --test-play (autotests, "cheat realbattles <plan>"): the host ends the battle itself with
 *   keys, its window off screen (or over the game's) and never active; crash: it dies with an
 *   access violation once the battle has begun (checklist rh-crash).
 * Standalone mode (experiment, tools/coop/run-battle.ps1; stub sounds, GDI text):
 *   robot_host.exe <game dir> [map|-] [lang] [width] [height]
 *   Writes robot_host.log and robot_result.txt next to the executable.
 * Build: robot_host/build.ps1. Facts: docs/coop/RESEARCH.md section 5.
 */
#define WIN32_LEAN_AND_MEAN
#ifndef UNICODE
#define UNICODE
#endif
#ifndef _UNICODE
#define _UNICODE
#endif
#include <winsock2.h>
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

/* ---------- link protocol (platform/RobotHostLink.pas) ---------- */

enum {
    LINK_VERSION = 2,
    /* host -> game */
    RM_HELLO = 1, RM_PLAY_SOUND, RM_CREATE_SOUND, RM_FREE_SOUND, RM_START_SOUND,
    RM_SET_SOUND_VOLUME, RM_SET_SOUND_PAN, RM_RENDER_TEXT, RM_SET_PROGRESS, RM_PLAY_MUSIC,
    RM_BEGIN, RM_SET_MUSIC_VOLUME, RM_SHOWN, RM_RESULT, RM_LOG, RM_RELEASED,
    /* game -> host */
    RM_START = 101, RM_TEXT_IMAGE, RM_SOUND_ENDED, RM_PROGRESS_FRAME, RM_CLOSE, RM_READY
};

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

/* ---------- window and device ---------- */

static HWND g_wnd;
static IDirect3D9 *g_d3d;
static IDirect3DDevice9 *g_dev;
static volatile LONG g_allowShow = 1; /* link mode holds the window back until there is a picture */
static const wchar_t *g_testPlay;     /* --test-play: the battle is played by test_play_thread */
static DWORD g_exStyle;

static LRESULT CALLBACK host_wndproc(HWND w, UINT m, WPARAM wp, LPARAM lp)
{
    if (m == WM_WINDOWPOSCHANGING && !g_allowShow) {
        /* The DLL shows the window when it starts; the game's loading screen is still the
           picture until the host has a copy of it to draw. */
        ((WINDOWPOS *)lp)->flags &= ~SWP_SHOWWINDOW;
    }
    if (m == WM_DESTROY) { PostQuitMessage(0); return 0; }
    return DefWindowProcW(w, m, wp, lp);
}

static int create_window(int x, int y, int width, int height, DWORD style, HICON icon, const wchar_t *title)
{
    HINSTANCE inst = GetModuleHandleW(NULL);
    WNDCLASSW wc = {0};
    wc.lpfnWndProc = host_wndproc;
    wc.hInstance = inst;
    wc.hCursor = LoadCursor(NULL, IDC_ARROW);
    wc.hbrBackground = (HBRUSH)GetStockObject(BLACK_BRUSH);
    wc.hIcon = icon;
    wc.lpszClassName = L"RobotHostWindow";
    RegisterClassW(&wc);
    RECT wr = {0, 0, width, height};
    AdjustWindowRect(&wr, style, FALSE);
    if (x == CW_USEDEFAULT)
        g_wnd = CreateWindowW(wc.lpszClassName, title, style, CW_USEDEFAULT, CW_USEDEFAULT,
                              wr.right - wr.left, wr.bottom - wr.top, NULL, NULL, inst, NULL);
    else
        g_wnd = CreateWindowExW(g_exStyle, wc.lpszClassName, title, style, x, y,
                                wr.right - wr.left, wr.bottom - wr.top, NULL, NULL, inst, NULL);
    if (!g_wnd) { log_line("CreateWindow failed (%lu)", GetLastError()); return 0; }
    if (icon) {
        SendMessageW(g_wnd, WM_SETICON, ICON_BIG, (LPARAM)icon);
        SendMessageW(g_wnd, WM_SETICON, ICON_SMALL, (LPARAM)icon);
    }
    return 1;
}

static int create_device(int width, int height)
{
    g_d3d = Direct3DCreate9(D3D_SDK_VERSION);
    if (!g_d3d) { log_line("Direct3DCreate9 failed"); return 0; }
    D3DPRESENT_PARAMETERS pp = {0};
    pp.Windowed = TRUE;
    pp.SwapEffect = D3DSWAPEFFECT_DISCARD;
    pp.BackBufferWidth = width;
    pp.BackBufferHeight = height;
    pp.BackBufferFormat = D3DFMT_X8R8G8B8;
    pp.BackBufferCount = 1;
    pp.EnableAutoDepthStencil = TRUE;
    pp.AutoDepthStencilFormat = D3DFMT_D24S8;
    pp.hDeviceWindow = g_wnd;
    pp.PresentationInterval = D3DPRESENT_INTERVAL_ONE;
    HRESULT hr = IDirect3D9_CreateDevice(g_d3d, D3DADAPTER_DEFAULT, D3DDEVTYPE_HAL, g_wnd,
                                         D3DCREATE_MULTITHREADED | D3DCREATE_HARDWARE_VERTEXPROCESSING, &pp, &g_dev);
    if (FAILED(hr))
        hr = IDirect3D9_CreateDevice(g_d3d, D3DADAPTER_DEFAULT, D3DDEVTYPE_HAL, g_wnd,
                                     D3DCREATE_MULTITHREADED | D3DCREATE_SOFTWARE_VERTEXPROCESSING, &pp, &g_dev);
    if (FAILED(hr) || !g_dev) { log_line("CreateDevice failed 0x%08lX", hr); return 0; }
    log_line("D3D9 device created (%dx%d windowed)", width, height);
    return 1;
}

static void release_device(void)
{
    if (g_dev) IDirect3DDevice9_Release(g_dev);
    if (g_d3d) IDirect3D9_Release(g_d3d);
    g_dev = NULL;
    g_d3d = NULL;
}

static void pump_window_messages(void)
{
    MSG msg;
    while (PeekMessageW(&msg, NULL, 0, 0, PM_REMOVE)) {
        TranslateMessage(&msg);
        DispatchMessageW(&msg);
    }
}

static void enable_dpi_awareness(void)
{
    /* The game window's rectangle must come in physical pixels, as the device uses them. */
    HMODULE user = GetModuleHandleW(L"user32.dll");
    typedef BOOL (WINAPI *SetContextFn)(HANDLE);
    typedef BOOL (WINAPI *SetAwareFn)(void);
    SetContextFn setContext = user ? (SetContextFn)(void *)GetProcAddress(user, "SetProcessDpiAwarenessContext") : NULL;
    if (setContext && setContext((HANDLE)(INT_PTR)-4)) return; /* per monitor v2 */
    SetAwareFn setAware = user ? (SetAwareFn)(void *)GetProcAddress(user, "SetProcessDPIAware") : NULL;
    if (setAware) setAware();
}

/* ---------- link: socket and messages ---------- */

static SOCKET g_sock = INVALID_SOCKET;
static CRITICAL_SECTION g_lock;

typedef struct {
    unsigned char *data;
    int size, capacity;
} Buf;

static void buf_reserve(Buf *b, int n)
{
    if (b->size + n <= b->capacity) return;
    int cap = b->capacity ? b->capacity * 2 : 256;
    while (cap < b->size + n) cap *= 2;
    b->data = realloc(b->data, cap);
    b->capacity = cap;
}
static void buf_start(Buf *b, int kind) { b->size = 0; buf_reserve(b, 5); b->size = 5; b->data[4] = (unsigned char)kind; }
static void buf_raw(Buf *b, const void *p, int n) { if (n <= 0) return; buf_reserve(b, n); memcpy(b->data + b->size, p, n); b->size += n; }
static void buf_u32(Buf *b, unsigned v) { buf_raw(b, &v, 4); }
static void buf_i32(Buf *b, int v) { buf_raw(b, &v, 4); }
static void buf_f32(Buf *b, float v) { buf_raw(b, &v, 4); }
static void buf_text(Buf *b, const wchar_t *s)
{
    unsigned n = s ? (unsigned)wcslen(s) : 0;
    buf_u32(b, n);
    buf_raw(b, s, (int)(n * sizeof(wchar_t)));
}

typedef struct {
    unsigned char *data;
    int size, pos, kind;
} Msg;

static int msg_ok(Msg *m, int n) { return m->pos + n <= m->size; }
static unsigned msg_u32(Msg *m) { unsigned v = 0; if (msg_ok(m, 4)) memcpy(&v, m->data + m->pos, 4); m->pos += 4; return v; }
static int msg_i32(Msg *m) { return (int)msg_u32(m); }
static float msg_f32(Msg *m) { float v = 0; if (msg_ok(m, 4)) memcpy(&v, m->data + m->pos, 4); m->pos += 4; return v; }
static wchar_t *msg_text(Msg *m)
{
    unsigned n = msg_u32(m);
    if (!msg_ok(m, (int)(n * 2))) n = 0;
    wchar_t *s = malloc((n + 1) * sizeof(wchar_t));
    memcpy(s, m->data + m->pos, n * 2);
    s[n] = 0;
    m->pos += n * 2;
    return s;
}

static void link_lost(const char *where)
{
    log_line("connection to the game lost (%s, WSA %d); exiting", where, WSAGetLastError());
    ExitProcess(3);
}

static void link_send(Buf *b)
{
    unsigned size = (unsigned)(b->size - 4);
    memcpy(b->data, &size, 4);
    int sent = 0;
    while (sent < b->size) {
        int n = send(g_sock, (const char *)b->data + sent, b->size - sent, 0);
        if (n <= 0) link_lost("send");
        sent += n;
    }
}

static int recv_all(void *p, int n)
{
    char *c = p;
    while (n > 0) {
        int got = recv(g_sock, c, n, 0);
        if (got <= 0) return 0;
        c += got;
        n -= got;
    }
    return 1;
}

/* Reads one message; with wait 0 returns 0 at once when nothing has arrived. */
static int link_read(Msg *m, int wait)
{
    if (!wait) {
        fd_set set;
        FD_ZERO(&set);
        FD_SET(g_sock, &set);
        struct timeval tv = {0, 0};
        int r = select(0, &set, NULL, NULL, &tv);
        if (r < 0) link_lost("select");
        if (r == 0) return 0;
    }
    unsigned char header[5];
    if (!recv_all(header, 5)) link_lost("recv");
    unsigned size;
    memcpy(&size, header, 4);
    if (size < 1 || size > 64u * 1024 * 1024) link_lost("frame size");
    free(m->data);
    m->size = (int)size - 1;
    m->data = malloc(m->size ? m->size : 1);
    m->pos = 0;
    m->kind = header[4];
    if (m->size && !recv_all(m->data, m->size)) link_lost("recv");
    return 1;
}

static void link_log(const char *fmt, ...)
{
    char text[512];
    va_list ap;
    va_start(ap, fmt);
    vsnprintf(text, sizeof text, fmt, ap);
    va_end(ap);
    log_line("%s", text);
    wchar_t wide[512];
    MultiByteToWideChar(CP_UTF8, 0, text, -1, wide, 512);
    Buf b = {0};
    buf_start(&b, RM_LOG);
    buf_text(&b, wide);
    EnterCriticalSection(&g_lock);
    link_send(&b);
    LeaveCriticalSection(&g_lock);
    free(b.data);
}

/* ---------- link: sounds (the game plays them; the host keeps their state) ---------- */

typedef struct LinkSound {
    unsigned id;
    float volume, pan;
    int playing;
    struct LinkSound *next;
} LinkSound;

static LinkSound *g_sounds;
static unsigned g_nextSoundId;
static Buf g_out;
static Msg g_in;
static int g_closeReceived, g_readyReceived;

static void handle_async(Msg *m)
{
    if (m->kind == RM_SOUND_ENDED) {
        unsigned id = msg_u32(m);
        for (LinkSound *s = g_sounds; s; s = s->next)
            if (s->id == id) { s->playing = 0; break; }
    } else if (m->kind == RM_CLOSE) {
        g_closeReceived = 1;
    } else if (m->kind == RM_READY) {
        g_readyReceived = 1;
    } else {
        log_line("unexpected message %d from the game", m->kind);
    }
}

/* After the battle: answers the window and the game's messages until *flag is set. */
static void wait_for_game(int *flag, DWORD timeoutMs)
{
    DWORD waitStart = GetTickCount();
    while (!*flag && GetTickCount() - waitStart < timeoutMs) {
        pump_window_messages();
        fd_set set;
        FD_ZERO(&set);
        FD_SET(g_sock, &set);
        struct timeval tv = {0, 10000};
        int r = select(0, &set, NULL, NULL, &tv);
        if (r < 0) return;
        if (r > 0) {
            unsigned char header[5];
            if (!recv_all(header, 5)) return;
            unsigned size;
            memcpy(&size, header, 4);
            if (size < 1 || size > 64u * 1024 * 1024) return;
            free(g_in.data);
            g_in.size = (int)size - 1;
            g_in.data = malloc(g_in.size ? g_in.size : 1);
            g_in.pos = 0;
            g_in.kind = header[4];
            if (g_in.size && !recv_all(g_in.data, g_in.size)) return;
            handle_async(&g_in);
        }
    }
    if (!*flag) log_line("the game did not answer after the battle");
}

/* Takes what the game has sent so far (sound ends). Caller holds g_lock. */
static void drain(void)
{
    while (link_read(&g_in, 0))
        handle_async(&g_in);
}

/* Waits for the answer of the given kind. Caller holds g_lock. */
static void wait_answer(int kind)
{
    for (;;) {
        link_read(&g_in, 1);
        if (g_in.kind == kind) return;
        handle_async(&g_in);
    }
}

static void send_simple_u32(int kind, unsigned value)
{
    EnterCriticalSection(&g_lock);
    buf_start(&g_out, kind);
    buf_u32(&g_out, value);
    link_send(&g_out);
    LeaveCriticalSection(&g_lock);
}

static void __stdcall lk_PlaySound(const wchar_t *name)
{
    EnterCriticalSection(&g_lock);
    buf_start(&g_out, RM_PLAY_SOUND);
    buf_text(&g_out, name);
    link_send(&g_out);
    LeaveCriticalSection(&g_lock);
}

static void *__stdcall lk_CreateSound(const wchar_t *name, int group, int looping)
{
    EnterCriticalSection(&g_lock);
    LinkSound *s = calloc(1, sizeof *s);
    s->id = ++g_nextSoundId;
    s->volume = 1.0f;
    s->next = g_sounds;
    g_sounds = s;
    buf_start(&g_out, RM_CREATE_SOUND);
    buf_u32(&g_out, s->id);
    buf_text(&g_out, name);
    buf_i32(&g_out, group);
    buf_i32(&g_out, looping);
    link_send(&g_out);
    LeaveCriticalSection(&g_lock);
    return s;
}

static void __stdcall lk_FreeSound(void *p)
{
    LinkSound *s = p;
    if (!s) return;
    EnterCriticalSection(&g_lock);
    for (LinkSound **link = &g_sounds; *link; link = &(*link)->next)
        if (*link == s) { *link = s->next; break; }
    buf_start(&g_out, RM_FREE_SOUND);
    buf_u32(&g_out, s->id);
    link_send(&g_out);
    LeaveCriticalSection(&g_lock);
    free(s);
}

static void __stdcall lk_StartSound(void *p)
{
    LinkSound *s = p;
    if (!s) return;
    s->playing = 1;
    send_simple_u32(RM_START_SOUND, s->id);
}

static int __stdcall lk_IsSoundPlaying(void *p)
{
    LinkSound *s = p;
    if (!s) return 0;
    EnterCriticalSection(&g_lock);
    drain();
    int playing = s->playing;
    LeaveCriticalSection(&g_lock);
    return playing;
}

static void __stdcall lk_SetSoundVolume(void *p, float v)
{
    LinkSound *s = p;
    if (!s) return;
    s->volume = v;
    EnterCriticalSection(&g_lock);
    buf_start(&g_out, RM_SET_SOUND_VOLUME);
    buf_u32(&g_out, s->id);
    buf_f32(&g_out, v);
    link_send(&g_out);
    LeaveCriticalSection(&g_lock);
}

static void __stdcall lk_SetSoundPan(void *p, float v)
{
    LinkSound *s = p;
    if (!s) return;
    s->pan = v;
    EnterCriticalSection(&g_lock);
    buf_start(&g_out, RM_SET_SOUND_PAN);
    buf_u32(&g_out, s->id);
    buf_f32(&g_out, v);
    link_send(&g_out);
    LeaveCriticalSection(&g_lock);
}

static float __stdcall lk_GetSoundVolume(void *p) { return p ? ((LinkSound *)p)->volume : 0.0f; }
static float __stdcall lk_GetSoundPan(void *p) { return p ? ((LinkSound *)p)->pan : 0.0f; }

/* ---------- link: text (rendered by the game with its fonts) ---------- */

static LONG g_textCount;

static void __stdcall lk_RenderText(const wchar_t *text, const wchar_t *font, DWORD color,
                                    int width, int height, int alignx, int aligny, int wrap,
                                    int offx, int offy, RECT *clip, RobotTextImage *image)
{
    memset(image, 0, sizeof *image);
    EnterCriticalSection(&g_lock);
    g_textCount++;
    buf_start(&g_out, RM_RENDER_TEXT);
    buf_text(&g_out, text);
    buf_text(&g_out, font);
    buf_u32(&g_out, color);
    buf_i32(&g_out, width);
    buf_i32(&g_out, height);
    buf_i32(&g_out, alignx);
    buf_i32(&g_out, aligny);
    buf_i32(&g_out, wrap);
    buf_i32(&g_out, offx);
    buf_i32(&g_out, offy);
    buf_i32(&g_out, clip != NULL);
    if (clip) {
        buf_i32(&g_out, clip->left);
        buf_i32(&g_out, clip->top);
        buf_i32(&g_out, clip->right);
        buf_i32(&g_out, clip->bottom);
    }
    link_send(&g_out);
    wait_answer(RM_TEXT_IMAGE);
    int w = msg_i32(&g_in), h = msg_i32(&g_in);
    if (w > 0 && h > 0 && msg_ok(&g_in, w * h * 4)) {
        unsigned char *pixels = malloc((size_t)w * h * 4);
        memcpy(pixels, g_in.data + g_in.pos, (size_t)w * h * 4);
        image->Buffer = pixels;
        image->Pixels = pixels;
        image->Pitch = w * 4;
        image->Width = w;
        image->Height = h;
    }
    LeaveCriticalSection(&g_lock);
}

static void __stdcall lk_FreeText(RobotTextImage *image)
{
    if (image && image->Buffer) free(image->Buffer);
    if (image) memset(image, 0, sizeof *image);
}

/* ---------- link: loading screen, window, music ---------- */

static int g_shown, g_frames;

/* Shows the battle window over the game's and tells the game to hide its own. */
static void show_window(void)
{
    if (g_shown) return;
    g_shown = 1;
    InterlockedExchange(&g_allowShow, 1);
    if (g_testPlay) {
        ShowWindow(g_wnd, SW_SHOWNOACTIVATE);
    } else {
        ShowWindow(g_wnd, SW_SHOW);
        SetForegroundWindow(g_wnd);
    }
    buf_start(&g_out, RM_SHOWN);
    link_send(&g_out);
    log_line("window shown");
}

static void draw_frame(int w, int h, const unsigned char *pixels)
{
    IDirect3DSurface9 *surface = NULL, *back = NULL;
    HRESULT hr = IDirect3DDevice9_CreateOffscreenPlainSurface(g_dev, w, h, D3DFMT_X8R8G8B8, D3DPOOL_DEFAULT, &surface, NULL);
    if (FAILED(hr)) { log_line("loading frame: CreateOffscreenPlainSurface 0x%08lX", hr); return; }
    D3DLOCKED_RECT locked;
    if (SUCCEEDED(IDirect3DSurface9_LockRect(surface, &locked, NULL, 0))) {
        for (int y = 0; y < h; y++)
            memcpy((unsigned char *)locked.pBits + (size_t)y * locked.Pitch, pixels + (size_t)y * w * 4, (size_t)w * 4);
        IDirect3DSurface9_UnlockRect(surface);
    }
    if (SUCCEEDED(IDirect3DDevice9_GetBackBuffer(g_dev, 0, 0, D3DBACKBUFFER_TYPE_MONO, &back))) {
        D3DSURFACE_DESC desc;
        IDirect3DSurface9_GetDesc(back, &desc);
        /* Keep the picture's proportions; bars are black, as the game's own. */
        RECT dest = {0, 0, (LONG)desc.Width, (LONG)desc.Height};
        if ((long long)desc.Width * h > (long long)desc.Height * w) {
            int dw = (int)((long long)desc.Height * w / h);
            dest.left = ((int)desc.Width - dw) / 2;
            dest.right = dest.left + dw;
        } else {
            int dh = (int)((long long)desc.Width * h / w);
            dest.top = ((int)desc.Height - dh) / 2;
            dest.bottom = dest.top + dh;
        }
        IDirect3DDevice9_ColorFill(g_dev, back, NULL, D3DCOLOR_XRGB(0, 0, 0));
        hr = IDirect3DDevice9_StretchRect(g_dev, surface, NULL, back, &dest, D3DTEXF_LINEAR);
        if (FAILED(hr)) log_line("loading frame: StretchRect 0x%08lX", hr);
        IDirect3DSurface9_Release(back);
        if (!g_shown) {
            /* Present twice around showing: the first frame of a hidden window may be lost. */
            IDirect3DDevice9_Present(g_dev, NULL, NULL, NULL, NULL);
            show_window();
        }
        IDirect3DDevice9_Present(g_dev, NULL, NULL, NULL, NULL);
    }
    IDirect3DSurface9_Release(surface);
}

static void __stdcall lk_SetProgress(float f)
{
    EnterCriticalSection(&g_lock);
    buf_start(&g_out, RM_SET_PROGRESS);
    buf_f32(&g_out, f);
    link_send(&g_out);
    wait_answer(RM_PROGRESS_FRAME);
    int w = g_in.size >= 8 ? msg_i32(&g_in) : 0, h = g_in.size >= 8 ? msg_i32(&g_in) : 0;
    if (w > 0 && h > 0 && msg_ok(&g_in, w * h * 4) && g_dev) {
        g_frames++;
        draw_frame(w, h, g_in.data + g_in.pos);
    }
    LeaveCriticalSection(&g_lock);
    pump_window_messages();
}

static DWORD g_lastMusic;
static LONG g_musicCalls;

/* Called every frame (the archived source's m_Takt). */
static void __stdcall lk_PlayMusic(void)
{
    g_musicCalls++;
    DWORD now = GetTickCount();
    EnterCriticalSection(&g_lock);
    if (!g_shown) show_window();
    if (g_musicCalls == 1 || now - g_lastMusic >= 250) {
        g_lastMusic = now;
        buf_start(&g_out, RM_PLAY_MUSIC);
        link_send(&g_out);
    }
    drain();
    LeaveCriticalSection(&g_lock);
}

/* m_Begin: loading is over; the device is reset for the battle next. */
static void __stdcall lk_ReleaseTextures(void)
{
    /* Next, ApplyVideoParams picks exclusive fullscreen when the client area equals the
       display mode. The game itself is borderless fullscreen, so the switch only blanked the
       monitor for a second, and the battle's opening transition (built just before, from the
       window's exact size) played unseen. One pixel more makes it keep a window, which it
       then sizes back to the battle resolution: borderless over the whole monitor. */
    RECT client;
    if (GetClientRect(g_wnd, &client)) {
        HMONITOR monitor = MonitorFromWindow(g_wnd, MONITOR_DEFAULTTONEAREST);
        MONITORINFO info;
        ZeroMemory(&info, sizeof(info));
        info.cbSize = sizeof(info);
        if (GetMonitorInfoW(monitor, &info)
            && client.right == info.rcMonitor.right - info.rcMonitor.left
            && client.bottom == info.rcMonitor.bottom - info.rcMonitor.top) {
            SetWindowPos(g_wnd, NULL, 0, 0, client.right, client.bottom + 1,
                         SWP_NOMOVE | SWP_NOZORDER | SWP_NOACTIVATE | SWP_NOREDRAW | SWP_NOCOPYBITS);
            link_log("battle stays in a borderless window");
        }
    }
    EnterCriticalSection(&g_lock);
    buf_start(&g_out, RM_BEGIN);
    link_send(&g_out);
    if (!g_shown) show_window();
    LeaveCriticalSection(&g_lock);
    log_line("battle begins after %d loading frames, %ld texts", g_frames, g_textCount);
}

static float g_musicVolume = 1.0f;
static float __stdcall lk_GetMusicVolume(void) { return g_musicVolume; }
static void __stdcall lk_SetMusicVolume(float v)
{
    g_musicVolume = v;
    EnterCriticalSection(&g_lock);
    buf_start(&g_out, RM_SET_MUSIC_VOLUME);
    buf_f32(&g_out, v);
    link_send(&g_out);
    LeaveCriticalSection(&g_lock);
}

/* ---------- standalone stubs (experiment) ---------- */

static LONG g_soundCount, g_progressCount;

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
    (void)font;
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
static LONG g_stubMusicCalls;
static void __stdcall cb_PlayMusic(void) { if (InterlockedIncrement(&g_stubMusicCalls) == 1) log_line("PlayMusic (first frame)"); }
static void __stdcall cb_ReleaseTextures(void) { log_line("ReleaseTextures"); }
static float g_stubMusicVolume = 1.0f;
static float __stdcall cb_GetMusicVolume(void) { return g_stubMusicVolume; }
static void __stdcall cb_SetMusicVolume(float v) { g_stubMusicVolume = v; }

/* ---------- DLL ---------- */

static HMODULE g_dll;

static RobotInterface *load_engine(const wchar_t *dir)
{
    SetDllDirectoryW(dir);
    g_dll = LoadLibraryW(L"MatrixGame.dll");
    if (!g_dll) { log_line("LoadLibrary MatrixGame.dll failed (%lu)", GetLastError()); return NULL; }
    GetRobotInterfaceFn getInterface = (GetRobotInterfaceFn)(void *)GetProcAddress(g_dll, "GetRobotInterface");
    if (!getInterface) { log_line("GetRobotInterface export missing"); return NULL; }
    RobotInterface *ri = getInterface();
    log_line("Support() = %d (0 = hardware OK)", ri->Support());
    return ri;
}

static void log_result(int result, const char *status, const RobotBattleStatistics *s)
{
    log_line("result=%d (%s): time=%d ms, robots built %d / destroyed %d, turrets built %d / destroyed %d, buildings destroyed %d",
         result, status, s->TimeMs, s->RobotsBuilt, s->RobotsDestroyed, s->TurretsBuilt,
         s->TurretsDestroyed, s->BuildingsDestroyed);
}

/* ---------- test play (autotests) ---------- */

static volatile LONG g_battleDone;

/* A key as the engine reads it: 3g.cpp's lp2key takes the scan code from lParam. */
static void post_key(UINT vk)
{
    UINT scan = MapVirtualKeyW(vk, MAPVK_VK_TO_VSC);
    LPARAM down = 1 | ((LPARAM)scan << 16);
    PostMessageW(g_wnd, WM_KEYDOWN, vk, down);
    Sleep(60);
    PostMessageW(g_wnd, WM_KEYUP, vk, down | 0xC0000000);
}

static int test_sleep(DWORD ms)
{
    for (DWORD t = 0; t < ms && !g_battleDone; t += 50) Sleep(50);
    return !g_battleDone;
}

/* Keys of the archived engine source (MatrixFormGame.cpp, MatrixMap.cpp): ENTER presses the open
   dialog's OK (the briefing first); ESC opens the menu, S asks to surrender (result 4), E to leave
   to the main menu (1), ENTER confirms; ENTER then closes the statistics and the engine returns.
   ENTER repeats until it has. No key wins: the source's cheats (IAMLOOSER and others) are
   commented out, and the shipped DLL ignores them too. */
static DWORD WINAPI test_play_thread(void *unused)
{
    (void)unused;
    while (!*(volatile LONG *)&g_musicCalls && !g_battleDone) Sleep(50);  /* the battle's first frame */
    if (!test_sleep(4000)) return 0;
    log_line("test play: %ls", g_testPlay);
    if (wcscmp(g_testPlay, L"crash") == 0) {
        /* rh-crash: the host dies in the middle of the battle as a DLL fault would take it
           (an unhandled access violation: crash_filter logs it, the process ends). */
        if (g_log) fflush(g_log);
        *(volatile int *)0 = 0;
        return 0;
    }
    post_key(VK_RETURN);
    if (!test_sleep(1500)) return 0;
    if (wcscmp(g_testPlay, L"surrender") == 0 || wcscmp(g_testPlay, L"exit") == 0) {
        post_key(VK_ESCAPE);
        if (!test_sleep(1500)) return 0;
        post_key(g_testPlay[0] == L's' ? 'S' : 'E');
    } else {
        log_line("test play: unknown plan");
    }
    for (int i = 0; i < 60 && test_sleep(2000); i++) post_key(VK_RETURN);
    return 0;
}

/* ---------- link mode ---------- */

static const wchar_t *arg_value(int argc, wchar_t **argv, const wchar_t *name)
{
    size_t n = wcslen(name);
    for (int i = 1; i < argc; i++)
        if (wcsncmp(argv[i], name, n) == 0 && argv[i][n] == L'=') return argv[i] + n + 1;
    return NULL;
}

static int run_link(int argc, wchar_t **argv)
{
    const wchar_t *logPath = arg_value(argc, argv, L"--log");
    if (logPath) {
        /* the battle before this one keeps its log: a crashed battle is often played again */
        wchar_t previous[MAX_PATH];
        if (swprintf(previous, MAX_PATH, L"%ls.1", logPath) > 0)
            MoveFileExW(logPath, previous, MOVEFILE_REPLACE_EXISTING);
        g_log = _wfopen(logPath, L"w");
    }
    SetUnhandledExceptionFilter(crash_filter);
    InitializeCriticalSection(&g_lock);
    enable_dpi_awareness();

    int port = _wtoi(arg_value(argc, argv, L"--connect"));
    const wchar_t *tokenText = arg_value(argc, argv, L"--token");
    unsigned token = tokenText ? (unsigned)wcstoul(tokenText, NULL, 10) : 0;
    const wchar_t *parentText = arg_value(argc, argv, L"--parent");
    DWORD parentPid = parentText ? (DWORD)wcstoul(parentText, NULL, 10) : 0;
    g_testPlay = arg_value(argc, argv, L"--test-play");
    WSADATA wsa;
    if (WSAStartup(MAKEWORD(2, 2), &wsa) != 0) { log_line("WSAStartup failed"); return 10; }
    g_sock = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
    struct sockaddr_in addr = {0};
    addr.sin_family = AF_INET;
    addr.sin_port = htons((unsigned short)port);
    addr.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    if (g_sock == INVALID_SOCKET || connect(g_sock, (struct sockaddr *)&addr, sizeof addr) != 0) {
        log_line("cannot connect to the game on port %d (WSA %d)", port, WSAGetLastError());
        return 11;
    }
    int one = 1;
    setsockopt(g_sock, IPPROTO_TCP, TCP_NODELAY, (const char *)&one, sizeof one);
    buf_start(&g_out, RM_HELLO);
    buf_u32(&g_out, LINK_VERSION);
    buf_u32(&g_out, token);
    link_send(&g_out);

    link_read(&g_in, 1);
    if (g_in.kind != RM_START) { log_line("expected the start message, got %d", g_in.kind); return 12; }
    wchar_t *map = msg_text(&g_in), *lang = msg_text(&g_in), *start = msg_text(&g_in);
    wchar_t *win = msg_text(&g_in), *loss = msg_text(&g_in), *planet = msg_text(&g_in);
    HWND gameWnd = (HWND)(ULONG_PTR)msg_u32(&g_in);
    RobotDisplaySettings set = {0};
    set.ShowStencilShadows = (unsigned char)msg_i32(&g_in);
    set.ShowProjShadows = (unsigned char)msg_i32(&g_in);
    set.SelectEx = (unsigned char)msg_i32(&g_in);
    set.LandTexturesGloss = (unsigned char)msg_i32(&g_in);
    set.ObjTexturesGloss = (unsigned char)msg_i32(&g_in);
    set.SoftwareCursor = (unsigned char)msg_i32(&g_in);
    set.Sky = (unsigned char)msg_i32(&g_in);
    set.RobotShadow = (unsigned char)msg_i32(&g_in);
    set.ColorDepth = msg_i32(&g_in);
    set.ScreenWidth = msg_i32(&g_in);
    set.ScreenHeight = msg_i32(&g_in);
    set.RefreshRate = msg_i32(&g_in);
    set.Brightness = msg_f32(&g_in);
    set.Contrast = msg_f32(&g_in);
    set.FSAASamples = msg_i32(&g_in);
    set.Anisotropy = msg_i32(&g_in);
    set.MaxDistance = msg_f32(&g_in);
    set.VSync = (unsigned char)msg_i32(&g_in);
    g_musicVolume = msg_f32(&g_in);
    logw("map: ", map);
    logw("language: ", lang);

    /* The battle takes the game window's place: same position and size, no frame. */
    int x = CW_USEDEFAULT, y = CW_USEDEFAULT;
    int width = set.ScreenWidth > 0 ? set.ScreenWidth : 1280;
    int height = set.ScreenHeight > 0 ? set.ScreenHeight : 720;
    HICON icon = NULL;
    wchar_t title[256] = L"Space Rangers HD";
    if (gameWnd && IsWindow(gameWnd)) {
        RECT client;
        POINT origin = {0, 0};
        if (GetClientRect(gameWnd, &client) && client.right > 0 && client.bottom > 0 && ClientToScreen(gameWnd, &origin)) {
            x = origin.x;
            y = origin.y;
            width = client.right;
            height = client.bottom;
        }
        icon = (HICON)SendMessageW(gameWnd, WM_GETICON, ICON_BIG, 0);
        if (!icon) icon = (HICON)GetClassLongPtrW(gameWnd, GCLP_HICON);
        GetWindowTextW(gameWnd, title, 256);
    } else {
        log_line("no game window; using a default one");
    }
    set.ScreenWidth = width;
    set.ScreenHeight = height;
    /* A refresh rate of its own or 16-bit colour would make the DLL switch the display mode. */
    set.RefreshRate = 0;
    set.ColorDepth = 32;
    link_log("battle window %dx%d at %d,%d", width, height, x, y);

    InterlockedExchange(&g_allowShow, 0);
    if (g_testPlay) {
        /* Never in the user's way: no activation, no taskbar button; off screen when the game
           has no window of its own (hidden autotests). */
        g_exStyle = WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW;
        if (x == CW_USEDEFAULT) {
            x = GetSystemMetrics(SM_XVIRTUALSCREEN) - width - 64;
            y = GetSystemMetrics(SM_YVIRTUALSCREEN);
        }
    }
    DWORD style = x == CW_USEDEFAULT ? WS_OVERLAPPEDWINDOW : WS_POPUP;
    if (!create_window(x, y, width, height, style, icon, title)) return 13;
    if (!create_device(width, height)) return 14;
    set.Direct3D = g_d3d;
    set.Device = g_dev;

    RobotInterface *ri = load_engine(L".");
    if (!ri) return 15;
    static RobotCallbacks cb = {
        lk_PlaySound, lk_CreateSound, lk_FreeSound, lk_StartSound, lk_IsSoundPlaying,
        lk_SetSoundVolume, lk_SetSoundPan, lk_GetSoundVolume, lk_GetSoundPan,
        lk_RenderText, lk_FreeText, lk_SetProgress, lk_PlayMusic, lk_ReleaseTextures,
        lk_GetMusicVolume, lk_SetMusicVolume};
    ri->Initialize(&cb);

    RobotBattleStatistics stats = {0};
    DWORD t0 = GetTickCount();
    link_log("battle starts: %dx%d", width, height);
    HANDLE tester = NULL;
    if (g_testPlay) {
        link_log("test play: %ls", g_testPlay);
        tester = CreateThread(NULL, 0, test_play_thread, NULL, 0, NULL);
    }
    int result = ri->Run(GetModuleHandleW(NULL), g_wnd, map[0] ? map : NULL, &set, lang, start, win, loss, planet, &stats);
    InterlockedExchange(&g_battleDone, 1);
    if (tester) { WaitForSingleObject(tester, 5000); CloseHandle(tester); }
    const char *status = "ok";
    int plain = result;
    if (plain >= 100) { status = "dll_error"; plain -= 100; }
    log_result(plain, status, &stats);
    link_log("battle ended with %d after %lu s, %ld frames, %ld texts", result, (GetTickCount() - t0) / 1000, g_musicCalls, g_textCount);

    /* The host is the foreground process: it lets the game take the foreground back. */
    if (parentPid) AllowSetForegroundWindow(parentPid);

    EnterCriticalSection(&g_lock);
    buf_start(&g_out, RM_RESULT);
    buf_i32(&g_out, result);
    buf_i32(&g_out, stats.TimeMs);
    buf_i32(&g_out, stats.RobotsBuilt);
    buf_i32(&g_out, stats.RobotsDestroyed);
    buf_i32(&g_out, stats.TurretsBuilt);
    buf_i32(&g_out, stats.TurretsDestroyed);
    buf_i32(&g_out, stats.BuildingsDestroyed);
    link_send(&g_out);
    LeaveCriticalSection(&g_lock);

    /* The end, with no desktop between the two windows: the game asks the host to leave
       its fullscreen (rmClose); the host does while its window still covers the screen
       (rmReleased); the game, whose device works again, draws its screen and shows its window
       under ours without the focus (rmReady); the host hands it the focus and goes. Showing
       the game's window with the focus while the fullscreen device held the screen left the
       game minimized; drawing then failed (the game's device is lost meanwhile). */
    wait_for_game(&g_closeReceived, 10000);
    ri->Finalize();
    release_device();
    EnterCriticalSection(&g_lock);
    buf_start(&g_out, RM_RELEASED);
    link_send(&g_out);
    LeaveCriticalSection(&g_lock);
    wait_for_game(&g_readyReceived, 10000);
    if (gameWnd && IsWindow(gameWnd) && !g_testPlay) SetForegroundWindow(gameWnd);
    DestroyWindow(g_wnd);
    FreeLibrary(g_dll);
    closesocket(g_sock);
    log_line("clean exit");
    if (g_log) fclose(g_log);
    return plain;
}

/* ---------- standalone mode (experiment) ---------- */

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

static int run_standalone(int argc, wchar_t **argv)
{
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
    RobotInterface *ri = load_engine(gameDir);
    if (!ri) { write_result(-1, "load_failed", &stats); return 4; }

    static RobotCallbacks cb = {
        cb_PlaySound, cb_CreateSound, cb_FreeSound, cb_StartSound, cb_IsSoundPlaying,
        cb_SetSoundVolume, cb_SetSoundPan, cb_GetSoundVolume, cb_GetSoundPan,
        cb_RenderText, cb_FreeText, cb_SetProgress, cb_PlayMusic, cb_ReleaseTextures,
        cb_GetMusicVolume, cb_SetMusicVolume};
    g_font = CreateFontW(-16, 0, 0, 0, FW_NORMAL, 0, 0, 0, DEFAULT_CHARSET, OUT_DEFAULT_PRECIS,
                         CLIP_DEFAULT_PRECIS, ANTIALIASED_QUALITY, DEFAULT_PITCH, L"Tahoma");
    ri->Initialize(&cb);
    log_line("Initialize done");

    if (!create_window(CW_USEDEFAULT, CW_USEDEFAULT, width, height, WS_OVERLAPPEDWINDOW | WS_VISIBLE, NULL, L"Robot battle host"))
        return 6;
    ShowWindow(g_wnd, SW_SHOW);
    UpdateWindow(g_wnd);
    if (!create_device(width, height)) return 7;

    RobotDisplaySettings set = {0};
    set.Direct3D = g_d3d;
    set.Device = g_dev;
    set.ShowStencilShadows = 1;
    set.ShowProjShadows = 1;
    set.LandTexturesGloss = 1;
    set.ObjTexturesGloss = 1;
    set.Sky = 2;
    set.RobotShadow = 1;
    set.ColorDepth = 32;
    set.ScreenWidth = width;
    set.ScreenHeight = height;
    set.Brightness = 0.5f;
    set.Contrast = 0.5f;
    set.MaxDistance = 1.0f;
    set.VSync = 1;

    /* Same shape as FRun: race (1..), difficulty tier (1..4), government difficulty, text. */
    const wchar_t *start = L"621Тестовий бій поза грою: знищіть базу противника.";
    const wchar_t *win = L"Перемога! Хост боїв працює.";
    const wchar_t *loss = L"Поразка. Хост боїв працює.";

    log_line("Run: starting battle");
    DWORD t0 = GetTickCount();
    int result = ri->Run(GetModuleHandleW(NULL), g_wnd, map, &set, lang, start, win, loss, L"Тестова планета", &stats);
    log_line("Run returned %d after %lu s (%ld frames)", result, (GetTickCount() - t0) / 1000, g_stubMusicCalls);

    const char *status = "ok";
    if (result >= 100) { status = "dll_error"; result -= 100; }
    log_result(result, status, &stats);
    write_result(result, status, &stats);

    ri->Finalize();
    release_device();
    DestroyWindow(g_wnd);
    FreeLibrary(g_dll);
    log_line("clean exit");
    if (g_log) fclose(g_log);
    return result;
}

int wmain(int argc, wchar_t **argv)
{
    GetModuleFileNameW(NULL, g_exeDir, MAX_PATH);
    wchar_t *slash = wcsrchr(g_exeDir, L'\\');
    if (slash) *slash = 0;
    if (arg_value(argc, argv, L"--connect")) return run_link(argc, argv);
    return run_standalone(argc, argv);
}
