# Co-op decision log

Newest last. Each entry: what was decided, why, and what would make us revisit it.
Facts behind the reasons are in [RESEARCH.md](RESEARCH.md).

## 2026-11-21: Simultaneous turns with a host-authoritative galaxy

All players plan at the same time, the host simulates the day and sends the state back.
Waiting for each player in turn (Civilization-style) would leave everyone idle most of the
time, because one day in the galaxy is short. Lockstep is ruled out: one RNG feeds both logic
and visuals, and turns run on a separate thread, so clients would drift.

## 2026-11-21: Minigames are "parked", with a time debt for quests

Text quests, planetary battles and black-hole arcade run locally on the player's machine
while their ship stays at the planet, invulnerable and always "ready". Others keep playing.
Quests run in `StandaloneQuestMode`, and the days a quest consumes are paid back as a time
debt afterwards. Revisit if playtests show the debt rule feels unfair.

## 2026-11-21: Base the fork on the FPC port, not the decompilation

The port builds natively on Windows in minutes, can be debugged, and is not bound by the
byte-exact matching rule. The decompilation needs WSL + Wine and has no debugger. The port's
missing planetary battles are solved by the next decision. The decompilation stays in
`reference\` for checking original behaviour.

## 2026-11-21: Planetary battles run in a separate 32-bit process (RobotHost)

The user requires planetary battles in the final co-op game. Options considered:
loading `MatrixGame.dll` inside the SDL-based port, a separate host process, or rewriting
MatrixGame on SDL/OpenGL. A separate process was chosen because the DLL subclasses the
window, owns the message loop and resets the D3D device, which conflicts with SDL owning the
window; a crash in the DLL must not take down the network session; and it lets the game
itself stay 64-bit. The experiment of 2026-11-21 proved the DLL runs in its own process.
Cost: battles work only on Windows (Wine elsewhere). A rewrite stays possible later.

## 2026-11-21: Workspace layout

One folder `E:\SRHD_Coop` with `coop\` (this repo), `game\`, `runs\`, `reference\`.
All co-op code, including `robot_host` and test scripts, lives in this repository on
branch `coop`; game data and test output stay out of git.
