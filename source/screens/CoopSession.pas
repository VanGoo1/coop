unit CoopSession;

{$I GameOptions.inc}

// Co-op network session (checklists p3-tcp, p3-snapshot, p3-orders, p3-goods, p3-equip): the host sends every
// client a snapshot of the game whenever a new day is ready for orders; the client loads it
// and plays on as its own ranger. The client computes no days: at the end of its turn it sends
// its ship's orders (CoopOrders) and waits for the host's next snapshot (HotSeatPassTurn).
// The host's humans of the clients get no turn in its hot-seat round (TGalaxy.IsRemoteHuman);
// before the day starts (StartPlayerStarTurnCalculation) the host waits for the orders of
// every client it sent this day's snapshot to, unless that client's human cannot act, and
// applies them. What a client does in the screens besides orders travels as commands
// (CoopCommands): the client does it on its own copy and sends a command at once; the host
// repeats it for that human as soon as its galaxy is not being computed, in the order the
// commands came, and answers whether it could. Trade at planets and stations, the equipment
// shop, the ship screen, the hangar, the uninhabited planet's screen and the government's own
// choices (bribe, map, bail, quests, planetary battles declined, prison) go so far, and the
// scripts' dialogues in the government as traces of their steps (CoopDialogs); station services
// and talks are still lost with the next snapshot.
//
// Start: LAN game in the main menu, or --coop-host[=port] / --coop-join=<address>[:port]
// (default port CoopDefaultPort). The host's game must have a human for every client: a
// client gets slot 1, 2, ... (Galaxy.HumanPlayers index; slot 0 is the host's first human).
// --coop-server (checklists p8-spike, p8-slots): the host has no human of its own and keeps a
// lobby room open from its main menu; every slot, 0 too, is a guest's.
//
// Messages (CoopNet frames, little-endian; strings are UTF-16 with a zero terminator):
//   Hello     client -> host  u16 protocol, str game version, u32 save version, u8 pointer size,
//                             u8 1 from the lobby (then u8 slot wanted, the ranger's choice as in
//                             RoomState, u8 1 ready) or 0 from the command line (the host picks the slot),
//                             u8 the slot this process had before its connection was lost, plus one
//                             (0: a fresh join; p7-reconnect): the host gives it the same slot, and
//                             closes the old connection of that slot if it has not noticed the loss;
//                             str the server's administrator key ('' none)
//   RoomState host -> client  (p9-room) u32 revision, u8 places, u8 1 a loaded save's room, u8 first
//                             guest place (1, or 0 on a server), u8 the receiver's place ($FF none),
//                             u16 settings, each str key, i32 value ("timer" s, "players", the game's
//                             settings of CoopRules: difficulty, advanced adjustment, capsule); then per
//                             place the ranger's choice: str name ('' free), u8 race, u8 career preset
//                             1..5, u8 portrait, u8 skill, u8 skill, u8 item, u8 item (the new game
//                             screen's choices 1..12), and u8 flags: 1 taken, 2 ready, 4 the
//                             administrator, 8 its ranger left the game, 16 the host's own place
//   RoomChange client -> host  u8 kind: 1 choice (as above; a new campaign's room only), 2 ready (u8),
//                             3 place (u8; a free place of a new campaign's room), 4 settings (u16
//                             count, each str key, i32 value; the administrator's, applied in order).
//                             Every change goes to all as RoomState.
//   RoomRefused host -> client  u8 kind, u8 reason (1 not now, 2 invalid, 3 name taken, 4 place taken,
//                             5 not the administrator); a RoomState follows
//   Welcome   host -> client  u16 protocol, u8 slot, u8 host pointer size
//   Reject    host -> client  u16 reason, str text; the client stops trying
//   Snapshot  host -> client  u32 sequence, u32 day, u32 fingerprint, u8 humans, of each u32 where it
//                             is landed or docked (CoopPlaceKey) and u8 what a guest that holds its
//                             days there must not miss (PlaceFlag*; p10-screens), the state table (p7-hash:
//                             u32 entries, each u8 kind (sk*), u32 id, u32 CRC32, u32 bytes), save
//                             file bytes
//   SnapshotAck client -> host  u32 sequence, u32 day, u32 fingerprint, u32 load ms, u16 objects
//                             that differ from the host's table (p7-hash; 0 when the fingerprint
//                             matches), each u8 kind, u32 id, u32 host CRC, u32 host bytes, u32
//                             client CRC, u32 client bytes (a CRC 0 with 0 bytes: no such object)
//   Orders    client -> host  u32 day, the orders (CoopOrders); the client is ready for the day
//   OrdersTaken host -> client  u32 day, u8 1 taken / 0 too late, str text, i32 the day they count for
//                             (later than the client's own when its ranger gave them landed or docked on a
//                             copy of an older day; p10-screens)
//   DayRequest client -> host  empty: the guest landed or docked needs the day as it is now, with its
//                             own commands in it (p10-screens)
//   TurnStatus host -> client  u32 day, u8 mask of slots whose order is still needed, u32 ms left
//                             of the turn timer ($FFFFFFFF: no timer runs this day; checklist p4-timer),
//                             u8 mask of slots in a minigame (p5-parked); for each of them in slot
//                             order u8 its minigame (Park*), u32 the planet's id or 0 (p5-lock);
//                             u8 mask of guests' slots out of reach (they were in; p7-reconnect)
//   Ping      both ways, empty: the link check (CoopNet), never reaches the session
//   Withdraw  client -> host  u32 day: take back the orders sent for the day (checklist p4-ui)
//   Withdrawn host -> client  u32 day, u8 1 taken back / 0 too late (the day started, time is up)
//   Command   client -> host  u32 day, u32 sequence, the command (CoopCommands); a minigame's result
//                             (ckMinigameResult) carries the day the minigame began
//   CommandResult host -> client  u32 sequence, u8 1 done / 0 refused, str text
//   Park      client -> host  u8 what the ranger does away from the galaxy's days (ParkNone,
//                             ParkQuest, ParkBattle, ParkArcade; checklist p5-parked), u32 the id of
//                             the planet of its quest or battle (0 none), u8 1: a claim, answered
//                             with ParkAnswer (a planetary battle, one per planet; p5-lock)
//   ParkAnswer host -> client  u8 minigame, u8 1 granted / 0 refused, u8 the slot that holds it
//                             ($FF none)
//   ServerStart client -> server  u32 bytes, the administrator's newgame.txt as a file (p8-launch);
//                             only the administrator's, a full new campaign's room. The room's own
//                             settings (difficulty, advanced adjustment, capsule) override the file's
//                             (p9-settings)
//   Clock     client -> host  u8 what (1 pause, 2 speed), u8 value (pause: 1 on / 0 off; speed: 1..5):
//                             any guest may (checklist p10-clock)
//             host -> client  u8 speed, u8 1 paused, u8 the slot that changed it last ($FF nobody);
//                             after every change and after Welcome
//   Chat      client -> host  str text (checklist p4-chat)
//             host -> client  u8 slot, str name, str text; every line of anyone, the sender's too,
//                             so every copy shows the chat in the host's order
// The fingerprint is a CRC32 of the world as serialized when the snapshot was taken
// (StateFingerprint); the client computes it after loading, before it switches to its own
// ranger, so equal values mean the client holds the host's stars, ships and humans. Every day's
// snapshot carries a table of the same bytes cut by object (the day, each star, planet and ship,
// the humans' block; checklist p7-hash): when the fingerprints differ, the client compares its own
// table with the host's and both log the objects that differ, by name.

interface

uses
  EC_Buf,
  aGalaxyStruct,
  aItem,
  aShip;

type
  TCoopRole = (crNone, crHost, crClient);

var
  CoopRole: TCoopRole = crNone;
  // Turn timer (checklist p4-timer), set by the host (lobby, --coop-turn-timer=<s>): once the
  // first human of a day is ready, the others have this many seconds; 0 is no timer. When the
  // time is up, End Turn is pressed for a human whose screen is at its orders; a client that
  // is elsewhere (a shop, a dialogue) is not waited for after CoopTurnTimerGraceMs more.
  CoopTurnTimerSeconds: Integer = 0;
  // Server administrator (p8-admin, --coop-admin-key=<text>): on a server, the guest whose Hello
  // carries this key may give it commands (/save, /load, /saves, /timer, /kick, /stop in the chat);
  // with no key, a guest on this computer (a loopback address) may. On a guest, the key it sends.
  CoopAdminKey: UnicodeString = '';

const
  CoopTurnTimerGraceMs = 10000;
  CoopAnyPlace = 255;

// Menu lobby. Slot zero belongs to the host, who uses the original new-game screen; a server's
// (--coop-server) is a guest's too, and its new game screen only sets the galaxy.
function OpenCoopRoom(Players: Integer): Boolean;
// A server's new campaign starts (its new game screen's Ok): the room is locked (p8-slots).
procedure CoopServerLockRoom;
// RangerSlot CoopAnyPlace: the first free place, the player takes another in the room.
procedure JoinCoopRoom(const Address: string; RangerSlot: Integer; const Choice: TCoopRangerChoice);
procedure LeaveCoopRoom;
// Every place has its ranger (and, in a new campaign's room, every guest but the administrator
// is ready).
function CoopRoomFull: Boolean;
function LockCoopRoom: Boolean;
function CoopRoomHasSnapshot: Boolean;
function CoopJoinRefused: Boolean;
function CoopRoomStatus: UnicodeString;
function CoopRoomChoice(Index: Integer): TCoopRangerChoice;
function ValidCoopRangerName(const Name: UnicodeString): Boolean;
// The new game screen's defaults (p9-room): People, the career preset 1, the first portrait,
// accuracy and trading, the first two items.
function CoopDefaultRangerChoice(const Name: UnicodeString): TCoopRangerChoice;
function ValidCoopRangerChoice(const Choice: TCoopRangerChoice): Boolean;

// The room (checklist p9-room). Its state is the host's (a server's): places, each with its
// ranger's choice and flags, and the game's settings. Every guest gets all of it with each change
// (RoomState); what a guest changes goes to the host as a RoomChange, and the host answers a
// refusal with RoomRefused. A guest's own choice and ready mark are its own; the settings are the
// administrator's (on a host: the host's). A settings change takes no one's ready mark away:
// each copy writes it into its chat in its own language.
type
  TCoopRoomPlace = record
    Choice: TCoopRangerChoice;
    Taken, Ready, Admin, Ended, Host: Boolean;
  end;

const
  // Room settings (key, value): the turn timer in seconds, the number of places; the game's
  // settings of a new campaign (CoopRules: level0..level7, rules, rule.<option>, capsuledays,
  // capsulefee, capsulecall; p9-settings).
  CoopRoomSettingTimer = 'timer';
  CoopRoomSettingPlayers = 'players';

// The room as this copy last heard it (a host: as it published it).
function CoopRoomRevision: Cardinal;
function CoopRoomPlaces: Integer;
function CoopRoomFirstGuestPlace: Integer;
function CoopRoomIsSave: Boolean;
// p9-continue: a save's room that has not begun (its guests take its rangers, no galaxy yet); the
// save's name and day.
function CoopRoomSaveOpen: Boolean;
function CoopRoomSaveTitle: UnicodeString;
function CoopRoomSaveDay: Integer;
// Tests (autotest newplayerid): this profile becomes a new player, its player id made again.
procedure CoopNewPlayerId;
function CoopRoomPlace(Index: Integer): TCoopRoomPlace;
function CoopRoomSetting(const Key: UnicodeString): Integer;
// This copy's place in the room, -1 none.
function CoopRoomOwnPlace: Integer;
function CoopRoomOwnAdmin: Boolean;
// A guest's changes; a host's own settings change applies at once.
procedure CoopRoomSetChoice(const Choice: TCoopRangerChoice);
var
  // A guest joins its room not ready: it marks itself ready in the room window (p9-window).
  CoopRoomReadyOnJoin: Boolean = False;
procedure CoopRoomSetReady(Ready: Boolean);
procedure CoopRoomTakePlace(Index: Integer);
procedure CoopRoomChangeSetting(const Key: UnicodeString; Value: Integer);
// p9-settings: the administrator's settings as one change (the room window sends what changed
// together: a difficulty preset is eight of them).
procedure CoopRoomChangeSettings(const Keys: array of UnicodeString; const Values: array of Integer);
// A setting's name and its value as the room says them (the chat's lines, the room window).
function CoopRoomSettingCaption(const Key: UnicodeString): UnicodeString;
function CoopRoomSettingValueText(const Key: UnicodeString; Value: Integer): UnicodeString;

const
  // RoomRefused reasons (p9-room).
  rrNotNow = 1;       // not in this room (a save's, a campaign that has begun, no room)
  rrInvalid = 2;      // the choice, place or value is not one there is
  rrNameTaken = 3;
  rrPlaceTaken = 4;
  rrNotAdmin = 5;

// Guest: the room's refusals of this copy's changes so far, and the reason of the last one
// (the room window, p9-window).
function CoopRoomRefusals: Integer;
function CoopRoomRefusalReason: Integer;

// A saved game for the lobby (checklist p7-save). The lobby's host picks "Load game": the main menu
// opens the save list, and once a save is loaded (fGameLoad) CoopAfterGameLoaded opens the room for
// its rangers. A guest takes the place of the ranger of its name, else the slot it chose. The host
// plays the save's first human (slot 0) and waits for the guests in a dialog over its screen.
// A server opens such a room after any load, every ranger free, and waits with no dialog.
var
  CoopContinuePending: Boolean = False;
procedure CoopAfterGameLoaded;
// True (after telling the player) where a load would break the session: any network game.
function CoopLoadBlocked(Screen: TObject): Boolean;

// p8-launch (CoopServerLaunch): the lobby's "Create game" starts a server and joins it as a guest.
// CoopServerStartPending: the server's administrator made the campaign; its new game screen and
// introduction go on by themselves. The administrator asks for the campaign from its room window
// (CoopSendServerStart, p9-settings: the room has the galaxy's settings).
var
  CoopServerStartPending: Boolean = False;
  // --coop-lobby-host: the lobby's "Create game" hosts in this process (slot 0 the player's), as
  // before p8-launch; the tests of that host use it.
  CoopLobbyInProcess: Boolean = False;
  // p8-tests (run-net.ps1 -Server): a server running a host's test script. --coop-test-standin:
  // slot 0's guest stands in for the host's ranger (it ends every turn), so net:clients and
  // net:acked leave it out; CoopServerHeld (the script, while it is not in endturns or roam): the
  // server starts no day, as a host at its orders did not.
  CoopTestStandIn: Boolean = False;
  CoopServerHeld: Boolean = False;
  // Test aid (autotest "holdsnapshots"): a client keeps the snapshots that come, applies none.
  CoopTestHoldSnapshots: Boolean = False;
procedure CoopSendServerStart;
// Client: a snapshot of the host is being loaded (the galaxy is being replaced).
function CoopClientLoading: Boolean;
// Guest: a new campaign's room on a server, every ranger chosen, the campaign not asked for yet.
function CoopRoomReadyToStart: Boolean;
// Guest: the campaign was asked for (CoopSendServerStart).
function CoopServerStartSent: Boolean;
// Leaving the game: the server this game started is still running (its player is asked whether
// to stop it), and stopping it: its administrator's /stop, the process ended if it lingers.
function CoopAskStopOwnServer: Boolean;
procedure CoopEndOwnServer;

// A startup argument of the session (see above); True if Argument was one.
function ParseCoopSessionArgument(const Argument: string): Boolean;

// Starts the network for the role from the arguments; once per process.
procedure StartCoopSession;

// Closes every connection (end of the game).
procedure StopCoopSession;
// CoopEndings: the game end screen's Continue when the game does not go on on this copy (a client
// whose human left, or the game over for all): the session ends, the copy is a single game's.
procedure CoopLeaveSessionAfterEnding;
// CoopEndings: a network host has a client connected to play for (its own human left the game).
function CoopHostHasClients: Boolean;

function CoopIsNetworkClient: Boolean;

// Parking (checklist p5-parked): a ranger in a text quest, a planetary battle or the arcade plays
// it on its own computer, away from the galaxy's days. The host does not wait for its orders, and
// the others see it in the turn banner. Its ship stays where it is: landed (a quest, a battle) or
// out of the star (a black hole).
const
  ParkNone = 0;
  ParkQuest = 1;
  ParkBattle = 2;
  ParkArcade = 3;

  // What a minigame result the client waits for is (its wait's text).
  rkQuest = 0;
  rkBattle = 1;
  rkArcade = 2;

// This copy's ranger goes into a minigame (Kind) or back to the galaxy (ParkNone). A client
// tells the host; the host shows its own in the turn status. Nothing in single player.
procedure CoopSetParked(Kind: Byte);

// Client, the text quest screen (checklists p5-questres, p5-debt): the active player begins a
// quest at its planet (its money, items and day now are noted), and the screen closes on it:
// Source and Outcome (CoopCommands qs*, qo*), the Days the quest took, whether it completes the
// government's quest, the planet's relation change, the galaxy-wide script variables it set. The
// result goes to the host as a command; the snapshots made before the host took it are dropped,
// and the client waits on its screen for the next one. Nothing on the host or in single player.
procedure CoopQuestStarted;
procedure CoopSendQuestResult(Source, Outcome: Byte; Days: Integer; Completed: Boolean; RelationDelta: Integer;
    const ExtNames: array of WideString; const ExtValues: array of Integer; ScriptIndex: Integer; ScriptStatus: Byte);

// The active player's planetary battle (checklist p5-robots): it begins (the ranger is parked; a
// client notes its items), and it ends: a client sends the host what the battle changed (Source
// pb*, the map, the difficulty, Mode 2 lost / 3 won / 4 cancelled, the statistics, the money it
// got) and waits for a snapshot with it, as after a text quest; every copy comes back from the
// park. CoopBattleLeft: the battle ended without a result (left for the main menu).
procedure CoopBattleStarted;
procedure CoopSendBattleResult(Source: Byte; MapId, Difficulty, Mode: Integer; const Statistics: TPlanetBattleStatistics;
    Money: Integer);
procedure CoopBattleLeft;

// A network client's Terron battle (checklist p5-robots). CoopTerronBattleDue: the host's day has
// docked its ranger with the Terron, and its battle is to be played here (the star map starts it,
// as at the end of the docking film in single play). CoopSendTerronBattleResult: how it ended
// (Mode 2 lost, 3 won, 4 cancelled, RobotBattleFailed: the engine failed and the ranger declined
// another try); the client waits for a snapshot with it. CoopTerronTakeoffDue: that snapshot has
// come, the ranger docked and ordered to take off; the star map ends the turn by itself.
function CoopTerronBattleDue: Boolean;
procedure CoopSendTerronBattleResult(MapId, Mode: Integer; const Statistics: TPlanetBattleStatistics);
function CoopTerronTakeoffDue: Boolean;

// One planetary battle per planet at a time (checklist p5-lock). CoopPlanetBattleHolder: the name
// of another human whose ranger fights a planetary battle on the active player's planet now, ''
// none; the government offers no battle meanwhile (counted for the autotest). CoopClaimPlanetBattle:
// the active player's government battle may begin. The host decides, first come first served: a
// client asks it and waits for the answer (not while the host fights a battle of its own: its
// game is in the battle engine then, and the turn status names its planet). False: Holder fights
// there already.
function CoopPlanetBattleHolder: UnicodeString;
function CoopClaimPlanetBattle(out Holder: UnicodeString): Boolean;

// The arcade of a black hole (checklist p5-arcade). CoopArcadeDue: on a client, the film is over
// and the snapshot has the ranger in a black hole whose arcade it has not played yet (the host
// flies it through like any ship meanwhile). CoopArcadeStarted: the ranger is parked; a client
// notes its ship. CoopArcadeFinished: a client sends the host what the arcade changed and waits
// for a snapshot with it; every copy comes back from the park. A script's arcade (StartAB, Script a
// TScript, Status its GABStatus; nil and 0 for a hole's) is parked the same way; True: the result
// went to the host, which resumes the script (a network client), else the caller completes it.
function CoopArcadeDue: Boolean;
procedure CoopArcadeStarted;
function CoopArcadeFinished(Script: TObject; Status: Integer): Boolean;

// Submit once and wait on the current screen until the host supplies the new day.
function CoopWaitForNextSnapshot: Boolean;

// Client: the active player trades at the market where it is (before the trade is made), or
// saves the market's prices as a note; the command goes to the host. Nothing on the host or in
// single player.
procedure CoopSendGoodsTrade(Buy: Boolean; Good: Byte; Count, UnitPrice: Integer; FromShip: TShip = nil);
procedure CoopSendPriceNote(const Key, Text: WideString);

// Ship is the active player's or its own tranclucator's where it is: the ship screen's changes
// to it are carried (CoopCommands); other ships' are not (a station sponsored in a talk).
function CoopCarriesShip(Ship: TObject): Boolean;

// Client, equipment (CoopCommands): the active player buys Item from the equipment shop where
// it is for Price; sells its Item (whole, Count 0, or Count of a stack) for Price, by "sell all"
// when SellAll; pays Price for the hangar's hull repair (Repair) or refuelling; packs its
// tranclucator Ship into an artefact. Sent as the change is made. Nothing on the host or
// in single player.
procedure CoopSendEquipmentPurchase(Item: TItem; Price: Integer);
procedure CoopSendItemSale(Item: TItem; Count, Price: Integer; SellAll: Boolean);
procedure CoopSendHangarService(Repair: Boolean; Price: Integer);
// The capsule panel's "call now" (TPlayer.CallRescueNow), done on the client's copy already.
procedure CoopSendCapsuleCall;
procedure CoopSendStoreTranclucator(Ship: TShip);
procedure CoopSendRepair(const Items: array of TItem; Price, Nodes: Integer);
procedure CoopSendFuelPurchase(Item: TItem; Units, Price: Integer);
procedure CoopSendMissilePurchase(Weapon: TItem; Count, Price: Integer);
procedure CoopSendSkillTraining(Ship: TShip; Skill: Byte);

// Client, the uninhabited planet's screen: the active player picks up Item that its satellites
// found there (before it is taken).
procedure CoopSendPlanetLoot(Item: TItem);

// Client, the ship screen of Ship (CoopCarriesShip): an item taken up
// was used (CoopCommands ia*): Source on Target, or Count of Held units of Good on Target;
// Outcome is what the scripts answered. Sent after the client made the change.
procedure CoopSendItemAction(Ship: TShip; Action: Byte; Source: TItem; Good: Byte; Count, Held: Integer;
    Target: TItem; Outcome: Integer);

// Client, the ship screen: equipment configuration Index chosen or kept (CoopCommands ec*).
procedure CoopSendEquipmentSet(Index, Flags: Byte);

// Client, the government screen: Action (CoopCommands ga*) made for the active player at its
// planet, with what it names (see ckGovernment) and the items the player got. Sent after the
// change is made. Nothing on the host or in single player.
procedure CoopSendGovernmentAction(Action: Byte; ObjectId: Cardinal = 0; Value: Integer = 0; Number: Integer = 0;
    Level: Integer = 0; Money: Integer = 0; Deadline: Integer = 0); overload;
procedure CoopSendGovernmentAction(Action: Byte; ObjectId: Cardinal; Value, Number, Level, Money, Deadline: Integer;
    const Items: array of TItem); overload;

// Client, the station screen: Action (CoopCommands sa*) made for the active player at the station
// it is docked at, with what it names (see ckStation) and the items the player got. Sent after
// the change is made. Nothing on the host or in single player.
procedure CoopSendStationAction(Action: Byte; ObjectId: Cardinal = 0; Value: Integer = 0; Money: Integer = 0;
    Extra: Integer = 0; Day: Integer = 0); overload;
procedure CoopSendStationAction(Action: Byte; ObjectId: Cardinal; Value, Money, Extra, Day: Integer;
    const Items: array of TItem; const Text: WideString = ''); overload;

// Client: the active player's items are arranged as the ship screen (or the uninhabited planet's
// satellites panel) left them, no item held; Hold the ship the screen shows, the active player's
// tranclucator with its hold too (else nil). The layout goes to the host when it differs from the
// last one sent or loaded. Also sent with the orders.
procedure CoopSendShipLayout(Hold: TShip = nil);

// fGameLoad: True when the load screen must load the snapshot that has arrived instead of
// PendingLoadFileName; CoopLoadPendingSnapshot loads it (on the loader thread).
function CoopSnapshotLoadPending: Boolean;
function CoopLoadPendingSnapshot: Boolean;
// Client, on the game load screen (UI thread), after a snapshot has loaded: when the host
// sent the film of this ranger's last day (checklist p4-film), the star map plays it first.
procedure CoopStartLoadedFilm;
// Client: the star map has played that film to its end.
procedure CoopNetworkFilmFinished;
// Client (p10-pipeline): the turn that ends by itself after a film is sent CoopOrdersLeadMs before the
// film's end, so the host's next day comes during the film and is held until it is over.
const
  CoopOrdersLeadMs = 500;
// That, and more for a guest far away (p13-delta): two round trips, half a second at most.
function CoopOrdersLead: Integer;
function CoopCanSendOrdersInFilm: Boolean;
procedure CoopSendOrdersInFilm;
// The orders for this copy's day went during its film (and were not taken back).
function CoopOrdersSentInFilm: Boolean;
// The next day has come; CoopApplyHeldDay applies it (the caller closes the screen).
function CoopNextDayHeld: Boolean;
procedure CoopApplyHeldDay;
// p12-no-wait: the turn ended by the player on the star map: its orders go and the map stays open until
// the next day comes (TfStarMap.StartDayWait). CoopMapWaitOver: there is nothing to wait for any more:
// the host gave the orders back, or the connection is lost.
function CoopCanWaitOnMap: Boolean;
procedure CoopSendOrdersFromMap;
function CoopMapWaitOver: Boolean;
procedure CoopApplyWaitedDay;
// At the film's end: the next day has not come yet but may any moment; the last frame stays.
function CoopNextDayComing: Boolean;
procedure CoopNoteFilmEnd;
// Asks the host to give back the orders sent, if that is still possible.
function CoopTakeOrdersBack: Boolean;
// p10-orders: the player gave its ranger orders during a day's film. If the turn's orders have gone, the
// host gets the new ones, which count while the day has not begun; if it has, they go over to the next
// day's copy when it loads.
procedure CoopOrdersGiven;
// This day's orders have gone to the host and it has not given them back.
function CoopOrdersOut: Boolean;
// Client: its flight goes on, and the star map ends the turn by itself (checklist p4-autotravel).
procedure CoopNoteAutoTravel;
// Client (p10-standing): its turn did not end by itself after a film in space (a break,
// the take-off).
procedure CoopNoteStandingStop;
// Client (p10-standing): its last orders were sent landed or docked (the take-off): its first day
// in space stops for orders.
function CoopLastOrdersDocked: Boolean;

// The clock (checklist p10-clock, DECISIONS.md 2026-12-20): one speed and one pause for the whole
// session, kept by the host; anyone changes them. A pause stops every film where it is, and no day
// starts and no turn ends by itself until anyone lifts it. The turn timer stands still too; a
// minigame goes on.
const
  CoopClockSpeeds = 5;
  CoopClockDefaultSpeed = 3;
// This copy plays by the clock: its star map's films go at the session's speed and its End Turn
// button is play/pause (not a server, not with --coop-hold-orders).
function CoopClockRuns: Boolean;
function CoopClockSpeed: Integer;
function CoopClockPaused: Boolean;
// The film stands still: a pause, but not the auto-pause of this day or the next (p10-stops), which lets
// every copy play its film to the end and stop at its orders.
function CoopFilmHeld: Boolean;
// Client (p10-stops): this day begins with an auto-pause the host has not made yet; no turn ends.
function CoopAlertDue: Boolean;
// ms between two of the 200 steps of a day's film at the session's speed.
function CoopClockFrameMs: Integer;
// "Paused: <ranger>" while paused, else ''.
function CoopPauseText: UnicodeString;
// Its two parts: "Pause: <ranger>", and an auto-pause's reasons, a line each.
function CoopPauseTitle: UnicodeString;
function CoopPauseReasons: UnicodeString;
// Asks the host (or, on the host, does it); it takes effect when the host's answer comes.
procedure CoopSetPaused(Value: Boolean);
procedure CoopSetSpeed(Value: Integer);
// Loop is the dialog that waits for the others' orders.
function CoopIsOrderWait(Loop: TObject): Boolean;

// Co-op (any role, hot-seat too; DECISIONS.md 2026-12-07), the planet or government screen opens,
// or a day ends on it, while the Klissans hold the star of the planet where the active ranger is
// landed (p5-conflicts: a minigame's result applies on a captured planet; the original kills the
// player there). True: a moment later the screen says so and takes off, as the hangar's button
// does; the screen leaves the death out.
function CoopLeaveCapturedPlanet(Screen: TObject): Boolean;

// Chat between the rangers (checklists p4-chat, p9-chat): the panel at the bottom left of every
// full-screen game screen (CoopChatPanel), "/" puts its input line in focus; over a small dialog
// (the wait for orders) "/" opens the chat window (fCoopChat). TAB held shows the players' table.
const
  CoopChatMaxLength = 200;
function CoopChatAvailable: Boolean;
// The lobby's room (p9-chat): a guest of a room may chat before the game has a galaxy.
function CoopRoomChatAvailable: Boolean;
procedure CoopSendChat(const Text: UnicodeString);
function CoopChatCount: Integer;
function CoopChatLine(Index: Integer): UnicodeString;
// Every chat line this copy got so far (the history keeps only the last ones).
function CoopChatTotal: Integer;
// The game begins: what was written in the room stays in the room.
procedure CoopClearChat;
// The game screen may show the chat panel now (not the main menu, not a load screen).
function CoopChatPanelAllowed: Boolean;
// "/" over a small dialog: the chat window, when the dialog is the wait for orders or the screen
// is at rest. True when it opened.
function CoopOpenChatWindow(Loop: TObject): Boolean;

type
  // A row of the players' table (p9-chat): the session's rangers, slot by slot.
  TCoopPlayerRow = record
    Name, Race, Portrait, State, Link: UnicodeString;
    Own: Boolean;
  end;
  TCoopPlayerRows = array of TCoopPlayerRow;
function CoopPlayerRows: TCoopPlayerRows;

type
  // p12-portraits: what the round portrait of a slot's ranger shows. Text: the lines under the name.
  TCoopFaceRing = (cfrFree, cfrGoes, cfrAwaited, cfrSafe, cfrAway, cfrPause);
  TCoopFaceBadge = (cfbNone, cfbNoOrder, cfbPause);
  TCoopFace = record
    Name, Picture, Text: UnicodeString;
    Ring: TCoopFaceRing;
    Badge: TCoopFaceBadge;
  end;
  TCoopFaces = array of TCoopFace;
function CoopFaces: TCoopFaces;

// Autotest values net:<name>: stands (1: the star map waits for the next day), mapx (its centre), face<n>
// (that ranger's portrait: its ring * 10 + its mark), facenote (the length of the note under the mouse);
// clients, sent, acked, mismatched, orders (applied), rejected,
// aimed (orders with weapon targets), commands (applied), refused (commands) (host); connected,
// applied, day, matched, mismatched, ready (orders sent), taken, issued (commands sent),
// commands (done by the host), refused (commands the host refused), dialogues (dialogue traces
// sent), actions (commands done by the host other than dialogue traces) (client); dialogues
// (dialogue traces applied, counted in commands too), actions (applied commands other than
// dialogue traces), dialoguediffs (dialogues whose scripts ended otherwise
// than the client's) (host); films (films of the last day sent, host; started, client),
// filmsdone (films played to the end, client); chats (chat lines shown), chatsent (lines typed);
// autotravel (turns a long flight ended by itself, client; days published while the host flew
// on or was in hyperspace, host); timer (ms left of the turn timer, -1 none), autoended (End
// Turn pressed when the time was up), withdrawn (orders taken back), cut (days that did not
// wait for a late client, host); parked (clients in a minigame now, host; this copy's kind,
// client), parkdays (days started while a client was in a minigame, host), parkedsnapshots
// (snapshots that came while this ranger was in a minigame, client), battlesnapshots (those taken
// while its planetary battle ran, client); results (minigame results
// sent, client; applied, host), staledropped (snapshots dropped as older than the result, client),
// parkedmask (the slots in a minigame, as the turn status says), debt (this copy's ranger's time
// debt), debtends (End Turn pressed for the ranger in time debt,
// client; orders of a ranger in time debt not applied, host), questgone (host: a government text
// quest's result that found no such quest of the ranger), heldmax (host: the most days a
// ranger's deadlines were held for one minigame), capturedexits (client: take-offs from a
// planet the Klissans hold); diffs (objects that differed from the host's state table: found,
// client; reported by clients, host; p7-hash); speed, paused, clockby (the slot + 1 that changed the
// clock last, 0 nobody), clockchanges (changes the host made or told), filmstep (the step of the film
// on the star map), filmms (how long the last film took, client) (p10-clock);
// filmorders (orders sent during a film), helddays (days held until the film was over), filmgap and
// viewskept (days that began with the map where the last one left it), viewstep (the longest way the map went
// between two steps of the films since the last reading), follows (the camera goes with the ship) (p13-camera).
// filmgapmax (ms from a film's end to the next film, the last and the longest; client) (p10-pipeline).
// False for an unknown name.
function CoopSessionValue(const Name: string; out Value: Int64): Boolean;

implementation

uses
  Classes,
  Math,
  SysUtils,
  CrcUnit,
  EC_Struct,
  GameDiagnostics,
  GameSystem,
  EC_BlockPar,
  GI_GraphButton,
  GI_MessageBox,
  GI_MessageLoop,
  CoopChatPanel,
  CoopClockPanel,
  CoopPortraits,
  GI_Edit,
  GI_Label,
  GameInput,
  GI_Main,
  GR_Main,
  Globals,
  GlobalsV,
  ThreadCalc,
  aConst,
  aGalaxy,
  aMyFunction,
  aPlanet,
  aPlayer,
  aRuins,
  aSaveLoad,
  aScript,
  CoopCommands,
  CoopDialogs,
  CoopRules,
  CoopFilms,
  CoopHotSeat,
  CoopEndings,
  CoopHails,
  CoopNet,
  CoopNotes,
  CoopDelta,
  CoopLoadMarks,
  CoopOrders,
  CoopServerLaunch,
  fCoopChat,
  fHangar,
  fLoad,
  fPanelLoad,
  fPanelMain,
  fShip2,
  aEFilm,
  aKling,
  fStarMap,
  Robot,
  Achievements,
  CoopAutotest,
  GameWindow,
  GR_DX,
  GR_Music,
  SyncObjs;

const
  RejectVersion = 1;
  RejectFull = 2;
  RejectRoomMode = 3;
  RejectSlot = 4;
  RejectSelection = 5;
  RejectStarted = 6;
  RejectKicked = 7;       // the server's administrator removed this guest (p8-admin)
  RejectStopped = 8;      // the server's administrator ended the game (p8-admin)
  RejectNameTaken = 9;    // another ranger of the room has that name (p9-room)

  // RoomChange kinds and RoomRefused reasons (p9-room).
  rcChoice = 1;
  rcReady = 2;
  rcPlace = 3;
  rcSetting = 4;

  // cmAdminReply codes (p8-admin): u8 code, then the text the message names (a save, a ranger, a
  // list, the turn time in seconds).
  arSaved = 1;
  arSaveFailed = 2;
  arLoading = 3;
  arLoadLater = 4;
  arNoSave = 5;
  arSaves = 6;
  arNoSaves = 7;
  arTimer = 8;
  arKicked = 9;
  arNoPlayer = 10;
  arKickSelf = 11;
  arStopping = 12;
  arDenied = 13;
  arUnknown = 14;
  arHelp = 15;
  arBadName = 16;
  arBusy = 17;
  // A peer told to leave (kicked, the server stopped) is closed after this, if it has not left.
  AdminDropMs = 3000;
  // The snapshot's game state is masked with a fixed seed: a random one would advance the
  // game's own Random on the host.
  SnapshotSeed = 1;
  ReconnectDelayMs = 2000;

  // Kinds of the state table's entries (p7-hash).
  skDay = 0;
  skStar = 1;
  skPlanet = 2;
  skShip = 3;
  skHumans = 4;
  // At most this many differing objects are logged and reported in an ack.
  MaxStateDiffs = 40;

type
  TSentSnapshot = record
    Sequence: Cardinal;
    Turn: Integer;
    Fingerprint: Cardinal;
  end;

  TStateEntry = record
    Kind: Byte;
    Id, Crc, Size: Cardinal;
  end;
  TStateTable = array of TStateEntry;
  PStateTable = ^TStateTable;

  TStateDiff = record
    Kind: Byte;
    Id, HostCrc, HostSize, ClientCrc, ClientSize: Cardinal;
  end;
  TStateDiffs = array of TStateDiff;

const
  // What stops the clock by itself (p10-stops).
  akAttack = 0;
  akHail = 1;
  akCaptured = 4;   // 2 and 3 were an arrival and an order carried out, which stop nothing since 2026-12-23
  akBroken = 5;
  akHull = 6;

type
  TCoopAlert = record
    Kind: Byte;
    Slot: Byte;
    Name: UnicodeString;   // the ship, the planet, the star
  end;

  TDayStart = record
    Turn: Integer;
    Place: Cardinal;
    HullLow: Boolean;
  end;

var
  Started: Boolean = False;
  // The clock (p10-clock): the host's, or what the host told last. PausedAt: when this copy paused.
  ClockSpeed: Integer = CoopClockDefaultSpeed;
  ClockPaused: Boolean = False;
  ClockPausedAt: QWord = 0;
  ClockBy: Integer = -1;
  ResumedAt: QWord = 0;     // the last pause's end (GetTickCount64) and whose press it was
  ResumedBy: Integer = -1;
  PausedBy: Integer = -1;   // whose pause it is: a change of speed in it changes ClockBy only
  ClockChanges: Integer = 0;
  // The auto-pause (p10-stops). Alerts: what stops the clock, of the day AlertTurn (host) or of the
  // pause on (client). AlertDoneTurn: the last day whose auto-pause was made. AutoPauseTurn: the day
  // of the auto-pause that is on, -1 none. Client: DueAlertTurn, the loaded day if it has alerts;
  // AlertAskedTurn, the day it asked the host to pause for.
  Alerts: array of TCoopAlert;
  AlertTurn: Integer = -1;
  AlertDoneTurn: Integer = -1;
  AutoPauseTurn: Integer = -1;
  DueAlertTurn: Integer = -1;
  AlertAskedTurn: Integer = -1;
  PendingAlert: Boolean = False;
  AutoPauses: Integer = 0;
  AlertsMade: array[akAttack..akHull] of Integer;
  // Host: each human as the day began; the last day enemies had it as their target, and where.
  DayStart: array[0..MaxHumanPlayers - 1] of TDayStart;
  TargetedTurn: array[0..MaxHumanPlayers - 1] of Integer;
  TargetedStar: array[0..MaxHumanPlayers - 1] of Cardinal;
  // The captured planet each human was on when the last day went out (CoopPlaceKey), 0 none.
  CapturedPlace: array[0..MaxHumanPlayers - 1] of Cardinal;
  FilmStartedAt: QWord = 0;
  LastFilmMs: Integer = 0;
  // Client (p10-pipeline): orders sent during a film, days held until the film was over; the time
  // from a film's end to the next film's first frame.
  FilmOrders: Integer = 0;
  FilmOrdersTurn: Integer = -1;
  HeldDays: Integer = 0;
  FilmEndedAt: QWord = 0;
  FilmFollows: Boolean = False;
  FilmGapMs: Integer = -1;
  FilmGapMax: Integer = 0;
  HyperspaceFilms: Integer = 0;
  // Client: the star whose images were loaded ahead of a jump there (LoadJumpStarAhead).
  JumpStarLoaded: Cardinal = 0;
  InTick: Boolean = False;
  Port: Word = CoopDefaultPort;
  JoinHost: string = '';
  Peers: TList = nil;

  // Host.
  SnapshotSequence: Cardinal = 0;
  // Tests (p13-delta): the largest snapshot sent as a difference.
  DeltaBytesMax: Integer = 0;
  PublishedTurn: Integer = -1;
  Sent: array[0..15] of TSentSnapshot;
  SentCount, AcksMatched, AcksMismatched: Integer;
  // Host: differing objects the clients reported (p7-hash).
  HostDiffs: Integer;
  OrdersApplied, OrdersRejected, OrdersAimed: Integer;
  CommandsApplied, CommandsRefused: Integer;
  // p10-screens. Host: where each human is landed or docked and since which day (taken with every
  // snapshot): a guest's commands and orders made there on a copy of an older day are taken; how many
  // were. Client: the newest day the host sent; the place and flags of the snapshot that waits; a day
  // that has to be applied although the ranger is docked; the day asked for, when the last command
  // was answered; commands and orders the host has not answered yet; the day the orders count for (snapshots
  // up to it are from before them); where the ranger was before the snapshot being loaded; the screen that opens
  // again after it; days held and caught up with.
  HumanPlace: array[0..MaxHumanPlayers - 1] of Cardinal;
  HumanPlaceSince: array[0..MaxHumanPlayers - 1] of Integer;
  LateCommands, LateOrders: Integer;
  // Client: the government shown again on the day with its battle's result (p12-refusals).
  GovernmentReopened: Integer = 0;
  NewestDay: Integer = -1;
  PendingPlace: Cardinal = 0;
  PendingPlaceFlags: Byte = 0;
  CatchUpNow: Boolean = False;
  DayWanted: Boolean = False;
  LastAnswerAt: QWord = 0;
  CommandsOut: Integer = 0;
  OrdersUnanswered: Boolean = False;
  OrdersForTurn: Integer = -1;
  LoadingFromPlace: Cardinal = 0;
  ReturnScreenId: TGameScreenId = screenNone;
  DaysHeldDocked, DaysCaughtUp, DayRequests: Integer;
  // Host: the applied commands that carried a client's dialogue steps (ckDialog).
  DialoguesApplied: Integer;
  // Host: the films of the last day sent to clients (cmFilm), and where each human's ship was
  // when its day began (the view a film starts from).
  FilmsSent: Integer;
  DayViewTurn: array[0..MaxHumanPlayers - 1] of Integer;
  DayView: array[0..MaxHumanPlayers - 1] of TPointF;
  AwaitingOrders: Boolean = False;
  HostReadyTurn: Integer = -1;
  StatusTurn: Integer = -1;
  MissingMask: Byte;
  // Both: the slots in a minigame (TurnStatus; p5-parked); this copy's own kind.
  ParkedMask: Byte;
  LocalParked: Byte = ParkNone;
  // p12-portraits: what each slot's ranger does and where (sa...), the host's word.
  SlotActivity: array[0..MaxHumanPlayers - 1] of Byte;
  SlotPlace: array[0..MaxHumanPlayers - 1] of UnicodeString;
  AwaitedSince: QWord = 0;
  // Host: the hull's alert of this slot was made and the hull has not been repaired since.
  HullWarned: array[0..MaxHumanPlayers - 1] of Boolean;
  // Both: the planet of this copy's quest or battle; each slot's minigame and planet as the turn
  // status has them (p5-lock). Client: the answer to a battle claim (-1 none yet, 0 refused,
  // 1 granted) and the slot that holds the planet's battle. Battle offers the government held
  // back and battles refused, for the autotest.
  LocalParkPlanet: Cardinal = 0;
  SlotParkKind: array[0..MaxHumanPlayers - 1] of Byte;
  SlotParkPlanet: array[0..MaxHumanPlayers - 1] of Cardinal;
  ClaimAnswer: Integer = -1;
  ClaimHolder: Integer = -1;
  BattleOffersHeld, BattlesRefused: Integer;
  ParkDays, ParkedSnapshots: Integer;
  // Client: snapshots taken while its planetary battle ran (BattleIdle).
  BattleSnapshots: Integer;
  InBattleIdle: Boolean = False;
  // The most days a human's deadlines were held for one minigame (autotest net:heldmax).
  HeldDaysMax: Integer;
  // Minigame results (p5-questres): sent (client) or applied (host); client: snapshots dropped as
  // made before the host took the result, End Turn pressed for a ranger in time debt; host:
  // orders of rangers in time debt left out.
  ResultsSent, ResultsApplied, StaleDropped, DebtEnds: Integer;
  // Client: the quest being played began on this day with this money and these items; the result
  // sent last (its command sequence) is not answered yet.
  QuestStartTurn: Integer = -1;
  QuestStartMoney: Integer;
  QuestItemsBefore: TItemIds;
  // The planetary battle that the client's ranger fights (p5-robots): its day, -1 none, and the
  // ranger's items before it.
  BattleStartTurn: Integer = -1;
  BattleItemsBefore: TItemIds;
  // What the result that ResultWait waits for is (the wait's text): rk*.
  ResultKind: Byte = 0;
  // The client's arcade (p5-arcade): the hole whose arcade it played (0 none), and its ship then.
  ArcadeHoleId: Cardinal = 0;
  ArcadeActive: Boolean = False;
  ArcadeStart: TArcadeStart;
  ResultWait: Boolean = False;
  ResultAnswered: Boolean = False;
  ResultSequence: Cardinal;
  // Reconnects (p7-reconnect). Client: the result's cmCommand as sent (or made while the host
  // was out of reach), kept until the host answers it, so it goes again after a reconnect; the
  // slot this process had (0 none: a fresh join); results sent again; commands dropped or left
  // unanswered by a lost connection, told once the host's galaxy is back. Host: the last result
  // taken from each slot and whether it was done (a result sent again is not applied twice);
  // the slots that had a guest in this session; reconnects and links lost.
  ResultPayload: TBufEC = nil;
  LastSlot: Integer = -1;
  ResultsResent: Integer;
  // Client: commands the host never answered before a connection was lost (the most at once),
  // made while there was no connection, and the sum already told to the player.
  UnansweredLost, OfflineDropped, LostTold: Integer;
  SlotResultSequence: array[0..MaxHumanPlayers - 1] of Cardinal;
  SlotResultDone: array[0..MaxHumanPlayers - 1] of Boolean;
  SlotWasJoined: array[0..MaxHumanPlayers - 1] of Boolean;
  Reconnects, LinksLost, ResultsRepeated: Integer;
  // Both: the slots of guests that were in and are out of reach now (TurnStatus).
  OfflineMask: Byte;
  WaitParent: TMessageLoopGI;
  WaitCaption: UnicodeString;
  // Host, turn timer (p4-timer): the day it runs for and when it ends; the day the late clients
  // were no longer waited for; the day whose computation has started (no orders taken back).
  TimerTurn: Integer = -1;
  TimerDeadline: QWord;
  StatusTimerTurn: Integer = -1;
  CutTurn: Integer = -1;
  DayStartedTurn: Integer = -1;
  CutDays, Withdrawals: Integer;
  // Both: the day End Turn was pressed when the time was up.
  AutoEndedTurn: Integer = -1;
  AutoEnds: Integer;
  // Server (p8-autopilot): when it started the day it computes, the new days it published (long
  // flights' too) and the longest from the guests' orders to the new day's snapshot.
  ServerDayStart: QWord;
  ServerDays, ServerDayMaxMs: Integer;

  // Client.
  Server: TCoopPeer = nil;
  Slot: Integer = -1;
  Rejected: Boolean = False;
  ReconnectAt: QWord = 0;
  Pending: TBufEC = nil;               // newest snapshot not yet applied (UI thread)
  PendingSequence: Cardinal;
  PendingTurn: Integer;
  PendingFingerprint: Cardinal;
  // This client's slot when it came: the connection may be lost before it is applied.
  PendingSlot: Integer = -1;
  PendingTable: TStateTable;
  // p7-delta experiment (host): the table of the last new day and what deltas would have weighed.
  DeltaPrev: TStateTable;
  DeltaPrevTurn: Integer = -1;
  DeltaDays: Integer = 0;
  DeltaSumImage, DeltaSumObjectsZ, DeltaSumStarOwn, DeltaSumOutside: Int64;
  // Client (p10-inplace; p7-delta's experiment before): days applied with no load screen, and how
  // long each day took from the start of its applying to the first screen that shows it.
  // --coop-day-load-screen brings back fGameLoad for every day.
  InPlaceDays: Boolean = True;
  // Days whose star had this many images not cached yet show the short load screen.
  InPlaceImageLimit: Integer = 8;
  InPlaceLoadScreens: Integer = 0;
  MeasureDeltas: Boolean = False;
  InPlaceApplied: Integer = 0;
  ApplyStartedAt: QWord = 0;
  DaysShown: Integer = 0;
  ShowMsSum, ShowMsMax, LoadMsSum: QWord;
  Loading: TBufEC = nil;               // handed to the loader thread
  LoadingSequence: Cardinal;
  LoadingSlot: Integer;
  LoadingFingerprint: Cardinal;
  LoadingTable: TStateTable;
  // Client (p7-hash): the objects that differed in the last loaded snapshot, sent with its ack,
  // and all such objects found so far; the day --coop-test-desync spoils (-1: none).
  AckDiffs: TStateDiffs;
  ClientDiffs: Integer;
  TestDesyncTurn: Integer = -1;
  AckReady: LongInt = 0;               // set by the loader thread, sent by the UI thread
  AckSequence, AckFingerprint, AckMs: Cardinal;
  AckTurn: Integer;
  Applied, AppliedTurn, Matched, Mismatched: Integer;
  // CoopEndings: the clients were sent the galaxy where the game is over for all.
  GameOverSent: Boolean = False;
  OrdersSent, OrdersTaken: Integer;
  SubmittedTurn: Integer = -1;
  // Client, turn timer and taking orders back (p4-timer, p4-ui).
  ClientTimerTurn: Integer = -1;
  ClientDeadline: QWord;
  WithdrawTurn: Integer = -1;          // asked the host to take back the orders of this day
  Withdrawn: Boolean = False;          // the host did: back to the orders
  HostLost, NotifyHostLost: Boolean;
  CommandSequence: Cardinal = 0;
  CommandsIssued, CommandsDone, CommandsDenied: Integer;
  // Client: dialogue traces sent (CoopDialogs).
  DialoguesSent: Integer;
  // Client: the film of the last day that came before the snapshot it belongs to (cmFilm),
  // then with the snapshot being loaded, then loaded into PrimaryFilm for the star map.
  PendingFilm: TBufEC = nil;
  PendingFilmSequence: Cardinal;
  PendingFilmTurn: Integer;
  PendingFilmDeparture: Boolean;
  PendingFilmView: TPointF;
  LoadingFilm: TBufEC = nil;
  LoadingFilmTurn: Integer;
  LoadingFilmDeparture: Boolean;
  LoadingFilmView: TPointF;
  // p13-camera: what the star map showed when the day began to apply; it goes on with it.
  KeptViewStar: Cardinal = 0;
  KeptViewCenter: TPoint;
  KeptViewFollow: Boolean;
  ViewsKept: Integer = 0;
  FilmReady: Boolean = False;
  FilmsStarted, FilmsFinished: Integer;
  // The day stopped the ranger's long flight (TStar.InterruptLongTravel, which the save
  // leaves out): bit 1 of the film's flags.
  PendingFilmInterrupted, LoadingFilmInterrupted: Boolean;
  AutoTravelDays: Integer;
  // Client (p10-standing): days its turn did not end by itself after a film in space.
  StandingStops: Integer;
  // Client (p10-standing): CoopLastOrdersDocked.
  LastOrdersDocked: Boolean = False;
  // Client (p10-orders): the orders sent last and those the player gave last, until the host has them;
  // answers awaited; orders on their way to the next day's copy, and their star.
  SentOrders: TBufEC = nil;
  GivenOrders: TBufEC = nil;
  CarriedOrders: TBufEC = nil;
  CarriedStarId: Cardinal = 0;
  OrdersAwaited: Integer = 0;
  LastOrdersTaken: Boolean = False;
  OrdersResent, OrdersCarried: Integer;
  // Host: orders a guest changed before the day began.
  OrdersReplaced: Integer;
  // Client: the sequence numbers of the dialogue traces sent and not answered yet, and the traces
  // the host did.
  DialogueSequences: array of Cardinal;
  DialoguesDone: Integer;
  // The ship layout (CoopCommands.WriteShipLayout) the host has or will have: loaded with the
  // snapshot or sent since.
  KnownLayout: TBufEC = nil;
  // The host refused a command: this copy is ahead of the host's galaxy until the next snapshot,
  // and the host would refuse a layout made on it.
  LayoutHeld: Boolean = False;
  // The day of the last command, and the last command made before the copy got a newer day: that day
  // has it done or, if refused, not at all, so its refusal holds nothing here (p10-scripttalk).
  LastCommandTurn: Integer = -1;
  OlderDaySequence: Cardinal = 0;
  PendingRefusals: array of UnicodeString;
  MenuRoom, RoomLocked: Boolean;
  // p7-save: the room is a loaded save's (names from the save, kept when a guest leaves); the
  // host's dialog waits for the guests to come back.
  ContinueRoom, GuestWait: Boolean;
  // A save's human that has left the game (its ending, CoopEnded): no guest is waited for.
  RoomEnded: array[0..MaxHumanPlayers - 1] of Boolean;
  RoomPlayers, PreviousPlayers, RequestedSlot: Integer;
  RequestedAny: Boolean;   // no place asked for, until the room gives one
  RoomChoices: array[0..MaxHumanPlayers - 1] of TCoopRangerChoice;
  RoomRoster, RoomError: UnicodeString;
  // p8-launch: the server's owner (a lobby's game; 0: started by hand), how long it waits with no
  // guest, since when it has none; where its administrator's saves go.
  OwnerPid: Cardinal = 0;
  OwnerIdleMs: QWord = CoopOwnedIdleSeconds * 1000;
  OwnerGuestSeenAt: QWord = 0;
  OwnerIdleDone: Boolean = False;
  AdminSaveDir: WideString = '';
  // p8-launch: a server's administrator asked for the new campaign (cmServerStart); its main menu
  // opens the new game screen.
  ServerStartAsked: Boolean = False;
  // Guest: the server's room is a new campaign's with every ranger chosen (its roster); the
  // campaign was asked for.
  RosterFull: Boolean = False;
  StartSent: Boolean = False;
  // p9-room. Host: the ready marks of the places, the room's revision. Every copy: the room as it
  // was last published (View*), the refusals this guest got.
  RoomReady: array[0..MaxHumanPlayers - 1] of Boolean;
  RoomRevision: Cardinal = 0;
  ViewRevision: Cardinal = 0;
  ViewPlaces: Integer = 0;
  ViewFirst: Integer = 0;
  ViewSave: Boolean = False;
  ViewOwn: Integer = -1;
  ViewPlace: array[0..MaxHumanPlayers - 1] of TCoopRoomPlace;
  ViewTimer: Integer = 0;
  ViewKnown: Boolean = False;
  // p9-settings: the game's settings (CoopRules), the host's and as last published.
  RoomRules: TCoopRuleValues;
  ViewRules: TCoopRuleValues;
  RoomRefusals: Integer = 0;
  RoomRefusalReason: Integer = 0;
  RoomChanges: Integer = 0;
  // p9-continue. Server: a save's room that has not begun (the save its process started with):
  // guests take its rangers, no galaxy goes to them until the administrator starts it. Its save's
  // name and day; as last published (View*).
  SaveRoomOpen: Boolean = False;
  SaveTitle: UnicodeString = '';
  SaveDay: Integer = 0;
  ViewSaveOpen: Boolean = False;
  ViewSaveTitle: UnicodeString = '';
  ViewSaveDay: Integer = 0;
  OwnPlayerId: UnicodeString = '';

function CoopRoomRefusals: Integer;
begin
  Result := RoomRefusals;
end;

function CoopRoomRefusalReason: Integer;
begin
  Result := RoomRefusalReason;
end;

function CoopRoomChoice(Index: Integer): TCoopRangerChoice;
begin
  Result := RoomChoices[Index];
end;

function ValidCoopRangerName(const Name: UnicodeString): Boolean;
var
  C: WideChar;
begin
  Result := (Length(Name) in [1..24]) and (Trim(Name) = Name);
  for C in Name do
    if (C < ' ') or (C = '<') or (C = '>') or (C = '{') or (C = '}') then
      Exit(False);
end;

function CoopDefaultRangerChoice(const Name: UnicodeString): TCoopRangerChoice;
begin
  Result := Default(TCoopRangerChoice);
  Result.Name := Name;
  Result.Race := oiHuman;
  Result.Preset := 1;
  Result.Portrait := 0;
  Result.Skills[0] := psAccuracy;
  Result.Skills[1] := psTrading;
  Result.Items[0] := 1;
  Result.Items[1] := 2;
end;

// The last portrait of a race, as the new game screen counts them (StyleFace<race>: 00, 01, ...).
function LastCoopPortrait(Race: TOwnerId): Integer;
var
  Block: TBlockParEC;
  Text: string;
begin
  Result := -1;
  if GameDataConfig = nil then
    Exit(63);
  Block := GameDataConfig.GetBlockByPath('StyleFace' + OwnerInfo[RaceToOwner(Race)].InternalName);
  if Block = nil then
    Exit(63);
  repeat
    Inc(Result);
    Text := IntToStr(Result);
    if Result < 10 then
      Text := '0' + Text;
  until Block.CountParams(Text) <= 0;
  Dec(Result);
end;

function ValidCoopRangerChoice(const Choice: TCoopRangerChoice): Boolean;
begin
  Result := ValidCoopRangerName(Choice.Name) and (Choice.Race <= oiGaal) and (Choice.Preset in [1..5])
      and (Choice.Skills[0] <> Choice.Skills[1]) and (Choice.Items[0] in [1..12]) and (Choice.Items[1] in [1..12])
      and (Choice.Items[0] <> Choice.Items[1]) and (Choice.Portrait <= Max(0, LastCoopPortrait(Choice.Race)));
end;

procedure WriteRangerChoice(Buffer: TBufEC; const Choice: TCoopRangerChoice);
begin
  Buffer.AddWideStringZ(Choice.Name);
  Buffer.AddByte(Ord(Choice.Race));
  Buffer.AddByte(Choice.Preset);
  Buffer.AddByte(Choice.Portrait);
  Buffer.AddByte(Ord(Choice.Skills[0]));
  Buffer.AddByte(Ord(Choice.Skills[1]));
  Buffer.AddByte(Choice.Items[0]);
  Buffer.AddByte(Choice.Items[1]);
end;

// Values out of their types' range are not stored as such: the choice gets preset 0, which
// ValidCoopRangerChoice refuses.
function ReadRangerChoice(Buffer: TBufEC): TCoopRangerChoice;
var
  I, Value: Integer;
  Bad: Boolean;
begin
  Result := Default(TCoopRangerChoice);
  Result.Name := Buffer.ReadWideString;
  Value := Buffer.GetByte;
  Bad := Value > Ord(oiGaal);
  Result.Race := TOwnerId(Min(Value, Ord(oiGaal)));
  Result.Preset := Buffer.GetByte;
  Result.Portrait := Buffer.GetByte;
  for I := 0 to 1 do
  begin
    Value := Buffer.GetByte;
    Bad := Bad or (Value > Ord(High(TPilotSkill)));
    Result.Skills[I] := TPilotSkill(Min(Value, Ord(High(TPilotSkill))));
  end;
  for I := 0 to 1 do
    Result.Items[I] := Buffer.GetByte;
  if Bad then
    Result.Preset := 0;
end;

procedure ClearRoomPlace(Index: Integer);
begin
  RoomChoices[Index] := Default(TCoopRangerChoice);
  RoomReady[Index] := False;
end;

procedure ResetRoomView;
var
  I: Integer;
begin
  ViewRevision := 0;
  ViewPlaces := 0;
  ViewFirst := 0;
  ViewSave := False;
  ViewOwn := -1;
  ViewTimer := 0;
  ViewKnown := False;
  ViewRules := DefaultCoopRules;
  ViewSaveOpen := False;
  ViewSaveTitle := '';
  ViewSaveDay := 0;
  for I := 0 to High(ViewPlace) do
    ViewPlace[I] := Default(TCoopRoomPlace);
end;

function OpenCoopRoom(Players: Integer): Boolean;
begin
  MenuRoom := True;
  PreviousPlayers := CoopNewGamePlayers;
  RoomPlayers := Players;
  CoopRole := crHost;
  StartCoopSession;
  Result := RoomError = '';
end;

procedure JoinCoopRoom(const Address: string; RangerSlot: Integer; const Choice: TCoopRangerChoice);
begin
  MenuRoom := True;
  PreviousPlayers := CoopNewGamePlayers;
  RequestedAny := RangerSlot = CoopAnyPlace;
  if RequestedAny then
    RequestedSlot := 0
  else
    RequestedSlot := RangerSlot;
  RoomChoices[RequestedSlot] := Choice;
  JoinHost := Address;
  CoopRole := crClient;
  StartCoopSession;
end;

function SlotOccupied(Index: Integer): Boolean; forward;
procedure PublishTurnStatus(Force: Boolean = False); forward;
procedure AddChatLine(const Text: UnicodeString); forward;
procedure HostAdminCommand(Peer: TCoopPeer; const Text: UnicodeString); forward;
function ChatSpeaker(Index: Integer; const Fallback: UnicodeString): UnicodeString; forward;

function SlotAdmin(Index: Integer): Boolean; forward;

// Every place has its ranger; a new campaign's room also needs each guest but the administrator
// ready (p9-room). A save's room needs its rangers' guests back.
function CoopRoomFull: Boolean;
var
  I: Integer;
  Anyone: Boolean;
begin
  // p9-continue: a save's room that has not begun may start with rangers nobody took (they wait
  // as a guest's that left); every guest in it but the administrator ready.
  if SaveRoomOpen then
  begin
    Anyone := False;
    for I := 0 to RoomPlayers - 1 do
      if SlotOccupied(I) then
      begin
        Anyone := True;
        if not RoomReady[I] and not SlotAdmin(I) then
          Exit(False);
      end;
    Exit(Anyone);
  end;
  for I := Ord(not CoopServerMode) to RoomPlayers - 1 do
    if (RoomChoices[I].Name = '') or (ContinueRoom and not RoomEnded[I] and not SlotOccupied(I))
        or (not ContinueRoom and not RoomReady[I] and not SlotAdmin(I)) then
      Exit(False);
  Result := True;
end;

function LockCoopRoom: Boolean;
begin
  if not CoopRoomFull then Exit(False);
  RoomLocked := True;
  CoopClearChat;
  CoopNewGamePlayers := RoomPlayers;
  Result := True;
end;

function CoopRoomHasSnapshot: Boolean;
begin
  Result := Pending <> nil;
end;

function CoopJoinRefused: Boolean;
begin
  Result := Rejected;
end;

function CoopRoomStatus: UnicodeString;
begin
  if RoomError <> '' then Exit(RoomError);
  if (CoopRole = crClient) and (Slot < 0) then Exit(LocalizedText('Coop.Connecting'));
  Result := RoomRoster;
  if (CoopRole = crHost) and (GetEnvironmentVariable('COMPUTERNAME') <> '') then
    Result := LocalizedText('Coop.Address') + '  ' + UnicodeString(GetEnvironmentVariable('COMPUTERNAME')) + #13#10#13#10 + Result;
end;

procedure OpenServerRoom(Continue: Boolean); forward;

procedure LeaveCoopRoom;
var
  I: Integer;
begin
  CoopContinuePending := False;
  // A server leaves no room: back in its main menu it opens a new one, unless the one it has is
  // still a new campaign's that no game was made of (its guests stay).
  if CoopServerMode then
  begin
    if not (MenuRoom and not ContinueRoom and not RoomLocked and (PublishedTurn < 0)) then
      OpenServerRoom(False);
    Exit;
  end;
  if not MenuRoom then Exit;
  StopCoopSession;
  CoopRole := crNone;
  CoopNewGamePlayers := PreviousPlayers;
  MenuRoom := False;
  RoomLocked := False;
  ContinueRoom := False;
  GuestWait := False;
  SaveRoomOpen := False;
  FillChar(RoomEnded, SizeOf(RoomEnded), 0);
  RoomError := '';
  RoomRoster := '';
  RosterFull := False;
  StartSent := False;
  Slot := -1;
  RequestedSlot := 0;
  RequestedAny := False;
  ReconnectAt := 0;
  Rejected := False;
  PublishedTurn := -1;
  LayoutHeld := False;
  SetLength(DialogueSequences, 0);
  DropDialogTrace;
  for I := Low(RoomChoices) to High(RoomChoices) do
    ClearRoomPlace(I);
  ResetRoomView;
end;

function ParseCoopSessionArgument(const Argument: string): Boolean;
var
  Value: string;
  Colon: Integer;
begin
  Result := True;
  if Argument = '--coop-server' then
  begin
    CoopServerMode := True;
    CoopRole := crHost;
  end
  else if Argument = '--coop-host' then
    CoopRole := crHost
  else if Copy(Argument, 1, 12) = '--coop-host=' then
  begin
    CoopRole := crHost;
    Port := StrToIntDef(Copy(Argument, 13, MaxInt), CoopDefaultPort);
  end
  else if Copy(Argument, 1, 12) = '--coop-join=' then
  begin
    CoopRole := crClient;
    Value := Copy(Argument, 13, MaxInt);
    Colon := Pos(':', Value);
    if Colon > 0 then
    begin
      Port := StrToIntDef(Copy(Value, Colon + 1, MaxInt), CoopDefaultPort);
      Value := Copy(Value, 1, Colon - 1);
    end;
    if Value = '' then
      Value := 'localhost';
    JoinHost := Value;
  end
  else if Copy(Argument, 1, 18) = '--coop-turn-timer=' then
    CoopTurnTimerSeconds := StrToIntDef(Copy(Argument, 19, MaxInt), 0)
  // Seconds of silence after which a connection counts as lost (p7-reconnect); 0: never.
  else if Copy(Argument, 1, 20) = '--coop-link-timeout=' then
    CoopLinkTimeoutMs := StrToIntDef(Copy(Argument, 21, MaxInt), 10) * 1000
  // Test aid (p7-hash): the client changes the snapshot of this day after loading it, before its
  // fingerprint (one planet and the host's first human's money), as a desync would.
  else if Copy(Argument, 1, 19) = '--coop-test-desync=' then
    TestDesyncTurn := StrToIntDef(Copy(Argument, 20, MaxInt), -1)
  // Client (p10-inplace): the host's new day loads between two screens, with no game load screen
  // (CoopApplyDayHook); the default now, the switch stays for old scripts.
  else if Argument = '--coop-inplace-day' then
    InPlaceDays := True
  // Client: every new day through the game load screen, as before p10-inplace (comparisons).
  else if Argument = '--coop-day-load-screen' then
    InPlaceDays := False
  // Tests: the lobby's port, here and on the server the lobby starts.
  else if Copy(Argument, 1, 18) = '--coop-lobby-port=' then
  begin
    CoopLobbyPort := StrToIntDef(Copy(Argument, 19, MaxInt), CoopDefaultPort);
    Port := CoopLobbyPort;
    CoopServerExtraArgs := CoopServerExtraArgs + ' ' + UnicodeString(Argument);
  end
  // Client (p13-takeoff): it stops for orders after its take-off (tests; run-net.ps1 passes it unless -FlyOn).
  else if Argument = '--coop-hold-takeoff' then
    CoopTakeoffHold := True
  // Client (p10-standing): the old way, its orders after every film in space (the network tests
  // that drive the star map between films; run-net.ps1 passes it unless -StandingOrders).
  // A server its lobby starts goes the same way.
  else if Argument = '--coop-hold-orders' then
  begin
    CoopStandingOrders := False;
    CoopServerExtraArgs := CoopServerExtraArgs + ' ' + UnicodeString(Argument);
  end
  // Host (p10-stops): the clock never pauses by itself (tests of the clock, long runs).
  else if Argument = '--coop-no-auto-pause' then
  begin
    CoopAutoPause := False;
    CoopServerExtraArgs := CoopServerExtraArgs + ' ' + UnicodeString(Argument);
  end
  // p7-delta experiment (host): log what each new day changes ([delta] lines).
  else if Argument = '--coop-measure-load' then
    CoopMeasureLoad := True
  else if Argument = '--coop-measure-delta' then
    MeasureDeltas := True
  else if Copy(Argument, 1, 17) = '--coop-admin-key=' then
    CoopAdminKey := UnicodeString(Copy(Argument, 18, MaxInt))
  // p8-launch: a server a lobby started (the process id of that game): it ends by itself once it
  // has had no guest for CoopOwnedIdleSeconds (--coop-owner-idle=<s> for the tests).
  else if Argument = '--coop-lobby-host' then
    CoopLobbyInProcess := True
  else if Argument = '--coop-test-standin' then
    CoopTestStandIn := True
  else if Argument = '--coop-test-fast' then
    CoopTestFast := True
  else if Copy(Argument, 1, 13) = '--coop-owner=' then
    OwnerPid := StrToIntDef(Copy(Argument, 14, MaxInt), 0)
  else if Copy(Argument, 1, 18) = '--coop-owner-idle=' then
  begin
    OwnerIdleMs := QWord(StrToIntDef(Copy(Argument, 19, MaxInt), CoopOwnedIdleSeconds)) * 1000;
    CoopServerExtraArgs := CoopServerExtraArgs + ' ' + UnicodeString(Argument);
  end
  // p8-launch: the server's administrator saves (/save, /saves, /load) in this folder, the
  // player's own Save folder, where the lobby's "Load game" finds them.
  else if Copy(Argument, 1, 16) = '--coop-save-dir=' then
    AdminSaveDir := IncludeTrailingPathDelimiter(UTF8Decode(Copy(Argument, 17, MaxInt)))
  else
    Result := False;
end;

function CoopClientLoading: Boolean;
begin
  Result := (CoopRole = crClient) and (Loading <> nil);
end;

function CoopIsNetworkClient: Boolean;
begin
  Result := CoopRole = crClient;
end;

// SR_COOP_NET_DUMP: CRC32 of every star, planet and ship as they serialize, one per line, to
// find the objects behind a fingerprint mismatch.
procedure DumpObjectFingerprints(const FileName: string);
var
  Lines: TStringList;
  Buffer: TBufEC;
  I, J: Integer;
  Star: TStar;

  function Crc(Obj: TObject): string;
  begin
    Buffer.Clear;
    if Obj is TStar then
      TStar(Obj).SaveToBuffer(Buffer)
    else if Obj is TPlanet then
      TPlanet(Obj).SaveToBuffer(Buffer)
    else if Obj is TShip then
      TShip(Obj).SaveToBuffer(Buffer);
    Result := Format('%.8x %d', [ComputeCrc32(Buffer.Data, Buffer.DataSize), Buffer.DataSize]);
  end;

begin
  Lines := TStringList.Create;
  Buffer := TBufEC.Create;
  try
    for I := 0 to Galaxy.Stars.Count - 1 do
    begin
      Star := TStar(Galaxy.Stars[I]);
      Lines.Add(Format('star %d %s', [Star.Id, Crc(Star)]));
      for J := 0 to Star.Planets.Count - 1 do
        Lines.Add(Format('  planet %d %s', [TPlanet(Star.Planets[J]).Id, Crc(TPlanet(Star.Planets[J]))]));
      for J := 0 to Star.Ships.Count - 1 do
        Lines.Add(Format('  ship %d %s %s', [TShip(Star.Ships[J]).Id, TShip(Star.Ships[J]).ClassName, Crc(TShip(Star.Ships[J]))]));
    end;
    Lines.SaveToFile(FileName);
  finally
    Buffer.Free;
    Lines.Free;
  end;
end;

// CRC32 of the world as a save writes it: the day, every star with its planets, ships, items
// and missiles, and the humans' own data. Left out is what a loaded save writes differently
// from its source although nothing in play differs (RESEARCH.md, "Network snapshots"):
// galaxy counters and averages, the random state, constellation outlines, script variables
// that hold object addresses, and the active player's message bubbles (loading renews the
// day of the cargo bubble). With a table (p7-hash) it also gives the same bytes cut by
// object: the day, each star (its slice, planets and ships included), each planet and ship of
// the star on its own, and the humans' block.
function StateFingerprintTable(Table: PStateTable): Cardinal;
var
  Buffer, Whole, Part: TBufEC;
  I, J, Count, Start, SavedCount: Integer;
  Keys: array of TBlockParEC;
  Empty: TBlockParEC;
  Star: TStar;

  procedure Add(Kind: Byte; Id, Crc, Size: Cardinal);
  begin
    SetLength(Table^, Count + 1);
    Table^[Count].Kind := Kind;
    Table^[Count].Id := Id;
    Table^[Count].Crc := Crc;
    Table^[Count].Size := Size;
    Inc(Count);
  end;

  procedure AddObject(Kind: Byte; Obj: TObject; Id: Cardinal);
  begin
    Part.Clear;
    if Obj is TPlanet then
      TPlanet(Obj).SaveToBuffer(Part)
    else
      TShip(Obj).SaveToBuffer(Part);
    Add(Kind, Id, Part.ComputeCrc32, Part.DataSize);
  end;

begin
  Buffer := TBufEC.Create;
  Part := nil;
  Count := 0;
  if Table <> nil then
  begin
    SetLength(Table^, 0);
    Part := TBufEC.Create;
  end;
  // The achievements a human was awarded are each machine's own (its profile unlocks them; the
  // host does not for a client's human), so they are left out of the comparison.
  Empty := TBlockParEC.Create;
  SetLength(Keys, Galaxy.HumanPlayers.Count);
  for I := 0 to Galaxy.HumanPlayers.Count - 1 do
  begin
    Keys[I] := TPlayer(Galaxy.HumanPlayers[I]).AwardedAchievementKeys;
    TPlayer(Galaxy.HumanPlayers[I]).AwardedAchievementKeys := Empty;
  end;
  try
    Buffer.AddInt32(Galaxy.CurrentTurn);
    if Table <> nil then
      Add(skDay, 0, Cardinal(Galaxy.CurrentTurn), 4);
    for I := 0 to Galaxy.Stars.Count - 1 do
    begin
      Star := TStar(Galaxy.Stars[I]);
      Start := Buffer.DataSize;
      Star.SaveToBuffer(Buffer);
      if Table <> nil then
      begin
        Add(skStar, Star.Id, Buffer.ComputeCrc32Range(Start, Buffer.DataSize), Buffer.DataSize - Start);
        for J := 0 to Star.Planets.Count - 1 do
          AddObject(skPlanet, Star.Planets[J], TPlanet(Star.Planets[J]).Id);
        for J := 0 to Star.Ships.Count - 1 do
          AddObject(skShip, Star.Ships[J], TShip(Star.Ships[J]).Id);
      end;
    end;
    Start := Buffer.DataSize;
    Galaxy.SaveHumanPlayers(Buffer);
    if Table <> nil then
      Add(skHumans, 0, Buffer.ComputeCrc32Range(Start, Buffer.DataSize), Buffer.DataSize - Start);
    for I := 0 to Galaxy.HumanPlayers.Count - 1 do
      TPlayer(Galaxy.HumanPlayers[I]).AwardedAchievementKeys := Keys[I];
    FreeAndNil(Empty);
    Result := ComputeCrc32(Buffer.Data, Buffer.DataSize);
    // SR_COOP_NET_DUMP=1: the whole galaxy and a CRC per star, planet and ship next to every
    // fingerprint (<user dir>/net-<crc>.bin and .txt), to compare a mismatch byte by byte.
    if GetEnvironmentVariable('SR_COOP_NET_DUMP') <> '' then
    begin
      SavedCount := Galaxy.SaveCount;
      Whole := TBufEC.Create;
      try
        Galaxy.SaveToBuffer(Whole);
        with TFileStream.Create(NativeGamePath(GetGameUserDirectory + Format('net-%.8x.bin', [Result])), fmCreate) do
          try
            WriteBuffer(Whole.Data^, Whole.DataSize);
          finally
            Free;
          end;
      finally
        Whole.Free;
        Galaxy.SaveCount := SavedCount;
      end;
      DumpObjectFingerprints(NativeGamePath(GetGameUserDirectory + Format('net-%.8x.txt', [Result])));
    end;
  finally
    if Empty <> nil then
    begin
      for I := 0 to Galaxy.HumanPlayers.Count - 1 do
        TPlayer(Galaxy.HumanPlayers[I]).AwardedAchievementKeys := Keys[I];
      Empty.Free;
    end;
    Part.Free;
    Buffer.Free;
  end;
end;

function StateFingerprint: Cardinal;
begin
  Result := StateFingerprintTable(nil);
end;

// What a state table's entry is, in the galaxy this copy holds now: kind, id and name.
function DescribeStateEntry(Kind: Byte; Id: Cardinal): UnicodeString;
var
  I, J: Integer;
  Star: TStar;
  Ship: TShip;
begin
  case Kind of
    skDay: Exit('day');
    skHumans: Exit('humans'' data');
  end;
  for I := 0 to Galaxy.Stars.Count - 1 do
  begin
    Star := TStar(Galaxy.Stars[I]);
    if (Kind = skStar) and (Star.Id = Id) then
      Exit(WideFormat('star %d %s', [Id, Star.Name]));
    if Kind = skPlanet then
      for J := 0 to Star.Planets.Count - 1 do
        if TPlanet(Star.Planets[J]).Id = Id then
          Exit(WideFormat('planet %d %s (%s)', [Id, TPlanet(Star.Planets[J]).Name, Star.Name]));
    if Kind = skShip then
      for J := 0 to Star.Ships.Count - 1 do
      begin
        Ship := TShip(Star.Ships[J]);
        if Ship.Id = Id then
          Exit(WideFormat('ship %d %s %s (%s)', [Id, Ship.ClassName, Ship.GetName, Star.Name]));
      end;
  end;
  case Kind of
    skStar: Result := WideFormat('star %d', [Id]);
    skPlanet: Result := WideFormat('planet %d', [Id]);
    skShip: Result := WideFormat('ship %d', [Id]);
  else
    Result := WideFormat('object %d of kind %d', [Id, Kind]);
  end;
end;

function DescribeStateDiff(const Diff: TStateDiff): UnicodeString;
begin
  Result := DescribeStateEntry(Diff.Kind, Diff.Id);
  if (Diff.HostCrc = 0) and (Diff.HostSize = 0) then
    Result := Result + WideFormat(': only on the client (%.8x, %d bytes)', [Diff.ClientCrc, Diff.ClientSize])
  else if (Diff.ClientCrc = 0) and (Diff.ClientSize = 0) then
    Result := Result + WideFormat(': only on the host (%.8x, %d bytes)', [Diff.HostCrc, Diff.HostSize])
  else
    Result := Result + WideFormat(': host %.8x %d bytes, client %.8x %d bytes',
        [Diff.HostCrc, Diff.HostSize, Diff.ClientCrc, Diff.ClientSize]);
end;

// The entries of the host's and the client's tables that differ, in the client's order, then
// those only the host has.
function CompareStateTables(const Host, Client: TStateTable): TStateDiffs;
var
  I, J: Integer;
  Found: array of Boolean;
  Diff: TStateDiff;
begin
  SetLength(Result, 0);
  SetLength(Found, Length(Host));
  for I := 0 to High(Client) do
  begin
    J := 0;
    while (J <= High(Host)) and ((Host[J].Kind <> Client[I].Kind) or (Host[J].Id <> Client[I].Id) or Found[J]) do
      Inc(J);
    Diff.Kind := Client[I].Kind;
    Diff.Id := Client[I].Id;
    Diff.ClientCrc := Client[I].Crc;
    Diff.ClientSize := Client[I].Size;
    if J > High(Host) then
    begin
      Diff.HostCrc := 0;
      Diff.HostSize := 0;
    end
    else
    begin
      Found[J] := True;
      if (Host[J].Crc = Client[I].Crc) and (Host[J].Size = Client[I].Size) then
        Continue;
      Diff.HostCrc := Host[J].Crc;
      Diff.HostSize := Host[J].Size;
    end;
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := Diff;
  end;
  for J := 0 to High(Host) do
    if not Found[J] then
    begin
      Diff.Kind := Host[J].Kind;
      Diff.Id := Host[J].Id;
      Diff.HostCrc := Host[J].Crc;
      Diff.HostSize := Host[J].Size;
      Diff.ClientCrc := 0;
      Diff.ClientSize := 0;
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := Diff;
    end;
end;

procedure WriteStateTable(Payload: TBufEC; const Table: TStateTable);
var
  I: Integer;
begin
  Payload.AddDWord(Length(Table));
  for I := 0 to High(Table) do
  begin
    Payload.AddByte(Table[I].Kind);
    Payload.AddDWord(Table[I].Id);
    Payload.AddDWord(Table[I].Crc);
    Payload.AddDWord(Table[I].Size);
  end;
end;

procedure ReadStateTable(Payload: TBufEC; out Table: TStateTable);
var
  I: Integer;
begin
  SetLength(Table, Payload.GetUInt32);
  for I := 0 to High(Table) do
  begin
    Table[I].Kind := Payload.GetByte;
    Table[I].Id := Payload.GetUInt32;
    Table[I].Crc := Payload.GetUInt32;
    Table[I].Size := Payload.GetUInt32;
  end;
end;

// A top-level screen with no dialog over it and no shutter animation.
function ScreenAtRest: Boolean;
var
  Screen: TMessageLoopGI;
begin
  Result := False;
  Screen := TMessageLoopGI(RegisteredScreens[CurrentScreenId]);
  if (Screen = nil) or (GetInnermostScreenLoop <> Screen) then
    Exit;
  if (ActiveLoadPanel <> nil) and ActiveLoadPanel.IsAnimatingShutters then
    Exit;
  // Someone typing in the chat panel's input line (p9-chat): as with the chat window before,
  // nothing new opens over it, and a client's new day waits until the line is left.
  if CoopChatPanelFocused then
    Exit;
  Result := True;
end;

// The bottom panel of the screen (if it has one) does not lock navigation.
function NavigationFree: Boolean;
var
  Screen: TObject;
begin
  Screen := RegisteredScreens[CurrentScreenId];
  Result := not (Screen is TMessageLoopGIWithMainPanel)
      or (TMessageLoopGIWithMainPanel(Screen).MainPanel = nil)
      or not TMessageLoopGIWithMainPanel(Screen).MainPanel.NavigationLocked;
end;

// The game waits for the active player's orders where a save can be made: the star map in
// order mode, a planet or a station, nothing being computed.
function OrdersAtRest: Boolean;
begin
  Result := (Galaxy <> nil) and not Galaxy.Destroying and (GetPlayer <> nil) and not MemorySnapshotActive
      and (CurrentScreenId in [screenStarMap, screenPlanet, screenPlanetNO, screenRuinsTalk])
      and ScreenAtRest
      and not IsTurnCalculationRunning
      and NavigationFree
      and not HasPendingScriptRequests
      and (Galaxy.SpecialSimulationMode = 0)
      // A talk with a ship and the trade it opens (p8-tests: a server's next day came inside one,
      // the client crashed in TfTalk).
      and not TalkSessionOpen
      and ((CurrentScreenId <> screenStarMap) or ((StarMapScreen.Mode = smmOrders) and not StarMapScreen.WaitsForDay
          // A talk about to open (the autotest's "talk"): its ship is this galaxy's.
          and (StarMapScreen.PendingTalkShip = nil)));
end;

function LoopbackAddress(const Address: string): Boolean;
begin
  Result := (Copy(Address, 1, 4) = '127.') or (Copy(Address, 1, 9) = 'localhost') or (Copy(Address, 1, 3) = '::1');
end;

function AdminMark(Admin: Boolean; const Text: string): string;
begin
  if Admin then
    Result := Text
  else
    Result := '';
end;

procedure SendReject(Peer: TCoopPeer; Reason: Word; const Text: UnicodeString);
var
  Payload: TBufEC;
begin
  LogGameMessage(gllWarning, 'net', WideFormat('Peer %d rejected: %s', [Peer.Id, Text]));
  Payload := TBufEC.Create;
  try
    Payload.AddWord(Reason);
    Payload.AddWideStringZ(Text);
    Peer.Send(cmReject, Payload);
  finally
    Payload.Free;
  end;
end;

{ host }

function SlotOccupied(Index: Integer): Boolean;
var
  J: Integer;
begin
  if Peers = nil then
    Exit(False);
  for J := 0 to Peers.Count - 1 do
    if TCoopPeer(Peers[J]).Welcomed and (TCoopPeer(Peers[J]).Slot = Index) then
      Exit(True);
  Result := False;
end;

function FirstGuestSlot: Integer;
begin
  Result := Ord(not CoopServerMode);
end;

// The free slot for a guest from the command line: in a room, one of its slots (a loaded save's
// ranger that has left the game excluded); otherwise any (the game must have that human).
function FreeSlot: Integer;
var
  I, Count: Integer;
begin
  Count := MaxHumanPlayers;
  if MenuRoom then
    Count := RoomPlayers;
  for I := FirstGuestSlot to Count - 1 do
    if not SlotOccupied(I) and not (ContinueRoom and RoomEnded[I]) then
      Exit(I);
  Result := -1;
end;

function SlotAdmin(Index: Integer): Boolean;
var
  J: Integer;
begin
  if Peers <> nil then
    for J := 0 to Peers.Count - 1 do
      if TCoopPeer(Peers[J]).Welcomed and (TCoopPeer(Peers[J]).Slot = Index) and TCoopPeer(Peers[J]).Admin then
        Exit(True);
  Result := False;
end;

function CoopRoomSettingCaption(const Key: UnicodeString): UnicodeString;
var
  Index: Integer;
begin
  Index := CoopRuleIndex(Key);
  if Key = CoopRoomSettingTimer then
    Result := LocalizedText('Coop.TurnTime')
  else if Key = CoopRoomSettingPlayers then
    Result := LocalizedText('Coop.Players')
  else if Index = CoopRuleCapsuleDays then
    Result := LocalizedText('Coop.RuleCapsuleDays')
  else if Index = CoopRuleCapsuleFee then
    Result := LocalizedText('Coop.RuleCapsuleFee')
  else if Index = CoopRuleCapsuleCall then
    Result := LocalizedText('Coop.RuleCapsuleCall')
  else if Index = CoopRuleCustom then
    Result := LocalizedText('FormGameSet2.Extended.Button')
  else if (Index >= CoopRuleFirstOption) and (Index <= CoopRuleLastOption) then
    Result := LocalizedText('FormGameSet2.Extended.ParameterNames.' + CoopRule(Index).Caption)
  else if (Index >= CoopRuleLevels) and (Index < CoopRuleLevels + 8) then
    Result := LocalizedText('FormGameSet2.Common.Level')
  else
    Result := Key;
end;

function CoopRoomSettingValueText(const Key: UnicodeString; Value: Integer): UnicodeString;
var
  Index: Integer;
begin
  Index := CoopRuleIndex(Key);
  if Key = CoopRoomSettingTimer then
  begin
    if Value <= 0 then
      Result := LocalizedText('Coop.TurnTimeOff')
    else if Value mod 60 = 0 then
      Result := IntToStr(Value div 60) + ' ' + LocalizedText('Coop.Minutes')
    else if Value < 60 then
      Result := IntToStr(Value) + ' ' + LocalizedText('Coop.Seconds')
    else
      Result := IntToStr(Value div 60) + ' ' + LocalizedText('Coop.Minutes') + ' ' + IntToStr(Value mod 60) + ' '
          + LocalizedText('Coop.Seconds');
  end
  else if Index = CoopRuleCapsuleFee then
    Result := IntToStr(Value) + '%'
  else if Index = CoopRuleCapsuleCall then
    Result := 'x' + IntToStr(Value)
  else if Index = CoopRuleCustom then
  begin
    if Value <> 0 then
      Result := LocalizedText('FormGameSet2.Extended.On')
    else
      Result := LocalizedText('FormGameSet2.Extended.Off');
  end
  else
    Result := IntToStr(Value);
end;

function RoomSettingText(const Key: UnicodeString; Value: Integer): UnicodeString;
begin
  Result := CoopRoomSettingCaption(Key) + ': ' + CoopRoomSettingValueText(Key, Value);
end;

// RoomState (p9-room): u32 revision, u8 places, u8 bit 0 a loaded save's room (p7-save), bit 1 one
// that has not begun (p9-continue), u8 the first guest place (1 where the host plays place 0, 0 on
// a server), u8 the place of the guest it is sent to ($FF none), u16 settings, each str key and
// i32 value; then per place its ranger's choice (an empty name: free; a save's room names its
// rangers, with their race and portrait) and u8 flags (RoomFlag*); then str the save's name ('' none)
// and i32 its day.
const
  RoomFlagTaken = 1;
  RoomFlagReady = 2;
  RoomFlagAdmin = 4;
  RoomFlagEnded = 8;
  RoomFlagHost = 16;

procedure WriteRoomState(Buffer: TBufEC; Own: Integer);
var
  I, Flags: Integer;
begin
  Buffer.AddDWord(RoomRevision);
  Buffer.AddByte(RoomPlayers);
  Buffer.AddByte(Ord(ContinueRoom) or (Ord(SaveRoomOpen) shl 1));
  Buffer.AddByte(FirstGuestSlot);
  if Own < 0 then
    Buffer.AddByte($FF)
  else
    Buffer.AddByte(Own);
  Buffer.AddWord(2 + CoopRuleCount);
  Buffer.AddWideStringZ(CoopRoomSettingTimer);
  Buffer.AddInt32(CoopTurnTimerSeconds);
  Buffer.AddWideStringZ(CoopRoomSettingPlayers);
  Buffer.AddInt32(RoomPlayers);
  for I := 0 to CoopRuleCount - 1 do
  begin
    Buffer.AddWideStringZ(CoopRule(I).Key);
    Buffer.AddInt32(RoomRules[I]);
  end;
  for I := 0 to RoomPlayers - 1 do
  begin
    WriteRangerChoice(Buffer, RoomChoices[I]);
    Flags := 0;
    if I < FirstGuestSlot then
      Flags := RoomFlagHost or RoomFlagTaken or RoomFlagAdmin
    else
    begin
      if SlotOccupied(I) then Flags := Flags or RoomFlagTaken;
      if RoomReady[I] then Flags := Flags or RoomFlagReady;
      if SlotAdmin(I) then Flags := Flags or RoomFlagAdmin;
    end;
    if ContinueRoom and RoomEnded[I] then Flags := Flags or RoomFlagEnded;
    Buffer.AddByte(Flags);
  end;
  // p9-continue: a save's room says which save and which day.
  if ContinueRoom then
    Buffer.AddWideStringZ(SaveTitle)
  else
    Buffer.AddWideStringZ('');
  Buffer.AddInt32(SaveDay);
end;

// A settings change is written into the chat of every copy (in its own language); no ready mark
// goes with it. The difficulty is one line (its percent), the advanced adjustment's options one
// line of their names, every other setting a line of its own.
procedure WriteRoomSettingsChat(OldTimer, OldPlayers: Integer; const OldRules: TCoopRuleValues);
var
  I, Count: Integer;
  Prefix, Names: UnicodeString;
begin
  Prefix := LocalizedText('Coop.RoomSettings') + ': ';
  if OldTimer <> ViewTimer then
    AddChatLine(Prefix + RoomSettingText(CoopRoomSettingTimer, ViewTimer));
  if OldPlayers <> ViewPlaces then
    AddChatLine(Prefix + RoomSettingText(CoopRoomSettingPlayers, ViewPlaces));
  for I := CoopRuleLevels to CoopRuleLevels + 7 do
    if OldRules[I] <> ViewRules[I] then
    begin
      AddChatLine(Prefix + LocalizedText('FormGameSet2.Common.Level') + ': '
          + IntToStr(CoopRulesDifficultyPercent(ViewRules)) + '%');
      Break;
    end;
  if OldRules[CoopRuleCustom] <> ViewRules[CoopRuleCustom] then
    AddChatLine(Prefix + RoomSettingText(CoopRule(CoopRuleCustom).Key, ViewRules[CoopRuleCustom]));
  Names := '';
  Count := 0;
  for I := CoopRuleFirstOption to CoopRuleLastOption do
    if OldRules[I] <> ViewRules[I] then
    begin
      Inc(Count);
      if Count <= 3 then
      begin
        if Names <> '' then
          Names := Names + ', ';
        Names := Names + CoopRoomSettingCaption(CoopRule(I).Key);
      end;
    end;
  if Count > 3 then
    Names := Names + ' (+' + IntToStr(Count - 3) + ')';
  if Count > 0 then
    AddChatLine(Prefix + LocalizedText('FormGameSet2.Extended.Button') + ': ' + Names);
  for I := CoopRuleCapsuleDays to CoopRuleCapsuleCall do
    if OldRules[I] <> ViewRules[I] then
      AddChatLine(Prefix + LocalizedText('Coop.Capsule') + '. ' + RoomSettingText(CoopRule(I).Key, ViewRules[I]));
end;

procedure ReadRoomState(Buffer: TBufEC);
var
  I, Count, First, Own, Settings, Value, OldTimer, OldPlayers, Index: Integer;
  Key, Name: UnicodeString;
  Flags: Byte;
  Place: TCoopRoomPlace;
  OldRules: TCoopRuleValues;
begin
  ViewRevision := Buffer.GetUInt32;
  Count := Buffer.GetByte;
  if not (Count in [1..MaxHumanPlayers]) then
    raise Exception.Create('invalid lobby size');
  Flags := Buffer.GetByte;
  ViewSave := Flags and 1 <> 0;
  ViewSaveOpen := Flags and 2 <> 0;
  First := Buffer.GetByte;
  if First > 1 then
    raise Exception.Create('invalid lobby first slot');
  Own := Buffer.GetByte;
  if Own >= Count then
    Own := -1;
  OldTimer := ViewTimer;
  OldPlayers := ViewPlaces;
  OldRules := ViewRules;
  ViewPlaces := Count;
  ViewFirst := First;
  ViewOwn := Own;
  Settings := Buffer.GetWord;
  for I := 1 to Settings do
  begin
    Key := Buffer.ReadWideString;
    Value := Buffer.GetInt32;
    Index := CoopRuleIndex(Key);
    if Key = CoopRoomSettingTimer then
      ViewTimer := Value
    else if (Index >= 0) and ValidCoopRuleValue(Index, Value) then
      ViewRules[Index] := Value;
  end;
  for I := 0 to High(ViewPlace) do
    ViewPlace[I] := Default(TCoopRoomPlace);
  for I := 0 to Count - 1 do
  begin
    Place.Choice := ReadRangerChoice(Buffer);
    Flags := Buffer.GetByte;
    Place.Taken := Flags and RoomFlagTaken <> 0;
    Place.Ready := Flags and RoomFlagReady <> 0;
    Place.Admin := Flags and RoomFlagAdmin <> 0;
    Place.Ended := Flags and RoomFlagEnded <> 0;
    Place.Host := Flags and RoomFlagHost <> 0;
    ViewPlace[I] := Place;
  end;
  ViewSaveTitle := Buffer.ReadWideString;
  ViewSaveDay := Buffer.GetInt32;
  if ViewKnown then
    WriteRoomSettingsChat(OldTimer, OldPlayers, OldRules);
  ViewKnown := True;
  // A guest: its place may have moved (its own change), its choice is the room's.
  if (CoopRole = crClient) and (Own >= 0) and (Slot >= 0) then
  begin
    if Own <> Slot then
    begin
      LogGameMessage(gllInfo, 'net', Format('The room moved this guest from place %d to %d', [Slot, Own]));
      Slot := Own;
      LastSlot := Own;
    end;
    RequestedSlot := Own;
    RequestedAny := False;
    if not ViewSave then
      RoomChoices[Own] := ViewPlace[Own].Choice;
  end;
  // A guest's lobby starts a new campaign once every place has its ranger and each guest but the
  // administrator is ready.
  RosterFull := (First = 0) and not ViewSave;
  RoomRoster := '';
  for I := 0 to Count - 1 do
  begin
    Place := ViewPlace[I];
    Name := Place.Choice.Name;
    if Place.Host and not ViewSave then
      Name := LocalizedText('Coop.Host')
    else if Place.Host then
      Name := Name + ' (' + LocalizedText('Coop.Host') + ')'
    else if Name = '' then
    begin
      RosterFull := False;
      Name := LocalizedText('Coop.EmptySlot');
    end
    else if ViewSave and not Place.Taken then
      Name := Name + ' (' + LocalizedText('Coop.Free') + ')'
    else if not ViewSave and Place.Ready and not Place.Admin then
      Name := Name + ' (' + LocalizedText('Coop.Ready') + ')';
    if not Place.Host and not Place.Ready and not Place.Admin then
      RosterFull := False;
    if RoomRoster <> '' then RoomRoster := RoomRoster + #13#10;
    RoomRoster := RoomRoster + IntToStr(I + 1) + '. ' + Name;
  end;
  // p9-continue: a save's room that has not begun starts once each guest in it but the
  // administrator is ready; rangers nobody took may stay free.
  if ViewSaveOpen then
  begin
    RosterFull := (First = 0) and (Own >= 0);
    for I := 0 to Count - 1 do
      if ViewPlace[I].Taken and not ViewPlace[I].Ready and not ViewPlace[I].Admin then
        RosterFull := False;
  end;
end;

// Host: every guest gets the room; the host's own view is the same.
procedure PublishRoster;
var
  Buffer: TBufEC;
  I, Own: Integer;
  Peer: TCoopPeer;
begin
  Inc(RoomRevision);
  Buffer := TBufEC.Create;
  try
    for I := 0 to Peers.Count - 1 do
    begin
      Peer := TCoopPeer(Peers[I]);
      if not Peer.Welcomed then
        Continue;
      Buffer.Clear;
      WriteRoomState(Buffer, Peer.Slot);
      Peer.Send(cmRoomState, Buffer);
    end;
    Buffer.Clear;
    Own := -1;
    if not CoopServerMode then
      Own := 0;
    WriteRoomState(Buffer, Own);
    Buffer.SetPosition(0);
    ReadRoomState(Buffer);
  finally
    Buffer.Free;
  end;
end;

// The name is another place's (case ignored).
function RoomNameTaken(const Name: UnicodeString; Except_: Integer): Boolean;
var
  I: Integer;
begin
  for I := 0 to RoomPlayers - 1 do
    if (I <> Except_) and (RoomChoices[I].Name <> '') and WideSameText(RoomChoices[I].Name, Name) then
      Exit(True);
  Result := False;
end;

// A new campaign's room that no game was made of yet: its choices, places and settings may change.
function RoomOpenForChanges: Boolean;
begin
  Result := MenuRoom and not ContinueRoom and not RoomLocked and (CoopRole = crHost) and not ServerStartAsked;
end;

procedure SendRoomRefused(Peer: TCoopPeer; Kind, Reason: Integer);
var
  Buffer: TBufEC;
begin
  Inc(RoomRefusals);
  LogGameMessage(gllInfo, 'net', Format('Room change %d of peer %d (slot %d) refused: %d', [Kind, Peer.Id, Peer.Slot, Reason]));
  Buffer := TBufEC.Create;
  try
    Buffer.AddByte(Kind);
    Buffer.AddByte(Reason);
    Peer.Send(cmRoomRefused, Buffer);
  finally
    Buffer.Free;
  end;
  // Its own view goes back to the room as it is.
  PublishRoster;
end;

// A settings change of the room's administrator: 0 done, else a RoomRefused reason.
function ApplyRoomSetting(const Key: UnicodeString; Value: Integer): Integer;
var
  I, Index: Integer;
begin
  if not MenuRoom or (CoopRole <> crHost) then
    Exit(rrNotNow);
  Index := CoopRuleIndex(Key);
  if Index >= 0 then
  begin
    // The galaxy and the capsule are a new campaign's (a save keeps its own).
    if not RoomOpenForChanges then
      Exit(rrNotNow);
    if not ValidCoopRuleValue(Index, Value) then
      Exit(rrInvalid);
    RoomRules[Index] := Value;
    case Index of
      CoopRuleCapsuleDays: CoopNewCapsuleDays := Value;
      CoopRuleCapsuleFee: CoopNewCapsuleFeePercent := Value;
      CoopRuleCapsuleCall: CoopNewCapsuleCallFactor := Value;
    end;
  end
  else if Key = CoopRoomSettingTimer then
  begin
    if (Value < 0) or (Value > 3600) then
      Exit(rrInvalid);
    CoopTurnTimerSeconds := Value;
  end
  else if Key = CoopRoomSettingPlayers then
  begin
    if not RoomOpenForChanges then
      Exit(rrNotNow);
    if (Value < 2) or (Value > MaxHumanPlayers) then
      Exit(rrInvalid);
    // A place that goes must be free.
    for I := Value to RoomPlayers - 1 do
      if (RoomChoices[I].Name <> '') or SlotOccupied(I) then
        Exit(rrPlaceTaken);
    for I := Value to MaxHumanPlayers - 1 do
      ClearRoomPlace(I);
    RoomPlayers := Value;
    if CoopServerMode then
      CoopNewGamePlayers := Value;
  end
  else
    Exit(rrInvalid);
  LogGameMessage(gllInfo, 'net', WideFormat('Room setting %s = %d', [Key, Value]));
  Result := 0;
end;

// The administrator's settings, in order, as one change: published once; the first refused stops
// it (those before it stay).
function ApplyRoomSettings(const Keys: array of UnicodeString; const Values: array of Integer): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to High(Keys) do
  begin
    Result := ApplyRoomSetting(Keys[I], Values[I]);
    if Result <> 0 then
      Exit;
  end;
end;

// RoomChange client -> host: u8 kind; rcChoice: the choice (WriteRangerChoice); rcReady: u8 1 ready;
// rcPlace: u8 the place; rcSetting: u16 count, each str key and i32 value (the administrator's).
procedure HostRoomChange(Peer: TCoopPeer; Payload: TBufEC);
var
  Kind, Index, Value, Reason, I: Integer;
  Choice: TCoopRangerChoice;
  Keys: array of UnicodeString;
  Values: array of Integer;
begin
  if not Peer.Welcomed or (Peer.Slot < 0) or (Peer.Slot >= MaxHumanPlayers) then
    Exit;
  Kind := Payload.GetByte;
  Inc(RoomChanges);
  case Kind of
    rcChoice:
      begin
        Choice := ReadRangerChoice(Payload);
        if not RoomOpenForChanges then
          SendRoomRefused(Peer, Kind, rrNotNow)
        else if not ValidCoopRangerChoice(Choice) then
          SendRoomRefused(Peer, Kind, rrInvalid)
        else if RoomNameTaken(Choice.Name, Peer.Slot) then
          SendRoomRefused(Peer, Kind, rrNameTaken)
        else
        begin
          RoomChoices[Peer.Slot] := Choice;
          Peer.PlayerName := Choice.Name;
          LogGameMessage(gllInfo, 'net', WideFormat('Room: place %d is %s, race %d, preset %d, portrait %d, skills %d %d, items %d %d',
              [Peer.Slot, Choice.Name, Ord(Choice.Race), Choice.Preset, Choice.Portrait, Ord(Choice.Skills[0]),
              Ord(Choice.Skills[1]), Choice.Items[0], Choice.Items[1]]));
          PublishRoster;
        end;
      end;
    rcReady:
      begin
        Value := Payload.GetByte;
        if not MenuRoom then
          SendRoomRefused(Peer, Kind, rrNotNow)
        else
        begin
          RoomReady[Peer.Slot] := Value <> 0;
          LogGameMessage(gllInfo, 'net', Format('Room: place %d ready %d', [Peer.Slot, Ord(Value <> 0)]));
          PublishRoster;
        end;
      end;
    rcPlace:
      begin
        Index := Payload.GetByte;
        // p9-continue: a save's room that has not begun: another of its rangers, if nobody has it
        // (the save's rangers stay where they are, the guest moves with its ready mark).
        if SaveRoomOpen and (CoopRole = crHost) then
        begin
          if (Index < FirstGuestSlot) or (Index >= RoomPlayers) or RoomEnded[Index] then
            SendRoomRefused(Peer, Kind, rrInvalid)
          else if Index = Peer.Slot then
            PublishRoster
          else if SlotOccupied(Index) then
            SendRoomRefused(Peer, Kind, rrPlaceTaken)
          else
          begin
            LogGameMessage(gllInfo, 'net', WideFormat('Room: peer %d takes ranger %s (place %d) instead of place %d',
                [Peer.Id, RoomChoices[Index].Name, Index, Peer.Slot]));
            RoomReady[Index] := RoomReady[Peer.Slot];
            RoomReady[Peer.Slot] := False;
            SlotWasJoined[Index] := True;
            SlotResultSequence[Index] := 0;
            Peer.Slot := Index;
            Peer.PlayerName := RoomChoices[Index].Name;
            PublishRoster;
          end;
        end
        else if not RoomOpenForChanges then
          SendRoomRefused(Peer, Kind, rrNotNow)
        else if (Index < FirstGuestSlot) or (Index >= RoomPlayers) then
          SendRoomRefused(Peer, Kind, rrInvalid)
        else if Index = Peer.Slot then
          PublishRoster
        else if (RoomChoices[Index].Name <> '') or SlotOccupied(Index) then
          SendRoomRefused(Peer, Kind, rrPlaceTaken)
        else
        begin
          LogGameMessage(gllInfo, 'net', Format('Room: peer %d moves from place %d to %d', [Peer.Id, Peer.Slot, Index]));
          RoomChoices[Index] := RoomChoices[Peer.Slot];
          RoomReady[Index] := RoomReady[Peer.Slot];
          ClearRoomPlace(Peer.Slot);
          SlotWasJoined[Index] := True;
          SlotResultSequence[Index] := 0;
          Peer.Slot := Index;
          PublishRoster;
        end;
      end;
    rcSetting:
      begin
        Value := Payload.GetWord;
        if Value > 2 * CoopRuleCount then
          raise Exception.Create('invalid room settings');
        SetLength(Keys, Value);
        SetLength(Values, Value);
        for I := 0 to Value - 1 do
        begin
          Keys[I] := Payload.ReadWideString;
          Values[I] := Payload.GetInt32;
        end;
        if not (CoopServerMode and Peer.Admin) then
          SendRoomRefused(Peer, Kind, rrNotAdmin)
        else
        begin
          Reason := ApplyRoomSettings(Keys, Values);
          if Reason <> 0 then
            SendRoomRefused(Peer, Kind, Reason)
          else
            PublishRoster;
        end;
      end;
  else
    SendRoomRefused(Peer, Kind, rrInvalid);
  end;
end;

procedure SendRoomChange(Kind: Integer; Buffer: TBufEC);
var
  Payload: TBufEC;
begin
  if (CoopRole <> crClient) or (Server = nil) or (Slot < 0) or not MenuRoom then
    Exit;
  Payload := TBufEC.Create;
  try
    Payload.AddByte(Kind);
    if Buffer <> nil then
      Payload.AddBytes(Buffer.Data, Buffer.DataSize);
    Server.Send(cmRoomChange, Payload);
  finally
    Payload.Free;
  end;
end;

procedure CoopRoomSetChoice(const Choice: TCoopRangerChoice);
var
  Buffer: TBufEC;
begin
  Buffer := TBufEC.Create;
  try
    WriteRangerChoice(Buffer, Choice);
    SendRoomChange(rcChoice, Buffer);
  finally
    Buffer.Free;
  end;
end;

procedure CoopRoomSetReady(Ready: Boolean);
var
  Buffer: TBufEC;
begin
  Buffer := TBufEC.Create;
  try
    Buffer.AddByte(Ord(Ready));
    SendRoomChange(rcReady, Buffer);
  finally
    Buffer.Free;
  end;
end;

procedure CoopRoomTakePlace(Index: Integer);
var
  Buffer: TBufEC;
begin
  Buffer := TBufEC.Create;
  try
    Buffer.AddByte(Index);
    SendRoomChange(rcPlace, Buffer);
  finally
    Buffer.Free;
  end;
end;

procedure CoopRoomChangeSettings(const Keys: array of UnicodeString; const Values: array of Integer);
var
  Buffer: TBufEC;
  I: Integer;
begin
  if Length(Keys) = 0 then
    Exit;
  // The host is its room's administrator: its change applies at once.
  if (CoopRole = crHost) and MenuRoom then
  begin
    I := ApplyRoomSettings(Keys, Values);
    if I <> 0 then
    begin
      Inc(RoomRefusals);
      RoomRefusalReason := I;
    end;
    PublishRoster;
    Exit;
  end;
  Buffer := TBufEC.Create;
  try
    Buffer.AddWord(Length(Keys));
    for I := 0 to High(Keys) do
    begin
      Buffer.AddWideStringZ(Keys[I]);
      Buffer.AddInt32(Values[I]);
    end;
    SendRoomChange(rcSetting, Buffer);
  finally
    Buffer.Free;
  end;
end;

procedure CoopRoomChangeSetting(const Key: UnicodeString; Value: Integer);
begin
  CoopRoomChangeSettings([Key], [Value]);
end;

function CoopRoomRevision: Cardinal;
begin
  Result := ViewRevision;
end;

function CoopRoomPlaces: Integer;
begin
  Result := ViewPlaces;
end;

function CoopRoomFirstGuestPlace: Integer;
begin
  Result := ViewFirst;
end;

function CoopRoomIsSave: Boolean;
begin
  Result := ViewSave;
end;

function CoopRoomSaveOpen: Boolean;
begin
  Result := ViewSave and ViewSaveOpen;
end;

function CoopRoomSaveTitle: UnicodeString;
begin
  Result := ViewSaveTitle;
end;

function CoopRoomSaveDay: Integer;
begin
  Result := ViewSaveDay;
end;

function CoopRoomPlace(Index: Integer): TCoopRoomPlace;
begin
  if (Index >= 0) and (Index < ViewPlaces) then
    Result := ViewPlace[Index]
  else
    Result := Default(TCoopRoomPlace);
end;

function CoopRoomSetting(const Key: UnicodeString): Integer;
var
  Index: Integer;
begin
  Index := CoopRuleIndex(Key);
  if Key = CoopRoomSettingTimer then
    Result := ViewTimer
  else if Key = CoopRoomSettingPlayers then
    Result := ViewPlaces
  else if Index >= 0 then
    Result := ViewRules[Index]
  else
    Result := 0;
end;

function CoopRoomOwnPlace: Integer;
begin
  if not ViewKnown then
    Exit(-1);
  if CoopRole = crHost then
  begin
    if CoopServerMode then
      Exit(-1);
    Exit(0);
  end;
  Result := ViewOwn;
end;

function CoopRoomOwnAdmin: Boolean;
begin
  Result := (CoopRole = crHost) or ((CoopRoomOwnPlace >= 0) and ViewPlace[CoopRoomOwnPlace].Admin);
end;

// Host: a guest back after a lost connection whose old connection the host still holds (the
// guest noticed the loss first): the old one goes, the slot is the guest's again (p7-reconnect).
procedure ReleaseSlotForReconnect(Peer: TCoopPeer; Index: Integer);
var
  J: Integer;
  Old: TCoopPeer;
begin
  for J := 0 to Peers.Count - 1 do
  begin
    Old := TCoopPeer(Peers[J]);
    if (Old <> Peer) and Old.Welcomed and (Old.Slot = Index) then
    begin
      LogGameMessage(gllInfo, 'net', Format('Peer %d (%s) comes back as slot %d: peer %d (%s) is closed',
          [Peer.Id, Peer.Address, Index, Old.Id, Old.Address]));
      Old.Welcomed := False;
      Old.Close;
    end;
  end;
end;

procedure SendClock(Peer: TCoopPeer); forward;

procedure HostHello(Peer: TCoopPeer; Payload: TBufEC);
var
  Protocol: Word;
  Version: UnicodeString;
  SaveVersion: Cardinal;
  Bits: Byte;
  Wanted, I, Previous: Integer;
  FromLobby, Ready: Boolean;
  Name, Key, PlayerId: UnicodeString;
  SeatedBy: string;
  Choice: TCoopRangerChoice;
  Reply: TBufEC;
begin
  if Peer.Welcomed then Exit;
  SeatedBy := '';
  Protocol := Payload.GetWord;
  if Protocol <> CoopProtocolVersion then
  begin
    SendReject(Peer, RejectVersion, WideFormat('protocol %d, the host speaks %d', [Protocol, CoopProtocolVersion]));
    Exit;
  end;
  Version := Payload.ReadWideString;
  SaveVersion := Payload.GetUInt32;
  Bits := Payload.GetByte * 8;
  if (Version <> GameVersionText) or (SaveVersion <> CurrentSaveVersion) then
  begin
    SendReject(Peer, RejectVersion, WideFormat('game %s with saves %d, the host has %s with saves %d',
        [Version, SaveVersion, UnicodeString(GameVersionText), CurrentSaveVersion]));
    Exit;
  end;
  FromLobby := Payload.GetByte <> 0;
  // A server's room takes guests of the command line too: they get a free slot.
  if (MenuRoom <> FromLobby) and not (CoopServerMode and not FromLobby) then
  begin
    SendReject(Peer, RejectRoomMode, 'use the same lobby mode as the host');
    Exit;
  end;
  if FromLobby then
  begin
    Wanted := Payload.GetByte;
    Choice := ReadRangerChoice(Payload);
    Name := Choice.Name;
    Ready := Payload.GetByte <> 0;
    Previous := Payload.GetByte - 1;
    Key := Payload.ReadWideString;
    PlayerId := '';
    if not Payload.IsAtEnd then
      PlayerId := Payload.ReadWideString;
    // A loaded save's room, or a campaign that has begun (p8-launch: a guest whose game crashed
    // comes back with its name): the guest takes the ranger of its name, if there is one;
    // p9-continue: before that the ranger this player played last (its player id in the save).
    if ContinueRoom or RoomLocked then
    begin
      for I := FirstGuestSlot to RoomPlayers - 1 do
        if WideSameText(RoomChoices[I].Name, Name) then
        begin
          Wanted := I;
          SeatedBy := ' (its ranger''s name)';
        end;
      if (PlayerId <> '') and (Galaxy <> nil) then
        for I := FirstGuestSlot to Min(RoomPlayers, Galaxy.HumanPlayers.Count) - 1 do
          if (TPlayer(Galaxy.HumanPlayers[I]).CoopPlayerId = PlayerId) and not SlotOccupied(I) then
          begin
            Wanted := I;
            SeatedBy := ' (its player id)';
          end;
    end;
    if (Previous >= 0) and (Previous = Wanted) and SlotOccupied(Wanted) then
      ReleaseSlotForReconnect(Peer, Wanted);
    // p11-lobby: a player of a new room that asks for no place gets the first free one.
    if (Wanted = CoopAnyPlace) and not ContinueRoom then
    begin
      if RoomLocked then
      begin
        SendReject(Peer, RejectStarted, 'campaign already started');
        Exit;
      end;
      Wanted := FreeSlot;
      if Wanted < 0 then
      begin
        SendReject(Peer, RejectFull, 'no free ranger');
        Exit;
      end;
    end;
    // p9-continue: a new player of a save takes a ranger nobody has, the one it asked for if free.
    if ContinueRoom and ((Wanted < FirstGuestSlot) or (Wanted >= RoomPlayers) or SlotOccupied(Wanted) or RoomEnded[Wanted]) then
    begin
      Wanted := FreeSlot;
      SeatedBy := ' (a free ranger)';
    end;
    if (Wanted < FirstGuestSlot) or (Wanted >= RoomPlayers) or SlotOccupied(Wanted) or (ContinueRoom and RoomEnded[Wanted]) then
    begin
      SendReject(Peer, RejectSlot, 'ranger slot unavailable');
      Exit;
    end;
    if not ValidCoopRangerChoice(Choice) then
    begin
      SendReject(Peer, RejectSelection, 'invalid ranger selection');
      Exit;
    end;
    if not ContinueRoom and not RoomLocked and RoomNameTaken(Name, Wanted) then
    begin
      SendReject(Peer, RejectNameTaken, 'another ranger of the room has this name');
      Exit;
    end;
    if RoomLocked and not ContinueRoom and not WideSameText(RoomChoices[Wanted].Name, Name) then
    begin
      SendReject(Peer, RejectStarted, 'campaign already started');
      Exit;
    end;
    Peer.Slot := Wanted;
    Peer.PlayerName := Name;
    // A campaign that has begun keeps the choice its ranger was made of; a save's guest plays its
    // ranger by that ranger's name.
    if not ContinueRoom and not RoomLocked then
      RoomChoices[Wanted] := Choice
    else if ContinueRoom then
      Peer.PlayerName := RoomChoices[Wanted].Name;
    RoomReady[Wanted] := Ready;
  end
  else
  begin
    // The command line's join: back after a lost connection, the same slot.
    Previous := Payload.GetByte - 1;
    if (Previous >= FirstGuestSlot) and (Previous < MaxHumanPlayers) then
    begin
      ReleaseSlotForReconnect(Peer, Previous);
      Peer.Slot := Previous;
    end
    else
      Peer.Slot := FreeSlot;
    Key := Payload.ReadWideString;
    PlayerId := '';
    if not Payload.IsAtEnd then
      PlayerId := Payload.ReadWideString;
  end;
  Peer.PlayerId := PlayerId;
  if Peer.Slot < 0 then
  begin
    SendReject(Peer, RejectFull, 'no free ranger');
    Exit;
  end;
  // p8-admin: a server's guest with its key, or with no key on this computer, is its administrator.
  if CoopServerMode then
    if CoopAdminKey <> '' then
      Peer.Admin := Key = CoopAdminKey
    else
      Peer.Admin := LoopbackAddress(Peer.Address);
  Peer.Welcomed := True;
  // p9-continue: a save's room that has not begun gives its galaxy when it starts.
  Peer.NeedsSnapshot := not SaveRoomOpen;
  if (Peer.Slot < MaxHumanPlayers) then
  begin
    // A fresh process counts its commands from 1 again: no result of it was taken yet.
    if Previous < 0 then
      SlotResultSequence[Peer.Slot] := 0;
    if SlotWasJoined[Peer.Slot] then
    begin
      Inc(Reconnects);
      if Galaxy <> nil then
        AddChatLine(LocalizedText('Coop.GuestBack') + ': ' + ChatSpeaker(Peer.Slot, ''));
    end;
    SlotWasJoined[Peer.Slot] := True;
  end;
  LogGameMessage(gllInfo, 'net', Format('Peer %d (%s, %d-bit) joined as slot %d%s (before: %d)%s',
      [Peer.Id, Peer.Address, Bits, Peer.Slot, SeatedBy, Previous, AdminMark(Peer.Admin, ', the server''s administrator')]));
  PublishTurnStatus(True);
  Reply := TBufEC.Create;
  try
    Reply.AddWord(CoopProtocolVersion);
    Reply.AddByte(Peer.Slot);
    Reply.AddByte(SizeOf(Pointer));
    Peer.Send(cmWelcome, Reply);
    SendClock(Peer);
    if MenuRoom then PublishRoster;
  finally
    Reply.Free;
  end;
end;

function PeerHuman(Peer: TCoopPeer): TPlayer; forward;

const
  // A guest that needs the day again asks for it this long after its last command was answered.
  DayRequestMs = 1000;
  // The snapshot's flags of a human's place (p10-screens).
  PlaceFlagCaptured = 1;   // the planet is the Dominators' now
  PlaceFlagRequest = 2;    // a script asks this human for a quest, a battle, a video, a take-off
  PlaceFlagGameOver = 4;
  PlaceFlagPassing = 8;    // it flies through hyperspace with nothing to see; the next day comes at once
  // The screens of a planet or a station whose place in the shop, hangar and so on is only a view: a new
  // day may load between two of them.
  DockedScreens = [screenPlanet, screenPlanetNO, screenRuinsTalk, screenHangar, screenGoodsShop,
      screenEquipmentShop, screenInfo, screenGovernment];

// The planet the human is on is in the Dominators' hands (it goes up to orbit, p5-conflicts).
function PlaceCaptured(Human: TPlayer): Boolean;
begin
  Result := (Human.CurrentPlanet <> nil) and (Human.CurrentStar <> nil)
      and ((Human.CurrentStar.ControlFaction = sfDominators) or (Human.CurrentPlanet.OwnerId = oiDominator));
end;

// p10-screens: the days go on without a guest whose ranger is landed or docked.
function DockedApart(Human: TPlayer): Boolean;
begin
  Result := CoopStandingOrders and (CoopPlaceKey(Human) <> 0);
end;

procedure HostAck(Peer: TCoopPeer; Payload: TBufEC);
var
  Sequence, Fingerprint, Ms: Cardinal;
  Turn, I, J, Count: Integer;
  Diff: TStateDiff;
begin
  Sequence := Payload.GetUInt32;
  Turn := Payload.GetInt32;
  Fingerprint := Payload.GetUInt32;
  Ms := Payload.GetUInt32;
  Count := Payload.GetWord;
  // p7-hash: the objects that differ, as the client found them; named here as the host's galaxy
  // has them now.
  for J := 1 to Count do
  begin
    Diff.Kind := Payload.GetByte;
    Diff.Id := Payload.GetUInt32;
    Diff.HostCrc := Payload.GetUInt32;
    Diff.HostSize := Payload.GetUInt32;
    Diff.ClientCrc := Payload.GetUInt32;
    Diff.ClientSize := Payload.GetUInt32;
    Inc(HostDiffs);
    LogGameMessage(gllWarning, 'net', WideFormat('Peer %d, snapshot %d of day %d differs in %s',
        [Peer.Id, Sequence, Turn, DescribeStateDiff(Diff)]));
  end;
  // The client has the host's galaxy again: commands of the day its minigame began are over.
  Peer.ResultTurn := -1;
  // The ids of items that client made are its own no more. Not at the sending: a guest landed or docked
  // goes on with its old copy for a while (p10-screens).
  if PeerHuman(Peer) <> nil then
    ForgetClientItemIds(PeerHuman(Peer));
  for I := 0 to High(Sent) do
    if (Sent[I].Sequence = Sequence) and (Sequence <> 0) then
    begin
      if Sent[I].Fingerprint = Fingerprint then
      begin
        if not (CoopTestStandIn and (Peer.Slot = 0)) then
          Inc(AcksMatched);
        LogGameMessage(gllInfo, 'net', Format('Peer %d loaded snapshot %d of day %d in %d ms; fingerprint %.8x matches',
            [Peer.Id, Sequence, Turn, Ms, Fingerprint]));
      end
      else
      begin
        Inc(AcksMismatched);
        LogGameMessage(gllWarning, 'net', Format('Peer %d loaded snapshot %d of day %d with fingerprint %.8x, the host had %.8x',
            [Peer.Id, Sequence, Turn, Fingerprint, Sent[I].Fingerprint]));
      end;
      Exit;
    end;
  LogGameMessage(gllInfo, 'net', Format('Peer %d loaded snapshot %d, no longer remembered', [Peer.Id, Sequence]));
end;

{ the clock (checklist p10-clock) }

const
  ClockPause = 1;
  ClockSetSpeed = 2;
  ClockAlert = 3;     // the auto-pause of the day whose low byte is the value
  // Seconds a day's film takes at each speed: 8, 6, 4.4, 3, 1.6 (the original: 2 to 3.6, faster in
  // a battle).
  ClockFrameMs: array[1..CoopClockSpeeds] of Integer = (40, 30, 22, 15, 8);

// The turn timer's time: it stands still while the clock is paused.
function ClockNow: QWord;
begin
  if ClockPaused then
    Result := ClockPausedAt
  else
    Result := GetTickCount64;
end;

// Both: the clock's new state.
procedure ApplyClock(Speed: Integer; Paused: Boolean; By: Integer);
var
  Held: QWord;
begin
  ClockSpeed := EnsureRange(Speed, 1, CoopClockSpeeds);
  ClockBy := By;
  if not Paused then
    AutoPauseTurn := -1;
  if Paused = ClockPaused then
    Exit;
  if Paused then
  begin
    PausedBy := By;
    ClockPausedAt := GetTickCount64;
  end
  else
  begin
    Held := GetTickCount64 - ClockPausedAt;
    TimerDeadline := TimerDeadline + Held;
    ClientDeadline := ClientDeadline + Held;
    ResumedAt := GetTickCount64;
    ResumedBy := By;
  end;
  ClockPaused := Paused;
end;

// Host: to one guest (just welcomed), or to all (nil).
procedure SendClock(Peer: TCoopPeer);
var
  I: Integer;
  Payload: TBufEC;
begin
  Payload := TBufEC.Create;
  try
    Payload.AddByte(ClockSpeed);
    Payload.AddByte(Ord(ClockPaused));
    Payload.AddByte(Byte(ClockBy));
    Payload.AddInt32(AlertDoneTurn);
    Payload.AddInt32(AutoPauseTurn);
    if AutoPauseTurn < 0 then
      Payload.AddByte(0)
    else
    begin
      Payload.AddByte(Length(Alerts));
      for I := 0 to High(Alerts) do
      begin
        Payload.AddByte(Alerts[I].Kind);
        Payload.AddByte(Alerts[I].Slot);
        Payload.AddWideStringZ(Alerts[I].Name);
      end;
    end;
    if Peer <> nil then
      Peer.Send(cmClock, Payload)
    else
      for I := 0 to Peers.Count - 1 do
        if TCoopPeer(Peers[I]).Welcomed then
          TCoopPeer(Peers[I]).Send(cmClock, Payload);
  finally
    Payload.Free;
  end;
end;

// Host: the ranger of slot By sets the pause or the speed.
procedure HostSetClock(By: Integer; What, Value: Byte);
var
  Speed: Integer;
  Paused: Boolean;
begin
  Speed := ClockSpeed;
  Paused := ClockPaused;
  case What of
    ClockPause: Paused := Value <> 0;
    ClockSetSpeed:
      begin
        if (Value < 1) or (Value > CoopClockSpeeds) then
          raise Exception.CreateFmt('speed %d', [Value]);
        Speed := Value;
      end;
    ClockAlert:
      begin
        // The first guest whose film is over asks; the others, and one that comes late, get the
        // state only.
        if (AlertTurn < 0) or (AlertTurn = AlertDoneTurn) or (Value <> AlertTurn and $FF) then
          Exit;
        AlertDoneTurn := AlertTurn;
        AutoPauseTurn := AlertTurn;
        Inc(AutoPauses);
        ApplyClock(ClockSpeed, True, -1);
        Inc(ClockChanges);
        LogGameMessage(gllInfo, 'net', Format('Clock: auto-pause of day %d', [AlertTurn]));
        SendClock(nil);
        Exit;
      end;
  else
    raise Exception.CreateFmt('clock change %d', [What]);
  end;
  if (Speed = ClockSpeed) and (Paused = ClockPaused) then
    Exit;
  ApplyClock(Speed, Paused, By);
  Inc(ClockChanges);
  LogGameMessage(gllInfo, 'net', Format('Clock: slot %d sets speed %d, paused %d', [By, ClockSpeed, Ord(ClockPaused)]));
  SendClock(nil);
end;

procedure RequestClock(What, Value: Byte);
var
  Payload: TBufEC;
begin
  if not Started then
    Exit;
  if CoopRole = crHost then
    HostSetClock(0, What, Value)
  else if (Server <> nil) and not Server.IsClosed and (Slot >= 0) then
  begin
    Payload := TBufEC.Create;
    try
      Payload.AddByte(What);
      Payload.AddByte(Value);
      Server.Send(cmClock, Payload);
    finally
      Payload.Free;
    end;
  end;
end;

procedure CoopSetPaused(Value: Boolean);
const
  LiftGraceMs = 1000;
begin
  // Two players lift the same auto-pause: the later one's press comes when the clock runs again, and
  // the same button would pause it anew (p10-stops).
  if Value and not ClockPaused and (ResumedBy >= 0) and (ResumedBy <> Max(Slot, 0))
      and (GetTickCount64 - ResumedAt < LiftGraceMs) then
    Exit;
  if Value <> ClockPaused then
    RequestClock(ClockPause, Ord(Value));
end;

procedure CoopSetSpeed(Value: Integer);
begin
  if (Value >= 1) and (Value <= CoopClockSpeeds) and (Value <> ClockSpeed) then
    RequestClock(ClockSetSpeed, Value);
end;

function CoopClockRuns: Boolean;
begin
  Result := Started and (Galaxy <> nil) and CoopStandingOrders and not CoopServerMode;
end;

function CoopClockSpeed: Integer;
begin
  Result := ClockSpeed;
end;

function CoopClockPaused: Boolean;
begin
  Result := Started and ClockPaused;
end;

function CoopFilmHeld: Boolean;
begin
  // A guest with no film that day (its take-off's) makes the auto-pause while the others may still be
  // in the film before: theirs run on until they are at their orders on the day of the pause.
  Result := CoopClockPaused and ((Galaxy = nil) or (AutoPauseTurn < Galaxy.CurrentTurn));
end;

function CoopAlertDue: Boolean;
begin
  Result := (CoopRole = crClient) and (Galaxy <> nil) and (DueAlertTurn = Galaxy.CurrentTurn)
      and (AlertDoneTurn <> DueAlertTurn);
end;

function CoopClockFrameMs: Integer;
begin
  Result := ClockFrameMs[ClockSpeed];
end;

function SlotRangerName(Index: Integer): UnicodeString; forward;
function HumanActivity(Human: TPlayer; out Place: UnicodeString): Byte; forward;

function AlertKey(const Alert: TCoopAlert): UnicodeString;
const
  Keys: array[akAttack..akHull] of UnicodeString = ('Attack', 'Hail', '', '', 'Captured', 'Broken', 'Hull');
begin
  Result := LocalizedText('Coop.Alert' + Keys[Min(Alert.Kind, akHull)]);
end;

// Without the ranger's name.
function AlertReason(const Alert: TCoopAlert): UnicodeString;
begin
  Result := UnicodeStringReplace(AlertKey(Alert), '<Ranger>: ', '', []);
  Result := UnicodeStringReplace(Result, '<Name>', Alert.Name, []);
end;

function AlertText(const Alert: TCoopAlert): UnicodeString;
begin
  Result := AlertKey(Alert);
  Result := UnicodeStringReplace(Result, '<Ranger>', SlotRangerName(Alert.Slot), []);
  Result := UnicodeStringReplace(Result, '<Name>', Alert.Name, []);
end;

function CoopPauseTitle: UnicodeString;
begin
  Result := '';
  if not CoopClockPaused then
    Exit;
  Result := LocalizedText('Coop.ClockPaused');
  if (PausedBy >= 0) and (AutoPauseTurn < 0) then
    Result := Result + ': ' + SlotRangerName(PausedBy);
end;

function CoopPauseReasons: UnicodeString;
var
  I: Integer;
begin
  Result := '';
  if not CoopClockPaused or (AutoPauseTurn < 0) then
    Exit;
  for I := 0 to High(Alerts) do
  begin
    if Result <> '' then
      Result := Result + #13#10;
    Result := Result + AlertText(Alerts[I]);
  end;
end;

function CoopPauseText: UnicodeString;
begin
  Result := CoopPauseTitle;
  if CoopPauseReasons <> '' then
    Result := Result + #13#10 + CoopPauseReasons;
end;

function CoopIsOrderWait(Loop: TObject): Boolean;
begin
  Result := (Loop <> nil) and (WaitParent <> nil) and not GuestWait and (WaitParent.ChildLoop = Loop);
end;

{ turn timer (checklist p4-timer) }

// True when the turn timer runs for this day; Ms is what is left of it (0: the time is up).
function TurnTimeLeft(out Ms: Int64): Boolean;
var
  Turn: Integer;
  Deadline, Now: QWord;
begin
  Ms := 0;
  if CoopRole = crHost then
  begin
    Turn := TimerTurn;
    Deadline := TimerDeadline;
  end
  else
  begin
    Turn := ClientTimerTurn;
    Deadline := ClientDeadline;
  end;
  Result := (Galaxy <> nil) and (Turn >= 0) and (Turn = Galaxy.CurrentTurn);
  Now := ClockNow;
  if Result and (Now < Deadline) then
    Ms := Deadline - Now;
end;

function TurnTimeUp: Boolean;
var
  Ms: Int64;
begin
  Result := TurnTimeLeft(Ms) and (Ms = 0);
end;

// "До конца хода: 1:05", "Время хода истекло", or '' when no timer runs.
function TurnTimerText: UnicodeString;
var
  Ms: Int64;
  Seconds: Integer;
begin
  Result := '';
  if not TurnTimeLeft(Ms) then
    Exit;
  if Ms = 0 then
    Exit(LocalizedText('Coop.TimeUp'));
  Seconds := (Ms + 999) div 1000;
  Result := WideFormat('%s: %d:%.2d', [LocalizedText('Coop.TimeLeft'), Seconds div 60, Seconds mod 60]);
end;

// Host: a human is ready for this day; the timer starts with the first one.
procedure StartTurnTimer;
begin
  // Not in the galaxy's warm-up (generation thread), before the clients got a day.
  if (CoopTurnTimerSeconds <= 0) or (Galaxy = nil) or (PublishedTurn < 0) or (TimerTurn = Galaxy.CurrentTurn) then
    Exit;
  TimerTurn := Galaxy.CurrentTurn;
  TimerDeadline := ClockNow + QWord(CoopTurnTimerSeconds) * 1000;
  LogGameMessage(gllInfo, 'net', Format('Turn timer of day %d: %d s', [TimerTurn, CoopTurnTimerSeconds]));
end;

// Host: the film of the day just computed for Peer's ranger goes ahead of the snapshot that
// shows the day's end (cmFilm). Format: u32 snapshot sequence, i32 film day, u8 flags (1 departure,
// 2 the day stopped the ranger's long flight, 4 the film is packed), f32 x, f32 y (the view at the film's start), then
// the film (TEFilm.SaveToBuffer).
procedure SendDayFilm(Peer: TCoopPeer);
var
  Human: TPlayer;
  Film: TEFilm;
  Departure, Interrupted: Boolean;
  View: TPointF;
  Data, Payload: TBufEC;
  Raw: Integer;
begin
  Human := PeerHuman(Peer);
  if Human = nil then
    Exit;
  Film := FindHumanDayFilm(Human, Departure);
  if Film = nil then
    Exit;
  if Human.InHyperspace and (Human.Order = soJump) then
    Peer.HyperFilmTurn := Galaxy.CurrentTurn;
  if DayViewTurn[Peer.Slot] = Film.Turn then
    View := DayView[Peer.Slot]
  else
    View := Human.Position;
  Data := TBufEC.Create;
  Payload := TBufEC.Create;
  try
    Film.SaveToBuffer(Data);
    Payload.AddDWord(SnapshotSequence);
    Payload.AddInt32(Film.Turn);
    Interrupted := (Human.CurrentStar <> nil) and Human.CurrentStar.InterruptLongTravel;
    Raw := Data.DataSize;
    Payload.AddByte(Ord(Departure) or (Ord(Interrupted) shl 1) or (Ord(Data.CompressZlibPayloadInPlace(False)) shl 2));
    Payload.AddSingle(View.X);
    Payload.AddSingle(View.Y);
    Payload.AddBytes(Data.Data, Data.DataSize);
    Peer.Send(cmFilm, Payload);
    Inc(FilmsSent);
    LogGameMessage(gllInfo, 'net', WideFormat('Film of day %d for %s (%s, departure %d): %d commands, %d bytes, %d packed',
        [Film.Turn, Human.Name, Film.SystemProcessName, Ord(Departure), Film.CommandCount, Raw, Data.DataSize]));
  finally
    Payload.Free;
    Data.Free;
  end;
end;

type
  TObjectBytes = record
    Kind: Byte;
    Id: Cardinal;
    Bytes: RawByteString;
  end;

var
  FieldPrev: array of TObjectBytes;
  FieldPrevTurn: Integer = -1;
  FieldDays: Integer = 0;
  FieldSumZ, FieldSumBytes: Int64;

// p7-delta experiment: a delta by fields rather than by objects. Each planet, ship and the
// humans' block is XORed with its bytes of the day before when its size has not changed (what a
// binary diff of the object would find), or carried whole; the stream of all of them is
// compressed as a snapshot is. Unchanged bytes become zeros, so the compressed size is about
// what a field-level delta of the table's objects would weigh.
procedure MeasureFieldDelta;
var
  Next: array of TObjectBytes;
  Stream, Part: TBufEC;
  I, J, Count, Same, Whole, DiffBytes: Integer;
  Star: TStar;
  Current: RawByteString;
  PrevIndex: Integer;

  function FindPrev(Kind: Byte; Id: Cardinal): Integer;
  var
    P: Integer;
  begin
    // Objects keep their order from day to day: look near the last match first.
    for P := PrevIndex to High(FieldPrev) do
      if (FieldPrev[P].Kind = Kind) and (FieldPrev[P].Id = Id) then
        Exit(P);
    for P := 0 to Min(PrevIndex, Length(FieldPrev)) - 1 do
      if (FieldPrev[P].Kind = Kind) and (FieldPrev[P].Id = Id) then
        Exit(P);
    Result := -1;
  end;

  procedure Take(Kind: Byte; Id: Cardinal);
  var
    P, K: Integer;
    X: RawByteString;
  begin
    SetLength(Current, Part.DataSize);
    if Part.DataSize > 0 then
      Move(Part.Data^, Current[1], Part.DataSize);
    SetLength(Next, Count + 1);
    Next[Count].Kind := Kind;
    Next[Count].Id := Id;
    Next[Count].Bytes := Current;
    Inc(Count);
    P := FindPrev(Kind, Id);
    if P >= 0 then
      PrevIndex := P + 1;
    if (P >= 0) and (Length(FieldPrev[P].Bytes) = Length(Current)) then
    begin
      Inc(Same);
      X := Current;
      UniqueString(X);
      for K := 1 to Length(X) do
      begin
        X[K] := AnsiChar(Byte(X[K]) xor Byte(FieldPrev[P].Bytes[K]));
        if X[K] <> #0 then
          Inc(DiffBytes);
      end;
      if Length(X) > 0 then
        Stream.AddBytes(@X[1], Length(X));
    end
    else
    begin
      Inc(Whole);
      if Length(Current) > 0 then
        Stream.AddBytes(@Current[1], Length(Current));
    end;
  end;

begin
  Stream := TBufEC.Create;
  Part := TBufEC.Create;
  Count := 0;
  Same := 0;
  Whole := 0;
  DiffBytes := 0;
  PrevIndex := 0;
  try
    for I := 0 to Galaxy.Stars.Count - 1 do
    begin
      Star := TStar(Galaxy.Stars[I]);
      for J := 0 to Star.Planets.Count - 1 do
      begin
        Part.Clear;
        TPlanet(Star.Planets[J]).SaveToBuffer(Part);
        Take(skPlanet, TPlanet(Star.Planets[J]).Id);
      end;
      for J := 0 to Star.Ships.Count - 1 do
      begin
        Part.Clear;
        TShip(Star.Ships[J]).SaveToBuffer(Part);
        Take(skShip, TShip(Star.Ships[J]).Id);
      end;
    end;
    Part.Clear;
    Galaxy.SaveHumanPlayers(Part);
    Take(skHumans, 0);
    if (FieldPrevTurn >= 0) and (FieldPrevTurn + 1 = Galaxy.CurrentTurn) then
    begin
      I := Stream.DataSize;
      Stream.CompressZlibPayloadInPlace(False);
      Inc(FieldDays);
      Inc(FieldSumZ, Stream.DataSize);
      Inc(FieldSumBytes, DiffBytes);
      LogGameMessage(gllInfo, 'delta', Format('Day %d by fields: %d objects XORed with the day before, %d carried whole; '
          + '%d of %d bytes differ; the stream %d zlib (%d days: %d on average, %d bytes differ on average)',
          [Galaxy.CurrentTurn, Same, Whole, DiffBytes, I, Stream.DataSize, FieldDays, FieldSumZ div FieldDays,
           FieldSumBytes div FieldDays]));
    end;
  finally
    Part.Free;
    Stream.Free;
  end;
  FieldPrev := Next;
  FieldPrevTurn := Galaxy.CurrentTurn;
end;

// p7-delta experiment: how much of the world a day changes, by the state tables of two days in
// a row. A delta would carry the planets and ships that changed or are new (their serialized
// bytes, compressed here as a snapshot is), the humans' block if it changed, and those parts of
// a changed star that are its own (an upper bound: a star's entry changes with any of its
// planets or ships). Galaxy data outside the table (scripts, item lists, news, counters) is
// counted apart: a delta would have to carry it too, or a way to tell what of it changed.
procedure MeasureDayDelta(const Table: TStateTable; StateRaw, StateZ, FilmsRaw, FilmsZ, ImageSize: Integer);
var
  Diffs: TStateDiffs;
  Delta: TBufEC;
  I, StarIndex: Integer;
  Changed, Added: array[skDay..skHumans] of Integer;
  Totals: array[skDay..skHumans] of Integer;
  Gone, StarOwn, StarOwnChanged, TableBytes, ObjectsRaw, ObjectsZ: Integer;
  OwnSizes: array of Integer;
  Obj: TObject;
begin
  if (DeltaPrevTurn < 0) or (DeltaPrevTurn + 1 <> Galaxy.CurrentTurn) then
    Exit;
  FillChar(Changed, SizeOf(Changed), 0);
  FillChar(Added, SizeOf(Added), 0);
  FillChar(Totals, SizeOf(Totals), 0);
  Gone := 0;
  TableBytes := 0;
  // Own part of each star: its entry less its planets and ships, which follow it in the table.
  SetLength(OwnSizes, Length(Table));
  StarIndex := -1;
  for I := 0 to High(Table) do
  begin
    Inc(Totals[Table[I].Kind]);
    case Table[I].Kind of
      skStar:
        begin
          StarIndex := I;
          OwnSizes[I] := Table[I].Size;
          Inc(TableBytes, Table[I].Size);
        end;
      skPlanet, skShip:
        if StarIndex >= 0 then
          Dec(OwnSizes[StarIndex], Table[I].Size);
      skHumans, skDay:
        begin
          StarIndex := -1;
          Inc(TableBytes, Table[I].Size);
        end;
    end;
  end;
  Diffs := CompareStateTables(DeltaPrev, Table);
  StarOwnChanged := 0;
  Delta := TBufEC.Create;
  try
    for I := 0 to High(Diffs) do
    begin
      if Diffs[I].ClientSize = 0 then
      begin
        Inc(Gone);
        Continue;
      end;
      if Diffs[I].HostSize = 0 then
        Inc(Added[Diffs[I].Kind])
      else
        Inc(Changed[Diffs[I].Kind]);
      case Diffs[I].Kind of
        skPlanet:
          begin
            Obj := Galaxy.IdToPlanet(Diffs[I].Id, False);
            if Obj <> nil then
              TPlanet(Obj).SaveToBuffer(Delta);
          end;
        skShip:
          begin
            Obj := Galaxy.IdToShip(Diffs[I].Id, False);
            if Obj <> nil then
              TShip(Obj).SaveToBuffer(Delta);
          end;
        skHumans:
          Galaxy.SaveHumanPlayers(Delta);
        skStar:
          for StarOwn := 0 to High(Table) do
            if (Table[StarOwn].Kind = skStar) and (Table[StarOwn].Id = Diffs[I].Id) then
            begin
              Inc(StarOwnChanged, OwnSizes[StarOwn]);
              Break;
            end;
      end;
    end;
    ObjectsRaw := Delta.DataSize;
    if ObjectsRaw > 0 then
      Delta.CompressZlibPayloadInPlace(False);
    ObjectsZ := Delta.DataSize;
  finally
    Delta.Free;
  end;
  Inc(DeltaDays);
  Inc(DeltaSumImage, ImageSize);
  Inc(DeltaSumObjectsZ, ObjectsZ);
  Inc(DeltaSumStarOwn, StarOwnChanged);
  Inc(DeltaSumOutside, StateRaw - TableBytes);
  LogGameMessage(gllInfo, 'delta', Format('Day %d against %d: planets %d of %d changed (%d new), ships %d of %d changed (%d new), %d gone, stars %d of %d, humans %d; '
      + 'changed objects %d bytes raw, %d zlib; changed stars'' own parts at most %d raw; outside the table %d raw; '
      + 'snapshot %d (state %d raw, %d zlib; films %d raw, %d zlib)',
      [Galaxy.CurrentTurn, DeltaPrevTurn, Changed[skPlanet], Totals[skPlanet], Added[skPlanet],
       Changed[skShip], Totals[skShip], Added[skShip], Gone, Changed[skStar], Totals[skStar], Changed[skHumans],
       ObjectsRaw, ObjectsZ, StarOwnChanged, StateRaw - TableBytes, ImageSize, StateRaw, StateZ, FilmsRaw, FilmsZ]));
  LogGameMessage(gllInfo, 'delta', Format('%d days so far: snapshot %d bytes on average; changed objects %d zlib, changed stars'' own parts at most %d raw, outside the table %d raw',
      [DeltaDays, DeltaSumImage div DeltaDays, DeltaSumObjectsZ div DeltaDays, DeltaSumStarOwn div DeltaDays, DeltaSumOutside div DeltaDays]));
end;

// Host: a human's place in a snapshot (p10-screens), and since when it is there.
procedure WriteHumanPlace(Payload: TBufEC; Index: Integer);
var
  Human: TPlayer;
  Key: Cardinal;
  Flags: Byte;
  Departure: Boolean;
begin
  Human := TPlayer(Galaxy.HumanPlayers[Index]);
  Key := CoopPlaceKey(Human);
  if (HumanPlaceSince[Index] < 0) or (HumanPlace[Index] <> Key) or (HumanPlaceSince[Index] > Galaxy.CurrentTurn) then
  begin
    HumanPlace[Index] := Key;
    HumanPlaceSince[Index] := Galaxy.CurrentTurn;
  end;
  Flags := 0;
  if PlaceCaptured(Human) then
    Flags := Flags or PlaceFlagCaptured;
  if HumanHasScriptRequest(Human) then
    Flags := Flags or PlaceFlagRequest;
  if Galaxy.CoopGameOver then
    Flags := Flags or PlaceFlagGameOver;
  if CoopServerMode and CoopStandingOrders and Human.InHyperspace and (Human.Order = soJump)
      and (FindHumanDayFilm(Human, Departure) = nil) then
    Flags := Flags or PlaceFlagPassing;
  Payload.AddDWord(Key);
  Payload.AddByte(Flags);
end;

// Host (p10-screens): Peer's ranger sees no film of the day just computed (its place is noted already).
function DayWithoutFilm(Peer: TCoopPeer): Boolean;
var
  Human: TPlayer;
begin
  Human := PeerHuman(Peer);
  if (Human = nil) or not CoopStandingOrders then
    Exit(False);
  // A take-off has its film (p13-takeoff): the ship appears at its planet or station; the ranger stops for
  // its orders at that film's end (TfStarMap.NetworkTurnStop).
  Result := (CoopPlaceKey(Human) <> 0) and (HumanPlaceSince[Peer.Slot] < Galaxy.CurrentTurn);
end;

{ the auto-pause (checklist p10-stops) }

function HostParkedMask: Byte; forward;

const
  // An attack on a human that enemies had as their target within this many days in the same star is
  // the same fight: no pause of its own.
  FightGapDays = 3;
  MaxAlerts = 4;

// Host, a day starts and the orders are in: what NoteAlerts compares the day's end with.
procedure RememberDayStart;
var
  I: Integer;
  Human: TPlayer;
begin
  for I := 0 to Min(Galaxy.HumanPlayers.Count, MaxHumanPlayers) - 1 do
  begin
    Human := TPlayer(Galaxy.HumanPlayers[I]);
    DayStart[I].Turn := Galaxy.CurrentTurn;
    DayStart[I].Place := CoopPlaceKey(Human);
    DayStart[I].HullLow := Human.GetHullIntegrityPercent < 25;
  end;
end;

// The nearest ship that has chosen Human as its target for the day about to start; Count: how many.
function HumanAttacker(Human: TPlayer; out Count: Integer): TShip;
var
  I, J: Integer;
  Ship: TShip;
  Aims: Boolean;
  Distance, Best: Single;
begin
  Result := nil;
  Count := 0;
  Best := 0;
  if (Human.CurrentStar = nil) or not Human.InNormalSpace then
    Exit;
  for I := 0 to Human.CurrentStar.Ships.Count - 1 do
  begin
    Ship := TShip(Human.CurrentStar.Ships[I]);
    if (Ship = Human) or IsHumanPlayer(Ship) or not Ship.InNormalSpace or Ship.IsHullDestroyed then
      Continue;
    Aims := (Ship.EnemyShip = Human) and (Ship.Order = soFollowShip) and (Ship.OrderTarget = Human);
    for J := 1 to Ship.WeaponCount do
      Aims := Aims or (Ship.Weapons[J].Target = Human);
    if not Aims then
      Continue;
    Inc(Count);
    Distance := PointDistanceSquared(Ship.Position, Human.Position);
    if (Result = nil) or (Distance < Best) then
    begin
      Result := Ship;
      Best := Distance;
    end;
  end;
end;

// Host, a new day goes to the guests: what of it stops the clock. The pause itself comes when the
// first guest in space has played the day's film to its end and asks for it (ClockAlert), so the film
// is seen whole and everybody stops at its orders before the next day begins.
procedure NoteAlerts;
var
  I, Count: Integer;
  Human: TPlayer;
  Attacker: TShip;
  Present: Boolean;
  Name: UnicodeString;
  Watched: Boolean;

  procedure Add(Kind: Byte; const AName: UnicodeString);
  begin
    Inc(AlertsMade[Kind]);
    LogGameMessage(gllInfo, 'net', WideFormat('Day %d: alert %d for %s: %s', [Galaxy.CurrentTurn, Kind, Human.Name, AName]));
    if Length(Alerts) >= MaxAlerts then
      Exit;
    SetLength(Alerts, Length(Alerts) + 1);
    Alerts[High(Alerts)].Kind := Kind;
    Alerts[High(Alerts)].Slot := I;
    Alerts[High(Alerts)].Name := AName;
  end;

begin
  // The text of a pause that is still on stays (a day may come in one: a guest's End Turn on a planet).
  if AutoPauseTurn >= 0 then
    Exit;
  Alerts := nil;
  AlertTurn := -1;
  if not CoopStandingOrders or not CoopAutoPause or Galaxy.CoopGameOver then
    Exit;
  // Somebody in space, or the time stands anyway (ServerNobodyMoves).
  Watched := False;
  for I := 0 to Peers.Count - 1 do
  begin
    Human := PeerHuman(TCoopPeer(Peers[I]));
    if (Human <> nil) and not TCoopPeer(Peers[I]).IsClosed and (TCoopPeer(Peers[I]).Parked = ParkNone)
        and not Human.CoopEnded and Human.InNormalSpace then
      Watched := True;
  end;
  for I := 0 to Min(Galaxy.HumanPlayers.Count, MaxHumanPlayers) - 1 do
  begin
    Human := TPlayer(Galaxy.HumanPlayers[I]);
    Present := (SlotOccupied(I) or ((I = 0) and not CoopServerMode)) and not Human.CoopEnded
        and (HostParkedMask and (1 shl I) = 0) and (Human.CapsuleDay = 0);
    Attacker := nil;
    if Present then
      Attacker := HumanAttacker(Human, Count);
    if (Attacker <> nil) and Watched then
      if (TargetedStar[I] <> Human.CurrentStar.Id) or (TargetedTurn[I] < 0)
          or (Abs(Galaxy.CurrentTurn - TargetedTurn[I]) > FightGapDays) then
      begin
        Name := Attacker.GetFullName(' ');
        if Count > 1 then
          Name := Name + ' (+' + IntToStr(Count - 1) + ')';
        Add(akAttack, Name);
      end;
    if Attacker <> nil then
    begin
      TargetedTurn[I] := Galaxy.CurrentTurn;
      TargetedStar[I] := Human.CurrentStar.Id;
    end;
    if Present and Watched then
    begin
      // A hail makes no pause (p12-pauses): the day waits for its ranger's answer anyway and goes on by
      // itself after it.
      if DayStart[I].Turn = Galaxy.CurrentTurn - 1 then
      begin
        // An arrival or an order carried out is no reason to stop everybody.
        if (DayStart[I].Place <> 0) and PlaceCaptured(Human) and (CapturedPlace[I] <> CoopPlaceKey(Human)) then
          Add(akCaptured, Human.CurrentPlanet.Name);
        // Once until the hull is repaired: in a long fight it went under and over the line day by day.
        if not DayStart[I].HullLow and not HullWarned[I] and Human.InNormalSpace
            and (Human.GetHullIntegrityPercent < 25) then
        begin
          Add(akHull, '');
          HullWarned[I] := True;
        end;
      end;
      if Human.CoopBrokenNoted then
        Add(akBroken, '');
    end;
    Human.CoopBrokenNoted := False;
    if Human.GetHullIntegrityPercent >= 50 then
      HullWarned[I] := False;
    CapturedPlace[I] := 0;
    if PlaceCaptured(Human) then
      CapturedPlace[I] := CoopPlaceKey(Human);
  end;
  if Alerts <> nil then
  begin
    AlertTurn := Galaxy.CurrentTurn;
    // A save of an earlier day was loaded.
    if AlertDoneTurn = AlertTurn then
      AlertDoneTurn := -1;
  end;
end;

procedure ResetAlerts;
var
  I: Integer;
begin
  Alerts := nil;
  AlertTurn := -1;
  AlertDoneTurn := -1;
  AutoPauseTurn := -1;
  DueAlertTurn := -1;
  AlertAskedTurn := -1;
  PendingAlert := False;
  for I := 0 to MaxHumanPlayers - 1 do
  begin
    DayStart[I].Turn := -1;
    TargetedTurn[I] := -1;
    TargetedStar[I] := 0;
    CapturedPlace[I] := 0;
  end;
end;

// Server (p10-stops): the star map prepares the stars as its film ends (QueuePlayerStarPreparation);
// with the active guest landed or docked, or just taken off, nothing did, and the guests in space learnt
// of an attack after its first shot. Done here before the day goes out; its film, not sent yet, stays (ProcessPlayerStarTurn).
procedure PrepareStarsAtRest;
begin
  if not CoopServerMode or not CoopStandingOrders or Galaxy.CoopGameOver or (Galaxy.StasisModEnabled = 1)
      or (GetPlayer = nil) or (GetCurrentThreadId <> MainThreadID) or IsTurnCalculationRunning then
    Exit;
  if GetPlayer.InHyperspace or (PlayerStar = nil) or PlayerStarDayPrepared then
    Exit;
  PlayerStarDayPrepared := True;
  PlayerStar.PrepareNextDay;
  Galaxy.PrepareDeferredHumanStars;
end;

procedure ApplyRemoteNotes; forward;

procedure Publish(NewTurn: Boolean);
var
  Header, Preview, SecondaryPreview, GameState, Films, Image, Payload, ImageHead, Frame: TBufEC;
  FrameBase: Cardinal;
  FrameSize: Integer;
  SavedScreen: TGameScreenId;
  Fingerprint: Cardinal;
  Table: TStateTable;
  StartedAt: QWord;
  I, Count, StateRaw, StateZ, FilmsRaw, FilmsZ, ImageSize, Ms: Integer;
  Peer: TCoopPeer;
begin
  StartedAt := GetTickCount64;
  if NewTurn then
    PrepareStarsAtRest;
  ApplyRemoteNotes;
  // A loaded galaxy has its storages sorted (BuildStorageBubbles), and the day may add items to the end
  // (a station's gift of micromodules a year after the start).
  for I := 0 to Galaxy.HumanPlayers.Count - 1 do
    TPlayer(Galaxy.HumanPlayers[I]).SortStorageEntries;
  // p9-continue: each human remembers whose it is now (a save made later seats that player on it).
  for I := 0 to Peers.Count - 1 do
  begin
    Peer := TCoopPeer(Peers[I]);
    if Peer.Welcomed and (Peer.PlayerId <> '') and (PeerHuman(Peer) <> nil) then
      PeerHuman(Peer).CoopPlayerId := Peer.PlayerId;
  end;
  SavedScreen := SaveManagerReturnScreenId;
  SaveManagerReturnScreenId := CurrentScreenId;
  try
    CaptureSaveParts('Co-op', False, Header, Preview, SecondaryPreview, GameState, Films);
  finally
    SaveManagerReturnScreenId := SavedScreen;
  end;
  Fingerprint := StateFingerprintTable(@Table);
  StateRaw := GameState.DataSize;
  FilmsRaw := Films.DataSize;
  StateZ := 0;
  FilmsZ := 0;
  ImageSize := 0;
  ImageHead := nil;
  try
    ImageHead := ComposeImageHead(Header, Preview, SecondaryPreview);
    if MeasureDeltas then
    begin
      // What a whole snapshot took before p13-delta.
      Image := TBufEC.Create;
      try
        Image.AddBytes(GameState.Data, GameState.DataSize);
        Image.CompressZlibPayloadInPlace(False);
        StateZ := Image.DataSize;
      finally
        Image.Free;
      end;
      Films.CompressZlibPayloadInPlace(False);
      FilmsZ := Films.DataSize;
      ImageSize := ImageHead.DataSize + StateZ + FilmsZ;
    end;
  finally
    Header.Free;
    Preview.Free;
    SecondaryPreview.Free;
    Films.Free;
  end;
  if NewTurn then
    NoteAlerts;
  Inc(SnapshotSequence);
  Sent[SnapshotSequence mod Length(Sent)].Sequence := SnapshotSequence;
  DialogChangedHumans := 0;
  Sent[SnapshotSequence mod Length(Sent)].Turn := Galaxy.CurrentTurn;
  Sent[SnapshotSequence mod Length(Sent)].Fingerprint := Fingerprint;
  Payload := TBufEC.Create;
  Frame := nil;
  FrameBase := 0;
  FrameSize := 0;
  try
    Payload.AddInt32(Galaxy.CurrentTurn);
    Payload.AddDWord(Fingerprint);
    Payload.AddByte(Galaxy.HumanPlayers.Count);
    for I := 0 to Galaxy.HumanPlayers.Count - 1 do
      WriteHumanPlace(Payload, I);
    Payload.AddByte(Ord((AlertTurn = Galaxy.CurrentTurn) and (AlertDoneTurn <> AlertTurn)));
    WriteStateTable(Payload, Table);
    Count := 0;
    for I := 0 to Peers.Count - 1 do
    begin
      Peer := TCoopPeer(Peers[I]);
      if Peer.Welcomed and (NewTurn or Peer.NeedsSnapshot) then
      begin
        // Not of a ranger that stayed landed or docked: its copy shows none (TakeLoadedFilm).
        if NewTurn and not DayWithoutFilm(Peer) then
          SendDayFilm(Peer);
        // Mostly every guest has the same day.
        if (Frame = nil) or (FrameBase <> Peer.BaseSequence) then
        begin
          FreeAndNil(Frame);
          FrameBase := Peer.BaseSequence;
          Frame := PackSnapshot(SnapshotSequence, Payload, ImageHead, GameState, Peer.BaseSequence, Peer.BaseState);
        end;
        FrameSize := Max(FrameSize, Frame.DataSize);
        if Peer.BaseSequence <> 0 then
          DeltaBytesMax := Max(DeltaBytesMax, Frame.DataSize);
        Peer.Send(cmSnapshot, Frame);
        if Peer.BaseState = nil then
          Peer.BaseState := TBufEC.Create;
        Peer.BaseState.SetSize(GameState.DataSize);
        Move(GameState.Data^, Peer.BaseState.Data^, GameState.DataSize);
        Peer.BaseSequence := SnapshotSequence;
        Peer.NeedsSnapshot := False;
        Peer.SentTurn := Galaxy.CurrentTurn;
        Inc(Count);
      end;
    end;
    Inc(SentCount, Count);
    LogGameMessage(gllInfo, 'net', Format('Snapshot %d of day %d (screen %d): %d bytes, fingerprint %.8x of %d objects, made in %d ms, sent to %d',
        [SnapshotSequence, Galaxy.CurrentTurn, Ord(CurrentScreenId), FrameSize, Fingerprint, Length(Table),
        GetTickCount64 - StartedAt, Count]));
    if NewTurn and CoopServerMode then
      Inc(ServerDays);
    if NewTurn and (ServerDayStart <> 0) then
    begin
      Ms := GetTickCount64 - ServerDayStart;
      ServerDayStart := 0;
      ServerDayMaxMs := Max(ServerDayMaxMs, Ms);
      LogGameMessage(gllInfo, 'net', Format('Server: day %d ready %d ms after the guests'' orders', [Galaxy.CurrentTurn, Ms]));
    end;
    if NewTurn and MeasureDeltas then
    begin
      MeasureDayDelta(Table, StateRaw, StateZ, FilmsRaw, FilmsZ, ImageSize);
      MeasureFieldDelta;
      DeltaPrev := Table;
      DeltaPrevTurn := Galaxy.CurrentTurn;
    end;
  finally
    Payload.Free;
    Frame.Free;
    ImageHead.Free;
    GameState.Free;
  end;
  PublishedTurn := Galaxy.CurrentTurn;
  PublishTurnStatus(True);
end;

// CoopEndings: the game ended for every human; each client gets the galaxy that says so now, or
// (the galaxy being computed) at the host's next chance.
procedure PublishNow;
var
  I: Integer;
begin
  if (CoopRole <> crHost) or (Peers = nil) or (Galaxy = nil) then
    Exit;
  GameOverSent := Galaxy.CoopGameOver;
  for I := 0 to Peers.Count - 1 do
    if TCoopPeer(Peers[I]).Welcomed then
      TCoopPeer(Peers[I]).NeedsSnapshot := True;
  if (GetCurrentThreadId = MainThreadID) and not IsTurnCalculationRunning and not MemorySnapshotActive then
    Publish(False);
end;

{ achievements (checklist p6-ratings) }

type
  TQueuedAchievement = record
    Slot: Integer;
    Op: Byte;
    Key: WideString;
    Value: Integer;
  end;

var
  // Host: achievements of clients' humans, from the day's thread or the UI's, until sent.
  AchievementLock: TCriticalSection;
  AchievementQueue: array of TQueuedAchievement;
  AchievementsSent, AchievementsReceived: Integer;

// Host: the host's own human counts on this machine, another human's achievement goes to the
// client that plays it. Client: only its own human's counts here (the host sends the others').
function RouteAchievement(Human: TObject): Integer;
var
  Index: Integer;
begin
  Result := arLocal;
  if Galaxy = nil then
    Exit;
  Index := Galaxy.HumanPlayers.IndexOf(Human);
  if CoopRole = crHost then
  begin
    if Index >= FirstGuestSlot then
      Result := arRemote;
  end
  else if CoopRole = crClient then
  begin
    if (Slot < 0) or (Index <> Slot) then
      Result := arNowhere;
  end;
end;

// Host, any thread: queues Human's achievement for its client (HostSendAchievements).
procedure QueueAchievement(Human: TObject; Op: Byte; const Key: WideString; Value: Integer);
var
  Index, Count: Integer;
begin
  if Galaxy = nil then
    Exit;
  Index := Galaxy.HumanPlayers.IndexOf(Human);
  if Index < FirstGuestSlot then
    Exit;
  AchievementLock.Enter;
  try
    Count := Length(AchievementQueue);
    if Count < 1000 then
    begin
      SetLength(AchievementQueue, Count + 1);
      AchievementQueue[Count].Slot := Index;
      AchievementQueue[Count].Op := Op;
      AchievementQueue[Count].Key := Key;
      AchievementQueue[Count].Value := Value;
    end;
  finally
    AchievementLock.Leave;
  end;
end;

// Host, UI thread: sends the queued achievements to their clients; one whose client is not
// connected waits for it.
procedure HostSendAchievements;
var
  Queue, Kept: array of TQueuedAchievement;
  I, J, Count: Integer;
  Target: TCoopPeer;
  Payload: TBufEC;
begin
  if Peers = nil then
    Exit;
  AchievementLock.Enter;
  try
    Queue := AchievementQueue;
    AchievementQueue := nil;
  finally
    AchievementLock.Leave;
  end;
  if Queue = nil then
    Exit;
  Kept := nil;
  for I := 0 to High(Queue) do
  begin
    Target := nil;
    for J := 0 to Peers.Count - 1 do
      if TCoopPeer(Peers[J]).Welcomed and (TCoopPeer(Peers[J]).Slot = Queue[I].Slot) then
        Target := TCoopPeer(Peers[J]);
    if Target = nil then
    begin
      Count := Length(Kept);
      SetLength(Kept, Count + 1);
      Kept[Count] := Queue[I];
      Continue;
    end;
    Payload := TBufEC.Create;
    try
      Payload.AddByte(Queue[I].Op);
      Payload.AddWideStringZ(Queue[I].Key);
      Payload.AddInt32(Queue[I].Value);
      Target.Send(cmAchievement, Payload);
    finally
      Payload.Free;
    end;
    Inc(AchievementsSent);
    LogGameMessage(gllInfo, 'net', WideFormat('Achievement %s (op %d, %d) of slot %d sent to peer %d',
        [Queue[I].Key, Queue[I].Op, Queue[I].Value, Queue[I].Slot, Target.Id]));
  end;
  if Kept = nil then
    Exit;
  AchievementLock.Enter;
  try
    for I := 0 to High(AchievementQueue) do
    begin
      Count := Length(Kept);
      SetLength(Kept, Count + 1);
      Kept[Count] := AchievementQueue[I];
    end;
    AchievementQueue := Kept;
  finally
    AchievementLock.Leave;
  end;
end;

// Client: an achievement of its human that the host's game counted.
procedure ClientAchievement(Payload: TBufEC);
var
  Op: Byte;
  Key: WideString;
  Value: Integer;
begin
  Op := Payload.GetByte;
  Key := Payload.ReadWideString;
  Value := Payload.GetInt32;
  Inc(AchievementsReceived);
  LogGameMessage(gllInfo, 'net', WideFormat('Achievement %s (op %d, %d) from the host', [Key, Op, Value]));
  ApplyAchievementFromHost(Op, Key, Value);
end;

procedure UpdateKellerHeld; forward;

procedure HostSendPings; forward;

procedure HostTick;
var
  I: Integer;
  Waiting, Welcomed: Boolean;
begin
  HostSendAchievements;
  HostSendPings;
  UpdateKellerHeld;
  // CoopEndings: the game is over for all (a client's world ending): every client gets it.
  if (Galaxy <> nil) and Galaxy.CoopGameOver and not GameOverSent then
  begin
    GameOverSent := True;
    for I := 0 to Peers.Count - 1 do
      if TCoopPeer(Peers[I]).Welcomed then
        TCoopPeer(Peers[I]).NeedsSnapshot := True;
  end;
  Welcomed := False;
  Waiting := False;
  for I := 0 to Peers.Count - 1 do
    if TCoopPeer(Peers[I]).Welcomed then
    begin
      Welcomed := True;
      if TCoopPeer(Peers[I]).NeedsSnapshot then
        Waiting := True;
    end;
  // In its main menu the host has no game (a galaxy left from the one it quit stays in memory):
  // a guest that comes back meanwhile gets the next game's galaxy, not that one (p8-tests:
  // net-serverroom's guest, back at once, was taken out of its own way to the main menu).
  if not Welcomed or (Galaxy = nil) or (CurrentScreenId = screenMainMenu) then
    Exit;
  // p9-continue: a save's room that has not begun sends no galaxy yet.
  if SaveRoomOpen then
    Exit;
  if AwaitingOrders then
  begin
    // The day waits for orders (AwaitRemoteOrders, which has published it): a client that needs
    // the day again (a minigame's result taken, p5-questres; a reconnect) gets it now, as the
    // galaxy stands before the day.
    if Waiting and (WaitParent <> nil) and (PublishedTurn = Galaxy.CurrentTurn) and not IsTurnCalculationRunning
        and (GetCurrentThreadId = MainThreadID) and not MemorySnapshotActive then
      Publish(False);
    Exit;
  end;
  if (Galaxy.CurrentTurn = PublishedTurn) and not Waiting then
    Exit;
  if not OrdersAtRest then
    Exit;
  Publish(Galaxy.CurrentTurn <> PublishedTurn);
end;

// The human a client plays, nil if the host's game has none for its slot.
function PeerHuman(Peer: TCoopPeer): TPlayer;
begin
  Result := nil;
  if Peer.Welcomed and (Galaxy <> nil) and (Peer.Slot >= 0) and (Peer.Slot < Galaxy.HumanPlayers.Count) then
    Result := TPlayer(Galaxy.HumanPlayers[Peer.Slot]);
end;

// A guest of this host is in Keller's arcade (parked there, its ranger in his star while he is
// in hyperspace on his mission), or its talk with him after the arcade is still to be repeated
// here. A guest that left holds him no more.
function HostKellerHeldNow: Boolean;
var
  I: Integer;
  Peer: TCoopPeer;
  Human, Talker: TPlayer;
begin
  Result := False;
  if (CoopRole <> crHost) or (Galaxy = nil) or (aKling.KellerShip = nil) then
    Exit;
  Talker := KellerTalkPendingHuman;
  for I := 0 to Peers.Count - 1 do
  begin
    Peer := TCoopPeer(Peers[I]);
    Human := PeerHuman(Peer);
    if Human = nil then
      Continue;
    if (Human = Talker)
        or ((Peer.Parked = ParkArcade) and aKling.KellerShip.InHyperspace
            and (Galaxy.KellerMissionState in [4, 5]) and (Galaxy.KellerLeaveTurn = 0)
            and (Human.CurrentStar = aKling.KellerShip.CurrentStar)) then
      Exit(True);
  end;
end;

var
  KellerHeld: Boolean = False;

// CoopKellerHeld (aGalaxy), read by the day's calculation (its thread): the value HostTick took
// on the main thread before the day.
function HostKellerHeld: Boolean;
begin
  Result := KellerHeld;
end;

procedure UpdateKellerHeld;
var
  Held: Boolean;
begin
  if IsTurnCalculationRunning then
    Exit;
  Held := HostKellerHeldNow;
  if Held = KellerHeld then
    Exit;
  KellerHeld := Held;
  if Held then
    LogGameMessage(gllInfo, 'net', WideFormat('Keller held in hyperspace on day %d: a guest is in his arcade or talk',
        [Galaxy.CurrentTurn]))
  else
    LogGameMessage(gllInfo, 'net', 'Keller no longer held');
end;

// Host (p10-screens): what a guest does on its copy of the day Turn counts today: its ranger has been
// landed or docked at the same place since then.
function LateFromPlace(Peer: TCoopPeer; Human: TPlayer; Turn: Integer): Boolean;
begin
  Result := (Human <> nil) and DockedApart(Human) and (Peer.Slot >= 0) and (Peer.Slot < MaxHumanPlayers)
      and (HumanPlace[Peer.Slot] = CoopPlaceKey(Human)) and (HumanPlaceSince[Peer.Slot] >= 0)
      and (Turn >= HumanPlaceSince[Peer.Slot]) and (Turn < Galaxy.CurrentTurn);
end;

procedure SendOrdersTaken(Peer: TCoopPeer; Turn: Integer; Taken: Boolean; const Text: UnicodeString; ForTurn: Integer);
var
  Reply: TBufEC;
begin
  Reply := TBufEC.Create;
  try
    Reply.AddInt32(Turn);
    Reply.AddByte(Ord(Taken));
    Reply.AddWideStringZ(Text);
    Reply.AddInt32(ForTurn);
    Peer.Send(cmOrdersTaken, Reply);
  finally
    Reply.Free;
  end;
end;

// The orders for this day. The same ones again only get their ack; changed ones (p10-orders: given
// during the film, after the turn's orders went) take their place until the day begins.
procedure HostOrders(Peer: TCoopPeer; Payload: TBufEC);
var
  Turn, ForTurn, Size: Integer;
  Human: TPlayer;
  Crc: Cardinal;
begin
  Turn := Payload.GetInt32;
  Human := PeerHuman(Peer);
  if Human = nil then
    Exit;
  // p10-screens: the days do not wait for a landed or docked guest, so its orders come on any later
  // day, also while a day is being computed: they count for the first day that has not started.
  ForTurn := Turn;
  if LateFromPlace(Peer, Human, Turn) then
    ForTurn := Galaxy.CurrentTurn;
  if DockedApart(Human) and (ForTurn = Galaxy.CurrentTurn) and (DayStartedTurn = ForTurn) then
    Inc(ForTurn);
  if ForTurn < Galaxy.CurrentTurn then
  begin
    LogGameMessage(gllInfo, 'net', WideFormat('Orders of %s for day %d came on day %d; dropped',
        [Human.Name, Turn, Galaxy.CurrentTurn]));
    SendOrdersTaken(Peer, Turn, False, 'too late', -1);
    Exit;
  end;
  Size := Payload.DataSize - Payload.Position;
  Crc := Payload.ComputeCrc32Range(Payload.Position, Payload.DataSize);
  if (Peer.OrdersTurn = ForTurn) and (Peer.OrdersFrom = Turn) then
  begin
    if (Crc = Peer.OrdersCrc) or (DayStartedTurn = ForTurn) then
    begin
      SendOrdersTaken(Peer, Turn, Crc = Peer.OrdersCrc, 'the day has started', ForTurn);
      Exit;
    end;
    Inc(OrdersReplaced);
    LogGameMessage(gllInfo, 'net', WideFormat('%s changes the orders for day %d', [Human.Name, ForTurn]));
  end;
  Peer.OrdersCrc := Crc;
  FreeAndNil(Peer.Orders);
  Peer.Orders := TBufEC.Create;
  Peer.Orders.SetSize(Size);
  if Size > 0 then
    Payload.ReadBytes(Peer.Orders.Data, Size);
  Peer.Orders.SetPosition(0);
  Peer.OrdersTurn := ForTurn;
  Peer.OrdersFrom := Turn;
  LogGameMessage(gllInfo, 'net', WideFormat('%s (peer %d) is ready for day %d', [Human.Name, Peer.Id, ForTurn]));
  if ForTurn <> Turn then
  begin
    Inc(LateOrders);
    LogGameMessage(gllInfo, 'net', WideFormat('Orders of %s made on its copy of day %d count for day %d',
        [Human.Name, Turn, ForTurn]));
  end;
  SendOrdersTaken(Peer, Turn, True, '', ForTurn);
  StartTurnTimer;
  PublishTurnStatus;
end;

// The day waits for this client: it has this day's snapshot, it has not sent its orders yet,
// and its human can act (not in hyperspace, not sitting out quest days, not in a minigame), and
// the turn timer has not run out for it (CutTurn), and it is out in space (p10-screens: the days go on
// without a ranger landed or docked).
function PeerOwesOrders(Peer: TCoopPeer): Boolean;
var
  Human: TPlayer;
begin
  Human := PeerHuman(Peer);
  Result := (Human <> nil) and not Peer.IsClosed and (Peer.SentTurn = Galaxy.CurrentTurn)
      and (Peer.OrdersTurn <> Galaxy.CurrentTurn)
      // p13-arrival: a ranger in hyperspace has no orders to give, but a film to watch (its departure's, or
      // the star it flies to): its copy ends the turn as the film begins, and no day of it gets lost.
      and (not Galaxy.IsHumanBusy(Human) or (CoopServerMode and CoopStandingOrders and Human.InHyperspace
          and (Human.TimeDebt = 0) and not Human.CoopEnded and (Peer.HyperFilmTurn = Galaxy.CurrentTurn)))
      and (Peer.Parked = ParkNone) and (CutTurn <> Galaxy.CurrentTurn) and not Galaxy.CoopGameOver
      and not DockedApart(Human);
end;

// Server (p10-screens): nobody moves the time on, every guest is landed, docked or in a minigame and has not
// ended its turn. The galaxy waits until one takes off or ends its turn there.
function ServerNobodyMoves: Boolean;
var
  I: Integer;
  Peer: TCoopPeer;
  Human: TPlayer;
begin
  Result := False;
  if not CoopServerMode or not CoopStandingOrders or (CoopRole <> crHost) or (Galaxy = nil) or (Peers = nil)
      or Galaxy.CoopGameOver then
    Exit;
  for I := 0 to Peers.Count - 1 do
  begin
    Peer := TCoopPeer(Peers[I]);
    Human := PeerHuman(Peer);
    if (Human = nil) or Peer.IsClosed or Human.CoopEnded or (Peer.Parked <> ParkNone) then
      Continue;
    if (Peer.OrdersTurn = Galaxy.CurrentTurn) or Galaxy.IsHumanBusy(Human) or (CoopPlaceKey(Human) = 0) then
      Exit;
  end;
  Result := True;
end;

// Host: the slots in a minigame, the host's own (slot 0) too.
function HostParkedMask: Byte;
var
  I: Integer;
  Peer: TCoopPeer;
begin
  Result := Ord(LocalParked <> ParkNone);
  for I := 0 to Peers.Count - 1 do
  begin
    Peer := TCoopPeer(Peers[I]);
    if Peer.Welcomed and not Peer.IsClosed and (Peer.Parked <> ParkNone) then
      Result := Result or (1 shl Peer.Slot);
  end;
end;

// Host: the guests that were in this session and are out of reach now (p7-reconnect); a human
// that has left the game (its ending) is not missed.
function HostOfflineMask: Byte;
var
  I: Integer;
begin
  Result := 0;
  if Galaxy = nil then Exit;
  for I := FirstGuestSlot to Galaxy.HumanPlayers.Count - 1 do
    if (I < MaxHumanPlayers) and SlotWasJoined[I] and not SlotOccupied(I)
        and not TPlayer(Galaxy.HumanPlayers[I]).CoopEnded then
      Result := Result or (1 shl I);
end;

procedure PublishTurnStatus(Force: Boolean);
var
  I: Integer;
  Left: Int64;
  Mask, Parked, Offline: Byte;
  Peer: TCoopPeer;
  Payload: TBufEC;
  Kinds: array[0..MaxHumanPlayers - 1] of Byte;
  Planets: array[0..MaxHumanPlayers - 1] of Cardinal;
  Activity: Byte;
  Place: UnicodeString;
  Changed: Boolean;
begin
  if (Galaxy = nil) or (PublishedTurn < 0) or (Galaxy.CurrentTurn <> PublishedTurn) then Exit;
  Mask := Ord(not CoopServerMode and (HostReadyTurn <> PublishedTurn));
  FillChar(Kinds, SizeOf(Kinds), 0);
  FillChar(Planets, SizeOf(Planets), 0);
  Kinds[0] := LocalParked;
  Planets[0] := LocalParkPlanet;
  for I := 0 to Peers.Count - 1 do
  begin
    Peer := TCoopPeer(Peers[I]);
    if PeerOwesOrders(Peer) then Mask := Mask or (1 shl Peer.Slot);
    if Peer.Welcomed and not Peer.IsClosed and (Peer.Parked <> ParkNone)
        and (Peer.Slot >= 0) and (Peer.Slot < MaxHumanPlayers) then
    begin
      Kinds[Peer.Slot] := Peer.Parked;
      Planets[Peer.Slot] := Peer.ParkPlanet;
    end;
  end;
  Parked := HostParkedMask;
  Offline := HostOfflineMask;
  Changed := False;
  if not IsTurnCalculationRunning then
    for I := 0 to Min(Galaxy.HumanPlayers.Count, MaxHumanPlayers) - 1 do
    begin
      Activity := HumanActivity(TPlayer(Galaxy.HumanPlayers[I]), Place);
      if (Activity = SlotActivity[I]) and (Place = SlotPlace[I]) then
        Continue;
      SlotActivity[I] := Activity;
      SlotPlace[I] := Place;
      Changed := True;
    end;
  if not Force and not Changed and (StatusTurn = PublishedTurn) and (Mask = MissingMask) and (StatusTimerTurn = TimerTurn)
      and (Parked = ParkedMask) and (Offline = OfflineMask) and CompareMem(@Kinds, @SlotParkKind, SizeOf(Kinds))
      and CompareMem(@Planets, @SlotParkPlanet, SizeOf(Planets)) then Exit;
  StatusTurn := PublishedTurn;
  MissingMask := Mask;
  ParkedMask := Parked;
  OfflineMask := Offline;
  Move(Kinds, SlotParkKind, SizeOf(Kinds));
  Move(Planets, SlotParkPlanet, SizeOf(Planets));
  StatusTimerTurn := TimerTurn;
  Payload := TBufEC.Create;
  try
    Payload.AddInt32(StatusTurn);
    Payload.AddByte(Mask);
    if TurnTimeLeft(Left) then
      Payload.AddDWord(Cardinal(Left))
    else
      Payload.AddDWord($FFFFFFFF);
    Payload.AddByte(ParkedMask);
    for I := 0 to MaxHumanPlayers - 1 do
      if ParkedMask and (1 shl I) <> 0 then
      begin
        Payload.AddByte(SlotParkKind[I]);
        Payload.AddDWord(SlotParkPlanet[I]);
      end;
    Payload.AddByte(OfflineMask);
    for I := 0 to MaxHumanPlayers - 1 do
    begin
      Payload.AddByte(SlotActivity[I]);
      Payload.AddWideStringZ(SlotPlace[I]);
    end;
    for I := 0 to Peers.Count - 1 do
      if TCoopPeer(Peers[I]).Welcomed then TCoopPeer(Peers[I]).Send(cmTurnStatus, Payload);
  finally
    Payload.Free;
  end;
end;

// Host: CoopTurnTimerGraceMs after the time is up, the day no longer waits for the clients that
// still owe orders: their ships go on with the orders they have (the last snapshot's).
procedure HostTimerTick;
var
  I: Integer;
  Names: UnicodeString;
  Peer: TCoopPeer;
begin
  if (Galaxy = nil) or (CutTurn = Galaxy.CurrentTurn) or (DayStartedTurn = Galaxy.CurrentTurn)
      or not TurnTimeUp or (ClockNow < TimerDeadline + CoopTurnTimerGraceMs) then
    Exit;
  Names := '';
  for I := 0 to Peers.Count - 1 do
  begin
    Peer := TCoopPeer(Peers[I]);
    if PeerOwesOrders(Peer) then
    begin
      if Names <> '' then
        Names := Names + ', ';
      Names := Names + PeerHuman(Peer).Name;
    end;
  end;
  CutTurn := Galaxy.CurrentTurn;
  if Names = '' then
    Exit;
  Inc(CutDays);
  LogGameMessage(gllInfo, 'net', WideFormat('The turn time of day %d is up; the day does not wait for %s',
      [CutTurn, Names]));
  PublishTurnStatus;
end;

// Host: a client takes back the orders it sent for the day (checklist p4-ui), possible until
// the day starts and while the time is not up.
procedure HostWithdraw(Peer: TCoopPeer; Payload: TBufEC);
var
  Turn, ForTurn: Integer;
  Human: TPlayer;
  Taken: Boolean;
  Why: UnicodeString;
  Reply: TBufEC;
begin
  Turn := Payload.GetInt32;
  Human := PeerHuman(Peer);
  if Human = nil then
    Exit;
  Taken := False;
  // Orders of a copy of an older day count for a later one (HostOrders).
  ForTurn := Turn;
  if (Peer.OrdersTurn >= 0) and (Peer.OrdersFrom = Turn) then
    ForTurn := Peer.OrdersTurn;
  if ForTurn < Galaxy.CurrentTurn then
    Why := WideFormat('the host is on day %d', [Galaxy.CurrentTurn])
  else if DayStartedTurn = ForTurn then
    Why := 'the day has started'
  else if TurnTimeUp then
    Why := 'the turn time is up'
  else
  begin
    Taken := True;
    if Peer.OrdersTurn = ForTurn then
    begin
      Peer.OrdersTurn := -1;
      FreeAndNil(Peer.Orders);
    end;
  end;
  Reply := TBufEC.Create;
  try
    Reply.AddInt32(Turn);
    Reply.AddByte(Ord(Taken));
    Peer.Send(cmWithdrawn, Reply);
  finally
    Reply.Free;
  end;
  if Taken then
  begin
    Inc(Withdrawals);
    LogGameMessage(gllInfo, 'net', WideFormat('%s takes back the orders for day %d', [Human.Name, Turn]));
    PublishTurnStatus;
  end
  else
    LogGameMessage(gllInfo, 'net', WideFormat('%s cannot take back the orders for day %d: %s', [Human.Name, Turn, Why]));
end;

{ chat (checklist p4-chat) }

const
  ChatKeepLines = 50;
  ChatShowMs = 12000;    // a new line stays on the game screen this long
  ChatWaitMs = 60000;    // and in the dialog that waits for orders
  ChatShowLines = 5;

type
  TChatLine = record
    Text: UnicodeString;
    Tick: QWord;
  end;

var
  ChatLines: array of TChatLine;
  ChatsShown, ChatsSent: Integer;

function CleanChatText(const Text: UnicodeString): UnicodeString;
var
  I: Integer;
begin
  Result := Text;
  for I := 1 to Length(Result) do
    if Result[I] < ' ' then
      Result[I] := ' ';
  Result := Trim(Result);
  if Length(Result) > CoopChatMaxLength then
    SetLength(Result, CoopChatMaxLength);
end;

procedure AddChatLine(const Text: UnicodeString);
begin
  if Length(ChatLines) >= ChatKeepLines then
    Delete(ChatLines, 0, 1);
  SetLength(ChatLines, Length(ChatLines) + 1);
  ChatLines[High(ChatLines)].Text := Text;
  ChatLines[High(ChatLines)].Tick := GetTickCount64;
  Inc(ChatsShown);
  LogGameMessage(gllInfo, 'chat', Text);
end;

// The last ChatShowLines lines not older than MaxAgeMs, oldest first.
function RecentChatText(MaxAgeMs: Integer): UnicodeString;
var
  I, First: Integer;
  Now: QWord;
begin
  Result := '';
  Now := GetTickCount64;
  First := Length(ChatLines) - ChatShowLines;
  if First < 0 then
    First := 0;
  for I := First to High(ChatLines) do
    if Now - ChatLines[I].Tick < QWord(MaxAgeMs) then
    begin
      if Result <> '' then
        Result := Result + #13#10;
      Result := Result + ChatLines[I].Text;
    end;
end;

function ChatSpeaker(Index: Integer; const Fallback: UnicodeString): UnicodeString;
begin
  Result := Fallback;
  if (Galaxy <> nil) and (Index >= 0) and (Index < Galaxy.HumanPlayers.Count) then
    Result := TPlayer(Galaxy.HumanPlayers[Index]).Name
  // A room with no galaxy yet: its places' names.
  else if (Galaxy = nil) and MenuRoom and (Index >= 0) and (Index < MaxHumanPlayers) and (RoomChoices[Index].Name <> '') then
    Result := RoomChoices[Index].Name;
  if Result = '' then
    Result := LocalizedText('Coop.Ranger') + ' ' + IntToStr(Index + 1);
end;

// Host: a line of human Speaker goes to every client and into the host's own chat.
procedure HostBroadcastChat(Speaker: Integer; const Name, Text: UnicodeString);
var
  Payload: TBufEC;
  I: Integer;
begin
  Payload := TBufEC.Create;
  try
    Payload.AddByte(Speaker);
    Payload.AddWideStringZ(Name);
    Payload.AddWideStringZ(Text);
    for I := 0 to Peers.Count - 1 do
      if TCoopPeer(Peers[I]).Welcomed then
        TCoopPeer(Peers[I]).Send(cmChat, Payload);
  finally
    Payload.Free;
  end;
  AddChatLine(Name + ': ' + Text);
end;

procedure HostChat(Peer: TCoopPeer; Payload: TBufEC);
var
  Text: UnicodeString;
begin
  if not Peer.Welcomed then
    Exit;
  Text := CleanChatText(Payload.ReadWideString);
  // A server takes "/..." as its administrator's command (p8-admin), never as chat.
  if CoopServerMode and (Copy(Text, 1, 1) = '/') then
    HostAdminCommand(Peer, Text)
  else if Text <> '' then
    HostBroadcastChat(Peer.Slot, ChatSpeaker(Peer.Slot, Peer.PlayerName), Text);
end;

procedure ClientChat(Payload: TBufEC);
var
  Name, Text: UnicodeString;
begin
  Payload.GetByte;
  Name := Payload.ReadWideString;
  Text := CleanChatText(Payload.ReadWideString);
  if Text <> '' then
    AddChatLine(Name + ': ' + Text);
end;

function CoopChatAvailable: Boolean;
begin
  Result := Started and (Galaxy <> nil) and ((CoopRole = crHost) or ((Server <> nil) and (Slot >= 0)));
end;

function CoopRoomChatAvailable: Boolean;
begin
  Result := Started and MenuRoom and ((CoopRole = crHost) or ((Server <> nil) and (Slot >= 0)));
end;

procedure CoopClearChat;
begin
  if Length(ChatLines) > 0 then
    LogGameMessage(gllInfo, 'chat', Format('The room''s %d chat lines cleared: the game begins', [Length(ChatLines)]));
  ChatLines := nil;
end;

{ the players' table (p9-chat) }

const
  PingsEveryMs = 2000;
  LinkPlaying = 1;   // a guest (or the host's own ranger) plays the slot now
  LinkHost = 2;      // the host's own ranger

var
  // Client: the host's last cmPings; host: what it sent. Ping -1: not known.
  SlotLinks: array[0..MaxHumanPlayers - 1] of Byte;
  SlotPings: array[0..MaxHumanPlayers - 1] of SmallInt;
  PingsSentAt: QWord = 0;
  PingsTaken: Integer = 0;

function SlotPeer(Index: Integer): TCoopPeer;
var
  I: Integer;
begin
  Result := nil;
  if Peers = nil then Exit;
  for I := 0 to Peers.Count - 1 do
    if TCoopPeer(Peers[I]).Welcomed and not TCoopPeer(Peers[I]).IsClosed and (TCoopPeer(Peers[I]).Slot = Index) then
      Exit(TCoopPeer(Peers[I]));
end;

procedure HostMeasureLinks;
var
  I: Integer;
  Peer: TCoopPeer;
begin
  FillChar(SlotLinks, SizeOf(SlotLinks), 0);
  for I := 0 to MaxHumanPlayers - 1 do
  begin
    SlotPings[I] := -1;
    if (I = 0) and not CoopServerMode then
    begin
      SlotLinks[I] := LinkPlaying or LinkHost;
      SlotPings[I] := 0;
      Continue;
    end;
    Peer := SlotPeer(I);
    if Peer <> nil then
    begin
      SlotLinks[I] := LinkPlaying;
      SlotPings[I] := Min(Peer.RoundTripMs, 30000);
    end;
  end;
end;

// Host: every few seconds each slot's link and round trip goes to every guest (cmPings: u8 count,
// then per slot u8 flags (1 played now, 2 the host's own ranger), i16 round trip ms, -1 unknown).
procedure HostSendPings;
var
  I: Integer;
  Payload: TBufEC;
begin
  if (Galaxy = nil) or (GetTickCount64 - PingsSentAt < PingsEveryMs) then Exit;
  PingsSentAt := GetTickCount64;
  HostMeasureLinks;
  Payload := TBufEC.Create;
  try
    Payload.AddByte(MaxHumanPlayers);
    for I := 0 to MaxHumanPlayers - 1 do
    begin
      Payload.AddByte(SlotLinks[I]);
      Payload.AddWord(Word(SlotPings[I]));
    end;
    for I := 0 to Peers.Count - 1 do
      if TCoopPeer(Peers[I]).Welcomed then TCoopPeer(Peers[I]).Send(cmPings, Payload);
  finally
    Payload.Free;
  end;
end;

procedure ClientPings(Payload: TBufEC);
var
  I, Count: Integer;
  Link: Byte;
  Ping: SmallInt;
begin
  Count := Payload.GetByte;
  FillChar(SlotLinks, SizeOf(SlotLinks), 0);
  for I := 0 to MaxHumanPlayers - 1 do
    SlotPings[I] := -1;
  for I := 0 to Count - 1 do
  begin
    Link := Payload.GetByte;
    Ping := SmallInt(Payload.GetWord);
    if I < MaxHumanPlayers then
    begin
      SlotLinks[I] := Link;
      SlotPings[I] := Ping;
    end;
  end;
  Inc(PingsTaken);
end;

function OwnRoundTrip: Integer;
var
  I: Integer;
begin
  Result := -1;
  if (CoopRole = crClient) and (Server <> nil) then
    Result := Server.RoundTripMs
  else if (CoopRole = crHost) and (Peers <> nil) then
    for I := 0 to Peers.Count - 1 do
      if TCoopPeer(Peers[I]).Welcomed and (TCoopPeer(Peers[I]).RoundTripMs >= 0) then
        Exit(TCoopPeer(Peers[I]).RoundTripMs);
end;

function CoopPlayerRows: TCoopPlayerRows;
var
  I, Ping, OwnSlot: Integer;
  Human: TPlayer;
  Missing: Byte;
  Link: Byte;
begin
  Result := nil;
  if Galaxy = nil then Exit;
  if CoopRole = crHost then
    HostMeasureLinks;
  OwnSlot := Slot;
  if (CoopRole = crHost) and not CoopServerMode then
    OwnSlot := 0;
  Missing := 0;
  if StatusTurn = Galaxy.CurrentTurn then
    Missing := MissingMask;
  if (CoopRole = crClient) and (SubmittedTurn = StatusTurn) and (Slot >= 0) then
    Missing := Missing and not (1 shl Slot);
  SetLength(Result, Min(Galaxy.HumanPlayers.Count, MaxHumanPlayers));
  for I := 0 to High(Result) do
  begin
    Human := TPlayer(Galaxy.HumanPlayers[I]);
    Result[I].Name := Human.Name;
    Result[I].Race := LocalizedText('FormGameSet2.Common.' + OwnerInfo[RaceToOwner(Human.PilotRace)].InternalName);
    Result[I].Portrait := 'GI,' + Human.GetCaptainPortraitResourceBase + 'i';
    Result[I].Own := I = OwnSlot;
    Link := SlotLinks[I];
    Ping := SlotPings[I];
    if (CoopRole = crClient) and (I = Slot) then
    begin
      Link := Link or LinkPlaying;
      Ping := OwnRoundTrip;
    end;
    if Human.CoopEnded then
      Result[I].State := LocalizedText('Coop.PlaceEnded')
    else if Link and LinkPlaying = 0 then
    begin
      if OfflineMask and (1 shl I) <> 0 then
        Result[I].State := LocalizedText('Coop.TableOffline')
      else
        Result[I].State := LocalizedText('Coop.TableFree');
    end
    else if ParkedMask and (1 shl I) <> 0 then
      Result[I].State := LocalizedText('Coop.TableMinigame')
    else if Missing and (1 shl I) <> 0 then
      Result[I].State := LocalizedText('Coop.TableOrders')
    else
      Result[I].State := LocalizedText('Coop.TableReady');
    if Link and LinkHost <> 0 then
      Result[I].Link := LocalizedText('Coop.TableHost')
    else if (Link and LinkPlaying <> 0) and (Ping >= 0) then
      Result[I].Link := WideFormat(LocalizedText('Coop.TablePing'), [Ping])
    else if Link and LinkPlaying <> 0 then
      Result[I].Link := LocalizedText('Coop.TableLinked')
    else
      Result[I].Link := '';
  end;
end;

const
  // What a slot's ranger does (cmTurnStatus).
  saNone = 0;
  saFlies = 1;
  saNoOrder = 2;
  saPlanet = 3;
  saStation = 4;
  saHyperspace = 5;
  saCapsule = 6;
  saTalk = 7;

function HumanActivity(Human: TPlayer; out Place: UnicodeString): Byte;
begin
  Place := '';
  if IsHumanInCapsule(Human) then
    Result := saCapsule
  else if Human.InHyperspace then
    Result := saHyperspace
  else if Length(Human.CoopHails) > 0 then
    Result := saTalk
  else if Human.CurrentPlanet <> nil then
  begin
    Result := saPlanet;
    Place := Human.CurrentPlanet.Name;
  end
  else if Human.DockedTo <> nil then
  begin
    Result := saStation;
    Place := Human.DockedTo.GetFullName(' ');
  end
  else if (Human.Order = soNone) and (Human.FollowTarget = nil) then
    Result := saNoOrder
  else
    Result := saFlies;
end;

// Whose orders keep the day of this copy, whose own part of it is over (a guest's film too: until then
// everybody's orders are still to come). The others' change every day for a moment: only after AwaitedMs.
function AwaitedMask: Byte;
const
  AwaitedMs = 400;
var
  Stands: Boolean;
begin
  Result := 0;
  if (Galaxy = nil) or (StatusTurn <> Galaxy.CurrentTurn) or ClockPaused then
    Stands := False
  else if CoopIsOrderWait(GetInnermostScreenLoop) then
    Stands := True
  else
    Stands := (CurrentScreenId = screenStarMap) and StarMapScreen.StandsForDay;
  if not Stands then
  begin
    AwaitedSince := 0;
    // The day waits for this copy's player alone.
    if (Galaxy <> nil) and (StatusTurn = Galaxy.CurrentTurn) and not ClockPaused and (Slot >= 0)
        and (MissingMask = 1 shl Slot) and not CoopOrdersOut and (GetPlayer <> nil) and not DockedApart(GetPlayer)
        and ((CurrentScreenId <> screenStarMap) or (StarMapScreen.Mode = smmOrders)) then
      Result := MissingMask;
    Exit;
  end;
  if AwaitedSince = 0 then
    AwaitedSince := GetTickCount64;
  if GetTickCount64 - AwaitedSince < AwaitedMs then
    Exit;
  Result := MissingMask;
  if (CoopRole = crClient) and (Slot >= 0) then
    Result := Result and not (1 shl Slot);
end;

function CoopFaces: TCoopFaces;
var
  I, J, OwnSlot: Integer;
  Human: TPlayer;
  Awaited, Link, Activity: Byte;
  Place: UnicodeString;

  procedure Line(const Text: UnicodeString);
  begin
    if Result[I].Text <> '' then
      Result[I].Text := Result[I].Text + #13#10;
    Result[I].Text := Result[I].Text + Text;
  end;

  procedure Placed(const Key: UnicodeString);
  begin
    Line(UnicodeStringReplace(LocalizedText(Key), '<Place>', Place, []));
  end;

begin
  Result := nil;
  if Galaxy = nil then
    Exit;
  OwnSlot := Slot;
  if CoopRole = crHost then
    OwnSlot := 0;
  Awaited := AwaitedMask;
  SetLength(Result, Min(Galaxy.HumanPlayers.Count, MaxHumanPlayers));
  for I := 0 to High(Result) do
  begin
    Human := TPlayer(Galaxy.HumanPlayers[I]);
    Result[I].Name := Human.Name;
    Result[I].Picture := 'GI,' + Human.GetCaptainPortraitResourceBase + 'i';
    Result[I].Ring := cfrGoes;
    Link := SlotLinks[I];
    if I = OwnSlot then
    begin
      Link := Link or LinkPlaying;
      Activity := HumanActivity(Human, Place);
    end
    else
    begin
      Activity := SlotActivity[I];
      Place := SlotPlace[I];
    end;
    if Human.CoopEnded then
    begin
      Result[I].Ring := cfrFree;
      Line(LocalizedText('Coop.PlaceEnded'));
      Continue;
    end;
    if (OfflineMask and (1 shl I) <> 0) and (I <> OwnSlot) then
    begin
      Result[I].Ring := cfrFree;
      Line(LocalizedText('Coop.TableOffline'));
      Continue;
    end;
    if Link and LinkPlaying = 0 then
    begin
      Result[I].Ring := cfrFree;
      Line(LocalizedText('Coop.TableFree'));
      Continue;
    end;
    if ParkedMask and (1 shl I) <> 0 then
    begin
      Result[I].Ring := cfrAway;
      Line(LocalizedText('Coop.TableMinigame'));
    end
    else
      case Activity of
        saFlies: Line(LocalizedText('Coop.FaceFlies'));
        saNoOrder:
          begin
            Line(LocalizedText('Coop.FaceNoOrder'));
            Result[I].Badge := cfbNoOrder;
          end;
        saPlanet:
          begin
            Placed('Coop.FacePlanet');
            Result[I].Ring := cfrSafe;
          end;
        saStation:
          begin
            Placed('Coop.FaceStation');
            Result[I].Ring := cfrSafe;
          end;
        saHyperspace: Line(LocalizedText('Coop.FaceHyperspace'));
        saCapsule:
          begin
            Line(LocalizedText('Coop.FaceCapsule'));
            Result[I].Ring := cfrAway;
          end;
        saTalk:
          begin
            Line(LocalizedText('Coop.FaceTalk'));
            Result[I].Ring := cfrAway;
          end;
      end;
    if Awaited and (1 shl I) <> 0 then
    begin
      Result[I].Ring := cfrAwaited;
      if I = OwnSlot then
        Line(LocalizedText('Coop.FaceAwaitsYou'))
      else
        Line(LocalizedText('Coop.FaceAwaited'));
    end;
    if not CoopClockPaused then
      Continue;
    if AutoPauseTurn < 0 then
    begin
      if PausedBy = I then
      begin
        Result[I].Badge := cfbPause;
        Result[I].Ring := cfrPause;
        Line(LocalizedText('Coop.FacePause'));
      end;
    end
    else
      for J := 0 to High(Alerts) do
        if Alerts[J].Slot = I then
        begin
          Result[I].Badge := cfbPause;
          Result[I].Ring := cfrPause;
          Line(LocalizedText('Coop.ClockPaused') + ': ' + AlertReason(Alerts[J]));
        end;
  end;
end;

procedure CoopSendChat(const Text: UnicodeString);
var
  Clean: UnicodeString;
  Payload: TBufEC;
begin
  Clean := CleanChatText(Text);
  if (Clean = '') or not (CoopChatAvailable or CoopRoomChatAvailable) then
    Exit;
  Inc(ChatsSent);
  if CoopRole = crHost then
    HostBroadcastChat(0, ChatSpeaker(0, ''), Clean)
  else
  begin
    Payload := TBufEC.Create;
    try
      Payload.AddWideStringZ(Clean);
      Server.Send(cmChat, Payload);
    finally
      Payload.Free;
    end;
  end;
end;

function CoopChatCount: Integer;
begin
  Result := Length(ChatLines);
end;

function CoopChatLine(Index: Integer): UnicodeString;
begin
  Result := ChatLines[Index].Text;
end;

function CoopChatTotal: Integer;
begin
  Result := ChatsShown;
end;

{ server administrator (checklist p8-admin) }

// The server's administrator types commands in the chat: /save <name>, /load <name>, /saves,
// /timer <seconds>, /kick <ranger or number>, /stop, /help. A server takes a chat line that starts
// with "/" as a command, never as chat; only an administrator's (HostHello, Peer.Admin) is done.
// A save is made at the server's orders or while it waits for orders (its snapshot of the day is
// made there the same way); a load only at its orders, after the day it computes (a long flight of
// its active human stops for it, CoopServerHoldTravel). What the commands did comes back to the
// guests as cmAdminReply (u8 code, text), shown in their own language.

var
  AdminSaveName: UnicodeString = '';
  AdminLoadName: UnicodeString = '';
  AdminStopAsked: Boolean = False;
  AdminStopSent: Boolean = False;
  AdminStopAt: QWord = 0;
  AdminCommands, AdminDenied, AdminSaves, AdminLoads, AdminKicks: Integer;
  // Guest: replies shown, the last one's code; the session ended by the server (kicked, stopped).
  AdminReplies, LastAdminReply: Integer;
  SessionEndText: UnicodeString = '';
  NotifySessionEnded: Boolean = False;
  SessionsEnded: Integer;
  ServerLoadAnnounced: Boolean = False;

// Peer nil: every guest in the game.
procedure SendAdminReply(Peer: TCoopPeer; Code: Byte; const Text: UnicodeString);
var
  Payload: TBufEC;
  I: Integer;
begin
  LogGameMessage(gllInfo, 'net', WideFormat('Server command reply %d: %s', [Code, Text]));
  Payload := TBufEC.Create;
  try
    Payload.AddByte(Code);
    Payload.AddWideStringZ(Text);
    if Peer <> nil then
      Peer.Send(cmAdminReply, Payload)
    else
      for I := 0 to Peers.Count - 1 do
        if TCoopPeer(Peers[I]).Welcomed then
          TCoopPeer(Peers[I]).Send(cmAdminReply, Payload);
  finally
    Payload.Free;
  end;
end;

function AdminSaveFolder: WideString;
begin
  if AdminSaveDir <> '' then
    Result := AdminSaveDir
  else
    Result := GetGameUserDirectory + 'Save\';
  // The player's profile has no Save folder until its first save (p8-launch: --coop-save-dir).
  ForceDirectories(NativeGamePath(Result));
end;

function AdminSavePath(const Name: UnicodeString): WideString;
begin
  Result := AdminSaveFolder + WideString(Name) + '.sav';
end;

// A save's name as a file name: no path, no characters a file name cannot have.
function ValidAdminSaveName(const Name: UnicodeString): Boolean;
var
  I: Integer;
begin
  Result := (Name <> '') and (Length(Name) <= 40) and (Name[1] <> '.') and (Name[Length(Name)] <> '.');
  if Result then
    for I := 1 to Length(Name) do
      if (Name[I] < ' ') or (Pos(Name[I], '\/:*?"<>|') > 0) then
        Exit(False);
end;

// The server's saves, newest first, at most Count names.
function AdminSaveList(Count: Integer): UnicodeString;
var
  Found: TUnicodeSearchRec;
  Names: TStringList;
  I: Integer;
begin
  Result := '';
  Names := TStringList.Create;
  try
    if FindFirst(NativeGamePath(AdminSaveFolder + '*.sav'), faAnyFile, Found) = 0 then
    try
      repeat
        Names.Add(UTF8Encode(UnicodeString(Format('%.12d', [Found.Time])) + #9 + ChangeFileExt(Found.Name, '')));
      until FindNext(Found) <> 0;
    finally
      FindClose(Found);
    end;
    Names.Sort;
    for I := Names.Count - 1 downto Max(0, Names.Count - Count) do
    begin
      if Result <> '' then
        Result := Result + ', ';
      Result := Result + UTF8Decode(Copy(Names[I], Pos(#9, Names[I]) + 1, MaxInt));
    end;
  finally
    Names.Free;
  end;
end;

// The guest Text names: its ranger's name or its number ("2" for slot 1).
function AdminFindGuest(const Text: UnicodeString): TCoopPeer;
var
  I: Integer;
  Peer: TCoopPeer;
begin
  Result := nil;
  for I := 0 to Peers.Count - 1 do
  begin
    Peer := TCoopPeer(Peers[I]);
    if Peer.Welcomed and (WideSameText(ChatSpeaker(Peer.Slot, Peer.PlayerName), Text)
        or (Text = UnicodeString(IntToStr(Peer.Slot + 1)))) then
      Exit(Peer);
  end;
end;

procedure AdminKick(Peer, Target: TCoopPeer);
var
  Name: UnicodeString;
begin
  Name := ChatSpeaker(Target.Slot, Target.PlayerName);
  SendReject(Target, RejectKicked, 'removed by the server''s administrator');
  Target.DropAt := GetTickCount64 + AdminDropMs;
  // From now the server waits for nothing of it: its ranger stays, as a guest's that left.
  Target.Welcomed := False;
  Inc(AdminKicks);
  LogGameMessage(gllInfo, 'net', WideFormat('Server: %s (slot %d) removed by the administrator',
      [Name, Target.Slot]));
  if MenuRoom and (ContinueRoom or not RoomLocked) then
  begin
    if not ContinueRoom then
      ClearRoomPlace(Target.Slot);
    RoomReady[Target.Slot] := False;
    PublishRoster;
  end;
  if not IsTurnCalculationRunning then
    PublishTurnStatus(True);
  SendAdminReply(nil, arKicked, Name);
end;

procedure HostAdminCommand(Peer: TCoopPeer; const Text: UnicodeString);
var
  Command, Argument: UnicodeString;
  Space, Seconds: Integer;
  Target: TCoopPeer;
begin
  Inc(AdminCommands);
  Space := Pos(' ', Text);
  if Space = 0 then
    Space := Length(Text) + 1;
  Command := WideLowerCase(Copy(Text, 2, Space - 2));
  Argument := Trim(Copy(Text, Space + 1, MaxInt));
  LogGameMessage(gllInfo, 'net', WideFormat('Server command from slot %d%s: %s',
      [Peer.Slot, AdminMark(Peer.Admin, ' (administrator)'), Text]));
  if not Peer.Admin then
  begin
    Inc(AdminDenied);
    SendAdminReply(Peer, arDenied, '');
    Exit;
  end;
  if Command = 'help' then
    SendAdminReply(Peer, arHelp, '')
  else if (Command = 'save') or (Command = 'load') then
  begin
    if (Command = 'save') and (Argument = '') and (Galaxy <> nil) then
      Argument := UnicodeString(Format('server-%d', [Galaxy.CurrentTurn]));
    if not ValidAdminSaveName(Argument) then
      SendAdminReply(Peer, arBadName, Argument)
    else if (AdminSaveName <> '') or (AdminLoadName <> '') or AdminStopAsked or (Galaxy = nil) then
      SendAdminReply(Peer, arBusy, '')
    else if Command = 'save' then
      AdminSaveName := Argument
    else if not FileExists(NativeGamePath(AdminSavePath(Argument))) then
      SendAdminReply(Peer, arNoSave, Argument)
    else
    begin
      AdminLoadName := Argument;
      CoopServerHoldTravel := True;
      if (WaitParent <> nil) or IsTurnCalculationRunning or not OrdersAtRest then
        SendAdminReply(Peer, arLoadLater, Argument);
    end;
  end
  else if Command = 'saves' then
  begin
    Argument := AdminSaveList(10);
    if Argument = '' then
      SendAdminReply(Peer, arNoSaves, '')
    else
      SendAdminReply(Peer, arSaves, Argument);
  end
  else if Command = 'timer' then
  begin
    Seconds := StrToIntDef(string(Argument), -1);
    if (Seconds < 0) or (Seconds > 3600) then
      SendAdminReply(Peer, arHelp, '')
    else
    begin
      CoopTurnTimerSeconds := Seconds;
      // The day under way: no timer, or a fresh one of the new length.
      if Seconds = 0 then
        TimerTurn := -1
      else if (Galaxy <> nil) and (TimerTurn = Galaxy.CurrentTurn) then
        TimerDeadline := ClockNow + QWord(Seconds) * 1000;
      LogGameMessage(gllInfo, 'net', Format('Server: turn timer set to %d s', [Seconds]));
      if not IsTurnCalculationRunning then
        PublishTurnStatus(True);
      SendAdminReply(nil, arTimer, UnicodeString(IntToStr(Seconds)));
    end;
  end
  else if Command = 'kick' then
  begin
    Target := AdminFindGuest(Argument);
    if Target = nil then
      SendAdminReply(Peer, arNoPlayer, Argument)
    else if Target = Peer then
      SendAdminReply(Peer, arKickSelf, '')
    else
      AdminKick(Peer, Target);
  end
  else if Command = 'stop' then
  begin
    if not AdminStopAsked then
    begin
      AdminStopAsked := True;
      SendAdminReply(nil, arStopping, '');
    end;
  end
  else
    SendAdminReply(Peer, arUnknown, '/' + Command);
end;

// Server (p13-autosave): the game saves itself on the first day of each month, as auto-<month>: a year of
// them, each written over a year later. The lobby's "Load game" lists them with the other saves.
var
  AutoSaveMonth: Integer = -1;
  AutoSaves: Integer = 0;

procedure MonthlySave;
var
  Year, Month, Day: Word;
  Name: UnicodeString;
begin
  DecodeDate(Galaxy.TurnToDateTime(Galaxy.CurrentTurn), Year, Month, Day);
  if AutoSaveMonth < 0 then
    AutoSaveMonth := Month;
  if (AutoSaveMonth = Month) or Galaxy.CoopGameOver then
    Exit;
  AutoSaveMonth := Month;
  Name := UnicodeString(Format('auto-%.2d', [Month]));
  SaveManagerReturnScreenId := CurrentScreenId;
  if SaveGameToFile(AdminSavePath(Name), WideString(Name)) then
  begin
    Inc(AutoSaves);
    LogGameMessage(gllInfo, 'net', WideFormat('Server: a new month, saved day %d as %s', [Galaxy.CurrentTurn, Name]));
  end
  else
    LogGameMessage(gllWarning, 'net', WideFormat('Server: day %d could not be saved as %s', [Galaxy.CurrentTurn, Name]));
end;

// Server: the administrator's save, load and stop when the server can do them. InWait: the server
// waits for the guests' orders of a day it has published (WaitForOrders); only a save and a stop
// are done there. True when a load closed the screen.
function RunAdminActions(InWait: Boolean): Boolean;
var
  Name: UnicodeString;
begin
  Result := False;
  if not CoopServerMode or (CoopRole <> crHost) or not Started then
    Exit;
  if (Galaxy = nil) or IsTurnCalculationRunning or (GetCurrentThreadId <> MainThreadID) or MemorySnapshotActive then
    Exit;
  if InWait and not (AwaitingOrders and (PublishedTurn = Galaxy.CurrentTurn)) then
    Exit;
  if not InWait and not OrdersAtRest then
    Exit;
  if PublishedTurn = Galaxy.CurrentTurn then
    MonthlySave;
  if AdminSaveName <> '' then
  begin
    Name := AdminSaveName;
    AdminSaveName := '';
    SaveManagerReturnScreenId := CurrentScreenId;
    if SaveGameToFile(AdminSavePath(Name), WideString(Name)) then
    begin
      Inc(AdminSaves);
      LogGameMessage(gllInfo, 'net', WideFormat('Server: saved day %d as %s', [Galaxy.CurrentTurn, Name]));
      SendAdminReply(nil, arSaved, Name);
    end
    else
      SendAdminReply(nil, arSaveFailed, Name);
  end;
  if (AdminLoadName <> '') and not InWait and not AdminStopAsked then
  begin
    Name := AdminLoadName;
    AdminLoadName := '';
    CoopServerHoldTravel := False;
    Inc(AdminLoads);
    AutoSaveMonth := -1;
    LogGameMessage(gllInfo, 'net', WideFormat('Server: the administrator loads %s', [Name]));
    // The guests hear it before the server's room closes; they come back by name (p8-slots).
    SendAdminReply(nil, arLoading, Name);
    PendingLoadFileName := AdminSavePath(Name);
    RequestedScreenId := screenGameLoad;
    TMessageLoopGI(RegisteredScreens[CurrentScreenId]).RequestClose(1);
    Result := True;
  end;
end;

// Server, each tick: a stop asked for tells every guest at once (wherever the server is); once the
// guests told to go have gone (or AdminDropMs passed), a stopped server ends; an autotest's server
// stays for its script to end it.
procedure AdminDropTick;
var
  I: Integer;
  Peer: TCoopPeer;
  Left: Boolean;
begin
  if AdminStopAsked and not AdminStopSent then
  begin
    AdminStopSent := True;
    AdminStopAt := GetTickCount64 + AdminDropMs;
    LogGameMessage(gllInfo, 'net', 'Server: the administrator ends the game');
    for I := 0 to Peers.Count - 1 do
    begin
      Peer := TCoopPeer(Peers[I]);
      if Peer.Welcomed then
      begin
        SendReject(Peer, RejectStopped, 'the server''s administrator ended the game');
        Peer.DropAt := AdminStopAt;
        Peer.Welcomed := False;
      end;
    end;
  end;
  Left := False;
  for I := 0 to Peers.Count - 1 do
  begin
    Peer := TCoopPeer(Peers[I]);
    if (Peer.DropAt <> 0) and (GetTickCount64 >= Peer.DropAt) and not Peer.IsClosed then
      Peer.Close;
    if not Peer.IsClosed then
      Left := True;
  end;
  if AdminStopSent and (AdminStopAt <> 0) and (not Left or (GetTickCount64 >= AdminStopAt)) then
  begin
    AdminStopAt := 0;
    LogGameMessage(gllInfo, 'net', 'Server: the game is over, the guests are gone');
    if not CoopAutotestRequested then
    begin
      ExitScreenLoop := True;
      PostGameMessage(WM_CLOSE, 0, 0);
    end;
  end;
end;

// p8-launch: a server a lobby started ends by itself once it has had no guest for OwnerIdleMs
// (none came, or all left: a player whose game crashed has that long to come back).
procedure OwnerIdleTick;
var
  I: Integer;
  Any: Boolean;
begin
  if (OwnerPid = 0) or OwnerIdleDone then
    Exit;
  Any := False;
  for I := 0 to Peers.Count - 1 do
    if TCoopPeer(Peers[I]).Welcomed and not TCoopPeer(Peers[I]).IsClosed then
      Any := True;
  if Any or (OwnerGuestSeenAt = 0) then
    OwnerGuestSeenAt := GetTickCount64
  else if GetTickCount64 - OwnerGuestSeenAt >= OwnerIdleMs then
  begin
    OwnerIdleDone := True;
    LogGameMessage(gllInfo, 'net', Format('Server: no guest for %d s, it ends (started by process %d)',
        [OwnerIdleMs div 1000, OwnerPid]));
    ExitScreenLoop := True;
    PostGameMessage(WM_CLOSE, 0, 0);
  end;
end;

// p8-launch: the administrator makes the full room's campaign with its galaxy's settings: they
// become the server's newgame.txt, and its main menu opens the new game screen (Tick).
procedure HostServerStart(Peer: TCoopPeer; Payload: TBufEC);
var
  I: Integer;
  Size: Cardinal;
  Bytes: TBytes;
  Stream: TFileStream;
  FileName: WideString;
begin
  if not Peer.Welcomed then
    Exit;
  Size := Payload.GetUInt32;
  if Size > 1024 * 1024 then
    raise Exception.Create('invalid new game settings');
  SetLength(Bytes, Size);
  if Size > 0 then
    Payload.ReadBytes(@Bytes[0], Size);
  if not CoopServerMode or not Peer.Admin then
  begin
    SendAdminReply(Peer, arDenied, '');
    Exit;
  end;
  // p9-continue: a save's room that has not begun starts: every guest in it gets the galaxy, the
  // rangers nobody took wait as a guest's that left (no day waits for them).
  if SaveRoomOpen then
  begin
    if (Galaxy = nil) or not CoopRoomFull then
    begin
      LogGameMessage(gllWarning, 'net', Format('Peer %d starts the saved game, but the room is not ready for it', [Peer.Id]));
      SendAdminReply(Peer, arBusy, '');
      Exit;
    end;
    SaveRoomOpen := False;
    RoomLocked := True;
    GuestWait := False;
    CoopClearChat;
    for I := 0 to Peers.Count - 1 do
      if TCoopPeer(Peers[I]).Welcomed then
        TCoopPeer(Peers[I]).NeedsSnapshot := True;
    LogGameMessage(gllInfo, 'net', WideFormat('Server: the administrator (peer %d) starts the saved game %s of day %d',
        [Peer.Id, SaveTitle, Galaxy.CurrentTurn]));
    PublishRoster;
    Exit;
  end;
  if (Galaxy <> nil) or not MenuRoom or ContinueRoom or RoomLocked or ServerStartAsked or not CoopRoomFull then
  begin
    LogGameMessage(gllWarning, 'net', Format('Peer %d asks for the campaign, but the room is not ready for it', [Peer.Id]));
    SendAdminReply(Peer, arBusy, '');
    Exit;
  end;
  FileName := GetGameUserDirectory + 'newgame.txt';
  if Size > 0 then
  begin
    Stream := TFileStream.Create(UTF8Encode(NativeGamePath(FileName)), fmCreate);
    try
      Stream.WriteBuffer(Bytes[0], Size);
    finally
      Stream.Free;
    end;
    NewGameSettingsConfig.Clear;
    NewGameSettingsConfig.LoadFromTextFileWithEncodingProbe(PWideChar(FileName), True);
  end;
  // p9-settings: the galaxy is the room's as everyone saw it, whatever the file says; its new game
  // screen opens on it.
  WriteCoopRules(RoomRules);
  NewGameSettingsConfig.SaveTextFile(PWideChar(FileName), True, False);
  CoopNewCapsuleDays := RoomRules[CoopRuleCapsuleDays];
  CoopNewCapsuleFeePercent := RoomRules[CoopRuleCapsuleFee];
  CoopNewCapsuleCallFactor := RoomRules[CoopRuleCapsuleCall];
  LogGameMessage(gllInfo, 'net', Format('Server: the campaign''s settings: difficulty %d%%, advanced adjustment %d, capsule %d days, fee %d%%, call x%d',
      [CoopRulesDifficultyPercent(RoomRules), RoomRules[CoopRuleCustom], CoopNewCapsuleDays, CoopNewCapsuleFeePercent,
      CoopNewCapsuleCallFactor]));
  ServerStartAsked := True;
  LogGameMessage(gllInfo, 'net', Format('Server: the administrator (peer %d) makes the campaign, settings %d bytes',
      [Peer.Id, Size]));
end;

procedure CoopSendServerStart;
var
  Payload: TBufEC;
  Stream: TFileStream;
  FileName: WideString;
  Bytes: TBytes;
begin
  if (CoopRole <> crClient) or (Server = nil) then
    Exit;
  FileName := GetGameUserDirectory + 'newgame.txt';
  SetLength(Bytes, 0);
  if FileExists(NativeGamePath(FileName)) then
  begin
    Stream := TFileStream.Create(UTF8Encode(NativeGamePath(FileName)), fmOpenRead or fmShareDenyNone);
    try
      SetLength(Bytes, Stream.Size);
      if Length(Bytes) > 0 then
        Stream.ReadBuffer(Bytes[0], Length(Bytes));
    finally
      Stream.Free;
    end;
  end;
  Payload := TBufEC.Create;
  try
    Payload.AddDWord(Length(Bytes));
    if Length(Bytes) > 0 then
      Payload.AddBytes(@Bytes[0], Length(Bytes));
    Server.Send(cmServerStart, Payload);
  finally
    Payload.Free;
  end;
  StartSent := True;
  LogGameMessage(gllInfo, 'net', Format('Asked the server for the campaign, settings %d bytes', [Length(Bytes)]));
end;

function CoopRoomReadyToStart: Boolean;
begin
  Result := (CoopRole = crClient) and MenuRoom and (Server <> nil) and (Slot >= 0) and RosterFull and not StartSent
      and (Pending = nil);
end;

function CoopServerStartSent: Boolean;
begin
  Result := StartSent;
end;

function CoopAskStopOwnServer: Boolean;
begin
  Result := CoopOwnServer and (CoopRole = crClient) and CoopOwnServerRunning;
end;

procedure CoopEndOwnServer;
begin
  LogGameMessage(gllInfo, 'net', 'The player stops the server its game started');
  if CoopChatAvailable then
    CoopSendChat('/stop');
  CoopStopOwnServer(AdminDropMs + 3000);
  CoopOwnServer := False;
end;

// Guest: what the server's command did, as a chat line in this copy's language.
function AdminReplyText(Code: Integer; const Text: UnicodeString): UnicodeString;
var
  Key, Value: string;
  Seconds: Integer;
begin
  Value := '';
  case Code of
    arSaved: Key := 'AdminSaved';
    arSaveFailed: Key := 'AdminSaveFailed';
    arLoading: Key := 'AdminLoading';
    arLoadLater: Key := 'AdminLoadLater';
    arNoSave: Key := 'AdminNoSave';
    arSaves: Key := 'AdminSaves';
    arNoSaves: Key := 'AdminNoSaves';
    arTimer: Key := 'AdminTimer';
    arKicked: Key := 'AdminKicked';
    arNoPlayer: Key := 'AdminNoPlayer';
    arKickSelf: Key := 'AdminKickSelf';
    arStopping: Key := 'AdminStopping';
    arDenied: Key := 'AdminDenied';
    arUnknown: Key := 'AdminUnknown';
    arBadName: Key := 'AdminBadName';
    arBusy: Key := 'AdminBusy';
  else
    Key := 'AdminHelp';
  end;
  Result := LocalizedText('Coop.' + Key);
  if Code = arTimer then
  begin
    Seconds := StrToIntDef(string(Text), 0);
    if Seconds = 0 then
      Result := UnicodeStringReplace(Result, '<Time>', LocalizedText('Coop.TurnTimeOff'), [])
    else
      Result := UnicodeStringReplace(Result, '<Time>', UnicodeString(Format('%d:%.2d', [Seconds div 60, Seconds mod 60])), []);
  end
  else
    Result := UnicodeStringReplace(Result, '<Name>', Text, [rfReplaceAll]);
  if Code = arUnknown then
    Result := Result + ' ' + LocalizedText('Coop.AdminHelp');
end;

procedure ClientAdminReply(Payload: TBufEC);
var
  Code: Integer;
  Text: UnicodeString;
begin
  Code := Payload.GetByte;
  Text := Payload.ReadWideString;
  Inc(AdminReplies);
  LastAdminReply := Code;
  if Code = arLoading then
    ServerLoadAnnounced := True;
  AddChatLine(AdminReplyText(Code, Text));
end;

// The rangers of the slots in Mask: "2. Name, 3. Name".
function SlotNames(Mask: Byte): UnicodeString;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to Galaxy.HumanPlayers.Count - 1 do
    if Mask and (1 shl I) <> 0 then
    begin
      if Result <> '' then Result := Result + ', ';
      Result := Result + IntToStr(I + 1) + '. ' + TPlayer(Galaxy.HumanPlayers[I]).Name;
    end;
end;

// The other guests out of reach (p7-reconnect).
function OthersOffline: Byte;
begin
  Result := OfflineMask;
  if (CoopRole = crClient) and (Slot >= 0) then
    Result := Result and not (1 shl Slot);
end;

// The other rangers in a minigame (p5-parked).
function OthersParked: Byte;
begin
  Result := ParkedMask;
  // A server's slot 0 is a guest's (p8-nohost).
  if (CoopRole = crHost) and not CoopServerMode then
    Result := Result and not 1
  else if Slot >= 0 then
    Result := Result and not (1 shl Slot);
end;

function TurnStatusText: UnicodeString;
var
  Mask: Byte;
begin
  if HostLost then Exit(LocalizedText('Coop.HostLost'));
  Result := '';
  // A guest that holds its days (p10-screens) knows the state of the host's later day.
  if (Galaxy = nil) or (StatusTurn < Galaxy.CurrentTurn)
      or ((StatusTurn > Galaxy.CurrentTurn) and not ((CoopRole = crClient) and DockedApart(GetPlayer))) then Exit;
  Mask := MissingMask;
  if (CoopRole = crClient) and (Slot >= 0)
      and ((SubmittedTurn = StatusTurn) or (OrdersForTurn = StatusTurn)) then
    Mask := Mask and not (1 shl Slot);
  if Mask = 0 then
    Result := LocalizedText('Coop.Calculating')
  else
    Result := LocalizedText('Coop.AwaitOrders') + ': ' + SlotNames(Mask);
  if OthersParked <> 0 then
    Result := Result + #13#10 + LocalizedText('Coop.InMinigame') + ': ' + SlotNames(OthersParked);
  if OthersOffline <> 0 then
    Result := Result + #13#10 + LocalizedText('Coop.Offline') + ': ' + SlotNames(OthersOffline);
end;

// Client: the orders sent for this day can still be taken back (p4-ui).
function CanWithdraw: Boolean;
begin
  Result := (CoopRole = crClient) and (Server <> nil) and (Galaxy <> nil) and (SubmittedTurn = Galaxy.CurrentTurn)
      and (WithdrawTurn < 0) and not Withdrawn and (Pending = nil) and not TurnTimeUp;
end;

// The text of the dialog that waits for the others' orders; '' when the wait is over. With
// WithTimer the countdown of the turn timer too (the dialog shows it without reopening).
// Server (p8-autopilot): no connected guest has this day; the galaxy waits, as no day of a server
// goes by with nobody to play it (a long flight's days too).
function ServerWithoutGuests: Boolean;
var
  I: Integer;
  Peer: TCoopPeer;
begin
  Result := CoopServerMode and (CoopRole = crHost) and (Galaxy <> nil) and (Peers <> nil);
  if not Result then
    Exit;
  for I := 0 to Peers.Count - 1 do
  begin
    Peer := TCoopPeer(Peers[I]);
    if Peer.Welcomed and not Peer.IsClosed and (Peer.SentTurn = Galaxy.CurrentTurn) then
      Exit(False);
  end;
end;

// Client (p13-arrival): the day here is one its ranger flies through hyperspace, with nothing to see on it;
// the next one comes at once. The map keeps what it shows.
function PendingPasses: Boolean;
begin
  Result := (Pending <> nil) and (PendingPlaceFlags and PlaceFlagPassing <> 0) and not HostLost;
end;

// Client: the day it waits for after its turn is here. A snapshot that came before the host answered the
// orders, or is of a day they came too late for, is not it (p10-screens).
function NextDayHere: Boolean;
begin
  Result := (Pending <> nil) and not (CoopStandingOrders and OrdersUnanswered) and not PendingPasses;
end;

function OrderWaitCaption(WithTimer: Boolean = False): UnicodeString;
var
  Chat, Timer: UnicodeString;
begin
  if CoopRole = crHost then
  begin
    if ServerWithoutGuests or ServerNobodyMoves then Exit(LocalizedText('Coop.WaitPlayers'));
    if (MissingMask = 0) and not ClockPaused then Exit('');
  end
  // A minigame's result waits for the host even with no connection: it goes again once the host
  // is back (p7-reconnect), and the ranger does nothing on the old galaxy meanwhile.
  else if ResultWait and (ResultKind = rkBattle) then Exit(LocalizedText('Coop.BattleResultSent') + #13#10 + TurnStatusText)
  else if ResultWait and (ResultKind = rkArcade) then Exit(LocalizedText('Coop.ArcadeResultSent') + #13#10 + TurnStatusText)
  else if ResultWait then Exit(LocalizedText('Coop.QuestResultSent') + #13#10 + TurnStatusText)
  else if HostLost or (Server = nil) then Exit('')
  else if NextDayHere or Withdrawn then Exit('')
  else if WithdrawTurn >= 0 then Exit(LocalizedText('Coop.Withdrawing'));
  Result := LocalizedText('Coop.OrdersSent');
  if ClockPaused then
    Result := Result + #13#10 + CoopPauseText
  else
    Result := Result + #13#10 + TurnStatusText;
  if (GetPlayer <> nil) and (GetPlayer.TimeDebt > 0) then
    Result := Result + #13#10 + LocalizedText('Coop.TimeDebt') + ': ' + IntToStr(GetPlayer.TimeDebt);
  Timer := TurnTimerText;
  if Timer <> '' then
  begin
    // The line is there from the start, so the dialog keeps its size; time up reopens it.
    if WithTimer or TurnTimeUp then
      Result := Result + #13#10 + Timer
    else
      Result := Result + #13#10 + '-';
  end;
  if CanWithdraw then
    Result := Result + #13#10 + LocalizedText('Coop.ChangeOrder');
  if CoopClockRuns then
    Exit;
  Chat := RecentChatText(ChatWaitMs);
  if Chat <> '' then
    Result := Result + #13#10#13#10 + Chat;
end;

procedure RequestWithdraw;
var
  Payload: TBufEC;
begin
  Payload := TBufEC.Create;
  try
    Payload.AddInt32(Galaxy.CurrentTurn);
    Server.Send(cmWithdraw, Payload);
  finally
    Payload.Free;
  end;
  WithdrawTurn := Galaxy.CurrentTurn;
  LogGameMessage(gllInfo, 'net', WideFormat('%s asks to take back the orders for day %d', [GetPlayer.Name, WithdrawTurn]));
end;

procedure SetTurnBanner(Screen: TMessageLoopGI; const Text: UnicodeString); forward;

// p7-save: the host of a loaded save waits for its guests; '' when all are in or it goes on without
// them (Cancel).
function GuestWaitCaption: UnicodeString;
begin
  if not GuestWait or (CoopRole <> crHost) or ((RoomError = '') and CoopRoomFull) then
    Exit('');
  Result := LocalizedText('Coop.WaitPlayers') + #13#10#13#10 + CoopRoomStatus + #13#10#13#10
      + LocalizedText('Coop.StartWithout');
end;

procedure WaitForGuests;
var
  Code: Cardinal;
begin
  WaitParent := GetInnermostScreenLoop;
  try
    repeat
      WaitCaption := GuestWaitCaption;
      if (WaitCaption = '') or ExitScreenLoop or (WaitParent.ExitCode <> 0) then Break;
      SetTurnBanner(WaitParent, '');
      Code := ShowMessageBoxGI(WaitParent, WaitCaption, mbgCancel or mbgNoEnterCancel);
      if Code = 0 then
        ExitScreenLoop := True
      else if (Code = mbgResultCancel) and (GuestWaitCaption <> '') then
      begin
        GuestWait := False;
        LogGameMessage(gllInfo, 'net', 'The host goes on without waiting for the save''s other rangers');
      end;
    until ExitScreenLoop;
  finally
    if GuestWaitCaption = '' then
      GuestWait := False;
    WaitParent := nil;
    WaitCaption := '';
  end;
end;

// A buttonless game dialog keeps the event and network pumps running and prevents
// input reaching the committed turn. Tick closes it when its list or the day changes.
// A client's dialog has Cancel (or ESC) to take the orders back while that is possible.
procedure WaitForOrders;
var
  Options, Code: Cardinal;
begin
  WaitParent := GetInnermostScreenLoop;
  try
    repeat
      WaitCaption := OrderWaitCaption;
      if (WaitCaption = '') or ExitScreenLoop then Break;
      if WaitParent.ExitCode = 0 then
      begin
        SetTurnBanner(WaitParent, '');
        Options := 0;
        if CanWithdraw then
          Options := mbgCancel or mbgNoEnterCancel;
        // p12-no-wait: the screen stays in sight, the wait's text in the banner's place (TickSession).
        if CoopClockRuns then
        begin
          CoopChatPanelLeave(WaitParent);
          CoopClockLeave(WaitParent);
          CoopPortraitsLeave(WaitParent);
          Options := Options or mbgBare;
        end;
        Code := ShowMessageBoxGI(WaitParent, OrderWaitCaption(True), Options);
        if Code = 0 then
          ExitScreenLoop := True
        else if (Code = mbgResultCancel) and CanWithdraw then
          RequestWithdraw;
      end
      else
      begin
        // A closing screen cannot own a modal. Finish the same barrier before
        // letting its caller continue the transition.
        if GR_WinMessage(nil) = 0 then ExitScreenLoop := True;
        Sleep(5);
      end;
    until ExitScreenLoop;
  finally
    WaitParent := nil;
    WaitCaption := '';
  end;
end;

procedure ApplyRemoteOrders;
var
  I: Integer;
  Peer: TCoopPeer;
  Human: TPlayer;
  Text: UnicodeString;
  Aimed: Integer;
begin
  for I := 0 to Peers.Count - 1 do
  begin
    Peer := TCoopPeer(Peers[I]);
    Human := PeerHuman(Peer);
    if (Human = nil) or (Peer.Orders = nil) or (Peer.OrdersTurn <> Galaxy.CurrentTurn) then
      Continue;
    // A ranger sitting out a quest's days (p5-debt) gives no orders: its End Turn was pressed
    // for it, and its ship stays where the quest left it.
    if Human.TimeDebt > 0 then
    begin
      Inc(DebtEnds);
      LogGameMessage(gllInfo, 'net', WideFormat('Orders of %s for day %d left out: time debt %d',
          [Human.Name, Galaxy.CurrentTurn, Human.TimeDebt]));
      FreeAndNil(Peer.Orders);
      Continue;
    end;
    Peer.Orders.SetPosition(0);
    if ApplyHumanOrders(Human, Peer.Orders, Text, Aimed) then
    begin
      if not (CoopTestStandIn and (Peer.Slot = 0)) then
        Inc(OrdersApplied);
      if Aimed > 0 then
        Inc(OrdersAimed);
      LogGameMessage(gllInfo, 'net', WideFormat('Orders of %s for day %d: %s', [Human.Name, Galaxy.CurrentTurn, Text]));
    end
    else
    begin
      Inc(OrdersRejected);
      LogGameMessage(gllWarning, 'net', WideFormat('Orders of %s for day %d not applied: %s',
          [Human.Name, Galaxy.CurrentTurn, Text]));
    end;
    FreeAndNil(Peer.Orders);
  end;
end;

// A client's command waits in its queue until the host's galaxy may be changed.
procedure HostCommand(Peer: TCoopPeer; Payload: TBufEC; Queue: TList);
var
  Command: TBufEC;
begin
  Command := TBufEC.Create;
  Command.SetSize(Payload.DataSize);
  if Payload.DataSize > 0 then
    Move(Payload.Data^, Command.Data^, Payload.DataSize);
  Command.SetPosition(0);
  Queue.Add(Command);
end;

procedure SendCommandResult(Peer: TCoopPeer; Sequence: Cardinal; Done: Boolean; const Text: UnicodeString);
var
  Reply: TBufEC;
begin
  Reply := TBufEC.Create;
  try
    Reply.AddDWord(Sequence);
    Reply.AddByte(Ord(Done));
    Reply.AddWideStringZ(Text);
    Peer.Send(cmCommandResult, Reply);
  finally
    Reply.Free;
  end;
end;

// The galaxy is the host's to change: loaded, not being computed, not freed for a planetary
// battle.
function CommandsCanApply: Boolean;
begin
  Result := (Galaxy <> nil) and not Galaxy.Destroying and (GetPlayer <> nil) and not MemorySnapshotActive
      and not IsTurnCalculationRunning;
end;

// Host (p13-bubbles): what the guests did with their bubbles and journals. The galaxy is not being computed.
procedure ApplyRemoteNotes;
var
  I, Done: Integer;
  Peer: TCoopPeer;
  Notes: TBufEC;
begin
  for I := 0 to Peers.Count - 1 do
  begin
    Peer := TCoopPeer(Peers[I]);
    while (Peer.Notes.Count > 0) and (PeerHuman(Peer) <> nil) do
    begin
      Notes := TBufEC(Peer.Notes[0]);
      Peer.Notes.Delete(0);
      try
        try
          Done := NotesApply(PeerHuman(Peer), Notes);
          LogGameMessage(gllInfo, 'net', WideFormat('Notes of %s: %d changes done', [PeerHuman(Peer).Name, Done]));
        except
          on E: Exception do
            LogGameMessage(gllWarning, 'net', Format('Peer %d: bad note changes: %s', [Peer.Id, E.Message]));
        end;
      finally
        Notes.Free;
      end;
    end;
  end;
end;

// Repeats the clients' queued commands, each client's in the order they came. A command of a
// day that is over is refused: the client's copy it was made on is gone.
procedure ApplyRemoteCommands;
var
  I: Integer;
  Peer: TCoopPeer;
  Human: TPlayer;
  Command: TBufEC;
  Turn: Integer;
  Sequence: Cardinal;
  Done, Later, IsDialogue, IsResult, Repeated, Late: Boolean;
  Today: Integer;
  Text: UnicodeString;
begin
  if (Peers = nil) or not CommandsCanApply then
    Exit;
  ApplyRemoteNotes;
  // A dialog over the host's screen may hold the shop grid; at the start of a day the screens
  // have let it go.
  ShopGridBusy := not AwaitingOrders
      and (GetInnermostScreenLoop <> TMessageLoopGI(RegisteredScreens[CurrentScreenId]));
  for I := 0 to Peers.Count - 1 do
  begin
    Peer := TCoopPeer(Peers[I]);
    Later := False;
    while (Peer.Commands.Count > 0) and not Later do
    begin
      Command := TBufEC(Peer.Commands[0]);
      Peer.Commands.Delete(0);
      try
        Turn := Command.GetInt32;
        Sequence := Command.GetUInt32;
        IsDialogue := (Command.Position < Command.DataSize) and (Command.GetByteAt(Command.Position) = ckDialog);
        IsResult := (Command.Position < Command.DataSize) and (Command.GetByteAt(Command.Position) = ckMinigameResult);
        Human := PeerHuman(Peer);
        Late := False;
        Repeated := IsResult and (Peer.Slot >= 0) and (Peer.Slot < MaxHumanPlayers) and (Sequence <> 0)
            and (SlotResultSequence[Peer.Slot] = Sequence);
        if Human = nil then
        begin
          Done := False;
          Text := 'no ranger for this client';
        end
        // The same result again after a lost connection (p7-reconnect): taken once already.
        else if Repeated then
        begin
          Done := SlotResultDone[Peer.Slot];
          Text := 'the minigame''s result was taken before the connection was lost';
        end
        // A minigame's result is made on the copy the minigame began on (p5-questres); so are the
        // commands the client's screen sends after it until it has loaded the host's galaxy again
        // (the government's end of a prison term, its dialogue after a planetary battle).
        else if (Turn <> Galaxy.CurrentTurn) and not (IsResult and (Turn <= Galaxy.CurrentTurn))
            and not ((Peer.ResultTurn >= 0) and (Turn = Peer.ResultTurn)) then
        // p12-capsule-show: the rescue service called during the film, after this day's orders went. It
        // comes at the end of the day the host is on; there already, it has nothing to do.
        if (Turn < Galaxy.CurrentTurn) and (Command.GetByteAt(Command.Position) = ckCapsuleCall) then
        begin
          Late := True;
          Done := ApplyHumanCommand(Human, Command, Text, Later);
          if not Done then
          begin
            Done := True;
            Text := 'the ranger is out of its capsule already';
          end;
        end
        // p10-screens: the ranger is still where it was on that day. The command is repeated as made on
        // that day, so terms and offers counted from the date are the ones the client saw.
        else if LateFromPlace(Peer, Human, Turn) then
        begin
          Late := True;
          Today := Galaxy.CurrentTurn;
          Galaxy.CurrentTurn := Turn;
          CoopFromOlderDay := True;
          try
            Done := ApplyHumanCommand(Human, Command, Text, Later);
          finally
            CoopFromOlderDay := False;
            Galaxy.CurrentTurn := Today;
          end;
          if Done then
            Text := Text + WideFormat(' (made on its copy of day %d)', [Turn]);
        end
        else
        begin
          Done := False;
          Text := WideFormat('made on day %d, the host is on day %d', [Turn, Galaxy.CurrentTurn]);
        end
        else
          Done := ApplyHumanCommand(Human, Command, Text, Later);
        if Later then
        begin
          // Again from the start, ahead of the client's later commands.
          Command.SetPosition(0);
          Peer.Commands.Insert(0, Command);
          Command := nil;
          Continue;
        end;
        if IsResult then
        begin
          // The client waits for a snapshot with the result in it.
          Peer.NeedsSnapshot := True;
          Peer.ResultTurn := Turn;
          if Repeated then
            Inc(ResultsRepeated)
          else
          begin
            if Done then
              Inc(ResultsApplied);
            if (Human <> nil) and (Peer.Slot >= 0) and (Peer.Slot < MaxHumanPlayers) then
            begin
              SlotResultSequence[Peer.Slot] := Sequence;
              SlotResultDone[Peer.Slot] := Done;
            end;
          end;
        end;
        // p8-tests: a stand-in's commands (its start dialogue's steps) are not the clients'.
        if Done and Late then
          Inc(LateCommands);
        if Done and not (CoopTestStandIn and (Peer.Slot = 0)) then
        begin
          Inc(CommandsApplied);
          if IsDialogue then
            Inc(DialoguesApplied);
        end;
        if Done then
        begin
          if Galaxy.HumanPlayers.IndexOf(Human) >= 0 then
            DialogChangedHumans := DialogChangedHumans or (Cardinal(1) shl Galaxy.HumanPlayers.IndexOf(Human));
          LogGameMessage(gllInfo, 'net', WideFormat('Command %d of %s: %s', [Sequence, Human.Name, Text]));
        end
        else
        begin
          if not (CoopTestStandIn and (Peer.Slot = 0)) then
            Inc(CommandsRefused);
          LogGameMessage(gllWarning, 'net', WideFormat('Command %d of peer %d refused: %s', [Sequence, Peer.Id, Text]));
        end;
        SendCommandResult(Peer, Sequence, Done, Text);
      finally
        Command.Free;
      end;
    end;
  end;
  // A command can leave a human owing no orders (CoopEndings: it left the game); the day that
  // waits for them goes on then.
  if AwaitingOrders then
    PublishTurnStatus;
end;

// CoopBeforePlayerStarTurn on the host: the day starts when every client that owes orders
// has sent them (or left). The window keeps answering meanwhile; the screens get no input.
// Host: where every human's ship starts the day being computed (SendDayFilm).
procedure RememberDayViews;
var
  I: Integer;
begin
  for I := 0 to Galaxy.HumanPlayers.Count - 1 do
    if I <= High(DayView) then
    begin
      DayViewTurn[I] := Galaxy.CurrentTurn;
      if TPlayer(Galaxy.HumanPlayers[I]).InHyperspace and (TPlayer(Galaxy.HumanPlayers[I]).Order = soJump) then
        DayView[I] := ArrivalPoint(TPlayer(Galaxy.HumanPlayers[I]))
      else
        DayView[I] := TPlayer(Galaxy.HumanPlayers[I]).Position;
    end;
end;

// Host, a day starts (p5-conflicts): the rangers in a minigame on their own computers are listed
// for the day's logic (IsHumanInMinigame: their docked days stand still, they count in their
// star), and their deadlines that would burn are held for the day. A ranger back from its
// minigame ends the hold (EndMinigameDeadlines: news of the days held).
procedure HoldParkedDeadlines;
var
  I, Held: Integer;
  Peer: TCoopPeer;
  Human: TPlayer;
  Ids, HoleIds: array of Cardinal;
begin
  Ids := nil;
  HoleIds := nil;
  for I := 0 to Peers.Count - 1 do
  begin
    Peer := TCoopPeer(Peers[I]);
    Human := PeerHuman(Peer);
    if Human = nil then
      Continue;
    // p12-parked-hole: its arcade is played on the client, or opens there when its film is over.
    if Peer.Parked = ParkArcade then
      Human.CoopHoleArcadeDay := 0;
    if not Peer.IsClosed and Human.InHyperspace and (Human.Order = soJumpHole)
        and ((Peer.Parked = ParkArcade) or ((Human.CoopHoleArcadeDay > 0)
            and (Galaxy.CurrentTurn <= Human.CoopHoleArcadeDay + CoopHoleArcadeWaitDays))) then
    begin
      Insert(Human.Id, HoleIds, Length(HoleIds));
      LogGameMessage(gllInfo, 'net', WideFormat('%s stays in the black hole on day %d: its arcade is not over',
          [Human.Name, Galaxy.CurrentTurn]));
    end;
    if not Peer.IsClosed and (Peer.Parked <> ParkNone) then
    begin
      Insert(Human.Id, Ids, Length(Ids));
      HoldMinigameDeadlines(Human);
    end
    else
    begin
      Held := EndMinigameDeadlines(Human);
      if Held > 0 then
      begin
        HeldDaysMax := Max(HeldDaysMax, Held);
        LogGameMessage(gllInfo, 'net', WideFormat('%s is back: its deadlines moved on by %d days in all',
            [Human.Name, Held]));
      end;
    end;
  end;
  CoopMinigameHumanIds := Ids;
  CoopHoleHumanIds := HoleIds;
end;

// Host, a day starts (p10-screens): the market and the equipment shop stand still where a guest is that did
// not end its turn: it trades there on its copy of an older day.
procedure HoldGuestPlaces;
var
  I: Integer;
  Peer: TCoopPeer;
  Human: TPlayer;
  Places: array of Cardinal;
begin
  Places := nil;
  for I := 0 to Peers.Count - 1 do
  begin
    Peer := TCoopPeer(Peers[I]);
    Human := PeerHuman(Peer);
    if (Human <> nil) and not Peer.IsClosed and DockedApart(Human) and (Human.TimeDebt = 0)
        and (Peer.Parked = ParkNone) and (Peer.OrdersTurn <> Galaxy.CurrentTurn) then
      Insert(CoopPlaceKey(Human), Places, Length(Places));
  end;
  CoopHeldPlaces := Places;
end;

function AnyClientWelcomed: Boolean;
var
  I: Integer;
begin
  for I := 0 to Peers.Count - 1 do
    if TCoopPeer(Peers[I]).Welcomed and not TCoopPeer(Peers[I]).IsClosed then
      Exit(True);
  Result := False;
end;

procedure AwaitRemoteOrders;
var
  StartedAt: QWord;
  Parked: Byte;
begin
  if (CoopRole <> crHost) or (Peers = nil) or (Galaxy = nil) or AwaitingOrders then
    Exit;
  AwaitingOrders := True;
  try
    // The host's day starts with no stop for its own orders (a long flight, hyperspace): the
    // clients get the day now, as they would when the host is back at its orders (HostTick).
    // Not before the first day the clients got (the galaxy's warm-up on the generation thread).
    if (PublishedTurn >= 0) and (Galaxy.CurrentTurn <> PublishedTurn) and (GetCurrentThreadId = MainThreadID)
        and (AnyClientWelcomed or CoopServerMode) then
    begin
      LogGameMessage(gllInfo, 'net', Format('Day %d goes on without the host stopping for orders', [Galaxy.CurrentTurn]));
      Inc(AutoTravelDays);
      Publish(True);
    end;
    HostReadyTurn := Galaxy.CurrentTurn;
    StartTurnTimer;
    PublishTurnStatus;
    if (StatusTurn = HostReadyTurn) and ((MissingMask <> 0) or ServerWithoutGuests or ServerNobodyMoves or (ClockPaused and (Peers.Count > 0))) then
    begin
      StartedAt := GetTickCount64;
      LogGameMessage(gllInfo, 'net', TurnStatusText);
      WaitForOrders;
      if ExitScreenLoop then Exit;
      LogGameMessage(gllInfo, 'net', Format('Day %d waited %d ms for orders', [Galaxy.CurrentTurn, GetTickCount64 - StartedAt]));
    end;
    // The guests in a minigame; a server's slot 0 is a guest's too (p8-nohost).
    Parked := HostParkedMask;
    if not CoopServerMode then
      Parked := Parked and not 1;
    if Parked <> 0 then
    begin
      Inc(ParkDays);
      LogGameMessage(gllInfo, 'net', WideFormat('Day %d starts without the rangers in a minigame: %s',
          [Galaxy.CurrentTurn, SlotNames(Parked)]));
    end;
    // From here no client takes its orders back (HostWithdraw).
    DayStartedTurn := Galaxy.CurrentTurn;
    // A client's commands come before its orders, so they are done before its ship moves.
    ApplyRemoteCommands;
    // Hails its human did not answer meanwhile (CoopHails) go; the day may bring new ones.
    CoopDropHails;
    ApplyRemoteOrders;
    // After the commands: a minigame's result (a command) comes before the client's way back
    // (cmPark, taken at once), and it gives back held days of the quest's own.
    HoldParkedDeadlines;
    HoldGuestPlaces;
    RememberDayViews;
    RememberDayStart;
  finally
    AwaitingOrders := False;
  end;
end;

{ client }

// p9-continue: this profile's player id, made once (coopid.txt in its user directory): 16 hex
// digits from the clock and the process, not from the game's random numbers.
{$PUSH}{$Q-}{$R-}
function CoopPlayerId: UnicodeString;
var
  FileName: WideString;
  Lines: TStringList;
  Value: QWord;
begin
  if OwnPlayerId <> '' then
    Exit(OwnPlayerId);
  FileName := GetGameUserDirectory + 'coopid.txt';
  Lines := TStringList.Create;
  try
    try
      if FileExists(NativeGamePath(FileName)) then
        Lines.LoadFromFile(NativeGamePath(FileName));
    except
      Lines.Clear;
    end;
    if (Lines.Count > 0) and (Length(Trim(Lines[0])) = 16) then
      OwnPlayerId := UnicodeString(Trim(Lines[0]))
    else
    begin
      Value := (GetTickCount64 * 6364136223846793005) xor (QWord(GetProcessID) shl 32) xor QWord(Trunc(Now * 86400000));
      Value := Value xor (Value shr 29) xor PtrUInt(@Lines);
      OwnPlayerId := UnicodeString(IntToHex(Value, 16));
      Lines.Clear;
      Lines.Add(AnsiString(OwnPlayerId));
      try
        Lines.SaveToFile(NativeGamePath(FileName));
      except
        on E: Exception do
          LogGameMessage(gllWarning, 'net', 'Cannot write the player id: ' + E.Message);
      end;
    end;
  finally
    Lines.Free;
  end;
  Result := OwnPlayerId;
end;
{$POP}

procedure CoopNewPlayerId;
begin
  OwnPlayerId := '';
  try
    DeleteFile(NativeGamePath(GetGameUserDirectory + 'coopid.txt'));
  except
  end;
  LogGameMessage(gllInfo, 'net', 'A new player id: ' + CoopPlayerId);
end;

procedure SendHello;
var
  Payload: TBufEC;
begin
  Payload := TBufEC.Create;
  try
    Payload.AddWord(CoopProtocolVersion);
    Payload.AddWideStringZ(GameVersionText);
    Payload.AddDWord(CurrentSaveVersion);
    Payload.AddByte(SizeOf(Pointer));
    Payload.AddByte(Ord(MenuRoom));
    if MenuRoom then
    begin
      if RequestedAny then
        Payload.AddByte(CoopAnyPlace)
      else
        Payload.AddByte(RequestedSlot);
      WriteRangerChoice(Payload, RoomChoices[RequestedSlot]);
      Payload.AddByte(Ord(CoopRoomReadyOnJoin));
    end;
    // The slot this process had before a lost connection, plus one; 0 for a fresh join.
    Payload.AddByte(LastSlot + 1);
    // The server administrator's key (p8-admin), '' none.
    Payload.AddWideStringZ(CoopAdminKey);
    // p9-continue: this profile's player id.
    Payload.AddWideStringZ(CoopPlayerId);
    Server.Send(cmHello, Payload);
  finally
    Payload.Free;
  end;
end;

procedure ForgetPending;
begin
  if IsSaveAhead(Pending) then
    DropSaveAhead;
  FreeAndNil(Pending);
end;

// Client (p12-seamless): between the frames of a film the next day, if it is here, loads as far as it can
// (aSaveLoad.StepSaveAhead), and what is left of the day before it goes. Not while the game loads, on its
// own thread or this one, nor under a battle's or a turn's calculation.
var
  AheadStepAt: Double = 0;

// Client (p13-arrival): the images of the star its ranger is to jump to, or flies to, while the films
// of the days before go on: seconds of loading, which stood between the departure and the arrival.
procedure LoadJumpStarAhead;
var
  Star: TStar;
  Loads: TList;
  I: Integer;
begin
  if (CurrentScreenId <> screenStarMap) or not StarMapScreen.CoopReplayingFilm or CacheLoader.IsRunning
      or (GetPlayer = nil) or (GetPlayer.Order <> soJump) then
    Exit;
  if GetPlayer.InHyperspace then
    Star := GetPlayer.CurrentStar
  else if (GetPlayer.OrderTarget <> nil) and (TObject(GetPlayer.OrderTarget) is TStar) then
    Star := TStar(GetPlayer.OrderTarget)
  else
    Exit;
  if (Star = nil) or (Star = PlayerStar) and not GetPlayer.InHyperspace or (Star.Id = JumpStarLoaded) then
    Exit;
  JumpStarLoaded := Star.Id;
  Loads := TList.Create;
  Star.QueueSpaceImageLoads(Loads, StarMapScreen.RootUiObject);
  GlobalCache.QueueNamedLoadIfMissing(Loads, 'GAI', Star.GetBackgroundImagePath(I));
  RemoveDuplicateCacheLoads(Loads);
  if Loads.Count = 0 then
  begin
    Loads.Free;
    Exit;
  end;
  LogGameMessage(gllInfo, 'net', WideFormat('%d images of %s load ahead of the jump there', [Loads.Count, Star.Name]));
  CacheLoader.SetPendingLoads(Loads, True);
end;

procedure AheadTick;
var
  Loads: TList;
const
  // At most a part of a frame's time, once a frame.
  StepEveryMs = 8;
  StepMs = 2.5;
begin
  if (CoopRole <> crClient) or not InPlaceDays or (Loading <> nil) or (AckReady <> 0) or (Galaxy = nil)
      or MemorySnapshotActive or IsTurnCalculationRunning
      or (CurrentScreenId in [screenNone, screenMainMenu, screenLoad, screenGameLoad]) then
    Exit;
  if GamePreciseMs - AheadStepAt < StepEveryMs then
    Exit;
  if (Pending <> nil) and (CurrentScreenId = screenStarMap) and StarMapScreen.CoopReplayingFilm then
    PrepareSaveAhead(Pending);
  if IsSaveAhead(Pending) then
  begin
    StepSaveAhead(StepMs);
    if (CurrentScreenId = screenStarMap) and (PlayerStar <> nil) and (GetPlayer <> nil) and not CacheLoader.IsRunning then
    begin
      Loads := TakeAheadImages(PlayerStar.Id, GetPlayer.Id, StarMapScreen.RootUiObject);
      if Loads <> nil then
        CacheLoader.SetPendingLoads(Loads, True);
    end;
  end;
  LoadJumpStarAhead;
  StepRetiredGalaxy(StepMs);
  AheadStepAt := GamePreciseMs;
end;

procedure ClientFilm(Payload: TBufEC);
var
  Size: Integer;
  Flags: Byte;
begin
  FreeAndNil(PendingFilm);
  PendingFilmSequence := Payload.GetUInt32;
  PendingFilmTurn := Payload.GetInt32;
  Flags := Payload.GetByte;
  PendingFilmDeparture := Flags and 1 <> 0;
  PendingFilmInterrupted := Flags and 2 <> 0;
  PendingFilmView.X := Payload.GetSingle;
  PendingFilmView.Y := Payload.GetSingle;
  Size := Payload.DataSize - Payload.Position;
  PendingFilm := TBufEC.Create;
  PendingFilm.SetSize(Size);
  if Size > 0 then
    Payload.ReadBytes(PendingFilm.Data, Size);
  if Flags and 4 <> 0 then
    PendingFilm.ExpandZlibPayloadInPlace;
  PendingFilm.SetPosition(0);
  LogGameMessage(gllInfo, 'net', Format('Film of day %d received for snapshot %d: %d bytes',
      [PendingFilmTurn, PendingFilmSequence, Size]));
end;

// Client (p10-screens): the ranger is landed or docked and its copy keeps the new days, only the newest of
// them, until one screen gives way to another, or it leaves. Not when that day has to be seen now: the
// ranger is elsewhere in it, its planet is captured, a script asks for it, the game is over.
function ClientHoldsDays: Boolean;
begin
  Result := (CoopRole = crClient) and (Galaxy <> nil) and (GetPlayer <> nil) and DockedApart(GetPlayer)
      and (GetPlayer.TimeDebt = 0) and not HostLost and not CatchUpNow and not Galaxy.CoopGameOver
      and (CurrentScreenId <> screenMainMenu);
  if not Result or (Pending = nil) then
    Exit;
  Result := (PendingPlace = CoopPlaceKey(GetPlayer)) and (PendingPlaceFlags and PlaceFlagGameOver = 0)
      and ((PendingPlaceFlags and PlaceFlagCaptured = 0) or PlaceCaptured(GetPlayer))
      and ((PendingPlaceFlags and PlaceFlagRequest = 0) or HasPendingScriptRequests);
end;

// Client: a snapshot made before the host did what this copy did at its planet or station. Another
// one is asked for (DayRequestTick), unless a newer comes by itself.
procedure DropOldPending(const Why: string);
begin
  if Pending = nil then
    Exit;
  LogGameMessage(gllInfo, 'net', Format('Snapshot %d of day %d dropped: %s', [PendingSequence, PendingTurn, Why]));
  ForgetPending;
  DayWanted := True;
end;

procedure DayRequestTick;
begin
  if not DayWanted or (Server = nil) or (Slot < 0) or (Pending <> nil) or (Loading <> nil) or (CommandsOut > 0)
      or OrdersUnanswered or (GetTickCount64 < LastAnswerAt + DayRequestMs) then
    Exit;
  DayWanted := False;
  // The day after the ranger's own orders comes by itself.
  if (Galaxy = nil) or (GetPlayer = nil) or (SubmittedTurn = Galaxy.CurrentTurn) or not DockedApart(GetPlayer) then
    Exit;
  Inc(DayRequests);
  Server.Send(cmDayRequest, nil);
end;

// Reader thread (p13-delta): a snapshot put together again from its difference, off the UI thread, as it
// comes in the middle of a film. The payload becomes the sequence, the session's fields and a save's bytes.
procedure SnapshotArrived(Peer: TCoopPeer; Kind: Word; var Payload: TBufEC);
var
  Sequence, BaseSequence: Cardinal;
  Head, Image, State: TBufEC;
begin
  if (Kind <> cmSnapshot) or (Payload = nil) or (CoopRole <> crClient) then
    Exit;
  ReadSnapshotFrame(Payload, Sequence, BaseSequence);
  if (BaseSequence <> 0) and (BaseSequence <> Peer.BaseSequence) then
    raise EAbort.CreateFmt('snapshot %d needs snapshot %d, here is %d', [Sequence, BaseSequence, Peer.BaseSequence]);
  if not UnpackSnapshot(Payload, Peer.BaseState, Head, Image, State) then
    raise EAbort.CreateFmt('snapshot %d is not the host''s', [Sequence]);
  FreeAndNil(Payload);
  FreeAndNil(Peer.BaseState);
  Peer.BaseState := State;
  Peer.BaseSequence := Sequence;
  Payload := TBufEC.Create;
  Payload.AddDWord(Sequence);
  Payload.AddBytes(Head.Data, Head.DataSize);
  Payload.AddBytes(Image.Data, Image.DataSize);
  AddRawState(Payload, State);
  Payload.SetPosition(0);
  Head.Free;
  Image.Free;
end;

procedure ClientSnapshot(Payload: TBufEC);
var
  I, Size: Integer;
  Key: Cardinal;
  Flags: Byte;
begin
  if Pending <> nil then
    LogGameMessage(gllInfo, 'net', Format('Snapshot %d replaced by a newer one before it was applied', [PendingSequence]));
  ForgetPending;
  PendingSequence := Payload.GetUInt32;
  PendingTurn := Payload.GetInt32;
  PendingFingerprint := Payload.GetUInt32;
  PendingSlot := Slot;
  PendingPlace := 0;
  PendingPlaceFlags := 0;
  for I := 0 to Integer(Payload.GetByte) - 1 do
  begin
    Key := Payload.GetUInt32;
    Flags := Payload.GetByte;
    if I = Slot then
    begin
      PendingPlace := Key;
      PendingPlaceFlags := Flags;
    end;
  end;
  PendingAlert := Payload.GetByte <> 0;
  ReadStateTable(Payload, PendingTable);
  Size := Payload.DataSize - Payload.Position;
  Pending := TBufEC.Create;
  Pending.SetSize(Size);
  if Size > 0 then
    Payload.ReadBytes(Pending.Data, Size);
  Pending.SetPosition(0);
  if LocalParked <> ParkNone then
    Inc(ParkedSnapshots);
  if InBattleIdle then
    Inc(BattleSnapshots);
  if ResultWait and ResultAnswered then
  begin
    ResultWait := False;
    // The minigame's result is in it: seen at once, docked or not.
    CatchUpNow := True;
  end;
  LogGameMessage(gllInfo, 'net', Format('Snapshot %d of day %d received: %d bytes', [PendingSequence, PendingTurn, Size]));
  DayWanted := False;
  NewestDay := PendingTurn;
  if CoopStandingOrders and (Galaxy <> nil) and (SubmittedTurn = Galaxy.CurrentTurn) and (OrdersForTurn >= PendingTurn)
      and (PendingTurn > Galaxy.CurrentTurn) and (PendingPlaceFlags and PlaceFlagGameOver = 0) then
  begin
    DropOldPending(Format('the ranger''s orders count for day %d', [OrdersForTurn]));
    DayWanted := False;
  end
  else if ClientHoldsDays then
    Inc(DaysHeldDocked);
end;

// The client can leave the screen it is on for the load screen: the main menu, or a screen
// where it waits for orders.
function ClientCanApply: Boolean;
begin
  if (Loading <> nil) or (WaitParent <> nil) or ResultWait or CoopTestHoldSnapshots then
    Exit(False);
  if CurrentScreenId = screenMainMenu then
    Exit(ScreenAtRest);
  if ClientHoldsDays then
    Exit(False);
  Result := OrdersAtRest;
  if (Galaxy = nil) or (GetPlayer = nil) or not DockedApart(GetPlayer) then
    Exit;
  // This copy's last trades are not in the snapshot yet (ClientCommandResult drops it).
  if (CommandsOut > 0) or DialogTracePending then
    Exit(False);
  // p10-screens: the ranger may stand in a shop when the day has to be seen.
  if not Result then
    Result := (CurrentScreenId in [screenHangar, screenGoodsShop, screenEquipmentShop, screenInfo]) and ScreenAtRest
        and NavigationFree and not IsTurnCalculationRunning and not MemorySnapshotActive and not HasPendingScriptRequests
        and not TalkSessionOpen and (LocalParked = ParkNone);
end;

// p10-orders: what the player ordered too late for this day goes over to the next day's copy.
procedure CarryOrders;
begin
  FreeAndNil(CarriedOrders);
  if (GivenOrders <> nil) and CoopStandingOrders and (Galaxy <> nil) and (GetPlayer <> nil)
      and (PendingTurn = Galaxy.CurrentTurn + 1) and GetPlayer.InNormalSpace and (GetPlayer.CurrentStar <> nil) then
  begin
    CarriedOrders := GivenOrders;
    CarriedStarId := GetPlayer.CurrentStar.Id;
    GivenOrders := nil;
  end;
  FreeAndNil(GivenOrders);
  FreeAndNil(SentOrders);
end;

// Loader thread, after SelectOwnRanger.
procedure TakeCarriedOrders;
var
  Text: UnicodeString;
  Aimed: Integer;
begin
  if CarriedOrders = nil then
    Exit;
  try
    if (GetPlayer = nil) or not GetPlayer.InNormalSpace or (GetPlayer.CurrentStar = nil)
        or (GetPlayer.CurrentStar.Id <> CarriedStarId) or (GetPlayer.TimeDebt > 0) then
      Exit;
    CarriedOrders.SetPosition(0);
    if ApplyHumanOrders(GetPlayer, CarriedOrders, Text, Aimed, True) then
    begin
      Inc(OrdersCarried);
      LogGameMessage(gllInfo, 'net', WideFormat('Orders of %s given too late for day %d go over to day %d: %s',
          [GetPlayer.Name, Galaxy.CurrentTurn - 1, Galaxy.CurrentTurn, Text]));
      // Until they go with this day's.
      GivenOrders := CarriedOrders;
      CarriedOrders := nil;
    end
    else
      LogGameMessage(gllInfo, 'net', WideFormat('Orders of %s given on day %d cannot go over: %s',
          [GetPlayer.Name, Galaxy.CurrentTurn - 1, Text]));
  finally
    FreeAndNil(CarriedOrders);
  end;
end;

procedure NotesTick(Now: Boolean); forward;

procedure ApplyPending;
begin
  NotesTick(True);
  CarryOrders;
  LoadingFromPlace := 0;
  if (Galaxy <> nil) and (GetPlayer <> nil) and DockedApart(GetPlayer) then
    LoadingFromPlace := CoopPlaceKey(GetPlayer);
  KeptViewStar := 0;
  if (CurrentScreenId = screenStarMap) and (PlayerStar <> nil) then
  begin
    KeptViewStar := PlayerStar.Id;
    KeptViewCenter := StarMapScreen.GetMapCenter;
    KeptViewFollow := FilmCameraFollow;
  end;
  ReturnScreenId := screenNone;
  CatchUpNow := False;
  OrdersForTurn := -1;
  DueAlertTurn := -1;
  if PendingAlert then
    DueAlertTurn := PendingTurn;
  Loading := Pending;
  LoadingSlot := PendingSlot;
  LoadingSequence := PendingSequence;
  LoadingFingerprint := PendingFingerprint;
  LoadingTable := PendingTable;
  PendingTable := nil;
  Pending := nil;
  FreeAndNil(LoadingFilm);
  FilmReady := False;
  if (PendingFilm <> nil) and (PendingFilmSequence = LoadingSequence) then
  begin
    LoadingFilm := PendingFilm;
    LoadingFilmTurn := PendingFilmTurn;
    LoadingFilmDeparture := PendingFilmDeparture;
    LoadingFilmInterrupted := PendingFilmInterrupted;
    LoadingFilmView := PendingFilmView;
    PendingFilm := nil;
  end
  else
    FreeAndNil(PendingFilm);
  LogGameMessage(gllInfo, 'net', Format('Applying snapshot %d of day %d from screen %d', [LoadingSequence, PendingTurn, Ord(CurrentScreenId)]));
  ApplyStartedAt := GetTickCount64;
  RequestedScreenId := screenGameLoad;
end;

procedure SendAck;
var
  Payload: TBufEC;
  I: Integer;
begin
  Payload := TBufEC.Create;
  try
    Payload.AddDWord(AckSequence);
    Payload.AddInt32(AckTurn);
    Payload.AddDWord(AckFingerprint);
    Payload.AddDWord(AckMs);
    Payload.AddWord(Length(AckDiffs));
    for I := 0 to High(AckDiffs) do
    begin
      Payload.AddByte(AckDiffs[I].Kind);
      Payload.AddDWord(AckDiffs[I].Id);
      Payload.AddDWord(AckDiffs[I].HostCrc);
      Payload.AddDWord(AckDiffs[I].HostSize);
      Payload.AddDWord(AckDiffs[I].ClientCrc);
      Payload.AddDWord(AckDiffs[I].ClientSize);
    end;
    Server.Send(cmSnapshotAck, Payload);
  finally
    Payload.Free;
  end;
end;

procedure FlushDialogTrace; forward;

const
  // Without the clock: how long the film's last frame waits for the next day before the dialog says whom
  // it waits for. With it the map stands at its last frame until the day comes (p12-no-wait).
  NextDayGraceMs = 700;

procedure TakeAck; forward;

function SameBytes(A, B: TBufEC): Boolean;
begin
  Result := (A <> nil) and (B <> nil) and (A.DataSize = B.DataSize)
      and ((A.DataSize = 0) or CompareMem(A.Data, B.Data, A.DataSize));
end;

function OwnOrders: TBufEC;
begin
  Result := TBufEC.Create;
  WriteHumanOrders(GetPlayer, Result);
end;

// The player's orders go to the host; SentOrders and GivenOrders are them until it answers.
procedure SendOwnOrders;
var
  Payload: TBufEC;
begin
  FreeAndNil(SentOrders);
  FreeAndNil(GivenOrders);
  SentOrders := OwnOrders;
  GivenOrders := OwnOrders;
  Payload := TBufEC.Create;
  try
    Payload.AddInt32(Galaxy.CurrentTurn);
    Payload.AddBytes(SentOrders.Data, SentOrders.DataSize);
    Server.Send(cmOrders, Payload);
  finally
    Payload.Free;
  end;
  Inc(OrdersAwaited);
  OrdersUnanswered := True;
end;

function CoopOrdersOut: Boolean;
begin
  Result := (Galaxy <> nil) and (SubmittedTurn = Galaxy.CurrentTurn);
end;

procedure CoopOrdersGiven;
begin
  if (CoopRole <> crClient) or not CoopStandingOrders or (Galaxy = nil) or (GetPlayer = nil)
      or not GetPlayer.InNormalSpace then
    Exit;
  FreeAndNil(GivenOrders);
  GivenOrders := OwnOrders;
  if not CoopOrdersOut then
    Exit;
  if SameBytes(GivenOrders, SentOrders) then
  begin
    if (OrdersAwaited = 0) and LastOrdersTaken then
      FreeAndNil(GivenOrders);
    Exit;
  end;
  // The next day is here, or is asked back: no use to send them.
  if (Pending <> nil) or (Loading <> nil) or (Server = nil) or Server.IsClosed or HostLost or (WithdrawTurn >= 0) then
    Exit;
  Inc(OrdersResent);
  LogGameMessage(gllInfo, 'net', WideFormat('%s changes the orders for day %d after they went', [GetPlayer.Name, Galaxy.CurrentTurn]));
  SendOwnOrders;
end;

procedure SubmitOrders;
begin
  TakeAck;
  // What came while the ranger stood here is from before these orders.
  if DockedApart(GetPlayer) then
    DropOldPending('the ranger gives its orders');
  DayWanted := False;
  FlushDialogTrace;
  CoopSendShipLayout;
  SendOwnOrders;
  LastOrdersDocked := (GetPlayer.CurrentPlanet <> nil) or (GetPlayer.DockedTo <> nil);
  SubmittedTurn := Galaxy.CurrentTurn;
  OrdersForTurn := -1;
  Inc(OrdersSent);
  LogGameMessage(gllInfo, 'net', WideFormat('Orders of %s for day %d sent', [GetPlayer.Name, Galaxy.CurrentTurn]));
  DialogTraceEnabled := False;
end;

function CoopOrdersLead: Integer;
begin
  Result := CoopOrdersLeadMs;
  if (Server <> nil) and (Server.RoundTripMs > 0) then
    Inc(Result, Min(2 * Server.RoundTripMs, 500));
end;

function CoopCanSendOrdersInFilm: Boolean;
begin
  Result := (CoopRole = crClient) and (Server <> nil) and not Server.IsClosed and (Slot >= 0) and not HostLost
      and (Galaxy <> nil) and (GetPlayer <> nil) and (SubmittedTurn <> Galaxy.CurrentTurn) and (GetPlayer.TimeDebt = 0)
      and (Pending = nil) and (Loading = nil) and not ResultWait and (AckReady = 0);
end;

procedure CoopSendOrdersInFilm;
begin
  if not CoopCanSendOrdersInFilm then
    Exit;
  Withdrawn := False;
  SubmitOrders;
  Inc(FilmOrders);
  Inc(AutoTravelDays);
  FilmOrdersTurn := Galaxy.CurrentTurn;
end;

function CoopOrdersSentInFilm: Boolean;
begin
  Result := (Galaxy <> nil) and (FilmOrdersTurn = Galaxy.CurrentTurn) and (SubmittedTurn = FilmOrdersTurn);
end;

function CoopNextDayHeld: Boolean;
begin
  Result := NextDayHere and (Loading = nil) and not ResultWait and not CoopTestHoldSnapshots;
end;

function CoopNextDayComing: Boolean;
begin
  CoopNoteFilmEnd;
  Result := CoopOrdersSentInFilm and ((Pending = nil) or PendingPasses) and (Server <> nil) and not HostLost
      and (CoopClockRuns or (GetTickCount64 - FilmEndedAt < NextDayGraceMs));
end;

procedure CoopNoteFilmEnd;
begin
  if FilmEndedAt = 0 then
    FilmEndedAt := GetTickCount64;
end;

procedure CoopApplyHeldDay;
begin
  Inc(HeldDays);
  // A longer stand is the wait for the others, not a gap between two films.
  FilmFollows := (FilmEndedAt = 0) or (GetTickCount64 - FilmEndedAt < NextDayGraceMs);
  ApplyPending;
end;

function CoopCanWaitOnMap: Boolean;
begin
  Result := (CoopRole = crClient) and CoopClockRuns and (Server <> nil) and not Server.IsClosed and (Slot >= 0)
      and not HostLost and (GetPlayer <> nil) and GetPlayer.InNormalSpace and not ResultWait;
end;

procedure CoopSendOrdersFromMap;
begin
  Withdrawn := False;
  if SubmittedTurn <> Galaxy.CurrentTurn then
    SubmitOrders;
end;

function CoopMapWaitOver: Boolean;
begin
  if Withdrawn then
  begin
    // Back to the orders of the same day.
    Withdrawn := False;
    DialogTraceEnabled := True;
    LogGameMessage(gllInfo, 'net', WideFormat('%s is back at the orders for day %d', [GetPlayer.Name, Galaxy.CurrentTurn]));
    Exit(True);
  end;
  Result := HostLost or (Server = nil) or not CoopOrdersOut;
end;

procedure CoopApplyWaitedDay;
begin
  ApplyPending;
end;

function CoopTakeOrdersBack: Boolean;
begin
  Result := CanWithdraw;
  if Result then
    RequestWithdraw;
end;

function CoopWaitForNextSnapshot: Boolean;
begin
  Result := False;
  if CoopRole <> crClient then
    Exit;
  if (Server = nil) or (Slot < 0) or (Galaxy = nil) or (GetPlayer = nil) then
  begin
    LogGameMessage(gllWarning, 'net', 'The turn ended without a connection to the host; no orders sent');
    Exit;
  end;
  Withdrawn := False;
  if SubmittedTurn <> Galaxy.CurrentTurn then
    SubmitOrders;
  WaitForOrders;
  if Withdrawn and not ExitScreenLoop then
  begin
    // Back to the orders of the same day (HotSeatPassTurn reopens the ranger's screen).
    Withdrawn := False;
    DialogTraceEnabled := True;
    LogGameMessage(gllInfo, 'net', WideFormat('%s is back at the orders for day %d', [GetPlayer.Name, Galaxy.CurrentTurn]));
    Exit(False);
  end;
  Result := NextDayHere and not ExitScreenLoop;
  if Result then ApplyPending;
end;

procedure SendCommandNow(Command: TBufEC; const What: UnicodeString);
var
  Payload: TBufEC;
  IsResult, Online: Boolean;
begin
  TakeAck;
  IsResult := (Command.DataSize > 0) and (PByte(Command.Data)^ = ckMinigameResult);
  Online := (Server <> nil) and (Slot >= 0);
  // A minigame's result is kept even with no connection: it goes once the host is back
  // (p7-reconnect). Anything else made then the host's next galaxy undoes.
  if not Online and not IsResult then
  begin
    Inc(OfflineDropped);
    LogGameMessage(gllWarning, 'net', WideFormat('No connection to the host; command not sent: %s', [What]));
    Exit;
  end;
  Inc(CommandSequence);
  LastCommandTurn := Galaxy.CurrentTurn;
  Payload := TBufEC.Create;
  try
    Payload.AddInt32(Galaxy.CurrentTurn);
    Payload.AddDWord(CommandSequence);
    Payload.AddBytes(Command.Data, Command.DataSize);
    if Online then
    begin
      Server.Send(cmCommand, Payload);
      Inc(CommandsOut);
    end;
    if IsResult then
    begin
      FreeAndNil(ResultPayload);
      ResultPayload := Payload;
      Payload := nil;
    end;
  finally
    Payload.Free;
  end;
  Inc(CommandsIssued);
  if not Online then
  begin
    LogGameMessage(gllInfo, 'net', WideFormat('No connection to the host; command %d kept until it is back: %s',
        [CommandSequence, What]));
    Exit;
  end;
  LogGameMessage(gllInfo, 'net', WideFormat('Command %d sent: %s', [CommandSequence, What]));
end;

// The script steps a screen ran (CoopDialogs) go as one command, unless the host refused a
// command since the last snapshot: the copies differ then, and the steps would go otherwise.
procedure FlushDialogTrace;
var
  Command: TBufEC;
  Count: Integer;
begin
  if not DialogTracePending or (Galaxy = nil) or (GetPlayer = nil) then
    Exit;
  // In the client's arcade (Keller's talk after his defeat): the steps go after the arcade's
  // result, which the host takes from an older day; commands made on that day follow it
  // (CoopArcadeFinished).
  if ArcadeActive then
    Exit;
  Command := TBufEC.Create;
  try
    Count := TakeDialogTrace(Command, GetPlayer);
    if Count = 0 then
      Exit;
    if LayoutHeld then
    begin
      LogGameMessage(gllInfo, 'net', Format('%d dialogue steps not sent: the host refused a command since the last snapshot', [Count]));
      Exit;
    end;
    Inc(DialoguesSent);
    SendCommandNow(Command, WideFormat('%d dialogue steps', [Count]));
    SetLength(DialogueSequences, Length(DialogueSequences) + 1);
    DialogueSequences[High(DialogueSequences)] := CommandSequence;
  finally
    Command.Free;
  end;
end;

// A command made while a dialogue step runs (a quest turned in when a script's answer leads back to
// the government's choices) rides inside the dialogue's steps; any other goes after them.
procedure SendCommand(Command: TBufEC; const What: UnicodeString);
begin
  if DialogTraceOpen then
  begin
    EmbedCommand(Command);
    LogGameMessage(gllInfo, 'net', WideFormat('Command kept in the dialogue steps: %s', [What]));
    Exit;
  end;
  FlushDialogTrace;
  SendCommandNow(Command, What);
end;

procedure CoopSendGoodsTrade(Buy: Boolean; Good: Byte; Count, UnitPrice: Integer; FromShip: TShip);
var
  Command: TBufEC;
  What: UnicodeString;
begin
  if (CoopRole <> crClient) or (Galaxy = nil) or (GetPlayer = nil) then
    Exit;
  if Buy then
    What := 'buy'
  else
    What := 'sell';
  Command := TBufEC.Create;
  try
    if FromShip = GetPlayer then
      FromShip := nil;
    if (FromShip <> nil) and not CoopCarriesShip(FromShip) then
    begin
      LogGameMessage(gllWarning, 'net', WideFormat('Goods of ship %d not sent', [FromShip.Id]));
      Exit;
    end;
    WriteGoodsTrade(Command, GetPlayer, Buy, Good, Count, UnitPrice, FromShip);
    SendCommand(Command, WideFormat('%s %d of good %d for %d each', [What, Count, Good, UnitPrice]));
  finally
    Command.Free;
  end;
end;

procedure CoopSendPriceNote(const Key, Text: WideString);
var
  Command: TBufEC;
begin
  if (CoopRole <> crClient) or (Galaxy = nil) or (GetPlayer = nil) then
    Exit;
  Command := TBufEC.Create;
  try
    WritePriceNote(Command, GetPlayer, Key, Text);
    SendCommand(Command, 'price note ' + UnicodeString(Key));
  finally
    Command.Free;
  end;
end;

function CanSendCommand: Boolean;
begin
  Result := (CoopRole = crClient) and (Galaxy <> nil) and (GetPlayer <> nil);
end;

function CoopCarriesShip(Ship: TObject): Boolean;
begin
  Result := (GetPlayer <> nil) and ((Ship = GetPlayer) or IsHumanTranclucatorHere(GetPlayer, Ship));
end;

procedure CoopSendEquipmentPurchase(Item: TItem; Price: Integer);
var
  Command: TBufEC;
begin
  if not CanSendCommand then
    Exit;
  Command := TBufEC.Create;
  try
    WriteEquipmentPurchase(Command, GetPlayer, Item, Price);
    SendCommand(Command, WideFormat('buy item %d for %d', [Item.Id, Price]));
  finally
    Command.Free;
  end;
end;

procedure CoopSendItemSale(Item: TItem; Count, Price: Integer; SellAll: Boolean);
var
  Command: TBufEC;
  Flags: Byte;
begin
  if not CanSendCommand then
    Exit;
  Flags := 0;
  if SellAll then
    Flags := sfSellAll;
  Command := TBufEC.Create;
  try
    WriteItemSale(Command, GetPlayer, Item, Count, Price, Flags);
    SendCommand(Command, WideFormat('sell item %d (count %d) for %d', [Item.Id, Count, Price]));
  finally
    Command.Free;
  end;
end;

// CoopEndings: this client's human chose an ending; in a dialogue the command goes with its steps.
procedure SendGameEnd(Reason: Integer; World: Boolean);
var
  Command: TBufEC;
begin
  if not CanSendCommand then
    Exit;
  Command := TBufEC.Create;
  try
    WriteGameEnd(Command, GetPlayer, Reason, World);
    SendCommand(Command, WideFormat('ending %d', [Reason]));
  finally
    Command.Free;
  end;
  // The game end screen comes next: the dialogue's steps go now.
  FlushDialogTrace;
end;

procedure CoopSendCapsuleCall;
var
  Command: TBufEC;
begin
  if not CanSendCommand then
    Exit;
  Command := TBufEC.Create;
  try
    WriteCapsuleCall(Command, GetPlayer);
    SendCommand(Command, 'rescue service called');
  finally
    Command.Free;
  end;
end;

procedure CoopSendHangarService(Repair: Boolean; Price: Integer);
var
  Command: TBufEC;
  What: UnicodeString;
begin
  if not CanSendCommand then
    Exit;
  if Repair then
    What := 'hull repair'
  else
    What := 'refuelling';
  Command := TBufEC.Create;
  try
    WriteHangarService(Command, GetPlayer, Repair, Price);
    SendCommand(Command, WideFormat('%s for %d', [What, Price]));
  finally
    Command.Free;
  end;
end;

procedure CoopSendStoreTranclucator(Ship: TShip);
var
  Command: TBufEC;
begin
  if not CanSendCommand then
    Exit;
  Command := TBufEC.Create;
  try
    WriteStoreTranclucator(Command, GetPlayer, Ship);
    SendCommand(Command, WideFormat('pack tranclucator %d', [Ship.Id]));
  finally
    Command.Free;
  end;
end;

procedure CoopSendRepair(const Items: array of TItem; Price, Nodes: Integer);
var
  Command: TBufEC;
begin
  if not CanSendCommand or (Length(Items) = 0) then
    Exit;
  Command := TBufEC.Create;
  try
    WriteRepair(Command, GetPlayer, Items, Price, Nodes);
    SendCommand(Command, WideFormat('repair %d items for %d and %d nodes', [Length(Items), Price, Nodes]));
  finally
    Command.Free;
  end;
end;

procedure CoopSendFuelPurchase(Item: TItem; Units, Price: Integer);
var
  Command: TBufEC;
begin
  if not CanSendCommand then
    Exit;
  Command := TBufEC.Create;
  try
    WriteFuelPurchase(Command, GetPlayer, Item, Units, Price);
    SendCommand(Command, WideFormat('%d fuel into item %d for %d', [Units, Item.Id, Price]));
  finally
    Command.Free;
  end;
end;

procedure CoopSendMissilePurchase(Weapon: TItem; Count, Price: Integer);
var
  Command: TBufEC;
begin
  if not CanSendCommand then
    Exit;
  Command := TBufEC.Create;
  try
    WriteMissilePurchase(Command, GetPlayer, Weapon, Count, Price);
    SendCommand(Command, WideFormat('%d missiles for item %d for %d', [Count, Weapon.Id, Price]));
  finally
    Command.Free;
  end;
end;

procedure CoopSendSkillTraining(Ship: TShip; Skill: Byte);
var
  Command: TBufEC;
begin
  if not CanSendCommand then
    Exit;
  if not CoopCarriesShip(Ship) then
  begin
    LogGameMessage(gllWarning, 'net', WideFormat('Training of ship %d not sent', [Ship.Id]));
    Exit;
  end;
  Command := TBufEC.Create;
  try
    WriteSkillTraining(Command, GetPlayer, Ship, Skill);
    SendCommand(Command, WideFormat('train skill %d of ship %d', [Skill, Ship.Id]));
  finally
    Command.Free;
  end;
end;

procedure CoopSendPlanetLoot(Item: TItem);
var
  Command: TBufEC;
begin
  if not CanSendCommand then
    Exit;
  Command := TBufEC.Create;
  try
    WritePlanetLoot(Command, GetPlayer, Item);
    SendCommand(Command, WideFormat('pick up item %d found on the planet', [Item.Id]));
  finally
    Command.Free;
  end;
end;

procedure CoopSendItemAction(Ship: TShip; Action: Byte; Source: TItem; Good: Byte; Count, Held: Integer;
    Target: TItem; Outcome: Integer);
var
  Command: TBufEC;
  SourceId, TargetId: Cardinal;
begin
  if not CanSendCommand then
    Exit;
  if not CoopCarriesShip(Ship) then
  begin
    LogGameMessage(gllWarning, 'net', WideFormat('Item action %d on ship %d not sent', [Action, Ship.Id]));
    Exit;
  end;
  // Goods of a tranclucator's hold: its hull tells the host which hold.
  if (Action = iaDropGoods) and (Ship <> GetPlayer) then
    Target := Ship.GetHull;
  SourceId := Good;
  if Source <> nil then
    SourceId := Source.Id;
  TargetId := 0;
  if Target <> nil then
    TargetId := Target.Id;
  if (Target <> nil) and (Ship.Inventory.IndexOf(Target) < 0) and (Ship.Artefacts.IndexOf(Target) < 0) then
  begin
    LogGameMessage(gllWarning, 'net', WideFormat('Item action %d on item %d of another ship not sent', [Action, TargetId]));
    Exit;
  end;
  Command := TBufEC.Create;
  try
    WriteItemAction(Command, GetPlayer, Action, Source, Good, Count, Held, Target, Outcome);
    SendCommand(Command, WideFormat('item action %d: %d (count %d of %d) on item %d, outcome %d',
        [Action, SourceId, Count, Held, TargetId, Outcome]));
  finally
    Command.Free;
  end;
end;

procedure CoopSendEquipmentSet(Index, Flags: Byte);
var
  Command: TBufEC;
begin
  if not CanSendCommand then
    Exit;
  Command := TBufEC.Create;
  try
    WriteEquipmentSet(Command, GetPlayer, Index, Flags);
    SendCommand(Command, WideFormat('equipment configuration %d, flags %d', [Index, Flags]));
  finally
    Command.Free;
  end;
end;

procedure CoopSendGovernmentAction(Action: Byte; ObjectId: Cardinal; Value, Number, Level, Money, Deadline: Integer);
begin
  CoopSendGovernmentAction(Action, ObjectId, Value, Number, Level, Money, Deadline, []);
end;

procedure CoopSendGovernmentAction(Action: Byte; ObjectId: Cardinal; Value, Number, Level, Money, Deadline: Integer;
    const Items: array of TItem);
var
  Command: TBufEC;
begin
  if not CanSendCommand or not GetPlayer.IsOnPlanet then
    Exit;
  Command := TBufEC.Create;
  try
    WriteGovernmentAction(Command, GetPlayer, Action, ObjectId, Value, Number, Level, Money, Deadline, Items);
    // Items come with this command: the dialogue's steps sent before it do not list them.
    if not DialogTraceOpen then
      ExcludeFromDialogTrace(Items);
    SendCommand(Command, WideFormat('government action %d (object %d, value %d, number %d, level %d, money %d, day %d, %d items)',
        [Action, ObjectId, Value, Number, Level, Money, Deadline, Length(Items)]));
  finally
    Command.Free;
  end;
end;

procedure CoopSendStationAction(Action: Byte; ObjectId: Cardinal; Value, Money, Extra, Day: Integer);
begin
  CoopSendStationAction(Action, ObjectId, Value, Money, Extra, Day, []);
end;

procedure CoopSendStationAction(Action: Byte; ObjectId: Cardinal; Value, Money, Extra, Day: Integer;
    const Items: array of TItem; const Text: WideString);
var
  Command: TBufEC;
begin
  if not CanSendCommand or not (GetPlayer.DockedTo is TRuins) then
    Exit;
  Command := TBufEC.Create;
  try
    WriteStationAction(Command, GetPlayer, Action, ObjectId, Value, Money, Extra, Day, Items, Text);
    // Items come with this command: the dialogue's steps sent before it do not list them.
    if not DialogTraceOpen then
      ExcludeFromDialogTrace(Items);
    SendCommand(Command, WideFormat('station action %d (object %d, value %d, money %d, extra %d, day %d, %d items)',
        [Action, ObjectId, Value, Money, Extra, Day, Length(Items)]));
  finally
    Command.Free;
  end;
end;

// A minigame's result has gone to the host (the last command sent): the client keeps its
// screen until a snapshot with it comes, and drops the one that waits.
procedure NoteResultSent(Kind: Byte);
begin
  // Made with no connection, the result waits in ResultPayload for the host (p7-reconnect).
  if (CoopRole <> crClient) or (ResultPayload = nil) then
    Exit;
  Inc(ResultsSent);
  ResultSequence := CommandSequence;
  ResultWait := True;
  ResultAnswered := False;
  ResultKind := Kind;
  if Pending <> nil then
  begin
    Inc(StaleDropped);
    LogGameMessage(gllInfo, 'net', Format('Snapshot %d dropped: made before the minigame''s result', [PendingSequence]));
    ForgetPending;
  end;
end;

procedure CoopQuestStarted;
begin
  if (CoopRole <> crClient) or (Galaxy = nil) or (GetPlayer = nil) then
    Exit;
  QuestStartTurn := Galaxy.CurrentTurn;
  QuestStartMoney := GetPlayer.Money;
  QuestItemsBefore := HumanItemIds(GetPlayer);
  LogGameMessage(gllInfo, 'net', WideFormat('%s begins a text quest on day %d with %d money',
      [GetPlayer.Name, QuestStartTurn, QuestStartMoney]));
end;

procedure CoopSendQuestResult(Source, Outcome: Byte; Days: Integer; Completed: Boolean; RelationDelta: Integer;
    const ExtNames: array of WideString; const ExtValues: array of Integer; ScriptIndex: Integer; ScriptStatus: Byte);
var
  Command: TBufEC;
  Money: Integer;
begin
  if (CoopRole <> crClient) or (Galaxy = nil) or (GetPlayer = nil) or (QuestStartTurn < 0) then
    Exit;
  Money := GetPlayer.Money - QuestStartMoney;
  Command := TBufEC.Create;
  try
    WriteQuestResult(Command, GetPlayer, QuestStartTurn, Days, Source, Outcome, Completed, RelationDelta, Money,
        ExtNames, ExtValues, NewHumanItems(GetPlayer, QuestItemsBefore), ScriptIndex, ScriptStatus);
    SendCommand(Command, WideFormat('text quest result: kind %d, outcome %d, %d days from day %d, money %d, script %d, GQuestStatus %d',
        [Source, Outcome, Days, QuestStartTurn, Money, ScriptIndex, ScriptStatus]));
  finally
    Command.Free;
  end;
  QuestStartTurn := -1;
  QuestItemsBefore := nil;
  NoteResultSent(rkQuest);
end;

procedure CoopBattleStarted;
begin
  if (Galaxy = nil) or (GetPlayer = nil) then
    Exit;
  CoopSetParked(ParkBattle);
  if CoopRole <> crClient then
    Exit;
  BattleStartTurn := Galaxy.CurrentTurn;
  BattleItemsBefore := HumanItemIds(GetPlayer);
  LogGameMessage(gllInfo, 'net', WideFormat('%s begins a planetary battle on day %d', [GetPlayer.Name, BattleStartTurn]));
end;

procedure CoopSendBattleResult(Source: Byte; MapId, Difficulty, Mode: Integer; const Statistics: TPlanetBattleStatistics;
    Money: Integer);
var
  Command: TBufEC;
begin
  if (CoopRole = crClient) and (Galaxy <> nil) and (GetPlayer <> nil) and (BattleStartTurn >= 0) then
  begin
    Command := TBufEC.Create;
    try
      WriteBattleResult(Command, GetPlayer, Source, MapId, Difficulty, Mode, Statistics, Money,
          NewHumanItems(GetPlayer, BattleItemsBefore));
      SendCommand(Command, WideFormat('planetary battle result: kind %d, map %d, difficulty %d, mode %d, money %d',
          [Source, MapId, Difficulty, Mode, Money]));
    finally
      Command.Free;
    end;
    BattleStartTurn := -1;
    BattleItemsBefore := nil;
    NoteResultSent(rkBattle);
  end;
  CoopSetParked(ParkNone);
end;

procedure CoopBattleLeft;
begin
  BattleStartTurn := -1;
  BattleItemsBefore := nil;
  CoopSetParked(ParkNone);
end;

function DockedWithTerron: Boolean;
begin
  Result := (CoopRole = crClient) and (Galaxy <> nil) and (GetPlayer <> nil) and (TerronShip <> nil)
      and GetPlayer.IsDockedToShip and (GetPlayer.DockedTo = TerronShip);
end;

function CoopTerronBattleDue: Boolean;
begin
  Result := DockedWithTerron and not ResultWait and (LocalParked = ParkNone) and (GetPlayer.Order <> soTakeoff)
      and not TerronShip.DestroyQueued;
  if Result then
    LogGameMessage(gllInfo, 'net', WideFormat('%s is docked with the Terron on day %d: its battle begins',
        [GetPlayer.Name, Galaxy.CurrentTurn]));
end;

procedure CoopSendTerronBattleResult(MapId, Mode: Integer; const Statistics: TPlanetBattleStatistics);
begin
  CoopSendBattleResult(pbTerron, MapId, 1, Mode, Statistics, 0);
end;

function CoopTerronTakeoffDue: Boolean;
begin
  Result := DockedWithTerron and not ResultWait and (LocalParked = ParkNone) and (GetPlayer.Order = soTakeoff)
      and (Pending = nil) and (Loading = nil);
end;

function CoopArcadeDue: Boolean;
var
  Hole: Cardinal;
begin
  Result := False;
  if (CoopRole <> crClient) or (Galaxy = nil) or (GetPlayer = nil) then
    Exit;
  if not GetPlayer.InHyperspace or (GetPlayer.Order <> soJumpHole) or not (GetPlayer.OrderTarget is THole) then
  begin
    // Out of the hole: the next one has its arcade again.
    ArcadeHoleId := 0;
    Exit;
  end;
  Hole := THole(GetPlayer.OrderTarget).Id;
  // A hole without an arcade of its own still has a script's that the host's day asked for at its
  // entry (as RequestHyperspaceScreen in single play).
  if (Hole = ArcadeHoleId)
      or ((Pos('SkipAB', THole(GetPlayer.OrderTarget).ArcadeMapName) = 1) and (LocalArcadeRequest = nil)) then
    Exit;
  // CoopArcadeStarted notes the hole: asking changes nothing (the film asks before its end too).
  Result := True;
end;

procedure CoopArcadeStarted;
begin
  if (Galaxy = nil) or (GetPlayer = nil) then
    Exit;
  CoopSetParked(ParkArcade);
  ArcadeActive := CoopRole = crClient;
  // A script's arcade in a hole is that hole's (the script's took its place in single play too),
  // however it opened.
  if ArcadeActive and GetPlayer.InHyperspace and (GetPlayer.Order = soJumpHole) and (GetPlayer.OrderTarget is THole) then
    ArcadeHoleId := THole(GetPlayer.OrderTarget).Id;
  if ArcadeActive then
    ArcadeStart := NoteArcadeStart(GetPlayer);
end;

function CoopArcadeFinished(Script: TObject; Status: Integer): Boolean;
var
  Command: TBufEC;
  ScriptIndex: Integer;
begin
  Result := False;
  if ArcadeActive and (Galaxy <> nil) and (GetPlayer <> nil) then
  begin
    if Script <> nil then
      ScriptIndex := Galaxy.Scripts.IndexOf(Script)
    else
      ScriptIndex := -1;
    Command := TBufEC.Create;
    try
      WriteArcadeResult(Command, GetPlayer, ArcadeStart, ScriptIndex, Status);
      if Script <> nil then
        SendCommand(Command, WideFormat('arcade result: hull %d, script %d, GABStatus %d',
            [GetPlayer.GetHull.HullPoints, ScriptIndex, Status]))
      else
        SendCommand(Command, WideFormat('arcade result: hull %d', [GetPlayer.GetHull.HullPoints]));
    finally
      Command.Free;
    end;
    NoteResultSent(rkArcade);
    Result := Script <> nil;
    ArcadeActive := False;
    // Keller's talk in the arcade, held until now (FlushDialogTrace).
    FlushDialogTrace;
  end;
  ArcadeActive := False;
  CoopSetParked(ParkNone);
end;

function SameBuffers(A, B: TBufEC): Boolean;
begin
  Result := (A <> nil) and (B <> nil) and (A.DataSize = B.DataSize)
      and ((A.DataSize = 0) or CompareMem(A.Data, B.Data, A.DataSize));
end;

procedure RememberLayout;
begin
  FreeAndNil(KnownLayout);
  LayoutHeld := False;
  if (CoopRole <> crClient) or (GetPlayer = nil) then
    Exit;
  if Galaxy.CurrentTurn > LastCommandTurn then
    OlderDaySequence := CommandSequence;
  KnownLayout := TBufEC.Create;
  WriteShipLayout(KnownLayout, GetPlayer);
end;

procedure CoopSendShipLayout(Hold: TShip);
var
  Layout: TBufEC;
begin
  if not CanSendCommand then
    Exit;
  if (Hold <> nil) and (Hold <> GetPlayer) and not CoopCarriesShip(Hold) then
  begin
    LogGameMessage(gllInfo, 'net', WideFormat('The hold of ship %d is not carried; only the ranger''s layout goes', [Hold.Id]));
    Hold := nil;
  end;
  Layout := TBufEC.Create;
  try
    WriteShipLayout(Layout, GetPlayer, Hold);
    if SameBuffers(Layout, KnownLayout) then
      Exit;
    if LayoutHeld then
    begin
      LogGameMessage(gllInfo, 'net', 'The ship layout waits for the next snapshot: the host refused a command');
      FreeAndNil(KnownLayout);
      KnownLayout := Layout;
      Layout := nil;
      Exit;
    end;
    if (Hold <> nil) and (Hold <> GetPlayer) then
      SendCommand(Layout, WideFormat('ship layout, %d items and %d artefacts, with the hold of ship %d',
          [GetPlayer.Inventory.Count, GetPlayer.Artefacts.Count, Hold.Id]))
    else
      SendCommand(Layout, WideFormat('ship layout, %d items and %d artefacts', [GetPlayer.Inventory.Count, GetPlayer.Artefacts.Count]));
    FreeAndNil(KnownLayout);
    KnownLayout := Layout;
    Layout := nil;
  finally
    Layout.Free;
  end;
end;

procedure ClientCommandResult(Payload: TBufEC);
var
  Sequence: Cardinal;
  Done, Dialogue: Boolean;
  Text: UnicodeString;
  I: Integer;
begin
  Sequence := Payload.GetUInt32;
  Done := Payload.GetByte <> 0;
  Text := Payload.ReadWideString;
  Dialogue := False;
  for I := 0 to High(DialogueSequences) do
    if DialogueSequences[I] = Sequence then
    begin
      Dialogue := True;
      DialogueSequences[I] := DialogueSequences[High(DialogueSequences)];
      SetLength(DialogueSequences, Length(DialogueSequences) - 1);
      Break;
    end;
  if ResultWait and (Sequence = ResultSequence) then
  begin
    // Every snapshot from now on has the result in it; one is on its way.
    ResultAnswered := True;
    FreeAndNil(ResultPayload);
    if Pending <> nil then
    begin
      Inc(StaleDropped);
      LogGameMessage(gllInfo, 'net', Format('Snapshot %d dropped: made before the host took the minigame''s result', [PendingSequence]));
      ForgetPending;
    end;
  end
  // p10-screens: the day held here does not have this command's effect yet, the next one does.
  else if CoopStandingOrders and (Galaxy <> nil) and (GetPlayer <> nil) and DockedApart(GetPlayer) then
  begin
    DropOldPending(Format('made before the host answered command %d', [Sequence]));
    if not Done then
    begin
      // This copy is ahead of the host's galaxy: it takes the host's as soon as it can.
      CatchUpNow := True;
      DayWanted := True;
    end;
  end;
  CommandsOut := Max(0, CommandsOut - 1);
  LastAnswerAt := GetTickCount64;
  if Done then
  begin
    Inc(CommandsDone);
    if Dialogue then
      Inc(DialoguesDone);
    LogGameMessage(gllInfo, 'net', WideFormat('The host did command %d: %s', [Sequence, Text]));
  end
  else
  begin
    Inc(CommandsDenied);
    if (Sequence > OlderDaySequence) or (Galaxy = nil) or (GetPlayer = nil) or DockedApart(GetPlayer) then
      LayoutHeld := True;
    Insert(Text, PendingRefusals, Length(PendingRefusals));
    LogGameMessage(gllWarning, 'net', WideFormat('The host refused command %d: %s', [Sequence, Text]));
  end;
end;

procedure ClientOrdersTaken(Payload: TBufEC);
var
  Turn: Integer;
  Taken: Boolean;
  Text: UnicodeString;
begin
  Turn := Payload.GetInt32;
  Taken := Payload.GetByte <> 0;
  Text := Payload.ReadWideString;
  if OrdersAwaited > 0 then
    Dec(OrdersAwaited);
  OrdersUnanswered := OrdersAwaited > 0;
  LastOrdersTaken := Taken;
  // Given during the film after the turn's orders went (p10-orders), too late: the first ones count, and
  // these go over to the next day.
  if not Taken and (Galaxy <> nil) and (GetPlayer <> nil) and GetPlayer.InNormalSpace and (FilmOrdersTurn = Turn) then
  begin
    LogGameMessage(gllInfo, 'net', WideFormat('The changed orders came too late for day %d: %s', [Turn, Text]));
    Exit;
  end;
  if Taken and (OrdersAwaited = 0) and SameBytes(GivenOrders, SentOrders) then
    FreeAndNil(GivenOrders);
  OrdersForTurn := -1;
  if Taken then
    OrdersForTurn := Payload.GetInt32;
  if CoopStandingOrders and Taken and (Pending <> nil) and (PendingTurn <= OrdersForTurn)
      and (PendingPlaceFlags and PlaceFlagGameOver = 0) and (OrdersForTurn > Turn) then
  begin
    DropOldPending(Format('the ranger''s orders count for day %d', [OrdersForTurn]));
    DayWanted := False;
  end;
  // Too late from a planet or station (the ranger is not there any more): the day as it is now.
  if not Taken and (Pending = nil) and (Galaxy <> nil) and (GetPlayer <> nil) and DockedApart(GetPlayer) then
  begin
    SubmittedTurn := -1;
    Withdrawn := True;
    CatchUpNow := True;
    DayWanted := True;
  end;
  if Taken then
  begin
    Inc(OrdersTaken);
    LogGameMessage(gllInfo, 'net', Format('The host took the orders for day %d', [Turn]));
  end
  else
    LogGameMessage(gllWarning, 'net', WideFormat('The host did not take the orders for day %d: %s', [Turn, Text]));
end;

procedure ClientWithdrawn(Payload: TBufEC);
var
  Turn: Integer;
  Taken: Boolean;
begin
  Turn := Payload.GetInt32;
  Taken := Payload.GetByte <> 0;
  if Turn <> WithdrawTurn then
    Exit;
  WithdrawTurn := -1;
  if Taken and (Galaxy <> nil) and (Turn = Galaxy.CurrentTurn) and (Pending = nil) then
  begin
    Withdrawn := True;
    SubmittedTurn := -1;
    OrdersForTurn := -1;
    // A guest that held its days (p10-screens) has none of them now.
    if NewestDay > Galaxy.CurrentTurn then
      DayWanted := True;
    Inc(Withdrawals);
    LogGameMessage(gllInfo, 'net', Format('The host gave back the orders for day %d', [Turn]));
  end
  else
    LogGameMessage(gllInfo, 'net', Format('The host kept the orders for day %d', [Turn]));
end;

procedure NoteDayShown; forward;

// The loaded snapshot's ack goes before anything made on the new copy: the host then forgets the ids of
// items the old copy made.
procedure TakeAck;
begin
  if InterLockedExchange(AckReady, 0) <> 0 then
    if Server <> nil then
    begin
      SubmittedTurn := -1;
      // Back with the host's galaxy after a lost connection (p7-reconnect): said in the chat, with
      // what it undid of this copy's actions the host never had.
      if HostLost then
      begin
        AddChatLine(LocalizedText('Coop.HostBack'));
        if UnansweredLost + OfflineDropped > LostTold then
        begin
          AddChatLine(LocalizedText('Coop.ActionsUndone'));
          LostTold := UnansweredLost + OfflineDropped;
        end;
      end;
      HostLost := False;
      NotifyHostLost := False;
      SendAck;
    end;
end;

// p12-refusals: a planetary battle takes as long as the player likes, and the days go by meanwhile. The
// government that thanks for it is shown again on the day with the result in it: its next offers, the
// reward item and the money are then the host's (they were of the battle's first day, and what the
// player did with them was refused).
function CanReopenGovernment: Boolean;
begin
  Result := InPlaceDays and (CurrentScreenId = screenGovernment) and (GovernmentScreen.BattleOutcome <> 0)
      and (Loading = nil) and (WaitParent = nil) and not ResultWait and not CoopTestHoldSnapshots
      and (LocalParked = ParkNone) and (CommandsOut = 0) and not DialogTracePending and not OrdersUnanswered
      and (AckReady = 0) and (Galaxy <> nil) and (GetPlayer <> nil) and DockedApart(GetPlayer)
      and (SubmittedTurn <> Galaxy.CurrentTurn) and ScreenAtRest and NavigationFree and not MemorySnapshotActive
      and not IsTurnCalculationRunning and not HasPendingScriptRequests;
end;

// Client (p13-bubbles): what the player did with the bubbles and the journal goes to the host.
var
  NotesLookAt: QWord = 0;
  NotesPeer: Integer = -1;

procedure NotesTick(Now: Boolean);
var
  Notes: TBufEC;
begin
  if (CoopRole <> crClient) or (Galaxy = nil) or (GetPlayer = nil) or (Loading <> nil) or MemorySnapshotActive
      or IsTurnCalculationRunning or (CurrentScreenId in [screenNone, screenMainMenu, screenLoad, screenGameLoad])
      or (not Now and (GetTickCount64 < NotesLookAt)) then
    Exit;
  NotesLookAt := GetTickCount64 + 300;
  NotesLook(GetPlayer);
  if (Server = nil) or Server.IsClosed or (Slot < 0) then
    Exit;
  if NotesPeer <> Server.Id then
  begin
    NotesPeer := Server.Id;
    NotesSendAgain;
  end;
  Notes := NotesToSend;
  if Notes <> nil then
    try
      Server.Send(cmNotes, Notes);
    finally
      Notes.Free;
    end;
end;

procedure ClientTick;
var
  Shop: TGameScreenId;
begin
  NotesTick(False);
  if (Server = nil) and not Rejected and not CoopConnecting and (GetTickCount64 >= ReconnectAt) then
    CoopStartConnecting(JoinHost, Port, 1000);
  TakeAck;
  if DialogTracePending then
    FlushDialogTrace;
  NoteDayShown;
  DayRequestTick;
  // p10-stops: the film of the day is over, this copy stands at its orders: the auto-pause now.
  if CoopAlertDue and (AlertAskedTurn <> DueAlertTurn) and (CurrentScreenId = screenStarMap)
      and (StarMapScreen.Mode = smmOrders) and (Loading = nil) then
  begin
    AlertAskedTurn := DueAlertTurn;
    RequestClock(ClockAlert, DueAlertTurn and $FF);
  end;
  if (Pending <> nil) and CanReopenGovernment then
  begin
    GovernmentScreen.KeepBattleOutcome(PendingTurn);
    ApplyPending;
    ReturnScreenId := screenGovernment;
    Inc(GovernmentReopened);
    TMessageLoopGI(RegisteredScreens[CurrentScreenId]).RequestClose(1);
  end
  else if (Pending <> nil) and ClientCanApply then
  begin
    Shop := CurrentScreenId;
    ApplyPending;
    if (LoadingFromPlace <> 0) and (Shop in DockedScreens) then
      ReturnScreenId := Shop;
    TMessageLoopGI(RegisteredScreens[CurrentScreenId]).RequestClose(1);
  end;
end;

// The loaded game shows this client's own ranger: the active player, its star in detail,
// the screen where it is.
// Loader thread, after SelectOwnRanger: the film of this ranger's last day, if the host sent
// one, goes into PrimaryFilm, and the star map opens on it where the ship was at the day's
// start; a departure plays in the star the ship left (as in CoopHotSeat.HotSeatPassTurn).
procedure TakeLoadedFilm;
var
  FilmStar: TStar;
begin
  FilmReady := False;
  if (LoadingFilm = nil) or (GetPlayer = nil) or (LoadingFilmTurn + 1 <> Galaxy.CurrentTurn) then
    Exit;
  if LoadingFilmDeparture then
    FilmStar := DepartureStar(GetPlayer)
  else
    FilmStar := GetPlayer.CurrentStar;
  if FilmStar = nil then
    Exit;
  // p10-screens: a ranger that stays landed or docked goes on where it is, with no film of the star.
  if (LoadingFromPlace <> 0) and (LoadingFromPlace = CoopPlaceKey(GetPlayer)) then
    Exit;
  LoadingFilm.SetPosition(0);
  PrimaryFilm.LoadFromBuffer(LoadingFilm);
  // The film's day is not in its own format (TFilmFile keeps it beside the film).
  PrimaryFilm.Turn := LoadingFilmTurn;
  // The guest's own history of films (p13-delta): the host's was of the host's ranger.
  if (FilmHistory.LastEntry <> nil) and (FilmHistory.LastEntry.Turn >= LoadingFilmTurn) then
    FilmHistory.Clear;
  FilmHistory.AddFilm(PrimaryFilm);
  if LoadingFilmDeparture then
  begin
    PlayerStar := FilmStar;
    Galaxy.GenerateSpaceBackground(PlayerStar.BackgroundImage);
  end
  else
    FilmStar.InterruptLongTravel := LoadingFilmInterrupted;
  SpaceViewPosition := LoadingFilmView;
  StarMapScreen.SetMapCenterManually(TruncatePointF(SpaceViewPosition));
  RequestedScreenId := screenStarMap;
  FilmReady := True;
end;

procedure SelectOwnRanger;
var
  Human: TPlayer;
  OldStar: TStar;
begin
  if (LoadingSlot < 0) or (LoadingSlot >= Galaxy.HumanPlayers.Count) then
  begin
    LogGameMessage(gllWarning, 'net', Format('The host''s game has %d humans, none for slot %d; showing the host''s ranger',
        [Galaxy.HumanPlayers.Count, LoadingSlot]));
    Exit;
  end;
  Human := TPlayer(Galaxy.HumanPlayers[LoadingSlot]);
  if Human <> GetPlayer then
  begin
    SetActivePlayer(Human);
    OldStar := PlayerStar;
    if Human.CurrentStar <> nil then
      Galaxy.HandOverPlayerStar(Human.CurrentStar);
    if (PlayerStar <> OldStar) and (PlayerStar <> nil) then
      Galaxy.GenerateSpaceBackground(PlayerStar.BackgroundImage);
  end;
  PlayerHoldShip := GetPlayer;
  RememberLayout;
  DropDialogTrace;
  DialogTraceEnabled := True;
  RefreshPlayerHoldView(False);
  StarMapWeaponPanelOpen := False;
  SpaceViewPosition := GetPlayer.Position;
  StarMapScreen.SetMapCenterManually(TruncatePointF(SpaceViewPosition));
  RequestedScreenId := PlayerScreen(GetPlayer);
end;

// Loader thread, after TakeLoadedFilm (p13-camera): a new day in the star the map showed leaves the map
// where it was, following the ship or where the player scrolled it. Any other day begins at the ship.
procedure KeepView;
begin
  if RequestedScreenId <> screenStarMap then
    Exit;
  if (KeptViewStar <> 0) and (PlayerStar <> nil) and (PlayerStar.Id = KeptViewStar) then
  begin
    StarMapScreen.SetMapCenter(KeptViewCenter);
    SpaceViewPosition := PointToPointF(KeptViewCenter);
    FilmCameraFollow := KeptViewFollow;
    Inc(ViewsKept);
  end
  else
    FilmCameraFollow := ViewFollowShip;
end;

function CoopSnapshotLoadPending: Boolean;
begin
  Result := Loading <> nil;
end;

// --coop-test-desync: spoil the loaded galaxy as a desync would, in a planet of the first star
// and in the money of the host's first human (its ship).
procedure SpoilForTest;
var
  Planet: TPlanet;
  Human: TPlayer;
begin
  Planet := TPlanet(TStar(Galaxy.Stars[0]).Planets[0]);
  Planet.WaterExplored := Planet.WaterExplored + 1;
  Human := TPlayer(Galaxy.HumanPlayers[0]);
  Human.SetMoney(Human.Money + 1);
  LogGameMessage(gllWarning, 'net', WideFormat('Test: day %d spoiled in planet %d %s and %s''s money',
      [Galaxy.CurrentTurn, Planet.Id, Planet.Name, Human.Name]));
end;

// p7-hash: after a mismatch, the objects whose bytes differ from the host's table, logged here
// and kept for the ack.
procedure FindStateDiffs;
var
  Own: TStateTable;
  Diffs: TStateDiffs;
  I: Integer;
begin
  StateFingerprintTable(@Own);
  Diffs := CompareStateTables(LoadingTable, Own);
  Inc(ClientDiffs, Length(Diffs));
  if Length(LoadingTable) = 0 then
    LogGameMessage(gllWarning, 'net', 'The snapshot came with no state table')
  else
    LogGameMessage(gllWarning, 'net', Format('%d of %d objects differ from the host''s', [Length(Diffs), Length(LoadingTable)]));
  for I := 0 to Min(High(Diffs), MaxStateDiffs - 1) do
    LogGameMessage(gllWarning, 'net', WideFormat('  differs: %s', [DescribeStateDiff(Diffs[I])]));
  if Length(Diffs) > MaxStateDiffs then
    SetLength(Diffs, MaxStateDiffs);
  AckDiffs := Diffs;
end;

function CoopLoadPendingSnapshot: Boolean;
var
  StartedAt: QWord;
  Fingerprint: Cardinal;
begin
  StartedAt := GetTickCount64;
  try
    CoopKeepSavedWealthStats := True;
    try
      CoopRetireGalaxies := InPlaceDays;
      Result := LoadGameFromSaveImage(Loading, WideFormat('co-op snapshot %d', [LoadingSequence]));
    finally
      CoopKeepSavedWealthStats := False;
    end;
    if not Result then
      Exit;
    if Galaxy.CurrentTurn = TestDesyncTurn then
      SpoilForTest;
    CoopLoadMark('films');
    Fingerprint := StateFingerprint;
    CoopLoadMark('fingerprint');
    SetLength(AckDiffs, 0);
    AckMs := GetTickCount64 - StartedAt;
    Inc(LoadMsSum, AckMs);
    AckSequence := LoadingSequence;
    AckTurn := Galaxy.CurrentTurn;
    AckFingerprint := Fingerprint;
    Inc(Applied);
    AppliedTurn := Galaxy.CurrentTurn;
    if Fingerprint = LoadingFingerprint then
    begin
      Inc(Matched);
      LogGameMessage(gllInfo, 'net', Format('Snapshot %d of day %d loaded in %d ms; fingerprint %.8x matches the host',
          [AckSequence, AckTurn, AckMs, Fingerprint]));
    end
    else
    begin
      Inc(Mismatched);
      LogGameMessage(gllWarning, 'net', Format('Snapshot %d of day %d loaded with fingerprint %.8x, the host had %.8x',
          [AckSequence, AckTurn, Fingerprint, LoadingFingerprint]));
      FindStateDiffs;
    end;
    CoopLoadMark('');
    SelectOwnRanger;
    TakeCarriedOrders;
    CoopLoadMark('ranger');
    TakeLoadedFilm;
    KeepView;
    NotesLoaded(GetPlayer);
    CoopLoadMark('film');
    if CoopMeasureLoad then
      LogGameMessage(gllInfo, 'net', 'Load of the day by parts, ms: ' + CoopTakeLoadMarks);
    InterLockedExchange(AckReady, 1);
  finally
    FreeAndNil(Loading);
    FreeAndNil(LoadingFilm);
  end;
end;

procedure CoopStartLoadedFilm;
var
  Bound: Integer;
  Unmatched: WideString;
begin
  if not FilmReady then
    Exit;
  FilmReady := False;
  if (GetPlayer = nil) or (PlayerStar = nil) or (RequestedScreenId <> screenStarMap) then
    Exit;
  Bound := BindFilmToStar(PrimaryFilm, PlayerStar, Unmatched);
  StarMapScreen.ResumeMode := smrTurnFilm;
  StarMapScreen.CoopReplayingFilm := True;
  StarMapScreen.CoopDepartureReplay := LoadingFilmDeparture;
  Inc(FilmsStarted);
  if GetPlayer.InHyperspace and not LoadingFilmDeparture then
    Inc(HyperspaceFilms);
  FilmStartedAt := GetTickCount64;
  LogGameMessage(gllInfo, 'net', WideFormat('%s watches the film of day %d in %s: %d commands, %d of %d objects in the star; made for the film: %s',
      [GetPlayer.Name, PrimaryFilm.Turn, PlayerStar.Name, PrimaryFilm.CommandCount, Bound, PrimaryFilm.ObjectCount, Unmatched]));
end;

// Client (p10-inplace; the p7-delta experiment before): what fGameLoad does for a snapshot, done
// between two screens on this thread, with no load screen: the old screen has closed (as before a
// memory snapshot's restore), the snapshot loads, and the screen of the new day opens. The first
// snapshot of a session (from the main menu, no galaxy yet) still goes through fGameLoad.
// Images of a space screen not cached yet: a few (a new ship in the star) load here, at most
// ~0.1 s; more (the first day in a star, 1.5-3.5 s) load on the short load screen with its progress
// bar, as after a take-off. Music: the screen that opens chooses it by the ranger's place
// (SelectMusic in the OnOpen of the planet, hangar and station screens; the star map's with the
// day's film, or the message loop's when nothing plays), and a track of the same category goes on.
var
  InPlaceMusicFile: WideString = '';

function ApplyDayInPlace: Boolean;
var
  StartedAt, AssetsAt: QWord;
  Target: TGameScreenId;
  Loads: TList;
  Missing, I: Integer;
  Way: string;
  MusicFile: WideString;
begin
  Result := False;
  if not InPlaceDays or (CoopRole <> crClient) or (Loading = nil) then
    Exit;
  if (Galaxy = nil) or (CurrentScreenId = screenMainMenu) then
    Exit;
  Result := True;
  StartedAt := GetTickCount64;
  // What the screens of the last day chose (the track changes only with the ranger's place).
  if MusicEnabled then
  begin
    // The music thread sets it under this lock.
    MusicManager.ControlLock.Enter;
    try
      MusicFile := MusicManager.CurrentFileName;
    finally
      MusicManager.ControlLock.Leave;
    end;
    if MusicFile <> InPlaceMusicFile then
    begin
      InPlaceMusicFile := MusicFile;
      LogGameMessage(gllInfo, 'audio', WideFormat('Music before day %d applies: %s on screen %d',
          [Galaxy.CurrentTurn + 1, ExtractFileName(MusicFile), Ord(CurrentScreenId)]));
    end;
  end;
  if not CoopLoadPendingSnapshot then
  begin
    LogGameMessage(gllError, 'net', 'The host''s day could not be loaded in place; back to the main menu');
    RequestedScreenId := screenMainMenu;
    Exit;
  end;
  StarMapScreen.ResumeMode := smrOrders;
  CoopStartLoadedFilm;
  // p10-screens: still at the same place, the shop or hangar opens again.
  if (ReturnScreenId <> screenNone) and (LoadingFromPlace <> 0) and (GetPlayer <> nil)
      and (LoadingFromPlace = CoopPlaceKey(GetPlayer)) and not PlaceCaptured(GetPlayer) and not HasPendingScriptRequests
      and not Galaxy.CoopGameOver then
    RequestedScreenId := ReturnScreenId;
  ReturnScreenId := screenNone;
  Galaxy.CheckIntegrityChecksumAndSetStatus(555);
  Target := RequestedScreenId;
  AssetsAt := GetTickCount64;
  Missing := 0;
  Way := 'in place';
  if ScreenUsesCompositeLoadAssets(Target) then
  begin
    if CacheLoader.IsRunning then
      CacheLoader.WaitForIdle(INFINITE);
    Loads := TList.Create;
    try
      QueueSpaceLoadingAssets(Loads, GameLoadScreen.RootUiObject);
      Missing := Loads.Count;
      if Missing > InPlaceImageLimit then
      begin
        // The load screen queues them again for its own progress bar.
        for I := 0 to Loads.Count - 1 do
          TObject(Loads[I]).Free;
        Loads.Clear;
        ScreenLoadMode := 2;
        PostLoadScreenId := Target;
        RequestedScreenId := screenLoad;
        Inc(InPlaceLoadScreens);
        Way := 'with the short load screen';
      end
      else
        LoadPendingAssets(Loads);
    finally
      Loads.Free;
    end;
  end;
  Inc(InPlaceApplied);
  LogGameMessage(gllInfo, 'net', Format('Day %d applied %s in %d ms (%d images not cached, %d ms of it); next screen %d',
      [Galaxy.CurrentTurn, Way, GetTickCount64 - StartedAt, Missing, GetTickCount64 - AssetsAt, Ord(Target)]));
end;

// Globals.CoopScreenChangeHook (p10-screens): the ranger goes from one screen of its planet or station to
// another; the newest day held loads in between and the screen asked for opens on it.
procedure CatchUpBetweenScreens;
var
  Target: TGameScreenId;
  Day: Integer;
begin
  if (CoopRole <> crClient) or not InPlaceDays or (Pending = nil) or (Loading <> nil) or CoopTestHoldSnapshots
      or ResultWait or (LocalParked <> ParkNone) or (WaitParent <> nil) or (AckReady <> 0) then
    Exit;
  if not (RequestedScreenId in DockedScreens) or not (PreviousScreenId in DockedScreens) or ExitScreenLoop then
    Exit;
  if (Galaxy = nil) or (GetPlayer = nil) or not DockedApart(GetPlayer) or (SubmittedTurn = Galaxy.CurrentTurn)
      or (CommandsOut > 0) or OrdersUnanswered or TalkSessionOpen or MemorySnapshotActive or IsTurnCalculationRunning
      or HasPendingScriptRequests then
    Exit;
  // What the closed screen did is not with the host yet; this day goes to waste, the next has it.
  if DialogTracePending then
  begin
    FlushDialogTrace;
    Exit;
  end;
  Target := RequestedScreenId;
  Day := Galaxy.CurrentTurn;
  ApplyPending;
  ReturnScreenId := Target;
  if not ApplyDayInPlace then
    Exit;
  Inc(DaysCaughtUp);
  if (Galaxy <> nil) and (GetPlayer <> nil) then
    LogGameMessage(gllInfo, 'net', WideFormat('%s caught up from day %d to day %d between two screens',
        [GetPlayer.Name, Day, Galaxy.CurrentTurn]));
end;

// The first screen that shows a new day after it began to apply (both ways of applying).
procedure NoteDayShown;
var
  Ms: QWord;
begin
  if (ApplyStartedAt = 0) or (Loading <> nil) or (Galaxy = nil)
      or (CurrentScreenId in [screenNone, screenLoad, screenGameLoad]) then
    Exit;
  Ms := GetTickCount64 - ApplyStartedAt;
  ApplyStartedAt := 0;
  // The gap between two films (p10-pipeline); a day with no film before or after it has none.
  if FilmFollows and (FilmEndedAt <> 0) and (CurrentScreenId = screenStarMap) and StarMapScreen.CoopReplayingFilm then
  begin
    FilmGapMs := GetTickCount64 - FilmEndedAt;
    FilmGapMax := Max(FilmGapMax, FilmGapMs);
    LogGameMessage(gllInfo, 'net', Format('Gap before the film of day %d: %d ms', [Galaxy.CurrentTurn - 1, FilmGapMs]));
  end;
  FilmEndedAt := 0;
  FilmFollows := False;
  Inc(DaysShown);
  Inc(ShowMsSum, Ms);
  if Ms > ShowMsMax then
    ShowMsMax := Ms;
  LogGameMessage(gllInfo, 'net', Format('Day %d shown on screen %d %d ms after it began to apply (%s)',
      [Galaxy.CurrentTurn, Ord(CurrentScreenId), Ms, BoolToStr(InPlaceDays, 'in place', 'load screen')]));
  LogGameMessage(gllInfo, 'net', Format('%d days shown: %d ms on average, %d at most; loading alone %d ms on average',
      [DaysShown, ShowMsSum div DaysShown, ShowMsMax, LoadMsSum div Max(1, Applied)]));
end;

procedure CoopNoteAutoTravel;
begin
  Inc(AutoTravelDays);
end;

procedure CoopNoteStandingStop;
begin
  Inc(StandingStops);
end;

function CoopLastOrdersDocked: Boolean;
begin
  Result := LastOrdersDocked;
end;

procedure CoopNetworkFilmFinished;
begin
  CoopNoteFilmEnd;
  Inc(FilmsFinished);
  LastFilmMs := FilmEndedAt - FilmStartedAt;
  LogGameMessage(gllInfo, 'net', Format('Film of day %d played to its end in %d ms (speed %d): %d frames, the longest %.1f ms',
      [SecondaryFilm.Turn, LastFilmMs, ClockSpeed, StarMapScreen.FilmFrames, StarMapScreen.FilmLongestFrameMs]));
end;

{ both }

{ a captured planet (checklist p5-conflicts) }

type
  TCapturedPlanetExit = class
    // UserData: the screen that scheduled the timer.
    procedure Tick(Timer: PCallbackTimerGI; UserData: PtrInt);
  end;

var
  CapturedPlanetExit: TCapturedPlanetExit = nil;
  CapturedPlanetExits: Integer = 0;

function OnCapturedPlanet: Boolean;
begin
  Result := (Galaxy <> nil) and (GetPlayer <> nil) and (GetPlayer.CurrentPlanet <> nil)
      and (GetPlayer.CurrentStar <> nil) and ((GetPlayer.CurrentStar.ControlFaction = sfDominators)
      or (GetPlayer.CurrentPlanet.OwnerId = oiDominator));
end;

// A moment after the screen opened (OnOpen is not the place for a modal or a day's wait).
procedure TCapturedPlanetExit.Tick(Timer: PCallbackTimerGI; UserData: PtrInt);
var
  Loop: TMessageLoopGI;
  Text: WideString;
begin
  Loop := TMessageLoopGI(UserData);
  Loop.CancelCallbackTimer(Timer);
  if ExitScreenLoop or (Loop.ExitCode <> 0) or not OnCapturedPlanet then
    Exit;
  Text := LocalizedText('Coop.PlanetCaptured');
  ReplaceTextToken(Text, '<Planet>', GetPlayer.CurrentPlanet.Name, TextHighlightColorTag);
  ShowMessageBoxGI(Loop, Text, mbgOK);
  if ExitScreenLoop or (Loop.ExitCode <> 0) or not OnCapturedPlanet then
    Exit;
  Inc(CapturedPlanetExits);
  LogGameMessage(gllInfo, 'net', WideFormat('%s takes off from %s, which the Klissans hold',
      [GetPlayer.Name, GetPlayer.CurrentPlanet.Name]));
  if not HangarScreen.TryTakeOff then
    RequestedScreenId := screenHangar;
  Loop.RequestClose(1);
end;

function CoopLeaveCapturedPlanet(Screen: TObject): Boolean;
begin
  Result := CoopCapsulesEnabled and OnCapturedPlanet and (Screen is TMessageLoopGI);
  // A server's screen only follows its guest, who takes off on its own copy (p10-screens).
  if not Result or CoopUnattended then
    Exit;
  if CapturedPlanetExit = nil then
    CapturedPlanetExit := TCapturedPlanetExit.Create;
  TMessageLoopGI(Screen).ScheduleCallbackTimer(300, 300, CapturedPlanetExit.Tick, PtrInt(Screen));
end;

{ parking (checklist p5-parked) }

function ParkKindName(Kind: Byte): string;
begin
  case Kind of
    ParkNone: Result := 'the galaxy';
    ParkQuest: Result := 'a text quest';
    ParkBattle: Result := 'a planetary battle';
    ParkArcade: Result := 'the arcade';
  else
    Result := Format('minigame %d', [Kind]);
  end;
end;

// Host: the slot of a human other than ExceptSlot that fights a planetary battle on the planet
// PlanetId (the host's own is slot 0), -1 none (p5-lock).
function HostBattleHolder(PlanetId: Cardinal; ExceptSlot: Integer): Integer;
var
  I: Integer;
  Peer: TCoopPeer;
begin
  Result := -1;
  if PlanetId = 0 then
    Exit;
  if (ExceptSlot <> 0) and (LocalParked = ParkBattle) and (LocalParkPlanet = PlanetId) then
    Exit(0);
  for I := 0 to Peers.Count - 1 do
  begin
    Peer := TCoopPeer(Peers[I]);
    if Peer.Welcomed and not Peer.IsClosed and (Peer.Slot <> ExceptSlot)
        and (Peer.Parked = ParkBattle) and (Peer.ParkPlanet = PlanetId) then
      Exit(Peer.Slot);
  end;
end;

// Client: the same as the last turn status has it.
function ClientBattleHolder(PlanetId: Cardinal): Integer;
var
  I: Integer;
begin
  Result := -1;
  if PlanetId = 0 then
    Exit;
  for I := 0 to MaxHumanPlayers - 1 do
    if (I <> Slot) and (ParkedMask and (1 shl I) <> 0)
        and (SlotParkKind[I] = ParkBattle) and (SlotParkPlanet[I] = PlanetId) then
      Exit(I);
end;

function SlotRangerName(Index: Integer): UnicodeString;
begin
  if (Galaxy <> nil) and (Index >= 0) and (Index < Galaxy.HumanPlayers.Count) then
    Result := TPlayer(Galaxy.HumanPlayers[Index]).Name
  else
    Result := IntToStr(Index + 1);
end;

// Host: a client's ranger goes into a minigame or comes back. The day no longer waits for it
// (PeerOwesOrders), and the others see it in the turn status.
procedure HostPark(Peer: TCoopPeer; Payload: TBufEC);
var
  Kind: Byte;
  Planet: Cardinal;
  Claim: Boolean;
  Holder: Integer;
  Human: TPlayer;
  Answer: TBufEC;
begin
  Kind := Payload.GetByte;
  if Kind > ParkArcade then
    raise Exception.CreateFmt('unknown minigame %d', [Kind]);
  Planet := Payload.GetUInt32;
  Claim := Payload.GetByte <> 0;
  if Claim then
  begin
    // p5-lock: a planetary battle is the planet's, one ranger at a time, in the order the host
    // gets the claims.
    Holder := -1;
    if Kind = ParkBattle then
      Holder := HostBattleHolder(Planet, Peer.Slot);
    Answer := TBufEC.Create;
    try
      Answer.AddByte(Kind);
      Answer.AddByte(Ord(Holder < 0));
      if Holder < 0 then
        Answer.AddByte($FF)
      else
        Answer.AddByte(Holder);
      Peer.Send(cmParkAnswer, Answer);
    finally
      Answer.Free;
    end;
    if Holder >= 0 then
    begin
      Inc(BattlesRefused);
      Human := PeerHuman(Peer);
      if Human <> nil then
        LogGameMessage(gllInfo, 'net', WideFormat('%s (peer %d) may not begin a planetary battle on planet %d: '
            + '%s fights there', [Human.Name, Peer.Id, Planet, SlotRangerName(Holder)]));
      Exit;
    end;
  end;
  if (Kind = Peer.Parked) and (Planet = Peer.ParkPlanet) then
    Exit;
  Peer.Parked := Kind;
  Peer.ParkPlanet := Planet;
  Human := PeerHuman(Peer);
  if Human <> nil then
    LogGameMessage(gllInfo, 'net', WideFormat('%s (peer %d) goes into %s', [Human.Name, Peer.Id, ParkKindName(Kind)]));
  PublishTurnStatus;
end;

// Client: tells the host where its ranger is; Claim asks for the planet's battle (p5-lock).
procedure SendPark(Claim: Boolean = False);
var
  Payload: TBufEC;
begin
  if (Server = nil) or (Slot < 0) then
    Exit;
  Payload := TBufEC.Create;
  try
    Payload.AddByte(LocalParked);
    Payload.AddDWord(LocalParkPlanet);
    Payload.AddByte(Ord(Claim));
    Server.Send(cmPark, Payload);
  finally
    Payload.Free;
  end;
end;

procedure CoopSetParked(Kind: Byte);
begin
  if (CoopRole = crNone) or (Kind = LocalParked) then
    Exit;
  LocalParked := Kind;
  LocalParkPlanet := 0;
  if (Kind in [ParkQuest, ParkBattle]) and (Galaxy <> nil) and (GetPlayer <> nil) and (GetPlayer.CurrentPlanet <> nil) then
    LocalParkPlanet := GetPlayer.CurrentPlanet.Id;
  if GetPlayer <> nil then
    LogGameMessage(gllInfo, 'net', WideFormat('%s goes into %s', [GetPlayer.Name, ParkKindName(Kind)]));
  if CoopRole = crClient then
    SendPark
  else if Peers <> nil then
    PublishTurnStatus;
end;

procedure TakeMessages;
var
  Message: TCoopMessage;
  Peer: TCoopPeer;
  Text: UnicodeString;
  Reason: Word;
  TimerLeft: Cardinal;
  I, Unanswered: Integer;
begin
  repeat
    Message := CoopTakeMessage;
    if Message = nil then
      Exit;
    try
      Peer := Message.Peer;
      case Message.Kind of
        cmConnected:
          begin
            Peers.Add(Peer);
            if CoopRole = crClient then
            begin
              Server := Peer;
              SendHello;
            end;
          end;
        cmDisconnected:
          begin
            if Peer.LinkLost then
              LogGameMessage(gllInfo, 'net', Format('Peer %d (%s) disconnected (link lost)', [Peer.Id, Peer.Address]))
            else
              LogGameMessage(gllInfo, 'net', Format('Peer %d (%s) disconnected', [Peer.Id, Peer.Address]));
            Peers.Remove(Peer);
            if Peer.LinkLost then
              Inc(LinksLost);
            // Host: a guest out of reach during the game (p7-reconnect); its ranger waits for it.
            if (CoopRole = crHost) and Peer.Welcomed and (Galaxy <> nil) and (Peer.Slot >= FirstGuestSlot)
                and not SlotOccupied(Peer.Slot) then
              AddChatLine(LocalizedText('Coop.GuestLost') + ': ' + ChatSpeaker(Peer.Slot, ''));
            if (CoopRole = crHost) and Peer.Welcomed and not IsTurnCalculationRunning then
              PublishTurnStatus;
            if MenuRoom and (CoopRole = crHost) and (ContinueRoom or not RoomLocked) and Peer.Welcomed then
            begin
              // A loaded save's ranger stays in the room for its guest to come back (p7-save).
              if not ContinueRoom then
                ClearRoomPlace(Peer.Slot);
              RoomReady[Peer.Slot] := False;
              PublishRoster;
            end;
            if Peer = Server then
            begin
              if (Slot >= 0) and not Rejected and ((Applied > 0) or (Loading <> nil) or (Pending <> nil)) then
              begin
                HostLost := True;
                // A server loading its administrator's save closes the link (p8-admin): the guest
                // was told and comes back by itself, with no message.
                NotifyHostLost := not ServerLoadAnnounced;
                // What the host has not answered may never have reached it (p7-reconnect); the
                // result of a minigame goes again (ResultPayload), the rest the next galaxy undoes.
                Unanswered := CommandsIssued - CommandsDone - CommandsDenied;
                if ResultWait and not ResultAnswered and (ResultPayload <> nil) then
                  Dec(Unanswered);
                if Unanswered > UnansweredLost then
                  UnansweredLost := Unanswered;
              end;
              Server := nil;
              Slot := -1;
              CommandsOut := 0;
              OrdersUnanswered := False;
              OrdersAwaited := 0;
              OrdersForTurn := -1;
              DayWanted := False;
              NewestDay := -1;
              // The pause was the host's: the film goes on to its end (p10-clock).
              ApplyClock(ClockSpeed, False, -1);
              ReconnectAt := GetTickCount64 + ReconnectDelayMs;
            end;
            Peer.Free;
          end;
        cmHello:
          if CoopRole = crHost then
            HostHello(Peer, Message.Payload);
        cmSnapshotAck:
          if CoopRole = crHost then
            HostAck(Peer, Message.Payload);
        cmRoomState:
          if MenuRoom and (CoopRole = crClient) then ReadRoomState(Message.Payload);
        cmRoomChange:
          if CoopRole = crHost then
            HostRoomChange(Peer, Message.Payload);
        cmRoomRefused:
          if CoopRole = crClient then
          begin
            Inc(RoomRefusals);
            Reason := Message.Payload.GetByte;
            RoomRefusalReason := Message.Payload.GetByte;
            LogGameMessage(gllInfo, 'net', Format('The room refused change %d: reason %d', [Reason, RoomRefusalReason]));
          end;
        cmWelcome:
          if CoopRole = crClient then
          begin
            Message.Payload.GetWord;
            Slot := Message.Payload.GetByte;
            ServerLoadAnnounced := False;
            LogGameMessage(gllInfo, 'net', Format('Joined the host as slot %d (host is %d-bit)',
                [Slot, Message.Payload.GetByte * 8]));
            // Back after a lost connection while in a minigame: the host has to know again.
            if LocalParked <> ParkNone then
              SendPark;
            if LastSlot >= 0 then
            begin
              Inc(Reconnects);
              // A minigame's result the host has not answered goes again with its own sequence;
              // the host does not take the same result twice (p7-reconnect).
              if ResultWait and not ResultAnswered and (ResultPayload <> nil) then
              begin
                Server.Send(cmCommand, ResultPayload);
                Inc(ResultsResent);
                LogGameMessage(gllInfo, 'net', Format('The minigame''s result (command %d) sent again', [ResultSequence]));
              end;
            end;
            LastSlot := Slot;
          end;
        cmReject:
          if CoopRole = crClient then
          begin
            Reason := Message.Payload.GetWord;
            Text := Message.Payload.ReadWideString;
            LogGameMessage(gllWarning, 'net', WideFormat('The host refused this game (reason %d): %s', [Reason, Text]));
            Rejected := True;
            case Reason of
              RejectRoomMode: RoomError := LocalizedText('Coop.WrongMode');
              RejectSlot: RoomError := LocalizedText('Coop.SlotUnavailable');
              RejectSelection: RoomError := LocalizedText('Coop.InvalidRanger');
              RejectStarted: RoomError := LocalizedText('Coop.AlreadyStarted');
              RejectNameTaken: RoomError := LocalizedText('Coop.JoinNameTaken');
              RejectFull: RoomError := LocalizedText('Coop.JoinFull');
              RejectVersion: RoomError := LocalizedText('Coop.JoinVersion') + #13#10#13#10 + Text;
              // p8-admin: the server's administrator removed this guest or ended the game. In the
              // game the copy leaves for the main menu once the message is read (Tick).
              RejectKicked, RejectStopped:
                begin
                  if Reason = RejectKicked then
                    SessionEndText := LocalizedText('Coop.Kicked')
                  else
                    SessionEndText := LocalizedText('Coop.ServerStopped');
                  if Galaxy <> nil then
                    NotifySessionEnded := True
                  else
                    RoomError := SessionEndText;
                end;
            else
              RoomError := LocalizedText('Coop.JoinFailed') + #13#10 + Text;
            end;
            Peer.Close;
          end;
        cmFilm:
          if CoopRole = crClient then
            ClientFilm(Message.Payload);
        cmSnapshot:
          if CoopRole = crClient then
            ClientSnapshot(Message.Payload);
        cmOrders:
          if CoopRole = crHost then
            HostOrders(Peer, Message.Payload);
        cmOrdersTaken:
          if CoopRole = crClient then
            ClientOrdersTaken(Message.Payload);
        cmClock:
          if CoopRole = crHost then
          begin
            if Peer.Welcomed and (Peer.Slot >= 0) then
            begin
              I := Message.Payload.GetByte;
              HostSetClock(Peer.Slot, I, Message.Payload.GetByte);
            end;
          end
          else
          begin
            I := Message.Payload.GetByte;
            Reason := Message.Payload.GetByte;
            Unanswered := ShortInt(Message.Payload.GetByte);
            ApplyClock(I, Reason <> 0, Unanswered);
            AlertDoneTurn := Message.Payload.GetInt32;
            AutoPauseTurn := Message.Payload.GetInt32;
            SetLength(Alerts, Message.Payload.GetByte);
            for I := 0 to High(Alerts) do
            begin
              Alerts[I].Kind := Message.Payload.GetByte;
              Alerts[I].Slot := Message.Payload.GetByte;
              Alerts[I].Name := Message.Payload.ReadWideString;
              if AutoPauseTurn >= 0 then
                Inc(AlertsMade[Min(Alerts[I].Kind, akHull)]);
            end;
            if AutoPauseTurn >= 0 then
              Inc(AutoPauses);
            Inc(ClockChanges);
            LogGameMessage(gllInfo, 'net', Format('Clock: speed %d, paused %d (slot %d)', [ClockSpeed, Ord(ClockPaused), ClockBy]));
          end;
        cmPings:
          if CoopRole = crClient then
            ClientPings(Message.Payload);
        cmTurnStatus:
          if CoopRole = crClient then
          begin
            StatusTurn := Message.Payload.GetInt32;
            MissingMask := Message.Payload.GetByte;
            TimerLeft := Message.Payload.GetUInt32;
            if TimerLeft = $FFFFFFFF then
              ClientTimerTurn := -1
            else if ClientTimerTurn <> StatusTurn then
            begin
              ClientTimerTurn := StatusTurn;
              ClientDeadline := ClockNow + TimerLeft;
              LogGameMessage(gllInfo, 'net', Format('Turn timer of day %d: %d ms left', [StatusTurn, TimerLeft]));
            end
            else if ClockNow + TimerLeft < ClientDeadline then
              ClientDeadline := ClockNow + TimerLeft;
            ParkedMask := Message.Payload.GetByte;
            FillChar(SlotParkKind, SizeOf(SlotParkKind), 0);
            FillChar(SlotParkPlanet, SizeOf(SlotParkPlanet), 0);
            for I := 0 to MaxHumanPlayers - 1 do
              if ParkedMask and (1 shl I) <> 0 then
              begin
                SlotParkKind[I] := Message.Payload.GetByte;
                SlotParkPlanet[I] := Message.Payload.GetUInt32;
              end;
            OfflineMask := Message.Payload.GetByte;
            for I := 0 to MaxHumanPlayers - 1 do
            begin
              SlotActivity[I] := Message.Payload.GetByte;
              SlotPlace[I] := Message.Payload.ReadWideString;
            end;
          end;
        cmDayRequest:
          if (CoopRole = crHost) and Peer.Welcomed then
            Peer.NeedsSnapshot := True;
        cmPark:
          if CoopRole = crHost then
            HostPark(Peer, Message.Payload);
        cmParkAnswer:
          if CoopRole = crClient then
          begin
            Message.Payload.GetByte;
            ClaimAnswer := Message.Payload.GetByte;
            ClaimHolder := Message.Payload.GetByte;
            if ClaimHolder = $FF then
              ClaimHolder := -1;
          end;
        cmWithdraw:
          if CoopRole = crHost then
            HostWithdraw(Peer, Message.Payload);
        cmWithdrawn:
          if CoopRole = crClient then
            ClientWithdrawn(Message.Payload);
        cmCommand:
          if CoopRole = crHost then
            HostCommand(Peer, Message.Payload, Peer.Commands);
        cmNotes:
          if (CoopRole = crHost) and Peer.Welcomed then
            HostCommand(Peer, Message.Payload, Peer.Notes);
        cmCommandResult:
          if CoopRole = crClient then
            ClientCommandResult(Message.Payload);
        cmChat:
          if CoopRole = crHost then
            HostChat(Peer, Message.Payload)
          else
            ClientChat(Message.Payload);
        cmAchievement:
          if CoopRole = crClient then
            ClientAchievement(Message.Payload);
        cmAdminReply:
          if CoopRole = crClient then
            ClientAdminReply(Message.Payload);
        cmServerStart:
          if CoopRole = crHost then
            HostServerStart(Peer, Message.Payload);
      else
        LogGameMessage(gllWarning, 'net', Format('Peer %d: unknown message %d', [Peer.Id, Message.Kind]));
      end;
    except
      on E: Exception do
      begin
        LogGameMessage(gllWarning, 'net', Format('Peer %d: bad message %d (%s: %s); closing',
            [Message.Peer.Id, Message.Kind, E.ClassName, E.Message]));
        Message.Peer.Close;
      end;
    end;
    Message.Free;
  until False;
end;

procedure SetTurnBanner(Screen: TMessageLoopGI; const Text: UnicodeString);
var
  Banner: TLabelGI;
begin
  if (Screen.RootUiObject = nil) or (Screen.OverlayPanel = nil) then Exit;
  Banner := TLabelGI(Screen.OverlayPanel.FindByNameRecursive('CoopTurnStatus'));
  if (Text <> '') and (Banner = nil) then
  begin
    Banner := TLabelGI.Create(Screen.OverlayPanel);
    Banner.SetName('CoopTurnStatus');
    Banner.HitTestDisabled := True;
    Banner.SetFontName(NormalFontName);
    Banner.SetTextBorderWidth(1);
    Banner.SetPosition(Classes.Point(12, 8));
    Banner.SetSize(Classes.Point(GameScreenWidth - 24, 44));
    Banner.SetWordWrapEnabled(True);
    Banner.SetTextAlignY(tayTop);
  end;
  if (Banner <> nil) and ((Banner.Active <> (Text <> '')) or (Banner.GetText <> Text)) then
  begin
    Banner.SetText(Text);
    Banner.SetActive(Text <> '');
    if Screen.ContinuousLoop then FullFrameRedrawRequested := True;
  end;
end;

procedure SetChatOverlay(Screen: TMessageLoopGI; const Text: UnicodeString);
var
  Overlay: TLabelGI;
begin
  if (Screen.RootUiObject = nil) or (Screen.OverlayPanel = nil) then Exit;
  Overlay := TLabelGI(Screen.OverlayPanel.FindByNameRecursive('CoopChat'));
  if (Text <> '') and (Overlay = nil) then
  begin
    Overlay := TLabelGI.Create(Screen.OverlayPanel);
    Overlay.SetName('CoopChat');
    Overlay.HitTestDisabled := True;
    Overlay.SetFontName(NormalFontName);
    Overlay.SetTextBorderWidth(1);
    Overlay.SetPosition(Classes.Point(12, 56));
    Overlay.SetSize(Classes.Point(GameScreenWidth - 24, 110));
    Overlay.SetWordWrapEnabled(True);
    Overlay.SetTextAlignY(tayTop);
  end;
  if (Overlay <> nil) and ((Overlay.Active <> (Text <> '')) or (Overlay.GetText <> Text)) then
  begin
    Overlay.SetText(Text);
    Overlay.SetActive(Text <> '');
    if Screen.ContinuousLoop then FullFrameRedrawRequested := True;
  end;
end;

function CoopChatPanelAllowed: Boolean;
begin
  Result := (Loading = nil) and (Galaxy <> nil) and not CoopChatOpen
      and not (CurrentScreenId in [screenNone, screenLoad, screenGameLoad, screenMainMenu]);
end;

// p9-chat: "/" over a small dialog opens the chat window, over the wait for orders or a game
// screen at rest (the full-screen loops have the panel: CoopChatPanel).
function CoopOpenChatWindow(Loop: TObject): Boolean;
var
  Screen, Dialog: TMessageLoopGI;
begin
  Result := False;
  if not (Loop is TMessageLoopGI) or CoopChatOpen or not CoopChatAvailable or not CoopChatPanelAllowed then Exit;
  Dialog := TMessageLoopGI(Loop);
  if (Dialog.ExitCode <> 0) or (Dialog.ChildLoop <> nil) or (Dialog.RootUiObject = nil) then Exit;
  Screen := TMessageLoopGI(RegisteredScreens[CurrentScreenId]);
  if Dialog = Screen then
  begin
    if not ScreenAtRest then Exit;
  end
  else if (WaitParent = nil) or (Dialog <> WaitParent.ChildLoop) then
    Exit;
  Result := True;
  ShowCoopChat(Dialog);
end;

// Keys of the chat (p9-chat): its panel's input line, "/", TAB held for the players' table.
function ChatKey(Loop: TMessageLoopGI; Key: Cardinal): Boolean;
begin
  Result := False;
  if CoopChatOpen or not CoopChatAvailable or (Loading <> nil) then Exit;
  if (Loop.ExitCode <> 0) or (Loop.ChildLoop <> nil) or (Loop.RootUiObject = nil) then Exit;
  if not CoopChatPanelAllowed then Exit;
  Result := CoopChatPanelKey(Loop, Key) or CoopClockKey(Loop, Key);
end;

function ChatMouse(Loop: TMessageLoopGI; Message: Cardinal; Point: TPoint; Delta: Integer): Boolean;
begin
  Result := False;
  if CoopChatOpen or (Loop.ChildLoop <> nil) or (Loop.RootUiObject = nil) then Exit;
  Result := CoopChatPanelMouse(Loop, Message, Point, Delta) or CoopClockMouse(Loop, Message, Point);
end;

// A screen or the wait for orders closes as a day begins: a press for the clock still counts.
procedure ClosingInput(Loop: TMessageLoopGI; Message, Key: Cardinal; Point: TPoint);
begin
  if CoopChatOpen or (Loop.ChildLoop <> nil) or (Loop.RootUiObject = nil) or not CoopChatPanelAllowed then
    Exit;
  if Key <> 0 then
    CoopClockKey(Loop, Key)
  else
    CoopClockMouse(Loop, Message, Point);
end;

// When the turn time is up and this copy's human has not ended the turn, End Turn is pressed
// for it once its screen is at its orders (p4-timer). True when it was.
// Server (p8-autopilot): its screen is the one of its active human, wherever the guest's orders
// took that ranger (a station's screen with the ranger gone breaks the station's code and the
// save's return screen). True when it asked for another screen: the day waits for it.
function ServerFollowActiveHuman: Boolean;
var
  Target: TGameScreenId;
begin
  Result := False;
  if not CoopServerMode or (GetPlayer = nil) or GetPlayer.InHyperspace then
    Exit;
  Target := PlayerScreen(GetPlayer);
  if Target = CurrentScreenId then
    Exit;
  LogGameMessage(gllInfo, 'net', WideFormat('Server: %s is no longer at screen %d, screen %d opens',
      [GetPlayer.Name, Ord(CurrentScreenId), Ord(Target)]));
  if Target = screenStarMap then
  begin
    StarMapScreen.ResumeMode := smrNormal;
    ScreenLoadMode := 2;
    PostLoadScreenId := screenStarMap;
    RequestedScreenId := screenLoad;
  end
  else
    RequestedScreenId := Target;
  TMessageLoopGI(RegisteredScreens[CurrentScreenId]).RequestClose(1);
  Result := True;
end;

function AutoEndTurn: Boolean;
var
  Screen: TMessageLoopGI;
  Button: TObjectGI;
  InDebt, ServerReady: Boolean;
begin
  Result := False;
  if (Galaxy = nil) or (GetPlayer = nil) or (AutoEndedTurn = Galaxy.CurrentTurn) then
    Exit;
  // p10-clock: no turn ends by itself in a pause, and a server starts no day. A turn the star map is
  // about to end by itself needs no End Turn (its button would pause then).
  if ClockPaused or ((CurrentScreenId = screenStarMap) and (StarMapScreen.DeferredEndTurnTimer <> nil)) then
    Exit;
  // A client's ranger sitting out a quest's days (p5-debt) ends its turns by itself, as a busy
  // hot-seat human does; on the star map StartOrderMode does it.
  InDebt := (CoopRole = crClient) and (GetPlayer.TimeDebt > 0) and (CurrentScreenId <> screenStarMap);
  // A guest's command may have changed whom the day waits for (it left the game, went into a
  // minigame) with no orders of anyone's to tell: a host learns it at its own End Turn, a server
  // here (p8-tests: net-ending).
  // p9-continue: no day before a save's room has begun.
  if SaveRoomOpen then
    Exit;
  if CoopServerMode and (CoopRole = crHost) then
    PublishTurnStatus;
  ServerReady := CoopServerMode and (CoopRole = crHost) and (StatusTurn = Galaxy.CurrentTurn)
      and (MissingMask = 0) and AnyClientWelcomed and not GuestWait and not CoopServerHeld and not ServerNobodyMoves;
  if not InDebt and not ServerReady and not TurnTimeUp then
    Exit;
  // p10-screens: nobody waits for a guest landed or docked.
  if not InDebt and (CoopRole = crClient) and DockedApart(GetPlayer) then
    Exit;
  if CoopRole = crHost then
  begin
    if HostReadyTurn = Galaxy.CurrentTurn then
      Exit;
  end
  else if (Server = nil) or (SubmittedTurn = Galaxy.CurrentTurn) or (Pending <> nil) or (Loading <> nil) or ResultWait then
    Exit;
  if not OrdersAtRest then
    Exit;
  if ServerReady and ServerFollowActiveHuman then
    Exit;
  Screen := TMessageLoopGI(RegisteredScreens[CurrentScreenId]);
  if Screen.RootUiObject = nil then
    Exit;
  Button := Screen.RootUiObject.FindByNameRecursive('PM_EndTurn');
  if not (Button is TGraphButtonGI) or TGraphButtonGI(Button).Disabled or not TGraphButtonGI(Button).Active
      or not Assigned(TGraphButtonGI(Button).UpCallback) then
    Exit;
  AutoEndedTurn := Galaxy.CurrentTurn;
  if ServerReady then
  begin
    ServerDayStart := GetTickCount64;
    LogGameMessage(gllInfo, 'net', Format('Server starts day %d: guests ready', [Galaxy.CurrentTurn]));
  end
  else if InDebt then
  begin
    Inc(DebtEnds);
    LogGameMessage(gllInfo, 'net', WideFormat('%s sits out day %d (time debt %d): End Turn',
        [GetPlayer.Name, Galaxy.CurrentTurn, GetPlayer.TimeDebt]));
  end
  else
  begin
    Inc(AutoEnds);
    LogGameMessage(gllInfo, 'net', WideFormat('The turn time of day %d is up: End Turn for %s',
        [Galaxy.CurrentTurn, GetPlayer.Name]));
  end;
  Result := True;
  TGraphButtonGI(Button).UpCallback(Button);
end;

// Checklist p10-scripttalk (CoopHails): a dialogue a script started for the client's human in the
// host's day. It runs here as the script's dialogue on the talk screen; its steps go to the host as
// any talk's (CoopDialogs), from the dialogue's own code on.
procedure ShowScriptTalk(const Talk: TCoopHail);
var
  Ship: TShip;
  Script: TScript;
  I: Integer;
  Text: UnicodeString;
begin
  Text := CoopScriptTalkCheck(GetPlayer, Talk, Ship);
  Script := nil;
  if Text = '' then
  begin
    // Several humans may have a script of this name: the ship's own first, then the human's.
    if (Ship.ScriptShip is TScriptShip) and (TScriptShip(Ship.ScriptShip).Script.ScriptFileName = Talk.Script) then
      Script := TScriptShip(Ship.ScriptShip).Script
    else
      for I := 0 to Galaxy.Scripts.Count - 1 do
        if (TScript(Galaxy.Scripts[I]).ScriptFileName = Talk.Script)
            and ((Script = nil) or (TScript(Galaxy.Scripts[I]).CoopOwner = GetPlayer)) then
          Script := Galaxy.Scripts[I];
    if Script = nil then
      Text := 'the script has ended';
  end;
  CoopTakeScriptTalk(GetPlayer, Talk.Script, Talk.Dialog);
  if Text <> '' then
  begin
    LogGameMessage(gllInfo, 'net', WideFormat('Dialogue %s of %s not shown: %s', [Talk.Dialog, Talk.Script, Text]));
    Exit;
  end;
  LogGameMessage(gllInfo, 'net', WideFormat('Day %d: dialogue %s of %s with %s, started on day %d, shown', [
      Galaxy.CurrentTurn, Talk.Dialog, Talk.Script, Ship.GetFullName(' '), Talk.Day]));
  SetDialogScreen(dscTalk);
  CoopPublishShip(Script, Ship, False);
  CurrentScript := Script;
  ScriptDialogIndex := -1;
  CoopCallDialog(Script, Talk.Dialog);
  if ScriptDialogIndex >= 0 then
    StarMapScreen.RunScriptTalk(Ship);
end;

// Checklist p8-nohost (CoopHails): a hail the client's human got during the host's day, shown at its
// orders on the star map, one at a time. The answer is done on this copy and sent as a command; a
// ship gone from the star meanwhile is declined with no talk.
function ShowHail: Boolean;
var
  Hail: TCoopHail;
  Ship, Target: TShip;
  Answer: Byte;
  Text: UnicodeString;
  Command: TBufEC;
  TraceWas: Boolean;
begin
  Result := False;
  if (CoopRole <> crClient) or (Galaxy = nil) or (GetPlayer = nil) or (Length(GetPlayer.CoopHails) = 0) then
    Exit;
  if (CurrentScreenId <> screenStarMap) or (StarMapScreen.Mode <> smmOrders) or not OrdersAtRest
      or (SubmittedTurn = Galaxy.CurrentTurn) or (Pending <> nil) or (Loading <> nil) or ResultWait then
    Exit;
  Result := True;
  Hail := GetPlayer.CoopHails[0];
  if Hail.Kind = CoopScriptTalk then
  begin
    ShowScriptTalk(Hail);
    Exit;
  end;
  Text := CoopHailCheck(GetPlayer, Hail, Ship, Target);
  Answer := 0;
  if (Ship <> nil) and GetPlayer.InNormalSpace and Ship.InNormalSpace and (Ship.CurrentStar = GetPlayer.CurrentStar)
      and ((Hail.Kind <> Ord(tkAttack)) or (Target <> nil)) then
  begin
    LogGameMessage(gllInfo, 'net', WideFormat('Day %d: %s from %s, made on day %d, shown', [
        Galaxy.CurrentTurn, CoopHailKindName(Hail.Kind), Ship.GetFullName(' '), Hail.Day]));
    // The talk is the command below, not the talk screen's steps (CoopDialogs).
    TraceWas := DialogTraceEnabled;
    DialogTraceEnabled := False;
    try
      Answer := StarMapScreen.RunHailTalk(Ship, TTalkKind(Hail.Kind), Hail.Amount, CoopHailText(Ship, Target, Hail));
    finally
      DialogTraceEnabled := TraceWas;
    end;
  end;
  if not CoopAnswerHail(GetPlayer, Hail.ShipId, Hail.Kind, Answer, Text) then
    Answer := 0;
  LogGameMessage(gllInfo, 'net', 'Hail: ' + Text);
  StarMapScreen.MainPanel.RefreshMoneyAndCargo;
  Command := TBufEC.Create;
  try
    WriteHailAnswer(Command, GetPlayer, Hail.ShipId, Hail.Kind, Answer);
    SendCommand(Command, WideFormat('answer %d to the %s of ship %d', [Answer, CoopHailKindName(Hail.Kind), Hail.ShipId]));
  finally
    Command.Free;
  end;
end;

{ one planetary battle per planet (checklist p5-lock) }

function CoopPlanetBattleHolder: UnicodeString;
var
  Holder: Integer;
begin
  Result := '';
  if (CoopRole = crNone) or (Galaxy = nil) or (GetPlayer = nil) or (GetPlayer.CurrentPlanet = nil) then
    Exit;
  if CoopRole = crHost then
    Holder := HostBattleHolder(GetPlayer.CurrentPlanet.Id, 0)
  else
    Holder := ClientBattleHolder(GetPlayer.CurrentPlanet.Id);
  if Holder < 0 then
    Exit;
  Result := SlotRangerName(Holder);
  Inc(BattleOffersHeld);
  LogGameMessage(gllInfo, 'net', WideFormat('No planetary battle for %s on %s: %s fights there',
      [GetPlayer.Name, GetPlayer.CurrentPlanet.Name, Result]));
end;

const
  // A client's battle claim waits this long for the host's answer, then the battle begins anyway
  // (the host may be stuck; its turn status still keeps the planet's battle from being offered).
  ClaimTimeoutMs = 5000;

function CoopClaimPlanetBattle(out Holder: UnicodeString): Boolean;
var
  PlanetId: Cardinal;
  Index: Integer;
  Start: QWord;
begin
  Result := True;
  Holder := '';
  if (CoopRole = crNone) or (Galaxy = nil) or (GetPlayer = nil) or (GetPlayer.CurrentPlanet = nil) then
    Exit;
  PlanetId := GetPlayer.CurrentPlanet.Id;
  if CoopRole = crHost then
    Index := HostBattleHolder(PlanetId, 0)
  else
    Index := ClientBattleHolder(PlanetId);
  if (Index < 0) and (CoopRole = crClient) and (Server <> nil) and not Server.IsClosed and (Slot >= 0)
      and (SlotParkKind[0] <> ParkBattle) then
  begin
    // Ask the host. Meanwhile the messages are taken here: the screen is not drawn yet.
    LocalParked := ParkBattle;
    LocalParkPlanet := PlanetId;
    ClaimAnswer := -1;
    ClaimHolder := -1;
    SendPark(True);
    Start := GetTickCount64;
    while (ClaimAnswer < 0) and (Server <> nil) and not Server.IsClosed and (GetTickCount64 - Start < ClaimTimeoutMs) do
    begin
      Sleep(5);
      TakeMessages;
      // The host began its own battle there first, or is in one elsewhere and cannot answer.
      if (ClientBattleHolder(PlanetId) >= 0) or (SlotParkKind[0] = ParkBattle) then
        Break;
    end;
    if ClaimAnswer = 0 then
    begin
      // Refused: the host left the ranger in the galaxy.
      LocalParked := ParkNone;
      LocalParkPlanet := 0;
      Index := ClaimHolder;
      if Index < 0 then
        Index := 0;
    end
    else if ClaimAnswer < 0 then
    begin
      Index := ClientBattleHolder(PlanetId);
      if Index >= 0 then
        CoopSetParked(ParkNone)
      else
        LogGameMessage(gllWarning, 'net', WideFormat('The host did not answer the claim of a planetary battle on %s in %d ms; '
            + 'it begins', [GetPlayer.CurrentPlanet.Name, GetTickCount64 - Start]));
    end;
  end;
  if Index < 0 then
    Exit;
  Result := False;
  Holder := SlotRangerName(Index);
  Inc(BattlesRefused);
  LogGameMessage(gllInfo, 'net', WideFormat('%s may not begin a planetary battle on %s: %s fights there',
      [GetPlayer.Name, GetPlayer.CurrentPlanet.Name, Holder]));
end;

// p8-admin: a guest the server removed, or whose server ended the game, leaves the session and
// its copy of the galaxy for the main menu, as the game menu's Exit does.
procedure LeaveEndedSession;
var
  Screen: TMessageLoopGI;
begin
  Screen := TMessageLoopGI(RegisteredScreens[CurrentScreenId]);
  if MenuRoom then
    LeaveCoopRoom
  else
  begin
    StopCoopSession;
    CoopRole := crNone;
  end;
  if CurrentScreenId = screenStarMap then
    StarMapScreen.LeaveMap;
  if MemorySnapshotBuffer <> nil then
    MemorySnapshotBuffer.Free;
  MemorySnapshotBuffer := nil;
  MemorySnapshotActive := False;
  if (Galaxy <> nil) and not Galaxy.Destroying then
    Galaxy.Free;
  Galaxy := nil;
  ScreenLoadMode := 4;
  PostLoadScreenId := screenMainMenu;
  RequestedScreenId := screenLoad;
  ReleaseAllTextureSurfaces;
  Screen.RequestClose(1);
end;

procedure TickSession;
var
  Screen: TMessageLoopGI;
  Text, Timer: UnicodeString;
begin
  if InTick then
    Exit;
  InTick := True;
  try
    try
      TakeMessages;
      if CoopRole = crHost then
      begin
        ApplyRemoteCommands;
        HostTimerTick;
        HostTick;
        if CoopServerMode and Started then
        begin
          AdminDropTick;
          OwnerIdleTick;
        end;
      end
      else
        ClientTick;
    except
      on E: Exception do
        LogCurrentGameException('net', 'Co-op session tick');
    end;
  finally
    InTick := False;
  end;
  // p8-launch: the administrator made the campaign: the server's main menu opens its new game
  // screen, which goes on by itself (CoopServerStartPending).
  if ServerStartAsked and (CurrentScreenId = screenMainMenu) and ScreenAtRest then
  begin
    Screen := GetInnermostScreenLoop;
    if Screen.ExitCode = 0 then
    begin
      ServerStartAsked := False;
      CoopServerStartPending := True;
      RequestedScreenId := screenNewGame;
      Screen.RequestClose(1);
      Exit;
    end;
  end;
  if (WaitParent <> nil) and GuestWait then
  begin
    // The guests' dialog: a new roster in place, closed when all are in.
    if WaitParent.ChildLoop is TMessageBoxGI then
      if GuestWaitCaption = '' then
        WaitParent.ChildLoop.RequestClose(1)
      else if GuestWaitCaption <> WaitCaption then
      begin
        WaitCaption := GuestWaitCaption;
        TMessageBoxGI(WaitParent.ChildLoop).UpdateMessageText(WaitCaption);
      end;
    Exit;
  end;
  if WaitParent <> nil then
  begin
    // A server waiting for its guests' orders saves there for its administrator (p8-admin).
    if CoopServerMode and (CoopRole = crHost) then
      RunAdminActions(True);
    if (WaitParent.ChildLoop is TMessageBoxGI) and (TMessageBoxGI(WaitParent.ChildLoop).Options and mbgBare <> 0) then
    begin
      Text := OrderWaitCaption(True);
      if OrderWaitCaption = '' then
        WaitParent.ChildLoop.RequestClose(1)
      else if WaitParent.ChildLoop.OverlayPanel <> nil then
      begin
        if CanWithdraw then
          TMessageBoxGI(WaitParent.ChildLoop).Options := mbgBare or mbgCancel or mbgNoEnterCancel
        else
          TMessageBoxGI(WaitParent.ChildLoop).Options := mbgBare;
        SetTurnBanner(WaitParent.ChildLoop, Text);
      end;
      Exit;
    end;
    if WaitParent.ChildLoop <> nil then
      if OrderWaitCaption <> WaitCaption then
        WaitParent.ChildLoop.RequestClose(1)
      else if WaitParent.ChildLoop is TMessageBoxGI then
        TMessageBoxGI(WaitParent.ChildLoop).UpdateMessageText(OrderWaitCaption(True));
    Exit;
  end;
  // The message box has its own event loop. Keep processing the network while it is
  // open, and wait for any open dialog or screen transition before showing the next one.
  if (Loading <> nil) or (Galaxy = nil)
      or (CurrentScreenId in [screenNone, screenLoad, screenGameLoad, screenMainMenu]) then Exit;
  if not ScreenAtRest then Exit;
  Screen := GetInnermostScreenLoop;
  if (Screen.ExitCode <> 0) or (Screen.RootUiObject = nil) then Exit;
  // CoopEndings: the game ended for every human (a world's ending, or nobody plays on), on the host
  // or in the snapshot that carried it to this client.
  if Galaxy.CoopGameOver and (CoopEndingShown = cesNone) and OrdersAtRest then
  begin
    LogGameMessage(gllInfo, 'net', WideFormat('The game is over for every human: ending %d', [Galaxy.CoopGameOverReason]));
    CoopShowEnding(Galaxy.CoopGameOverReason, True);
    Exit;
  end;
  if GuestWait and OrdersAtRest then
  begin
    if GuestWaitCaption = '' then
    begin
      GuestWait := False;
      if CoopServerMode then
        LogGameMessage(gllInfo, 'net', 'Server: every ranger of the save has its guest');
    end
    // A server shows nothing: it starts no day until the save's rangers are all in (AutoEndTurn).
    else if not CoopServerMode then
    begin
      WaitForGuests;
      Exit;
    end;
  end;
  // A server at its orders: its administrator's save, load, stop (p8-admin).
  if CoopServerMode and (CoopRole = crHost) and RunAdminActions(False) then
    Exit;
  // p8-admin: the server removed this guest or ended the game: told, then the main menu.
  if NotifySessionEnded then
  begin
    NotifySessionEnded := False;
    Inc(SessionsEnded);
    LogGameMessage(gllInfo, 'net', 'The server ended this guest''s game: back to the main menu');
    SetTurnBanner(Screen, '');
    if Screen.ContinuousLoop then Screen.Present;
    ShowMessageBoxGI(Screen, SessionEndText, mbgOK or mbgWarning);
    LeaveEndedSession;
    Exit;
  end;
  if NotifyHostLost or (Length(PendingRefusals) > 0) then
  begin
    if NotifyHostLost then
    begin
      NotifyHostLost := False;
      Text := LocalizedText('Coop.HostLost');
    end
    else
    begin
      Text := LocalizedText('Coop.CommandRefused') + #13#10 + PendingRefusals[0];
      Delete(PendingRefusals, 0, 1);
    end;
    SetTurnBanner(Screen, '');
    if Screen.ContinuousLoop then Screen.Present;
    ShowMessageBoxGI(Screen, Text, mbgOK or mbgWarning);
  end
  else if ResultWait and (CoopRole = crClient) and (CurrentScreenId in [screenStarMap, screenRuinsTalk, screenPlanet,
      screenPlanetNO, screenHangar, screenGovernment]) and not IsTurnCalculationRunning then
  begin
    // Back from a minigame (p5-questres): the screen waits for the host's galaxy with its result.
    SetTurnBanner(Screen, '');
    WaitForOrders;
    Exit;
  end
  else if ShowHail then
    Exit
  else if AutoEndTurn then
    Exit
  else if (CurrentScreenId in [screenStarMap, screenRuinsTalk, screenPlanet, screenPlanetNO,
      screenHangar, screenGovernment]) and not IsTurnCalculationRunning then
  begin
    Text := '';
    Timer := '';
    if not HostLost then
      Timer := TurnTimerText;
    if CoopClockRuns then
    begin
      if HostLost then
        Text := TurnStatusText;
    end
    else if HostLost or (Timer <> '') or ((MissingMask <> 0) and (MissingMask <> (1 shl Galaxy.HumanPlayers.Count) - 1))
        or (OthersParked <> 0) or (OthersOffline <> 0) then
      Text := TurnStatusText;
    // p10-screens: how far the world has gone while the ranger is here.
    if (CoopRole = crClient) and not HostLost and DockedApart(GetPlayer) and (NewestDay > Galaxy.CurrentTurn) then
    begin
      if Text <> '' then
        Text := Text + #13#10;
      Text := Text + LocalizedText('Coop.DaysBehind') + ': ' + IntToStr(NewestDay - Galaxy.CurrentTurn);
    end;
    if Timer <> '' then
      if Text = '' then
        Text := Timer
      else
        Text := Text + #13#10 + Timer;
    SetTurnBanner(Screen, Text);
  end;
end;

procedure Tick;
begin
  TickSession;
  try
    AheadTick;
    CoopChatPanelTick;
    CoopClockTick;
    CoopPortraitsTick;
  except
    on E: Exception do
      LogCurrentGameException('net', 'Co-op chat panel');
  end;
end;

// Robot.RobotBattleIdleHook: a client's planetary battle (robot_host) can last half an hour, and
// the host plays days meanwhile. Its messages are taken during the battle, so only the newest
// snapshot is kept (ClientSnapshot); none of a client's messages needs the galaxy, which is in the
// memory snapshot. The host takes nothing: its commands need the galaxy, and its clients wait.
procedure BattleIdle;
begin
  if (CoopRole <> crClient) or InTick then
    Exit;
  InTick := True;
  InBattleIdle := True;
  try
    try
      TakeMessages;
    except
      on E: Exception do
        LogCurrentGameException('net', 'Co-op messages during a planetary battle');
    end;
  finally
    InBattleIdle := False;
    InTick := False;
  end;
end;

procedure StartCoopSession;
var
  Error: string;
  I: Integer;
begin
  if Started or (CoopRole = crNone) then
    Exit;
  // A server started from the command line opens its room for a new campaign (p8-slots).
  if CoopServerMode and (CoopRole = crHost) and not MenuRoom then
  begin
    MenuRoom := True;
    RoomPlayers := EnsureRange(CoopNewGamePlayers, 2, MaxHumanPlayers);
    LogGameMessage(gllInfo, 'net', Format('Server room for a new campaign: %d rangers', [RoomPlayers]));
  end;
  // p9-settings: a room's game settings start from this copy's last new game (a server launched
  // by the lobby has its creator's newgame.txt); a save's capsule rules are its galaxy's.
  if (CoopRole = crHost) and MenuRoom then
  begin
    RoomRules := ReadCoopRules;
    if ContinueRoom and (Galaxy <> nil) then
    begin
      // p9-continue: the save's settings as its galaxy has them (the advanced adjustment's options
      // are not read back: only whether it is on).
      RoomRules := DefaultCoopRules;
      for I := 0 to 7 do
        RoomRules[CoopRuleLevels + I] := Galaxy.DifficultyLevels[I];
      RoomRules[CoopRuleCustom] := Ord(Galaxy.CustomRules.Enabled);
      RoomRules[CoopRuleCapsuleDays] := Galaxy.CoopCapsuleDays;
      RoomRules[CoopRuleCapsuleFee] := Galaxy.CoopCapsuleFeePercent;
      RoomRules[CoopRuleCapsuleCall] := Galaxy.CoopCapsuleCallFactor;
    end;
  end;
  Started := True;
  Peers := TList.Create;
  if CoopRole = crHost then
  begin
    CoopNetworkHost := True;
    CoopBeforePlayerStarTurn := AwaitRemoteOrders;
    if CoopStartListening(Port, Error) then
    begin
      LogGameMessage(gllInfo, 'net', Format('Co-op host: listening on port %d, protocol %d, turn timer %d s',
          [Port, CoopProtocolVersion, CoopTurnTimerSeconds]));
      if MenuRoom then PublishRoster;
    end
    else
    begin
      RoomError := LocalizedText('Coop.HostFailed') + #13#10 + UnicodeString(Error);
      LogGameMessage(gllError, 'net', 'Co-op host: cannot listen: ' + Error);
    end;
  end
  else
  begin
    CoopNetworkClient := True;
    LogGameMessage(gllInfo, 'net', Format('Co-op client: joining %s:%d', [JoinHost, Port]));
  end;
  GameNetworkTick := Tick;
  GameRunsInBackground := True;
  JumpStarLoaded := 0;
  AutoSaveMonth := -1;
  GameKeyPreview := ChatKey;
  CoopArrival := SnapshotArrived;
  NotesForget;
  if CoopRole = crClient then
    FilmHistory.Clear;
  GameMousePreview := ChatMouse;
  GameClosingInput := ClosingInput;
  RobotBattleIdleHook := BattleIdle;
  CoopSendGameEndHook := SendGameEnd;
  CoopPublishNowHook := PublishNow;
  AchievementRoute := RouteAchievement;
  AchievementSend := QueueAchievement;
  if CoopRole = crClient then
    if InPlaceDays then
    begin
      CoopApplyDayHook := ApplyDayInPlace;
      CoopScreenChangeHook := CatchUpBetweenScreens;
      LogGameMessage(gllInfo, 'net', 'The host''s days load in place, with no load screen');
    end
    else
      LogGameMessage(gllInfo, 'net', 'The host''s days load through the load screen (--coop-day-load-screen)');
  if CoopRole = crClient then
    if CoopStandingOrders then
      LogGameMessage(gllInfo, 'net', 'Standing orders: in space the turn ends by itself after each film')
    else
      LogGameMessage(gllInfo, 'net', 'Orders after every film (--coop-hold-orders)');
end;

procedure StopCoopSession;
var
  Id: TGameScreenId;
begin
  if not Started then
    Exit;
  GameNetworkTick := nil;
  GameRunsInBackground := False;
  GameKeyPreview := nil;
  NotesForget;
  GameMousePreview := nil;
  GameClosingInput := nil;
  CoopApplyDayHook := nil;
  CoopScreenChangeHook := nil;
  CoopChatPanelRemoveAll;
  CoopClockRemoveAll;
  CoopPortraitsRemoveAll;
  ClockSpeed := CoopClockDefaultSpeed;
  ClockPaused := False;
  ClockBy := -1;
  ResetAlerts;
  RobotBattleIdleHook := nil;
  CoopSendGameEndHook := nil;
  CoopPublishNowHook := nil;
  AchievementRoute := nil;
  AchievementSend := nil;
  AchievementLock.Enter;
  try
    AchievementQueue := nil;
  finally
    AchievementLock.Leave;
  end;
  AchievementsSent := 0;
  AchievementsReceived := 0;
  for Id := Low(RegisteredScreens) to High(RegisteredScreens) do
    if RegisteredScreens[Id] is TMessageLoopGI then
    begin
      SetTurnBanner(TMessageLoopGI(RegisteredScreens[Id]), '');
      SetChatOverlay(TMessageLoopGI(RegisteredScreens[Id]), '');
    end;
  ChatLines := nil;
  DialogTraceEnabled := False;
  CoopBeforePlayerStarTurn := nil;
  CoopNetworkHost := False;
  CoopNetworkClient := False;
  CoopStopNetwork(Peers);
  Server := nil;
  FreeAndNil(Peers);
  ForgetPending;
  FinishRetiredGalaxy;
  CoopRetireGalaxies := False;
  FreeAndNil(KnownLayout);
  PendingRefusals := nil;
  HostReadyTurn := -1;
  StatusTurn := -1;
  SubmittedTurn := -1;
  FilmOrdersTurn := -1;
  FilmEndedAt := 0;
  FilmFollows := False;
  TimerTurn := -1;
  StatusTimerTurn := -1;
  CutTurn := -1;
  DayStartedTurn := -1;
  AutoEndedTurn := -1;
  ClientTimerTurn := -1;
  WithdrawTurn := -1;
  Withdrawn := False;
  MissingMask := 0;
  ParkedMask := 0;
  FillChar(SlotActivity, SizeOf(SlotActivity), 0);
  FillChar(HullWarned, SizeOf(HullWarned), 0);
  AwaitedSince := 0;
  LocalParked := ParkNone;
  LocalParkPlanet := 0;
  FillChar(SlotParkKind, SizeOf(SlotParkKind), 0);
  FillChar(SlotParkPlanet, SizeOf(SlotParkPlanet), 0);
  ClaimAnswer := -1;
  ClaimHolder := -1;
  BattleOffersHeld := 0;
  BattlesRefused := 0;
  CoopMinigameHumanIds := nil;
  CoopHoleHumanIds := nil;
  CoopHeldPlaces := nil;
  FillChar(HumanPlaceSince, SizeOf(HumanPlaceSince), $FF);
  NewestDay := -1;
  CatchUpNow := False;
  DayWanted := False;
  CommandsOut := 0;
  OrdersUnanswered := False;
  OrdersAwaited := 0;
  FreeAndNil(SentOrders);
  FreeAndNil(GivenOrders);
  FreeAndNil(CarriedOrders);
  OrdersForTurn := -1;
  LoadingFromPlace := 0;
  ReturnScreenId := screenNone;
  ForgetHeldDeadlines;
  HeldDaysMax := 0;
  ResultWait := False;
  FreeAndNil(ResultPayload);
  LastSlot := -1;
  OfflineMask := 0;
  FillChar(SlotResultSequence, SizeOf(SlotResultSequence), 0);
  FillChar(SlotResultDone, SizeOf(SlotResultDone), 0);
  FillChar(SlotWasJoined, SizeOf(SlotWasJoined), 0);
  QuestStartTurn := -1;
  BattleStartTurn := -1;
  ArcadeHoleId := 0;
  ArcadeActive := False;
  HostLost := False;
  NotifyHostLost := False;
  Applied := 0;
  GameOverSent := False;
  // p8-admin: what was asked of the server goes with its session (the counters stay for tests).
  AdminSaveName := '';
  AdminLoadName := '';
  AdminStopAsked := False;
  AdminStopSent := False;
  AdminStopAt := 0;
  CoopServerHoldTravel := False;
  NotifySessionEnded := False;
  Started := False;
  LogGameMessage(gllInfo, 'net', 'Co-op session stopped');
end;

function CoopHostHasClients: Boolean;
begin
  Result := (CoopRole = crHost) and (Peers <> nil) and AnyClientWelcomed;
end;

procedure CoopLeaveSessionAfterEnding;
begin
  if CoopRole = crNone then
    Exit;
  LogGameMessage(gllInfo, 'net', 'The game is over on this copy: it leaves the co-op session');
  if MenuRoom then
    LeaveCoopRoom
  else
  begin
    StopCoopSession;
    CoopRole := crNone;
  end;
end;

// p8-slots: the server's room. A new campaign's (Continue False): --coop-players slots, each a
// guest's choice; the server's own new game screen sets only the galaxy, and human 0 is the
// choice of slot 0 (TNewGameGenerationThread). A loaded save's (Continue True): every human of the
// save is free for the guest of its name, the save's first too; no day starts until all are in.
// Guests of an earlier room lose their connection and come back by name.
procedure OpenServerRoom(Continue: Boolean);
var
  I: Integer;
  Human: TPlayer;
  Opening: Boolean;
begin
  // p9-continue: the save this server started with (the lobby's "Load game") opens a room that
  // waits for its administrator; a load later on (/load, its main menu's) goes on at once, as before.
  Opening := Continue and not Started;
  SaveRoomOpen := Opening;
  // A save loaded from the server's own main menu: the guests of its room for a new campaign hear
  // it, as of an administrator's load, and come back by name with no "host lost" message
  // (p8-tests: net-serverroom's guest, in its game menu on its way out, had its Exit taken by it).
  if Started and Continue and MenuRoom and not ContinueRoom and (PublishedTurn < 0) and (Peers <> nil) then
    SendAdminReply(nil, arLoading, '');
  if Started then
    StopCoopSession;
  CoopRole := crHost;
  MenuRoom := True;
  ContinueRoom := Continue;
  RoomLocked := Continue and not Opening;
  GuestWait := Continue and not Opening;
  RoomError := '';
  RoomRoster := '';
  PublishedTurn := -1;
  LayoutHeld := False;
  SetLength(DialogueSequences, 0);
  DropDialogTrace;
  for I := 0 to High(RoomChoices) do
  begin
    ClearRoomPlace(I);
    RoomEnded[I] := False;
  end;
  ResetRoomView;
  if Continue then
  begin
    RoomPlayers := Min(Galaxy.HumanPlayers.Count, MaxHumanPlayers);
    for I := 0 to RoomPlayers - 1 do
    begin
      Human := TPlayer(Galaxy.HumanPlayers[I]);
      RoomChoices[I].Name := Human.Name;
      // p9-continue: the room shows each ranger as the save has it (no career preset: 0).
      if Human.PilotRace <= oiGaal then
        RoomChoices[I].Race := Human.PilotRace
      else
        RoomChoices[I].Race := oiHuman;
      RoomChoices[I].Portrait := EnsureRange(Human.PortraitFaceId, 0, 255);
      RoomEnded[I] := Human.CoopEnded;
    end;
    SaveTitle := UnicodeString(ChangeFileExt(ExtractFileName(PendingLoadFileName), ''));
    SaveDay := Galaxy.CurrentTurn;
    LogGameMessage(gllInfo, 'net', WideFormat('Server room for a saved game (%s) of day %d: %d rangers, all free%s',
        [SaveTitle, Galaxy.CurrentTurn, RoomPlayers, AdminMark(Opening, '; it waits for its administrator')]));
  end
  else
  begin
    RoomPlayers := EnsureRange(CoopNewGamePlayers, 2, MaxHumanPlayers);
    LogGameMessage(gllInfo, 'net', Format('Server room for a new campaign: %d rangers', [RoomPlayers]));
  end;
  StartCoopSession;
end;

// Server (p8-slots): its new campaign is made of the room as it is; no guest joins it later
// with another ranger.
procedure CoopServerLockRoom;
begin
  if not CoopServerMode or not MenuRoom or ContinueRoom then
    Exit;
  if not CoopRoomFull then
    LogGameMessage(gllWarning, 'net', 'Server: the new campaign starts with free slots in the room');
  RoomLocked := True;
  CoopNewGamePlayers := RoomPlayers;
end;

procedure CoopAfterGameLoaded;
var
  I: Integer;
  Human: TPlayer;
  OldStar: TStar;
begin
  if CoopServerMode then
  begin
    CoopContinuePending := False;
    if Galaxy = nil then
      Exit;
    OpenServerRoom(True);
    // The save may name the screen the server was on, not the one where its human is now.
    if (GetPlayer <> nil) and not GetPlayer.InHyperspace and (RequestedScreenId <> PlayerScreen(GetPlayer)) then
    begin
      LogGameMessage(gllInfo, 'net', WideFormat('Server: the save''s screen %d is not %s''s; screen %d opens',
          [Ord(RequestedScreenId), GetPlayer.Name, Ord(PlayerScreen(GetPlayer))]));
      RequestedScreenId := PlayerScreen(GetPlayer);
    end;
    Exit;
  end;
  if not CoopContinuePending then
    Exit;
  CoopContinuePending := False;
  if (CoopRole <> crNone) or (Galaxy = nil) then
    Exit;
  if Galaxy.HumanPlayers.Count < 2 then
  begin
    LogGameMessage(gllInfo, 'net', 'The saved game has one human: no LAN room');
    ShowMessageBoxGI(GetInnermostScreenLoop, LocalizedText('Coop.SaveOneRanger'), mbgOK or mbgWarning);
    Exit;
  end;
  // The host plays the save's first human, whoever was active when it was saved (a hot-seat save).
  Human := TPlayer(Galaxy.HumanPlayers[0]);
  if Human <> GetPlayer then
  begin
    SetActivePlayer(Human);
    OldStar := PlayerStar;
    if Human.CurrentStar <> nil then
      Galaxy.HandOverPlayerStar(Human.CurrentStar);
    if (PlayerStar <> OldStar) and (PlayerStar <> nil) then
      Galaxy.GenerateSpaceBackground(PlayerStar.BackgroundImage);
    PlayerHoldShip := GetPlayer;
    RefreshPlayerHoldView(False);
    StarMapWeaponPanelOpen := False;
    SpaceViewPosition := GetPlayer.Position;
    StarMapScreen.SetMapCenterManually(TruncatePointF(SpaceViewPosition));
    RequestedScreenId := PlayerScreen(GetPlayer);
  end;
  MenuRoom := True;
  ContinueRoom := True;
  RoomLocked := True;
  PreviousPlayers := CoopNewGamePlayers;
  RoomPlayers := Min(Galaxy.HumanPlayers.Count, MaxHumanPlayers);
  for I := 0 to High(RoomChoices) do
  begin
    ClearRoomPlace(I);
    RoomEnded[I] := False;
  end;
  ResetRoomView;
  for I := 0 to RoomPlayers - 1 do
  begin
    RoomChoices[I].Name := TPlayer(Galaxy.HumanPlayers[I]).Name;
    RoomEnded[I] := TPlayer(Galaxy.HumanPlayers[I]).CoopEnded;
  end;
  SaveRoomOpen := False;
  SaveTitle := UnicodeString(ChangeFileExt(ExtractFileName(PendingLoadFileName), ''));
  SaveDay := Galaxy.CurrentTurn;
  CoopRole := crHost;
  StartCoopSession;
  GuestWait := True;
  LogGameMessage(gllInfo, 'net', WideFormat('LAN room for a saved game of day %d: %d rangers, the host plays %s',
      [Galaxy.CurrentTurn, RoomPlayers, GetPlayer.Name]));
end;

function CoopLoadBlocked(Screen: TObject): Boolean;
begin
  Result := CoopRole <> crNone;
  if Result and (Screen is TMessageLoopGI) then
    ShowMessageBoxGI(TMessageLoopGI(Screen), LocalizedText('Coop.NoLoad'), mbgOK or mbgWarning);
end;

function CoopSessionValue(const Name: string; out Value: Int64): Boolean;
var
  I: Integer;
  Key: string;
  Rows: TCoopFaces;
begin
  Result := True;
  Value := 0;
  if Name = 'clients' then
  begin
    if Peers <> nil then
      for I := 0 to Peers.Count - 1 do
        if TCoopPeer(Peers[I]).Welcomed and not (CoopTestStandIn and (TCoopPeer(Peers[I]).Slot = 0)) then
          Inc(Value);
  end
  // Every welcomed guest, a stand-in too (p8-tests).
  else if Name = 'guests' then
  begin
    if Peers <> nil then
      for I := 0 to Peers.Count - 1 do
        if TCoopPeer(Peers[I]).Welcomed then
          Inc(Value);
  end
  else if Name = 'sent' then
    Value := SentCount
  // p8-autopilot: days the server started, the longest from the guests' orders to the snapshot.
  else if Name = 'serverdays' then
    Value := ServerDays
  else if Name = 'serverdaymax' then
    Value := ServerDayMaxMs
  else if Name = 'acked' then
    Value := AcksMatched
  else if Name = 'mismatched' then
    Value := AcksMismatched + Mismatched
  else if Name = 'diffs' then
    Value := HostDiffs + ClientDiffs
  else if Name = 'connected' then
    Value := Ord((Server <> nil) and (Slot >= 0))
  else if Name = 'joindenied' then
    Value := Ord(Rejected)
  // p8-admin: server commands taken, refused (not an administrator), saves, loads, kicks done
  // (server); replies shown, the last reply's code, games the server ended for this guest (guest).
  else if Name = 'admincommands' then
    Value := AdminCommands
  else if Name = 'admindenied' then
    Value := AdminDenied
  // p13-arrival: days in hyperspace a star map stood open on with no film; films of the star it flies to.
  else if Name = 'hyperstood' then
    Value := HyperspaceStood
  else if Name = 'hyperfilms' then
    Value := HyperspaceFilms
  else if Name = 'autosaves' then
    Value := AutoSaves
  else if Name = 'adminsaves' then
    Value := AdminSaves
  else if Name = 'adminloads' then
    Value := AdminLoads
  else if Name = 'kicks' then
    Value := AdminKicks
  else if Name = 'adminreplies' then
    Value := AdminReplies
  else if Name = 'adminreply' then
    Value := LastAdminReply
  else if Name = 'sessionended' then
    Value := SessionsEnded
  else if Name = 'admin' then
  begin
    if Peers <> nil then
      for I := 0 to Peers.Count - 1 do
        if TCoopPeer(Peers[I]).Welcomed and TCoopPeer(Peers[I]).Admin then
          Inc(Value);
  end
  // p7-delta, p10-inplace: days applied in place (with the short load screen too), those with the
  // short load screen, days measured on the host, days shown.
  else if Name = 'inplace' then
    Value := InPlaceApplied
  else if Name = 'loadscreens' then
    Value := InPlaceLoadScreens
  else if Name = 'deltadays' then
    Value := DeltaDays
  else if Name = 'shown' then
    Value := DaysShown
  else if Name = 'applied' then
    Value := Applied
  else if Name = 'day' then
    Value := AppliedTurn
  else if Name = 'matched' then
    Value := Matched
  else if Name = 'orders' then
    Value := OrdersApplied
  else if Name = 'rejected' then
    Value := OrdersRejected
  else if Name = 'aimed' then
    Value := OrdersAimed
  else if Name = 'ready' then
    Value := OrdersSent
  else if Name = 'missing' then
    Value := MissingMask
  else if Name = 'taken' then
    Value := OrdersTaken
  else if Name = 'issued' then
    Value := CommandsIssued
  else if Name = 'commands' then
  begin
    if CoopRole = crHost then
      Value := CommandsApplied
    else
      Value := CommandsDone;
  end
  else if Name = 'dialogues' then
  begin
    if CoopRole = crHost then
      Value := DialoguesApplied
    else
      Value := DialoguesSent;
  end
  else if Name = 'actions' then
  begin
    if CoopRole = crHost then
      Value := CommandsApplied - DialoguesApplied
    else
      Value := CommandsDone - DialoguesDone;
  end
  else if Name = 'films' then
  begin
    if CoopRole = crHost then
      Value := FilmsSent
    else
      Value := FilmsStarted;
  end
  // p10-screens. Client: days that came while the ranger was landed or docked and were kept, times it
  // caught up between two screens, days it is behind the host, days asked for again. Host: commands and orders
  // taken from a copy of an older day.
  else if Name = 'helddocked' then
    Value := DaysHeldDocked
  else if Name = 'caughtup' then
    Value := DaysCaughtUp
  else if Name = 'behind' then
  begin
    if (Galaxy <> nil) and (NewestDay > Galaxy.CurrentTurn) then
      Value := NewestDay - Galaxy.CurrentTurn;
  end
  else if Name = 'dayrequests' then
    Value := DayRequests
  else if Name = 'stepsskipped' then
    Value := DialogStepsSkipped
  else if Name = 'govreopened' then
    Value := GovernmentReopened
  else if Name = 'latecommands' then
    Value := LateCommands
  else if Name = 'lateorders' then
    Value := LateOrders
  else if Name = 'speed' then
    Value := ClockSpeed
  else if Name = 'paused' then
    Value := Ord(ClockPaused)
  else if Name = 'clockby' then
    Value := ClockBy + 1
  // p10-stops: auto-pauses made (host) or seen, the one that is on, and the alerts of each kind.
  else if Name = 'autopauses' then
    Value := AutoPauses
  else if Name = 'autopaused' then
    Value := Ord(CoopClockPaused and (AutoPauseTurn >= 0))
  else if Name = 'alertattack' then
    Value := AlertsMade[akAttack]
  else if Name = 'alerthail' then
    Value := AlertsMade[akHail]
  else if Name = 'alertcaptured' then
    Value := AlertsMade[akCaptured]
  else if Name = 'clockchanges' then
    Value := ClockChanges
  else if Name = 'filmstep' then
    Value := StarMapScreen.FilmStepIndex
  else if Name = 'filmms' then
    Value := LastFilmMs
  // p10-pipeline
  else if Name = 'filmorders' then
    Value := FilmOrders
  // p10-orders: orders given during a film that went again after the turn's (host: those that took their
  // place), that went over to the next day; the film takes orders; its route is on the map; the
  // screen asked for during it (0 none).
  else if Name = 'resent' then
  begin
    if CoopRole = crHost then
      Value := OrdersReplaced
    else
      Value := OrdersResent;
  end
  // The next day's galaxy is here and waits for the film's end.
  else if Name = 'nextday' then
    Value := Ord(CoopNextDayHeld)
  else if Name = 'orderswait' then
    Value := OrdersAwaited
  else if Name = 'carried' then
    Value := OrdersCarried
  else if Name = 'filmopen' then
    Value := Ord(StarMapScreen.FilmOrdersOpen)
  else if Name = 'stands' then
    Value := Ord((CurrentScreenId = screenStarMap) and StarMapScreen.StandsForDay)
  else if Name = 'mapx' then
    Value := StarMapScreen.GetMapCenter.X
  else if (Copy(Name, 1, 4) = 'face') and (Length(Name) = 5) then
  begin
    Rows := CoopFaces;
    I := StrToIntDef(string(Copy(Name, 5, 1)), 0) - 1;
    if (I >= 0) and (I <= High(Rows)) then
      Value := Ord(Rows[I].Ring) * 10 + Ord(Rows[I].Badge);
  end
  else if Name = 'facenote' then
    Value := Length(CoopPortraitNote)
  else if Name = 'route' then
    Value := StarMapScreen.RouteLength
  // p12-route: the dots of the way this film's ship still flies.
  else if Name = 'filmdots' then
    Value := StarMapScreen.FilmDotCount
  // p12-landing: how far from the middle of its planet or station the ranger is to land.
  else if Name = 'landoffset' then
  begin
    Value := -1;
    if (GetPlayer <> nil) and (GetPlayer.Order = soLand) then
      Value := Round(PointDistance(MakePointF(0, 0), GetPlayer.OrderDestination));
  end
  else if Name = 'afterfilm' then
    Value := Ord(StarMapScreen.FilmAction)
  // p13-delta: the largest day sent as a difference, bytes, since the last reading.
  else if Name = 'deltabytes' then
  begin
    Value := DeltaBytesMax;
    DeltaBytesMax := 0;
  end
  // p13-bubbles: changes of bubbles and journal made here (client), done for the guests (host).
  else if Name = 'notes' then
    if CoopRole = crHost then
      Value := NotesDone
    else
      Value := NotesMade
  else if Name = 'viewskept' then
    Value := ViewsKept
  else if Name = 'viewstep' then
  begin
    // Read and begun anew.
    Value := Round(StarMapScreen.LongestCameraStep);
    StarMapScreen.LongestCameraStep := 0;
  end
  else if Name = 'follows' then
    Value := Ord(FilmCameraFollow)
  else if Name = 'helddays' then
    Value := HeldDays
  else if Name = 'filmgap' then
    Value := FilmGapMs
  else if Name = 'filmgapmax' then
    Value := FilmGapMax
  else if Name = 'filmsdone' then
    Value := FilmsFinished
  // p7-reconnect: connections back after a loss, links closed by the link check, guests out of
  // reach (mask), results sent again (client) or taken again without applying (host), actions
  // the next galaxy undid (client).
  else if Name = 'reconnects' then
    Value := Reconnects
  else if Name = 'linkslost' then
    Value := LinksLost
  else if Name = 'offline' then
    Value := OfflineMask
  else if Name = 'resultresent' then
  begin
    if CoopRole = crHost then
      Value := ResultsRepeated
    else
      Value := ResultsResent;
  end
  else if Name = 'lostactions' then
    Value := UnansweredLost + OfflineDropped
  else if Name = 'autotravel' then
    Value := AutoTravelDays
  else if Name = 'standingstops' then
    Value := StandingStops
  else if Name = 'timer' then
  begin
    // ms left of the turn timer, -1 when none runs this day
    if not TurnTimeLeft(Value) then
      Value := -1;
  end
  else if Name = 'autoended' then
    Value := AutoEnds
  else if Name = 'withdrawn' then
    Value := Withdrawals
  else if Name = 'cut' then
    Value := CutDays
  else if Name = 'parked' then
  begin
    if CoopRole = crHost then
    begin
      if Peers <> nil then
        for I := 0 to Peers.Count - 1 do
          if TCoopPeer(Peers[I]).Parked <> ParkNone then
            Inc(Value);
    end
    else
      Value := LocalParked;
  end
  else if Name = 'parkdays' then
    Value := ParkDays
  else if Name = 'parkedsnapshots' then
    Value := ParkedSnapshots
  else if Name = 'battlesnapshots' then
    Value := BattleSnapshots
  else if Name = 'results' then
    Value := ResultsSent + ResultsApplied
  else if Name = 'parkedmask' then
    Value := ParkedMask
  else if Name = 'battleoffersheld' then
    Value := BattleOffersHeld
  else if Name = 'battlesrefused' then
    Value := BattlesRefused
  else if Name = 'staledropped' then
    Value := StaleDropped
  else if Name = 'debt' then
  begin
    if (Galaxy <> nil) and (GetPlayer <> nil) then
      Value := GetPlayer.TimeDebt
    else
      Value := 0;
  end
  else if Name = 'debtends' then
    Value := DebtEnds
  else if Name = 'questgone' then
    Value := QuestResultsWithoutQuest
  else if Name = 'heldmax' then
    Value := HeldDaysMax
  else if Name = 'capturedexits' then
    Value := CapturedPlanetExits
  // p9-room: the room as this copy sees it; <n> is a place, 1-based.
  else if Name = 'roomrev' then
    Value := ViewRevision
  else if Name = 'roomslot' then
    Value := CoopRoomOwnPlace + 1
  else if Name = 'roomplaces' then
    Value := ViewPlaces
  else if Name = 'roomtaken' then
  begin
    for I := 0 to ViewPlaces - 1 do
      if ViewPlace[I].Taken and not ViewPlace[I].Host then
        Inc(Value);
  end
  else if Name = 'roomready' then
  begin
    for I := 0 to ViewPlaces - 1 do
      if ViewPlace[I].Ready then
        Inc(Value);
  end
  else if Name = 'roomfull' then
  begin
    if CoopRole = crHost then
      Value := Ord(MenuRoom and CoopRoomFull)
    else
      Value := Ord(MenuRoom and RosterFull);
  end
  else if Name = 'roomrefused' then
    Value := RoomRefusals
  else if Name = 'roomchanges' then
    Value := RoomChanges
  else if Name = 'roomadmin' then
    Value := Ord(CoopRoomOwnAdmin)
  // p9-continue: 1 a save's room, 2 one that has not begun; its save's day.
  else if Name = 'roomsave' then
    Value := Ord(ViewSave) + Ord(ViewSave and ViewSaveOpen)
  else if Name = 'roomsaveday' then
    Value := ViewSaveDay
  else if Copy(Name, 1, 12) = 'roomsetting:' then
    Value := CoopRoomSetting(UnicodeString(Copy(Name, 13, MaxInt)))
  else if (Copy(Name, 1, 4) = 'room') and (Pos(':', Name) > 0) then
  begin
    I := StrToIntDef(Copy(Name, Pos(':', Name) + 1, MaxInt), 0) - 1;
    if (I < 0) or (I >= MaxHumanPlayers) then
      Exit(False);
    Key := Copy(Name, 1, Pos(':', Name) - 1);
    if Key = 'roomrace' then Value := Ord(ViewPlace[I].Choice.Race)
    else if Key = 'roompreset' then Value := ViewPlace[I].Choice.Preset
    else if Key = 'roomportrait' then Value := ViewPlace[I].Choice.Portrait
    else if Key = 'roomskills' then Value := Ord(ViewPlace[I].Choice.Skills[0]) * 10 + Ord(ViewPlace[I].Choice.Skills[1])
    else if Key = 'roomitems' then Value := ViewPlace[I].Choice.Items[0] * 100 + ViewPlace[I].Choice.Items[1]
    else if Key = 'roomnamed' then Value := Ord(ViewPlace[I].Choice.Name <> '')
    else if Key = 'roomreadyat' then Value := Ord(ViewPlace[I].Ready)
    else if Key = 'roomadminat' then Value := Ord(ViewPlace[I].Admin)
    else if Key = 'roomtakenat' then Value := Ord(ViewPlace[I].Taken)
    else
      Exit(False);
  end
  else if Name = 'chats' then
    Value := ChatsShown
  else if Name = 'chatlines' then
    Value := Length(ChatLines)
  else if Name = 'chatpanel' then
    Value := CoopChatPanelState
  else if Name = 'playertable' then
    Value := CoopPlayerTableRows
  else if Name = 'ping' then
    Value := OwnRoundTrip
  else if Name = 'pingstaken' then
    Value := PingsTaken
  else if Name = 'chatsent' then
    Value := ChatsSent
  else if Name = 'achievementssent' then
    Value := AchievementsSent
  else if Name = 'achievementsreceived' then
    Value := AchievementsReceived
  else if Name = 'dialoguediffs' then
    Value := DialogStateDiffs
  else if Name = 'refused' then
  begin
    if CoopRole = crHost then
      Value := CommandsRefused
    else
      Value := CommandsDenied;
  end
  else
    Result := False;
end;

initialization
  CoopKellerHeld := @HostKellerHeld;
  AchievementLock := TCriticalSection.Create;

finalization
  AchievementLock.Free;

end.
