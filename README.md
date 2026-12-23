# Space Rangers HD Co-op

A LAN co-op for **Space Rangers HD: A War Apart**: 2 to 4 rangers in one galaxy, each on their own
PC. It is a fork of the
[Free Pascal port](https://github.com/pakompom/SpaceRangersHD_FPC) of the game, which is based on the
recovered Delphi source. Unofficial, not affiliated with the game's developers or publisher.

**[Download for Windows x64](https://github.com/VanGoo1/coop/releases)**. There is no game data in
it: every player needs their own installed game, version 2.1.2500 (GOG or Steam).

The co-op works and has automated network tests, but it has been played live very little so far.
Expect bugs, and please send reports (see below).

## What it does

- One campaign for everyone: the galaxy, the Dominators and the story are shared, the ranger, the
  money, the quests and the ship are each player's own.
- Days go by for all players at once. Orders can be given at any time, also while a day is shown;
  any player can pause the game or change its speed.
- A player busy with a text quest, a planetary battle or a black hole's arcade plays it on their own PC.
- A ranger shot down waits for help in a rescue capsule, the game goes on.
- A player who lost the connection comes back to the same ranger. A saved campaign continues from the lobby.
- Chat, a table of the players, a journal with the talks of the whole team.
- Planetary robot battles run in the game's own battle engine.

## How to play

1. Every player takes the **same** release and turns on the same mods. Extract the ZIP into an ordinary
   folder (not Program Files, not the game's folder) and start `PlayCoop.exe` from there. Do not start it
   from inside the archive: the settings and saves would be lost.
2. The launcher finds the installed game by itself; another folder can be chosen in Settings. Press Play.
3. One player: **LAN game** > **Create game**. The server starts on that PC in the background. Allow
   `Rangers.exe` in the Windows firewall if it asks.
4. The others: **LAN game** > **Join game**, with the name or the IPv4 address of that PC (`ipconfig`
   shows it). The port is TCP 47100. For a game over the internet use a VPN such as Radmin VPN or Tailscale.
5. In the room everyone sets up their ranger and marks it Ready, then the creator presses Next.

| Key | What it does |
|---|---|
| Space | pause for everyone, and on again |
| `+` / `-` | speed |
| `/` | chat |
| Tab (held) | the players and their connection |

The creator saves the game with `/save` in the chat.

## Reporting a problem

The game always writes its logs. A report is one ZIP with the logs and the last saves:

- after a crash the launcher makes it by itself; the **Show report** button shows it;
- if the game hangs or does something wrong, leave it open and choose **Settings** > **Create report**
  in the launcher.

Make a report on every player's PC: an error of one copy often shows only in the log of another. A report
holds the PC's name, folder paths with the Windows user name, the players' IP addresses and the chat, so
send it only to people you trust and do not post it in public.

## Building

On Windows, from PowerShell, with the dependencies of [BUILDING.md](BUILDING.md):

```powershell
Set-ExecutionPolicy -Scope Process Bypass -Force
. ./tools/setup-windows.ps1; python tools/build.py   # the game
./robot_host/build.ps1                               # the 32-bit host of the battle engine
./tools/coop/package.ps1                             # the release ZIP
./tools/coop/run-net-suite.ps1 -Server -Parallel 3   # the network tests
```

The co-op is made for and tested on Windows x64. The port's other platforms (Linux, macOS, Android, iOS,
WebAssembly, Switch) are in the source, but the co-op was not tried there; for them see the
[original port](https://github.com/pakompom/SpaceRangersHD_FPC).

## Logs without the launcher

The launcher keeps the logs in `Profile` next to it. The game started by itself writes them elsewhere: find `rangers-fpc.log` here (the error dialog also shows its path):

- Windows: `%USERPROFILE%\Documents\SpaceRangersHD\` (paste into File Explorer's address bar).
  If Documents was moved, enter `shell:Personal` instead, then open `SpaceRangersHD`.
- macOS: `~/Library/Application Support/SpaceRangersHD/`.
- Linux: `$XDG_DATA_HOME/SpaceRangersHD/`, or `~/.local/share/SpaceRangersHD/`.

Set `SR_LOG_LEVEL=debug` before launch
for more detail, or `warning` / `error` for less output (default: `info`).

## Layout

- `source/`: game source, organized by subsystem. The co-op is in the `Coop*.pas` and `fCoop*.pas` units.
- `robot_host/`: the 32-bit program that runs the original battle engine.
- `tools/coop/`: co-op tests, test scripts, the launcher and the package.
- `tools/`: build, run, compiler bootstrap, and formatting scripts.
- `platform/`: Pascal windowing, input, graphics, audio, and OS services.
- `platform/wasm/`: browser page and adapters to Emscripten's host runtime.
- `platform/android/`: Android launcher, SDL activity, resource import and native entry point.
- `platform/switch/`: libnx entry point and controller input for Switch homebrew.
- `native/`: OKGF and SDL build integration for desktop, Android and the browser.
- `vendor/okgf/`: pinned [OKGF](https://github.com/pakompom/okgf) submodule.
- `vendor/fpc/`: pinned [FPC fork](https://github.com/pakompom/fpc_sr) submodule.

## Documentation

- [Co-op: how things work](docs/coop/RESEARCH.md) and [why they are so](docs/coop/DECISIONS.md)
- [Build setup](BUILDING.md)
- [Development gotchas](DEVELOPING.md)
- [Porting and behavior reference](CHANGES.md)
- [Attribution](NOTICE.md) and [license](LICENSE)

The port is developed with LLMs such as GPT-6 Astra through Codex, the co-op with Claude Code.

The port follows the recovered source from
[SpaceRangersHD_decomp at `cd488c5`](https://github.com/pakompom/SpaceRangersHD_decomp/tree/cd488c5be075beec9e97e54c2dd92a7ff8e5b1a7),
which reconstructs the **2026-10-06 prerelease** build. It retains the platform
adaptations and behavior corrections described in [CHANGES.md](CHANGES.md).
