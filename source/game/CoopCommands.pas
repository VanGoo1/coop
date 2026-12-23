unit CoopCommands;

{$I GameOptions.inc}

// Co-op network commands (checklists p3-goods, p3-equip): what a network client's human did in
// a screen between two snapshots, besides its ship's orders (CoopOrders). The client does it on
// its own copy of the galaxy as in single player and sends a command; the host checks it against
// its galaxy, which may have changed meanwhile (the host's own ranger or another client traded at
// the same market), and repeats it for that human as the active player. A refused command is
// undone on the client by the next snapshot.
//
// Format (little-endian; strings UTF-16 with a zero terminator):
//   u8 kind, u32 ship id of the human, then by kind
//   ckBuyGoods, ckSellGoods: location, u8 good (TGoodsIndex), i32 count, i32 unit price the
//     client saw, u32 ship id whose hold the goods are sold from (0: the human's own; else its
//     tranclucator there, the ship screen's "sell all" of that hold)
//   ckPriceNote: str key, str text (the market's prices as a note on the main panel)
//   ckBuyEquipment: location, u32 item id (in the location's equipment shop), i32 price paid
//   ckSellItem: location, u32 item id (in the human's hull, hold, artefacts or storage here),
//     i32 count (0: the whole item; else a stack is split and that many sold), i32 price got,
//     u8 flags (1: sold by "sell all", whose galaxy event has no location)
//   ckRepairHull, ckRefuel: location, i32 price paid
//   ckStoreTranclucator: u32 ship id of the human's tranclucator docked or landed with it,
//     u32 id of the artefact the client packed it into
//   ckShipLayout: what the human has: the hull and the equipment (Inventory), the artefacts,
//     each a u16 count and possessions; per good i32 count, i32 total cost in the hold; the
//     storage's owner (u8 kind: 1 planet, 2 the ship docked to, 0 none; u32 id) and its
//     entries there, u16 count and per entry i32 slot and a possession; the satellites out of
//     the hold (TPlayer.Satellites), u16 count and possessions; u32 id of the human's
//     tranclucator whose hold the ship screen shows (0 none) and, if one, its equipment,
//     artefacts and goods as for the human
//   ckRepairItems: location, i32 money paid, i32 nodes (protoplasm) used, u16 count and u32 ids
//     of the items repaired (the ship screen's special slot 1 or its "repair all")
//   ckBuyFuel: location, u32 id of the human's tanks or cistern, i32 units, i32 price paid
//   ckBuyMissiles: location, u32 id of the human's weapon, i32 missiles, i32 price paid
//   ckTrainSkill: u8 skill (TPilotSkill), u32 ship id (0: the human; else its tranclucator
//     there, trained with the human's free experience)
//   ckItemAction: u8 action (ia*), u32 source (an item id; for iaGoodsOnItem the good), i32 count
//     (iaGoodsOnItem: the units offered to the target), i32 held (iaGoodsOnItem: the units taken
//     up), u32 target item id (0 none), i32 the result the client's scripts gave (iaUse: sent
//     before the item's code runs, 0)
//   ckEquipmentSet: u8 configuration (0..9), u8 flags (ec*)
//   ckPlanetLoot: u32 planet id, u32 id of the item the human picks up from what its satellites
//     found there (fPlanetNO)
//   ckGovernment (fGov, checklist p3-gov): location (the planet), u8 action (ga*), u32 object id
//     (gaBuyMap: the constellation; gaBail: the prisoner ship), i32 value (gaAcceptQuest,
//     gaCloseQuest, gaTurnInQuest: the quest type; gaDeclineBattle: the map id; gaPrison: 1 after a
//     cancelled planetary battle), i32 quest number, i32 negotiation level (-1 easier .. 1 harder),
//     i32 money (the price paid, or the quest's reward), i32 deadline day, u16 count and u32 ids of
//     the items the client got (the letter of a quest taken, rewards)
//   ckStation (fRuinsTalk, checklist p3-gov): location (the station), u8 action (sa*), u32 object
//     id, i32 value, i32 money, i32 extra, i32 day, u16 count and u32 ids of the items the client
//     got, wide string text (see the sa* constants for what each means)
//   ckDialog (checklist p3-gov): location, then the steps of script code a screen of the client ran
//     (a government's dialogue, the scripts started when a planet's screen opens), see CoopDialogs
//   ckMinigameResult (checklists p5-questres, p5-debt, p5-robots): u8 minigame (mg*), then for a text
//     quest: location (the planet), i32 the day the quest began on the client, i32 the quest's
//     days, u8 what it was (qs*), u8 how it ended (qo*), u8 1 if it completes the government's
//     quest (CompleteOnFinish), i32 the planet's relation change on success, i32 the money the
//     ranger got (negative: lost), u16 count and per galaxy-wide script variable it set str name,
//     i32 value (for qsScript the variables of the quest's script, or galaxy-wide ones where it has
//     none), u16 count and u32 ids of the items the client's ranger got; for qsScript then i32 the
//     script's index in Galaxy.Scripts (-1 none) and u8 the GQuestStatus the quest gave it (2
//     success, 3 failure; 0 the quest was left and waits). Made on the day the quest began, so the
//     host takes it on a later day too.
//     For a planetary battle (mgPlanetBattle, checklist p5-robots): location (the planet; the
//     Terron for pbTerron), u8 whose battle (pb*), i32 map id, i32 difficulty (the government's
//     support: 1 none, 2 reinforcements, 3 bombardment; 1 for the Terron), i32 how it ended (2 lost,
//     3 won, 4 cancelled; -1 it did not take place: the client's battle engine failed, checklist
//     rh-crash; nothing applies at a government, the ranger takes off from the Terron), six i32 statistics (signed
//     time ms, robots built, robots destroyed, turrets built, turrets destroyed, buildings
//     destroyed), i32 the money the client's ranger got, u16 count and u32 ids of the items it got.
//     A battle passes no day: it is made on the day it was fought. For pbScript the location is
//     wherever the ranger is, the difficulty the script's index, and the host resumes the script
//     (GRobotStatus) as the client's ranger; -1 leaves the battle waiting for another try.
//     For the arcade of a black hole (mgArcade, checklist p5-arcade): i32 the hull's points, u16
//     count and per item gone (thrown out) u32 id, u16 count and per stack whose units changed
//     u32 id and i32 units, u16 count and per new item u8 list (0 hold and equipment, 1
//     artefacts), u32 the client's id, u8 item type, u32 size and the item as the save writes it
//     (TItem.SaveToBuffer), u8 count and per good whose cargo changed u8 good, i32 units, i32 cost
//     (both added), i32 the script's index in Galaxy.Scripts for a script's arcade (StartAB; -1 a
//     black hole's) and u8 the GABStatus it gives (2: over, 3: lost; the host resumes the script
//     as the client's ranger). Hull 0: the arcade was lost; the host leaves 1 point and the
//     capsule due (TPlayer.CapsuleDue). Made on the day the ranger went into the hole or the script asked.
//   ckHailAnswer (checklist p8-nohost, CoopHails): u32 id of the ship that hailed the human during
//     the host's day, u8 the hail (TTalkKind), u8 the answer (0 declined, 1 accepted)
// A location is u8 kind (1 planet, 2 station, 3 a star's space, 4 docked with a ship that is no
// station: the Terron, 0 none) and u32 id. A possession is u8 kind:
//   pkGoods (storage only): u8 good, i32 quantity, i32 cost; else u32 item id, u8 equipped,
//   u32 assigned slot, then for pkCountable u8 item type, str config block, i32 dominator
//   series, i32 units, for pkFuel (tanks, cistern) i32 fuel, for pkSatellite u32 target planet
//   id (0 none), i32 trajectory index, for pkPlain nothing.
// The items a command names are looked for on the human's ship, on its tranclucators where it
// is (the ship screen shows their holds from the hangar) and in its storage there; iaDropGoods
// names the hull of the ship whose goods are thrown out as its target.
// Ids of items a client made since its snapshot are noted on the host (ForgetClientItemIds).

interface

uses
  EC_Buf,
  aGalaxyStruct,
  aItem,
  aPlayer,
  aShip;

const
  ckBuyGoods = 1;
  ckSellGoods = 2;
  ckPriceNote = 3;
  ckBuyEquipment = 4;
  ckSellItem = 5;
  ckRepairHull = 6;
  ckRefuel = 7;
  ckStoreTranclucator = 8;
  ckShipLayout = 9;
  ckRepairItems = 10;
  ckBuyFuel = 11;
  ckBuyMissiles = 12;
  ckTrainSkill = 13;
  ckItemAction = 14;
  ckEquipmentSet = 15;
  ckPlanetLoot = 16;
  ckGovernment = 17;
  ckDialog = 18;
  ckStation = 19;
  ckMinigameResult = 20;
  ckCapsuleCall = 21;
  ckGameEnd = 22;
  ckHailAnswer = 23;

  // Minigames whose result is a command (ckMinigameResult).
  mgTextQuest = 1;
  mgPlanetBattle = 2;
  mgArcade = 3;

  // Whose planetary battle it was (ckMinigameResult, mgPlanetBattle).
  pbGovernment = 1;       // the government's, offered at this planet (fGov)
  pbTerron = 2;           // the Terron's, the ranger docked with it (fStarMap); difficulty 1
  pbScript = 3;           // a script's (StartRobots) whose owner is the ranger (checklist p6-owner);
                          // difficulty is the script's index in Galaxy.Scripts, the map id -1 if
                          // the script's map file is not in the list

  // What a text quest was (ckMinigameResult).
  qsNone = 0;
  qsGovernment = 1;       // the government's planet quest at this planet
  qsPrison = 2;           // the prison's quest
  qsScript = 3;           // a quest a script queued; the host resumes the script (GQuestStatus)

  // How a text quest ended.
  qoLeft = 0;             // the screen closed without an end (a script quest's exit button)
  qoSuccess = 1;
  qoFailure = 2;
  qoDeath = 3;            // not sent in co-op: a death there is a retry or a failure (medical centre)

  // What the government screen did (ckGovernment).
  gaBribe = 1;            // the bribe paid
  gaBuyMap = 2;           // the map of the uncharted neighbour constellation bought
  gaBail = 3;             // a prisoner of the planet bailed out
  gaAcceptQuest = 4;      // the quest offered taken, after negotiating
  gaCloseQuest = 5;       // a text quest offered closed for good
  gaDeclineBattle = 6;    // the planetary battle offered declined
  gaDeclineAllBattles = 7;   // no planetary battles offered any more
  gaTurnInQuest = 8;      // a quest of the ranger's turned in here
  gaLiberation = 9;       // the liberator's rewards collected
  gaPrison = 10;          // the ranger goes to prison
  gaLeavePrison = 11;     // and has served its term

  // What a station's own services did (ckStation, fRuinsTalk).
  saDepositNodes = 1;     // ranger centre: the nodes in the hold handed in (value: count)
  saBuyModule = 2;        // ranger centre: a micromodule for nodes (value: offer 1..3, extra:
                          // the module template, money: the nodes)
  saModuleForNodes = 3;   // ranger centre: a micromodule given for nodes (object: the item,
                          // money: the nodes)
  saTakeLoan = 4;         // business centre: a loan (value: offer 1..3, money: the sum, extra:
                          // the debt, day: due)
  saRepayLoan = 5;        // business centre: the debt paid back (money)
  saDeposit = 6;          // business centre: a deposit (value: offer 1..3, money: the sum,
                          // extra: the interest rate in tenths of a percent)
  saWithdraw = 7;         // business centre: the deposit taken back (money: paid out)
  saMedicalPolicy = 8;    // business centre: the medical policy bought (money)
  saExamine = 9;          // medical centre: the doctor looked at the captain's diseases
  saTreat = 10;           // medical centre: a disease cured (value: 1..12, money)
  saTreatAll = 11;        // medical centre: every disease cured (money)
  saStimulant = 12;       // medical centre: a stimulant bought (value: 13..24, money, day: expires)
  saModernize = 13;       // any station: its modernization paid for (money)
  saSpecialShip = 14;     // pirate, military or science base: its special hull bought (money)
  saInvest = 15;          // business centre: an investment (value: the project TCoalitionProject,
                          // object: the star of the new station or the planet of the war
                          // subsidy, money)
  saTradeAdvice = 16;     // business centre: trade advice (value: 1 near, 2 far, object: the
                          // galaxy's random state before the search, extra: routes found,
                          // money: paid, 0 when none was found)
  saImprove = 17;         // science base: an item improved (object: the item, value: the
                          // TImprovementKind, extra: the detail, money)
  saRepair = 18;          // pirate, military or science base: the ship repaired (money, extra:
                          // nodes)
  saSatellite = 19;       // science base: its satellite bought (object: the item, money)
  saResearchSell = 20;    // science base: dominator things given to a research section (value:
                          // the series, extra: 1 remains, 2 equipment, 3 the item object,
                          // money: paid out)
  saResearchProgram = 21; // science base: a finished research's program bought (value: the
                          // series, money)
  saNationality = 22;     // pirate base: a new face (value: the race, extra: the portrait, money,
                          // text: the name)
  saSideChange = 23;      // pirate base: to the pirates or back (value: 1 a pirate now, money)
  saPirateNodes = 24;     // pirate base: nodes bought (value: how many, money)
  saPirateProgram = 25;   // pirate base: a program batch for nodes (value: TProgramIndex, money:
                          // the nodes)
  saSubCrack = 26;        // pirate base: the sub-crack bought (value: 1 at half price, money)
  saChameleon = 27;       // pirate base: a chameleon charge (value: the series, money)
  saProgramRewards = 28;  // military base: the programs earned against dominators taken
  saWarOperation = 29;    // military base: a liberation operation ordered (object: the galaxy's
                          // random state before, value: 1 a group was sent, money: its price,
                          // extra: the price when none could be sent)
  saPromotion = 30;       // military base: a promotion given as the screen opened (value: the
                          // new rank, extra: the equipment's TItemType; items: the micromodule
                          // at rank 7, the equipment)
  saVictoryMedal = 31;    // ranger centre: a medal for a beaten dominator series (value: the
                          // series)
  saDominionShip = 32;    // dominion: a ship built (value: how many items, money: the shop's
                          // items; text: "source:id" for each, sources 0 hold, 1 storage, 2 shop)
  saDominionImprove = 33; // dominion: an item improved (object: the item, money, extra: nodes)
  saPirateLicense = 34;   // dominion: the pirate license bought or prolonged (money)
  saDominionTravel = 35;  // dominion: its jump ordered (object: the star, money; object 0: the
                          // jump called off)
  saDominionRelocate = 36;  // dominion: moved to another star (object: the star, money)
  saDominionAssault = 37; // dominion: an assault ordered (object: the star, value: the
                          // TStarFaction attacked, money)
  saDominionAmbush = 38;  // dominion: an ambush ordered (object: the star, money)
  saDominionRaid = 39;    // dominion: a pirate raid ordered (object: the dominion's random state
                          // before, value: 1 the raid set off, money)

  sfSellAll = 1;

  // What the ship screen did with an item taken up (ckItemAction).
  iaMicroModule = 1;      // a micromodule built into the target
  iaOnItem = 2;           // the item used on the target: the two items' scripts
  iaGoodsOnItem = 3;      // goods used on the target: its script
  iaUse = 4;              // the item's "use" code
  iaHullFromStorage = 5;  // a hull from the storage here replaces the ship's hull
  iaDrop = 6;             // the item thrown out (count: of a stack, 0 the whole item)
  iaDropGoods = 7;        // count units of the good thrown out (held 1: taken from storage)

  // ckEquipmentSet flags.
  ecSaveOnly = 1;         // Ctrl+digit: the equipment kept as the configuration
  ecNoApply = 2;          // chosen with Ctrl held: not put on

var
  // Set by the session while a dialog is open over the host's screen: a screen routine of the
  // host may then hold a slot of the shop grid (TemporaryShopSlots), so a command that has to
  // take the grid apart waits (ApplyHumanCommand's Later).
  ShopGridBusy: Boolean = False;

// A purchase (Buy) or sale of Count units of Good at the market where Human is (a planet or
// a station), at UnitPrice each; written before the trade is made. FromShip: Human's
// tranclucator whose hold the goods are sold from (nil: Human's own hold).
procedure WriteGoodsTrade(Buffer: TBufEC; Human: TPlayer; Buy: Boolean; Good: Byte; Count, UnitPrice: Integer;
    FromShip: TShip = nil);

// The prices of a market saved as a note (the goods shop's "save prices" button).
procedure WritePriceNote(Buffer: TBufEC; Human: TPlayer; const Key, Text: WideString);

// Item bought from the equipment shop where Human is, for Price (ShopItemPurchasePrice).
procedure WriteEquipmentPurchase(Buffer: TBufEC; Human: TPlayer; Item: TItem; Price: Integer);

// Item of Human sold where it is for Price: whole (Count 0) or Count of a stack; Flags sf*.
procedure WriteItemSale(Buffer: TBufEC; Human: TPlayer; Item: TItem; Count, Price: Integer; Flags: Byte);

// ckCapsuleCall: Human in its rescue capsule calls the rescue service now (TPlayer.CallRescueNow).
procedure WriteCapsuleCall(Buffer: TBufEC; Human: TPlayer);

// ckGameEnd (DECISIONS.md 2026-12-08, CoopEndings): Human chose the ending Reason in a script of its
// copy: its own (it leaves the game) or, World, the game's for every human.
procedure WriteGameEnd(Buffer: TBufEC; Human: TPlayer; Reason: Integer; World: Boolean);

// ckHailAnswer: Human's answer to a hail it got during the host's day (CoopHails).
procedure WriteHailAnswer(Buffer: TBufEC; Human: TPlayer; ShipId: Cardinal; Kind, Answer: Byte);

// The hangar's hull repair (Repair) or refuelling, Price paid.
procedure WriteHangarService(Buffer: TBufEC; Human: TPlayer; Repair: Boolean; Price: Integer);

// The ship screen's repairs: Items mended for Price, Nodes of protoplasm used.
procedure WriteRepair(Buffer: TBufEC; Human: TPlayer; const Items: array of TItem; Price, Nodes: Integer);

// Units of fuel bought into Item (tanks or a cistern) for Price.
procedure WriteFuelPurchase(Buffer: TBufEC; Human: TPlayer; Item: TItem; Units, Price: Integer);

// Missiles bought for Weapon for Price.
procedure WriteMissilePurchase(Buffer: TBufEC; Human: TPlayer; Weapon: TItem; Count, Price: Integer);

// Human trained Skill of Ship (Human or its tranclucator) with its free experience.
procedure WriteSkillTraining(Buffer: TBufEC; Human: TPlayer; Ship: TShip; Skill: Byte);

// Human picks up Item, found by its satellites on the planet where it is.
procedure WritePlanetLoot(Buffer: TBufEC; Human: TPlayer; Item: TItem);

// Ship is Human's tranclucator where Human is, whose hold the ship screen can show and the
// commands carry.
function IsHumanTranclucatorHere(Human: TPlayer; Ship: TObject): Boolean;

// Something the ship screen did with an item taken up (ia*): Source is the item (nil for goods),
// Good, Count and Held the goods, Target the item it was used on (nil none), Outcome the result of
// the client's scripts.
procedure WriteItemAction(Buffer: TBufEC; Human: TPlayer; Action: Byte; Source: TItem; Good: Byte;
    Count, Held: Integer; Target: TItem; Outcome: Integer);

// The ship screen's equipment configuration Index chosen or kept (Flags ec*).
procedure WriteEquipmentSet(Buffer: TBufEC; Human: TPlayer; Index, Flags: Byte);

type
  TItemIds = array of Cardinal;
  TItemArray = array of TItem;

// The ids of Human's equipment, hold and artefacts.
function HumanItemIds(Human: TPlayer): TItemIds;
// The host's id of the item a client of Human calls Id (the same id unless noted otherwise).
function HostItemId(Human: TPlayer; Id: Cardinal): Cardinal;
// Human's items (equipment, hold, artefacts) that are not in Before, in that order.
function NewHumanItems(Human: TPlayer; const Before: TItemIds): TItemArray;

// Something the government screen did for Human (ga*, see ckGovernment); Items: what Human got.
procedure WriteGovernmentAction(Buffer: TBufEC; Human: TPlayer; Action: Byte; ObjectId: Cardinal;
    Value, Number, Level, Money, Deadline: Integer; const Items: array of TItem);

// Human used a service of the station it is docked at (ckStation).
procedure WriteStationAction(Buffer: TBufEC; Human: TPlayer; Action: Byte; ObjectId: Cardinal;
    Value, Money, Extra, Day: Integer; const Items: array of TItem; const Text: WideString = '');

// Item has a script that may answer being used on another item or having one used on it (its
// script item, or an artefact's or useless item's action code).
function ItemHasActionCode(Item: TItem): Boolean;

// Human has finished a text quest at its planet (ckMinigameResult): Source qs*, Outcome qo*, Days
// the quest took, begun on StartTurn; Money got; the galaxy-wide script variables it set; the
// items Human got (Items).
procedure WriteQuestResult(Buffer: TBufEC; Human: TPlayer; StartTurn, Days: Integer; Source, Outcome: Byte;
    Completed: Boolean; RelationDelta, Money: Integer; const ExtNames: array of WideString;
    const ExtValues: array of Integer; const Items: array of TItem; ScriptIndex: Integer; ScriptStatus: Byte);

// Human has fought the planetary battle MapId of Source (pb*) at its planet (ckMinigameResult):
// Difficulty, Mode (2 lost, 3 won, 4 cancelled), the battle's Statistics, the Money Human got and
// the Items it got.
procedure WriteBattleResult(Buffer: TBufEC; Human: TPlayer; Source: Byte; MapId, Difficulty, Mode: Integer;
    const Statistics: TPlanetBattleStatistics; Money: Integer; const Items: array of TItem);

type
  // What Human had when it went into the arcade (NoteArcadeStart), to tell what the arcade
  // changed (WriteArcadeResult).
  TArcadeStart = record
    Ids: TItemIds;
    Units: array of Integer;   // per id: a stack's units, -1 not a stack
    Goods: array[TGoodsIndex] of TCargoGoodsEntry;
    // The arcade's kills (they make Keller's hits weaker, ab_Hit) and the rank points they give.
    HoleKills, HyperspaceKills, RankPoints: Integer;
  end;

function NoteArcadeStart(Human: TPlayer): TArcadeStart;
// Human is out of the arcade (ckMinigameResult, mgArcade): its hull and what it picked up and
// threw out there since Start.
// ScriptIndex: a script's arcade (its index in Galaxy.Scripts, Status the GABStatus it gives), -1
// a black hole's.
procedure WriteArcadeResult(Buffer: TBufEC; Human: TPlayer; const Start: TArcadeStart; ScriptIndex: Integer;
    Status: Integer);

// Human has packed its tranclucator Ship into an artefact in its storage here.
procedure WriteStoreTranclucator(Buffer: TBufEC; Human: TPlayer; Ship: TShip);

// Human's client has loaded a snapshot (nil: every client): the ids of items it made before are
// gone.
procedure ForgetClientItemIds(Human: TPlayer);

// How Human's items are arranged: which are equipped, in which slots, in which order, which
// satellites are out at a planet; with Other (Human's tranclucator where it is, else nil) that
// ship's too. Changed in the ship screen and the uninhabited planet's screen; the host takes it
// when Human has the same items.
procedure WriteShipLayout(Buffer: TBufEC; Human: TPlayer; Other: TShip = nil);

// Where Human is, as the commands write it (a planet, a station, or none).
procedure WriteHumanLocation(Buffer: TBufEC; Human: TPlayer);
// The name of the planet or station where Human is.
function LocationName(Human: TPlayer): UnicodeString;

// Co-op (checklist p5-conflicts): the host holds the deadlines of a human that its own computer
// reports in a minigame (DECISIONS.md, 2026-12-01). HoldMinigameDeadlines: a day starts without
// Human; the quests that would fail on their day are moved on by that day, unless Human is in
// hyperspace (the passage of a black hole takes its days in single play too). A text quest's
// result gives back the days its own steps took (MinigameResult).
procedure HoldMinigameDeadlines(Human: TPlayer);
// Human is back: the days held (0 if none), with news for it when it has such quests.
function EndMinigameDeadlines(Human: TPlayer): Integer;
// A new session: nothing is held.
procedure ForgetHeldDeadlines;

var
  // Test aid: a government's text quest whose result found no such quest of the ranger any more.
  QuestResultsWithoutQuest: Integer = 0;

// Repeats a command for Human. False (and nothing changed) when it cannot apply; Text says
// what was done or why not. Later: nothing done, the command has to be tried again (ShopGridBusy).
function ApplyHumanCommand(Human: TPlayer; Buffer: TBufEC; out Text: UnicodeString; out Later: Boolean): Boolean;
// The human whose arcade result said Keller's talk follows, while the host has not repeated it
// yet; nil when none.
function KellerTalkPendingHuman: TPlayer;

implementation

uses
  Classes,
  Math,
  SysUtils,
  EC_Expression,
  GameDiagnostics,
  CoopEndings,
  CoopHails,
  aMyFunction,
  Globals,
  GlobalsV,
  aConst,
  aGalaxy,
  aGalaxyEvent,
  aPlanet,
  aRuins,
  aScript,
  aTranclucator,
  aRanger,
  aNormalShip,
  Achievements,
  SE_Space,
  fEquipmentShop,
  fGoodsShop2,
  fGov,
  fHangar,
  fStarMap,
  StationServices,
  fPlanetQuest,
  CoopDialogs,
  aKling,
  ab_Hit,
  ab_Ship,
  Robot;

const
  LocationPlanet = 1;
  LocationStation = 2;
  // In a star's space (a talk with a ship, trading with it): the star's id.
  LocationSpace = 3;
  // Docked with a ship that is no station (the Terron): the ship's id.
  LocationShip = 4;

type
  ECommandLater = class(Exception);

var
  // The host's own ranger while a command is made as another human.
  HostPlayer: TPlayer;
  // Host: the human whose arcade's result said Keller's talk followed; its next dialogue is that
  // talk (DialogTrace).
  KellerTalkHuman: TPlayer;

function HumanLocation(Human: TPlayer): TObject;
begin
  if Human.IsOnPlanet then
    Result := Human.CurrentPlanet
  else if Human.DockedTo is TRuins then
    Result := Human.DockedTo
  else
    Result := nil;
end;

procedure WriteLocation(Buffer: TBufEC; Human: TPlayer);
begin
  if Human.IsOnPlanet then
  begin
    Buffer.AddByte(LocationPlanet);
    Buffer.AddDWord(Human.CurrentPlanet.Id);
  end
  else if Human.DockedTo is TRuins then
  begin
    Buffer.AddByte(LocationStation);
    Buffer.AddDWord(Human.DockedTo.Id);
  end
  else if Human.DockedTo <> nil then
  begin
    Buffer.AddByte(LocationShip);
    Buffer.AddDWord(Human.DockedTo.Id);
  end
  else if Human.CurrentStar <> nil then
  begin
    Buffer.AddByte(LocationSpace);
    Buffer.AddDWord(Human.CurrentStar.Id);
  end
  else
  begin
    Buffer.AddByte(0);
    Buffer.AddDWord(0);
  end;
end;

// Reads a location and checks that Human is there; '' when it is.
function ReadLocation(Buffer: TBufEC; Human: TPlayer): UnicodeString;
var
  Kind: Byte;
  Id: Cardinal;
begin
  Result := '';
  Kind := Buffer.GetByte;
  Id := Buffer.GetUInt32;
  case Kind of
    LocationPlanet:
      if not Human.IsOnPlanet or (Human.CurrentPlanet.Id <> Id) then
        Result := 'the ranger is not on that planet';
    LocationStation:
      if not (Human.DockedTo is TRuins) or (Human.DockedTo.Id <> Id) then
        Result := 'the ranger is not docked to that station';
    LocationSpace:
      if Human.IsOnPlanet or (Human.DockedTo <> nil) or (Human.CurrentStar = nil) or (Human.CurrentStar.Id <> Id) then
        Result := 'the ranger is not in that star''s space';
    LocationShip:
      if (Human.DockedTo = nil) or (Human.DockedTo is TRuins) or (Human.DockedTo.Id <> Id) then
        Result := 'the ranger is not docked with that ship';
  else
    Result := WideFormat('unknown location kind %d', [Kind]);
  end;
end;

procedure WriteGoodsTrade(Buffer: TBufEC; Human: TPlayer; Buy: Boolean; Good: Byte; Count, UnitPrice: Integer;
    FromShip: TShip);
begin
  if Buy then
    Buffer.AddByte(ckBuyGoods)
  else
    Buffer.AddByte(ckSellGoods);
  Buffer.AddDWord(Human.Id);
  WriteLocation(Buffer, Human);
  Buffer.AddByte(Good);
  Buffer.AddInt32(Count);
  Buffer.AddInt32(UnitPrice);
  if (FromShip <> nil) and (FromShip <> Human) then
    Buffer.AddDWord(FromShip.Id)
  else
    Buffer.AddDWord(0);
end;

procedure WritePriceNote(Buffer: TBufEC; Human: TPlayer; const Key, Text: WideString);
begin
  Buffer.AddByte(ckPriceNote);
  Buffer.AddDWord(Human.Id);
  Buffer.AddWideStringZ(Key);
  Buffer.AddWideStringZ(Text);
end;

procedure WriteEquipmentPurchase(Buffer: TBufEC; Human: TPlayer; Item: TItem; Price: Integer);
begin
  Buffer.AddByte(ckBuyEquipment);
  Buffer.AddDWord(Human.Id);
  WriteLocation(Buffer, Human);
  Buffer.AddDWord(Item.Id);
  Buffer.AddInt32(Price);
end;

procedure WriteItemSale(Buffer: TBufEC; Human: TPlayer; Item: TItem; Count, Price: Integer; Flags: Byte);
begin
  Buffer.AddByte(ckSellItem);
  Buffer.AddDWord(Human.Id);
  WriteLocation(Buffer, Human);
  Buffer.AddDWord(Item.Id);
  Buffer.AddInt32(Count);
  Buffer.AddInt32(Price);
  Buffer.AddByte(Flags);
end;

procedure WriteCapsuleCall(Buffer: TBufEC; Human: TPlayer);
begin
  Buffer.AddByte(ckCapsuleCall);
  Buffer.AddDWord(Human.Id);
end;

procedure WriteGameEnd(Buffer: TBufEC; Human: TPlayer; Reason: Integer; World: Boolean);
begin
  Buffer.AddByte(ckGameEnd);
  Buffer.AddDWord(Human.Id);
  Buffer.AddInt32(Reason);
  Buffer.AddBoolean(World);
end;

procedure WriteHailAnswer(Buffer: TBufEC; Human: TPlayer; ShipId: Cardinal; Kind, Answer: Byte);
begin
  Buffer.AddByte(ckHailAnswer);
  Buffer.AddDWord(Human.Id);
  Buffer.AddDWord(ShipId);
  Buffer.AddByte(Kind);
  Buffer.AddByte(Answer);
end;

procedure WriteHangarService(Buffer: TBufEC; Human: TPlayer; Repair: Boolean; Price: Integer);
begin
  if Repair then
    Buffer.AddByte(ckRepairHull)
  else
    Buffer.AddByte(ckRefuel);
  Buffer.AddDWord(Human.Id);
  WriteLocation(Buffer, Human);
  Buffer.AddInt32(Price);
end;

procedure WriteRepair(Buffer: TBufEC; Human: TPlayer; const Items: array of TItem; Price, Nodes: Integer);
var
  I: Integer;
begin
  Buffer.AddByte(ckRepairItems);
  Buffer.AddDWord(Human.Id);
  WriteLocation(Buffer, Human);
  Buffer.AddInt32(Price);
  Buffer.AddInt32(Nodes);
  Buffer.AddWord(Length(Items));
  for I := 0 to High(Items) do
    Buffer.AddDWord(Items[I].Id);
end;

procedure WriteFuelPurchase(Buffer: TBufEC; Human: TPlayer; Item: TItem; Units, Price: Integer);
begin
  Buffer.AddByte(ckBuyFuel);
  Buffer.AddDWord(Human.Id);
  WriteLocation(Buffer, Human);
  Buffer.AddDWord(Item.Id);
  Buffer.AddInt32(Units);
  Buffer.AddInt32(Price);
end;

procedure WriteMissilePurchase(Buffer: TBufEC; Human: TPlayer; Weapon: TItem; Count, Price: Integer);
begin
  Buffer.AddByte(ckBuyMissiles);
  Buffer.AddDWord(Human.Id);
  WriteLocation(Buffer, Human);
  Buffer.AddDWord(Weapon.Id);
  Buffer.AddInt32(Count);
  Buffer.AddInt32(Price);
end;

procedure WriteSkillTraining(Buffer: TBufEC; Human: TPlayer; Ship: TShip; Skill: Byte);
begin
  Buffer.AddByte(ckTrainSkill);
  Buffer.AddDWord(Human.Id);
  Buffer.AddByte(Skill);
  if (Ship <> nil) and (Ship <> Human) then
    Buffer.AddDWord(Ship.Id)
  else
    Buffer.AddDWord(0);
end;

procedure WritePlanetLoot(Buffer: TBufEC; Human: TPlayer; Item: TItem);
begin
  Buffer.AddByte(ckPlanetLoot);
  Buffer.AddDWord(Human.Id);
  if Human.CurrentPlanet <> nil then
    Buffer.AddDWord(Human.CurrentPlanet.Id)
  else
    Buffer.AddDWord(0);
  Buffer.AddDWord(Item.Id);
end;

procedure WriteItemAction(Buffer: TBufEC; Human: TPlayer; Action: Byte; Source: TItem; Good: Byte;
    Count, Held: Integer; Target: TItem; Outcome: Integer);
begin
  Buffer.AddByte(ckItemAction);
  Buffer.AddDWord(Human.Id);
  Buffer.AddByte(Action);
  if Source <> nil then
    Buffer.AddDWord(Source.Id)
  else
    Buffer.AddDWord(Good);
  Buffer.AddInt32(Count);
  Buffer.AddInt32(Held);
  if Target <> nil then
    Buffer.AddDWord(Target.Id)
  else
    Buffer.AddDWord(0);
  Buffer.AddInt32(Outcome);
end;

procedure WriteEquipmentSet(Buffer: TBufEC; Human: TPlayer; Index, Flags: Byte);
begin
  Buffer.AddByte(ckEquipmentSet);
  Buffer.AddDWord(Human.Id);
  Buffer.AddByte(Index);
  Buffer.AddByte(Flags);
end;

function ItemHasActionCode(Item: TItem): Boolean;
begin
  Result := (Item <> nil)
      and ((Item.ScriptItem <> nil)
          or ((Item is TArtefact) and (TArtefact(Item).GetActionCode <> nil))
          or ((Item is TUselessItem) and (TUselessItem(Item).GetActionCode <> nil)));
end;

// The packed tranclucator Ship in Human's storage, nil if there is none.
function PackedTranclucator(Human: TPlayer; Ship: TObject): TItem;
var
  I: Integer;
  Entry: PStorageEntry;
begin
  for I := 0 to Human.StorageEntries.Count - 1 do
  begin
    Entry := Human.StorageEntries[I];
    if (Entry.Item is TArtefactTranclucator) and (TArtefactTranclucator(Entry.Item).Ship = Ship) then
      Exit(Entry.Item);
  end;
  Result := nil;
end;

procedure WriteStoreTranclucator(Buffer: TBufEC; Human: TPlayer; Ship: TShip);
var
  Artefact: TItem;
begin
  Buffer.AddByte(ckStoreTranclucator);
  Buffer.AddDWord(Human.Id);
  Buffer.AddDWord(Ship.Id);
  Artefact := PackedTranclucator(Human, Ship);
  if Artefact <> nil then
    Buffer.AddDWord(Artefact.Id)
  else
    Buffer.AddDWord(0);
end;

{ Item ids made on a client }

// A client makes items of its own between two snapshots (a stack split in the ship screen, a
// packed tranclucator); their ids come from its copy of Galaxy.NextItemId and need not match the
// host's. The host notes which of its items such an id stands for, until that client loads the
// next snapshot.
type
  TItemAlias = record
    HumanId, ClientId, HostId: Cardinal;
  end;

var
  Aliases: array of TItemAlias;

procedure ForgetClientItemIds(Human: TPlayer);
var
  I, Kept: Integer;
begin
  Kept := 0;
  for I := 0 to High(Aliases) do
    if (Human <> nil) and (Aliases[I].HumanId <> Human.Id) then
    begin
      Aliases[Kept] := Aliases[I];
      Inc(Kept);
    end;
  SetLength(Aliases, Kept);
end;

procedure NoteClientItemId(Human: TPlayer; ClientId, HostId: Cardinal);
var
  I: Integer;
begin
  for I := 0 to High(Aliases) do
    if (Aliases[I].HumanId = Human.Id) and (Aliases[I].ClientId = ClientId) then
    begin
      if Aliases[I].HostId <> HostId then
        LogGameMessage(gllInfo, 'net', WideFormat('Item %d of %s''s client is now the host''s item %d', [ClientId, UnicodeString(Human.Name), HostId]));
      Aliases[I].HostId := HostId;
      Exit;
    end;
  LogGameMessage(gllInfo, 'net', WideFormat('Item %d of %s''s client is the host''s item %d', [ClientId, UnicodeString(Human.Name), HostId]));
  SetLength(Aliases, Length(Aliases) + 1);
  Aliases[High(Aliases)].HumanId := Human.Id;
  Aliases[High(Aliases)].ClientId := ClientId;
  Aliases[High(Aliases)].HostId := HostId;
end;

function HostItemId(Human: TPlayer; Id: Cardinal): Cardinal;
var
  I: Integer;
begin
  for I := 0 to High(Aliases) do
    if (Aliases[I].HumanId = Human.Id) and (Aliases[I].ClientId = Id) then
      Exit(Aliases[I].HostId);
  Result := Id;
end;

{ The ship's layout: writing }

const
  pkPlain = 0;
  pkCountable = 1;
  pkFuel = 2;
  pkGoods = 3;
  pkSatellite = 4;

  lpInventory = 0;
  lpArtefacts = 1;
  lpStorage = 2;
  lpSatellites = 3;       // out of the hold, at a planet (TPlayer.Satellites)
  lpOtherInventory = 4;   // the tranclucator's equipment and hold
  lpOtherArtefacts = 5;

  OwnerPlanet = 1;
  OwnerDockedShip = 2;

// Where Human's storage is open: the planet it is landed on or the ship it is docked to
// (TfShip2.GetLocalStorageOwner).
function StorageOwner(Human: TPlayer): TObject;
begin
  if Human.IsOnPlanet then
    Result := Human.CurrentPlanet
  else if Human.IsDockedToShip then
    Result := Human.DockedTo
  else
    Result := nil;
end;

function IsHumanTranclucatorHere(Human: TPlayer; Ship: TObject): Boolean;
begin
  Result := (Ship is TTranclucator) and (TTranclucator(Ship).OwnerShip = Human) and (StorageOwner(Human) <> nil)
      and (TTranclucator(Ship).CurrentStar = Human.CurrentStar)
      and ((Human.IsOnPlanet and TTranclucator(Ship).IsOnPlanet and (TTranclucator(Ship).CurrentPlanet = Human.CurrentPlanet))
          or (Human.IsDockedToShip and TTranclucator(Ship).IsDockedToShip and (TTranclucator(Ship).DockedTo = Human.DockedTo)));
end;

function PossessionKind(Item: TItem): Byte;
begin
  if Item is TGoods then
    Result := pkGoods
  else if Item is TCountableItem then
    Result := pkCountable
  else if (Item is TFuelTanks) or (Item is TCistern) then
    Result := pkFuel
  else if Item is TSatellite then
    Result := pkSatellite
  else
    Result := pkPlain;
end;

function SatelliteTargetId(Item: TItem): Cardinal;
begin
  if (Item is TSatellite) and (TSatellite(Item).TargetPlanet is TPlanet) then
    Result := TPlanet(TSatellite(Item).TargetPlanet).Id
  else
    Result := 0;
end;

function ItemFuel(Item: TItem): Integer;
begin
  if Item is TFuelTanks then
    Result := TFuelTanks(Item).Fuel
  else if Item is TCistern then
    Result := TCistern(Item).Fuel
  else
    Result := 0;
end;

procedure WritePossession(Buffer: TBufEC; Item: TItem);
var
  Kind: Byte;
begin
  Kind := PossessionKind(Item);
  Buffer.AddByte(Kind);
  if Kind = pkGoods then
  begin
    Buffer.AddByte(Byte(Item.ItemType));
    Buffer.AddInt32(TGoods(Item).Quantity);
    Buffer.AddInt32(Item.Cost);
    Exit;
  end;
  Buffer.AddDWord(Item.Id);
  if Item is TEquipment then
  begin
    Buffer.AddByte(TEquipment(Item).EquippedFlag);
    Buffer.AddDWord(TEquipment(Item).AssignedSlotData);
  end
  else
  begin
    Buffer.AddByte(0);
    Buffer.AddDWord(0);
  end;
  case Kind of
    pkCountable:
      begin
        Buffer.AddByte(Byte(Item.ItemType));
        Buffer.AddWideStringZ(TCountableItem(Item).ConfigBlockName);
        Buffer.AddInt32(Ord(TCountableItem(Item).DominatorSeries));
        Buffer.AddInt32(TCountableItem(Item).StackCount);
      end;
    pkFuel:
      Buffer.AddInt32(ItemFuel(Item));
    pkSatellite:
      begin
        Buffer.AddDWord(SatelliteTargetId(Item));
        Buffer.AddInt32(TSatellite(Item).TrajectoryIndex);
      end;
  end;
end;

procedure WriteItemList(Buffer: TBufEC; List: TObjectList);
var
  I: Integer;
begin
  Buffer.AddWord(List.Count);
  for I := 0 to List.Count - 1 do
    WritePossession(Buffer, List[I]);
end;

procedure WriteShipItems(Buffer: TBufEC; Ship: TShip);
var
  Good: TGoodsIndex;
begin
  WriteItemList(Buffer, Ship.Inventory);
  WriteItemList(Buffer, Ship.Artefacts);
  for Good := Low(TGoodsIndex) to High(TGoodsIndex) do
  begin
    Buffer.AddInt32(Ship.CargoGoods[Good].Count);
    Buffer.AddInt32(Ship.CargoGoods[Good].TotalCost);
  end;
end;

procedure WriteShipLayout(Buffer: TBufEC; Human: TPlayer; Other: TShip);
var
  Owner: TObject;
  Entry: PStorageEntry;
  I, Count: Integer;
begin
  Buffer.AddByte(ckShipLayout);
  Buffer.AddDWord(Human.Id);
  WriteShipItems(Buffer, Human);
  Owner := StorageOwner(Human);
  if Owner is TPlanet then
  begin
    Buffer.AddByte(OwnerPlanet);
    Buffer.AddDWord(TPlanet(Owner).Id);
  end
  else if Owner is TShip then
  begin
    Buffer.AddByte(OwnerDockedShip);
    Buffer.AddDWord(TShip(Owner).Id);
  end
  else
  begin
    Buffer.AddByte(0);
    Buffer.AddDWord(0);
  end;
  Count := 0;
  if Owner <> nil then
    for I := 0 to Human.StorageEntries.Count - 1 do
      if PStorageEntry(Human.StorageEntries[I]).LocationOwner = Owner then
        Inc(Count);
  Buffer.AddWord(Count);
  if Owner <> nil then
    for I := 0 to Human.StorageEntries.Count - 1 do
    begin
      Entry := Human.StorageEntries[I];
      if Entry.LocationOwner = Owner then
      begin
        Buffer.AddInt32(Entry.SlotIndex);
        WritePossession(Buffer, Entry.Item);
      end;
    end;
  WriteItemList(Buffer, Human.Satellites);
  if (Other <> nil) and (Other <> Human) then
  begin
    Buffer.AddDWord(Other.Id);
    WriteShipItems(Buffer, Other);
  end
  else
    Buffer.AddDWord(0);
end;

procedure WriteHumanLocation(Buffer: TBufEC; Human: TPlayer);
begin
  WriteLocation(Buffer, Human);
end;

function LocationName(Human: TPlayer): UnicodeString;
begin
  if Human.IsOnPlanet then
    Result := Human.CurrentPlanet.Name
  else if Human.DockedTo <> nil then
    Result := Human.DockedTo.Name
  else
    Result := 'space';
end;

function ItemName(Item: TItem): UnicodeString;
begin
  Result := UnicodeString(Item.GetDisplayName);
end;

// The price the client saw stands. Some follow the galaxy (the rangers' average capital, the technology)
// and drift from day to day: for a command made on a copy of an older day (p10-screens) a small
// difference is let through, and the next snapshot shows what the host took or paid.
function QuoteHolds(Host, Client: Integer): Boolean;
begin
  Result := (Host = Client)
      or (CoopFromOlderDay and (Client > 0) and (Host > 0) and (Abs(Int64(Host) - Client) <= Max(2, Client div 10)));
end;

// Checks a trade against the host's galaxy; '' when it can be made.
function CheckGoodsTrade(Human: TPlayer; Buy: Boolean; Good: Byte; Count, UnitPrice: Integer): UnicodeString;
var
  Price: Integer;
begin
  Result := '';
  if Good > High(TGoodsIndex) then
    Exit(WideFormat('unknown good %d', [Good]));
  if Count <= 0 then
    Exit(WideFormat('count %d', [Count]));
  if Buy then
  begin
    Price := Human.ShopGoodsPurchasePrice(Good, nil);
    if not QuoteHolds(Price, UnitPrice) then
      Exit(WideFormat('the price is %d, the client saw %d', [Price, UnitPrice]));
    if Human.GetLocationGoodsEntry(Good).Count < Count then
      Exit(WideFormat('the market has %d', [Human.GetLocationGoodsEntry(Good).Count]));
    if Int64(Price) * Count > Human.Money then
      Exit(WideFormat('%d units cost %d, the ranger has %d', [Count, Int64(Price) * Count, Human.Money]));
    if Human.GetCargoFreeSpace < Count then
      Exit(WideFormat('the hold has %d free', [Human.GetCargoFreeSpace]));
  end
  else
  begin
    Price := Human.ShopGoodsSellPrice(Good, nil);
    if not QuoteHolds(Price, UnitPrice) then
      Exit(WideFormat('the price is %d, the client saw %d', [Price, UnitPrice]));
    if Human.CargoGoods[Good].Count < Count then
      Exit(WideFormat('the hold has %d', [Human.CargoGoods[Good].Count]));
  end;
end;

// A trade in space is with the ship of a client's talk that the host is repeating (its steps
// carry the trade, CoopDialogs): the shop's rows are made of that ship's hold, as the client's
// were; the partner's room and money limit what the ranger sells.
function CheckShipTrade(Human: TPlayer; Buy: Boolean; Good: Byte; Count: Integer): UnicodeString;
begin
  Result := '';
  if not ScriptReplayActive or (TalkShip = nil) then
    Exit('a trade in space outside a talk');
  if Good > High(TGoodsIndex) then
    Exit(WideFormat('unknown good %d', [Good]));
  FillShipTradeRows;
  if not Buy then
  begin
    if Count > GoodsShopScreen.PartnerCargoLimit then
      Exit(WideFormat('the partner has room for %d', [GoodsShopScreen.PartnerCargoLimit]));
    if Int64(Count) * TalkShip.ShopGoodsSellPrice(Good, nil) > GoodsShopScreen.PartnerMoneyLimit then
      Exit(WideFormat('the partner has %d money', [GoodsShopScreen.PartnerMoneyLimit]));
  end;
end;

{ The equipment shop of a location }

// The host's own screens keep the equipment shop of the place where the host's ranger is in a
// grid (TemporaryShopSlots, fEquipmentShop) while it is there; the location's list is empty
// meanwhile. TakeShopGrid puts the items back into the list when the grid is Location's, and
// ReturnShopGrid builds the grid again (and the shop screen, if it is open), with the host's
// ranger as the active player.
function GridHolds(Location: TObject): Boolean;
begin
  Result := (TemporaryShopSlots <> nil) and (Location <> nil)
      and ((Pointer(TemporaryShopPlanet) = Pointer(Location)) or (Pointer(TemporaryShopStation) = Pointer(Location)));
end;

// Before anything is changed: a command that will take the grid apart waits while it is busy.
procedure CheckShopGrid(Location: TObject);
begin
  if ShopGridBusy and GridHolds(Location) then
    raise ECommandLater.Create('a dialog is open over the host''s screen at that shop');
end;

function TakeShopGrid(Location: TObject): Boolean;
begin
  Result := GridHolds(Location);
  if not Result then
    Exit;
  LogGameMessage(gllInfo, 'net', 'The shop the host''s ranger is at is changed: its grid is built again');
  if CurrentScreenId = screenEquipmentShop then
  begin
    EquipmentShopScreen.RefreshItemInfo(nil);
    EquipmentShopScreen.ClearGoodsControls;
    EquipmentShopScreen.PreviewSlot := nil;
  end;
  RestoreTemporaryShopStock;
end;

procedure ReturnShopGrid(Taken: Boolean);
var
  Active: TPlayer;
begin
  if not Taken then
    Exit;
  Active := GetPlayer;
  SetActivePlayer(HostPlayer);
  try
    BuildTemporaryShopSlotGrid;
    if CurrentScreenId = screenEquipmentShop then
    begin
      EquipmentShopScreen.BuildGoodsControls;
      EquipmentShopScreen.UpdateScrollButtons;
    end;
  finally
    SetActivePlayer(Active);
  end;
end;

function ShopItems(Location: TObject): TList;
begin
  if Location is TPlanet then
    Result := TPlanet(Location).EquipmentShop
  else if Location is TRuins then
    Result := TRuins(Location).EquipmentShop
  else
    Result := nil;
end;

function FindListItem(List: TList; Id: Cardinal): Integer;
begin
  if List <> nil then
    for Result := 0 to List.Count - 1 do
      if TItem(List[Result]).Id = Id then
        Exit;
  Result := -1;
end;

// The purchase of the shop screen (TfEquipmentShop.ItemMouseUp) for Human, the active player.
function BuyEquipment(Human: TPlayer; ItemId: Cardinal; Price: Integer; out Text: UnicodeString): Boolean;
var
  Location: TObject;
  List: TList;
  Index, Cost: Integer;
  Item: TItem;
  Taken: Boolean;
begin
  Result := False;
  Location := HumanLocation(Human);
  CheckShopGrid(Location);
  Taken := TakeShopGrid(Location);
  try
    List := ShopItems(Location);
    Index := FindListItem(List, ItemId);
    if Index < 0 then
    begin
      Text := WideFormat('item %d is not in the shop', [ItemId]);
      Exit;
    end;
    Item := List[Index];
    Cost := ShopItemPurchasePrice(Item);
    Human.GetCargoFreeSpace;
    if not QuoteHolds(Cost, Price) then
      Text := WideFormat('%s costs %d, the client paid %d', [ItemName(Item), Cost, Price])
    else if Human.Money < Cost then
      Text := WideFormat('%s costs %d, the ranger has %d', [ItemName(Item), Cost, Human.Money])
    else if not (Item is THull) and (Human.CargoFreeSpace < Item.Weight) then
      Text := WideFormat('%s weighs %d, the hold has %d free', [ItemName(Item), Item.Weight, Human.CargoFreeSpace])
    else
    begin
      List.Delete(Index);
      Text := WideFormat('bought %s at %s for %d', [ItemName(Item), LocationName(Human), Cost]);
      BuyShopItem(Item, nil);
      Result := True;
    end;
  finally
    ReturnShopGrid(Taken);
  end;
end;

{ Selling an item }

type
  TItemPlace = (ipNone, ipInventory, ipArtefacts, ipStorage);

// Human's tranclucators where it is (IsHumanTranclucatorHere).
function TranclucatorsHere(Human: TPlayer): TList;
var
  I: Integer;
begin
  Result := TList.Create;
  if Human.CurrentStar <> nil then
    for I := 0 to Human.CurrentStar.Ships.Count - 1 do
      if IsHumanTranclucatorHere(Human, Human.CurrentStar.Ships[I]) then
        Result.Add(Human.CurrentStar.Ships[I]);
end;

// Where Human keeps the item with Id: on Ship (Human or its tranclucator here) among the hull
// and equipment or the artefacts, or in its storage at Location (Ship Human).
function FindHumanItem(Human: TPlayer; Location: TObject; Id: Cardinal; out Ship: TShip; out Place: TItemPlace;
    out Index: Integer): TItem;
var
  I: Integer;
  Entry: PStorageEntry;
  Ships: TList;
begin
  Result := nil;
  Place := ipNone;
  Ship := Human;
  Id := HostItemId(Human, Id);
  Ships := TranclucatorsHere(Human);
  try
    Ships.Insert(0, Human);
    for I := 0 to Ships.Count - 1 do
    begin
      Ship := TShip(Ships[I]);
      Index := FindListItem(Ship.Inventory, Id);
      if Index >= 0 then
      begin
        Place := ipInventory;
        Exit(Ship.Inventory[Index]);
      end;
      Index := FindListItem(Ship.Artefacts, Id);
      if Index >= 0 then
      begin
        Place := ipArtefacts;
        Exit(Ship.Artefacts[Index]);
      end;
    end;
  finally
    Ships.Free;
  end;
  Ship := Human;
  for I := 0 to Human.StorageEntries.Count - 1 do
  begin
    Entry := Human.StorageEntries[I];
    if (Entry.Item <> nil) and (Entry.Item.Id = Id) and (Entry.LocationOwner = Location) then
    begin
      Place := ipStorage;
      Index := I;
      Exit(Entry.Item);
    end;
  end;
  Index := -1;
end;

// The item leaves the place where the host keeps it, as the ship screen's pick-up does: Ship's
// lists, or Human's storage.
procedure TakeOutItem(Human: TPlayer; Ship: TShip; Item: TItem; Place: TItemPlace; Index: Integer);
var
  Entry: PStorageEntry;
begin
  case Place of
    ipInventory:
      begin
        if TEquipment(Item).EquippedFlag <> 0 then
          Ship.UnequipItem(TEquipment(Item));
        Ship.Inventory.Delete(Index);
        Ship.RebuildEquipmentCache;
        Ship.RefreshDerivedStats(True);
      end;
    ipArtefacts:
      begin
        if TEquipment(Item).EquippedFlag <> 0 then
          TEquipment(Item).Unequip;
        Ship.Artefacts.Delete(Index);
        Ship.RefreshDerivedStats(True);
      end;
    ipStorage:
      begin
        Entry := Human.StorageEntries[Index];
        Human.StorageEntries.Delete(Index);
        Entry.LocationOwner := nil;
        Entry.Item := nil;
        Dispose(Entry);
      end;
  end;
end;

// The sale of the ship screen's sale slot (TfShip2.SpecialSlot2Clicked) or its "sell all"
// (TfShip2.SellAllItems, Flags sfSellAll) for Human, the active player.
function SellItem(Human: TPlayer; ItemId: Cardinal; Count, Price: Integer; Flags: Byte; out Text: UnicodeString): Boolean;
var
  Location: TObject;
  Item: TItem;
  Part: TCountableItem;
  Ship: TShip;
  Place: TItemPlace;
  Index, Got: Integer;
  Event: TGalaxyEvent;
  Taken, Whole: Boolean;
begin
  Result := False;
  Location := HumanLocation(Human);
  CheckShopGrid(Location);
  if Human.IsOnPlanet and (Human.CurrentPlanet.GetRelationLevelToShip(Human) <= rlBad)
      and not Human.CurrentPlanet.IsMainPiratePlanet then
  begin
    Text := 'the planet does not trade with the ranger';
    Exit;
  end;
  Item := FindHumanItem(Human, Location, ItemId, Ship, Place, Index);
  if Item = nil then
  begin
    Text := WideFormat('the ranger has no item %d here', [ItemId]);
    Exit;
  end;
  if (Place = ipInventory) and (Index = 0) then
  begin
    Text := 'the ranger cannot sell the hull it flies';
    Exit;
  end;
  // A tranclucator keeps its only engine and tanks (TfShip2.SpecialSlot2Clicked).
  if (Flags and sfSellAll = 0) and (Ship is TTranclucator) and (Item.ItemType in [t_FuelTanks, t_Engine])
      and (Ship.CountCarriedEquipmentByType(Item.ItemType) <= 1) then
  begin
    Text := WideFormat('%s cannot do without %s', [UnicodeString(Ship.GetName), ItemName(Item)]);
    Exit;
  end;
  if Item.NoDropFlag > 0 then
  begin
    Text := WideFormat('%s cannot be dropped', [ItemName(Item)]);
    Exit;
  end;
  if (Flags and sfSellAll <> 0) and (Item.ScriptItem <> nil) and not TScriptItem(Item.ScriptItem).CanSell then
  begin
    Text := WideFormat('%s cannot be sold', [ItemName(Item)]);
    Exit;
  end;
  Whole := Count = 0;
  if not Whole then
  begin
    if not (Item is TCountableItem) or (Count < 1) or (Count > TCountableItem(Item).StackCount) then
    begin
      Text := WideFormat('%s: cannot sell %d of it', [ItemName(Item), Count]);
      Exit;
    end;
    Part := TCountableItem(Item).Split(Count);
    Got := Part.CalculateResaleValue(Human.GetEffectiveSkillLevel(psTrading));
    if not QuoteHolds(Got, Price) then
    begin
      // Back as it was.
      Inc(TCountableItem(Item).StackCount, Part.StackCount);
      Part.Free;
      Text := WideFormat('%d of %s fetch %d, the client got %d', [Count, ItemName(Item), Got, Price]);
      Exit;
    end;
    Human.SetMoney(Human.Money + Got);
    Part.Free;
    Text := WideFormat('sold %d of %s at %s for %d', [Count, ItemName(Item), LocationName(Human), Got]);
    if TCountableItem(Item).StackCount > 0 then
      Exit(True);
    TakeOutItem(Human, Ship, Item, Place, Index);
    Item.Free;
    Exit(True);
  end;
  Got := Item.CalculateResaleValue(Human.GetEffectiveSkillLevel(psTrading));
  if not QuoteHolds(Got, Price) then
  begin
    Text := WideFormat('%s fetches %d, the client got %d', [ItemName(Item), Got, Price]);
    Exit;
  end;
  TakeOutItem(Human, Ship, Item, Place, Index);
  Human.SetMoney(Human.Money + Got);
  if Item is TCountableItem then
    TCountableItem(Item).StackCount := 0;
  if not (Item is TCountableItem) then
  begin
    Event := AddGalaxyEvent('PlayerSellsEquipment');
    Event.AddData(Ord(Item.ItemType));
    Event.AddData(Item.CalculateResaleValue(Human.GetEffectiveSkillLevel(psTrading)));
    Event.AddData(Item.Weight);
    Event.AddData(Item.Id);
    if Flags and sfSellAll = 0 then
      if Human.CurrentPlanet <> nil then
      begin
        Event.AddData(0);
        Event.AddData(Human.CurrentPlanet.Id);
      end
      else if Human.DockedTo <> nil then
      begin
        Event.AddData(1);
        Event.AddData(Human.DockedTo.Id);
      end
      else
      begin
        Event.AddData(2);
        Event.AddData(0);
      end;
    Event.AddTextData(Item.GetDisplayName);
    Event.AddTextData(Item.GetCategoryConfigName);
  end;
  Text := WideFormat('sold %s at %s for %d', [ItemName(Item), LocationName(Human), Got]);
  if Item is TWeapon then
    TWeapon(Item).Target := nil;
  if (Item.ItemType = t_Hull) and (THull(Item).HullType = htSpecial) then
    Item.Free
  else if (Item.OwnerId in [oiMaloc..oiGaal, oiPirate])
      and ((Flags and sfSellAll <> 0) or not (Item is TArtefact))
      and (Item.ItemType in [t_Hull..t_CustomWeapon])
      and (not (Item is TWeapon) or (TWeapon(Item).GetWeaponInfo.Availability <> waNotSoldAndNodeRepair)) then
  begin
    Taken := TakeShopGrid(Location);
    try
      ShopItems(Location).Add(Item);
    finally
      ReturnShopGrid(Taken);
    end;
  end
  else
    Item.Free;
  Result := True;
end;

{ The hangar }

function HangarService(Human: TPlayer; Repair: Boolean; Price: Integer; out Text: UnicodeString): Boolean;
var
  Cost: Integer;
begin
  Result := False;
  if Repair then
  begin
    if Human.Money <= 0 then
      Exit(False);
    Cost := Human.GetHull.CalculateRepairCost;
    if Cost > Human.Money then
      Cost := Human.Money;
  end
  else
  begin
    Cost := Human.GetFullRefuelCost;
    if Cost > Human.Money then
    begin
      Text := WideFormat('refuelling costs %d, the ranger has %d', [Cost, Human.Money]);
      Exit;
    end;
  end;
  if not QuoteHolds(Cost, Price) then
  begin
    Text := WideFormat('the service costs %d, the client paid %d', [Cost, Price]);
    Exit;
  end;
  if Repair then
  begin
    RepairHull;
    Text := WideFormat('hull repaired at %s for %d', [LocationName(Human), Cost]);
  end
  else
  begin
    RefuelTanks;
    Text := WideFormat('refuelled at %s for %d', [LocationName(Human), Cost]);
  end;
  Result := True;
end;

function StoreTranclucator(Human: TPlayer; ShipId, ClientArtefactId: Cardinal; out Text: UnicodeString): Boolean;
var
  Ship: TObject;
  Artefact: TItem;
begin
  Result := False;
  Ship := TObject(Galaxy.IdToShip(ShipId, False));
  if not (Ship is TTranclucator) or (TTranclucator(Ship).OwnerShip <> Human) then
    Text := WideFormat('ship %d is not the ranger''s tranclucator', [ShipId])
  else if (HumanLocation(Human) = nil)
      or ((TTranclucator(Ship).CurrentPlanet <> Human.CurrentPlanet) or (TTranclucator(Ship).DockedTo <> Human.DockedTo)) then
    Text := WideFormat('%s is not where the ranger is', [UnicodeString(TTranclucator(Ship).Name)])
  else if not TTranclucator(Ship).ConvertToStoredArtefact then
    Text := WideFormat('%s cannot be packed here', [UnicodeString(TTranclucator(Ship).Name)])
  else
  begin
    Text := WideFormat('tranclucator %d packed at %s', [ShipId, LocationName(Human)]);
    Artefact := PackedTranclucator(Human, Ship);
    if (Artefact <> nil) and (ClientArtefactId <> 0) then
      NoteClientItemId(Human, ClientArtefactId, Artefact.Id);
    Result := True;
  end;
end;

{ The ship screen's services }

// A planet that dislikes the ranger serves it not (TfShip2.SpecialSlot1Clicked and the others).
function PlanetRefuses(Human: TPlayer): Boolean;
begin
  Result := Human.IsOnPlanet and (Human.CurrentPlanet.GetRelationLevelToShip(Human) <= rlBad)
      and not Human.CurrentPlanet.IsMainPiratePlanet;
end;

function IsNodeWeapon(Item: TItem): Boolean;
begin
  Result := (Item is TWeapon) and (TWeapon(Item).GetWeaponInfo.Availability = waNotSoldAndNodeRepair);
end;

// Special slot 1 (one item, taken up) and "repair all" (TfShip2.RepairAllClicked): a node
// weapon needs a place that repairs artefacts and protoplasm, a quarter of a percent of its cost.
function RepairItems(Human: TPlayer; Buffer: TBufEC; out Text: UnicodeString): Boolean;
var
  Location: TObject;
  Price, Nodes, Count, I, Index, Cost, NodeCost, Expected: Integer;
  Items: array of TEquipment;
  Item: TItem;
  Ship, Hold: TShip;
  Place: TItemPlace;
begin
  Result := False;
  Text := ReadLocation(Buffer, Human);
  Price := Buffer.GetInt32;
  Nodes := Buffer.GetInt32;
  Count := Buffer.GetWord;
  SetLength(Items, Count);
  Location := HumanLocation(Human);
  // The ship screen mends the items of the ship it shows; its protoplasm pays for node weapons.
  Hold := nil;
  for I := 0 to Count - 1 do
  begin
    Item := FindHumanItem(Human, Location, Buffer.GetUInt32, Ship, Place, Index);
    if (Text = '') and not (Item is TEquipment) then
      Text := 'the ranger has no such item here';
    if (Item <> nil) and (Place <> ipStorage) then
      if Hold = nil then
        Hold := Ship
      else if (Hold <> Ship) and (Text = '') then
        Text := 'the items are on two ships';
    Items[I] := TEquipment(Item);
  end;
  if Hold = nil then
    Hold := Human;
  if Text <> '' then
    Exit;
  if PlanetRefuses(Human) then
  begin
    Text := 'the planet does not trade with the ranger';
    Exit;
  end;
  Cost := 0;
  NodeCost := 0;
  for I := 0 to Count - 1 do
  begin
    if not Items[I].NeedsRepair then
      Text := WideFormat('%s needs no repair', [ItemName(Items[I])])
    else if not Human.CanRepairEquipmentTech(Items[I]) then
      Text := WideFormat('%s is too advanced to repair', [ItemName(Items[I])])
    else if ((Items[I] is TArtefact) or IsNodeWeapon(Items[I])) and not Human.CanRepairArtefactsAtLocation then
      Text := WideFormat('%s cannot be repaired here', [ItemName(Items[I])]);
    if Text <> '' then
      Exit;
    if IsNodeWeapon(Items[I]) then
      Inc(NodeCost, Items[I].CalculateRepairCost)
    else
      Inc(Cost, Items[I].CalculateRepairCost);
  end;
  Expected := 0;
  if NodeCost > 0 then
    Expected := Max(1, Round(NodeCost * 0.0025));
  if not QuoteHolds(Cost + NodeCost, Price) then
    Text := WideFormat('the repair costs %d, the client paid %d', [Cost + NodeCost, Price])
  else if not QuoteHolds(Expected, Nodes) then
    Text := WideFormat('the repair needs %d nodes, the client used %d', [Expected, Nodes])
  else if Human.Money < Price then
    Text := WideFormat('the repair costs %d, the ranger has %d', [Price, Human.Money])
  else if Human.GetAvailableNodeCount(Hold) < Nodes then
    Text := WideFormat('the repair needs %d nodes, the ranger has %d', [Nodes, Human.GetAvailableNodeCount(Hold)]);
  if Text <> '' then
    Exit;
  Human.ConsumeAvailableNodes(Nodes, Hold);
  Human.SetMoney(Human.Money - Price);
  for I := 0 to Count - 1 do
    Items[I].Repair;
  Hold.RefreshDerivedStats(True);
  if Hold <> Human then
    Human.RefreshDerivedStats(True);
  Text := WideFormat('%d items repaired at %s for %d and %d nodes', [Count, LocationName(Human), Price, Nodes]);
  Result := True;
end;

// Special slot 3: fuel into tanks or a cistern taken up, missiles for a weapon taken up.
function BuyFuelOrMissiles(Human: TPlayer; Missiles: Boolean; Buffer: TBufEC; out Text: UnicodeString): Boolean;
var
  Item: TItem;
  Ship: TShip;
  Place: TItemPlace;
  Index, Units, Price, Cost, Room: Integer;
  UnitPrice: Single;
  Owner: TOwnerId;
begin
  Result := False;
  Text := ReadLocation(Buffer, Human);
  Item := FindHumanItem(Human, HumanLocation(Human), Buffer.GetUInt32, Ship, Place, Index);
  Units := Buffer.GetInt32;
  Price := Buffer.GetInt32;
  if Text <> '' then
    Exit;
  if Item = nil then
  begin
    Text := 'the ranger has no such item here';
    Exit;
  end;
  if Missiles then
  begin
    if not (Item is TWeapon) or not (TWeapon(Item).GetWeaponInfo.ShotType in [wstTorpedo..wstRocket]) then
    begin
      Text := WideFormat('%s fires no missiles', [ItemName(Item)]);
      Exit;
    end;
    if PlanetRefuses(Human) then
    begin
      Text := 'the planet does not trade with the ranger';
      Exit;
    end;
    Room := TWeapon(Item).AmmoCapacity - TWeapon(Item).Ammo;
    UnitPrice := Galaxy.ScaleIntByTechLevel(10, 100);
    Cost := Round(Units * UnitPrice);
  end
  else
  begin
    if Item is TFuelTanks then
      Room := TFuelTanks(Item).Capacity - TFuelTanks(Item).Fuel
    else if Item is TCistern then
      Room := TCistern(Item).Capacity - TCistern(Item).Fuel
    else
    begin
      Text := WideFormat('%s holds no fuel', [ItemName(Item)]);
      Exit;
    end;
    if Human.IsOnPlanet then
      Owner := Human.CurrentPlanet.OwnerId
    else
      Owner := oiUninhabited;
    Cost := CalculateRoundedFuelCost(Units, Owner);
  end;
  if (Units < 1) or (Units > Room) then
    Text := WideFormat('%s has room for %d, the client bought %d', [ItemName(Item), Room, Units])
  else if not QuoteHolds(Cost, Price) then
    Text := WideFormat('%d cost %d, the client paid %d', [Units, Cost, Price])
  else if Human.Money < Cost then
    Text := WideFormat('%d cost %d, the ranger has %d', [Units, Cost, Human.Money]);
  if Text <> '' then
    Exit;
  Human.SetMoney(Human.Money - Cost);
  if Missiles then
    Inc(TWeapon(Item).Ammo, Units)
  else if Item is TFuelTanks then
    Inc(TFuelTanks(Item).Fuel, Units)
  else
    Inc(TCistern(Item).Fuel, Units);
  Ship.RefreshDerivedStats(True);
  if Missiles then
    Text := 'missiles'
  else
    Text := 'fuel';
  Text := WideFormat('%d %s for %s at %s for %d', [Units, Text, ItemName(Item), LocationName(Human), Cost]);
  Result := True;
end;

// Ship is Human or its tranclucator here; the ship screen trains a tranclucator with its owner's
// free experience (TfShip2.CanUsePlayerExperience).
function TrainSkill(Human: TPlayer; ShipId: Cardinal; Skill: Byte; out Text: UnicodeString): Boolean;
var
  Ship: TShip;
  Saved: Integer;
  Trained: Boolean;
begin
  Result := False;
  Ship := Human;
  if ShipId <> 0 then
  begin
    Ship := TShip(Galaxy.IdToShip(ShipId, False));
    if not IsHumanTranclucatorHere(Human, Ship) then
    begin
      Text := WideFormat('ship %d is not the ranger''s tranclucator here', [ShipId]);
      Exit;
    end;
  end;
  if Skill > Ord(High(TPilotSkill)) then
  begin
    Text := WideFormat('unknown skill %d', [Skill]);
    Exit;
  end;
  Saved := Ship.FreeExperience;
  Ship.FreeExperience := Human.FreeExperience;
  Trained := Ship.TrainSkill(TPilotSkill(Skill));
  Human.FreeExperience := Ship.FreeExperience;
  if Ship <> Human then
    Ship.FreeExperience := Saved;
  if not Trained then
    Text := WideFormat('skill %d of %s: level %d, free experience %d',
        [Skill, UnicodeString(Ship.GetName), Ship.BaseSkills[TPilotSkill(Skill)], Human.FreeExperience])
  else
  begin
    Ship.ScriptItemsAct(satOnPlayerSkillIncrease, nil, nil, 0);
    Ship.RefreshDerivedStats(True);
    Text := WideFormat('skill %d of %s trained to %d, free experience %d',
        [Skill, UnicodeString(Ship.GetName), Ship.BaseSkills[TPilotSkill(Skill)], Human.FreeExperience]);
    Result := True;
  end;
end;

{ Items used in the ship screen }

// The item goes back where TakeOutItem took it from, unequipped: the client still holds it, and
// its next layout says where it goes.
procedure PutBackItem(Human: TPlayer; Ship: TShip; Item: TItem; Place: TItemPlace; Index: Integer; Owner: TObject;
    Slot: Integer);
var
  Entry: PStorageEntry;
begin
  case Place of
    ipInventory:
      begin
        Ship.Inventory.Insert(Min(Index, Ship.Inventory.Count), Item);
        Ship.RebuildEquipmentCache;
        Ship.RefreshDerivedStats(True);
      end;
    ipArtefacts:
      begin
        Ship.Artefacts.Insert(Min(Index, Ship.Artefacts.Count), Item);
        Ship.RefreshDerivedStats(True);
      end;
    ipStorage:
      begin
        New(Entry);
        Entry.LocationOwner := Owner;
        Entry.SlotIndex := Slot;
        Entry.Item := Item;
        Human.StorageEntries.Insert(Min(Index, Human.StorageEntries.Count), Entry);
      end;
  end;
end;

// The scripts of TfShip2's item-on-item clicks (hull, equipment slot, artefact slot, hold): the
// used item's, then the target's. An action code runs only for artefacts and useless items, so
// the screen's variants come to the same calls. Ship is the ship the screen shows.
function RunItemOnItem(Ship: TShip; Source, Target: TItem): Integer;
begin
  Result := 0;
  if Source.ScriptItem <> nil then
    Result := TScriptItem(Source.ScriptItem).RunActionCode(satOnAnotherItem, Ship, Target, nil, Result);
  Result := RunItemConfigActionCode(Source, satOnAnotherItem, Ship, Target, nil, Result);
  if Target.ScriptItem <> nil then
    Result := TScriptItem(Target.ScriptItem).RunActionCode(satOnAnotherItem2, Ship, Source, nil, Result);
  Result := RunItemConfigActionCode(Target, satOnAnotherItem2, Ship, Source, nil, Result);
end;

// Goods used on Target (TfShip2: the hull, a slot, a hold item): how many the target took.
function RunGoodsOnItem(Ship: TShip; Good: Byte; Count: Integer; Target: TItem): Integer;
begin
  if Target.ScriptItem <> nil then
    Result := TScriptItem(Target.ScriptItem).RunActionCode(satOnAnotherGoods, Ship, TObject(PtrInt(Good)), TObject(PtrInt(Count)), 0)
  else
    Result := RunItemConfigActionCode(Target, satOnAnotherGoods, Ship, TObject(PtrInt(Good)), TObject(PtrInt(Count)), 0);
end;

// A hull from the storage here becomes the ship's hull, the old one goes into that storage
// (TfShip2.HullMouseDown).
function ChangeHull(Human: TPlayer; Hull: THull; Place: TItemPlace; Index: Integer; out Text: UnicodeString): Boolean;
var
  Owner: TObject;
  OldHull: THull;
begin
  Result := False;
  Owner := StorageOwner(Human);
  if Place <> ipStorage then
    Text := WideFormat('%s is not in the storage here', [ItemName(Hull)])
  else if (Human.GetHull <> nil) and (Human.GetHull.NoDropFlag > 0) then
    Text := WideFormat('%s cannot be taken off', [ItemName(Human.GetHull)])
  else
  begin
    TakeOutItem(Human, Human, Hull, Place, Index);
    Human.ScriptItemsAct(satOnPlayerChangeHull, Hull, Human.GetHull, 0);
    OldHull := Human.GetHull;
    Human.Inventory.Insert(0, Hull);
    Human.Hull := Hull;
    Hull.OwnerShip := Human;
    Hull.AssignedSlotData := 0;
    Hull.EquippedFlag := 1;
    if OldHull <> nil then
    begin
      OldHull.OwnerShip := nil;
      Human.Inventory.Delete(Human.Inventory.IndexOf(OldHull));
      Human.AddItemToPlayerStorage(OldHull, Owner, -1);
    end;
    if Hull.ScriptItem <> nil then
      TScriptItem(Hull.ScriptItem).RunActionCode(satOnPlayerChangeHull, Human, Hull, OldHull, 0);
    Human.RefreshAssignedItemSlots;
    Human.RebuildEquipmentCache;
    Human.RefreshDerivedStats(True);
    if not Human.ScriptChameleon then
    begin
      ReleaseSpaceObject(Human.Graphic);
      Human.RefreshGraphic;
    end;
    Text := WideFormat('hull %s taken from the storage at %s', [ItemName(Hull), LocationName(Human)]);
    Result := True;
  end;
end;

{ Items thrown out and equipment configurations }

// TfShip2.DropSelectedOutside: on a planet or at a ship (not the ruins' own dock) the item is
// gone; in space it floats 100 away from the ship, or burns up within the star's damage radius.
function DropsIntoSpace(Human: TPlayer): Boolean;
begin
  Result := (not Human.IsOnPlanet and not Human.IsDockedToShip)
      or ((Human.RuinsMode > 0) and (Human.RuinsSavedDockedTo = nil) and (Human.RuinsSavedPlanet = nil));
end;

// Item's place 100 away from Human, by the screen's seed.
procedure PlaceNear(Human: TPlayer; Item: TItem; Seed: Integer);
var
  Angle: Double;
begin
  Angle := SeededRandomIntRange(0, 360, Seed) * Pi / 180;
  Item.Position.X := Sin(Angle) * 100 + Human.Position.X;
  Item.Position.Y := Human.Position.Y - Cos(Angle) * 100;
end;

// Item, placed and in the star's items, floats there; False when it is within the star's damage
// radius: then it is taken out and freed.
function FloatItem(Star: TStar; Item: TItem): Boolean;
begin
  if Star.DamageRadius * Star.DamageRadius > Sqr(Item.Position.X) + Sqr(Item.Position.Y) then
  begin
    Star.Items.Delete(Star.Items.IndexOf(Item));
    Item.Free;
    Exit(False);
  end;
  Item.GetGraphObject.SetPosition(Item.Position);
  Result := True;
end;

function DropItem(Human: TPlayer; ItemId: Cardinal; Count: Integer; out Text: UnicodeString): Boolean;
var
  Owner: TObject;
  Item, Part: TItem;
  Ship: TShip;
  Place: TItemPlace;
  Index, Outcome, Slot: Integer;
  Star: TStar;
  Needed: Boolean;
begin
  Result := False;
  Owner := StorageOwner(Human);
  Item := FindHumanItem(Human, Owner, ItemId, Ship, Place, Index);
  if Item = nil then
  begin
    Text := WideFormat('the ranger has no item %d here', [ItemId]);
    Exit;
  end;
  if ((Place = ipInventory) and (Index = 0)) or (Item.NoDropFlag > 0) then
  begin
    Text := WideFormat('%s cannot be thrown out', [ItemName(Item)]);
    Exit;
  end;
  Star := Human.CurrentStar;
  if Count > 0 then
  begin
    // Part of a stack; what is left stays with the ranger (the client holds it).
    if not (Item is TCountableItem) or (Count > TCountableItem(Item).StackCount) then
    begin
      Text := WideFormat('%s: cannot throw out %d of it', [ItemName(Item), Count]);
      Exit;
    end;
    Part := TCountableItem(Item).Split(Count);
    if TCountableItem(Item).StackCount < 1 then
    begin
      TakeOutItem(Human, Ship, Item, Place, Index);
      Item.Free;
    end;
    Text := WideFormat('%d of %s thrown out', [Count, ItemName(Part)]);
    if DropsIntoSpace(Human) then
    begin
      Star.Items.Add(Part);
      PlaceNear(Human, Part, Star.GenerationSeed * Galaxy.CurrentTurn * Integer(Part.Id));
      if not FloatItem(Star, Part) then
        Text := Text + ', burnt up';
    end
    else
      Part.Free;
    Ship.RefreshDerivedStats(True);
    Exit(True);
  end;
  Slot := -1;
  if Place = ipStorage then
    Slot := PStorageEntry(Human.StorageEntries[Index]).SlotIndex;
  TakeOutItem(Human, Ship, Item, Place, Index);
  if Place = ipStorage then
    Needed := False
  else if Ship is TTranclucator then
    Needed := (Item.ItemType in [t_FuelTanks, t_Engine]) and Ship.NeedsEquipmentType(Item.ItemType)
  else
    Needed := ((Item.ItemType = t_FuelTanks) and (Ship.GetFuelTanks = nil))
        or ((Item.ItemType = t_Engine) and (Ship.GetEngine = nil));
  if Needed then
  begin
    PutBackItem(Human, Ship, Item, Place, Index, Owner, Slot);
    Text := WideFormat('the ship cannot do without %s', [ItemName(Item)]);
    Exit;
  end;
  if Item is TArtefactTranclucator then
    TTranclucator(TArtefactTranclucator(Item).Ship).OwnerShip := nil;
  if Item is TWeapon then
    TWeapon(Item).Target := nil;
  Text := WideFormat('%s thrown out', [ItemName(Item)]);
  if not DropsIntoSpace(Human) then
    Item.Free
  else
  begin
    Star.Items.Add(Item);
    PlaceNear(Human, Item, Star.GenerationSeed * Galaxy.CurrentTurn * Integer(Item.Id));
    Outcome := Human.ScriptItemsAct(satOnDropItemFixed, Item, nil, 0);
    Outcome := RunItemConfigActionCode(Item, satOnDropItemFixed, Human, Item, nil, Outcome);
    if Item.ScriptItem <> nil then
      Outcome := TScriptItem(Item.ScriptItem).RunActionCode(satOnDropItemFixed, Human, Item, nil, Outcome);
    if Outcome = 0 then
    begin
      if not FloatItem(Star, Item) then
        Text := Text + ', burnt up';
    end
    else
    begin
      Star.Items.Delete(Star.Items.IndexOf(Item));
      Text := Text + WideFormat(', its script said %d', [Outcome]);
      if Outcome < 0 then
        Item.Free;
    end;
  end;
  Ship.RefreshDerivedStats(True);
  Result := True;
end;

// Count units of Good thrown out, taken up from Ship's hold or (FromStorage) from the storage here.
function DropGoods(Human: TPlayer; Ship: TShip; Good: Cardinal; Count: Integer; FromStorage: Boolean; out Text: UnicodeString): Boolean;
var
  Goods, Stored: TGoods;
  Entry: PStorageEntry;
  Star: TStar;
  Cost, I, J, Index: Integer;
  Free: Boolean;
  Angle: Double;
begin
  Result := False;
  Stored := nil;
  Index := -1;
  if FromStorage and (Good <= Ord(High(TGoodsIndex))) then
    for I := 0 to Human.StorageEntries.Count - 1 do
    begin
      Entry := Human.StorageEntries[I];
      if (Entry.LocationOwner = StorageOwner(Human)) and (Entry.Item is TGoods) and (Ord(Entry.Item.ItemType) = Integer(Good)) then
      begin
        Stored := TGoods(Entry.Item);
        Index := I;
        Break;
      end;
    end;
  if (Good > Ord(High(TGoodsIndex))) or (Count < 1)
      or (FromStorage and ((Stored = nil) or (Stored.Quantity < Count)))
      or (not FromStorage and (Ship.CargoGoods[Good].Count < Count)) then
  begin
    Text := WideFormat('the ranger has not %d of good %d here', [Count, Good]);
    Exit;
  end;
  if FromStorage then
  begin
    Cost := Round(Count / Stored.Quantity * Stored.Cost);
    if Count = Stored.Quantity then
    begin
      TakeOutItem(Human, Human, Stored, ipStorage, Index);
      Stored.Free;
    end
    else
    begin
      Dec(Stored.Cost, Cost);
      Dec(Stored.Quantity, Count);
      Stored.Weight := Stored.Quantity;
    end;
  end
  else
  begin
    Cost := Round(Count / Ship.CargoGoods[Good].Count * Ship.CargoGoods[Good].TotalCost);
    Dec(Ship.CargoGoods[Good].TotalCost, Cost);
    Dec(Ship.CargoGoods[Good].Count, Count);
    Ship.RefreshDerivedStats(True);
  end;
  Text := WideFormat('%d of good %d thrown out', [Count, Good]);
  if not DropsIntoSpace(Human) then
    Exit(True);
  Star := Human.CurrentStar;
  Goods := TGoods.Create;
  Goods.Init(TItemType(Good), Count);
  Goods.Cost := Cost;
  // The first of 21 places with no item within 10 (TfShip2.DropSelectedOutside).
  for I := 0 to 20 do
  begin
    Angle := SeededRandomIntRange(0, 360, Star.GenerationSeed * Galaxy.CurrentTurn * (Integer(Good) + I)) * Pi / 180;
    Goods.Position.X := Sin(Angle) * 100 + Human.Position.X;
    Goods.Position.Y := Human.Position.Y - Cos(Angle) * 100;
    Free := True;
    for J := 0 to Star.Items.Count - 1 do
      if PointDistanceSquared(TItem(Star.Items[J]).Position, Goods.Position) < 100 then
      begin
        Free := False;
        Break;
      end;
    if Free then
      Break;
  end;
  Star.Items.Add(Goods);
  Goods.GetGraphObject.SetPosition(Goods.Position);
  Result := True;
end;

// TfShip2.SelectEquipmentConfiguration and its Ctrl+digit: Flags ecSaveOnly keeps the ship's
// equipment as configuration Index; else Index becomes the selected one (the old one saved), and
// is put on unless ecNoApply (Ctrl held on the button) or it is empty.
function SetEquipmentConfiguration(Human: TPlayer; Index, Flags: Byte; out Text: UnicodeString): Boolean;
begin
  Result := False;
  if Index > High(Human.EquipmentConfigurations) then
  begin
    Text := WideFormat('no configuration %d', [Index]);
    Exit;
  end;
  if Flags and ecSaveOnly <> 0 then
  begin
    Human.SaveEquipmentConfiguration(Index);
    Text := WideFormat('equipment kept as configuration %d', [Index + 1]);
    Exit(True);
  end;
  if Human.InHyperspace or (Human.SelectedEquipmentConfiguration = Index) then
  begin
    Text := WideFormat('configuration %d cannot be chosen now', [Index + 1]);
    Exit;
  end;
  Human.SaveEquipmentConfiguration(Human.SelectedEquipmentConfiguration);
  Human.SelectedEquipmentConfiguration := Index;
  Text := WideFormat('configuration %d chosen', [Index + 1]);
  if Human.HasEquipmentConfiguration(Index) and (Flags and ecNoApply = 0) then
  begin
    Human.ApplyEquipmentConfiguration(Index);
    Human.RefreshDerivedStats(True);
    Text := Text + ' and put on';
  end;
  Human.ScriptItemsAct(satOnNonStandartEqChange, nil, nil, 0);
  Result := True;
end;

function ItemAction(Human: TPlayer; Buffer: TBufEC; out Text: UnicodeString): Boolean;
var
  Action: Byte;
  SourceId, TargetId: Cardinal;
  Count, Held, Outcome, Got, Index, TargetIndex, Slot, Taken: Integer;
  Owner: TObject;
  Source, Target: TItem;
  Ship, SourceShip: TShip;
  Place, TargetPlace: TItemPlace;
  Hull: Boolean;
begin
  Result := False;
  Action := Buffer.GetByte;
  SourceId := Buffer.GetUInt32;
  Count := Buffer.GetInt32;
  Held := Buffer.GetInt32;
  TargetId := Buffer.GetUInt32;
  Outcome := Buffer.GetInt32;
  Owner := StorageOwner(Human);
  Target := nil;
  // The ship the client's screen shows: the target's (for goods thrown out its hull), else the
  // item's.
  Ship := Human;
  if TargetId <> 0 then
  begin
    Target := FindHumanItem(Human, Owner, TargetId, Ship, TargetPlace, TargetIndex);
    if (Target = nil) or (TargetPlace = ipStorage) then
    begin
      Text := WideFormat('the ranger has no item %d on its ship', [TargetId]);
      Exit;
    end;
  end;
  if Action = iaDropGoods then
    Exit(DropGoods(Human, Ship, SourceId, Count, Held <> 0, Text));
  if Action = iaGoodsOnItem then
  begin
    if (SourceId > Ord(High(TGoodsIndex))) or (Target = nil) or (Count < 1) or (Held < Count)
        or (Ship.CargoGoods[SourceId].Count < Held) then
    begin
      Text := WideFormat('the ranger has not %d of good %d in the hold', [Held, SourceId]);
      Exit;
    end;
    Got := RunGoodsOnItem(Ship, SourceId, Count, Target);
    Taken := Min(Count, Abs(Got));
    if Taken > 0 then
    begin
      Dec(Ship.CargoGoods[SourceId].TotalCost,
          Round(Taken / Ship.CargoGoods[SourceId].Count * Ship.CargoGoods[SourceId].TotalCost));
      Dec(Ship.CargoGoods[SourceId].Count, Taken);
      Ship.RefreshDerivedStats(True);
    end;
    Text := WideFormat('%d of good %d used on %s, %d taken (the client''s scripts said %d)',
        [Count, SourceId, ItemName(Target), Taken, Outcome]);
    Exit(True);
  end;
  Source := FindHumanItem(Human, Owner, SourceId, SourceShip, Place, Index);
  if Source = nil then
  begin
    Text := WideFormat('the ranger has no item %d here', [SourceId]);
    Exit;
  end;
  if Place <> ipStorage then
    if Target = nil then
      Ship := SourceShip
    else if SourceShip <> Ship then
    begin
      Text := WideFormat('%s and %s are on two ships', [ItemName(Source), ItemName(Target)]);
      Exit;
    end;
  if (Target = Source) or ((Action in [iaMicroModule, iaOnItem]) and (Target = nil)) then
  begin
    Text := WideFormat('%s: no item to use it on', [ItemName(Source)]);
    Exit;
  end;
  Slot := -1;
  if Place = ipStorage then
    Slot := PStorageEntry(Human.StorageEntries[Index]).SlotIndex;
  // The ship screen takes the hull up without taking it out of the ship.
  Hull := (Place = ipInventory) and (Index = 0);
  case Action of
    iaMicroModule:
      begin
        if not (Source is TMicroModule) or not (Target is TEquipment)
            or not TMicroModule(Source).CanInstallOn(TEquipment(Target)) then
        begin
          Text := WideFormat('%s cannot be built into %s', [ItemName(Source), ItemName(Target)]);
          Exit;
        end;
        TakeOutItem(Human, SourceShip, Source, Place, Index);
        Ship.ScriptItemsAct(satOnPlayerUseMM, Target, Source, 0);
        ApplyMicroModule(TMicroModule(Source).MicroModuleIndex - 1, TEquipment(Target));
        Text := WideFormat('%s built into %s', [ItemName(Source), ItemName(Target)]);
        Source.Free;
        Ship.RefreshDerivedStats(True);
        Result := True;
      end;
    iaOnItem:
      begin
        if not Hull then
          TakeOutItem(Human, SourceShip, Source, Place, Index);
        Got := RunItemOnItem(Ship, Source, Target);
        Text := WideFormat('%s used on %s: %d (the client''s scripts said %d)', [ItemName(Source), ItemName(Target), Got, Outcome]);
        if (Got in [1, 3]) and not Hull then
          Source.Free
        else if not Hull then
          PutBackItem(Human, SourceShip, Source, Place, Index, Owner, Slot);
        Ship.RefreshDerivedStats(True);
        Result := True;
      end;
    iaUse:
      begin
        // The ship screen uses items of the human's own ship only.
        if Ship <> Human then
        begin
          Text := WideFormat('%s is not on the ranger''s ship', [ItemName(Source)]);
          Exit;
        end;
        Got := RunItemUseCode(Source, Human);
        Text := WideFormat('%s used: %d', [ItemName(Source), Got]);
        if HasPendingScriptRequests then
          Text := Text + '; its script asks the host''s screen for something';
        Human.RefreshDerivedStats(True);
        Result := True;
      end;
    iaDrop:
      Result := DropItem(Human, SourceId, Count, Text);
    iaHullFromStorage:
      if not (Source is THull) then
        Text := WideFormat('%s is not a hull', [ItemName(Source)])
      else if Ship <> Human then
        Text := WideFormat('%s can fly only the ranger''s ship', [ItemName(Source)])
      else
        Result := ChangeHull(Human, THull(Source), Place, Index, Text);
  else
    Text := WideFormat('unknown item action %d', [Action]);
  end;
end;

{ The ship's layout: taking it on the host }

// What the client says it has: its hull and equipment (Inventory), its artefacts, its hold's
// goods, its storage where it is, its satellites out at planets, and the same of its tranclucator
// whose hold the ship screen shows. The host takes it when nothing is created or lost: every
// item other than a stack is the same item, the units of each kind of stack, the goods of each
// kind and the fuel of tanks and cisterns add up as before. Stacks are told apart only by kind
// (TCountableItem.CanMerge), as the client splits and merges them with ids of its own. Items go
// from one ship to the other only through the storage.
type
  TPossession = record
    Kind, Place: Byte;
    Slot: Integer;              // the storage slot
    Id: Cardinal;
    Equipped: Byte;
    SlotData: Cardinal;
    ItemType: Byte;             // a stack's or the goods' kind
    Config: WideString;
    Series: Integer;
    Count: Integer;             // a stack's units, the goods' quantity
    Fuel: Integer;
    Cost: Integer;              // the goods' cost
    Target: Cardinal;           // a satellite's planet
    Trajectory: Integer;        // a satellite's trajectory
    Item: TItem;                // the host's item
    Made: Boolean;              // a stack the host makes for it
  end;

  THeldItem = record
    Item: TItem;
    Place: Byte;
    Claimed: Boolean;
  end;

  TGoodsCounts = array[TGoodsIndex] of Integer;

procedure ReadPossession(Buffer: TBufEC; Place: Byte; var P: TPossession);
begin
  P.Place := Place;
  P.Kind := Buffer.GetByte;
  if P.Kind > pkSatellite then
    raise Exception.CreateFmt('unknown possession kind %d', [P.Kind]);
  if (P.Kind = pkGoods) and (Place <> lpStorage) then
    raise Exception.Create('goods among the items');
  P.Item := nil;
  P.Made := False;
  P.Target := 0;
  P.Trajectory := 0;
  if P.Kind = pkGoods then
  begin
    P.ItemType := Buffer.GetByte;
    P.Count := Buffer.GetInt32;
    P.Cost := Buffer.GetInt32;
    Exit;
  end;
  P.Id := Buffer.GetUInt32;
  P.Equipped := Buffer.GetByte;
  P.SlotData := Buffer.GetUInt32;
  case P.Kind of
    pkCountable:
      begin
        P.ItemType := Buffer.GetByte;
        P.Config := Buffer.ReadWideString;
        P.Series := Buffer.GetInt32;
        P.Count := Buffer.GetInt32;
      end;
    pkFuel:
      P.Fuel := Buffer.GetInt32;
    pkSatellite:
      begin
        P.Target := Buffer.GetUInt32;
        P.Trajectory := Buffer.GetInt32;
      end;
  end;
end;

// The stack Item and the one described by P merge (TCountableItem.CanMerge).
function SameStack(Item: TItem; const P: TPossession): Boolean;
begin
  Result := (Item is TCountableItem) and (Byte(Item.ItemType) = P.ItemType)
      and (TCountableItem(Item).ConfigBlockName = P.Config)
      and ((Item.ItemType <> t_Protoplasm) or (Ord(TCountableItem(Item).DominatorSeries) = P.Series));
end;

function SameStackItems(A, B: TItem): Boolean;
begin
  Result := (A is TCountableItem) and (B is TCountableItem) and (A.ItemType = B.ItemType)
      and (TCountableItem(A).ConfigBlockName = TCountableItem(B).ConfigBlockName)
      and ((A.ItemType <> t_Protoplasm) or (TCountableItem(A).DominatorSeries = TCountableItem(B).DominatorSeries));
end;

function PossessionWeight(const P: TPossession): Integer;
begin
  if P.Kind = pkCountable then
    Result := TCountableItem(P.Item).GetUnitSize * P.Count
  else
    Result := P.Item.Weight;
end;

// 0 the human's ship (and its satellites), 1 its tranclucator, 2 the storage.
function PlaceShip(Place: Byte): Integer;
begin
  case Place of
    lpOtherInventory, lpOtherArtefacts:
      Result := 1;
    lpStorage:
      Result := 2;
  else
    Result := 0;
  end;
end;

// An item can go from Before to After: on the same ship, or into or out of the storage.
function CanMove(Before, After: Byte): Boolean;
begin
  Result := (PlaceShip(Before) = PlaceShip(After)) or (PlaceShip(Before) = 2) or (PlaceShip(After) = 2);
end;

function ApplyShipLayout(Human: TPlayer; Buffer: TBufEC; out Text: UnicodeString): Boolean;
var
  Client: array of TPossession;
  Held: array of THeldItem;
  HeldGoods: array of TGoods;
  HoldCount, HoldCost, OtherCount, OtherCost: TGoodsCounts;
  Owner: TObject;
  Other: TShip;
  Ships: array[0..1] of TShip;

  procedure ReadList(Place: Byte);
  var
    I, Count, First: Integer;
  begin
    Count := Buffer.GetWord;
    First := Length(Client);
    SetLength(Client, First + Count);
    for I := First to First + Count - 1 do
    begin
      if Place = lpStorage then
        Client[I].Slot := Buffer.GetInt32
      else
        Client[I].Slot := -1;
      ReadPossession(Buffer, Place, Client[I]);
    end;
  end;

  procedure ReadGoods(var Count, Cost: TGoodsCounts);
  var
    Good: TGoodsIndex;
  begin
    for Good := Low(TGoodsIndex) to High(TGoodsIndex) do
    begin
      Count[Good] := Buffer.GetInt32;
      Cost[Good] := Buffer.GetInt32;
    end;
  end;

  procedure Hold(Item: TItem; Place: Byte);
  begin
    SetLength(Held, Length(Held) + 1);
    Held[High(Held)].Item := Item;
    Held[High(Held)].Place := Place;
    Held[High(Held)].Claimed := False;
  end;

  procedure HoldList(List: TObjectList; Place: Byte);
  var
    I: Integer;
  begin
    for I := 0 to List.Count - 1 do
      Hold(List[I], Place);
  end;

  // The held item with Id that nothing has claimed yet, -1 if none.
  function FindHeld(Id: Cardinal): Integer;
  begin
    for Result := 0 to High(Held) do
      if (Held[Result].Item.Id = Id) and not Held[Result].Claimed then
        Exit;
    Result := -1;
  end;

  function HeldPlace(Item: TItem): Integer;
  var
    I: Integer;
  begin
    for I := 0 to High(Held) do
      if Held[I].Item = Item then
        Exit(Held[I].Place);
    Result := -1;
  end;

  function WasIn(Item: TItem; Place: Byte): Boolean;
  begin
    Result := HeldPlace(Item) = Place;
  end;

  // '' when the client's possessions can be the host's ones rearranged.
  function Match: UnicodeString;
  var
    I, J, Index, ClientUnits, HostUnits, ClientFuel, HostFuel, ShipIndex, Before: Integer;
    Free: array[0..1] of Integer;
    Inventory: array[0..1] of Integer;
    Good: TGoodsIndex;
    ClientGoods, HostGoods: TGoodsCounts;
    Item: TItem;
    Satellite: TSatellite;
  begin
    Result := '';
    // Every item but a stack by its id.
    for I := 0 to High(Client) do
      if Client[I].Kind <> pkGoods then
      begin
        Index := FindHeld(HostItemId(Human, Client[I].Id));
        if (Index >= 0) and (Client[I].Kind = pkCountable) and not SameStack(Held[Index].Item, Client[I]) then
          Index := -1;
        if Client[I].Kind = pkCountable then
        begin
          if Client[I].Count < 1 then
            Exit(WideFormat('a stack of %d units', [Client[I].Count]));
          if Index < 0 then
            Continue;
        end
        else if Index < 0 then
          Exit(WideFormat('the ranger has no item %d', [Client[I].Id]))
        else if PossessionKind(Held[Index].Item) <> Client[I].Kind then
          Exit(WideFormat('item %d is not what the client says', [Client[I].Id]))
        else if not CanMove(Held[Index].Place, Client[I].Place) then
          Exit(WideFormat('%s went to another ship', [ItemName(Held[Index].Item)]));
        Held[Index].Claimed := True;
        Client[I].Item := Held[Index].Item;
      end;
    for I := 0 to High(Held) do
      if not Held[I].Claimed and not (Held[I].Item is TCountableItem) then
        Exit(WideFormat('the client''s layout has no %s (%d)', [ItemName(Held[I].Item), Held[I].Item.Id]));
    // Stacks by kind: an unknown id takes an unclaimed stack of its kind that can be where the
    // client has it (one with a script first), or the host makes one.
    for I := 0 to High(Client) do
      if (Client[I].Kind = pkCountable) and (Client[I].Item = nil) then
      begin
        Index := -1;
        for J := 0 to High(Held) do
          if not Held[J].Claimed and SameStack(Held[J].Item, Client[I]) and CanMove(Held[J].Place, Client[I].Place)
              and ((Index < 0) or ((Held[Index].Item.ScriptItem = nil) and (Held[J].Item.ScriptItem <> nil))) then
            Index := J;
        if Index >= 0 then
        begin
          Held[Index].Claimed := True;
          Client[I].Item := Held[Index].Item;
        end
        else
        begin
          for J := 0 to High(Held) do
            if SameStack(Held[J].Item, Client[I]) then
              Client[I].Item := Held[J].Item;
          if Client[I].Item = nil then
            Exit(WideFormat('the ranger has no stack of %s', [UnicodeString(Client[I].Config)]));
          Client[I].Made := True;
        end;
      end;
    for I := 0 to High(Held) do
      if Held[I].Item is TCountableItem then
      begin
        HostUnits := 0;
        for J := 0 to High(Held) do
          if SameStackItems(Held[J].Item, Held[I].Item) then
            Inc(HostUnits, TCountableItem(Held[J].Item).StackCount);
        ClientUnits := 0;
        for J := 0 to High(Client) do
          if (Client[J].Kind = pkCountable) and SameStack(Held[I].Item, Client[J]) then
            Inc(ClientUnits, Client[J].Count);
        if ClientUnits <> HostUnits then
          Exit(WideFormat('%s: the client has %d units, the host %d', [ItemName(Held[I].Item), ClientUnits, HostUnits]));
      end;
    // Goods, of both holds and the storage together.
    for Good := Low(TGoodsIndex) to High(TGoodsIndex) do
    begin
      if (HoldCount[Good] < 0) or (OtherCount[Good] < 0) then
        Exit('a negative count of goods');
      ClientGoods[Good] := HoldCount[Good] + OtherCount[Good];
      HostGoods[Good] := Human.CargoGoods[Good].Count;
      if Other <> nil then
        Inc(HostGoods[Good], Other.CargoGoods[Good].Count);
    end;
    for I := 0 to High(Client) do
      if Client[I].Kind = pkGoods then
      begin
        if (Client[I].ItemType > High(TGoodsIndex)) or (Client[I].Count < 1) then
          Exit(WideFormat('goods %d, quantity %d', [Client[I].ItemType, Client[I].Count]));
        Inc(ClientGoods[Client[I].ItemType], Client[I].Count);
      end;
    for I := 0 to High(HeldGoods) do
      Inc(HostGoods[Byte(HeldGoods[I].ItemType)], HeldGoods[I].Quantity);
    for Good := Low(TGoodsIndex) to High(TGoodsIndex) do
      if ClientGoods[Good] <> HostGoods[Good] then
        Exit(WideFormat('%s: the client has %d, the host %d', [UnicodeString(GoodsMarket[Good].TradeName), ClientGoods[Good], HostGoods[Good]]));
    // Fuel.
    ClientFuel := 0;
    HostFuel := 0;
    for I := 0 to High(Client) do
      if Client[I].Kind = pkFuel then
      begin
        Item := Client[I].Item;
        if (Client[I].Fuel < 0) or ((Item is TFuelTanks) and (Client[I].Fuel > TFuelTanks(Item).Capacity))
            or ((Item is TCistern) and (Client[I].Fuel > TCistern(Item).Capacity)) then
          Exit(WideFormat('%s cannot hold %d fuel', [ItemName(Item), Client[I].Fuel]));
        Inc(ClientFuel, Client[I].Fuel);
        Inc(HostFuel, ItemFuel(Item));
      end;
    if ClientFuel <> HostFuel then
      Exit(WideFormat('fuel: the client has %d, the host %d', [ClientFuel, HostFuel]));
    // Satellites: one sent out goes to the planet the ranger is on; the others keep theirs.
    for I := 0 to High(Client) do
      if Client[I].Kind = pkSatellite then
      begin
        Satellite := TSatellite(Client[I].Item);
        if (Client[I].Target <> 0) and (Client[I].Target <> SatelliteTargetId(Satellite))
            and not (Human.IsOnPlanet and (Client[I].Place = lpSatellites) and (Human.CurrentPlanet.Id = Client[I].Target)) then
          Exit(WideFormat('%s cannot go to planet %d', [ItemName(Satellite), Client[I].Target]));
      end;
    // Places: the hull first, artefacts in their list, satellites out only from the ranger's
    // ship, nothing equipped or undroppable put into storage, no hold overloaded more than it was.
    for ShipIndex := 0 to 1 do
    begin
      Inventory[ShipIndex] := 0;
      Free[ShipIndex] := 0;
      if Ships[ShipIndex] <> nil then
        Free[ShipIndex] := Ships[ShipIndex].GetHull.Weight;
    end;
    for I := 0 to High(Client) do
    begin
      Item := Client[I].Item;
      Before := HeldPlace(Item);
      case Client[I].Place of
        lpInventory, lpOtherInventory:
          begin
            ShipIndex := PlaceShip(Client[I].Place);
            if (Inventory[ShipIndex] = 0) <> (Item = Ships[ShipIndex].GetHull) then
              Exit('the hull is not first');
            if (Item is TArtefact) and (Before <> Client[I].Place) then
              Exit(WideFormat('%s is an artefact', [ItemName(Item)]));
            if Inventory[ShipIndex] > 0 then
              Dec(Free[ShipIndex], PossessionWeight(Client[I]));
            Inc(Inventory[ShipIndex]);
          end;
        lpArtefacts, lpOtherArtefacts:
          begin
            if not (Item is TArtefact) and (Before <> Client[I].Place) then
              Exit(WideFormat('%s is not an artefact', [ItemName(Item)]));
            Dec(Free[PlaceShip(Client[I].Place)], PossessionWeight(Client[I]));
          end;
        lpSatellites:
          if not (Item is TSatellite) then
            Exit(WideFormat('%s is not a satellite', [ItemName(Item)]))
          else if (Before <> lpSatellites) and (Before <> lpInventory) then
            Exit(WideFormat('%s is sent out from elsewhere than the ranger''s hold', [ItemName(Item)]));
        lpStorage:
          if Client[I].Kind <> pkGoods then
          begin
            if Owner = nil then
              Exit('the ranger has no storage here');
            // A hull taken off for one from storage keeps its flag there (TfShip2.HullMouseDown;
            // the host's ckItemAction stored it already).
            if (Client[I].Equipped <> 0) and (Before <> lpStorage) then
              Exit(WideFormat('%s is equipped in storage', [ItemName(Item)]));
            if (Item.NoDropFlag > 0) and (Before <> lpStorage) then
              Exit(WideFormat('%s cannot be dropped', [ItemName(Item)]));
          end
          else if Owner = nil then
            Exit('the ranger has no storage here');
      end;
    end;
    for Good := Low(TGoodsIndex) to High(TGoodsIndex) do
    begin
      Dec(Free[0], HoldCount[Good]);
      Dec(Free[1], OtherCount[Good]);
    end;
    for ShipIndex := 0 to 1 do
      if Ships[ShipIndex] <> nil then
      begin
        if Inventory[ShipIndex] = 0 then
          Exit('the hull is not first');
        // On a planet or a station the hold may be over (an item taken out of storage): the hangar just
        // does not let such a ship take off (TfHangar).
        if (Free[ShipIndex] < 0) and (Free[ShipIndex] < Ships[ShipIndex].GetCargoFreeSpace)
            and (Human.CurrentPlanet = nil) and (Human.DockedTo = nil) then
          Exit(WideFormat('the hold of %s would be %d over', [UnicodeString(Ships[ShipIndex].GetName), -Free[ShipIndex]]));
      end;
  end;

  procedure ScaleGoodsCost(var Cost: TGoodsCounts; Good: TGoodsIndex; HostCost, ClientCost: Int64);
  begin
    Cost[Good] := Round(Cost[Good] * HostCost / ClientCost);
  end;

var
  I, J, Kind, Changed, Units, Stored, ShipIndex: Integer;
  Id, OtherId: Cardinal;
  Good: TGoodsIndex;
  Entry: PStorageEntry;
  Item, Template: TItem;
  Goods: TGoods;
  StackCost: Int64;
  ClientCost, HostCost: array[TGoodsIndex] of Int64;
  OldCost: array of Integer;
begin
  Result := False;
  Client := nil;
  Held := nil;
  HeldGoods := nil;
  ReadList(lpInventory);
  ReadList(lpArtefacts);
  ReadGoods(HoldCount, HoldCost);
  Kind := Buffer.GetByte;
  Id := Buffer.GetUInt32;
  ReadList(lpStorage);
  ReadList(lpSatellites);
  OtherId := Buffer.GetUInt32;
  Other := nil;
  FillChar(OtherCount, SizeOf(OtherCount), 0);
  FillChar(OtherCost, SizeOf(OtherCost), 0);
  if OtherId <> 0 then
  begin
    Other := TShip(Galaxy.IdToShip(OtherId, False));
    if not IsHumanTranclucatorHere(Human, Other) then
    begin
      Text := WideFormat('ship %d is not the ranger''s tranclucator here', [OtherId]);
      Exit;
    end;
    ReadList(lpOtherInventory);
    ReadList(lpOtherArtefacts);
    ReadGoods(OtherCount, OtherCost);
  end;
  Ships[0] := Human;
  Ships[1] := Other;
  Owner := StorageOwner(Human);
  if ((Kind = 0) and (Owner <> nil)) or ((Kind = OwnerPlanet) and not ((Owner is TPlanet) and (TPlanet(Owner).Id = Id)))
      or ((Kind = OwnerDockedShip) and not ((Owner is TShip) and (TShip(Owner).Id = Id))) or (Kind > OwnerDockedShip) then
  begin
    Text := 'the ranger is not where the client says';
    Exit;
  end;
  HoldList(Human.Inventory, lpInventory);
  HoldList(Human.Artefacts, lpArtefacts);
  HoldList(Human.Satellites, lpSatellites);
  if Other <> nil then
  begin
    HoldList(Other.Inventory, lpOtherInventory);
    HoldList(Other.Artefacts, lpOtherArtefacts);
  end;
  if Owner <> nil then
    for I := 0 to Human.StorageEntries.Count - 1 do
    begin
      Entry := Human.StorageEntries[I];
      if Entry.LocationOwner <> Owner then
        Continue;
      if Entry.Item is TGoods then
      begin
        SetLength(HeldGoods, Length(HeldGoods) + 1);
        HeldGoods[High(HeldGoods)] := TGoods(Entry.Item);
      end
      else
        Hold(Entry.Item, lpStorage);
    end;
  Text := Match;
  if Text <> '' then
    Exit;

  // The stacks' cost is shared out by units, the kind's total kept.
  SetLength(OldCost, Length(Held));
  for I := 0 to High(Held) do
    OldCost[I] := Held[I].Item.Cost;
  // Taken off what comes off, out of every list.
  Changed := 0;
  for I := 0 to High(Client) do
  begin
    Item := Client[I].Item;
    if (Item = nil) or Client[I].Made or not (Item is TEquipment) then
      Continue;
    if (TEquipment(Item).EquippedFlag <> Client[I].Equipped) or (TEquipment(Item).AssignedSlotData <> Client[I].SlotData)
        or not WasIn(Item, Client[I].Place) then
    begin
      Inc(Changed);
      if Item is TWeapon then
        TWeapon(Item).Target := nil;
    end;
    if (TEquipment(Item).EquippedFlag <> 0) and ((Client[I].Equipped = 0) or (Client[I].Place in [lpStorage, lpSatellites])) then
      TEquipment(Item).Unequip;
  end;
  for I := 0 to High(Held) do
    if not Held[I].Claimed and (Held[I].Item is TEquipment) and (TEquipment(Held[I].Item).EquippedFlag <> 0) then
      TEquipment(Held[I].Item).Unequip;
  Human.Inventory.Clear;
  Human.Artefacts.Clear;
  Human.Satellites.Clear;
  if Other <> nil then
  begin
    Other.Inventory.Clear;
    Other.Artefacts.Clear;
  end;
  if Owner <> nil then
    for I := Human.StorageEntries.Count - 1 downto 0 do
    begin
      Entry := Human.StorageEntries[I];
      if Entry.LocationOwner = Owner then
      begin
        Human.StorageEntries.Delete(I);
        Entry.LocationOwner := nil;
        Entry.Item := nil;
        Dispose(Entry);
      end;
    end;
  // Stacks: the host's own ones made where the client has new ones, the units and the cost.
  for I := 0 to High(Client) do
    if Client[I].Made then
    begin
      Template := Client[I].Item;
      Client[I].Item := TCountableItem(Template).Split(1);
      Inc(TCountableItem(Template).StackCount);
      NoteClientItemId(Human, Client[I].Id, Client[I].Item.Id);
    end
    else if (Client[I].Kind = pkCountable) and (Client[I].Item.Id <> Client[I].Id) then
      NoteClientItemId(Human, Client[I].Id, Client[I].Item.Id);
  for I := 0 to High(Client) do
    if Client[I].Kind = pkCountable then
    begin
      Units := 0;
      StackCost := 0;
      for J := 0 to High(Held) do
        if SameStackItems(Held[J].Item, Client[I].Item) then
        begin
          Inc(Units, TCountableItem(Held[J].Item).StackCount);
          Inc(StackCost, OldCost[J]);
        end;
      // Units is the client's total too (Match).
      Client[I].Cost := Max(1, Round(StackCost * Client[I].Count / Max(1, Units)));
    end;
  for I := 0 to High(Client) do
    if Client[I].Kind = pkCountable then
    begin
      TCountableItem(Client[I].Item).StackCount := Client[I].Count;
      Client[I].Item.Weight := TCountableItem(Client[I].Item).GetUnitSize * Client[I].Count;
      Client[I].Item.Cost := Client[I].Cost;
    end;
  for I := 0 to High(Held) do
    if not Held[I].Claimed then
    begin
      LogGameMessage(gllInfo, 'net', WideFormat('Stack %d of %s merged into another', [Held[I].Item.Id, ItemName(Held[I].Item)]));
      Held[I].Item.Free;
      Held[I].Item := nil;
    end;
  // Goods: the client's split of them; their cost too when it adds up as the host's.
  for Good := Low(TGoodsIndex) to High(TGoodsIndex) do
  begin
    ClientCost[Good] := Int64(HoldCost[Good]) + OtherCost[Good];
    HostCost[Good] := Human.CargoGoods[Good].TotalCost;
    if Other <> nil then
      Inc(HostCost[Good], Other.CargoGoods[Good].TotalCost);
  end;
  for I := 0 to High(Client) do
    if Client[I].Kind = pkGoods then
      Inc(ClientCost[Client[I].ItemType], Client[I].Cost);
  for I := 0 to High(HeldGoods) do
    Inc(HostCost[Byte(HeldGoods[I].ItemType)], HeldGoods[I].Cost);
  for Good := Low(TGoodsIndex) to High(TGoodsIndex) do
    if (ClientCost[Good] <> HostCost[Good]) and (ClientCost[Good] > 0) then
    begin
      ScaleGoodsCost(HoldCost, Good, HostCost[Good], ClientCost[Good]);
      ScaleGoodsCost(OtherCost, Good, HostCost[Good], ClientCost[Good]);
      for I := 0 to High(Client) do
        if (Client[I].Kind = pkGoods) and (Client[I].ItemType = Good) then
          Client[I].Cost := Round(Client[I].Cost * HostCost[Good] / ClientCost[Good]);
    end;
  for Good := Low(TGoodsIndex) to High(TGoodsIndex) do
  begin
    Human.CargoGoods[Good].Count := HoldCount[Good];
    Human.CargoGoods[Good].TotalCost := HoldCost[Good];
    if Other <> nil then
    begin
      Other.CargoGoods[Good].Count := OtherCount[Good];
      Other.CargoGoods[Good].TotalCost := OtherCost[Good];
    end;
  end;
  // The lists in the client's order.
  Stored := 0;
  for I := 0 to High(Client) do
  begin
    case Client[I].Place of
      lpInventory:
        Human.Inventory.Add(Client[I].Item);
      lpArtefacts:
        Human.Artefacts.Add(Client[I].Item);
      lpSatellites:
        Human.Satellites.Add(Client[I].Item);
      lpOtherInventory:
        Other.Inventory.Add(Client[I].Item);
      lpOtherArtefacts:
        Other.Artefacts.Add(Client[I].Item);
      lpStorage:
        begin
          if Client[I].Kind = pkGoods then
          begin
            Goods := nil;
            for J := 0 to High(HeldGoods) do
              if (HeldGoods[J] <> nil) and (Byte(HeldGoods[J].ItemType) = Client[I].ItemType) then
              begin
                Goods := HeldGoods[J];
                HeldGoods[J] := nil;
                Break;
              end;
            if Goods = nil then
            begin
              Goods := TGoods.Create;
              Goods.Init(TItemType(Client[I].ItemType), Client[I].Count);
            end;
            Goods.Quantity := Client[I].Count;
            Goods.Weight := Client[I].Count;
            Goods.Cost := Client[I].Cost;
            Client[I].Item := Goods;
          end;
          New(Entry);
          Entry.LocationOwner := Owner;
          Entry.SlotIndex := Client[I].Slot;
          Entry.Item := Client[I].Item;
          Human.StorageEntries.Add(Entry);
          Inc(Stored);
        end;
    end;
    if Client[I].Item is TEquipment then
      TEquipment(Client[I].Item).AssignedSlotData := Client[I].SlotData;
    if Client[I].Kind = pkFuel then
      if Client[I].Item is TFuelTanks then
        TFuelTanks(Client[I].Item).Fuel := Client[I].Fuel
      else
        TCistern(Client[I].Item).Fuel := Client[I].Fuel;
    if Client[I].Kind = pkSatellite then
    begin
      TSatellite(Client[I].Item).TrajectoryIndex := Client[I].Trajectory;
      if Client[I].Target = 0 then
        TSatellite(Client[I].Item).TargetPlanet := nil
      else if Client[I].Target <> SatelliteTargetId(Client[I].Item) then
        TSatellite(Client[I].Item).TargetPlanet := Human.CurrentPlanet;
    end;
  end;
  for I := 0 to High(HeldGoods) do
    HeldGoods[I].Free;
  // Put on what goes on; a packed tranclucator is the ranger's while it is carried.
  for I := 0 to High(Client) do
  begin
    Item := Client[I].Item;
    if not (Client[I].Place in [lpStorage, lpSatellites]) and (Item is TEquipment) and (Client[I].Equipped <> 0)
        and (TEquipment(Item).EquippedFlag = 0) then
      TEquipment(Item).Equip;
    if Item is TArtefactTranclucator then
      if Client[I].Place = lpStorage then
        TTranclucator(TArtefactTranclucator(Item).Ship).OwnerShip := nil
      else
        TTranclucator(TArtefactTranclucator(Item).Ship).OwnerShip := Human;
  end;
  // What went into storage hears of it, as with TShip.AddItemToPlayerStorage.
  for I := 0 to High(Client) do
  begin
    Item := Client[I].Item;
    if (Client[I].Place <> lpStorage) or (Client[I].Kind = pkGoods) or WasIn(Item, lpStorage) then
      Continue;
    if Item is TEquipmentWithActCode then
      RunItemConfigActionCode(Item, satOnMovingItemToStorage, nil, Item, Owner, 0);
    if Item.ScriptItem <> nil then
      TScriptItem(Item.ScriptItem).RunActionCode(satOnMovingItemToStorage, nil, Item, Owner, 0);
    Human.ScriptItemsAct(satOnMovingItemToStorage, Item, Owner, 0);
  end;
  for ShipIndex := 0 to 1 do
    if Ships[ShipIndex] <> nil then
    begin
      Ships[ShipIndex].RebuildEquipmentCache;
      Ships[ShipIndex].RefreshDerivedStats(True);
    end;
  Text := WideFormat('layout of %d items and %d artefacts, %d in storage, %d satellites out, %d changed',
      [Human.Inventory.Count, Human.Artefacts.Count, Stored, Human.Satellites.Count, Changed]);
  if Other <> nil then
    Text := Text + WideFormat('; %s: %d items and %d artefacts', [UnicodeString(Other.GetName), Other.Inventory.Count, Other.Artefacts.Count]);
  Result := True;
end;

{ The uninhabited planet's screen }

// Found on the surface where Human is landed and explored far enough (TfPlanetNO.ResearchMapMouseDown).
function PlanetLoot(Human: TPlayer; PlanetId, ItemId: Cardinal; out Text: UnicodeString): Boolean;
var
  Planet: TPlanet;
  Entry: PPlanetSurfaceLootEntry;
  Item: TItem;
  I, Explored: Integer;
begin
  Result := False;
  if not Human.IsOnPlanet or (Human.CurrentPlanet.Id <> PlanetId) then
  begin
    Text := WideFormat('the ranger is not on planet %d', [PlanetId]);
    Exit;
  end;
  Planet := Human.CurrentPlanet;
  if Planet.SurfaceLootEntries <> nil then
    for I := 0 to Planet.SurfaceLootEntries.Count - 1 do
    begin
      Entry := Planet.SurfaceLootEntries[I];
      if (Entry.Item = nil) or (Entry.Item.Id <> ItemId) then
        Continue;
      case Entry.TerrainKind of
        ptWater: Explored := Planet.WaterExplored;
        ptLand: Explored := Planet.LandExplored;
      else
        Explored := Planet.HillExplored;
      end;
      Item := Entry.Item;
      if Entry.Unavailable or (Explored < Entry.SurfaceTileIndex) then
        Text := WideFormat('%s is not found yet', [ItemName(Item)])
      else if Human.GetCargoFreeSpace < Item.Weight then
        Text := WideFormat('%s weighs %d, the hold has %d free', [ItemName(Item), Item.Weight, Human.GetCargoFreeSpace])
      else
      begin
        Text := WideFormat('%s picked up on %s', [ItemName(Item), UnicodeString(Planet.Name)]);
        if Item is TArtefactTranclucator then
          TTranclucator(TArtefactTranclucator(Item).Ship).OwnerShip := Human;
        if Item is TGoods then
        begin
          Inc(Human.CargoGoods[Ord(Item.ItemType)].Count, TGoods(Item).Quantity);
          Item.Free;
        end
        else if Item is TArtefact then
          Human.Artefacts.Add(Item)
        else
          Human.Inventory.Add(Item);
        Human.RefreshDerivedStats(True);
        Planet.SurfaceLootEntries.Delete(I);
        if Planet.SurfaceLootEntries.Count <= 0 then
        begin
          Planet.SurfaceLootEntries.Free;
          Planet.SurfaceLootEntries := nil;
        end;
        Entry.Item := nil;
        Dispose(Entry);
        Result := True;
      end;
      Exit;
    end;
  Text := WideFormat('nothing %d lies on %s', [ItemId, UnicodeString(Planet.Name)]);
end;

// The ship screen's "sell all" of a tranclucator's hold (TfShip2.SellAllItems): the goods are
// put into the owner's hold in place of its own for the sale.
function SellGoodsFromShip(Human: TPlayer; ShipId: Cardinal; Good: Byte; Count, UnitPrice: Integer; out Text: UnicodeString): Boolean;
var
  Ship: TShip;
  Saved: TCargoGoodsEntry;
  Price: Integer;
begin
  Result := False;
  Ship := TShip(Galaxy.IdToShip(ShipId, False));
  if not IsHumanTranclucatorHere(Human, Ship) then
    Text := WideFormat('ship %d is not the ranger''s tranclucator here', [ShipId])
  else if Good > High(TGoodsIndex) then
    Text := WideFormat('unknown good %d', [Good])
  else
  begin
    Price := Human.ShopGoodsSellPrice(Good, nil);
    if not QuoteHolds(Price, UnitPrice) then
      Text := WideFormat('the price is %d, the client saw %d', [Price, UnitPrice])
    else if (Count <= 0) or (Ship.CargoGoods[Good].Count <> Count) then
      Text := WideFormat('%s has %d, the client sold %d', [UnicodeString(Ship.GetName), Ship.CargoGoods[Good].Count, Count])
    else
    begin
      Saved := Human.CargoGoods[Good];
      Human.CargoGoods[Good].Count := Ship.CargoGoods[Good].Count;
      Human.CargoGoods[Good].TotalCost := Ship.CargoGoods[Good].TotalCost;
      Ship.CargoGoods[Good].Count := 0;
      Ship.CargoGoods[Good].TotalCost := 0;
      Human.SellGoodsToLocation(Good, Human.CargoGoods[Good].Count);
      Human.CargoGoods[Good].Count := Saved.Count;
      Human.CargoGoods[Good].TotalCost := Saved.TotalCost;
      Ship.RefreshDerivedStats(True);
      Text := WideFormat('sold %d of %s from %s at %s for %d each', [Count,
          UnicodeString(GoodsMarket[Good].TradeName), UnicodeString(Ship.GetName), LocationName(Human), UnitPrice]);
      Result := True;
    end;
  end;
end;

{ The government }

function HumanItemIds(Human: TPlayer): TItemIds;
var
  I, N: Integer;
begin
  SetLength(Result, Human.Inventory.Count + Human.Artefacts.Count);
  N := 0;
  for I := 0 to Human.Inventory.Count - 1 do
  begin
    Result[N] := TItem(Human.Inventory[I]).Id;
    Inc(N);
  end;
  for I := 0 to Human.Artefacts.Count - 1 do
  begin
    Result[N] := TItem(Human.Artefacts[I]).Id;
    Inc(N);
  end;
end;

function NewHumanItems(Human: TPlayer; const Before: TItemIds): TItemArray;

  procedure AddNew(List: TObjectList);
  var
    I, J: Integer;
    Known: Boolean;
  begin
    for I := 0 to List.Count - 1 do
    begin
      Known := False;
      for J := 0 to High(Before) do
        if Before[J] = TItem(List[I]).Id then
        begin
          Known := True;
          Break;
        end;
      if not Known then
      begin
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := TItem(List[I]);
      end;
    end;
  end;

begin
  Result := nil;
  AddNew(Human.Inventory);
  AddNew(Human.Artefacts);
end;

procedure WriteGovernmentAction(Buffer: TBufEC; Human: TPlayer; Action: Byte; ObjectId: Cardinal;
    Value, Number, Level, Money, Deadline: Integer; const Items: array of TItem);
var
  I: Integer;
begin
  Buffer.AddByte(ckGovernment);
  Buffer.AddDWord(Human.Id);
  WriteLocation(Buffer, Human);
  Buffer.AddByte(Action);
  Buffer.AddDWord(ObjectId);
  Buffer.AddInt32(Value);
  Buffer.AddInt32(Number);
  Buffer.AddInt32(Level);
  Buffer.AddInt32(Money);
  Buffer.AddInt32(Deadline);
  Buffer.AddWord(Length(Items));
  for I := 0 to High(Items) do
    Buffer.AddDWord(Items[I].Id);
end;

procedure WriteStationAction(Buffer: TBufEC; Human: TPlayer; Action: Byte; ObjectId: Cardinal;
    Value, Money, Extra, Day: Integer; const Items: array of TItem; const Text: WideString = '');
var
  I: Integer;
begin
  Buffer.AddByte(ckStation);
  Buffer.AddDWord(Human.Id);
  WriteLocation(Buffer, Human);
  Buffer.AddByte(Action);
  Buffer.AddDWord(ObjectId);
  Buffer.AddInt32(Value);
  Buffer.AddInt32(Money);
  Buffer.AddInt32(Extra);
  Buffer.AddInt32(Day);
  Buffer.AddWord(Length(Items));
  for I := 0 to High(Items) do
    Buffer.AddDWord(Items[I].Id);
  Buffer.AddWideStringZ(Text);
end;

// The items the host's Human got in the action (NewHumanItems) stand for the client's ClientIds
// in the same order, so the client's later commands find them. A random reward the host chose
// differently is replaced on the client by the next snapshot.
procedure NoteNewItems(Human: TPlayer; const ClientIds: TItemIds; const HostItems: TItemArray);
var
  I: Integer;
begin
  if Length(ClientIds) <> Length(HostItems) then
    LogGameMessage(gllInfo, 'net', WideFormat('The client of %s got %d items, the host %d', [UnicodeString(Human.Name),
        Length(ClientIds), Length(HostItems)]));
  for I := 0 to Min(High(ClientIds), High(HostItems)) do
    if ClientIds[I] <> HostItems[I].Id then
      NoteClientItemId(Human, ClientIds[I], HostItems[I].Id);
end;

// The quest that the government of Human's planet offers, negotiated to Level as the screen does
// (TfGov.MakeQuestEasier, MakeQuestHarder: the steps come from the first offer).
function NegotiatedQuestOffer(Human: TPlayer; Level: Integer; out Offer: TQuest; out Text: UnicodeString): Boolean;
var
  Response: WideString;
  RewardStep, DurationStep, Sign: Integer;
begin
  Result := False;
  Text := '';
  Response := '';
  if Human.CurrentPlanet.CurrentStar.Battle <> 0 then
  begin
    Text := 'there is a battle in the star';
    Exit;
  end;
  if not Human.GenerateQuestOffer(Offer, Response) then
  begin
    Text := 'the government offers no quest';
    Exit;
  end;
  if (Level < -1) or (Level > 1) then
  begin
    Text := WideFormat('negotiation level %d', [Level]);
    Exit;
  end;
  RewardStep := Round(Offer.RewardMoney * 0.3);
  DurationStep := Round((Offer.DeadlineTurn - Galaxy.CurrentTurn) * 0.5);
  if Level <> 0 then
  begin
    Sign := Level;
    case Offer.QuestType of
      qtSendLetter..qtPlanetQuest: Dec(Offer.DeadlineTurn, Sign * DurationStep);
      qtDefendSystem..qtDefendShip: Inc(Offer.DeadlineTurn, Sign * DurationStep);
    end;
    Inc(Offer.RewardMoney, Sign * RewardStep);
  end;
  Result := True;
end;

function SameQuest(const Offer: TQuest; QuestType, Number: Integer; out Text: UnicodeString): Boolean;
begin
  Result := (Ord(Offer.QuestType) = QuestType) and (Offer.QuestNumber = Number);
  if Result then
    Text := ''
  else
    Text := WideFormat('the government offers quest %d/%d, the client took %d/%d', [Ord(Offer.QuestType),
        Offer.QuestNumber, QuestType, Number]);
end;

function GovernmentAction(Human: TPlayer; Buffer: TBufEC; out Text: UnicodeString): Boolean;
var
  Action: Byte;
  ObjectId: Cardinal;
  Value, Number, Level, Money, Deadline, Cost, I, Count: Integer;
  ClientIds: TItemIds;
  Before: TItemIds;
  Offer: TQuest;
  Quest: PQuest;
  Ship: TObject;
  Constellation: TConstellation;
  Letter: TItem;
  Response: WideString;
  Planet: TPlanet;
begin
  Result := False;
  Text := ReadLocation(Buffer, Human);
  Action := Buffer.GetByte;
  ObjectId := Buffer.GetUInt32;
  Value := Buffer.GetInt32;
  Number := Buffer.GetInt32;
  Level := Buffer.GetInt32;
  Money := Buffer.GetInt32;
  Deadline := Buffer.GetInt32;
  Count := Buffer.GetWord;
  SetLength(ClientIds, Count);
  for I := 0 to Count - 1 do
    ClientIds[I] := Buffer.GetUInt32;
  if Text <> '' then
    Exit;
  if not Human.IsOnPlanet then
  begin
    Text := 'the government is on a planet';
    Exit;
  end;
  Planet := Human.CurrentPlanet;
  case Action of
    gaBribe:
      begin
        Cost := GovernmentBribeCost;
        if (Planet.GetRelationLevelToShip(Human) > rlNormal) or Planet.IsMainPiratePlanet or (Planet.OwnerId = oiPirate) then
          Text := 'the government takes no bribe'
        else if not QuoteHolds(Cost, Money) then
          Text := WideFormat('the bribe is %d, the client paid %d', [Cost, Money])
        else if Human.Money < Cost then
          Text := WideFormat('the bribe is %d, the ranger has %d', [Cost, Human.Money])
        else
        begin
          PayGovernmentBribe(Cost);
          Text := WideFormat('bribe of %d paid at %s', [Cost, LocationName(Human)]);
          Result := True;
        end;
      end;
    gaBuyMap:
      begin
        Cost := GovernmentMapCost;
        Constellation := TObject(Planet.FindUnchartedNeighborConstellation) as TConstellation;
        if Constellation = nil then
          Text := 'the government has no map to sell'
        else if Constellation.Id <> ObjectId then
          Text := WideFormat('the government sells the map of constellation %d, the client bought %d', [Constellation.Id, ObjectId])
        else if not QuoteHolds(Cost, Money) then
          Text := WideFormat('the map costs %d, the client paid %d', [Cost, Money])
        else if Human.Money < Cost then
          Text := WideFormat('the map costs %d, the ranger has %d', [Cost, Human.Money])
        else
        begin
          BuyGovernmentMap(Cost);
          Text := WideFormat('map of constellation %d bought for %d', [ObjectId, Cost]);
          Result := True;
        end;
      end;
    gaBail:
      begin
        Ship := Galaxy.IdToShip(ObjectId, False);
        if not (Ship is TShip) or (TShip(Ship).CurrentStar <> Human.CurrentStar) or not IsBailablePrisoner(TShip(Ship)) then
          Text := WideFormat('ship %d is no prisoner here', [ObjectId])
        else if not QuoteHolds(TShip(Ship).GetPrisonReleaseCost, Money) then
          Text := WideFormat('the bail is %d, the client paid %d', [TShip(Ship).GetPrisonReleaseCost, Money])
        else if Human.Money < TShip(Ship).GetPrisonReleaseCost then
          Text := WideFormat('the bail is %d, the ranger has %d', [Money, Human.Money])
        else
        begin
          BailOutPrisoner(TShip(Ship));
          Text := WideFormat('ship %d bailed out for %d', [ObjectId, Money]);
          Result := True;
        end;
      end;
    gaAcceptQuest:
      if NegotiatedQuestOffer(Human, Level, Offer, Text) and SameQuest(Offer, Value, Number, Text) then
      begin
        if QuoteHolds(Offer.RewardMoney, Money) then
          Offer.RewardMoney := Money;
        if (Offer.RewardMoney <> Money) or (Offer.DeadlineTurn <> Deadline) then
          Text := WideFormat('the quest pays %d by day %d, the client took it for %d by day %d', [Offer.RewardMoney,
              Offer.DeadlineTurn, Money, Deadline])
        else
        begin
          Letter := TakeGovernmentQuest(Offer);
          if (Letter <> nil) and (Count > 0) and (ClientIds[0] <> Letter.Id) then
            NoteClientItemId(Human, ClientIds[0], Letter.Id);
          Text := WideFormat('quest %d/%d taken at %s for %d by day %d', [Value, Number, LocationName(Human), Money, Deadline]);
          Result := True;
        end;
      end;
    gaCloseQuest:
      if NegotiatedQuestOffer(Human, 0, Offer, Text) and SameQuest(Offer, Value, Number, Text) then
      begin
        if Offer.QuestType <> qtPlanetQuest then
          Text := 'only a text quest can be closed'
        else
        begin
          CloseGovernmentQuest(Offer);
          Text := WideFormat('text quest %d closed at %s', [Number, LocationName(Human)]);
          Result := True;
        end;
      end;
    gaDeclineBattle:
      if FindRobotMapById(Value) < 0 then
        Text := WideFormat('no planetary battle %d', [Value])
      else if Human.DeclinePlanetBattleOffers or (Human.SelectPlanetBattleMap <> Value) then
        Text := WideFormat('the government offers no planetary battle %d', [Value])
      else
      begin
        RecordDeclinedPlanetBattle(Value);
        Text := WideFormat('planetary battle %d declined at %s', [Value, LocationName(Human)]);
        Result := True;
      end;
    gaDeclineAllBattles:
      begin
        Human.DeclinePlanetBattleOffers := True;
        Text := 'planetary battles declined';
        Result := True;
      end;
    gaTurnInQuest:
      begin
        for I := 0 to Human.Quests.Count - 1 do
        begin
          Quest := Human.Quests[I];
          if (Ord(Quest.QuestType) = Value) and (Quest.QuestNumber = Number) then
          begin
            if Quest.RewardMoney <> Money then
            begin
              Text := WideFormat('the quest pays %d, the client got %d', [Quest.RewardMoney, Money]);
              Exit;
            end;
            Before := HumanItemIds(Human);
            Response := '';
            if not Human.TryTurnInQuest(I, Response) then
            begin
              Text := WideFormat('quest %d/%d cannot be turned in here', [Value, Number]);
              Exit;
            end;
            NoteNewItems(Human, ClientIds, NewHumanItems(Human, Before));
            Text := WideFormat('quest %d/%d turned in at %s for %d', [Value, Number, LocationName(Human), Money]);
            Exit(True);
          end;
        end;
        Text := WideFormat('the ranger has no quest %d/%d', [Value, Number]);
      end;
    gaLiberation:
      if Human.PendingLiberationCeremonyPlanet <> Planet then
        Text := 'no liberation ceremony here'
      else
      begin
        Before := HumanItemIds(Human);
        TNormalShip(Human).CollectLiberationRewards;
        NoteNewItems(Human, ClientIds, NewHumanItems(Human, Before));
        Text := WideFormat('liberation rewards collected at %s', [LocationName(Human)]);
        Result := True;
      end;
    gaPrison:
      begin
        // After a cancelled planetary battle (its result came before: the relation is bad) the
        // client made it hostile itself (TfGov.ChoosePrisonInsteadOfBattle).
        if (Value = 1) and not Human.InPrison then
          Planet.SetRelationLevelToRanger(Human, rlHostile);
        if Human.InPrison then
          Text := 'the ranger is in prison already'
        else if (Planet.GetRelationLevelToShip(Human) <> rlHostile) or Planet.IsMainPiratePlanet then
          Text := 'the government does not imprison the ranger'
        else
        begin
          GoToPrison;
          Text := WideFormat('the ranger goes to prison at %s', [LocationName(Human)]);
          Result := True;
        end;
      end;
    gaLeavePrison:
      if not Human.InPrison then
        Text := 'the ranger is not in prison'
      else
      begin
        LeavePrison;
        Text := WideFormat('the ranger leaves prison at %s', [LocationName(Human)]);
        Result := True;
      end;
  else
    Text := WideFormat('unknown government action %d', [Action]);
  end;
end;

// A micromodule in Human's hold by id (the client's id noted for an item it made since its
// snapshot).
function HoldMicroModule(Human: TPlayer; Id: Cardinal): TMicroModule;
var
  I: Integer;
begin
  Id := HostItemId(Human, Id);
  for I := 0 to Human.Inventory.Count - 1 do
    if (TItem(Human.Inventory[I]).Id = Id) and (TObject(Human.Inventory[I]) is TMicroModule) then
      Exit(TMicroModule(Human.Inventory[I]));
  Result := nil;
end;

// An item in Human's hold, or the hull of one of its tranclucators, by id (the client's id noted
// for an item it made since its snapshot).
function StationItem(Human: TPlayer; Id: Cardinal): TEquipment;
var
  I: Integer;
  Artefact: TItem;
begin
  Id := HostItemId(Human, Id);
  for I := 0 to Human.Inventory.Count - 1 do
    if TItem(Human.Inventory[I]).Id = Id then
      Exit(TEquipment(Human.Inventory[I]));
  for I := 0 to Human.Artefacts.Count - 1 do
  begin
    Artefact := Human.Artefacts[I];
    if (Artefact is TArtefactTranclucator) and (TShip(TArtefactTranclucator(Artefact).Ship).GetHull.Id = Id) then
      Exit(TShip(TArtefactTranclucator(Artefact).Ship).GetHull);
  end;
  Result := nil;
end;

// ckStation: a service of the station Human is docked at, repeated with the host's own quote
// (StationServices). Human is the active player here.
function StationAction(Human: TPlayer; Buffer: TBufEC; out Text: UnicodeString): Boolean;
var
  Action: Byte;
  ObjectId: Cardinal;
  Value, Money, Extra, Day, I, Count, Cost, Refusal, LowCost, MediumCost: Integer;
  ClientIds, Before: TItemIds;
  Modules, Costs, Amounts, Debts, DueTurns: TStationQuote3;
  Rate: Single;
  Offers: TStimulantOffers;
  MaxStimulants, LawStimulants: Integer;
  Module: TMicroModule;
  Hull: THull;
  Kind: TShipType;
  Words, Paths: WideString;
  Investments: TInvestmentOffers;
  Project: TCoalitionProject;
  Target: Cardinal;
  Equipment: TEquipment;
  Nodes, FailCost: Integer;
  Series: TDominatorSeries;
  Item, Extra2: TItem;
  Medal: WideString;
  Built: array of TEquipment;
  Sources: array of Byte;
  Parts: TStringList;
  Partner: Boolean;
  Travel: TDominionTravelOffers;
  Stars: TList;
  Star: TStar;


  function Wrong(const Why: UnicodeString): Boolean;
  begin
    Text := Why;
    Result := False;
  end;

  function NeedStation(Wanted: TShipType): Boolean;
  begin
    Result := Kind = Wanted;
    if not Result then
      Text := WideFormat('the station is a %s, not a %s',
          [UnicodeString(ShipTypeNames[Kind].Name), UnicodeString(ShipTypeNames[Wanted].Name)]);
  end;

  function NeedMoney(Sum: Integer): Boolean;
  begin
    Result := Human.Money >= Sum;
    if not Result then
      Text := WideFormat('it costs %d, the ranger has %d', [Sum, Human.Money]);
  end;

  function SameThing(Host, Client: Integer; const What: UnicodeString): Boolean;
  begin
    Result := Host = Client;
    if not Result then
      Text := WideFormat('%s is %d here, %d at the client', [What, Host, Client]);
  end;

  function SamePrice(Host, Client: Integer; const What: UnicodeString): Boolean;
  begin
    Result := QuoteHolds(Host, Client);
    if not Result then
      Text := WideFormat('%s is %d here, %d at the client', [What, Host, Client]);
  end;

  function DominionReady(Rank: TShipRank; Credit: Single; Age: Integer): Boolean;
  begin
    Result := False;
    if not NeedStation(rstDominion) then
      Exit;
    if DominionStanding(Rank, Credit) <> 0 then
      Exit(Wrong('the ranger''s pirate rank or credit is too low'));
    if DominionBusy then
      Exit(Wrong('the dominion has other plans'));
    if TRuins(Human.DockedTo).RelocationAge < Age then
      Exit(Wrong('the dominion has no energy for it'));
    Result := True;
  end;

  function StarOf(Id: Cardinal): TStar;
  var
    J: Integer;
  begin
    for J := 0 to Galaxy.Stars.Count - 1 do
      if TStar(Galaxy.Stars[J]).Id = Id then
        Exit(Galaxy.Stars[J]);
    Result := nil;
  end;

  // A construction part: in the hold, the storage at this dominion or its shop.
  function ConstructionPart(Source: Integer; Id: Cardinal): TEquipment;
  var
    J: Integer;
    Entry: PStorageEntry;
    Shop: TList;
  begin
    Result := nil;
    case Source of
      0:
        begin
          Id := HostItemId(Human, Id);
          for J := 0 to Human.Inventory.Count - 1 do
            if (TItem(Human.Inventory[J]).Id = Id) and (TEquipment(Human.Inventory[J]).EquippedFlag = 0) then
              Exit(TEquipment(Human.Inventory[J]));
        end;
      1:
        begin
          Id := HostItemId(Human, Id);
          for J := 0 to Human.StorageEntries.Count - 1 do
          begin
            Entry := Human.StorageEntries[J];
            if (Entry <> nil) and (Entry.LocationOwner = Human.DockedTo) and (Entry.Item <> nil) and (Entry.Item.Id = Id) then
              Exit(TEquipment(Entry.Item));
          end;
        end;
      2:
        begin
          Shop := TRuins(Human.DockedTo).EquipmentShop;
          for J := 0 to Shop.Count - 1 do
            if TItem(Shop[J]).Id = Id then
              Exit(TEquipment(Shop[J]));
        end;
    end;
  end;
begin
  Result := False;
  Text := ReadLocation(Buffer, Human);
  Action := Buffer.GetByte;
  ObjectId := Buffer.GetUInt32;
  Value := Buffer.GetInt32;
  Money := Buffer.GetInt32;
  Extra := Buffer.GetInt32;
  Day := Buffer.GetInt32;
  Count := Buffer.GetWord;
  SetLength(ClientIds, Count);
  for I := 0 to Count - 1 do
    ClientIds[I] := Buffer.GetUInt32;
  Words := Buffer.ReadWideString;
  if Text <> '' then
    Exit;
  if not (Human.DockedTo is TRuins) then
    Exit(Wrong('the ranger is not docked at a station'));
  Kind := Human.DockedTo.TypeId;
  Before := HumanItemIds(Human);
  case Action of
    saDepositNodes:
      begin
        if not NeedStation(rstRangerCenter) then
          Exit;
        if Human.GetCarriedNodeCount <> Value then
          Exit(Wrong(WideFormat('the ranger carries %d nodes, the client handed in %d', [Human.GetCarriedNodeCount, Value])));
        Count := DepositNodesAtStation;
        Text := WideFormat('%d nodes handed in at %s, %d in the centres', [Count, LocationName(Human), Human.BaseNodes]);
      end;
    saBuyModule:
      begin
        if not NeedStation(rstRangerCenter) then
          Exit;
        if (Value < 1) or (Value > 3) then
          Exit(Wrong(WideFormat('no offer %d', [Value])));
        RangerCenterModuleOffers(Modules, Costs);
        if not SameThing(Modules[Value], Extra, 'the micromodule') or not SamePrice(Costs[Value], Money, 'the price in nodes') then
          Exit;
        if Human.BaseNodes < Money then
          Exit(Wrong(WideFormat('it costs %d nodes, the ranger has %d', [Money, Human.BaseNodes])));
        BuyRangerCenterModule(Extra, Money);
        Text := WideFormat('micromodule %d bought for %d nodes', [Extra, Money]);
      end;
    saModuleForNodes:
      begin
        if not NeedStation(rstRangerCenter) then
          Exit;
        Module := HoldMicroModule(Human, ObjectId);
        if Module = nil then
          Exit(Wrong(WideFormat('no micromodule %d in the hold', [ObjectId])));
        RangerCenterExchangeCosts(LowCost, MediumCost);
        if not SamePrice(Module.CalculateNodeExchangeValue(LowCost, MediumCost), Money, 'the micromodule''s worth') then
          Exit;
        ExchangeModuleForNodes(Module, LowCost, MediumCost);
        Text := WideFormat('micromodule %d given for %d nodes', [ObjectId, Money]);
      end;
    saTakeLoan:
      begin
        if not NeedStation(rstBusinessCenter) then
          Exit;
        if Human.DebtAmount <> 0 then
          Exit(Wrong('the ranger has a debt already'));
        Refusal := BusinessLoanRefusal(I);
        if Refusal <> 0 then
          Exit(Wrong(WideFormat('the centre gives no loan (reason %d)', [Refusal])));
        if (Value < 1) or (Value > 3) then
          Exit(Wrong(WideFormat('no offer %d', [Value])));
        BusinessLoanQuotes(Amounts, Debts, DueTurns);
        if not SamePrice(Amounts[Value], Money, 'the loan') or not SamePrice(Debts[Value], Extra, 'the debt')
            or not SameThing(DueTurns[Value], Day, 'the day it is due') then
          Exit;
        TakeBusinessLoan(Money, Extra, Day);
        Text := WideFormat('a loan of %d taken, %d due on day %d', [Money, Extra, Day]);
      end;
    saRepayLoan:
      begin
        if not NeedStation(rstBusinessCenter) then
          Exit;
        if not SamePrice(Human.DebtAmount, Money, 'the debt') then
          Exit;
        if (Money = 0) or (Human.Money <= Money) then
          Exit(Wrong(WideFormat('the debt is %d, the ranger has %d', [Money, Human.Money])));
        RepayBusinessLoan;
        Text := WideFormat('a debt of %d paid back', [Money]);
      end;
    saDeposit:
      begin
        if not NeedStation(rstBusinessCenter) then
          Exit;
        if (Human.DepositAmount <> 0) or (Human.DebtDefaultCount >= 3) then
          Exit(Wrong('the centre takes no deposit from the ranger'));
        if (Value < 1) or (Value > 3) then
          Exit(Wrong(WideFormat('no offer %d', [Value])));
        BusinessDepositQuotes(Amounts, Rate);
        if not SamePrice(Amounts[Value], Money, 'the deposit') or not SamePrice(Round(Rate * 10), Extra, 'the rate in tenths')
            or not NeedMoney(Money) then
          Exit;
        OpenBusinessDeposit(Money, Rate);
        Text := WideFormat('a deposit of %d at %d tenths of a percent', [Money, Extra]);
      end;
    saWithdraw:
      begin
        if not NeedStation(rstBusinessCenter) then
          Exit;
        if Human.DepositAmount = 0 then
          Exit(Wrong('the ranger has no deposit'));
        if Human.CurrentStar.Battle <> 0 then
          Exit(Wrong('a battle goes on in the star'));
        if Galaxy.CurrentTurn - Human.DepositStartTurn <= 30 then
          Exit(Wrong('the deposit is not 30 days old'));
        if not SamePrice(Human.ComputeDepositAccruedValue, Money, 'the deposit with interest') then
          Exit;
        WithdrawBusinessDeposit;
        Text := WideFormat('the deposit taken back: %d', [Money]);
      end;
    saMedicalPolicy:
      begin
        if not NeedStation(rstBusinessCenter) then
          Exit;
        if Human.MedicalPolicyTicks > 0 then
          Exit(Wrong('the ranger has a policy'));
        if not SamePrice(MedicalPolicyCost, Money, 'the policy') or not NeedMoney(Money) then
          Exit;
        BuyMedicalPolicy(Money);
        Text := WideFormat('a medical policy bought for %d', [Money]);
      end;
    saExamine:
      begin
        if not NeedStation(rstMedicalBase) then
          Exit;
        ExamineDiseases;
        Text := 'the doctor saw the captain';
      end;
    saTreat:
      begin
        if not NeedStation(rstMedicalBase) then
          Exit;
        if (Value < 1) or (Value > 12) or (Human.CaptainHealth[TCaptainHealthEffect(Value)].Progress = 0) then
          Exit(Wrong(WideFormat('the captain has no disease %d', [Value])));
        if not SamePrice(DiseaseTreatmentCost(Value), Money, 'the cure') or not NeedMoney(Money) then
          Exit;
        TreatDisease(Value, Money);
        Text := WideFormat('disease %d cured for %d', [Value, Money]);
      end;
    saTreatAll:
      begin
        if not NeedStation(rstMedicalBase) then
          Exit;
        if not Human.HasPresentDisease then
          Exit(Wrong('the captain has no disease'));
        if not SamePrice(TreatAllDiseasesCost, Money, 'the cure of all') or not NeedMoney(Money) then
          Exit;
        TreatAllDiseases(Money);
        Text := WideFormat('every disease cured for %d', [Money]);
      end;
    saStimulant:
      begin
        if not NeedStation(rstMedicalBase) then
          Exit;
        StimulantOffers(Offers, MaxStimulants, LawStimulants);
        if (Value < 13) or (Value > 24) or not (Value in Offers) then
          Exit(Wrong(WideFormat('stimulant %d is not offered', [Value])));
        if Human.CountActiveStimulants >= MaxStimulants then
          Exit(Wrong(WideFormat('the ranger has %d stimulants, %d are allowed here', [Human.CountActiveStimulants, MaxStimulants])));
        if Human.CaptainHealth[TCaptainHealthEffect(Value)].Progress = 100 then
          Exit(Wrong('the captain takes that one already'));
        if not SamePrice(StimulantCost(Value), Money, 'the stimulant')
            or not SameThing(Galaxy.CurrentTurn + StimulantDuration(Value), Day, 'the day it wears off') or not NeedMoney(Money) then
          Exit;
        TakeStimulant(Value, Money);
        Text := WideFormat('stimulant %d bought for %d', [Value, Money]);
      end;
    saModernize:
      begin
        if TRuins(Human.DockedTo).ModernizationSponsor then
          Exit(Wrong('the station''s modernization is paid for already'));
        Cost := TRuins(Human.DockedTo).CalculateEquippedItemCostWithoutHull;
        if not SamePrice(Cost, Money, 'the modernization') or not NeedMoney(Money) then
          Exit;
        SponsorStationModernization(Money);
        Text := WideFormat('the modernization of %s paid for: %d', [LocationName(Human), Money]);
      end;
    saSpecialShip:
      begin
        if not TRuins(Human.DockedTo).SpecialServiceActive or not (Kind in [rstPirateBase, rstMilitaryBase, rstScienceBase]) then
          Exit(Wrong('the station sells no special ship'));
        if not MeetsStationSpecialShipTerms then
          Exit(Wrong('the ranger does not qualify for the special ship'));
        Hull := NewStationSpecialHull;
        Cost := Hull.GetConditionAdjustedCost;
        Hull.Free;
        if not SamePrice(Cost, Money, 'the special ship') or not NeedMoney(Cost) then
          Exit;
        BuyStationSpecialHull;
        Text := WideFormat('the special ship bought for %d', [Money]);
      end;
    saInvest:
      begin
        if not NeedStation(rstBusinessCenter) or (Human.DebtDefaultCount >= 3) then
          Exit(Wrong('the centre takes no investment from the ranger'));
        if (Value < Ord(Low(TInvestmentOffers))) or (Value > Ord(High(TInvestmentOffers))) then
          Exit(Wrong(WideFormat('no project %d', [Value])));
        Project := TCoalitionProject(Value);
        BusinessInvestmentOffers(Investments);
        if not Investments[Project].Available then
          Exit(Wrong(WideFormat('project %d is not offered here', [Value])));
        if Investments[Project].Star <> nil then
          Target := Investments[Project].Star.Id
        else if Investments[Project].Planet <> nil then
          Target := Investments[Project].Planet.Id
        else
          Target := 0;
        if not SameThing(Target, ObjectId, 'the project''s place') or not SamePrice(Investments[Project].Cost, Money, 'the project')
            or not NeedMoney(Money) then
          Exit;
        MakeInvestment(Project, Investments[Project]);
        Text := WideFormat('investment %d (place %d) for %d', [Value, ObjectId, Money]);
      end;
    saTradeAdvice:
      begin
        if not NeedStation(rstBusinessCenter) or (Human.DebtDefaultCount >= 3) then
          Exit(Wrong('the centre gives the ranger no advice'));
        if (Value < 1) or (Value > 2) then
          Exit(Wrong(WideFormat('no advice %d', [Value])));
        TradeAdviceCosts(Amounts[1], Amounts[2], I);
        if (Extra > 0) and (not SamePrice(Amounts[Value], Money, 'the advice') or not NeedMoney(Money)) then
          Exit;
        Galaxy.RandomState := ObjectId;
        Count := FindTradeAdviceRoutes(Value = 1, Paths);
        if Count <> Extra then
          LogGameMessage(gllInfo, 'net', WideFormat('Trade advice of %s: %d routes here, %d at the client',
              [UnicodeString(Human.Name), Count, Extra]));
        if Count > 0 then
          BuyTradeAdvice(Value = 1, Amounts[Value], Paths);
        Text := WideFormat('trade advice %d: %d routes', [Value, Count]);
      end;
    saImprove:
      begin
        if not (Kind in [rstScienceBase, rstDominion]) then
          Exit(Wrong('the station improves nothing'));
        Equipment := StationItem(Human, ObjectId);
        if not CanImproveAtStation(Equipment) then
          Exit(Wrong(WideFormat('item %d cannot be improved here', [ObjectId])));
        if (Value < Ord(ikMinor)) or (Value > Ord(ikMajor)) then
          Exit(Wrong(WideFormat('no improvement %d', [Value])));
        Nodes := StationImprovementNodes(Equipment, TImprovementKind(Value));
        if not SamePrice(Equipment.CalculateImprovementCost(TImprovementKind(Value)), Money, 'the improvement') or not NeedMoney(Money) then
          Exit;
        if Human.GetAvailableNodeCount(nil) < Nodes then
          Exit(Wrong(WideFormat('it takes %d nodes, the ranger has %d', [Nodes, Human.GetAvailableNodeCount(nil)])));
        ImproveAtStation(Equipment, TImprovementKind(Value), Extra);
        Text := WideFormat('item %d improved (%d, detail %d) for %d', [ObjectId, Value, Extra, Money]);
      end;
    saRepair:
      begin
        if not (Kind in [rstPirateBase, rstMilitaryBase, rstScienceBase]) then
          Exit(Wrong('the station repairs nothing'));
        StationRepairQuote(Cost, Nodes);
        if Cost = 0 then
          Exit(Wrong('nothing to repair'));
        if not SamePrice(Cost, Money, 'the repair') or not SamePrice(Nodes, Extra, 'the nodes for the repair')
            or not NeedMoney(Money) then
          Exit;
        if Human.GetAvailableNodeCount(nil) < Nodes then
          Exit(Wrong(WideFormat('it takes %d nodes, the ranger has %d', [Nodes, Human.GetAvailableNodeCount(nil)])));
        RepairAtStation(Cost, Nodes);
        Text := WideFormat('repaired for %d and %d nodes', [Money, Extra]);
      end;
    saSatellite:
      begin
        if not NeedStation(rstScienceBase) then
          Exit;
        if (TRuins(Human.DockedTo).SatelliteOffer = nil) or (TRuins(Human.DockedTo).SatelliteOffer.Id <> ObjectId) then
          Exit(Wrong(WideFormat('the base does not sell satellite %d', [ObjectId])));
        if not SamePrice(TRuins(Human.DockedTo).SatelliteOffer.Cost, Money, 'the satellite') then
          Exit;
        if BuyStationSatellite = nil then
          Exit(Wrong('the ranger cannot have that satellite'));
        Text := WideFormat('satellite %d bought for %d', [ObjectId, Money]);
      end;
    saResearchSell:
      begin
        if not NeedStation(rstScienceBase) then
          Exit;
        if (Value < Ord(dsBlazer)) or (Value > Ord(dsTerron)) then
          Exit(Wrong(WideFormat('no series %d', [Value])));
        Series := TDominatorSeries(Value);
        if Galaxy.IsDominatorResearchComplete([Series]) or not Galaxy.IsDominatorSeriesUnresolved(Series) then
          Exit(Wrong(WideFormat('series %d is not researched', [Value])));
        case Extra of
          1: Cost := StationServices.SellResearchRemains(Series);
          2: Cost := StationServices.SellResearchEquipment(Series);
          3:
            begin
              Item := StationItem(Human, ObjectId);
              if not (Item is TEquipment) or (Human.Inventory.IndexOf(Item) < 0) or not IsResearchSaleItem(TEquipment(Item)) then
                Exit(Wrong(WideFormat('item %d cannot go to the research', [ObjectId])));
              Cost := StationServices.SellResearchItem(Series, TEquipment(Item));
            end;
        else
          Exit(Wrong(WideFormat('no research sale %d', [Extra])));
        end;
        if Cost <> Money then
          LogGameMessage(gllInfo, 'net', WideFormat('Research sale of %s: %d paid here, %d at the client',
              [UnicodeString(Human.Name), Cost, Money]));
        Text := WideFormat('research sale %d of series %d: %d', [Extra, Value, Cost]);
      end;
    saResearchProgram:
      begin
        if not NeedStation(rstScienceBase) then
          Exit;
        if (Value < Ord(dsBlazer)) or (Value > Ord(dsTerron)) or not ResearchProgramOffered(TDominatorSeries(Value)) then
          Exit(Wrong(WideFormat('the program of series %d is not sold', [Value])));
        if not SamePrice(ResearchProgramCost(TDominatorSeries(Value)), Money, 'the program') or not NeedMoney(Money) then
          Exit;
        BuyResearchProgram(TDominatorSeries(Value), Money);
        Text := WideFormat('the program of series %d bought for %d', [Value, Money]);
      end;
    saNationality:
      begin
        if not NeedStation(rstPirateBase) then
          Exit;
        if (Value < Ord(oiMaloc)) or (Value > Ord(oiGaal)) then
          Exit(Wrong(WideFormat('no race %d', [Value])));
        if not SamePrice(NationalityCost(TOwnerId(Value)), Money, 'the new nationality') or not NeedMoney(Money) then
          Exit;
        if Words = '' then
          Exit(Wrong('no name'));
        ChangeNationality(TOwnerId(Value), Extra, Words, Money);
        Text := WideFormat('a new face: race %d, portrait %d, %s, for %d', [Value, Extra, Words, Money]);
      end;
    saSideChange:
      begin
        if not NeedStation(rstPirateBase) then
          Exit;
        if ((Human.OwnerId = oiPirate) = (Value = 1)) then
          Exit(Wrong('the ranger is on that side already'));
        if not SamePrice(SideChangeCost, Money, 'the change of side') or not NeedMoney(Money) then
          Exit;
        ChangeSide(Money);
        Text := WideFormat('the side changed for %d', [Money]);
      end;
    saPirateNodes:
      begin
        if not NeedStation(rstPirateBase) then
          Exit;
        if Human.DockedTo.NodeReserve <= 0 then
          Exit(Wrong('the base has no nodes'));
        PirateNodeQuote(Count, Cost);
        if not SameThing(Count, Value, 'the batch of nodes') or not SamePrice(Cost, Money, 'the nodes') or not NeedMoney(Money) then
          Exit;
        StationServices.BuyPirateNodes(Count, Cost);
        Text := WideFormat('%d nodes bought for %d', [Count, Cost]);
      end;
    saPirateProgram:
      begin
        if not NeedStation(rstPirateBase) then
          Exit;
        if (Value < Ord(Low(TProgramIndex))) or (Value > Ord(High(TProgramIndex)))
            or (PirateProgramBatchSizes[TProgramIndex(Value)] = 0) then
          Exit(Wrong(WideFormat('the base sells no program %d', [Value])));
        if not SamePrice(PirateProgramCost(TProgramIndex(Value)), Money, 'the program in nodes') then
          Exit;
        if Human.GetAvailableNodeCount(nil) + Human.BaseNodes < Money then
          Exit(Wrong(WideFormat('it costs %d nodes, the ranger has %d', [Money, Human.GetAvailableNodeCount(nil) + Human.BaseNodes])));
        StationServices.BuyPirateProgram(TProgramIndex(Value), Money);
        Text := WideFormat('program %d bought for %d nodes', [Value, Money]);
      end;
    saSubCrack:
      begin
        if not NeedStation(rstPirateBase) then
          Exit;
        if not Human.MayTakeSubCrack then
          Exit(Wrong('the base sells no sub-crack now'));
        Cost := Human.GetSubCrackCost;
        if Value = 1 then
          Cost := Cost div 2;
        if not SamePrice(Cost, Money, 'the sub-crack') then
          Exit;
        BuySubCrack(Money);
        Text := WideFormat('the sub-crack bought for %d', [Money]);
      end;
    saChameleon:
      begin
        if not NeedStation(rstPirateBase) then
          Exit;
        if (Value < Ord(dsBlazer)) or (Value > Ord(dsTerron)) then
          Exit(Wrong(WideFormat('no series %d', [Value])));
        if not SamePrice(ChameleonCost(TDominatorSeries(Value)), Money, 'the chameleon') or not NeedMoney(Money) then
          Exit;
        StationServices.BuyChameleon(TDominatorSeries(Value), Money);
        Text := WideFormat('a chameleon of series %d bought for %d', [Value, Money]);
      end;
    saProgramRewards:
      begin
        if not NeedStation(rstMilitaryBase) then
          Exit;
        if Human.CountProgramRewardStocks <= 0 then
          Exit(Wrong('the ranger has earned no programs'));
        CollectProgramRewards;
        Text := 'the programs earned taken';
      end;
    saWarOperation:
      begin
        if not NeedStation(rstMilitaryBase) then
          Exit;
        if Human.OwnerId = oiPirate then
          Exit(Wrong('the base orders no operation for a pirate'));
        WarOperationCosts(Cost, FailCost);
        if not SamePrice(Cost, Money, 'the operation') or not SamePrice(FailCost, Extra, 'the operation''s fee') or not NeedMoney(Money) then
          Exit;
        Galaxy.RandomState := ObjectId;
        if OrderWarOperation(Money, Extra) <> (Value = 1) then
          LogGameMessage(gllInfo, 'net', WideFormat('The operation of %s went otherwise here (%d at the client)',
              [UnicodeString(Human.Name), Value]));
        Text := WideFormat('a liberation operation ordered (%d)', [Value]);
      end;
    saPromotion:
      begin
        if not NeedStation(rstMilitaryBase) then
          Exit;
        if not PromoteAtMilitaryBase(Item, Extra2, Extra) then
          Exit(Wrong('the ranger has not earned a promotion'));
        if Ord(Human.Rank) <> Value then
          LogGameMessage(gllInfo, 'net', WideFormat('%s promoted to rank %d here, %d at the client',
              [UnicodeString(Human.Name), Ord(Human.Rank), Value]));
        Text := WideFormat('promoted to rank %d', [Ord(Human.Rank)]);
      end;
    saVictoryMedal:
      begin
        if not NeedStation(rstRangerCenter) then
          Exit;
        if not ClaimDominatorVictoryMedal(Series, Medal) then
          Exit(Wrong('no beaten dominator series to reward'));
        if Ord(Series) <> Value then
          LogGameMessage(gllInfo, 'net', WideFormat('The medal of %s is for series %d here, %d at the client',
              [UnicodeString(Human.Name), Ord(Series), Value]));
        Text := WideFormat('a medal for series %d: %s', [Ord(Series), Medal]);
      end;
    saDominionShip:
      begin
        if not NeedStation(rstDominion) then
          Exit;
        Parts := TStringList.Create;
        try
          Parts.Delimiter := ' ';
          Parts.StrictDelimiter := True;
          Parts.DelimitedText := UTF8Encode(Words);
          if (Parts.Count <> Value) or (Value < 1) or (Value > 16) then
            Exit(Wrong(WideFormat('%d parts listed, %d said', [Parts.Count, Value])));
          SetLength(Built, Parts.Count);
          SetLength(Sources, Parts.Count);
          for I := 0 to Parts.Count - 1 do
          begin
            Sources[I] := StrToIntDef(Copy(Parts[I], 1, Pos(':', Parts[I]) - 1), -1);
            Built[I] := ConstructionPart(Sources[I], StrToInt64Def(Copy(Parts[I], Pos(':', Parts[I]) + 1, 20), 0));
            if Built[I] = nil then
              Exit(Wrong(WideFormat('no part %s', [Parts[I]])));
          end;
        finally
          Parts.Free;
        end;
        if not (Built[0] is THull) then
          Exit(Wrong('the ship has no hull'));
        if not SamePrice(DominionShipShopPrice(Built, Sources), Money, 'the shop''s parts') or not NeedMoney(Money) then
          Exit;
        BuildDominionShip(Built, Sources, Money, Partner, Count);
        Text := WideFormat('a ship of %d parts built (shop %d)', [Value, Money]);
      end;
    saDominionImprove:
      begin
        if not NeedStation(rstDominion) then
          Exit;
        Equipment := StationItem(Human, ObjectId);
        if Equipment = nil then
          Exit(Wrong(WideFormat('no item %d', [ObjectId])));
        Cost := DominionImprovementCost(Equipment, Nodes);
        if not SamePrice(Cost, Money, 'the improvement') or not SamePrice(Nodes, Extra, 'the nodes') or not NeedMoney(Money) then
          Exit;
        if Human.GetAvailableNodeCount(nil) < Nodes then
          Exit(Wrong(WideFormat('it takes %d nodes, the ranger has %d', [Nodes, Human.GetAvailableNodeCount(nil)])));
        ImproveAtDominion(Equipment, Cost, Nodes);
        Text := WideFormat('item %d improved for %d and %d nodes', [ObjectId, Money, Extra]);
      end;
    saPirateLicense:
      begin
        if not NeedStation(rstDominion) then
          Exit;
        if not SamePrice(PirateLicenseCost, Money, 'the license') or not NeedMoney(Money) then
          Exit;
        BuyPirateLicense(Money);
        Text := WideFormat('the pirate license for %d', [Money]);
      end;
    saDominionTravel:
      begin
        if ObjectId = 0 then
        begin
          if not NeedStation(rstDominion) then
            Exit;
          Human.QueuedTravelTarget := nil;
          Text := 'the dominion''s jump called off';
        end
        else
        begin
          if not DominionReady(2, 0.5, 45) then
            Exit;
          if (Human.DockedTo.CurrentStar.Battle <> 0) or Human.DockedTo.InHyperspace then
            Exit(Wrong('the dominion cannot jump now'));
          Star := nil;
          for I := 1 to DominionTravelOffers(Travel) do
            if Travel[I].Star.Id = ObjectId then
            begin
              Star := Travel[I].Star;
              Cost := Travel[I].Cost;
            end;
          if Star = nil then
            Exit(Wrong(WideFormat('the dominion does not jump to star %d', [ObjectId])));
          if not SamePrice(Cost, Money, 'the jump') or not NeedMoney(Money) then
            Exit;
          OrderDominionTravel(Star, Money);
          Text := WideFormat('the dominion''s jump to %s for %d', [Star.Name, Money]);
        end;
      end;
    saDominionRelocate, saDominionAssault:
      begin
        if Action = saDominionRelocate then
        begin
          if not DominionReady(3, 1, 150) then
            Exit;
        end
        else
        begin
          if (Value <> Ord(sfCoalition)) and (Value <> Ord(sfDominators)) then
            Exit(Wrong(WideFormat('no assault on faction %d', [Value])));
          if (Value = Ord(sfCoalition)) and not DominionReady(5, 2, 150) then
            Exit;
          if (Value = Ord(sfDominators)) and not DominionReady(6, 3, 150) then
            Exit;
        end;
        Star := nil;
        Stars := TList.Create;
        try
          DominionTargetStars(Action = saDominionAssault, TStarFaction(Max(0, Min(2, Value))), Stars);
          for I := 0 to Stars.Count - 1 do
            if TStar(Stars[I]).Id = ObjectId then
              Star := Stars[I];
        finally
          Stars.Free;
        end;
        if Star = nil then
          Exit(Wrong(WideFormat('the dominion does not go to star %d', [ObjectId])));
        if Action = saDominionRelocate then
          Cost := DominionRelocationCost(Star)
        else
          Cost := DominionAssaultCost(Star);
        if not SamePrice(Cost, Money, 'the order') or not NeedMoney(Money) then
          Exit;
        if Action = saDominionRelocate then
          RelocateDominion(Star, Money)
        else
          OrderDominionAssault(Star, Money);
        Text := WideFormat('the dominion sent to %s for %d', [Star.Name, Money]);
      end;
    saDominionAmbush:
      begin
        if not DominionReady(4, 1.5, 150) then
          Exit;
        Star := DominionAmbushTarget(Count);
        if (Star = nil) or (Star.Id <> ObjectId) then
          Exit(Wrong(WideFormat('no ambush at star %d', [ObjectId])));
        if not SamePrice(DominionAmbushCost(Star), Money, 'the ambush') or not NeedMoney(Money) then
          Exit;
        OrderDominionAmbush(Star, Money);
        Text := WideFormat('an ambush at %s for %d', [Star.Name, Money]);
      end;
    saDominionRaid:
      begin
        if not NeedStation(rstDominion) then
          Exit;
        if DominionStanding(1, 0) <> 0 then
          Exit(Wrong('the ranger''s pirate rank is too low'));
        if not SamePrice(DominionWarOperationCost, Money, 'the raid') or not NeedMoney(Money) then
          Exit;
        Human.DockedTo.RandomState := ObjectId;
        Star := OrderDominionWarOperation(Money, Paths);
        if (Star <> nil) <> (Value = 1) then
          LogGameMessage(gllInfo, 'net', WideFormat('The raid of %s went otherwise here (%d at the client)',
              [UnicodeString(Human.Name), Value]));
        Text := WideFormat('a pirate raid ordered (%d)', [Ord(Star <> nil)]);
      end;
  else
    Exit(Wrong(WideFormat('unknown station action %d', [Action])));
  end;
  NoteNewItems(Human, ClientIds, NewHumanItems(Human, Before));
  Result := True;
end;

procedure WriteQuestResult(Buffer: TBufEC; Human: TPlayer; StartTurn, Days: Integer; Source, Outcome: Byte;
    Completed: Boolean; RelationDelta, Money: Integer; const ExtNames: array of WideString;
    const ExtValues: array of Integer; const Items: array of TItem; ScriptIndex: Integer; ScriptStatus: Byte);
var
  I: Integer;
begin
  Buffer.AddByte(ckMinigameResult);
  Buffer.AddDWord(Human.Id);
  Buffer.AddByte(mgTextQuest);
  WriteLocation(Buffer, Human);
  Buffer.AddInt32(StartTurn);
  Buffer.AddInt32(Days);
  Buffer.AddByte(Source);
  Buffer.AddByte(Outcome);
  Buffer.AddByte(Ord(Completed));
  Buffer.AddInt32(RelationDelta);
  Buffer.AddInt32(Money);
  Buffer.AddWord(Length(ExtNames));
  for I := 0 to High(ExtNames) do
  begin
    Buffer.AddWideStringZ(ExtNames[I]);
    Buffer.AddInt32(ExtValues[I]);
  end;
  Buffer.AddWord(Length(Items));
  for I := 0 to High(Items) do
    Buffer.AddDWord(Items[I].Id);
  if Source = qsScript then
  begin
    Buffer.AddInt32(ScriptIndex);
    Buffer.AddByte(ScriptStatus);
  end;
end;

procedure WriteBattleResult(Buffer: TBufEC; Human: TPlayer; Source: Byte; MapId, Difficulty, Mode: Integer;
    const Statistics: TPlanetBattleStatistics; Money: Integer; const Items: array of TItem);
var
  I: Integer;
begin
  Buffer.AddByte(ckMinigameResult);
  Buffer.AddDWord(Human.Id);
  Buffer.AddByte(mgPlanetBattle);
  WriteLocation(Buffer, Human);
  Buffer.AddByte(Source);
  Buffer.AddInt32(MapId);
  Buffer.AddInt32(Difficulty);
  Buffer.AddInt32(Mode);
  Buffer.AddInt32(Statistics.SignedTimeMs);
  Buffer.AddInt32(Statistics.RobotsBuilt);
  Buffer.AddInt32(Statistics.RobotsDestroyed);
  Buffer.AddInt32(Statistics.TurretsBuilt);
  Buffer.AddInt32(Statistics.TurretsDestroyed);
  Buffer.AddInt32(Statistics.BuildingsDestroyed);
  Buffer.AddInt32(Money);
  Buffer.AddWord(Length(Items));
  for I := 0 to High(Items) do
    Buffer.AddDWord(Items[I].Id);
end;

function BattleModeName(Mode: Integer): UnicodeString;
begin
  case Mode of
    2: Result := 'lost';
    3: Result := 'won';
    4: Result := 'cancelled';
    RobotBattleFailed: Result := 'did not take place (the battle engine failed)';
  else
    Result := WideFormat('ended with %d', [Mode]);
  end;
end;

// ckMinigameResult, mgPlanetBattle, pbTerron: the client's Terron battle, repeated for Human with
// the star map's routine: the record, the Terron's destruction after a win or the landing closed
// otherwise, and the takeoff, which the client's next orders confirm. Not while another human's
// win has already doomed the Terron.
function TerronBattleResult(Human: TPlayer; MapId, Mode: Integer; const Statistics: TPlanetBattleStatistics;
    out Text: UnicodeString): Boolean;
begin
  Result := False;
  if (TerronShip = nil) or (Human.DockedTo <> TerronShip) then
  begin
    Text := 'the ranger is not docked with the Terron';
    Exit;
  end;
  if (FindRobotMapById(MapId) < 0) or not RobotMapDefinitions[FindRobotMapById(MapId)].Terron then
  begin
    Text := WideFormat('no Terron battle map %d', [MapId]);
    Exit;
  end;
  if not ((Mode in [2..4]) or (Mode = RobotBattleFailed)) then
  begin
    Text := WideFormat('a Terron battle %s', [BattleModeName(Mode)]);
    Exit;
  end;
  if TerronShip.DestroyQueued then
  begin
    // Another human won it meanwhile: nothing to record, the ranger still has to leave.
    Human.OrderTakeoff;
    Text := 'the Terron has been beaten already; the ranger takes off';
    Exit(True);
  end;
  FinishTerronPlanetBattle(MapId, Mode, Statistics);
  Text := WideFormat('the Terron battle on map %d: %s, %d s, robots %d/%d, turrets %d/%d, buildings %d; the ranger takes off',
      [MapId, BattleModeName(Mode), Abs(Statistics.SignedTimeMs) div 1000, Statistics.RobotsBuilt,
      Statistics.RobotsDestroyed, Statistics.TurretsBuilt, Statistics.TurretsDestroyed, Statistics.BuildingsDestroyed]);
  Result := True;
end;

// A script's request for a minigame waits for Human.
function WaitsFor(Human: TPlayer; Asked: TObject; Script: TScript): Boolean;
begin
  Result := (Script <> nil) and ((Asked = Human) or ((Asked = nil) and (Script.CoopOwner = Human)));
end;

// ckMinigameResult, mgPlanetBattle, pbScript (checklist p6-owner): the battle a script of Human's
// asked for (StartRobots) in the host's day, played on the client. Its request waits in the host's
// queue meanwhile (the snapshots carry it to the client); the script resumes here with
// GRobotStatus (2 won, 3 failed) as Human, the active player while a command applies. What its
// sequel asks for: a take-off is ordered for Human (SF_ExtremalTakeOff), a further planetary battle
// waits in the queue for the client, and so do text quests and arcades; videos are not carried yet.
function ScriptBattleResult(Human: TPlayer; MapId, ScriptIndex, Mode: Integer; const Statistics: TPlanetBattleStatistics;
    out Text: UnicodeString): Boolean;
var
  Script: TScript;
  Request: PScriptPBRequest;
  I, Status, Quests, Arcades, Videos: Integer;
begin
  Result := False;
  if ScriptIndex < 0 then
  begin
    Text := WideFormat('no script %d', [ScriptIndex]);
    Exit;
  end;
  Script := nil;
  if ScriptIndex < Galaxy.Scripts.Count then
    Script := Galaxy.Scripts[ScriptIndex];
  Request := nil;
  // The battle waits for Human: the request's human (a script's owner, or the client whose
  // dialogue asked for it), or, from a save without them, the script's owner.
  for I := 0 to QueuedPlanetaryBattles.Count - 1 do
    if (PScriptPBRequest(QueuedPlanetaryBattles[I]).Script = Script)
        and ((PScriptPBRequest(QueuedPlanetaryBattles[I]).CoopHuman = Human)
            or ((PScriptPBRequest(QueuedPlanetaryBattles[I]).CoopHuman = nil) and (Script.CoopOwner = Human))) then
    begin
      Request := QueuedPlanetaryBattles[I];
      Break;
    end;
  // Scripts ended since the client's day (p12-dialog-script): the first battle waiting for Human, the one
  // its copy played.
  if Request = nil then
    for I := 0 to QueuedPlanetaryBattles.Count - 1 do
      if WaitsFor(Human, PScriptPBRequest(QueuedPlanetaryBattles[I]).CoopHuman, PScriptPBRequest(QueuedPlanetaryBattles[I]).Script) then
      begin
        Request := QueuedPlanetaryBattles[I];
        Script := Request.Script;
        ScriptIndex := Galaxy.Scripts.IndexOf(Script);
        Break;
      end;
  if Request = nil then
  begin
    Text := WideFormat('script %d has no planetary battle waiting for the ranger', [ScriptIndex]);
    Exit;
  end;
  if (MapId >= 0) and (RobotMapIdByFile(Request.MapName) <> MapId) then
  begin
    Text := WideFormat('script %d (%s) waits for a battle on %s, not on map %d',
        [ScriptIndex, Script.ScriptFileName, Request.MapName, MapId]);
    Exit;
  end;
  if not ((Mode in [2..4]) or (Mode = RobotBattleFailed)) then
  begin
    Text := WideFormat('a script''s battle %s', [BattleModeName(Mode)]);
    Exit;
  end;
  if Mode = RobotBattleFailed then
  begin
    Text := WideFormat('the planetary battle of script %d (%s) on %s %s; it waits for the ranger again',
        [ScriptIndex, Script.ScriptFileName, Request.MapName, BattleModeName(Mode)]);
    Exit(True);
  end;
  if Mode = 3 then
    Status := 2
  else
    Status := 3;
  Text := WideFormat('the planetary battle of script %d (%s) on %s: %s, %d s, robots %d/%d, turrets %d/%d, buildings %d; GRobotStatus %d',
      [ScriptIndex, Script.ScriptFileName, Request.MapName, BattleModeName(Mode), Abs(Statistics.SignedTimeMs) div 1000,
      Statistics.RobotsBuilt, Statistics.RobotsDestroyed, Statistics.TurretsBuilt, Statistics.TurretsDestroyed,
      Statistics.BuildingsDestroyed, Status]);
  Quests := QueuedTextQuests.Count;
  Arcades := QueuedArcadeBattles.Count;
  Videos := QueuedVideos.Count;
  LastScriptBattleStatus := Status;
  CompleteScriptPlanetaryBattle(Request, Status);
  // The host's own screens do not resume another human's script.
  ResumingScript := nil;
  // A text quest the sequel asks for waits for the ranger and goes with the next snapshot.
  if QueuedTextQuests.Count > Quests then
    Text := Text + WideFormat('; it asks for %d text quests', [QueuedTextQuests.Count - Quests]);
  if QueuedArcadeBattles.Count > Arcades then
    Text := Text + WideFormat('; it asks for %d arcades', [QueuedArcadeBattles.Count - Arcades]);
  if QueuedVideos.Count > Videos then
    Text := Text + WideFormat('; not carried to the client: %d videos', [QueuedVideos.Count - Videos]);
  Result := True;
end;

// ckMinigameResult, mgPlanetBattle: the client's planetary battle, repeated for Human with the
// routine the government screen uses. Like a quest's, the result always applies; the money and
// the reward are the host's (the reward comes from the global random).
function BattleResult(Human: TPlayer; Buffer: TBufEC; out Text: UnicodeString): Boolean;
var
  Source: Byte;
  MapId, Difficulty, Mode, Money, HostMoney, Count, I: Integer;
  Statistics: TPlanetBattleStatistics;
  ClientIds, Before: TItemIds;
  Note: UnicodeString;
begin
  Result := False;
  Text := ReadLocation(Buffer, Human);
  Source := Buffer.GetByte;
  MapId := Buffer.GetInt32;
  Difficulty := Buffer.GetInt32;
  Mode := Buffer.GetInt32;
  Statistics.SignedTimeMs := Buffer.GetInt32;
  Statistics.RobotsBuilt := Buffer.GetInt32;
  Statistics.RobotsDestroyed := Buffer.GetInt32;
  Statistics.TurretsBuilt := Buffer.GetInt32;
  Statistics.TurretsDestroyed := Buffer.GetInt32;
  Statistics.BuildingsDestroyed := Buffer.GetInt32;
  Money := Buffer.GetInt32;
  Count := Buffer.GetWord;
  SetLength(ClientIds, Count);
  for I := 0 to Count - 1 do
    ClientIds[I] := Buffer.GetUInt32;
  if Text <> '' then
    Exit;
  if Source = pbTerron then
    Exit(TerronBattleResult(Human, MapId, Mode, Statistics, Text));
  if Source = pbScript then
    Exit(ScriptBattleResult(Human, MapId, Difficulty, Mode, Statistics, Text));
  if not Human.IsOnPlanet then
  begin
    Text := 'the ranger is not on a planet';
    Exit;
  end;
  if Source <> pbGovernment then
  begin
    Text := WideFormat('planetary battle kind %d', [Source]);
    Exit;
  end;
  if (FindRobotMapById(MapId) < 0) or RobotMapDefinitions[FindRobotMapById(MapId)].Terron then
  begin
    Text := WideFormat('no government battle map %d', [MapId]);
    Exit;
  end;
  if not (Difficulty in [1..3]) or not ((Mode in [2..4]) or (Mode = RobotBattleFailed)) then
  begin
    Text := WideFormat('a battle of difficulty %d %s', [Difficulty, BattleModeName(Mode)]);
    Exit;
  end;
  if Mode = RobotBattleFailed then
  begin
    // Nothing to repeat; as a result, it still lets the client's screen go on (ResultTurn).
    Text := WideFormat('the planetary battle on map %d at %s %s, difficulty %d',
        [MapId, LocationName(Human), BattleModeName(Mode), Difficulty]);
    Exit(True);
  end;
  Before := HumanItemIds(Human);
  FinishGovernmentPlanetBattle(MapId, Difficulty, Mode, Statistics, HostMoney);
  NoteNewItems(Human, ClientIds, NewHumanItems(Human, Before));
  Note := '';
  if HostMoney <> Money then
    Note := WideFormat(' (%d at the client)', [Money]);
  Text := WideFormat('the planetary battle on map %d at %s: %s, difficulty %d, %d s, robots %d/%d, turrets %d/%d, buildings %d, money %d%s',
      [MapId, LocationName(Human), BattleModeName(Mode), Difficulty, Abs(Statistics.SignedTimeMs) div 1000,
      Statistics.RobotsBuilt, Statistics.RobotsDestroyed, Statistics.TurretsBuilt, Statistics.TurretsDestroyed,
      Statistics.BuildingsDestroyed, HostMoney, Note]);
  Result := True;
end;

{ The arcade }

function HumanItemById(Human: TPlayer; Id: Cardinal; out List: TList): TItem;
var
  I: Integer;
begin
  Result := nil;
  List := Human.Inventory;
  for I := 0 to Human.Inventory.Count - 1 do
    if TItem(Human.Inventory[I]).Id = Id then
      Exit(TItem(Human.Inventory[I]));
  List := Human.Artefacts;
  for I := 0 to Human.Artefacts.Count - 1 do
    if TItem(Human.Artefacts[I]).Id = Id then
      Exit(TItem(Human.Artefacts[I]));
  List := nil;
end;

function StackUnits(Item: TItem): Integer;
begin
  if Item is TCountableItem then
    Result := TCountableItem(Item).StackCount
  else
    Result := -1;
end;

function NoteArcadeStart(Human: TPlayer): TArcadeStart;
var
  I: Integer;
  List: TList;
  Good: TGoodsIndex;
begin
  Result.Ids := HumanItemIds(Human);
  SetLength(Result.Units, Length(Result.Ids));
  for I := 0 to High(Result.Ids) do
    Result.Units[I] := StackUnits(HumanItemById(Human, Result.Ids[I], List));
  for Good := Low(TGoodsIndex) to High(TGoodsIndex) do
    Result.Goods[Good] := Human.CargoGoods[Good];
  Result.HoleKills := Human.BlackHoleKillCount;
  Result.HyperspaceKills := Human.HyperspaceKillCount;
  Result.RankPoints := Human.RankPoints;
end;

procedure WriteArcadeResult(Buffer: TBufEC; Human: TPlayer; const Start: TArcadeStart; ScriptIndex: Integer;
    Status: Integer);
var
  I, J: Integer;
  Now, Gone, Changed: TItemIds;
  New: TItemArray;
  Item: TItem;
  List: TList;
  Found: Boolean;
  Good: TGoodsIndex;
  Goods: array of TGoodsIndex;
  Saved: TBufEC;
begin
  Now := HumanItemIds(Human);
  Gone := nil;
  Changed := nil;
  for I := 0 to High(Start.Ids) do
  begin
    Item := HumanItemById(Human, Start.Ids[I], List);
    if Item = nil then
      Insert(Start.Ids[I], Gone, Length(Gone))
    else if StackUnits(Item) <> Start.Units[I] then
      Insert(Start.Ids[I], Changed, Length(Changed));
  end;
  New := nil;
  for I := 0 to High(Now) do
  begin
    Found := False;
    for J := 0 to High(Start.Ids) do
      if Start.Ids[J] = Now[I] then
        Found := True;
    if Found then
      Continue;
    Item := HumanItemById(Human, Now[I], List);
    // A tranclucator is a ship too; the arcade gives none.
    if (Item = nil) or (Item is TArtefactTranclucator) then
      LogGameMessage(gllWarning, 'net', WideFormat('Item %d from the arcade is not carried', [Now[I]]))
    else
      Insert(Item, New, Length(New));
  end;
  Goods := nil;
  for Good := Low(TGoodsIndex) to High(TGoodsIndex) do
    if (Human.CargoGoods[Good].Count <> Start.Goods[Good].Count)
        or (Human.CargoGoods[Good].TotalCost <> Start.Goods[Good].TotalCost) then
      Insert(Good, Goods, Length(Goods));
  Buffer.AddByte(ckMinigameResult);
  Buffer.AddDWord(Human.Id);
  Buffer.AddByte(mgArcade);
  // A lost arcade (TPlayer.CapsuleDue) sends hull 0: the host leaves 1 point and the capsule due.
  if Human.CapsuleDue then
    Buffer.AddInt32(0)
  else
    Buffer.AddInt32(Human.GetHull.HullPoints);
  Buffer.AddWord(Length(Gone));
  for I := 0 to High(Gone) do
    Buffer.AddDWord(Gone[I]);
  Buffer.AddWord(Length(Changed));
  for I := 0 to High(Changed) do
  begin
    Buffer.AddDWord(Changed[I]);
    Buffer.AddInt32(StackUnits(HumanItemById(Human, Changed[I], List)));
  end;
  Buffer.AddWord(Length(New));
  Saved := TBufEC.Create;
  try
    for I := 0 to High(New) do
    begin
      Saved.Clear;
      New[I].SaveToBuffer(Saved);
      Buffer.AddByte(Ord(Human.Artefacts.IndexOf(New[I]) >= 0));
      Buffer.AddDWord(New[I].Id);
      Buffer.AddByte(Ord(New[I].ItemType));
      Buffer.AddInt32(Saved.DataSize);
      if Saved.DataSize > 0 then
        Buffer.AddBytes(Saved.Data, Saved.DataSize);
    end;
  finally
    Saved.Free;
  end;
  Buffer.AddByte(Length(Goods));
  for I := 0 to High(Goods) do
  begin
    Buffer.AddByte(Goods[I]);
    Buffer.AddInt32(Integer(Human.CargoGoods[Goods[I]].Count) - Integer(Start.Goods[Goods[I]].Count));
    Buffer.AddInt32(Integer(Human.CargoGoods[Goods[I]].TotalCost) - Integer(Start.Goods[Goods[I]].TotalCost));
  end;
  Buffer.AddInt32(ScriptIndex);
  Buffer.AddByte(Status);
  Buffer.AddInt32(Human.BlackHoleKillCount - Start.HoleKills);
  Buffer.AddInt32(Human.HyperspaceKillCount - Start.HyperspaceKills);
  Buffer.AddInt32(Integer(Human.RankPoints) - Start.RankPoints);
  // Keller's talk followed his defeat: its steps come next (CoopSession.CoopArcadeFinished).
  Buffer.AddByte(Ord(ArcadeKellerTalked));
  ArcadeKellerTalked := False;
end;

// The arcade of script ScriptIndex that waits for Human is over with Status: the script resumes
// as Human's (a script's owner, or the client whose dialogue asked for it), as the arcade screen
// resumes it in single play.
function ScriptArcadeResult(Human: TPlayer; ScriptIndex, Status: Integer): UnicodeString;
var
  I, Quests, Arcades, Battles: Integer;
  Script: TScript;
  Request: PScriptABRequest;
begin
  if ScriptIndex < 0 then
    Exit(WideFormat('; no script %d', [ScriptIndex]));
  Script := nil;
  if ScriptIndex < Galaxy.Scripts.Count then
    Script := Galaxy.Scripts[ScriptIndex];
  Request := nil;
  for I := 0 to QueuedArcadeBattles.Count - 1 do
    if (PScriptABRequest(QueuedArcadeBattles[I]).Script = Script)
        and ((PScriptABRequest(QueuedArcadeBattles[I]).CoopHuman = Human)
            or ((PScriptABRequest(QueuedArcadeBattles[I]).CoopHuman = nil) and (Script.CoopOwner = Human))) then
    begin
      Request := QueuedArcadeBattles[I];
      Break;
    end;
  // As in ScriptBattleResult.
  if Request = nil then
    for I := 0 to QueuedArcadeBattles.Count - 1 do
      if WaitsFor(Human, PScriptABRequest(QueuedArcadeBattles[I]).CoopHuman, PScriptABRequest(QueuedArcadeBattles[I]).Script) then
      begin
        Request := QueuedArcadeBattles[I];
        Script := Request.Script;
        ScriptIndex := Galaxy.Scripts.IndexOf(Script);
        Break;
      end;
  if Request = nil then
    Exit(WideFormat('; script %d has no arcade waiting for the ranger', [ScriptIndex]));
  Result := WideFormat('; the arcade of script %d (%s) on %s, its GABStatus %d', [ScriptIndex, Script.ScriptFileName,
      Request.MapName, Status]);
  Quests := QueuedTextQuests.Count;
  Arcades := QueuedArcadeBattles.Count;
  Battles := QueuedPlanetaryBattles.Count;
  CompleteScriptArcadeBattle(Request, Status);
  // The host's own screens do not resume another human's script.
  ResumingScript := nil;
  // What the sequel asks for waits for the ranger and goes with the next snapshot.
  if (QueuedTextQuests.Count > Quests) or (QueuedArcadeBattles.Count > Arcades - 1) or (QueuedPlanetaryBattles.Count > Battles) then
    Result := Result + WideFormat('; it asks for %d text quests, %d arcades and %d planetary battles more',
        [QueuedTextQuests.Count - Quests, QueuedArcadeBattles.Count - Arcades + 1, QueuedPlanetaryBattles.Count - Battles]);
end;

// ckMinigameResult, mgArcade: what the client's arcade changed on Human's ship. The loot is the
// client's (DECISIONS.md): the new items are made again from their saved form with the host's ids.
function ArcadeResult(Human: TPlayer; Buffer: TBufEC; out Text: UnicodeString): Boolean;
var
  Hull, Count, I, Units, Size, Gone, Changed, Missing: Integer;
  Id, ClientId: Cardinal;
  Item: TItem;
  List: TList;
  ToArtefacts: Boolean;
  ItemType: Byte;
  Saved: TBufEC;
  ClientIds: TItemIds;
  HostItems: TItemArray;
  Good: Byte;
  GoodsText: UnicodeString;
  DeltaCount, DeltaCost, ScriptIndex, Status: Integer;
  HoleKills, HyperspaceKills, RankPoints: Integer;
begin
  Result := False;
  Hull := Buffer.GetInt32;
  Gone := 0;
  Changed := 0;
  Missing := 0;
  if Human.GetHull = nil then
  begin
    Text := 'the ranger has no hull';
    Exit;
  end;
  Human.CoopHoleArcadeDay := 0;
  // The ranger may have been shot down meanwhile (its connection was lost in the arcade and the ship
  // left the hole): its capsule has nothing to do with this arcade's end (p12-capsule-again).
  if IsHumanInCapsule(Human) then
    LogGameMessage(gllInfo, 'capsule', WideFormat('%s is in its capsule already: hull %d of the arcade not taken',
        [Human.Name, Hull]))
  else
    Human.GetHull.HullPoints := Max(1, Min(Hull, Human.GetHull.Weight));
  if (Hull <= 0) and CoopCapsulesEnabled and not IsHumanInCapsule(Human) then
  begin
    Human.CapsuleDue := True;
    LogGameMessage(gllInfo, 'capsule', WideFormat('%s lost the arcade: rescue capsule once out in a star', [Human.Name]));
  end;
  Count := Buffer.GetWord;
  for I := 0 to Count - 1 do
  begin
    Id := HostItemId(Human, Buffer.GetUInt32);
    Item := HumanItemById(Human, Id, List);
    if (Item = nil) or (Item is THull) then
    begin
      Inc(Missing);
      Continue;
    end;
    List.Remove(Item);
    Item.Free;
    Inc(Gone);
  end;
  Count := Buffer.GetWord;
  for I := 0 to Count - 1 do
  begin
    Id := HostItemId(Human, Buffer.GetUInt32);
    Units := Buffer.GetInt32;
    Item := HumanItemById(Human, Id, List);
    if (Item is TCountableItem) and (Units > 0) then
    begin
      TCountableItem(Item).StackCount := Units;
      Inc(Changed);
    end
    else
      Inc(Missing);
  end;
  Count := Buffer.GetWord;
  SetLength(ClientIds, Count);
  SetLength(HostItems, 0);
  Saved := TBufEC.Create;
  try
    for I := 0 to Count - 1 do
    begin
      ToArtefacts := Buffer.GetByte <> 0;
      ClientId := Buffer.GetUInt32;
      ItemType := Buffer.GetByte;
      Size := Buffer.GetInt32;
      if (Size < 0) or (Size > Buffer.DataSize - Buffer.Position) then
      begin
        Text := WideFormat('item %d of %d bytes, %d left', [ClientId, Size, Buffer.DataSize - Buffer.Position]);
        Exit;
      end;
      Saved.Clear;
      Saved.SetSize(Size);
      if Size > 0 then
        Buffer.ReadBytes(Saved.Data, Size);
      Saved.SetPosition(0);
      // As TEquipment.Clone: the item as saved, with an id of the host's.
      Id := Galaxy.NextItemId;
      Item := CreateItemByType(MigrateSavedItemType(ItemType));
      LoadedSaveVersion := CurrentSaveVersion;
      Item.LoadFromBuffer(Saved, Galaxy);
      Item.ResolveLoadedReferences(Galaxy);
      Item.Id := Id;
      Galaxy.NextItemId := Id + 1;
      if Item is TEquipment then
        TEquipment(Item).EquippedFlag := 0;
      if ToArtefacts then
        Human.Artefacts.Add(Item)
      else
        Human.Inventory.Add(Item);
      ClientIds[Length(HostItems)] := ClientId;
      SetLength(HostItems, Length(HostItems) + 1);
      HostItems[High(HostItems)] := Item;
    end;
  finally
    Saved.Free;
  end;
  SetLength(ClientIds, Length(HostItems));
  GoodsText := '';
  Count := Buffer.GetByte;
  for I := 0 to Count - 1 do
  begin
    Good := Buffer.GetByte;
    DeltaCount := Buffer.GetInt32;
    DeltaCost := Buffer.GetInt32;
    if Good > High(TGoodsIndex) then
      Continue;
    Human.CargoGoods[Good].Count := Max(0, Integer(Human.CargoGoods[Good].Count) + DeltaCount);
    Human.CargoGoods[Good].TotalCost := Max(0, Integer(Human.CargoGoods[Good].TotalCost) + DeltaCost);
    if DeltaCount >= 0 then
      GoodsText := GoodsText + WideFormat(' %s +%d', [UnicodeString(GoodsMarket[Good].TradeName), DeltaCount])
    else
      GoodsText := GoodsText + WideFormat(' %s %d', [UnicodeString(GoodsMarket[Good].TradeName), DeltaCount]);
  end;
  Human.RefreshDerivedStats(True);
  NoteNewItems(Human, ClientIds, HostItems);
  Text := WideFormat('the arcade: hull %d, %d items new, %d gone, %d stacks changed', [Human.GetHull.HullPoints,
      Length(HostItems), Gone, Changed]);
  if Missing > 0 then
    Text := Text + WideFormat(', %d not found', [Missing]);
  if GoodsText <> '' then
    Text := Text + ', goods' + GoodsText;
  ScriptIndex := Buffer.GetInt32;
  Status := Buffer.GetByte;
  HoleKills := Buffer.GetInt32;
  HyperspaceKills := Buffer.GetInt32;
  RankPoints := Buffer.GetInt32;
  if Buffer.GetByte <> 0 then
  begin
    KellerTalkHuman := Human;
    Text := Text + ', Keller''s talk follows';
  end;
  Inc(Human.BlackHoleKillCount, Max(0, HoleKills));
  Inc(Human.HyperspaceKillCount, Max(0, HyperspaceKills));
  if RankPoints > 0 then
    Human.AddRankPoints(Min(RankPoints, High(Word)));
  if HoleKills + HyperspaceKills > 0 then
    Text := Text + WideFormat(', %d kills', [HoleKills + HyperspaceKills]);
  if ScriptIndex >= 0 then
    Text := Text + ScriptArcadeResult(Human, ScriptIndex, Status);
  Result := True;
end;

{ Deadlines held during a minigame (checklist p5-conflicts) }

type
  THeldDeadlines = record
    Id: Cardinal;   // the human's ship
    Days: Integer;  // the days its deadlines were moved on
  end;

var
  HeldDeadlines: array of THeldDeadlines;

function HeldDeadlineIndex(Human: TPlayer; Add: Boolean): Integer;
var
  I: Integer;
begin
  for I := 0 to High(HeldDeadlines) do
    if HeldDeadlines[I].Id = Human.Id then
      Exit(I);
  Result := -1;
  if not Add then
    Exit;
  Result := Length(HeldDeadlines);
  SetLength(HeldDeadlines, Result + 1);
  HeldDeadlines[Result].Id := Human.Id;
  HeldDeadlines[Result].Days := 0;
end;

// A quest that fails when its day comes (TRanger.ProcessQuestTimersAndOutcomes). The defence
// quests end well on their day, so holding them would only keep the ranger at them longer.
function DeadlineBurns(Quest: PQuest): Boolean;
begin
  Result := (Quest.QuestType in [qtSendLetter, qtKillShip, qtPlanetQuest]) and not Quest.Successful;
end;

function MoveBurningDeadlines(Human: TPlayer; Days: Integer): Integer;
var
  I: Integer;
  Quest: PQuest;
begin
  Result := 0;
  for I := 0 to Human.Quests.Count - 1 do
  begin
    Quest := Human.Quests[I];
    if DeadlineBurns(Quest) then
    begin
      Inc(Quest.DeadlineTurn, Days);
      Inc(Result);
    end;
  end;
end;

procedure HoldMinigameDeadlines(Human: TPlayer);
var
  Index, Count: Integer;
begin
  if Human.InHyperspace then
    Exit;
  Index := HeldDeadlineIndex(Human, True);
  Count := MoveBurningDeadlines(Human, 1);
  Inc(HeldDeadlines[Index].Days);
  if Count > 0 then
    LogGameMessage(gllInfo, 'net', WideFormat('%s: %d deadlines held on day %d (%d days so far)',
        [Human.Name, Count, Galaxy.CurrentTurn, HeldDeadlines[Index].Days]));
end;

// A text quest's result: its own Days count as in single play, where its steps run the galaxy's
// days, so as many of the days held are given back. The rest are days the galaxy went on while
// the ranger was busy beyond the quest's own time.
function TakeBackHeldDays(Human: TPlayer; Days: Integer): Integer;
var
  Index: Integer;
begin
  Result := 0;
  Index := HeldDeadlineIndex(Human, False);
  if Index < 0 then
    Exit;
  Result := Max(0, Min(Days, HeldDeadlines[Index].Days));
  if Result = 0 then
    Exit;
  MoveBurningDeadlines(Human, -Result);
  Dec(HeldDeadlines[Index].Days, Result);
end;

procedure ForgetHeldDeadlines;
begin
  HeldDeadlines := nil;
end;

function EndMinigameDeadlines(Human: TPlayer): Integer;
var
  Index, I: Integer;
  Burning: Boolean;
  Text: WideString;
begin
  Result := 0;
  Index := HeldDeadlineIndex(Human, False);
  if Index < 0 then
    Exit;
  Result := HeldDeadlines[Index].Days;
  Delete(HeldDeadlines, Index, 1);
  if Result <= 0 then
    Exit;
  Burning := False;
  for I := 0 to Human.Quests.Count - 1 do
    if DeadlineBurns(Human.Quests[I]) then
      Burning := True;
  if not Burning then
    Exit;
  Text := LocalizedText('Coop.DeadlinesHeld');
  ReplaceTextToken(Text, '<Days>', WideString(IntToStr(Result)), TextHighlightColorTag);
  AddOrUpdatePlayerBubbleFor(Human, pmGalaxyNews, Galaxy.CurrentTurn, Text, '');
end;

function QuestSourceName(Source: Byte): UnicodeString;
begin
  case Source of
    qsGovernment: Result := 'the government''s quest';
    qsPrison: Result := 'the prison quest';
    qsScript: Result := 'a script''s quest';
  else
    Result := WideFormat('quest kind %d', [Source]);
  end;
end;

function QuestOutcomeName(Outcome: Byte): UnicodeString;
begin
  case Outcome of
    qoLeft: Result := 'left';
    qoSuccess: Result := 'success';
    qoFailure: Result := 'failure';
    qoDeath: Result := 'death';
  else
    Result := WideFormat('outcome %d', [Outcome]);
  end;
end;

// ckMinigameResult: what the client's text quest changed, repeated for Human. A minigame result
// always applies (DECISIONS.md, minigame conflict rules): the ranger was landed on the planet
// all along, whoever owns it now. The days the quest took and the galaxy did not run meanwhile
// become Human's time debt: it sits them out, and gives orders again on the day the quest ended.
function MinigameResult(Human: TPlayer; Buffer: TBufEC; out Text: UnicodeString): Boolean;
var
  Minigame, Source, Outcome: Byte;
  StartTurn, Days, RelationDelta, Money, Count, I, Debt, Held: Integer;
  Completed, Found: Boolean;
  ExtNames: array of WideString;
  ExtValues: array of Integer;
  ClientIds, Before: TItemIds;
  Variable: TVarEC;
  Done: UnicodeString;
  ScriptIndex, Quests, Arcades, Battles: Integer;
  ScriptStatus: Byte;
  Script: TScript;
  Request: PQueuedTextQuest;
begin
  Result := False;
  Minigame := Buffer.GetByte;
  if Minigame = mgPlanetBattle then
    Exit(BattleResult(Human, Buffer, Text));
  if Minigame = mgArcade then
    Exit(ArcadeResult(Human, Buffer, Text));
  if Minigame <> mgTextQuest then
  begin
    Text := WideFormat('unknown minigame %d', [Minigame]);
    Exit;
  end;
  Text := ReadLocation(Buffer, Human);
  StartTurn := Buffer.GetInt32;
  Days := Buffer.GetInt32;
  Source := Buffer.GetByte;
  Outcome := Buffer.GetByte;
  Completed := Buffer.GetByte <> 0;
  RelationDelta := Buffer.GetInt32;
  Money := Buffer.GetInt32;
  Count := Buffer.GetWord;
  SetLength(ExtNames, Count);
  SetLength(ExtValues, Count);
  for I := 0 to Count - 1 do
  begin
    ExtNames[I] := Buffer.ReadWideString;
    ExtValues[I] := Buffer.GetInt32;
  end;
  Count := Buffer.GetWord;
  SetLength(ClientIds, Count);
  for I := 0 to Count - 1 do
    ClientIds[I] := Buffer.GetUInt32;
  ScriptIndex := -1;
  ScriptStatus := 0;
  if Source = qsScript then
  begin
    ScriptIndex := Buffer.GetInt32;
    ScriptStatus := Buffer.GetByte;
  end;
  if Text <> '' then
    Exit;
  // A script's quest: the request of Human's that waits in the host's queue for that script (the
  // host's day or its repeat of the client's dialogue queued it).
  Script := nil;
  Request := nil;
  if Source = qsScript then
  begin
    if ScriptIndex < -1 then
    begin
      Text := WideFormat('a script''s quest for script %d', [ScriptIndex]);
      Exit;
    end;
    if not (ScriptStatus in [Ord(sqsNone), Ord(sqsSuccess), Ord(sqsFailure)]) then
    begin
      Text := WideFormat('a script''s quest ended with GQuestStatus %d', [ScriptStatus]);
      Exit;
    end;
    if (ScriptIndex >= 0) and (ScriptIndex < Galaxy.Scripts.Count) then
      Script := Galaxy.Scripts[ScriptIndex];
    for I := 0 to QueuedTextQuests.Count - 1 do
      if (PQueuedTextQuest(QueuedTextQuests[I]).Script = Script)
          and ((PQueuedTextQuest(QueuedTextQuests[I]).CoopHuman = Human)
              or ((PQueuedTextQuest(QueuedTextQuests[I]).CoopHuman = nil) and (Script <> nil)
                  and (Script.CoopOwner = Human))) then
      begin
        Request := QueuedTextQuests[I];
        Break;
      end;
    // As in ScriptBattleResult.
    if (Request = nil) and (ScriptIndex >= 0) then
      for I := 0 to QueuedTextQuests.Count - 1 do
        if WaitsFor(Human, PQueuedTextQuest(QueuedTextQuests[I]).CoopHuman, PQueuedTextQuest(QueuedTextQuests[I]).Script) then
        begin
          Request := QueuedTextQuests[I];
          Script := Request.Script;
          ScriptIndex := Galaxy.Scripts.IndexOf(Script);
          Break;
        end;
  end;
  if (StartTurn > Galaxy.CurrentTurn) or (Days < 0) or (Days > 100000) then
  begin
    Text := WideFormat('a quest of %d days begun on day %d, the host is on day %d', [Days, StartTurn, Galaxy.CurrentTurn]);
    Exit;
  end;
  Before := HumanItemIds(Human);
  Human.SetMoney(Integer(Min(Int64(MaxInt), Max(Int64(0), Int64(Human.Money) + Money))));
  for I := 0 to High(ExtNames) do
  begin
    // As the quest screen's ExportExternalParameters: the quest's script's own variable first.
    Variable := nil;
    if Script <> nil then
      Variable := Script.InitCode.LocalVar.GetVarNE(ExtNames[I]);
    if Variable = nil then
      Variable := SharedScriptVariables.GetVarNE(ExtNames[I]);
    if (Variable <> nil) and (Variable.RealVType = vkInt) then
      Variable.SetInt(ExtValues[I]);
  end;
  Done := '';
  Found := True;
  case Source of
    qsGovernment:
      case Outcome of
        qoSuccess:
          begin
            Found := FinishPlanetQuestSuccess(Completed, RelationDelta);
            if not Found then
              Done := ', the ranger has no quest at this planet';
          end;
        qoFailure:
          begin
            Found := FinishPlanetQuestFailure;
            if not Found then
              Done := ', the ranger has no quest at this planet';
          end;
      end;
    qsPrison:
      // A served term is the government's to end (gaLeavePrison).
      if (Outcome = qoFailure) and Human.InPrison then
        FinishPrisonQuestFailure;
    qsScript:
      if Request = nil then
        Done := WideFormat(', no quest of script %d waits for the ranger', [ScriptIndex])
      else if ScriptStatus = Ord(sqsNone) then
        Done := ', the quest waits for the ranger again'
      else
      begin
        Quests := QueuedTextQuests.Count;
        Arcades := QueuedArcadeBattles.Count;
        Battles := QueuedPlanetaryBattles.Count;
        CompleteScriptTextQuest(Request, TScriptQuestStatus(ScriptStatus));
        // The host's own screens do not resume another human's script.
        ResumingScript := nil;
        if Script <> nil then
          Done := WideFormat(', script %d (%s) resumed with GQuestStatus %d', [ScriptIndex,
              Script.ScriptFileName, ScriptStatus])
        else
          Done := ', the quest was no script''s';
        // What the sequel asks for waits for the ranger and goes with the next snapshot.
        if (QueuedTextQuests.Count > Quests - 1) or (QueuedPlanetaryBattles.Count > Battles) then
          Done := Done + WideFormat('; it asks for %d text quests and %d planetary battles more',
              [QueuedTextQuests.Count - Quests + 1, QueuedPlanetaryBattles.Count - Battles]);
        if QueuedArcadeBattles.Count > Arcades then
          Done := Done + WideFormat('; it asks for %d arcades', [QueuedArcadeBattles.Count - Arcades]);
      end;
  end;
  if Outcome = qoDeath then
    Done := ', a death (an older client: co-op sends a failure after the medical centre)';
  if not Found and (Source = qsGovernment) and (Outcome in [qoSuccess, qoFailure]) then
    Inc(QuestResultsWithoutQuest);
  // The deadlines held while the ranger was parked, less the quest's own days (p5-conflicts).
  Held := TakeBackHeldDays(Human, Days);
  if Held > 0 then
    Done := Done + WideFormat(', %d held deadline days given back for the quest''s own', [Held]);
  Human.ProcessQuestTimersAndOutcomes;
  Debt := StartTurn + Days - Galaxy.CurrentTurn;
  if Debt > Human.TimeDebt then
  begin
    Human.TimeDebt := Debt;
    Human.TimeDebtFresh := False;
  end;
  NoteNewItems(Human, ClientIds, NewHumanItems(Human, Before));
  Text := WideFormat('%s at %s: %s, %d days from day %d, money %d, %d script variables, time debt %d%s',
      [QuestSourceName(Source), LocationName(Human), QuestOutcomeName(Outcome), Days, StartTurn, Money,
      Length(ExtNames), Human.TimeDebt, Done]);
  Result := True;
end;

function DialogTrace(Human: TPlayer; Buffer: TBufEC; out Text: UnicodeString): Boolean; forward;

// The command Kind (its ship id read) for Human, the active player.
function ApplyCommandKind(Human: TPlayer; Kind: Byte; Buffer: TBufEC; out Text: UnicodeString): Boolean;
var
  Good, Flags: Byte;
  Id, ItemId: Cardinal;
  Count, UnitPrice, Price: Integer;
  Key, Note: WideString;
  Buy, Repair, InSpace: Boolean;
  Reason: Integer;
  World: Boolean;
begin
  Result := False;
  case Kind of
    ckBuyGoods, ckSellGoods:
      begin
        Buy := Kind = ckBuyGoods;
        Text := ReadLocation(Buffer, Human);
        Good := Buffer.GetByte;
        Count := Buffer.GetInt32;
        UnitPrice := Buffer.GetInt32;
        ItemId := Buffer.GetUInt32;
        if (Text = '') and (ItemId <> 0) then
        begin
          if Buy then
            Text := 'goods are bought into the ranger''s own hold'
          else
            Result := SellGoodsFromShip(Human, ItemId, Good, Count, UnitPrice, Text);
          Exit;
        end;
        InSpace := (Text = '') and not Human.IsOnPlanet and (Human.DockedTo = nil);
        if InSpace then
          Text := CheckShipTrade(Human, Buy, Good, Count);
        if Text = '' then
          Text := CheckGoodsTrade(Human, Buy, Good, Count, UnitPrice);
        if Text <> '' then
          Exit;
        if InSpace then
          TradeWithTalkShip(Human, Buy, Good, Count);
        if Buy then
          Human.BuyGoodsFromLocation(Good, Count)
        else
          Human.SellGoodsToLocation(Good, Count);
        if Buy then
          Text := 'bought'
        else
          Text := 'sold';
        Text := WideFormat('%s %d of %s at %s for %d each', [Text, Count,
            UnicodeString(GoodsMarket[Good].TradeName), LocationName(Human), UnitPrice]);
        Result := True;
      end;
    ckPriceNote:
      begin
        Key := Buffer.ReadWideString;
        Note := Buffer.ReadWideString;
        AddOrUpdatePlayerBubbleFor(Human, pmUserNote, Galaxy.CurrentTurn, Note, Key);
        Text := 'price note ' + UnicodeString(Key);
        Result := True;
      end;
    ckBuyEquipment:
      begin
        Text := ReadLocation(Buffer, Human);
        ItemId := Buffer.GetUInt32;
        Price := Buffer.GetInt32;
        if Text = '' then
          Result := BuyEquipment(Human, ItemId, Price, Text);
      end;
    ckSellItem:
      begin
        Text := ReadLocation(Buffer, Human);
        ItemId := Buffer.GetUInt32;
        Count := Buffer.GetInt32;
        Price := Buffer.GetInt32;
        Flags := Buffer.GetByte;
        if Text = '' then
          Result := SellItem(Human, ItemId, Count, Price, Flags, Text);
      end;
    ckRepairHull, ckRefuel:
      begin
        Repair := Kind = ckRepairHull;
        Text := ReadLocation(Buffer, Human);
        Price := Buffer.GetInt32;
        if Text = '' then
          Result := HangarService(Human, Repair, Price, Text);
        if not Result and (Text = '') then
          Text := 'the ranger has no money';
      end;
    ckStoreTranclucator:
      begin
        Id := Buffer.GetUInt32;
        ItemId := Buffer.GetUInt32;
        Result := StoreTranclucator(Human, Id, ItemId, Text);
      end;
    ckShipLayout:
      Result := ApplyShipLayout(Human, Buffer, Text);
    ckRepairItems:
      Result := RepairItems(Human, Buffer, Text);
    ckBuyFuel, ckBuyMissiles:
      Result := BuyFuelOrMissiles(Human, Kind = ckBuyMissiles, Buffer, Text);
    ckTrainSkill:
      begin
        Good := Buffer.GetByte;
        Result := TrainSkill(Human, Buffer.GetUInt32, Good, Text);
      end;
    ckPlanetLoot:
      begin
        Id := Buffer.GetUInt32;
        ItemId := Buffer.GetUInt32;
        Result := PlanetLoot(Human, Id, ItemId, Text);
      end;
    ckItemAction:
      Result := ItemAction(Human, Buffer, Text);
    ckGovernment:
      Result := GovernmentAction(Human, Buffer, Text);
    ckEquipmentSet:
      begin
        Good := Buffer.GetByte;
        Flags := Buffer.GetByte;
        Result := SetEquipmentConfiguration(Human, Good, Flags, Text);
      end;
    ckDialog:
      Result := DialogTrace(Human, Buffer, Text);
    ckStation:
      Result := StationAction(Human, Buffer, Text);
    ckMinigameResult:
      Result := MinigameResult(Human, Buffer, Text);
    ckCapsuleCall:
      begin
        Result := Human.CallRescueNow;
        if Result then
          Text := 'the rescue service called'
        else
          Text := 'no rescue capsule to call for';
      end;
    ckGameEnd:
      begin
        Reason := Buffer.GetInt32;
        World := Buffer.GetBoolean;
        CoopApplyEnding(Human, Reason, World);
        Result := True;
        // A world's ending: the session sends the galaxy to the clients and shows it on the host's
        // screen once it is at rest (CoopSession.Tick).
        if World then
          Text := WideFormat('the game ends for every human: ending %d', [Reason])
        else
          Text := WideFormat('the human leaves the game: ending %d', [Reason]);
      end;
    ckHailAnswer:
      begin
        Id := Buffer.GetUInt32;
        Good := Buffer.GetByte;
        Flags := Buffer.GetByte;
        Result := CoopAnswerHail(Human, Id, Good, Flags, Text);
      end;
  else
    raise Exception.CreateFmt('unknown command %d', [Kind]);
  end;
end;

// A command that a client's screen sent while a dialogue step ran, repeated inside that
// dialogue (CoopDialogs).
function ApplyEmbeddedCommand(Human: TPlayer; Command: TBufEC; out Text: UnicodeString): Boolean;
var
  Kind: Byte;
  Id: Cardinal;
begin
  Kind := Command.GetByte;
  Id := Command.GetUInt32;
  if Id <> Human.Id then
    raise Exception.CreateFmt('command for ship %d, the human is %d', [Id, Human.Id]);
  if Kind = ckDialog then
    raise Exception.Create('a dialogue inside a dialogue');
  Result := ApplyCommandKind(Human, Kind, Command, Text);
end;

// ckDialog: the steps of script code that a screen of the client ran. Waits while a dialog is
// open over the host's screen: its own screen may be inside script code then.
function DialogTrace(Human: TPlayer; Buffer: TBufEC; out Text: UnicodeString): Boolean;
var
  KellerHeld: Boolean;
  Before: TItemIds;
  ClientIds: TItemIds;
  I, Count: Integer;
begin
  Result := False;
  Text := ReadLocation(Buffer, Human);
  if Text <> '' then
    Exit;
  if ShopGridBusy then
    raise ECommandLater.Create('a dialog is open over the host''s screen');
  // A talk is repeated on the host's own talk screen: not while the host talks itself.
  if (Buffer.GetByteAt(Buffer.Position) = dscTalk) and Assigned(TalkScreenBusy) and TalkScreenBusy then
    raise ECommandLater.Create('the host''s talk screen is open');
  // Keller's talk of the host's own arcade uses the same flag as a client's (KellerFinishRequested).
  if KellerArcadeShip <> nil then
    raise ECommandLater.Create('the host fights Keller in its arcade');
  KellerFinishRequested := False;
  Before := HumanItemIds(Human);
  // Keller's talk in the client's arcade: the client met him in hyperspace, in his black hole, as
  // his script's dialogue asks (ShipInNormalSpace). In single play no day passes in the arcade;
  // here the host has played days since, and Keller may be out.
  KellerHeld := (KellerTalkHuman = Human) and (KellerShip <> nil) and not KellerShip.InHyperspace;
  if KellerTalkHuman = Human then
    KellerTalkHuman := nil;
  if KellerHeld then
    KellerShip.InHyperspace := True;
  try
    Result := ReplayDialogTrace(Human, Buffer, ApplyEmbeddedCommand, Text);
    if KellerHeld and (KellerShip <> nil) then
      KellerShip.InHyperspace := False;
    KellerHeld := False;
    // Keller's talk after his defeat in the client's arcade asked to finish him (KellerKill):
    // there the arcade breaks him up (ab_Hit), here no arcade runs.
    if Result and KellerFinishRequested and (KellerShip <> nil) then
    begin
      if TalkShip = KellerShip then
        TalkShip := nil;
      Inc(Human.DominatorKillsByType[ktBoss]);
      KellerShip.ScriptItemsAct(satOnDeath, nil, nil, 0);
      KellerShip.Free;
      Text := Text + '; Keller destroyed';
      LogGameMessage(gllInfo, 'net', WideFormat('Keller destroyed by %s in its arcade', [Human.Name]));
    end;
  finally
    if KellerHeld and (KellerShip <> nil) then
      KellerShip.InHyperspace := False;
    KellerFinishRequested := False;
  end;
  if not Result then
    Exit;
  Count := Buffer.GetWord;
  SetLength(ClientIds, Count);
  for I := 0 to Count - 1 do
    ClientIds[I] := Buffer.GetUInt32;
  NoteNewItems(Human, ClientIds, NewHumanItems(Human, Before));
end;

function KellerTalkPendingHuman: TPlayer;
begin
  Result := KellerTalkHuman;
end;

function ApplyHumanCommand(Human: TPlayer; Buffer: TBufEC; out Text: UnicodeString; out Later: Boolean): Boolean;
var
  Kind: Byte;
  Id: Cardinal;
  Active: TPlayer;
begin
  Result := False;
  Later := False;
  Active := GetPlayer;
  HostPlayer := Active;
  try
    Kind := Buffer.GetByte;
    Id := Buffer.GetUInt32;
    if Id <> Human.Id then
      raise Exception.CreateFmt('command for ship %d, the human is %d', [Id, Human.Id]);
    // Every command is made as the active player, as the client made it: the planet's events,
    // the scripts, the achievements and the anti-tamper checks ask GetPlayer.
    SetActivePlayer(Human);
    // The client's own profile gets the achievements of what its human did; the host's does not.
    LocalAchievementsSuspended := True;
    try
      Result := ApplyCommandKind(Human, Kind, Buffer, Text);
    finally
      LocalAchievementsSuspended := False;
      SetActivePlayer(Active);
    end;
  except
    on E: ECommandLater do
    begin
      Text := UnicodeString(E.Message);
      Later := True;
      Result := False;
    end;
    on E: Exception do
    begin
      Text := UnicodeString(E.Message);
      Result := False;
    end;
  end;
end;

end.
