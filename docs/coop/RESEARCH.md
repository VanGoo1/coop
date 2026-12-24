# Co-op research notes

Verified facts gathered while planning the LAN co-op fork, so they do not have to be
rediscovered. Each item says how it was established. The plan, phases and checklist
live on [the local plan](PLAN.md); decisions and
their reasons are in [DECISIONS.md](DECISIONS.md).

Last updated: 2026-12-10 (server autopilot).

## 1. Workspace

| Path | What |
|---|---|
| `E:\SRHD_Coop\coop` | This repository: fork `VanGoo1/coop` of `pakompom/SpaceRangersHD_FPC` (remote `upstream`), branch `coop`. Forked at upstream `1d1835a`. |
| `E:\SRHD_Coop\game` | Test copy of the game, version 2.1.2500 (GOG release of 2025-10-13, `Rangers.exe` SHA-256 `83300344af80…`). All test runs use it. |
| `E:\SRHD_Coop\runs` | Output of `tools/coop/*.ps1`, one folder per run. Not in git. |
| `E:\SRHD_Coop\reference\SpaceRangersHD_decomp` | Byte-exact Delphi decompilation (`pakompom/SpaceRangersHD_decomp`). Read-only reference for original behaviour. |
| `E:\SRHD_Coop\reference\MatrixGame` | Archived MatrixGame source (`twoweeks/MatrixGame`, GPL-2.0). Reference for the battle DLL. |
| `E:\GOG Games\Space Rangers HD A War Apart` | The user's own install. Never modify. |

## 2. Building

### FPC port (this repository)

Native Windows, no WSL. Setup only configures the current PowerShell session, so run it in
the same call as the build:

```powershell
Set-ExecutionPolicy -Scope Process Bypass -Force; . ./tools/setup-windows.ps1; python tools/build.py
```

- First build ~8 min (FPC compiler fork 3 min, game 1.5 min); later builds are incremental.
- Output: `.local\win64-x86_64\debug\bin\Rangers.exe` (add `--release` for the release build,
  `--target=win32` for 32-bit). Keep the exe and its DLLs together.
- The checkout path must not contain spaces (FPC bootstrap Makefiles).
- **Known problem:** the embedded Python fails TLS verification for `downloads.xiph.org`
  (`CERTIFICATE_VERIFY_FAILED`). Download `libogg-1.3.5.tar.xz` and `libvorbis-1.3.7.tar.xz`
  into `.local\downloads` with `Invoke-WebRequest`; `build.py` checks their SHA-256 against
  `DEPENDENCY_SOURCES` in `tools/build_support.py`.
- `.local\` is git-ignored and holds absolute paths; after moving the checkout, rebuild.

### robot_host

`robot_host/build.ps1` compiles `robot_host.c` with the port's `i686-w64-mingw32-clang`
(from `.local\windows-tools`, so the port must have been set up once). Output
`.local\robot_host\robot_host.exe`. It must be 32-bit because `MatrixGame.dll` is.

### Decompilation (reference only)

Its Rust toolchain (`./decomp setup|check|verify|build`) uses Unix sockets and Wine, so it
runs only on Linux/macOS. On this machine: WSL2 distro `Ubuntu-24.04`, user root, clone in
`~/SpaceRangersHD_decomp`, run with `xvfb-run -a ./decomp ...`. `verify` on `main` reproduces
the 2026-10-06 prerelease exe (SHA-256 `e43a4b15…`) in ~17 s; `build` accepts modified code.
From PowerShell, pass multi-line commands as a script file under `/mnt/c/...` (inline
quoting through `wsl.exe -- bash -lc` breaks). Branch `build-2025-10-13` matches the GOG exe.

## 3. Running and logs

- `tools/coop/run-game.ps1` starts the port with `--game-dir=E:\SRHD_Coop\game`, screenshots,
  closes it and copies the log into `runs\`. `-Interactive` lets you play.
- `tools/coop/run-battle.ps1` runs one battle in `robot_host.exe` (see section 5).
- `--load=<save file>` (fork, `Rangers.dpr`) opens that save instead of the main menu:
  it sets `PendingLoadFileName` and `PostLoadScreenId := screenGameLoad`, the same path
  the game uses after reloading mods for a save. A relative path is resolved at startup.
  Only the first startup attempt uses it; a missing file logs a warning and opens the
  menu. `run-game.ps1 -Load <file>` passes it. Verified 2026-11-21: a probe save opens
  at the Ranger Center about 3 s after start (`Screen=TfGameLoad`, then the saved screen).
- Both games write to `Documents\SpaceRangersHD\` (`GetGameUserDirectory`): saves, cache,
  logs. The port's log is `rangers-fpc.log`; `SR_LOG_LEVEL=debug|info|warning|error`.
  The original's log is `########.log`. `SR_USER_DIR` works only on Android;
  `OverrideGameUserDirectory` in the decompilation is dead code. Test scripts delete that
  folder afterwards if it did not exist before (it did not on this machine).
- Data version matters: the 2.1.2500 exe on 2.1.2448 data logs
  `Build version mismatch with Lang.dat/Main.dat/CacheData.dat` and exits. Use the data in
  `E:\SRHD_Coop\game`.
- Verified 2026-11-21: the port reaches the main menu on this data in 64-bit debug,
  fullscreen 2560x1440, SDL renderer `direct3d`, log ends with
  `warning records=0; error records=0`, exits with code 0 on WM_CLOSE. The port defaults to
  `language=english`.

- The Windows instance lock is an exclusive `instance.lock` file inside the profile
  (`platform/GameSystem.pas`). The fork's `--user-dir=<absolute path>` selects that
  directory before locking or opening the log. Separate profiles isolate both processes'
  saves, settings and logs.
- Two copies on one PC (2026-11-21, checklist `p0-window`): `tools/coop/run-two.ps1`
  gives each copy its own profile in the run folder (`--user-dir`) with its own
  `CFG.TXT` (`Window=True`, `VideoMode=1024,768`, `OverrideWindowPosition=x,y`; copy B
  muted). The port reads `CFG.TXT` from the profile and copies the game's one there only
  when it is missing. Verified: both reach the main menu, and with `-Load` both open the
  same save, side by side without overlap, both exit with code 0, no warnings, and
  `Documents\SpaceRangersHD` is not created. A window that loses focus keeps running in
  windowed mode: `HandleApplicationDeactivated` (`Rangers.dpr`) leaves `RuntimeActive`
  set when `WindowedModeRequested`. `OverrideWindowPosition` places the client area, so
  `GetWindowRect` reports the frame about 8 px left and 31 px higher.
- Debugger (2026-11-21, checklist `p0-debugger`): the debug build is `-O2 -gl` with
  DWARF sections in `Rangers.exe`; the LLDB in llvm-mingw reads them.
  `tools/coop/debug-game.ps1` starts the game under LLDB with its own profile in the run
  folder (`-Load`, `-Break`, `-Attach`, `-Commands` for batch mode). Verified: line and
  function breakpoints, backtraces across threads, locals, `target variable
  *CURRENTPLAYER` with all fields, the game reaching the main menu under LLDB without
  exception stops, attach and detach to a running game (it keeps running, exits with 0).
  - Names in the debug info are upper case (`LOADGAMEFROMFILE`, `GETPLAYER`); calls
    inlined at `-O2` are still found. LLDB has no Pascal plugin, so expressions use C
    syntax and `this` is not reachable by name; use `frame variable` / `target variable`.
  - DWARF types WideString/UnicodeString as `WIDECHAR *` and AnsiString as
    `ANSICHAR *`; `tools/coop/lldb/pascal.py` adds summaries that show the text.
  - At `-O2` many locals are `<variable not available>`, best at a line after the
    variable is set. An unoptimized build was not needed so far.
  - LLDB setting pitfalls: `settings set -- target.run-args ...` needs the `--`, or
    LLDB parses `--game-dir` as its own option; there is no working-directory setting,
    so the script starts LLDB in `bin`. PowerShell 5.1 does not escape quotes inside
    native arguments, so the script passes commands through a file (`-s`).
  - Not tried: the 32-bit `robot_host.exe` under this 64-bit LLDB.
- Do not pipe a test script into `Select-Object -First N`: it stops the script after N
  lines, so its cleanup never runs (this once left `Documents\SpaceRangersHD` behind).
- `SaveGameToFile` serializes the galaxy on the caller, then queues compression and
  disk I/O on `SaveWriter`. The worker closes the temporary file and renames it to the
  destination. Measure until the worker is idle and the destination exists. Measuring
  only the return of `SaveGameToFile` misses part of the cost (`source/game/aSaveLoad.pas`).

### Save spectator experiment (2026-11-21, checklist `r-spectator`)

Two concurrent Win64 debug processes used the 2.1.2500 GOG test data, separate profiles
and a common snapshot directory on the same drive. Both ran with SDL dummy video/audio
and a software renderer. The host generated a new campaign and ran the game's player-star
and galaxy calculations for each day. It published a complete save at the end of the day.
The persistent viewer polled for the next file, called `LoadGameFromFile`, read back its
own state, and acknowledged it before the host advanced.

All **15 snapshots matched** across three independent campaigns (turns 302–306 each).
Compared turn, seed, player ID, credits, current star ID, star/planet/ranger counts,
and the sum of all planets' money. That last value changed on every day of every run.
All six processes exited with code 0 and zero warning/error records.

| Measurement (15 samples) | Minimum | Median | Maximum |
|---|---:|---:|---:|
| Snapshot (bytes on disk) | 493,118 | 509,490 | 511,649 |
| Host save through writer completion (ms) | 31 | 31 | 32 |
| Viewer load into game state (ms) | 62 | 93 | 94 |

These local loads are below the plan's 1–2 s threshold for prototyping with full
snapshots. Timings use `GetTickCount64` (coarse Windows ticks). The spectator
reads from a warm local filesystem. The test omits UI previews, screen transitions,
network transfer and long campaigns with accumulated film history.

To reproduce on Windows after building the debug port, run
`python tools/coop/run-save-probe.py` from the fork. Each run leaves both game logs,
five saves, acknowledgements and `results.csv` under the workspace's `runs/`.
Measured run directories:

- `20261121-145105-save-probe-2b07yz3w` (seed 14346670)
- `20261121-145133-save-probe-4cd6caqo` (seed 1110600663)
- `20261121-145142-save-probe-t2hvrgzg` (seed 1678451424)

### Autotest driver (2026-11-22)

`--coop-autotest=<script>` (`source/game/CoopAutotest.pas`) plays a text script against the
real UI. `tools/coop/autotest.ps1 -Script <file> [-GameArgs ...] [-Load ...] [-Visible]`
runs it with its own profile in the run folder, by default with SDL's dummy video and audio
drivers and the software renderer: no window appears and the user's mouse and keyboard are
never read. Screenshots go to `<run>\shots`; exit code 0 passed, 3 failed (with a
`failure` shot), 4 the game closed early, 5 timeout. The command list is the unit's header.
Scripts are in `tools/coop/autotest/` (UTF-8).

- Input. With the driver on, `GameWindow` drops real keyboard, mouse, touch and
  focus/enter/leave window events, reports the window as focused and the pointer as the
  driver's, and returns the driver's keys and buttons from `GameKeyState`/`GameMouseState`.
  The driver posts `WM_*` messages with `PostGameMessage`, so they take the normal path
  (`GR_WinMessage` → `MainWindowProc` → the screens). It runs from a hook at the top of
  `GR_WinMessage` (`GameAutotestTick`), which every UI loop pumps, including modal dialogs.
- Without a focus event the game never gets `WM_ACTIVATEAPP(1)`, `RuntimeActive` stays
  False and the loading screen stops at 0%. `EnableGameAutotestInput` queues the
  activation itself.
- Screenshots work headless: `CaptureScreenshotTo` takes the software renderer's
  `ScreenRenderBuffer`.
- Controls are found by `ControlName` in the top loop's tree, shown (every ancestor
  `Active`) and, for `TGraphButtonGI`, not `Disabled`. Named clicks wait for that, which
  covers the intro's arrow, disabled while the galaxy is generated.
- The bottom panel `PanelMain` (`PM_*`) is moved into the topmost loop, so it is also in a
  modal dialog's tree, but a click on it only closes the dialog. The driver ignores it while
  a dialog is open.
- Dialogue answers are rows under `TalkPA` whose `UserValue` is a `TfTalkA`; an answer with
  neither callback is shown grey and does nothing. Rows below the panel must be scrolled in
  (`VerticalScrollBar.SetPosition`) before a click reaches them.
- Names learned: main menu `New`; new game `Ok`; intro arrow `Ok`; station `PR_Goods`,
  `PR_Shop`, `PR_Hangar`, `PR_Gov`, `PR_Info`; planet `PP_*`; hangar `ButTakeOff`; market
  rows `Tov0..7` (the station) and `Tov10..17` (the hold), buy box `Ok`/`Max`; journal
  `TextRecord`, `AddRecord`, `ButNews`, `ButJournal`, `ButFormClose`; main panel
  `PM_EndTurn`, `PM_Money`, `PM_FreeSpace`. `PM_Quest` and key R open the ranger rating
  (`ButClose`), F1 the journal (`TfJournal`: the player's notes `JournalRecords` and news
  `NewsEntries`, not quests). The journal reopens on the tab used last, for every human.
- Hot-seat facts seen by the driver: taking off ends the turn like the end-turn button; the
  human who ends the round's last turn sees the day computed and starts the next round
  (rounds go 1-2, 2-1, 1-2, ...); after a hand-over the new human lands on the screen of
  its own location (`CoopHotSeat.PlayerScreen`).
- An AI ranger may have 0 experience and the "Магнат" character, like the player; such a
  row in the rating is not a leftover human (checked in single player).
- `separate.txt` is the p1-separate check: two humans, purchases at the ranger center,
  experience for one, the rating, journal notes, the panel values after each hand-over.

### Test profiles and CPU pinning (2026-11-24)

- `MultiThread=False` in `CFG.TXT` (the game's "multithreading" option, also the value in
  `game\CFG.TXT`) makes `ApplyProcessAffinity` (`GR_Main.pas`) pin the whole process to
  CPU 0, as the original does. The option changes nothing else. Two copies on one PC then
  share one logical CPU: together they never went above one core, and a new galaxy took
  20-113 s in `run-net.ps1` runs against 6-10 s alone. A second copy idling in the main
  menu was enough (33-40 s); `--coop-host` alone was not (8-11 s).
- A profile without `CurrentVersion` is a first run for the game (`GR_Main.pas`, user
  configuration update): it writes `HardwareRender=True` and `MultiThread=False` over what
  is there. `game\CFG.TXT` has no `CurrentVersion`.
- So the launchers (`run-net.ps1`, `run-two.ps1`, `autotest.ps1`, `ui-steps.ps1`,
  `run-save-probe.py`) write `MultiThread=True` and `CurrentVersion=2.1.2500` into their
  profiles; `HardwareRender` is True in `game\CFG.TXT` already, so the profile is the same
  otherwise. Effect: a new galaxy in 5-8 s in every network run, the main menu 2 s after the
  start instead of 6-23 s, the 11 network tests in 639 s instead of 1273 s (13 with the
  64-bit `net-tranc`/`net-planet`: 789 s); all passed (runs `20261124-120555-net` ...
  `20261124-121733-net`), as did `separate.txt` and a 2-player save probe.

### LAN lobby (2026-11-25, checklist `p3-lobby`)

(Outdated: see "Package and logs for the live test" for the package of today.) The Windows x64 manual-test archive in the workspace is
`artifacts/SRHD-Coop-Win64-LAN-2026-11-26.zip`. Extract it into a writable
folder on each PC. `PlayCoop.exe` takes the data directory from the original
`Rangers.exe` selected in a Windows file dialog and remembers it in `game-path.txt`.
It starts the packaged engine with a separate `Profile` and Russian game text.
The extracted launcher reached the main menu with a saved path. In loopback run
`20261126-110121-net` two copies of the extracted engine completed the lobby and
first-turn scenario. The package contains the Win64 test build and its runtime
DLLs. Each PC supplies its own game data, version 2.1.2500.

In a manual LAN playtest reported on 2026-11-26, the guest joined from a second
PC, entered the campaign, took off and saw the commanded movement after loading
the host's update. The host's take-off looked frozen with the music faded until
the guest acted. The guest returned to a dialogue after pressing take-off and
saw the new position without the flight animation. Quitting on the host left
the guest on the star map unable to advance. These are player observations.
The order and snapshot sequence for the repeated take-off was not captured.

The main menu's entries are GI pictures of 316x45 with their words drawn in
(`Bm.FormMain2.2But<New|Load|Settings|Records|About|Exit><N|A|D>`, `Bm.FormMain3.2ButAch*`: at rest,
under the mouse, pressed); the game has no font like them. The plate is half transparent, a letter
and its outline opaque. `CoopMenuArt.pas` puts "СЕТЕВАЯ ИГРА" / "LAN GAME" together from their
letters when the menu opens, and falls back to plain text if the pictures are not the known ones.
A decoded GI is BGRA. The entries go down by half a step (25) for it. Test: `autotest/menu-entry.txt`.

**The LAN game window (p11-lobby).** `fCoopLobby` stands in the save list's frame, `Bm.FormSave2.2Bg`
(973x655): the large screen is x 33-595, y 47-514, the bottom one y 528-615, the two right ones are
holes in the picture (619,47 and 619,273, 300x225 each) with the noise `2Anim` behind them, the button
sockets are at 638,507 / 638,557 / 638,589. `CoopMenuArt.MakeLobbyFrame` paints out the scroll strip
(x 572-594), the drawn word AUTOSAVE and the middle socket in a decoded copy. The darkened menu behind
is `CaptureScreenBackground(True, 0)` before the window opens. A `TGraphButtonGI` that must open pressed
needs kind `gbkFix`: a `gbkNormal` one loses `Down` in `OnActivate`.
A guest that asks for no place sends 255 (`CoopAnyPlace`), the server gives the first free one
(protocol 49). `autotest.ps1` tests `lobby-window.txt` and `room-window.txt` take the shots (both use
port 47100: not at the same time). `dumpart <path>` writes the game's pictures as PNG.

**The room window on wide screens (p11-room).** `TfCoopRoom.LayOutWide`, from 1524 pixels of width:
columns 458, 474 and 474 wide, a gap of 14-72 between them, 8-48 between the panels of a column, the chat
200-260 high, all in the middle of what the footer (103) leaves. The `2Simple` window has a dotted
line at y 58: what stands under its title begins at 68 or lower.

The main menu's LAN game entry opens `fCoopLobby`. A host opens 2–4 places on port 47100.
A guest enters the host's IPv4 address or Windows computer name, chooses a numbered place,
name, race and career, and joins. Once every place is filled, the host can open the original
new-game screen and set the difficulty. The first snapshot takes each guest from the lobby
directly to that ranger's screen.

Protocol 15 adds the requested place to Hello. Place zero keeps automatic assignment for
command-line sessions. Menu guests also send the ranger selection and receive a roster.
The host copies the selections into the generation thread, applies each guest's career
preset and equips that ranger at a ranger centre. The two optional starting skills
and stored items still come from the host's new-game settings.

Seed `1720360093` exposed a lost guest in run `20261125-223459-net`. The Feyan
pirate died on day 4 of the galaxy's 300-day history, before the first playable turn.
Generation now reserves the guests' places in the initial ranger population and creates
their ships after the simulation. It chooses a coalition home of the selected race
when available. If the home system is under hostile control, the guest embarks in
the host's system. The two-player lobby test uses this seed. In run
`20261126-104655-net` both players arrived on day 301 with the selected race and career
and acknowledged the day 302 snapshot with fingerprint `843F9E78`.

Run `tools/coop/run-net.ps1 -Lobby -HostScript tools/coop/autotest/net-lobby-host.txt -ClientScript tools/coop/autotest/net-lobby-client.txt`.
The runner starts both processes without network arguments. The scripts use the visible
menu controls. Use `-Lobby -Interactive` to play both windows manually.

- In run `20261125-223231-net` the host reopened a cancelled room. A guest tried slot 3
  in that two-seat room, received a refusal, joined as a named Feyan pirate in slot 2,
  and played a day. Both snapshots matched the host.
- In English Win64 run `20261125-223323-net`, three guests joined in reverse seat order
  (4, 3, 2). Each checked their own place, race and career in the generated game. All
  three supplied orders and acknowledged day 302 with the same fingerprint, `3F961FF5`.
- After deferring guest creation, run `20261126-105332-net` repeated the four-seat
  scenario with a Win64 host and three Win32 guests. All three acknowledged day 302
  with fingerprint `C6951A95`.
- The command-line goods scenario also passed under protocol 15 (`20261125-223246-net`):
  a refused purchase was shown in the shop and the next snapshot restored the hold.
  All runs used separate processes and profiles on one PC via loopback.

### LAN take-off and turn readiness (2026-11-26, phase 4)

First departure from different lobby starting systems: in run `20261126-174239-net`
the host logged the guest take-off order on day 301 but computed zero other detailed
stars. The guest was still docked on day 302. Guests had been created after the final
galaxy half of warm-up, which had already processed their stars. Creating them between
the final warm-up player-star half and the first playable galaxy half lets the normal
galaxy scheduler reserve their systems. Run `20261126-175447-net` used the extracted
Win64 build and `net-first-flight-host.txt` / `net-first-flight-client.txt` in the
lobby. Both processes saw both ships in space on day 302 after one click each.

Windows hostname join regression: run `20261126-171519-net` entered the host's computer
name into the guest lobby of the original v16 ZIP. Every lookup failed with Winsock
10093. Numeric IPv4 bypassed lookup and initialized Winsock in NewSocket. ResolveHost
now initializes Winsock before getaddrinfo. With the same lobby input in two processes
on one PC, the extracted fixed Win64 build joined on attempt 1 (`20261126-171624-net`).
The corrected archive is `runs/hostname-20261126-171446/SRHD-Coop-Win64-LAN-v16-hostname.zip`.

Protocol 16 carries the day and a bit per outstanding seat in `TurnStatus`. The host
uses the same eligible guests for this display and for the day barrier. A guest's first
Orders frame commits its order. The end-turn dialog pumps the network until the host
sends the next snapshot. Previously the guest reopened `PlayerScreen(GetPlayer)` while
its local ship was still docked, which took it back to the station dialogue.
The new snapshot goes directly to the existing loader. Its fingerprint is checked
before selecting the guest's ranger and opening that ranger's location.

- Lobby run `20261126-114735-net`: one click on each hangar's take-off button, guest
  first. Both processes showed both ships in space on day 302. The host submitted first
  on the following day and saw the guest's name. On day 303 the host exited while the
  guest was waiting. The guest received the connection-loss warning. Reproduce with
  `tools/coop/run-net.ps1 -Lobby -HostScript tools/coop/autotest/net-takeoff-host.txt -ClientScript tools/coop/autotest/net-takeoff-client.txt`.
- English run `20261126-114804-net` reversed the take-off order. The host waited for
  seat 2, both ships were in space on day 302, and the host exited with the guest idle
  on the map. A persistent status line remained after the guest dismissed the warning.
  Both runs used Win64 processes on one PC. The protocol change requires updating both PCs.
- Four-seat run `20261126-155049-net`: the Win64 host waited for the three Win32 guests.
  All three acknowledged day 302 with fingerprint `1CF812B4`.
  The updated Win64 manual-test ZIP is
  `runs/portable-turns-20261126-155206/SRHD-Coop-Win64-LAN-v16.zip` in the workspace.
  Two extracted copies passed the English take-off and disconnect scenario in
  `20261126-155310-net`.

### Saving and continuing a LAN game (2026-12-09, checklist `p7-save`)

DECISIONS.md, 2026-12-09 "Saving and continuing a LAN game". Protocol 34.

- A host's save is an ordinary save: every human, the co-op block (time debts, script owners,
  queued script minigames, ended humans) are in it already. Nothing session-only needed saving:
  parked minigames and claims are re-announced by a client on its next Welcome (`SendPark`).
- `fCoopLobby`: the host's "New game / Load game" button (`LobbyGame`). Load game sets
  `CoopContinuePending` and closes the lobby with code 4; `TfMainForm.CoopClicked` then opens the
  save list (`LoadGameClicked`). Back to the main menu, `LeaveCoopRoom` clears the flag.
- `CoopAfterGameLoaded` (`fGameLoad`, on the UI thread once the save is loaded, before the first
  screen): with 2+ humans it makes humans[0] the active player (as a client's `SelectOwnRanger`),
  fills `RoomChoices` with the humans' names and `RoomEnded` with `CoopEnded`, sets `MenuRoom`,
  `ContinueRoom`, `RoomLocked` and starts the host session; with one human it shows
  `Coop.SaveOneRanger` and stays a single game.
- `HostHello` in a save's room: the slot of the save's human whose name equals the guest's
  (`WideSameText`), else the slot asked; a slot taken or of an ended human is refused
  (`RejectSlot`). The guest's name, race and career are not stored.
- `LobbyRoster` now: u8 players, u8 1 for a save's room (then str the host's human), per guest slot
  str name and u8 taken. A guest that leaves keeps its name in a save's room.
- The host's wait: `Tick` opens `WaitForGuests` (a message box with Cancel, like `WaitForOrders`)
  when `GuestWait` and `OrdersAtRest`; the roster updates in place; Cancel or a full room ends it.
  Snapshots go once the dialog is closed (`HostTick` needs `OrdersAtRest`).
- `CoopLoadBlocked`: the game menu's Load, F3, quick load and the game end screen's Load refuse in
  any network game with `Coop.NoLoad`.
- Autotest: `save <name>`, `loadsave <name>`, screen `savemanager`. `net-continue-*.txt` (run
  `20261209-184937-net`): new campaign, day 302 saved (`coop1`), Load refused in the game menu,
  the host exits and continues from the lobby, the guest comes back from the main menu asking for
  slot 3 and gets its ranger (slot 2) by its name; day, both humans' money as saved, day 303
  computed, every fingerprint matched. `net-lobby-*.txt` still passes.
- Not done: a guest hosting a save keeps no ranger of its own (the host is always humans[0]); the
  host cannot load another save without leaving the session.

### The daily state check (2026-12-09, checklist `p7-hash`)

DECISIONS.md, 2026-12-09 "A desync names its objects". Protocol 36.

- The daily check was already there: every snapshot (one per day, and again after a refused
  command or a reconnect) carries the host's `StateFingerprint`, the client computes its own after
  loading, both log the pair. It never fired in the soak runs; a mismatch said only two numbers,
  and finding the objects took `SR_COOP_NET_DUMP` on both copies.
- Now `StateFingerprintTable` cuts the same bytes by object: the day, each star (its slice of the
  fingerprint buffer, planets, ships, items and missiles in it), each planet and each ship of the
  star serialized on its own, and the humans' block. The snapshot carries the table after the
  fingerprint (13 bytes an entry; 1304-1307 entries, about 17 KB, on days 301-303 of a new game).
  Making a snapshot took 62-78 ms with it against 31-63 ms before (one PC, the same days).
- On a mismatch the client makes its own table, compares by kind and id, logs up to 40 differing
  objects by name ("star 3 Солнце", "planet 1 Арнарик Гаудад (Тарон)", "ship 3 TPlayer Пирр
  (Солнце)", or "only on the host/client") with CRC and size, and sends them in its ack; the host
  logs the same list as "Peer N, snapshot S of day D differs in ...". A changed planet shows as the
  planet and its star; a star alone means its own fields, asteroids, items in space or missiles.
  Byte-level comparison still needs `SR_COOP_NET_DUMP`.
- Test aid `--coop-test-desync=<day>` (client): after loading that day's snapshot it changes one
  planet of the first star (`WaterExplored`) and the host's first human's money before the
  fingerprint. `net-hash`: day 302 mismatched with exactly 4 objects named on both sides (planet,
  its star, the human's ship, its star), day 303 matched again (`20261209-212651-net`).
  The same with a Win32 client of a Win64 host: 4 of 1365 objects named, day 303 matched
  (`20261209-213413-net`). Regression: `net-host`/`net-client` with a Win32 client, `net-reconnect`,
  `net-goods` pass.
  Autotest value `net:diffs`: objects found (client), objects reported by clients (host).

### Deltas and a day applied with no load screen (2026-12-09, checklist `p7-delta`)

DECISIONS.md, 2026-12-09 "Snapshots stay whole; a day can load in place". The measurements are
in the code behind test switches: a host started with `--coop-measure-delta` logs `[delta]` lines for
every new day (the soak below ran with the measurement always on), and a client
started with `--coop-inplace-day` applies days without `fGameLoad`.

- What a day changes (host, `MeasureDayDelta` and `MeasureFieldDelta` in `CoopSession`, run
  `20261209-223517-net`, days 302-310 of a new game, 2 humans): by the state table's CRCs
  **every planet (333 of 333) and nearly every ship (905-910 of 908-913) changes each day**;
  so does every star. Objects that changed, sent whole, compress to 436 KB against a 489 KB
  snapshot (a delta by object saves 11 %). The galaxy's own part outside the table (scripts,
  item lists, news, counters) is about 72 KB raw, the stars' own parts about 73 KB raw.
- By fields (run `20261209-224127-net`, days 302-309): each planet and ship XORed with its bytes
  of the day before. **About 24 KB of 1.9 MB raw differ** (1.3 %). The XOR stream, with the
  objects whose size changed carried whole (23-46 a day), compresses to 62-76 KB, against a
  465-470 KB snapshot: about 6 times smaller. On one day (305) 766 objects changed size
  together and the stream was 333 KB; a real binary diff that handles insertions would be needed.
  Applying such a delta would still rebuild the galaxy from bytes (the load, below), unless every
  object learned to patch itself in place.
- Time of a day on the client (same runs): the host makes a snapshot in 31-47 ms; the client
  loads it in 62-141 ms. Through `fGameLoad` the new day showed (first frame of its screen)
  234-516 ms after it began to apply (progress bar, music fade, a 100 ms sleep in `OnClose`).
  In place: 109-235 ms, i.e. the load itself. The transfer of 0.47 MB is about 4 ms on gigabit,
  40 ms on 100 Mbit, about 0.2 s on a 20 Mbit Wi-Fi; at 1 Mbit/s upload (internet) about 4 s
  per client.
- The first visit to a star with images not yet cached costs 3.3-3.5 s of image loading on
  either path (251 images on day 302); the in-place path loads them on the main thread with no
  progress bar, so the screen freezes then. A real implementation keeps the short load screen
  (`screenLoad`, mode 2, as a take-off does) for that case only.
- How in place works (`ApplyDayInPlace`, hooked into `RunMainScreenStateLoop` through
  `Globals.CoopApplyDayHook`): `ClientTick` already closes the current screen and requests
  `screenGameLoad`; between the two screens the hook loads the snapshot on the main thread
  (`CoopLoadPendingSnapshot`: `LoadSaveLocked` frees the old galaxy and the memory snapshot
  itself), sets `smrOrders`, starts the day's film (`CoopStartLoadedFilm`), runs the integrity
  check, loads missing space images (`QueueSpaceLoadingAssets`, `LoadPendingAssets`) and lets
  the requested screen open. Nothing else of `fGameLoad` was needed: fingerprints matched and
  `net-film` passed with films played on the star map. Left out: the music choice of
  `fGameLoad.OnClose` (the music simply keeps playing across days).
- Soak with in place (`net-soak`, 4 humans, all 3 clients `--coop-inplace-day`, run
  `20261209-224247-net`, days 301-405, PASSED): 105 days applied in place on every client, every
  fingerprint matched. A day showed 172 ms after it began to apply (median), 188 ms at p90; 3
  days over 1 s, the first visits to a star (3.9-4.0 s at most, 4 days with images to load).
  Loading alone 152 ms on average. Host: snapshot 818 KB on average in this later, fuller
  galaxy; changed objects whole 441 KB zlib; by fields 25 KB of 2.0 MB differ, the stream 87 KB
  zlib on average (104 days). The host's warnings (the roam bot's `MS_Begin` dialogue refused)
  were in the soak before this change as well (`20261209-172649-net`).
- Autotest values: `net:deltadays`, `net:inplace`, `net:shown`, `net:loadscreens`.
- Made the default (2026-12-20, checklist `p10-inplace`; DECISIONS.md "A guest's day applies in
  place by default"): every client applies its days in place unless started with
  `--coop-day-load-screen`. `ApplyDayInPlace` now declines when there is no galaxy or the
  current screen is the main menu: the session's first snapshot goes through `fGameLoad` (it is
  also where `CoopAfterGameLoaded` runs). The images a day's star lacks are counted first: more
  than 8 go to the short load screen (`ScreenLoadMode := 2`, `PostLoadScreenId := target`,
  `RequestedScreenId := screenLoad`, the take-off's way; `fLoad` queues them again for its bar and
  leaves `StarMapScreen.ResumeMode` and the film alone). Measured groups: 0 (nearly every day),
  1-2 (a new ship's images, 15-94 ms), 23-30 and 251-252 (a new star, 1.5-3.5 s): nothing near 8.
  Runs `20261220-133002-net` (`net-film`) and `20261220-133059-net` (`net-planet`): day 302,
  the first after the take-off, 252 images, went through the short load screen and showed 938 ms
  after it began to apply; the next days 109-156 ms in place.
- Music on the in-place path: nothing to add. The screen that opens chooses by the ranger's
  place: `SelectMusic` in the `OnOpen` of `fPlanet`, `fPlanetNO`, `fHangar` and the stations'
  `fRuinsTalk`; the star map's with the day's film (`smrTurnFilm`); the message loop's when nothing
  plays. `PlayCategory` keeps a playing track of the same category (`ChooseMusicFile` returns ''
  then), so the track goes on across days while the place stays. Choosing the place's music in
  `ApplyDayInPlace` (tried first) was wrong: on the day of a landing the snapshot has the ranger on
  the planet while the star map still plays the landing film, so the planet's music started over
  the film. Run `20261220-140056-net` (`net-planet` with `-ClientSound`; `[audio] Music before day
  N applies` lines): hangar `theo-inside`, star map `starflight` on days 302-304, the uninhabited
  planet's `cosmic` after the landing film, kept on the next days. Network autotests run with
  music off otherwise (`music=False` in their profiles).
- What was wrong with it all the same (2026-12-24, p12-music): the star map opens anew each day, so
  its `SelectMusic` ran each day. After a fight it asked for 'StarMap' while 'Battle' faded in and
  back; `PlayCategory` compared the wanted category with the track that was fading out, not with the
  one queued behind it, and with no other track in the category took one of 'All' (any place's music).
  A dialog (a pause, the wait) is a loop of its own whose `SelectMusic` did nothing, so a track that
  ended under it was followed by silence. Now: `TMusicControl.PlaysAnyOf`, `WantedCategory`,
  `ComingFileName`; the base loop's `SelectMusic` asks its parent. Test `net-music`: 10 days beside
  pirates, one new track.
- The 4-player soak with in place by default (run `20261220-135229-net`, with `-Fast`, days
  301-405, PASSED): every client 104-105 days in place, 1-2 of them through the short load screen
  (249 images on day 302, 29-30 on hyperspace arrivals), 107 of 107 fingerprints matched, a day
  shown 171-172 ms (median) after it began to apply, 906 ms at most.

### Standing orders (2026-12-20, checklist `p10-standing`)

The player's break named here and in the next two sections is gone since `p10-orders` ("Orders during the
film" below): a screen asked for in the film stops the ship in its place, and `BreakSentTurn` with it.

DECISIONS.md, 2026-12-20 "Standing orders". A network client's ranger in space keeps its last
orders: after each day's film its turn ends by itself, as a long flight's did (`p4-autotravel`), also
when the ship stands still or has arrived. The server's barrier is unchanged: it still waits for
every guest's orders, which now come by themselves about 200 ms after each film, so the days go at
the pace of the films.

- Where: `TfStarMap.StandingTurnEnd` (`DeferredEndTurn` 200 ms later), called at the end of a
  network film (stage 31 of `ProcessTurnFilm`). A day that comes with no film stops for orders, as
  in the original (a comeback in space; the take-off's day on a server, where nothing else made a
  film of that star). The first day in space after a take-off stops too, with a film or without
  (`CoopLastOrdersDocked`: the last orders were sent landed or docked): the player has given no
  order in space yet. End Turn with no order leaves the ship standing, and its turns go on by
  themselves.
- Tried and dropped: ending that turn by itself as well. Orders given after the turn ended and
  before the next snapshot are lost: the snapshot puts back the server's ranger (run
  `20261220-145355-net`, `net-travel` with `-StandingOrders`: the script's landing order came
  0.5 s after the take-off's turn ended by itself, and the server got "none" every day; on a host
  the take-off's day had a film, and the same happened after it, run `20261220-170831-net`). Orders
  at any time are step 10.7; until then a player gives them while stopped (the take-off, a break).
- What stops it (`TfStarMap.NetworkTurnStop`, logged "X stops for orders on day N: reason"):
  `PM_Break` during the film, the take-off, a hail of the server's day (`CoopHails`), the jump-hole tip, broken
  equipment, a pursuit below 25 % hull, a battle of the day (`PlayerCombatOccurred`), an event that
  interrupts a long flight (`InterruptLongTravel`). A long flight's own rules
  (`ShouldContinuePlayerTravel`) come first, so an automatic pursuit goes on through a battle as in
  the original. A stopped client is at its orders, the day waits for it (and for everyone), and
  its End Turn brings the standing orders back.
- Only the star map: a ranger landed or docked is still waited for until it takes off or ends
  its turn there (step 10.5). The in-process host's own ranger is not changed.
- `--coop-hold-orders` brings back the old way (orders after every film). `run-net.ps1` passes it
  to every copy unless `-StandingOrders`: the scripted tests drive the star map between films.
- Run `20261220-144819-net` (`net-standing`, server and 2 guests, `-StandingOrders`): both took
  off and gave no order; days 302-310 went by themselves, one every 3.9 s (the film and ~0.2 s);
  guest A's break in the film of day 304 held day 305 for 7.8 s, for guest B too, and A's End Turn
  let the days go on. No mismatch.
- Run `20261220-171954-net` (`net-travel` on a host with `-StandingOrders`): the client stopped
  on the day after its take-off ("the take-off"), ordered the landing, its flight went on by itself,
  stopped once for its break and landed. The other network tests (with `--coop-hold-orders`) pass
  as before (runs from `20261220-144937-net` and `20261220-172139-net`).
- Autotest values: `net:autotravel` (turns that ended by themselves), `net:standingstops`.

### The clock: speed and pause (2026-12-22, checklist `p10-clock`)

DECISIONS.md, 2026-12-22 "The clock". The host keeps one speed (1-5) and one pause for the session
(`CoopSession`, `cmClock`, protocol 44): a guest sends the value it wants, not a toggle, so two
guests pressing at once agree; the host answers everybody with the new state and who made it, and
sends the state after every Welcome.

- Speed: a film is 200 steps, one per `FilmFrameTimer` tick. `GetTurnFilmFrameInterval` gives 40, 30,
  22, 15, 8 ms (speeds 1-5) whatever the battle activity. Measured (run `20261222-120912-net`):
  8.2, 6.1, 4.5-4.7, (4 not measured), 1.6 s a film. `AdvanceFilmFrame` changes the interval during a film.
  `--coop-test-fast` and a server's own film keep 1 ms.
- Pause: `AdvanceFilmFrame` does no step (the first frame of a film still runs and puts the ships in
  place), so scrolling and the space around go on. `DeferredEndTurn` holds, so a turn about to end
  by itself waits and its player can give orders. `AutoEndTurn` does nothing, and `AwaitRemoteOrders`
  holds a day of a long flight. The turn timer runs on `ClockNow`, which stands still in a pause.
- A guest that loses the host lifts the pause on its own copy; Welcome brings the host's state back.
- The controls are `CoopClockPanel.pas`: children of the main panel's bar, so every screen with the
  bar has them. Between two films the wait for orders is a dialog for a moment each day and
  swallowed clicks and keys (run `20261222-120516-net`: a click on the switch lost); the key and mouse
  previews now pass them on (`CoopClockKey`, `CoopClockMouse`). A press made while the main thread was
  busy came out of the queue in the same frame as the dialog's close, and a closing loop drops all input
  (runs `20261222-125927-net`, `20261222-130434-net`: the press reached no loop's preview);
  `GameClosingInput` hands such presses to the clock.
- The switch's pictures are made by `tools/coop/speed_switch.py` into `CoopClockPictures.inc` (a plate and
  one key in four states, ARGB) and drawn with `DrawTexture` (`CreateTextureFromPixels`, A8R8G8B8). The
  plate takes no mouse: it lies over the galaxy button's slanted edge; the keys' area does.
- With `--coop-hold-orders` a copy keeps the original speed and `PM_Break`, but still obeys a pause.
- Autotest: `net:speed`, `net:paused`, `net:clockby`, `net:clockchanges`, `net:filmstep`, `net:filmms`;
  keys PLUS, MINUS, PAUSE; controls `CoopSpeed1`-`CoopSpeed5`. Test: `net-clock`.

### Films with no stop between them (2026-12-22, checklist `p10-pipeline`)

DECISIONS.md, 2026-12-22 "Films with no stop between them". A guest in space sends its orders half a
second before its film ends, so the server's next day comes during the film and is held until the
film is over. The protocol and the server are unchanged.

- Before: film end, 200 ms (`DeferredEndTurn`), the orders and the wait dialog, the server's day, then
  the load. Now the gap is only the load of the snapshot (`ApplyDayInPlace`): 110-187 ms, median
  ~156 (run `20261222-144305-net`, both guests). The last frame stays on the screen meanwhile.
- `TfStarMap.SendOrdersInFilm`, from `AdvanceFilmFrame`: once a film, when `CoopOrdersLeadMs` (500 ms)
  is left at the session's speed (step 178 at speed 3, 138 at speed 5). `NetworkTurnStop` may be asked
  that early, as all it reads but the break belongs to the day already loaded. With a reason to
  stop, a jump-hole tip due, a time debt, or another screen after the film (a landing, an arcade,
  the Terron), nothing is sent and the film's end does what it did before.
- The film's end (`ProcessTurnFilm`, stage 31): `CoopNextDayComing` keeps the last frame up to 700 ms
  for a day that is late; `FinishPipelinedFilm` then applies the held day, or opens the wait dialog
  (somebody else holds the day).
- The server has a day ready 250-266 ms after the last orders with real films (run
  `20261222-144544-net`), ~80 ms with `--coop-test-fast`: the day itself takes ~30 ms, the rest is
  mostly the server's own pass through its film. About 230 ms of the lead is left for the network.
- A break after the orders went: `CoopTakeOrdersBack` (`cmWithdraw`) at the film's end while the
  server still waits for somebody; if the day has been computed, `BreakSentTurn` makes the next film
  the last one. A pause with the next day already held keeps the film where it is.
- A docked guest watches each day's film too before its station opens (`net-pipehold`), so a day with
  a docked guest still waits for its End Turn. That goes with step 10.5.
- One gap of 1718 ms in run `20261222-144102-net` (guest A only, day 313, three tests running at
  once): the snapshot had loaded in 156 ms, the rest passed before the star map's first frame. Not
  seen again; the cause is not known.
- Soak (run `20261222-153854-net`, `net-pipesoak`: 4 roam guests, speed 5, to day 405): no mismatch;
  635 gaps, median 188 ms, 10 over 500 ms, 922 ms at most.
- The real battle engine does not start while another program holds the display: `robot_host` got
  `D3DERR_DEVICELOST` (0x88760868, in its `robot_host.log`) from CreateDevice, also outside the game
  (`run-battle.ps1`), all the time osu! was running. With osu! closed `realbattle`, `battlecrash` and
  `terron` pass (runs `20261222-163212-net`, `20261222-163222-net`, `20261222-163217-net`).
- Autotest: `net:filmorders`, `net:helddays`, `net:filmgap`, `net:filmgapmax`. Tests: `net-pipeline` (two
  guests in space; a late pause, a late break, speed 5), `net-pipehold` (orders taken back, the
  network lost just after the orders went).

### Days held while docked (2026-12-22, p10-screens)

All of it only with `CoopStandingOrders`; protocol 45.

- **Places.** `CoopPlaceKey(Human)` (aPlayer): the planet's id, or the station's with bit 31; 0 in space,
  hyperspace and at the Terron. Each snapshot's header has every human's key and flags (captured, a
  script's request, game over), so a client can judge a snapshot without loading it.
- **Host.** `PeerOwesOrders` skips docked guests; `ServerNobodyMoves` keeps the day from starting with
  nobody in space. `LateFromPlace` accepts commands and orders of an older day (`HumanPlaceSince`);
  the command runs with `Galaxy.CurrentTurn` set back to its day, which the integrity checks do not see
  (`ComputeIntegrityChecksum` is 0). `cmOrdersTaken` says for which day the orders count. The scripts'
  state after a late dialogue is not compared.
- **Held places** (`CoopHeldPlaces`): `UpdateMarketState`, `RefreshEquipmentShopInventory`, their two
  counterparts in aRuins, the dominion's micromodules and the NPCs' purchases skip them.
- **Client.** `ClientHoldsDays`; `CatchUpBetweenScreens` (`CoopScreenChangeHook`, the top of
  `RunMainScreenStateLoop`) applies the newest day in place in 0.11-0.16 s and opens the screen asked
  for. A snapshot from before a command's answer is dropped and a new one asked for (`cmDayRequest`).
- **Item ids** a client made are forgotten at its ack now, not when the snapshot is sent: the old copy may
  live on for many days.
- Found by the tests:
  - `GovernmentBribeCost` follows `AverageRangerCapital`: 1173 became 1176 in 4 days (`QuoteHolds`);
  - the server's active guest taking off left that day's film in `PrimaryFilm` (no star map screen to
    swap it), so guests in space got none and their turns did not end (`FindHumanDayFilm`);
  - the main panel's End Turn does nothing on a captured or hostile planet or with a station's jump
    queued: with the server's active guest there the server announced the day and hung. `CoopUnattended`
    passes these checks on a server;
  - a dominators' planet orders every ship on it to take off, a human's too (`TPlanet.NextDay`).
- Test values: `net:behind`, `net:helddocked`, `net:caughtup`, `net:dayrequests`, `net:latecommands`,
  `net:lateorders`. Tests `screens`, `screensgov`. A random hail in space can still fail `pipeline`,
  `clock` and `standing` (they count the stops).

### The auto-pause (2026-12-22, checklist `p10-stops`)

Protocol 46. Why: DECISIONS.md "The clock pauses by itself". Code: `NoteAlerts`, `HostSetClock`,
`SendClock`, `CoopFilmHeld`, `CoopAlertDue` (CoopSession), `DeferredEndTurn`, `NetworkTurnStop`,
`SendOrdersInFilm` (fStarMap).

- The AI picks its targets in `TStar.PrepareNextDay`, which the game runs for the player's star only
  after a day; the other stars get it as the next day starts. A server with standing orders prepares every
  human's star in the same job (`PrepareDeferredHumanStars`, called by ThreadCalc), so the targets
  of the coming day are known before the snapshot goes out. That job runs only on the star map; with
  the active guest landed, docked or just taken off `PrepareStarsAtRest` does it as the day is published (test
  `stopsdocked`). A human's own `NextDay` runs once a day (`LastProcessedTurn`), so its orders may come
  after. `PrimaryFilm` may still hold the take-off's film then: a server clears it as the next day
  starts.
- `NoteAlerts` runs as a new day is published: it compares each human with `DayStart` (kept as the
  day began) and looks for ships that aim at it (`HumanAttacker`). The snapshot's header carries a
  byte: this day starts with an auto-pause.
- With that byte a guest sends no orders during the film. The first guest at its orders on the star map
  sends `cmClock` with action 3 (`ClockAlert`); the host pauses once for that day and `cmClock` goes to
  all with the reasons (kind, slot, name; at most `MaxAlerts`), each copy words them in its language
  (`Coop.Alert*`). The films up to that day still play to their end in the
  pause: a guest that has just taken off has no film and may ask while the others are a film behind.
- For 1 s after another player lifted a pause a press does not pause again (`CoopSetPaused`): several
  players answer the same auto-pause at once, and their button is play/pause.
- `PausedBy` is whose pause it is; `ClockBy` also changes with the speed.
- A click on the speed switch also reached the star map under it and gave an order to fly there;
  `CoopClockCovers` keeps it from the map.
- `TfRuinsTalk.SelectMusic` and `TfGov.SelectMusic` read the place of the server's active guest after it
  had left (an AV in pipesoak, day 307): guarded as `TfPlanet`'s since 2026-12-16.
- Names in alerts need `UnicodeStringReplace`: `StringReplace` turned Cyrillic into "?".
- `run-net-suite.ps1 -BasePort N`: a second suite at the same time on its own ports (the lobby tests share
  port 47100, so not both in those).
- Test values: `net:autopauses`, `autopaused`, `alertattack`, `alerthail`,
  `alertcaptured`. An arrival and an order carried out make no alert since 2026-12-23 (kinds 2 and 3 are
  unused; test `arrival`). Tests: `stops`, `stopsdocked`, `stopsgame`, `stopsoak`
  (4 guests to day 405 with the auto-pause on); the older `-StandingOrders` tests pass
  `--coop-no-auto-pause`.

### Orders during the film (2026-12-23, checklist `p10-orders`)

DECISIONS.md, 2026-12-23 "Orders at any time". Protocol 47.

- While a client plays a day's film its galaxy is already that day's end: the snapshot is loaded first and the
  film only moves the scene objects (`BindFilmToStar`). So an order made during the film with the
  ordinary code of the star map (`MapLeftButtonDown` etc.) is an order for the next day; no copy of the
  galaxy is needed. `Position` fields are the end's, `Graphic.Position` is what is on the screen:
  `FindObjectAtCursor` tests planets by the picture during the film (ships and items already did).
- `TfStarMap.FilmOrdersOpen` (`OpenFilmOrders` from `StartTurnFilm`, `CloseFilmOrders` from `StopTurnFilm`):
  the film mode with the order mode's callbacks, route, marks and panels. `TakesOrders` replaces the
  `Mode = smmOrders` test in the handlers that only give orders. `FilmCanTakeOrders` says when: a client under
  the clock, its ranger on this star map after the film, no time debt, no capsule, no arcade or Terron battle.
- `RebuildTargetMarkers` puts marks at `Position`; `AddFilmMarker`/`MoveFilmMarkers` keep them at the same
  offset from the moving picture.
- Late orders (`CoopOrdersGiven`): `SendOwnOrders` keeps the bytes sent; other bytes after that are sent again as
  `cmOrders` of the same day. The server takes them in place of the first (`HostOrders`, compared by CRC)
  until `DayStartedTurn` is that day, then refuses; what it has not taken goes to the next day's copy
  (`CarryOrders` in `ApplyPending`, `TakeCarriedOrders` after `SelectOwnRanger`, after the fingerprint is
  compared), with weapons' targets that are gone left out. With both guests in space the usual case is the carry:
  the server starts the day as soon as the last orders come.
- Screens (`AfterFilm`, `FilmActionTick`): they open in order mode after the film; the day is held because
  the turn has not ended. Orders already sent are taken back with the old withdrawal; if the day has
  begun the screen opens after the next film. `StandingTurn` remembers that this day's turn ends by itself.
- Items to pick up were never in the orders (`CoopOrders`): a client's cargo hook did nothing in space, in every
  version until now. They are at the end of the orders' record, by item id.
- `TShip.DropItemIntoStar` puts an item exactly 100 from the ship, farther than a starting hook reaches, and not
  every new ranger has a hook (hence the fixed seed in `net-filmorders-host.txt`).
- `CoopArcadeDue` used to note the hole when asked, so it was true once. Under the clock the film asks it
  half a second before its end too (`SendOrdersInFilm`): the arcade of a black hole never opened there. Asking
  changes nothing now; `CoopArcadeStarted` notes the hole.
- A server opened the arcade itself when its active human (slot 0) flew into a hole, and stood still for good
  (run `20261223-121815-net`; the tests sent slot 1 only). `RequestHyperspaceScreen` flies that ranger through on an
  unattended server, and `FindHumanDayFilm` gives that guest its departure's film, after which its arcade opens.
- The day a ranger comes out of a hole has no film, so a guest there stops for orders once and its clock goes
  on after End Turn.
- PowerShell's `New-Item -ItemType Directory` is not atomic: two test scripts in the same moment both "made" the
  same run folder. `New-RunDirectory` takes a mutex.
- Tests: `net-filmorders-*` (run `20261223-121812-net`), `net-filmattack-*` (run `20261223-114659-net`),
  `net-filmhole-*` (run `20261223-124854-net`). Not tested: the scanner asked for in a film. Values:
  `net:resent`, `carried`, `filmopen`, `route`, `afterfilm`, `orderswait`; fields `order`, `dist`, `aimed`,
  `pickups`, `hook`; command `starclick`. The tests that used the break ask for the ship's screen now.

### A lost connection and the way back (2026-12-09, checklist `p7-reconnect`)

DECISIONS.md, 2026-12-09 "A lost connection and the way back". Protocol 35.

- Before: a client tried to connect again every second once its connection closed, and a host gave
  a returning CLI client the first free slot. Nothing noticed a connection that went silent: with
  a pulled cable TCP keeps it open, so the host waited for that client's orders (or the turn timer)
  and the client for the host's galaxy.
- `CoopNet`: the writer sends an empty `cmPing` (5) after 2 s with nothing to send
  (`PingIntervalMs`); the reader drops pings and reads with `CoopWaitReadable` (250 ms steps,
  `CoopSocket.CoopReceiveSome`), and closes the peer with `LinkLost` after `CoopLinkTimeoutMs`
  (10 s; `--coop-link-timeout=<s>`, 0 off) with no byte heard. Pings come from the network threads,
  so a busy UI thread (loading, a battle in robot_host) does not count as silent.
- Hello ends with u8 the slot the process had (`LastSlot`, set at Welcome; 0 a fresh join). CLI: the
  host gives that slot; lobby: the slot asked as before. If that slot's old peer is still welcomed
  (the client noticed first), `ReleaseSlotForReconnect` unwelcomes and closes it. A fresh join
  clears the slot's `SlotResultSequence`.
- TurnStatus ends with u8 `OfflineMask`: slots that had a guest in the session (`SlotWasJoined`),
  have none now, and whose human has not left the game. The banner adds "Нет связи: <names>"
  (`Coop.Offline`); the host's chat says "Потеряна связь с рейнджером: <name>" and "Снова на связи".
  The host's days do not wait for it (its peer is gone, so `PeerOwesOrders` skips it).
- Client: `Coop.HostLost` now says the game reconnects by itself. When the first galaxy after the
  loss is loaded, the chat says "Связь с ведущим восстановлена" and, if commands were left unanswered
  (`UnansweredLost`) or made offline (`OfflineDropped`), that they were undone.
- A minigame's result (`ckMinigameResult`): `SendCommandNow` keeps its cmCommand payload in
  `ResultPayload` until `CommandResult` answers it, and builds it even with no connection
  (`NoteResultSent` no longer needs one). `OrderWaitCaption` checks `ResultWait` before
  `HostLost`, so the ranger keeps waiting (the text shows the loss). On Welcome after a loss
  (`LastSlot > 0`) the payload goes again with its own sequence. The host records each slot's last
  result (`SlotResultSequence`/`SlotResultDone`); the same sequence again is answered as before
  without applying (`ResultsRepeated`), and still gets a snapshot.
- Autotest: `netcut on|in|off` (`CoopNetCut`: 1 nothing sent or taken, no connection made or
  accepted; 2 only incoming frames lost). Values `net:reconnects`, `linkslost`, `offline` (mask),
  `resultresent` (client: sent again; host: taken again without applying), `lostactions`.
- Runs (Win64, one PC): `net-reconnect` (`20261209-193313-net`): the client unplugged at the
  ranger centre, the host closed it after 10 s (link lost), showed slot 1 offline, played day 301
  alone; the client came back by itself as slot 1 (before: 1), loaded day 302 (fingerprints matched),
  was still docked and took off on day 302. `net-reconnectquestin` (`20261209-193659-net`): the
  result reached the host, the answer was lost, the client's link check closed it; back, the result
  went again and the host answered "taken before the connection was lost"; money and quests as the
  quest left them; the same with a Win32 client passed (`20261209-205354-net`, and `net-reconnect``20261209-205643-net`: there the client's link check closed it first, so the host script waits for no client rather than for its own link check). `net-reconnectqueston` (`20261209-193918-net`): the quest ended with no
  connection, the result waited and was taken after the reconnect; money as the quest left it.
- Not done: the host's own connection loss is the same for every client (each reconnects); a host
  process that restarts continues through the lobby's "Load game" (`p7-save`). Days a guest
  missed come with no films.
### Network day films (2026-11-26, checklist `p4-film`, part of `p3-msgs`)

Protocol 17 adds `cmFilm` (12). With every new day's snapshot the host first sends each
client the film of its ranger's star for the day just computed
(`CoopSession.SendDayFilm`, `CoopFilms.FindHumanDayFilm`). Payload: u32 snapshot sequence,
i32 film day, u8 departure, f32 x/y of the view (where the ship began the day, recorded by
`RememberDayViews` after the orders are applied), then `TEFilm.SaveToBuffer`. A resent
snapshot (reconnect) carries no film.

- Where the host has the film. A star with no active player ran as a deferred star into
  `TStar.CoopTurnFilm`. The host's own star went into `PrimaryFilm`, and by the time the
  host is back in its orders its star map has swapped it into `SecondaryFilm`. A film
  belongs to a star when its `StarGenerationSeed` and `SystemProcessName` match and
  `Turn + 1 = CurrentTurn`. A departure film follows its viewer only.
- The original records the player star only when its player is filmed (`IsHumanFilmed`:
  normal space, taking off, entering hyperspace). With the host docked at its ranger centre
  and a client in space in the same star nothing was recorded (run `20261126-183012-net`).
  Now `ProcessPlayerStarTurn` runs such a star through `TGalaxy.RecordStarDayFilm` (the
  deferred-star code, moved out of `RunDeferredHumanStars`) for the first other filmed human
  (`FilmedOtherHuman`). This also gives hot-seat a replay for that human
  (`TakePendingStarFilm`).
- The film format has no day: `TFilmFile` keeps it beside the film. The client sets
  `PrimaryFilm.Turn` from the payload, or the date panel shows day 0.
- Client. `ApplyPending` keeps the film whose sequence matches the snapshot being applied.
  On the loader thread `TakeLoadedFilm` loads it into `PrimaryFilm`, centres the view, sets
  the star map as the next screen and, for a departure, makes the origin star the player star
  (as `HotSeatPassTurn` does). On the UI thread `fGameLoad` calls `CoopStartLoadedFilm`
  right after it sets `smrOrders`; that switches to `smrTurnFilm` with `CoopReplayingFilm`.
- A loaded film has no scene objects. Creating them all, as `TfFilm` does, would draw every
  ship twice, since the star map's scene already holds the loaded galaxy's objects
  (`TStar.OpenSpaceScene`). `CoopFilms.BindFilmToStar` binds each film object to the scene
  object of the same game object in the client's star (id, `ClassSEtoName`, `GraphKey`: star,
  planets, satellites, asteroids, ships and interceptors, items, missiles, holes). It creates
  the rest with `CreateSpaceObjectByName`: effects and gates (id 0), missiles that hit, and
  containers that are gone by the end of the day.
- The end of a network replay (`ProcessTurnFilm`, stage 31) prepares no day and starts no
  end-of-day screen (hyperspace, Terron battle, uninhabited-planet engine wear). It goes
  where the snapshot put the ranger (`PlayerScreen`): the orders on the star map, the planet
  after a landing, or the star map reopened on its own star after a departure.
- The host needs no wait for viewing. A client gives its orders after its film, and the host
  waits for orders anyway. A film lasts 3–4 s at default speed.
- Runs (all on one PC, loopback): `net-film-*.txt` (new): the client takes off, flies and
  lands while the host stays docked; 4 films a game, each played to its end (64-bit client
  `20261126-183533-net`, 32-bit client `20261126-184401-net`). In the lobby first flight from
  different stars, the guest's own star Атлан gave a film of 14298 commands and 181 KB, with
  75 of 118 objects bound. Only 9 missiles had to be made (`20261126-184935-net`).
  `net-attack` with pirates (`20261126-185014-net`): 5 films, made only for 1 container. `net-orders`, `net-takeoff`
  (lobby) and hot-seat `space.txt` and `separate.txt` also passed. Films were 86–181 KB.
- Not done yet: a player option to skip films, films of the days a long flight goes on by
  itself (`p4-autotravel`), and the film's talk and battle starts on the client (they stay
  with the host's scripts and the radio).

### Network long flight (2026-11-30, checklist `p4-autotravel`)

In the original, a day of a long flight starts by itself: midway through the film
`UpdateTurnCalculation` asks `ShouldContinuePlayerTravel` and queues the next player-star
half. That question used to answer False with several humans unless the hot-seat rule held.
Now each computer asks it about its own human, with the original's rules, in a network game.
On the host that applies when no other local human can take the turn. On a client it always
applies, because a client's copy has no hot-seat round. The new flag
`aGalaxy.CoopNetworkClient` marks the client.

- Host. The midway check would put the wait for the clients' orders in the middle of the
  film, so in a network game it runs only at the film's end (`UpdateTurnCalculation` with
  `Timer = nil`, stage 21 of `ProcessTurnFilm`). `AwaitRemoteOrders` then sends the clients
  the day (`Publish(True)`) when the host has not stopped for its orders since the last
  snapshot. That covers a long flight and hyperspace (`fJump.AdvanceTravel`). Before this,
  `HostTick` sent a day only at the host's orders (`OrdersAtRest`). A host that flew on
  never sent the day, so the client waited forever. Its log line is
  "Day N goes on without the host stopping for orders". This is not done before the first
  day sent, and only on the main thread: the warm-up on the generation thread also calls
  `AwaitRemoteOrders`.
- Client. At the end of a network film (stage 31) the star map opens order mode, and when
  `ShouldContinuePlayerTravel` holds and the player did not press `PM_Break` during the
  film, it ends the turn by itself with `DeferredEndTurn`, 200 ms later. The log says
  "X flies on: the turn of day N ends by itself".
- `TStar.InterruptLongTravel` is not in the save. A pick-up by the film's human, a stopped
  afterburner, or an accepted demand during a talk sets it. Protocol 19 carries it as bit 1
  of the film's flags byte (bit 0 is the departure), and `TakeLoadedFilm` puts it on the
  client's star. `PlayerCombatOccurred` is in the save.
- When both fly, the days run one after the other: the host's film, then the day sent, then
  the client's film and its orders. That is about 4.4 s a day, twice a film. The host could
  send the day as soon as its galaxy half is done during its film, but the state before the
  preparation of its star would then reach the clients: not done.
- Run `net-travel-*.txt`: both take off and order a landing on the farthest planet
  (`land far`, new), and each presses End Turn once. The host sent 10 days without stopping,
  the client ended 10 turns by itself, and all 13 snapshots matched, with no warnings
  (`20261130-180902-net`, Win64, one PC). In run `20261130-181055-net` the client also
  pressed `PM_Break` during its fifth film. The next turn stayed for its orders, with the
  host's status line "Ждём приказов от рейнджеров: 2. ..." on top. After one End Turn it flew
  on by itself to the landing (8 turns by itself in all).
- Not covered by a test: the host in hyperspace, which now sends every day, and a client
  in hyperspace (`fJump` ends its turns as before).

### Network chat (2026-11-30, checklist `p4-chat`)

Protocol 18 adds `cmChat` (40). A client sends the host its line (str). The host cleans it
(control characters become spaces, at most 200 characters), puts the speaker's ranger name
in front and sends u8 slot, str name, str text to every client, the sender too. Every copy
shows the lines in the host's order. The host's own lines go the same way. Each copy keeps
the last 50 lines and writes each to its log as `[chat]`.

- (Since p9-chat "/" opens the chat panel instead, TAB shows the players' table, and the
  window is left only over small dialogs: see "The chat panel and the players' table".)
- TAB opened the chat window (`fCoopChat`). It works with no modifier and no focused edit box,
  on the screen that is up when that screen is at rest (`ScreenAtRest`), or over the dialog
  that waits for the others' orders (`WaitParent.ChildLoop`). The key goes through the new
  `GI_MessageLoop.GameKeyPreview` hook, so the screen's own controls never see it. TAB is
  free in the galaxy's screens; the arcade, quests and the battle loader use it, but they are
  not game screens of the session. ENTER sends and keeps the window open; an empty line or
  ESC closes it.
- A new line shows for 12 s at the top of the star map, planet, station, hangar and
  government screens (`CoopChat` label under the turn status line). In the dialog that waits
  for orders the lines of the last 60 s follow the status. A new line changes the caption,
  and Tick reopens the dialog with it.
- While the window is open the client does not load a new snapshot: `OrdersAtRest` needs
  the screen at rest. Over the waiting dialog the snapshot loads once the window is closed.
- The autotest's `type` now decodes the script's UTF-8. It used to send each byte as a
  character, so Cyrillic text was lost.
- Run `net-chat-*.txt`: the client writes on its station screen, the host answers from
  its window, and the client takes off and writes from the waiting dialog. Both logs have the
  same three lines, with Cyrillic, and day 302 matches (`20261130-171149-net`, Win64, one PC).
  `net-takeoff` (lobby) and `net-film` passed after the change.

### Network turn timer and taking orders back (2026-11-30, checklists `p4-timer`, `p4-ui`)

Protocol 20. `TurnStatus` ends with u32 ms left of the turn timer (`$FFFFFFFF`: none runs this
day). New `cmWithdraw` (23, client -> host, u32 day) and `cmWithdrawn` (24, host -> client,
u32 day, u8 taken).

- The host sets `CoopTurnTimerSeconds`: the lobby's new "Время хода" button on the host tab
  (off, 1, 2, 3, 5, 10 min; it starts at off), or `--coop-turn-timer=<s>` with the CLI host.
  The host log's "listening" line names it.
- The timer starts when the first human of a day is ready (a client's Orders, or the host's
  End Turn in `AwaitRemoteOrders`), never in the galaxy's warm-up (`PublishedTurn < 0`).
  It runs on the host's clock; a client takes the ms left from `TurnStatus` when it comes.
- When the time is up, each copy presses its own `PM_EndTurn` (the button's `UpCallback`,
  from the tail of the session tick, as the refusal message box is shown), once a day and
  only when `OrdersAtRest`: the star map in order mode, a planet or a station, nothing
  open over it. The star map's and the station's End Turn both work this way.
- A client that is not at its orders (a shop, a dialogue, the chat window) is not waited for
  `CoopTurnTimerGraceMs` (10 s) after the time is up: `CutTurn` takes it out of
  `PeerOwesOrders`, the day starts, and its ship keeps the orders the last snapshot had.
  Its new snapshot loads once it is back at its orders. The host itself is never cut: its
  End Turn is pressed when it gets back to its orders.
- The countdown is in the turn banner at the top of the game screens ("До конца хода: 0:18",
  then "Время хода истекло") and in the dialog that waits for orders. The dialog is reopened
  only when its list of names changes; the countdown changes the message box's text in place
  (`TMessageBoxGI.UpdateMessageText`), so it does not flicker.
- A client's waiting dialog has the Cancel button (and ESC). The host gives the orders back
  until `DayStartedTurn` (set when its barrier has passed) and while the time is not up;
  the client then leaves the dialog through `HotSeatPassTurn`'s existing path back to its
  screen (as after a lost connection), with `SubmittedTurn` cleared. ENTER does not press
  that lone Cancel (`mbgNoEnterCancel`), so `endturns` and players confirming with ENTER do
  not take orders back by accident.
- Not done: the host cannot take back its own End Turn. Its wait runs inside
  `StartPlayerStarTurnCalculation`, whose callers wait for the calculation thread. After
  sending orders a client still waits in a modal dialog; browsing the galaxy while
  waiting belongs to continuous time (plan Part 9, step 3).
- A take-off from the hangar that is taken back leaves the take-off in the ship's order
  fields on the client; the next End Turn sends it again. The film after a cut is the
  ordinary film of that day.
- Run `net-timer-*.txt` with `--coop-turn-timer=20` (`20261130-190443-net`, Win64, one PC):
  day 301 the client took off first and the host's End Turn was pressed after 20 s; day 302
  the host was first and the client's star map End Turn was pressed after 20 s; day 303 the
  client sent, took back (ESC) and sent its orders again; day 304 the client sat in the chat
  window and the host went on 30 s after the timer started. All 5 snapshots matched.
  `net-takeoff` (lobby, now also cycling the timer button back to off), `net-chat`,
  `net-travel`, `net-orders` and `net-film` passed after the change.

### Long game with 3-4 players (2026-11-30, checklist `p4-soak`)

`roam <condition> [timeout=<s>]` (`CoopAutotest.pas`) plays the active human as a simple
ranger: message boxes get ENTER (but not the co-op wait for orders), talks their last
answer; landed or docked it stays 0-2 days, then repairs, refuels and takes off in the
hangar; in space with no order it lands on a coalition planet or docks at a station of its
star (not a pirate base or dominion), and every third leg jumps to a coalition star in the
fuel's range. Its choices come from an xorshift seeded by the human's number.
`run-net.ps1 -Clients 2..3` starts that many clients with the same script
(profiles `client`, `client2`, `client3`).

- Run `net-soak-host.txt`/`net-soak-client.txt`, 4 players, Win64, `--coop-turn-timer=60`
  (`20261130-221604-net`, one PC): days 301-406 in 823 s (about 8 s a day), 106 snapshots,
  each loaded by all three clients with the host's fingerprint (318 matches, 0
  mismatches). The bots made 9-12 legs each, 3-4 jumps between stars (the four rangers were
  in four different stars most of the time), 7-9 stops; nobody's ship was lost. Snapshots
  grew from 477 KB (day 301) to 785-886 KB; made in 31-47 ms, loaded in 110-297 ms; the
  longest wait for orders 15.4 s (films of a day with many ships).
- The same scripts with 3 players, a Win64 host and two Win32 clients (`-Clients 2 -Client32`,
  `20261130-223011-net`): days 301-406 in 779 s, 106 snapshots, 212 matches, 0 mismatches;
  snapshots up to 872 KB, loaded in at most 313 ms.
- "Orders ... came on day N+1; dropped" / "too late" (client side) appears when a client's
  ranger is in hyperspace: the host does not wait for it, and the client's automatic empty
  orders for the day arrive after the day was computed. Nothing is lost; no fix needed.
- First attempt (`20261130-210220-net`) hung on day 363 for an hour: a ship hailed the host's
  ranger during the day's film (`TShip.OpenPlayerConversation` on the calculation thread,
  `RunTalkDialogs` from `TfStarMap.ProcessTurnFilm` on the main thread). The day waits for
  the talk, as in the original. The bot treated the running calculation as "not idle";
  `GameIdle` now lets a talk screen be answered during the calculation. Up to then 62 days
  matched on all clients. A real host would just answer; note that a host who leaves such a
  talk open holds every player, and the turn timer does not cover it.

### Parked rangers (2026-12-01, checklist `p5-parked`)

Protocol 21. New `cmPark` (25, client -> host, u8 kind: 0 none, 1 text quest, 2 planetary
battle, 3 arcade). `TurnStatus` ends with a u8 mask of the slots in a minigame.

- `CoopSetParked(Kind)` (`CoopSession`) is called by `TfPlanetQuest.OnOpen` (ParkQuest, when a
  galaxy exists and the quest is not standalone) and `OnClose` (ParkNone). A client sends it to
  the host (again after a reconnect's Welcome); the host keeps it in `TCoopPeer.Parked`. The
  host's own ranger is only shown (bit 0), as it computes the days anyway.
- `PeerOwesOrders` leaves a parked client out, so the day does not wait for it: a client that
  goes into a quest while the host waits for it releases the barrier at once. The host's log
  says "Day N starts without the rangers in a minigame: ...".
- Nothing else had to change for the client: snapshots load only at the orders
  (`ClientCanApply` -> `OrdersAtRest`), and the quest screen is not one, so they wait in
  `Pending` (newer replace older) and the newest loads when the quest closes back to the planet.
  Its ship is landed, so the host's days leave it there. Its quest's days became the client's
  own `TimeDebt` (the hot-seat rule in `AdvanceDays`, as on a client every other human "can
  act"); the next snapshot drops it. Results and time debt: `p5-questres`, `p5-debt`.
- The turn banner adds "Заняты квестом или боем: 2. Name" (`Coop.InMinigame`) on every other
  copy while someone is parked.
- The host in a quest, results and time debt: next section.
- Autotest: `land quest` (the planet of the human's text quest in its star), `questplay
  <condition>` (random enabled choices, seeded by the human's number; ENTER on message boxes),
  `net:parked`, `net:parkdays`, `net:parkedsnapshots`.
- Run `net-park-*.txt` (`--coop-test-battles --coop-test-quests` on both, Win64, one PC,
  `20261201-003957-net`): the client declines the battles, takes the text quest, lands on its
  planet and starts it on day 311. The host played days 311-315 without waiting (5 park days),
  the client got 4 snapshots in the quest and loaded none; after the quest (2 choices) it loaded
  day 316 with the host's fingerprint, and the next day waited for its orders again.

### Text quests in a network game (2026-12-01, checklists `p5-quest`, `p5-questres`, `p5-debt`)

DECISIONS.md, 2026-12-01. No protocol change: the result is a command (`ckMinigameResult`, 20).

- `TTextQuestPlayerInterface.AdvanceDays` runs no galaxy days with `CoopNetworkClient` or
  `CoopNetworkHost`. A client only counts them (`DaysElapsed`); the host adds them to its own
  ranger's `TimeDebt` (not `TimeDebtFresh`). Hot-seat keeps its rule.
- What a quest changes in the galaxy, now shared by the quest screen and the host
  (`fPlanetQuest`): `FinishPlanetQuestSuccess(Completed, RelationDelta)` (the government quest's
  `Successful`, the news, `PlanetQuest.ItemForPlanetQuest.<n>` as a `TUselessItem`, the planet's
  `TextQuestId := -1`, its relation), `FinishPlanetQuestFailure` (`PublishQuestStatus`, the news,
  `ArchiveQuest`), `FinishPrisonQuestFailure` (out of prison, the planet or the pirates' main
  planet hostile). Besides them the quest changes the money (`ExportMoneyToPlayer`, capped at the
  close) and `GQuestVarExt_*` script variables (`ExportExternalParameters`, a queued script's own or
  `SharedScriptVariables`); a script's queued quest ends with `CompleteQueuedTextQuest`, which runs
  that script's turn code with `GQuestStatus`. A served prison term ends in the government
  (`LeavePrison`, already `gaLeavePrison`).
- Client: `TfPlanetQuest.OnOpen` notes the kind (`qsGovernment`, `qsPrison`, `qsScript`) and calls
  `CoopQuestStarted` (day, money, item ids); the `CompleteQuest*` routines note the outcome;
  `OnClose` sends `CoopSendQuestResult` (money got, the shared ext variables, the outcome,
  `CompleteOnFinish`, `SuccessRelationDelta`, the quest's days, the new item ids) before ParkNone.
  The command carries the day the quest began, and the host takes it on any later day; commands
  of that day that follow until the client's next snapshot are taken too (`TCoopPeer.ResultTurn`,
  the government's `gaLeavePrison` after a prison term).
- The client drops the snapshot that waits (`staledropped`) and every one that comes before the
  host's answer to the result, and shows "Итоги квеста переданы ведущему" over its screen until
  the next one. The host sets `NeedsSnapshot` after a result; `HostTick` now sends such snapshots
  also while the day waits for orders (`AwaitingOrders` inside `WaitForOrders`, main thread, the day
  published), as the galaxy stands before the day.
- Host, `MinigameResult`: money (`Human.Money + got`, not below 0), the shared variables, the outcome
  through the routines above as the active player, `ProcessQuestTimersAndOutcomes`, and the time debt
  `start day + quest days - CurrentTurn` (if more than it has, `TimeDebtFresh` False): the ranger
  gives orders again on the day the quest ended. Not carried: a queued script quest's sequel
  (`qsScript`: money and days only) and a death (`qoDeath`).
- Time debt in the network: `IsHumanBusy` keeps the day from waiting for it; the host leaves out the
  orders of a client in debt (`debtends` on the host); the client's End Turn is pressed for it on a
  planet or a station (`AutoEndTurn`; on the star map `StartOrderMode` did so already); the wait
  dialog adds "Рейнджер ещё занят квестом, осталось дней: N". A failed quest no longer offers to
  load the autosave in a network game.
- The host's own quest: the day does not go on meanwhile (the clients give orders and wait, the turn
  status shows the host busy, `parkedmask` bit 0). Its debt is sat out by the hot-seat loop of
  `TfPanelMain` End Turn ("sits out day N, nobody else can act"), each day through
  `AwaitRemoteOrders`, so every one waits for the clients.
- Autotest: `cheat questdays <n>` (the open quest's `AdvanceDays(n)`), `set <var> <value> + <value>`,
  `net:results`, `net:staledropped`, `net:parkedmask`, `net:debt`, `net:debtends`. Random choices
  often end a quest in 0-1 days, so the tests add days with the cheat.
- Runs (Win64, one PC): `net-questres-*.txt` (`20261201-110927-net`): the client's quest at Марс
  began on day 313 and took 7 days (failure, money 0); the host had played day 313 meanwhile, so the
  snapshot of day 314 was dropped, the host took the result on day 314 with time debt 6, the client
  loaded day 314 with its money and quest list as the quest left them, its End Turn was pressed on
  days 315-319 (the host left out its orders on 314-319) and day 320 waited for its own orders.
  `net-hostquest-*.txt` (`20261201-111206-net`): the host's quest began on day 312 and ran no day
  while the client waited; with 3 quest days its End Turn sat out days 312-314, each waiting for the
  client's orders, and it was back at its orders on day 315.
- Not yet run: a quest that changes money or ext variables over the network (both random runs failed
  with no money change), a prison quest, a client's result while the host waits for another
  client's orders.

### Planetary battles in a network game (2026-12-01, checklist `p5-robots`, network part)

DECISIONS.md, 2026-12-01. No protocol change: `ckMinigameResult` gets minigame `mgPlanetBattle` (2).

- Government battle on a client (`TfGov.OnOpen`, `PendingTransition` 1): `CoopBattleStarted` before
  the memory snapshot parks it (`ParkBattle`) and notes its items; after `FRun` the screen reopens
  and applies the outcome with `FinishGovernmentPlanetBattle(Map, Difficulty, Mode, Statistics,
  Money)` (`fGov`, shared with the host: money, relation, the reward of a win and its
  `PlayerFinishesPlanetaryBattle` event, `PlanetBattleHistory`, `LastPlanetBattleTurn`,
  `PlanetBattles`). The screen keeps the sounds, the choices, the robot completion data and the
  achievement. `CoopSendBattleResult` sends the command (location, `pbGovernment`, map,
  difficulty 1-3, mode 2 lost / 3 won / 4 cancelled, six statistics, the client's money got, new
  item ids) and unparks; mode 0 and 1 (left) only unpark (`CoopBattleLeft`).
- After a result the client waits as after a quest (`NoteResultSent`, text `Coop.BattleResultSent`
  "Итоги боя переданы ведущему"), but on the government screen, which is not at rest: the snapshot
  that comes only clears the wait and loads when the ranger is back on the planet.
- Host: validates the planet, the kind, the map (exists, not the Terron's), difficulty and mode,
  then runs the same routine as the client's human. Its money is its own; the log line names the
  client's when it differs (`(31340 at the client)`: the host's galaxy was two days later).
- While the ranger fights, the host plays days (the park), so the government screen's next
  commands (its dialogue steps when it reopens) are of an older day. `Peer.ResultTurn` now stays
  until the client acknowledges a snapshot (`HostAck`), not until the host sends one: in the first
  run the snapshot went out between the result and the next dialogue step, and the step was refused
  ("made on day 306, the host is on day 308").
- Host's own battles, script battles (`TryRunQueuedPlanetaryBattle`) and the host's Terron battle
  park around `FRun` (`CoopBattleStarted`/`CoopBattleLeft`). Not carried: a script battle's result on
  a client (its script's sequel runs there only, as for script quests) and the Terron battle of a
  client (the end of a network film starts no day-end screen, and the host starts it only for its
  own ranger).
- Test aid: `cheat battleresult <2|3|4>` (`Robot.RobotTestResult`): while no battle engine is
  loaded, `FRun` ends with that mode and made-up statistics (95 s, robots 7/5, turrets 2/3). Autotest:
  `govanswer battle|battlenone|battlehelp|battlebomb|leavebattle`, field `wins` (`PlanetBattles`).
- Run `net-battle-*.txt` (`--coop-test-battles`, Win64, one PC, `20261201-114758-net`): the client
  lost on Training.cmap with reinforcements, won on map 21 without support and cancelled on map 49
  with bombardment; the host took all three (money 940, 31390, 0) on later days than the client's
  306-307, took the dialogue steps after them, and the client loaded the host's galaxy on the
  planet with 3 battles and 1 win, fingerprints matching, no refusals. Again with the parking of
  script and Terron battles built in: `20261201-115253-net` passed; `net-questres` and `net-gov` (the
  changed `ResultTurn` rule) pass too (`20261201-115433-net`, `20261201-120038-net`).

### Real battles on a client, the client's Terron battle (2026-12-02, checklist `p5-robots`)

DECISIONS.md, 2026-12-02. Protocol version 23.

- While a battle runs, the game's thread stays in `TRobotHostSession.Run` (or `FRun`'s test hold)
  and the galaxy is in the memory snapshot (`SaveGameToMemorySnapshot` sets `Galaxy := nil`).
  The network's reader thread keeps reading, but nothing took the messages until the battle
  ended: with the host playing days (the client parked), a 20-minute battle would pile up a
  snapshot of 0.5-0.9 MB per day. Now `Robot.RobotBattleIdleHook` is called about every 50 ms
  from the session's housekeeping and from the test hold (`RobotBattleWait`); `CoopSession`'s
  `BattleIdle` takes a client's messages there. None of a client's handlers needs the galaxy
  (a snapshot replaces the pending one, a film the pending film, turn status, chat, command
  answers). The host takes nothing during its own battle: its handlers need the galaxy, and its
  clients wait for it anyway. Autotest value `net:battlesnapshots` (client).
- `CoopBattleStarted` returns when `Galaxy = nil`. The star map called it after
  `SaveGameToMemorySnapshot`, so a Terron battle never parked anyone (the host's own included,
  since 2026-12-01): first run of `net-terron` (`20261202-113300-net`) fought the battle, sent
  no result, and the client took off by itself. It is now called before the snapshot, as in
  `fGov`. The script battle (`TryRunQueuedPlanetaryBattle`) takes no snapshot, so its call works.
- Client's Terron battle: when a day docks its ranger with the Terron, the host does nothing
  (the end of the docking film starts the battle only for the local ranger). On the client,
  `CoopTerronBattleDue` (docked with `TerronShip`, not taking off, not doomed, not parked or
  waiting for a result) makes the star map start it: at the end of the network film
  (`TfStarMap` network branch, `PlanetBattleState := 1`) or in `OnOpen` for a snapshot loaded
  without a film. `PlayerScreen` (`CoopHotSeat`) now gives the star map for a ranger docked with
  the Terron (it gave `screenRuinsTalk`).
- The record, the Terron's destruction (win) or the closed landing (otherwise) and the takeoff
  are `FinishTerronPlanetBattle(MapId, Mode, Statistics)` in `fStarMap`, shared by the star map
  and the host; the completion data and the `IRONMAN` achievement stay with the star map. Mode
  `RobotBattleFailed` is the former state 5 (engine failed, another try declined: no record).
- The result is `ckMinigameResult`/`mgPlanetBattle` with `pbTerron` (2), difficulty 1 and the new
  location kind `LocationShip` (4: docked with a ship that is no station; `WriteLocation` used
  to write the star's space for it, which `ReadLocation` refused). The host checks that the
  human is docked with the Terron and the map is the Terron's; if another human's win has
  already doomed the Terron, it only orders the takeoff.
- After the result the client's star map reopens and waits as after the arcade
  (`ResultWait`). The host's snapshot has the ranger docked with `soTakeoff` (the host orders it,
  as the original computes the day right after the battle); `CoopTerronTakeoffDue` then makes
  `StartOrderMode` end the turn by itself, and the takeoff day follows.
- Loading a snapshot with the ranger docked with the Terron crashed the client
  (`TfGameLoad.OnClose`, the music choice read `CurrentPlanet` of a non-station docking, nil at
  the Terron; single play never loads there). It plays space music now.
- Runs (Win64, one PC, hidden, real engine, surrendered):
  `net-realbattle-*.txt` (`20261202-111914-net`, `--coop-test-battles`): the client's government
  battle (Training.cmap, 19 s): 7 snapshots taken during it, the host on later days took the
  result, the client loaded the host's galaxy with 1 battle and 0 wins, fingerprints matching, no
  refusals. `net-terron-*.txt` (`20261202-115313-net`, `--coop-test-terron` on the host): the
  client docked on day 325, fought Terron.cmap for 18 s, the host recorded it on day 331, the
  client's turn ended by itself, the ranger took off, the Terron stayed, every snapshot matching.
- The main menu's "won/total" (`TfLoadRobot.GetCompletionSummary`) counts the maps with a
  record in `robotcomplate.dat` of the profile (CRC32, then pairs score/level per map id; only
  maps with `Group > -1`). A win writes it where the battle was played: the government screen
  (level 2 at difficulty 1, else 1), the Terron's star map (level 2) and the menu's own list;
  a script's battle (`StartRobots`) writes nothing, as in the original. In a network game the
  client that played the battle records it in its own profile; the host repeating the result
  (`CoopCommands`) writes nothing. Autotest value `menuwins` (the "won").
- Playtest scripts (the user plays the battle, the script plays the rest and checks it):
  `manual-win-gov.txt`, `manual-win-script.txt` (single play, `autotest.ps1 -Visible`),
  `net-manual-gov-*.txt`, `net-manual-terron-*.txt` (`run-net.ps1 -Visible -ClientSound`: the
  client's battle opens over the right window, with the sound on the client).
  Played by the user: `manual-win-gov.txt` (`20261202-130554`, Win64, single play) PASSED: the
  government battle won in robot_host, one battle and one win in the history, back at the
  government screen, the main menu's "won" 0 -> 1.
  `manual-win-script.txt` (`20261202-154015`) PASSED: PC_pla14's `Mansion (H).cmap` won (about
  20 minutes), the script got `GRobotStatus` 2, the main menu's "won" unchanged.
  `net-manual-gov-*.txt` (`20261202-160909-net`) PASSED: the client's government battle
  (Training.cmap) won in 328 s; meanwhile the scripted host played days 311-422 alone and the
  client took 113 snapshots in the battle, keeping only the newest; the host repeated the win
  (money 31240, robots 13/12), the client's main menu "won" 0 -> 1, the host's 0, every
  fingerprint matching, no refusals. The client's quest deadlines moved on by 113 days.
- The client's Terron WIN, automated instead of a playtest: `net-terronwin-*.txt`
  (`20261202-162156-net`, a test battle: `cheat battleresult 3`, held 8 s). The client records
  the win (its main menu's "won" 0 -> 1: Terron.cmap is in the menu's list), the host repeats it
  ("won ... the ranger takes off"), the Terron is gone on both copies (autotest value `terron`:
  0 none, 1 there, 2 doomed) and every later snapshot matches; the host's menu stays 0. The
  real engine's win itself was played in `manual-win-gov` and `net-manual-gov`.
  The Terron client scripts first asserted `battles` right after `net:results`, which raced the
  load of the host's snapshot ("no galaxy"); they wait for it now.
- Test aid `cheat battlemap <file>` (`Robot.RobotTestMap`): `FRun` plays every real battle on
  that map instead (the playtest scripts use `Training.cmap`, the easiest); the result goes where
  the battle's own would. Dry run `20261202-160325-net`: the client's Terron battle played on
  Training.cmap, the host took it as the Terron's ("map 17").
- Not done: in hot-seat a human docked with the Terron during another human's day gets no battle
  at its turn (the star map now, the station talk before); the host's own battle still holds
  the clients (DECISIONS.md, 2026-12-01); a script battle's result on a client: next section
  (`p6-owner`).

### Script owners and a client's script battle (2026-12-02, checklist `p6-owner`)

DECISIONS.md, 2026-12-02. Protocol version 24.

- Where scripts start: `TryStartScriptInstanceFromTemplate` (from `RunGlobalScriptsForContext`
  0 new game, 1 take-off, 2 jump, 3 arrival; `TryStartScriptByName` from dialogues and cheats) and
  `TryRestartScript`. A template has one instance per galaxy (`ActiveScriptIndex`), and the
  original's script code reads "the player" everywhere (`Player()` = `GetPlayer`, 314 uses in
  `aScriptFun`). Turn code runs in `TGalaxy.NextDay` (the galaxy half of the day, on the turn
  thread during the film), at the take-off (`fHangar`, `fPlanetNO`, `fPanelRuins`: not on a
  network client, whose end of turn passes), at a hole's jump (`fStarMap`) and after a request
  (`CompleteQueued*`). Before this a client's quest script ran in the host's days with the host's
  ranger as its player: PC_pla14 given to a client would have asked for its battle when the
  HOST landed on the quest planet, and the host would have played it.
- `TScript.CoopOwner` (a `TPlayer`, nil: the galaxy's): `GetPlayer` at the start, kept by a
  restart, nil for every script a new galaxy starts (`ScriptsStartUnowned`, set for the whole
  generation routine of `fGameSettings`): MS_Begin, MS_SB1, MS_Blazer, MS_Keller and MS_Terron are
  started by `ScriptRun` from script code about 1.5 s into the generation (log "Script MS_Begin
  started for ..."), the global scripts of context 0 (PC_part0..7, PC_final, PC_fem_rangers,
  PC_destroyer) at its end. Cleared when its human leaves `HumanPlayers` (`TGalaxy.RemoveHuman`).
  A first try that set the flag only around the context-0 run left MS_Begin to the first human,
  and the client got none of the start script's dialogues (`net-dialog`, `net-station` failed).
  Every start is logged ("Script X started for <human>" or "for the whole galaxy").
- Running as the owner: `Globals.CoopScriptPlayer` (a thread variable) with the interlocked
  counter `CoopScriptPlayerUsers`; `GetPlayer` and the message routines without a player argument
  (`ActivePlayerMessages`: `AddOrUpdatePlayerBubble`, `FindPlayerBubbleByKey`, ...) honour it, and
  only read the thread variable while the counter is above 0. `EnterScriptOwner`/
  `LeaveScriptOwner` around `TScript.RunTurnCode`, `RunShipState` and the cancellation of an ended
  script's bubbles in `NextDay`; nothing when the owner is the active player (one human: never).
  `ScriptUiMuted` also mutes the UI functions then (logged "the script runs for X, who is not the
  active player").
- Dialogues: `CoopCallDialog` (no dialogue, `ScriptDialogIndex` -1) and `CoopRunDialogCode`
  (nothing: no overrides, injections) for a script owned by another human (`ScriptOwnedByOther`).
  A network client's traces and the host's replay (the client's human active) agree on it.
- Requests: `ScriptRequestIsLocal(Script)` (no owner, or the owner is the active player).
  `HasPendingScriptRequests` counts only such requests, and `TryShowQueuedArcadeBattle`,
  `TryShowQueuedTextQuest`, `TryRunQueuedPlanetaryBattle`, `TryShowQueuedVideo` move the first such
  one to the front of its queue (each queue has its own record: `QueuedRequestScript`).
  `TryDispatchResumingScriptRequest` skips another human's resuming script. `ExtremalTakeOff` and
  `ForceNextDay` note the human (`ScriptTakeoffHuman`, `ScriptEndTurnHuman`) and are dispatched at
  that human's turn; for a network client's ranger on the host `ExtremalTakeOff` orders its
  take-off at once (`Galaxy.IsRemoteHuman`) and `ForceNextDay` is left out (logged).
- Co-op save block, after the hyperspace flags (`SaveScriptOwners`/`LoadScriptOwners`, read only
  when the buffer goes on): u16 script count, u32 owner ship id per script (0 none), u16 count of
  waiting script planetary battles, each i32 script index (-1 none), wide strings map, start,
  success, failure and place texts. Loading replaces `QueuedPlanetaryBattles`. So a snapshot
  carries a client's battle to it, and a hot-seat save keeps a battle that waits for its human.
- Client (`TryRunQueuedPlanetaryBattle`): parked as before; after `FRun` it sends
  `ckMinigameResult`/`mgPlanetBattle` with `pbScript` (3): the difficulty field is the script's
  index in `Galaxy.Scripts`, the map id `RobotMapIdByFile(MapName)` (`Mansion (H).cmap` is 72; -1 if
  not in the list), the mode as `FRun` gave it (2, 3, 4; -1 when the engine failed and the player
  declined another try is sent as 2, as single play counts it lost; -1 with "again" is sent as -1
  and the next snapshot brings the request back). It drops its own request and waits for the
  host's snapshot (`NoteResultSent`). `LastScriptBattleStatus` is what it sent (autotest).
- Host (`ScriptBattleResult`, `CoopCommands`): the script index must name a script with a
  planetary battle waiting, owned by the sender, on the same map; mode -1 changes nothing.
  Otherwise `CompleteScriptPlanetaryBattle(Request, Status)` (the request out of the queue,
  `GRobotStatus` 2 won / 3 failed, the turn code) runs while the client's human is the active
  player (as every command), then `ResumingScript` is cleared. Text quests, arcade battles and
  videos the sequel queues are logged as not carried.
- Autotest values `scriptowner:<script>` (the owner's number, 0 the galaxy's, -1 not running),
  `scriptbattles` (`QueuedPlanetaryBattles.Count`).
- Run `net-scriptbattle-*.txt` (Win64, one PC, `20261202-173428-net`): the client landed at its
  government's planet, the host started PC_pla14 for it on day 306 (owner 2), set its start day
  and, after the client's orders to land at uninhabited planet 13, its quest planet. The host's
  day ran the turn code as the client's ranger, landed there, and queued `Mansion (H).cmap`; the
  host did not play it. The snapshot carried it, the client fought it on day 311 (test battle,
  lost, 3 s, parked), sent kind 3 / map 72 / script 16 / mode 2; the host resumed the script (GRobotStatus 3:
  "ExtremalTakeOff for <client>: take-off ordered"), the script ended, the client's ranger took
  off with its next orders, every fingerprint matching. One refusal is expected: the cheat starts
  the script on the host only, and the client's planet screen sent its scripts' steps with one
  script fewer before the next snapshot. `solo-battle-script.txt` still passes
  (`20261202-172528-autotest-solo-battle-script`).
- Regressions after the change (one PC, Win64): `net-dialog`, `net-station` (after the MS_* fix),
  `net-gov`, `net-questres`, `net-battle`, `net-terronwin`, `net-arcade`, `separate`,
  `solo-battle-gov`, `solo-battle-script` passed. `net-soak` (4 players) was stopped at day 348 by
  the machine running out of memory; up to then all 144 snapshots of the 3 clients matched.
- Not done: text quests (done 2026-12-03, next section), arcade battles and videos a client's script asks for in the host's day
  (they wait unshown on the host); the UI functions of a client's script in the host's day are
  muted, so the client does not see them either; a client's own take-off does not run the
  scripts' turn code on the host (as before); one instance per human of the galaxy's scripts
  (the tutorial) and the review of which scripts are shared (`p6-review`); a hot-seat run with a
  battle waiting for the other human.

### The story scripts (2026-12-08, for `p6-review`)

- The game argument `savemergedcfg` writes `Main.txt`, `Lang.txt` and `CacheData.txt` (UTF-16)
  into the GAME folder (`--game-dir`); move them out at once (done into
  `runs\20261208-012220-autotest-smoke\cfgdump`). `Main.txt` block `Script` lists 40 templates
  (`name=1,Script.<name>`, the file is `data\Script\<name>.scr` in CacheData): MS_Begin,
  MS_Blazer, MS_Keller, MS_PB, MS_SB1, MS_SB2, MS_Terron, PC_destroyer, PC_fem_rangers,
  PC_final, PC_part0..7, PC_pla01..21, test (no texts). Their texts are `Lang.txt` block
  `Script.<name>` (numbered lines, about 350 000 characters in Russian).
- What the texts show: MS_Begin the start and the ranger centre's welcome; MS_SB1/MS_SB2 the
  science base's briefings on the Dominators (MS_SB2 after a new rank); MS_PB a bar tale of their
  origin for money; MS_Blazer, MS_Keller, MS_Terron talks with the three bosses (Blazer
  reprogrammed into self-destruction, Keller's research talks, also as a pirate baron's partner,
  Terron hacked with "Сабмодем" or the ranger converted); PC_part0..7 the pirate career (offer,
  prison, double agent of the ranger centre, Ataman, Шу's centre, baron, the Coalition destroyed
  or the clan destroyed); PC_final the victory over the last boss (concert, retire or go on, a
  pirate baron's planets); PC_fem_rangers the secret women's corps (cloning, the pirates'
  coordination centre); PC_destroyer a holocrystal decoded at a science base, then the hull
  "Тень империи" sold for nodes; PC_pla01..21 a ruler's special task given in return for
  his support (quests, battles PC_pla14/19/20, text quests PC_pla03/13).
- Who starts whom (`scripts.pkg`: zlib streams at each `78 xx` header; names in the inflated
  bytes without zeros): only PC_part6 names PC_pla01..21, so the rulers' tasks belong to the
  pirate line's step 6; MS_Begin names MS_SB1 (`MS_Begin_GoSB`), MS_PB and MS_SB2 name
  MS_SB1_DialogOk (they follow the first briefing).

### Start scripts for each human (2026-12-08, first step of the team story lines)

DECISIONS.md, 2026-12-08 "Each human has their own start scripts". Protocol version 31.

- `Main.dat` block `BV.OnStart.0DayScripts` holds the start code
  (`ScriptRun(ShipStar(Player()),GetShipPlanet(Player()),'MS_Begin')`, `'MS_SB1'`, MS_Blazer,
  MS_Keller, MS_Terron). `TGalaxy.RunConfigOnStartHandlers` runs it during generation (thread
  `generation#10`, fGameSettings), when every human is at its home planet.
- A template has one instance per galaxy in the original: `TScriptTemplUnit.ActiveScriptIndex`.
  `SF_ScriptRun` compares the template's `FileName` (`Script.MS_Begin`) with the bare name, so it
  never matches and always starts a new instance; `aScriptFun` reads ActiveScriptIndex in six
  places (IsScriptActive, GetValueFromScript, RunFunctionFromScript, AddDialogOverride,
  AddDialogInject, InjectAnswer). These now use `ActiveScriptIndexOf`: for a per-human template
  the instance of the human `GetPlayer` (or without an owner).
- A script binds ships of its groups when it loads (`CollectScriptCandidateShips`); a ship had one
  `ScriptShip`, and a station already bound is skipped. With none left, `GenerateShipForScriptGroup`
  looped forever for a station (kind 8: it tries to make one); it now refuses kinds outside
  htRanger..htTranclucator with a warning. MS_Begin binds the ranger centre, the science base and
  the medical centre of the start star; human 1's MS_SB1 had taken the science base. A ship now
  holds one binding per human for the per-human scripts (`TShip.CoopExtraScriptShips`); the
  property `ScriptShip` returns the binding of `GetPlayer`, so each human's station dialogue is
  their own script's (fRuinsTalk reads `DockedTo.ScriptShip`).
- The scripts' global variables (`SharedScriptVariables`, e.g. `MS_Begin_FirstOk`: 0 before the
  start dialogue, 2 after it; `MS_Begin_GoSB`, `MS_SB1_DialogOk`) were one set: human 2's
  ranger centre showed the usual menu once human 1 had done its dialogue. Variables named
  `MS_Begin_*`, `MS_SB1_*`, `MS_SB2_*`, `MS_PB_*` now have a set per human
  (`TPlayer.CoopScriptVars`); `SwitchPerHumanScriptVariables` swaps them in on SetPlayer,
  SetActivePlayer, EnterScriptPlayer and LeaveScriptOwner. Saved at the end of the co-op block
  (holder's index + 1, then for each human a flag and its set).
- Second human's MS_Begin init runs with `ScriptUiMuted` (as any script run as a non-active
  human): its Tips and similar UI calls are not shown.
- Autotest: `scriptvar:<script>@<n>.<var>` and `cheat scriptvar <script>@<n> ...` reach human n's
  instance of a per-human script; without `@` the active player's.

### The team's journal (2026-12-08, step 2 of the team lines)

DECISIONS.md, 2026-12-08 "The team's journal". Protocol version 31 (the same save block).

- The original has no quest log of the story lines. The journal screen (`TfJournal`, F1) shows
  the player's notes (`JournalRecords`) and news (`NewsEntries`); no script of `scripts.pkg`
  calls `AddJournalRecord` (all 50 streams checked). Government quests (`TRanger.Quests`) are
  shown only at the planets. A line's course is seen only in its dialogues.
- A dialogue's texts come from the script functions `DText` (replaces the text) and `DAddText`
  (appends) in the message code; the answers from `DAnswer` in each answer's `AnswerCode`
  (`BuildDialogAnswer`), its argument the shown text, or a keyword with `~` and the text
  (`planet~Приступим прямо сейчас.`, `hangar~`, `exit`...). A chosen answer runs
  `TScript.ExecuteDialogAnswer(Index)` on every screen, keyword answers of the government too
  (fGov `RunScriptAnswer*` -> `CoopExecuteDialogAnswer`).
- Their arguments are computed also while the host repeats a client's dialogue
  (`ScriptReplayActive`), only the screen part is skipped; so `CoopTeamJournal` records there:
  the host's galaxy gets the client's talks, the snapshots carry them (checked in
  `net-scriptdialogquest`: two talks of the client's PC_pla03, the same on both copies).
- Journal screen layout (1024x768): `ButJournal` 331,598 92x42, `ButNews` 412,603 97x45,
  `ButFormClose` 686,598, `AddRecord` 67x21 (its caption is a label, so its images take any
  text). The new `ButTeam` (a copy of AddRecord, caption `Coop.TeamTab`) sits at 554,603.
- Save: at the end of the co-op block, after the per-human script variables: i32 count, each
  wide-Z template, byte leader (index in HumanPlayers + 1), i32 turn, wide-Z place, wide-Z text.
- Autotest values `teamlog`, `teamlog:<text in the script's name>`, `teamlogby:<n>`; command
  `teamjournal` logs the records.
- `net-keller` failed once (run 20261208-131526-net, not reproduced in the next run): the
  client's order "hole (5)" became "follow (848)" during day 303 on the host, so the ranger
  never reached Keller's hole; the test waits for the arcade until its timeout. Unexplained.

### Taking over a team line (2026-12-08, step 3 of the team lines)

DECISIONS.md, 2026-12-08 "A teammate takes a line's lead over by talking".

- The screens ask the scripts for dialogues as the ACTIVE player: `TScript.RunDialogCode` (the
  block that adds `AddDialogOverride`/`AddDialogInject`, e.g. `if(GetShipPlanet(Player())==
  PlanetNew)`) and the dialogues' code run without `EnterScriptOwner`; only the turn code and the
  ships' state code run as the owner. So a teammate's own position and hold decide what a line's
  script offers it. Before step 3, `CoopCallDialog`/`CoopRunDialogCode` (fGov, fRuinsTalk) left
  another human's script out, but the ship talk (fTalk `BuildStandardChoices`, `CodeMsgOut`)
  called the scripts directly, with no owner check.
- Every shown message of a script dialogue goes through `TScript.CallDialogMessage` (fGov, fRuinsTalk,
  fTalk, and the host's repetition of a client's steps): `TakeOverScriptLead` there. The gate is
  `ScriptDialoguesOffered` in CoopDialogs' two wrappers and in fTalk's two places.
- Quest items of the team scripts (`CreateQuestItem` + `LinkItemToScript`, unpacked `scripts.pkg`;
  NoDrop = `NoDropItem(x,1)`, cannot be thrown out): PC_destroyer AncientCrystal; PC_fem_rangers
  HybridDroid, BeaconContainer; PC_part1 MemoryModule (NoDrop); PC_part2 Stukach_Capsule; PC_part3
  SuperBeacon; PC_pla04 ItemBomb; PC_pla07 ItemRecords; PC_pla11 AnimalCase, GoldStatue (NoDrop at
  times); PC_pla13 Disk; PC_pla16 SecretArchive (NoDrop); PC_pla21 AmuletPiece1..3. They check it
  with `ItemIn(item, Player())` and take it with `FindItemInShip(Player(), item)`. PC_pla12 counts
  goods (`GoodsCount(Player(), t_Food / t_Technics)`) into its own variables; PC_pla06 takes Dominator
  items (`ItemOwner == Kling`) and PC_pla08 unused equipment the player chooses from its own hold;
  neither is a quest item.
- `TScriptItem.Item` is nil once the item is destroyed (`TItem.Destroy`); `ScriptItemHolder` looks
  in each human's `Inventory`, `Artefacts` and `StorageEntries`.
- Autotest: value `scriptitem:<script>.<item>` (the human holding it, 0 elsewhere, -1 gone), cheat
  `scriptowner <script> <human>`; tests `team-takeover.txt` (hot-seat) and `net-takeover-*.txt`.
  The data disk is made by setting `quest_status 1` and the shared `GQuestStatus 2` (and
  `max_days`, else the task fails the next day): the next day's turn code puts it into the
  leader's hold.

### A team line's condition (2026-12-08, after step 3)

DECISIONS.md, 2026-12-08 "No leader to tell, no hint; a line only for a human who meets its
condition".

- The pirate career's scripts (unpacked `scripts.pkg`) start with `if(GetShipPirateRank(Player())<N)
  GRun();` (PC_part1: `==0`, PC_part7 also `!PirateWin()`), offer their step at a pirate base when
  `GetShipPirateRank(Player())==N-1` and the rank points are reached (PC_part1, PC_part6 and
  PC_part7 also `ShipInPirateClan(Player())`), and raise the rank with
  `while (GetShipPirateRank(Player())<N) RaisePirateRank(Player())` when it is done. PC_part0 offers
  the clan (`ShipJoinsClan`, a hull into the base's storage) to a ranger not in it
  (`!ShipInPirateClan`, `StatusPlayer()==-1`) and ends itself (`ShipOut`) in its turn code once its
  `Player()` is in the clan. PC_part6's own dialogues at its ruler need rank 5.
- The rulers' tasks PC_pla* check no rank or clan: PC_pla13 offers itself to whoever is at its
  planet with `request_dialog` set, and takes the disk from whoever has it (`ItemIn(Disk,Player())`).
- `ShipInPirateClan(Player())` reads `TPlayer.PirateClanReal`, another ship's `OwnerId = oiPirate`;
  the rank is `TNormalShip.PirateRank`. Autotest cheats `pirateclan <human>`, `piraterank <human> <n>`.
- The scripts of context 0 a new galaxy starts are unowned (`ScriptsStartUnowned`); their turn
  code ran as the active human (`GetPlayer` without `CoopScriptPlayer`). `TakeOverScriptLead` now
  gives a claimable one (`CoopTeamLineClaimable`) to the first human it shows a dialogue to (log
  "<script>: <human> takes the lead (the first)"); `ScriptDialoguesOffered` checks the condition
  for an unowned team line and for another human's.
- Tests: `team-takeover.txt` (a human outside the clan and a pirate of rank 4 get no dialogue of
  PC_pla13, a pirate of rank 5 takes it unowned), `net-takeover-*.txt` (the client a pirate of
  rank 5).
- PC_part0 per human (DECISIONS.md "Every human may join the pirates"): a template's condition
  code (`ConditionCode`, PC_part0's `if(!ShipInPirateClan(Player())) GRun();`) runs at every
  `RunGlobalScriptsForContext` (0 new galaxy, 1 take-off, 2 jump, 3 arrival) while the template
  has no running instance (`CollectInactiveScriptTemplates`), so the original restarts the offer
  for a ranger that left the clan. A per-human template counts as inactive for a human without its
  own instance. fGameSettings now runs context 0 again for each further human with
  `ScriptStartPerHumanPass` (only per-human templates; log "Script PC_part0 started for ...").
- The offer's inject needs `StatusPlayer()==-1`: `GetDominantCareer` = rcPirate, the largest of
  `TRanger.CareerStatus` (trader wins a tie, then pirate). Its answers: the inject "Вступить в
  братство пиратов" -> message 9 "...ты уверен...?" -> "Да, уверен!" (`ShipJoinsClan`, the hull
  `CreateHull(2, 100+150*tech, tech, 2)` at half price into `GetPlayer`'s storage at the base) or
  "Ой! Начальник...". Autotest: cheat `career <human> <trader|pirate|warrior>`, value `pirateclan`.
- In hot-seat, the turn message box of the next human may stand over the previous human's station
  screen (the offer text with the other's name); it is rebuilt once the box is closed.

### Endings and PC_final (2026-12-08, step 4)

DECISIONS.md, 2026-12-08 "Endings one human chooses; a victory scene for each". Protocol 32.

- `SF_EndGame(n)`: `GameEndReason := n`, `RequestedScreenId := screenGameEnd`, the current screen
  closed; without an argument the credits. `fGameEnd.OnOpen` records the result for the menu's
  scores (`ScoreScreen.RecordPlayerResult`), shows the pictures by reason (5..18 the pirates' and
  the Coalition's, 15 retired, 16/17 a post, 18 the pirates' fishing) and disables Load above 4;
  its Continue frees the galaxy and goes to the scores (reason <= 4) or the credits.
- Who calls EndGame (unpacked `scripts.pkg`): PC_final (5/6/11/13 the clan's leader or
  "Наливай", 7, 9/10 and 16/17 after the concert, 13/14 at the pirate base's retirement, 15 the
  retirement at the ranger centre, 18), PC_part6 (8, an honourable ataman), PC_part7 (11/12, the
  Coalition destroyed). The Terron's conversion is MS_Terron's answer `exit_end`: `SF_DAnswer`
  sets `GameEndReason := gerTerronConversion` (4) when it builds the answer, and the star map
  opens the game end screen when it opens next (`fStarMap` OnOpen and the resume after a film).
- PC_final's victory at a ranger centre: with `DomiksDefeated()` (the Blazer, Keller and Terron
  series resolved: `TGalaxy.*SeriesResolvedTurn <> 0`) and no `PirateWin()`, docking adds the
  override `DialogRCWin1` (message 9): "Благодарю за доверие!..." -> message 14 -> the concert
  (`restart~`, domic_win_choice 1, the video, the game goes on), "...Я ухожу в отставку." -> message
  15 -> the concert (domic_win_choice 2, `StartVideo('data/outro.vdo')`); its turn code, run when
  the video ends (`CompleteQueuedVideo`: `GVideoStatus` 2 or 3), calls EndGame(15). A key or click
  stops the video (`TfRuinsTalk.StopScriptVideo`, status 2); the test copy has no xvidcore.dll, so
  the video fails to open and completes at once (status 3).
- The host repeating a client's dialogue leaves StartVideo out (`ScriptUiMuted`), so the client's
  EndGame runs only on its copy: it sends `ckGameEnd`.
- `CoopEndings`: `CoopEndGame` (from SF_EndGame, the Terron's conversion, autotest cheat
  `endgame <n> [world]`), `CoopApplyEnding`, `CoopContinueAfterEnding`. The host's day loop
  (`TfPanelMain.EndTurnClicked`) sits out the days while its human is busy; the panel's status
  timer presses End Turn for an ended human (not on a client, not on a host without a connected
  client). `ApplyRemoteCommands` recomputes who owes orders while the day waits (a client's ending
  arrives then). Autotest: cheat `domiksdefeated`, values `ended <human>`, `gameover`, `videos`.
- A port bug found on the way: closing the game after a popup shown on the game end screen
  crashed in `TfPopUpController.Destroy` (its MessageLoop a screen freed before it). Globals now
  frees the popups before the screens.

### A team line's rewards (2026-12-08, checklist `p6-teamranks`)

DECISIONS.md, 2026-12-08 "A team line's pirate rank is the team's". No protocol change.

- What the team lines' scripts give the human they run for (unpacked `scripts.pkg`, the bytes
  without zeros): pirate rank `while (GetShipPirateRank(Player())<N){RaisePirateRank(Player());}`
  (PC_part1 to 1, also when the rank is bought for `money_for_rank` at a pirate base, text 126;
  PC_part2 to 2, PC_part4 to 4, PC_part7 to 7; PC_part5 and PC_fem_rangers raise another ship,
  `quest_ship`); money `ShipMoney(Player(),ShipMoney(Player())+X)` (PC_part2 `money_offer`,
  PC_part4/5 `temp_money`, PC_pla16 `reward_money`); items `AddItemToShip(Player(),...)` (PC_part1
  a micromodule of three, PC_part2, PC_part4, PC_pla07/11/13/16); relations
  `RelationToRanger(planet or ship, Player(), value)`. A ruler's task ends with
  `array_quest_statuses[script_num]=2`, PC_part6's shared array.
- A human's `PirateRank` (`TNormalShip`, `TShipRank` 0..7) is set only by `SF_RaisePirateRank`
  (the script function; with a second argument it sets that rank), the load and the autotest cheat
  `piraterank`; NPC pirates take a random rank up to `HighestHumanPirateRank` (aPirate). Clan
  membership `TPlayer.PirateClanReal` only by `SF_ShipJoinsClan` (for `GetPlayer`, the script's
  `Player()`).
- `CoopShareTeamPirateRank` (CoopTeamJournal), called from both script functions when their ship is
  a human: every human in the clan, not ended, below the highest human rank is raised to it (log
  "<human>: the team's pirate rank N (was M)"). On a network client its own dialogue runs it too,
  and the host's repetition of the dialogue gives the same result.
- Autotest: cheat `raisepiraterank <human>` (calls `SF_RaisePirateRank` as the human, as a step
  does), value `piraterank <human>`. Runs (Win64, one PC): `team-rank.txt`
  (`20261208-232422-autotest-team-rank`), `net-pirateoffer-*.txt` (`20261208-232807-net`);
  regressions `pirate-offer`, `team-takeover`, `net-takeover` passed.

### Government quests per human (2026-12-09, checklist `p6-gov`)

No protocol change. What a government's quest keeps per human, checked again for this item
(most of it since stage 1, see the p1-logic notes further on):

- The quest list `TRanger.Quests` and the history `TPlayer.OldQuests` (saved per human), the
  relations it changes (`SetRelationLevelToRanger(Self)`), the failure news, status bubbles and
  archive (`ProcessQuestTimersAndOutcomes`, `ProcessShipDestructionQuests`, `PublishQuestStatus`
  for its owner), the cowardice award (its own history), the quest targets
  (`RefreshPlayerQuestTargets` for every human), the offer (`GenerateQuestOffer` on the human,
  never to kill or guard another human; the text quest lock of `p5-lock`), taking, closing and
  turning in on a client (`CoopCommands` `gaAcceptQuest`, `gaCloseQuest`, `gaTurnInQuest`, the
  host repeats them as that human). A kill quest is done whoever kills the ship, as in the
  original; two humans with the same target both succeed.
- Fixed now (`aRanger.ProcessQuestTimersAndOutcomes`): a guard quest (`qtDefendSystem`,
  `qtDefendShip`) held to its day posted its news to the active player's bubbles with the
  active player's name (`GetPlayer.Name`); in hot-seat the day is computed while the last human
  of the round is active, on a network host while the host's human is. Now a human's quest posts
  to that human with its name (an AI ranger's as the original). The text quest spared on its day
  while "the player" plays it on its planet checked the active player for any ranger; for a human
  it is now only that human.
- Done in `p6-ratings`: the achievements `POSTMAN` and `GUARD` go to the quest's human
  ("Achievements per human"), the event `PlayerFinishesQuest` is about it, and `<Player>` in the
  news names it ("<Player> in texts made in the day").
- Autotest: cheat `govquest <human> <days>` (a guard quest of its star from the government that
  `land gov` lands at, through `TakeGovernmentQuest`), values `questsdone <human>` (quests done,
  not turned in) and `questnews <human>` (galaxy news in its messages naming the highlighted
  planet of any human's quest). Run `gov-quest.txt` (`20261209-011316-autotest-gov-quest`); without
  the fix it fails at `questnews 1 >= 1` (0). Regressions `quest-retry`, `net-gov` passed.

### A client's script quests (2026-12-03, after `p6-owner`)

DECISIONS.md, 2026-12-03. Protocol version 25.

- Which scripts ask for minigames (`DATA\scripts.pkg`, zlib streams; the bytes without their zero
  bytes read as ASCII): text quests `PC_pla13` (quest 60, turn code: the ranger on `quest_planet`,
  relation >= 10), `PC_part4` (`STQ_Headhunter`, turn code), `PC_part5` (`STQ_Ataman1/2`),
  `PC_part7` (pirate quests), `PC_pla03` (quest 61, from an answer of its dialogue `DialogPlanet`);
  arcades `PC_fem_rangers` (`ABMap.map_2`, turn code, the ranger in hyperspace towards the quest
  hole, ships made by `ConvertToABShip`/`CreateABShip`) and `PC_part5` (`ABMap.map_sky`); planetary
  battles `PC_pla14`, `PC_part5` and two more (`Core.cmap`, `Sanatory.cmap`); video only `PC_final`
  (`data/outro.vdo`, the ending). `StartVideo` is a UI function (`ScriptUiMuted`), so a client's
  script in the host's day queues none.
- Every request record (`TScriptTQRequest`, `AB`, `PB`, `VD`) has `CoopHuman`, set by `SF_StartTextQuest`,
  `SF_StartAB`, `SF_StartRobots`, `SF_StartVideo` to `CoopRequestHuman` (`GetPlayer`: the owner while
  its code runs as the owner, the client's human while the host repeats its dialogue, the active
  player for a script of the whole galaxy). `RequestIsLocal` goes by it (by the script's owner when
  nil: an older save), so `BringLocalRequestToFront` and `HasLocalRequest` show a request only on its
  human's copy or turn.
- Co-op save block, after the planetary battles (read only when the buffer goes on, so the saves of
  2026-12-02 load): u32 human id per planetary battle (0 none), u16 count of waiting script text
  quests, each i32 script index (-1 none), u32 human id, wide strings name, success and failure
  captions. Loading replaces `QueuedTextQuests` (cleared also from a save without them).
- Client: `TfPlanetQuest` notes the quest's script (`CoopQuestScript`); `FinishQueuedTextQuest`
  replaces `CompleteQueuedTextQuest` there: on a network client the request leaves the queue
  (`DropScriptTextQuest`) without the turn code, and the status goes with the result. The ext_
  variables sent are the script's own where it has them, else galaxy-wide (as
  `ExportExternalParameters`). `ckMinigameResult`/`mgTextQuest` with `qsScript` adds i32 script
  index and u8 GQuestStatus (2 success, 3 failure, 0 left: the request waits).
- Host (`MinigameResult`): the request for that script whose `CoopHuman` is the sender (or, nil,
  whose script it owns); the ext variables go to the script first; then
  `CompleteScriptTextQuest(Request, Status)` as the client's human (active), `ResumingScript` cleared.
  Text quests and planetary battles the sequel asks for wait for the client and go with the next
  snapshot; so do arcades (next section).
- A client's dialogue (`CoopDialogs.DialogTrace`): the text quests and planetary battles the host's
  repeat queues are moved into the host's queues (logged "waiting for the client's ranger"), no
  longer dropped. `ScriptBattleResult` now matches a battle by its `CoopHuman` too, so a battle a
  client's dialogue asks for (also of a script of the whole galaxy) is taken.
- `GotoGov` sets `PendingDockDialogue` of the ranger the script runs as; it is in the snapshot, so a
  sequel the host runs sends the client to its government (seen in `net-scriptdialogquest`).
- Autotest: `scriptquests` (`QueuedTextQuests.Count`); `cheat scriptvar` and `scriptvar:` reach a
  variable the script shares with others (`SharedScriptVariables`, e.g. `request_dialog`, declared
  by another script).
- Runs (Win64, one PC): `net-scriptquest-*.txt` (`20261203-002833-net`): PC_pla13 started by the
  host for the client on its government's planet, made the quest's; the host's day queued quest 60
  for the client (owner 2), the snapshot carried it, the quest screen opened on the client (parked),
  the test step won it, the client sent script 16 / GQuestStatus 2; the host resumed the script as
  the client's ranger (quest_status 2, the data disk in the client's hold, `items` up). One refusal,
  expected: the cheat starts the script on the host only. `net-scriptdialogquest-*.txt`
  (`20261203-002732-net`): PC_pla03 for the client with `request_dialog` 1; the client's answer in
  its government queued quest 61 on both copies, the client won it, the host resumed the script
  (quest_status 2, `GotoGov`); the snapshot sent the client to its government, whose last dialogue
  (quest_status 4, `ShipOut`) the host repeated; the script ended on both, no refusal, no mismatch.
- Regressions after the change: `net-scriptbattle`, `net-questres`, `net-dialog`, `net-station`,
  `net-gov`, `net-conflicts`, `separate`, `solo-battle-script` (`20261203-004611`) passed. A first
  `solo-battle-script` run (`20261203-003052`) stopped logging on the star map of day 302, before any
  script, right after "screen starmap with a dialog" (the autotest timed out); not seen again.
- Not done: a death in a quest (`qoDeath`: single play frees the player), videos
  (the ending, `p6-ending`); the UI functions of a client's script in the host's day are still muted
  (`ScriptUiMuted`). Arcades: next section.

### Keller in a client's arcade (2026-12-03, checklist stage 6)

Protocol version 27.
- Single play:
  - The arcade of a ranger that goes into Keller's black hole has the boss when
    `ArcadeKellerEncounter` holds:
    - the hole is type 4 (from a star to the same star, `TKling.OpenKellerMissionHole`);
    - `KellerMissionState` is 4 or 5;
    - `KellerLeaveTurn` is 0;
    - Keller is in hyperspace. Without it, `ab_MainForm` gives the end space no danger 100, and
      `PopulateKellerEncounter` makes no `KellerArcadeShip`.
  - When the boss breaks up, `ab_ShipAI` keeps the reward (`ArcadeKellerReward`, random: it may
    be none).
  - Stage 28 puts the reward into the hold or the artefacts. Stage 29 calls Keller's binding
    dialogue (MS_Keller `dKeller`) and opens the talk.
  - `dKeller` reads `ShipInNormalSpace(Keller)`: in hyperspace it is message 19.
    - With `progDematerial`, its first answer is `KellerKill`.
    - Without it, the first answer each time, the last one at message 11, then the first ones lead
      to message 18 and `KellerLeave`.
  - `SF_KellerKill` only sets `KellerFinishRequested`; the arcade then frees Keller (`ab_Hit`:
    `DominatorKillsByType[ktBoss]`, `satOnDeath`, `Free`).
  - `SF_KellerLeave` sets `KellerLeaveTurn`.
- A same-star hole changes no star on the way in (`TShip.TransferToStar` is not called), so
  `TransitOriginStar` is not that star. Before this, the host found no film of the entry day for a
  client (`FindHumanDayFilm`), the client's `CoopArcadeDue` (at a film's end) never ran, and it
  played no arcade. Now `CoopFilms.DepartureStar` is used everywhere `TransitOriginStar` was.
- Client:
  - Stage 29 now goes through `CoopPublishShip` and `CoopCallDialog` with `TalkSessionOpen`, so
    the talk is one batch of dialogue steps.
  - While the arcade is open the batch is held (`FlushDialogTrace`, `ArcadeActive`). It goes right
    after the arcade's result: the host takes a command of the result's day after the result
    (`Peer.ResultTurn`), and refuses one made before it ("made on day 307, the host is on day 312").
- The arcade's result now also carries:
  - the kill counters' changes (`BlackHoleKillCount` and `HyperspaceKillCount`, which make Keller's
    hits weaker) and the rank points;
  - a byte "Keller's talk follows" (`ArcadeKellerTalked`).
- Host (`CoopCommands.DialogTrace`):
  - It refuses for later while its own arcade has Keller.
  - It repeats the talk with Keller in hyperspace when it was a Keller talk (`KellerTalkHuman`):
    meanwhile the host has played days, and Keller may be out (seen: message 1 instead of 19).
  - After the repetition, `KellerFinishRequested` does what the arcade does: the boss kill, Keller's
    `satOnDeath`, `Free`.
- The talk screen's repetition (`ReplayTalkStep`, `stTalkChoice`): under `ScriptReplayActive` the
  scripts put no answer rows on the screen (`SF_DAnswer` exits), so a script's answer
  (`RunScriptAnswer`, `RunScriptAnswerKeepingScroll`, `RunScriptExitAnswer`; the step's key is its
  index) runs by its index. Before this, no talk with script answers could be repeated ("no choice 1").
- Keller held (2026-12-16, p8-tests): on a server the stand-in played 31 days while a guest
  fought Keller for a minute; Keller came out of hyperspace, his hole closed (state 0) and he flew
  on, so the host refused the guest's talk ("no ship 6 in the ranger's star") and a defeat of him
  would have been lost. Keller's cycle: state 0 no mission; 1 a target star (attack or
  reinforcement); 2 on the way; 3 the same-star hole opened, he and his reinforcements go in;
  4 back into the hole after 3+ days (or hurt, or a new target); 5 out into the star
  (`soJump`, 2 days); the hole closes when nobody is bound for it (state 0). Now the host's
  `CoopKellerHeld` (aGalaxy, set to `HostKellerHeld` of CoopSession, its value taken on the main
  thread in `HostTick`): while a welcomed guest is parked in the arcade in Keller's star with
  Keller in hyperspace (state 4 or 5, no `KellerLeaveTurn`), or its Keller talk is still to be
  repeated (`KellerTalkPendingHuman`), Keller's `PrepareTurnMovement` is skipped and his hole
  (type 4) is not closed. Logged "Keller held in hyperspace on day N" / "Keller no longer held".
- Not done: two humans meeting Keller in the same days both fight him; the second talk is refused
  (Keller gone, or `KellerLeaveTurn` set) and its snapshot corrects that copy.
- Autotest:
  - `cheat keller <human>`: Keller in hyperspace in the human's star with his hole there, state 5;
    the hole lasts 30 days more.
  - `cheat kellerdefeat`, `cheat dematerial <human>`, `hole keller`.
  - Values `keller`, `kellerstate`; human fields `bosskills`, `holekills`.
- Runs (Win64, one PC):
  - `solo-keller.txt` (`20261203-122746-autotest-solo-keller`).
  - `net-keller-*.txt` (`20261203-125124-net`): finished, reward and copy carried, Keller gone on
    both copies, no mismatch.
  - `net-kellerleave-*.txt` (`20261203-125922-net`): 23 steps repeated, `KellerLeaveTurn` set on
    the host.

### A client's script arcades (2026-12-03, after `p6-owner`)

DECISIONS.md, 2026-12-03 (the same decision as the quests). Protocol version 26.

- The two original scripts that ask for arcades read only `GABStatus > 1` after it (no labels, no
  rewards, no `ABShipModifiers`): `PC_fem_rangers` converts its quest ship and makes 3 pirate clan
  ships (`ABMap.map_2`) when `ShipInHyperSpace(Player())` towards its quest hole; `PC_part5`
  (`quest_state` 18, at a planet) makes a liner and 3 warriors of the planet's race on
  `ABMap.map_sky`, background 4, then `ExtremalTakeOff`. A script's arcade always ends with
  `GABStatus` 2 (`TfAB.BeginBattleExit`); its defeat ends the game (a death, not done).
- The staged ships (`TabShipAI`) are made on the host when the script runs. A converted one gets
  its look, health and weapons from the galaxy ship then (`SF_ConvertToABShip`, which now keeps its
  graphic key in `SpawnGraphKey`; the arcade reads that field only for ships it makes itself), the
  others only a graphic key and percents (the arcade sizes them when it opens, `ab_Space`).
  `WriteArcadeShipRecipes` (`ab_ShipAI`) writes all of it, and a reward item in its saved form;
  `BuildArcadeShips` makes them again.
- Co-op save block, after the text quests (read only when the buffer goes on): u16 count of waiting
  script arcades, each i32 script index, u32 human id, map, i32 background id, background map, and
  the ship recipes length-prefixed. The loader keeps the recipes (`TScriptABRequest.CoopShips`); the
  arcade makes the ships when it opens, not in the loader's thread.
- Client: `TfAB.OnOpen` takes the local request only (`LocalArcadeRequest`), so the host's own hole
  arcade no longer takes a client's request at the front of the queue; `RequestHyperspaceScreen`
  likewise. A script's arcade parks the ranger (`ParkArcade`) like a hole's; at its exit
  `CoopArcadeFinished(Script, 2)` sends the arcade result (hull, items, goods, as `p5-arcade`) with
  i32 script index and u8 GABStatus, and the client drops the request (`DropScriptArcadeBattle`)
  instead of completing it. A request in a hole marks the hole played (`ArcadeHoleId`), and a
  `SkipAB` hole opens the arcade when a script asked for one.
- Host (`ArcadeResult`): the loot as before, then `ScriptArcadeResult`: the request for that script
  whose `CoopHuman` is the sender (or, nil, whose script it owns), `CompleteScriptArcadeBattle` as
  the client's human, `ResumingScript` cleared. A client's dialogue's arcades go to the host's queue.
- The black hole: in single play the star map runs every script when the hole's film ends
  (`RequestHyperspaceScreen`) and a script's arcade takes the hole's place. On the host a client's
  star half runs after the galaxy half with the scripts, so they would see the entry only the next
  day, after the client has played the hole's arcade. `TGalaxy.NoteHyperspaceEntries` now runs the
  turn code of the scripts a network client owns when its ranger goes into a hole
  (`RunHoleEntryScripts`), so the request is in the snapshot of that day.
- Not carried: the galaxy events of labelled ships (`LabeledShipKilledInAB`,
  `LabeledShipSurvivedInAB`; no original script reads them), a reward that is no item.
- Autotest: `scriptarcades`, `cheat scriptarcade <human> <script> [hole]` (the script functions
  themselves for a script of the human's: a converted ship of its star, a liner with a reward, a
  warrior, `StartAB`; `hole`: at its next hole entry, `HoleEntryHook`); `cheat arcadeexit` leaves
  a script's arcade too.
- Runs (Win64, one PC): `net-scriptarcade-*.txt` (`20261203-012052-net`): PC_pla03 of the landed
  client asked for the arcade; the client made the ships again (the converted `Ruins.RC` with 1370
  health and 1 weapon, the liner with the reward item, the warrior), played it parked, sent hull 40,
  1 new item, 3 goods, script 16 / GABStatus 2; the host resumed the script, no mismatch.
  `net-scriptarcadehole-*.txt` (`--coop-test-hole`, `20261203-012222-net`): the client's ranger went
  into the test hole on day 314; the host ran its scripts in that day's turn thread ("its scripts
  ran; 1 arcades asked for"), the snapshot carried the request, the client played the script's
  arcade instead of the hole's (`scriptarcades` 1 in it), sent its result, and no second arcade
  followed; the host flew it out of the hole, `net:results` 1, no mismatch.
- Regressions after the change: `net-arcade` (`20261203-012427-net`), `net-scriptquest`,
  `net-scriptdialogquest`, `net-scriptbattle`, `net-dialog`, `solo-arcade` passed.

### The black hole's arcade in a network game (2026-12-01, checklist `p5-arcade`)

- In single play the arcade opens at the end of the day's film, when the player's ship went into
  a hole (`fStarMap`, stage 31, `RequestHyperspaceScreen`). After the arcade,
  `TfAB.FinishCampaignTransition` computes the days of the passage itself (the galaxy, then the
  player's star), so no day passes while the arcade is played.
- On a network client the film's end goes another way (`NetworkTarget := PlayerScreen`), so
  before p5-arcade a client's ranger flew through the hole with no arcade, like any ship on the
  host (seen in the run `20261201-122241-net`: the hole entered on day 309, out at the other star
  on day 310, every fingerprint matching).
- Now `CoopArcadeDue` (CoopSession) opens the arcade there when the snapshot has the client's
  ranger `InHyperspace` with `Order = soJumpHole` towards a hole it has not played yet
  (`ArcadeHoleId`; holes whose map name begins with `SkipAB` have none). `TfAB.OnOpen` parks the
  ranger (`ParkArcade`) when no script's arcade is running (`ActiveArcadeRequest = nil`).
  `TfAB.BeginBattleExit` sends the result and unparks. On a client `FinishCampaignTransition`
  computes no days: it goes back to the star map, which waits for the host's galaxy
  (`ResultWait`).
- The result (`ckMinigameResult`, `mgArcade`) is what changed on the ship between the start and
  the exit: hull points, ids of the hold and artefact items that are gone, stacks whose units
  changed, the new items in their saved form (`TItem.SaveToBuffer`, as `TEquipment.Clone`
  copies one), and the cargo goods' change. The host makes the new items with its own ids
  (`NoteNewItems` maps them for later commands) and clears `EquippedFlag`. A tranclucator is
  not carried (it is a ship as well).
- The host has flown the ship meanwhile; the result is made on the day the ranger went in and is
  taken like the other minigames' results (`Turn <= Galaxy.CurrentTurn`).
- Not carried yet then: Keller's reward (since 2026-12-03, section "Keller in a client's arcade")
  and the arcades that scripts start (`ActiveArcadeRequest`). The host's own arcade parks the host; no day passes until it ends, so
  the clients wait.
- Tests: `net-arcade-*.txt` (run `20261201-124316-net`: the client in hole 5 on day 311 took
  its result to the host; no mismatch) and the single-play regression
  `solo-arcade.txt`, both with `--coop-test-hole`; `cheat arcadeexit <hull>` leaves the arcade
  with less hull, a copy of the first equipment and 3 units of goods.

### Minigame conflicts in a network game (2026-12-01, checklist `p5-conflicts`)

DECISIONS.md, 2026-12-01. No protocol change.

- The original spares the player in its text quest in three places, all keyed to the local quest
  screen (`CurrentScreenId = screenPlanetQuest`): a text-quest mission at that planet does not fail
  on its day (`TRanger.ProcessQuestTimersAndOutcomes`), the docked days do not grow
  (`TShip.NextDay`, `ConsecutiveDockedDays`), and a human docked for more than 2 days still counts
  for its star's control (`TStar` presence counts in `GetControlPresence` and `ResetControlFaction`).
  On the host a client's quest screen is not open, so none of them held for a parked client: its
  mission failed on its day (the result then found no quest), and after 2 park days it stopped
  counting in its star.
- `IsHumanInMinigame(Ship)` (`aPlayer`) reads `CoopMinigameHumanIds`, which `HoldParkedDeadlines`
  (`CoopSession`) sets at each day's start on the host, after `ApplyRemoteCommands`: the humans of
  peers with `Parked <> ParkNone`. The docked days and both presence counts take it like the quest
  screen. Empty in single play, hot-seat and on clients, so they are unchanged.
- Deadlines (`CoopCommands`): `HoldMinigameDeadlines` moves `DeadlineTurn` of each quest that fails
  on its day (`qtSendLetter`, `qtKillShip`, `qtPlanetQuest`, not `Successful`) on by 1 and counts
  the day, skipped while the ranger is in hyperspace (a black hole's passage). A text quest's
  `MinigameResult` takes back `min(days held, quest days)` (`TakeBackHeldDays`) before
  `ProcessQuestTimersAndOutcomes`. `EndMinigameDeadlines` ends the hold at the first day start
  with the ranger back, and sends the news `Coop.DeadlinesHeld` when it still has such quests.
  The hold ends at a day start, not in `HostPark`: `cmPark` is taken at once, while the result is
  a queued command, so ending in `HostPark` would come before the result's give-back.
- Order of a day: the day the ranger parks (`CurrentTurn = N` at its orders) is held too, since
  its star's half of day N runs after the barrier with `CurrentTurn = N` (`TGalaxy.NextDay`
  increments it at the end of the galaxy half). With G days held and a quest of Q days the
  deadlines move by `max(0, G - Q)`: back at its orders, the ranger has as many days left as in
  single play after the same quest.
- A captured planet: `FinishPlanetQuestSuccess` changes the relation only of coalition or pirate
  planets, `FinishGovernmentPlanetBattle` keeps the relation of any owner (`RangerRelations` is
  stored for every owner and shows again when the planet is freed), the reward picks by the
  planet's race. A landed ship stays landed when the Klissans take the planet (`TStar` changes only
  `OwnerId`), so `ReadLocation` passes and the result applies.
- But `TfPlanet.OnOpen` and `TfGov.OnOpen` end the game for a player landed in a star with
  `ControlFaction = sfDominators` ("Планета ... захвачена доминаторами ... Вы погибли", event
  `PlayerDeath`, `PlanetCaptured`), and End Turn is refused on a planet with `OwnerId = oiDominator`.
  Seen in run `20261201-133117-net`: the client loaded the host's galaxy after its quest and went to
  `screen gameend` on its copy only. Now `CoopLeaveCapturedPlanet` (a network client): 300 ms after
  the screen opens, a message (`Coop.PlanetCaptured`), then `HangarScreen.TryTakeOff` (the take-off
  order goes to the host as from the hangar's button). Autotest `net:capturedexits`.
- Autotest: `cheat deadline <human> <days>`, `cheat dominate <human>` (the inhabited planets of its
  star become the Klissans' until the star's next day), `cheat questend <success|failure>`, fields
  `deadline`, `dockdays`, `dominated`, `net:questgone`, `net:heldmax`.
- Run `net-conflicts-*.txt` (`--coop-test-battles --coop-test-quests`, Win64, one PC,
  `20261201-133949-net`): the client started its quest at Марс on day 310; the host set its
  deadline to day 311 and played days 310-315 without it: the deadline was held each day (still 1
  day left, the quest not failed) and the client's docked days stayed 0. The host then gave the
  star to the Klissans and stayed at its orders; the client's result (success, 0 days) was taken
  on the Klissans' Марс and found the quest. The client loaded the host's galaxy, said the
  Dominators came, took off, and was in orbit on day 317; the hold ended at that day's start (6
  days in all). Every snapshot matched, no refusals, no warnings. Before the take-off was built, the
  client died on its copy instead (`20261201-133117-net`, above).
- A random walk through a long quest may never end: the first run's client made 200 choices on one
  day without an outcome (`20261201-131943-net`), so the test ends the quest with `questend`.

### One quest or battle per planet (2026-12-01, checklist `p5-lock`)

DECISIONS.md, 2026-12-01. Protocol 22.

- Text quests: `TRanger.GenerateQuestOffer` skips a planet whose `TextQuestId` is the
  `QuestNumber` of another human's `qtPlanetQuest` aimed at it (`PlanetQuestHeldByAnotherHuman`,
  aRanger); so does the test aid's planet swap of `--coop-test-quests`. Before, two humans could
  hold one planet's quest: the first to finish it sets `TextQuestId := -1` (`fPlanetQuest`), and
  the second could never finish its own. The host's check of a client's accepted quest
  (`CoopCommands`, `GenerateQuestOffer` again) now refuses the second of two that took it on the
  same day. AI rangers never call it (only `fGov`, `CoopCommands`, `CoopSaveProbe`).
- Planetary battles are each ranger's own (`PlanetBattleHistory`, `LastPlanetBattleTurn`); nothing
  of the planet's records them, so two humans on one planet were both offered one and both could
  fight it at once. Now `Park` carries the planet's id (quest or battle), and `TurnStatus` the
  minigame and planet of every parked slot (`SlotParkKind`, `SlotParkPlanet`).
  `CoopPlanetBattleHolder` (`TfGov.RequestQuest`) names another human in a battle on this planet:
  no battle offer then, the government goes on to its quest offer. `CoopClaimPlanetBattle`
  (`TfGov.OnOpen`, `PendingTransition = 1`, before `CoopBattleStarted`): the host checks its peers
  and itself; a client sends `Park` with the claim flag and waits for `ParkAnswer` (26), taking
  messages itself (the screen is not drawn yet), at most `ClaimTimeoutMs` 5 s, then begins anyway.
  It does not ask while the turn status shows the host in a battle: the host's game is inside the
  battle engine (`FRun` is in-process until `rh-port`) and its main thread answers nothing. Refused:
  `Coop.BattleTaken` ("Наши войска уже ведут бой за планету <Planet> вместе с рейнджером
  <Ranger>...") with the government's choices, `PendingTransition := 5` (no greeting over it).
- Script battles and the Terron battle do not claim.
- Autotest: `cheat battlehold <ms>` (`Robot.RobotTestHoldMs`: a test battle sleeps that long, as a
  real one holds the game), field `questplanet`, `net:battlesrefused`, `net:battleoffersheld`.
- Run `net-lock-*.txt` (`--coop-test-battles --coop-test-quests`, Win64, one PC,
  `20261201-155353-net`): both humans landed on Венера. The host was offered the battle, the
  client began its own (granted), the host's start was refused with the text above, and asked again
  the host got a text quest offer. Then the host fought (30 s) and the client's government offered
  the client no battle but a text quest. The host took the planet's text quest (Земля, swapped in
  by the test aid); the next day the client was offered another planet's quest and the host took
  it, no refusals, every snapshot matching. Before the run passed, one attempt hung in the host's
  calculation of day 305 while both ships were still flying to Венера (`20261201-153802-net`, no
  log line after "Orders ... for day 305", nothing of this change running); not seen again.
- Regressions after the change (protocol 22): `net-battle` (`20261201-155741-net`), `net-gov`
  (`20261201-155921-net`) and `net-park` (`20261201-161630-net`) passed. An earlier `net-park`
  (`20261201-160057-net`) failed with nothing of this change involved: on day 304 the host's day
  turned the client's order "land on Венера" into "follow ship 852" (then none), so it never
  landed and the test timed out. Not investigated yet.

### Network snapshots (2026-11-23, checklists `p3-tcp`, `p3-snapshot`)

`--coop-host[=port]` (default 47100) and `--coop-join=address[:port]` start a session
(`source/screens/CoopSession.pas`). `tools/coop/run-net.ps1` runs a host and a client on one
PC with their own profiles, both driven by autotest scripts (`net-host.txt`,
`net-client.txt`) in hidden windows; `-Client32` takes the client from the win32 build,
`-Visible`/`-Interactive` show both windows. Autotest scripts read session values as
`net:<name>` (clients, sent, acked, mismatched, connected, applied, day, matched).

- Transport (`platform/CoopSocket.pas`, `source/game/CoopNet.pas`). The game build has no
  rtl-extra `Sockets` unit; the port declares the few `ws2_32.dll` (Unix: libc) functions
  itself. Frames are a 12-byte header (`SRCP`, payload size, kind, reserved) and the
  payload; every peer has a reader and a writer thread, and the UI thread takes the inbox
  from `GameNetworkTick`, a hook in `GR_WinMessage` next to `GameAutotestTick`. The
  Unix branch compiles in nobody's build yet and is untested.
- A snapshot is a save image without previews (`CaptureSaveParts` + `ComposeSaveImage`
  in `aSaveLoad.pas`, the same code as a save file). The host publishes one when the day
  is new and its own UI is at rest in the orders (star map in order mode, planet, station,
  no dialog, no calculation, no pending script request). The client loads it on the game
  load screen's thread (`LoadGameFromSaveImage`), then makes its own ranger
  (`HumanPlayers[slot]`) the active player and opens that ranger's screen.
- Measured on loopback, days 301-304 of new games: 465-498 KB per snapshot, made in
  31-63 ms on the host; the client's load took 141-391 ms (64- and 32-bit clients).
- A loaded save does not serialize byte for byte like its source, although nothing in play
  differs. Found by dumping both galaxies (`SR_COOP_NET_DUMP=1` writes
  `net-<crc>.bin` and a per-star/planet/ship CRC list into the profile):
  - a storage list: loading sorts it (`BuildStorageBubbles`: by place, kind, a micromodule's price), items
    added in a day stay at its end. Seen as a desync on day 666: a ranger docked at a station got
    two micromodules in its storage a year after the start (runs `20261222-121356-net`,
    `20261222-125849-net`). `Publish` now sorts every human's storage first. Test: `net-year` (the day
    set by `cheat today`; the order of the two differs from game to game);
  - the galaxy header: `LoadCount` (offset 40) goes up on every load, `SaveCount` on every
    serialization, and the bytes 6-35 (averages and the random state) differ;
  - a loaded constellation writes `HiddenOutlinePolygonsBackup` with one empty polygon
    where its source had none (26 bytes more; not traced further, outline data only);
  - script variables of kind `vkDword` hold object addresses (`playerStar`, `Planet2`, ...);
  - the active player's message bubbles: loading renews the day of the cargo bubble.
  The fingerprint (`StateFingerprint`) is therefore the CRC32 of the day, every star with
  its planets, ships, items and missiles (`TStar.SaveToBuffer`), and
  `TGalaxy.SaveHumanPlayers`. With it every snapshot matched: 4 of 4 with a 64-bit client
  (run `20261123-163411-net`) and 4 of 4 with a **32-bit client of a 64-bit host**
  (run `20261123-164237-net`). The reverse (32-bit host) is not tested.
- The 32-bit build's log stamps stop moving after a while (78 lines of one client log
  carry `16:41:15.000`, while the host logged 16:42-16:43). The 64-bit build is not
  affected; not investigated yet.

### Network orders (2026-11-23, checklist `p3-orders`)

- A ship's orders are its fields `Order`, `OrderStateData`, `OrderTarget`,
  `OrderDestination`, `OrderAbsolute`, plus the player's `FollowTarget`, the hull's
  `InterceptorTarget`, every weapon's `Target` (slots 0-4 of `WeaponCategoryItemType`) and
  `AfterburnerActive`. The star map writes them directly (`OrderMove`, `OrderLanding`,
  `OrderJumpHole`, ..., `Weapon.Target := ...`); the save writes the target by order kind
  (star, hole, planet or ship with `OrderTargetShipFlag`), and `CoopOrders` does the same.
  A take-off (`TShip.OrderTakeoff`, the hangar's `TryTakeOff`) also moves the ship and
  sets its heading from seeds, so it travels as a flag and the host calls `OrderTakeoff`.
- Every way to end the turn on the client goes through `CoopHotSeat.HotSeatPassTurn`
  (star map, main panel, hangar, planet, station, hyperspace), and every day of the
  player star starts in `ThreadCalc.StartPlayerStarTurnCalculation`; the host waits for the
  clients' orders there (hook `CoopBeforePlayerStarTurn`).
- The star map's end of turn (`TfStarMap.EndTurnClicked`) leaves order mode
  (`StopOrderMode`) and calls `GetPlayer.NextDay` before the hot-seat hand-over. The star
  map must open again (through `screenLoad`) or the client never gets back to rest and
  never applies the next snapshot. `TPlayer.NextDay` runs once a day
  (`LastProcessedTurn`) and the host runs it anyway for every ship of a computed star
  (`TStar.NextDay`), so the client's call needs no counterpart on the host.
- In the initial network-orders build the waiting host pumped `GR_WinMessage(nil)`.
  The network stayed active, but the screen could not explain the pause. Protocol 16
  uses the in-game wait dialog described above.
- A network client prepares no day of its star; the star map's warning "Player star turn
  was not prepared" is left out for it.
- Tests (`run-net.ps1`): `net-orders-*.txt`, the client takes off from its station and
  lands on the first planet, which the host's galaxy shows (64-bit client: 9 orders over 10
  days, run `20261123-173303-net`; 32-bit client: run `20261123-174352-net`);
  `net-attack-*.txt` with `--coop-test-pirates`, the client aims a weapon at a ship in range
  and the host applies the target (run `20261123-173807-net`). The host waited 0.2-4.3 s
  a day for the scripted client.
- Not carried yet: a long flight to another star (`QueuedTravelTarget`), the arrival
  scripts of a remote human after hyperspace (`CoopArrivalScriptsDue` is set but runs only
  in the host's hot-seat hand-over), and talks that the preparation of a remote human's
  star asks for (that star is prepared after the orders, so they go to the radio).

### Network commands (2026-11-23, checklist `p3-goods`)

- The goods shop (`TfGoodsShop2.GoodsMouseUp`) trades through `TShip.BuyGoodsFromLocation`
  and `TShip.SellGoodsToLocation`; the market is `GetLocationGoodsEntry` (the planet's
  `Goods`, a station's `TRuins.ShopGoods`, or the screen's own `TradeRows` for a ship met in
  space). `BuyGoodsFromLocation` checks only stock and money (it shows a dialog when they are
  short); the free hold space is checked by the screen (`GetMaximumTradeCount`). Both ask
  `GetPlayer = Self` for the planet's galaxy event and the achievements, and run the items'
  scripts (`satOnShipBuysGoods`/`satOnShipSellsGoods`). The anti-tamper checksum
  (`ComputeIntegrityChecksum`) is a constant 0 in this version, so the screen's
  `CheckIntegrityChecksum`/`PrimeIntegrityChecksum` around a trade change nothing.
- With a ship in space the screen moves the partner's goods and money itself
  (`TalkShip`), so that trade is a talk's business and is not carried yet (`p3-gov`).
- The "save prices" button (`UserMsgAdd`) adds a `pmUserNote` bubble with the market's
  prices to the active player's messages; other humans' bubbles are part of the save
  (`TGalaxy.SaveHumanPlayers`), so the host keeps such a note with
  `AddOrUpdatePlayerBubbleFor`.
- A client's trade is made on its copy and sent at once as a command (`CoopCommands`):
  the market (planet or station id), the good, the count and the unit price the client saw.
  The host checks where the ranger is, the price, the stock, the money and the hold, then
  makes the trade with the client's human as the active player (`SetActivePlayer`, only the
  active pointer and the message box) and answers with `CommandResult`. Commands wait in a
  queue while the host's galaxy is computed or freed for a battle; a command of a day that is
  over is refused. `AwaitRemoteOrders` applies the queue before the orders, and TCP keeps a
  client's commands ahead of its orders.
- Tests (`run-net.ps1`, `net-goods-*.txt`): the client buys, sells back, buys another good and
  saves the prices at its station; the host repeats all four, and the next snapshot shows the
  client's money and hold as it left them. Then the host takes the ranger's money in its own
  galaxy (`cheat money 2 0` right after sending the day's snapshot), the client buys with what
  its copy still shows, the host refuses ("10 units cost 330, the ranger has 0") and the next
  snapshot takes the purchase back. Passed with a 64-bit client (run `20261123-184202-net`)
  and a 32-bit client (run `20261123-184537-net`).
- Client feedback (2026-11-25, `p3-reject`): a negative `CommandResult` queues the host's
  reason for a standard warning box. It waits for the current dialog to close and keeps the
  network running while the warning is open. The heading uses the client's language; the
  reason is the text the host sent. In Win64 run `20261125-212048-net`, the goods test
  matched “the ranger has 0” in the open box on the shop screen, captured
  `shots-client/03-client-refused.png` and dismissed it with Enter. The next snapshot
  restored the free hold space to 152 and money to 0, with matching fingerprints. The same
  test passed in English with a Win32 client of the Win64 host (run `20261125-212747-net`).
- Not checked: an item script that answers a trade with a talk or a screen request. On the
  host it would go to the host's UI, as the request is made while the client's human is the
  active player.

### Network equipment (2026-11-23, checklist `p3-equip`)

- Buying (`TfEquipmentShop.ItemMouseUp`): the price is `ShopItemPurchasePrice` (the item's
  `GetConditionAdjustedCost`; a hull the ranger cannot pay for costs that less the resale value
  of its own hull, at least 1), kept in `Galaxy.PendingEquipmentPurchasePrice`. A hull bought
  that way replaces the ranger's hull (`Inventory[0]`, the old one is freed); a hull paid in
  full goes to the ranger's storage there; anything else goes to the hold unequipped
  (`Inventory`, artefacts to `Artefacts`). The purchase itself is now `BuyShopItem`, shared by
  the screen and the host. The screen checks money and hold first, the hold only for non-hulls.
- While a ranger is at a planet or station, the screens (planet, station, hangar, shop, ...)
  keep that place's equipment shop in a global grid, `TemporaryShopSlots` with
  `TemporaryShopPlanet`/`TemporaryShopStation`; the location's `EquipmentShop` list is empty
  meanwhile. `RestoreTemporaryShopStock` puts the items back, `BuildTemporaryShopSlotGrid`
  builds it again for `GetPlayer`'s place (saves and cheats do the same). Humans of a new
  co-op game start at the same station, so the host's grid usually holds the client's shop:
  the host takes the grid apart and builds it again around a command (`TakeShopGrid`), and
  rebuilds the shop screen's controls if it is open (as the cheats do).
  `TfEquipmentShop.ItemMouseUp` holds a `TShopSlot` across its confirmation box, so while any
  dialog is open over the host's screen such a command waits (`ShopGridBusy`,
  `ECommandLater`) and keeps its place in the client's queue; at the start of a day
  (`AwaitRemoteOrders`) no screen holds the grid.
- Selling happens in the ship screen (`fShip2`): picking an item up removes it from its list
  (`Inventory`, `Artefacts`, or a `StorageEntries` entry of the storage there; an equipped
  item is unequipped), and the item then rides the cursor (`SelectedHoldItem`,
  `SelectedHoldKind`, `SelectedHoldOrigin` 0 ship, 1 storage). The sale slot is
  `SC_Slot2_But` (`SpecialSlot2Clicked`): money `CalculateResaleValue(trading skill)`; a stack
  of a `TCountableItem` can be split (`Split`, a new item id); a `PlayerSellsEquipment` event;
  a race's or the pirates' hull or weapon (not `waNotSoldAndNodeRepair`) goes to the shop, the
  rest is freed. "Sell all" (`SellAllItems`) sells the unequipped hold, artefacts and goods, or
  the storage there, with the same rules but an event without the location. Goods picked up
  from the hold leave `CargoGoods` and are put back before `SellGoodsToLocation`.
- Equipping: `Inventory[0]` is the hull; an item is equipped by `EquippedFlag` and its slot by
  `AssignedSlotData` (the save keeps only its low byte); `RebuildEquipmentCache` rebuilds the
  slots and weapons from the list and unequips what the hull has no slot for. Artefacts have
  the same fields in `Artefacts`. `TEquipment.Equip`/`Unequip` run the item's scripts
  (`satOnItemEquip`/`satOnItemDeEquip`). The ship screen reopens itself after every change
  (`ReopenRequested`), so `OnClose` runs often; a real close has `ReopenRequested` False.
- `TObjectList` (aMyFunction) is a plain `TList`: `Delete` does not free. Item ids are saved,
  and so is `Galaxy.NextItemId`; ids made on a client after a snapshot (a split, a packed
  tranclucator) need not match the host's.
- Hangar (`fHangar`): the repair (`RepairHull`) needs money above 0 and repairs the whole
  hull, or as much as the money pays for (then all the money goes); refuelling
  (`RefuelTanks`) needs the whole `GetFullRefuelCost`. Ctrl+right click on one's own
  tranclucator in the hangar packs it into an artefact in the storage there
  (`ConvertToStoredArtefact`).
- Commands (`CoopCommands`): buy (location, item id, price), sell (location, item id, count or
  whole, price, "sell all"), repair and refuel (location, price), pack a tranclucator (ship
  id), and the ship's layout: the ids of `Inventory` and `Artefacts` in order with
  `EquippedFlag` and `AssignedSlotData`. The layout goes when the ship screen really closes
  with nothing held, and with the orders, if it differs from the one loaded or last sent; the
  host takes it only when the human has exactly those items, unequips what comes off first,
  orders the lists, equips what goes on and rebuilds the cache. Protocol version 4.
- Not carried yet (lost with the next snapshot): storage moves, splitting and merging stacks,
  micromodules, cisterns, dropping outside, rockets, configurations, the special slots'
  repairs, training skills, a tranclucator's hold, goods from storage, the planet's other
  services (`fPlanetNO`).
- Tests (`run-net.ps1`, `net-equip-*.txt`; autotest `shopbuy [weapon]`, fields `hull`,
  `fuel`, `equipped`, `artefacts`, `shop`, cheats `hull` and `fuel`): the client buys the
  cheapest weapon at its station while the host's ranger has the same shop open (the host's
  screen loses the item), then another item while the host has its ship screen open over the
  shop (the command waits about 10 s until the host closes it), puts the weapon into a free
  weapon slot, sells the other item and closes the ship screen (the layout); the host repeats
  all four. The host damages the hull and drains the fuel, and the client repairs and refuels
  in the hangar on the next day; every snapshot matches and keeps the client's state. Passed
  with a 64-bit client (run `20261123-210115-net`) and a 32-bit client
  (run `20261123-210318-net`).
- The ship screen opens as a dialog over the screen it came from (`screen` stays, e.g.
  `equipmentshop`); hold slots `S_0z..S_5z` keep their places (an item taken leaves a gap),
  weapon slots `S_Weapon_0z..4z`, storage `Storage_Ni`, service buttons `SC_Slot1..3_But`,
  hangar `ButRepair`, `ButRefuel`.

### Network storage and stacks (2026-11-23, checklist `p3-ship`, first part)

- Storage is `TPlayer.StorageEntries`, records of `LocationOwner`, `SlotIndex` and `Item`; the
  ship screen's storage is that of `GetLocalStorageOwner`, the planet the ranger is on or the ship
  it is docked to (`CanUseLocalStorage`: an inhabited planet, or a ship with `RuinsMode = 0`).
  `CanAccessStoredItem` is always True. A new game's human has 2 entries at its start station.
- Goods in storage are `TGoods` items (`Quantity`, `Weight` = quantity, `Cost`); putting goods
  there merges into the location's entry of that good or makes a new `TGoods` (a new item id),
  taking them out frees it. In the hold a good is `CargoGoods[g]`: the screen moves `Count` and
  `TotalCost` (the cost goes along proportionally, rounded so the sum stays), `PurchasedCount`
  and `PurchasedTotalCost` stay with the hold.
- Stacks are `TCountableItem` (protoplasm `TProtoplasm`, and the scripts' countables).
  `Split(n)` makes a new item (a new id; cost shared, `Max(1, ...)`), `Merge` adds units and
  cost; two stacks merge when item type and `ConfigBlockName` agree, protoplasm also needs the
  same `DominatorSeries`. Putting a stack into storage (`MergeItemIntoPlayerStorage`) splits off
  the chosen count and merges it into a stack of that kind there (the split part is freed) or
  stores it as a new entry.
- Into storage (`AddItemToPlayerStorage`) runs `satOnMovingItemToStorage` for the item's config
  code, its script item and the ship's script items. A packed tranclucator
  (`TArtefactTranclucator`) put into storage has its ship's `OwnerShip` set to nil; taken into
  the artefacts, to the ranger. Packing one in the hangar (`ConvertToStoredArtefact`) also moves
  the tranclucator's unequipped cargo into the owner's storage (`StoreUnequippedCargoAt`).
- Fuel moves between the ship's `TFuelTanks` and `TCistern` items in the ship screen (a cistern
  dropped on tanks or on another cistern, tanks on a cistern).
- The count dialog (`fCount2`): LEFT/RIGHT change the count by one, HOME/END go to the minimum
  and maximum, ENTER accepts; its controls include `Sub` and `Add`. For the autotest the ship
  screen is itself a dialog, so `waitfor dialog` does not see the count dialog.
- Hold slots show `PlayerHoldEntries` (fShip2) from `HoldFirstIndex`: goods are inserted at the
  front, equipment and artefacts appended, and a slot emptied by a pick-up keeps its place, so
  which `S_Nz` shows what depends on the history; the autotest's `holdclick goods|stack|item`
  finds it.
- Item ids: a client that loaded a snapshot gave its first new item the host's next id plus one
  (the load uses one id), so the two copies' ids for new items coincide or differ by chance.
- The layout (protocol version 5) now carries everything the ship screen moves without money:
  the equipment and artefacts (with a stack's kind and units, a tank's or cistern's fuel), the
  hold's goods, and the storage entries at the storage owner. The host takes it when it adds up
  (`CoopCommands.ApplyShipLayout`): the same items other than stacks, per kind of stack the same
  units, per good the same quantity, the same fuel; the hull first; nothing equipped or
  undroppable newly in storage; the hold not more overloaded than before. Stacks the client made
  get stacks of the host (an unclaimed one of the kind or a new split), and the host notes the
  client's id for them until that client loads its next snapshot (`NoteClientItemId`,
  `HostItemId`); a sale of such a stack finds it. The pack-tranclucator command carries the id
  of the client's artefact for the same reason. The cost of a kind of stack is shared out by
  units; the goods' cost is taken from the client when its total matches the host's.
- The client sends the layout whenever the ship screen closes with nothing on the cursor,
  including the screen's own reopening after each change, so the host has it before the command
  of the next click; and with the orders. After the host refuses a command the client sends no
  layout until the next snapshot (the host would refuse it too).
- Tests (`run-net.ps1`, `net-storage-*.txt`; autotest `holdclick`, `cheat protoplasm`, fields
  `stored`, `units`, `goods`): the client buys goods and stores all but five, gets a stack of 30
  protoplasm (the host gives it the same stack after three of its own, so the ids differ),
  stores 20 of it (a new stack with an id the host has for another item) and sells those 20
  from storage; every layout and the sale are taken, the sale finds the host's stack through the
  noted id, and the next snapshot matches with the same units, goods and storage. Passed with a
  64-bit client (runs `20261123-214103-net`, `20261123-215402-net`) and a 32-bit client
  (run `20261123-214650-net`); `net-equip` (also with a 32-bit client) and `net-goods` pass
  again, their command counts now including the layouts.
- Not carried yet (lost with the next snapshot, and the layout after them is refused): a hull
  taken from storage (`HullMouseDown`: scripts, the ship's graphic), micromodules, an item used
  on another or on the hull (scripts), items used from the hold (`UseMouseUp`), equipment
  configurations, dropping outside or in the arcade, moves between the ship and its
  tranclucator's hold, the planet's other services (`fPlanetNO`).

### Network ship services (2026-11-23, checklist `p3-ship`, second part)

- The ship screen's paid services: special slot 1 repairs the item taken up
  (`SpecialSlot1Clicked`), "repair all" (`SC_RepareFull_But`, `RepairAllClicked`) the equipped
  items and the hull of the hold ship that `CanRepairEquipmentTech` allows; special slot 3
  (`SpecialSlot3Clicked`) buys fuel into a cistern or tanks taken up
  (`CalculateRoundedFuelCost(units, planet owner or oiUninhabited)`, all the room the money pays
  for, Ctrl asks a count) or missiles for a torpedo, missile or rocket weapon taken up
  (`Round(units * Galaxy.ScaleIntByTechLevel(10, 100))`). A planet with relation `rlBad` or
  worse (not the pirates' main one) refuses repairs and missiles, not fuel. Artefacts and weapons
  with `waNotSoldAndNodeRepair` need `CanRepairArtefactsAtLocation`; such a weapon also costs
  nodes, `Max(1, Round(repair cost * 0.0025))` units of protoplasm, taken from the hold and the
  storage there (`GetAvailableNodeCount`, `ConsumeAvailableNodes`); "repair all" counts the
  nodes of all such weapons together. After a repair or missiles the item taken up goes back
  into a free slot of its kind and is equipped (a layout change).
- Training (`Skill0Add..Skill5Add`, `TrainSkillClicked`) is `TShip.TrainSkill`: level below 6
  and `SkillTrainingCosts[level + 1, skill]` free experience. `cheat exp` (unscaled) adds free
  experience at once; with 3000 every skill of a new ranger but accuracy could be trained.
- Commands (`CoopCommands`, protocol version 6): `ckRepairItems` (location, money, nodes, the
  ids of the items mended; one command for both repairs), `ckBuyFuel`, `ckBuyMissiles` (location,
  item id, units, price), `ckTrainSkill` (skill). The host checks the item, the room, the price,
  the relation, the money and the nodes, and repeats the change; a training also runs the ship's
  `satOnPlayerSkillIncrease` scripts. The skills achievement stays with the client (achievements
  count for the active human only).
- Tests (`run-net.ps1`, `net-service-*.txt`; autotest fields `skills`, `freeexp`): both copies
  get the same damage, empty tanks and 3000 experience; the client uses "repair all", takes its
  tanks up (`S_FuelTanks_0z`), buys fuel in special slot 3, puts them back and trains
  manoeuvrability; the host repeats the repair (140), the fuel (19 units for 13) and the
  training, and the next snapshot matches. Passed with a 64-bit client (run
  `20261123-221229-net`) and a 32-bit client (run `20261123-221341-net`). Not tested: special
  slot 1, nodes, missiles, a cistern.

### Network item actions (2026-11-23, checklist `p3-ship`, third part)

- What the ship screen does with an item taken up, besides moving it: build a micromodule into
  the hull, an equipped item or a hold item (`ApplyMicroModule` after `satOnPlayerUseMM`, the
  module freed; a confirmation box first); use an item on another (the hull, an equipment or
  artefact slot, a hold item): the used item's script (`satOnAnotherItem`) and action code, then
  the target's (`satOnAnotherItem2`); a result of 1 or 3 frees the used item, 3 closes the screen;
  use goods on an item (`satOnAnotherGoods`, the target's script, else its action code; the
  absolute result is how many units it took, a negative one closes the screen); "use"
  (`UseMouseUp`, `RunItemUseCode`: the script item's `OnUseText`, a useless item's or an
  artefact's use code); a treasure map's "use" adds a `pmUserNote` bubble.
- The screen's variants of the item-on-item calls differ only in `if X is TEquipmentWithActCode`
  guards. `RunItemConfigActionCode` runs code only for `TArtefact` and `TUselessItem` (the two
  `TEquipmentWithActCode` classes), so every variant comes to the same four calls.
- The hull taken up with nothing held stays in `Inventory[0]` (only `SelectedHoldItem` points to
  it). A hull taken from storage (`HullMouseDown`, origin 1): `satOnPlayerChangeHull`, it becomes
  `Inventory[0]` and `Hull`, the old hull goes to that storage with its `EquippedFlag` still 1,
  the hull's own script, `RefreshAssignedItemSlots`, `RebuildEquipmentCache`, a new ship graphic
  unless `ScriptChameleon`.
- `TShip.AddItemToPlayerStorage` and `MergeItemIntoPlayerStorage` fill **`GetPlayer`'s** storage,
  whatever ship they are called on; for another human it must be the active player
  (`SetActivePlayer`), as in a command.
- Command `ckItemAction` (`CoopCommands`, protocol version 7): action (`iaMicroModule`,
  `iaOnItem`, `iaGoodsOnItem`, `iaUse`, `iaHullFromStorage`), the item (or the good, the units
  offered and taken up), the target item, the client's result. The host still has the item where
  it was (the layout goes only with nothing held), takes it out as the pick-up does, repeats the
  calls and frees it, or puts it back unequipped for the client's next layout. A use is sent
  before the client runs the code (it may use the item up). Item-on-item and goods are sent only
  when one of the items has a script or action code; actions on another ship's hold are not sent.
  The treasure map's note goes as `ckPriceNote`. The layout now accepts an item that was already
  equipped in storage (the old hull).
- Tests (`run-net.ps1`, `net-items-*.txt`; autotest `cheat micromodule <human> hull|engine`,
  `cheat storehull <human>`, `holdclick module`, `storageclick hull`, fields `hullid`, `modules`;
  test items get ids from `$40000001` in the order made, the same on both copies): the client
  builds a module into its hull and one into its engine and flies a copy of its hull from
  storage; the host repeats all three and the next snapshot matches. Passed with a 64-bit client
  (run `20261123-225628-net`) and a 32-bit client (run `20261123-230142-net`); `net-storage`, `net-equip`
  and `net-service` pass again. Not tested: item-on-item and goods scripts and "use" (no vanilla
  item to drive them from a script yet); a script that asks for a dialog or a screen would ask
  the host's UI (logged).
- Still not carried: equipment configurations, dropping outside or in the arcade, the
  tranclucator's hold, the planet's other services (`fPlanetNO`) (configurations and dropping
  outside: next section).

### Network drops and equipment configurations (2026-11-23, checklist `p3-ship`, fourth part)

- Throwing out (`TfShip2.DropSelectedOutside`, the gate `GateZone`; in the arcade
  `DropSelectedInArcade`, which is the arcade's business): not the hull, nothing with
  `NoDropFlag`, not the only tanks or engine (`GetFuelTanks`/`GetEngine` nil once they are taken
  up). On a planet, at a ship (`RuinsMode = 0`) or in the ruins with a saved dock the item is
  freed; in space it goes into the star's `Items` 100 from the ship at an angle seeded by the
  star's `GenerationSeed`, the day and the item id, after `satOnDropItemFixed` (the ship's script
  items, the item's action code and script; 0 keeps it there, a negative result frees it, a
  positive one only takes it out of the star), and burns up within the star's `DamageRadius`.
  A stack asks a count and throws out a split part (a new id); goods ask a count and float as a
  `TGoods` at the first of 21 seeded places with no item within 10. Goods taken up from storage
  are the whole entry there (`StorageItemMouseUp`).
- Configurations (`Compl0..9`, `SelectEquipmentConfiguration`; Ctrl+1..9 keeps one): ten records
  of item ids in `TPlayer.EquipmentConfigurations` (5 weapon slots, 7 other, 32 artefacts) and
  `SelectedEquipmentConfiguration`, both in the save. Choosing another saves the current one,
  selects the new one and, unless it is empty or Ctrl is held, puts it on
  (`ApplyEquipmentConfiguration`: everything off, then what it names from the ship and from the
  storage here), then `satOnNonStandartEqChange`. Scripts can do the same (`aScriptFun`).
- Commands (protocol version 8): `ckItemAction` with `iaDrop` (item id, count of a stack or 0)
  and `iaDropGoods` (good, count, 1 when taken from storage); `ckEquipmentSet` (index, flags
  `ecSaveOnly`, `ecNoApply`). The host repeats each as the client's human; items it puts into
  space get positions from its own ids.
- Tests (`run-net.ps1`, `net-drop-*.txt`; autotest `holdclick empty`, `cheat protoplasm ... same`,
  fields `config`, `floating`): at its station the client throws out all but 5 of its goods, 20
  of a stack of 30 and a micromodule, chooses the empty configuration 2, takes its engine off and
  chooses configuration 1 again (the engine goes back on); then it takes off and throws a
  micromodule into space. The host takes all 13 commands and every snapshot matches. Passed with
  a 64-bit client (run `20261123-234619-net`) and a 32-bit client (run `20261123-234859-net`);
  `net-items`, `net-storage`, `net-equip`, `net-service` and `net-goods` pass again. From the star map the ship screen is the screen
  `ship`, not a dialog.
- Still not carried: the tranclucator's hold, the planet's other services (`fPlanetNO`); the
  arcade's drops belong to the arcade (`p5-arcade`) (the first two: next section).

### Network tranclucator hold and uninhabited planets (2026-11-24, checklist `p3-ship`, fifth part)

- The ship screen of one's own tranclucator: a right click on it in the hangar
  (`TfHangar.MainRightButtonDown`, Ctrl packs it) opens `TfShip2` with `PlayerHoldShip` = the
  tranclucator; the storage is still the player's there. What differs from one's own ship:
  - the sale slot (`SpecialSlot2`) sells goods through the player's hold (the selected goods are
    added to `GetPlayer.CargoGoods`, `SellGoodsToLocation` sells the count asked, the rest stays
    in the player's hold); "sell all" (`SellHoldClicked`, the button `SellAllFromHold` on the
    large hold panel `PanelRH`, opened with `ToRH`) swaps the tranclucator's goods into the
    player's hold for each kind and back;
  - training (`TrainSkill`) raises the tranclucator's `BaseSkills` with the owner's
    `FreeExperience` (`CanUsePlayerExperience`);
  - it may not give up its only engine or tanks (`NeedsEquipmentType`); a hull from storage and
    items "used" from the hold work only on the player's ship (`IsHoldNormalShip`);
  - repair nodes: `GetPlayer.GetAvailableNodeCount(PlayerHoldShip)`,
    `ConsumeAvailableNodes(Nodes, PlayerHoldShip)`.
  Items move between the two ships only through the storage.
- `fPlanetNO` (an uninhabited planet): the research panel (`ButResearch`, `ButClose`) shows the
  satellites in the hold (`Slot_0i..5i`, ordered by `TSatellite.TrajectoryIndex`, renumbered
  when the panel opens: `AssignSatelliteIndicesFromHoldOrder`) and up to six trajectories
  (`ProbeOrbitCount`). A satellite taken up (`HeldSatellite`, origin 0 hold, 1 trajectory) and
  put on a trajectory goes into `TPlayer.Satellites` with `TargetPlanet` and `TrajectoryIndex`;
  exploring is the host's day (`ProcessHumanSatelliteExploration`, per human). Items found
  (`TPlanet.SurfaceLootEntries`: grid cell, terrain, `SurfaceTileIndex` against
  `Water/Land/HillExplored`, `Unavailable`) are picked up with a click
  (`ResearchMapMouseDown`): goods into the hold, artefacts into `Artefacts`, the rest into
  `Inventory`, a packed tranclucator becomes the player's; the hold must have room. The
  entries are in the planet's save, so snapshots carry them.
- Commands (protocol version 9): the layout (`ckShipLayout`) also carries the satellites out
  (planet id, trajectory) and, from a tranclucator's screen, its id, items and goods; the host
  takes it if the tranclucator is the human's and where it is (`IsHumanTranclucatorHere`), the
  items of each ship stay on it or go through the storage, the goods add up over both holds and
  the storage, and a satellite goes out only from the hold to the planet the human is on. Item
  commands find their item on the human, its tranclucator here or the storage, and act on that
  ship (`iaDropGoods` names the tranclucator's hull for its hold). `ckTrainSkill` carries the
  ship; `ckSellGoods` carries a ship for "sell all" of a tranclucator's goods; `ckPlanetLoot`
  (planet id, item id) is a pickup, checked for exploring and room. The satellites panel sends
  the layout whenever no satellite is held.
- Tests (`run-net.ps1`, `net-tranc-*.txt` and `net-planet-*.txt`; autotest cheats
  `tranclucator`, `satellite`, `loot`, commands `hangarclick tranc`, `mapclick <n|loot>`,
  `land empty`, fields `tranc`, `trancgoods`, `trancskills`, `satellites`, `loot`): at its
  station the client opens its tranclucator, stores its stack, trains it, sells 5 of 10 units
  of goods and then all the rest; on an uninhabited planet it sends a satellite out, picks up a
  find, takes the satellite back and sends it out again. The host takes every command (none
  refused) and the next snapshots match. Passed with a 64-bit client (runs `20261124-110107-net`,
  `20261124-110310-net`) and a 32-bit client (runs `20261124-110802-net`, `20261124-111015-net`);
  `net`, `net-orders`, `net-attack`, `net-goods`, `net-equip`, `net-storage`, `net-service`,
  `net-items` and `net-drop` pass again with protocol version 9.
- An autotest tranclucator made by hand needs `RefreshGraphic` before `RefreshGraphicSize`
  (otherwise an access violation); `TTranclucator.Init` is random, so the cheat copies the
  human's items instead, to stay the same on both copies.

### Network government (2026-11-24, checklist `p3-gov`, first part)

- The government screen (`fGov`) has its own choices besides the scripts' dialogues
  (`AddBuiltinGovernmentChoices`, `RequestQuest`, `RefreshGovernmentDialog`):
  - bribe (`ShowBribeOffer`, `PayBribe`): only at relation `rlNormal` or worse, not on the main
    pirate planet; a pirate planet sends the ranger to the pirate base instead. Price
    `Remap(100 - relation, 0..100, 1..5) * (AverageRangerCapital div 100) * FuelPriceFactor` of
    the owner; the relation then goes up by 100 and the star's coalition planets by 20;
  - map (`ShowMapOffer`, `BuyMap`): the uncharted neighbour constellation
    (`FindUnchartedNeighborConstellation`) for `RoundAndTruncateToTens(Min(Wealth div 40,
    ComputeScaledBigMoney(owner)) + 50)`; it becomes `Visible`, which is galaxy-wide, so a map one
    human buys shows for every human;
  - bail (`ShowPrisonBail`, `PayPrisonBail`): ships in prison on this planet
    (`IsBailablePrisoner`) for `GetPrisonReleaseCost`;
  - a quest (`RequestQuest`): first `TPlayer.SelectPlanetBattleMap` (a battle, unless the ranger
    declined them all, `DeclinePlanetBattleOffers`), else `TRanger.GenerateQuestOffer`. Both are
    seeded by the planet's `GenerationSeed` and the day, not by `Random`, so the same state gives
    the same offer. The text quest test aid (`--coop-test-quests`) swaps the quests of two planets
    on every call, so the host and the client must call it equally often. Negotiation: the reward
    step is 30% of the first reward, the deadline step half of the days left, level -1..1
    (`MakeQuestEasier` and `MakeQuestHarder` drop the button at the end of the range);
  - closing a text quest for good (`PermanentlyDeclineQuest`, an `OldQuests` entry with
    `Declined`), declining a planetary battle (a `PlanetBattleHistory` entry with result 1 and
    `LastPlanetBattleTurn`), declining all of them;
  - turning in quests: every time the choices are built (`BuildGovernmentChoices`) one finished
    quest is turned in (`TryTurnInQuest`); the reward kind is weighted with one unseeded
    `RandomIntRange` (micromodules), the rest is seeded;
  - the liberator's rewards (`CollectLiberationRewards`, when `PendingLiberationCeremonyPlanet` is
    this planet), with the same unseeded weight;
  - prison: at relation `rlHostile` (or after a cancelled planetary battle) the only choice is
    `EnterPrison` (`InPrison`, relations up by 80, the warriors in the star forget the ranger),
    which opens the prison text quest; back in the government `RefreshGovernmentDialog` lets the
    ranger out (`PrisonStaysCompleted`).
  These are now shared routines in `fGov` (`GovernmentBribeCost`, `PayGovernmentBribe`,
  `GovernmentMapCost`, `BuyGovernmentMap`, `IsBailablePrisoner`, `BailOutPrisoner`,
  `TakeGovernmentQuest`, `CloseGovernmentQuest`, `RecordDeclinedPlanetBattle`, `GoToPrison`,
  `LeavePrison`), made for `GetPlayer`, so the screen and the host run the same lines.
- **Loading a save counts the wealth averages again.** `TGalaxy.LoadFromBuffer` reads
  `AverageRangerCapital` and `MaxRangerWealth` from the header and then calls
  `RefreshRangerWealthStats`, which counts them from the rangers' money now; the host counts them
  once a day (`NextDay`). When money changed after the day was computed (a host's cheat, a trade
  before the snapshot), the client's average differed: a bribe cost 1088 on the client and 1091 on
  the host (run `20261124-124629-net`). Quest rewards and bribes depend on it. A co-op client now
  keeps the averages of the snapshot (`CoopKeepSavedWealthStats`); single-player loads still
  count them again, as the original.
- Commands (protocol version 10): `ckGovernment` with an action (`ga*`), the planet, an object id
  (constellation, prisoner), the quest's type and number, the negotiation level, the money paid
  or the reward, the deadline, and the ids of items the client got (the letter of a delivery
  quest, rewards). The host recomputes every price, regenerates the quest offer with the
  negotiation level and compares type, number, reward and deadline, checks
  `SelectPlanetBattleMap` for a declined battle, the relation for a bribe or the prison, the
  quest in the ranger's list for a turn-in. Items the host's ranger got are paired with the
  client's ids in order (`NoteClientItemId`); a random reward the host chose differently comes to
  the client with the next snapshot.
- A command made as a client's human ran the host's achievement code with that human active, so
  the host's own profile got the client's achievements. `Achievements.LocalAchievementsSuspended`
  is now set while the host repeats a command: the client's profile counts them.
- Tests (`run-net.ps1`, `net-gov-*.txt` with `--coop-test-battles` and `--coop-test-quests` on
  both copies; autotest `govanswer <action>` (the answer whose callback is that `TfGov` routine,
  no localized text needed), `land gov`, `cheat relation`, fields `relation`, `battles`,
  `nobattles`, `closed`, `prison`, global `maps`, cheat `uncharted` (a neighbour constellation off
  the map, since a new game's neighbours are all charted)): at a coalition planet of its star the
  client pays a bribe, buys a map, declines a battle, then all battles, closes a text quest and
  takes the next one made easier. The host takes all six (none refused) and the next snapshot
  keeps them. Passed with a 64-bit client (run `20261124-130153-net`) and a 32-bit client (run
  `20261124-130602-net`). With `--coop-test-quests` the quest taken after closing quest 10 was
  quest 10 again: the test aid moves the quest to another planet, and the closed entry names the
  first one. `net-orders`, `net-goods`, `net-equip`, `net-storage`, `net-service`, `net-items`,
  `net-drop`, `net-tranc` and `net-planet` pass again with protocol version 10 and the kept
  averages.
- Not carried yet: the scripts' dialogues in the government (`CallDialogByVariable`,
  `RunDialogCode`, injected answers; part 2), the planetary battle and its result (phase 5,
  `p5-robots`), the prison text quest and its days (`AdvanceDays`, phase 5). Bail, a turn-in, the
  liberator's rewards and the prison are not exercised by the test.

### Network script dialogues (2026-11-24, checklist `p3-gov`, second part)

- Where the screens call into script code (government `fGov`; the planet screen `fPlanet` only
  starts the global scripts): `RunGlobalScriptsForContext(Star, 0)` when the screen opens (script
  templates whose condition holds may start), then per running script with a dialogue at this
  planet (`TScriptPlanet.DialogChoiceText` names the dialogue) `CallDialogByVariable` /
  `CallDialog`; the dialogue's code calls `DChange(n)`, which sets `ScriptDialogIndex`; the screen
  then shows message n (`CallDialogMessage`: `DText`, `DAdd(answer)`), and an answer runs
  `ExecuteDialogAnswer` (its action, then `DChange` again or a keyword answer). `RunDialogCode`
  (the script's shared dialogue code), `CurrentAnswer` data and the injected answers of other
  scripts (`InjectAnswer`, `TScriptDialogInjection.ActionCode` run as script text) take the same
  path. Answer text before `~` is a keyword the screen acts on: `hangar`, `planet`, `goods`,
  `shop`, `exit`, `fastexit`, `takeoff`, `continue`, `main`, `exit_news`, `exit_end`, `restart`,
  `block`, `snap`; a lone `exit` is the government's own way back.
- The scripts' random numbers (`Rnd`) come from `Galaxy.RandomState`, which the save keeps:
  script code run on the host with the same state before gives the same numbers. Script variables
  of kind `vkDword` hold object addresses (ships, planets) and differ between copies; integer,
  float and string variables do not.
- Vanilla `MS_Begin` (the start script, running from day 1) has dialogues at three planets:
  `dPlanetPlayer` at the start planet (Земля for humans), `dPlanetOther` at the other planet of
  the star, `dPlanet2` in another star. `dPlanetPlayer` starts nothing until `dFlyQuestBegin` is
  set, which the ranger centre's talk does (`fRuinsTalk`, not traced yet). With it set, the
  dialogue starts the goods quest (message 5: the medical base `MC` is built in the star if
  needed, goods change at the other planet, a news item), and its only answer `hangar~...` sets
  `dGoodsQuestBegin = CurTurn()` and leaves for the hangar.
- The client plays a script dialogue itself; the host repeats it. Every screen call into script
  code goes through a wrapper (`CoopDialogs`: `CoopCallDialog`, `CoopCallDialogMessage`,
  `CoopExecuteDialogAnswer`, `CoopRunDialogCode`, `CoopSetAnswerData`, `CoopExecuteScriptText`,
  `CoopRunGlobalScripts`), which on a network client records a step: kind, script index and file
  name, the current script, the argument, the text, the star, `RandomState` and
  `ScriptDialogIndex` before; after it the dialogue index, the script count and a checksum and
  count of what the script functions gave the screen (`ScriptDialogEmit` from `DAnswer`: the
  answer's keyword and number; from `InjectAnswer`: the dialogue and data). A screen call made
  inside a step (a `continue` answer starting the next dialogue) is its own step, marked on the
  outer one. A command the screen sends while a step runs (a quest turned in) rides inside the
  trace at its place.
- The steps go as one `ckDialog` command (protocol version 11) when the client's tick finds them
  waiting, or before its next command or its orders. After a refused command (the layout held)
  the steps are dropped, since the next snapshot replaces the state they were made on.
- The host waits (`ECommandLater`) while a dialog is open over its own screen (`ShopGridBusy`).
  It saves `CurrentScript`, `ScriptDialogIndex`, `RequestedScreenId` and `RandomState`, swaps the
  dialogue rule lists (`ScriptDialogOverrides`, `Injections`, `Blocks`) and the request queues
  (text quests, arcade and planetary battles, videos, staged arcade ships, take-off and end-turn
  requests) for empty ones, and runs every step with `ScriptReplayActive`: `DText`, `DAddText`,
  the answers' display, message boxes, forms, video, music, effects, the star map view and the
  game's end (`ScriptUiMuted`) do nothing. Each step runs with the client's `RandomState`; its
  checksum and count must match, and for a step without nested steps also the dialogue index and
  the script count. The first difference stops the replay and refuses the command. Requests the
  steps queued are logged as left to the client and dropped. At the end `ScriptsFingerprint`
  (script names, non-address variables, the planets with a script dialogue) is compared; a
  difference is counted (`net:dialoguediffs`) and the next snapshot carries the host's. Item ids
  the client got are paired as for the government's commands.
- Not traced yet: the take-off scripts (`RunTurnCode` and `RunGlobalScriptsForContext(..., 1)`
  from the hangar, `fPlanetNO` and `panelRuins`), the jump and arcade global scripts, mod UI code
  (`ExecuteGameplayUiCode`), the station's (`fRuinsTalk`) and the talks' (`fTalk`) dialogues.
  Script functions that read `CurrentScreenId` see the host's screen during a replay; message box
  results are not carried; the game-end functions are muted on the host.
- Test aids: autotest `scripts` (templates, running scripts, planets with a script dialogue),
  `dialogues` (which dialogues start now; runs their code, for finding test cases), `land script`,
  `cheat script <human> <template>` (`TryStartScriptByName` as that human), `cheat scriptvar
  <script> <var> <n>`, values `scriptvar:<script>.<var>`, `scriptdialogs`, `scriptstate`,
  `govexit`, session values `dialogues` (client: traces sent; host: traces applied, also counted
  in `commands`), `actions` (host: applied commands other than traces) and `dialoguediffs`. `SR_SCRIPT_SOURCE=<part of a script
  name>` logs that script's source text (init, turn and dialogue code, messages, answers) as it
  loads.
- Test (`run-net.ps1`, `net-dialog-*.txt`): the host sets `MS_Begin.dFlyQuestBegin = 1`; the
  client lands on Земля, opens the government, gets the goods quest's message, answers it and
  goes to the hangar. The host takes the three traced commands (landing, government, answer)
  with no refusal and no state difference, its `dGoodsQuestBegin` is set, and after the next
  snapshot the client's is the same. Passed with a 64-bit client (run `20261124-153447-net`) and
  a 32-bit client (run `20261124-153746-net`).
- With protocol version 11 the planet and government screens send traces too (opening the planet
  screen runs the global scripts; the government screen runs the scripts' dialogue code on every
  visit, 17 steps in a new game), so on the host `net:commands` counts them. `net-gov` waited for
  six commands and checked before the client's battle was declined; host tests that count the
  client's actions now wait for `net:actions`. `net`, `net-orders`, `net-attack`, `net-goods`,
  `net-equip`, `net-storage`, `net-service`, `net-items`, `net-drop`, `net-tranc` and
  `net-planet` passed with protocol version 11 (runs `20261124-153859-net` to
  `20261124-154936-net`); `net-gov` with `net:actions` passed with a 64-bit and a 32-bit client
  (runs `20261124-155906-net`, `20261124-160040-net`; no warnings, so no script state
  difference over its 17-step government visits), and `net-dialog`, `net-goods`, `net-equip`,
  `net-storage` and `net-drop` passed again after the change (runs `20261124-160214-net` to
  `20261124-160716-net`).

### Network station script dialogues (2026-11-24, checklist `p3-gov`, third part)

- The station screen (`fRuinsTalk`, screen `ruinstalk`) calls script code where the government
  does, plus a station's own dialogue: a ship of a script group with `StationDialogVariable`
  (`TScriptShip` in `DockedTo.ScriptShip`) gets `Script.PublishShipContext(binding)` and
  `CallDialogByVariable`; a dialogue override and an injected answer get
  `PublishCurrentShip(DockedTo)` first. Both set the script's `CurShip` (an address) and the
  global `CurrentShip`; `PublishShipContext` also `EndState`. Every call now goes through the
  `CoopDialogs` wrappers; the ship context is a step of its own (`stShipContext`: the ship id,
  `binding` for `PublishShipContext`), which the host repeats with its own ship of that id.
- Vanilla `MS_Begin` has the dialogue `dRC` bound to the start ranger centre (group `grRC`): with
  `MS_Begin_FirstOk` 0 it shows message 0 (answer 0 -> message 26, answer 26 sets `FirstOk` 1 ->
  message 1); message 1 offers the flight quest (answer 1: `FirstOk` 2, `dFlyQuestBegin` 1,
  `Tips(0..2)`, an `Ether` message, then message 3 with `hangar~`) or the science base (answer 2).
  So a new game's human opens the start planet's goods quest by talking in the ranger centre.
- `Tips(n)` (`ShowPlayerTipOnce`) marks the tip in `ShownPlayerTips`, a global of the local
  profile, and adds a `pmTip` bubble to the active player; it is now muted while the host repeats
  a dialogue (`ScriptUiMuted('Tips')`): the tip is the client's.
- After its orders a client's copy is not the host's any more: the end of the turn opens the
  station screen again and ran its scripts, and those steps reached the host on the next day
  (refused as made on the day before). A client now records no steps from sending its orders to
  the next snapshot (`DialogTraceEnabled` off in `CoopSendOrders`, on again in `SelectOwnRanger`).
- Tests (`run-net.ps1`, `net-station-*.txt`): in a new game the client answers `dRC` up to the
  flight quest and the hangar (five traces at the ranger centre, three to five steps each), flies
  to Земля and takes the goods quest in its government; the host repeats every trace with no
  refusal and no state difference, sets `dFlyQuestBegin` and `dGoodsQuestBegin` from them, and the
  next snapshots keep both. No cheat is used. Passed with a 64-bit client (run
  `20261124-170706-net`) and a 32-bit client (run `20261124-170832-net`). `net-dialog`'s host now
  waits for `dGoodsQuestBegin` instead of three commands, as the station's traces count too.
- Not carried yet: the station's own services (nodes, micromodules, loans, deposits, treatment,
  stimulants, improvements, programs, ...), which change the human's state in the screen's code
  without a script; the dominator victory medals and a military base's promotion are given while
  the screen opens (`M_Main`). Mod UI code (`ExecuteUiCode`) and `satOnEnteringForm` script items
  are not traced. (The first services: next section.)
- Test counter: the client's `net:actions` counts the commands the host did other than dialogue
  traces (the client remembers which sequence numbers were traces). The other network tests wait
  on it instead of `net:commands`, since a station's or government's screen sends traces between
  their commands.

### Network station services (2026-11-24, checklist `p3-gov`, fourth part)

- A station's own services change the human in the screen's code (`fRuinsTalk`), with offers
  quoted from seeded values (the station's id/seed, the day, `GenerationSeed`, the ranger's
  `RandomState`), not from `Random`. Their quote and apply lines moved to
  `source/game/StationServices.pas` (for `GetPlayer`, docked); the screen keeps only texts, sounds
  and choices. The client applies the service and sends `ckStation` (19, protocol 12): location,
  action `sa*`, object id, value, money, extra, day, ids of new items. The host (the client's
  human made active, as for every command) recomputes the quote with the same function and
  refuses when it differs, then applies it; items the client got are noted as for `ckGovernment`.
- Carried now: ranger centre (nodes from the hold handed in; a micromodule bought for nodes,
  offers 1..3 as the screen numbers them; a micromodule given for nodes, by item id), business
  centre (loan with its sum/debt/due day, repayment, deposit with the rate in tenths of a percent,
  withdrawal, medical policy), medical centre (the doctor's look, which counts every disease not
  yet full-blown once more each time the list is shown: `saExamine`; one cure; cure of all;
  stimulant with the day it wears off), any station's modernization payment, a pirate, military or
  science base's special hull (into the storage there).
- Test aids: `--coop-test-stations` adds every missing station kind (not a pirate base) to the
  start star of a new game; autotest `dock <rc|pb|wb|sb|bk|mc|cb>`, `stationanswer <action> [n]`
  (answer by the screen's routine), fields `station nodes carried loan deposit policy stimulants
  diseases`, cheats `nodes`, `disease`.
- Test `net-stations-*.txt`: the client answers MS_Begin's dialogue, buys a micromodule for nodes,
  gives the new one back (its client id mapped on the host), flies to the business centre (loan,
  repayment, policy, a quarter on deposit) and to the medical centre (look, one cure, the rest,
  a stimulant). The host refuses none and the next snapshots keep the values. Passed with a
  64-bit client (run `20261124-173453-net`) and a 32-bit one (run `20261124-173914-net`).
- Not tested by a script: nodes handed in from the hold (needs carried nodes), deposit withdrawal
  (30 days), modernization (opens the station's ship screen; the station's refit there is not
  carried yet), the special hull (needs the rank and career terms).
- Not carried yet: investments, trade advice, the science base (improvements, repair, satellites,
  research programs), the pirate base (nationality, side, programs, nodes, repair, chameleon,
  sub-crack), the military base (war with Klings and pirates, promotion, repair, operations,
  travel, program rewards), the dominion, the bridge mode, the military promotion and the
  dominator victory medals given in `M_Main`.

### Network station services (2026-11-24, checklist `p3-gov`, fifth part)

- Protocol 13: `ckStation` ends with a wide string (only the new face's name uses it). New
  actions 15..31, all quoted and applied by `StationServices.pas` on both sides:
  investments (`saInvest`: the project, the star of the new station or the war subsidy's planet,
  the price), trade advice (`saTradeAdvice`), science base (improvement by item id with kind
  and detail, repair, satellite, research sales and programs), pirate base (nationality with
  race/portrait/name, side change, nodes, a program for nodes, sub-crack, chameleon, repair),
  military base (repair, programs earned, liberation operation), the promotion given as the
  military base's screen opens (`saPromotion`) and the ranger centre's medal for a beaten
  dominator series (`saVictoryMedal`).
- Investment quotes are seeded per project (terms in `StationInvestmentTerms`, subsidies and
  the war subsidy's planet search); a project used within its repeat period is not offered.
  The host refuses when the place or the price differs.
- Trade advice and the liberation operation draw from `Galaxy.RandomState`
  (`FindProfitableTradeRoute`, `TryCreateLiberationGroup`). The client sends the state it had
  before (object id), the host sets it and repeats the search: same routes and group. When the
  outcome still differs, the host logs it and keeps its own; the snapshot corrects the client.
- Unseeded outcomes (the medal from `AwardRandomMedal`, ids of the new station or ships of an
  investment, a research sale's payment when the galaxy's research differs) are the host's; the
  client's are replaced by the next snapshot, its new item ids mapped as usual. The promotion's
  equipment kind (`PickRandomItemType`) is sent instead (`saPromotion`, extra): the ship layout
  command that follows checks items by kind, and the host refused it while the kinds differed
  (run `20261124-184306-net`).
- A dialogue trace sent before a command lists the items the human got meanwhile; the
  promotion's equipment is made while the station's screen opens, so it was listed twice (by the
  trace and by `saPromotion`), and the host logged "the client got 1 items, the host 0". Items
  a station or government action carries are now left out of the trace
  (`CoopDialogs.ExcludeFromDialogTrace`).
- The science base's repair takes nodes for node-repaired weapons; the pirate base's repair is
  charged at the discounted price (the full price is paid back first, as the original does).
- A coalition ranger is offered the side change at a pirate base only when
  `PirateClanReal`; the nodes for money only with `Galaxy.ArePirateNodesEnabled` (CustomRules).
- Test aid `--coop-test-pirate-base` (with `--coop-test-stations`) adds a pirate base too.
  Autotest: cheats `rankpoints`, `pirateclan`; `stationanswer` names for the new services
  (CoopAutotest header).
- Test (`net-bases-*.txt`, `--coop-test-stations --coop-test-pirate-base` on both copies): the
  client invests, buys trade advice, improves a hull, repairs, buys a satellite at the science
  base, is promoted, takes the earned programs and orders a liberation operation at the military
  base, buys a program and the chameleon and changes sides at the pirate base. The host refused
  nothing and every snapshot matched (run `20261124-204421-net`; again after the trace fix, no item
  note: `20261124-215206-net`; `net-stations` still passes: `20261124-215555-net`).
- The bridge mode is left out (DECISIONS 2026-11-24): only mods' capital ships have it
  (`CustomBridges`; `EnterRuinsMode` swaps `DockedTo` to a proxy station outside the star). The
  military base's travel with the base (`DepartWithStation`) only shows the jump screen while
  the ranger stays docked: nothing to carry. The "war with Klings and pirates" answer only tells
  the front's state (`I_WarWithKlingAndPirates`).

### Network dominion services (2026-11-24, checklist `p3-gov`, sixth part)

- A dominion (`rstDominion`) serves a pirate (`GetPlayer.OwnerId = oiPirate`) of a pirate rank
  and credit (`PirateLicenseCash`) the service asks, while it is its star's dominion
  (`CurrentStar.Dominion = DockedTo`) and not busy; orders that move it take its energy
  (`RelocationAge`): jump for a ranger 45 and halve the rest, relocation, assault and ambush 150.
  The quotes and the changes are in `StationServices` (`Dominion*` functions) and used by
  `fRuinsTalk` and the host alike.
- Actions 32..39 of `ckStation`: a ship built (`saDominionShip`: the parts as "source:id" in
  the text, source 0 the shop, 1 the hold, 2 the storage; the shop's grid is put back first),
  an improvement, the pirate license, the jump for the ranger (object 0: called off),
  relocation, assault (the faction in value), ambush, pirate raid (`DockedTo.RandomState` before
  in the object id). The new pirate ship and its months are the host's.
- A dominion in the Coalition's start star does not live long: from day ~309 its ships shoot it
  down (hull 100% -> 34% in 4 days), and from energy 135 it leaves on an abduction trip
  (`TryStartAbductionCycle`); a ranger flying to it lost its landing order when it went
  (`TStar.HandleObjectLeavingStar`). With `--coop-test-dominion` a dominion therefore stays
  where it is and is made whole every day (`TRuins.NextDayLogic`).
- The portal (jump for the ranger) offers only stars of constellations on the map: four draws
  of a seeded random star; early in a game it often has none ("no routes").
- Test (`net-dominion-*.txt`, `--coop-test-stations --coop-test-pirate-base
  --coop-test-dominion` on both copies; cheats `piraterank`, `dominionage`, `charted` (every
  constellation on the map), `dominionshop` (a hull, engine, tanks and cargo hook into the
  dominion's shop), autotest command `stations` (place, order, dockable, hull of the stations
  around)): the client changes sides at the pirate base, buys the license, improves an item,
  builds a ship of shop parts, orders a raid, a jump and calls it off, and an assault. The host
  refused nothing and every snapshot matched (run `20261124-214920-net`).
- The achievements a human was awarded (`AwardedAchievementKeys`, in the human's save) are each
  machine's own: the client unlocked `BARON` on opening the pirate base with pirate rank 7, the
  host does not for a client's human. They are left out of the state fingerprint now.

### Network talks (2026-11-24, checklist `p3-gov`, seventh part)

- A talk (`fTalk`) is opened by `TfStarMap.RunTalkDialogs` (a click on a ship in talk mode, the
  right button's talk, a day's `TShip.RequestDialog`/`TPlanet.RequestDialog`), which runs
  `RunTalk` and, for a trade, `RunGoodsShop` in a loop until `ModalTransition` is `tmtNone`.
  Its choices are `TfTalkA` rows of the `TalkPA` panel: a method `procedure X(Action|Answer:
  PtrInt)` of `TfTalk` (85 of them) and a value; `ChoiceMouseUp` calls it. Exits only set
  `ExitCode` (`RequestClose`) and break the message with `EBreakMessageGI` (`EAbort`).
  `OnClose` with `tmtNone` ends the talk (intercom, `satOnPlayerTalkedWithShip`, a script
  ship's next day, `TalkShip := nil`): now `TfTalk.FinishTalk`.
- A network client traces the talk as the screen's own steps (`CoopDialogs`, kinds
  `stTalkEnter..stTalkClose`): the partner (ship id, or planet id with key 1, and whether
  scripted), `CodeMsgOut`, each choice (its row among the rows with a value, the routine's place
  in a table of the 85 methods, the value as both know it: an injected answer by its place in
  `ScriptDialogInjections`, a ship by id, a military remains item by id mapped with
  `HostItemId`; and the truce, extortion, partner offer and gift amounts), the return from a
  trade, `FinishTalk` and the entering/leaving script acts. The close button is a choice at
  row -1 with `FastExit`. Script calls made inside (`CallDialogMessage` etc.) are the usual
  nested steps, so a scripted talk runs with the client's `CurrentScript` and
  `ScriptDialogIndex`.
- While the talk or its trade is open (`TalkSessionOpen`, set around the loop), commands go
  into the trace and it is sent when the talk ends. The host repeats it on its hidden
  `TalkScreen`, its own talk's globals saved and set back (`TalkReplayScope`), and waits
  (`ECommandLater`) while its own talk is open.
- A trade with the ship talked with in space buys from and sells to `GoodsShopScreen.TradeRows`
  (`TShip.GetLocationGoodsEntry` with `TalkShip`), filled from the partner's hold
  (`FillShipTradeRows`, was inside `RefreshGoodsDisplay`), and changes the partner's money and
  hold (`TradeWithTalkShip`). It was not sent before; now `ckBuyGoods`/`ckSellGoods` with
  location "space" (`LocationSpace`) go inside the talk's steps, and the host refills the rows
  from its copy of the partner, checks the partner's room and money and makes both sides.
- Autotest: `talk <nearest|pirate|trader|id>` (a talk from the star map's loop,
  `TfStarMap.TalkWithShipSoon`), `talkanswer <routine> [?]`, routine names in `answers`,
  field `traders` (ships within 500 that would trade). The talk and the shop count as dialogs
  (`waitfor dialog`). Tests: `net-talk-*.txt` (`--coop-test-pirates`: truce with a hostile
  pirate, paid; run `20261124-222641-net`), `net-shiptrade-*.txt` (goods bought at the
  station, sold to a trader met on the way to a planet; run `20261124-222144-net`). A hostile
  pirate refuses to trade (`Talk.Trade.AnswerBadRelations`).
- Not covered yet: a talk the host's day starts for a client's human (`RequestDialog` checks
  the host's `GetPlayer`; section 6).

## 4. The FPC port: what matters for co-op

- Same game logic as the decompilation, ported to FPC with an SDL2 platform layer
  (`platform/`). Saves are compatible with the original; serialized fields stay 32-bit.
- `TGalaxy.XorProtectedState` (anti-cheat, `source/game/aGalaxy.pas:4024`, called at `:4390`)
  is still present. Must be disabled for state snapshots (checklist `p0-xor`).
- `GetPlayer` (`source/game/aPlayer.pas:301`) is a singleton. Measured in the decompilation:
  about 6450 references; in game logic `aShip` 370, `aGalaxy` 300, `aScriptFun` 273,
  `aRanger` 131, `aNormalShip` 122. The detailed simulation of the player's star
  (`PlayerStar`) has 124 references in 15 files. These are the core co-op obstacles.
- Inventory of `GetPlayer` in the four core files (2026-11-21): [GETPLAYER.md](GETPLAYER.md).
  The port has 1032 references there: 528 mechanical ("is it a human?"), 427 that need
  "for each human" or "which human", 77 UI. Another 434 sit in other logic units.
- Human player list (2026-11-21, checklist `p1-index`, `p1-ishuman`). The original's
  `TGalaxy.PlayerRangerIndex` was an index into `Galaxy.Rangers` that only `SetPlayer` and
  `TRanger.Destroy` (index shift on delete) maintained; the save never wrote it (it writes
  `GetPlayer.Id`, and the load reused the field as a temporary id). It is now
  `TGalaxy.HumanPlayers: TList` of `TPlayer` in join order, not owned, with
  `IsHuman/AddHuman/RemoveHuman`; the global `IsHumanPlayer(Ship)` (`aPlayer.pas`) asks the
  current galaxy. `SetPlayer(P)` makes P the active player and registers it as human;
  `SetPlayer(nil)` only clears the active player. A human leaves the list when its ship is
  destroyed (`TRanger.Destroy`, `TShip.Destroy`); the list is freed last in
  `TGalaxy.Destroy`. Save tag 255 already creates a `TPlayer` for each such ship in a star,
  so several players will load as `TPlayer`; the save format is still one player
  (`p1-save`). Verified with `run-save-probe.py` (it now checks after the new game and every
  day on both sides: exactly the local player is human, it is one of the 51 rangers, a
  second human can join and leave) and with `run-game.ps1 -Load` on the probe save.
- Active player (2026-11-21, checklist `p1-local`). `GetPlayer` is now "the active one of
  the humans"; `SetActivePlayer(P)` (`aPlayer.pas`) switches it and refuses a non-human.
  Per-player state that the original kept in globals moved into `TPlayer` fields, so a
  switch loses nothing: `PendingPlayerFollowTarget` -> `FollowTarget`,
  `PlayerAutomaticControl` -> `AutomaticControl`, `PlayerEquipmentBrokenThisTurn` ->
  `EquipmentBrokenThisTurn`, `PlayerOldQuests` -> `OldQuests` (owned and freed by
  `TPlayer`), `TurnsSinceLastRequestToPlayer` -> `TurnsSinceLastRequest`,
  `TurnsSinceLastShipMessage`, `PlayerDialogueRequestCount` -> `DialogueRequestCount`.
  175 references became `GetPlayer.X` (same behaviour for one player, nil-guarded where
  the player can be missing); `TGalaxy.NextDay` advances the counters of every human, and
  `TShip.Destroy` clears every human's follow target. The save still writes these values
  once, for the active player, in the same place (`p1-save` extends it).
  - Deliberately still global: `PlayerStar` (the detailed star, phase 2),
    `WingmenPendingLeadershipPenalty` (a scratch list rebuilt every day), and screen state
    of the local UI: `PlayerHoldEntries`/`PlayerHoldShip` (`fShip2`), the temporary shop
    grid `TemporaryShopSlots/Planet/Station` (`fEquipmentShop`),
    `PendingEquipmentPurchasePrice`, `HangarScreen`. A hot-seat switch must reset or rebuild
    them (`p1-hotseat`).
  - Verified with `run-save-probe.py`: a second bare `TPlayer` joins at the first one's
    home planet; each sees only its own state after `SetActivePlayer` both ways; a full
    galaxy day runs with two humans (the inactive one's request counter advances by 1);
    freeing the second clears the first one's follow target and leaves one human. Then
    the usual 5 save/load days match. `run-game.ps1 -Load` reaches the station screen.
    Not yet exercised interactively: star-map orders (follow, autopilot) in the UI.
- `IsHumanPlayer(X)` checks `X = CurrentPlayer` first, so with one human it equals the
  original `GetPlayer = X` exactly, also during `LoadFromBuffer` (the global `Galaxy` is
  nil there until the load finishes: `aSaveLoad` sets it aside as `LoadingGalaxy`).
- p1-logic, first pass (2026-11-21): `tools/coop/getplayer_convert.py` rewrote 117 `if`
  statements in `aShip`, `aGalaxy`, `aRanger`, `aNormalShip` (173 references):
  `GetPlayer = X` -> `IsHumanPlayer(X)`, and inside the branch that runs only for X,
  `GetPlayer.Y` -> `TPlayer(X).Y`. It works per statement on a token parse and skips
  anything ambiguous: a test that is not in a plain `and` (for `=`) or `or` (for `<>`),
  GetPlayer in the non-player branch, two different objects, an early
  `Exit/Continue/Break` with GetPlayer later in the routine (except a top-level
  `if GetPlayer <> X then Exit`, whose rest of routine is the player's part), and any
  player branch that shows something to the player. Rerun it until it reports nothing
  (one more statement became convertible after the first pass). Skipped now: 225 by
  condition shape (mostly "for each human": `GetPlayer.CurrentStar`, `GetPlayer <> nil`),
  153 because they show something (camera anchors 18, galaxy events 13, message bubbles
  12, achievements 25, score screen 7), 20 with GetPlayer in the non-player branch, 11
  early exits. `--skipped` lists them with the reason.
- Single-player equivalence check (2026-11-21). The probe has a fixed-seed mode:
  `SR_COOP_PROBE_SEED=<n>` makes `TGalaxy.Create` seed the RNG with n instead of
  `Randomize` (`CoopForcedGenerationSeed`) and skips the two-human switch test;
  `SR_COOP_PROBE_DUMP=1` also writes the serialized galaxy of each host day
  (`galaxy-<crc>.bin`, CRC logged as `fingerprint,<day>,<crc>`).
  `tools/coop/compare_galaxy_dumps.py <run A> <run B>` compares two runs day by day.
  Two runs of one build are identical except 80 four-byte script values that hold heap
  addresses (type byte `02` then a pointer, in script state near the end of the buffer);
  the tool ignores exactly those. HEAD (`b3bee93`) with the same hook versus this work
  (p1-index, p1-local, the 117 rewrites), seed 123456789: **all 5 days identical**.
  Coverage is what the probe plays: a docked player, AI and galaxy simulation; player
  combat and travel paths are not exercised by it.
- The probe's host could fail with `EFOpenError` reading the viewer's `.ack` right after
  the viewer renamed it into place (seen once in five runs); it now retries.
- Per-player message bubbles (p1-separate, 2026-11-21). The original kept one global
  doubly linked list (`FirstPersistentPlayerMessage`/`LastPersistentPlayerMessage`,
  `Globals.pas`) under `PersistentPlayerMessageLock`; only `aSaveLoad` (save/snapshot) and
  `fPanelMain` (the bubble bar) read it directly, everything else goes through 13 routines
  (`AddOrUpdatePlayerBubble`, `FindPlayerBubbleByKey`, `RemovePlayerBubblePages`, ...).
  Now each human has a `TPlayerMessageBox` (First/Last/Owner), kept in `Globals` by player
  object (no field in `TPlayer`, so no new unit dependency):
  - `PlayerMessages` is the active player's box; the 13 routines keep their names and work
    on it, so the UI and the save are unchanged. `<Name>For(Player, ...)` address one
    player's box (`tools/coop/split_player_messages.py` generated both from `<Name>In(Box)`).
  - `SetPlayer`/`SetActivePlayer` call `SelectPlayerMessages`. `UnassignedPlayerMessages`
    holds messages while no player is active (a save puts its messages there before its
    galaxy and player exist; `TGalaxy.Create` clears it) and the next selected player takes
    them over. `PlayerMessageBox(P)` for a P without a box also answers the unassigned box
    while nobody is active, so storage bubbles built during a load update the loaded ones
    by key as before. `TPlayer.Destroy` calls `ReleasePlayerMessages` after inherited
    Destroy; with nobody else active the messages stay in the unassigned box, as before.
  - The save stores the active player's list in its original place and every other
    human's in the co-op block (format 168, see below). Pruning
    (`PruneExpiredPersistentPlayerMessages`) runs on the active box only; lifetimes are
    turn based, so another player's box catches up when it becomes active, except the
    "radio disappears outside normal space" rule, which is checked at that moment.
  - All `TPlayer` methods (21 calls in `aPlayer`) now use `...For(Self, ...)`.
- Galaxy events carry the human they are about (p1-separate, 2026-11-21):
  `TGalaxyEvent.PlayerId` (ranger Id, 0 = galaxy-wide or unknown), set by
  `AddGalaxyEvent(Type, Galaxy, Player)`; with Player nil, `Player*` event types get the
  active player as before. Saved from format 168 on; events from older saves have 0, and
  `IsAbout(Ship)` counts those for everyone. Readers that mean one player filter with
  `IsAbout`: the beacon penalty (`TShip.UseDominatorTransmitter`) and the subportal reward
  penalty (`ab_ShipAI`, local player). Scripts (`SF_GalaxyEvent*`) still see all events.
- The converter (`getplayer_convert.py`) now rewrites, inside the branch for X, the 7
  bubble routines to `...For(X, ...)` and `AddGalaxyEvent(...)` to pass X. Second pass:
  19 more `if` statements, 21 bubble/event calls. Left as "shows to the player": 134
  (film camera 23, achievements 27, score screen 8, talk/screen state, `HasPlayerQuestHistory`).
- Verified (2026-11-21): the probe's two-human test (`CheckPlayerSwitch`) now also checks
  that money (`SetMoney`), hold (`CargoGoods`), rating (`ExperienceByPirates`), journal
  (`AddJournalRecord`), bubbles and events stay with their own human across
  `SetActivePlayer`, and that freeing the second human drops its box. The fixed-seed
  fingerprint now includes the active player's bubbles (2326 bytes in that run): HEAD versus
  this work, seed 123456789, all 5 days identical. `run-game -Load` of a probe save:
  no warnings or errors, but it opened on the ruins screen, so the bubble bar was not shown.
- p1-logic, combat `each` group (2026-11-22). AI target selection already walks every ship of
  the star and judges it by relation, chance to win and so on, so it attacks any human like
  any ranger; what was tied to the active player were the special cases around "the player".
  Now they hold for every human (helpers in `aPlayer`: `HumanPlayerCount`/`HumanPlayerAt`
  over `Galaxy.HumanPlayers`, `IsHumanDefendTarget`, `IsHumanKillTarget`, `IsHumanInStar`,
  `IsHumanInNormalSpaceOfStar`; with one human each visits exactly `GetPlayer`):
  - Chameleon: `TShip.IsHumanChameleonEffectiveAgainstSelf(Human)` (the old function asks it
    for GetPlayer); rangers, transports, warriors and flagships target every human in the
    system whose chameleon fools them. Klings: camouflage (`IsPlayerCamouflageEffective`),
    detection (`DetectAttackingPlayer`, bubble to that human) and the Bertor leader choice
    (every disguised human is a candidate, in human order) use that human's own
    `ChameleonLogic`/`ChameleonDetected`.
  - Truce: a ranger or pirate does not shoot a human that has a truce with it.
  - Pirates: the protection for the player early in the game and the difficulty factor, the
    "stop at the player" break, the pursuit exemption and the incidental-enemy rule apply to
    every human; pirates and pirate rangers go for any human's defend-ship quest target and
    leave any human's kill-ship target alone.
  - Junk the AI would blow up (`TShip.NoHumanWantsItem`, pirates 600/0.2, warriors and
    transports 800/0.1): kept while any human could want it; one random draw per human in
    human order, as the original made for the player.
  - Asteroid shooting (klings, warriors, transports) and the Blazer, Keller and Terron day
    logic (heal when no human is there, engage only with a human there, Keller's jump
    interval) ask "a human in this system". A boss cannot die while no human is in its
    system (`ApplyDamage`: in normal space there; `ApplyExplosionDamage`: in the star).
  - `ApplyDamage`: kling camouflage for a human attacker or target, health effects of a
    human attacker, script-ship `Hit` from a human, its partner or tranclucator, the
    `PlayerTranclucatorKillsShip` event for its owner, explosion god mode. Micromodule loot is
    scaled to the human who made the kill, else to the active player.
  - Quest targets, a real hot-seat bug: `TRanger.RefreshPlayerQuestTargets` refreshed
    `QuestTargetKillShip/DefendShip/DefendStar` only for the active player, so another
    human's could stay on a ship whose quest had ended. It now runs for every human.
    `ProcessShipDestructionQuests` (always called on GetPlayer, walks every ranger's quests)
    used Self for the relations, status bubble, archive and target refresh of each quest; for
    a human's quest that is now that human (`PublishQuestStatus` also posts to its owner's
    bubbles). AI rangers' quests keep the original behaviour, Self included.
  - Not in this pass: a non-active human's death (no `PlayerDeath`, the ship is removed like an
    AI's; the rescue capsule is phase 5; `TShip.Destroy` removes it from `HumanPlayers`, so with
    2 humans the hand-overs just stop. Seen in the playtest `20261123-131238-game`, pirates
    hitting the first human every day in the start star; since 2026-11-23 the star's day logs
    the warning "<name> was destroyed in <star> on day <n> while not active"), extortion, truce and ransom talks with a non-active
    human (they are answered as for an AI ranger: `param` group, needs the remote UI), the
    script flag `HitPlayer` (phase 6), the `Notify*` radar messages and
    `NotifyCompanionDeath`, and the Dominator invasion and rank scaling to the player.
  - Verified: fixed seed 123456789, HEAD versus this work, all 5 days identical (save sizes
    differ by a few bytes from run to run anyway: 504117-504122 for this seed). Joined mode,
    2 and 4 players, busy (3) and quest (2) modes pass. Not yet seen in play: AI and pirates
    attacking the non-active human, which is what `p1-ai` asks for.
- p1-logic, radio messages and daily bookkeeping (2026-11-22). Everything here used to address
  "the player", and in hot-seat that is whichever human happens to be active when the day is
  computed (the last one of the round), so another human lost its messages, its bank and its
  wingmen's penalty, or got someone else's.
  - Radio (`TShip.Notify*`, 11 routines in `aShip`): unit-level helpers `HumanHearsRadio`
    (the human is in the speaker's star, in normal space, with either ship inside its radar
    range), `RadioHeader`, `PostRadioBubble` and `PostPartnerRadio`. Every human who hears
    gets the bubble in its own box (`AddOrUpdatePlayerBubbleFor`). The text comes from
    `LookupTalkText`, which picks variants with a seed, not the global RNG, so building it
    per human changes nothing else. `NotifyFearCargoDrop` inlines `LookupVisibleTalkText` for
    the listening human and asks that human's chameleon.
  - A wingman leaving a human leader (`NotifyPartnerBreak/Expired/Rebellion` and the 4
    pirate ones): the talk screen (`ShowPlayerDialogue`, it blocks the day thread until the
    UI answers) stays for the active human; another leader gets the same words as a radio
    bubble addressed to it (`fTalk` offers only answers that change nothing for these kinds).
    The script hook `satOnShipTalkedWithPlayer` runs only with the talk screen.
  - Death of a wingman or tranclucator: `TShip.CompanionHuman` (the human whose partner or
    tranclucator the ship is) gets `NotifyCompanionDeath(Human)` and, for a tranclucator,
    its storage bubbles refreshed.
  - Bank, deposit prize, ranger center New Year and satellite exploration (`aGalaxy`):
    `ProcessBankDebtAndDeposits`, `ProcessRangerCenterNewYearEvent` and
    `ProcessPlayerSatelliteExploration` loop over the humans in join order and call
    `ProcessHuman...(Human)`; `TryAwardDepositPrize(Human)`. Their galaxy events carry that
    human. Two humans can win a deposit prize from the same business center on the same day:
    the second gets the next most expensive item, because the first one leaves the shop.
  - `CountExistingSatellites(Human = nil)`: the human's stored and deployed satellites, those
    in space and in ships' holds, but not in another human's hold. The original counted the
    whole galaxy against the player's limit, which with several humans would share one limit.
  - `CompleteDay`: every human's afterburner stops when its engine wears out (the long-travel
    interrupt only for the active one, the only one whose flight goes on by itself); the hole
    removal and the random hole spawn run while any human exists, and a new hole never opens
    in any human's star. The Dominator series news (`TerronWin`, `KellerWin`, `BlazerWin`) go
    to every human (`AddOrUpdateBubbleForEveryHuman`, `aGalaxy`). Achievements stay as they
    were (local, active human). (Later per human: "Achievements per human".)
  - `TGalaxy.NextDay`: equipment cache, artefact analyzer news and the wingmen listed for the
    leadership penalty for every human. That list is filled only there, from the player's
    star, so wingmen in another human's star used to miss the penalty (see hot-seat step A).
  - `ProcessCoalitionDefeat` (the pirate victory): it now fires when any human is a pirate
    away from the main pirate planet's star, and updates the series news and posts the result
    to every human. What a pirate victory means for coalition humans in the same galaxy is
    open (section 6).
  - Achievements tied to these events (`CREDITOR`, `ARCHEOLOGY`) count only for the active
    human, as the local machine's; the network phase must send them to the owner's machine.
    (Done in `p6-ratings`: "Achievements per human".)
  - Not in this pass: `TStar.NextDay` (31 refs), `ShowMessageToPlayer` and the talk texts
    (`param`), the AI scaled to the player, "not in the player's star", and the `GetPlayer
    <> nil` gates in `TGalaxy.NextDay` (the active human's death, the capsule of phase 5).
  - Verified: fixed seed 123456789, HEAD (run `20261122-180416`) versus this work, all 5 days
    identical. New probe check in the plain N-player mode (`CheckBookkeeping`): on the first
    day the second human is in space and not active (the others docked), `NotifyMoneyDemand`
    and `NotifyPartnerBreak` with it give it 2 bubbles and the first human none, without a
    talk screen (it would hang the probe); a debt due today and a deposit are counted each to
    its own human (`ProcessBankDebtAndDeposits` called directly); then the first human's
    deposit counts one day a day for 4 more days, whichever human computes the day. The old
    code fails it (the radio asked the docked active human, the bank counted only that one).
    Passed with 2, 3 and 4 humans; joined, busy (3), quest (2) and pirates (2) modes pass. UI:
    a 2-human probe save loads and hands the turn over, no warnings or errors.
- Victory and keeping up with the humans (2026-11-22, decisions in DECISIONS.md "Team and
  side" and "No hidden scaling"). Facts behind them:
  - The original already separates the pirate career (`rcPirate`, robbing), the pirate clan
    (`TPlayer.PirateClanReal`, joined at a ranger center) and the side (`OwnerId = oiPirate`,
    changed at a pirate base; back to the coalition while `CoalitionDefeatedTurn = 0`).
  - Endings (`fGameEnd`): `GameEndReason` above 4 is a pirate victory (`FormGameEnd.WinPirate<n>`),
    4 the Terron conversion, 2 death; the Dominator victory goes through the scripts and the
    ranger center. The score (`fScore`) is experience x difficulty percent / years^1.3.
  - Enemies are not scaled to the player: Dominators follow the 8 difficulty settings
    (`DifficultyLevels`, e.g. [2] the Dominator research material) and the tech level, which
    `RefreshTechLevel` takes from the coalition and pirate planets' inventions. The player is
    read for AI rangers' catch-up (`TRanger.SimulateUnseenProgression`, `NextDayLogic`,
    `ImproveRandomEquipment`, `GenerateExtraWeapon`, the warriors', pirates' and transports'
    day logic and starting ranks), for the coalition's liberation group (player strength x 2,
    `TryCreateLiberationGroup`) and for the Dominators' early grace (`TKling.FindKellerAttackTarget`:
    not the player's home star before about 800 days scaled by difficulty; warm-up distance from
    the player's star there and in `CoordinateSeriesInvasions`).
  - Done: `aPlayer` helpers `BestHumanWealthInBestRanger`, `BestHumanStrengthInBestRanger`,
    `BestHumanPlaceInRating`, `HighestHumanRank`, `HighestHumanPirateRank`, `StrongestHuman`,
    `IsHumanHomeStar` replace the player in all those places; `aKling` keeps every human's star
    clear in the warm-up and posts the analyzer news to every human with an analyzer. The pirate
    victory (`ProcessCoalitionDefeat`) needs every human on the pirate side, none of them in the
    main pirate planet's star. Still on the active player: the order in which
    `FindKellerAttackTarget` walks the stars (`GetPlayer.CurrentStar.StarDistances`), and the
    rank tests of talk texts and the military base shop (`param`).
  - Verified: fixed seed, all 5 days identical to HEAD (run `20261122-180416`); the probe's
    N-player check (`CheckBestHuman`) sets extreme values on two humans and finds each axis'
    best whichever is active; all probe modes pass. The pirate victory itself is not exercised
    (it needs a galaxy without coalition systems).
- p1-logic, `TStar.NextDay` (2026-11-22). The star's day ran "the player" tests on every ship,
  so a human who was not active was handled like an AI ship:
  - Now for every human (`IsHumanPlayer`): no forced cargo drop when overloaded; picked items
    re-equipped only under autopilot; the cargo hook pulls along the human's own path; the
    `satOnMissileHittingObject` hook runs on the missile's owner; bomb kills
    (`BombKillsThisTurn`) go to the bomber; the cheat mods (stasis, god, ammo) cover every human;
    an asteroid within reach of a human keeps it from respawning; the follow order is dropped for
    every human whose target left the star.
  - `TStar.ProcessPlayerAsteroidKill(Human, ...)` (also called from `aShip`): money, relations,
    counter and message go to the shooter; the sound and the Steam progress only for the active
    human.
  - "Not in the player's star" in `NextDay`: dead rangers are relocated and the Terron jumps away
    only where no human is (`IsHumanInStar`). Storage bubbles are refreshed for every human when a
    station dies.
  - `ProcessSystemLiberationRewards` (`aNormalShip`): rewards, landing at the ceremony and the
    `PlayerLiberatesSystem` event for each human on its own (event carries that human); the news
    of a system changing hands goes to every human (`PostLiberationNews`), with the sound for
    those in that star. It is called with the first human as the source ship (only its seed picks
    the news variant).
  - Left on the active human: the film (radar range, camera, combat flag, `InterruptLongTravel`),
    the ammo tamper check, the death of a human (`RecordPlayerResult`, phase 5, the capsule) and
    `ProcessShipDestructionQuests`, which already walks every ranger's quests. A ship destroyed by
    its own item waits while the active player is not on screen 16; a non-active human does not
    wait, as in the original for any other ship.
  - Verified: fixed seed, 5 days identical to HEAD; the probe's N-player check calls an asteroid
    kill for the non-active human and checks that only its counter moves; all modes pass.
- p1-logic, the rest of the four files (2026-11-22): "not in the player's star", `param` and a
  final pass over what was left. `GetPlayer` in the four files: 605 -> 440 (`aShip` 199, `aGalaxy`
  165, `aRanger` 67, `aNormalShip` 9); `IsHumanPlayer` 217. Inventory now: identity 154, follow
  89, each 69, param 5, global 62, ui 61; other logic units 281.
  - "Not in any human's star" (`IsHumanInStar`): `TryRelocateUnseenShip` (no human keeps the ship
    for its quests, is its partner or is the ship itself), `ReplenishStationType`,
    `HandleObjectLeavingStar`, the visible talk text of `LookupVisibleTalkText`, the wingman
    offer of `TryRecruitWingman`. `AssignTextQuestsToPlanets` puts text quests near any human
    (80 around its star).
  - `param`: the routines take the human (`XFor(Human)` or an extra parameter; the old name
    calls it with `GetPlayer`, so the UI is unchanged): `GetSpaceInfoTextFor`,
    `GetGreetingTextFor`, `ShowMessageToHuman`, `SelectSituationalMessage(Automatic, Listener)`,
    `SelectTreasureMapPlanet/TryDropTreasureMap(Human)` (the map goes to the attacker),
    `HasPlayerQuestHistory(..., Human)`. `GenerateQuestOffer` runs on the ranger itself (it is
    always a human) and never offers to kill or defend another human. Chatter in
    `TNormalShip.NextDay` goes to every human in the star within the ship's radar range, each
    with a text chosen for that human.
  - Per human now: storage at a destroyed station (`TShip.Destroy`), the tranclucator search of
    `IdToShip` (every human's storage; during the load the active player is searched too, the
    list holds only it until stage 50), captain portraits (a human keeps its own; no AI ranger
    takes a face any human of its race has), the decorated captain of `SimulateUnseenProgression`
    (`MostDecoratedHuman`), tech knowledge messages at a planet or ruins, the cheat mods (stasis,
    god against asteroids, technic), scanner sight of the human's own partner, a queued jump,
    bomb kills, the failed quest news and the cowardice award (counted in the human's own
    history; an AI ranger still counts the active player's, as the original), bad kill awards,
    the tranclucator assist event, the liberation micromodule (one the human needs), the
    eminent career ships, the standing of an AI ranger whose partner is a human.
  - Star control (`GetControlPresence`, `ResetControlFaction`): every human counts as the player
    did (also while docked for up to 2 days), and the first human whose party is in the star
    breaks a kill tie with its side. `PlayerPartyPresent` stays the active player's party (it
    drives the `DEFENDER` achievement and the galaxy map). Freed prisoners on a capture never
    include a human.
  - Left on the active human: talk screens (`OpenPlayerConversation`, `ShowPlayerDialogue`),
    extortion, truce and ransom talks (`TryExtortShip`, `Build*ExtortionResponse`,
    `BuildTrucePaymentResponse`: a non-active human is still answered as an AI ranger; needs the
    remote UI), the film, camera, achievements and score screen, the death of a human (phase 5),
    `GetPlayer <> nil` gates of `TGalaxy.NextDay` and `CompleteDay`, save/load and turn control
    (`global`), `FindKellerAttackTarget`'s star order. Out of the four files and not fixed:
    `aRuins.pas` (`GetPlayer.RuinsProxy <> Self`, two places) lets a non-active human's ruins
    proxy raise a `RuinsDestroyed` event.
  - Verified: fixed seed 123456789, all 5 days identical to HEAD (run `20261122-225707` versus
    `20261122-180416`); joined, 2, 3, 4 humans, busy (3), quest (2) and pirates (2) modes pass
    without warnings. New probe checks: the quest history of the non-active human is its own
    (`CheckPlayerSwitch`); `CheckTalkAndStorage` sends `ShowMessageToHuman` to the non-active
    human (1 bubble for it, none for the active one), builds its chatter, info and greeting
    texts, and frees a station with its storage entry. UI autotests `separate.txt` and the new
    `space.txt` (both humans take off, 12 days in space) pass. Once with 3 humans the viewer
    could not open `day-1.sav` (the host was still writing it, like the known `.ack` retry);
    two reruns passed.
  - `tools/coop/getplayer_convert.py` has nothing left to convert: its one remaining match is a
    false positive in `TGalaxy.SaveHumanPlayers` (`if Player = GetPlayer then Continue`). It
    now counts lines on LF too (the files may be checked out with LF).
- Save format 168 (p1-save, 2026-11-21; decision in DECISIONS.md). Every ship object,
  including every `TPlayer`, is already saved inside its star (tag 255 = `TPlayer`), and
  ships in hyperspace are listed by id (`ShipsInTransit`), so all humans' ships, money,
  hold, journal and `TPlayer` fields were in the save before; only "who is human" and the
  per-player state that the original kept in globals were missing. Added:
  - a block at the end of the galaxy data (`TGalaxy.SaveHumanPlayers/LoadHumanPlayers`,
    after the last `CustomRules` byte; `SaveEditableState` writes elsewhere): the humans in
    join order by ship id; every human except the active one follows with its follow
    target id, `TurnsSinceLastRequest`, `TurnsSinceLastShipMessage`, old quests (same
    encoding as the original list, now `SaveOldQuests/LoadOldQuests`) and message bubbles.
    The active player's values stay in their original places. `AutomaticControl`,
    `DialogueRequestCount` and `EquipmentBrokenThisTurn` were never saved for the original
    player either. The load reads the block at stage 50, after `SetPlayer` (stage 16) and
    all ships, so the other humans' bubbles land in their own boxes;
  - `TGalaxyEvent.PlayerId` after each event's text data.
  The memory snapshot uses `Galaxy.SaveToBuffer` too, so it carries the block.
- Verified (2026-11-21): the probe now keeps a second human (`CoopProbeSaved`, with a
  follow target, a counter at 5000, an old quest, a journal record, a bubble and an event)
  through all five days. The viewer loads it back from every save; host and viewer agree
  on every human's id, money, counters, old-quest and bubble counts (`HumanFields`, part
  of the `.ack` state). The fixed-seed fingerprint is written in format 167
  (`CurrentSaveVersion := 167` around the save): previous commit versus this one, seed
  123456789, all 5 days identical. `run-game -Load`: a 167 save of the previous build and
  a 168 save with two humans both load without warnings or errors.
- `run-game.ps1` once did not reach the load (no `TfGameLoad` in 30 s). That run also
  logged creating `Documents\SpaceRangersHD\CFG.TXT` and started fullscreen at desktop size,
  as if it had no run profile. The cleanup still removed the folder, and the rerun loaded
  normally. Cause unknown; the earlier one-off 30 s load delay may be the same thing.
- Hot-seat turn engine (p1-hotseat, step A, 2026-11-21). Only the active player's star
  waited for orders: `TGalaxy.NextDay` simulates every other star in advance, during the
  film, so a second human's star ran its day before that human gave orders. Now:
  - `TGalaxy.NextDay` skips the active player's star as before and puts every star with
    another human into `TGalaxy.DeferredHumanStars`; `ProcessPlayerStarTurn`
    (`ThreadCalc.pas`) runs them with `Galaxy.RunDeferredHumanStars(PlayerStar)` right
    after `PlayerStar.NextDay`, before `CompleteDay`. They run with
    `PlayerStarDayPrepared = False`, so they prepare their day inline like any galaxy-job
    star, and without a film. Leftovers (a galaxy job whose player-star half never ran)
    are run at the start of the next `TGalaxy.NextDay` with a warning. Their wingmen got
    no leadership penalty until the bookkeeping pass of 2026-11-22 (below), which lists the
    wingmen of every human's star for `ApplyWingmanLeadershipPenalty`.
  - The deferred star ids are saved at the end of the co-op block (Word count, DWord ids),
    because a save falls between the two halves of a day. This changed the unreleased 168
    layout; 168 saves made before it do not load.
  - Every human skips the ranger AI: `TRanger.NextDay` compared with `GetPlayer`, so a
    second human was flown by the AI; now `IsHumanPlayer(Self)`.
    `ProcessPendingPlayerFollowTargeting` uses that human's own follow target and
    automatic control.
  - Inside `TPlayer` methods the original wrote `GetPlayer` for `Self` (54 uses, e.g.
    satellites, transmitters, character preset storage, `CreateRuinsProxy`). With a second
    human that is the wrong player: `CreateRuinsProxy` put the proxy into the active
    player's star and then removed it from its own, `EListError: List index (-1)` on the
    first save. All of them are `Self` now.
  - Verified: the probe puts the saved second human in another star (planet of the first
    player's race), takes off, then gives a move order 400 units away. Every day its star
    is simulated exactly once (`DaysSincePlayerVisit` +1, 0 on the join day, which the
    galaxy half computed before the join), it stays the only deferred star after the
    galaxy half, it reaches the goal and keeps no other order. The follow target and the
    deferred list go through every save (`HumanFields`). Fixed seed 123456789 against the
    p1-save commit: all 5 days identical.
- Hot-seat turns in the UI (p1-hotseat, step B, 2026-11-21):
  - Where a human ends a turn: `TfStarMap.EndTurnClicked` (space, then the turn film),
    `TfPanelMain.EndTurnClicked` (planet or station, no film; the hangar calls it), and the
    takeoffs `TfPlanetNO.TakeoffClicked`, `TfPanelRuins.TakeOffForStationTravel`,
    `TfHangar.TryTakeOff` (a day passes, then the star map with the film). Days also pass
    in `fJump`, the arcade (`ab_MainForm`) and after planetary battles (`TfStarMap.OnOpen`):
    step D. A long flight goes on by itself during the film (`UpdateTurnCalculation` ->
    `ShouldContinuePlayerTravel`); with several humans that is off, except
    `KeepFilmRunning`, which only scripts set.
  - The film ends in `TfStarMap.ProcessTurnFilm` (stage 26): wait for the galaxy job, then
    `QueuePlayerStarPreparation` + `StartScriptRequestThread`, wait for idle or a talk
    request, `StartOrderMode`. `TfStarMap.WaitForTurnOrTalk` (ResumeMode `smrWaitForTurn`)
    does the same wait. `TPlanet.RequestDialog` blocks the calculation thread until the UI
    answers, while the player is in normal space, so preparing a star of a player in space
    must not be awaited synchronously.
  - `TStar.PrepareNextDay` and the prepare part of `TStar.NextDay` both ran the presence
    block (`DaysSincePlayerVisit`, `PlayerPresenceLevel`) for "the player's star"; the
    player's star ran it twice a day. Now it tests "any human in the star"
    (`TGalaxy.HasHuman`), and `BombKillsThisTurn` resets for every human there.
  - A screen goes to another one through `RequestedScreenId` and `RequestClose(1)`, or the
    load panel's shutters (`ActiveLoadPanel.StartClosingShutters`); to the star map through
    the loading screen (`ScreenLoadMode := 2; PostLoadScreenId := screenStarMap;
    RequestedScreenId := screenLoad`). The star map opens centred on `SpaceViewPosition`
    (`TfStarMap.SetMapCenterManually` has no effect while the map is closed). Where a player
    goes on: docked -> `screenRuinsTalk`, planet -> `screenPlanet`/`screenPlanetNO`, else
    the star map (as `TPlayer.CloseRuinsModeScreen`).
  - Texts come from `LanguageDataConfig` (`CFG\<Lang>\Lang.dat` plus the mods'), read
    with `LocalizedText('Path.Key')`; `<Player>` becomes the active player's highlighted
    name. `SR_DUMP_LANG=<file>` (new) writes the loaded data as UTF-16 text; `--language=
    russian|english` picks the language. The co-op texts are in `source/game/CoopText.pas`
    and are merged after the mods. Terms of the original: "Конец хода" / "End Turn",
    "рейнджер" / "ranger"; a plain message is `ShowMessageBoxGI(Screen, Text, mbgOK)`.
  - Verified: the probe plays real rounds through `TGalaxy.HotSeatHandOver` (and the
    preparation the UI starts): every star runs exactly one day per probe day and its
    prepared-minus-run count never drifts from the start (the new-game generation leaves
    it off by one for some stars, in the original code too); the second human's star
    waits prepared after it handed the turn over; host and viewer agree on the round state.
    Fixed seed: identical to before. In the UI (`tools/coop/ui-steps.ps1`, a two-human
    probe save): End Turn at the station shows "Ход рейнджера CoopProbeSaved.", OK opens
    that human's star map centred on its ship with its money; its End Turn computes the
    day with the film; its next End Turn hands back to the first human at the station.
    No warnings or errors in the log.
- New game with several humans (p1-hotseat, step C, 2026-11-22):
  - `--coop-players=N` (`Rangers.dpr`, 1..`MaxHumanPlayers` = 4, anything else logs a warning
    and keeps 1) sets `CoopNewGamePlayers` (`aGalaxy.pas`); every new game of that session
    starts with N humans. No option: the new game is exactly the original's.
  - `TThreadCreateNewGame.Execute` (`fGameSettings.pas`): at stage 7, after the first player,
    humans 2..N are created the same way (`RollCareer`, `InitializePlayerAtPlanet` at the home
    planet, `RollCareer` again: the original rolls the career twice because the initialise
    resets it), added with `Galaxy.AddHuman`, relation 100 to the home planet, named
    "<first name> 2" and so on. They copy the first one's race, preset, portrait, skills and
    starting items; choosing per player is the lobby's (phase 3). Stage 15 (AI rangers'
    "unseen progression") skips every human, not only `Rangers[0]`. Stage 18 (dock at the
    ranger center, starting skills, two items into the station storage, `ApplyCharacterPreset`,
    storage bubbles) runs for each human in `HumanPlayers` order, the first one first, so for
    one human the RNG order is unchanged. Hulls differ by up to 30 (the preset rolls the hull
    from the ranger's own `RandomState`); money is the same (`SeededRandomFloatRange` of the
    generation seed).
  - The extra humans are created before stage 13, where planets buy AI rangers while
    `Rangers.Count < 1.2 * coalition stars`, so they take AI rangers' places (decision in
    DECISIONS.md).
  - Still only for the first human: `RunGlobalScriptsForContext` and the scripts' start
    messages (the probe's first human has 1-3 bubbles, the others 1: their storage bubble),
    the tutorial (phase 6, `p6-owner`), `LastLoadedPlayerName`.
  - Probe: `SR_COOP_PROBE_PLAYERS=N` (2..4) generates the campaign with N humans instead of
    the later join: all start at the first one's ranger center with their own ship, money,
    equipment (no shared objects) and 2 stored items; human 2 takes off and flies a move
    order; no star is deferred (all humans share the player star); 5 hot-seat days with
    saves, the viewer agrees on every human's money and free cargo (`HumanFields`).
    Verified with N = 2, 3, 4 and 10 more runs with 3: the docked humans' money and cargo
    never change. Fixed seed 123456789 against the step B baseline: all 5 days identical.
  - UI (`ui-steps.ps1 -GameArgs '--coop-players=2'`, no `-Load`: main menu, New Game, start,
    intro): both rangers at the ranger center; End Turn shows "Ход рейнджера <name> 2.", the
    second one's station screen with its own free cargo; its End Turn computes the day; the
    next End Turn hands back to the first. No warnings or errors. The hand-over log line now
    lists every human's money and free cargo, with Cyrillic names (`WideFormat`; `Format`
    turned them into `?`).
  - Unexplained, seen twice: in the first two UI runs (seeds 1588761424 and 952684294) the
    panel showed free cargo 125 and 165 and money 5760 on day 1 for the two rangers, and 155,
    135 and 5890 on day 2. A difference of 40 is more than the hull roll allows, and nothing
    was done between the days. Not reproduced in 5 later UI runs (with and without the new
    log line) and 14 probe runs. Those runs had no per-human log; if it shows up again,
    the hand-over line says which ranger changed.
- Humans who cannot act: hyperspace, arcade, text quests, planetary battles (p1-hotseat,
  step D, 2026-11-22):
  - `TGalaxy.IsHumanBusy`: the human's ship is `InHyperspace` (a jump or a black hole) or it
    has `TPlayer.TimeDebt > 0`. `HotSeatNextHuman` skips busy humans among the ones still to
    go in the round and returns nil if none can act; `HotSeatTurnPasses` is True only when
    such a human exists; `HotSeatHandOver` counts the skipped ones as having ended the turn.
    A busy human therefore never gets the turn.
  - A busy human that is not active needs nothing: its star is deferred like any other
    human's, `TShip.PrepareTurnMovement` counts the hyperspace days and lands it for every
    ship (not AI-only), and `TStar.NextDay` rebuilds its movement path each day. When it
    lands it gets the turn on the star map of the new star (`HandOverPlayerStar`).
  - The active human jumps: the film ends with `InHyperspace` and goes to `fJump`. Its
    `AdvanceTravel` first makes the new star the player star and queues the galaxy half
    (it is not queued during the film when the player is in hyperspace). At
    `tcpGalaxyFinished`, if `HotSeatTurnPasses`, it calls `HotSeatPassTurn` before the player
    star runs the next day; otherwise it goes on as in single player (days pass while no
    other human can act). The galaxy half skips `GetPlayer.CurrentStar`, not `PlayerStar`:
    a computation between the transfer to the new star and the `PlayerStar` switch would
    leave the new star without its day and run the old one as deferred. Only fJump's order
    is safe; the probe copies it.
  - Black hole: after the arcade battle `TfAB.FinishCampaignTransition` loops days like
    fJump; at `tcpGalaxyFinished` with `HotSeatTurnPasses` it now requests `screenJump`
    instead, and fJump hands over.
  - Known gap, closed by phase 2 step D (`p2-jump`, below): a human who entered a jump or a
    hole while not active never saw the arcade battle of a hole or the old-hyperspace arcade;
    it flew through like an AI ranger. A non-active human's Coalition paid jump
    (`QueuedTravelTarget`) did not start.
  - Text quests: `TTextQuestPlayerInterface.AdvanceDays` (`fPlanetQuest.pas`) computes the
    quest's days in the galaxy only while no other human can act
    (`TGalaxy.HotSeatOtherCanAct`). Otherwise each day becomes `Inc(TimeDebt)` and
    `TimeDebtFresh := True` (DECISIONS.md, time debt). `TGalaxy.PayTimeDebts`, called in
    `ProcessPlayerStarTurn` right after the round counter is reset, clears `TimeDebtFresh`
    (the day the quest was played) or takes one day off the debt. A quest of D days thus
    skips the human in the next D rounds, as many days as the galaxy would have run.
  - The human who just played the quest ends its own turn. When it starts the next round
    while still in debt (`HotSeatActiveWaits`), the station or planet End Turn
    (`TfPanelMain`) hands the turn over, or computes the next day if nobody can act, until
    the debt is paid. On the star map (it took off after the quest) `StartOrderMode` starts
    `DeferredEndTurn`, and `ShouldContinuePlayerTravel` keeps the film running while nobody
    can take the turn.
  - Planetary battles: the government battle passes no day. The Terron battle starts at the
    end of a film, i.e. in the turn of the human who starts the round; its aftermath in
    `TfStarMap.OnOpen` (`PlanetBattleState` 2, 3, 4) gives the takeoff order and now hands
    over if `HotSeatTurnPasses`, instead of computing the day.
  - Save: after `HotSeatPassed`, each human's `TimeDebt` (DWord) and `TimeDebtFresh`
    (Boolean) in `HumanPlayers` order. A file save ends with the galaxy data, so 168 saves
    written before this load (`TBufEC.IsAtEnd`; checked with a step C probe save). The
    memory snapshot always writes it.
  - Probe: `SR_COOP_PROBE_PLAYERS=3` (or 4) with `SR_COOP_PROBE_BUSY=1`, 25 days. Human 2 takes
    off and jumps to the nearest star in fuel range; human 3 starts with a 3-day debt. Every
    day: no busy human gets the turn, a round has one hand-over per human who can act (plus
    one when the human starting the round is busy), every star of another human is
    deferred, every star runs one day a day (one less when it starts waiting for a human,
    one more when it stops), the debt goes 3, 2, 1, 0, the jumper keeps its order and
    arrives (on day 6 to 17: the flight to the edge of the system takes most of it), and
    the viewer agrees on every human's star, hyperspace and debt. 10 runs passed, 5 of them
    with the jumper as the active human. Joined mode, N = 2, 3, 4 also pass; fixed seed
    123456789: all 5 days identical to the baseline.
  - UI with the probe's saves: day 11 (the jumper's End Turn is the last of the round):
    film, `fJump`, "Ход рейнджера CoopProbe 3." over the hyperspace screen, then the third
    and the first human; the next round skips the jumper ("1 busy skipped"). Day 14: the
    jumper gets its turn at the new star; its End Turn plays the film there. No warnings.
    Not yet played: a real text quest with other humans, an active human in debt, the
    Terron battle (the port has no planetary battle yet), a black hole.
- First manual hot-seat playtest (2026-11-22, `run-game.ps1 -Interactive -GameArgs
  '--coop-players=2'`, 21 minutes, days 301-367, run `20261122-121128-game`):
  - 66 hand-overs, every one between the two rangers in turn; no warnings or errors.
  - The first ranger jumped on day 334: the film ended on `fJump`, which handed the turn to
    the second ranger ("in hyperspace" in the log line); the round of day 336 had no
    hand-over (the first ranger was still in hyperspace, the second played alone), and
    the first got the turn back at the new star on day 337.
  - No text quest was played (no `TfPlanetQuest` screen, no "Quest day" log lines): the
    quest the user took is the start script given in the ranger center dialogue.
  - That start quest exists once per galaxy: after the first ranger took it, the second
    one's ranger center dialogue opened at the options that follow its acceptance. Script
    state is per galaxy; one instance per player is phase 6 (`p6-owner`, DECISIONS.md
    "Death, rescue, PvP, transfers and start").
  - Hangar duplicates, fixed: `TfHangar.ShipSlots` is one array kept between visits; slot 0
    is the player, the others are restored by ship id when the ship is still there. A slot
    filled during the second ranger's visit held the first ranger, so the first one then
    saw itself twice (slot 0 and the restored slot). `RefreshDockedShips` now skips the
    active human when it restores slots 1-8; with one human it is never in them.
    UI check with a 4-human probe save: the hangar shows 3 ships (the 3 docked humans) for
    every ranger over 6 turns.
- Test aid `--coop-test-quests` (2026-11-22): `TRanger.GenerateQuestOffer` (`aRanger.pas`,
  called only by the government screen) already had a forced mode, `ForcedPlanetQuestId`
  (`GlobalsV.pas`, never set by the port): only text quests, no offer probability, no
  race, career, difficulty or history filters, search from the current star outwards, but
  for one quest number. `CoopTestQuests` (`aGalaxy.pas`) enables the same for any number
  and then swaps `TextQuestId` between the planet found and the nearest other coalition
  planet of the current star (the nearest text quest is usually several jumps away; the set
  of quests stays the same). Off, the function is unchanged. (A first version used the
  government's own planet. In that playtest a quest was paid out at once; it was the
  start-script quest, not the text quest. `TryTurnInQuest` pays a `qtPlanetQuest` on
  `Quest.Planet`, the issuing planet, only when `Successful` or its delivery item is
  consumed: the "no item" branch compares with 'None', while `Lang.dat` has lowercase
  `none` (`PlanetQuest.ItemForPlanetQuest`), so it never fires.)
  Probe `SR_COOP_PROBE_QUEST=1` (2+ players, 20 days): the second human lands on its home
  planet (3-11 days) and gets a text quest on another planet of its star; 4 runs passed. The run of the quest
  itself (`fPlanet` prompt, `TfPlanetQuest`, `AdvanceDays`) is left to a manual playtest:
  `run-game.ps1 -Interactive -GameArgs '--coop-players=2','--coop-test-quests'`.
- Test aid `--coop-test-battles` (2026-11-22): the government asks
  `TPlayer.SelectPlanetBattleMap` (`aPlayer.pas`) before any quest (`TfGov.RequestQuest`).
  It offers a battle only while a robot series is unresolved, `LastPlanetBattleTurn` is
  130-360 days back, and a map fits the planet race, the ranger's race and career and,
  after the first battle, the Dominator war in the system (30-120 days since Dominators were
  there, or a recent liberation). `CoopTestBattles` (`aGalaxy.pas`) skips all of that except
  the map's win counts, repeat limit and the Terron/demo maps, so the first offer is
  `Training.cmap` (map 18). Probe `SR_COOP_PROBE_QUEST=1` checks it too (4 runs passed).
  In the port `FRun` still returns victory at once (`RobotInterface` = nil, checklist
  p5-robots), so a playtest covers the government flow around the battle: the memory
  snapshot before `FRun` and `RestoreGameFromMemorySnapshot` after it, which keep the
  active human because the save stores `GetPlayer.Id` (`TGalaxy.SaveToBuffer`).
- End Turn on a docked screen (2026-11-22 playtest crash): the screens' `EndTurnClicked`
  (`fPlanet`, `fPlanetNO`, `fGov`, `fHangar`, `fInfo`, `fRuinsTalk`, both shops) call
  `MainPanel.EndTurnClicked` and then refresh themselves for `GetPlayer`. After a hot-seat
  hand-over that is the next human: `TfPlanet.RefreshPlanetInfo` read
  `GetPlayer.CurrentPlanet` = nil (the next human was at a station) and raised an access
  violation. All of them now exit when `GetPlayer` changed; `HotSeatPassTurn` has already
  requested the next human's screen. UI check: a probe save, hand-over from `TfPlanet` to
  a human in a station hangar, no error.
- Text quest playtest with time debt (2026-11-22, run `20261122-134415-game`, 2 humans,
  `--coop-test-quests`): human 1 declined the start-script quest, its money rose from
  5750 to 13430 during that government visit (not explained; no text quest was paid),
  took the offer on day 308, flew to the neighbouring planet
  on day 312 and played the quest on day 313; its 4 days became time debt 4 while the
  galaxy stayed on day 313. Human 1 then ended the turn on the planet, human 2 played days
  313-317 alone (one End Turn per day; debt 3, 2, 1, 0 logged for days 314-317) and the
  turn came back to human 1 on day 318. That matches single play: after a 4-day quest the
  next own day is 318 (in hot-seat the window right after the quest is on day 313, not 317).
  No crash on End Turn from the planet screen.
- Test aids `--coop-test-terron` and `--coop-test-hole` (2026-11-22), for the Terron battle
  and black-hole hand-overs. New games only (`fGameSettings.pas`, galaxy generation):
  - The Terron (`TerronShip`, a `TKling` boss) normally starts in a star far from the start
    (`SpecialStar.StarDistances`). Landing on it is allowed only once the story script calls
    `TerronLandingLock` (`Galaxy.TerronLandingLockTurn`, tested for non-zero in `fStarMap`);
    the player docks with it and the film's end starts the Terron battle (`PlanetBattleState`
    1). `CoopTestTerron` takes `StarDistances[1]` of the start star instead (the loop index is
    unchanged, so the Blazer and the Keller keep their stars) and sets the landing and weapon
    locks (`TerronWeaponLockTurn` stops `AssignWeaponTargetsInStar`) to 1, as the turn
    counter is still 0 there (a first version set `CurrentTurn` and the probe caught it), and
    `TKling.TerronNextDayLogic` skips `CoordinateSeriesInvasions` so the series does not
    invade the start. `InitTerron` still renames that star and turns its coalition planets
    into Maloc ones, as for the original Terron star.
  - `CoopTestHole` adds after the warm-up turns a type 1 hole (as the random ones, empty
    `ArcadeMapName`, closes after 200 days) from the start star to the nearest star that is
    not the Terron's, placed like the `HOLE` cheat: outwards from the home planet past
    `SafeRadius`. `TStar.OpenSpaceScene` shows the holes of `Galaxy.Holes`, so one made
    before the scene exists is drawn.
  - Probe `SR_COOP_PROBE_QUEST=1` now generates with both and checks them right after the new
    game and after 20 days (3 runs passed). Fixed seed 123456789 with both off: all 5 days
    identical to the baseline; busy and joined modes pass. UI: a new game with both flags
    logs the Terron and hole stars and plays the first hand-overs; the flight itself is left
    to a playtest.
- Terron and black-hole playtest (2026-11-22, run `20261122-164352-game`, 2 humans,
  `--coop-test-terron --coop-test-hole`, days 301-348, 23 minutes, no warnings or errors):
  - The `Star.Terron` text renames the Terron's star to "Gralgar" ("Гралгар" in Russian, the
    battle named in the intro), whatever star it was; the `[test]` log lines now carry the
    star names.
  - Hole, human 1 (second of the round, day 304): its End Turn film ended in the hole, `TfAB`
    ran the arcade (won), `fJump` handed the turn to human 2 with human 1 "in hyperspace".
    Human 2 played day 306 alone (no hand-over that round) and human 1 got the turn back on
    day 307 at the exit star. The user saw this as a short wait: it is the hyperspace transit
    the hole takes in single play, not time debt. Human 2 (day 308) did the same, back the
    other way (day 310 played by human 1 alone, human 2 back on 311).
  - Terron (human 1, about day 324): docking ended the film in the Terron battle
    (auto-victory, no robots yet), the `TERRONBATTLE` achievement came, and the turn went to
    human 2 with no time debt, as designed (`PlanetBattleState` 3 path). The battle had no
    log line; `fStarMap` now logs "Terron battle of ... won" / "ended with state".
  - Not covered: a human who is not the active one entering a hole (known gap above: no
    arcade, it flies through), and an active human in time debt taking off.
- Music on a hot-seat hand-over (2026-11-22 playtest, user report): the track stops and a
  new one starts when the turn passes to the next human. Not investigated; likely the star
  map's `SelectMusic` (`fStarMap.pas`, a random `PlayCategory('StarMap')`, or 'Destroyer'
  with 20% for a capital ship) running again when the next human's screen opens. Harmless,
  and in network play each client keeps its own music.
- Pirates and a human early in the game (`TPirate.SelectEnemyShipInStar`): a pirate skips a
  human while `CurrentTurn < 100 / GoodsEventDurationFactor + GalaxyWarmupTurns` (the game
  starts on day 301: about 140, 100, 83 or 67 days by difficulty, factor 0.7/1.0/1.2/1.5),
  and after that still on each check when `Random(0..99) * factor < 40`. So in a short
  playtest of a new game pirates practically never attack a human, at any difficulty.
- Test aid `--coop-test-pirates` (2026-11-22, checklist p1-ai). New games: 4 pirates on the
  coalition planets of the start star (`TPlanet.BuyPirate(100)`, as the `PIRATES` cheat),
  relation 0 to every human (`RangerRelations` by `Galaxy.Rangers` index); they take off on
  the next days. The early-game grace above is off for humans. Log lines `[test]`: the
  pirates, "pirate ... picks human ... (active / not active)" (`TPirate.SelectEnemyShipInStar`,
  type 0 pirates) and "pirate ... hits human ..." (top of `TShip.ApplyDamage`, once per pirate,
  human and day). Off, nothing changes: fixed seed 123456789, all 5 days identical.
  - Probe `SR_COOP_PROBE_PIRATES=1` (2+ players, 20 days): every human takes off and stays in
    space under god mode (`GodModEnabled` = 1: `ApplyDamage` makes a human's damage 0, the
    pirates still shoot). With 2 humans all 4 pirates picked the non-active human on day 302
    and hit it from day 307 on (20 first hits of a day while it was not active); with 3 humans
    26. In hot-seat the active human during the day calculation alternates (the last one of a
    round starts the next), so the same ranger is hit as "active" and "not active" on
    alternate days.
  - UI: a new game with `--coop-players=2 --coop-test-pirates` logs the 4 pirates (Солнце),
    no warnings. The humans start docked at the ranger center; the pirates find them once they
    take off. The active human still gets the original extortion talk.
  - Manual playtest (2026-11-22, run `20261122-181333-game`, 2 humans, days 301-329, no
    warnings or errors): Кракен and Длинномер picked the first human on day 302 (not active
    then); Кракен hit it on days 306-317, both while it was active and not. The user saw the
    first human hide on a planet; from day 321 Кракен hit the second human, active or not
    (that switch is not a "picks" line: the pick log covers only the target search of
    `SelectEnemyShipInStar`, not `EnemyShip` set by an attack or a relation drop). Other
    pirates attacked AI ships too. 23 first hits of a day on humans, 11 of them on the
    non-active one. Checklist p1-ai ticked.
- Government battle playtest (2026-11-22, run `20261122-151018-game`, 2 humans,
  `--coop-test-battles`, days 301-321): 5 battles, each with its `AutoSave.sav` before
  `FRun` (`StartPlanetBattle*`). Human 1 fought twice on day 309 as the human who starts
  the round, then on days 310 and 318 as the second human; human 2 fought on day 319 as the
  second human. Every reward (about 6200 each: 5260 to 17640, 23880, 30160; human 2 5260 to
  11590) went to the ranger who fought, the other's money stayed the same, and the next
  End Turn handed over to the other ranger. So the memory snapshot and its restore keep the
  active human also when it is not the one who started the round. No day passes and no
  time debt (as expected: the government battle passes no day). No warnings or errors.
- Language in playtests (2026-11-22): without `--language` and without `Lang.txt` in the
  user folder the port starts in English (`Rangers.dpr`), and the playtest showed English
  UI with Russian text quests and government offers. Not investigated (`CFG\CacheData.dat`
  is encrypted; `PlanetQuest` entries from `Lang.dat` are only added when missing,
  `GR_Main.pas`). `run-game.ps1` now passes `--language=russian` (`-Language` to change),
  as `ui-steps.ps1` does.
- Inventory of `PlayerStar` (2026-11-21): [PLAYERSTAR.md](PLAYERSTAR.md), 129 references
  in 18 files. The player's star is not a separate simulation: every star runs the same
  `TStar.NextDay(RecordFilm)`. The player's star gets 200 movement steps per day instead
  of 50 (`TStar.RefreshMovementStepParameters`), path resampling and
  `AvoidShipPathCollisions`, and is the only one recorded into the global `PrimaryFilm`
  (531 references in 9 files). `TThreadCalc` runs three jobs: galaxy (every star except
  the player's), player-star preparation, player star with film; the next galaxy job
  starts while the current film plays (`fStarMap.pas:7229`).
- Phase 2, step A: detailed stars (2026-11-23, checklist `p2-set`). The player's star was the
  only "detailed" one: 200 movement steps a day instead of 50, resampled paths, no path
  collisions, drops landing close at the end of the day, a wider turn for fast ships. Now
  every star with a human is: `TStar.IsDetailed` = `PlayerStar = Self` or another human there
  (`TGalaxy.HasOtherHuman`), used in the 13 `detail` places of PLAYERSTAR.md;
  `TStar.RefreshMovementStepParameters` gives 200 steps to the active player's star as before
  and to every other human's. The path resampling in `TShip.AppendPathToWithTurnPadding` /
  `AppendStarAvoidingPathWithTurnPadding` asked whether the player is in space (not on a
  planet, or taking off); another human's star asks the same of its humans
  (`TGalaxy.HasOtherHumanInSpace`). With one human every test is the original one.
  - A load refreshes the step count only for the active player's star (stage 48, where the
    global `Galaxy` is still nil); `LoadHumanPlayers` sets 200 for the other humans' stars.
  - Verified: fixed seed 123456789, all 5 days identical to the p1 baseline (run
    `20261123-103110` versus `20261122-225707`). New probe check `CheckDetailedStars` (from day
    2, every multi-human mode): a star that held a human for the whole day has 200 steps and is
    detailed whichever human is active, a star without humans 50 and not detailed. Joined mode:
    2 detailed stars; busy mode: 1, then 2 after the jumper lands; 2, 4 players, quest and
    pirates modes pass; UI autotest `space.txt` passes. No warnings.
  - Still on the active human: the film (deferred stars run `NextDay(False)`), the travel flags,
    `Galaxy.JumpGates` (one global list of the film's gates) and the arcade of a hole.
- Phase 2, step B: a film for every human's star (2026-11-23, checklists `p2-turn`, part of
  `p2-film`). The film is recorded only through the global `PrimaryFilm` (531 uses) inside
  `TStar.NextDay(RecordFilm)` and the `TShip`/`TPlanet`/`TMissile` methods it calls, and the
  day runs on one thread. So a deferred star records by pointing `PrimaryFilm` at its own
  `TStar.CoopTurnFilm` while it runs (`TGalaxy.RunDeferredHumanStars`); nothing else changes
  in the 531 uses.
  - Which deferred star is filmed: the original's rule for the player, now
    `IsHumanFilmed(Human)` (normal space, taking off, arriving from hyperspace today), for any
    human of the star; the first such human in `HumanPlayers` order is its viewer. The film
    is marked `CoopTurnFilmPending` (not yet watched). Two humans in one star share it.
  - `FilmHuman` (`aPlayer`): the viewer while a deferred star runs (`CoopFilmHuman`), else
    `GetPlayer`. It replaces `GetPlayer` where the film and the star's flags are about "the
    player": radar range, camera anchors and events, the combat path (`PlayerFilmPath`), the
    flags `PlayerCombatOccurred` and the pickup `InterruptLongTravel`. Arriving through a
    jump or hole resets that human's chameleon detection and reports its idle satellites
    (it was `GetPlayer` inside a film branch); the `JUMPER` achievement stays local.
  - `FilmStar` (`aGalaxy`): the star being recorded (`CoopFilmStar`), else `PlayerStar`; the
    7 script film functions (`SF_ShowEffect`, `SF_ShowStaticEffect`, `SF_FilmSound`,
    `SF_FilmFlags`) use it.
  - Jump gates (`Galaxy.JumpGates`, the gates a jumping ship opens, shown the next day too)
    were one list for the player's star. Each entry now has its `Star` (`FilmStar` at
    creation); a star's film and its scene show only its own gates; fJump and the arcade
    clear only the gates of the star the player leaves (`ClearJumpGatesOf`); a gate in a star
    without humans is dropped by `TGalaxy.NextDay`. The gate stars are saved at the end of
    the co-op block (a 168 save without them gives every gate to the player's star).
  - Another human's film does not go into the film history at recording; its activity (film
    speed) stays normal. Every star film is listed in `Globals.CoopStarFilms`, so a dying
    scene object releases its references there too (`TObjectSE.Destroy`).
  - Verified: fixed seed, 5 days identical to the p1 baseline; new probe check
    `CheckStarFilms` right after each day: the active human's film is of that day, and every
    other human in normal space in a star of its own has a pending film of that day showing
    its ship, with its radar range, not in `PrimaryFilm`. Joined mode: 7064 commands in the
    other star's film; busy mode after the jump: 4047. All 8 probe modes
    (`tools/coop/run-probes.ps1`, new) pass; UI autotests `space.txt`, `separate.txt` and the new
    `rounds.txt` (6 days from a busy-mode save with 3 humans, one in another star) pass with no
    warnings. Nothing plays these films yet (step C).
- Phase 2, step C: hot-seat shows each human its own star's day (2026-11-23, checklist
  `p2-film`). The day is computed after the last human of the round, who watches its star's
  film as before; every other human's star recorded its own film then
  (step B). When `HotSeatPassTurn` hands the turn to a human whose star still has to prepare
  its day and holds a pending film of the last day (`TGalaxy.TakePendingStarFilm`: film turn
  + 1 = current turn), that film becomes `PrimaryFilm` (the star keeps the old one as its next
  buffer), goes into the film history, and the star map opens in film mode
  (`smrTurnFilm`) centred where the viewer was at the start of the day. `StartTurnFilm`
  swaps it into `SecondaryFilm` and plays it like any day's film; at its end
  `ProcessTurnFilm` prepares the star's next day and starts the orders (or opens the planet
  or station the human landed on that day, or the Terron battle if it docked with it).
  - `TfStarMap.CoopReplayingFilm` (cleared by `StopTurnFilm`): during such a replay
    `UpdateTurnCalculation` never continues the day and the end of the film never queues
    the galaxy half nor asks `ShouldContinuePlayerTravel` (`KeepFilmRunning` of a script would
    otherwise compute a day in the middle of a round).
  - Two humans in one star share the film; the first of them to get the turn watches it.
    Films are not saved: after loading a save the first round shows no replays.
  - Verified: UI autotest `replay.txt` on a busy-mode probe save (3 humans, the second in
    another star, Cephron): each time the second human gets the turn in the middle of a
    round the log says "CoopProbe 2 watches the film of day 322 in Cephron: 3649 commands"
    (then day 323), the film plays and the orders follow; when it is the last of a round it
    sees its film as the computed day. No warnings. Probe modes, seed (identical) and the
    autotests `space.txt`, `separate.txt` pass. A probe run once failed with the known
    `day-N.sav` race of the viewer (opened while the host wrote it); the rerun passed.
- Phase 2, step D: jumps and holes of a human who is not active (2026-11-23, checklist
  `p2-jump`). Closes the known gap of p1-hotseat step D (no arcade, no departure).
  - A ship that goes into hyperspace is moved to its destination star at the end of the same
    day (`TGalaxy.TransferShipsInTransit` in `ProcessPlayerStarTurn`; `TransitOriginStar` keeps
    the star it left). The active human sees its departure in its film; the star map then
    opens the arcade (hole, script arcade, old hyperspace) or `fJump`
    (`TfStarMap.RequestHyperspaceScreen`, taken out of `ProcessTurnFilm` stage 12 with the
    same order of assignments and `RunTurnCode`). A human whose star was deferred went into
    hyperspace in its own star's film, and as a busy human it never got the turn.
  - `TGalaxy.NoteHyperspaceEntries`, called by `ProcessPlayerStarTurn` before the player
    star's day and after the deferred stars: a human not in hyperspace at the start and in
    it at the end gets `CoopArrivalScriptsDue`; one that is not the active human also gets
    `CoopEnteredHyperspace`, which makes `IsHumanBusy` False until `HotSeatHandOver` gives it
    the turn. Every human who can act gets the turn in the next round, so a flag left at the
    next day's start is a bug (logged as a warning and cleared). Both flags are saved after
    the jump gates.
  - `HotSeatPassTurn`: a new active human in hyperspace is on its departure turn. If the star
    it left holds a pending film of the last day that follows it
    (`TakePendingStarFilm(Star, Viewer)`, `TStar.CoopTurnFilmViewer`; a film that follows
    another human of that star is left to that one), the film plays with that star as
    `PlayerStar` (the star map shows the player star; the single-player film of a jump plays
    the same way, the ship already in the new star's list) and `StopTurnFilm` sets
    `PlayerStar` back to the human's star (`TfStarMap.CoopDepartureReplay`). Otherwise (its
    star was the active player's, whose film showed the departure, or the film follows
    another human) the hyperspace screen opens at once. Nothing is prepared: as after the
    active human's film, the arcade's `FinishCampaignTransition` and `fJump.AdvanceTravel`
    find the galaxy half done and hand the turn over or compute the day.
  - Arrival scripts (`RunGlobalScriptsForContext(Star, 3)` with
    `PruneExpiredPersistentPlayerMessages`): `fJump` and the arcade run them when the ship
    has one day of hyperspace left, only while the human is active. A human who handed the
    turn over in hyperspace, active or not when it jumped, never got them. Now they run in
    `HotSeatPassTurn` when it next gets the turn out of hyperspace (a day later than in single
    play: their effects come with the day after the landing); `fJump` and the arcade clear
    `CoopArrivalScriptsDue` when they run them.
  - `HotSeatPassTurn` also makes the space background again when the player star changes
    (`TGalaxy.GenerateSpaceBackground`, made once per jump in the original, so every human
    saw the background of the star of the last jump; it uses `System.Random`, not the game's
    random state).
  - Coalition paid jump (`QueuedTravelTarget`, bought at an `rstDominion` station): the
    takeoff turning into a jump (`aShip`, takeoff branch of `PrepareTurnMovement`), its gate
    and the fuel rule now hold for every human, not only the active one. Before, a human who
    bought it and took off on its turn just took off, kept the queued target and paid fuel.
    Not tested: no probe docks at a Coalition station.
  - The film's radar centre (`SetRadarCenter`, at the start of the day and every step) follows
    `FilmHuman`; it followed every human at the start and the active one at each step.
  - The long-travel flags of a star (`InterruptLongTravel`, `PlayerCombatOccurred`) are read
    only by `ShouldContinuePlayerTravel` and `EstimatePlayerTravelTurns`; with several humans
    a day never goes on by itself unless nobody else can act, so they stay per star. A script's
    `KeepFilmRunning` in a non-active human's star does not continue the replay (replays never
    compute a day): left as it is.
  - Probe: `HandOverTurn` accepts a human in hyperspace only when it is owed a departure turn;
    the round count adds the departure turns carried into the next round. `CheckStarFilms`
    checks that the star each owed human left has the day's film that follows it (or is the
    active player's star). New mode `hole3` (`SR_COOP_PROBE_HOLE=1`, 3 humans, test hole): the
    second human jumps to the nearest star; the third flies next to the hole and gets the hole
    order on a day when the second one will compute the next day from its new star
    (`NextComputingHuman`), so it enters while not active and its star records the film; it
    must get the departure turn and come out at the hole's other star. If it does not reach
    the hole within the day, the order is cancelled and given again later. The viewer now
    waits until a save opens without other writers (the `day-N.sav` race of step C).
  - Verified: fixed seed 5 days identical; all probe modes pass with no warnings, `busy3` and
    `hole3` twice each. `busy3`: the jumper went into hyperspace while not active in the
    active player's star (departure turn without a film). `hole3`: "departure film of human 3
    in star 3, 6176 commands", departure turn, out at the other star two days later. UI
    autotests: the new `departure.txt` on the `hole3` save of the order day: "CoopProbe 3 went
    into hyperspace on day 320 while not active", its turn "(departure turn)", "watches the
    film of day 320 in Sol: 6176 commands" (the ship by the hole), then the arcade battle
    opens. `rounds.txt` on a `busy3` save: departure turn, the hyperspace screen hands the
    turn on, days later "CoopProbe 2 arrived in Cephron: arrival scripts" and its arrival
    film. The autotest did not confirm a message box over the hyperspace screen (`GameIdle`
    was always False on `screenJump`); it does now. `replay.txt`, `separate.txt`, `space.txt`
    pass, no warnings. Not covered: the hand-over after the departure's arcade battle (the
    autotest cannot win the battle; it is the state of the active human's hole in the
    p1-hotseat playtest) and the Coalition jump.
  - Playtest fix (2026-11-23, run `20261123-125250-game`, 2 humans, `--coop-test-pirates`):
    the second human jumped while not active in the first one's star; on its departure turn
    `fJump` logged "Running 1 human stars left over from the previous day" and the first
    human lost a turn. `TurnCalculationPhase` is the last job's phase: after the film of a
    human in space its star is prepared (`tcpPlayerStarPrepared`), on a planet it is not
    (`tcpGalaxyFinished` stays). `fJump.AdvanceTravel` and `TfAB.FinishCampaignTransition`
    hand over or compute the player star's day only at `tcpGalaxyFinished`; at any other
    phase they take the day as computed, switch the star and queue another galaxy half of
    the same day. `HotSeatHandOver` now sets `tcpGalaxyFinished` for a human in hyperspace
    (the galaxy half is always done at a hand-over; the new star may even be the previous
    human's prepared star, when a hole leads there). The autotests missed it: the human
    before the departure was on a planet. The probe now checks the phase on a departure
    turn (its previous job is always a preparation): without the fix `busy3` and `hole3`
    fail ("phase 6"), with it all modes pass.
- Phase 2, step E: timing of several detailed stars (2026-11-23, checklists `p2-timing`,
  `p2-bench`).
  - The day's jobs (`TThreadCalc`): the player-star half (`tcjPlayerStar`: the active star,
    then every other human's star in `RunDeferredHumanStars`, then `CompleteDay`) runs at End
    Turn while the UI waits, before the film; the galaxy half of the next day is queued when
    the film starts; the preparation of the player star runs after the film. Only the
    player-star half grows with the stars: the galaxy half skips the humans' stars.
  - `AdaptiveBeginCalcNextTurn` (0.5 at start, at most 0.9) is the point of the film where a
    day that goes on by itself (`ShouldContinuePlayerTravel`; with several humans only when
    nobody else can act) queues the next player-star half (`TfStarMap.UpdateTurnCalculation`),
    so that it is over when the film ends. After each galaxy half it moves halfway to
    `1 - (cost + 100) / (200 * frame ms)`, the frame 16/12/8 ms by film speed; the original's
    cost is the galaxy half's duration. With more than one human the cost is now the longer of
    the galaxy half and the last player-star half (`LastPlayerStarTurnDuration`). With one human
    nothing changes.
  - Measurements: `GamePreciseMs` (`platform/GameSystem.pas`, SDL performance counter;
    `GameTickCount` moves in ~16 ms steps). `ThreadCalc` keeps the last times
    (`CoopPlayerStarJobMs`, `CoopOwnStarMs`, `CoopOtherStarsMs` with `CoopOtherStarCount`,
    `CoopGalaxyHalfMs`, `CoopPreparationMs`) and with more than one human logs them for every day
    after the warm-up (`[timing] Day N: player-star half ...`).
  - Bench (probe modes `bench1`, `bench2`, `bench4`: `SR_COOP_PROBE_BENCH=<n>`, 4 new-game humans,
    30 days; humans leave the start star for the nearest stars, which takes about 12 days, and
    the days with n detailed stars and every human in space are averaged). Debug build, days
    301-330 of a new game, compute only (the probe plays no film):

    | detailed stars | days | player-star half avg (max) | own star | other stars | galaxy half | preparation |
    |---|---|---|---|---|---|---|
    | 1 | 30 | 1.7 ms (3.0) | 1.7 ms | - | 25.2 ms | 1.3 ms |
    | 2 | 15 | 2.8 ms (4.9) | 1.6 ms | 1.1 ms | 24.5 ms | 0.8 ms |
    | 4 | 11 | 5.6 ms (9.1) | 1.6 ms | 4.0 ms | 18.5 ms | 1.7 ms |

    Each more detailed star adds about 1-2 ms to the wait at End Turn; the galaxy half stays
    the long job (about 20 ms) and the film of a day is 200 steps of 8-16 ms (1.6-3.2 s), so
    there is no pause and the adaptive start stays where the galaxy half puts it. Other runs:
    `pirates2` (combat in the start star) player-star half at most 3.7 ms, `hole3` at most 16
    ms; UI autotest `rounds.txt` (films playing, 2 detailed stars) 0.5-14.6 ms, adaptive start
    0.71. Not measured: a late game (more ships, big battles), the release build.
- UI screens that change game state (2026-11-21): [UI_WRITES.md](UI_WRITES.md). 22 of 45
  screens write; the heaviest are `fRuinsTalk`, `fTalk`, `fShip2`, `fStarMap`, `fGov`
  (~200 routines). Dialogs run game scripts inside the screen (`ExecuteDialogAnswer`,
  `CallDialogMessage`), so co-op needs a remote dialog run by the host.
- Anti-cheat, as found and changed on 2026-11-21 (`p0-xor`, `p0-encoded`). It guards the
  score table against memory editors; detection never stops the game, it only marks the
  result as disqualified (`fScore.pas:160`).
  - `XorProtectedState` masks the live galaxy, pointers included, only while a planetary
    battle runs: `SaveGameToMemorySnapshot` (`aSaveLoad.pas:617`) calls
    `ObfuscateProtectedState`, `RestoreGameFromMemorySnapshot` undoes it. Now
    `ObfuscateProtectedState` only draws the seed (to keep the RNG sequence) and masks
    nothing. The snapshot buffer itself is still XOR-ciphered in memory
    (`ApplyDatXorCipher`); it never leaves the process.
  - `GetPlayer` kept the player address XOR-masked (`EncodedPlayer`); now a plain
    `CurrentPlayer` in `aPlayer.pas`.
  - Duplicate copies (`EncodedMoney`, ranger relations, ammo, free experience) set a
    tamper flag on mismatch. `TCCInterface.SetTamperDetected` (`GR_Main.pas`) now always
    stores False, so co-op writes cannot disqualify a game.
  - The screen integrity checksum (`Prime/CheckIntegrityChecksum`, 458 calls) is already
    inert in the original: `ComputeIntegrityChecksum` returns 0.
  - `SaveGameToMemorySnapshot` needs the UI loop (`MessageLoopStack`); it cannot run in a
    headless probe. The probe tests the masking step directly
    (`CoopSaveProbe.CheckProtectedStateNotMasked`); with the original code it fails.
- Do not try lockstep: one `System.Random` feeds both logic and visuals, and turns are
  computed on a separate calculation thread. The plan uses host-authoritative snapshots.
- Compiler gotchas from `DEVELOPING.md`: `LEGACYPC24` rounds float arithmetic to 24-bit
  even into `Double` (keep timestamps in integer ticks); x87 precision is also set per
  thread; `DELPHIORDER` may evaluate operands in a non left-to-right order (sequence RNG
  calls explicitly); `DELPHIINTEGER32` keeps narrow-operand arithmetic 32-bit (widen first);
  copied `WideString` may share its buffer. Fix FPC/OKGF issues in their own repositories.
- Logging API: `LogGameMessage(level, subsystem, text)`.

### Achievements per human

Checklist `p6-ratings`, step 1 (DECISIONS.md 2026-12-09 "An achievement is the doer's").
Established by reading every call site and by the tests below.

- The profile (`achievements.dat` in the user dir, `LocalAchievements`) is the machine's; each
  human's save has its own list of the game's achievements (`TPlayer.AwardedAchievementKeys`,
  left out of `StateFingerprint`). `TGalaxy.CanRecordAchievements` is false once the game's cheat
  points are not 0; the autotest's cheats do not add any.
- The original called `TryUnlockAchievement` / `TryAddAchievementProgress` /
  `TrySetAchievementProgress` with no ranger: they counted for `GetPlayer`. About 60 call sites
  in the logic tested `GetPlayer = Self` (or `= Attacker`, `= Source`, `= OtherShip`) first, and
  the 28 `TAchievementStats.Check*` methods looked at `GetPlayer`. In the day (calculation thread)
  `GetPlayer` is the host's human, in hot-seat the round's last one.
- Now (`Achievements.pas`): `TryUnlockAchievementFor(Human, Key)`, `TryAddAchievementProgressFor`,
  `TrySetAchievementProgressFor`; the old three call them with `GetPlayer`. An AI ship gives
  nothing. `TAchievementStats.Owner` (set in `TPlayer.Create`) is the human its checks are for.
  `TryUnlockAchievementForEveryHuman` for the team's war.
- Route (`AchievementRoute`, set by `CoopSession` for a network game): `arLocal` (single play,
  hot-seat, the copy's own human), `arRemote` (host: a human of slot 1..3), `arNowhere` (client:
  another human). `arRemote` calls `AchievementSend`: the host queues (slot, op, key, value) under
  a lock, as the day's thread may call it; `HostTick` sends `cmAchievement = 41` (u8 op 0 unlock /
  1 add / 2 set, widestring key, i32 value) to the welcomed peer of that slot, and keeps it while
  none is. An unlock sent is added to the human's list on the host. Protocol 33.
- Client: `ApplyAchievementFromHost` counts it on the profile without a galaxy (during a battle
  too) and without looking at the save's list (the host's snapshot already has the key).
- Converted: the kills (`ApplyAttackReputationChanges`, `aNormalShip`'s BLACKHEAD/SHIELD/PIRATE,
  the weapon kinds SPLINTER/ENERGY/ROCKET, DRAIN, FRY for every human that drove the ship into
  the star), money, speed, equipment, awards, experience (OLDFAG), jumps, contraband and goods
  sold, star fuel, scratches, HATER, MASTER, BARON (also the team's pirate rank), quests
  (POSTMAN, GUARD, DELIVERY, AGENT for the quest's human), CREDITOR, ARCHEOLOGY, ASTEROID,
  DEFENDER (`TStar.HumanPartyPresent`: every human whose party is counted for the star's control,
  `ShipCountsForControl`, on its side), BOMBER and TRANCLUCATORS (every human in the star), RATING
  (every human after the sort), EXPLORER (`TPlanet.HumansLandedMask`, the saved byte that was
  `HasPlayerLanded`). The screens' achievements (stations, government, talk, arcade, score,
  text quest) run on the human's own copy with that human active and stay as they were.
- Tests: `achievements-hotseat.txt` (MONEY of the inactive human 2, RATING of human 1 sorted in
  the day while human 2 is active; run `20261209-160358`), `net-achieve-*.txt` (MONEY, OLDFAG,
  RATING from the host's day and the three cheat operations reach the client's profile and not
  the host's; run `20261209-160521-net`). Autotest values `achieved:`, `achievement:`,
  `awarded:<KEY>@<n>`, `net:achievementssent` / `achievementsreceived`, cheat `achievement`.

### <Player> in texts made in the day

Checklist `p6-ratings`, step 2. Established by a language dump (`cfgdump/Lang.txt` of an autotest
run, 1870 texts with `<Player>`) and the test below.

- `LocalizedText`, `LocalizedColorText`, `ExpandLocalizedTextMarkup*` (`aConst`) replace `<Player>`
  with the active player's name as the text is read; `PickLocalizedTextVariant` reads through
  them. So a text read in the day named the host's human (hot-seat: the round's last one), even
  where it was then posted to another human. A later `ReplaceTextToken(Text, '<Player>', Name)`
  finds no token left (the `p6-gov` fix of the quest news did nothing for that reason).
- Most `<Player>` texts are screens (stations, government, talk, ruins, quest texts) that a human
  reads on its own copy as the active player. Made in the day: `GalaxyNews.*` (quests done or
  failed, BK debt and deposit prize, BadReward, MedPolicy.End, WB new rank and program, RC new year
  and nodes lost, asteroid kills) and `FormRuinsRC.Win.AddNews` (a Dominator series won).
- Now `aPlayer.TextHuman` (a threadvar override, else `GetPlayer`) names `<Player>`;
  `EnterTextHuman` / `LeaveTextHuman` wrap the per-human routines: `TStar.ProcessPlayerAsteroidKill`,
  `TGalaxy.TryAwardDepositPrize`, `ProcessHumanBankDebtAndDeposits`,
  `ProcessHumanRangerCenterNewYearEvent`, `TNormalShip.CheckKillCountAwards`, `AddRankPoints`,
  `TPlayer.NextDay`, `TryAwardDominatorPrograms`, `TRanger.ProcessQuestTimersAndOutcomes`,
  `CheckQuestFailureAward`, `ProcessShipDestructionQuests`. The series news is read once per human
  (`AddSeriesWinNewsForEveryHuman`). A threadvar, as the UI thread reads texts while the day runs.
- The galaxy event `PlayerFinishesQuest` is now about the human who turned the quest in, any
  human (it needed it to be the active one).
- Test: `news-hotseat.txt` (both humans' medical policies end in one day, computed while human 2
  is active; each news names its own human; run `20261209-171154`). Autotest: human fields
  `ownnews`, `othernews`, cheat `policy <human> <days>`; `net-soak` with 4 players passed with both steps
  (`20261209-172649-net`). `gov-quest.txt` checks that human 1's quest
  news names no other human (of the two variants, only one has `<Player>`).

### The team's results on the game end screen

Checklist `p6-ratings`, step 3 (DECISIONS.md 2026-12-09 "The team's results on the game end
screen").

- `TfGameEnd.OnOpen` records the viewer's result in the high-score table
  (`ScoreScreen.RecordPlayerResult`, `TfScoreUnit.CapturePlayer`) and scrolls the ending text in
  `GBText`, rendered with colour tags. The score is `TfScoreUnit.RecalculateTotalScore`: 0 unless the
  game was won; 3/4 or 1/2 when the Dominators or the pirates were not all resolved.
- `TfScoreUnit.CaptureHuman(Human, Victory)` captures any human with no achievements;
  `CapturePlayer` is it for `GetPlayer` plus the victory achievements.
- `CoopTeamSummary.CoopTeamSummaryText` builds the results (texts `Coop.ResultsTitle`,
  `ResultsLine`, `ResultsBest`, `NomLine`, `Nom*` in `CoopText`; `Coop.TeamTitle` is the team
  journal's) and logs them ("Team results:"); `fGameEnd` appends it to the ending text when the
  galaxy has 2+ humans. A line starting with a highlighted name shows the name in the plain colour.
- Values: `ExperienceByTraderCareer`, `PirateKillCount`, `LiberatedSystemCount`,
  `DominatorKillCount`, successful `OldQuests`, `PlanetBattles` (won), `Money`, `AwardIds.Count`.
- Test: `ending-hotseat.txt` (human 2 given 9 000 000 cr is the wealthiest; the screen's results
  have both humans; shot `h1-team`; run `20261209-174958`; `net-ending`, `net-gameover`,
  `net-hostending` passed). Autotest globals `teamlines`, `nominations`, `nominee:<key>`.

### Planetary battles in the port

- (Network part of `p5-robots`: section 3, "Planetary battles in a network game".)
- `source/game/Robot.pas` keeps the full interface: types, all 16 callbacks
  (`RobotPlaySound` … `RobotSetMusicVolume`, using the game's sound and font code) and
  `FRun` (`:705`). Only the DLL loading is gone: `RobotInterface` stays `nil`. Until
  2026-12-01 `FRun` therefore returned 3 (victory) with zero statistics and
  `CheckRobotRuntimeAvailable` was false; since then `FRun` runs the battle in
  `robot_host.exe` (section 5, "Battles through robot_host").
- The main menu's planetary battle button (`fMainForm`, `LoadRobot`) is only active when
  `CheckRobotRuntimeAvailable`; inactive, it is drawn without its picture and "won/total"
  counter. With the host available it shows them again ("0/67", 2026-12-01).
- `FRun` callers: `screens/fStarMap.pas:775` (planet battle from the star map),
  `screens/fGov.pas:441` (government mission), `script/aScript.pas:876` (script quests).
  Before calling, they finish the turn calculation and take a memory save snapshot.
- `FRun` sets the working directory from the install config parameter `RobotPath`, fades
  music, sets sound and music volumes for battles, and fills display settings:
  `Brightness = RobotBrightness / 2 + 0.5`, same for contrast, colour depth 32,
  screen size from the game window, refresh rate 0 when windowed.
- Robot map definitions come from the `RobotsMap` block of `Lang.dat`
  (decompilation `Globals.pas:2244`).

### The room protocol (2026-12-16, p9-room)

The room is the host's (a server's) state; every guest gets all of it with each change, and what a
guest changes goes to the host as a command (protocol 40; message layouts in the header of
`CoopSession.pas`).

- **Messages.** `cmRoomState` (kind 4, was `cmLobbyRoster`) host -> each guest, built per guest
  (it carries the receiver's place): revision, places, save room or not, first guest place,
  settings as (key, value) pairs (`timer`, `players`), then per place the ranger's whole choice and
  flags (taken, ready, administrator, ended, host). `cmRoomChange` (6) guest -> host: choice, ready,
  place, setting. `cmRoomRefused` (7) host -> guest: kind and reason; a fresh `cmRoomState` follows,
  so a refused change never leaves the guest's view wrong.
- **The choice** (`TCoopRangerChoice`) is the new game screen's: name, race, career preset 1..5,
  portrait, two different skills (0..5), two different items (the screen's choices 1..12, item type
  42 + choice). `ValidCoopRangerChoice` also checks the portrait against the race's count, counted
  as the screen counts it (`StyleFace<race>` params 00, 01, ...); a headless server has the game
  data, so it can. Hello carries the whole choice and a ready byte (`CoopRoomReadyOnJoin`; since
  p9-window a guest joins not ready). Names are unique in a room, case ignored (`RejectNameTaken`, 9, in Hello;
  `rrNameTaken` in a change): rejoining by name needs that.
- **Generation.** Each guest's portrait, skills and items now come from its choice
  (`TThreadCreateNewGame`: `AddGuest`, the per-human loop of skills and items; place 0 of a server
  overrides the screen's own skills, items and portrait too). Before, every guest got portrait 0
  and the host screen's skills and items. Measured in `net-room`: base skills are 0 before the
  two chosen ones (`bskills` 001001 for technics and leadership), the two items are in its storage
  (`storedmask`).
- **Start.** `CoopRoomFull` of a new campaign's room now needs every guest but the administrator
  ready (`SlotAdmin`: a welcomed peer of that place with `Admin`); a save's room still needs only
  its guests back. The server's `cmServerStart` and the in-process host's `LockCoopRoom` use it; a
  guest's lobby reads the same from the state (`RosterFull`).
- **Changes.** Choice and place only in a new campaign's room that is not locked and not being made
  (`RoomOpenForChanges`); a move takes the choice and the ready mark along, the guest learns its new
  place from the state (`Slot`, `LastSlot`, `RequestedSlot` follow, so a reconnect asks for it).
  Settings only from a server's administrator, or the host itself; `players` only if the places
  that go are free. A settings change takes no ready mark; each copy writes it into its chat in its
  own language, from the difference between two states (`Coop.RoomSettings`). Taking another
  ranger of a save's room was refused (`rrNotNow`) until p9-continue: a save's room that has not
  begun allows it now.
- Test: `net-room-*.txt` (`run-net.ps1 -Lobby -LaunchServer`): 37 s.

### The room window (2026-12-16, p9-window)

`fCoopRoom.pas`: `TfCoopRoom` is a subclass of the new game screen (`TfGameSettings2`) with its
layout (`InitializeFromConfig(UiStyleConfig, 'GameSettings')`), run modally over the main menu like
the lobby's dialog. The lobby's dialog still asks for "create or join", the address, the name and
the place wanted; once a guest knows its place in a new campaign's room (`CoopRoomOwnPlace`, not
`CoopRoomIsSave`), the dialog closes (code 6) and the window opens. A save's room that has begun keeps the dialog
(p9-continue opens the window for one that has not); the in-process host (`--coop-lobby-host`) keeps it too, its guests get the window.

- **Layout.** `InitializeFromConfig` builds the controls only: the loader (`fLoad`) calls each
  registered screen's `InitializeLayout` itself, so a screen made later has to call it (the
  window's controls were nil without it). The places take `PanelLevels`' corner (hidden; the
  game's settings are p9-settings) in a `Style.Window.2Simple` frame: per place the portrait
  (`GI,Bm.Captain.2<race><n>i`, 99x110), name, race (`FormGameSet2.Common.<InternalName>`), career
  (`FormGameSet2.Common.Char<n>`), and the mark (administrator, host, no link, ready, not ready),
  a button over each card takes a free place. "Ready" sits where Iron Will is, in its art
  (`FormOptions2.2Switch{N,A,D}`); Iron Will is hidden. Next (`Ok`): the administrator's goes on to
  the galaxy's settings when `CoopRoomReadyToStart`, a guest's marks it ready (since p9-settings
  the administrator's starts the campaign from the window, next section).
- **Window styles** in `UiStyleConfig` (`Style.Window.2*`): Hull, Info, Item, MessageBox, Normal,
  Normal2, PQuestPar, Simple, Tips. Info, Normal and Normal2 are light blue, MessageBox the light
  dialogs; Hull, Item and Simple are dark and see-through, close to this screen's panels.
  `autotest dumpstyle [path]` writes the style data to `<user dir>\Autotest\style.txt`.
- **Sync.** The window polls: its ranger (`CurrentChoice`) goes as a RoomChange when it differs
  from the one last sent, a typed name once the player stops for 0.7 s. The places redraw when the
  room's revision changes. A refusal's reason (`CoopRoomRefusalReason`) shows in the status line
  for 6 s. Guests join not ready now (`CoopRoomReadyOnJoin` False): every lobby test's guest marks
  itself ready in the window (`click RoomReady`), in-process hosts wait for `net:roomfull`.
- **A crash ends the game silently.** An access violation in the main thread (a nil control here)
  closed the game with no exception logged, no `except` reached, and `stderr` empty: the
  autotest's finalization only reported "the game closed before the script ended". Trace lines
  find such a place.
- Test: `net-window-*.txt` (`run-net.ps1 -Lobby -LaunchServer`): the creator and the guest set
  their rangers by clicks on the panels, a taken name refused, the guest moves by a click on a
  free place and back, marks itself ready; the campaign has both rangers as chosen.

### The game's settings in the room (2026-12-19, p9-settings)

The room carries the new game screen's settings and the rescue capsule's rules as settings keys
(protocol 41): `level0`..`level7` (the eight difficulty components, 0..`MaximumNewGameDifficulty`
9), `rules` (the advanced adjustment on, 0/1), `rule.<Control>` for each of its 38 options, and
`capsuledays` (1..30), `capsulefee` (0..50 %), `capsulecall` (1..5), next to `timer` and
`players`. The table is `CoopRules.pas` (key, group, the control's name in `fGameSettings2`, the
newgame.txt parameter, its form, range and default), in the screen's own order.

- **Values are the controls'.** A value is what the screen's control holds: a slider's position,
  a choice's switch value. The screen writes newgame.txt in three forms: flags as `ON`/`OFF` with
  the switch 0 = on (`BoolToWideString(v = 0)`), the four Dominator/pirate sliders as value - 1
  (`KlingStrength` and the like), the rest as is; `WriteCoopRules` writes them as `ApplyClicked`
  does, `ReadCoopRules` reads them back (`ParseEnabledNameGI`). Some options have another
  parameter name than the control (`RndType` -> `RndChaotic`, `SpeedCalc` -> `OldSpeedCalc`...).
- **Controls by name.** `Get/SetExtendedOptionValue(name)` look in `ExtendedGroupPanels`
  [`ActiveExtendedGroup`] only: set the group first. For a choice the setter calls
  `ExtendedChoiceMouseDown` (needs `LeftButtonDownCallback`); for a slider `TCountBarGI.SetPosition`
  fires `PositionChangedCallback`, which redraws the value label. A preset (`Level1`..`Level4`)
  sets all eight components to its index - 1; the difficulty in percent is the mean of
  50 + 50 * level. `TCountBarGI.SetPosition(Integer)` hides `TObjectGI.SetPosition(TPoint)`: place
  a slider with `TObjectGI(Slider).SetPosition`.
- **Server.** The room starts from the creator's newgame.txt (the server's profile copy,
  `ReadCoopRules` when the session starts). `cmServerStart` still carries the administrator's
  newgame.txt (its ranger's fields); the server writes the room's values over it
  (`WriteCoopRules`), saves it and sets the capsule globals before its new game screen applies it
  (log "Server: the campaign's settings: difficulty N%, ..."). Only a new campaign's room changes
  them (`RoomOpenForChanges`); a save's room keeps its galaxy's.
- **Capsule rules are the galaxy's.** `TGalaxy.CoopCapsuleDays`, `CoopCapsuleFeePercent`,
  `CoopCapsuleCallFactor`, from `CoopNewCapsule*` at `TGalaxy.Create`, saved after the hails in
  the human players' block (an older save: the old constants 10, 15 %, x2). `CapsuleDaysLeft` and
  `CapsuleRescueFee` use them. newgame.txt keeps the last ones (`CoopCapsuleDays`,
  `CoopCapsuleFee`, `CoopCapsuleCall`; the original ignores unknown parameters).
- **A change is a batch.** `rcSetting` carries u16 count + (key, value) pairs, applied in order,
  stopping at the first refused: a preset's eight components are one change and one chat line.
  The chat groups the difference of two states: the difficulty once (in %), the advanced adjustment
  on/off, the options changed by name (three, then "(+N)"), each capsule rule.
- **Window.** "Ranger" (`PanelChar`, places, `PanelSkills`) and "Game" (places moved left, the
  room's panel `RoomRules` under them: places, turn time with steps of 30 s..60 min, the capsule,
  the advanced adjustment's state and a button to its page; `PanelLevels`) switch by tabs
  (`RoomTabRanger`, `RoomTabGame`, the look of `ButGroup0`); with `ExtraScreenWidth` >= 500 (a
  ~2:1 screen, 1800x768 in the test) the three columns show side by side, no tabs. The advanced
  adjustment is its own page, as in the original (`ButCloseExt`, Esc or Next go back). The window
  keeps per key the value it applied and the room's: a room revision applies only the keys whose
  room value changed (all after a refusal); the administrator's own changes go 0.35 s after its last
  one, a guest's controls go back to the room's (its clicks on the levels and the switch do
  nothing; its sliders and the option panels are hit-test disabled). The game font has no `×`:
  "x3".
- **Next.** The administrator's Next in the room sends its last changes, writes its newgame.txt
  (ranger and the room's values) and sends `cmServerStart`; the window stays until the first
  snapshot. The separate new game screen of the administrator (`CoopServerSetup`, result 5) is gone.
- Autotest: `galaxy:level0..7`, `galaxy:rules`, `galaxy:akrin`, `galaxy:capsuledays|capsulefee|
  capsulecall` read the campaign's settings; `net:roomsetting:<key>` the room's (keys case
  ignored). Test `net-settings-*.txt`: 49 s.

### Continuing a saved game from the lobby (2026-12-20, p9-continue)

A server started with a save (`--load`, the lobby's "Load game") opens a room for it before the
game goes on (protocol 42). Before, its guests were seated by name and got the galaxy at once, and
days waited until every ranger had its guest (`GuestWait`).

- **The save's room.** `OpenServerRoom(True)` of a server that has not started yet sets
  `SaveRoomOpen`; a `/load` in the game, the server's own menu and the in-process host keep the old
  locked room. Its places are the save's humans: name, race (`PilotRace`, oiHuman if a pirate's),
  portrait (`PortraitFaceId`), preset 0 (no career: the window shows none). The state's flags byte
  has bit 1 for a room that has not begun, and after the places the save's title (the file name
  without extension) and its day. Nothing runs while it is open: `HostTick` and the server's day
  start return. `CoopRoomFull` there: someone is in, and every guest in it is ready or the
  administrator; free rangers may stay free. The administrator's `cmServerStart` ends it
  (`SaveRoomOpen` off, `RoomLocked` on, `GuestWait` off, every guest `NeedsSnapshot`; log "Server:
  the administrator (peer N) starts the saved game T of day D"). A ranger nobody took plays on as
  if its guest had left.
- **Who sits where.** Hello carries the guest's player id after the admin key: 16 hex digits made
  once per profile (`<user dir>\coopid.txt`, from the clock, the process and an address; not the
  game's random numbers). The galaxy keeps per human the id of whoever played it last
  (`TPlayer.CoopPlayerId`, written at each `Publish` from the welcomed peers, saved at the end of
  the human players' block; an older save: none). Seating in a save's or a begun room: the ranger
  of the guest's name, overridden by the free ranger of its player id; if neither (or it is taken
  or retired), a save's room gives the place it asked for if free, else the first free ranger, so
  a new player takes a free one. The log line "joined as slot N (its player id | its ranger's
  name | a free ranger)" says which. The guest's player name becomes the ranger's.
- **Moves.** In a save's room that has not begun `rcPlace` moves a guest to another free ranger
  that has not retired (`rrPlaceTaken`, `rrInvalid` otherwise); the ready mark goes with it.
- **The window.** `fCoopLobby` opens the room window for a save's room that has not begun too
  (`CoopRoomSaveOpen`). It has only the game's part (no tabs, no ranger panels, places at the
  game part's corner); the room panel's title is "Saved game" with the save's name and date, the
  turn time (the administrator's), the capsule's rules and the advanced adjustment's state seen
  only (the options' page button hidden), the difficulty panel seen only, the ready switch at the
  panel's bottom. A free ranger's card says "free" and is taken by a click. The administrator's
  Next sends `cmServerStart` without writing newgame.txt.
- **Save list.** A save of several humans has all their names in the header's pilot field ("A, B,
  C", `CoopSaveRangerNames`); the save list shows as many as fit in its 130 px and "+n" for the
  rest, all in the help text (`FitRangerNames`, `MeasureLabelTextBounds`).
- Autotest: `net:roomsave` (1 a save's room, 2 not begun), `net:roomsaveday`,
  `net:roomtakenat:<n>`; command `newplayerid` (the profile's id made again). Tests:
  `net-resume-*.txt` (3 rangers; the creator and guest B come back under other names by their
  ids, B moves to the free place and back, the game starts with human 3 free, guest C as a new
  player takes it after the start): ~2 min; `net-launch` now goes through the save's room.

### The chat panel and the players' table (2026-12-20, p9-chat, the game's part)

The game's chat is a panel at the bottom left (`CoopChatPanel.pas`, 420 px wide, 11 lines, its
bottom at y 684, above the bottom bar). The top overlay of new lines (`SetChatOverlay`) is no
longer filled; the dialog that waits for orders still lists recent lines.

- **Where.** The panel is a child of the top loop's `OverlayPanel` (depth -1000, name
  `CoopChatPanel`), made by `CoopChatPanelTick` from `CoopSession.Tick` on every full-screen loop
  of the session: star map, planet, station, hangar, government, the wait for orders' parent.
  A loop whose `ViewportRect` is smaller than the screen (message boxes, the wait dialog itself)
  draws only inside it, so the panel cannot show there; over such a loop "/" opens the old modal
  window (`CoopOpenChatWindow`). Not on the load screens, the main menu, or while `Loading`.
- **States.** Collapsed: only the triangle button at (10, 662), new lines still show for 10 s and
  then fade over 1.5 s (`GI_Label.Transparency`, hardware only; the background goes with it).
  Expanded: lines with a scroll bar and the input row, kept 30 s after the last activity, then it
  fades and collapses. Focused input or text in it: fully shown. `net:chatpanel` is 0 none,
  1 collapsed and hidden, 2 collapsed with lines, 3 expanded, +4 with the input focused.
- **Keys and mouse.** "/" ($BF, or numpad $6F) with no modifier expands and focuses; its own
  WM_CHAR is swallowed (200 ms). ENTER sends and keeps the focus, an empty ENTER or ESC leaves it.
  The new hook `GI_MessageLoop.GameMousePreview` sees the wheel and button messages before the
  loop's children: mouse messages go to every child that contains the point, so without it the
  screen under the panel would get the click too. The triangle toggles, the wheel scrolls by 2,
  a click on the scroll strip jumps, any other click on the shown panel focuses the input, a
  click elsewhere drops the focus and goes on to the screen. `ScreenAtRest` is false while the
  input has focus (nothing opens over it, a client's new day waits), as with the old window.
- **Drawing pitfall.** `GR_DX.DrawColoredRect`/`DrawColoredTriangle` set only X, Y and colour of
  `DrawVertices` and keep the texture bound: after a label's draw the fill came out with that
  texture or wrong Z/RHW. The panel resets them (`SetTexture(0, nil)`, Z 0, RHW 1) and fills with
  two triangles. Its background alpha is 170: over the dark wait dialog it is subtle by design
  (pixels sampled: 53,66,77 under the panel, 115,153,180 beside it).
- **Players' table.** TAB held (no Shift, no focused edit box) shows a table: portrait
  (`'GI,'+GetCaptainPortraitResourceBase+'i'`, 99x110), ranger name (own row yellow), race
  (`FormGameSet2.Common.<owner>`), state (ready, giving orders, busy in a quest or battle, no link,
  free, retired) and link (game host, ping N ms, online), dark text on the light dialog page
  (`Style.Window.2MessageBox`: of the light styles only it is opaque; Info, Normal and Normal2 are
  see-through blue, Tips and PQuestPar dark). It goes when TAB is up
  (`IsVirtualKeyDown`). `net:playertable` is its row count.
- **Ping.** Protocol 43: the link check `cmPing` (5) carries the sender's u32 tick; the reader
  answers `cmPingEcho` (8) with it, the reader that gets the echo sets `Peer.RoundTripMs`. The
  host sends `cmPings` (44) every 2 s: u8 count, per slot u8 flags (1 played now, 2 the host's
  own ranger) and i16 round trip ms (-1 unknown); a client shows its own link from its host peer.
  `net:ping` (own round trip, -1 unknown), `net:pingstaken`.
- Autotest: key name `SLASH`; `keydown <key>` / `keyup <key>` hold a key (for TAB). Tests that
  opened the chat with `key TAB` now use `key SLASH`. `net-chat-client.txt` checks the states,
  the triangle and the table (`client-table.png`).

### The room's chat (2026-12-20, p9-chat, the lobby's part)

- **Where.** `fCoopRoom` has a panel of its own (`RoomChat`) under the difficulty panel on the game's
  part, as high as the room's settings panel beside it (on a wide screen under that panel, at the
  right): the window frame of the room's other panels, the title `Coop.Chat`, the lines
  (`RoomChatLines`, word wrap), the game's list scroll bar (`Style.ScrollBar.<suffix>PQS2`,
  `RoomChatBar`) and the input line (`RoomChatInput`). It is not on the ranger's part (no room
  there on a 1024 screen). Its lines are the copy's chat history: what guests write and the room's
  settings changes (`WriteRoomSettingsChat`).
- **Lines in view.** From the newest one (minus the lines scrolled back) up, as many as fit
  wrapped (`GetRenderedLineCount`); scrolled to the first line, the room left takes the next ones.
  The bar's range is the lines, its page the lines in view. The wheel over the panel scrolls a
  line (`TfCoopRoom.ProcessMouseWheel`; the loop's own wheel goes to the settings page only).
- **Keys.** The new game screen keeps the name's edit box in focus, so a "/" check for "no edit
  box in focus" never fired: "/" goes to the chat whenever the chat is in view. Keys reach the
  screen's `KeyDownCallback` (`BroadcastKeyDown`) before the focused control, so `RoomKeyDown`
  takes Enter (send, keep the focus; an empty one or Esc leaves it) before it can mean Next.
- **Before the galaxy.** `CoopRoomChatAvailable` (a room's guest with its slot, or the host)
  lets `CoopSendChat` send before the client has a galaxy; the host names the speaker by its room
  place (`RoomChoices`) while it has no galaxy.
- **Cleared at the start.** `CoopClearChat` empties the history (not `net:chats`, which counts
  every line): on the guest when its room window ends with the campaign's snapshot, on the host
  when the room locks (`LockCoopRoom`) or a save's room starts (`cmServerStart`). The log says
  "The room's N chat lines cleared". `net:chatlines`: lines in the history now.
- Test: `net-window-*.txt`: the guest clicks the input line and writes, the creator presses "/"
  and writes, Enter does not start the campaign, both have `net:chatlines == 0` in the game.
  Scrolling (15 long lines, the bar's arrows) was checked once by screenshots
  (`20261220-121807-net`).
## 5. MatrixGame.dll

Sources: the port's `Robot.pas`, the decompilation's `Robot.pas`, the archived source
(`reference\MatrixGame\Programm\MatrixGame\src\MatrixGameDll.hpp`) and the robot_host
experiment. All struct layouts below are confirmed by a working host
(`robot_host/robot_host.c`, with `_Static_assert` on every size).

**Binary:** `game\MatrixGame.dll`, 32-bit x86, imports `d3d9` and `d3dx9`. One export,
`GetRobotInterface` (cdecl, no arguments), returning a pointer to four stdcall functions:

```
Initialize(callbacks*)   Finalize()   Support(): int
Run(HINSTANCE, HWND, map, settings*, lang, startText, winText, lossText, planet, stats*): int
```

All strings are UTF-16 (`PWideChar`).

- `Support()`: 0 OK, 1 no suitable DirectX, 2 driver, 3 hardware.
- `Run()` result: 0 exit, 1 back to menu, 2 loss, 3 win, 4 cancel; +100 if the DLL caught an
  exception. All confirmed on 2026-11-21: 0 after WM_CLOSE, **2 after a lost and 3 after a
  won battle on `Atoll.cmap`**, both with statistics filled. The DLL returns by itself when
  the battle ends.

**Callbacks** (`$40` bytes, 16 stdcall pointers, in this order):
PlaySound(name), CreateSound(name, group, looping): handle, FreeSound, StartSound,
IsSoundPlaying: int, SetSoundVolume(float), SetSoundPan(float), GetSoundVolume: float,
GetSoundPan: float, RenderText(text, font, color, width, height, alignX, alignY, wrap,
offX, offY, clip*, image*), FreeText(image*), SetProgress(fraction), PlayMusic(),
ReleaseTextures(), GetMusicVolume: float, SetMusicVolume(float).

- Text image (`$14`): Buffer (host allocation, returned to FreeText), Pixels, Pitch, Width,
  Height. Pixels are 32-bit ARGB. Text contains `<...>` markup tags.
- `PlayMusic` is called every frame (the archive's `m_Takt`). The DLL has no audio of its
  own: all sound goes through the callbacks.

**Display settings** (`$38`, pack 4): Direct3D `$00`, Device `$04` (both borrowed from the
host), byte flags ShowStencilShadows `$08`, ShowProjShadows `$09`, SelectEx `$0A`,
LandTexturesGloss `$0B`, ObjTexturesGloss `$0C`, SoftwareCursor `$0D`, Sky `$0E`,
RobotShadow `$0F`; ints ColorDepth `$10`, ScreenWidth `$14`, ScreenHeight `$18`,
RefreshRate `$1C`; floats Brightness `$20`, Contrast `$24`; ints FSAASamples `$28`,
Anisotropy `$2C`; float MaxDistance `$30`; byte VSync `$34`. Values the original uses come
from `CFG.TXT` (the experiment used Brightness/Contrast 0.5, MaxDistance 1.0, Sky 2, VSync 1).

**Statistics** (`$18`): TimeMs, RobotsBuilt, RobotsDestroyed, TurretsBuilt,
TurretsDestroyed, BuildingsDestroyed. All six are the **player side's** counters
(`MatrixGameDll.cpp:201`, `protectedBlock2`):
- `TimeMs` is battle time since map start (`MatrixSide.cpp:429`, `timeGetTime`). **On a win
  the DLL negates it** (`MatrixLogic.cpp:2885`); the in-battle statistics dialog reads a
  negative time as "winner". So take `abs(TimeMs)` for the duration and do not treat a
  negative value as an error.
- Robots/turrets destroyed are kills credited to the attacker's side
  (`MatrixRobot.cpp:1943`, `MatrixObjectCannon.cpp:1469`; friendly fire excluded), so these
  are enemy units the player destroyed.
- BuildingsDestroyed counts only special objective buildings (`MatrixObject.cpp:185`,
  `OBJECT_STATE_SPECIAL`); it is 0 on maps without them.

**Runtime behaviour:**
- The DLL does not create a D3D device; it uses the host's `IDirect3D9` and device without
  null checks. It subclasses the host window and runs its own `PeekMessage` loop inside
  `Run`. Created the device windowed, `D24S8`, `X8R8G8B8`,
  `MULTITHREADED | HARDWARE_VERTEXPROCESSING` (fallback software).
- The current directory must contain `DATA\robots.pkg` and `cfg\<Lang>\robots.dat`;
  `<Lang>` is the folder name (`Rus`, `Eng`).
- Maps are `*.cmap` inside `robots.pkg` (for example `Atoll.cmap`, `Asylum.cmap`,
  `Bunker.cmap`). A name without `\` gets the prefix `Matrix\Map\`. A NULL map means the
  default `desert1_3e.cmap`.
- The start text is three digits and the text: race (1..5, `6` for the Terron), difficulty
  tier (1..4), battle difficulty, then the text with the game's markup already expanded
  (`ExpandLocalizedTextMarkupAndPrefixLines`). The port builds it as the original does in each
  caller: `fGov` (planet race + 1, tier, `GovernmentBattleDifficulty`), `fStarMap` (Terron:
  `6`, tier, `1`), `fLoadRobot` (main menu: `3`, `2`, the chosen difficulty), scripts
  (`SF_StartRobots`: their own prefix, or `621`). The 2026-11-21 experiment passed its own
  `621` + plain text without the game's markup (`robot_host.c`, standalone mode) and its box
  stayed empty; why exactly was not pursued. Since `rh-port` the
  game's text goes to the DLL unchanged; the user saw the briefing in real battles from the
  menu, the government and the Terron (2026-12-03, checklist `rh-brief`).
- Map cache is written to `Documents\SpaceRangersHD\Cache`.
- Licence: the archive is GPL-2.0. Running the unmodified DLL from the game in a separate
  process is fine; modifying or redistributing the DLL falls under the GPL.

### robot_host experiment (2026-11-21)

`robot_host.exe <game dir> [map|-] [lang] [width] [height]`, writes `robot_host.log` and
`robot_result.txt` (status, result, statistics) next to itself.

- Works: `Support() = 0`, loads to 100 %, default map and `Atoll.cmap` render at ~100 FPS in
  a 1280x720 window, WM_CLOSE makes `Run` return 0 and the process exits cleanly.
- Stubs: no sound, text via GDI Tahoma instead of the game fonts, empty briefing box.
- Battles played to the end on `Atoll.cmap`; the DLL returns by itself, the process exits
  cleanly:

  | Run folder in `runs\` | Result | Wall time | TimeMs | Robots built / killed | Turrets built / killed | Buildings |
  |---|---|---|---|---|---|---|
  | `20261121-142431-battle-Atoll.cmap` | 2 loss | 229 s | 222399 | 8 / 5 | 0 / 1 | 0 |
  | `20261121-151557-battle-Atoll.cmap` | 3 win | 1333 s | -886904 | 27 / 66 | 28 / 24 | 0 |

  In the won run the player pressed "restart mission" several times. The restarts happen
  inside one `Run` call (the DLL reloads the map itself and does not return), and the
  statistics cover only the last attempt: `TimeMs` counts from the last map start
  (`MatrixSide.cpp:429`), which is why 887 s of battle time sits inside 1333 s of wall time.
  For co-op this means a player can retry a battle freely before the host sees any result.
- Pitfalls hit: `FindWindow` by class failed, find the window by PID with `EnumWindows`;
  log only the first `PlayMusic` call (it runs every frame).

### Battles through robot_host (2026-12-01, checklists `rh-ipc`, `rh-port`, `rh-crash`, in progress)

The game (64-bit, SDL) cannot load the 32-bit DLL, so `FRun` starts `robot_host.exe` from
the folder of `Rangers.exe` (`robot_host/build.ps1` copies it next to every built exe) with
the game folder as its working directory, and forwards every callback over loopback TCP
(`platform/RobotHostLink.pas`: framing, message list, process; `Robot.pas`:
`TRobotHostSession`; `robot_host/robot_host.c`: link mode `--connect=<port> --token=<n>
--parent=<pid> --log=<file>`, log in the profile as `robot_host.log`).

- Sounds and music play in the game process with its own code (`RobotCreateSound` ...).
  The host gives the DLL its own handles (ids), sends changes without waiting, and answers
  `IsSoundPlaying` itself: the DLL polls it for every sound every frame
  (`MatrixSoundManager.cpp:342`), so the game reports a sound's end (`rmSoundEnded`) instead.
- Texts are rendered by the game (`RobotRenderText`, its fonts) and sent back as ARGB
  (`rmRenderText` -> `rmTextImage`), the only call that waits besides the loading frames.
- Battle settings (checklist `rh-settings`): the game's battle options (`RobotSky`,
  `RobotRobotShadow`, shadows, gloss, `RobotBrightness`/`Contrast`, distance, anisotropy, sound
  and music volume) go to the host in `rmStart`. User's check 2026-12-03 (main menu,
  Training.cmap): music volume 0 and shadows off took effect, the briefing in the game's font.
  Brightness showed no change: the DLL applies brightness and contrast only as a gamma ramp
  (`CMatrixConfig::ApplyGammaRamp`, `IDirect3DDevice9::SetGammaRamp`), which D3D9 honours only in
  exclusive fullscreen, and the host always keeps a window (see the black second below). Left
  as it is.
- The DLL's init order (`MatrixGame.cpp`): `ShowWindow(SW_SHOWNORMAL)` of the window it is
  given, loading with `m_ProgressBar` (`SetProgress`), then `m_Transition.BuildTexture()`
  (the back buffer's picture becomes the fade into the battle), `m_Begin`
  (`ReleaseTextures`), then `ApplyVideoParams`: if the window's client size equals the
  adapter's display mode it switches to exclusive fullscreen (`Windowed = FALSE`), otherwise
  it keeps a window and resizes it to the battle resolution.
- So the loading screen must be in the host's back buffer, as the original drew it on the
  shared device: on each `SetProgress` the game draws its loading panel as before, copies its
  screen (`TGraphBufGR.LoadFromScreen(0, True)`, at most every 40 ms and at 100 %) and the
  host `StretchRect`s it into the back buffer and presents. The host window (borderless,
  over the game window's client area, physical pixels: the host is per-monitor DPI aware)
  stays hidden until the first such frame (`WM_WINDOWPOSCHANGING` drops `SWP_SHOWWINDOW`),
  then shows and takes the foreground (`AllowSetForegroundWindow` from the game); the game
  then hides its own window (`rmShown`). After `Run` the host sends `rmResult`, the game shows
  its window again and sends `rmClose`, then the host exits.
- The game's loop during the battle answers messages, polls its sounds, updates fades and
  discards its own window's input. A lost connection or a host that exits without a result
  ends `FRun` with `RobotBattleFailed` (below, "A failed battle host"). The host exits by itself
  when the game's connection is gone.
- Autotests set `RobotHostDisabled` (their battles end at once, `cheat battleresult`);
  `cheat realbattles` turns real battles on.
- Run 2026-12-01 (`runs\20261201-171322-ui-hotseat`, windowed 1024x768, main menu ->
  planetary battles -> Training.cmap): the host connected in 0.1 s, showed its window, the
  game sent 36 loading frames and 88 texts, the battle began 3.5 s later. The game was then
  killed by the test; the host noticed (`WSA 10054`) and exited.
- Run 2026-12-01 by the user (`runs\20261201-180505-game`, 2560x1440 desktop fullscreen,
  Desert1_3e.cmap, played 22 min to a result of 3): sound, music and effects work, the
  result came back (`Planetary battle finished with result 3`). Two faults seen:
  - The game ended up minimized after the battle. The battle ran in exclusive fullscreen
    (client size = display mode); the game showed its window while the host's fullscreen
    device still held the screen. First fix: the host calls `Finalize` and releases its
    device right after `Run`, then `AllowSetForegroundWindow(parent)` and only then sends
    `rmResult`; the game restores its window if minimized and raises it. The user's run
    (`runs\20261201-183530-game`): the game came back, but the desktop flashed in between
    (the game's window had been hidden for the battle and was shown again). Second try:
    the game's window not hidden, under the host's (`WS_EX_TOPMOST` when the game's is).
    Worse (user's run): more flashing as the battle started, the battle's opening
    transition (`CTransition`, the loading picture split into pieces that fly apart; it
    copies the host window with `GetDC`/`BitBlt` before `ApplyVideoParams`) no longer seen,
    the game's window came up on Alt+Tab showing the loading screen, and the loading screen
    flashed at the end. Third: hidden again; at the end the game drew its screen and showed its
    window without activation while the host was still fullscreen: crash
    (`runs\20261201-185101-game`, `SDL_SetRenderTarget(window): BeginScene(): INVALIDCALL`:
    the game's D3D9 device is lost while another device holds exclusive fullscreen). The
    opening transition was still missing; the host window was still `WS_EX_TOPMOST` (set in
    the second try, the only start difference left from the first version). Fourth (link
    version 2): no topmost; the end is a handshake. Game `rmClose` -> host `Finalize`,
    device released (its window still covers the screen) -> `rmReleased` -> game draws its
    screen without the load panel, shows its window without activation
    (`SDL_WINDOW_NO_ACTIVATION_WHEN_SHOWN`) -> `rmReady` -> host `SetForegroundWindow(game)`,
    destroys its window, exits.
    User's run (`runs\20261201-191538-game`): no crash, the game comes back fine, but
    a second of black screen after loading and still no opening transition.
  - The black second is the display mode switch: `ApplyVideoParams` (MatrixGame.cpp) goes
    exclusive when the client size equals the display mode, or the refresh rate differs
    from the desktop's, or the colour depth does. The original Rangers.exe was itself
    exclusive fullscreen, so its reset kept the mode; the port is borderless (SDL desktop
    fullscreen). The opening transition (`CTransition`, only at the start; there is none at
    the end) is built right before from the window's exact client size
    (`Transitions/<w>.<h>` in the battle data) and rendered right after the reset, so it
    played while the monitor was blank. Fix: link mode passes refresh rate 0 and 32-bit
    colour, and in `ReleaseTextures` (between `BuildTexture` and `ApplyVideoParams`) the host
    makes its client area one pixel taller when it equals the monitor; the DLL then keeps a
    window and sizes it back to the battle resolution: borderless over the whole monitor.
    User's run (`runs\20261201-191831-game`): the log shows the borderless window, Alt+Tab
    is quicker, no fps loss, but the black second stayed.
  - Real cause: `robots.dat` (STRG, one ZL03 zlib stream of 65000-byte chunks, UTF-16 text)
    has `Transitions` blocks for `1024.768` and `800.600` only (pieces named `Up,1`,
    `Down,0.634`, `Left,0.634`, `Right,0.634`, corners as `x,y|x,y|x,y|x,y`). At any other
    client size `BuildTexture` returns without a texture, `RenderToPrimaryScreen` presents
    the cleared back buffer, and the screen stays black until the battle's first frame. So
    the original at 2560x1440 had no opening transition either.
  - Host fix: it patches four imports of MatrixGame.dll (`GetDC`, `ReleaseDC`,
    `GetClientRect`, `BitBlt`; all four or none). Between the first loading frame and
    `ReleaseTextures`, a `GetDC` of the battle window starts a capture: `GetClientRect`
    answers 1024x768 (unless the size has its own transition), `BitBlt` from that DC draws
    the host's copy of the last loading frame (black bars included) scaled to 1024x768 with
    `StretchDIBits`; `ReleaseDC` ends it. `RenderToPrimaryScreen` scales the pieces to the
    real screen. The pieces move at the same pixel speed, so at 2560 they take about 2.5
    times as long to leave as at 1024.
    Tried and removed the same day: the user found it slow, and the loading screen turned
    coarse at its start (the DLL keeps the copy as a 1024x768 DXT1 texture). Fixing either
    needs changes inside the DLL, so the host keeps the original behaviour: no transition
    and a black second at sizes without `Transitions` data.
  - The loading frames showed the main menu at the screen's sides: the load panel's
    pictures are 2048 wide and nothing clears the rest of a 2560 screen. Its background
    (`TfPanelLoad.BackgroundImage`) is only the cockpit's window, 2048x910 at y=107 (log of
    the run above); the cockpit image covers the rest of the height. Cropping to that
    rectangle cut the picture; the game now sends the full height and only the
    background's columns, the host adds black bars at the sides.
- Battles started outside the main menu (2026-12-01): the government (`TfGov`, after
  `SaveGameToMemorySnapshot`, the load panel opened), the star map's Terron battle
  (`TfStarMap.OnOpen`, `PlanetBattleState` 1 at the end of the docking film) and a script's
  `StartRobots` (`TryRunQueuedPlanetaryBattle`, no snapshot or load panel of its own) all reach
  `FRun` and robot_host the same way, and each caller gets the host's result.
  - Test aid: `cheat realbattles <surrender|exit>` turns real battles on in an autotest and starts
    robot_host with `--test-play=<plan>`. A thread there waits for the battle's first frame, then
    posts keys to the battle window (`WM_KEYDOWN` with the scan code in lParam: 3g.cpp `lp2key`;
    the window need not be active, `GFLAG_APPACTIVE` is set by `Run`): ENTER (briefing), ESC
    (menu), S (surrender, result 4) or E (to the main menu, 1), then ENTER every 2 s (confirmation,
    statistics) until `Run` returns. In test play the window is `WS_EX_NOACTIVATE |
    WS_EX_TOOLWINDOW`, shown without activation, and off screen when the game has no window
    (hidden autotests, SDL dummy driver); the host never takes the foreground.
  - No key wins: the archived source's cheat words (`IAMLOOSER` -> result 3, and the rest) sit in
    a `/* ... */` block of `CFormMatrixGame::Keyboard` (MatrixFormGame.cpp 887-1164), and the
    shipped DLL ignores them too (typed into a running battle: nothing). A loss needs the base
    destroyed. So wins (3) and losses (2) stay with playtests; the main menu win was played by the
    user (run `20261201-180505-game`).
  - Scripts with `StartRobots` in `DATA\scripts.pkg` (zlib streams of UTF-16 source): `PC_pla14`
    (`Mansion (H).cmap`, or `(E)` with bought robots) and `PC_part5` (`Asylum.cmap`). `PC_pla14`
    starts its battle in the turn code when the ranger is on `quest_planet`; its result comes as
    `GRobotStatus` (FRun 3 -> 2 won, anything else -> 3 failed; 1 -> main menu).
  - Runs (hidden autotests, Win64, Training.cmap / Mansion (H).cmap, ~19 s per battle, no
    warnings): `solo-battle-gov.txt` (`20261201-203347`): surrender -> result 4 -> back on the
    government screen, `PlanetBattleHistory` 1, no win; then exit -> result 1 -> galaxy freed, main
    menu. `solo-battle-terron.txt` (`20261201-203216`): docking with the Terron, surrender ->
    "Terron battle ... ended with state 4", history 1, landing closed, ranger took off, the Terron
    still there. `solo-battle-script.txt` (`20261201-203405`): `PC_pla14` with `quest_planet` set
    to an uninhabited planet, landing -> battle -> result 4 -> `PB_status` 3 (failed) in the same
    turn, then the script ended.
  - Terron win played by the user (run `20261201-211659-game`, Win64, 2560x1440 borderless,
    `Terron.cmap`, 690 s, no warnings): host exit code 3 -> "Terron battle ... won", the Terron
    queued for destruction, the ranger took off to the star map; the game went on (menu, ship
    screen, star map) and closed normally.
- A failed battle host (2026-12-01, checklist `rh-crash`; DECISIONS.md, 2026-12-01). The
  original asked after a DLL failure (`FormGov.BattlePlanetQuestCrashed`: "data could be
  corrupted; continue, the battle counts as won?", Cancel re-raised and ended the game); the same
  box sat in `fGov`, `fStarMap` (Terron) and `TryRunQueuedPlanetaryBattle`, and `fLoadRobot` had
  no handler at all. Now `TRobotHostSession.Run` turns every failure into `Failure` (launch
  error, link exception, lost connection, exit without `rmResult`), and `FRun` returns
  `RobotBattleFailed` (-1, `RobotBattleFailure` the reason) with zeroed statistics instead of
  raising. The other exception paths (an in-process engine) are unchanged.
  - Government: `Coop.BattleHostFailed` (OK/Cancel). OK -> `PendingTransition := 1`, the screen
    reopens into the battle (claim and park again); Cancel -> 0, the government's greeting.
  - Terron: the same text. OK -> `PlanetBattleState := 1`, the star map reopens into the battle;
    Cancel -> state 5: the [2, 4] branch without a history entry (takeoff, landing lock cleared,
    the Terron stays).
  - Script: `Coop.BattleHostFailedScript`. OK -> the request stays queued and the screen reopens
    (`DispatchPendingScriptRequests` starts it again); Cancel -> FRun 2 (lost) -> `GRobotStatus`
    3. The log now names the status a script gets (`Script planetary battle on ...:
    GRobotStatus n`), autotest word `scriptbattle` (`LastScriptBattleStatus`): PC_pla14 ends in
    the same frame after a failure, so its `PB_status` cannot be read then.
  - Main menu: `Coop.BattleHostFailedMenu` (OK), back to the list.
  - Network client: the government sends `ckMinigameResult` with mode -1 (protocol comment in
    CoopCommands); the host checks the planet, kind, map and difficulty and changes nothing. It
    must be a result: before it, the host refused the reopened screen's dialogue steps ("made on
    day 308, the host is on day 313", run `20261201-221052-net`), as it played days while the
    ranger was parked.
  - Test aid: `cheat realbattles crash`: robot_host writes to address 0 four seconds after the
    battle's first frame (`crash_filter` logs it, exit code `0xC0000005`).
  - Runs (Win64, hidden): `solo-battle-crash-gov.txt` (`20261201-214627`): crash -> box -> Cancel
    -> greeting, no battle recorded; crash -> OK with surrender -> result 4, history 1.
    `solo-battle-crash-terron.txt` (`20261201-214855`): Cancel -> took off, history 0, Terron there;
    docked again, crash -> OK with surrender -> history 1. `solo-battle-crash-script.txt`
    (`20261201-220649`): crash -> OK -> the battle started again -> crash -> Cancel ->
    `GRobotStatus` 3, the script ended. `solo-battle-script.txt` still passes (`20261201-220848`).
    `net-battle-*.txt` still passes (`20261201-222613-net`).
    `net-battlecrash-*.txt` (`20261201-222316-net`): the client's government battle crashed twice
    (declined, then taken again and surrendered); the host took "did not take place" twice and the
    surrender, the client stayed connected, no refusals, every snapshot matching.
  - Not handled: a host that hangs (alive, no frames, no exit). The game waits; killing
    `robot_host.exe` then ends it as above.

### Death, groups, partners and the start (2026-11-21)

- Player death ends the game. When the player's hull drops below 1, `TShip` adds a
  `PlayerDeath` galaxy event (`aShip.pas:4565`, `:4624`, `:5354`, `:5432`, `:5518`; and
  `aGalaxy.pas:15504` when the station the player is docked at is destroyed) and calls
  `ScoreScreen.RecordPlayerResult(False)`. `fGameEnd.pas:338` turns that event into the
  end screen. There is no respawn or rescue mechanic, so co-op respawn is new design.
- `TGroup` (`game/aGroup.pas`) is not a player party: it is an AI group of ships that
  assembles at a star and liberates a system (`SelectLiberationTarget`,
  `BuildLiberationOrders`). Nothing in the game decides "may attack" by group.
- Existing hired-escort mechanic: `TShip.PartnerShip` plus `TPlayer.PiratePartners`. A
  pirate takes money for N months (`TPirate.AcceptPartnershipOffer`, `aPirate.pas:2049`);
  klings have a similar link (`aKling.pas:1568`).
- Start planet (`fGameSettings.pas:313-432`): the first planet of the player's race; with
  the custom rule `StartInCenter`, a star near the centre with at least 2 planets of that
  race. Career preset (`CharacterPreset` 1-5: warrior, trader, pirate) sets
  `CareerStatus` and starting kit through `InitializePlayerAtPlanet`.
- The tutorial (trade, pick up items, shoot asteroids and drones, a training planetary
  battle) is not Pascal code: it is a game script. Script templates come from the
  `Script` block of the game data config (`Globals.pas:1110`) and their bodies from
  `DATA\scripts.pkg`. The changelogs mention "the tutorial script" and that it spawns a
  medical centre and ownerless drones for the player. Its exact template name is not
  yet identified.

### Where a destroyed ship dies, and the rescue capsule (2026-12-07)

- A ship is destroyed by `HullPoints` reaching 0, not freed at once. The killing paths:
  `TShip.ApplyDamage` (beams and missiles through `ApplyWeaponHit`, interceptors), plus
  `ApplyAsteroidImpactDamage`, `ApplyExplosionDamage` and `ApplyStarHeatDamage`, which set
  `HullPoints` themselves. Only `ApplyDamage`'s fatal branch drops loot (a cistern, random
  cheap or valuable items, jettisoned goods, all artefacts, `TUselessItem`s).
- `TStar.NextDay` stage 36 zeroes the hull of every ship docked at a destroyed ship
  (a station); stage 37 deletes and frees every ship with `IsHullDestroyed`. For the active
  player it first waits on the score screen in a `Sleep` loop on the calculation thread.
  A human that is not active was freed like an AI ship (`TShip.Destroy` takes it out of
  `HumanPlayers`).
- Co-op capsule (DECISIONS.md 2026-12-07): with more than one human, the `PlayerDeath`
  events above are skipped, and stage 37 calls `TPlayer.EnterRescueCapsule` instead of
  freeing the human: hull to 1 point, `CapsuleDay` set, installed equipment kept at 10-30%
  condition, items not installed through `DropCarriedItemAsMovingLoot`, goods through
  `DropAllCargoGoods`, and the day of death in `CapsuleDay` (the rescue days counted from it). `ApplyDamage`'s random loot
  (`DropRandomCheapItemsOnDestruction` picks installed equipment too) is skipped for it.
  Immunity: early exits in the four damage functions and
  `FireWeaponAtShip`; `TShip.NextDay` clears an AI's `EnemyShip` and follow order on a
  capsule, and any order of the capsule itself. `TGalaxy.PayTimeDebts` calls
  `RescueFromCapsule` when `RescueDue`. `CapsuleDay` is a trailing field of the
  co-op save block, with `CapsuleCalled`.
- After the day's film a destroyed ship's scene object is out of the star map's space (alpha 0,
  `Graphic.Space = nil`), though the ship stays in `star.Ships`. `fCoopCapsule.ShowCapsuleWrecks`
  attaches the capsules' ships again (alpha 0) when the star map's order mode starts and puts a
  `TContainerSE` ('Container', `Item.c3_0`, a rotating item sprite) at each; `HidePods` takes
  them away when order mode stops. Swapping the ship's own `Graphic` for a container was avoided:
  some code casts a ship's graphic to `TShip2SE` unchecked (`fStarMap` ship info, `fGalaxy2`).
  Rings that pulse over them are the star map's own "centre on ship" rings
  (`TfStarMap.AddMapAnimation` with `Bm.SI.<suffix>Ring`, as `CenterOnShip`), on a 1.5 s timer.
- A teammate picks a capsule up (DECISIONS.md 2026-12-07, step 3). No new order is needed: a
  click on the pod hits the unseen ship under it, and the star map gives the ordinary
  `soFollowShip` (or `FollowTarget`, which `TRanger`'s turn code turns into a near follow for a
  capsule); the network orders (`CoopOrders`) already carry the target ship's id. At the end of
  each day `TGalaxy.PayTimeDebts` takes a capsule on board (`TPlayer.BoardCapsule`,
  `CapsuleCarrier`) for a human in normal space of the same star whose order targets it and that
  is within `CoopCapsulePickupRange`. A carried capsule follows its carrier at each day's end
  (`FollowCapsuleCarrier`: into its star, at its place; it waits while the carrier is in
  hyperspace), is drawn with alpha 0 and gets no pod. When the carrier is landed or docked at a
  day's end, `DeliverCapsule` sets the ranger down there (`LandFromCapsule`, shared with the rescue
  service: hull patched to 10%) and moves 5% of its money to the carrier. A carrier that goes
  into its own capsule drops the one it carries. The rescue service's days still run (it may come
  first). `CapsuleCarrier` is a trailing byte per human of the co-op save block (index + 1);
  protocol version 30. The capsule panel shows the carrier "on board: whose, reward" and the
  carried ranger who carries it. Tests `capsule-pickup.txt`, `net-pickup-*.txt`.
- A ship that hails the player during the day's film opens its talk as a child loop of the
  star map (`TfStarMap.RunTalkDialogs`): `CurrentScreenId` stays `screenStarMap` while the
  calculation thread waits for the answer.

### The other ways to die in co-op (2026-12-07)

Every way into `screenGameEnd` was checked (`grep screenGameEnd`, `GameEndReason :=`):

- `GetPlayer = nil` after a day (`fHangar.TryTakeOff`, `fPlanetNO`, `fStarMap` after a battle,
  `fJump.AdvanceTravel`, `TfAB` timers): in co-op a human is never freed (stage 37 makes the
  capsule), so these stay for single play. The `HullPoints <= 0` checks in `fJump` and `TfAB`
  wait for the player to be freed (`while GetPlayer <> nil do Sleep`); they are not reached either
  (stage 37 leaves 1 point at once, a lost arcade leaves 1 point).
- A planet the Klissans hold (`fPlanet.OnOpen`, `fGov.OnOpen`, `TfPanelMain.EndTurnClicked`
  after the day): `CoopLeaveCapturedPlanet` now acts for every role when more than one human
  plays (it was the network client's only): a message, then the hangar's takeoff (in hot-seat
  that passes the turn). `OnCapturedPlanet` also looks at the planet's own owner
  (`OwnerId = oiDominator`), which `TfPanelMain` checked. Test `capsule-captured.txt`.
- A lost arcade (`TfAB.TimerTakt`, stage 3, after `DefeatCountdownTicks`): in co-op `ArcadeLost`
  ends it through `BeginBattleExit` with hull 1 and `TPlayer.CapsuleDue`; a script's arcade gets
  GABStatus 3 (the original scripts read `GABStatus > 1`, so it counts as over).
  `TGalaxy.PayTimeDebts` puts the human into its capsule at the end of the first day it is in a
  star's space (not landed, docked or in hyperspace): the hole's exit star. `CapsuleDue` is a
  trailing field of the co-op save block. A network client's arcade result sends hull 0 for it;
  the host keeps 1 point and sets `CapsuleDue` (protocol version 29). Test `capsule-arcade.txt`
  (run `20261207-160619-autotest-capsule-arcade`: out in Муррац, capsule on day 309).
- A text quest's death (`TfPlanetQuest.CompleteQuestDeath`): see "Text quest retries" below.
- Script endings: `SF_EndGame` (PC_final's endings 5-18, PC_part7's 11/12, PC_pla01's pirate 8),
  `exit_end` of a dialogue (MS_Terron's conversion, `gerTerronConversion`), `SF_CustomWin`,
  `SF_CustomLose` (no original script calls the last two), `fRuinsTalk.RunScriptGameEnd`. They
  are the story's endings, chosen in a dialogue, not deaths; they still end the game for every
  copy. No original script destroys the player's ship (`ShipDestroy` is called on quest ships,
  groups and a station: `PC_part3`'s, whose docked ships go through stage 36 to a capsule).
- The trailing film effect (`fStarMap`, `TrailingEffectSteps`) needs `GetPlayer = nil`.

### Text quest retries (2026-12-07)

- The original offers its autosave ("Вы хотите вернуться в прошлое...", `MsgLoad`) after a death,
  and after the failure of a quest that is no script's and not the prison's. In co-op
  (`CoopCapsulesEnabled`) the quest screen asks `Coop.QuestRetryFail` / `Coop.QuestRetryDeath`
  there instead (`OfferCoopRetry`) and starts the quest again on the same screen
  (`RestartQuest`): loaded again by id or name, its texts and `GRewardMoney` set as at the start,
  the money and the ext_ script variables of the attempt's start given back (`NoteAttemptStart`,
  in `StartLoadedQuest`), `DaysElapsed` 0, and the time debt its days added (`AttemptDebt`, host
  and hot-seat) taken back. A client sends only the last attempt's days.
- A death refused: `Coop.QuestMedical`, the rescue service's fee (`CapsuleRescueFee(False)`, 15%),
  then the failure's own path (`FinishQuestFailure`: the government's quest failed, a script's
  gets `sqsFailure`, a prison's means leaving it). A client sends `qoFailure` with the fee in its
  money; `qoDeath` is no longer sent in co-op. Hot-seat no longer offers the autosave after a
  failure either (it would load every human's galaxy).
- Test `quest-retry.txt` (`cheat questend death`, values `questretries`, `medical`; run
  `20261207-164619-autotest-quest-retry`). `cheat questend` now ends the quest on the quest screen's
  timer, as a click would, since its end may open a message box. `questplay` answers "start the
  quest again?" with ESC (`CoopQuestRetryAsked`), so a random walk still ends: in
  `net-questres` (run `20261207-172458-net`) the client declined it and sent a failure.
- Regressions passed after these changes: `solo-arcade`, `net-arcade`, `net-scriptquest`,
  `net-questres`, `net-conflicts`, `capsule-hotseat`. Network tests cannot run at the same time
  on one PC (one port, 47100): a second host fails to listen and its client joins the first.
- Days a quest ran in the galaxy (hot-seat, nobody else able to act) are not given back.

### Built-in server experiment (2026-12-10, p8-spike)

- The command-line host accepts `--coop-server`. Both rangers can be guests.
  The simulation still has an active `GetPlayer` for the original game screens.
  The server drives End Turn through that screen after publishing the current day
  and receiving orders from all guests that owe them.
- First three-process run `20261210-144343-net`: seats 0 and 1 on separate clients,
  six orders applied, eight matching acknowledgements across days 301–304.
  The server stopped advancing after both clients left. Yet the server refused
  seat 0's ranger-centre dialogue on each of the four days (`MS_Begin`, ship context).
  The state fingerprint alone cannot check dialogue replay.
- Load order matters for stations bound by two per-human scripts.
  `TScript.ResolveLoadedReferences` attaches ships before `TGalaxy.LoadScriptOwners`
  restores the owners. At that point `TShip.SetScriptShip` can retain only the last
  binding. The load path now restores the per-human bindings at stage 52 when
  the loaded galaxy is active. The server leaves the station's opening dialogue
  to its guest.
- Verified with `net-server-host.txt` and two copies of `net-server-client.txt`
  (invocation in the host script, run `20261210-145418-net`). All three processes
  passed. Both guests kept their rangers, six orders were applied and all eight
  snapshot acknowledgements matched. No order or command was refused. While
  processing concurrent station dialogues the server still reported a difference
  in the intermediate scripts fingerprint. The next daily snapshot matched.
- Dependencies for the next server steps: `ReadRoster`, `PublishRoster` and the
  lobby Hello still reserve seat 0 for the host. Continuing a save selects human 0
  and joins guests by name starting at 1. `AutoEndTurn` still needs an active order
  screen with an enabled button. The server can still open the active ranger's
  station screen, play films and enter local screen callbacks during a day.
  (The roster, Hello and save items are done by p8-slots below.)

### Server slots (2026-12-10, p8-slots)

- Protocol 37. Hello carries `u8 1` from the lobby (then the wanted slot, name, race,
  preset) or `u8 0` from the command line, and the slot held before a lost connection
  plus one (0 = fresh). The 255 trick of the spike is gone. The roster carries the
  first guest slot (1 with a host, 0 on a server); only a host's room lists "1. Host".
- The server always has a lobby room (`MenuRoom`). `StartCoopSession` opens one for a
  new campaign at startup (`--coop-players`, at least 2). The main menu's
  `LeaveCoopRoom` keeps it while no game was made of it, otherwise `OpenServerRoom`
  restarts the session with a fresh room. Every load on the server
  (`CoopAfterGameLoaded`, the main menu's Load or `--load`) opens a saved game's room:
  all rangers free, the first too, guests seated by name. A server room also takes
  command-line guests (a free slot, a save's ended rangers skipped).
- The server's own new game screen sets only the galaxy. `CoopServerLockRoom` (in
  `PrepareNewGameGeneration`) locks the room; the generation thread takes slot 0's choice
  as human 0's name, race (home planet) and preset, portrait 0 as guests have.
- Until every live ranger of a loaded save has its guest the server starts no day
  (`GuestWait` blocks `AutoEndTurn`), with no dialog.
- `StopCoopSession` no longer clears `CoopServerMode`: the server's restarts keep it.
- A guest in game whose server returns to its menu reconnects by itself (p7-reconnect)
  into the new campaign's room; it is dropped again when the server loads a save and
  comes back seated by name. Run `20261210-152053-net` (`net-serverroom`): guest A on
  slot 0 as a Gaal (race 4; the server's screen had People), guest B on slot 1; after
  the server saved, left to its menu and loaded, each asked for the other's slot and
  got its own by name, money and day as saved, a day after without desync.

### Server autopilot (2026-12-10, p8-autopilot)

- `--coop-server` sets `GameHeadless` (`GameSDLDiagnostics`) before SDL starts: the hints
  `SDL_VIDEODRIVER=dummy`, `SDL_RENDER_DRIVER=software`, `SDL_AUDIODRIVER=dummy`. The log
  says "Headless (co-op server): dummy video driver, software renderer" and "audio driver
  dummy" (`SDL_GetCurrentAudioDriver`). `TSDLDevice.Present` presents at most once a second.
  No message box exists there (`SDL_ShowMessageBox` fails), so a crash only goes to the log.
- Days: `AutoEndTurn` presses End Turn once every guest is ready. A server's film frame interval
  is 1 ms (`GetTurnFilmFrameInterval`): films are recorded for the guests (cmFilm) and run
  through, not played. From the guests' orders to the next day's snapshot: 63–266 ms (run
  `20261210-174052-net`, 25 days of two roam bots).
- Most of a roam game's days are long-flight days (`AwaitRemoteOrders`: "goes on without the
  host stopping for orders"); `net:serverdays` counts every new day published, `serverdaymax`
  only the days started on the guests' orders.
- The server's screen must follow its active human (`PlayerScreen`). A guest's orders take
  the ranger off a station while the server still shows the station's screen; a save made
  then names that screen, and loading it crashed in `TfRuinsTalk.OnOpen` (access violation,
  run `20261210-162435-net`). `ServerFollowActiveHuman` (before every day) and
  `CoopAfterGameLoaded` open the human's screen (the star map through the load screen).
- A ship's hail or a planet's call (`TShip.OpenPlayerConversation`, `TPlanet.RequestDialog`)
  for the server's active human, a guest's, opened the talk on the server and the day
  waited for ever (a liner's "attack together", run `20261210-171712-net`). They are now
  refused for a remote active human, as a talk that cannot happen; a normal host's active
  human is its own, so nothing changes there.
- With no connected guest that has the current day (`ServerWithoutGuests`) the server waits
  in `AwaitRemoteOrders`, long flights included; before, two flying rangers' days went on
  with every guest gone. A guest that comes back gets the day and the server waits for it.
- Autotest keys reach a server only between days: an ESC sent while it computes one is lost.
  The server is driven by its guests, so `net-autopilot` does not use its menus; loading is
  checked by `--load`: run `20261210-174333-net` loaded the save that crashed, opened the
  star map ("the save's screen 20 is not ...'s") and played 4 days with both guests.

### No host rules (2026-12-15, p8-nohost)

- The talks a day starts for a human: `TRanger.Build{Money,Cargo}ExtortionResponse` (a ship's
  demand, `TShip.TryExtortShip`), `BuildTrucePaymentResponse` (the truce offers of
  `aRanger`, `aPirate`, `aTransport`) and `BuildAttackRequestResponse` (the joint attack loop
  of `aShip`) open `ShowPlayerDialogue` only for `GetPlayer`; any other human's ranger takes the
  AI branch. The partner talks (`NotifyPartnerBreak` and the like) do the same with radio for
  the others. `TryExtortShip` and the attack loop throttle only `GetPlayer`
  (`TurnsSinceLastRequest < 7`, one request a day).
- Now a guest's human (`CoopHailGoesToGuest`: remote, not automatic, flying, not in its capsule
  or out of the game) gets the hail deferred (`CoopHails`, DECISIONS.md 2026-12-15) and the same
  throttle as the player; the radio of its demand is not sent (it has no answer yet). The
  pre-branch effects (`ReactToExtortionDemand`, `EnemyShip`, career points) happen on the day;
  the replayed answer only runs the nested `Accept*` and `satOnShipTalkedWithPlayer`.
- On the guest the talk opens from the session's tick at rest in order mode (`ShowHail`, before
  `AutoEndTurn`) through `TfStarMap.RunHailTalk` (`TalkScripted`, `TalkType`, `TalkAmount`,
  `TalkText` as `ShowPlayerDialogue` sets them), with `DialogTraceEnabled` off: the answer is a
  command, not talk steps. `ShouldContinuePlayerTravel` stops a guest's long flight while a hail
  waits. The host drops unanswered hails in `AwaitRemoteOrders` after the commands.
- Test aid `cheat hail <human> <money|goods|truce|attack>`: the next `TGalaxy.NextDay` makes the
  nearest ship with no truce hail the human. `net-hail` (normal host, run `20261215-112632-net`)
  and `net-serverhail` (server, its active guest hailed: before, refused) pass.
- A server whose screen follows a landed guest (`ServerFollowActiveHuman`) pressed End Turn on
  the planet screen; the guest took off in that day and `TfPlanet.RefreshPlanetInfo` read the
  nil `CurrentPlanet` (access violation, run `20261215-113056-net`). The End Turn handlers of
  the planet, uninhabited planet, government, station and hangar screens now stop when the
  human has left the place in the day; the follower opens its screen before the next day.
- The host's parked mask (`HostParkedMask`, p5-parked) has the host's own human at bit 0, and
  `AwaitRemoteOrders` (`ParkDays`, the log line) and `OthersParked` (the banner) dropped that bit.
  On a server slot 0 is a guest's: its minigame went uncounted and unnamed. They drop it only on
  a normal host now.
- Script `Dialog()` with a ship or planet during the day for a guest's human is still refused
  (`OpenPlayerConversation`, `TPlanet.RequestDialog`): see open questions.

### Server admin (2026-12-15, p8-admin)

The server has no window of its own to play from, so its administrator works from a guest's chat.

- **Who is the administrator.** `--coop-admin-key=<text>` on the server; a guest started with the
  same option sends the key in its Hello (protocol 38: a widestring after the previous slot). The
  peer whose key matches is the administrator (`TCoopPeer.Admin`, logged as "..., the server's
  administrator"). A server with no key takes every guest on a loopback address (`127.*`, `::1`)
  as administrator, so the player who starts a server and a guest on the same PC needs nothing.
  On an ordinary host (not `--coop-server`) the chat stays plain chat: the host has its own menu.
- **Commands** are chat lines that start with `/`. A server never broadcasts such a line; it does
  the command (`HostAdminCommand`) or answers `cmAdminReply` (kind 42: u8 code, widestring) "only
  the administrator". The guest shows the reply as a chat line in its own language
  (`Coop.Admin*` texts; `<Name>`, `<Time>`). `/help`, `/save [name]` (default `server-<day>`),
  `/saves` (the 10 newest, newest first), `/load <name>`, `/timer <s>` (0 off, at most 3600),
  `/kick <ranger name or number>`, `/stop`. Save names: up to 40 characters, none of `\/:*?"<>|`,
  not starting or ending with a dot.
- **Save** goes to the server's own `Save\<name>.sav`, the same `SaveGameToFile` the game menu
  uses. It is made at the server's orders, or while it waits for the guests' orders of the day it
  has published (the same state its snapshot of the day is made in); never while a day is computed.
- **Load** only at the server's orders: the long flight of its active human stops for it
  (`CoopServerHoldTravel` in `ShouldContinuePlayerTravel`). The server sends "loading" to everyone
  first, then opens `screenGameLoad` as the save manager's Load does; `CoopAfterGameLoaded` reopens
  its room (`OpenServerRoom(True)`), the links drop and each guest comes back by itself
  (p7-reconnect) to the ranger of its slot. A guest told about the load gets no "connection to the
  host lost" box. Measured: from `/load` to both guests back on their rangers about 2.5 s.
- **Timer** sets `CoopTurnTimerSeconds` at once; a running day's deadline moves to now + the new
  time (0 cancels it) and the turn status is published again, so the guests' countdown follows.
- **Kick** sends `cmReject` with reason 7 (`RejectKicked`): the guest sets `Rejected` (it does not
  reconnect), shows "removed from the game" and leaves its copy of the galaxy for the main menu
  (the game menu's Exit steps). The server stops waiting for that guest's orders at once (the
  peer is no longer welcomed) and closes the link itself after 3 s if the guest has not. Its
  ranger stays in the galaxy, as a guest's that left; the slot is free for the next guest.
- **Stop** sends reason 8 (`RejectStopped`) to every guest, wherever the server is (also while it
  waits for guests): each says "the administrator ended the game" and goes to the main menu. When
  the guests have gone (or after 3 s) the server process ends; under an autotest it stays for
  the script to end it.
- Test: `net-admin-*.txt` (server with key `k1`, guest A with it, guest B with a wrong one).
- Chat lines: the game's chat font has no `«»` and no `—` (they are dropped), so the texts use
  `"` and `:`. A text with a placeholder must be filled with `UnicodeStringReplace`: FPC's
  `StringReplace` takes AnsiString and turns Cyrillic into `?`.

### Server launch from the lobby (2026-12-15, p8-launch)

The lobby's "Create game" no longer hosts in the player's process: it starts a server and joins it
as a guest (`CoopServerLaunch.pas`). `--coop-lobby-host` keeps the old in-process host (slot 0 the
player's); `run-net.ps1 -Lobby` passes it to the host copy unless `-LaunchServer` (or a
`--coop-server` host). Only on Windows; elsewhere the lobby hosts in process as before.

- **The process.** The same `Rangers.exe` (`ParamStr(0)`, `CreateProcessW`, no handles
  inherited), with `--game-dir=<current dir>`, `--user-dir=<player profile>\CoopServer`,
  `--language`, `--coop-server` (headless by itself: dummy video and audio), `--coop-owner=<pid>`,
  `--coop-turn-timer`, `--coop-admin-key=<16 hex digits, random>`, `--coop-save-dir=<player
  profile>\Save`, and `--coop-players=N` or `--load=<save>`. Before the start the player's
  `CFG.TXT` and `newgame.txt` are copied into the server's profile (mods, options). The server's
  own log, settings and autosaves stay in `CoopServer\`. Measured: from Create to the server
  listening about 0.3 s; a guest that connects first is retried until it listens.
- **pid file** `CoopServer\server.pid`: line 1 the process id, line 2 the admin key. "Running" =
  that process is alive and its image is this game's exe (`QueryFullProcessImageNameW`), so a
  reused pid does not count. Create with one still running asks "stop it?" (TerminateProcess);
  the Join tab and the lobby's own join take the key from the file, so the player's game is the
  administrator, a game restarted after a crash too. A taken port 47100 (another host) is told
  before anything starts.
- **New campaign.** The player's lobby waits on the room as a guest. When every slot has a name
  (`cmLobbyRoster`: first slot 0, not a save's room) its Accept opens the player's own New Game
  screen with `CoopServerSetup`: its Ok writes `newgame.txt` as usual, sends it
  (`cmServerStart`, kind 43, protocol 39: u32 bytes, the file) and goes back to the main menu,
  which keeps the room (`CoopKeepMenuRoom`: `LeaveCoopRoom` does nothing once) and reopens the
  lobby by a timer. The server takes it only from its administrator, only in a full new-campaign
  room with no galaxy (else `arDenied` / `arBusy`): the bytes become its `newgame.txt`,
  `NewGameSettingsConfig` is reloaded, its main menu opens `screenNewGame` (Tick), the screen
  presses Ok itself every 0.5 s while `CoopServerStartPending` (twice with the extended rules),
  and the introduction goes on when the galaxy is made. The race, career and name of that screen
  are not used: every ranger is a guest's lobby choice. Measured: Ok to the first snapshot 9 s.
- **Saved game.** Create + "Load game" opens the save list; its Load starts the server with the
  file (`CoopLobbyTakesSave`) instead of loading, and the main menu reopens the lobby to join it.
  The server opens a save's room after the load (p7-save), and the guests are seated by name.
  A server started with `--load` listens only once the save is loaded (`Rangers.dpr` skips
  `StartCoopSession`; `CoopAfterGameLoaded` opens the room): before that it had a new campaign's
  room, which refused the creator's slot ("ranger slot unavailable"), and a refused guest stops
  trying. A guest that connects before the port is open is retried.
- **Admin saves** go to the player's `Save` folder (`--coop-save-dir`), made if missing: a fresh
  profile has none until its first save, and the save thread failed with OS error 3 while `/save`
  had already answered "saved" (it is queued, `SaveWriter`).
- **Coming back.** A guest whose name a begun campaign has is seated on that ranger whatever slot
  it asks (`HostHello`: `ContinueRoom or RoomLocked`; the race and career are no longer compared).
  So after a crash, or after leaving the game, the player joins `127.0.0.1` with the same name.
- **End.** Leaving the game (game menu, Exit) on the game that started the server asks whether to
  stop it: yes sends `/stop` and waits up to 6 s for the process (then TerminateProcess); no
  leaves it playing for the others. A server with `--coop-owner` ends by itself after 300 s with
  no welcomed guest (`--coop-owner-idle=<s>`, forwarded by the player's game to the server it
  starts, for tests); this counts from its start too, so a server nobody joined does not stay.
  The lobby's Back before the game ends the server it started.
- Test: `net-launch-*.txt` (`run-net.ps1 -Lobby -LaunchServer`).

### Network tests in server mode (2026-12-15, p8-tests)

`run-net.ps1 -Server` runs a host/client test pair against a headless server
(`--coop-server --coop-test-standin`); `run-net-suite.ps1` runs the list `tools/coop/net-tests.txt`
(name, tags, run-net arguments) one test at a time and prints one line each.

- **Stand-in.** A host script was written for a host with its own ranger (human 1, slot 0). In
  server mode it runs on the server (cheats, asserts and counters read the authoritative galaxy),
  and a third copy, the stand-in, joins as slot 0 with `net-standin.txt` (or `-StandInScript`) and
  only ends its turns. The server holds each day (`CoopServerHeld`) unless its script is in
  `endturns` or `roam`: that is "the host is at its orders". There `endturns` and `roam` only wait
  for their condition (nobody to click). The stand-in's peer (slot 0 with `CoopTestStandIn`) is
  left out of the counters a host would not have counted for itself: `net:clients`, `net:acked`,
  `net:commands`, `net:dialogues`, `net:orders`, `net:refused`; `net:guests` counts everyone.
- **Host-only lines.** `@host <cmd>` runs only on a host, `@server <cmd>` only on a server, so a
  script whose host acts itself (takes off, flies) gets a server branch: the stand-in does it
  (`net-pickup-standin.txt`) or the server only waits. Tagged `[host]`: tests of the host's own
  ranger (`continue`, `hostquest`, `hostending`, `lock`); `[server]`: tests written for a server.
- **What it found** (first run 43 of 58 passed):
  - A guest's retirement (`ckGameEnd`) did not end the server's wait: the server publishes whom the
    day waits for only on a guest's orders, and a retired human gives none. AutoEndTurn on a server
    now calls `PublishTurnStatus` first.
  - The replay of a guest's dialogue compared the whole scripts' fingerprint with the guest's, so
    any other human's dialogue in between was a "difference". Compared now only if no other human's
    command changed the galaxy since the last snapshot (`DialogChangedHumans`, a bit per human,
    cleared at each snapshot).
  - A server sends the next day about 0.1 s after the last orders, so a client script read the
    galaxy while the next snapshot loaded ("no galaxy"), and a snapshot came while the autotest's
    `talk` waited for its timer (`StartPendingTalk`): the client crashed in TfTalk. Now a client's
    script command waits while a snapshot loads (`CoopClientLoading`), `OrdersAtRest` is false
    while a talk is pending or open (`TalkSessionOpen`: the talk loop is not the screen's
    `ChildLoop`, so `ScreenAtRest` did not see it; a player's own talk could get the next day
    too). The talk crash itself was the test's: a client on a long flight ends its turns by itself
    (p4-autotravel) and waits under the "waiting for the day" box, and the autotest's `talk` opened
    a talk there, which a click cannot; `talk` now refuses under a dialog, and `shiptrade` waits
    for a trader without flying (any ship of the star can be talked with). And `holdsnapshots on|off` keeps snapshots back for a test's checks
    after a text quest.
- **Crash on the host PC** (`net-crash-*.txt`, `-RestartScript`): the autotest's `crash` kills the
  client's process (TerminateProcess, exit 9) in a black hole's arcade. The server counts it gone
  at once (the socket closes), plays on; the hole's ship flies through as any ship (the arcade was
  only that copy's, no result comes). run-net starts the client again with the same name: it is
  seated on its slot (`reconnects` 1), gets the galaxy and plays on. A robot_host crash is already
  covered: `battlecrash` passes in server mode.
- **Conditions** take `+ <value>` / `- <value>` (`day >= $d + 2`); before, the rest of a condition
  was ignored without a word, so such a wait passed at once. Extra words are an error now (no script
  had any).
- **Timing.** run-net stops a test as soon as a copy fails (non-zero exit) or the stand-in ends
  early, not at the timeout; clients join in order (client N after client N-1's "Joined"), so
  slots are fixed.
- **Fast mode** (`--coop-test-fast`, `CoopTestFast` in aGalaxy; run-net `-Fast`, the suite's
  default): a day's film runs through as on a server (frame interval 1) and 20 of its steps a
  timer tick, `waitfor idle` needs 500 ms of a still screen (1000 without), `endturns` waits 500 ms
  after its click (1200). A film then takes ~0.2 s instead of 3-8 s (films were 44% of
  shiptrade's time). The film tests (`[film]`: film, delta, travel) run without it.
- **Parallel runs** (`run-net-suite.ps1 -Parallel N`): each test in its own PowerShell on port
  47200 + 10 k, run folders unique (`New-RunDirectory` adds 2, 3...); lobby tests (one lobby
  port) and `[solo]` ones run alone after. At -Parallel 3 the whole list takes ~35 min on a
  server, ~30 on a host (~2 h one by one without fast).
- Found by the full runs (2026-12-16):
  - the server's `fPlanet.SelectMusic` with no ranger on a planet (soak, day 354): an AV;
  - the server sent a guest that came back while it sat in its main menu the galaxy of the game
    it had left; now `HostTick` sends nothing there (`screenMainMenu`), and a save loaded from
    that menu is announced to the room's guests as an administrator's load (`arLoading`: no "host
    lost", they come back by name);
  - Keller left a guest's arcade (section "Keller in a client's arcade", Keller held);
  - test scripts: races a fast day shows (scriptbattle, questres), random text quests of 400+
    choices (questres, park: ended by `cheat questend`), a ship that buys goods (`WouldTrade`:
    the trade screen's room, `GetCargoFreeSpace - GetDesiredCargoFreeSpace`), the dominion's
    ship of parts (`cheat dominionshop`: a 500 pirate hull of a coalition race with a hook slot
    and a weapon, first in the shop).

### Dialogues a script starts in the day (2026-12-23, checklist `p10-scripttalk`)

Survey of 2026-12-23 (every stream of `scripts.pkg` inflated, streams of 65536 bytes joined to the
next; read from the scripts' source, not played). `Dialog(` is in 7 story scripts and in one small
test script; none in `Main.txt`, `CacheData.txt`, `Lang.txt`; every call is given a ship or a
group, never a planet. For the server's active human it returns 0, for any other human it is left
out (`ScriptUiMuted`). A click on the ship runs its state's own dialogue
(`State.DialogTextOrVariable`), which helps only where that is the same dialogue:
- Stuck: PC_part5 (pirate career, step 5) at `quest_state` 19, the choice about the Ataman
  (`DialogAtamanChoice`): `ataman_choice` is set only there, a click on the Ataman gives another
  message (`DialogAtaman`, message 12). PC_pla15 (a ruler's task): the Maloc is hired
  (`MalocHired`) only in `DialogMalocYes` after the duel, and the task needs all five hired.
- A way round by a click: MS_Begin's kill quest (`dDron`, `dPartner`), PC_part5's first meeting
  (`DialogShu` at state 0) and its diplomat (state 10).
- Lost once and for all, the line goes on: PC_pla09 (`DialogNotSoHard`, `DialogNowRun`), PC_pla15
  (`DialogRulerStart`, `Help`, `Win`, `DialogMalocNo`), PC_pla18 (`DialogGreeting`, two answers
  before the attack): their flags are set before the call.
- PC_part2 (`DialogStukach`): `stukach_talk` stays 0 and the ship is destroyed after the call, so
  it is made and destroyed again while the capsule lies near the ranger.
- PC_fem_rangers: the warnings (`diplo_annoy`, `supply_annoy`, `center_warning`) never come, so
  what they lead to does not either; a partner's break-up is not told.

Before this step a guest's human got none of them: `TShip.OpenPlayerConversation` refuses a remote
human, and `ScriptUiMuted` leaves out the call of a script that runs for a human who is not active.

- `SF_Dialog` on the host, for a script whose human (`GetPlayer` inside `EnterScriptOwner`) is a
  guest's, runs nothing of the dialogue and puts it on the human (`DeferDialogToGuest`,
  `CoopHails.CoopDeferScriptTalk`): `TPlayer.CoopHails`, kind `CoopScriptTalk` = 100, with the
  script, the dialogue's name and the ship. These fields are saved for that kind only, so older saves
  load. The ship may be landed, as in the original (only the same star is asked): PC_part5's
  Ataman stands on his planet when his choice comes.
- The guest opens it as a hail (`ShowHail` -> `ShowScriptTalk`): `CoopPublishShip`, `CoopCallDialog`,
  `TfStarMap.RunScriptTalk`, all of it steps of a `ckDialog`. The host takes the talk off the human
  when it repeats the dialogue's step (`CoopTakeScriptTalk`), so flags the dialogue's code sets
  (`ataman_choice`, `stukach_talk`) stay unset until the guest has opened it.
- An unanswered talk stays for the next days while the ship is in the ranger's star. A script that asks
  daily keeps one. An answer made on an older day is refused by the host and the talk opens again.
- `ShipDestroy` of a ship whose talk was put off the same day waits for the talk (`CoopHoldShipDestroy`).
- Found on the way: a refusal that came after the copy had loaded the next day held that day's
  dialogue steps and ship layout back (`LayoutHeld`). A refusal of a command made on an older day no
  longer does (`OlderDaySequence`).
- Test aids: `cheat scripttalk <human> <script> <dialogue> [destroy]`, `cheat scriptrun <script> <code>`.
  A script started by `cheat script` lacks what its task sets up when it is taken (PC_pla15's
  `members_status` array, PC_part5's `quest_star`): set it by `scriptrun`.
- Tests on a server: `net-scripttalk` (both guests, active or not, a destroyed ship), `net-scriptchoice`
  (PC_part5's own code to the Ataman's choice and on to state 22), `net-scriptlate` (a late answer).
  PC_part2's, PC_pla09's, MS_Begin's and PC_fem_rangers' own talks were not played.

### Package and logs for the live test (2026-12-23)

`tools/coop/package.ps1` builds one zip (`artifacts/SRHD-Coop-Win64-<date>-<revision>.zip`, 15 MB):
the program of the 64-bit debug build (the one all network tests run; its line numbers are in the
backtraces), all DLLs, `robot_host.exe` (the zip of 2026-11-26 had none, so its battles ended at
once), `PlayCoop.exe`, `build.txt`, licences, instructions. It refuses a changed
working tree unless told otherwise. `run-net.ps1 -Exe <package>\bin\Rangers.exe` runs a network
test on an unpacked package. The zips stay in `artifacts`: a memory dump is read with the very
program that wrote it.

What a player's PC keeps, all under the package's `Profile`:
- `rangers-fpc.log` and `.1` ... `.9` (was 3): one a start, at most 4 MiB each. The first lines name
  the revision, the mods and the PC; the last is "Session ended" unless the game crashed.
- `CoopServer\rangers-fpc.log*`: the same of the server this player's lobby started.
- `robot_host.log`, `.1`: the last two planetary battles (one until now: a crashed battle played
  again lost its log).
The administrator's key no longer goes to the server's log.

A report (`LogCollector.cs`; `Reports\SRHD-report-<PC>-<time>.zip`) zips them with `CFG.TXT`,
`newgame.txt`, the three newest saves of the game and of the server, and:
- Windows' Application log, events 1000 (crash) and 1002 (hang) of the last 14 days whose fields
  name a program of the package: crashes that leave no exception in the log. No rights needed.
- a minidump (~100 KB: stacks, threads, no heap) of every copy still running. For a hang:
  `lldb -o "target create --core x.dmp Rangers.exe" -o "bt all"` gives the Pascal stack with files
  and lines (checked on the packaged program in its main menu).
- `summary.txt`: per log the build, mods, how it ended, its warnings and errors.
Left out: `server.pid` (the key) and `coopid.txt` (the player's id).

The launcher (`PlayCoop.exe`: `Launcher.xaml`, `Launcher.cs`, `Shapes.cs`; WPF of .NET Framework 4,
which Windows 10 and 11 have, built by the framework's own `csc.exe`) finds the game by the saved
path, GOG's registry key or Steam's libraries, tells another version than 2.1.2500, starts the game and waits for it. It makes a report by itself when the game's log has no
"Session ended; exit code=0" after the game is gone, or the server's has none and its process is
gone; on request from its settings (a hung game). `--report` makes one without a window;
`--shot=<png> --state=ready|nogame|settings|running|crash|update|updating` draws the window to a file.
Its icon is `portable/icon/PlayCoop.ico`, our own drawing: two rangers' ships after the shape of the
human hull from 48 px up (`large.svg`), plain wedges below (`small.svg`), where the ships cannot be
read. After a change of a drawing run `portable/icon/make-icon.ps1` (Edge draws it).

Updates (2026-12-24): a push to `coop` that changes the program, `robot_host` or the launcher runs
`.github/workflows/coop-release.yml` on GitHub's Windows machine: `package.ps1`, then `release.ps1`
makes the release `coop-<commit time>-<revision>` with the zip and `update.txt` (revision, commit
time, tag, file, size, SHA-256). `PlayCoop.exe` (`Updater.cs`) reads
`releases/latest/download/update.txt` at its start and after each game, and offers a build committed
later than its own (`Committed` of `build.txt`; a package without that line is never updated).
- The swap is by moves inside `<package>\Update`: the old parts to `old`, the new to their places,
  then the file `done`. No `done` at the next start: the old parts go back. A running exe can be moved.
- Refused while `Rangers.exe` or `robot_host.exe` of the package runs (the server lives 5 minutes
  after its last player). `Profile`, `Reports`, `game-path.txt` are not touched.
- A program compiled by `csc.exe` 4.0.30319 has no target framework mark, so TLS 1.2 is asked for
  by hand; GitHub refuses less.
- Tested by clicks on a local release server (`--update-from=http://127.0.0.1:<port>/`, the same
  paths as on GitHub): updated and not offered again, no network, an older release, a damaged zip,
  the package's program running, a file held open (moved back, the second try works), an update cut
  off before `done`.
- Workflow files run from the pushed branch; "Run workflow" by hand needs the file on `main`.

A new profile is taken for a first run, which sets `MultiThread=False`: the game then keeps to
processor 0, and a player's game and its server would share it. `PlayCoop.exe` writes the first
`CFG.TXT` from the game's own with `MultiThread=True` and `CurrentVersion`.

The Application log also shows the compiler (`ppcx64.exe`) crashing now and then on this PC: a build
that ends with no error of its own is to be run again.

### File names and the system's code page (p12-save-over)

The game is built with 8-bit strings of the system's code page. On a Windows without a Cyrillic one (1252)
`AnsiString(name)` makes "????" of a Russian save name: `FileExists` says no, `RenameFile` then fails
with error 183, the save is missing from the list and cannot be opened. `ParamStr`, `GetCurrentDir` and
`FindFirst` with `TSearchRec` lose the letters too. File names stay `UnicodeString` all the way:
`NativeGamePath(name)` without a cast, `TUnicodeSearchRec`, `GameArgument` (UTF-8 bytes) for `ParamStr`,
`GameCurrentDirectory` for `GetCurrentDir`; `TFileEC` opens loose files by the full name. The test
`save-cyrillic.txt` shows it only on such a PC (`[Text.Encoding]::Default` in PowerShell).

### The seam between two days and motion inside one (2026-12-24, p12-motion, p12-seamless)

- `GetTickCount` and `timeGetTime` step by about 16 ms on this Windows, so a 5 ms timer ran in bursts of
  three: ships and camera jumped by 3 film steps at a time. `GameTickCount` now comes from the
  high-resolution counter (`GamePreciseMs`), and frames are paced by it (`WaitForNextFrame`).
- A film has 200 steps; at speed 3 a frame falls between two of them. `TfStarMap.ShowGlide` draws objects
  and camera between the last step and the next one (`TEFilmObj.Glides`).
- Loading a day in one piece kept the last frame for 156-172 ms. By parts of 2.5 ms during the film
  (`PrepareSaveAhead`, `StepSaveAhead`), with script code compiled only when it first runs, the gap between
  two films is 31-47 ms and the day's own loading 15-32 ms; about 280 frames per film instead of 210
  (1 guest, speed 3, software renderer, `measure-day-*.txt`, `--coop-measure-load`).
- A galaxy half loaded holds numbers in place of references, so it cannot be destroyed as usual: one that
  is dropped in that state stays in memory. The old galaxy is freed by parts too (`StepRetiredGalaxy`).
- Loading and destroying a galaxy touch globals outside of it (`ResetSharedState`, `ReleaseSharedState`):
  a second one beside the live one needs these apart.
- Script parts from a save are compiled at their first run (`TCodeEC.OnPrepare`, `CompilePart`); the turn
  code's saved variables wait for it in `LateTurnVariables`. `SaveState` compiles what it writes.
- Script bindings to a ship are cleared for every human's ranger (`ClearShipBindings`); only the active one's
  were, and the server crashed on the other's.

Faults of that game, found in the players' reports (build be46dd1):

- "Connection error" was a crash: EAccessViolation in the loader thread at Rangers.exe+$64D029 =
  `TfStarMap.FindObjectAtCursor`, PlayerStar nil. A guest whose session ended on its star map
  (`LeaveEndedSession`) freed the galaxy first, so `TfStarMap.OnClose` skipped `StopOrderMode` and the scene kept
  `ScrollChangedCallback`; the next game's loading moved the map and ran it. Each time until the program
  is started again. `llvm-symbolizer --relative-address -e Rangers.exe <offset>` (from windows-tools) names
  such an address: the released exe has its debug lines.
- A ranger with `InHyperspace` and an order other than soJump, soJumpHole, soTeleport never comes out: the days left
  are in `OrderStateData` of the jump (`TShip` film preparation).
- `RuntimeActive` False (WM_ACTIVATEAPP in a full-screen window) keeps `GR_WinMessage` in its loop: messages and the
  network tick go on, frames and films do not.
- After a departure's film the client opened the new star's map through the load screen and stood there; a
  departure's snapshot was often replaced by a newer one before it was applied, and its film lost.
- Measured on the test Terron's star (debug build, other tests beside it), from the departure's film to the
  arrival's: 10.2 s before; 3.2 s with the turn ended at the departure film's start; 0.8 s without the Terron's
  destruction (`Bm.Star.Terron_Transform_a`, `TerronAfter_a`, 3 s, on the server too); 0.17 s with the
  background (`Bm.BGO.bg*`, 0.47 s) read ahead. More than `InPlaceImageLimit` images missing bring the load
  screen: this was the cockpit the players saw in a jump. `[cache]` lines name an image that took 150 ms or more.

A day in a live game of three (2026-12-24, protocol 51, 2 guests over a virtual network, `p13-delta`):

- 299 gaps between films: 205 up to 60 ms, 87 over 200 ms. The server computed a day in 94 ms (median) after
  the last orders. A snapshot was 938 KB (median); it was loaded 0.17 s after the sending on the server's PC
  and 0.96-0.99 s after it at the others: the transfer was the pause.
- `CoopDelta.PackSnapshot`: 91-95 KB for a day instead of about 0.94 MB, of it the state table about 16 KB;
  packed and unpacked in under 65 ms together with the capture. Films packed by zlib: 87 KB to 49 KB.
- `CoopArrival` puts a snapshot together on the peer's reader thread, so the film does not stop for it.
- The save image's galaxy may be neither packed nor masked (`AddRawState`: a negative size and the seed
  `RawSeed`); no films after it leaves `FilmHistory` as it is.
- `TConstellation.Known` is the save's old field (somebody knows the sector); `Visible` asks for the map of
  the human `GetPlayer` means. Each human's sectors are at the end of the co-op block of the save.
- A bubble is closed by an animation, and the box loses it only at its end: a day that came in between
  brought it back even on the same copy (`NotesBubbleClosing`).
- The lobby's port is fixed, 47100. A lobby test would have joined a game played on the same PC:
  `--coop-lobby-port`, given by `run-net.ps1 -Port`. Lobby tests now run in parallel too.
- Windows Defender (signatures of 2026-12-24) finds nothing in the package's programs. None is signed.
- The settings of planetary battles are the right side of the game's settings window
  (`settings-battle.txt`). The battle itself has none, as in the original.

## 6. Open questions

- Whether a 32-bit host's snapshot loads in a 64-bit client (the other way works,
  section 3, "Network snapshots").
- Two processes with separate profiles work on one PC (section 3). Two visible,
  simultaneously usable game windows still need a desktop test (`p0-window`).
- Linux/macOS battles: Wine or automatic victory (`rh-nonwin`).
