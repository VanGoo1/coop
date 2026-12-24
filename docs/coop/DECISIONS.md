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

## 2026-11-21: Up to 4 players

The lobby, the per-star simulation (phase 2) and its benchmarks target 4 players. More
players mean more detailed stars and films per day, so the day would get slower.

## 2026-11-21: Shared war, personal everything else

The Klissan war, system liberation and the final battle are shared: one state per galaxy.
Government missions, quest chains, ranks and awards are personal. A chain that can run
only once per galaxy goes to the first player who takes it; it then appears in every
player's quest panel as taken by that player, so nobody chases it blindly.

## 2026-11-21: Shared victory, personal score

Defeating the Klissans wins the game for everyone. Every player sees the final screens,
with their own score and rating.

## 2026-11-21: Minigame conflict rules accepted as proposed

A minigame result always applies, even if the planet was captured meanwhile. Government
mission deadlines do not run while the player is in a minigame. A parked ship cannot be
attacked. One quest or battle can be played by one player at a time, first come first
served. Revisit after playtests.

## 2026-11-21: Planetary battle retries stay as in the original

The DLL restarts a mission internally and reports only the last attempt (RESEARCH.md
section 5). Players may retry freely, as in single player; limiting it would need changes
to the GPL DLL.

## 2026-11-21: Death, rescue, PvP, transfers and start

- Death no longer ends the game. A destroyed player stays in a rescue capsule where the
  ship died: parked, invulnerable, always ready. Cargo drops into space as in the
  original. A teammate can pick the capsule up and bring it to any planet or station
  (small penalty: paying for a new ship). If nobody comes within N days (host setting),
  a rescue service takes the player to the nearest planet of their race (bigger penalty:
  part of the money and a basic hull). Experience, skills, rank and missions are kept.
  Permanent death is only an optional "hardcore" setting.
- PvP is off by default; the host can turn it on. Each player has a team. Teammates
  cannot target or damage each other. Attacking a player of another team works like
  attacking a ranger in the original (reputation, police), and the loser goes to the
  capsule, not permanent death.
- Money and items are transferred through a trade window with confirmation from both
  sides; price 0 is a gift. Allowed only when both players are on the same planet or
  station, or in the same star system through the ship interaction menu. No remote
  transfers.
- Each player picks race and career; the start follows the original rules for their race.
  Players of the same race start in the same system. Each player runs their own
  tutorial, so the tutorial script needs one instance per player (phase 6, `p6-owner`).

## 2026-11-21: Distribution as a separate program with a launcher

The co-op build ships as its own folder: the fork's `Rangers.exe`, `robot_host.exe` with
`MatrixGame.dll`, and the runtime libraries. It contains no game data: graphics, music,
texts and quests belong to the developers and publisher, so every player needs their own
copy of the game. A launcher finds the installed game (GOG or Steam) or asks for its
folder, checks that the data version matches the build, and starts the game with
`--game-dir`. The player's install is never modified. Chosen over unpacking into the game
folder because it keeps the original and the co-op build apart.

## 2026-11-21: Co-op saves are format 168

Saves of the co-op build carry every human player (checklist `p1-save`), so they are a new
format, `CoopSaveVersion = 168` in `aConst.pas`, and the header says `v168`. Saves of the
original game and of the port (167 and older) still load: the new data is read only when
`LoadedSaveVersion >= 168`. The original game cannot read 168 saves; a single-player game
of the fork can still be written in 167 by lowering `CurrentSaveVersion`, which the save
probe does for its fingerprint. If upstream (pakompom/SpaceRangersHD_FPC) ever raises its
own version, merging it means renumbering one of the two formats.

## 2026-11-21: Other humans' stars are simulated after the orders

In hot-seat the galaxy half of a day (computed in advance, during the film) leaves out
every star with a human, not only the active player's; the player-star half simulates
them after the orders, without a film. Chosen over giving each human a full player-star
pass (200 movement steps, film): it is the smallest change, and for one player the game
is byte-identical. The cost is that only the active player's star gets the finer movement
and the film; when a human becomes active, its star gets them from that turn on.

## 2026-11-21: Hot-seat round order: the last human goes first next day

In hot-seat the humans end their turns in `HumanPlayers` order, starting from the active
one; the day is computed after the last of them, and that human starts the next round.
It has just seen the film of its star, so the screen does not switch at the end of the
film, and every hand-over happens at an End Turn, when nothing is being computed. The
order therefore rotates by one every day. The round needs only a counter of humans who
have ended their turn (`TGalaxy.HotSeatPassed`, saved in the co-op block). A human who
joins after the galaxy half of a day counts as having ended that day's turn, because its
star has already run the day.

## 2026-11-21: Co-op interface texts are compiled into the game

New interface texts live in `source/game/CoopText.pas`, in the format of the game's
language data, with a Russian and an English version, and are merged into the loaded
language data after `Lang.dat` and the mods. The game data stays untouched and every
platform build gets them without packaging extra files. They follow the original's style
and terms.

## 2026-11-22: Extra humans of a new game take AI rangers' places

Until the lobby (phase 3), `--coop-players=N` creates the other humans right after the
first one, before the planets buy AI rangers, and they copy the first one's choices. The
galaxy keeps the original number of rangers, so the race for ratings and the strength of
the Coalition stay as balanced as in single player; with 4 humans there are 3 fewer AI
rangers. Revisit if playtests want a fuller galaxy (then create the humans after stage 13).

## 2026-11-22: Hot-seat: busy humans are skipped, quest days become a time debt

Until the network phases, minigames are not "parked" on another machine: on one computer a
human in hyperspace or a black hole is skipped by the round (it flies on by itself), and the
days of a text quest are not run while another human could act. They become that human's
time debt instead, and it sits out as many rounds afterwards. This is the time-debt rule of
2026-11-21 applied to hot-seat; it keeps the other humans from losing days to someone's
quest. When nobody else can act, days pass as in single player. Revisit with playtests,
and when the network phase parks minigames for real.

## 2026-11-22: Talk screens of the day thread go to the active human; others get the radio

When a wingman leaves its leader, the original opens a talk screen for the player and blocks
the day computation until it is answered. In hot-seat only the active human has the screen,
so a leader who is not active gets the same words as a radio message instead. These talks
offer only answers that change nothing. Revisit in the network phase, where each client has
its own screen and the host could ask the leader's client.

## 2026-11-22: Achievements count for the active human only

Achievements belong to the machine's profile, not to a ranger. Daily events that award one
(`CREDITOR`, `ARCHEOLOGY`) count only when the human concerned is the
active one; galaxy-wide ones (the Dominator series) unlock as before. In the network phase
the host has to send them to the owner's machine.

## 2026-11-22: Team and side are different things; two game modes

A team is who you play with: chosen in the lobby, fixed for the game (the teams of the PvP
decision). A side is coalition or pirates: personal, and it changes in the game as in the
original. Only the side at the end of the war decides how the war ended for a ranger. The
pirate career (robbing) and the pirate clan membership (`PirateClanReal`) are not a side:
a clan member who never changed sides is a coalition ranger, e.g. a spy.

- "Shared war" (default, all humans in one team): defeating the Dominators wins the game
  for everyone. The pirate victory (the coalition holds no system) happens only when every
  human is on the pirate side: while one human ranger fights for the coalition, it is not
  defeated. A human on the pirate side in this team counts as a spy and wins with the team.
- "Teams" (with the lobby and PvP, later): the end of the war gives a score bonus to the
  rangers on the winning side; the score decides the winner of the contest. So a team with
  mixed sides needs no extra rule and no new endings.

No new end-of-game conditions (economic, rating): each would need its own ending texts in
two languages and its own balance, and would break the shared war. Instead the final
screen shows every human's score (the original formula: experience x difficulty / years
^1.3) and nominations such as best trader or most liberated systems.

## 2026-11-22: No hidden scaling of enemies; the AI keeps up with the best human per axis

The original does not scale enemies to the player's strength: the Dominators follow the
difficulty settings and the galaxy's tech level, which grows with the planets' inventions.
Scaling them by the number of players would make the war harder for two traders who do not
fight, so the difficulty stays the host's choice in the lobby (the original 8 settings, with
a recommendation for 3-4 players). Everyone in one galaxy has the same difficulty factor in
the score, so the comparison stays fair.

Where the original reads the player to keep the AI competitive:
- AI rangers' catch-up uses the best human on each axis separately: money from the richest
  human, equipment from the strongest, experience and rank from the best place in the
  rating and the highest rank. A trader pushes the AI's wealth, a fighter its weapons, and
  nobody pays for another's style of play. Pirate, transport and warrior captains' ranks
  follow the highest human rank.
- The coalition counts the strongest human twice when it decides to send a liberation group,
  as it counted the player; the sum of four humans would make it reckless.
- The Dominators' early grace (no attack on the player's home star, keeping away from the
  player during the warm-up) covers every human.
Revisit after playtests with 3-4 players.

## 2026-11-22: Governments never give a quest against another human; star control counts every human

A government's kill-ship quest never targets a human ranger, and a defend-ship quest never
protects one: PvP is the host's choice (off by default), not a government's. Every human
counts in the forces that hold or take a star, as the player did; when the kills are even,
the first human found in the star decides for its side. Ship chatter reaches every human
within the ship's radar range, each with a text chosen for that human.

## 2026-11-23: Hot-seat replays a human's own star film when it gets the turn

Every star with a human now records its own film of the day (phase 2). In hot-seat the
day is computed after the last human of the round, who sees its film at once; every other
human sees the film of its star's day when it gets the turn, before its orders. Two humans
in one star share one film, and only the first of them to get the turn sees it, so nobody
on the same screen watches a day twice. Chosen over showing all films at the end of the
day (the others would watch films of stars that are not theirs) and over no films for the
others (the phase 2 goal). Films are not saved. In the network phase every client plays the
film of its own star, so the replay is a hot-seat matter only.

## 2026-11-23: A human who goes into hyperspace while not active gets one turn in it

A human whose ship enters a jump or a black hole while another human is active gets one turn
in the next round although it cannot give orders: it watches its departure (the film of the
star it left, if that film follows it) and then gets the hole's arcade battle or the
hyperspace screen, as the active human does after its film. Chosen over letting it fly
through like an AI ranger (no arcade battle, its loot and risk lost) and over showing the
arcade to whoever is active (not that player's ship). The arrival scripts of such a human
run when it next gets the turn after the landing, a day later than in single play; running
them earlier would need that human active while it is in hyperspace. In the network phase
each client plays its own arcade, so only the hot-seat turn order is specific.

## 2026-11-23: The humans' stars are computed one after another at End Turn

The player-star half of the day runs every detailed star in turn on the calculation thread,
after the last human of the round ends its turn. Computing a human's star earlier (when it
hands the turn over) or on more threads would hide the wait, but the stars share global game
state (the film pointer, the random state, rangers, news) and the UI changes that state while a
human gives orders. Measured, the wait is small: about 1.5-2 ms per detailed star in the early
game against about 20 ms for the galaxy half and 1.6-3.2 s of film (RESEARCH.md, phase 2 step
E). Worth revisiting only if a late game shows long waits at End Turn (the `[timing]` log lines
say).

## 2026-11-23: Network snapshots are whole saves, published when the host is at rest

The first network step sends the whole state: after a day the host serializes the galaxy as
a save without previews and every client loads it, as the save spectator experiment
measured (about 0.5 MB, tens of milliseconds to make, under 0.4 s to load). Deltas would be
smaller but need their own serialization of every object; they wait until snapshots prove too
slow. The host publishes only when its own UI is at rest in the orders, because a save made
during a dialog, a film or a calculation would capture half-done state. Until orders travel
(`p3-orders`), a client is a spectator that plays on as its own ranger: its end of turn only
reopens its screen, and the next snapshot replaces whatever it did. The client answers every
snapshot with a fingerprint of the world it loaded; galaxy bookkeeping that a load changes by
itself (counters, constellation outlines, addresses, message bubbles) is left out of it, so a
mismatch means a real difference.

## 2026-11-23: Network orders travel as the ship's order fields, applied when the day starts

A client gives its orders in the ordinary screens on its copy of the galaxy and sends the
order fields of its ship (order, target, destination, follow and interceptor targets, weapon
targets, afterburner) when it ends the turn. Both copies were the same when it gave them, so
the fields mean the same on the host; the host only checks that the objects named still
exist and that no script holds the ship. Chosen over a command per click on the star map,
which would repeat the star map's rules on the host for no gain while the snapshot keeps the
copies equal. The host keeps the latest orders of each client and applies them when its own
end of turn starts the day, so a client may change its mind until then. On the host the
clients' humans get no hot-seat turn; the day waits for every client that got this day's
snapshot and can act, and a client that leaves stops the wait. A client that never ends its
turn holds the day; the ready indicator and the turn timer of phase 4 address that.

## 2026-11-23: Client commands are made at once on the client and repeated by the host

What a client's human does in a screen besides its ship's orders (trade first, then equipment,
the hangar, governments, talks) is done on the client's copy as in single player, so the
screens stay unchanged and answer at once, and a command describing it goes to the host
immediately. The host checks the command against its own galaxy, which may have changed
meanwhile, and repeats it for that human with the same game functions, as the active player
for the moment. The command carries what the human agreed to (a trade's unit price): if the
host's value differs, the command is refused rather than made on other terms. The host applies
commands in the order they come, so the first of two buyers of the last units gets them. A
refused command is undone on the client by the next snapshot; until then the client's copy is
ahead of the host. Chosen over sending a human's changed state at the end of the turn, which
would let a client overwrite what the host decided, and over asking the host first and waiting
for its answer, which would make every click wait for the network.

## 2026-11-23: The ship's items travel as a layout, the rest of equipment as commands

Buying, selling, the hangar's services and packing a tranclucator are commands like trade:
the host checks the place, the item and the price and repeats the game's own code for that
human (the shop's purchase and the hangar's services are shared procedures now, so both sides
run the same lines). Moving items between the ship's slots and its hold is different: the ship
screen is a state machine with an item on the cursor, and repeating every click on the host
would mean repeating that machine. Such moves change nothing anyone else sees and create or
destroy nothing, so the client sends the result instead, the order and equipped slot of each
item, and the host takes it only when the human has exactly the same items; anything else
(storage, stacks, micromodules, ...) is refused until it gets commands of its own. A command
that has to rebuild the host's shop grid waits while a dialog is open on the host, because the
shop screen keeps a slot of that grid across its confirmation box.

## 2026-11-23: The layout covers the hold and storage; stacks are matched by kind

The layout grew into everything the ship screen moves without money: equipment, artefacts, the
hold's goods, the storage where the ranger is, the units of stacks and the fuel of tanks and
cisterns. The host takes it when it adds up: every item that is not a stack is the same item,
and each kind of stack, each good and the fuel total as before. Stacks are matched by kind and
not by id, because splitting one on the client makes an id only the client has; the host makes
or reuses a stack of its own for it and notes which id stands for which until that client loads
the next snapshot, so a later command (a sale) still finds it. Chosen over commands per click
(put into storage, take out, split, merge, pour fuel), which would repeat the ship screen's
state machine and would still need the id notes for split stacks. The layout goes after every
change the screen makes, so the host has it before the client's next command. After a refusal
the client holds its layouts until the next snapshot instead of sending ones the host must
refuse.

## 2026-11-24: A tranclucator's hold and the satellites ride on the same layout

The ship screen of one's own tranclucator moves items just as the ranger's own does, and the
satellites panel of an uninhabited planet moves satellites between the hold and the planet's
trajectories, again with nothing created or lost. Both are added to the layout instead of new
commands: the tranclucator's items and goods follow the ranger's, the satellites carry their
planet and trajectory. Items stay on their ship or go through the storage (the game has no other
way between the two), goods add up over both holds and the storage, and a satellite may only go
out to the planet the ranger is on. Selling from the tranclucator's hold puts the goods into the
ranger's hold first, as the game does, so the client sends that layout and then the ordinary
sale; only "sell all", which swaps the goods in and out within one call, names the tranclucator
in the sale. Picking up a find on a planet does create an item in the ranger's possession, so it
is a command of its own that the host checks (explored far enough, room in the hold).

## 2026-11-24: Government choices are commands; the host regenerates the quest offer

The government's own choices (bribe, map, bail, quests, declining planetary battles, prison, the
liberator's rewards, turning quests in) are commands like the shops', made at once on the client.
For a quest the command does not carry the offer itself: the offer is seeded by the planet and
the day, so the host makes it again for that human, applies the negotiation level and takes it
only when type, number, reward and deadline match what the client agreed to. That keeps the
client from taking a quest the host's galaxy would not offer (another ranger took the target
meanwhile). Rewards that come from the game's shared `Random` (a micromodule or another kind of
reward) are the host's choice; the client's copy shows its own until the next snapshot. A
client's snapshot keeps the host's wealth averages instead of counting them again on load, since
the prices the host checks depend on them. The government's script dialogues are left for a
remote dialogue protocol (part 2): their code runs inside the screen and cannot be repeated from
a result.

## 2026-11-24: Script dialogues run on the client and are repeated by the host as a trace

A script dialogue is code that runs inside the screen: every answer may change script
variables, start other scripts, build objects or queue a quest, and what comes next depends on
it. Two ways were weighed: the host runs the dialogue and sends each message to the client (a
remote dialogue), or the client runs it and the host repeats it. The first makes every answer
wait for the network and needs a client screen that shows text it did not make. The second
keeps the client's screens as in single player, as the shop commands do. So the client plays
the dialogue, and every call its screen makes into script code is recorded as a step with the
random state before it and a checksum of what the script gave the screen. The host repeats the
steps as that human with the screens muted and stops at the first step that went otherwise,
which refuses the command; the next snapshot then sets the client right. Requests the steps
queue (text quests, battles) are the client's to play and are dropped on the host. The same
wrappers will serve the station's and the talks' dialogues.

## 2026-11-24: Station services carry the client's random state; the bridge mode waits for mods

Every station service is a command applied at once on the client and repeated by the host with
the same `StationServices` function. Quotes are seeded, so the host refuses a different price.
Two services draw from a shared random state (trade advice and the military base's operation
from `Galaxy.RandomState`, the dominion's pirate raid from the dominion's own): the client sends
the state it had before, and the host sets it before repeating, so both search the same way.
Outcomes that come from the global `Random` (the promotion's equipment, a medal, the ids of a
new station or ship) stay the host's, except the promotion's equipment type: a client's layout
command is checked against the host's items by kind, so a hold that differs in kind would be
refused until the next snapshot. That type is sent with the promotion and the host makes the
same kind. The bridge mode is the station screen for mod capital-ship hulls (`CustomBridges`,
`EnterRuinsMode` with a proxy station outside the star); the base game has no such hull, so it
is left until mods are supported. Flying with a military base needs no command: the player stays
docked and the base's flight is the host's turn.

## 2026-11-24: Achievements stay each machine's own; the test dominion is kept alive

A client's profile unlocks the achievements of what its human does, and the host suspends its
own while it repeats a client's command (`LocalAchievementsSuspended`). So the list of
achievements a human was awarded, which is in the human's save, differs between the copies by
design. It is left out of the state fingerprint instead of being sent to the host. The test aid
`--coop-test-dominion` keeps the dominion in the Coalition's start star where it is and whole
every day: otherwise the star's ships destroy it or it flies off before a test ranger docks.
That changes the game only in test runs started with the flag.

## 2026-11-24: Talks are traced as the talk screen's own steps

A talk's choices are methods of the screen, not script code, so the script dialogue's trace
alone would miss them. Each choice is recorded by its row and the place of its method in a
fixed table, with the value turned into ids both copies know, and the host calls the same
method on its own hidden talk screen. That keeps every one of the 85 choices without a command
of its own. The talk and the trade it opens make one trace, sent when the talk ends, so the
trade with the partner ship is checked against the host's copy of that ship's hold, as the
client saw it.

## 2026-11-25: Use the game's main menu for the first LAN lobby

The room opens from the main menu and uses the game's own controls and TCP session. The
host sets the room size, then uses the original new-game screen for campaign difficulty and
their ranger. Each guest chooses a numbered place, name, race and career before joining.
The host generates the galaxy with those choices. The launcher in the distribution plan
still locates and checks the original installation. This keeps one network connection
per guest from the lobby through play and reuses the existing scripted network tests.

## 2026-11-30: Chat moves to phase 4, MinigameResult to phase 5

Phase 3 listed six messages. Command, Ready, StateSnapshot and Film work, so the item is
closed. Chat does not depend on anything else in phase 4 and sits with the turn timer and
the waiting UI. MinigameResult waits for phase 5: until a ship can be parked and a quest
runs in `StandaloneQuestMode`, nothing would send or receive it, and its format would be a
guess. The phase 5 items for quests, battles and the arcade carry it.

## 2026-11-30: Chat goes through the host, TAB opens it

Every line goes to the host, which sends it to all clients, the sender included. That
gives one order of lines on every copy and needs no peer-to-peer links. The host also puts
the name in front, so a client cannot speak as someone else. TAB opens the window: it is
the one key the galaxy's screens do not use, and a modal window over the screen or over the
waiting dialog needs no change to those screens. ENTER, the usual chat key in games, already
confirms dialogs and answers in this game.

## 2026-11-30: A long flight is each computer's own decision

Each copy asks the original's `ShouldContinuePlayerTravel` about its own human and ends that
turn by itself; the host's day barrier stays as it was. So nothing new travels over the
network but the one star flag the save leaves out, and an interruption (arrival, battle, a
break during the film) stops only that human's flight: the others fly on, and the host waits
for the one that stopped. The host checks only at the end of its film, not midway as the
original does, so its wait for the clients never freezes a film; the cost is that two flying
rangers' days follow each other instead of overlapping.

## 2026-11-30: Direction: continuous time, with events stopping the clock (not built yet)

The user wants days to pass by themselves for everyone, as in HoI4 or EU4, with events
stopping the clock. The plan's Part 9 ("На майбутнє") holds the stages and the open
questions. The host stays authoritative, and lockstep stays out. Players get standing
orders and are ready by default, so the host computes day N+1 during film N. A battle steered
by hand pauses every turn, for example when the ship took damage. With the game's automatic
pursuit and attack the days go on, and the original stops them below 25 % hull
(`FollowTarget` in `ShouldContinuePlayerTravel`). The biggest risk is applying a day on the
client without the load screen (`p7-delta`). Until that experiment there is no estimate.
Near-term work keeps this open: the turn timer and the waiting UI are built as the host's clock.

## 2026-11-30: The turn timer presses End Turn; orders can be taken back until the day starts

The timer is the host's clock. It starts with the first human ready for the day, so nobody is
hurried while everyone is still trading, and it limits how long one player holds the others.
When it runs out, the game presses End Turn for whoever is at their orders, the same button a
player would press, so every screen keeps its own end-of-turn rules. A client away from its
orders (a shop, a dialogue) cannot be ended cleanly. After 10 more seconds the day goes on
without it, and its ship keeps its standing orders, as the continuous-time direction
wants. The host is never left out: it computes the day. A client may take back orders it sent
until the host's barrier passes and while the time is not up. That covers "I pressed End Turn
too early" without a non-modal wait, which needs continuous time's step 3. Chosen over
counting the timer from the start of the day, which would hurry players who are not holding
anyone, and over a host that only warns, which would let one player hold the others forever.


## 2026-12-01: A parked ranger is one the day does not wait for

Parking (`p5-parked`) is a flag on the client's connection, not ship state: the ship is landed
during a quest or a planetary battle and out of the star in a black hole, so it is safe without
extra invulnerability. The host only stops waiting for its orders and tells the others, who see
it in the turn banner. The flag is not in the save; it lives as long as the minigame screen.

## 2026-12-01: Network quests: no galaxy days, a result command, a debt counted from the start day

In a network game a text quest runs no days of the galaxy on any copy (`p5-quest`). A client's
quest ends with a command (`ckMinigameResult`) that carries what the quest changed for the
galaxy: the money got, the galaxy-wide script variables, the government quest's outcome and the
items, and the day the quest began with the days it took. The host repeats the outcome with the
same routines the quest screen uses, so they cannot drift apart. The client drops the snapshots
made before the host took the result and waits on its screen for the next one.

The time debt is `start day + quest days - the host's day now`: the galaxy days that went by
while the ranger was parked are paid already. The ranger gives orders again on the day the
quest ended, as in single player (the hot-seat rule gave the turn one day later). While in debt
a client's End Turn is pressed for it and the host leaves its orders out.

The host's own quest holds the day: the clients give their orders and wait, seeing the host busy
in the turn status, and the host sits out its debt afterwards while each of those days waits
for the clients. Computing days on the host behind its open quest screen was left out: the day
runs on the host's UI thread through its screens and films. Revisit if playtests find the wait
too long.

A script's own quest (one a dialogue queued) sends its money and days, but its script's sequel
(`GQuestStatus`, the script's turn code) is not carried yet, nor a death in a quest.

## 2026-12-01: Planetary battles: a result command, the host's sums, the old day's dialogue taken

A government's planetary battle on a client (`p5-robots`) parks the ranger and ends with the same
command as a text quest (`ckMinigameResult`, minigame `mgPlanetBattle`): the map, the support
chosen, how it ended and the battle's statistics. The host repeats it with the government screen's
own routine (`FinishGovernmentPlanetBattle`), so the money, the relation, the reward and the
battle history are made the same way on both copies. The money and the reward are the host's: its
galaxy may be days ahead (it plays on while the ranger fights), and the reward comes from the
global random. The client's sum is only logged next to the host's.

The battle passes no day, and the client goes back to the government screen on its own older
day. The host takes that screen's commands of the battle's day until the client has loaded a
snapshot again (before, only until the host had sent one: the next dialogue step came a moment
too late and was refused). Script battles and the Terron battle are not carried yet: a script's
sequel is not carried for its quests either, and the Terron battle on a client never starts (the
film's end on a client starts no day-end screen).

## 2026-12-01: The arcade's loot is the client's; the host's own arcade holds the day

A client's ranger that enters a black hole plays the arcade on its own computer (`p5-arcade`),
parked. What it brings out (the hull, the items picked up, made with the arcade's own random,
the items and goods thrown out) goes to the host in `ckMinigameResult`, and the host recreates
the new items from their saved form, as `TEquipment.Clone` does. So the loot is decided by the
client, as the player saw it; the host does not roll it again. The way out (the hole's other
star, the days of the passage) stays the host's.

The host's own arcade holds the day like its text quest: the clients give orders and wait. In
single play the days of the passage are computed after the arcade, so nothing is lost. Computing
days for the others meanwhile is left to a separate built-in server (plan, part 9), where the host
is one more player.

## 2026-12-01: Minigame conflicts: the waiting is held, the minigame's own days count

The rules of 2026-11-21 are built for a client's minigame (`p5-conflicts`). Nothing on the host
knew a client was in its quest: the original spares only the local player with its quest screen
open (a text quest's own deadline, its docked days, its presence in the star). So while a client
played, its government quests burnt on their days, its docked days grew, and after two of them it
no longer counted for its star.

- Deadlines: each day the host starts without a parked ranger (not in hyperspace: the passage of
  a black hole takes its days in single play too) moves on by one day the deadlines that would
  fail (a letter, a kill, a text quest not done yet). A text quest's result gives back as many of
  those days as the quest's own steps took. So the deadlines lose what they would lose in single
  play: the quest's own days, never the galaxy's days spent waiting for the player. A battle
  takes no days, so all its days are held. The defence quests are not held: they end well on
  their day, and holding them would only keep the ranger at them longer. When the ranger is back
  and has such quests, it gets news of the days held. Chosen over freezing the deadlines for the
  whole minigame, which would make a long text quest cheaper than in single play.
- A parked ranger is treated like the original's player in its text quest: its docked days stand
  still and it counts for its star's control.
- A captured planet: the result's routines already work on any owner (the relation is kept for
  when the planet is freed), so the result always applies. But the original kills a player whose
  planet's star the Klissans hold when its planet or government screen opens. A network client
  now says the Dominators came and takes off instead, as the hangar's button does: the ranger
  goes up to orbit, as the plan's rule says. This also covers a client that simply stayed
  landed: its death would happen on its own copy only, which the host never learns about. The
  host's own ranger still dies as in the original until death is reworked (rescue capsule).

## 2026-12-01: One planet's quest or battle: the quest goes to its holder, the battle to the first claim

The rule of 2026-11-21 (one quest or battle, one player at a time, first come first served) is
built (`p5-lock`) as two different locks, since the two are different resources.

- A planet's text quest is the planet's (`TextQuestId`): the ranger who finishes it clears it, so
  a second holder could never finish its own. So it is held from the offer on, not only while it
  is played: a government never offers a planet's text quest that another human holds, and offers
  the next planet's instead. The offer is made the same way on the host when it checks a client's
  accepted quest, so of two rangers who took the same quest on the same day the second is refused
  there and the next snapshot undoes it. Hot-seat gets the same rule.
- A planetary battle is the government's battle for its planet: while one human fights it,
  another one landed there is offered no battle (its government goes on to the quests), and a
  battle that starts anyway (both were offered it before either began) asks the host first: the
  host grants it to the first claim and the second gets the government's "our forces are already
  fighting alongside <ranger>". After the battle the planet's next battle is open to anyone, as
  each ranger's own pause between battles still applies.

A host fighting its own battle is in the battle engine and answers nothing, so a client does not
wait for it then: the turn status already names every parked ranger's minigame and planet. Two
clients that start a battle on one planet while the host fights elsewhere could both get it; left
as it is until the battles run in their own process (`rh-port`), when the host can answer.

## 2026-12-01: robot_host forwards the callbacks; the game keeps its sound, fonts and loading screen

The plan had `RobotHost` as a 32-bit build of the port's units that would play sound and draw
text itself. Instead robot_host stays a small C program and forwards the DLL's 16 callbacks to
the game over loopback TCP; the game answers with the same code the original ran in process
(`Robot.pas`). Reasons: the callbacks already exist in the 64-bit game, the loading screen and
music are the game's own anyway, the host needs no game data or 32-bit port build, and TCP
(unlike a named pipe) also crosses into Wine for a later Linux/macOS answer (`rh-nonwin`). The
cost is one round trip per rendered text and per loading frame.

## 2026-12-01: A failed battle process means the battle did not take place, and it can be fought again

When `MatrixGame.dll` failed inside the original, the game asked "an error happened, game data may
be damaged; continue (the battle counts as won)?", and Cancel ended the game. With the battle in
`robot_host.exe` a failure (the host crashes, cannot start, or the connection breaks) cannot damage
the game's data, and ending the game would also end a network session. So (checklist `rh-crash`):

- `FRun` raises nothing for it and returns `RobotBattleFailed` (-1): no statistics, nothing
  recorded. The game says the battle was interrupted, that its data is intact, and offers the
  battle again (Coop.BattleHostFailed*, Russian and English).
- Government and Terron battles: again, or the battle does not count. The government greets the
  ranger as if no battle had been offered; at the Terron the ranger takes off as after a cancelled
  battle, the Terron stays and can be docked with again. Not a win as in the original: killing the
  battle's process must not be a way to win, and a free retry is nothing new (the engine already
  lets a player restart the map from its menu before any result).
- A script's battle (`StartRobots`): again, or it counts as lost. The script waits for a result,
  so "not counted" would leave its quest hanging.
- The main menu's battles: back to their list.
- A network client sends the host a result that changes nothing (mode -1). The host played days
  while the ranger was parked, and takes the screen's following steps of the battle's day only
  after a result, as after any minigame.

## 2026-12-02: A client's Terron battle is fought on the client; the host orders the takeoff

The Terron battle starts at the end of the film in which the ranger docks, and only the copy
that shows that ranger's film can start it. For a client's ranger the host computes the docking
but never starts the battle, so the client does (checklist `p5-robots`): its star map sees the
snapshot's ranger docked with the Terron and opens into the battle, parked, as the government's
battle is. The result goes to the host like a government battle's (`pbTerron`), and the host
repeats it with the star map's own routine, so the record, the Terron's destruction after a win
and the closed landing otherwise are made the same way on every copy. The takeoff the original
orders after the battle is ordered by the host too; the client then ends its turn by itself, as
the original computes that day at once. If another human has beaten the Terron meanwhile, the
late result records nothing and the ranger just takes off.

A client takes its network messages during any planetary battle, keeping only the newest
snapshot, so a long battle costs no memory. The host does not: its galaxy is in the memory
snapshot during its own battle, and its clients wait for it, as for its text quests. Revisit if
playtests find the host's battles hold the others too long.

## 2026-12-02: Scripts belong to the human they started for; a client's script battle is fought on the client

A script now has an owner (`p6-owner`): the human it was started for, the active player when it
starts (a government's quest given, a star entered). The scripts a new galaxy starts (the start
script, the story scripts) belong to nobody, as before: they are the whole galaxy's until each
of them is reviewed (`p6-review`) or gets one instance per human (the tutorial).

- The owner's script runs as its owner: its turn code and its ships' state code see the owner as
  the player (`Player()`, its messages), on the host's turn thread too, while the host's screens
  keep showing the host. A thread variable rather than switching the active player, because the
  galaxy half of a day runs on the turn thread while the screens read the active player.
- Its dialogues are its owner's only: another human gets no dialogue from it. So a quest given to
  one ranger is not offered to another at the same planet in a state that ranger never reached.
- What it asks the screens for (a text quest, a battle, a video, a take-off) is shown on the copy
  where its owner is the active player: in hot-seat at that human's turn, in a network game on
  the owner's computer. A planetary battle is carried there: the host keeps the request, the
  snapshot carries it to the client, the client fights it parked and sends how it ended, and the
  host resumes the script with it as the client's ranger, so the script's sequel (its variables,
  the next request, the quest's end) is computed once, on the host. A take-off the sequel asks for
  is ordered for the client's ranger by the host; an end of turn is left to the client.
- Text quests, arcade battles and videos that a client's script asks for in the host's day are not
  carried yet. They wait on the host, unshown; before, the host played them itself for its own
  ranger, which was wrong in a different way.

Chosen over making scripts shared by everyone (the original's one player per script would then
have been whichever human was active), which gave the host's ranger a client's quest battle.

## 2026-12-03: A script's request belongs to the human it was made for; the host keeps a client's

Every request a script makes (a text quest, an arcade or planetary battle, a video) notes the human
it is for: the one the script runs as when it asks (its owner in the host's day, the client whose
dialogue the host repeats, the active player for a script of the whole galaxy). Only that human's
copy (or turn, in hot-seat) shows it. The host keeps every request of a client's in its own queues,
the ones a client's dialogue made too, and the snapshot carries the text quests and planetary
battles to the client. The client plays them, drops its request and sends how they ended; the host
resumes the script as the client's ranger, so a script's sequel is computed once, on the host.

- A script's text quest: the client sends GQuestStatus and the quest's ext_ variables (the script's
  own first) with the quest's result; a left quest (status 0) waits for the client again.
- A client's dialogue no longer drops what it asks for on the host: that request is how the host
  knows the client's result is due.

Chosen over going by the script's owner alone (p6-owner): the scripts of the whole galaxy have none,
and on the host their requests from a client's dialogue would have looked like the host's own.

- A script's arcade (later the same day): the snapshot carries its ships as recipes, the client makes
  them again when the arcade opens and sends the arcade's usual result with GABStatus. Chosen over
  making the ships again on the client from the script's calls, which ran on the host only.
- A client's ranger that goes into a black hole has its own scripts run on the host at once, as the
  star map runs them at the end of a hole's film in single play: a script's arcade there takes the
  hole's place, as in single play, instead of following it a day late.


## 2026-12-03: No planetary battles on Linux and macOS for now: they count as won

Windows is the priority; Linux and macOS are not. Where robot_host cannot run
(`RobotHostAvailable` false: not Windows, no `robot_host.exe` or `MatrixGame.dll`), `FRun` already
returns 3 at once with zeroed statistics, so the battle counts as won. Kept as it is (checklist
`rh-nonwin`).

- Running robot_host under Wine stays possible later: the link to the game is loopback TCP.
- The longer-term idea is a rewrite of the battle engine (MatrixGame source is GPL-2.0):
  cross-platform, longer view distance, a map editor, network battles. Not planned yet; it would
  replace robot_host and this fallback.
- Brightness and contrast of battles do nothing while the host keeps a window (gamma ramp works in
  exclusive fullscreen only, RESEARCH.md); accepted as minor.

## 2026-12-07: Rescue capsule details; kinder text quests

Refines the capsule of 2026-11-21 after a talk with the user.

- The capsule exists only in co-op (more than one human). Single play keeps the original
  death and game end. A "hardcore" setting is left for later.
- What a destroyed ship keeps and loses (changed the same day, see below):
  - Stays on the wreck: all installed equipment (hull, engine, fuel tanks, weapons, the rest)
    and the artefacts.
  - Floats away into space as loot: all cargo and every item in the hold that is not
    installed. Station storage is untouched.
  - The random loot of an AI ship's death is not dropped for a human.
- The capsule waits where the ship died, cannot be hit or targeted, cannot move, and sits out
  its days like a time debt (the round does not wait for it). Deadlines keep running.
- The rescue service comes after N days (default 10): it tows the wreck to the nearest planet
  of its race (any coalition planet if none) and takes a share of the ranger's money
  (default 15%).
  A styled star-map panel shows the days left and a "Call now" button with its price;
  it is not a message box.
- A teammate can pick the capsule up instead (step 3 of the work).
- Text quests, as the original allows them:

  | Result | Ordinary quest (government, planet) | Script quest |
  |---|---|---|
  | Failure | "Try again?"; refusing means the usual failure | No retry |
  | Death | "Try again?" | "Try again?" |

  Refusing the retry after a death means "taken to the medical centre": a money penalty like
  the rescue service's, the ship intact, no capsule. Only the last attempt's days count
  toward the time debt. A host setting limits the host's own retries: unlimited, 3 or 0.
- A defeat in an arcade leaves a capsule at the hole's exit star; a script's arcade reports
  the defeat to the script (GABStatus).
- The host on a planet the Klissans take is put into orbit, as clients already are.

Why: losing a run to one bad fight is too harsh with friends waiting, while losing cargo,
gear, money and days keeps death costly. Retrying a text quest only where the original
offers a reload keeps unique story quests unique.

## 2026-12-07: The wreck is towed back damaged instead of rebuilt cheap

The user asked to keep the old ship: losing an expensive late-game hull, engine and weapons to
one fight was too harsh. Now the installed equipment stays, its condition set to 10-30%
(never raised), and the rescue service leaves the hull a tenth of its points. Only cargo and
items not installed float away. The fee went down from 25% to 15%, as repairs now add to it
(a repair from 20% costs about 16% of an item's price, `TEquipment` repair cost). Equipment
breaks only when its condition drops below 0 through wear, so a 10% engine does not fail at
once.

## 2026-12-07: A ranger in its capsule gets its turns; "Call now" costs twice the fee

The capsule was first meant to be "always ready", sitting out its days like a quest's time debt.
Then its ranger never sees the star map in hot-seat (the round skips a busy human) and a client
ends its turns by itself, so there is no moment to press "Call now". Now the capsule's ranger
gets its turns as usual. It cannot fly: any order is dropped at the start of the day. The star
map shows the capsule panel: days until the rescue service comes, its fee, and "Call the rescuers
now" for twice the fee (30% of the money by default). A call is a client command (ckCapsuleCall);
the rescue comes at the end of that day. The days are counted from `CapsuleDay`, not as a time
debt. In space the capsule is a rotating grey pod (the game's largest item container sprite,
`Item.c3_0`) with the star map's "centre on ship" rings pulsing over it; the ship itself stays
there unseen. Its ranger's turn starts with the camera on it. A faded wreck was tried first:
the user could not see it in play.

## 2026-12-07: Capsule settings wait for the lobby

The rescue days, the fee and the "call now" factor stay constants (`aPlayer.pas`,
`CoopCapsule*`) until the lobby becomes its own window, where every player sees the difficulty
and the settings the host picks (like single play's new game screen). They are set there then.

## 2026-12-07: A lost arcade, a captured planet and story endings in co-op

- A lost arcade (a black hole's or a script's) ends the passage with 1 hull point; the ranger
  goes into its capsule at the end of the first day it is out in a star (the hole's exit star).
  A script's arcade gets GABStatus 3 ("lost"); the original scripts treat any value above 1 as
  over, so they go on as after the arcade.
- The host and hot-seat rangers on a planet the Klissans take go up to orbit like a network
  client.
- The story's endings that scripts choose (PC_final, PC_part7, MS_Terron's conversion) are not
  deaths and still end the game for everyone. What they should do in co-op is an open question.
- Text quest retries follow the table of 2026-12-07 with no limit yet; the host's limit
  (unlimited / 3 / 0) comes with the lobby window.

## 2026-12-07: A teammate picks the capsule up (step 3, chosen by the user)

- A teammate clicks the capsule's pod on the star map, as it would click a container: its ship
  flies there, and at the end of a day it is close to the capsule it takes it on board.
- It brings the capsule to a planet or station where it lands or docks; the rescued ranger lands
  there with its wreck, the hull patched as by the rescue service (10%).
- The rescued ranger pays 5% of its money (a third of the rescue service's 15%), and the teammate
  gets that money.

Done on 2026-12-08, with these details:

- No new order kind: a click on the pod is a click on the ship under it, so the ordinary "follow"
  order (`soFollowShip`) is the intent, and the network orders already carry it. A click that
  chose to fight the capsule is turned into a near follow.
- "Close" is 150 map units at the end of a day (`CoopCapsulePickupRange`). The rescue service's
  days keep running while the capsule is carried, so a teammate that never lands cannot strand
  it; it may still come first.
- A carrier that is destroyed itself drops the capsule where it is. A capsule waits in its old
  star while its carrier is in hyperspace and joins it when it comes out.
- The capsule panel shows the carrier whose capsule it has and the reward, and the carried
  ranger who carries it (its "call now" stays).

## 2026-12-08: The pirate story line stays one per galaxy (for now)

Anyone can turn pirate (the side change at a pirate base is ordinary game play). The pirate
career of the story scripts PC_part0..7, with its ranks up to baron and the rulers' tasks
PC_pla01..21 that PC_part6 gives, runs once per galaxy, as in the original: it goes to the first
human who accepts the pirates' offer (PC_part0), and the others should see in their quest panel
that it is taken by that human. A career for each pirate up to PC_part6 with one PC_part7 for the
galaxy was considered: its unique characters (the Ataman, Шу's centre, baron Чушкаш) and the
rulers' tasks would have to be checked step by step, a week or two more. The user may come back
to it later. The rest of the script review (RESEARCH.md, "The story scripts") is in the chat of
2026-12-08: personal per human MS_Begin, MS_SB1, MS_SB2, MS_PB; shared MS_Blazer, MS_Keller,
MS_Terron; one per galaxy to the first taker PC_fem_rangers, PC_destroyer. Open: endings a
single human chooses (conversion by the Terron, the Coalition destroyed, retiring in PC_final)
and one PC_final scene for each human.

## 2026-12-08: Endings one human chooses; a victory scene for each

- Retiring in PC_final takes only that human out of the game; the others play on.
- The conversion by the Terron (MS_Terron) and the Coalition destroyed by the pirate line
  (PC_part7) change the world for everyone, so they still end the game for all humans.
- The victory over the last boss is shared, but every human gets their own PC_final scene and
  makes their own choice there.

How it works (step 4, `CoopEndings.pas`), with 2+ humans:

- PC_final is a per-human script (`CoopPerHumanScript`), like MS_Begin: every human has their own
  victory dialogue at a ranger centre or the pirate base and their own choice.
- A script's `EndGame` is that human's own ending (`TPlayer.CoopEnded`, `CoopEndReason`): every
  scene of PC_final, PC_part6's honourable retirement (8). The human sees the game end screen; its
  Continue goes on with the others (hot-seat: the next human's turn; a network host: the host's
  screen, where End Turn is pressed by itself each day while a client is connected). A network
  client leaves the session there. The ended human counts as busy for good
  (`TGalaxy.IsHumanBusy`): never gets the turn, nobody waits for its orders, it is offered no
  dialogues; its team lines go back to the galaxy for the next taker.
- The world's endings end the game for every human (`TGalaxy.CoopGameOver`): PC_part7's EndGame
  (the Coalition destroyed) and the Terron's conversion (`exit_end`). Also when the last human who
  played ends their game. The host sends its galaxy to the clients at once; each copy shows the same
  game end screen, and Continue leaves the session, as the original goes to the credits or scores.
- No vote yet for the world's endings: the human who chooses one ends the game for all.
- Saved at the end of the co-op block; protocol 32. A client tells the host by the command
  `ckGameEnd`.
- Tests: `ending-hotseat.txt`, `net-ending-*.txt` (a client retires), `net-hostending-*.txt` (the
  host retires, the client plays on), `net-gameover-*.txt` (a world's ending reaches the client).

## 2026-12-08: Story lines belong to the team (as in Baldur's Gate 3)

Replaces "The pirate story line stays one per galaxy" of the same day. The user weighed two
models: Dying Light (everyone gathers, one shared dialogue, votes) and Baldur's Gate 3 (each
plays on their own, a shared journal, a teammate can take a quest over). The second fits Space
Rangers: rangers are usually in different stars days apart, and a shared dialogue would stop
the shared day for everyone.

- A story line that runs once per galaxy (PC_part0..7 with PC_pla01..21, PC_fem_rangers,
  PC_destroyer) belongs to the team that took it, not to one human. At any moment one human of
  the team leads it (the script's owner, `Player()`); a teammate who talks to the line's
  character takes the lead over (the owner changes). Quests whose item is in the former
  leader's hold (a disk, cargo) must be checked one by one: carry the item over or refuse the
  takeover.
- The journal is shared within the team: everyone sees the team's lines and their steps.
- Ranks and rewards of a team line: open (for instance a pirate rank to every pirate of the
  team, the money to whoever did the step).
- Teammates may follow a dialogue read-only ("eavesdrop") or ignore it; later.
- Only the dialogues that change the world for everyone (the endings: the Coalition destroyed,
  the Terron's conversion) take a vote of all humans, as in Dying Light; later.
- Teams come from the PvP decision (2026-11-21); with PvP off all humans are one team.
- Still per human: MS_Begin, MS_SB1, MS_SB2, MS_PB. Shared world: MS_Blazer, MS_Keller,
  MS_Terron. Endings: as decided above.
- Estimate without eavesdropping and votes: 3-5 weeks.

## 2026-12-08: Each human has their own start scripts (step 1 of the team lines)

The order agreed with the user: 1) per-human start scripts, 2) a shared team journal, 3) the
lead taken over by a teammate, 4) endings and a PC_final scene for each human.

- With 2+ humans the start code runs again for each further human, starting only MS_Begin,
  MS_SB1, MS_SB2 and MS_PB (owned by that human). The bosses' scripts stay one per galaxy.
- A station bound by several humans' start scripts keeps a binding per human; each sees their
  own dialogue there.
- The global variables of these scripts (`MS_Begin_*` and so on) are per human, saved in the
  co-op block (protocol 31). With one human nothing changes.
- Test: `tools/coop/autotest/start-per-human.txt`.

## 2026-12-08: The team's journal is a new tab with the whole talks (step 2, chosen by the user)

The original has no journal of the story lines: the journal (F1) holds the player's own notes
and the news, no script writes to it, and a line's course is seen only in its dialogues.

- With 2+ humans the journal gets a third tab "Команда" / "Team" beside the notes and the news.
  It lists the team's lines (the pirate career PC_part*, the rulers' tasks PC_pla*, the women's
  corps PC_fem_rangers, PC_destroyer, and the talks with the bosses MS_Blazer, MS_Keller,
  MS_Terron), the newest first, each with who leads it now.
- Under a line, one record per talk (the line, the human talking and the day): every text the
  character said and each answer the human chose, with the day, the human and the place.
- The per-human start scripts (MS_Begin, MS_SB1, MS_SB2, MS_PB) and PC_final stay out.
- The records belong to the galaxy (host-authoritative, saved in the co-op block); the host
  writes them while it repeats a client's dialogue, the snapshots carry them to the clients.

## 2026-12-08: A teammate takes a line's lead over by talking; never without its quest item (step 3)

The user's rule for "carry the item over or refuse the takeover": a human without the line's quest
item does not get the line. Its quest goes on only with the item, so the human who has it keeps
the lead.

- A team line's script (`CoopTeamLineScript`: PC_* but PC_final; the bosses' MS_* belong to
  nobody and are open to all anyway) that another human of the team leads offers the active human
  its dialogues as to its leader. The moment one of its dialogues shows, the script is the active
  human's (`CoopOwner`): its turn code, requests, rewards and `Player()` from then on.
- Not while one of the script's quest items (`LinkItemToScript`) is in another human's ship or
  storage: then the script has no dialogue for the active human, its dialogue code does not even
  run, and the character talks as without the line. An item lying in space or on a planet does
  not block: whoever picks it up can take the line (the scripts check `ItemIn(item, Player())`).
- Cargo a script counts (PC_pla12's food and technics) is not an item: any teammate can bring it.
- The lead passes per script, not per line: a teammate who finishes one ruler's task (PC_pla*)
  does not take the pirate career (PC_part6) with it.
- Ranks and rewards of a team line: still open.

## 2026-12-08: No leader to tell, no hint; a line only for a human who meets its condition

The user's answers to the open points of step 3:

- The former leader is not told anything special: the team has no leader, only the human the
  line's script runs for now. It learns of the takeover as every other human does (the team's
  journal, the news the scripts send).
- A human refused for the quest item gets no hint who has it: the players work it out themselves.
- A human gets a line, or takes it over, only if it meets the condition the line's own script
  sets for its step (`CoopTeamLineOpenTo`). The pirate career's step PC_partN (N >= 1): in the
  pirate clan, with at least the rank the step starts at (N - 1). The rulers' tasks PC_pla*
  (PC_part6 gives them at rank 5): a pirate of rank 5 or more; their scripts check nothing of
  the kind themselves, so before this a ranger outside the clan could take one over. No
  condition for PC_fem_rangers (its trust is computed from whoever leads it), PC_destroyer, the
  bosses' MS_*.
- The team lines a new galaxy starts unowned (PC_part1..7, PC_fem_rangers, PC_destroyer) go to
  the first human they show a dialogue to and who meets the condition. Before this they stayed
  the galaxy's, so their turn code ran for whichever human was active (the host's on a network):
  a client's pirate career would have counted the host's rank points. The bosses' MS_* stay the
  galaxy's. With one human nothing changes.
- A leader's own line is not checked: one that leaves the clan keeps it, as in the original.

## 2026-12-08: Every human may join the pirates and get the gift hull

The user's wish: every human can join the clan through the pirates' offer and get its hull.

- The offer (PC_part0: a pirate base offers a ranger of a pirate career outside the clan to join,
  with a hull into the base's storage as a gift) is each human's own script, like MS_Begin
  (`CoopPerHumanScript`). It ends for a human once that human is in the clan; the others' go on.
- A new galaxy starts it for every human: the global scripts of context 0 run again for each
  further human, where they start only the per-human ones. As in the original it starts again at
  a take-off and the like for a human who has left the clan.
- It is no team line any more: not in the team's journal, nobody takes it over. The career that
  follows (PC_part1..7) stays the team's.
- Tests: `pirate-offer.txt` (hot-seat, both join), `net-pirateoffer-*.txt` (the client joins).

## 2026-12-08: A team line's pirate rank is the team's; money, items and relations the doer's

The user's answers to "Ranks and rewards of a team line" (checklist `p6-teamranks`):

- The pirate rank a step of the pirate career gives (`RaisePirateRank`) goes to every human of the
  team in the pirate clan: all are raised to the team's rank, the highest pirate rank of its
  humans. So a teammate meets the condition of the next step (`CoopTeamLineOpenTo`) and can take
  the line over.
- A human who joins the clan later (`ShipJoinsClan`: the pirates' offer PC_part0) gets the team's
  rank at once.
- Money a step pays (PC_part2, PC_part4/5, PC_pla16), items into the hold (`AddItemToShip`:
  PC_part1/2/4, PC_pla07/11/13/16) and relations (`RelationToRanger`) stay with the human who did
  the step, as in the original: an item is one thing, a relation belongs to whoever talked.
- The rulers' tasks already count for the line, not the human: PC_pla* write their result into
  PC_part6's shared `array_quest_statuses`.

How (`CoopTeamJournal.CoopShareTeamPirateRank`): only the career's scripts raise a human's rank
(and the autotest cheat), so the team's rank needs no saved field; a human who left the clan keeps
its rank and is not raised; an ended human is left out. The achievement BARON (rank 7) is checked
only for the human the script raised: rank 7 is PC_part7's, which ends the game for all anyway.
Tests: `team-rank.txt` (hot-seat), `net-pirateoffer-*.txt` (a client joins late and gets the
host's rank).

## 2026-12-09: A government's quest is the taker's, not the team's

Checklist `p6-gov`. Unlike a story line (2026-12-08), a government's quest stays with the human who
took it: its deadline, the news of it, its reward money and items, the relations it changes and
its place in the quest history. A teammate cannot take it over or turn it in; it may help (guard
the same star, kill the same ship: a kill counts whoever makes it, as in the original). Each
human negotiates its own offers at a government. What was left of "the player" in the day's code
(the news of a guard quest held to its day) now goes to the quest's human (RESEARCH.md,
"Government quests per human"). Achievements for quests stay with `p6-ratings`.

## 2026-12-09: An achievement is the doer's, wherever it is computed

Checklist `p6-ratings`, step 1. Replaces "Achievements count for the active human only"
(2026-11-22): that left out every deed of a human who was not the active player, and in the day
(computed with the host's human, or in hot-seat the round's last human, active) it could credit
the wrong human. Now each award names its human (`TryUnlockAchievementFor` and the like,
`TAchievementStats.Owner`):

- Single play and hot-seat: every human's deed counts on this machine's profile; hot-seat players
  share one profile anyway. Each human keeps its own list of the game's achievements.
- Network: the host's human counts on the host. A client's human's deed in the host's game (its day,
  a cheat, a script running for it) is sent to that client (`cmAchievement`) and counted on its
  profile; the host notes it in the human's list so a check that repeats (speed, rating) sends it
  once. A client counts only its own human; what it does itself it counts at once, and the host,
  repeating its command, counts nothing (`LocalAchievementsSuspended`, 2026-11-24).
- The shared war is the team's: the Dominator series (TERRONBATTLE ... BLAZERPIECE), the
  Coalition's defeat (PIRATEWIN), PIECECREATOR, all stars pirate (PIRATESYSTEMS) and the science
  bases' programs (SCIENCE) count for every human. A kill, a quest, a landing, a defended star,
  money, rank, equipment count for the human who has them; a star defended counts for every human
  whose party held it on its side.
- BARON is now checked for every human the team's pirate rank raises (2026-12-08 checked only the
  one the script raised).
- Landing on a planet for the first time (EXPLORER) is per human: the planet's saved flag became a
  mask of humans; the old saves' value is the first human's bit.

Revisit if a team should earn a story line's achievement together, or a client that misses a
message (it was not connected) should get it from the save's list on its next join.

## 2026-12-09: The team's results on the game end screen

Checklist `p6-ratings`, step 3. The user's answers to "Final screen of the co-op": all eight
nominations, shown on the game end screen (not the high-score table, not a new screen).

- With 2+ humans the game end screen's text ends with the team's results on the day: every
  human's score by the original formula (experience x difficulty / years^1.3, 0 without the
  victory, as the high-score table) and experience, highest first; then "The best of the team".
- Nominations, each for the human with the highest value; nobody for a value of 0; a tie names
  everyone tied: best trader (trader career experience), scourge of pirates (pirates destroyed),
  liberator of systems, Dominator slayer (Dominators destroyed), most reliable contractor
  (government quests done), planetary battle commander (battles won), wealthiest ranger (money),
  most decorated ranger (awards).
- The high-score table still records only the viewer's own result, as the original.
- A human who retires sees the team as it stands that day; the others play on.

Revisit if players want the results again at the very end of the session, or more nominations.

## 2026-12-09: Saving and continuing a LAN game

Checklist `p7-save`, first step.

- A LAN game is saved by the host as any game (F2, the game menu, autosaves): the save holds every
  human and the co-op block, so nothing new goes into the file.
- Continuing: the lobby's host switches "New game" to "Load game"; the ordinary save list opens,
  and once the save is loaded the room opens for its rangers (their names in the roster, "open"
  next to a free one). The host plays the save's first human (slot 0); a save made in hot-seat
  with another human active switches to it.
- A guest takes the save's ranger whose name it typed (case ignored), else the slot it chose. The
  name, race and career of a guest are otherwise ignored in a save's room.
- The host waits in a dialog over its screen until every guest is in; Esc (Cancel) starts without
  them. A guest may still come later (or after a lost connection): it takes its slot and gets the
  galaxy at the host's next rest. A human that has left the game (its ending) is not waited for.
- No load in a network game (game menu, F3, quick load, game end screen): it says to exit to the
  main menu. A guest may save its own copy; it is a full save of the team as last seen.
- A save with one human from the lobby's "Load game" goes on as a single game, with a message.

Revisit if a former guest should host a save and keep its own ranger (the host is always slot 0:
reordering humans touches script owners, the journal and achievements), or if the host should
load another save without leaving the session.

## 2026-12-09: A lost connection and the way back

Checklist `p7-reconnect`.

- Both sides check the link: a connection that sends nothing pings every 2 s, and 10 s with nothing
  heard counts as lost (`--coop-link-timeout=<s>`, 0 off). A pulled cable or a frozen copy is
  noticed within seconds; TCP alone may keep a dead connection for minutes.
- The host does not wait for a guest out of reach: the days go on, its ranger keeps its last
  orders (as when the turn timer runs out). Everyone sees "Нет связи: <name>" in the turn banner,
  and the host's chat says when it was lost and when the guest is back.
- The guest connects again by itself and takes its own slot: it names the slot it had, and the
  host closes that slot's old connection if it has not noticed the loss yet. It gets the host's
  current galaxy, as after a minigame; no film of the days it missed.
- What the guest did that the host never answered (or did with no connection) the next galaxy
  undoes; the chat says so once it is back.
- A minigame's result is never lost: the guest keeps it until the host answers, sends it again
  after a reconnect, and waits for the host meanwhile (its ranger does nothing on the old galaxy).
  The host takes the same result once.

Revisit if players want the host to wait for a lost guest for a while (a short grace before the
day), or the days a guest missed to be replayed as films.

## 2026-12-09: A desync names its objects (checklist `p7-hash`)

The plan's daily checksum on the base of the old `XorState*` was not needed as such: since
`p3-snapshot` every day's snapshot carries a CRC32 fingerprint of the serialized world and every
client checks it after loading. Clients compute no days, so a mismatch can only come from a load
that does not rebuild the host's world; the next snapshot replaces the client's copy anyway, so a
desync never lasts beyond a day. What was missing is where to look. The snapshot now carries the
same bytes cut by object (day, star, planet, ship, humans), about 17 KB a day, and on a mismatch
the client names the differing objects in its log and its ack, so the host's log has them too.
Chosen over sending the table only when asked, because by then the host's world has moved on; and
over a check after every command, which would need the host and the client to agree on what a
command touched. The cost is about 15-30 ms more to make a snapshot. No automatic repair: a fresh
snapshot of the same world would load the same way.

## 2026-12-09: Snapshots stay whole; a day can load in place (checklist `p7-delta`)

The `p7-delta` experiment (RESEARCH.md, "Deltas and a day applied with no load screen")
answered both questions. Deltas: every planet and nearly every ship changes each day, so a
delta by object saves only 11 %; a delta by field would be 6-9 times smaller (70-90 KB against
470-820 KB), but on a LAN the whole snapshot travels in 4-70 ms while loading it takes
60-150 ms, and a delta would still have to rebuild the galaxy, or every object would need to
patch itself. So snapshots stay whole; a field delta is worth building only for play over the
internet, where 0.5 MB per client per day is seconds. The load screen: it is not needed. The
snapshot can load between two screens on the main thread, the same way the game swaps its
galaxy around a planetary battle, and the day shows in 110-235 ms instead of 230-520 ms (172 ms median over 105 days of the
4-player soak, every fingerprint matched). The
continuous-time direction is therefore possible without new serialization. Its cost is a short
freeze of about 0.1 s each day, plus the image loading the first time a ranger enters a star;
that one keeps a short load screen. For now the in-place path stays behind the test switch
`--coop-inplace-day`, to become the default when continuous time (plan part 9) is built.

## 2026-12-10: After stage 7: a built-in server, then the lobby, then continuous time

The user chose three next stages (plan, part 9, stages 8-10) and the cheaper server. The server
is the same `Rangers.exe` started with `--coop-server`: a hidden window, no sound, no ranger of
its own; the host's player runs a second copy that joins it on localhost like any guest. A
server that computes days without the game's screens was rejected: untangling the day from the
films, talks and battles is months of work and gives nothing the cheap server does not.

Why the server comes first: today the host's galaxy is also its player's game, so a day starts
from the host's star map, its film plays on the host's screen and a snapshot goes only when the
host is at rest in its orders. With days passing by themselves somebody is always in a shop or a
talk, and without a server the next day would be computed under the host's open screen. With
the server every human, the host's too, plays on a copy and applies a new day at a safe moment
(proved by `p7-delta`). It also removes the host's special rules (its minigames holding everyone,
no take-back of its End Turn, a talk mid-film holding the day, the host always the save's first
ranger), so every human takes one code path. Cost: two copies in the host PC's memory and two
processes to debug. Single play and hot-seat do not change.

The lobby window depends on the room protocol, not on the server: it reads the room only from
messages, on the host as on a guest, so it can be built alongside the server's later steps.
Stage 8 starts with an experiment (`p8-spike`) that lists what breaks in the host's code without
a local human.

## 2026-12-15: A ship's hail to a guest is answered after the day (p8-nohost)

In single play a ship's money or goods demand, its truce offer and its call to a joint attack
open the talk screen in the middle of the day's film, and the day's thread waits for the answer.
On a host a guest's human sits at another computer: waiting for it would hold every human's day,
so before this the hail was answered by the AI (a guest's human not active) or refused (a server's
active guest). The user chose the deferred answer over those two and over holding the day:

- The day goes on; that day the hail counts as not answered yet (the ship acts as on a refusal).
- The hail is kept on the human (`TPlayer.CoopHails`, saved, so the snapshot carries it) and the
  guest sees the same talk with the same choices at its orders after the day.
- Its answer is a command (`ckHailAnswer`), done on both copies by the ranger's own
  `Build*Response` under `CoopHailReplay`: only what the accepting choice does. It is refused if
  it is no longer possible (the ship gone or in another star, the money or goods spent); hails
  not answered before the next day are dropped, and the ship may hail again.

A guest's human is asked no more often than the player (`TurnsSinceLastRequest`). The host's own
human and every hot-seat human keep the talk in the film. A wingman's break, end or riot reaches a
guest's leader as radio, as it reaches a hot-seat human who is not active.

## 2026-12-15: The server is run by chat commands of a guest with a key (p8-admin)

A server has no ranger and, headless, no screen to click. Its administrator is the player who
started it, and that player is also a guest: so the commands are typed in the guest's chat
(`/save`, `/saves`, `/load`, `/timer`, `/kick`, `/stop`), the place the player already has in the
game, and no new window or second program is needed. Who may give them is decided by a key the
server and that guest are started with (`--coop-admin-key`); `p8-launch` is to pass one generated
key to both. With no key a guest on the same PC is the administrator: on a LAN anyone could send
"/stop", but only the server's own PC can reach it over loopback.

Saves stay on the server: a guest's copy is the server's snapshot and is never saved as the
campaign. A load is a new session of the same server: the guests come back by their slot as after
a lost link, not by a new handshake. A kicked guest does not come back by itself (it would be
seated again at once); it may join again later by hand, and its ranger waits for it.

## 2026-12-15: The lobby's "Create game" starts a server process (p8-launch)

The player who creates a game no longer hosts it in their own game: the lobby starts the server
(the same exe, headless, its own profile folder `CoopServer`) and joins it as a guest like
everyone else. So a crash of the player's game, or its planetary battle's or text quest's screen,
does not end the session for the others: the server keeps the galaxy, and the player comes back
with the same name and gets the same ranger. Every human is then a guest, and the code has one
path for all of them instead of a host's human and guests.

- The server is bound to the game that started it only loosely: it ends after 5 minutes with no
  guest, not when that game exits (a crash must not end it). Leaving the game normally asks
  whether to stop it.
- Until the lobby of stage 9, the galaxy of a new campaign is set on the creator's own New Game
  screen (only its galaxy settings count; the rangers come from the lobby), and sent to the server.
- The administrator is the creator's game by a random key kept in the server's pid file (as
  planned in p8-admin), not every guest on the PC.
- `--coop-lobby-host` keeps the old in-process host for the tests written for it; moving those
  tests to server mode is `p8-tests`.

## 2026-12-15: Host tests run on a server through a stand-in (p8-tests)

The network tests were written for a host that is also human 1. Rather than rewriting each pair
for a server, the host's script runs on the server and a third copy, the stand-in, plays human 1
as a guest. Cheats and asserts stay where the galaxy is authoritative, and the day still waits for
"the host" while its script is not in `endturns` or `roam`, as the tests expect. Counters that a
host never counted for its own human leave the stand-in out, so the scripts' numbers stay valid.
Where the host's human acts itself (takes off, flies), the script says so with `@host` lines and a
`@server` branch, or the stand-in gets its own script; tests about the host's own ranger
(`[host]`) are not run on a server, where no such ranger exists.

A guest's dialogue replayed by the host is checked against the guest's scripts' state only when no
other human acted since that guest's snapshot: on a server with several guests that is the usual
case, and the whole-state fingerprint cannot tell one human's change from another's.


## 2026-12-16: Keller waits for a guest in his arcade (p8-tests)

In single play no day passes while the player fights Keller in his black hole's arcade, so his
talk after it (finish him with a dematerializer, or let him go) always finds him there. On a host
that plays on, Keller's window (a few days in hyperspace in his own hole) closed during a guest's
arcade, and the host refused the talk: a guest's defeat of a Dominator boss, a condition of the
victory, would have been lost. The user chose to hold Keller instead: while a guest is in his
arcade or its talk with him is still to be repeated, the host keeps him in hyperspace and his hole
open; the rest of the galaxy goes on. The other choice was to accept the loss.

## 2026-12-16: The real lobby (stage 9): a room window built from the new game screen's panels

Chosen by the user over two other forms: every player in their own copy of the original new game
screen (guests with a "ready" button instead of "start"), and a new RTS-style window drawn from
scratch. The original screen mixes a ranger's own choices with the galaxy's, shows nobody else,
and has no place for a save's rangers or a chat; a new window would look foreign next to the game.

- One room window, the same for everyone: the places (portrait, name, race, career, ready, the
  administrator, the link), the player's own ranger, the game's settings and the chat. The
  room's state lives on the server; every change is a command, everyone gets the whole room.
- The ranger and the settings reuse the panels of `fGameSettings2` (its layout comes from the
  game's data): `PanelChar` and `PanelSkills` are the player's own (name, race, career preset,
  portrait, starting skills and equipment, each player their own), `PanelLevels` and
  `PanelExtended` are the game's (the administrator changes them, the others see them).
  `TCoopRangerChoice` carries only name, race and preset today: the portrait, skills and items
  have to travel too.
- No "Iron Will" in a network game: the lobby does not offer it (the capsule replaces death).
- The window adapts to the player's screen. Its parts have a maximum width and height, so on a
  large screen they do not stretch over all of it; where the screen is small, the middle part
  switches between "my ranger" and "the game". The look follows the original's screens.
- A change of the game's settings does not take anyone's "ready" away: in co-op that is allowed.
  The chat says what changed.
- A loaded game remembers who played which ranger: a player who rejoins gets the ranger it had
  in the last session without typing its name, and may still take another free ranger instead.
- Mods must be the same on every copy: the lobby shows them and checks them on join.

## 2026-12-16: The room window's first form (p9-window)

- The window is the new game screen itself (a subclass on its layout), not a copy of its
  panels: the race, career, portrait, skills and equipment work as in the original, with its help
  texts and sounds. The room adds only what the original has no place for.
- The places take the difficulty panel's corner, one card each (portrait, name, race, career,
  mark), in the game's dark window frame (`2Simple`; `2Hull` has a gold ornament over the bottom line). The light frames looked foreign on this screen.
  The difficulty panel comes back with the game's settings (p9-settings), and with it the
  switching between "my ranger" and "the game" on small screens.
- "Ready" is where Iron Will was, in its look: a guest marks itself there or with Next. The
  administrator has no ready mark; its Next opens the new game screen for the galaxy, as before,
  until p9-settings brings the settings into the room.
- A guest joins not ready: it sets its ranger in the window first. Its changes go as soon as it
  clicks, a typed name once it stops typing, so the others see the ranger as it is made.
- The lobby's small dialog stays for the first step (create or join, address, name, place) and
  for a save's room until p9-continue.

## 2026-12-19: The game's settings in the room (p9-settings)

- The room carries the game's settings as its own keys (the difficulty's eight components, the
  advanced adjustment and each of its options, the capsule's rules), not as a newgame.txt file:
  every guest sees them, the chat names a change, a refusal is per key. The server writes them
  over the administrator's newgame.txt only when it makes the campaign, so the new game screen
  makes the galaxy as it always does.
- The administrator starts the campaign from the room window: no separate new game screen after
  Next any more. Everything that screen asked is in the room (its ranger, the difficulty, the
  advanced adjustment), and a second screen would have let it change settings the guests did not
  see.
- The rescue capsule's rules (days until the rescuers come, the fee, how much dearer calling at
  once is) are the campaign's, saved in the galaxy: a save keeps the rules it began with, and every
  copy computes the same fee. The last ones are remembered in newgame.txt for the next room.
- Settings change only in a new campaign's room; a save's room shows its galaxy's and changes only
  the turn timer (the timer is not saved in the galaxy: tests set it with `--coop-turn-timer`).
- The chat groups a change: the difficulty once in percent (a preset changes eight components),
  the advanced adjustment on/off, the changed options by name (three, then a count), each capsule
  rule.
- On a 16:9 screen the window has tabs "Ranger" / "Game"; three columns side by side need a screen
  about twice as wide as high (the three panels are ~1430 px of the 1024-wide design).

## 2026-12-20: Continuing a saved game from the lobby (p9-continue)

- A server started with a save waits in a room before the game goes on: the players see whose
  rangers the save has, take theirs or a free one, and the administrator's Next continues. Before,
  the game went on as soon as anyone came back and waited for every ranger's player each day.
- A player is known by a player id of its profile (a file in its user directory), saved in the
  galaxy per ranger: a returning player gets the ranger it played last even under another name;
  the name still works (a player on another computer). A new player gets a free ranger, the one
  it asked for if free.
- The saved game may continue with free rangers: they stay where they are, like a guest who left,
  and anyone may take one later, during the game too. Waiting for every ranger would let one
  absent player block the others.
- Only the server's startup load opens such a room. A `/load` during the game keeps the players
  where they are (they are all in the game already) and the in-process host keeps its dialog: it
  is the old way, kept for the tests and for a LAN game without a server.
- The save's settings are seen in the room, not changed: they are the save's galaxy. Only the turn
  timer, which is not saved, is the administrator's.
- The save list shows every ranger's name of a co-op save (as many as fit, then "+n").

## 2026-12-20: The chat and the players' table (p9-chat, the player's design)

- The game's chat is a small panel at the left of the screen with a dark semi-transparent
  background and a scroll bar, as in Minecraft. It is on every screen of the game.
- After a long time with no new line the panel fades out completely. A new line brings it back
  with the new line and as many earlier lines as fit.
- It can be collapsed and expanded. Collapsed, a triangle button is left (no unread counter); new
  lines still show the panel for a while.
- The input line gets the focus with a click on the panel, when the panel is expanded, or with the
  `/` key (which also expands it; a typed command starts with `/` anyway).
- The lines at the top of the screen (the old overlay) go.
- TAB, held down, shows a table of the players: portrait, name, race, and the ping or the state of
  the link. It replaces the TAB chat window.
- In the lobby's room the chat is a full panel of the room window, in its style (not
  semi-transparent), at the right under the difficulty panel. The room's lines are not carried
  into the game: its history is cleared when the game starts. Being under the difficulty panel, it
  is on the room's game part only (the ranger's part has no room for it on a 1024 screen); the
  room's settings changes stay in it as lines. "/" there goes to the chat even though the screen
  keeps the name's box in focus.
- The bot ranger (p9-bot) is put aside for now.

## 2026-12-20: A guest's day applies in place by default (p10-inplace, step 10.1)

The `p7-delta` prototype becomes the way every guest shows the server's (or host's) new day; the
load screen is kept only where it shows real loading.

- The first snapshot of a session (a join, a comeback, a saved game from the main menu) still
  goes through the game load screen: there is no galaxy yet, its progress bar is the only feedback
  for 1-4 s, and it chooses the music of the ranger's place.
- Every later day loads between two screens with no load screen. When the day's star has more
  than 8 images not cached yet (the first day in a star: 23-252 images, 1.5-3.5 s in the 4-player
  soak), the short load screen of a take-off shows its progress bar instead of a frozen screen;
  up to 8 (a new ship type in the star: 1-2 images, up to 94 ms) load at once. The limit of 8 is
  far from both groups.
- Music follows the place, not the day. The old way picked a new track every day (the load screen
  faded the music out and chose again). Now the track goes on: the screen that opens chooses by the
  ranger's place, as in single play (planet, hangar and station screens on opening, the star map
  with the day's film), and a track of the same category is kept. A battle in the film still
  switches to battle music, as in the original.
- `--coop-day-load-screen` brings back the load screen for every day (comparisons);
  `--coop-inplace-day` stays accepted and changes nothing.
## 2026-12-20: Continuous time: the day stays the tick, films run on, pause at once (p10-design)

The player's answers to stage 10's open questions, and the approach chosen with them.

- The day stays the game's tick. Nearly everything is counted per day (a ship's speed, one shot of
  each weapon a day, repairs, the economy), the day is computed whole (200 movement steps in a
  star with a human) and its film is the record of it. A half-day or finer step would mean a new
  balance for the whole game or a new simulation core: months of work, desyncs, and a game that no
  longer feels like the original. Rejected. EU4 counts days too; what makes it real time is that
  the days run on and the pause is instant.
- Films run one after another with no stop; the server computes the next day near the end of
  the current film (a day is 25 ms), so an order given before the last half second of a film
  makes it into the next day. A film cannot be skipped.
- Film speed: 5 speeds chosen during the game, as in EU4, by anyone; shown to everybody. The
  values (seconds per day) are found in playtests; the default is slower than the original's
  2-3.6 s, and a battle does not speed the film up as the original does.
- Pause: anyone pauses and anyone lifts it; it stops everyone at once, in the middle of a film
  (the film is only a record). No pause limit for now.
- Orders at any time, during the film and in pause: the route shows at once, the ship follows it
  from the next day. Step 10.7 is therefore central, not optional.
- Auto-pause when any enemy ship takes a human as its target: the ships' AI picks its target at
  the start of the day (`TStar.PrepareNextDay` -> `TShip.NextDay` -> `NextDayLogic`), before the
  day is computed, so the server stops everyone before the attack begins, with a message naming
  the attacker. Hails, arrivals and a captured planet stop the clock the same way.
- Rangers in a minigame (arcade, planetary battle, text quest) are not stopped by a pause; when
  every ranger is in one, the clock pauses by itself.
- A ranger in a shop, at a station or in a government: the world goes on; its ship is docked and
  safe, and its copy catches up with the current day when it leaves the screen. Nobody is sent
  away from a planet, and there is no limit to that lag.
- The speed and the pause sit at the bottom right: the End Turn button becomes play/pause (Space)
  and keeps its size; the speed switch, 5 segments, sits above it in place of the dark ribbed strip
  (mock-up A, chosen over a smaller button with the switch under it). A click on a segment sets that
  speed; + and - step it.
- A server on another PC with no player is not a priority. The host player's game already starts
  the server in the background (the lobby's Create) and the others join by address, e.g. over
  Hamachi (not tried yet).
## 2026-12-20: Standing orders (p10-standing, step 10.2)

- A guest's ranger in space is ready by default: after each film its turn ends by itself with its
  last orders, also standing still. The server keeps waiting for every guest's orders, so the days
  go at the films' pace and one guest who stops stops everyone (as the pause will).
- The first day in space after a take-off stops for orders (the player has given none in space
  yet); End Turn with no order then leaves the ship standing with standing orders.
- Until the auto-pause (10.6), the original's long-flight interruptions stop it: the player's break
  during the film, a hail, broken equipment, a pursuit below 25 % hull, a battle, an event. The
  battle stop is temporary: the decision is no per-day pause in battle, with the auto-pause when an
  enemy targets the ranger.
- A ranger landed or docked is waited for as before, until it takes off or ends its turn: its
  screens go with step 10.5 (the server drops orders of a past day, and the planet screens would
  reopen every day).
- The scripted network tests keep the old way (`--coop-hold-orders`, passed by `run-net.ps1`
  unless `-StandingOrders`): they give orders on the star map between films and test features,
  not the clock. New tests of continuous time use `-StandingOrders`.

## 2026-12-22: The clock (p10-clock, step 10.3)

- Speeds, seconds a day: 8, 6, 4.4 (the default), 3, 1.6. First values, to be tuned in playtests.
- The film's button and Space pause and go on. At a ranger's orders the same button and Space end the
  turn, as before, and lift the pause if there is one. The Pause key pauses on any screen.
- Until orders can be given at any time (10.7), a player still needs a way to stop its ranger for
  orders: the button's right button or Shift+Space during the film (the original's break). It goes
  with 10.7.
- `+` and `-` of the main row step the speed everywhere. The numeric keypad's do too, except at the
  star map's orders, where they choose and clear weapons in the original; there only the main row's
  `+` lost that meaning.
- The switch looks like a part of the main panel (the user's choice over flat segments): a plate that
  carries the panel's left part on at its height over the ribbed strip and falls to the next block,
  and five raised rounded keys on it with no marks. The chosen key is sunk and lit, dim in a pause.
- A pause shows its author at the top of the screen; a change of speed only moves the switch.
- The turn timer stands still in a pause. The speed is not saved: a new session starts at 3.

## 2026-12-22: Films with no stop between them (p10-pipeline, step 10.4)

- The guest sends its orders early; the server does not start a day by a clock of its own. The
  server already starts a day when the last orders come, so pauses, breaks, the turn timer and
  guests who hold the day work as before.
- The lead is 0.5 s of real time at every speed, as decided on 2026-12-20: orders given later count
  for the day after.
- A break made after the orders went takes them back if the day has not begun; otherwise the ship
  stops one day later. The next day is never thrown away once computed.
- The ~0.15 s while a day loads stays as a still frame between films. Hiding it would need a second
  galaxy in memory or a load off the main thread; the game keeps one galaxy in globals.
- Only guests with standing orders do this. A host with a ranger of its own computes the day at its
  film's end as before: the lobby always starts a server.

## 2026-12-22: Screens while the days go by (p10-screens, step 10.5)

- With standing orders the server does not wait for a guest landed or docked. Its copy keeps the new
  days (only the newest) and takes that one between two screens of the place, not under the player's
  hands. A banner says how many days have gone by. No limit to the lag, nobody is sent away.
- The time does not run for nobody: when every guest is landed, docked or in a minigame, the server
  waits until one takes off or ends its turn. End Turn on a planet or at a station still gives a day.
- What a guest does on an older copy counts today, as long as its ranger has stayed at that place
  since: the host repeats the command with that day's date. Its orders count for the first day that has
  not begun.
- The market and the equipment shop of a place where such a guest is stand still for everyone, NPC
  buyers too, until it ends its turn or leaves: it buys what it sees at the price it sees. The other way,
  a refusal when the stock or a price has changed, would hit every long visit.
- Prices that follow the galaxy (a bribe, a map, services) drift from day to day: from an older copy the
  host lets a difference of up to 10 % (at least 2) through; the next snapshot shows the exact money. On
  the same day the prices must be equal, as before.
- Seen at the next change of screen and not before: a captured planet (the ranger then goes up to orbit),
  a script's request, a game over, a refused command. The host leaves a ranger on a captured planet alone.
- A quest's deadline runs on while its ranger is in a shop; the pause is there for that.
- A host with a ranger of its own still holds the day while that ranger is docked, as in 10.4: the lobby
  always starts a server. The scripted tests with `--coop-hold-orders` keep the old way.

## 2026-12-22: The clock pauses by itself (p10-stops, step 10.6)

- One pause for everybody, at the end of the day's film, with its reasons under "Paused": who it is
  about and what happened. Anyone lifts it (Space, End Turn); the turns then end by themselves.
  For a second after somebody else lifted it the pause button does nothing: two players often press at once.
- What pauses: an enemy has taken a ranger as its target (before its first shot), a ship hails a ranger,
  a ranger's planet is captured (an arrival and an order carried out paused too until 2026-12-23, see the end), its
  equipment breaks, its hull falls below 25 %.
- A fight pauses once, not every day: again only in another star or after more than 3 days with no
  enemy on that ranger. The per-day stops of the original's long flight (a battle, an event, a hail,
  broken equipment, a pursuit with a weak hull) are gone with standing orders.
- A hailed ranger's turn does not end until it has answered, also with the pause lifted.
- No pause when no guest is in space: with everyone docked, landed or in a minigame the time stands
  anyway (10.5), with nothing to lift. A ranger in a minigame is not reported either.
- A pause during a minigame does not touch it: the player finds the clock as it is when back.
- Only a server knows the enemies' targets in every ranger's star before the day. A host with a ranger of its
  own learns of an attack in another star a day later; the lobby always starts a server.
- `--coop-no-auto-pause` is for tests of the clock itself; chance hails are then declined at once.

## 2026-12-23: Orders at any time (p10-orders, step 10.7)

- During the day's film and in a pause a guest gives orders on the star map as between two films: clicks,
  the weapon panel, the keys. The route shows at once and the ship follows it from the next day. The guest's
  galaxy is already the one at the film's end, so the route, ranges and "out of range" are of that moment:
  the route starts where the ship will be, not where the film shows it now. Marks on targets go with the film.
- Orders given in the last half second, after the turn's have gone, are sent again. They count for this day
  while the server has not begun it, else they go over to the next one. Nothing the player clicked is lost.
- The original's break (the button's right button, Shift+Space) is gone, as planned in 10.3: there is
  nothing left to stop the ship for.
- A screen or a talk asked for during a film (ship, galaxy map, rating, journal, menu, film history, scan,
  talk) opens at the film's end, since it shows and changes the galaxy of that moment. This player's film then
  runs on at the highest speed, also in a pause; everyone else's film and the pause stay as they are. The day
  waits until the screen is left, and then the turn ends by itself. The exception to "films cannot be
  skipped" gains the player nothing: the next day still waits.
- A chosen weapon or mode stays chosen from day to day, so a target can be aimed at across two films.
- The first day in space after a take-off still stops for orders: it has no film to give them in.
- Items to pick up are part of the orders now. Before, a guest's cargo hook never worked in space.
- Only guests with standing orders. Single play, hot-seat, a host with a ranger of its own and the
  tests with `--coop-hold-orders` keep films without orders, and the original's break.

## 2026-12-23: A script's own dialogue waits for its guest (p10-scripttalk)

- A dialogue that a script starts in the day comes to a guest after the day's film, as the ships'
  hails do. The day never waits for it: that would stop every player for one.
- It pauses the clock by itself with the hail's reason, and the ranger's turn does not end until it is
  answered. Teammates are named the ranger and the ship, not told what is said; the talk itself is in the
  journal's "Team" tab once it is over.
- Unlike a hail it is not lost when a day goes by unanswered: many scripts ask once only, and two story
  lines (PC_part5, PC_pla15) cannot go on without the answer. It is given up when the ship is gone or in
  another star.
- A ship its script destroys right after the talk (PC_part2) lives until the talk is over.
- Following a teammate's dialogue live stays open (2026-12-08: read-only, later).

## 2026-12-23: One zip for every player, reports made by the launcher

The package is the tested debug build, not an optimized one: its backtraces name lines, and it is the
build the tests ran. Its name and `build.txt` carry the git revision, and it is made from a committed
tree only, so logs from a player lead to the exact source.
Logs are written all the time; a report (one zip of them) is made by the launcher, by itself after a
crash and on request while the game hangs, which a button in the game would not do. The player sends
it; nothing is sent by itself. The launcher is English and simple: the game's shapes and colours drawn
flat, one Play button, the game's folder in Settings (the user's wish of 2026-12-23).
It does not show the PC's addresses: the user did not want them in it (`Почати.txt` tells how to find one).
Revisit if the live test shows the debug build too slow, or logs too few to explain a problem.

## 2026-12-23: The LAN game window in the save list's frame (p11-lobby, p11-room)

- The small light message box is gone: the window looks like the game's Load screen (the user's wish),
  its frame and noise screens over the darkened menu.
- One thing per level: create or join (tabs), which game (two cards) or whose (the address), the room,
  the player's ranger. One main button named by what it does (Create, Choose, Join), Back under it. The
  upper right screen says what comes next, the bottom one hints and problems.
- Values have a minus and a plus, disabled at their ends, instead of a button that goes round.
- The place is "any" at first. Before, everyone asked for place 2, so the second friend with the
  defaults was refused; the exact place is chosen in the room anyway.
- Back while connecting returns to the form with what was typed; the cross closes the window. A
  refusal is told in the game's language with what to do about it.
- The room's panels are not scaled on large screens (the game's art is pixels, and the game itself does
  not scale there): they are spread apart as the screen allows.

## 2026-12-23: An arrival or an order carried out pauses nobody (p12-arrival, p12-idle)

- Landing, docking and coming to a new star no longer stop the clock (the user's wish after the first
  live game of three). It was the most frequent reason: 42 of the 106 named, with pauses on 85 of 285 days.
- A ranger docked or landed is safe and the days go by without it (10.5). In a new star its ship
  stands still until it gets an order, which can be given during the film; an enemy there still pauses.
- A ranger that has carried out its order pauses nobody either (35 of the 106): everybody waited for one
  player, who can give the next order on the move. Its ship stands still meanwhile. The players'
  portraits (p12-portraits) are to show who has no order.

## 2026-12-23: Capsules, quests and saves after the first live game of three (p12, group 1)

- A ranger whose arcade is played on its own computer stays in the black hole until the arcade is over
  (p12-parked-hole). The passage takes two days, the player may fight for ten: the server flew the ship
  out, where it was shot down with nobody at its controls. This replaces "out of the star in a black
  hole, so it is safe" of 2026-12-01. An arcade that has not begun yet holds it for at most 5 days; a lost
  connection holds nothing, as before.
- The result of an arcade changes nothing for a ranger already in its capsule, and a rescue clears a
  capsule still due (p12-capsule-again): the same loss counted twice. A script's arcade lost on a planet
  gives no capsule at take-off once the hull is repaired.
- A capsule is a pod in films too, from the explosion on, with its panel (p12-capsule-show). The ship
  was drawn whole in every film, and the pod only in the half second between two of them. The rescue
  service called during a film counts for the day the server is on.
- The government shown after a planetary battle opens again, with the same words, on the day that has the
  battle's result (p12-refusals). It stayed on the day the battle began, so the server refused what the
  player did next: a quest it no longer offered, a ship without the reward item.
- On a planet or a station the hold may be over its limit, as in the game: the hangar just does not let
  the ship take off. The server used to refuse it.
- A dialogue's script is looked for by its name and its human when the answer comes from an older day
  (p12-dialog-script). If it has ended since, the answer is skipped with a line in the log, not refused:
  there is nobody left to hear it, and the player can do nothing about it.

## 2026-12-24: Music goes on across days (p12-music)

- A new day in space keeps the music that plays, also a battle's: it changes when the place changes, when
  a fight begins or when a track ends. A battle's track that ends while the fight goes on is followed by
  another battle track.
- A category with one track repeats it instead of the original's fall-back to any track of the game: that
  is how a race's planet theme got into space.

## 2026-12-24: No window while waiting, portraits of the team (p12-no-wait, p12-portraits, p12-pauses, p12-pause-label)

The players of the first live game of three said the wait's full-screen window is what makes the
game feel broken: it came between any two days when somebody was not ready, and hid the map.

- **The star map waits by itself.** With the clock a turn sent from the map leaves the map as it is:
  it scrolls, takes orders (they are sent again), its screens open (the orders come back first).
  The film's last frame stands until the next day comes. Only a take-off and the other places that
  have no map under them wait in a loop of their own, and it shows no window either. The old way
  (`--coop-hold-orders`) keeps its window: its tests are about it.
- **Who is waited for is a portrait, not a text.** A row of the team's faces stands at the top,
  left of the small map, on every screen with the main panel (first it stood above the End Turn button:
  the player who asked for it meant the small map). The ring says it at a glance: green goes on,
  amber is waited for, blue is safe in a dock, orange holds the pause. "?" marks a ship with no order.
  The name and the words are under the mouse. Amber comes after 0.4 s, so the usual turn, where
  everybody's orders arrive within a moment, does not blink.
- **A hail pauses nobody.** The hailed ranger's dialogue already holds the day until it is
  answered, so the pause only added a press of the button for everybody. The portrait says whom the
  day waits for. The hull's alarm comes once until the hull is mended to a half; it came each day of
  a fight before.
- **The pause's word is big and blinks slowly**, its reasons below it do not: they are read.

## 2026-12-24: Days without a seam (p12-motion, p12-seamless, p12-route, p12-landing)

- **The next day is loaded by parts on the game's own thread, during the film.** A worker thread would need
  its own copy of every global the loading touches, and a mistake there is a desync that shows days later.
  Only unpacking the snapshot is on a thread. If the parts are not ready in time, the usual loading runs.
- **A script is compiled when it first runs.** Most scripts of a day never run on a guest.
- **Motion is drawn between the film's steps.** The steps stay as they are: what a day does is the same,
  only its picture is smoother.
- **The route shows the rest of the film too.** An order given in a film starts at the day's end, so its
  dots alone hang in space ahead of the ship. The dots of the film's way go as the ship passes them.
- **A planet is where the player sees it.** During a film the click's place is measured from the drawn
  planet, with a margin of 10 around it. A second click on the planet the ship already flies to keeps the
  landing; the original's "fly to this point instead" let the planet go away from the ship. Without a film
  taking orders the original's rule stays.

## 2026-12-24: The launcher updates the package

- **A push to `coop` is the release.** Commits stay local until their network tests have passed; GitHub
  cannot run those (no game files there), it only builds. So nothing else needs to be pressed to give the
  players a build, and nothing untested may be pushed.
- **A button, not by itself.** All who play together need the same build. A silent update of one PC before
  a game would part it from the others; the old build stays playable.
- **The whole zip, not the changed files.** 15 MB; one checksum, one swap, and what is installed is always
  a package that was built as one.

## 2026-12-24: After the first game of three (p13)

- **Only what changed goes to a guest.** Whole, a day was about 0.94 MB for each guest and took a second of
  the server's upload; everybody waited for it. The new galaxy is laid along the last one sent to that guest
  and XORed with it, bytes and not fields: the save's format may change and nothing here has to know.
  A connection loses nothing and keeps the order, so the base is simply the last snapshot sent; a new
  connection begins with a whole one. A checksum of the galaxy guards it, and a mismatch closes the
  connection: the guest comes back by itself with a whole snapshot.
- **The history of films is the guest's own.** It was the server's, of the server's ranger, 250 KB a day.
- **Each human has its own galaxy map.** A map is bought by one ranger for its own money. What the world asks
  ("is this sector open at all?": news, new stations, random black holes) is true if anybody knows it. A
  campaign's script opens a sector for all, a script of one ranger for that ranger. Old saves: everybody
  keeps the common map.
- **Bubbles and the journal are the guest's to change.** What it does there is not an order and changes
  nothing in the world, so it goes in a light message, can be done twice, and is done again on every day
  loaded until the server surely had it.
- **The start mission is every guest's.** A room's rangers join after the galaxy is made; the start scripts
  now run for each of them, not only for the first.
- **A take-off has its film and stops nobody.** The stop for orders was there because that day had no film
  to give them in. Now it has. Tests written for the stop get `--coop-hold-takeoff`.
- **The camera goes with the ship, evenly.** The original's camera starts, stops and swings within a day's
  film, which in continuous time is a jerk a day. A map the player scrolled stays where it is; the button
  "to the ship" on the small map takes it back and has it follow again.
- **Nothing is ordered in hyperspace (p13-hyperspace).** A guest clicked a planet while its ranger flew through
  hyperspace (another player had paused, so its map stood open); the landing took the jump's place, and
  with it the count of days left: the ranger never came out. The map takes no orders then, the server keeps
  the jump whatever comes, and a ranger already lost so comes out on the next day in the star it is in.
- **A jump has no empty map (p13-arrival).** Between two stars a guest saw the new star's bare map stand still
  until the others' days were over. Now its turn ends as the film of its departure begins. With nobody else in
  space the server computes the flight meanwhile and the film of the arrival follows at once; else the days
  last, and the guest watches the star it flies to, filmed for it, from where its ship will come out. The
  server waits for its copy only on days that have such a film.
- **A network game goes on without the focus (p13-focus).** In a full-screen window the original stops
  everything on Alt+Tab. The others would wait for it. Single play still stops.
- **The server saves itself every month (p13-autosave),** as auto-01 to auto-12: a year back at most, nothing to
  delete, and the names do not grow. They stand in the lobby's list with the other saves.
- **The galaxy stays the server's.** Films, the camera, the route, trade screens and minigames are on the
  guest's computer already; the day itself is not. The same day computed on three computers has to come out
  the same to the bit, and a difference is a desync. The server's day is 0.1 to 0.3 s and is hidden in the film.
- **The next star loads while the ranger still flies to it (p13-arrival).** Its images are read from the disk by
  the loader's thread as soon as a jump is ordered, once for each star. The server reads none of them: it
  draws for nobody. How the Terron is destroyed (three seconds of loading) is read when it is shown.
- **A line being written in the chat outlives the day (p13-chat).** A new day opens the star map again, and the
  input line lost the focus with it: ENTER did nothing and ESC opened the game menu.
