unit CoopAutotest;

{$I GameOptions.inc}

// Co-op autotest driver: plays a text script against the real UI, with no real mouse,
// keyboard or window focus (GameWindow's autotest input). Started by
// --coop-autotest=<script>; tools/coop/autotest.ps1 runs it in a hidden window.
//
// One command per line, '#' starts a comment. Human numbers are 1-based in join order.
//   pause <ms>                     delay after every input command (default 400)
//   wait <ms>
//   waitfor <condition> [timeout=<s>]   default timeout 60 s
//   key <name>                     SPACE ENTER ESC TAB BACK LEFT RIGHT UP DOWN HOME END
//                                  PGUP PGDN DEL INS F1..F12 A..Z 0..9 SLASH PLUS MINUS PAUSE
//   keydown <name> | keyup <name>  the key held down until its keyup (TAB: the players' table)
//   type <text>                    characters, for edit boxes
//   click <x> <y> | click <control>   left click; rclick the same with the right button
//   move <x> <y> | move face <n>   the mouse there (over that ranger's portrait)
//   answers                        log the answers of the open dialogue
//   answer <n|first|last|text>     click an answer: number (1-based, all answers), the first
//                                  or last enabled one, or the first enabled one containing
//                                  the text; alternatives: "ÐžÑ‚ÐºÐ°Ð·Ð°Ñ‚ÑŒÑÑ|first" ("" for spaces)
//   answeruntil <answer> <condition>   answer (up to 40 times) until the condition holds
//   storageclick <hull|item>       click the first visible storage slot of the open ship screen
//                                  that holds a hull, or anything else
//   holdclick <goods|stack|item|module|empty>  click the first hold slot of the open ship screen
//                                  that shows goods, a stack (protoplasm, ...), another item, a
//                                  micromodule, or nothing
//   govanswer <action>             click the answer of the open government screen that does
//                                  Action: quest, accept, reject, easier, harder, close (a text
//                                  quest for good), declinebattle, declineall, declineallyes,
//                                  battle (take the planetary battle offered), battlenone,
//                                  battlehelp, battlebomb (start it with that support),
//                                  leavebattle (after a cancelled one),
//                                  bribe, paybribe, map, buymap, bail, paybail, prison, exit
//   stationanswer <action> [n]     the same in the station screen (the nth such answer): sellnodes, takenodes,
//                                  buymodule, givenodes, givemodule, nogive, loan, takeloan,
//                                  repay, deposit, putdeposit, withdraw, policy, buypolicy,
//                                  illness, treat, treatall, notreat, stimulants, stimulant,
//                                  modernize, nomodernize; invest, putinvest, trade,
//                                  buyadvice (1 near, 2 far); science base: improve, improveask,
//                                  improveitem, improvekind, improveok, noimprove, sbrepair,
//                                  sbrepairquote, sbrepairok, satellite, buysatellite; military
//                                  base: wbrepair, wbrepairquote, wbrepairok, programs,
//                                  takeprograms, warop, warok; pirate base: pbrepair, pbrepairok,
//                                  pbnodes, buypbnodes, pbprograms, buypbprogram, side, sideok,
//                                  chameleon, buychameleon; dominion: cblicense, buylicense,
//                                  cbimprove, cbimproveask, cbimproveitem, cbimproveok,
//                                  cbnoimprove, cbship,
//                                  cbpart (a part from the shop, the hold or the storage),
//                                  cbskip, cbbuild, cbwar, cbraid, raidok, cbtravel, travelpick,
//                                  travelok, cbcancel, cancelok, cbrelocate, relocateok,
//                                  cbambush, ambushok, cbassault, assaultok
//   clickuntil <x> <y> <condition>   click there (up to 40 times) until the condition holds,
//                                  e.g. the first answer of a dialogue until it can be closed
//   shot <name>                    <user dir>\Autotest\<name>.png
//   dumpui                         log the visible named controls of the top screen
//   dumpstyle [path]               the game's UI style data (that block of it) to <user dir>\Autotest\style.txt
//   dumpart <path> [prefix]        the game's still pictures (GI) under that path of its data (Bm.FormSave2),
//                                  those whose name starts with prefix, to <user dir>\Autotest\art\<name>.png
//   set <var> <value> [+|- <value> ...]   e.g. set m1 money 1; set e day + $t
//   assert <condition>
//   cheat money <human> <amount>   set the money
//   cheat exp <human> <amount>     add experience
//   cheat hull <human> <points>    set the hull's points; cheat fuel <human> <amount> the fuel
//   cheat protoplasm <human> <units> [same]   a stack of protoplasm into the hold (same: with
//                                  a test item id)
//   cheat micromodule <human> <hull|engine>   a micromodule that fits there into the hold
//   cheat storehull <human>        a copy of the hull into the storage where the human is
//                                  (test items get the same ids on the host and the client
//                                  when both make them in the same order)
//   cheat tranclucator <human>     a tranclucator of the human's where it is (landed or docked):
//                                  copies of its hull, tanks and engine on, a copy of the engine,
//                                  a stack of 10 protoplasm and 10 units each of goods 0 and 1 in its hold
//   cheat uncharted <human>        the first constellation next to the human's one off the map
//   cheat bubble <human> <key>     a galaxy news bubble in its box (a guest has it with the next day)
//   cheat lostjump <human>         in hyperspace: its jump replaced by no order (p13-hyperspace)
//   cheat focus <on|off>           a full-screen game's window has the focus, or not (Alt+Tab)
//   cheat charted                  every constellation on the map (but the hidden one, id 20)
//   cheat dominionshop <human>     a hull, an engine, fuel tanks and a cargo hook into the shop of
//                                  the dominion in the human's star (parts for a pirate's ship)
//                                  (a government there sells its map)
//   cheat nodes <human> <n>        the nodes it has in the ranger centres
//   cheat rankpoints <human> <n>   its military rank's points
//   cheat piraterank <human> <0..7>   its pirate rank
//   cheat raisepiraterank <human>  the script function RaisePirateRank for it, as the pirate career's
//                                  steps call it (the team's rank goes to every pirate of the team)
//   cheat govquest <human> <days>  it takes a government's quest to guard its star for that many days
//   cheat pirateclan <human>       in the pirate clan (a pirate base offers to change sides)
//   cheat career <human> <trader|pirate|warrior>   its dominant career (CareerStatus 100, the
//                                  others 0), as the scripts' StatusPlayer reads it
//   cheat dominionage <human> <n>  the energy (RelocationAge) of the dominion in its star
//   cheat disease <human> <1..12>  the captain catches that disease
//   dock <rc|pb|wb|sb|bk|mc|cb>    order the active human to dock at the first station of that kind
//                                  in its star (ranger centre, pirate base, military, science,
//                                  business, medical base, dominion)
//   cheat seed <n>                 use the given galaxy seed for the next new game
//   cheat relation <human> <value>   set the relation of the planet where the human is landed
//                                  to it (0..100)
//   cheat deadline <human> <days>  its quests that fail on their day end that many days from now
//   cheat today <day>              the galaxy's day becomes this one, nothing in between happens
//   cheat dominate <human>         the Klissans take its star's inhabited planets (no ships; the
//                                  star's next day gives them back)
//   cheat musicend                 the music's track fades out, as at its end (p12-music)
//   cheat hail <human> <money|goods|truce|attack>   in the next day the nearest ship of its star
//                                  (a pirate first) hails it (CoopHails): a network guest's human
//                                  answers after the day
//   cheat scripttalk <human> <script> <dialogue> [destroy]   in the next day the running script starts
//                                  its dialogue (e.g. PC_pla18 DialogGreeting) with the nearest ship
//                                  by its own function Dialog() (destroy: then ShipDestroy() of it, as
//                                  PC_part2): a guest's human holds it after the day (CoopHails)
//   cheat scriptrun <script> <code>   run a line of script code in the running script's variables, as
//                                  its human (e.g. PC_pla15 members_status=newarray(5);)
//   cheat satellite <human>        a satellite into the hold
//   cheat loot <human>             a stack of 4 protoplasm found on the planet where it is landed
//   cheat questdays <n>            the open text quest takes n days, as its steps with days do
//   cheat questend <success|failure|death>   the open text quest ends so, as its last choice would
//   hole [keller]                  order the active human into the first black hole of its star
//                                  (keller: Keller's, type 4)
//   cheat keller <human>           Keller in hyperspace in the human's star and his black hole
//                                  there (as his mission leaves them, KellerMissionState 5): a
//                                  ranger that goes in meets him in its arcade
//   cheat kellerdefeat             in that arcade: Keller takes his last hit (reward, then his talk)
//   cheat domiksdefeated           the Blazer, Keller and Terron series resolved today: the
//                                  Dominators are beaten (PC_final's victory dialogue at a ranger centre)
//   cheat endgame <n> [world]      the active human chooses ending n as a script's EndGame would
//                                  (CoopEndings): its own, or with world the game's for every human;
//                                  in single play the game ends as in the original
//   cheat dematerial <human>       the dematerializer program (Keller's talk offers to finish him)
//   capsulepick <human>            order the active human to the capsule of that human in its star
//                                  (as a click on its pod: follow it near); close to it at a day's
//                                  end it takes it on board (DECISIONS.md 2026-12-07, step 3)
//   terron                         order the active human to the Terron (--coop-test-terron): a
//                                  jump to its star, or there the docking that starts its battle
//   cheat battleresult <n>         while no battle engine is loaded, planetary battles end with n
//   cheat realbattles              planetary battles run in robot_host.exe (autotests skip them)
//                                  [surrender|exit]: robot_host ends them itself with keys (window
//                                  off screen): 4 surrendered, 1 left to the main menu
//   cheat battlemap <file>         every real battle (realbattles) is played on that map instead,
//                                  e.g. Training.cmap (easy, for playtests); results go as usual
//   cheat battlehold <ms>          such a test battle lasts that long (the game is held in it)
//   cheat scriptarcade <human> <script> [hole]   the running script (owned by the human) asks for
//                                  an arcade for it as PC_part5 does, now or (hole) when its ranger
//                                  next goes into a black hole (the host runs its scripts then):
//                                  ConvertToABShip of a ship of its star (label source),
//                                  CreateABShip of a liner (label liner, its reward a copy of the
//                                  human's first equipment) and of a warrior, StartAB on map_sky
//   cheat arcadelose               in an arcade: the ranger's ship is destroyed (its defeat)
//   cheat arcadeexit <hull>        in an arcade (a black hole's or a script's): the ship is left with hull points, gets
//                                  a copy of its first equipment and 3 units of the first goods it
//                                  has room for, and leaves the arcade (as its exit zone does)
//                                  (2 lost, 3 won, 4 cancelled; 0 a plain win), with made-up
//                                  statistics
//   cheat scriptvar <script> <var> <value>   set a running script's variable to a number, $var or day (e.g. MS_Begin
//                                  dFlyQuestBegin 1: its dialogue at the start planet), or a variable
//                                  it shares with other scripts (PC_pla03 request_dialog 1); <script>@<n>:
//                                  human n's instance of a per-human script (MS_Begin@2), else the active
//                                  player's
//   cheat script <human> <template>   start the script template (e.g. PC_pla01) at the human's
//                                  star and planet, with the human as the active player
//   cheat scriptowner <script> <human>   the running script belongs to that human (0: the galaxy's)
//   hangarclick tranc              right click on the active human's tranclucator in the hangar
//                                  (its ship screen)
//   mapclick <n|loot>              click on trajectory n (1-based) of the open uninhabited planet's
//                                  research map, or on the first item found there that can be
//                                  picked up
//   shopbuy [weapon]               click the cheapest item (a weapon) of the open equipment
//                                  shop that the active human can pay for and carry (not a hull)
//   endturns <condition> [timeout=<s>]   until the condition holds (default 600 s): confirm
//                                  a message box with ENTER, leave a talk with its last
//                                  answer, else press "end turn"; e.g. endturns docked 1 == 1
//   roam <condition> [timeout=<s>]  play the active human as a simple ranger until the condition
//                                  holds (default 3600 s; checklist p4-soak): message boxes and
//                                  talks as endturns; landed or docked it stays 0-2 days, then
//                                  repairs, refuels and takes off in the hangar; in space with no
//                                  order it lands on a coalition planet or docks at a station of
//                                  its star (not a pirate base or a dominion), and every third
//                                  leg jumps to a coalition star in its fuel's range. Its choices
//                                  come from a generator seeded by the human's number
//   planets                        log the planets of the active human's star
//   stations                       log the stations there: place, order, whether it may dock
//   talk <nearest|pirate|trader|ship id>  talk with that ship of the active human's star, as a
//                                  click on it in talk mode (the nearest ship, the nearest
//                                  pirate, the nearest ship that would trade: field traders)
//   talkanswer <routine> [?]       click the talk's answer whose routine is that (the names
//                                  "answers" shows in brackets, e.g. ShowTruceOffer); with ?
//                                  go on when there is none
//   scripts                        log the script templates and the running scripts, with the
//                                  planets whose government a script has a dialogue at
//   teamjournal                    log the team journal's records (CoopTeamJournal), their texts
//   dialogues                      log the scripts' dialogues that start now for the active human
//                                  (runs every dialogue's code: for finding test cases)
//   land <n|name|empty|gov|script|far|quest>   order the active human to land there (as a click
//                                  on the planet in the star map does); script: a planet whose
//                                  government a script has a dialogue at; far: the landable
//                                  planet farthest from it; quest: the planet of its text quest
//   starclick planet <n|...>|item [double]|ship|space <dx> <dy>   click on it on the star map where it is drawn
//                                  now (also during a film, p10-orders), the map moved to it: a planet
//                                  as for land, the nearest floating item, the nearest ship in the range
//                                  of a weapon, a point this far from the active human's ship
//   questplay <condition> [timeout=<s>]   play the open text quest with random choices (seeded
//                                  by the human's number) until the condition holds (default
//                                  600 s; checklist p5-parked); message boxes get ENTER, the
//                                  co-op "start the quest again?" ESC
//   closebubbles                   every message bubble of the active human closed, as clicks do
//                                  (not a quest's or a storage's; p13-bubbles: net:notes)
//   aim                            every weapon of the active human at the nearest ship (not a
//                                  station) in its range, as selecting weapons and clicking a
//                                  ship does
//   netcut <on|in|off>             the network as unplugged (on: no frame sent or taken, no connection;
//                                  the link check closes the peers), only what comes in lost (in), or
//                                  back (off); p7-reconnect
//   newplayerid                    this profile a new player (p9-continue)
//   @host <command>, @server <command>   the command only where the host plays its own ranger, or
//                                  only on a server running a host's script (run-net.ps1 -Server)
//   room ready <on|off>            p9-room: this guest's change of its room (RoomChange): its ready
//   room place <n>                 mark, a move to place n (1-based), a setting (the administrator's;
//   room set <key> <value>         a host's applies at once: timer <s>, players <n>), its ranger's
//   room choice <name> <race 0-4> <preset 1-5> <portrait> <skill> <skill> <item 1-12> <item 1-12>
//                                  choice (skills 0..5 accuracy first; items the new game screen's)
//   holdsnapshots <on|off>         a client keeps the snapshots that come and applies none until
//                                  off (to read what this copy has first; a server answers at once)
//   crash                          the process dies at once, as a crash (exit code 9: no shutdown,
//                                  the OS closes its connections); run-net.ps1 -RestartScript
//                                  starts the client again (checklist p8-tests)
//   save <name>                    save the game as F2 does, to <user dir>\Save\<name>.sav
//   loadsave <name>                in the save list opened for loading: select that save, press Load
//                                  ("*": the newest one)
//   selectsave                     in the open save list: select the newest save
//   cheat scriptend <script> <h>   that human's script of this name ends now
//   log <text>
//   end                            exit code 0; a failed command exits with 3
// Conditions: idle, dialog, nodialog, talk (the talk screen is open), message <substring>, screen=<name|id>, screen!=<name|id>, control=<name>, or
// <value> <op> <value> with op one of == != < > <= >=; "a && b" needs both, "a || b" either
// (|| binds looser, no brackets); a value may have "+ <value>" or "- <value>" after it. A value is a number, $<var>, a global
// (day, human, humans, screen) or a human's field: money, cargo (free space), items,
// (maps:<n>: constellations on human n's map, p13-maps; bubble:<key>[@<n>]: bubbles with that key, p13-bubbles)
// exp, rank, place, messages, events (galaxy events about it), quests, journal (records),
// news, star, docked, debt, planet (where it is landed), target (of its order), inrange (ships,
// not stations, in the range of one of its weapons), traders (ships near it that would trade
// with it in a talk), hull (points), fuel, equipped (items
// equipped besides the hull), artefacts, shop (items in the equipment shop where it is),
// stored (entries of its storage where it is), units (of stacks in its hold and that storage),
// goods (units of goods in its hold), skills (the sum of its skill levels), freeexp, hullid
// (the id of its hull), modules (its items with a micromodule built in), config (its equipment
// configuration chosen, 0-based), floating (items floating in its star), satellites (out at
// planets), loot (items found on the planet where it is landed), tranc (items of its tranclucator
// where it is, 0 if none), trancgoods (goods units in that one's hold), trancskills (its skills),
// or label:<control>, the number a label on the screen shows, or net:<name>, a value of the
// network session (CoopSessionValue: clients, sent, acked, connected, applied, day, ...).
// More human fields: order (of its ship, TShipOrder), dist (from its ship to that order's target or
// point), aimed (weapons with a target), pickups (items it is to pick up), hook (its cargo
// hook's range, 0 without a working one); ended (the ending it left the game with, CoopEndings; 0 plays on); global:
// gameover (the ending of the game for every human, 0 none), videos (a script's videos queued or
// playing), galaxy:<setting> (the campaign's settings: level0..7, rules, akrin, capsuledays,
// capsulefee, capsulecall).
// More human fields: hails (ships' hails it answers after the day, CoopHails); piraterank (its pirate rank, 0..7), questsdone (its government quests done and
// not yet turned in), questnews (galaxy news in its messages naming the planet of a government quest
// any human has or had).
// More human fields: pirateclan (1: in the pirate clan), relation (of the planet where it is landed to it, -1 if none), battles
// (planetary battles in its history, declined ones too), nobattles (1: it declined them all),
// closed (its old quests, closed ones too), prison (1: in prison); global: maps (visible
// constellations), station (the id of the station it is docked at, 0 if none), nodes (in the
// ranger centres), carried (nodes in its hold), loan (its debt to a business centre), deposit,
// policy (days of its medical policy left), stimulants (active), diseases (it has),
// teamlog (the team journal's records, CoopTeamJournal), teamlog:<script> (those of a line's
// script whose name has that text, e.g. pc_pla03), teamlogby:<n> (those of human n's talks),
// scriptvar:<script>[@<n>].<variable> (a running script's integer variable; @n: human n's instance of a per-human script, else the active player's), scriptdialogs (the scripts' dialogues at planets' governments), scriptstate
// (CoopDialogs.ScriptsFingerprint, 31 bits), govexit (1: the open government screen offers its
// own exit, so no script's dialogue holds it), deadline (days to the deadline of its first quest
// that fails on its day, -1000 if none), dockdays (its consecutive docked days), carrier (the
// number of the human that carries its capsule on board, 0 none), capsuledue (1: it
// lost an arcade and goes into its capsule once out in a star), dominated (1: the
// planet where it is landed is the Klissans'), questplanet (the id of the planet of its first text
// quest, 0 if none), scriptbattle (the GRobotStatus the last script battle gave its script: 2 won,
// 3 failed, 0 none yet), scriptbattles (the scripts' planetary battles waiting in this copy's queue,
// another human's too), scriptquests (the same for the scripts' text quests), scriptarcades (and for
// their arcades), questretries (text quests started again, co-op), medical (deaths in text quests
// that ended at a medical centre, co-op), scriptowner:<script> (the number of the human a running script belongs to,
// 0 the whole galaxy's, -1 no such script running; checklist p6-owner), scriptitem:<script>.<item> (the
// number of the human with the script's quest item <item> in its ship or storage, 0 it is elsewhere, -1
// it does not exist), scriptcount:<script> (its running
// instances), scriptmine:<script> (1: one of them belongs to the active human), menuwins (the main menu's planetary battles won so far: the "won" of
// its "won/total", from robotcomplate.dat in the profile), terron (0: no Terron in the galaxy, 1: it is
// there, 2: beaten, destroyed at the day's end), keller (0: no Keller in the galaxy, 1: he is there,
// 2: he has left, KellerLeaveTurn), kellerstate (-1 no Keller, else 100 if he is in a script,
// + 10 * KellerMissionState, + 1 in hyperspace); human fields bosskills (DominatorKillsByType[ktBoss]),
// holekills (BlackHoleKillCount).
// Achievements (checklist p6-ratings): achieved:<KEY> (1: this copy's profile has it),
// achievement:<KEY> (its progress there), awarded:<KEY>@<n> (1: in human n's list of the game's
// achievements, AwardedAchievementKeys);
// cheat policy <human> <days>: days left of its medical policy;
// globals teamlines (line breaks in the team's results the game end screen showed last, 0 none),
// nominations (the team's nominations in them), nominee:<key> (the number of the first human with
// the highest value of that nomination: trader, piratehunter, liberator, dominatorslayer, quests,
// battles, rich, awards; 0 nobody);
// human fields ownnews, othernews (galaxy news in its messages that name it, or another human,
// as <Player> does: the highlighted name); cheat achievement <human> <unlock|add|set> <KEY> [n]
// gives it to the human as the game's code would (TryUnlockAchievementFor, ...).
// p9-room: human fields face (its portrait), bskills (its base skills as digits, accuracy first),
// storedmask (bit n: an item of type 43 + n in its storage, the new game screen's item n + 1); net:
// values of the room as this copy sees it: roomrev, roomslot (its place, 1-based, 0 none),
// roomplaces, roomtaken (guests in), roomready (ready marks), roomfull (a new campaign may start),
// roomrefused (its changes refused; a host: refusals sent), roomchanges, roomadmin (1: this copy is
// its administrator), roomsetting:<key>, and of place n roomrace:<n>, roompreset:<n>,
// roomportrait:<n>, roomskills:<n> (skill * 10 + skill), roomitems:<n> (item * 100 + item),
// roomnamed:<n>, roomreadyat:<n>, roomadminat:<n>.
// p9-continue: net: roomsave (1 a save's room, 2 one that has not begun), roomsaveday (its save's
// day), roomtakenat:<n> (a guest on place n). Command newplayerid: this profile becomes a new
// player (its player id made again).

interface

var
  AutotestNewGameSeed: Integer = 0;

function CoopAutotestRequested: Boolean;
procedure StartCoopAutotest;

implementation

uses
  Classes, SysUtils, Types, EC_Buf, EC_Data, GI_GI, GR_GraphBuf, ab_MainForm, ab_Ship, GameDiagnostics, GameInput, GameSystem, GameWindow, GR_Main, Globals, GlobalsV,
  GI_MessageBox, GI_MessageLoop, GI_GraphButton, GI_Label, GI_PanelScrollBar, GI_ScrollBar, aConst, aMyFunction, aGalaxy, aGalaxyEvent, aGalaxyStruct, aItem, aPlanet, aPlayer, aRuins, aScript, EC_Expression, CoopTeamJournal, CoopEndings, aShip, aTranclucator, ThreadCalc, CoopCommands, CoopDialogs, CoopSession, CoopPortraits, fEquipmentShop, fGov, fHangar, fPlanetNO,
  fRuinsTalk, fSaveManager, aSaveLoad, EC_Str, fShip2, fStarMap, fCoopCapsule, fTalk, fPlanetQuest, GI_Panel, aRanger, aKling, Robot, fLoadRobot, aScriptFun, ab_Hit, EC_Struct, Achievements, CoopTeamSummary, CoopNet, CoopHails;

{$ifdef windows}
function TerminateProcessNow(Process: THandle; ExitCode: Cardinal): LongBool; stdcall; external 'kernel32.dll' name 'TerminateProcess';
function GetCurrentProcessNow: THandle; stdcall; external 'kernel32.dll' name 'GetCurrentProcess';
{$endif}

type
  // cheat questend: the quest ends a moment later on the quest screen's own timer, as a click on
  // its last choice would (its end may open a message box, which the script then answers).
  TQuestEnd = class
    Kind: Integer;   // 0 success, 1 failure, 2 death
    procedure Tick(Timer: PCallbackTimerGI; UserData: PtrInt);
  end;

  // The galaxy is not there: no game yet, or a co-op snapshot is being loaded. A condition
  // that is waited for is then not reached yet; an assert fails.
  ENoGalaxy = class(Exception);

const
  ResultRunning = -1;
  ResultPassed = 0;
  ResultFailed = 3;
  ResultUnfinished = 4;

type
  TMicroKind = (mkMove, mkButton, mkKey, mkChar);

  TMicroStep = record
    Kind: TMicroKind;
    X, Y: Integer;
    Code: Cardinal;   // message for mkButton, key for mkKey, character for mkChar
    Down: Boolean;
    Delay: Integer;   // ms after this step
  end;

var
  Started: Boolean;
  ScriptName: string;
  Script: TStringList;
  LineIndex: Integer;
  NextTime: QWord;
  Micro: array of TMicroStep;
  MicroIndex: Integer;
  StepPause: Integer = 400;
  Waiting: Boolean;
  WaitCondition: string;
  WaitDeadline: QWord;
  Vars: TStringList;
  Outcome: Integer = ResultRunning;
  InTick: Boolean;
  FinishTime: QWord;
  LastSignature: string;
  SignatureSince: QWord;
  LastLoggedScreen: Integer = -1;
  LastLoggedDialog: Boolean;
  ShotCount: Integer;
  // "click <control>" waits for the control first; then this click runs.
  ClickAfterWait: string;
  ClickAfterWaitRight: Boolean;
  // clickuntil: the point, the condition and the clicks left.
  RepeatPoint: TPoint;
  RepeatAnswer: string;   // answeruntil: the answer to pick, else clickuntil's point
  RepeatCondition: string;
  RepeatLeft: Integer;
  // endturns: the condition, its deadline and the turns ended so far.
  TurnsActive: Boolean;
  TurnsCondition: string;
  TurnsDeadline: QWord;
  TurnsEnded: Integer;
  // roam (checklist p4-soak): the condition, its deadline and the bot's state.
  RoamActive: Boolean;
  RoamCondition: string;
  RoamDeadline: QWord;
  RoamRandom: Cardinal;
  RoamLegs, RoamJumps, RoamStops, RoamTurns: Integer;
  RoamStayLeft: Integer;
  RoamStopTurn: Integer;      // the day of the stop where the hangar was used (-1: not yet)
  RoamRepaired, RoamRefuelled: Boolean;
  RoamLastTarget: TObject;
  // questplay (checklist p5-parked): the condition, its deadline and the choices made.
  QuestActive: Boolean;
  QuestCondition: string;
  QuestDeadline: QWord;
  QuestSteps: Integer;

function OptionValue(const Name: string): string;
var
  I: Integer;
begin
  for I := 1 to ParamCount do
    if Copy(GameArgument(I), 1, Length(Name) + 1) = Name + '=' then
      Exit(Copy(GameArgument(I), Length(Name) + 2, MaxInt));
  Result := '';
end;

function CoopAutotestRequested: Boolean;
begin
  Result := OptionValue('--coop-autotest') <> '';
end;

// Script text is UTF-8.
procedure TestLog(const Text: string); overload;
begin
  LogGameMessage(gllInfo, 'autotest', UTF8Decode(Text));
end;

procedure TestLogW(const Text: UnicodeString);
begin
  LogGameMessage(gllInfo, 'autotest', Text);
end;

// --- the screen ---------------------------------------------------------------------------

function TopLoop: TMessageLoopGI;
var
  Screen: TObject;
begin
  Result := nil;
  Screen := RegisteredScreens[CurrentScreenId];
  if not (Screen is TMessageLoopGI) then
    Exit;
  Result := TMessageLoopGI(Screen);
  while Result.ChildLoop <> nil do
    Result := Result.ChildLoop;
end;

function DialogOpen: Boolean;
var
  Screen: TObject;
begin
  Screen := RegisteredScreens[CurrentScreenId];
  Result := (Screen is TMessageLoopGI) and (TMessageLoopGI(Screen).ChildLoop <> nil);
end;

// A talk with a ship: its own screen, or opened over the star map by a ship that hails the
// player during the day's film (TfStarMap.RunTalkDialogs).
function TalkOpen: Boolean;
begin
  Result := (CurrentScreenId = screenTalk)
      or ((TopLoop <> nil) and (TObject(TopLoop) = RegisteredScreens[screenTalk]));
end;

function ShownOnScreen(Control: TObjectGI): Boolean;
begin
  Result := True;
  while Control <> nil do
  begin
    if not Control.Active then
      Exit(False);
    Control := Control.Parent;
  end;
end;

function FindShown(Control: TObjectGI; const Name: WideString): TObjectGI;
var
  Child: TObjectGI;
begin
  Result := nil;
  if (Control = nil) or not Control.Active then
    Exit;
  if Control.ControlName = Name then
    Exit(Control);
  Child := Control.FirstChild;
  while Child <> nil do
  begin
    Result := FindShown(Child, Name);
    if Result <> nil then
      Exit;
    Child := Child.NextSibling;
  end;
end;

function UnderPanelMain(Control: TObjectGI): Boolean;
begin
  Result := False;
  while Control <> nil do
  begin
    if Control.ControlName = 'PanelMain' then
      Exit(True);
    Control := Control.Parent;
  end;
end;

function FindControl(const Name: string): TObjectGI;
var
  Loop: TMessageLoopGI;
begin
  Result := nil;
  Loop := TopLoop;
  if Loop <> nil then
    Result := FindShown(Loop.RootUiObject, WideString(Name));
  if (Result <> nil) and not ShownOnScreen(Result) then
    Result := nil;
  // The bottom panel moves into the top dialog's tree, but a click on it only closes the
  // dialog: while one is open, its buttons are not there.
  if (Result <> nil) and DialogOpen and UnderPanelMain(Result) then
    Result := nil;
  // A disabled button (the intro's arrow while the galaxy is generated) does not count.
  if (Result is TGraphButtonGI) and TGraphButtonGI(Result).Disabled then
    Result := nil;
end;

function ControlCenter(Control: TObjectGI): TPoint;
var
  Bounds: TRect;
begin
  Control.UpdateHitTestBounds;
  Bounds := Control.HitTestBounds;
  Result := Control.LogicalToScreenPoint(
      Types.Point((Bounds.Left + Bounds.Right) div 2, (Bounds.Top + Bounds.Bottom) div 2));
end;

procedure DumpArt(const Path, Prefix: string);
var
  Entry: TDataElEC;
  Picture: TGraphBufGR;
  Folder: string;
begin
  Folder := string(GetGameUserDirectory) + 'Autotest\art\';
  ForceDirectories(Folder);
  Entry := CacheDataRoot.FindEntryByPath(WideString(Path));
  if (Entry = nil) or (Entry.ChildData = nil) then
    raise Exception.Create('no pictures under ' + Path);
  Entry := Entry.ChildData.FirstEntry;
  while Entry <> nil do
  begin
    if (Entry.ChildData = nil) and SameText(Copy(string(Entry.Name), 1, Length(Prefix)), Prefix) then
    begin
      Picture := TGraphBufGR.Create(False);
      try
        try
          LoadGiByPathIntoGraphBuf(WideString(Path) + '.' + Entry.Name, Picture);
          Picture.SavePng(WideString(Folder) + Entry.Name + '.png');
          TestLog(Format('art %s %dx%d', [string(Entry.Name), Picture.Width, Picture.Height]));
        except
          on E: Exception do
            TestLog('art ' + string(Entry.Name) + ': not a still picture');
        end;
      finally
        Picture.Free;
      end;
    end;
    Entry := Entry.Next;
  end;
end;

procedure DumpControls(Control: TObjectGI; Depth: Integer);
var
  Child: TObjectGI;
  Center: TPoint;
  Extra: string;
begin
  if (Control = nil) or not Control.Active then
    Exit;
  if Control.ControlName <> '' then
  begin
    Center := ControlCenter(Control);
    Extra := '';
    if (Control is TGraphButtonGI) and TGraphButtonGI(Control).Disabled then
      Extra := ' disabled';
    TestLog(Format('%s%s (%s) at %d,%d size %dx%d%s', [StringOfChar(' ', Depth * 2), string(Control.ControlName),
        Control.ClassName, Center.X, Center.Y, Control.ClientSize.X, Control.ClientSize.Y, Extra]));
  end;
  Child := Control.FirstChild;
  while Child <> nil do
  begin
    DumpControls(Child, Depth + 1);
    Child := Child.NextSibling;
  end;
end;

type
  TScreenName = record
    Name: string;
    Id: TGameScreenId;
  end;

const
  ScreenNames: array[0..30] of TScreenName = (
      (Name: 'none'; Id: screenNone), (Name: 'mainmenu'; Id: screenMainMenu),
      (Name: 'intro'; Id: screenIntroduction), (Name: 'hangar'; Id: screenHangar),
      (Name: 'planet'; Id: screenPlanet), (Name: 'planetno'; Id: screenPlanetNO),
      (Name: 'quest'; Id: screenPlanetQuest), (Name: 'equipmentshop'; Id: screenEquipmentShop),
      (Name: 'ship'; Id: screenShip), (Name: 'talk'; Id: screenTalk),
      (Name: 'scanner'; Id: screenScanner), (Name: 'government'; Id: screenGovernment),
      (Name: 'starmap'; Id: screenStarMap), (Name: 'film'; Id: screenFilm),
      (Name: 'galaxy'; Id: screenGalaxy), (Name: 'jump'; Id: screenJump),
      (Name: 'ruinstalk'; Id: screenRuinsTalk), (Name: 'arcade'; Id: screenArcadeBattle),
      (Name: 'load'; Id: screenLoad), (Name: 'gamemenu'; Id: screenGameMenu),
      (Name: 'settings'; Id: screenSettings), (Name: 'gameend'; Id: screenGameEnd),
      (Name: 'info'; Id: screenInfo), (Name: 'rewards'; Id: screenRewards),
      (Name: 'newgame'; Id: screenNewGame), (Name: 'goodsshop'; Id: screenGoodsShop),
      (Name: 'rating'; Id: screenRating), (Name: 'selectface'; Id: screenSelectFace),
      (Name: 'journal'; Id: screenJournal), (Name: 'gameload'; Id: screenGameLoad),
      (Name: 'savemanager'; Id: screenSaveManager)
  );

function ScreenName(Id: Integer): string;
var
  I: Integer;
begin
  for I := Low(ScreenNames) to High(ScreenNames) do
    if Ord(ScreenNames[I].Id) = Id then
      Exit(ScreenNames[I].Name);
  Result := IntToStr(Id);
end;

function ScreenIdOf(const Name: string): Integer;
var
  I: Integer;
begin
  for I := Low(ScreenNames) to High(ScreenNames) do
    if SameText(ScreenNames[I].Name, Name) then
      Exit(Ord(ScreenNames[I].Id));
  Result := StrToInt(Name);
end;

// The game waits for the player: no day is being computed, the star map (if open) takes
// orders, not a loading screen, and nothing visible changed for a second.
function GameIdle: Boolean;
var
  StarMap: TObject;
  Signature: string;
  Active: Integer;
begin
  Result := False;
  // A ship that hails the player during the day's film (TShip.OpenPlayerConversation) holds
  // the calculation until the talk is answered.
  if IsTurnCalculationRunning and not TalkOpen then
    Exit;
  // The hyperspace screen waits for the days, except for a hot-seat hand-over's message box
  // ("Ð¥Ð¾Ð´ Ñ€ÐµÐ¹Ð½Ð´Ð¶ÐµÑ€Ð° ...", CoopHotSeat.HotSeatPassTurn) shown over it.
  if (CurrentScreenId in [screenNone, screenLoad, screenFilm, screenJump, screenGameLoad])
      and not ((CurrentScreenId = screenJump) and DialogOpen) then
    Exit;
  if CurrentScreenId = screenStarMap then
  begin
    StarMap := RegisteredScreens[screenStarMap];
    if (StarMap is TfStarMap) and (TfStarMap(StarMap).Mode <> smmOrders) and not DialogOpen then
      Exit;
    // p12-no-wait: its turn has ended, the map waits for the next day.
    if (StarMap is TfStarMap) and TfStarMap(StarMap).WaitsForDay then
      Exit;
  end;
  Active := 0;
  if (Galaxy <> nil) and (GetPlayer <> nil) then
    Active := Galaxy.HumanPlayers.IndexOf(GetPlayer) + 1;
  Signature := Format('%d/%d/%d/%d', [Ord(CurrentScreenId), Active, Ord(DialogOpen), PtrInt(TopLoop)]);
  if Galaxy <> nil then
    Signature := Signature + '/' + IntToStr(Galaxy.CurrentTurn);
  if Signature <> LastSignature then
  begin
    LastSignature := Signature;
    SignatureSince := GetTickCount64;
    Exit;
  end;
  // --coop-test-fast (p8-tests): half a second of a still screen is enough between days.
  if CoopTestFast then
    Result := GetTickCount64 - SignatureSince >= 500
  else
    Result := GetTickCount64 - SignatureSince >= 1000;
end;

// --- values ---------------------------------------------------------------------------------

function HumanAt(const Text: string): TPlayer;
var
  Index: Integer;
begin
  if (Galaxy = nil) or CoopSnapshotLoadPending then
    raise ENoGalaxy.Create('no galaxy');
  // $var: a number set before (e.g. set me human).
  if (Text <> '') and (Text[1] = '$') then
  begin
    if Vars.IndexOfName(LowerCase(Copy(Text, 2, MaxInt))) < 0 then
      raise Exception.CreateFmt('unknown variable %s', [Text]);
    Index := StrToInt(Vars.Values[LowerCase(Copy(Text, 2, MaxInt))]);
  end
  else
    Index := StrToInt(Text);
  if (Index < 1) or (Index > Galaxy.HumanPlayers.Count) then
    raise Exception.CreateFmt('no human %d', [Index]);
  Result := TPlayer(Galaxy.HumanPlayers[Index - 1]);
end;

function EventsAbout(Human: TPlayer): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to Galaxy.GalaxyEvents.Count - 1 do
    if TGalaxyEvent(Galaxy.GalaxyEvents[I]).PlayerId = Human.Id then
      Inc(Result);
end;

// The ship of Human's star nearest to it within Weapon's range, nil if none. Stations
// (TRuins) are left out.
function NearestShipInRange(Human: TPlayer; Weapon: TWeapon): TShip;
var
  I: Integer;
  Ship: TShip;
  Distance, Best: Double;
begin
  Result := nil;
  Best := 0;
  if (Weapon = nil) or not Human.InNormalSpace or (Human.CurrentStar = nil) then
    Exit;
  for I := 0 to Human.CurrentStar.Ships.Count - 1 do
  begin
    Ship := Human.CurrentStar.Ships[I];
    if (Ship = Human) or not Ship.InNormalSpace or (Ship is TRuins) then
      Continue;
    Distance := PointDistance(Human.Position, Ship.Position);
    if (Distance <= Human.GetWeaponActionRange(Weapon)) and ((Result = nil) or (Distance < Best)) then
    begin
      Result := Ship;
      Best := Distance;
    end;
  end;
end;

// A ship near Human (within 500, as the talk's trade wants) that would trade with it: no
// station, human or pirate, its relation to Human at least normal, not in a fight.
function WouldTrade(Human: TPlayer; Ship: TShip): Boolean;
begin
  Result := (Ship <> Human) and Ship.InNormalSpace and not (Ship is TRuins) and not (Ship is TPlayer)
      // A ranger or a transport: their talk offers the trade (TfTalk; a warship's has none), and
      // one with room and money buys the goods: its room as the trade screen counts it
      // (PartnerCargoLimit; p8-tests: a liner with free space but none to spare bought nothing).
      and (Ship.TypeId in [stRanger, stTransport]) and (Ship.PartnerShip <> Human)
      and (Ship.GetCargoFreeSpace - Ship.GetDesiredCargoFreeSpace >= 20) and (Ship.Money >= 1000)
      and not Ship.IsPlayerChameleonEffectiveAgainstSelf
      and (Ship.GetRelationLevelToShip(Human) >= rlNormal)
      and (Ship.EnemyShip = nil) and (Ship.GetCurrentPickupItem = nil)
      and (PointDistanceSquared(Human.Position, Ship.Position) <= 250000 * 0.8);
end;

function TradersNear(Human: TPlayer): Integer;
var
  I: Integer;
begin
  Result := 0;
  if not Human.InNormalSpace or (Human.CurrentStar = nil) then
    Exit;
  for I := 0 to Human.CurrentStar.Ships.Count - 1 do
    if WouldTrade(Human, Human.CurrentStar.Ships[I]) then
      Inc(Result);
end;

function AimedWeapons(Human: TPlayer): Integer;
var
  Slot: Integer;
  Weapon: TWeapon;
begin
  Result := 0;
  for Slot := 0 to 4 do
  begin
    Weapon := Human.FindEquippedItemInSlot(WeaponCategoryItemType, Slot) as TWeapon;
    if (Weapon <> nil) and (Weapon.Target <> nil) then
      Inc(Result);
  end;
end;

function ShipsInWeaponRange(Human: TPlayer): Integer;
var
  I, Slot: Integer;
  Ship: TShip;
  Weapon: TWeapon;
  InRange: Boolean;
begin
  Result := 0;
  if not Human.InNormalSpace or (Human.CurrentStar = nil) then
    Exit;
  for I := 0 to Human.CurrentStar.Ships.Count - 1 do
  begin
    Ship := Human.CurrentStar.Ships[I];
    if (Ship = Human) or not Ship.InNormalSpace or (Ship is TRuins) then
      Continue;
    InRange := False;
    for Slot := 0 to 4 do
    begin
      Weapon := Human.FindEquippedItemInSlot(WeaponCategoryItemType, Slot) as TWeapon;
      if (Weapon <> nil) and (PointDistance(Human.Position, Ship.Position) <= Human.GetWeaponActionRange(Weapon)) then
        InRange := True;
    end;
    if InRange then
      Inc(Result);
  end;
end;

function EquippedItems(Human: TPlayer): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 1 to Human.Inventory.Count - 1 do
    if TEquipment(Human.Inventory[I]).EquippedFlag <> 0 then
      Inc(Result);
end;

// The control of the first visible storage slot of the ship screen that holds a hull.
function StorageItemControl(Hull: Boolean): string;
var
  I, Index: Integer;
  Entry: PStorageEntry;
begin
  if ShipScreen = nil then
    raise Exception.Create('no ship screen');
  for I := 0 to ShipScreen.StorageVisibleCount - 1 do
  begin
    Index := GetPlayer.FindStorageIndexByLocationAndSlot(ShipScreen.GetLocalStorageOwner, ShipScreen.StorageFirstSlot + I);
    if Index < 0 then
      Continue;
    Entry := GetPlayer.StorageEntries[Index];
    if (Entry.Item is THull) = Hull then
      Exit(Format('Storage_%di', [I]));
  end;
  raise Exception.Create('storageclick: nothing of the kind in the visible storage slots');
end;

// The control of the first visible hold slot of the ship screen that shows What (goods, stack,
// item).
function HoldSlotControl(const What: string): string;
var
  I: Integer;
  Entry: TPlayerHoldUnit;
  Found: Boolean;
begin
  if (ShipScreen = nil) or (PlayerHoldEntries = nil) then
    raise Exception.Create('no ship screen');
  for I := 0 to 5 do
  begin
    if ShipScreen.HoldFirstIndex + I >= PlayerHoldEntries.Count then
    begin
      if What = 'empty' then
        Exit(Format('S_%dz', [I]));
      Break;
    end;
    Entry := TPlayerHoldUnit(PlayerHoldEntries[ShipScreen.HoldFirstIndex + I]);
    if What = 'empty' then
      Found := (Entry = nil) or (Entry.Kind = phkEmpty)
    else if What = 'goods' then
      Found := Entry.Kind = phkGoods
    else if What = 'stack' then
      Found := (Entry.Kind = phkEquipment) and (Entry.Item is TCountableItem)
    else if What = 'item' then
      Found := (Entry.Kind in [phkEquipment, phkArtefact]) and not (Entry.Item is TCountableItem)
    else if What = 'module' then
      Found := (Entry.Kind = phkEquipment) and (Entry.Item is TMicroModule)
    else
      raise Exception.CreateFmt('holdclick: goods, stack, item, module or empty, not "%s"', [What]);
    if Found then
      Exit(Format('S_%dz', [I]));
  end;
  raise Exception.CreateFmt('no %s in the visible hold slots', [What]);
end;

// The entries of Human's storage where it is (Units: the units of stacks there and in its hold).
function StoredHere(Human: TPlayer; Units: Boolean): Integer;
var
  Owner: TObject;
  Entry: PStorageEntry;
  I: Integer;
begin
  Result := 0;
  if Human.IsOnPlanet then
    Owner := Human.CurrentPlanet
  else
    Owner := Human.DockedTo;
  if Units then
    for I := 0 to Human.Inventory.Count - 1 do
      if TObject(Human.Inventory[I]) is TCountableItem then
        Inc(Result, TCountableItem(Human.Inventory[I]).StackCount);
  if Owner <> nil then
    for I := 0 to Human.StorageEntries.Count - 1 do
    begin
      Entry := Human.StorageEntries[I];
      if Entry.LocationOwner <> Owner then
        Continue;
      if not Units then
        Inc(Result)
      else if Entry.Item is TCountableItem then
        Inc(Result, TCountableItem(Entry.Item).StackCount);
    end;
end;

function SkillLevels(Human: TShip): Integer;
var
  Skill: TPilotSkill;
begin
  Result := 0;
  for Skill := Low(TPilotSkill) to High(TPilotSkill) do
    Inc(Result, Human.BaseSkills[Skill]);
end;

function HoldGoods(Human: TPlayer): Integer;
var
  Good: TGoodsIndex;
begin
  Result := 0;
  for Good := Low(TGoodsIndex) to High(TGoodsIndex) do
    Inc(Result, Human.CargoGoods[Good].Count);
end;

// Test items get ids of their own, the same on the host's and the client's copy when both make
// them in the same order (a loaded copy's next item id is one ahead of its source's).
var
  TestItemCount: Cardinal;

function NextTestItemId: Cardinal;
begin
  Inc(TestItemCount);
  Result := $40000000 + TestItemCount;
end;

procedure AddProtoplasm(Human: TPlayer; Units: Integer; TestId: Boolean);
var
  Stack: TProtoplasm;
begin
  Stack := TProtoplasm.Create;
  Stack.Init(Units, 0);
  if TestId then
    Stack.Id := NextTestItemId;
  Human.Inventory.Add(Stack);
  Human.RefreshDerivedStats(True);
  LogGameMessage(gllInfo, 'autotest', Format('Protoplasm %d (%d units) for %s', [Stack.Id, Units, string(Human.Name)]));
end;

// The items of the equipment shop where Human is; the screens keep those of the active human's
// place in the shop grid meanwhile.
function ShopItemCount(Human: TPlayer): Integer;
var
  Location: TObject;
  I: Integer;
begin
  Result := 0;
  if Human.IsOnPlanet then
    Location := Human.CurrentPlanet
  else if Human.DockedTo is TRuins then
    Location := Human.DockedTo
  else
    Exit;
  if (TemporaryShopSlots <> nil)
      and ((Pointer(TemporaryShopPlanet) = Pointer(Location)) or (Pointer(TemporaryShopStation) = Pointer(Location))) then
  begin
    for I := 0 to TemporaryShopSlots.Count - 1 do
      if TShopSlot(TemporaryShopSlots[I]).Item <> nil then
        Inc(Result);
  end
  else if Location is TPlanet then
    Result := TPlanet(Location).EquipmentShop.Count
  else
    Result := TRuins(Location).EquipmentShop.Count;
end;

// The slot of the open equipment shop with the cheapest item (not a hull) that the active human
// can pay for and carry, in the columns shown.
function CheapestShopSlot(WeaponOnly: Boolean): TShopSlot;
var
  I, Cost: Integer;
  Slot: TShopSlot;
begin
  Result := nil;
  if TemporaryShopSlots = nil then
    Exit;
  GetPlayer.GetCargoFreeSpace;
  for I := 0 to TemporaryShopSlots.Count - 1 do
  begin
    Slot := TemporaryShopSlots[I];
    if (Slot.Item = nil) or (Slot.Item is THull) or (Slot.SlotImage = nil) or (Slot.GridPoint.X >= ShopVisibleColumnCount) then
      Continue;
    if WeaponOnly and not (Slot.Item is TWeapon) then
      Continue;
    Cost := ShopItemPurchasePrice(Slot.Item);
    if (Cost > GetPlayer.Money) or (Slot.Item.Weight > GetPlayer.CargoFreeSpace) then
      Continue;
    if (Result = nil) or (Cost < ShopItemPurchasePrice(Result.Item)) then
      Result := Slot;
  end;
end;

// A micromodule that can be built into the hull ('hull') or the engine ('engine') of Human,
// into its hold.
procedure AddMicroModule(Human: TPlayer; const Where: string);
var
  Target: TEquipment;
  Module: TMicroModule;
  I: Integer;
begin
  if Where = 'engine' then
    Target := Human.GetEngine
  else
    Target := Human.GetHull;
  if Target = nil then
    raise Exception.CreateFmt('the ranger has no %s', [Where]);
  for I := 0 to High(MicroModuleTemplates) do
    if CanInstallMicroModule(I, Target) then
    begin
      Module := TMicroModule.Create;
      Module.Init(I);
      Module.Id := NextTestItemId;
      Human.Inventory.Add(Module);
      Human.RefreshDerivedStats(True);
      LogGameMessage(gllInfo, 'autotest', Format('Micromodule %d (template %d) for %s', [Module.Id, I, string(Human.Name)]));
      Exit;
    end;
  raise Exception.CreateFmt('no micromodule fits the %s', [Where]);
end;

// A copy of Human's hull into its storage where it is.
procedure StoreHullCopy(Human: TPlayer);
var
  Hull: TItem;
  Buffer: TBufEC;
  Owner: TObject;
  Entry: PStorageEntry;
begin
  if Human.IsOnPlanet then
    Owner := Human.CurrentPlanet
  else if Human.IsDockedToShip then
    Owner := Human.DockedTo
  else
    raise Exception.Create('the ranger has no storage here');
  Buffer := TBufEC.Create;
  try
    Human.GetHull.SaveToBuffer(Buffer);
    Buffer.SetPosition(0);
    Hull := CreateItemByType(t_Hull);
    LoadedSaveVersion := CurrentSaveVersion;
    Hull.LoadFromBuffer(Buffer, Galaxy);
  finally
    Buffer.Free;
  end;
  Hull.Id := NextTestItemId;
  TEquipment(Hull).EquippedFlag := 0;
  // Not AddItemToPlayerStorage: it fills the active player's storage, whoever calls it.
  New(Entry);
  Entry.LocationOwner := Owner;
  Entry.Item := Hull;
  Entry.SlotIndex := Human.FindNextStorageSlot(Owner);
  Human.StorageEntries.Add(Entry);
  LogGameMessage(gllInfo, 'autotest', Format('Hull %d into the storage of %s', [Hull.Id, string(Human.Name)]));
end;

// The same item, with a test id.
function CloneItem(Item: TItem): TItem;
var
  Buffer: TBufEC;
begin
  Buffer := TBufEC.Create;
  try
    Item.SaveToBuffer(Buffer);
    Buffer.SetPosition(0);
    Result := CreateItemByType(Item.ItemType);
    LoadedSaveVersion := CurrentSaveVersion;
    Result.LoadFromBuffer(Buffer, Galaxy);
  finally
    Buffer.Free;
  end;
  Result.Id := NextTestItemId;
  if Result is TEquipment then
    TEquipment(Result).EquippedFlag := 0;
end;

// Human's own tranclucator where it is, nil if none.
function HumanTranclucator(Human: TPlayer): TShip;
var
  I: Integer;
begin
  Result := nil;
  if Human.CurrentStar <> nil then
    for I := 0 to Human.CurrentStar.Ships.Count - 1 do
      if IsHumanTranclucatorHere(Human, Human.CurrentStar.Ships[I]) then
        Exit(Human.CurrentStar.Ships[I]);
end;

procedure AddTranclucator(Human: TPlayer);
var
  Ship: TTranclucator;
  Item: TItem;
  Stack: TProtoplasm;
begin
  if not Human.IsOnPlanet and not Human.IsDockedToShip then
    raise Exception.Create('the ranger is neither landed nor docked');
  Ship := TTranclucator.Create;
  Ship.Id := $50000000 + NextTestItemId - $40000000;
  Ship.TypeId := stTranclucator;
  Ship.OwnerShip := Human;
  Ship.OwnerId := Human.GetHull.OwnerId;
  Ship.CurrentStar := Human.CurrentStar;
  Ship.CurrentStar.Ships.Add(Ship);
  if Human.IsOnPlanet then
    Ship.CurrentPlanet := Human.CurrentPlanet
  else
    Ship.DockedTo := Human.DockedTo;
  Ship.Position := Human.Position;
  Ship.Name := '';
  Ship.GraphDominator := Galaxy.GraphDominatorSurfacesEnabled;
  Ship.TechKnowledge := 8;
  Item := CloneItem(Human.GetHull);
  Ship.Inventory.Add(Item);
  Ship.EquipItem(TEquipment(Item));
  THull(Item).OwnerShip := Ship;
  Ship.RefreshGraphic;
  Item := CloneItem(Human.GetFuelTanks);
  Ship.Inventory.Add(Item);
  Ship.EquipItem(TEquipment(Item));
  Item := CloneItem(Human.GetEngine);
  Ship.Inventory.Add(Item);
  Ship.EquipItem(TEquipment(Item));
  Ship.Inventory.Add(CloneItem(Human.GetEngine));
  Stack := TProtoplasm.Create;
  Stack.Init(10, 0);
  Stack.Id := NextTestItemId;
  Ship.Inventory.Add(Stack);
  Ship.CargoGoods[0].Count := 10;
  Ship.CargoGoods[0].TotalCost := 100;
  Ship.CargoGoods[1].Count := 10;
  Ship.CargoGoods[1].TotalCost := 100;
  Ship.RefreshGraphicSize;
  Ship.RefreshDerivedStats(True);
  Ship.RefreshCurrentStanding;
  LogGameMessage(gllInfo, 'autotest', Format('Tranclucator %d for %s', [Ship.Id, string(Human.Name)]));
end;

procedure AddSatellite(Human: TPlayer);
var
  Satellite: TSatellite;
begin
  Satellite := TSatellite.Create;
  Satellite.InitGenerated(0, Human.GetHull.OwnerId, 12345);
  Satellite.Id := NextTestItemId;
  Human.Inventory.Add(Satellite);
  Human.RefreshDerivedStats(True);
  LogGameMessage(gllInfo, 'autotest', Format('Satellite %d (weight %d) for %s', [Satellite.Id, Satellite.Weight, string(Human.Name)]));
end;

procedure AddPlanetLoot(Human: TPlayer);
var
  Planet: TPlanet;
  Entry: PPlanetSurfaceLootEntry;
  Stack: TProtoplasm;
  X, Y, I: Integer;
  Taken: Boolean;
begin
  if not Human.IsOnPlanet then
    raise Exception.Create('the ranger is not landed');
  Planet := Human.CurrentPlanet;
  if Planet.SurfaceLootEntries = nil then
    Planet.SurfaceLootEntries := TList.Create;
  for Y := 1 to 4 do
    for X := 1 to 8 do
    begin
      Taken := False;
      for I := 0 to Planet.SurfaceLootEntries.Count - 1 do
        if (PPlanetSurfaceLootEntry(Planet.SurfaceLootEntries[I]).GridX = X)
            and (PPlanetSurfaceLootEntry(Planet.SurfaceLootEntries[I]).GridY = Y) then
          Taken := True;
      if Taken then
        Continue;
      Stack := TProtoplasm.Create;
      Stack.Init(4, 0);
      Stack.Id := NextTestItemId;
      New(Entry);
      Entry.GridX := X;
      Entry.GridY := Y;
      Entry.TerrainKind := ptLand;
      Entry.Unavailable := False;
      Entry.SurfaceTileIndex := 0;
      Entry.Item := Stack;
      Planet.SurfaceLootEntries.Add(Entry);
      LogGameMessage(gllInfo, 'autotest', Format('Protoplasm %d found at %d,%d', [Stack.Id, X, Y]));
      Exit;
    end;
  raise Exception.Create('no free cell for the loot');
end;

// Items found on the planet where Human is landed that it can pick up.
function PlanetLootCount(Human: TPlayer): Integer;
var
  I: Integer;
  Entry: PPlanetSurfaceLootEntry;
  Planet: TPlanet;
begin
  Result := 0;
  if not Human.IsOnPlanet or (Human.CurrentPlanet.SurfaceLootEntries = nil) then
    Exit;
  Planet := Human.CurrentPlanet;
  for I := 0 to Planet.SurfaceLootEntries.Count - 1 do
  begin
    Entry := Planet.SurfaceLootEntries[I];
    if not Entry.Unavailable
        and (((Entry.TerrainKind = ptWater) and (Planet.WaterExplored >= Entry.SurfaceTileIndex))
            or ((Entry.TerrainKind = ptLand) and (Planet.LandExplored >= Entry.SurfaceTileIndex))
            or ((Entry.TerrainKind = ptHill) and (Planet.HillExplored >= Entry.SurfaceTileIndex))) then
      Inc(Result);
  end;
end;

// The hangar's slot control that shows the active human's tranclucator.
function HangarTranclucatorControl: string;
var
  I: Integer;
  Ship: TShip;
begin
  Ship := HumanTranclucator(GetPlayer);
  if Ship = nil then
    raise Exception.Create('the ranger has no tranclucator here');
  for I := Low(HangarScreen.ShipSlots) to High(HangarScreen.ShipSlots) do
    if HangarScreen.ShipSlots[I].ShipId = Ship.Id then
      Exit('Ship' + IntToStr(I));
  Result := '';
end;

// Items of Human (ship and artefacts) with a micromodule built in.
function ModulesBuiltIn(Human: TPlayer): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to Human.Inventory.Count - 1 do
    if (TObject(Human.Inventory[I]) is TEquipment) and (TEquipment(Human.Inventory[I]).MicroModuleIndex > 0)
        and not (TObject(Human.Inventory[I]) is TMicroModule) then
      Inc(Result);
  for I := 0 to Human.Artefacts.Count - 1 do
    if TEquipment(Human.Artefacts[I]).MicroModuleIndex > 0 then
      Inc(Result);
end;

// Diseases the captain has now (not stimulants).
function CountDiseases(Human: TPlayer): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 1 to 12 do
    if Human.CaptainHealth[TCaptainHealthEffect(I)].Progress <> 0 then
      Inc(Result);
end;

// questnews: the galaxy news in Human's messages that name (highlighted, as the news do) the
// planet of a government quest any human has or had.
// Galaxy news in Human's messages naming a human (highlighted, as <Player> puts it): Human itself
// (Own), or another human (not Own).
function NamedNewsCount(Human: TPlayer; Own: Boolean): Integer;
var
  I: Integer;
  Other: TPlayer;
  Entry: TMessagePlayer;
begin
  Result := 0;
  Entry := PlayerMessageBox(Human).First;
  while Entry <> nil do
  begin
    if Entry.Kind = pmGalaxyNews then
      for I := 0 to Galaxy.HumanPlayers.Count - 1 do
      begin
        Other := TPlayer(Galaxy.HumanPlayers[I]);
        if ((Other = Human) = Own) and (Pos(TextHighlightColorTag + Other.Name + EndColorTag, Entry.Text) > 0) then
        begin
          Inc(Result);
          Break;
        end;
      end;
    Entry := Entry.Next;
  end;
end;

function QuestNewsCount(Human: TPlayer): Integer;
var
  I, J: Integer;
  Other: TPlayer;
  Names: TStringList;
  Entry: TMessagePlayer;
  Needle, Text: WideString;

  procedure AddPlanet(Planet: TPlanet);
  begin
    if (Planet <> nil) and (Names.IndexOf(UTF8Encode(Planet.Name)) < 0) then
      Names.Add(UTF8Encode(Planet.Name));
  end;

begin
  Result := 0;
  Names := TStringList.Create;
  try
    for I := 0 to Galaxy.HumanPlayers.Count - 1 do
    begin
      Other := TPlayer(Galaxy.HumanPlayers[I]);
      for J := 0 to Other.Quests.Count - 1 do
        AddPlanet(PQuest(Other.Quests[J]).Planet);
      for J := 0 to Other.OldQuests.Count - 1 do
        AddPlanet(PPlayerOldQuest(Other.OldQuests[J]).Planet);
    end;
    Entry := PlayerMessageBox(Human).First;
    while Entry <> nil do
    begin
      if Entry.Kind = pmGalaxyNews then
        for J := 0 to Names.Count - 1 do
        begin
          Needle := TextHighlightColorTag + UTF8Decode(Names[J]) + EndColorTag;
          Text := Entry.Text;
          if Pos(Needle, Text) > 0 then
          begin
            Inc(Result);
            Break;
          end;
        end;
      Entry := Entry.Next;
    end;
  finally
    Names.Free;
  end;
end;

// cheat govquest: Human takes, as from a government (TakeGovernmentQuest), the quest to guard
// its star's ships for Days days, from the government 'land gov' lands at (the first landable one of
// the coalition in its star).
procedure GiveDefendSystemQuest(Human: TPlayer; Days: Integer);
var
  I: Integer;
  Offer: TQuest;
  Planet: TPlanet;
  Active: TPlayer;
begin
  Planet := nil;
  for I := 0 to Human.CurrentStar.Planets.Count - 1 do
    if (TPlanet(Human.CurrentStar.Planets[I]).OwnerId in [oiMaloc..oiGaal])
        and not TPlanet(Human.CurrentStar.Planets[I]).NoLanding then
    begin
      Planet := Human.CurrentStar.Planets[I];
      Break;
    end;
  if Planet = nil then
    raise Exception.CreateFmt('no inhabited planet in the star of %s', [Human.Name]);
  FillChar(Offer, SizeOf(Offer), 0);
  Offer.QuestType := qtDefendSystem;
  Offer.Planet := Planet;
  Offer.ObjectiveTarget := Human.CurrentStar;
  Offer.DeadlineTurn := Galaxy.CurrentTurn + Days;
  Offer.RewardMoney := 1000;
  Active := GetPlayer;
  SetActivePlayer(Human);
  try
    TakeGovernmentQuest(Offer);
  finally
    SetActivePlayer(Active);
  end;
  TestLogW(WideFormat('  %s guards %s for %s until day %d', [Human.Name, Human.CurrentStar.Name, Planet.Name,
      Offer.DeadlineTurn]));
end;

// Days to the deadline of the first quest that fails on its day (a letter, a kill, a text quest
// not done yet); -1000 without one.
function DeadlineDaysLeft(Human: TPlayer): Integer;
var
  I: Integer;
  Quest: PQuest;
begin
  for I := 0 to Human.Quests.Count - 1 do
  begin
    Quest := Human.Quests[I];
    if (Quest.QuestType in [qtSendLetter, qtKillShip, qtPlanetQuest]) and not Quest.Successful then
      Exit(Quest.DeadlineTurn - Galaxy.CurrentTurn);
  end;
  Result := -1000;
end;

// cheat deadline: every quest of Human that fails on its day ends Days from now.
procedure SetQuestDeadlines(Human: TPlayer; Days: Integer);
var
  I: Integer;
  Quest: PQuest;
begin
  for I := 0 to Human.Quests.Count - 1 do
  begin
    Quest := Human.Quests[I];
    if (Quest.QuestType in [qtSendLetter, qtKillShip, qtPlanetQuest]) and not Quest.Successful then
      Quest.DeadlineTurn := Galaxy.CurrentTurn + Days;
  end;
end;

// cheat scriptend: as TGalaxy frees a script that has ended.
procedure EndHumanScript(const Name: string; Human: TPlayer);
var
  I, J: Integer;
  Script: TScript;
begin
  // A server computes its next day ahead.
  if IsTurnCalculationRunning then
    WaitForTurnCalculation;
  for I := 0 to Galaxy.Scripts.Count - 1 do
  begin
    Script := TScript(Galaxy.Scripts[I]);
    if (Script.CoopOwner <> Human) or (Pos(LowerCase(Name), LowerCase(string(Script.ScriptFileName))) = 0) then
      Continue;
    // The game ends a script once no ship is bound to it.
    Script.ClearShipBindings;
    Galaxy.Scripts.Delete(I);
    Script.Free;
    for J := 0 to ScriptTemplates.Count - 1 do
      if TScriptTemplUnit(ScriptTemplates[J]).ActiveScriptIndex = I then
        TScriptTemplUnit(ScriptTemplates[J]).ActiveScriptIndex := -1
      else if TScriptTemplUnit(ScriptTemplates[J]).ActiveScriptIndex > I then
        Dec(TScriptTemplUnit(ScriptTemplates[J]).ActiveScriptIndex);
    LogGameMessage(gllInfo, 'autotest', WideFormat('Script %d %s of %s ended', [I, WideString(Name), Human.Name]));
    Exit;
  end;
  raise Exception.CreateFmt('no script %s of that human', [Name]);
end;

// cheat dominate: the Klissans take Human's star as TStar's day does (no news, no ships): its
// inhabited planets are theirs until the star's next day gives them back.
procedure DominateHumanStar(Human: TPlayer);
var
  I: Integer;
  Planet: TPlanet;
  Star: TStar;
begin
  Star := Human.CurrentStar;
  if Star = nil then
    raise Exception.Create('the human is in no star');
  for I := 0 to Star.Planets.Count - 1 do
  begin
    Planet := Star.Planets[I];
    if Planet.OwnerId <> oiUninhabited then
    begin
      Planet.OwnerId := oiDominator;
      Planet.UpdateOwnerFlags;
    end;
  end;
  if Star.ControlFaction <> sfDominators then
  begin
    Star.PreviousControlFaction := Star.ControlFaction;
    Star.ControlFaction := sfDominators;
  end;
  LogGameMessage(gllInfo, 'autotest', WideFormat('The Klissans take %s', [Star.Name]));
end;

function HumanField(const Field: string; Human: TPlayer): Int64;
var
  Ship: TShip;
  Good: TGoodsIndex;
  I: Integer;
  Skill: TPilotSkill;
begin
  if Field = 'money' then
    Result := Human.Money
  else if Field = 'race' then
    Result := Ord(Human.PilotRace)
  else if Field = 'career' then
    Result := Ord(Human.PreferredCareer)
  else if Field = 'pirateclan' then
    Result := Ord(Human.PirateClanReal)
  else if Field = 'piraterank' then
    Result := Human.PirateRank
  else if Field = 'ended' then
  begin
    if Human.CoopEnded then
      Result := Human.CoopEndReason
    else
      Result := 0;
  end
  else if Field = 'cargo' then
    Result := Human.GetCargoFreeSpace
  else if Field = 'items' then
    Result := Human.Inventory.Count
  else if Field = 'exp' then
    Result := Human.TotalExperience
  else if Field = 'rank' then
    Result := Human.Rank
  else if Field = 'place' then
    Result := Human.PlaceInRating
  else if Field = 'messages' then
    Result := CountPersistentPlayerMessagesFor(Human)
  else if Field = 'events' then
    Result := EventsAbout(Human)
  else if Field = 'quests' then
    Result := Human.Quests.Count
  else if Field = 'questsdone' then
  begin
    // Its quests done and not yet turned in (a defence held to its day, a ship killed).
    Result := 0;
    for I := 0 to Human.Quests.Count - 1 do
      if PQuest(Human.Quests[I]).Successful then
        Inc(Result);
  end
  else if Field = 'questnews' then
    Result := QuestNewsCount(Human)
  else if Field = 'ownnews' then
    Result := NamedNewsCount(Human, True)
  else if Field = 'othernews' then
    Result := NamedNewsCount(Human, False)
  else if Field = 'questplanet' then
  begin
    // The id of the planet of its first text quest, 0 if none.
    Result := 0;
    for I := 0 to Human.Quests.Count - 1 do
      if (PQuest(Human.Quests[I]).QuestType = qtPlanetQuest) and (PQuest(Human.Quests[I]).ObjectiveTarget is TPlanet) then
      begin
        Result := TPlanet(PQuest(Human.Quests[I]).ObjectiveTarget).Id;
        Break;
      end;
  end
  else if Field = 'journal' then
    Result := Human.JournalRecords.Count
  else if Field = 'news' then
    Result := Human.NewsEntries.Count
  else if Field = 'star' then
  begin
    Result := 0;
    if Human.CurrentStar <> nil then
      Result := Human.CurrentStar.Id;
  end
  else if Field = 'docked' then
    Result := Ord(not Human.InNormalSpace)
  else if Field = 'hyper' then
    Result := Ord(Human.InHyperspace)
  else if Field = 'debt' then
    Result := Human.TimeDebt
  else if Field = 'free' then
    Result := Human.GetCargoFreeSpace
  else if Field = 'capsule' then
    Result := Human.CapsuleDay
  else if Field = 'hails' then
    Result := Length(Human.CoopHails)
  else if Field = 'capsuledue' then
    Result := Ord(Human.CapsuleDue)
  else if Field = 'carrier' then
    Result := Galaxy.HumanPlayers.IndexOf(Human.CapsuleCarrier) + 1
  else if Field = 'inrange' then
    Result := ShipsInWeaponRange(Human)
  else if Field = 'bosskills' then
    Result := Human.DominatorKillsByType[ktBoss]
  else if Field = 'holekills' then
    Result := Human.BlackHoleKillCount
  else if Field = 'interron' then
    // 1 in the Terron's star.
    Result := Ord((TerronShip <> nil) and (Human.CurrentStar <> nil) and (TerronShip.CurrentStar = Human.CurrentStar))
  else if Field = 'traders' then
    Result := TradersNear(Human)
  else if Field = 'planet' then
  begin
    Result := 0;
    if Human.CurrentPlanet <> nil then
      Result := Human.CurrentPlanet.Id;
  end
  else if Field = 'hull' then
    Result := Human.GetHull.HullPoints
  else if Field = 'fuel' then
  begin
    Result := 0;
    if Human.GetFuelTanks <> nil then
      Result := Human.GetFuelTanks.Fuel;
  end
  else if Field = 'equipped' then
    Result := EquippedItems(Human)
  else if Field = 'artefacts' then
    Result := Human.Artefacts.Count
  else if Field = 'shop' then
    Result := ShopItemCount(Human)
  else if Field = 'stored' then
    Result := StoredHere(Human, False)
  else if Field = 'units' then
    Result := StoredHere(Human, True)
  else if Field = 'goods' then
    Result := HoldGoods(Human)
  else if Field = 'skills' then
    Result := SkillLevels(Human)
  // p9-room: the portrait, the base skills as digits (accuracy first), the kinds of the starting
  // items stored anywhere (bit n: item type 43 + n, the new game screen's choice n + 1).
  else if Field = 'face' then
    Result := Human.PortraitFaceId
  else if Field = 'bskills' then
  begin
    Result := 0;
    for Skill := Low(TPilotSkill) to High(TPilotSkill) do
      Result := Result * 10 + Human.BaseSkills[Skill];
  end
  else if Field = 'storedmask' then
  begin
    Result := 0;
    for I := 0 to Human.StorageEntries.Count - 1 do
      if (PStorageEntry(Human.StorageEntries[I]).Item is TItem)
          and (Ord(TItem(PStorageEntry(Human.StorageEntries[I]).Item).ItemType) in [43..54]) then
        Result := Result or (1 shl (Ord(TItem(PStorageEntry(Human.StorageEntries[I]).Item).ItemType) - 43));
  end
  else if Field = 'freeexp' then
    Result := Human.FreeExperience
  else if Field = 'config' then
    Result := Human.SelectedEquipmentConfiguration
  else if Field = 'floating' then
    Result := Human.CurrentStar.Items.Count
  else if Field = 'hullid' then
    Result := Human.GetHull.Id
  else if Field = 'modules' then
    Result := ModulesBuiltIn(Human)
  else if Field = 'satellites' then
    Result := Human.Satellites.Count
  else if Field = 'loot' then
    Result := PlanetLootCount(Human)
  else if (Field = 'tranc') or (Field = 'trancgoods') or (Field = 'trancskills') then
  begin
    Result := 0;
    Ship := HumanTranclucator(Human);
    if Ship <> nil then
      if Field = 'tranc' then
        Result := Ship.Inventory.Count + Ship.Artefacts.Count
      else if Field = 'trancskills' then
        Result := SkillLevels(Ship)
      else
        for Good := Low(TGoodsIndex) to High(TGoodsIndex) do
          Inc(Result, Ship.CargoGoods[Good].Count);
  end
  else if Field = 'relation' then
  begin
    Result := -1;
    if Human.CurrentPlanet <> nil then
      Result := Human.CurrentPlanet.RelationToShip(Human);
  end
  else if Field = 'battles' then
    Result := Length(Human.PlanetBattleHistory)
  else if Field = 'nobattles' then
    Result := Ord(Human.DeclinePlanetBattleOffers)
  else if Field = 'wins' then
    Result := Human.PlanetBattles
  else if Field = 'closed' then
    Result := Human.OldQuests.Count
  else if Field = 'deadline' then
    Result := DeadlineDaysLeft(Human)
  else if Field = 'dockdays' then
    Result := Human.ConsecutiveDockedDays
  else if Field = 'dominated' then
  begin
    Result := 0;
    if (Human.CurrentPlanet <> nil) and (Human.CurrentPlanet.OwnerId = oiDominator) then
      Result := 1;
  end
  else if Field = 'prison' then
    Result := Ord(Human.InPrison)
  else if Field = 'station' then
  begin
    Result := 0;
    if Human.IsDockedToShip then
      Result := Human.DockedTo.Id;
  end
  else if Field = 'nodes' then
    Result := Human.BaseNodes
  else if Field = 'carried' then
    Result := Human.GetCarriedNodeCount
  else if Field = 'loan' then
    Result := Human.DebtAmount
  else if Field = 'deposit' then
    Result := Human.DepositAmount
  else if Field = 'policy' then
    Result := Human.MedicalPolicyTicks
  else if Field = 'stimulants' then
    Result := Human.CountActiveStimulants
  else if Field = 'diseases' then
    Result := CountDiseases(Human)
  else if Field = 'hook' then
  begin
    Result := 0;
    if Human.IsEquipmentUsable(Human.GetCargoHook) then
      Result := Human.GetCargoHookRange;
  end
  else if Field = 'order' then
    Result := Ord(Human.Order)
  else if Field = 'dist' then
  begin
    if Human.OrderTarget is TPlanet then
      Result := Round(PointDistance(Human.Position, TPlanet(Human.OrderTarget).GetPosition))
    else if Human.OrderTarget is TShip then
      Result := Round(PointDistance(Human.Position, TShip(Human.OrderTarget).Position))
    else
      Result := Round(PointDistance(Human.Position, Human.OrderDestination));
  end
  else if Field = 'aimed' then
    Result := AimedWeapons(Human)
  else if Field = 'pickups' then
  begin
    Result := 0;
    if Human.PickupTargets <> nil then
      Result := Human.PickupTargets.Count;
  end
  else if Field = 'target' then
  begin
    Result := 0;
    if Human.OrderTarget is TPlanet then
      Result := TPlanet(Human.OrderTarget).Id
    else if Human.OrderTarget is TShip then
      Result := TShip(Human.OrderTarget).Id
    else if Human.OrderTarget is TStar then
      Result := TStar(Human.OrderTarget).Id;
  end
  else
    raise Exception.CreateFmt('unknown field "%s"', [Field]);
end;

function IsHumanField(const Field: string): Boolean;
begin
  Result := (Field = 'order') or (Field = 'hook') or (Field = 'dist') or (Field = 'aimed') or (Field = 'pickups') or (Field = 'money') or (Field = 'race') or (Field = 'career') or (Field = 'pirateclan') or (Field = 'piraterank') or (Field = 'ended') or (Field = 'cargo') or (Field = 'items') or (Field = 'exp') or (Field = 'rank')
      or (Field = 'place') or (Field = 'messages') or (Field = 'events') or (Field = 'quests') or (Field = 'questsdone') or (Field = 'questnews') or (Field = 'ownnews') or (Field = 'othernews') or (Field = 'questplanet')
      or (Field = 'journal') or (Field = 'news') or (Field = 'star') or (Field = 'docked') or (Field = 'debt') or (Field = 'capsule')
      or (Field = 'capsuledue') or (Field = 'carrier') or (Field = 'hails')
      or (Field = 'planet') or (Field = 'target') or (Field = 'inrange') or (Field = 'traders') or (Field = 'hull') or (Field = 'fuel')
      or (Field = 'equipped') or (Field = 'artefacts') or (Field = 'shop')
      or (Field = 'stored') or (Field = 'units') or (Field = 'goods') or (Field = 'skills') or (Field = 'freeexp')
      or (Field = 'face') or (Field = 'bskills') or (Field = 'storedmask')
      or (Field = 'hullid') or (Field = 'modules') or (Field = 'config') or (Field = 'floating')
      or (Field = 'satellites') or (Field = 'loot') or (Field = 'tranc') or (Field = 'trancgoods') or (Field = 'trancskills')
      or (Field = 'relation') or (Field = 'battles') or (Field = 'nobattles') or (Field = 'wins') or (Field = 'hyper') or (Field = 'free') or (Field = 'closed') or (Field = 'prison')
      or (Field = 'station') or (Field = 'nodes') or (Field = 'carried') or (Field = 'loan') or (Field = 'deposit')
      or (Field = 'policy') or (Field = 'stimulants') or (Field = 'diseases')
      or (Field = 'deadline') or (Field = 'dockdays') or (Field = 'dominated') or (Field = 'interron')
      or (Field = 'bosskills') or (Field = 'holekills');
end;

// Reads one value from Words starting at Index (a human field takes two words).
// The digits of a label on the screen (tags skipped), e.g. label:PM_Money.
function LabelNumber(const Name: string): Int64;
var
  Control: TObjectGI;
  Text: UnicodeString;
  Digits: string;
  I: Integer;
  InTag: Boolean;
begin
  Control := FindControl(Name);
  if not (Control is TLabelGI) then
    raise Exception.CreateFmt('no label %s on the screen', [Name]);
  Text := TLabelGI(Control).GetText;
  Digits := '';
  InTag := False;
  for I := 1 to Length(Text) do
    if Text[I] = '<' then
      InTag := True
    else if Text[I] = '>' then
      InTag := False
    else if not InTag and (Text[I] >= '0') and (Text[I] <= '9') then
      Digits := Digits + Char(Ord(Text[I]));
  if Digits = '' then
    raise Exception.CreateFmt('label %s has no number', [Name]);
  Result := StrToInt64(Digits);
end;

// --- the active human's star -------------------------------------------------------------

// The scripts' dialogues at the government of Planet (every planet: nil).
function ScriptDialogueCount(Planet: TPlanet): Integer;
var
  I, J, K: Integer;
  Script: TScript;
  Star: TScriptStar;
begin
  Result := 0;
  for I := 0 to Galaxy.Scripts.Count - 1 do
  begin
    Script := Galaxy.Scripts[I];
    for J := 0 to Script.Stars.Count - 1 do
    begin
      Star := Script.Stars[J];
      for K := 0 to High(Star.Planets) do
        if (Star.Planets[K].Planet <> nil) and (Star.Planets[K].DialogChoiceText <> '')
            and ((Planet = nil) or (Star.Planets[K].Planet = Planet)) then
          Inc(Result);
    end;
  end;
end;

// The first station of the kind (rc, pb, wb, sb, bk, mc, cb) in the active human's star.
function StarStation(const Kind: string): TShip;
var
  I: Integer;
  Wanted: TShipType;
  Ship: TShip;
begin
  Result := nil;
  if Kind = 'rc' then Wanted := rstRangerCenter
  else if Kind = 'pb' then Wanted := rstPirateBase
  else if Kind = 'wb' then Wanted := rstMilitaryBase
  else if Kind = 'sb' then Wanted := rstScienceBase
  else if Kind = 'bk' then Wanted := rstBusinessCenter
  else if Kind = 'mc' then Wanted := rstMedicalBase
  else if Kind = 'cb' then Wanted := rstDominion
  else
    raise Exception.CreateFmt('unknown station kind %s (rc, pb, wb, sb, bk, mc, cb)', [Kind]);
  for I := 0 to GetPlayer.CurrentStar.Ships.Count - 1 do
  begin
    Ship := GetPlayer.CurrentStar.Ships[I];
    if (Ship is TRuins) and (Ship.TypeId = Wanted) then
      Exit(Ship);
  end;
end;

function StarPlanet(const Which: string): TPlanet;
var
  Star: TStar;
  I: Integer;
begin
  Result := nil;
  Star := GetPlayer.CurrentStar;
  if Star = nil then
    Exit;
  I := StrToIntDef(Which, 0);
  if (I >= 1) and (I <= Star.Planets.Count) then
    Exit(TPlanet(Star.Planets[I - 1]));
  // 'empty': the first uninhabited planet.
  if LowerCase(Which) = 'empty' then
    for I := 0 to Star.Planets.Count - 1 do
      if TPlanet(Star.Planets[I]).OwnerId = oiUninhabited then
        Exit(TPlanet(Star.Planets[I]));
  // 'gov': the first planet of the coalition that can be landed on (a government).
  if LowerCase(Which) = 'gov' then
    for I := 0 to Star.Planets.Count - 1 do
      if (TPlanet(Star.Planets[I]).OwnerId in [oiMaloc..oiGaal]) and not TPlanet(Star.Planets[I]).NoLanding then
        Exit(TPlanet(Star.Planets[I]));
  // 'far': the landable planet farthest from the human (a flight of many days).
  if LowerCase(Which) = 'far' then
  begin
    for I := 0 to Star.Planets.Count - 1 do
      if not TPlanet(Star.Planets[I]).NoLanding
          and ((Result = nil) or (PointDistanceSquared(GetPlayer.Position, TPlanet(Star.Planets[I]).GetPosition)
              > PointDistanceSquared(GetPlayer.Position, Result.GetPosition))) then
        Result := TPlanet(Star.Planets[I]);
    Exit;
  end;
  // 'quest': the planet of the human's text quest (qtPlanetQuest) in this star.
  if LowerCase(Which) = 'quest' then
  begin
    for I := 0 to GetPlayer.Quests.Count - 1 do
      if (PQuest(GetPlayer.Quests[I]).QuestType = qtPlanetQuest)
          and (PQuest(GetPlayer.Quests[I]).ObjectiveTarget is TPlanet)
          and (TPlanet(PQuest(GetPlayer.Quests[I]).ObjectiveTarget).CurrentStar = Star) then
        Exit(TPlanet(PQuest(GetPlayer.Quests[I]).ObjectiveTarget));
    Exit;
  end;
  // 'script': the first planet whose government a script has a dialogue at.
  if LowerCase(Which) = 'script' then
    for I := 0 to Star.Planets.Count - 1 do
      if (ScriptDialogueCount(TPlanet(Star.Planets[I])) > 0) and not TPlanet(Star.Planets[I]).NoLanding then
        Exit(TPlanet(Star.Planets[I]));
  for I := 0 to Star.Planets.Count - 1 do
    if WideSameText(TPlanet(Star.Planets[I]).Name, UTF8Decode(Which)) then
      Exit(TPlanet(Star.Planets[I]));
end;

procedure LogTeamJournal;
var
  I: Integer;
  Entry: TTeamJournalEntry;
  Leader: UnicodeString;
begin
  if Galaxy = nil then
    raise Exception.Create('no galaxy');
  TestLog(Format('%d team journal records', [Galaxy.CoopTeamJournal.Count]));
  for I := 0 to Galaxy.CoopTeamJournal.Count - 1 do
  begin
    Entry := TTeamJournalEntry(Galaxy.CoopTeamJournal[I]);
    Leader := '';
    if Entry.Leader is TPlayer then
      Leader := TPlayer(Entry.Leader).Name;
    TestLogW(UnicodeString(Format('  %d. ', [I + 1])) + Entry.Template + ', ' + Leader + ', day '
        + UnicodeString(IntToStr(Entry.Turn)) + ', ' + Entry.Place + ':');
    TestLogW('    ' + UnicodeStringReplace(Entry.Text, #13#10, ' | ', [rfReplaceAll]));
  end;
end;

procedure LogScripts;
var
  I, J, K: Integer;
  Template: TScriptTemplUnit;
  Script: TScript;
  Star: TScriptStar;
begin
  for I := 0 to ScriptTemplates.Count - 1 do
  begin
    Template := TScriptTemplUnit(ScriptTemplates[I]);
    TestLogW(UnicodeString(Format('  template %d ', [I])) + Template.Name
        + UnicodeString(Format(' uses %d active %d', [Template.UseCount, Template.ActiveScriptIndex])));
  end;
  for I := 0 to Galaxy.Scripts.Count - 1 do
  begin
    Script := Galaxy.Scripts[I];
    TestLogW(UnicodeString(Format('  script %d ', [I])) + Script.ScriptFileName
        + UnicodeString(Format(' dialogs %d', [Script.Dialogs.Count])));
    for J := 0 to Script.Stars.Count - 1 do
    begin
      Star := Script.Stars[J];
      for K := 0 to High(Star.Planets) do
        if (Star.Planets[K].Planet <> nil) and (Star.Planets[K].DialogChoiceText <> '') then
          TestLogW('    dialogue at ' + Star.Planets[K].Planet.Name + ': ' + Star.Planets[K].DialogChoiceText);
    end;
  end;
end;

// Which dialogues of the scripts would start now for the active human: runs every dialogue's
// code (which may change the scripts' state).
procedure LogStartingDialogues;
var
  I, J: Integer;
  Script: TScript;
begin
  for I := 0 to Galaxy.Scripts.Count - 1 do
  begin
    Script := Galaxy.Scripts[I];
    for J := 0 to Script.Dialogs.Count - 1 do
    begin
      ScriptDialogIndex := -1;
      try
        Script.CallDialog(J);
      except
        on E: Exception do
          TestLogW('  ' + Script.ScriptFileName + '.' + TScriptDialog(Script.Dialogs[J]).Name + ' failed: ' + UnicodeString(E.Message));
      end;
      if ScriptDialogIndex >= 0 then
        TestLogW('  ' + Script.ScriptFileName + '.' + TScriptDialog(Script.Dialogs[J]).Name
            + UnicodeString(Format(' (dialogue %d) starts message %d', [J, ScriptDialogIndex])));
    end;
  end;
  ScriptDialogIndex := -1;
end;

// The integer variable VarName of the running script ScriptName ("<name>[@<human>]"): of the
// script's instance of that human (1..) or, without @, of the active player (a per-human script,
// DECISIONS.md 2026-12-08: each human has one). A variable shared with other scripts (another
// script declares it, e.g. request_dialog, or MS_Begin_FirstOk) comes from that human's set.
function FindScriptVar(const ScriptName, VarName: string; out Script: TScript): TVarEC;
var
  I, At, Number: Integer;
  Name: string;
  Human: TObject;
  Bank: TVarArrayEC;
begin
  Name := ScriptName;
  Human := GetPlayer;
  At := Pos('@', Name);
  if At > 0 then
  begin
    Number := StrToInt(Copy(Name, At + 1, MaxInt));
    if (Number < 1) or (Number > Galaxy.HumanPlayers.Count) then
      raise Exception.CreateFmt('%s: no human %d', [ScriptName, Number]);
    Human := Galaxy.HumanPlayers[Number - 1];
    Name := Copy(Name, 1, At - 1);
  end;
  for I := 0 to Galaxy.Scripts.Count - 1 do
  begin
    Script := Galaxy.Scripts[I];
    if Pos(LowerCase(Name), LowerCase(string(Script.ScriptFileName))) = 0 then
      Continue;
    if CoopPerHumanScript(Script.ScriptFileName) and (Script.CoopOwner <> nil)
        and (Script.CoopOwner <> Human) then
      Continue;
    Result := Script.InitCode.LocalVar.GetVarNE(WideString(VarName));
    if Result = nil then
    begin
      Bank := TVarArrayEC(TPlayer(Human).CoopScriptVars);
      if (Human <> CoopVarsHolder) and (Bank <> nil) and CoopPerHumanVariable(WideString(VarName)) then
        Result := Bank.GetVarNE(WideString(VarName))
      else
        Result := SharedScriptVariables.GetVarNE(WideString(VarName));
    end;
    if Result = nil then
      raise Exception.CreateFmt('script %s has no variable %s', [ScriptName, VarName]);
    Exit;
  end;
  raise Exception.CreateFmt('no running script %s', [ScriptName]);
end;

// scriptitem:<script>.<item>: the number (1..) of the human that has the running script's quest
// item (LinkItemToScript) in its ship or storage, 0 if it lies elsewhere, -1 if it does not exist.
function ScriptItemHolderNumber(const Which: string): Integer;
var
  I, Dot: Integer;
  Script: TScript;
  ScriptItem: TScriptItem;
begin
  Dot := Pos('.', Which);
  if Dot = 0 then
    raise Exception.CreateFmt('scriptitem:%s: <script>.<item> expected', [Which]);
  for I := 0 to Galaxy.Scripts.Count - 1 do
  begin
    Script := Galaxy.Scripts[I];
    if Pos(LowerCase(Copy(Which, 1, Dot - 1)), LowerCase(string(Script.ScriptFileName))) = 0 then
      Continue;
    ScriptItem := Script.GetItem(WideString(Copy(Which, Dot + 1, MaxInt)));
    if ScriptItem = nil then
      raise Exception.CreateFmt('script %s has no item %s', [Script.ScriptFileName, Copy(Which, Dot + 1, MaxInt)]);
    if ScriptItem.Item = nil then
      Exit(-1);
    Exit(Galaxy.HumanPlayers.IndexOf(HumanHoldingItem(ScriptItem.Item)) + 1);
  end;
  raise Exception.CreateFmt('no running script %s', [Copy(Which, 1, Dot - 1)]);
end;

// The team journal's records: all (teamlog), of a script (teamlog:<text in its name>) or of a
// human's talks (teamlogby:<n>).
function TeamLogCount(const Word: string): Integer;
var
  I, Number: Integer;
  Entry: TTeamJournalEntry;
begin
  Result := 0;
  Number := 0;
  if Copy(Word, 1, 10) = 'teamlogby:' then
    Number := StrToInt(Copy(Word, 11, MaxInt));
  for I := 0 to Galaxy.CoopTeamJournal.Count - 1 do
  begin
    Entry := TTeamJournalEntry(Galaxy.CoopTeamJournal[I]);
    if (Copy(Word, 1, 8) = 'teamlog:')
        and (Pos(Copy(Word, 9, MaxInt), LowerCase(string(Entry.Template))) = 0) then
      Continue;
    if (Number > 0) and (Galaxy.HumanPlayers.IndexOf(Entry.Leader) + 1 <> Number) then
      Continue;
    Inc(Result);
  end;
end;

// The number of the first human (join order) with the highest value of the nomination Key (trader,
// piratehunter, ..., CoopNominationKeys), 0 if all have 0.
function NomineeNumber(const Key: string): Integer;
var
  Kind, I: Integer;
  Best, Value: Int64;
begin
  Kind := -1;
  for I := 0 to CoopNominationCount - 1 do
    if LowerCase(CoopNominationKeys[I]) = LowerCase(Key) then
      Kind := I;
  if Kind < 0 then
    raise Exception.CreateFmt('no nomination %s', [Key]);
  Result := 0;
  Best := 0;
  for I := 0 to Galaxy.HumanPlayers.Count - 1 do
  begin
    Value := CoopNominationValue(Kind, TObject(Galaxy.HumanPlayers[I]));
    if Value > Best then
    begin
      Best := Value;
      Result := I + 1;
    end;
  end;
end;

// achieved:<KEY> or achievement:<KEY> of this copy's profile; awarded:<KEY>@<n>.
function AchievementValue(const Word: string): Int64;
var
  Colon, At: Integer;
  Kind, Key: string;
  Data: PAchievementData;
begin
  Colon := Pos(':', Word);
  Kind := LowerCase(Copy(Word, 1, Colon - 1));
  Key := UpperCase(Copy(Word, Colon + 1, MaxInt));
  if Kind = 'awarded' then
  begin
    At := Pos('@', Key);
    if At = 0 then
      raise Exception.CreateFmt('%s: awarded:<KEY>@<human> expected', [Word]);
    Exit(Ord(HumanAt(Copy(Key, At + 1, MaxInt)).AwardedAchievementKeys.CountBlocks(WideString(Copy(Key, 1, At - 1))) > 0));
  end;
  Data := GetAchievementData(WideString(Key));
  if Data = nil then
    raise Exception.CreateFmt('no achievement %s', [Key]);
  if Kind = 'achieved' then
    Result := Ord(Data.Achieved)
  else
    Result := Data.Value;
  FreeAchievementData(Data);
end;

// A running script's integer variable, Which = <script>[@<human>].<variable>.
function ScriptVarValue(const Which: string): Integer;
var
  Dot: Integer;
  Script: TScript;
begin
  Dot := Pos('.', Which);
  if Dot = 0 then
    raise Exception.CreateFmt('scriptvar:%s: <script>.<variable> expected', [Which]);
  Result := FindScriptVar(Copy(Which, 1, Dot - 1), Copy(Which, Dot + 1, MaxInt), Script).AsInteger;
end;

procedure SetScriptVar(const ScriptName, VarName: string; Value: Integer);
var
  Script: TScript;
begin
  FindScriptVar(ScriptName, VarName, Script).AsInteger := Value;
  TestLogW('  ' + Script.ScriptFileName + '.' + UnicodeString(VarName) + UnicodeString(Format(' = %d', [Value])));
end;

// The number (1..) of the human the running script Name belongs to, 0 if it is the galaxy's, -1 if
// no such script runs.
function ScriptOwnerNumber(const Name: string): Integer;
var
  I: Integer;
  Script: TScript;
begin
  for I := 0 to Galaxy.Scripts.Count - 1 do
  begin
    Script := Galaxy.Scripts[I];
    if Pos(LowerCase(Name), LowerCase(string(Script.ScriptFileName))) = 0 then
      Continue;
    Exit(Galaxy.HumanPlayers.IndexOf(Script.CoopOwner) + 1);
  end;
  Result := -1;
end;

// scriptcount:<script>: running instances; scriptmine:<script>: 1 if one belongs to the active
// human (DECISIONS.md 2026-12-08: the start scripts, one per human).
function ScriptInstanceCount(const Name: string; MineOnly: Boolean): Integer;
var
  I: Integer;
  Script: TScript;
begin
  Result := 0;
  for I := 0 to Galaxy.Scripts.Count - 1 do
  begin
    Script := Galaxy.Scripts[I];
    if Pos(LowerCase(Name), LowerCase(string(Script.ScriptFileName))) = 0 then
      Continue;
    if not MineOnly or (Script.CoopOwner = GetPlayer) then
      Inc(Result);
  end;
end;

// cheat raisepiraterank: the script function RaisePirateRank(Player()) for Human, as a step of the
// pirate career calls it (the team's rank goes to the others; DECISIONS.md 2026-12-08).
procedure ScriptRaisePirateRank(Human: TPlayer);
var
  Active: TPlayer;
  Args: array[0..1] of TVarEC;
begin
  Args[0] := TVarEC.Create(vkInt);
  Args[1] := TVarEC.Create(vkDword);
  Active := GetPlayer;
  SetActivePlayer(Human);
  try
    Args[1].AsDword := PtrUInt(Human);
    SF_RaisePirateRank(Args, nil);
  finally
    SetActivePlayer(Active);
    Args[0].Free;
    Args[1].Free;
  end;
  TestLogW(WideFormat('  RaisePirateRank(%s): rank %d', [Human.Name, Integer(Human.PirateRank)]));
end;

// cheat scriptrun: Text has the whole line, Code starts after the script's name.
procedure RunScriptLine(const Name, Code: string);
var
  I: Integer;
  Script, SavedScript: TScript;
  SavedOwner: TObject;
begin
  Script := nil;
  for I := 0 to Galaxy.Scripts.Count - 1 do
    if (Script = nil) and (Pos(LowerCase(Name), LowerCase(string(TScript(Galaxy.Scripts[I]).ScriptFileName))) > 0) then
      Script := Galaxy.Scripts[I];
  if Script = nil then
    raise Exception.CreateFmt('no running script %s', [Name]);
  SavedScript := CurrentScript;
  CurrentScript := Script;
  SavedOwner := EnterScriptOwner(Script);
  try
    ExecuteScriptText(WideString(Code), Script.InitCode.LocalVar);
  finally
    LeaveScriptOwner(SavedOwner);
    CurrentScript := SavedScript;
  end;
  TestLog('  run in ' + string(Script.ScriptFileName) + ': ' + Code);
end;

var
  TalkTestHuman: TPlayer = nil;
  TalkTestScript, TalkTestDialog: string;
  TalkTestDestroy: Boolean;

// cheat scripttalk: a script's Dialog() (and ShipDestroy()) in the day, with the script functions.
procedure StartScriptTalk;
var
  I: Integer;
  Script, SavedScript: TScript;
  SavedOwner: TObject;
  Ship: TShip;
  Args: array[0..2] of TVarEC;
begin
  Script := nil;
  for I := 0 to Galaxy.Scripts.Count - 1 do
    if (Script = nil) and (Pos(LowerCase(TalkTestScript), LowerCase(string(TScript(Galaxy.Scripts[I]).ScriptFileName))) > 0) then
      Script := Galaxy.Scripts[I];
  Ship := nil;
  if TalkTestHuman.InNormalSpace then
    Ship := CoopNearestShip(TalkTestHuman, nil, False);
  if (Script = nil) or (Ship = nil) then
  begin
    TestLog('  no script talk: no such script or no ship near');
    Exit;
  end;
  SavedScript := CurrentScript;
  CurrentScript := Script;
  SavedOwner := EnterScriptOwner(Script);
  for I := 0 to 2 do
    Args[I] := TVarEC.Create(vkInt);
  try
    Args[1].AsInteger := Script.InitCode.LocalVar.GetVar(WideString(TalkTestDialog)).AsInteger;
    FreeAndNil(Args[2]);
    Args[2] := TVarEC.Create(vkDword);
    Args[2].AsDword := PtrUInt(Ship);
    SF_Dialog(Args, nil);
    TestLogW(WideFormat('  %s: Dialog(%s, ship %d) for %s returned %d', [Script.ScriptFileName, UnicodeString(TalkTestDialog),
        Ship.Id, TalkTestHuman.Name, Args[0].AsInteger]));
    if TalkTestDestroy then
    begin
      Args[1].Free;
      Args[1] := TVarEC.Create(vkDword);
      Args[1].AsDword := PtrUInt(Ship);
      SF_ShipDestroy(Args[0..1], nil);
      TestLog(Format('  ShipDestroy: destroyed now %d', [Ord(Ship.DestroyQueued)]));
    end;
  finally
    LeaveScriptOwner(SavedOwner);
    CurrentScript := SavedScript;
    for I := 0 to 2 do
      Args[I].Free;
  end;
end;

// cheat scriptarcade: the arcade a script of Human's asks for with the script functions themselves.
procedure AskScriptArcade(Human: TPlayer; const Name: string);
var
  I: Integer;
  Script, SavedScript: TScript;
  Active: TPlayer;
  Source: TShip;
  Reward: TItem;
  Args: array[0..6] of TVarEC;

  procedure SetArgs(const Kinds: array of TVarKind);
  var
    J: Integer;
  begin
    for J := 0 to High(Args) do
      FreeAndNil(Args[J]);
    for J := 0 to High(Kinds) do
      Args[J] := TVarEC.Create(Kinds[J]);
  end;

begin
  Script := nil;
  for I := 0 to Galaxy.Scripts.Count - 1 do
    if Pos(LowerCase(Name), LowerCase(string(TScript(Galaxy.Scripts[I]).ScriptFileName))) > 0 then
    begin
      Script := Galaxy.Scripts[I];
      Break;
    end;
  if Script = nil then
    raise Exception.CreateFmt('no running script %s', [Name]);
  Source := nil;
  for I := 0 to Human.CurrentStar.Ships.Count - 1 do
    if not (TObject(Human.CurrentStar.Ships[I]) is TPlayer) and (TShip(Human.CurrentStar.Ships[I]).GetHull <> nil)
        and (TShip(Human.CurrentStar.Ships[I]).Graphic <> nil) then
    begin
      Source := Human.CurrentStar.Ships[I];
      Break;
    end;
  Reward := nil;
  for I := 0 to Human.Inventory.Count - 1 do
    if (TObject(Human.Inventory[I]) is TEquipment) and not (TObject(Human.Inventory[I]) is THull) then
    begin
      Reward := TEquipment(Human.Inventory[I]).Clone;
      TEquipment(Reward).EquippedFlag := 0;
      Break;
    end;
  FillChar(Args, SizeOf(Args), 0);
  Active := GetPlayer;
  SavedScript := CurrentScript;
  SetActivePlayer(Human);
  CurrentScript := Script;
  try
    if Source <> nil then
    begin
      SetArgs([vkInt, vkDword, vkInt, vkInt, vkInt, vkString]);
      Args[1].AsDword := PtrUInt(Source);
      Args[2].AsInteger := 0;
      Args[3].AsInteger := 100;
      Args[4].AsInteger := 150;
      Args[5].AsString := 'source';
      SF_ConvertToABShip(Args[0..5], nil);
    end;
    SetArgs([vkInt, vkString, vkInt, vkInt, vkInt, vkString, vkDword]);
    Args[1].AsString := 'Ship.People.Liner';
    Args[2].AsInteger := 0;
    Args[3].AsInteger := 300;
    Args[4].AsInteger := 50;
    Args[5].AsString := 'liner';
    Args[6].AsDword := PtrUInt(Reward);
    SF_CreateABShip(Args, nil);
    SetArgs([vkInt, vkString, vkInt, vkInt, vkInt]);
    Args[1].AsString := 'Ship.People.Warrior';
    Args[2].AsInteger := 0;
    Args[3].AsInteger := 150;
    Args[4].AsInteger := 150;
    SF_CreateABShip(Args[0..4], nil);
    SetArgs([vkInt, vkString, vkInt]);
    Args[1].AsString := 'ABMap.map_sky';
    Args[2].AsInteger := 4;
    SF_StartAB(Args[0..2], nil);
  finally
    CurrentScript := SavedScript;
    SetActivePlayer(Active);
    for I := 0 to High(Args) do
      Args[I].Free;
  end;
  if Source <> nil then
    TestLogW(WideFormat('  %s asks for an arcade for %s: ship %d converted, reward item %d; %d arcades queued',
        [Script.ScriptFileName, Human.Name, Source.Id, Reward.Id, QueuedArcadeBattles.Count]))
  else
    TestLogW(WideFormat('  %s asks for an arcade for %s: no ship to convert, reward item %d; %d arcades queued',
        [Script.ScriptFileName, Human.Name, Reward.Id, QueuedArcadeBattles.Count]));
end;

var
  HoleArcadeHuman: TPlayer = nil;
  HoleArcadeScript: string = '';

// cheat scriptarcade ... hole: the host's scripts run for a client's ranger that went into a hole.
procedure AskHoleArcade(Human: TObject);
begin
  if Human <> HoleArcadeHuman then
    Exit;
  HoleArcadeHuman := nil;
  HoleEntryHook := nil;
  AskScriptArcade(TPlayer(Human), HoleArcadeScript);
end;

procedure StartScriptFor(Human: TPlayer; const Name: string);
var
  Active: TPlayer;
  Started: Boolean;
begin
  Active := GetPlayer;
  SetActivePlayer(Human);
  try
    Started := TryStartScriptByName(Human.CurrentStar, Human.CurrentPlanet, WideString(Name));
  finally
    SetActivePlayer(Active);
  end;
  TestLog(Format('  script %s started: %s', [Name, BoolToStr(Started, True)]));
end;

procedure SetScriptOwner(const Name: string; Number: Integer);
var
  I: Integer;
  Script: TScript;
begin
  if (Number < 0) or (Number > Galaxy.HumanPlayers.Count) then
    raise Exception.CreateFmt('no human %d', [Number]);
  for I := 0 to Galaxy.Scripts.Count - 1 do
  begin
    Script := Galaxy.Scripts[I];
    if Pos(LowerCase(Name), LowerCase(string(Script.ScriptFileName))) = 0 then
      Continue;
    if Number = 0 then
      Script.CoopOwner := nil
    else
      Script.CoopOwner := TPlayer(Galaxy.HumanPlayers[Number - 1]);
    TestLog(Format('  %s belongs to human %d', [string(Script.ScriptFileName), Number]));
    Exit;
  end;
  raise Exception.CreateFmt('no running script %s', [Name]);
end;

procedure LogPlanets;
var
  Star: TStar;
  I: Integer;
  Planet: TPlanet;
begin
  Star := GetPlayer.CurrentStar;
  if Star = nil then
  begin
    TestLog('  not in a star');
    Exit;
  end;
  TestLogW('  planets of ' + Star.Name + ':');
  for I := 0 to Star.Planets.Count - 1 do
  begin
    Planet := TPlanet(Star.Planets[I]);
    TestLogW(UnicodeString(Format('  %d. ', [I + 1])) + Planet.Name
        + UnicodeString(Format(' (owner %d)', [Ord(Planet.OwnerId)])));
  end;
end;

// The stations of the active human's star: where they are, their order, and whether the human
// may dock there.
procedure LogStations;
var
  Star: TStar;
  I: Integer;
  Ship: TShip;
begin
  Star := GetPlayer.CurrentStar;
  if Star = nil then
  begin
    TestLog('  not in a star');
    Exit;
  end;
  TestLog(Format('  the human at %.0f,%.0f, order %d', [GetPlayer.Position.X, GetPlayer.Position.Y,
      Ord(GetPlayer.Order)]));
  for I := 0 to Star.Ships.Count - 1 do
  begin
    Ship := TShip(Star.Ships[I]);
    if Ship is TRuins then
      TestLogW(UnicodeString(Format('  %d ', [Ship.Id])) + Ship.Name + UnicodeString(Format(
          ' (type %d) at %.0f,%.0f, order %d, normal space %d, no landing %d, may dock %d, hull %d%%',
          [Ord(Ship.TypeId), Ship.Position.X, Ship.Position.Y, Ord(Ship.Order), Ord(Ship.InNormalSpace),
          Ord(TRuins(Ship).NoLanding), Ord(Ship.CanDock(GetPlayer)), Ship.GetHullIntegrityPercent])));
  end;
end;

// A hull, an engine, fuel tanks and a cargo hook into the shop of the dominion in Human's star:
// the parts a dominion builds a pirate's ship of (its own shop may lack one).
procedure StockDominionShop(Human: TPlayer);
const
  Kinds: array[0..4] of TItemType = (t_Hull, t_Engine, t_FuelTanks, t_CargoHook, t_IndustrialLaser);
var
  I: Integer;
  Station: TRuins;
  Item: TEquipment;
  Owner: TOwnerId;
begin
  Station := nil;
  for I := 0 to Human.CurrentStar.Ships.Count - 1 do
    if (TObject(Human.CurrentStar.Ships[I]) is TRuins) and (TShip(Human.CurrentStar.Ships[I]).TypeId = rstDominion) then
    begin
      Station := TRuins(Human.CurrentStar.Ships[I]);
      Break;
    end;
  if Station = nil then
    raise Exception.Create('no dominion in the human''s star');
  for I := 0 to High(Kinds) do
  begin
    if Kinds[I] = t_Hull then
    begin
      // A pirate hull of a coalition race with a cargo hook's slot: the only kind a ship of shop
      // parts takes (TfRuinsTalk IsConstructionItemEligible; the generator makes ranger hulls,
      // and the test had to find one in the shop by luck).
      Item := TEquipment(CreateItemByType(t_Hull));
      for Owner := oiMaloc to oiGaal do
      begin
        THull(Item).Init(500, 3, Owner, htPirate, -1, False);
        if THull(Item).GetSlotCount(sskCargoHook) >= 1 then
          Break;
      end;
    end
    else
      Item := CreateGeneratedEquipment(Kinds[I], Round(GetAverageItemSize(Kinds[I])), 3, Station.OwnerId);
    if Item = nil then
      raise Exception.CreateFmt('no item of kind %d', [Ord(Kinds[I])]);
    // First in the shop: the ship of parts offers them first (cbpart takes the first). A big hull
    // with room for all, and a weapon: a small hull the shop had left none for one.
    Station.EquipmentShop.Insert(I, Item);
    TestLogW(WideFormat('  %s (item %d) into the shop of %s', [Item.GetDisplayName, Item.Id, Station.Name]));
  end;
end;

// The first constellation next to Human's one that a government could sell the map of
// (TPlanet.FindUnchartedNeighborConstellation) is taken off the map.
procedure HideNeighbourConstellation(Human: TPlayer);
var
  I: Integer;
  Constellation: TConstellation;
begin
  for I := 0 to Galaxy.Constellations.Count - 1 do
  begin
    Constellation := TConstellation(Galaxy.Constellations[I]);
    if (Constellation <> Human.CurrentStar.Constellation) and (Constellation.Id <> 20)
        and Constellation.SharesOutlineSegment(Human.CurrentStar.Constellation) then
    begin
      Constellation.ShowTo(Human, False);
      TestLog(Format('  constellation %d off the map', [Constellation.Id]));
      Exit;
    end;
  end;
  raise Exception.Create('no neighbour constellation');
end;

// bubble:<key>[@<n>]: bubbles with that key in the box of human n, else of the active player.
function BubblesWithKey(const Text: string): Integer;
var
  Entry: TMessagePlayer;
  Human: TObject;
  Split: Integer;
  Key: WideString;
begin
  Result := 0;
  Human := GetPlayer;
  Key := WideString(Text);
  Split := Pos('@', Text);
  if Split > 0 then
  begin
    Human := HumanAt(Copy(Text, Split + 1, MaxInt));
    Key := WideString(Copy(Text, 1, Split - 1));
  end;
  PersistentPlayerMessageLock.Enter;
  try
    Entry := PlayerMessageBox(Human).First;
    while Entry <> nil do
    begin
      if Entry.Key = Key then
        Inc(Result);
      Entry := Entry.Next;
    end;
  finally
    PersistentPlayerMessageLock.Leave;
  end;
end;

// A click with the right button on every bubble that can be closed.
procedure CloseBubbles;
var
  Entry, Following: TMessagePlayer;
  Count: Integer;
begin
  Count := 0;
  PersistentPlayerMessageLock.Enter;
  try
    Entry := PlayerMessages.First;
    while Entry <> nil do
    begin
      Following := Entry.Next;
      if not (Entry.Kind in [pmQuestActive, pmStorage]) then
      begin
        RemovePersistentPlayerMessage(Entry, True);
        Inc(Count);
      end;
      Entry := Following;
    end;
  finally
    PersistentPlayerMessageLock.Leave;
  end;
  TestLog(Format('  %d bubbles closed', [Count]));
end;

// Constellations on Human's galaxy map (bought maps make more visible).
function VisibleConstellations(Human: TPlayer): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to Galaxy.Constellations.Count - 1 do
    if TConstellation(Galaxy.Constellations[I]).VisibleTo(Human) then
      Inc(Result);
end;

function GovernmentAnswer(const Action: string): TObjectGI; forward;

function ReadValue(Words: TStrings; var Index: Integer): Int64;
var
  I: Integer;
  Word: string;
begin
  if Index >= Words.Count then
    raise Exception.Create('value expected');
  Word := LowerCase(Words[Index]);
  Inc(Index);
  if (Word <> '') and (Word[1] = '$') then
  begin
    if Vars.IndexOfName(Copy(Word, 2, MaxInt)) < 0 then
      raise Exception.CreateFmt('unknown variable %s', [Word]);
    Exit(StrToInt64(Vars.Values[Copy(Word, 2, MaxInt)]));
  end;
  if (Word <> '') and (Word[1] in ['-', '0'..'9']) then
    Exit(StrToInt64(Word));
  if ((Word = 'day') or (Word = 'human') or (Word = 'humans') or (Word = 'maps') or (Word = 'scriptdialogs')
      or (Word = 'scriptstate') or (Word = 'govexit') or (Word = 'terron')) and ((Galaxy = nil) or CoopSnapshotLoadPending) then
    raise ENoGalaxy.Create('no galaxy');
  if Word = 'scriptdialogs' then
    Exit(ScriptDialogueCount(nil));
  if (Word = 'teamlog') or (Copy(Word, 1, 8) = 'teamlog:') or (Copy(Word, 1, 10) = 'teamlogby:') then
  begin
    if (Galaxy = nil) or CoopSnapshotLoadPending then
      raise ENoGalaxy.Create('no galaxy');
    Exit(TeamLogCount(Word));
  end;
  if Copy(Word, 1, 10) = 'scriptvar:' then
  begin
    if (Galaxy = nil) or CoopSnapshotLoadPending then
      raise ENoGalaxy.Create('no galaxy');
    Exit(ScriptVarValue(Copy(Words[Index - 1], 11, MaxInt)));
  end;
  if Word = 'scriptstate' then
    Exit(ScriptsFingerprint and $7FFFFFFF);
  if Word = 'scriptbattle' then
    Exit(LastScriptBattleStatus);
  if Word = 'scriptbattles' then
    Exit(QueuedPlanetaryBattles.Count);
  if Word = 'scriptquests' then
    Exit(QueuedTextQuests.Count);
  if Word = 'scriptarcades' then
    Exit(QueuedArcadeBattles.Count);
  if Word = 'questretries' then
    Exit(CoopQuestRetries);
  if Word = 'medical' then
    Exit(CoopQuestMedicalVisits);
  if Copy(Word, 1, 12) = 'scriptowner:' then
  begin
    if (Galaxy = nil) or CoopSnapshotLoadPending then
      raise ENoGalaxy.Create('no galaxy');
    Exit(ScriptOwnerNumber(Copy(Words[Index - 1], 13, MaxInt)));
  end;
  if Copy(Word, 1, 11) = 'scriptitem:' then
  begin
    if (Galaxy = nil) or CoopSnapshotLoadPending then
      raise ENoGalaxy.Create('no galaxy');
    Exit(ScriptItemHolderNumber(Copy(Words[Index - 1], 12, MaxInt)));
  end;
  if (Copy(Word, 1, 12) = 'scriptcount:') or (Copy(Word, 1, 11) = 'scriptmine:') then
  begin
    if (Galaxy = nil) or CoopSnapshotLoadPending then
      raise ENoGalaxy.Create('no galaxy');
    if Copy(Word, 1, 12) = 'scriptcount:' then
      Exit(ScriptInstanceCount(Copy(Words[Index - 1], 13, MaxInt), False));
    Exit(ScriptInstanceCount(Copy(Words[Index - 1], 12, MaxInt), True));
  end;
  if (Copy(Word, 1, 9) = 'achieved:') or (Copy(Word, 1, 12) = 'achievement:') or (Copy(Word, 1, 8) = 'awarded:') then
    Exit(AchievementValue(Words[Index - 1]));
  if Word = 'teamlines' then
    // Lines of the team's results the game end screen showed last (p6-ratings), 0 none.
    Exit(CoopTeamSummaryLines);
  if Word = 'nominations' then
    Exit(LastCoopNominations);
  if Copy(Word, 1, 8) = 'nominee:' then
  begin
    if (Galaxy = nil) or CoopSnapshotLoadPending then
      raise ENoGalaxy.Create('no galaxy');
    Exit(NomineeNumber(Copy(Word, 9, MaxInt)));
  end;
  if Word = 'kellerstate' then
  begin
    // 100 if Keller is in a script, + 10 * KellerMissionState, + 1 in hyperspace (151: as his
    // mission leaves him for a ranger to meet in his hole's arcade).
    if (Galaxy = nil) or CoopSnapshotLoadPending then
      raise ENoGalaxy.Create('no galaxy');
    if KellerShip = nil then
      Exit(-1);
    Exit(100 * Ord(KellerShip.ScriptShip <> nil) + 10 * Galaxy.KellerMissionState + Ord(KellerShip.InHyperspace));
  end;
  if Word = 'keller' then
  begin
    if (Galaxy = nil) or CoopSnapshotLoadPending then
      raise ENoGalaxy.Create('no galaxy');
    if KellerShip = nil then
      Exit(0);
    if Galaxy.KellerLeaveTurn <> 0 then
      Exit(2);
    Exit(1);
  end;
  if Word = 'terron' then
  begin
    if TerronShip = nil then
      Exit(0);
    Exit(1 + Ord(TerronShip.DestroyQueued));
  end;
  if Word = 'menuwins' then
  begin
    if LoadRobotScreen = nil then
      raise Exception.Create('menuwins: no battle list screen');
    Exit(LoadRobotScreen.GetCompletionCounts.X);
  end;
  if Word = 'govexit' then
    Exit(Ord((CurrentScreenId = screenGovernment) and (GovernmentAnswer('exit') <> nil)));
  if Word = 'day' then
    Exit(Galaxy.CurrentTurn);
  if Word = 'human' then
    Exit(Galaxy.HumanPlayers.IndexOf(GetPlayer) + 1);
  // Rescue capsules shown on the star map now; podsfilm: only while a film plays.
  if (Word = 'pods') or (Word = 'podsfilm') then
  begin
    if (CurrentScreenId <> screenStarMap) or ((Word = 'podsfilm') and (StarMapScreen.Mode <> smmTurnFilm)) then
      Exit(0);
    Exit(PodCount);
  end;
  // Tracks chosen so far, and the place of the last one: 1 space, 2 a battle there, 3 a planet or a
  // station (p12-music; -ClientSound).
  if Word = 'musicchanges' then
    Exit(MusicManager.Changes);
  if Word = 'musicplace' then
  begin
    if MusicManager.ComingFileName = '' then
      Exit(0);
    if (MusicManager.WantedCategory = 'StarMap') or (MusicManager.WantedCategory = 'Destroyer') then
      Exit(1);
    if MusicManager.WantedCategory = 'Battle' then
      Exit(2);
    Exit(3);
  end;
  // The saves in the open save list.
  if Word = 'saves' then
  begin
    Result := 0;
    for I := 0 to SaveManagerScreen.Slots.Count - 1 do
      if not SaveManagerScreen.IsSlotEmpty(I) then
        Inc(Result);
    Exit;
  end;
  if Word = 'humans' then
    Exit(Galaxy.HumanPlayers.Count);
  if Word = 'maps' then
    Exit(VisibleConstellations(GetPlayer));
  if Copy(Word, 1, 7) = 'bubble:' then
    Exit(BubblesWithKey(Copy(Word, 8, MaxInt)));
  if Copy(Word, 1, 5) = 'maps:' then
    Exit(VisibleConstellations(HumanAt(Copy(Word, 6, MaxInt))));
  if Word = 'screen' then
    Exit(Ord(CurrentScreenId));
  if Word = 'videos' then
    Exit(QueuedVideos.Count);
  if Word = 'gameover' then
  begin
    if (Galaxy <> nil) and Galaxy.CoopGameOver then
      Exit(Galaxy.CoopGameOverReason);
    Exit(0);
  end;
  if Copy(Word, 1, 7) = 'galaxy:' then
  begin
    // The campaign's settings (p9-settings): galaxy:level0..7, galaxy:rules (advanced adjustment
    // on), galaxy:akrin (its Akrin modifier), galaxy:capsuledays, galaxy:capsulefee, galaxy:capsulecall.
    if (Galaxy = nil) or CoopSnapshotLoadPending then
      raise ENoGalaxy.Create('no galaxy');
    Word := Copy(Word, 8, MaxInt);
    if (Length(Word) = 6) and (Copy(Word, 1, 5) = 'level') and (Word[6] in ['0'..'7']) then
      Exit(Galaxy.DifficultyLevels[Ord(Word[6]) - Ord('0')]);
    if Word = 'rules' then
      Exit(Ord(Galaxy.CustomRules.Enabled));
    if Word = 'akrin' then
      Exit(Galaxy.CustomRules.AcrynModifier);
    if Word = 'capsuledays' then
      Exit(Galaxy.CoopCapsuleDays);
    if Word = 'capsulefee' then
      Exit(Galaxy.CoopCapsuleFeePercent);
    if Word = 'capsulecall' then
      Exit(Galaxy.CoopCapsuleCallFactor);
    raise Exception.CreateFmt('unknown value "galaxy:%s"', [Word]);
  end;
  if Copy(Word, 1, 6) = 'label:' then
    Exit(LabelNumber(Copy(Words[Index - 1], 7, MaxInt)));
  if Copy(Word, 1, 4) = 'net:' then
  begin
    if not CoopSessionValue(Copy(Word, 5, MaxInt), Result) then
      raise Exception.CreateFmt('unknown value "%s"', [Word]);
    Exit;
  end;
  if IsHumanField(Word) then
  begin
    if Index >= Words.Count then
      raise Exception.CreateFmt('%s: human number expected', [Word]);
    Result := HumanField(Word, HumanAt(Words[Index]));
    Inc(Index);
    Exit;
  end;
  raise Exception.CreateFmt('unknown value "%s"', [Word]);
end;

// The value at Words[Index] (a number, $variable or value name, as in conditions).
function ValueAt(Words: TStrings; Index: Integer): Int64;
begin
  Result := ReadValue(Words, Index);
end;

function Describe(Words: TStrings; From: Integer): string;
var
  I: Integer;
begin
  Result := '';
  for I := From to Words.Count - 1 do
    Result := Result + Words[I] + ' ';
  Result := Trim(Result);
end;

// A value with "+ <value>" and "- <value>" after it, as in set (p8-tests: "day >= $d + 2").
function ReadSum(Words: TStrings; var Index: Integer): Int64;
begin
  Result := ReadValue(Words, Index);
  while (Index + 1 < Words.Count) and ((Words[Index] = '+') or (Words[Index] = '-')) do
    if Words[Index] = '+' then
    begin
      Inc(Index);
      Result := Result + ReadValue(Words, Index);
    end
    else
    begin
      Inc(Index);
      Result := Result - ReadValue(Words, Index);
    end;
end;

function Evaluate(const Condition: string; out Detail: string): Boolean;
var
  Words: TStringList;
  Index: Integer;
  Left, Right: Int64;
  Op, Head: string;
begin
  Detail := '';
  Index := Pos(' || ', Condition);
  if Index > 0 then
  begin
    if Evaluate(Copy(Condition, 1, Index - 1), Detail) then
      Exit(True);
    Exit(Evaluate(Copy(Condition, Index + 4, MaxInt), Detail));
  end;
  Index := Pos(' && ', Condition);
  if Index > 0 then
  begin
    if not Evaluate(Copy(Condition, 1, Index - 1), Detail) then
      Exit(False);
    Exit(Evaluate(Copy(Condition, Index + 4, MaxInt), Detail));
  end;
  Words := TStringList.Create;
  try
    Words.Delimiter := ' ';
    Words.StrictDelimiter := False;
    Words.DelimitedText := Condition;
    if Words.Count = 0 then
      raise Exception.Create('empty condition');
    Head := LowerCase(Words[0]);
    if Head = 'idle' then
      Exit(GameIdle);
    if Head = 'dialog' then
      Exit(DialogOpen);
    if Head = 'nodialog' then
      Exit(not DialogOpen);
    if Head = 'talk' then
      Exit(TalkOpen);
    if Head = 'message' then
      Exit((TopLoop is TMessageBoxGI) and
          (Pos(Describe(Words, 1), UTF8Encode(TMessageBoxGI(TopLoop).MessageText)) > 0));
    if Copy(Head, 1, 8) = 'screen!=' then
    begin
      Detail := 'screen is ' + ScreenName(Ord(CurrentScreenId));
      Exit(Ord(CurrentScreenId) <> ScreenIdOf(Copy(Head, 9, MaxInt)));
    end;
    if Copy(Head, 1, 7) = 'screen=' then
    begin
      Detail := 'screen is ' + ScreenName(Ord(CurrentScreenId));
      Exit(Ord(CurrentScreenId) = ScreenIdOf(Copy(Head, 8, MaxInt)));
    end;
    if Copy(Head, 1, 8) = 'control=' then
      Exit(FindControl(Copy(Words[0], 9, MaxInt)) <> nil);
    Index := 0;
    Left := ReadSum(Words, Index);
    if Index >= Words.Count then
      raise Exception.Create('operator expected');
    Op := Words[Index];
    Inc(Index);
    Right := ReadSum(Words, Index);
    if Index < Words.Count then
      raise Exception.CreateFmt('unexpected "%s" in the condition', [Words[Index]]);
    Detail := Format('%d %s %d', [Left, Op, Right]);
    if Op = '==' then
      Result := Left = Right
    else if Op = '!=' then
      Result := Left <> Right
    else if Op = '<' then
      Result := Left < Right
    else if Op = '>' then
      Result := Left > Right
    else if Op = '<=' then
      Result := Left <= Right
    else if Op = '>=' then
      Result := Left >= Right
    else
      raise Exception.CreateFmt('unknown operator %s', [Op]);
  finally
    Words.Free;
  end;
end;

// --- input ----------------------------------------------------------------------------------

procedure AddMicro(Kind: TMicroKind; X, Y: Integer; Code: Cardinal; Down: Boolean; Delay: Integer);
begin
  SetLength(Micro, Length(Micro) + 1);
  Micro[High(Micro)].Kind := Kind;
  Micro[High(Micro)].X := X;
  Micro[High(Micro)].Y := Y;
  Micro[High(Micro)].Code := Code;
  Micro[High(Micro)].Down := Down;
  Micro[High(Micro)].Delay := Delay;
end;

var
  PointerPos: TPoint;
  PointerButtons: Cardinal;

procedure RunMicro(const Step: TMicroStep);
var
  Keys: Cardinal;
begin
  case Step.Kind of
    mkMove:
    begin
      PointerPos := Types.Point(Step.X, Step.Y);
      SetGameAutotestMouse(PointerPos.X, PointerPos.Y, PointerButtons);
      PostGameMessage(WM_MOUSEMOVE, 0, PackGamePoint(PointerPos.X, PointerPos.Y));
    end;
    mkButton:
    begin
      if (Step.Code = WM_LBUTTONDOWN) or (Step.Code = WM_LBUTTONUP) then
      begin
        if Step.Down then
          PointerButtons := PointerButtons or 1
        else
          PointerButtons := PointerButtons and not Cardinal(1);
      end
      else if Step.Down then
        PointerButtons := PointerButtons or 4
      else
        PointerButtons := PointerButtons and not Cardinal(4);
      SetGameAutotestMouse(PointerPos.X, PointerPos.Y, PointerButtons);
      Keys := 0;
      if PointerButtons and 1 <> 0 then
        Keys := Keys or MK_LBUTTON;
      if PointerButtons and 4 <> 0 then
        Keys := Keys or MK_RBUTTON;
      PostGameMessage(Step.Code, Keys, PackGamePoint(PointerPos.X, PointerPos.Y));
    end;
    mkKey:
    begin
      SetGameAutotestKey(Step.Code, Step.Down);
      if Step.Down then
        PostGameMessage(WM_KEYDOWN, Step.Code, 1)
      else
        PostGameMessage(WM_KEYUP, Step.Code, 1);
    end;
    mkChar:
      PostGameMessage(WM_CHAR, Step.Code, 1);
  end;
end;

function KeyCode(const Name: string): Cardinal;
var
  Upper: string;
begin
  Upper := UpperCase(Name);
  if Upper = 'SPACE' then Exit(VK_SPACE);
  if (Upper = 'ENTER') or (Upper = 'RETURN') then Exit(VK_RETURN);
  if (Upper = 'ESC') or (Upper = 'ESCAPE') then Exit(VK_ESCAPE);
  if Upper = 'TAB' then Exit(VK_TAB);
  if Upper = 'SLASH' then Exit($BF);   // the "/ ?" key (the chat panel, p9-chat)
  if Upper = 'PLUS' then Exit(VK_OEM_PLUS);     // the main row's "=+" and "-_" (p10-clock)
  if Upper = 'MINUS' then Exit(VK_OEM_MINUS);
  if Upper = 'PAUSE' then Exit(VK_PAUSE);
  if Upper = 'NUM0' then Exit(VK_NUMPAD0);      // pick up what is in reach (p10-orders)
  if Upper = 'BACK' then Exit(VK_BACK);
  if Upper = 'LEFT' then Exit(VK_LEFT);
  if Upper = 'RIGHT' then Exit(VK_RIGHT);
  if Upper = 'UP' then Exit(VK_UP);
  if Upper = 'DOWN' then Exit(VK_DOWN);
  if Upper = 'HOME' then Exit(VK_HOME);
  if Upper = 'END' then Exit(VK_END);
  if Upper = 'PGUP' then Exit(VK_PRIOR);
  if Upper = 'PGDN' then Exit(VK_NEXT);
  if Upper = 'DEL' then Exit(VK_DELETE);
  if Upper = 'INS' then Exit(VK_INSERT);
  if (Length(Upper) >= 2) and (Upper[1] = 'F') and (StrToIntDef(Copy(Upper, 2, 2), 0) in [1..12]) then
    Exit(VK_F1 + Cardinal(StrToInt(Copy(Upper, 2, 2)) - 1));
  if (Length(Upper) = 1) and (Upper[1] in ['A'..'Z', '0'..'9']) then
    Exit(Ord(Upper[1]));
  raise Exception.CreateFmt('unknown key "%s"', [Name]);
end;

procedure QueueClick(X, Y: Integer; Right: Boolean);
var
  DownMessage: Cardinal;
begin
  DownMessage := WM_LBUTTONDOWN;
  if Right then
    DownMessage := WM_RBUTTONDOWN;
  AddMicro(mkMove, X, Y, 0, False, 120);
  AddMicro(mkButton, X, Y, DownMessage, True, 90);
  AddMicro(mkButton, X, Y, DownMessage + 1, False, StepPause);
end;

// starclick: where the thing is drawn on the star map now.
function StarMapPoint(Words: TStringList): TPointF;
var
  I: Integer;
  Item, Best: TItem;
  Ship: TShip;
  Planet: TPlanet;
begin
  if (CurrentScreenId <> screenStarMap) or DialogOpen then
    raise Exception.Create('starclick: the star map is not open');
  if LowerCase(Words[1]) = 'planet' then
  begin
    Planet := StarPlanet(Words[2]);
    if Planet = nil then
      raise Exception.CreateFmt('no planet %s', [Words[2]]);
    TestLogW('  click on ' + Planet.Name);
    Exit(Planet.Graphic.Position);
  end;
  if LowerCase(Words[1]) = 'space' then
  begin
    Result := GetPlayer.Graphic.Position;
    Result.X := Result.X + StrToInt(Words[2]);
    Result.Y := Result.Y + StrToInt(Words[3]);
    Exit;
  end;
  if LowerCase(Words[1]) = 'item' then
  begin
    Best := nil;
    for I := 0 to GetPlayer.CurrentStar.Items.Count - 1 do
    begin
      Item := TItem(GetPlayer.CurrentStar.Items[I]);
      if (Best = nil) or (PointDistance(Item.Position, GetPlayer.Position) < PointDistance(Best.Position, GetPlayer.Position)) then
        Best := Item;
    end;
    if (Best = nil) or (Best.GetGraphObject = nil) then
      raise Exception.Create('no item floats in the star');
    Exit(Best.GetGraphObject.Position);
  end;
  Ship := nil;
  for I := 0 to 4 do
    if Ship = nil then
      Ship := NearestShipInRange(GetPlayer, GetPlayer.FindEquippedItemInSlot(WeaponCategoryItemType, I) as TWeapon);
  if Ship = nil then
    raise Exception.Create('no ship in the range of a weapon');
  TestLogW('  click on ' + Ship.Name);
  Result := Ship.Graphic.Position;
end;

// --- dialogue answers -------------------------------------------------------------------

procedure CollectAnswers(Control: TObjectGI; Rows: TList);
var
  Child: TObjectGI;
begin
  if (Control = nil) or not Control.Active then
    Exit;
  if (Control.UserValue <> 0) and Assigned(Control.LeftButtonDownCallback)
      and (TObject(Control.UserValue) is TfTalkA) then
  begin
    Rows.Add(Control);
    Exit;
  end;
  Child := Control.FirstChild;
  while Child <> nil do
  begin
    CollectAnswers(Child, Rows);
    Child := Child.NextSibling;
  end;
end;

// The answer's text without the UI's <...> tags.
function AnswerText(Row: TObjectGI): UnicodeString;
var
  Child: TObjectGI;
  Raw: UnicodeString;
  I: Integer;
  InTag: Boolean;
begin
  Result := '';
  Raw := '';
  Child := Row.FirstChild;
  while Child <> nil do
  begin
    if Child is TLabelGI then
    begin
      Raw := TLabelGI(Child).GetText;
      Break;
    end;
    Child := Child.NextSibling;
  end;
  InTag := False;
  for I := 1 to Length(Raw) do
    if Raw[I] = '<' then
      InTag := True
    else if Raw[I] = '>' then
      InTag := False
    else if not InTag then
      Result := Result + Raw[I];
end;

function AnswerEnabled(Row: TObjectGI): Boolean;
var
  Choice: TfTalkA;
begin
  Choice := TfTalkA(Row.UserValue);
  Result := Assigned(Choice.Callback) or Assigned(Choice.FallbackCallback);
end;

// The answer rows of the open dialogue (the "TalkPA" panel), top to bottom.
function DialogueAnswers: TList;
begin
  Result := TList.Create;
  CollectAnswers(FindControl('TalkPA'), Result);
end;

function PickOneAnswer(const Which: string; out Description: string): TObjectGI;
var
  Rows: TList;
  I, Number: Integer;
  Row: TObjectGI;
begin
  Result := nil;
  Description := '';
  Rows := DialogueAnswers;
  try
    Number := StrToIntDef(Which, 0);
    if Number > 0 then
    begin
      if Number <= Rows.Count then
        Result := TObjectGI(Rows[Number - 1]);
    end
    else if SameText(Which, 'first') then
    begin
      for I := 0 to Rows.Count - 1 do
        if AnswerEnabled(TObjectGI(Rows[I])) then
          Exit(TObjectGI(Rows[I]));
    end
    else if SameText(Which, 'last') then
    begin
      for I := Rows.Count - 1 downto 0 do
        if AnswerEnabled(TObjectGI(Rows[I])) then
          Exit(TObjectGI(Rows[I]));
    end
    else
      for I := 0 to Rows.Count - 1 do
      begin
        Row := TObjectGI(Rows[I]);
        if AnswerEnabled(Row) and (Pos(WideLowerCase(UTF8Decode(Which)), WideLowerCase(AnswerText(Row))) > 0) then
          Exit(Row);
      end;
    Description := Format('%d answers', [Rows.Count]);
  finally
    Rows.Free;
  end;
end;

// Which may list alternatives separated by '|': the first one found wins.
function PickAnswer(const Which: string; out Description: string): TObjectGI;
var
  Rest, Part: string;
  Bar: Integer;
begin
  Rest := Which;
  repeat
    Bar := Pos('|', Rest);
    if Bar > 0 then
    begin
      Part := Copy(Rest, 1, Bar - 1);
      Rest := Copy(Rest, Bar + 1, MaxInt);
    end
    else
    begin
      Part := Rest;
      Rest := '';
    end;
    Result := PickOneAnswer(Part, Description);
  until (Result <> nil) or (Rest = '');
end;

procedure LogAnswers;
var
  Rows: TList;
  I: Integer;
  Mark: string;
begin
  Rows := DialogueAnswers;
  try
    TestLog(Format('  %d answers:', [Rows.Count]));
    for I := 0 to Rows.Count - 1 do
    begin
      Mark := '';
      if not AnswerEnabled(TObjectGI(Rows[I])) then
        Mark := ' (disabled)';
      if (TObject(TObjectGI(Rows[I]).UserValue) is TfTalkA)
          and (TalkRoutineName(TfTalkA(TObjectGI(Rows[I]).UserValue).Callback) <> '') then
        Mark := Mark + ' [' + TalkRoutineName(TfTalkA(TObjectGI(Rows[I]).UserValue).Callback) + ']';
      TestLogW(UnicodeString(Format('  %d. ', [I + 1])) + AnswerText(TObjectGI(Rows[I])) + UnicodeString(Mark));
    end;
  finally
    Rows.Free;
  end;
end;

// Scrolls the answers panel so that the whole row is inside it.
procedure ScrollIntoView(Row: TObjectGI; const PanelName: string = 'TalkPA');
var
  Panel: TObjectGI;
  Bar: TObjectGI;
  PanelBounds, RowBounds: TRect;
  Delta: Integer;
begin
  Panel := FindControl(PanelName);
  if not (Panel is TPanelScrollBarGI) then
    Exit;
  Bar := TPanelScrollBarGI(Panel).VerticalScrollBar;
  if Bar = nil then
    Exit;
  Panel.UpdateHitTestBounds;
  Row.UpdateHitTestBounds;
  PanelBounds := Panel.HitTestBounds;
  RowBounds := Row.HitTestBounds;
  Delta := 0;
  if RowBounds.Bottom > PanelBounds.Bottom then
    Delta := RowBounds.Bottom - PanelBounds.Bottom + 2
  else if RowBounds.Top < PanelBounds.Top then
    Delta := RowBounds.Top - PanelBounds.Top - 2;
  if Delta = 0 then
    Exit;
  TScrollBarGI(Bar).SetPosition(TScrollBarGI(Bar).Position + Delta);
  Panel.UpdateSubtreeHitBounds;
  TestLog(Format('  scrolled the answers by %d', [Delta]));
end;

// Clicks the chosen answer; False if there is none.
// The Nth (1-based) answer of the open dialogue whose callback is Wanted's routine (any instance).
function AnswerWithCallback(Wanted: TDialogChoiceEventGI; Nth: Integer = 1): TObjectGI;
var
  Rows: TList;
  I: Integer;
  Choice: TfTalkA;
begin
  Result := nil;
  Rows := DialogueAnswers;
  try
    for I := 0 to Rows.Count - 1 do
    begin
      Choice := TfTalkA(TObjectGI(Rows[I]).UserValue);
      if Assigned(Choice.Callback) and (TMethod(Choice.Callback).Code = TMethod(Wanted).Code) then
      begin
        Dec(Nth);
        if Nth = 0 then
          Exit(TObjectGI(Rows[I]));
      end;
    end;
  finally
    Rows.Free;
  end;
end;

// The government screen's answer whose callback is the screen's routine for Action (govanswer).
function GovernmentAnswer(const Action: string): TObjectGI;
var
  Wanted: TDialogChoiceEventGI;
begin
  if Action = 'quest' then Wanted := GovernmentScreen.RequestQuest
  else if Action = 'accept' then Wanted := GovernmentScreen.AcceptQuest
  else if Action = 'reject' then Wanted := GovernmentScreen.RejectQuest
  else if Action = 'easier' then Wanted := GovernmentScreen.MakeQuestEasier
  else if Action = 'harder' then Wanted := GovernmentScreen.MakeQuestHarder
  else if Action = 'close' then Wanted := GovernmentScreen.PermanentlyDeclineQuest
  else if Action = 'declinebattle' then Wanted := GovernmentScreen.DeclinePlanetBattle
  else if Action = 'battle' then Wanted := GovernmentScreen.ShowPlanetBattleSupport
  else if Action = 'battlenone' then Wanted := GovernmentScreen.StartPlanetBattleWithoutSupport
  else if Action = 'battlehelp' then Wanted := GovernmentScreen.StartPlanetBattleWithReinforcements
  else if Action = 'battlebomb' then Wanted := GovernmentScreen.StartPlanetBattleWithBombardment
  else if Action = 'leavebattle' then Wanted := GovernmentScreen.DeclineBattleAndLeave
  else if Action = 'declineall' then Wanted := GovernmentScreen.ConfirmDeclineAllPlanetBattles
  else if Action = 'declineallyes' then Wanted := GovernmentScreen.DeclineAllPlanetBattles
  else if Action = 'bribe' then Wanted := GovernmentScreen.ShowBribeOffer
  else if Action = 'paybribe' then Wanted := GovernmentScreen.PayBribe
  else if Action = 'map' then Wanted := GovernmentScreen.ShowMapOffer
  else if Action = 'buymap' then Wanted := GovernmentScreen.BuyMap
  else if Action = 'bail' then Wanted := GovernmentScreen.ShowPrisonBail
  else if Action = 'paybail' then Wanted := GovernmentScreen.PayPrisonBail
  else if Action = 'prison' then Wanted := GovernmentScreen.EnterPrison
  else if Action = 'exit' then Wanted := GovernmentScreen.ReturnToPlanet
  else
    raise Exception.CreateFmt('unknown government answer "%s"', [Action]);
  Result := AnswerWithCallback(Wanted);
end;

// The station screen's answer whose callback is the screen's routine for Action (stationanswer).
// The answer of the open talk whose routine is Name (TalkRoutineName, any case), nil if none.
function TalkAnswer(const Name: string): TObjectGI;
var
  Rows: TList;
  I: Integer;
begin
  Result := nil;
  Rows := DialogueAnswers;
  try
    for I := 0 to Rows.Count - 1 do
      if (TObject(TObjectGI(Rows[I]).UserValue) is TfTalkA)
          and (LowerCase(TalkRoutineName(TfTalkA(TObjectGI(Rows[I]).UserValue).Callback)) = LowerCase(Name)) then
        Exit(TObjectGI(Rows[I]));
  finally
    Rows.Free;
  end;
end;

// The ship in the active human's star that a talk test picks: 'nearest' (any ship but a station
// or a human), 'pirate' (the nearest pirate), else a ship id.
function TalkTarget(const What: string): TShip;
var
  I: Integer;
  Ship: TShip;
  Best: Single;
begin
  Result := nil;
  if (What <> 'nearest') and (What <> 'pirate') and (What <> 'trader') then
  begin
    Result := Galaxy.IdToShip(Cardinal(StrToInt(What)), False) as TShip;
    Exit;
  end;
  Best := 0;
  for I := 0 to GetPlayer.CurrentStar.Ships.Count - 1 do
  begin
    Ship := TShip(GetPlayer.CurrentStar.Ships[I]);
    if (Ship is TRuins) or (Ship is TPlayer) or not Ship.InNormalSpace then
      Continue;
    if (What = 'pirate') and (Ship.TypeId <> stPirate) then
      Continue;
    if (What = 'trader') and not WouldTrade(GetPlayer, Ship) then
      Continue;
    if (Result = nil) or (PointDistance(Ship.Position, GetPlayer.Position) < Best) then
    begin
      Result := Ship;
      Best := PointDistance(Ship.Position, GetPlayer.Position);
    end;
  end;
end;

function StationAnswer(const Action: string; Nth: Integer): TObjectGI;
var
  Wanted: TDialogChoiceEventGI;
begin
  if Action = 'sellnodes' then Wanted := RuinsTalkScreen.DepositNodesAtRangerCenter
  else if Action = 'takenodes' then Wanted := RuinsTalkScreen.ShowRangerCenterTakeNodeDialog
  else if Action = 'buymodule' then Wanted := RuinsTalkScreen.BuyRangerCenterMicroModule
  else if Action = 'givenodes' then Wanted := RuinsTalkScreen.ShowRangerCenterGiveNodeDialog
  else if Action = 'givemodule' then Wanted := RuinsTalkScreen.ExchangeMicroModuleForNodes
  else if Action = 'nogive' then Wanted := RuinsTalkScreen.DeclineRangerCenterNodeReward
  else if Action = 'loan' then Wanted := RuinsTalkScreen.ShowBusinessCenterDebtDialog
  else if Action = 'takeloan' then Wanted := RuinsTalkScreen.AcceptBusinessCenterDebtQuote
  else if Action = 'repay' then Wanted := RuinsTalkScreen.RepayBusinessCenterDebt
  else if Action = 'deposit' then Wanted := RuinsTalkScreen.ShowBusinessCenterDepositDialog
  else if Action = 'putdeposit' then Wanted := RuinsTalkScreen.AcceptBusinessCenterDepositQuote
  else if Action = 'withdraw' then Wanted := RuinsTalkScreen.WithdrawBusinessCenterDeposit
  else if Action = 'policy' then Wanted := RuinsTalkScreen.ShowBusinessCenterMedicalPolicyDialog
  else if Action = 'buypolicy' then Wanted := RuinsTalkScreen.BuyBusinessCenterMedicalPolicy
  else if Action = 'illness' then Wanted := RuinsTalkScreen.ShowMedicalCenterIllnessTreatmentDialog
  else if Action = 'treat' then Wanted := RuinsTalkScreen.TreatSelectedDiseaseAtMedicalCenter
  else if Action = 'treatall' then Wanted := RuinsTalkScreen.TreatAllDiseasesAtMedicalCenter
  else if Action = 'notreat' then Wanted := RuinsTalkScreen.DeclineMedicalCenterTreatment
  else if Action = 'stimulants' then Wanted := RuinsTalkScreen.ShowMedicalCenterStimulantDialog
  else if Action = 'stimulant' then Wanted := RuinsTalkScreen.BuySelectedStimulantAtMedicalCenter
  else if Action = 'modernize' then Wanted := RuinsTalkScreen.OpenStationModernization
  else if Action = 'nomodernize' then Wanted := RuinsTalkScreen.DeclineStationModernization
  else if Action = 'invest' then Wanted := RuinsTalkScreen.ShowBusinessCenterInvestmentDialog
  else if Action = 'putinvest' then Wanted := RuinsTalkScreen.AcceptBusinessCenterInvestment
  else if Action = 'trade' then Wanted := RuinsTalkScreen.ShowBusinessCenterTradeDialog
  else if Action = 'buyadvice' then Wanted := RuinsTalkScreen.BuyBusinessCenterTradeAdvice
  else if Action = 'improve' then Wanted := RuinsTalkScreen.ShowScienceBaseImprovementDialog
  else if Action = 'improveask' then Wanted := RuinsTalkScreen.ShowScienceBaseImprovementItems
  else if Action = 'improveitem' then Wanted := RuinsTalkScreen.ShowScienceBaseImprovementQuote
  else if Action = 'improvekind' then Wanted := RuinsTalkScreen.SelectScienceBaseImprovementKind
  else if Action = 'improveok' then Wanted := RuinsTalkScreen.AcceptScienceBaseImprovement
  else if Action = 'noimprove' then Wanted := RuinsTalkScreen.DeclineScienceBaseRepeatImprovement
  else if Action = 'sbrepair' then Wanted := RuinsTalkScreen.ShowScienceBaseRepairDialog
  else if Action = 'sbrepairquote' then Wanted := RuinsTalkScreen.ShowScienceBaseRepairQuote
  else if Action = 'sbrepairok' then Wanted := RuinsTalkScreen.AcceptScienceBaseRepair
  else if Action = 'satellite' then Wanted := RuinsTalkScreen.ShowScienceBaseSatelliteOfferDialog
  else if Action = 'buysatellite' then Wanted := RuinsTalkScreen.BuyScienceBaseSatellite
  else if Action = 'wbrepair' then Wanted := RuinsTalkScreen.ShowMilitaryBaseRepairDialog
  else if Action = 'wbrepairquote' then Wanted := RuinsTalkScreen.ShowMilitaryBaseRepairQuote
  else if Action = 'wbrepairok' then Wanted := RuinsTalkScreen.AcceptMilitaryBaseRepair
  else if Action = 'programs' then Wanted := RuinsTalkScreen.ShowMilitaryBaseProgramsDialog
  else if Action = 'takeprograms' then Wanted := RuinsTalkScreen.AcceptMilitaryBasePrograms
  else if Action = 'warop' then Wanted := RuinsTalkScreen.ShowMilitaryBaseWarOperationDialog
  else if Action = 'warok' then Wanted := RuinsTalkScreen.AcceptMilitaryBaseWarOperation
  else if Action = 'pbrepair' then Wanted := RuinsTalkScreen.ShowPirateBaseRepairDialog
  else if Action = 'pbrepairok' then Wanted := RuinsTalkScreen.AcceptPirateBaseRepair
  else if Action = 'pbnodes' then Wanted := RuinsTalkScreen.ShowPirateBaseNodeDialog
  else if Action = 'buypbnodes' then Wanted := RuinsTalkScreen.BuyPirateBaseNodes
  else if Action = 'pbprograms' then Wanted := RuinsTalkScreen.ShowPirateBaseProgramDialog
  else if Action = 'buypbprogram' then Wanted := RuinsTalkScreen.BuyPirateBaseProgram
  else if Action = 'side' then Wanted := RuinsTalkScreen.ShowPirateBaseSideChangeDialog
  else if Action = 'sideok' then Wanted := RuinsTalkScreen.AcceptPirateBaseSideChange
  else if Action = 'chameleon' then Wanted := RuinsTalkScreen.ShowPirateBaseChameleonDialog
  else if Action = 'buychameleon' then Wanted := RuinsTalkScreen.BuyPirateBaseChameleon
  else if Action = 'cblicense' then Wanted := RuinsTalkScreen.ShowDominionPirateLicenseDialog
  else if Action = 'buylicense' then Wanted := RuinsTalkScreen.BuyDominionPirateLicense
  else if Action = 'cbimprove' then Wanted := RuinsTalkScreen.ShowDominionImprovementDialog
  else if Action = 'cbimproveask' then Wanted := RuinsTalkScreen.ShowDominionImprovementItems
  else if Action = 'cbimproveitem' then Wanted := RuinsTalkScreen.ShowDominionImprovementQuote
  else if Action = 'cbimproveok' then Wanted := RuinsTalkScreen.AcceptDominionImprovement
  else if Action = 'cbnoimprove' then Wanted := RuinsTalkScreen.DeclineDominionRepeatImprovement
  else if Action = 'cbship' then Wanted := RuinsTalkScreen.ShowDominionShipConstructionDialog
  else if Action = 'cbpart' then
  begin
    // A part from the shop, else from the hold, else from the storage.
    Result := AnswerWithCallback(RuinsTalkScreen.SelectConstructionShopItem, Nth);
    if Result = nil then
      Result := AnswerWithCallback(RuinsTalkScreen.SelectConstructionHeldItem, Nth);
    if Result = nil then
      Result := AnswerWithCallback(RuinsTalkScreen.SelectConstructionStoredItem, Nth);
    Exit;
  end
  else if Action = 'cbskip' then Wanted := RuinsTalkScreen.SkipConstructionItem
  else if Action = 'cbbuild' then Wanted := RuinsTalkScreen.CompleteDominionConstruction
  else if Action = 'cbwar' then Wanted := RuinsTalkScreen.I_CBWarWithKlingAndCoalition
  else if Action = 'cbraid' then Wanted := RuinsTalkScreen.ShowDominionWarOperationDialog
  else if Action = 'raidok' then Wanted := RuinsTalkScreen.AcceptDominionWarOperation
  else if Action = 'cbtravel' then Wanted := RuinsTalkScreen.ShowDominionTravelDialog
  else if Action = 'travelpick' then Wanted := RuinsTalkScreen.ConfirmDominionTravel
  else if Action = 'travelok' then Wanted := RuinsTalkScreen.AcceptDominionTravel
  else if Action = 'cbcancel' then Wanted := RuinsTalkScreen.ShowDominionCancelTravelDialog
  else if Action = 'cancelok' then Wanted := RuinsTalkScreen.CancelDominionTravel
  else if Action = 'cbrelocate' then Wanted := RuinsTalkScreen.ShowDominionRelocationDialog
  else if Action = 'relocateok' then Wanted := RuinsTalkScreen.AcceptDominionRelocation
  else if Action = 'cbambush' then Wanted := RuinsTalkScreen.ShowDominionAmbushDialog
  else if Action = 'ambushok' then Wanted := RuinsTalkScreen.AcceptDominionAmbush
  else if Action = 'cbassault' then Wanted := RuinsTalkScreen.ShowDominionAssaultDialog
  else if Action = 'assaultok' then Wanted := RuinsTalkScreen.AcceptDominionAssault
  else
    raise Exception.CreateFmt('unknown station answer "%s"', [Action]);
  Result := AnswerWithCallback(Wanted, Nth);
end;

function ClickAnswer(const Which: string): Boolean;
var
  Row: TObjectGI;
  Center: TPoint;
  Description: string;
begin
  Row := PickAnswer(Which, Description);
  Result := Row <> nil;
  if not Result then
    Exit;
  ScrollIntoView(Row);
  Center := ControlCenter(Row);
  TestLogW('  answer "' + AnswerText(Row) + UnicodeString(Format('" at %d,%d', [Center.X, Center.Y])));
  QueueClick(Center.X, Center.Y, False);
end;

// --- running --------------------------------------------------------------------------------

procedure TakeShot(const Name: string);
var
  Loop: TMessageLoopGI;
  Dir: string;
begin
  Loop := TopLoop;
  if Loop = nil then
  begin
    TestLog('shot ' + Name + ': no screen');
    Exit;
  end;
  Dir := string(GetGameUserDirectory) + 'Autotest\';
  ForceDirectories(Dir);
  Inc(ShotCount);
  Loop.CaptureScreenshotTo(AnsiString(Format('%s%.2d-%s.png', [Dir, ShotCount, Name])));
  TestLog(Format('shot %.2d-%s (screen %s)', [ShotCount, Name, ScreenName(Ord(CurrentScreenId))]));
end;

procedure Finish(Code: Integer; const Text: string);
begin
  if Outcome <> ResultRunning then
    Exit;
  if Code = ResultPassed then
    TestLog('PASSED: ' + Text)
  else
  begin
    LogGameMessage(gllError, 'autotest', UnicodeString(Format('FAILED at line %d: %s', [LineIndex, Text])));
    try
      TakeShot('failure');
    except
    end;
  end;
  Outcome := Code;
  FinishTime := GetTickCount64;
  ExitScreenLoop := True;
  PostGameMessage(WM_CLOSE, 0, 0);
end;

// cheat keller: Keller as the Keller series' mission leaves him (KellerMissionState 5): in
// hyperspace in the human's star, his black hole (type 4, from the star to itself) open there, as
// TKling.OpenKellerMissionHole makes it but with no reinforcements. A ranger that goes into the
// hole meets him in its arcade (ArcadeKellerEncounter). The hole stays 30 days more than usual.
procedure OpenKellerHole(Human: TPlayer);
var
  Star: TStar;
  Hole: THole;
  Radius: Single;
begin
  if KellerShip = nil then
    raise Exception.Create('no Keller in the galaxy');
  if Galaxy.KellerLeaveTurn <> 0 then
    raise Exception.Create('Keller has left');
  if KellerShip.ScriptShip = nil then
    raise Exception.Create('Keller is in no script (MS_Keller)');
  Star := Human.CurrentStar;
  if KellerShip.CurrentStar <> Star then
  begin
    KellerShip.CurrentStar.Ships.Delete(KellerShip.CurrentStar.Ships.IndexOf(KellerShip));
    Dec(KellerShip.CurrentStar.ShipTypeCounts[stKling]);
    KellerShip.CurrentStar := Star;
    Star.Ships.Add(KellerShip);
    Inc(Star.ShipTypeCounts[stKling]);
  end;
  KellerShip.OrderNone(False);
  KellerShip.CurrentPlanet := nil;
  KellerShip.Order := soJump;
  KellerShip.OrderTarget := Star;
  KellerShip.OrderAbsolute := False;
  KellerShip.OrderDestination := MakePointF(0.0, 0.0);
  KellerShip.OrderStateData := 2;
  KellerShip.InHyperspace := True;
  Hole := THole.Create;
  Hole.InitializeGraphic('');
  Hole.Graphic.SetState(1);
  Hole.Star1 := Star;
  Hole.Star2 := Star;
  Hole.HoleType := 4;
  Hole.CreatedTurn := Galaxy.CurrentTurn + 30;
  Radius := Star.SafeRadius + 100;
  if Radius < 1500 then
    Radius := 1500;
  Hole.Position1 := MakePointF(Radius, 0);
  Hole.Position2 := MakePointF(100000, 100000);
  Galaxy.Holes.Add(Hole);
  Galaxy.KellerTargetStar := Star;
  Galaxy.KellerMissionState := 5;
  TestLogW(WideFormat('  Keller (ship %d) in hyperspace at star %d %s, his hole %d there',
      [KellerShip.Id, Star.Id, Star.Name, Hole.Id]));
end;

// cheat kellerdefeat: Keller's ship in the arcade takes its last hit (he breaks up, his reward
// drops, his talk follows).
procedure DefeatArcadeKeller;
begin
  if (CurrentScreenId <> screenArcadeBattle) or (KellerArcadeShip = nil) then
    raise Exception.Create('no Keller in an open arcade');
  if KellerArcadeShip.Health <= 0 then
    raise Exception.Create('Keller is beaten already');
  KellerArcadeShip.ApplyDamage(KellerArcadeShip.Health, nil, False);
  TestLog('  Keller beaten in the arcade');
end;

// cheat arcadeexit: what a flight through the arcade may leave on the ship, then its way out.
procedure ExitArcade(Hull: Integer);
var
  I: Integer;
  Human: TPlayer;
  Item: TItem;
begin
  Human := GetPlayer;
  if (CurrentScreenId <> screenArcadeBattle) or (Human = nil) or (PlayerArcadeShip = nil) then
    raise Exception.Create('no arcade is open');
  PlayerArcadeShip.Health := Hull;
  for I := 0 to Human.Inventory.Count - 1 do
  begin
    Item := TItem(Human.Inventory[I]);
    if (Item is TEquipment) and not (Item is THull) then
    begin
      Item := TEquipment(Item).Clone;
      TEquipment(Item).EquippedFlag := 0;
      Human.Inventory.Add(Item);
      LogGameMessage(gllInfo, 'autotest', WideFormat('  picked up item %d', [Item.Id]));
      Break;
    end;
  end;
  if Human.GetCargoFreeSpace >= 3 then
  begin
    Inc(Human.CargoGoods[0].Count, 3);
    Human.RefreshDerivedStats(True);
  end;
  ArcadeBattleScreen.BeginBattleExit;
end;

var
  QuestEnd: TQuestEnd = nil;

procedure TQuestEnd.Tick(Timer: PCallbackTimerGI; UserData: PtrInt);
begin
  PlanetQuestScreen.CancelCallbackTimer(Timer);
  if (CurrentScreenId <> screenPlanetQuest) or (PlanetQuestScreen.Quest = nil) then
    Exit;
  case Kind of
    0: PlanetQuestScreen.CompleteQuestSuccess(0);
    1: PlanetQuestScreen.CompleteQuestFailure(0);
  else
    PlanetQuestScreen.CompleteQuestDeath(0);
  end;
end;

// cheat arcadelose: the ranger's ship in the arcade takes hits until it is destroyed (the defeat;
// in co-op the passage ends and the ranger goes into its capsule at the hole's exit star).
procedure LoseArcade;
var
  Tries: Integer;
begin
  if (CurrentScreenId <> screenArcadeBattle) or (GetPlayer = nil) or (PlayerArcadeShip = nil) then
    raise Exception.Create('no arcade is open');
  Tries := 0;
  while (PlayerArcadeShip <> nil) and (PlayerArcadeShip.Health > 0) and (Tries < 100) do
  begin
    PlayerArcadeShip.ApplyDamage(PlayerArcadeShip.Health + 1000, nil, False);
    Inc(Tries);
  end;
  TestLog('  the ranger''s ship destroyed in the arcade');
end;

procedure RunCommand(const ScriptLine: string);
var
  Line: string;
  Words: TStringList;
  Command, Text, Detail: string;
  Typed: UnicodeString;
  Control, Row: TObjectGI;
  Center: TPoint;
  Index, I, Aimed: Integer;
  MapPoint: TPointF;
  Value: Int64;
  Timeout: Integer;
  Weapon: TWeapon;
  Target: TShip;
  Slot: TShopSlot;
  Hole: THole;
  Human: TPlayer;
  Choice: TCoopRangerChoice;
begin
  // p8-tests: "@host <command>" runs only where the host plays its own ranger, "@server <command>"
  // only on a server running a host's script (run-net.ps1 -Server, a stand-in on slot 0).
  Line := Trim(ScriptLine);
  if (LowerCase(Copy(Line, 1, 6)) = '@host ') or (LowerCase(Copy(Line, 1, 8)) = '@server ') then
  begin
    if (LowerCase(Copy(Line, 1, 6)) = '@host ') = (CoopServerMode and CoopTestStandIn) then
    begin
      TestLog(Format('line %d: skipped here: %s', [LineIndex, Line]));
      Exit;
    end;
    Line := Trim(Copy(Line, Pos(' ', Line) + 1, MaxInt));
  end;
  Words := TStringList.Create;
  try
    Words.Delimiter := ' ';
    Words.StrictDelimiter := False;
    Words.DelimitedText := Line;
    if Words.Count = 0 then
      Exit;
    Command := LowerCase(Words[0]);
    Text := Trim(Copy(Trim(Line), Length(Words[0]) + 1, MaxInt));
    TestLog(Format('line %d: %s', [LineIndex, Trim(Line)]));
    if Command = 'pause' then
      StepPause := StrToInt(Words[1])
    else if Command = 'wait' then
      NextTime := GetTickCount64 + QWord(StrToInt(Words[1]))
    else if Command = 'waitfor' then
    begin
      Timeout := 60;
      if (Words.Count > 2) and (Copy(LowerCase(Words[Words.Count - 1]), 1, 8) = 'timeout=') then
      begin
        Timeout := StrToInt(Copy(Words[Words.Count - 1], 9, MaxInt));
        Words.Delete(Words.Count - 1);
      end;
      WaitCondition := Describe(Words, 1);
      WaitDeadline := GetTickCount64 + QWord(Timeout) * 1000;
      Waiting := True;
      LastSignature := '';
    end
    else if Command = 'key' then
    begin
      AddMicro(mkKey, 0, 0, KeyCode(Words[1]), True, 80);
      AddMicro(mkKey, 0, 0, KeyCode(Words[1]), False, StepPause);
    end
    else if (Command = 'keydown') or (Command = 'keyup') then
      // A key held down until its keyup (TAB for the players' table, p9-chat).
      AddMicro(mkKey, 0, 0, KeyCode(Words[1]), Command = 'keydown', StepPause)
    else if Command = 'type' then
    begin
      // The script is UTF-8: one character per WM_CHAR, as a keyboard layout sends them.
      Typed := UTF8Decode(Text);
      for I := 1 to Length(Typed) do
        AddMicro(mkChar, 0, 0, Ord(Typed[I]), False, 40);
      NextTime := GetTickCount64 + QWord(StepPause);
    end
    else if (Command = 'click') or (Command = 'rclick') then
    begin
      if (Words.Count >= 3) and (StrToIntDef(Words[1], -1) >= 0) then
        QueueClick(StrToInt(Words[1]), StrToInt(Words[2]), Command = 'rclick')
      else
      begin
        // Wait for the control to be shown and enabled, then click its centre.
        Timeout := 60;
        if (Words.Count > 2) and (Copy(LowerCase(Words[2]), 1, 8) = 'timeout=') then
          Timeout := StrToInt(Copy(Words[2], 9, MaxInt));
        WaitCondition := 'control=' + Words[1];
        WaitDeadline := GetTickCount64 + QWord(Timeout) * 1000;
        Waiting := True;
        ClickAfterWait := Words[1];
        ClickAfterWaitRight := Command = 'rclick';
      end;
    end
    else if Command = 'storageclick' then
    begin
      if (LowerCase(Words[1]) <> 'hull') and (LowerCase(Words[1]) <> 'item') then
        raise Exception.CreateFmt('storageclick: hull or item, not "%s"', [Words[1]]);
      WaitCondition := 'control=' + StorageItemControl(LowerCase(Words[1]) = 'hull');
      WaitDeadline := GetTickCount64 + 10000;
      Waiting := True;
      ClickAfterWait := Copy(WaitCondition, 9, MaxInt);
      ClickAfterWaitRight := False;
    end
    else if Command = 'holdclick' then
    begin
      WaitCondition := 'control=' + HoldSlotControl(LowerCase(Words[1]));
      WaitDeadline := GetTickCount64 + 10000;
      Waiting := True;
      ClickAfterWait := Copy(WaitCondition, 9, MaxInt);
      ClickAfterWaitRight := False;
    end
    else if Command = 'hangarclick' then
    begin
      if LowerCase(Words[1]) <> 'tranc' then
        raise Exception.CreateFmt('hangarclick: tranc, not "%s"', [Words[1]]);
      if HangarTranclucatorControl = '' then
        raise Exception.Create('the hangar does not show the tranclucator');
      WaitCondition := 'control=' + HangarTranclucatorControl;
      WaitDeadline := GetTickCount64 + 10000;
      Waiting := True;
      ClickAfterWait := Copy(WaitCondition, 9, MaxInt);
      ClickAfterWaitRight := True;
    end
    else if Command = 'starclick' then
    begin
      MapPoint := StarMapPoint(Words);
      Center := Types.Point(Round(MapPoint.X), Round(MapPoint.Y));
      StarMapScreen.SetMapCenterManually(Center);
      Center := StarMapScreen.MapControls.ToAbsolutePoint(Center);
      TestLog(Format('  map at %d,%d', [Center.X, Center.Y]));
      QueueClick(Center.X, Center.Y, False);
      if LowerCase(Words[Words.Count - 1]) = 'double' then
      begin
        AddMicro(mkButton, Center.X, Center.Y, $0203, True, 90);   // WM_LBUTTONDBLCLK
        AddMicro(mkButton, Center.X, Center.Y, WM_LBUTTONDOWN + 1, False, StepPause);
      end;
    end
    else if Command = 'mapclick' then
    begin
      if LowerCase(Words[1]) = 'loot' then
        Index := -1
      else
        Index := StrToInt(Words[1]) - 1;
      if not UninhabitedPlanetScreen.AutotestMapPoint(Index, Center) then
        raise Exception.CreateFmt('nothing to click for %s on the research map', [Words[1]]);
      TestLog(Format('  map %s at %d,%d', [Words[1], Center.X, Center.Y]));
      QueueClick(Center.X, Center.Y, False);
    end
    else if Command = 'clickuntil' then
    begin
      RepeatPoint := Types.Point(StrToInt(Words[1]), StrToInt(Words[2]));
      RepeatAnswer := '';
      RepeatCondition := Describe(Words, 3);
      RepeatLeft := 40;
    end
    else if Command = 'answeruntil' then
    begin
      RepeatAnswer := Words[1];
      RepeatCondition := Describe(Words, 2);
      RepeatLeft := 40;
    end
    else if Command = 'answers' then
      LogAnswers
    else if Command = 'answer' then
    begin
      if not ClickAnswer(Text) then
      begin
        LogAnswers;
        raise Exception.CreateFmt('no answer "%s"', [Text]);
      end;
    end
    else if (Command = 'govanswer') or (Command = 'stationanswer') then
    begin
      if Command = 'govanswer' then
        Row := GovernmentAnswer(LowerCase(Words[1]))
      else
      begin
        Index := 1;
        if Words.Count > 2 then
          Index := StrToInt(Words[2]);
        Row := StationAnswer(LowerCase(Words[1]), Index);
      end;
      if Row = nil then
      begin
        LogAnswers;
        raise Exception.CreateFmt('no %s "%s"', [Command, Words[1]]);
      end;
      ScrollIntoView(Row);
      Center := ControlCenter(Row);
      TestLogW('  answer "' + AnswerText(Row) + UnicodeString(Format('" at %d,%d', [Center.X, Center.Y])));
      QueueClick(Center.X, Center.Y, False);
    end
    else if Command = 'talk' then
    begin
      if CurrentScreenId <> screenStarMap then
        raise Exception.Create('the star map is not open');
      // As a click: not under a dialog (a client's "waiting for the day" box, p8-tests).
      if DialogOpen then
        raise Exception.Create('a dialog is open: the talk is not at the orders');
      Target := TalkTarget(LowerCase(Words[1]));
      if Target = nil then
        raise Exception.CreateFmt('no ship "%s" to talk with', [Words[1]]);
      TestLogW(WideFormat('  talking with %d %s', [Target.Id, Target.Name]));
      StarMapScreen.TalkWithShipSoon(Target);
    end
    else if Command = 'talkanswer' then
    begin
      Row := TalkAnswer(Words[1]);
      if Row = nil then
      begin
        if (Words.Count > 2) and (Words[2] = '?') then
        begin
          TestLog(Format('  no talk answer %s, skipped', [Words[1]]));
          Exit;
        end;
        LogAnswers;
        raise Exception.CreateFmt('no talkanswer "%s"', [Words[1]]);
      end;
      ScrollIntoView(Row);
      Center := ControlCenter(Row);
      TestLogW('  answer "' + AnswerText(Row) + UnicodeString(Format('" at %d,%d', [Center.X, Center.Y])));
      QueueClick(Center.X, Center.Y, False);
    end
    else if (Command = 'move') and (Words[1] = 'face') then
    begin
      if not CoopPortraitCenter(StrToInt(Words[2]) - 1, Center) then
        raise Exception.Create('no portrait ' + Words[2]);
      AddMicro(mkMove, Center.X, Center.Y, 0, False, StepPause);
    end
    else if Command = 'move' then
      AddMicro(mkMove, StrToInt(Words[1]), StrToInt(Words[2]), 0, False, StepPause)
    else if Command = 'shot' then
      TakeShot(Words[1])
    else if Command = 'dumpui' then
    begin
      TestLog('controls of screen ' + ScreenName(Ord(CurrentScreenId)) + ':');
      if TopLoop <> nil then
        DumpControls(TopLoop.RootUiObject, 0);
    end
    else if Command = 'dumpstyle' then
    begin
      // The game's UI style data under a path ('' all of it), for finding art for new windows.
      ForceDirectories(string(GetGameUserDirectory) + 'Autotest');
      if Words.Count > 1 then
        UiStyleConfig.GetBlockByPath(WideString(Words[1])).SaveTextFile(
            PWideChar(GetGameUserDirectory + 'Autotest\style.txt'), False, False)
      else
        UiStyleConfig.SaveTextFile(PWideChar(GetGameUserDirectory + 'Autotest\style.txt'), False, False);
    end
    else if Command = 'dumpart' then
    begin
      if Words.Count > 2 then
        DumpArt(Words[1], Words[2])
      else
        DumpArt(Words[1], '');
    end
    else if Command = 'set' then
    begin
      Index := 2;
      Value := ReadValue(Words, Index);
      // set <var> <value> [+|- <value> ...]
      while (Index + 1 < Words.Count) and ((Words[Index] = '+') or (Words[Index] = '-')) do
        if Words[Index] = '+' then
        begin
          Inc(Index);
          Value := Value + ReadValue(Words, Index);
        end
        else
        begin
          Inc(Index);
          Value := Value - ReadValue(Words, Index);
        end;
      Vars.Values[LowerCase(Words[1])] := IntToStr(Value);
      TestLog(Format('  $%s = %d', [LowerCase(Words[1]), Value]));
    end
    else if Command = 'assert' then
    begin
      if not Evaluate(Text, Detail) then
        Finish(ResultFailed, 'assert ' + Text + ' (' + Detail + ')')
      else
        TestLog('  ok ' + Detail);
    end
    else if Command = 'cheat' then
    begin
      if LowerCase(Words[1]) = 'seed' then
        AutotestNewGameSeed := StrToInt(Words[2])
      else if LowerCase(Words[1]) = 'money' then
        HumanAt(Words[2]).SetMoney(StrToInt(Words[3]))
      else if LowerCase(Words[1]) = 'policy' then
      begin
        // Days left of its medical policy (its end is news in the day: GalaxyNews.MedPolicy.End).
        HumanAt(Words[2]).MedicalPolicyTicks := StrToInt(Words[3]);
      end
      else if LowerCase(Words[1]) = 'achievement' then
      begin
        if LowerCase(Words[3]) = 'unlock' then
          TryUnlockAchievementFor(HumanAt(Words[2]), WideString(UpperCase(Words[4])))
        else if LowerCase(Words[3]) = 'add' then
          TryAddAchievementProgressFor(HumanAt(Words[2]), WideString(UpperCase(Words[4])), StrToInt(Words[5]))
        else if LowerCase(Words[3]) = 'set' then
          TrySetAchievementProgressFor(HumanAt(Words[2]), WideString(UpperCase(Words[4])), StrToInt(Words[5]))
        else
          raise Exception.Create('cheat achievement <human> <unlock|add|set> <KEY> [n]');
      end
      else if LowerCase(Words[1]) = 'exp' then
        // As a battle or a delivered cargo gives it; the rating places follow on the next day.
        HumanAt(Words[2]).GainExperience(StrToInt(Words[3]), esUnscaled)
      else if LowerCase(Words[1]) = 'hull' then
        HumanAt(Words[2]).GetHull.HullPoints := StrToInt(Words[3])
      else if LowerCase(Words[1]) = 'nodes' then
        // The nodes the ranger has in the ranger centres (BaseNodes).
        HumanAt(Words[2]).BaseNodes := StrToInt(Words[3])
      else if LowerCase(Words[1]) = 'pirateclan' then
        // In the pirate clan: a pirate base offers it to change sides.
        HumanAt(Words[2]).PirateClanReal := True
      else if LowerCase(Words[1]) = 'career' then
      begin
        Human := HumanAt(Words[2]);
        Human.CareerStatus[rcTrader] := 0;
        Human.CareerStatus[rcPirate] := 0;
        Human.CareerStatus[rcWarrior] := 0;
        if LowerCase(Words[3]) = 'trader' then
          Human.CareerStatus[rcTrader] := 100
        else if LowerCase(Words[3]) = 'pirate' then
          Human.CareerStatus[rcPirate] := 100
        else if LowerCase(Words[3]) = 'warrior' then
          Human.CareerStatus[rcWarrior] := 100
        else
          raise Exception.Create('career: trader, pirate or warrior');
      end
      else if LowerCase(Words[1]) = 'piraterank' then
        HumanAt(Words[2]).PirateRank := StrToInt(Words[3])
      else if LowerCase(Words[1]) = 'raisepiraterank' then
        ScriptRaisePirateRank(HumanAt(Words[2]))
      else if LowerCase(Words[1]) = 'govquest' then
        GiveDefendSystemQuest(HumanAt(Words[2]), StrToInt(Words[3]))
      else if LowerCase(Words[1]) = 'dominionage' then
      begin
        // The energy (RelocationAge) of the dominion in the human's star.
        if HumanAt(Words[2]).CurrentStar.Dominion = nil then
          raise Exception.Create('no dominion in the star');
        TRuins(HumanAt(Words[2]).CurrentStar.Dominion).RelocationAge := StrToInt(Words[3]);
      end
      else if LowerCase(Words[1]) = 'rankpoints' then
        // The military rank's points (enough of them: promoted at the next military base).
        HumanAt(Words[2]).RankPoints := StrToInt(Words[3])
      else if LowerCase(Words[1]) = 'disease' then
      begin
        // A disease (1..12) as an infection leaves it: progress below 100 (the doctor counts it).
        HumanAt(Words[2]).CaptainHealth[TCaptainHealthEffect(StrToInt(Words[3]))].Progress := 50;
        HumanAt(Words[2]).CaptainHealth[TCaptainHealthEffect(StrToInt(Words[3]))].AppliedTurn := Galaxy.CurrentTurn;
      end
      else if LowerCase(Words[1]) = 'uncharted' then
        HideNeighbourConstellation(HumanAt(Words[2]))
      else if LowerCase(Words[1]) = 'bubble' then
        AddOrUpdatePlayerBubbleFor(HumanAt(Words[2]), pmGalaxyNews, Galaxy.CurrentTurn, WideString('Test ' + Words[3]), WideString(Words[3]))
      else if LowerCase(Words[1]) = 'lostjump' then
      begin
        // As the orders of builds before p13-hyperspace left it.
        if not HumanAt(Words[2]).InHyperspace then
          raise Exception.Create('the human is not in hyperspace');
        HumanAt(Words[2]).OrderNone(False);
      end
      else if LowerCase(Words[1]) = 'focus' then
        RuntimeActive := Words[2] = 'on'
      else if LowerCase(Words[1]) = 'dominionshop' then
        StockDominionShop(HumanAt(Words[2]))
      else if LowerCase(Words[1]) = 'charted' then
      begin
        // Every constellation on the map (a dominion's portal offers only stars there).
        for I := 0 to Galaxy.Constellations.Count - 1 do
          if TConstellation(Galaxy.Constellations[I]).Id <> 20 then
            TConstellation(Galaxy.Constellations[I]).ShowToAll(True);
      end
      else if LowerCase(Words[1]) = 'relation' then
      begin
        if HumanAt(Words[2]).CurrentPlanet = nil then
          raise Exception.Create('the human is not on a planet');
        HumanAt(Words[2]).CurrentPlanet.ChangeRelationToRanger(HumanAt(Words[2]),
            StrToInt(Words[3]) - HumanAt(Words[2]).CurrentPlanet.RelationToShip(HumanAt(Words[2])));
      end
      else if LowerCase(Words[1]) = 'deadline' then
        SetQuestDeadlines(HumanAt(Words[2]), StrToInt(Words[3]))
      else if LowerCase(Words[1]) = 'today' then
        Galaxy.CurrentTurn := StrToInt(Words[2])
      else if LowerCase(Words[1]) = 'dominate' then
        DominateHumanStar(HumanAt(Words[2]))
      else if LowerCase(Words[1]) = 'hail' then
      begin
        CoopTestHailHuman := HumanAt(Words[2]);
        if LowerCase(Words[3]) = 'money' then
          CoopTestHailKind := Ord(tkMoneyDemand)
        else if LowerCase(Words[3]) = 'goods' then
          CoopTestHailKind := Ord(tkGoodsDemand)
        else if LowerCase(Words[3]) = 'truce' then
          CoopTestHailKind := Ord(tkTruceOffer)
        else if LowerCase(Words[3]) = 'attack' then
          CoopTestHailKind := Ord(tkAttack)
        else
          raise Exception.Create('cheat hail: money, goods, truce or attack');
        TestLog('  the hail comes in the next day');
      end
      else if LowerCase(Words[1]) = 'scriptrun' then
        RunScriptLine(Words[2], Trim(Copy(Text, Pos(Words[2], Text) + Length(Words[2]), MaxInt)))
      else if LowerCase(Words[1]) = 'scriptend' then
        EndHumanScript(Words[2], HumanAt(Words[3]))
      else if LowerCase(Words[1]) = 'musicend' then
        MusicManager.RequestFadeOut
      else if LowerCase(Words[1]) = 'scripttalk' then
      begin
        TalkTestHuman := HumanAt(Words[2]);
        TalkTestScript := Words[3];
        TalkTestDialog := Words[4];
        TalkTestDestroy := (Words.Count > 5) and (LowerCase(Words[5]) = 'destroy');
        CoopTestInDay := StartScriptTalk;
        TestLog('  the script talks in the next day');
      end
      else if LowerCase(Words[1]) = 'fuel' then
      begin
        HumanAt(Words[2]).GetFuelTanks.Fuel := StrToInt(Words[3]);
        HumanAt(Words[2]).RefreshDerivedStats(True);
      end
      else if LowerCase(Words[1]) = 'protoplasm' then
        AddProtoplasm(HumanAt(Words[2]), StrToInt(Words[3]), (Words.Count > 4) and (LowerCase(Words[4]) = 'same'))
      else if LowerCase(Words[1]) = 'micromodule' then
        AddMicroModule(HumanAt(Words[2]), LowerCase(Words[3]))
      else if LowerCase(Words[1]) = 'storehull' then
        StoreHullCopy(HumanAt(Words[2]))
      else if LowerCase(Words[1]) = 'tranclucator' then
        AddTranclucator(HumanAt(Words[2]))
      else if LowerCase(Words[1]) = 'satellite' then
        AddSatellite(HumanAt(Words[2]))
      else if LowerCase(Words[1]) = 'loot' then
        AddPlanetLoot(HumanAt(Words[2]))
      else if LowerCase(Words[1]) = 'script' then
        StartScriptFor(HumanAt(Words[2]), Words[3])
      else if LowerCase(Words[1]) = 'scriptowner' then
        SetScriptOwner(Words[2], StrToInt(Words[3]))
      else if LowerCase(Words[1]) = 'scriptarcade' then
      begin
        if (Words.Count > 4) and (LowerCase(Words[4]) = 'hole') then
        begin
          HoleArcadeHuman := HumanAt(Words[2]);
          HoleArcadeScript := Words[3];
          HoleEntryHook := AskHoleArcade;
          TestLog('  the arcade waits for its black hole');
        end
        else
          AskScriptArcade(HumanAt(Words[2]), Words[3]);
      end
      else if LowerCase(Words[1]) = 'scriptvar' then
        SetScriptVar(Words[2], Words[3], ValueAt(Words, 4))
      else if LowerCase(Words[1]) = 'battleresult' then
        // How the next planetary battles end while no battle engine is loaded (Robot.FRun).
        RobotTestResult := StrToInt(Words[2])
      else if LowerCase(Words[1]) = 'realbattles' then
        // Planetary battles run in robot_host.exe (off in autotests unless asked for).
      begin
        RobotHostDisabled := False;
        if Words.Count > 2 then
          RobotTestPlay := LowerCase(Words[2])
        else
          RobotTestPlay := '';
      end
      else if LowerCase(Words[1]) = 'battlemap' then
        // Every real battle is played on this map (the rest of the line, e.g. Training.cmap).
        RobotTestMap := WideString(Trim(Copy(Text, Pos('battlemap', Text) + Length('battlemap'), MaxInt)))
      else if LowerCase(Words[1]) = 'battlehold' then
        // How long such a test battle lasts, in ms (the game stays in the battle meanwhile).
        RobotTestHoldMs := StrToInt(Words[2])
      else if LowerCase(Words[1]) = 'arcadeexit' then
        ExitArcade(StrToInt(Words[2]))
      else if LowerCase(Words[1]) = 'arcadelose' then
        LoseArcade
      else if LowerCase(Words[1]) = 'keller' then
        OpenKellerHole(HumanAt(Words[2]))
      else if LowerCase(Words[1]) = 'kellerdefeat' then
        DefeatArcadeKeller
      else if LowerCase(Words[1]) = 'endgame' then
      begin
        if not CoopEndGame(StrToInt(Words[2]), (Words.Count > 3) and (LowerCase(Words[3]) = 'world')) then
        begin
          // Single play: as the original EndGame.
          GameEndReason := StrToInt(Words[2]);
          RequestedScreenId := screenGameEnd;
          TMessageLoopGI(RegisteredScreens[CurrentScreenId]).RequestClose(1);
        end;
      end
      else if LowerCase(Words[1]) = 'domiksdefeated' then
      begin
        Galaxy.BlazerSeriesResolvedTurn := Galaxy.CurrentTurn;
        Galaxy.KellerSeriesResolvedTurn := Galaxy.CurrentTurn;
        Galaxy.TerronSeriesResolvedTurn := Galaxy.CurrentTurn;
        TestLog('  the Dominators'' series resolved');
      end
      else if LowerCase(Words[1]) = 'dematerial' then
      begin
        HumanAt(Words[2]).ProgramCounts[prgDematerial] := 1;
        TestLog('  the dematerializer program in its computer');
      end
      else if LowerCase(Words[1]) = 'questdays' then
      begin
        // As a step of the open text quest that takes days does (TTextQuest -> AdvanceDays).
        if (CurrentScreenId <> screenPlanetQuest) or (QuestPlayerInterface = nil) or (PlanetQuestScreen.Quest = nil) then
          raise Exception.Create('no text quest is open');
        QuestPlayerInterface.AdvanceDays(StrToInt(Words[2]));
      end
      else if LowerCase(Words[1]) = 'questend' then
      begin
        // The open text quest ends as its last choice would end it (a long quest's random walk
        // may never get there).
        if (CurrentScreenId <> screenPlanetQuest) or (PlanetQuestScreen.Quest = nil) then
          raise Exception.Create('no text quest is open');
        if QuestEnd = nil then
          QuestEnd := TQuestEnd.Create;
        if LowerCase(Words[2]) = 'success' then
          QuestEnd.Kind := 0
        else if LowerCase(Words[2]) = 'failure' then
          QuestEnd.Kind := 1
        else if LowerCase(Words[2]) = 'death' then
          QuestEnd.Kind := 2
        else
          raise Exception.CreateFmt('unknown quest end %s', [Words[2]]);
        PlanetQuestScreen.ScheduleCallbackTimer(10, 10, QuestEnd.Tick, 0);
      end
      else
        raise Exception.CreateFmt('unknown cheat %s', [Words[1]]);
    end
    else if Command = 'endturns' then
    begin
      Timeout := 600;
      if (Words.Count > 2) and (Copy(LowerCase(Words[Words.Count - 1]), 1, 8) = 'timeout=') then
      begin
        Timeout := StrToInt(Copy(Words[Words.Count - 1], 9, MaxInt));
        Words.Delete(Words.Count - 1);
      end;
      TurnsCondition := Describe(Words, 1);
      TurnsDeadline := GetTickCount64 + QWord(Timeout) * 1000;
      TurnsEnded := 0;
      TurnsActive := True;
      LastSignature := '';
    end
    else if Command = 'questplay' then
    begin
      Timeout := 600;
      if (Words.Count > 2) and (Copy(LowerCase(Words[Words.Count - 1]), 1, 8) = 'timeout=') then
      begin
        Timeout := StrToInt(Copy(Words[Words.Count - 1], 9, MaxInt));
        Words.Delete(Words.Count - 1);
      end;
      QuestCondition := Describe(Words, 1);
      QuestDeadline := GetTickCount64 + QWord(Timeout) * 1000;
      RoamRandom := 2463534242 xor Cardinal(Galaxy.HumanPlayers.IndexOf(GetPlayer) + 1) * 104729;
      QuestSteps := 0;
      QuestActive := True;
      LastSignature := '';
    end
    else if Command = 'roam' then
    begin
      Timeout := 3600;
      if (Words.Count > 2) and (Copy(LowerCase(Words[Words.Count - 1]), 1, 8) = 'timeout=') then
      begin
        Timeout := StrToInt(Copy(Words[Words.Count - 1], 9, MaxInt));
        Words.Delete(Words.Count - 1);
      end;
      RoamCondition := Describe(Words, 1);
      RoamDeadline := GetTickCount64 + QWord(Timeout) * 1000;
      RoamRandom := 2463534242 xor Cardinal(Galaxy.HumanPlayers.IndexOf(GetPlayer) + 1) * 7919;
      RoamLegs := 0;
      RoamJumps := 0;
      RoamStops := 0;
      RoamTurns := 0;
      RoamStayLeft := 0;
      RoamStopTurn := -1;
      RoamLastTarget := nil;
      RoamActive := True;
      LastSignature := '';
    end
    else if Command = 'holdsnapshots' then
    begin
      CoopTestHoldSnapshots := SameText(Words[1], 'on');
      LogGameMessage(gllInfo, 'autotest', 'Snapshots held: ' + Words[1]);
    end
    else if Command = 'crash' then
    begin
      LogGameMessage(gllInfo, 'autotest', 'Crash: the process dies now');
      {$ifdef windows}
      TerminateProcessNow(GetCurrentProcessNow, 9);
      {$endif}
      Halt(9);
    end
    else if Command = 'room' then
    begin
      // p9-room: this guest's change of the room (or the host's setting).
      if Words.Count < 3 then
        raise Exception.Create('room ready|place|choice|set ...');
      if SameText(Words[1], 'ready') then
        CoopRoomSetReady(SameText(Words[2], 'on'))
      else if SameText(Words[1], 'place') then
        CoopRoomTakePlace(StrToInt(Words[2]) - 1)
      else if SameText(Words[1], 'set') and (Words.Count >= 4) then
        CoopRoomChangeSetting(UnicodeString(Words[2]), StrToInt(Words[3]))
      else if SameText(Words[1], 'choice') and (Words.Count >= 10) then
      begin
        Choice := CoopDefaultRangerChoice(UTF8Decode(Words[2]));
        Choice.Race := TOwnerId(StrToInt(Words[3]));
        Choice.Preset := StrToInt(Words[4]);
        Choice.Portrait := StrToInt(Words[5]);
        Choice.Skills[0] := TPilotSkill(StrToInt(Words[6]));
        Choice.Skills[1] := TPilotSkill(StrToInt(Words[7]));
        Choice.Items[0] := StrToInt(Words[8]);
        Choice.Items[1] := StrToInt(Words[9]);
        CoopRoomSetChoice(Choice);
      end
      else
        raise Exception.Create('room ready on|off, room place <n>, room set <key> <value>, '
            + 'room choice <name> <race> <preset> <portrait> <skill> <skill> <item> <item>');
      LogGameMessage(gllInfo, 'autotest', 'Room: ' + Line);
    end
    else if Command = 'newplayerid' then
    begin
      // p9-continue: this profile is a new player from now on (its player id made again).
      CoopNewPlayerId;
    end
    else if Command = 'netcut' then
    begin
      // The network 'unplugged' (on) or back (off), as a pulled cable (p7-reconnect).
      if SameText(Words[1], 'on') then
        CoopNetCut := 1
      else if SameText(Words[1], 'in') then
        CoopNetCut := 2
      else if SameText(Words[1], 'off') then
        CoopNetCut := 0
      else
        raise Exception.Create('netcut on|in|off');
      LogGameMessage(gllInfo, 'autotest', 'Network ' + Words[1]);
    end
    else if Command = 'save' then
    begin
      // The game as F2 saves it, under that name in the profile's Save folder (p7-save).
      SaveManagerReturnScreenId := CurrentScreenId;
      if not SaveGameToFile(GetGameUserDirectory + 'Save\' + WideString(Words[1]) + '.sav', WideString(Words[1])) then
        raise Exception.CreateFmt('save %s failed', [Words[1]]);
    end
    else if Command = 'loadsave' then
    begin
      // In the save list opened for loading: select the save of that name and press Load.
      if (CurrentScreenId <> screenSaveManager) or (SaveManagerMode <> smmLoad) then
        raise Exception.Create('loadsave: the save list is not open for loading');
      Index := -1;
      for I := 0 to SaveManagerScreen.Slots.Count - 1 do
        if WideSameText(ExtractFileNameNoExtW(PSMSlot(SaveManagerScreen.Slots[I]).FileName), UTF8Decode(Text)) then
          Index := I;
      if Words[1] = '*' then
        Index := SaveManagerScreen.FindNewestSlot;
      if Index < 0 then
        raise Exception.CreateFmt('loadsave: no save %s', [Words[1]]);
      SaveManagerScreen.SelectSlot(Index);
      SaveManagerScreen.LoadClicked(nil);
    end
    else if Command = 'selectsave' then
    begin
      if CurrentScreenId <> screenSaveManager then
        raise Exception.Create('selectsave: the save list is not open');
      Index := SaveManagerScreen.FindNewestSlot;
      if Index < 0 then
        raise Exception.Create('selectsave: no save');
      SaveManagerScreen.SelectSlot(Index);
      TestLogW('  selected ' + PSMSlot(SaveManagerScreen.Slots[Index]).FileName);
    end
    else if Command = 'planets' then
      LogPlanets
    else if Command = 'stations' then
      LogStations
    else if Command = 'scripts' then
      LogScripts
    else if Command = 'teamjournal' then
      LogTeamJournal
    else if Command = 'dialogues' then
      LogStartingDialogues
    else if Command = 'shopbuy' then
    begin
      if CurrentScreenId <> screenEquipmentShop then
        raise Exception.Create('the equipment shop is not open');
      Slot := CheapestShopSlot(LowerCase(Text) = 'weapon');
      if Slot = nil then
        raise Exception.Create('no item in the shop that the ranger can buy');
      TestLogW(WideFormat('  buying %s (item %d) for %d', [Slot.Item.GetDisplayName, Slot.Item.Id, ShopItemPurchasePrice(Slot.Item)]));
      Center := ControlCenter(Slot.SlotImage);
      QueueClick(Center.X, Center.Y, False);
    end
    else if Command = 'land' then
    begin
      // The order a click on the planet in the star map gives (TfStarMap).
      if StarPlanet(Text) = nil then
      begin
        LogPlanets;
        raise Exception.CreateFmt('no planet %s', [Text]);
      end;
      GetPlayer.OrderLanding(StarPlanet(Text), False);
      StarMapScreen.FilmOrdersGiven;
      TestLogW('  landing on ' + StarPlanet(Text).Name);
    end
    else if Command = 'hole' then
    begin
      // The order a click on a black hole of the star in the star map gives (TfStarMap).
      Hole := nil;
      for Index := 0 to Galaxy.Holes.Count - 1 do
        if (THole(Galaxy.Holes[Index]).Star1 = GetPlayer.CurrentStar)
            and ((Words.Count < 2) or (LowerCase(Words[1]) <> 'keller') or (THole(Galaxy.Holes[Index]).HoleType = 4)) then
        begin
          Hole := THole(Galaxy.Holes[Index]);
          Break;
        end;
      if Hole = nil then
        raise Exception.Create('no black hole in the star');
      GetPlayer.FollowTarget := nil;
      GetPlayer.OrderJumpHole(Hole, False);
      GetPlayer.BuildOrderMovementPath(FullPathNodeLimit);
      StarMapScreen.FilmOrdersGiven;
      TestLogW(WideFormat('  into the hole %d to %s', [Hole.Id, Hole.Star2.Name]));
    end
    else if Command = 'capsulepick' then
    begin
      // The order a click on a teammate's capsule pod in the star map gives (TfStarMap: the
      // ship under the pod, followed near).
      Human := HumanAt(Text);
      if not IsCapsuleInSpace(Human) or (Human.CurrentStar <> GetPlayer.CurrentStar) then
        raise Exception.CreateFmt('no capsule of human %s in the star', [Text]);
      GetPlayer.FollowTarget := nil;
      GetPlayer.OrderFollowShip(Human, fmFollowNear, False);
      GetPlayer.BuildOrderMovementPath(FullPathNodeLimit);
      TestLogW(WideFormat('  to the capsule of %s, %.0f away', [Human.Name, PointDistance(GetPlayer.Position, Human.Position)]));
    end
    else if Command = 'terron' then
    begin
      // The orders clicks on the Terron's star in the galaxy map and on the Terron give.
      if TerronShip = nil then
        raise Exception.Create('no Terron');
      if TerronShip.CurrentStar = GetPlayer.CurrentStar then
      begin
        GetPlayer.OrderLanding(TerronShip, False);
        TestLogW('  docking at the Terron in ' + TerronShip.CurrentStar.Name);
      end
      else
      begin
        GetPlayer.OrderJump(TerronShip.CurrentStar, False);
        TestLogW('  jump to the Terron''s star ' + TerronShip.CurrentStar.Name);
      end;
    end
    else if Command = 'dock' then
    begin
      // The order a click on the station in the star map gives (TfStarMap).
      if StarStation(Text) = nil then
        raise Exception.CreateFmt('no station %s in the star', [Text]);
      GetPlayer.OrderLanding(StarStation(Text), False);
      StarMapScreen.FilmOrdersGiven;
      TestLogW(WideFormat('  docking at %d %s', [StarStation(Text).Id, StarStation(Text).Name]));
    end
    else if Command = 'closebubbles' then
      CloseBubbles
    else if Command = 'aim' then
    begin
      Aimed := 0;
      for Index := 0 to 4 do
      begin
        Weapon := GetPlayer.FindEquippedItemInSlot(WeaponCategoryItemType, Index) as TWeapon;
        Target := NearestShipInRange(GetPlayer, Weapon);
        if Target <> nil then
        begin
          Weapon.Target := Target;
          Inc(Aimed);
          TestLogW(WideFormat('  weapon %d at %s', [Index + 1, Target.Name]));
        end;
      end;
      StarMapScreen.FilmOrdersGiven;
      if Aimed = 0 then
        raise Exception.Create('no ship in the range of a weapon');
    end
    else if Command = 'log' then
      TestLog('  ' + Text)
    else if Command = 'end' then
      Finish(ResultPassed, ScriptName)
    else
      raise Exception.CreateFmt('unknown command "%s"', [Command]);
  finally
    Words.Free;
  end;
end;

// Evaluate for the conditions that are waited for: without a galaxy they are not reached yet.
function EvaluateWaiting(const Condition: string; out Detail: string): Boolean;
begin
  try
    Result := Evaluate(Condition, Detail);
  except
    on E: ENoGalaxy do
    begin
      Result := False;
      Detail := 'no galaxy yet';
    end;
  end;
end;

// --- roam (checklist p4-soak) ---------------------------------------------------------------

var
  RoamAtStop: Boolean;
  RoamLastPlace: string;   // 'p<id>' or 's<id>': where the last landing order went

function RoamNext(Range: Integer): Integer;
begin
  RoamRandom := RoamRandom xor (RoamRandom shl 13);
  RoamRandom := RoamRandom xor (RoamRandom shr 17);
  RoamRandom := RoamRandom xor (RoamRandom shl 5);
  Result := Integer(RoamRandom mod Cardinal(Range));
end;

function RoamPlaceKey(Place: TObject): string;
begin
  if Place is TPlanet then
    Result := 'p' + IntToStr(TPlanet(Place).Id)
  else
    Result := 's' + IntToStr(TShip(Place).Id);
end;

// In space with no order: a jump on every third leg when a coalition star is in the fuel's
// range, else a landing at a coalition planet or a station of the star.
procedure RoamPickDestination;
var
  Human: TPlayer;
  Star, Other: TStar;
  Places: TList;
  I, Distance, Range: Integer;
  Planet: TPlanet;
  Ship: TShip;
  Place: TObject;
begin
  Human := GetPlayer;
  Star := Human.CurrentStar;
  if Star = nil then
    Exit;
  Places := TList.Create;
  try
    if (RoamLegs mod 3 = 2) and Human.HasPositiveSpeed then
    begin
      Range := Human.GetFuelLimitedJumpRange;
      for I := 0 to Galaxy.Stars.Count - 1 do
      begin
        Other := TStar(Galaxy.Stars[I]);
        Distance := Round(Sqrt(Sqr(Other.Position.X - Star.Position.X) + Sqr(Other.Position.Y - Star.Position.Y)));
        if (Other <> Star) and (Other.Status.ControlFaction = sfCoalition) and (Distance <= Range) then
          Places.Add(Other);
      end;
      if Places.Count > 0 then
      begin
        Other := TStar(Places[RoamNext(Places.Count)]);
        Human.OrderJump(Other, False);
        Inc(RoamLegs);
        Inc(RoamJumps);
        RoamLastPlace := '';
        TestLogW(WideFormat('  roam: jump from %s to %s (fuel %d, range %d)',
            [Star.Name, Other.Name, Human.GetFuelTanks.Fuel, Range]));
        Exit;
      end;
    end;
    for I := 0 to Star.Planets.Count - 1 do
    begin
      Planet := TPlanet(Star.Planets[I]);
      if not Planet.NoLanding and (Planet.OwnerId in [oiMaloc..oiGaal]) and (RoamPlaceKey(Planet) <> RoamLastPlace) then
        Places.Add(Planet);
    end;
    for I := 0 to Star.Ships.Count - 1 do
    begin
      Ship := Star.Ships[I];
      if (Ship is TRuins) and (Ship.TypeId in [rstRangerCenter, rstMilitaryBase, rstScienceBase, rstBusinessCenter, rstMedicalBase])
          and (RoamPlaceKey(Ship) <> RoamLastPlace) then
        Places.Add(Ship);
    end;
    if Places.Count = 0 then
    begin
      TestLogW('  roam: nowhere to land in ' + Star.Name);
      Exit;
    end;
    Place := TObject(Places[RoamNext(Places.Count)]);
    Human.OrderLanding(Place, False);
    Inc(RoamLegs);
    RoamLastPlace := RoamPlaceKey(Place);
    if Place is TPlanet then
      TestLogW(WideFormat('  roam: landing on %s in %s', [TPlanet(Place).Name, Star.Name]))
    else
      TestLogW(WideFormat('  roam: docking at %s in %s', [TShip(Place).Name, Star.Name]));
  finally
    Places.Free;
  end;
end;

function RoamClick(const Name: string): Boolean;
var
  Control: TObjectGI;
  Center: TPoint;
begin
  Control := FindControl(Name);
  Result := Control <> nil;
  if Result then
  begin
    Center := ControlCenter(Control);
    QueueClick(Center.X, Center.Y, False);
  end;
end;

function RoamEndTurn(const Why: string): Boolean;
begin
  Result := RoamClick('PM_EndTurn');
  if Result then
  begin
    Inc(RoamTurns);
    TestLog(Format('  roam: end turn (%s, human %d, day %d)',
        [Why, Galaxy.HumanPlayers.IndexOf(GetPlayer) + 1, Galaxy.CurrentTurn]));
  end;
end;

// One step of the bot when the game waits for this human. False: nothing it knows to do.
function RoamStep: Boolean;
var
  Human: TPlayer;
  Answer: TObjectGI;
  Center: TPoint;
begin
  Result := True;
  Human := GetPlayer;
  // A ship's hail opens its talk over the star map (p8-nohost): answer it as on the talk screen
  // (ENTER does not close a talk; p8-tests soak: a joint attack's hail held a guest 13 days).
  if TalkOpen and ClickAnswer('last') then
    Exit;
  if DialogOpen then
  begin
    // The co-op wait for the orders (CoopSession.WaitForOrders): nothing to answer.
    if (TopLoop is TMessageBoxGI) and ((TMessageBoxGI(TopLoop).Options = 0)
        or (TMessageBoxGI(TopLoop).Options and mbgNoEnterCancel <> 0)) then
      Exit;
    if TopLoop is TMessageBoxGI then
      TestLogW('  roam: ENTER on "' + Copy(TMessageBoxGI(TopLoop).MessageText, 1, 100) + '"')
    else
      TestLog('  roam: ENTER on the dialog');
    AddMicro(mkKey, 0, 0, VK_RETURN, True, 80);
    AddMicro(mkKey, 0, 0, VK_RETURN, False, StepPause);
    Exit;
  end;
  if (CurrentScreenId = screenTalk) and ClickAnswer('last') then
    Exit;
  if not Human.InNormalSpace then
  begin
    if not RoamAtStop then
    begin
      RoamAtStop := True;
      RoamStayLeft := RoamNext(3);
      RoamRepaired := False;
      RoamRefuelled := False;
      Inc(RoamStops);
    end;
    if CurrentScreenId = screenHangar then
    begin
      if not RoamRepaired then
      begin
        RoamRepaired := True;
        if RoamClick('ButRepair') then
          Exit;
      end;
      if not RoamRefuelled then
      begin
        RoamRefuelled := True;
        if RoamClick('ButRefuel') then
          Exit;
      end;
      if RoamClick('ButTakeOff') then
      begin
        Inc(RoamTurns);
        TestLog(Format('  roam: take-off (human %d, day %d)', [Galaxy.HumanPlayers.IndexOf(GetPlayer) + 1, Galaxy.CurrentTurn]));
        Exit;
      end;
    end
    else if (RoamStayLeft > 0) and RoamEndTurn('stay') then
    begin
      Dec(RoamStayLeft);
      Exit;
    end
    else if (CurrentScreenId = screenPlanetNO) and (RoamClick('ButTakeoff') or RoamClick('ButTakeOff')) then
    begin
      Inc(RoamTurns);
      TestLog('  roam: take-off from an uninhabited planet');
      Exit;
    end
    else if RoamClick('PR_Hangar') or RoamClick('PP_Hangar') then
      Exit
    else if CurrentScreenId = screenGovernment then
    begin
      Answer := GovernmentAnswer('exit');
      if Answer <> nil then
      begin
        Center := ControlCenter(Answer);
        QueueClick(Center.X, Center.Y, False);
        Exit;
      end;
      if ClickAnswer('last') then
        Exit;
    end
    else if ClickAnswer('last') then
      Exit;
    // Somewhere without a way out the bot knows: wait a day there.
    Result := RoamEndTurn('no way out of ' + ScreenName(Ord(CurrentScreenId)));
    Exit;
  end;
  RoamAtStop := False;
  if (CurrentScreenId = screenStarMap) and (Human.Order = soNone) then
    RoamPickDestination;
  Result := RoamEndTurn('flight');
end;

procedure LogScreenChanges;
var
  Dialog: Boolean;
begin
  Dialog := DialogOpen;
  if (Ord(CurrentScreenId) <> LastLoggedScreen) or (Dialog <> LastLoggedDialog) then
  begin
    LastLoggedScreen := Ord(CurrentScreenId);
    LastLoggedDialog := Dialog;
    if Dialog then
      TestLog('screen ' + ScreenName(LastLoggedScreen) + ' with a dialog')
    else
      TestLog('screen ' + ScreenName(LastLoggedScreen));
  end;
end;

// questplay: one step of the open text quest. False when there is nothing to do: not in the
// quest and no message box.
function QuestStep: Boolean;
var
  Panel, Control: TObjectGI;
  Choices: TList;
  Pick: TObjectGI;
  Center: TPoint;
begin
  Result := True;
  // A random walk does not take the co-op retry (quest-retry.txt answers it itself).
  if DialogOpen and CoopQuestRetryAsked then
  begin
    TestLog('  ESC on "start the quest again?"');
    AddMicro(mkKey, 0, 0, VK_ESCAPE, True, 80);
    AddMicro(mkKey, 0, 0, VK_ESCAPE, False, StepPause);
    Exit;
  end;
  if DialogOpen then
  begin
    TestLog('  ENTER on the message box');
    AddMicro(mkKey, 0, 0, VK_RETURN, True, 80);
    AddMicro(mkKey, 0, 0, VK_RETURN, False, StepPause);
    Exit;
  end;
  if CurrentScreenId <> screenPlanetQuest then
    Exit(False);
  Panel := FindControl('ActionListWindow');
  if Panel = nil then
    Exit;
  Choices := TList.Create;
  try
    // The choices TfPlanetQuest.QuestKeyDown counts: panels that answer a click.
    Control := Panel.FirstChild;
    while Control <> nil do
    begin
      if (Control is TPanelGI) and Control.Active
          and (@Control.LeftButtonUpCallback = @TfPlanetQuest.ChoiceMouseUp) then
        Choices.Add(Control);
      Control := Control.NextSibling;
    end;
    if Choices.Count = 0 then
    begin
      TestLog('  no quest choice yet');
      Exit;
    end;
    Pick := TObjectGI(Choices[RoamNext(Choices.Count)]);
  finally
    Choices.Free;
  end;
  Inc(QuestSteps);
  ScrollIntoView(Pick, 'ActionListWindow');
  Center := ControlCenter(Pick);
  TestLog(Format('  quest choice %d (day %d) at %d,%d', [QuestSteps, Galaxy.CurrentTurn, Center.X, Center.Y]));
  QueueClick(Center.X, Center.Y, False);
end;

procedure Tick;
var
  Now: QWord;
  Line, Detail: string;
  Position: Integer;
  Center: TPoint;
begin
  if InTick then
    Exit;
  InTick := True;
  try
    Now := GetTickCount64;
    if Outcome <> ResultRunning then
    begin
      // The game should be closing; do not let a stuck screen keep the test alive.
      if Now - FinishTime > 30000 then
      begin
        LogGameMessage(gllError, 'autotest', 'the game did not close; halting');
        Halt(Outcome);
      end;
      Exit;
    end;
    try
      LogScreenChanges;
      // p8-tests: a server running a host's script holds its days but in endturns and roam, as
      // the host held them at its orders.
      if CoopServerMode and CoopTestStandIn then
        CoopServerHeld := not (TurnsActive or RoamActive);
      if Now < NextTime then
        Exit;
      if MicroIndex < Length(Micro) then
      begin
        RunMicro(Micro[MicroIndex]);
        NextTime := Now + QWord(Micro[MicroIndex].Delay);
        Inc(MicroIndex);
        if MicroIndex = Length(Micro) then
        begin
          SetLength(Micro, 0);
          MicroIndex := 0;
        end;
        Exit;
      end;
      if TurnsActive then
      begin
        if EvaluateWaiting(TurnsCondition, Detail) then
        begin
          TurnsActive := False;
          TestLog(Format('  reached after %d turns: %s', [TurnsEnded, TurnsCondition]));
          NextTime := Now + 100;
        end
        else if Now > TurnsDeadline then
          Finish(ResultFailed, Format('%d turns without %s (%s)', [TurnsEnded, TurnsCondition, Detail]))
        // A server (p8-tests) starts its days itself once its guests are ready; the stand-in
        // guest ends the turns of the host's ranger.
        else if CoopServerMode and CoopTestStandIn then
          NextTime := Now + 200
        else if not GameIdle then
          NextTime := Now + 100
        else
        begin
          if CoopTestFast then
            NextTime := Now + 500
          else
            NextTime := Now + 1200;
          LastSignature := '';
          if TalkOpen and ClickAnswer('last') then
          else if DialogOpen then
          begin
            TestLog('  ENTER on the message box');
            AddMicro(mkKey, 0, 0, VK_RETURN, True, 80);
            AddMicro(mkKey, 0, 0, VK_RETURN, False, StepPause);
          end
          else if FindControl('PM_EndTurn') <> nil then
          begin
            Inc(TurnsEnded);
            TestLog(Format('  end turn (human %d, day %d)',
                [Galaxy.HumanPlayers.IndexOf(GetPlayer) + 1, Galaxy.CurrentTurn]));
            Center := ControlCenter(FindControl('PM_EndTurn'));
            QueueClick(Center.X, Center.Y, False);
          end
          else
            Finish(ResultFailed, 'endturns: no message box, talk or end-turn button on screen '
                + ScreenName(Ord(CurrentScreenId)));
        end;
        Exit;
      end;
      if QuestActive then
      begin
        if EvaluateWaiting(QuestCondition, Detail) then
        begin
          QuestActive := False;
          TestLog(Format('  reached after %d quest choices: %s', [QuestSteps, QuestCondition]));
          NextTime := Now + 100;
        end
        else if Now > QuestDeadline then
          Finish(ResultFailed, Format('questplay: %d choices without %s (%s)', [QuestSteps, QuestCondition, Detail]))
        else if not GameIdle or (Galaxy = nil) or (GetPlayer = nil) then
          NextTime := Now + 100
        else
        begin
          NextTime := Now + 700;
          LastSignature := '';
          if not QuestStep then
            Finish(ResultFailed, 'questplay: no quest or message box on screen ' + ScreenName(Ord(CurrentScreenId)));
        end;
        Exit;
      end;
      if RoamActive then
      begin
        if EvaluateWaiting(RoamCondition, Detail) then
        begin
          RoamActive := False;
          TestLog(Format('  roam reached %s: %d turns, %d legs, %d jumps, %d stops',
              [RoamCondition, RoamTurns, RoamLegs, RoamJumps, RoamStops]));
          NextTime := Now + 100;
        end
        else if Now > RoamDeadline then
          Finish(ResultFailed, Format('roam: %d turns without %s (%s)', [RoamTurns, RoamCondition, Detail]))
        else if CoopServerMode and CoopTestStandIn then
          NextTime := Now + 200
        else if not GameIdle or (Galaxy = nil) or (GetPlayer = nil) then
          NextTime := Now + 100
        else
        begin
          NextTime := Now + 1200;
          LastSignature := '';
          if not RoamStep then
            Finish(ResultFailed, 'roam: nothing to do on screen ' + ScreenName(Ord(CurrentScreenId)));
        end;
        Exit;
      end;
      if RepeatLeft > 0 then
      begin
        if EvaluateWaiting(RepeatCondition, Detail) then
        begin
          RepeatLeft := 0;
          TestLog('  reached: ' + RepeatCondition);
          NextTime := Now + 100;
        end
        else
        begin
          Dec(RepeatLeft);
          if RepeatLeft = 0 then
            Finish(ResultFailed, 'clicked 40 times without ' + RepeatCondition + ' (' + Detail + ')')
          else
          begin
            if RepeatAnswer = '' then
              QueueClick(RepeatPoint.X, RepeatPoint.Y, False)
            else if not ClickAnswer(RepeatAnswer) then
              TestLog('  no answer ' + RepeatAnswer + ' yet');
            NextTime := Now + 900;
          end;
        end;
        Exit;
      end;
      if Waiting then
      begin
        if EvaluateWaiting(WaitCondition, Detail) then
        begin
          Waiting := False;
          NextTime := Now + 100;
          if ClickAfterWait <> '' then
          begin
            Center := ControlCenter(FindControl(ClickAfterWait));
            TestLog(Format('  %s at %d,%d', [ClickAfterWait, Center.X, Center.Y]));
            QueueClick(Center.X, Center.Y, ClickAfterWaitRight);
            ClickAfterWait := '';
          end
          else
            TestLog('  reached: ' + WaitCondition);
        end
        else if Now > WaitDeadline then
          Finish(ResultFailed, 'timed out waiting for ' + WaitCondition + ' (' + Detail + ')')
        else
          NextTime := Now + 50;
        Exit;
      end;
      // A client's next command waits while the host's next day loads (p8-tests: a server sends
      // it at once): the galaxy it would read is being replaced.
      if CoopClientLoading then
      begin
        NextTime := Now + 100;
        Exit;
      end;
      while LineIndex < Script.Count do
      begin
        Line := Script[LineIndex];
        Inc(LineIndex);
        Position := Pos('#', Line);
        if Position > 0 then
          Line := Copy(Line, 1, Position - 1);
        if Trim(Line) = '' then
          Continue;
        RunCommand(Line);
        Exit;
      end;
      Finish(ResultFailed, 'the script ended without "end"');
    except
      on E: Exception do
        Finish(ResultFailed, E.Message);
    end;
  finally
    InTick := False;
  end;
end;

procedure StartCoopAutotest;
begin
  if Started or not CoopAutotestRequested then
    Exit;
  Started := True;
  // A real battle would wait for a player; scripts end theirs at once (cheat battleresult).
  RobotHostDisabled := True;
  ScriptName := OptionValue('--coop-autotest');
  Script := TStringList.Create;
  Script.LoadFromFile(ScriptName);
  Vars := TStringList.Create;
  EnableGameAutotestInput;
  // Off-screen start; the first move puts the pointer where the script wants it.
  PointerPos := Types.Point(-100, -100);
  SetGameAutotestMouse(PointerPos.X, PointerPos.Y, 0);
  NextTime := GetTickCount64 + 1000;
  GameAutotestTick := Tick;
  TestLog(Format('script %s, %d lines', [ScriptName, Script.Count]));
end;

initialization

finalization
  if Started then
  begin
    if Outcome = ResultRunning then
    begin
      LogGameMessage(gllError, 'autotest', 'the game closed before the script ended');
      ExitCode := ResultUnfinished;
    end
    else
      ExitCode := Outcome;
  end;
end.
