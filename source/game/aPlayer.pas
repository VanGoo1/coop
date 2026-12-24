unit aPlayer;

{$I GameOptions.inc}

interface

uses
  aConst,
  Achievements,
  Classes,
  EC_BlockPar,
  EC_Buf,
  EC_Struct,
  aGalaxy,
  aItem,
  aMyFunction,
  aPlanet,
  aRanger,
  aRuins,
  aShip,
  aGalaxyStruct;

type

  TJournalRecord = class;

  TPlayer = class;

  PointerToTStorageEntry = ^TStorageEntry;

  TPlanetBattleHistoryEntry = packed record
    MapId: Integer;
    Statistics: TPlanetBattleStatistics;
    ResultCode: Integer;
    CompletionMode: Integer;
    DateTurn: Integer;
  end;

  TStorageEntry = packed record
    LocationOwner: TObject;
    SlotIndex: Integer;
    Item: TItem;
  end;

  PStorageEntry = PointerToTStorageEntry;

  TEquipmentConfiguration = packed record
    EquipmentIds: array[0..11] of Cardinal;
    ArtefactIds: array[0..31] of Cardinal;
  end;

  TJournalRecord = class(TObjectEx)
    DateTurn: Integer;
    Text: WideString;
    constructor Create;
    destructor Destroy; override;
    procedure SaveToBuffer(Buffer: TBufEC);
    procedure LoadFromBuffer(Buffer: TBufEC);
  end;

  TStorageHeaderColumns = record
    Size: Integer;
    Cost: Integer;
  end;

  TStorageHeaderColumnTable = array[1..2] of TStorageHeaderColumns;

  TStorageDividerLengthTable = array[1..2] of Integer;

  TProbeSummaryColumns = record
    Heading: Integer;
    Size: Integer;
    Exploration: Integer;
    Condition: Integer;
    Status: Integer;
  end;

  TProbeSummaryColumnTable = array[1..2] of TProbeSummaryColumns;

  TStorageItemColumns = record
    Heading: Integer;
    Size: Integer;
    Cost: Integer;
  end;

  TStorageItemColumnTable = array[1..2] of TStorageItemColumns;

  // A hail the human answers after the day (CoopHails).
  TCoopHail = record
    Kind: Byte;          // TTalkKind: tkMoneyDemand, tkGoodsDemand, tkTruceOffer, tkAttack; or CoopScriptTalk
    ShipId: Cardinal;    // the ship that hailed
    TargetId: Cardinal;  // tkAttack: the ship to attack together, else 0
    Amount: Integer;     // tkMoneyDemand: the money asked, tkTruceOffer: the money offered
    Day: Integer;        // Galaxy.CurrentTurn when it hailed
    // CoopScriptTalk only (checklist p10-scripttalk): a dialogue a script started in the day.
    Script: WideString;    // the script's file name
    Dialog: WideString;    // the dialogue's name in it
    DestroyShip: Boolean;  // the script destroyed the ship after its talk: done once it is over
  end;

  // Constellations' ids.
  TCoopSectors = set of Byte;

  TPlayer = class(TRanger)
    InPrison: Boolean;
    TalkLocked: Boolean;
    ScanLocked: Boolean;
    HyperspaceKillCount: Integer;
    BlackHoleKillCount: Integer;
    DominatorKillsByType: array[TKlingType] of Integer;
    ScriptShipBindings: TList;
    QuestTargetKillShip: TShip;
    QuestTargetDefendShip: TShip;
    QuestTargetDefendStar: TStar;
    StorageEntries: TList;
    DebtAmount: Integer;
    DebtDueTurn: Integer;
    DebtDefaultCount: Integer;
    DepositAmount: Integer;
    DepositStartTurn: Integer;
    DepositDayCount: Integer;
    DepositInterestRate: Single;
    MedicalPolicyTicks: Integer;
    PirateLicenseTicks: Integer;
    PirateLicenseCash: Integer;
    PendingPirateLicenseCash: Integer;
    QueuedTravelTarget: TStar;
    StationServiceLastUseTurns: array[TCoalitionProject] of Integer;
    StatusEffectSourceNames: array[TCaptainHealthEffect] of WideString;
    DiseaseImmunity: Byte;
    ProgramRewardStocks: array[TProgramIndex] of Integer;
    LastDominatorProgramRewardTurn: Integer;
    DestroyedDominatorHullMass: Integer;
    Satellites: TObjectList;
    PlanetBattleHistory: array of TPlanetBattleHistoryEntry;
    PlanetBattles: Integer;
    LastPlanetBattleTurn: Integer;
    DeclinePlanetBattleOffers: Boolean;
    DiseaseContractionCount: Word;
    StimulantPurchaseCount: Word;
    PrisonStaysCompleted: Word;
    SatelliteTilesExplored: Integer;
    NationalityChangeCount: Integer;
    SideChangeCount: Integer;
    SelectedEquipmentConfiguration: Integer;
    EquipmentConfigurations: array[0..9] of TEquipmentConfiguration;
    PiratePartners: TList;
    UnresolvedFlagsDA8: array[0..5] of Boolean;
    JournalRecords: TObjectList;
    NewsEntries: TList;
    PendingDockDialogue: Byte;
    NoJump: Boolean;
    PirateClanReal: Boolean;
    AchievementStats: TAchievementStats;
    ExperienceByDominators: Integer;
    ExperienceByPirates: Integer;
    ExperienceByNormals: Integer;
    ExperienceByTraderCareer: Integer;
    RuinsMode: Byte;
    RuinsProxy: TShip;
    RuinsSavedDockedTo: TShip;
    RuinsSavedPlanet: TPlanet;
    RuinsStatusText: WideString;
    AwardedAchievementKeys: TBlockParEC;
    BombKillsThisTurn: Integer;
    ChameleonLogic: array[TDominatorSeries] of Byte;
    // Co-op: per-human state that the original kept in globals (aRanger, aGalaxy), so
    // GetPlayer can switch between humans without losing anyone's state. The save still
    // stores them once, for the active player (aGalaxy SaveToBuffer/LoadFromBuffer).
    FollowTarget: TShip;                 // was PendingPlayerFollowTarget
    AutomaticControl: Boolean;           // was PlayerAutomaticControl
    EquipmentBrokenThisTurn: Boolean;    // was PlayerEquipmentBrokenThisTurn
    // Co-op host (p10-stops), not saved: as above, until the auto-pause has seen it (the next day's
    // preparation clears the flag above).
    CoopBrokenNoted: Boolean;
    OldQuests: TList;                    // was PlayerOldQuests, of PPlayerOldQuest, owned
    TurnsSinceLastRequest: Cardinal;     // was TurnsSinceLastRequestToPlayer
    TurnsSinceLastShipMessage: Cardinal; // was TurnsSinceLastShipMessage
    DialogueRequestCount: Byte;          // was PlayerDialogueRequestCount
    // Co-op hot-seat (checklist p1-hotseat, step D): days of text quests this human played
    // while another human could act. The galaxy does not run them during the quest; the
    // human sits them out afterwards, one per day, starting after the day of the quest
    // (TimeDebtFresh). Saved for every human in the co-op block.
    TimeDebt: Integer;
    TimeDebtFresh: Boolean;
    // Co-op hot-seat (checklist p2-jump): the ship went into hyperspace (a jump or a hole) on
    // the last day while another human was active. It gets one turn anyway, to watch its
    // departure and see the hyperspace screen or the hole's arcade battle, as the active
    // human would (TGalaxy.IsHumanBusy, CoopHotSeat.HotSeatPassTurn).
    CoopEnteredHyperspace: Boolean;
    // The scripts of an arrival through hyperspace (RunGlobalScriptsForContext, 3) have not
    // run: the hyperspace screen runs them a day before the landing, but only for a human who
    // is still active then. Done when the human next gets the turn. Both saved.
    CoopArrivalScriptsDue: Boolean;
    // Co-op rescue capsule (DECISIONS.md 2026-12-07): the day the ship was destroyed, 0 while it
    // flies. A human in its capsule stays where it died, cannot be hit, targeted or moved; it
    // gets its turns (the star map's capsule panel) until the rescue service comes. Saved.
    CapsuleDay: Integer;
    // The ranger called the rescue service now (the capsule panel's button): it comes at the end
    // of this day, for twice the fee. Saved with CapsuleDay.
    CapsuleCalled: Boolean;
    // Lost an arcade (a black hole's or a script's): the ranger flies on with 1 hull point and
    // goes into its capsule at the end of the first day it is in a star's space (not landed,
    // docked or in hyperspace): at the hole's exit star. Saved, after CapsuleDay.
    CapsuleDue: Boolean;
    // Co-op (DECISIONS.md 2026-12-07, step 3): the teammate that took this ranger's capsule on
    // board, nil if none. The capsule goes along with it (TGalaxy.MoveCarriedCapsules) and lands
    // where it lands or docks. Saved, after CapsuleDue.
    CapsuleCarrier: TPlayer;
    // Co-op (DECISIONS.md 2026-12-08): this human's values of the per-human scripts' global
    // variables (a TVarArrayEC, aScript.SwitchPerHumanScriptVariables) while another human's are
    // in SharedScriptVariables; nil until needed.
    CoopScriptVars: TObject;
    // Not saved: InHyperspace when the day's computation began (TGalaxy.NoteHyperspaceEntries).
    CoopInHyperspaceAtDayStart: Boolean;
    // Not saved, a network host's: the day this client's ranger went into a black hole whose arcade
    // it has not begun yet (TGalaxy.NoteHyperspaceEntries; p12-parked-hole), 0 if none.
    CoopHoleArcadeDay: Integer;
    // Co-op (DECISIONS.md 2026-12-08, CoopEndings): the human chose an ending of its own (PC_final's
    // scene) and left the game, which goes on for the others; CoopEndReason is its EndGame number.
    // Busy for good (TGalaxy.IsHumanBusy). Saved at the end of the co-op block.
    CoopEnded: Boolean;
    CoopEndReason: Integer;
    // Co-op (DECISIONS.md 2026-12-15, checklist p8-nohost): ships that hailed this network guest's
    // human during the host's day (a demand, a truce offer, a joint attack) and wait for its answer
    // (CoopHails). Saved at the end of the co-op block; dropped when the next day starts.
    CoopHails: array of TCoopHail;
    // Co-op (checklist p9-continue): the player id (a guest's profile's, CoopPlayerId of
    // CoopSession) of whoever played this human last; a loaded save's room seats that player on it
    // again. Saved at the end of the co-op block; '' nobody yet.
    CoopPlayerId: UnicodeString;
    // Co-op (checklist p13-maps): the sectors open on this human's galaxy map (TConstellation.VisibleTo);
    // used when the galaxy has several humans.
    CoopSectors: TCoopSectors;
    procedure ClearOldQuests;
    procedure SaveToBuffer(Buffer: TBufEC); override;
    procedure LoadFromBuffer(Buffer: TBufEC; Galaxy: TGalaxy); override;
    procedure ResolveLoadedReferences(Galaxy: TGalaxy); override;
    procedure SaveToBlock(Block: TBlockParEC); override;
    procedure LoadFromBlock(Block: TBlockParEC); override;
    procedure NextDay; override;
    function CalculateSpeed: Integer; override;
    procedure RefreshCurrentStanding; override;
    constructor Create;
    destructor Destroy; override;
    procedure InitializePlayerAtPlanet(Planet: TPlanet; InitialMoney: Integer; CharacterPreset: Integer);
    procedure ApplyCharacterPreset(Planet: TPlanet; InitialMoney: Integer; CharacterPreset: Integer);
    // Co-op rescue capsule (DECISIONS.md 2026-12-07): the destroyed ship becomes a capsule where
    // it died. Its cargo and the items not installed float away; the installed equipment stays,
    // badly damaged, and so do the artefacts.
    procedure EnterRescueCapsule;
    // The rescue service tows the ranger's wreck to the nearest planet of its race (any coalition
    // planet if there is none), for a share of its money; the hull keeps a tenth of its points.
    procedure RescueFromCapsule;
    // The ranger leaves its capsule on Planet (landed) or at Station (docked) in Star, its hull
    // patched as by the rescue service.
    procedure LandFromCapsule(Star: TStar; Planet: TPlanet; Station: TShip);
    // Carrier, a teammate near the capsule that ordered its ship to it, takes it on board.
    procedure BoardCapsule(Carrier: TPlayer);
    // The carrier lands or docks: the ranger lands there too and pays it CoopCapsuleCarryFeePercent
    // of its money.
    procedure DeliverCapsule;
    // The capsule goes on with its carrier: into its star, at its place (not in hyperspace).
    procedure FollowCapsuleCarrier;
    // What the ranger would pay the teammate carrying its capsule if it were set down now.
    function CapsuleCarryFee: Integer;
    // The fee the rescue service takes now, called (Called) or when its days are over.
    function CapsuleRescueFee(Called: Boolean): Integer;
    // The capsule panel's "call now": False when there is no capsule or it was called already.
    function CallRescueNow: Boolean;
    // Days until the rescue service comes by itself (0: at the end of this day).
    function CapsuleDaysLeft: Integer;
    // The day being computed ends with the rescue (TGalaxy.PayTimeDebts).
    function RescueDue: Boolean;
    function ComputeDepositAccruedValue: Integer;
    procedure RechargeTransmitters;
    procedure ApplyBioArtefactHealthEffects;
    function MayTakeSubCrack: Boolean;
    function GetSubCrackCost: Integer;
    function GetPirateServiceDiscount: TPercent;
    function CountProgramRewardStocks: Integer;
    function TryAwardDominatorPrograms(Victim: TShip): Boolean;
    function FindProfitableTradeRoute(
        Nearby: Boolean;
        Seed: Cardinal;
        var PurchasePlanet: TPlanet;
        var SalePlanet: TPlanet;
        var Good: Byte;
        GoodsMask: TItemTypeMask
    ): Boolean;
    function HasDeployedSatellites: Boolean;
    function HasSatelliteOnPlanet(Planet: TPlanet): Boolean;
    function GetStorageColumnHeaderText: WideString;
    function GetStorageDividerText: WideString;
    function BuildDeployedSatelliteSummary(var LineCount: Integer): WideString;
    function GetSatelliteExplorationTurns(Satellite: TSatellite): Integer;
    function CanAccessSurfaceLootItem(Item: TItem): Boolean;
    procedure ReportIdleSatellites(Star: TStar);
    function CanAccessHoldGoods(Good: Byte): Boolean;
    function CanAccessStoredItem(Item: TItem): Boolean;
    function CountStoredItemUnits(Location: TObject; ItemType: TItemType): Integer;
    procedure RepairDuplicateStorageSlots(Location: TObject);
    function FindNextStorageSlot(Location: TObject): Integer;
    function GetStorageSlotExtent(Location: TObject): Integer;
    function FindStorageIndexByLocationAndSlot(Location: TObject; Slot: Integer): Integer;
    function FindStorageGoodsByLocationAndType(Location: TObject; Good: Byte): Integer;
    function FindMergeableStorageItemByLocation(Location: TObject; Item: TCountableItem): Integer;
    procedure ShiftStorageSlotsAtOrAfter(Location: TObject; Slot: Integer);
    procedure CloseVacantStorageSlot(Location: TObject; Slot: Integer);
    function HasAccessibleStorageAt(Location: TObject): Boolean;
    function CountPartnersInNormalSpace: Byte;
    function GetShipRatingComparison(Ship: TShip): Byte;
    function GetShipRankComparison(Ship: TShip): Byte;
    function GetShipPirateRankComparison(Ship: TShip): Byte;
    function GetShipStrengthComparison(Ship: TShip): Byte;
    function BuildTranclucatorStorageSummary(var LineCount: Integer): WideString;
    function CompareStorageEntries(Left: PStorageEntry; Right: PStorageEntry): Integer;
    procedure SortStorageEntries;
    procedure RefreshStorageBubbles;
    procedure BuildStorageBubbles;
    function SelectPlanetBattleMap: Integer;
    procedure SaveEquipmentConfiguration(Index: Integer);
    procedure ApplyEquipmentConfiguration(Index: Integer);
    function HasEquipmentConfiguration(Index: Integer): Boolean;
    function GetAvailableNodeCount(Carrier: TShip): Integer;
    procedure ConsumeAvailableNodes(Count: Integer; Carrier: TShip);
    function GetMaxPiratePartners: Integer;
    function GetMaxDominionShips: Integer;
    procedure AddJournalRecord(Text: WideString);
    procedure DeleteJournalRecord(Index: Integer);
    procedure ClearJournal;
    function ExportJournal: WideString;
    procedure SortNewsEntries;
    procedure TrimNewsEntries(KeepCount: Integer);
    function ExportNews: WideString;
    procedure MergeGalaxyNews;
    procedure RefreshNewsAtLocation;
    procedure CreateRuinsProxy;
    procedure EnterRuinsMode(Mode: Integer);
    procedure CloseRuinsModeScreen;
    procedure ExitRuinsMode;
    function CanSelectShipTarget(Ship: TShip): Boolean;
    function CanScanShip(Ship: TShip): Boolean;
  end;

var

  ArcadeKellerDefeats: Integer;

  ArcadeKellerReward: TObject;

  // Co-op: the original kept this address XOR-masked with $B1CD15D3 against memory
  // editors. Stored plainly so snapshots and a future player list can use it.
  CurrentPlayer: TPlayer = nil;

  // Co-op (checklist p2-film): the human whose star is being simulated after the orders, when
  // that is not the active player's star; nil otherwise. See FilmHuman.
  CoopFilmHuman: TPlayer = nil;

  StorageHeaderColumns: TStorageHeaderColumnTable = ((Size: 300; Cost: 380), (Size: 400; Cost: 490));

  StorageDividerLengths: TStorageDividerLengthTable = (76, 98);

  ProbeSummaryColumns: TProbeSummaryColumnTable = (
      (Heading: 190; Size: 160; Exploration: 220; Condition: 280; Status: 295),
      (Heading: 250; Size: 200; Exploration: 280; Condition: 370; Status: 390)
  );

  TranclucatorSummaryWidths: TStorageDividerLengthTable = (180, 240);

  StorageItemColumns: TStorageItemColumnTable = ((Heading: 190; Size: 300; Cost: 380), (Heading: 250; Size: 400; Cost: 490));

// The local/active human player (the original's only player). Co-op (checklist p6-owner): while a
// script owned by another human runs its code on this thread, that human (Globals'
// CoopScriptPlayer).
function GetPlayer: TPlayer;

// Co-op (checklist p2-film): the human the star being simulated is filmed for: its camera,
// radar range and combat flag. The active player, except while another human's star runs
// its day (TGalaxy.RunDeferredHumanStars). With one human always GetPlayer.
function FilmHuman: TPlayer;

// Co-op (checklist p6-ratings): the human a text made on this thread is for: <Player> in the
// localized texts (aConst) names it, else the active player. EnterTextHuman returns what
// LeaveTextHuman must be given back; nil or an AI ship changes nothing.
function TextHuman: TPlayer;
function EnterTextHuman(Human: TObject): TObject;
procedure LeaveTextHuman(Saved: TObject);

// Makes Player the local/active one and registers it as a human of Galaxy.
procedure SetPlayer(Player: TPlayer; Galaxy: TGalaxy);

// Co-op hot-seat: makes another human of the current galaxy the active player. Only the
// active-player pointer changes; per-human state lives in TPlayer. PlayerStar (the star
// simulated in detail) is not moved here: that is phase 2.
procedure SetActivePlayer(Player: TPlayer);

// Co-op: True if Ship is one of the human rangers of the current galaxy. Use it where the
// original asks "GetPlayer = Ship", unless the code really means the local player only.
function IsHumanPlayer(Ship: TObject): Boolean;

// Co-op: the human rangers of the current galaxy in join order, the active one included
// (Galaxy.HumanPlayers). Loop over them where the original reads GetPlayer to mean "the
// human" in world logic: with one human the loop visits exactly GetPlayer.
function HumanPlayerCount: Integer;
function HumanPlayerAt(Index: Integer): TPlayer;

// Co-op: some human has Ship as the target of a "defend this ship" / "kill this ship" quest
// (TPlayer.QuestTargetDefendShip / QuestTargetKillShip).
function IsHumanDefendTarget(Ship: TObject): Boolean;
function IsHumanKillTarget(Ship: TObject): Boolean;

// Co-op (checklist p5-conflicts): Ship is a human that its own computer reports in a minigame
// (a text quest, a planetary battle, the arcade) for the day being computed. The host sets the
// list before each day (CoopSession); it stays empty elsewhere. Such a human is treated as the
// original treats the player in its text quest: its docked days do not grow and it still counts
// for its star's control.
function IsHumanInMinigame(Ship: TObject): Boolean;
// Co-op host (p12-parked-hole): Ship is a client's ranger inside a black hole whose arcade is played on the
// client now, or is about to open there. It stays in the hole until the arcade is over: the days that go by
// meanwhile do not fly it out, where it would be shot at with nobody at its controls.
function IsHumanHeldInHole(Ship: TObject): Boolean;

const
  // How many days a hole's arcade that the client has not begun yet holds its ranger (its film of
  // the day it went in may still run there).
  CoopHoleArcadeWaitDays = 5;

var
  CoopMinigameHumanIds: array of Cardinal = nil;
  CoopHoleHumanIds: array of Cardinal = nil;
  // Co-op host (p10-screens, CoopSession): the planets and stations (CoopPlaceKey) whose market and
  // equipment shop stand still in the day computed: a guest is there with a copy of an older day and
  // trades by the prices and items it sees.
  CoopHeldPlaces: array of Cardinal = nil;
  // Co-op host (p10-screens): the command being repeated was made on a copy of an older day.
  CoopFromOlderDay: Boolean = False;

// Where Human is landed or docked: the planet's id, or the station's with CoopStationPlace set; 0 in
// space, in hyperspace and docked with the Terron (its battle starts from the star map).
function CoopPlaceKey(Human: TPlayer): Cardinal;
// The planet or station Place is one of CoopHeldPlaces.
function CoopPlaceHeld(Place: TObject): Boolean;

// Co-op rescue capsule (DECISIONS.md 2026-12-07): with more than one human a destroyed human
// ship becomes a rescue capsule instead of ending the game. Single play keeps the original.
function CoopCapsulesEnabled: Boolean;
// Ship is a human that dies into a capsule (not the original end of the game).
function IsHumanCapsuleCandidate(Ship: TObject): Boolean;
// Ship is a human sitting in its rescue capsule (TPlayer.CapsuleDay).
function IsHumanInCapsule(Ship: TObject): Boolean;
// Ship is a capsule out in space, not on a teammate's board: drawn as a pod, can be picked up.
function IsCapsuleInSpace(Ship: TObject): Boolean;
// The capsules Human carries on board.
function CountCarriedCapsules(Human: TObject): Integer;

const
  // Days the rescue service takes to reach a capsule, and the share of money it charges: the
  // defaults of a game's rules (TGalaxy.CoopCapsule*, the lobby room's; checklist p9-settings).
  CoopCapsuleRescueDays = 10;
  CoopCapsuleRescueFeePercent = 15;
  // Calling the rescue service at once (the capsule panel) costs this many times the fee.
  CoopCapsuleCallFeeFactor = 2;
  // The ranges the lobby room offers.
  CoopCapsuleMinDays = 1;
  CoopCapsuleMaxDays = 30;
  CoopCapsuleMaxFeePercent = 50;
  CoopCapsuleMinCallFactor = 1;
  CoopCapsuleMaxCallFactor = 5;

var
  // The rescue capsule's rules of the next new galaxy on this copy (the lobby room sets them).
  CoopNewCapsuleDays: Integer = CoopCapsuleRescueDays;
  CoopNewCapsuleFeePercent: Integer = CoopCapsuleRescueFeePercent;
  CoopNewCapsuleCallFactor: Integer = CoopCapsuleCallFeeFactor;

function ValidCoopCapsuleRules(Days, FeePercent, CallFactor: Integer): Boolean;

const
  // A teammate takes a capsule on board at the end of a day it is this close to it (after it
  // ordered its ship there), and gets this share of the rescued ranger's money on delivery.
  CoopCapsulePickupRange = 150;
  CoopCapsuleCarryFeePercent = 5;
  // The wreck: its installed equipment's condition (percent, random in the range) and the hull's
  // points the rescue service leaves it with (percent of the full hull).
  CoopCapsuleConditionMin = 10;
  CoopCapsuleConditionMax = 30;
  CoopCapsuleHullPercent = 10;

// Co-op: some human's CurrentStar is Star (the original "GetPlayer.CurrentStar = Star");
// ...InNormalSpace also asks TShip.InNormalSpace of that human.
function IsHumanInStar(Star: TObject): Boolean;
function IsHumanInNormalSpaceOfStar(Star: TObject): Boolean;

// Co-op: what the AI keeps up with, the best human on each axis (DECISIONS.md, "the AI keeps
// up with the best human per axis"); with one human, exactly GetPlayer's values. With no
// human: 0, the last place, rank 0 and nil.
function BestHumanWealthInBestRanger: Single;
function BestHumanStrengthInBestRanger: Single;
function BestHumanPlaceInRating: Integer;
function HighestHumanRank: TShipRank;
function HighestHumanPirateRank: TShipRank;
function StrongestHuman: TPlayer;
// The human with the most awards (the first of them in join order); nil without humans.
function MostDecoratedHuman: TPlayer;
// Co-op: Star is the home star of some human (TPlayer.HomePlanet).
function IsHumanHomeStar(Star: TObject): Boolean;

// Co-op test aid --coop-test-pirates: log that Pirate chose Human as its target / hit Human
// (once per pirate, human and day), and count it when Human was not the active player.
procedure CoopTestPiratePicked(Pirate, Human: TObject; Chance: Double);
procedure CoopTestPirateHit(Pirate, Human: TObject; Damage: Integer);

var
  CoopTestPiratePicksOfInactive: Integer = 0;
  CoopTestPirateHitsOfInactive: Integer = 0;

implementation

uses
  GameDiagnostics,
  GI_MessageLoop,
  aNormalShip,
  SysUtils,
  GR_Main,
  EC_Str,
  Math,
  Globals,
  aScript,
  aKling,
  fEquipmentShop,
  GlobalsV,
  SE_Space,
  aTranclucator;

constructor TJournalRecord.Create;
begin
  inherited Create;
  DateTurn := 0;
  Text := '';
end;

destructor TJournalRecord.Destroy;
begin
  inherited Destroy;
end;

procedure TJournalRecord.SaveToBuffer(Buffer: TBufEC);
begin
  Buffer.AddIntegerValue(DateTurn);
  Buffer.AddWideStringZ(Text);
end;

procedure TJournalRecord.LoadFromBuffer(Buffer: TBufEC);
begin
  DateTurn := Buffer.GetInt32;
  Text := Buffer.ReadWideString;
end;

function GetPlayer: TPlayer;
begin
  // Co-op (checklist p6-owner): a script owned by another human runs its code as that human.
  if (CoopScriptPlayerUsers > 0) and (CoopScriptPlayer <> nil) then
    Result := TPlayer(CoopScriptPlayer)
  else
    Result := CurrentPlayer;
end;

threadvar
  CoopTextHuman: TObject;

function TextHuman: TPlayer;
begin
  if CoopTextHuman <> nil then
    Result := TPlayer(CoopTextHuman)
  else
    Result := GetPlayer;
end;

function EnterTextHuman(Human: TObject): TObject;
begin
  Result := CoopTextHuman;
  if IsHumanPlayer(Human) then
    CoopTextHuman := Human;
end;

procedure LeaveTextHuman(Saved: TObject);
begin
  CoopTextHuman := Saved;
end;

function FilmHuman: TPlayer;
begin
  if CoopFilmHuman <> nil then
    Result := CoopFilmHuman
  else
    Result := CurrentPlayer;
end;

procedure SetPlayer(Player: TPlayer; Galaxy: TGalaxy);
begin
  if Galaxy <> nil then
  begin
    CurrentPlayer := Player;
    SelectPlayerMessages(Player);
    // SetPlayer(nil) only clears the active player; a human leaves the list when its
    // ship is destroyed (TRanger.Destroy, TShip.Destroy).
    if Player <> nil then
    begin
      Galaxy.AddHuman(Player);
      SwitchPerHumanScriptVariables(Player, Galaxy.HumanPlayers);
    end;
  end;
end;

procedure SetActivePlayer(Player: TPlayer);
begin
  if not IsHumanPlayer(Player) then
    raise Exception.Create('SetActivePlayer: not a human player of the current galaxy');
  CurrentPlayer := Player;
  SelectPlayerMessages(Player);
  // Co-op (DECISIONS.md 2026-12-08): the per-human scripts' globals are the new player's.
  if Galaxy <> nil then
    SwitchPerHumanScriptVariables(Player, Galaxy.HumanPlayers);
end;

function IsHumanPlayer(Ship: TObject): Boolean;
begin
  // The active player first: with one human this is exactly the original "GetPlayer = Ship",
  // also while a save loads (the global Galaxy is nil until LoadFromBuffer finishes).
  Result := (Ship <> nil) and ((Ship = CurrentPlayer) or ((Galaxy <> nil) and Galaxy.IsHuman(Ship)));
end;

function HumanPlayerCount: Integer;
begin
  // SetPlayer registers the active player in Galaxy.HumanPlayers; without a galaxy (or its
  // list) only the active player is known.
  if (Galaxy <> nil) and (Galaxy.HumanPlayers <> nil) and (Galaxy.HumanPlayers.Count > 0) then
    Result := Galaxy.HumanPlayers.Count
  else if CurrentPlayer <> nil then
    Result := 1
  else
    Result := 0;
end;

function HumanPlayerAt(Index: Integer): TPlayer;
begin
  if (Galaxy <> nil) and (Galaxy.HumanPlayers <> nil) and (Galaxy.HumanPlayers.Count > 0) then
    Result := TPlayer(Galaxy.HumanPlayers[Index])
  else
    Result := CurrentPlayer;
end;

function IsHumanDefendTarget(Ship: TObject): Boolean;
var
  I: Integer;
begin
  if Ship <> nil then
    for I := 0 to HumanPlayerCount - 1 do
      if HumanPlayerAt(I).QuestTargetDefendShip = Ship then
      begin
        Result := True;
        Exit;
      end;
  Result := False;
end;

function IsHumanInMinigame(Ship: TObject): Boolean;
var
  I: Integer;
begin
  Result := False;
  if (Length(CoopMinigameHumanIds) = 0) or not IsHumanPlayer(Ship) then
    Exit;
  for I := 0 to High(CoopMinigameHumanIds) do
    if CoopMinigameHumanIds[I] = TPlayer(Ship).Id then
      Exit(True);
end;

function IsHumanHeldInHole(Ship: TObject): Boolean;
var
  I: Integer;
begin
  Result := False;
  if (Length(CoopHoleHumanIds) = 0) or not IsHumanPlayer(Ship) then
    Exit;
  for I := 0 to High(CoopHoleHumanIds) do
    if CoopHoleHumanIds[I] = TPlayer(Ship).Id then
      Exit(True);
end;

const
  CoopStationPlace = $80000000;

function CoopPlaceKey(Human: TPlayer): Cardinal;
begin
  Result := 0;
  if (Human = nil) or Human.InHyperspace then
    Exit;
  if Human.DockedTo is TRuins then
    Result := Human.DockedTo.Id or CoopStationPlace
  else if Human.CurrentPlanet <> nil then
    Result := Human.CurrentPlanet.Id;
end;

function CoopPlaceHeld(Place: TObject): Boolean;
var
  I: Integer;
  Key: Cardinal;
begin
  Result := False;
  if Length(CoopHeldPlaces) = 0 then
    Exit;
  if Place is TPlanet then
    Key := TPlanet(Place).Id
  else if Place is TRuins then
    Key := TRuins(Place).Id or CoopStationPlace
  else
    Exit;
  for I := 0 to High(CoopHeldPlaces) do
    if CoopHeldPlaces[I] = Key then
      Exit(True);
end;

function CoopCapsulesEnabled: Boolean;
begin
  Result := HumanPlayerCount > 1;
end;

function ValidCoopCapsuleRules(Days, FeePercent, CallFactor: Integer): Boolean;
begin
  Result := (Days >= CoopCapsuleMinDays) and (Days <= CoopCapsuleMaxDays) and (FeePercent >= 0)
      and (FeePercent <= CoopCapsuleMaxFeePercent) and (CallFactor >= CoopCapsuleMinCallFactor)
      and (CallFactor <= CoopCapsuleMaxCallFactor);
end;

function IsHumanCapsuleCandidate(Ship: TObject): Boolean;
begin
  Result := CoopCapsulesEnabled and IsHumanPlayer(Ship);
end;

function IsHumanInCapsule(Ship: TObject): Boolean;
begin
  Result := IsHumanPlayer(Ship) and (TPlayer(Ship).CapsuleDay > 0);
end;

function IsCapsuleInSpace(Ship: TObject): Boolean;
begin
  Result := IsHumanInCapsule(Ship) and (TPlayer(Ship).CapsuleCarrier = nil) and TPlayer(Ship).InNormalSpace;
end;

function CountCarriedCapsules(Human: TObject): Integer;
var
  I: Integer;
begin
  Result := 0;
  if (Human = nil) or (Galaxy = nil) then
    Exit;
  for I := 0 to Galaxy.HumanPlayers.Count - 1 do
    if (TPlayer(Galaxy.HumanPlayers[I]).CapsuleDay > 0) and (TPlayer(Galaxy.HumanPlayers[I]).CapsuleCarrier = Human) then
      Inc(Result);
end;

function IsHumanKillTarget(Ship: TObject): Boolean;
var
  I: Integer;
begin
  if Ship <> nil then
    for I := 0 to HumanPlayerCount - 1 do
      if HumanPlayerAt(I).QuestTargetKillShip = Ship then
      begin
        Result := True;
        Exit;
      end;
  Result := False;
end;

function IsHumanInStar(Star: TObject): Boolean;
var
  I: Integer;
begin
  for I := 0 to HumanPlayerCount - 1 do
    if HumanPlayerAt(I).CurrentStar = Star then
    begin
      Result := True;
      Exit;
    end;
  Result := False;
end;

function IsHumanInNormalSpaceOfStar(Star: TObject): Boolean;
var
  I: Integer;
begin
  for I := 0 to HumanPlayerCount - 1 do
    if (HumanPlayerAt(I).CurrentStar = Star) and HumanPlayerAt(I).InNormalSpace then
    begin
      Result := True;
      Exit;
    end;
  Result := False;
end;

function BestHumanWealthInBestRanger: Single;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to HumanPlayerCount - 1 do
    if (I = 0) or (HumanPlayerAt(I).WealthInBestRanger > Result) then
      Result := HumanPlayerAt(I).WealthInBestRanger;
end;

function BestHumanStrengthInBestRanger: Single;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to HumanPlayerCount - 1 do
    if (I = 0) or (HumanPlayerAt(I).StrengthInBestRanger > Result) then
      Result := HumanPlayerAt(I).StrengthInBestRanger;
end;

function BestHumanPlaceInRating: Integer;
var
  I: Integer;
begin
  if Galaxy <> nil then
    Result := Galaxy.Rangers.Count
  else
    Result := 0;
  for I := 0 to HumanPlayerCount - 1 do
    if (I = 0) or (HumanPlayerAt(I).PlaceInRating < Result) then
      Result := HumanPlayerAt(I).PlaceInRating;
end;

function HighestHumanRank: TShipRank;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to HumanPlayerCount - 1 do
    if HumanPlayerAt(I).Rank > Result then
      Result := HumanPlayerAt(I).Rank;
end;

function HighestHumanPirateRank: TShipRank;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to HumanPlayerCount - 1 do
    if HumanPlayerAt(I).PirateRank > Result then
      Result := HumanPlayerAt(I).PirateRank;
end;

function StrongestHuman: TPlayer;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to HumanPlayerCount - 1 do
    if (Result = nil) or (HumanPlayerAt(I).Strength > Result.Strength) then
      Result := HumanPlayerAt(I);
end;

function MostDecoratedHuman: TPlayer;
var
  I, Best, Awards: Integer;
begin
  Result := nil;
  Best := -1;
  for I := 0 to HumanPlayerCount - 1 do
  begin
    if HumanPlayerAt(I).AwardIds = nil then
      Awards := 0
    else
      Awards := HumanPlayerAt(I).AwardIds.Count;
    if Awards > Best then
    begin
      Best := Awards;
      Result := HumanPlayerAt(I);
    end;
  end;
end;

function IsHumanHomeStar(Star: TObject): Boolean;
var
  I: Integer;
begin
  for I := 0 to HumanPlayerCount - 1 do
    if (HumanPlayerAt(I).HomePlanet <> nil) and (HumanPlayerAt(I).HomePlanet.CurrentStar = Star) then
    begin
      Result := True;
      Exit;
    end;
  Result := False;
end;

var
  // --coop-test-pirates: "turn pirate human" keys already logged as hits on the day
  // CoopTestHitTurn (the shots of one day hit many times).
  CoopTestHitKeys: TStringList = nil;
  CoopTestHitTurn: Integer = -1;

function CoopTestHumanText(Human: TObject): WideString;
begin
  Result := WideFormat('human %d %s (%s)', [TShip(Human).Id, TShip(Human).GetName,
      BoolToStr(Human = CurrentPlayer, 'active', 'not active')]);
end;

procedure CoopTestPiratePicked(Pirate, Human: TObject; Chance: Double);
begin
  if Human <> CurrentPlayer then
    Inc(CoopTestPiratePicksOfInactive);
  LogGameMessage(gllInfo, 'test', WideFormat('Day %d: pirate %d %s picks %s in star %s, chance %.2f',
      [Galaxy.CurrentTurn, TShip(Pirate).Id, TShip(Pirate).GetName, CoopTestHumanText(Human),
       TShip(Pirate).CurrentStar.Name, Chance]));
end;

procedure CoopTestPirateHit(Pirate, Human: TObject; Damage: Integer);
var
  Key: string;
begin
  if CoopTestHitKeys = nil then
    CoopTestHitKeys := TStringList.Create;
  if CoopTestHitTurn <> Galaxy.CurrentTurn then
  begin
    CoopTestHitKeys.Clear;
    CoopTestHitTurn := Galaxy.CurrentTurn;
  end;
  Key := Format('%d %d', [TShip(Pirate).Id, TShip(Human).Id]);
  if CoopTestHitKeys.IndexOf(Key) >= 0 then
    Exit;
  CoopTestHitKeys.Add(Key);
  if Human <> CurrentPlayer then
    Inc(CoopTestPirateHitsOfInactive);
  LogGameMessage(gllInfo, 'test', WideFormat('Day %d: pirate %d %s hits %s, damage %d (first hit of the day)',
      [Galaxy.CurrentTurn, TShip(Pirate).Id, TShip(Pirate).GetName, CoopTestHumanText(Human), Damage]));
end;

constructor TPlayer.Create;
var
  ServiceIndex: TCoalitionProject;
  I, J: Integer;
  RewardIndex: TProgramIndex;
  KillIndex: TKlingType;
  LogicIndex: TDominatorSeries;
begin
  inherited Create;
  StorageEntries := TList.Create;
  OldQuests := TList.Create;
  TalkLocked := False;
  ScanLocked := False;
  ScriptShipBindings := TList.Create;
  HyperspaceKillCount := 0;
  BlackHoleKillCount := 0;
  for KillIndex := Low(TKlingType) to High(TKlingType) do
    DominatorKillsByType[KillIndex] := 0;
  for LogicIndex := Low(TDominatorSeries) to High(TDominatorSeries) do
    ChameleonLogic[LogicIndex] := 0;
  DebtAmount := 0;
  DebtDueTurn := 0;
  DebtDefaultCount := 0;
  DepositAmount := 0;
  DepositStartTurn := 0;
  DepositDayCount := 0;
  DepositInterestRate := 0;
  // The native constructor really uses the current turn for this duration field.
  if Galaxy <> nil then
    MedicalPolicyTicks := Galaxy.CurrentTurn;
  PirateLicenseTicks := 0;
  PirateLicenseCash := 0;
  PendingPirateLicenseCash := 0;
  for ServiceIndex := Low(StationServiceLastUseTurns) to High(StationServiceLastUseTurns) do
    StationServiceLastUseTurns[ServiceIndex] := 150;
  for I := 1 to 24 do
    StatusEffectSourceNames[TCaptainHealthEffect(I)] := '';
  DiseaseImmunity := 50;
  for RewardIndex := Low(ProgramRewardStocks) to High(ProgramRewardStocks) do
    ProgramRewardStocks[RewardIndex] := 0;
  LastDominatorProgramRewardTurn := 0;
  DestroyedDominatorHullMass := 0;
  PlanetBattles := 0;
  LastPlanetBattleTurn := 0;
  DeclinePlanetBattleOffers := False;
  Satellites := TObjectList.Create;
  DiseaseContractionCount := 0;
  StimulantPurchaseCount := 0;
  PrisonStaysCompleted := 0;
  SatelliteTilesExplored := 0;
  NationalityChangeCount := 0;
  SideChangeCount := 0;
  ArcadeKellerDefeats := 0;
  ArcadeKellerReward := nil;
  SelectedEquipmentConfiguration := 0;
  for I := 0 to 9 do
  begin
    for J := 0 to 11 do
      EquipmentConfigurations[I].EquipmentIds[J] := 0;
    for J := 0 to 31 do
      EquipmentConfigurations[I].ArtefactIds[J] := 0;
  end;
  PiratePartners := TList.Create;
  for I := 0 to 5 do
    UnresolvedFlagsDA8[I] := True;
  JournalRecords := TObjectList.Create;
  NewsEntries := TList.Create;
  PirateClanReal := False;
  AchievementStats := TAchievementStats.Create;
  AchievementStats.Owner := Self;
  RuinsMode := 0;
  RuinsProxy := nil;
  RuinsSavedDockedTo := nil;
  RuinsSavedPlanet := nil;
  AwardedAchievementKeys := TBlockParEC.Create;
  QueuedTravelTarget := nil;
end;

procedure TPlayer.ClearOldQuests;
var
  I: Integer;
  OldQuest: PPlayerOldQuest;
begin
  if OldQuests = nil then
    Exit;
  for I := OldQuests.Count - 1 downto 0 do
  begin
    OldQuest := OldQuests[I];
    OldQuests.Delete(I);
    Dispose(OldQuest);
  end;
end;

destructor TPlayer.Destroy;
var
  I: Integer;
  Entry: PStorageEntry;
begin
  ClearOldQuests;
  FreeAndNil(OldQuests);
  FreeAndNil(CoopScriptVars);
  if ScriptShipBindings <> nil then
  begin
    while ScriptShipBindings.Count > 0 do
      TScriptShip(ScriptShipBindings[0]).Script.UnbindShip(Self);
    ScriptShipBindings.Clear;
    ScriptShipBindings.Free;
    ScriptShipBindings := nil;
  end;
  if CurrentStar <> nil then
  begin
    I := CurrentStar.Ships.IndexOf(Self);
    if I >= 0 then
      CurrentStar.Ships.Delete(I);
  end;
  if StorageEntries <> nil then
  begin
    for I := 0 to StorageEntries.Count - 1 do
    begin
      Entry := StorageEntries[I];
      if Entry <> nil then
      begin
        if Entry.Item <> nil then
        begin
          Entry.Item.Free;
          Entry.Item := nil;
        end;
        Dispose(Entry);
        StorageEntries[I] := nil;
      end;
    end;
    StorageEntries.Clear;
    StorageEntries.Free;
    StorageEntries := nil;
  end;
  if Satellites <> nil then
  begin
    Satellites.Free;
    Satellites := nil;
  end;
  if PiratePartners <> nil then
  begin
    PiratePartners.Free;
    PiratePartners := nil;
  end;
  if JournalRecords <> nil then
  begin
    JournalRecords.Free;
    JournalRecords := nil;
  end;
  TrimNewsEntries(0);
  NewsEntries.Clear;
  NewsEntries.Free;
  NewsEntries := nil;
  if RuinsProxy <> nil then
  begin
    RuinsProxy.Free;
    RuinsProxy := nil;
  end;
  AwardedAchievementKeys.Free;
  AwardedAchievementKeys := nil;
  inherited Destroy;
  // After TRanger/TShip.Destroy, which make the player inactive (SetPlayer(nil)).
  ReleasePlayerMessages(Self);
end;

procedure TPlayer.SaveToBuffer(Buffer: TBufEC);
var
  I, J, ConfigurationCount, SlotCount, ListCount, NewsCount: Integer;
  Entry: PStorageEntry;
  ServiceIndex: TCoalitionProject;
  RewardIndex: TProgramIndex;
  News: PPlanetNewsEntry;
  KillIndex: TKlingType;
  LogicIndex: TDominatorSeries;
begin
  inherited SaveToBuffer(Buffer);
  Buffer.AddBoolean(InPrison);
  Buffer.AddBoolean(TalkLocked);
  Buffer.AddBoolean(ScanLocked);
  Buffer.AddIntegerValue(HyperspaceKillCount);
  Buffer.AddIntegerValue(BlackHoleKillCount);
  for KillIndex := Low(TKlingType) to High(TKlingType) do
    Buffer.AddIntegerValue(DominatorKillsByType[KillIndex]);
  for LogicIndex := Low(TDominatorSeries) to High(TDominatorSeries) do
    Buffer.AddAnsiChar(AnsiChar(ChameleonLogic[LogicIndex]));
  Buffer.AddIntegerValue(StorageEntries.Count);
  for I := 0 to StorageEntries.Count - 1 do
  begin
    Entry := StorageEntries[I];
    if Entry.LocationOwner is TPlanet then
    begin
      Buffer.AddAnsiChar(#0);
      Buffer.AddDWord((Entry.LocationOwner as TPlanet).Id);
    end
    else
    begin
      Buffer.AddAnsiChar(#1);
      Buffer.AddDWord((Entry.LocationOwner as TShip).Id);
    end;
    Buffer.AddIntegerValue(Entry.SlotIndex);
    Buffer.AddAnsiChar(AnsiChar(Entry.Item.ItemType));
    Entry.Item.SaveToBuffer(Buffer);
  end;
  Buffer.AddIntegerValue(DebtAmount);
  Buffer.AddIntegerValue(DebtDueTurn);
  Buffer.AddIntegerValue(DebtDefaultCount);
  Buffer.AddIntegerValue(DepositAmount);
  Buffer.AddIntegerValue(DepositStartTurn);
  Buffer.AddIntegerValue(DepositDayCount);
  Buffer.AddSingle(DepositInterestRate);
  Buffer.AddIntegerValue(MedicalPolicyTicks);
  Buffer.AddIntegerValue(PirateLicenseTicks);
  Buffer.AddIntegerValue(PirateLicenseCash);
  Buffer.AddIntegerValue(PendingPirateLicenseCash);
  if QueuedTravelTarget = nil then
    Buffer.AddDWord(0)
  else
    Buffer.AddDWord(QueuedTravelTarget.Id);
  for ServiceIndex := Low(StationServiceLastUseTurns) to High(StationServiceLastUseTurns) do
    Buffer.AddIntegerValue(StationServiceLastUseTurns[ServiceIndex]);
  for I := 1 to 24 do
    Buffer.AddWideStringZ(StatusEffectSourceNames[TCaptainHealthEffect(I)]);
  Buffer.AddAnsiChar(AnsiChar(DiseaseImmunity));
  for RewardIndex := Low(ProgramRewardStocks) to High(ProgramRewardStocks) do
    Buffer.AddIntegerValue(ProgramRewardStocks[RewardIndex]);
  Buffer.AddIntegerValue(LastDominatorProgramRewardTurn);
  Buffer.AddIntegerValue(DestroyedDominatorHullMass);
  Buffer.AddIntegerValue(Satellites.Count);
  for I := 0 to Satellites.Count - 1 do
    TSatellite(Satellites[I]).SaveToBuffer(Buffer);
  Buffer.AddIntegerValue(High(PlanetBattleHistory) + 1);
  for I := 0 to High(PlanetBattleHistory) do
  begin
    Buffer.AddIntegerValue(PlanetBattleHistory[I].MapId);
    Buffer.AddIntegerValue(PlanetBattleHistory[I].Statistics.SignedTimeMs);
    Buffer.AddIntegerValue(PlanetBattleHistory[I].Statistics.RobotsBuilt);
    Buffer.AddIntegerValue(PlanetBattleHistory[I].Statistics.RobotsDestroyed);
    Buffer.AddIntegerValue(PlanetBattleHistory[I].Statistics.TurretsBuilt);
    Buffer.AddIntegerValue(PlanetBattleHistory[I].Statistics.TurretsDestroyed);
    Buffer.AddIntegerValue(PlanetBattleHistory[I].Statistics.BuildingsDestroyed);
    Buffer.AddIntegerValue(PlanetBattleHistory[I].ResultCode);
    Buffer.AddIntegerValue(PlanetBattleHistory[I].CompletionMode);
    Buffer.AddIntegerValue(PlanetBattleHistory[I].DateTurn);
  end;
  Buffer.AddIntegerValue(PlanetBattles);
  Buffer.AddIntegerValue(LastPlanetBattleTurn);
  Buffer.AddBoolean(DeclinePlanetBattleOffers);
  Buffer.AddWideChar(WideChar(DiseaseContractionCount));
  Buffer.AddWideChar(WideChar(StimulantPurchaseCount));
  Buffer.AddWideChar(WideChar(PrisonStaysCompleted));
  Buffer.AddIntegerValue(SatelliteTilesExplored);
  Buffer.AddWideChar(WideChar(NationalityChangeCount));
  Buffer.AddWideChar(WideChar(SideChangeCount));
  Buffer.AddAnsiChar(AnsiChar(SelectedEquipmentConfiguration));
  ConfigurationCount := 10;
  Buffer.AddAnsiChar(AnsiChar(ConfigurationCount));
  for I := 0 to ConfigurationCount - 1 do
  begin
    SlotCount := 12;
    Buffer.AddWideChar(WideChar(SlotCount));
    for J := 0 to SlotCount - 1 do
      Buffer.AddDWord(EquipmentConfigurations[I].EquipmentIds[J]);
    SlotCount := 32;
    Buffer.AddWideChar(WideChar(SlotCount));
    for J := 0 to SlotCount - 1 do
      Buffer.AddDWord(EquipmentConfigurations[I].ArtefactIds[J]);
  end;
  Buffer.AddAnsiChar(AnsiChar(PiratePartners.Count));
  for I := 0 to PiratePartners.Count - 1 do
    Buffer.AddDWord(TShip(PiratePartners[I]).Id);
  ListCount := 6;
  Buffer.AddAnsiChar(AnsiChar(ListCount));
  for I := 0 to ListCount - 1 do
    Buffer.AddBoolean(UnresolvedFlagsDA8[I]);
  ListCount := JournalRecords.Count;
  Buffer.AddDWord(JournalRecords.Count);
  for I := 0 to ListCount - 1 do
    TJournalRecord(JournalRecords[I]).SaveToBuffer(Buffer);
  NewsCount := NewsEntries.Count;
  Buffer.AddWideChar(WideChar(NewsCount));
  for I := 0 to NewsCount - 1 do
  begin
    News := PPlanetNewsEntry(NewsEntries[I]);
    Buffer.AddDWord(News.Id);
    Buffer.AddDWord(News.Turn);
    Buffer.AddAnsiChar(AnsiChar(News.NewsType));
    Buffer.AddWideStringZ(News.Text);
  end;
  Buffer.AddAnsiChar(AnsiChar(PendingDockDialogue));
  Buffer.AddBoolean(NoJump);
  Buffer.AddBoolean(PirateClanReal);
  AchievementStats.SaveToBuffer(Buffer);
  Buffer.AddIntegerValue(ExperienceByDominators);
  Buffer.AddIntegerValue(ExperienceByPirates);
  Buffer.AddIntegerValue(ExperienceByNormals);
  Buffer.AddIntegerValue(ExperienceByTraderCareer);
  Buffer.AddAnsiChar(AnsiChar(RuinsMode));
  if RuinsProxy = nil then
    CreateRuinsProxy;
  (RuinsProxy as TRuins).SaveToBuffer(Buffer);
  if RuinsMode > 0 then
  begin
    if RuinsSavedDockedTo = nil then
      Buffer.AddDWord(0)
    else
      Buffer.AddDWord(RuinsSavedDockedTo.Id);
    if RuinsSavedPlanet = nil then
      Buffer.AddDWord(0)
    else
      Buffer.AddDWord(RuinsSavedPlanet.Id);
  end;
  Buffer.AddWideStringZ(RuinsStatusText);
  Buffer.AddIntegerValue(AwardedAchievementKeys.GetBlockCount);
  for I := 0 to AwardedAchievementKeys.GetBlockCount - 1 do
    Buffer.AddWideStringZ(AwardedAchievementKeys.GetBlockNameByIndex(I));
end;

procedure TPlayer.LoadFromBuffer(Buffer: TBufEC; Galaxy: TGalaxy);
var
  I, Count, J, ConfigurationCount, SlotCount, PartnerCount: Integer;
  Entry: PStorageEntry;
  ServiceIndex: TCoalitionProject;
  RewardIndex: TProgramIndex;
  Satellite: TSatellite;
  Journal: TJournalRecord;
  News: PPlanetNewsEntry;
  AchievementIndex: Integer;
  Data: PAchievementData;
  KillIndex: TKlingType;
  LogicIndex: TDominatorSeries;
begin
  inherited LoadFromBuffer(Buffer, Galaxy);
  if LoadedSaveVersion <= 164 then
    ClearRecentlyDroppedItems;
  InPrison := Buffer.GetBoolean;
  TalkLocked := Buffer.GetBoolean;
  ScanLocked := Buffer.GetBoolean;
  HyperspaceKillCount := Buffer.GetInt32;
  BlackHoleKillCount := Buffer.GetInt32;
  if LoadedSaveVersion >= 89 then
    for KillIndex := Low(TKlingType) to High(TKlingType) do
      DominatorKillsByType[KillIndex] := Buffer.GetInt32
  else if LoadedSaveVersion >= 74 then
  begin
    for KillIndex := ktBoss to ktShtip do
      DominatorKillsByType[KillIndex] := Buffer.GetInt32;
    DominatorKillsByType[ktBertor] := 0;
    DominatorKillsByType[ktKlig] := 0;
  end
  else
    for KillIndex := Low(TKlingType) to High(TKlingType) do
      DominatorKillsByType[KillIndex] := 0;
  if LoadedSaveVersion >= 155 then
    for LogicIndex := Low(TDominatorSeries) to High(TDominatorSeries) do
      ChameleonLogic[LogicIndex] := Buffer.GetByte;
  Count := Buffer.GetInt32;
  if (Count < 0) or (Count > MaxSavedListCount) then
    raise EAbort.Create('Err');
  for I := 0 to Count - 1 do
  begin
    New(Entry);
    if Buffer.GetByte = 0 then
      Entry.LocationOwner := TObject(Buffer.GetUInt32 or StoredItemPlanetFlag)
    else
      Entry.LocationOwner := TObject(Buffer.GetUInt32);
    Entry.SlotIndex := Buffer.GetInt32;
    Entry.Item := CreateItemByType(MigrateSavedItemType(Buffer.GetByte));
    StorageEntries.Add(Entry);
    Entry.Item.LoadFromBuffer(Buffer, Galaxy);
  end;
  DebtAmount := Buffer.GetInt32;
  DebtDueTurn := Buffer.GetInt32;
  DebtDefaultCount := Buffer.GetInt32;
  DepositAmount := Buffer.GetInt32;
  DepositStartTurn := Buffer.GetInt32;
  DepositDayCount := Buffer.GetInt32;
  DepositInterestRate := Buffer.GetSingle;
  MedicalPolicyTicks := Buffer.GetInt32;
  if LoadedSaveVersion >= 103 then
  begin
    PirateLicenseTicks := Buffer.GetInt32;
    PirateLicenseCash := Buffer.GetInt32;
    PendingPirateLicenseCash := Buffer.GetInt32;
  end
  else
  begin
    PirateLicenseTicks := 0;
    PirateLicenseCash := 0;
    PendingPirateLicenseCash := 0;
  end;
  if LoadedSaveVersion >= 108 then
    QueuedTravelTarget := TStar(Buffer.GetUInt32)
  else
    QueuedTravelTarget := nil;
  for ServiceIndex := Low(StationServiceLastUseTurns) to High(StationServiceLastUseTurns) do
    StationServiceLastUseTurns[ServiceIndex] := Buffer.GetInt32;
  for I := 1 to 24 do
    StatusEffectSourceNames[TCaptainHealthEffect(I)] := Buffer.ReadWideString;
  DiseaseImmunity := Buffer.GetByte;
  if LoadedSaveVersion < 49 then
  begin
    ProgramRewardStocks[prgKellerCall] := 0;
    for RewardIndex := prgLogicalNegation to High(ProgramRewardStocks) do
      ProgramRewardStocks[RewardIndex] := Buffer.GetInt32;
  end
  else
    for RewardIndex := Low(ProgramRewardStocks) to High(ProgramRewardStocks) do
      ProgramRewardStocks[RewardIndex] := Buffer.GetInt32;
  LastDominatorProgramRewardTurn := Buffer.GetInt32;
  DestroyedDominatorHullMass := Buffer.GetInt32;
  Count := Buffer.GetInt32;
  for I := 0 to Count - 1 do
  begin
    Satellite := TSatellite.Create;
    Satellites.Add(Satellite);
    Satellite.LoadFromBuffer(Buffer, Galaxy);
  end;
  Count := Buffer.GetInt32;
  SetLength(PlanetBattleHistory, Count);
  for I := 0 to Count - 1 do
  begin
    PlanetBattleHistory[I].MapId := Buffer.GetInt32;
    PlanetBattleHistory[I].Statistics.SignedTimeMs := Buffer.GetInt32;
    PlanetBattleHistory[I].Statistics.RobotsBuilt := Buffer.GetInt32;
    PlanetBattleHistory[I].Statistics.RobotsDestroyed := Buffer.GetInt32;
    PlanetBattleHistory[I].Statistics.TurretsBuilt := Buffer.GetInt32;
    PlanetBattleHistory[I].Statistics.TurretsDestroyed := Buffer.GetInt32;
    PlanetBattleHistory[I].Statistics.BuildingsDestroyed := Buffer.GetInt32;
    PlanetBattleHistory[I].ResultCode := Buffer.GetInt32;
    PlanetBattleHistory[I].CompletionMode := Buffer.GetInt32;
    PlanetBattleHistory[I].DateTurn := Buffer.GetInt32;
  end;
  PlanetBattles := Buffer.GetInt32;
  LastPlanetBattleTurn := Buffer.GetInt32;
  if LoadedSaveVersion >= 59 then
    DeclinePlanetBattleOffers := Buffer.GetBoolean
  else
    DeclinePlanetBattleOffers := False;
  DiseaseContractionCount := Buffer.GetWord;
  StimulantPurchaseCount := Buffer.GetWord;
  PrisonStaysCompleted := Buffer.GetWord;
  SatelliteTilesExplored := Buffer.GetInt32;
  NationalityChangeCount := Buffer.GetWord;
  SideChangeCount := Buffer.GetWord;
  SelectedEquipmentConfiguration := 0;
  SelectedEquipmentConfiguration := Buffer.GetByte;
  ConfigurationCount := Buffer.GetByte;
  for I := 0 to ConfigurationCount - 1 do
  begin
    SlotCount := Buffer.GetWord;
    for J := 0 to SlotCount - 1 do
      EquipmentConfigurations[I].EquipmentIds[J] := Buffer.GetUInt32;
    SlotCount := Buffer.GetWord;
    for J := 0 to SlotCount - 1 do
      EquipmentConfigurations[I].ArtefactIds[J] := Buffer.GetUInt32;
  end;
  PartnerCount := Buffer.GetByte;
  for I := 0 to PartnerCount - 1 do
    PiratePartners.Add(Pointer(Buffer.GetUInt32));
  Count := Buffer.GetByte;
  for I := 0 to Count - 1 do
    UnresolvedFlagsDA8[I] := Buffer.GetBoolean;
  Count := Buffer.GetUInt32;
  if (Count < 0) or (Count > MaxSavedListCount) then
    raise EAbort.Create('Err');
  for I := 0 to Count - 1 do
  begin
    Journal := TJournalRecord.Create;
    JournalRecords.Add(Journal);
    Journal.LoadFromBuffer(Buffer);
  end;
  Count := Buffer.GetWord;
  if (Count < 0) or (Count > MaxSavedListCount) then
    raise EAbort.Create('Err');
  for I := 0 to Count - 1 do
  begin
    New(News);
    NewsEntries.Add(News);
    News.Id := Buffer.GetUInt32;
    News.Turn := Buffer.GetUInt32;
    News.NewsType := TGalaxyNewsKind(Buffer.GetByte);
    News.Text := Buffer.ReadWideString;
  end;
  PendingDockDialogue := Buffer.GetByte;
  NoJump := Buffer.GetBoolean;
  PirateClanReal := Buffer.GetBoolean;
  AchievementStats.LoadFromBuffer(Buffer);
  ExperienceByDominators := Buffer.GetInt32;
  ExperienceByPirates := Buffer.GetInt32;
  if LoadedSaveVersion >= 57 then
    ExperienceByNormals := Buffer.GetInt32;
  ExperienceByTraderCareer := Buffer.GetInt32;
  if LoadedSaveVersion >= 51 then
  begin
    RuinsMode := Buffer.GetByte;
    RuinsProxy := TRuins.Create;
    (RuinsProxy as TRuins).LoadFromBuffer(Buffer, Galaxy);
  end
  else
  begin
    RuinsMode := 0;
    RuinsProxy := nil;
  end;
  if RuinsMode > 0 then
  begin
    RuinsSavedDockedTo := TShip(Buffer.GetUInt32);
    RuinsSavedPlanet := TPlanet(Buffer.GetUInt32);
  end
  else
  begin
    RuinsSavedDockedTo := nil;
    RuinsSavedPlanet := nil;
  end;
  if LoadedSaveVersion >= 114 then
    RuinsStatusText := Buffer.ReadWideString
  else
    RuinsStatusText := '';
  if LoadedSaveVersion >= 120 then
  begin
    Count := Buffer.GetInt32;
    for I := 0 to Count - 1 do
      AwardedAchievementKeys.AddChildBlock(Buffer.ReadWideString);
  end
  else if LoadedSaveVersion >= 99 then
  begin
    for AchievementIndex := 0 to 82 do
      if Buffer.GetBoolean then
        AwardedAchievementKeys.AddChildBlock(WideString(AchievementDefinitionTable[AchievementIndex].Key));
  end
  else if LoadedSaveVersion >= 55 then
  begin
    for AchievementIndex := 0 to 61 do
      if Buffer.GetBoolean then
        AwardedAchievementKeys.AddChildBlock(WideString(AchievementDefinitionTable[AchievementIndex].Key));
  end;
  if GetAvailableAchievementCount > 0 then
  begin
    for AchievementIndex := 1 to 82 do
    begin
      Data := GetAchievementData(WideString(AchievementDefinitionTable[AchievementIndex].Key));
      if Data <> nil then
      begin
        if Data.Achieved then
          if AwardedAchievementKeys.CountBlocks(WideString(AchievementDefinitionTable[AchievementIndex].Key)) <= 0 then
            AwardedAchievementKeys.AddChildBlock(WideString(AchievementDefinitionTable[AchievementIndex].Key));
        if not Data.Achieved then
          if AwardedAchievementKeys.CountBlocks(WideString(AchievementDefinitionTable[AchievementIndex].Key)) > 0 then
            AwardedAchievementKeys.DeleteChildBlock(WideString(AchievementDefinitionTable[AchievementIndex].Key));
        FreeAchievementData(Data);
      end;
    end;
  end;
  LastLoadedPlayerName := Name;
  RefreshPlayerQuestTargets;
end;

procedure TPlayer.ResolveLoadedReferences(Galaxy: TGalaxy);
var
  I: Integer;
  Found: Boolean;
  Item: TItem;
  Entry: PStorageEntry;
begin
  inherited ResolveLoadedReferences(Galaxy);
  for I := 0 to StorageEntries.Count - 1 do
  begin
    Entry := StorageEntries[I];
    if Cardinal(Entry.LocationOwner) and StoredItemPlanetFlag <> 0 then
      Entry.LocationOwner := Galaxy.IdToPlanet(Cardinal(Entry.LocationOwner) and TaggedObjectIdMask)
    else
      Entry.LocationOwner := Galaxy.IdToShip(Cardinal(Entry.LocationOwner), True);
    Entry.Item.ResolveLoadedReferences(Galaxy);
  end;
  for I := 0 to Satellites.Count - 1 do
    TSatellite(Satellites[I]).ResolveLoadedReferences(Galaxy);
  I := 0;
  while PiratePartners.Count > I do
  begin
    PiratePartners[I] := Galaxy.IdToShip(Cardinal(PiratePartners[I]), False);
    if PiratePartners[I] <> nil then
      Inc(I)
    else
      PiratePartners.Delete(I);
  end;
  if QueuedTravelTarget <> nil then
    QueuedTravelTarget := Galaxy.IdToStar(Cardinal(QueuedTravelTarget));
  if RuinsMode > 0 then
    RuinsProxy.CurrentStar := CurrentStar;
  if RuinsSavedPlanet <> nil then
    RuinsSavedPlanet := Galaxy.IdToPlanet(Cardinal(RuinsSavedPlanet)) as TPlanet;
  if RuinsSavedDockedTo <> nil then
    RuinsSavedDockedTo := Galaxy.IdToShip(Cardinal(RuinsSavedDockedTo), True) as TShip;
  if (LoadedSaveVersion < 146) and (CurrentPlanet = nil) and (DockedTo = nil) then
  begin
    Found := False;
    for I := 1 to Inventory.Count - 1 do
    begin
      Item := Inventory[I];
      if (Item is TEngine) and (TEngine(Item).TechLevel <= 7) then
      begin
        Found := True;
        Break;
      end;
    end;
    if not Found then
    begin
      if GetEngine <> nil then
        UnequipItem(GetEngine);
      CreateAndEquipEngine(EngineBaseSize, 3, OwnerId);
    end;
    Found := False;
    for I := 1 to Inventory.Count - 1 do
    begin
      Item := Inventory[I];
      if (Item is TFuelTanks) and (TFuelTanks(Item).TechLevel <= 7) then
      begin
        Found := True;
        Break;
      end;
    end;
    if not Found then
    begin
      if GetFuelTanks <> nil then
        UnequipItem(GetFuelTanks);
      CreateAndEquipFuelTanks(FuelTanksBaseSize, 3, OwnerId);
    end;
  end;
end;

procedure TPlayer.SaveToBlock(Block: TBlockParEC);
var
  I: TProgramIndex;
begin
  Block.AddParam(DecodeTextW('InChukriSotoanriIndo'), WideString(IntToStr(CurrentStar.Id))); // 'ICurStarId'
  inherited SaveToBlock(Block);
  Block.AddParam(DecodeTextW('D5eyb7tn'), WideString(IntToStr(DebtAmount))); // 'Debt'
  Block.AddParam(DecodeTextW('DDe3bgt5Dha6t7ej'), WideString(IntToStr(DebtDueTurn))); // 'DebtDate'
  Block.AddParam(DecodeTextW('Dbe5bht6C7njt8'), WideString(IntToStr(DebtDefaultCount))); // 'DebtCnt'
  Block.AddParam(DecodeTextW('D0ehp7ojsgi4td'), WideString(IntToStr(DepositAmount))); // 'Deposit'
  Block.AddParam(DecodeTextW('Dbe5p7ojsriet4Dga6t7ek'), WideString(IntToStr(DepositStartTurn))); // 'DepositDate'
  Block.AddParam(DecodeTextW('D0ebp5o3sfi3t5Dha7y8'), WideString(IntToStr(DepositDayCount))); // 'DepositDay'
  Block.AddParam(DecodeTextW('Dpeupto5seiwtfPye6rucieon9t'), WideString(FloatToStr(DepositInterestRate))); // 'DepositPercent'
  Block.AddParam(DecodeTextW('Mmejd6Ptoel4i6c7yi'), WideString(IntToStr(MedicalPolicyTicks))); // 'MedPolicy'
  for I := Low(ProgramCounts) to High(ProgramCounts) do
    Block.AddParam(ProgramNames[I], WideString(IntToStr(ProgramCounts[I])));
  Block.AddParam(DecodeTextW('Emxjp7D8o5m'), WideString(IntToStr(ExperienceByDominators))); // 'ExpDom'
  Block.AddParam(DecodeTextW('E3xrp5P6i7r'), WideString(IntToStr(ExperienceByPirates))); // 'ExpPir'
  Block.AddParam(DecodeTextW('Emx8p7C4oga6'), WideString(IntToStr(ExperienceByNormals))); // 'ExpCoa'
  Block.AddParam(DecodeTextW('Ekx7peTwr3af'), WideString(IntToStr(ExperienceByTraderCareer))); // 'ExpTra'
end;

procedure TPlayer.LoadFromBlock(Block: TBlockParEC);
var
  I: TProgramIndex;
begin
  inherited LoadFromBlock(Block);
  DebtAmount := StrToInt(AnsiString(Block.GetParam(DecodeTextW('D5eyb7tn')))); // 'Debt'
  DebtDueTurn := StrToInt(AnsiString(Block.GetParam(DecodeTextW('DDe3bgt5Dha6t7ej')))); // 'DebtDate'
  DebtDefaultCount := StrToInt(AnsiString(Block.GetParam(DecodeTextW('Dbe5bht6C7njt8')))); // 'DebtCnt'
  DepositAmount := StrToInt(AnsiString(Block.GetParam(DecodeTextW('D0ehp7ojsgi4td')))); // 'Deposit'
  DepositStartTurn := StrToInt(AnsiString(Block.GetParam(DecodeTextW('Dbe5p7ojsriet4Dga6t7ek')))); // 'DepositDate'
  DepositDayCount := StrToInt(AnsiString(Block.GetParam(DecodeTextW('D0ebp5o3sfi3t5Dha7y8')))); // 'DepositDay'
  DepositInterestRate := ExtractDecimalToSingleW(Block.GetParam(DecodeTextW('Dpeupto5seiwtfPye6rucieon9t'))); // 'DepositPercent'
  MedicalPolicyTicks := StrToInt(AnsiString(Block.GetParam(DecodeTextW('Mmejd6Ptoel4i6c7yi')))); // 'MedPolicy'
  for I := Low(ProgramCounts) to High(ProgramCounts) do
    ProgramCounts[I] := StrToInt(AnsiString(Block.GetParam(ProgramNames[I])));
  ExperienceByDominators := StrToInt(AnsiString(Block.GetParam(DecodeTextW('Emxjp7D8o5m')))); // 'ExpDom'
  ExperienceByPirates := StrToInt(AnsiString(Block.GetParam(DecodeTextW('E3xrp5P6i7r')))); // 'ExpPir'
  ExperienceByNormals := StrToInt(AnsiString(Block.GetParam(DecodeTextW('Emx8p7C4oga6')))); // 'ExpCoa'
  ExperienceByTraderCareer := StrToInt(AnsiString(Block.GetParam(DecodeTextW('Ekx7peTwr3af')))); // 'ExpTra'
end;

procedure TPlayer.InitializePlayerAtPlanet(Planet: TPlanet; InitialMoney, CharacterPreset: Integer);
begin
  inherited InitializeAtPlanet(Planet, InitialMoney);
  BaseNodes := RoundAndTruncateToTens(BaseNodes * GalaxyDifficultyTuning[Galaxy.DifficultyLevels[7]].ArcadeRewardScale);
  PreferredCareer := rcTrader;
  CareerStatus[rcTrader] := 0;
  CareerStatus[rcWarrior] := 0;
  CareerStatus[rcPirate] := 0;
  EminentProgress[rcTrader] := 0;
  EminentProgress[rcPirate] := 0;
  EminentProgress[rcWarrior] := 0;
  BaseSkills[psAccuracy] := 0;
  BaseSkills[psManeuverability] := 0;
  BaseSkills[psTechnical] := 0;
  BaseSkills[psTrading] := 0;
  BaseSkills[psCharisma] := 0;
  BaseSkills[psLeadership] := 0;
end;

procedure TPlayer.EnterRescueCapsule;
var
  I, Dropped, Damaged: Integer;
  Item: TItem;
begin
  CapsuleDay := Max(1, Galaxy.CurrentTurn);
  CapsuleDue := False;
  Dropped := 0;
  Damaged := 0;
  for I := Inventory.Count - 1 downto 0 do
  begin
    Item := Inventory[I];
    // The installed equipment stays on the wreck, badly damaged; the rest of the hold floats away.
    if (Item is TEquipment) and (TEquipment(Item).EquippedFlag <> 0) then
    begin
      if Item <> GetHull then
      begin
        TEquipment(Item).ConditionPercent := Min(TEquipment(Item).ConditionPercent,
            NextRandomIntRange(CoopCapsuleConditionMin, CoopCapsuleConditionMax, RandomState));
        Inc(Damaged);
      end;
      Continue;
    end;
    if DropCarriedItemAsMovingLoot(Item) then
      Inc(Dropped);
  end;
  DropAllCargoGoods;
  GetHull.HullPoints := 1;
  OrderNone(True);
  EnemyShip := nil;
  PartnerShip := nil;
  FollowTarget := nil;
  AutomaticControl := False;
  AfterburnerActive := False;
  for I := 1 to WeaponCount do
    Weapons[I].Target := nil;
  RefreshDerivedStats(True);
  LogGameMessage(gllInfo, 'capsule', WideFormat('%s was destroyed in %s on day %d: rescue capsule, %d items dropped, %d damaged, rescue in %d days',
      [Name, CurrentStar.Name, Galaxy.CurrentTurn, Dropped, Damaged, CapsuleDaysLeft]));
end;

procedure TPlayer.RescueFromCapsule;
var
  I, J, Fee: Integer;
  Star, Target: TStar;
  Planet, Best: TPlanet;
  Distance, BestDistance: Single;
  OwnRace, BestOwnRace: Boolean;
begin
  Best := nil;
  BestDistance := 1e30;
  BestOwnRace := False;
  for I := 0 to Galaxy.Stars.Count - 1 do
  begin
    Star := Galaxy.Stars[I];
    if Star.ControlFaction <> sfCoalition then
      Continue;
    Distance := PointDistanceSquared(CurrentStar.Position, Star.Position);
    for J := 0 to Star.Planets.Count - 1 do
    begin
      Planet := Star.Planets[J];
      if not (Planet.OwnerId in PlanetOwnerMasks.Coalition) then
        Continue;
      OwnRace := Planet.OwnerId = OwnerId;
      if (OwnRace and not BestOwnRace) or ((OwnRace = BestOwnRace) and (Distance < BestDistance)) then
      begin
        Best := Planet;
        BestDistance := Distance;
        BestOwnRace := OwnRace;
      end;
    end;
  end;
  if Best = nil then
  begin
    LogGameMessage(gllWarning, 'capsule', WideFormat('%s: no planet for the rescue service, the capsule waits', [Name]));
    Exit;
  end;
  Fee := CapsuleRescueFee(CapsuleCalled);
  SetMoney(Money - Fee);
  Target := Best.CurrentStar;
  LandFromCapsule(Target, Best, nil);
  LogGameMessage(gllInfo, 'capsule', WideFormat('%s rescued on day %d: landed on %s in %s, hull %d, fee %d, money left %d',
      [Name, Galaxy.CurrentTurn, Best.Name, Target.Name, GetHull.HullPoints, Fee, Money]));
end;

procedure TPlayer.LandFromCapsule(Star: TStar; Planet: TPlanet; Station: TShip);
begin
  // The wreck is towed along: its hull patched up just enough to fly.
  GetHull.HullPoints := Max(GetHull.HullPoints, GetHull.Weight * CoopCapsuleHullPercent div 100);
  CurrentStar.HandleObjectLeavingStar(Self);
  if Star <> CurrentStar then
  begin
    TransferToStar(Star);
    if GetPlayer = Self then
      PlayerStar := Star;
  end;
  OrderNone(True);
  DockedTo := Station;
  CurrentPlanet := Planet;
  if Planet <> nil then
    Position := Planet.GetPosition
  else if Station.CurrentPlanet <> nil then
    Position := Station.CurrentPlanet.GetPosition
  else
    Position := Station.Position;
  CapsuleDay := 0;
  CapsuleCalled := False;
  CapsuleDue := False;
  CapsuleCarrier := nil;
  RefreshDerivedStats(True);
  CalculateWealth;
end;

procedure TPlayer.BoardCapsule(Carrier: TPlayer);
begin
  CapsuleCarrier := Carrier;
  // The carrier has reached the capsule: it stops there.
  if (Carrier.Order = soFollowShip) and (Carrier.OrderTarget = Self) then
    Carrier.OrderNone(False);
  if Carrier.FollowTarget = Self then
    Carrier.FollowTarget := nil;
  LogGameMessage(gllInfo, 'capsule', WideFormat('%s takes the capsule of %s on board in %s on day %d',
      [Carrier.Name, Name, CurrentStar.Name, Galaxy.CurrentTurn]));
end;

procedure TPlayer.DeliverCapsule;
var
  Carrier: TPlayer;
  Fee: Integer;
  Place: UnicodeString;
begin
  Carrier := CapsuleCarrier;
  Fee := CapsuleCarryFee;
  SetMoney(Money - Fee);
  Carrier.SetMoney(Carrier.Money + Fee);
  Carrier.CalculateWealth;
  LandFromCapsule(Carrier.CurrentStar, Carrier.CurrentPlanet, Carrier.DockedTo);
  if CurrentPlanet <> nil then
    Place := CurrentPlanet.Name
  else
    Place := WideFormat('station %d', [DockedTo.Id]);
  LogGameMessage(gllInfo, 'capsule', WideFormat('%s brought the capsule of %s to %s in %s on day %d: hull %d, fee %d to %s, money left %d',
      [Carrier.Name, Name, Place, CurrentStar.Name, Galaxy.CurrentTurn, GetHull.HullPoints, Fee, Carrier.Name, Money]));
end;

procedure TPlayer.FollowCapsuleCarrier;
var
  Carrier: TPlayer;
begin
  Carrier := CapsuleCarrier;
  if Carrier.InHyperspace or (Carrier.CurrentStar = nil) then
    Exit;
  if Carrier.CurrentStar <> CurrentStar then
  begin
    CurrentStar.HandleObjectLeavingStar(Self);
    TransferToStar(Carrier.CurrentStar);
    if GetPlayer = Self then
      PlayerStar := CurrentStar;
    LogGameMessage(gllInfo, 'capsule', WideFormat('the capsule of %s goes with %s to %s',
        [Name, Carrier.Name, CurrentStar.Name]));
  end;
  Position := Carrier.Position;
end;

function TPlayer.CapsuleCarryFee: Integer;
begin
  Result := Max(0, Int64(Money) * CoopCapsuleCarryFeePercent div 100);
end;

function TPlayer.CapsuleRescueFee(Called: Boolean): Integer;
begin
  Result := Int64(Money) * Galaxy.CoopCapsuleFeePercent div 100;
  if Called then
    Result := Min(Money, Result * Galaxy.CoopCapsuleCallFactor);
end;

function TPlayer.CapsuleDaysLeft: Integer;
begin
  Result := 0;
  if CapsuleDay > 0 then
    Result := Max(0, Galaxy.CoopCapsuleDays - (Galaxy.CurrentTurn - CapsuleDay));
end;

function TPlayer.RescueDue: Boolean;
begin
  Result := (CapsuleDay > 0) and (CapsuleCalled or (CapsuleDaysLeft <= 0));
end;

function TPlayer.CallRescueNow: Boolean;
begin
  Result := (CapsuleDay > 0) and not CapsuleCalled;
  if not Result then
    Exit;
  // The rescue comes at the end of this day (TGalaxy.PayTimeDebts).
  CapsuleCalled := True;
  LogGameMessage(gllInfo, 'capsule', WideFormat('%s calls the rescue service on day %d, fee %d',
      [Name, Galaxy.CurrentTurn, CapsuleRescueFee(True)]));
end;

procedure TPlayer.ApplyCharacterPreset(Planet: TPlanet; InitialMoney, CharacterPreset: Integer);
var
  I, Quantity: Integer;
  Kind: TItemType;
  Item: TObject;
  Entry: PStorageEntry;
begin
  for I := Inventory.Count - 1 downto 0 do
  begin
    Item := Inventory[I];
    Inventory.Delete(I);
    Item.Free;
  end;
  for Kind := Low(EquipmentCache.Slots) to High(EquipmentCache.Slots) do
    EquipmentCache.Slots[Kind] := nil;
  for I := 1 to 5 do
    Weapons[I] := nil;
  WeaponCount := 0;
  case Ord(OwnerId) * 5 + CharacterPreset of
    1:
    begin
      SetMoney(RoundAndTruncateToTens(SeededRandomFloatRange(Galaxy.GenerationSeed, 0.2, 0.3) * InitialMoney));
      ChangePlanetRelations(nil, rcmCapAt, 20, [oiFeyan, oiGaal]);
      CreateAndEquipHull(NextRandomIntRange(250, 270, RandomState), 2, OwnerId, -1, False);
      CreateAndEquipFuelTanks(Round(FuelTanksBaseSize * EquipmentSizeFactors[5]), 1, OwnerId);
      CreateAndEquipEngine(Round(EngineBaseSize * EquipmentSizeFactors[2]), 1, OwnerId);
      CreateAndEquipRadar(Round(RadarBaseSize * EquipmentSizeFactors[2]), 1, OwnerId);
      CreateAndEquipCargoHook(Round(CargoHookBaseSize * EquipmentSizeFactors[2]), 1, OwnerId);
      CreateAndEquipWeapon(t_IndustrialLaser, Round(WeaponInfos[t_IndustrialLaser].AverageSize * EquipmentSizeFactors[1]), 3, OwnerId);
      CreateAndEquipWeapon(
          t_FragmentationCannon,
          Round(WeaponInfos[t_FragmentationCannon].AverageSize * EquipmentSizeFactors[2]),
          2,
          OwnerId
      );
    end;
    2:
    begin
      SetMoney(RoundAndTruncateToTens(SeededRandomFloatRange(Galaxy.GenerationSeed, 0.5, 0.9) * InitialMoney));
      ChangePlanetRelations(nil, rcmCapAt, 1, [oiFeyan, oiGaal]);
      ChangePlanetRelations(nil, rcmIncrease, 40, [oiPeleng, oiHuman]);
      CreateAndEquipHull(NextRandomIntRange(240, 270, RandomState), 1, OwnerId, -1, False);
      CreateAndEquipFuelTanks(Round(FuelTanksBaseSize * EquipmentSizeFactors[5]), 1, OwnerId);
      CreateAndEquipEngine(Round(EngineBaseSize * EquipmentSizeFactors[2]), 1, OwnerId);
      CreateAndEquipRadar(Round(RadarBaseSize * EquipmentSizeFactors[2]), 1, OwnerId);
      CreateAndEquipCargoHook(Round(CargoHookBaseSize * EquipmentSizeFactors[1]), 1, OwnerId);
      CreateAndEquipWeapon(
          t_FragmentationCannon,
          Round(WeaponInfos[t_FragmentationCannon].AverageSize * EquipmentSizeFactors[2]),
          3,
          OwnerId
      );
      CreateAndEquipWeapon(t_Flux, Round(WeaponInfos[t_Flux].AverageSize * EquipmentSizeFactors[2]), 2, OwnerId);
    end;
    3:
    begin
      SetMoney(RoundAndTruncateToTens(SeededRandomFloatRange(Galaxy.GenerationSeed, 1.2, 1.4) * InitialMoney));
      ChangePlanetRelations(nil, rcmRaiseTo, 70, [oiMaloc, oiPeleng, oiHuman, oiFeyan, oiGaal]);
      CreateAndEquipHull(NextRandomIntRange(290, 320, RandomState), 1, OwnerId, -1, False);
      CreateAndEquipFuelTanks(Round(FuelTanksBaseSize * EquipmentSizeFactors[5]), 1, OwnerId);
      GetFuelTanks.ConditionPercent := NextRandomIntRange(20, 80, RandomState);
      CreateAndEquipEngine(Round(EngineBaseSize * EquipmentSizeFactors[2]), 1, OwnerId);
      GetEngine.ConditionPercent := NextRandomIntRange(20, 80, RandomState);
      CreateAndEquipRadar(Round(RadarBaseSize * EquipmentSizeFactors[1]), 1, OwnerId);
      GetRadar.ConditionPercent := NextRandomIntRange(20, 80, RandomState);
      CreateAndEquipCargoHook(Round(CargoHookBaseSize * EquipmentSizeFactors[1]), 2, OwnerId);
      GetCargoHook.ConditionPercent := NextRandomIntRange(20, 80, RandomState);
      CreateAndEquipWeapon(t_IndustrialLaser, Round(WeaponInfos[t_IndustrialLaser].AverageSize * EquipmentSizeFactors[2]), 1, OwnerId)
              .ConditionPercent :=
          NextRandomIntRange(20, 80, RandomState);
    end;
    4:
    begin
      SetMoney(RoundAndTruncateToTens(SeededRandomFloatRange(Galaxy.GenerationSeed, 0.9, 1.1) * InitialMoney));
      ChangePlanetRelations(nil, rcmCapAt, 5, [oiFeyan, oiGaal]);
      CreateAndEquipHull(NextRandomIntRange(230, 250, RandomState), 2, OwnerId, -1, False);
      CreateAndEquipFuelTanks(Round(FuelTanksBaseSize * EquipmentSizeFactors[5]), 1, OwnerId);
      CreateAndEquipEngine(Round(EngineBaseSize * EquipmentSizeFactors[2]), 1, OwnerId);
      CreateAndEquipRadar(Round(RadarBaseSize * EquipmentSizeFactors[2]), 1, OwnerId);
      CreateAndEquipCargoHook(Round(CargoHookBaseSize * EquipmentSizeFactors[2]), 2, OwnerId);
      CreateAndEquipWeapon(
          t_FragmentationCannon,
          Round(WeaponInfos[t_FragmentationCannon].AverageSize * EquipmentSizeFactors[2]),
          2,
          OwnerId
      );
      CreateAndEquipWeapon(t_Flux, Round(WeaponInfos[t_Flux].AverageSize * EquipmentSizeFactors[3]), 2, OwnerId);
    end;
    5:
    begin
      SetMoney(RoundAndTruncateToTens(SeededRandomFloatRange(Galaxy.GenerationSeed, 1.9, 2.1) * InitialMoney));
      ChangePlanetRelations(nil, rcmCapAt, 5, [oiPeleng, oiFeyan]);
      CreateAndEquipHull(NextRandomIntRange(210, 230, RandomState), 1, OwnerId, -1, False);
      CreateAndEquipFuelTanks(Round(FuelTanksBaseSize * EquipmentSizeFactors[4]), 1, OwnerId);
      CreateAndEquipEngine(Round(EngineBaseSize * EquipmentSizeFactors[1]), 3, OwnerId);
      CreateAndEquipRadar(Round(RadarBaseSize * EquipmentSizeFactors[2]), 1, OwnerId);
      CreateAndEquipCargoHook(Round(CargoHookBaseSize * EquipmentSizeFactors[2]), 1, OwnerId);
      CreateAndEquipWeapon(t_IndustrialLaser, Round(WeaponInfos[t_IndustrialLaser].AverageSize * EquipmentSizeFactors[3]), 1, OwnerId);
    end;
    6:
    begin
      SetMoney(RoundAndTruncateToTens(SeededRandomFloatRange(Galaxy.GenerationSeed, 2.3, 2.5) * InitialMoney));
      ChangePlanetRelations(nil, rcmCapAt, 25, [oiMaloc, oiFeyan]);
      CreateAndEquipHull(NextRandomIntRange(210, 230, RandomState), 1, OwnerId, -1, False);
      CreateAndEquipFuelTanks(Round(FuelTanksBaseSize * EquipmentSizeFactors[4]), 1, OwnerId);
      CreateAndEquipEngine(Round(EngineBaseSize * EquipmentSizeFactors[1]), 3, OwnerId);
      CreateAndEquipRadar(Round(RadarBaseSize * EquipmentSizeFactors[2]), 1, OwnerId);
      CreateAndEquipCargoHook(Round(CargoHookBaseSize * EquipmentSizeFactors[2]), 1, OwnerId);
      CreateAndEquipWeapon(t_IndustrialLaser, Round(WeaponInfos[t_IndustrialLaser].AverageSize * EquipmentSizeFactors[3]), 1, OwnerId);
    end;
    7:
    begin
      SetMoney(RoundAndTruncateToTens(SeededRandomFloatRange(Galaxy.GenerationSeed, 1.4, 2.0) * InitialMoney));
      ChangePlanetRelations(nil, rcmCapAt, 30, [oiMaloc, oiHuman, oiFeyan, oiGaal]);
      ChangePlanetRelations(nil, rcmCapAt, 60, [oiPeleng]);
      CreateAndEquipHull(NextRandomIntRange(230, 260, RandomState), 1, OwnerId, -1, False);
      CreateAndEquipFuelTanks(Round(FuelTanksBaseSize * EquipmentSizeFactors[5]), 1, OwnerId);
      CreateAndEquipEngine(Round(EngineBaseSize * EquipmentSizeFactors[1]), 2, OwnerId);
      CreateAndEquipRadar(Round(RadarBaseSize * EquipmentSizeFactors[2]), 2, OwnerId);
      CreateAndEquipCargoHook(Round(CargoHookBaseSize * EquipmentSizeFactors[2]), 1, OwnerId);
      CreateAndEquipWeapon(t_IndustrialLaser, Round(WeaponInfos[t_IndustrialLaser].AverageSize * EquipmentSizeFactors[2]), 2, OwnerId);
      CreateAndEquipWeapon(t_IndustrialLaser, Round(WeaponInfos[t_IndustrialLaser].AverageSize * EquipmentSizeFactors[2]), 2, OwnerId);
      CreateAndEquipWeapon(
          t_FragmentationCannon,
          Round(WeaponInfos[t_FragmentationCannon].AverageSize * EquipmentSizeFactors[3]),
          1,
          OwnerId
      );
    end;
    8:
    begin
      SetMoney(RoundAndTruncateToTens(SeededRandomFloatRange(Galaxy.GenerationSeed, 0.9, 1.1) * InitialMoney));
      ChangePlanetRelations(nil, rcmRaiseTo, 50, [oiPeleng, oiHuman, oiFeyan, oiGaal]);
      CreateAndEquipHull(NextRandomIntRange(280, 320, RandomState), 1, OwnerId, -1, False);
      CreateAndEquipFuelTanks(Round(FuelTanksBaseSize * EquipmentSizeFactors[5]), 1, OwnerId);
      GetFuelTanks.ConditionPercent := NextRandomIntRange(20, 80, RandomState);
      CreateAndEquipEngine(Round(EngineBaseSize * EquipmentSizeFactors[2]), 1, OwnerId);
      GetEngine.ConditionPercent := NextRandomIntRange(20, 80, RandomState);
      CreateAndEquipRadar(Round(RadarBaseSize * EquipmentSizeFactors[2]), 2, OwnerId);
      GetRadar.ConditionPercent := NextRandomIntRange(20, 80, RandomState);
      CreateAndEquipCargoHook(Round(CargoHookBaseSize * EquipmentSizeFactors[1]), 2, OwnerId);
      GetCargoHook.ConditionPercent := NextRandomIntRange(20, 80, RandomState);
      CreateAndEquipWeapon(
                  t_FragmentationCannon,
                  Round(WeaponInfos[t_FragmentationCannon].AverageSize * EquipmentSizeFactors[2]),
                  3,
                  OwnerId)
              .ConditionPercent :=
          NextRandomIntRange(20, 80, RandomState);
    end;
    9:
    begin
      SetMoney(RoundAndTruncateToTens(SeededRandomFloatRange(Galaxy.GenerationSeed, 1.9, 2.0) * InitialMoney));
      ChangePlanetRelations(nil, rcmCapAt, 30, [oiHuman, oiFeyan]);
      CreateAndEquipHull(NextRandomIntRange(250, 270, RandomState), 1, OwnerId, -1, False);
      CreateAndEquipFuelTanks(Round(FuelTanksBaseSize * EquipmentSizeFactors[5]), 1, OwnerId);
      CreateAndEquipEngine(Round(EngineBaseSize * EquipmentSizeFactors[1]), 2, OwnerId);
      CreateAndEquipRadar(Round(RadarBaseSize * EquipmentSizeFactors[2]), 1, OwnerId);
      CreateAndEquipCargoHook(Round(CargoHookBaseSize * EquipmentSizeFactors[2]), 1, OwnerId);
      CreateAndEquipWeapon(t_IndustrialLaser, Round(WeaponInfos[t_IndustrialLaser].AverageSize * EquipmentSizeFactors[2]), 2, OwnerId);
      New(Entry);
      Self.StorageEntries.Add(Entry);
      Entry.Item := TGoods.Create;
      Quantity := NextRandomIntRange(7, 17, RandomState);
      (Entry.Item as TGoods).Init(t_Luxury, Quantity);
      Entry.Item.Cost := Quantity * (GoodsMarket[Ord(t_Luxury)].AveragePrice div 4);
      if Self.DockedTo <> nil then
        Entry.LocationOwner := Self.DockedTo
      else
        Entry.LocationOwner := Self.CurrentPlanet;
      Entry.SlotIndex := 0;
    end;
    10:
    begin
      SetMoney(RoundAndTruncateToTens(SeededRandomFloatRange(Galaxy.GenerationSeed, 0.9, 1.1) * InitialMoney));
      ChangePlanetRelations(nil, rcmCapAt, NextRandomIntRange(10, 35, RandomState), [oiHuman]);
      ChangePlanetRelations(nil, rcmCapAt, NextRandomIntRange(10, 35, RandomState), [oiFeyan]);
      ChangePlanetRelations(nil, rcmCapAt, NextRandomIntRange(10, 35, RandomState), [oiGaal]);
      CreateAndEquipHull(NextRandomIntRange(250, 270, RandomState), 1, OwnerId, -1, False);
      CreateAndEquipFuelTanks(Round(FuelTanksBaseSize * EquipmentSizeFactors[5]), 1, OwnerId);
      GetFuelTanks.ConditionPercent := NextRandomIntRange(20, 80, RandomState);
      CreateAndEquipEngine(Round(EngineBaseSize * EquipmentSizeFactors[2]), 1, OwnerId);
      GetEngine.ConditionPercent := NextRandomIntRange(20, 80, RandomState);
      CreateAndEquipRadar(Round(RadarBaseSize * EquipmentSizeFactors[2]), 2, OwnerId);
      GetRadar.ConditionPercent := NextRandomIntRange(20, 80, RandomState);
      CreateAndEquipCargoHook(Round(CargoHookBaseSize * EquipmentSizeFactors[1]), 2, OwnerId);
      GetCargoHook.ConditionPercent := NextRandomIntRange(20, 80, RandomState);
      CreateAndEquipWeapon(t_MissileLauncher, Round(WeaponInfos[t_MissileLauncher].AverageSize * EquipmentSizeFactors[3]), 1, OwnerId)
              .ConditionPercent :=
          NextRandomIntRange(60, 90, RandomState);
      New(Entry);
      Self.StorageEntries.Add(Entry);
      Entry.Item := TGoods.Create;
      Quantity := NextRandomIntRange(4, 10, RandomState);
      (Entry.Item as TGoods).Init(t_Narcotics, Quantity);
      Entry.Item.Cost := Quantity * (GoodsMarket[Ord(t_Narcotics)].AveragePrice div 2);
      if Self.DockedTo <> nil then
        Entry.LocationOwner := Self.DockedTo
      else
        Entry.LocationOwner := Self.CurrentPlanet;
      Entry.SlotIndex := 0;
    end;
    11:
    begin
      SetMoney(RoundAndTruncateToTens(SeededRandomFloatRange(Galaxy.GenerationSeed, 0.3, 0.5) * InitialMoney));
      ChangePlanetRelations(nil, rcmCapAt, 15, [oiPeleng]);
      CreateAndEquipHull(NextRandomIntRange(210, 230, RandomState), 2, OwnerId, -1, False);
      CreateAndEquipFuelTanks(Round(FuelTanksBaseSize * EquipmentSizeFactors[5]), 1, OwnerId);
      CreateAndEquipEngine(Round(EngineBaseSize * EquipmentSizeFactors[3]), 1, OwnerId);
      CreateAndEquipRadar(Round(RadarBaseSize * EquipmentSizeFactors[2]), 1, OwnerId);
      CreateAndEquipCargoHook(Round(CargoHookBaseSize * EquipmentSizeFactors[2]), 1, OwnerId);
      CreateAndEquipDefGenerator(Round(DefGeneratorBaseSize * EquipmentSizeFactors[2]), 3, OwnerId);
      CreateAndEquipWeapon(t_IndustrialLaser, Round(WeaponInfos[t_IndustrialLaser].AverageSize * EquipmentSizeFactors[3]), 2, OwnerId);
      CreateAndEquipWeapon(
          t_FragmentationCannon,
          Round(WeaponInfos[t_FragmentationCannon].AverageSize * EquipmentSizeFactors[2]),
          2,
          OwnerId
      );
    end;
    12:
    begin
      SetMoney(RoundAndTruncateToTens(SeededRandomFloatRange(Galaxy.GenerationSeed, 1.5, 2.0) * InitialMoney));
      ChangePlanetRelations(nil, rcmRaiseTo, 90, [oiMaloc, oiPeleng]);
      CreateAndEquipHull(NextRandomIntRange(250, 270, RandomState), 2, OwnerId, -1, False);
      CreateAndEquipFuelTanks(Round(FuelTanksBaseSize * EquipmentSizeFactors[5]), 1, OwnerId);
      GetFuelTanks.ConditionPercent := NextRandomIntRange(20, 80, RandomState);
      CreateAndEquipEngine(Round(EngineBaseSize * EquipmentSizeFactors[2]), 1, OwnerId);
      GetEngine.ConditionPercent := NextRandomIntRange(20, 80, RandomState);
      CreateAndEquipRadar(Round(RadarBaseSize * EquipmentSizeFactors[1]), 1, OwnerId);
      GetRadar.ConditionPercent := NextRandomIntRange(20, 80, RandomState);
      CreateAndEquipCargoHook(Round(CargoHookBaseSize * EquipmentSizeFactors[2]), 1, OwnerId);
      GetCargoHook.ConditionPercent := NextRandomIntRange(20, 80, RandomState);
      CreateAndEquipWeapon(t_IndustrialLaser, Round(WeaponInfos[t_IndustrialLaser].AverageSize * EquipmentSizeFactors[3]), 1, OwnerId)
              .ConditionPercent :=
          NextRandomIntRange(20, 80, RandomState);
      New(Entry);
      Self.StorageEntries.Add(Entry);
      Entry.Item := TGoods.Create;
      Quantity := NextRandomIntRange(100, 200, RandomState);
      (Entry.Item as TGoods).Init(t_Minerals, Quantity);
      Entry.Item.Cost := Quantity * (GoodsMarket[Ord(t_Minerals)].AveragePrice div 2);
      if Self.DockedTo <> nil then
        Entry.LocationOwner := Self.DockedTo
      else
        Entry.LocationOwner := Self.CurrentPlanet;
      Entry.SlotIndex := 0;
    end;
    13:
    begin
      SetMoney(RoundAndTruncateToTens(SeededRandomFloatRange(Galaxy.GenerationSeed, 1.3, 1.5) * InitialMoney));
      ChangePlanetRelations(nil, rcmCapAt, 25, [oiMaloc]);
      ChangePlanetRelations(nil, rcmIncrease, 30, [oiPeleng, oiFeyan, oiGaal]);
      CreateAndEquipHull(NextRandomIntRange(280, 310, RandomState), 1, OwnerId, -1, False);
      CreateAndEquipFuelTanks(Round(FuelTanksBaseSize * EquipmentSizeFactors[5]), 1, OwnerId);
      CreateAndEquipEngine(Round(EngineBaseSize * EquipmentSizeFactors[2]), 1, OwnerId);
      CreateAndEquipRadar(Round(RadarBaseSize * EquipmentSizeFactors[2]), 1, OwnerId);
      CreateAndEquipScanner(Round(ScannerBaseSize * EquipmentSizeFactors[3]), 1, OwnerId);
      CreateAndEquipCargoHook(Round(CargoHookBaseSize * EquipmentSizeFactors[3]), 1, OwnerId);
      CreateAndEquipWeapon(t_IndustrialLaser, Round(WeaponInfos[t_IndustrialLaser].AverageSize * EquipmentSizeFactors[3]), 1, OwnerId);
    end;
    14:
    begin
      SetMoney(RoundAndTruncateToTens(SeededRandomFloatRange(Galaxy.GenerationSeed, 1.1, 1.3) * InitialMoney));
      ChangePlanetRelations(nil, rcmCapAt, 5, [oiPeleng, oiGaal]);
      CreateAndEquipHull(NextRandomIntRange(240, 260, RandomState), 1, OwnerId, -1, False);
      CreateAndEquipFuelTanks(Round(FuelTanksBaseSize * EquipmentSizeFactors[5]), 1, OwnerId);
      CreateAndEquipEngine(Round(EngineBaseSize * EquipmentSizeFactors[3]), 1, OwnerId);
      CreateAndEquipRadar(Round(RadarBaseSize * EquipmentSizeFactors[3]), 3, OwnerId);
      CreateAndEquipScanner(Round(ScannerBaseSize * EquipmentSizeFactors[3]), 1, OwnerId);
      CreateAndEquipCargoHook(Round(CargoHookBaseSize * EquipmentSizeFactors[3]), 1, OwnerId);
      CreateAndEquipWeapon(t_IndustrialLaser, Round(WeaponInfos[t_IndustrialLaser].AverageSize * EquipmentSizeFactors[3]), 2, OwnerId);
      CreateAndEquipWeapon(
          t_FragmentationCannon,
          Round(WeaponInfos[t_FragmentationCannon].AverageSize * EquipmentSizeFactors[4]),
          2,
          OwnerId
      );
    end;
    15:
    begin
      SetMoney(RoundAndTruncateToTens(SeededRandomFloatRange(Galaxy.GenerationSeed, 0.2, 0.3) * InitialMoney));
      ChangePlanetRelations(nil, rcmCapAt, NextRandomIntRange(10, 35, RandomState), [oiMaloc]);
      ChangePlanetRelations(nil, rcmCapAt, NextRandomIntRange(10, 35, RandomState), [oiFeyan]);
      ChangePlanetRelations(nil, rcmCapAt, NextRandomIntRange(10, 35, RandomState), [oiGaal]);
      CreateAndEquipHull(NextRandomIntRange(250, 270, RandomState), 1, OwnerId, -1, False);
      CreateAndEquipFuelTanks(Round(FuelTanksBaseSize * EquipmentSizeFactors[5]), 1, OwnerId);
      CreateAndEquipEngine(Round(EngineBaseSize * EquipmentSizeFactors[2]), 2, OwnerId);
      CreateAndEquipRadar(Round(RadarBaseSize * EquipmentSizeFactors[3]), 1, OwnerId);
      CreateAndEquipCargoHook(Round(CargoHookBaseSize * EquipmentSizeFactors[3]), 1, OwnerId);
      CreateAndEquipWeapon(t_IndustrialLaser, Round(WeaponInfos[t_IndustrialLaser].AverageSize * EquipmentSizeFactors[4]), 2, OwnerId);
      CreateAndEquipWeapon(t_IndustrialLaser, Round(WeaponInfos[t_IndustrialLaser].AverageSize * EquipmentSizeFactors[3]), 3, OwnerId);
    end;
    16:
    begin
      SetMoney(RoundAndTruncateToTens(SeededRandomFloatRange(Galaxy.GenerationSeed, 0.2, 0.3) * InitialMoney));
      ChangePlanetRelations(nil, rcmRaiseTo, 70, [oiMaloc, oiPeleng, oiHuman, oiFeyan, oiGaal]);
      CreateAndEquipHull(NextRandomIntRange(250, 270, RandomState), 1, OwnerId, -1, False);
      CreateAndEquipFuelTanks(Round(FuelTanksBaseSize * EquipmentSizeFactors[5]), 1, OwnerId);
      CreateAndEquipEngine(Round(EngineBaseSize * EquipmentSizeFactors[2]), 1, OwnerId);
      CreateAndEquipRadar(Round(RadarBaseSize * EquipmentSizeFactors[3]), 1, OwnerId);
      CreateAndEquipCargoHook(Round(CargoHookBaseSize * EquipmentSizeFactors[3]), 1, OwnerId);
      CreateAndEquipWeapon(t_IndustrialLaser, Round(WeaponInfos[t_IndustrialLaser].AverageSize * EquipmentSizeFactors[3]), 3, OwnerId);
      CreateAndEquipWeapon(
          t_FragmentationCannon,
          Round(WeaponInfos[t_FragmentationCannon].AverageSize * EquipmentSizeFactors[3]),
          2,
          OwnerId
      );
      CreateAndEquipWeapon(t_Flux, Round(WeaponInfos[t_Flux].AverageSize * EquipmentSizeFactors[3]), 2, OwnerId);
    end;
    17:
    begin
      SetMoney(RoundAndTruncateToTens(SeededRandomFloatRange(Galaxy.GenerationSeed, 0.2, 0.3) * InitialMoney));
      ChangePlanetRelations(nil, rcmCapAt, 70, [oiMaloc, oiPeleng]);
      CreateAndEquipHull(NextRandomIntRange(230, 250, RandomState), 1, OwnerId, -1, False);
      CreateAndEquipFuelTanks(Round(FuelTanksBaseSize * EquipmentSizeFactors[5]), 1, OwnerId);
      CreateAndEquipEngine(Round(EngineBaseSize * EquipmentSizeFactors[3]), 2, OwnerId);
      CreateAndEquipRadar(Round(RadarBaseSize * EquipmentSizeFactors[3]), 1, OwnerId);
      CreateAndEquipCargoHook(Round(CargoHookBaseSize * EquipmentSizeFactors[3]), 1, OwnerId);
      CreateAndEquipWeapon(t_MissileLauncher, Round(WeaponInfos[t_MissileLauncher].AverageSize * EquipmentSizeFactors[3]), 2, OwnerId);
    end;
    18:
    begin
      SetMoney(RoundAndTruncateToTens(SeededRandomFloatRange(Galaxy.GenerationSeed, 0.8, 1.3) * InitialMoney));
      ChangePlanetRelations(nil, rcmRaiseTo, 70, [oiPeleng, oiHuman, oiFeyan, oiGaal]);
      ChangePlanetRelations(nil, rcmCapAt, 25, [oiMaloc]);
      CreateAndEquipHull(NextRandomIntRange(290, 320, RandomState), 1, OwnerId, -1, False).HullPoints :=
          NextRandomIntRange(50, 150, RandomState);
      CreateAndEquipFuelTanks(Round(FuelTanksBaseSize * EquipmentSizeFactors[5]), 1, OwnerId).ConditionPercent :=
          NextRandomIntRange(10, 50, RandomState);
      CreateAndEquipEngine(Round(EngineBaseSize * EquipmentSizeFactors[2]), 1, OwnerId).ConditionPercent :=
          NextRandomIntRange(10, 50, RandomState);
      CreateAndEquipRadar(Round(RadarBaseSize * EquipmentSizeFactors[1]), 1, OwnerId).ConditionPercent :=
          NextRandomIntRange(10, 50, RandomState);
      CreateAndEquipCargoHook(Round(CargoHookBaseSize * EquipmentSizeFactors[2]), 1, OwnerId).ConditionPercent :=
          NextRandomIntRange(10, 50, RandomState);
      CreateAndEquipWeapon(t_IndustrialLaser, Round(WeaponInfos[t_IndustrialLaser].AverageSize * EquipmentSizeFactors[4]), 1, OwnerId)
              .ConditionPercent :=
          NextRandomIntRange(10, 50, RandomState);
    end;
    19:
    begin
      SetMoney(RoundAndTruncateToTens(SeededRandomFloatRange(Galaxy.GenerationSeed, 0.2, 0.3) * InitialMoney));
      ChangePlanetRelations(nil, rcmCapAt, 15, [oiGaal]);
      CreateAndEquipHull(NextRandomIntRange(270, 290, RandomState), 1, OwnerId, -1, False);
      CreateAndEquipFuelTanks(Round(FuelTanksBaseSize * EquipmentSizeFactors[5]), 1, OwnerId);
      CreateAndEquipEngine(Round(EngineBaseSize * EquipmentSizeFactors[2]), 2, OwnerId);
      CreateAndEquipRadar(Round(RadarBaseSize * EquipmentSizeFactors[2]), 1, OwnerId);
      CreateAndEquipCargoHook(Round(CargoHookBaseSize * EquipmentSizeFactors[1]), 2, OwnerId);
      CreateAndEquipWeapon(
          t_FragmentationCannon,
          Round(WeaponInfos[t_FragmentationCannon].AverageSize * EquipmentSizeFactors[2]),
          3,
          OwnerId
      );
      CreateAndEquipWeapon(t_Flux, Round(WeaponInfos[t_Flux].AverageSize * EquipmentSizeFactors[3]), 2, OwnerId);
    end;
    20:
    begin
      SetMoney(RoundAndTruncateToTens(SeededRandomFloatRange(Galaxy.GenerationSeed, 0.2, 0.3) * InitialMoney));
      ChangePlanetRelations(nil, rcmCapAt, 5, [oiMaloc, oiHuman, oiGaal]);
      ChangePlanetRelations(nil, rcmCapAt, 90, [oiPeleng]);
      ChangePlanetRelations(nil, rcmCapAt, 60, [oiFeyan]);
      CreateAndEquipHull(NextRandomIntRange(230, 250, RandomState), 1, OwnerId, -1, False);
      CreateAndEquipFuelTanks(Round(FuelTanksBaseSize * EquipmentSizeFactors[5]), 1, OwnerId);
      CreateAndEquipEngine(Round(EngineBaseSize * EquipmentSizeFactors[3]), 1, OwnerId);
      CreateAndEquipRadar(Round(RadarBaseSize * EquipmentSizeFactors[2]), 1, OwnerId);
      CreateAndEquipCargoHook(Round(CargoHookBaseSize * EquipmentSizeFactors[2]), 1, OwnerId);
      CreateAndEquipWeapon(t_IndustrialLaser, Round(WeaponInfos[t_IndustrialLaser].AverageSize * EquipmentSizeFactors[2]), 1, OwnerId);
      New(Entry);
      Self.StorageEntries.Add(Entry);
      Entry.Item := TGoods.Create;
      Quantity := NextRandomIntRange(14, 20, RandomState);
      (Entry.Item as TGoods).Init(t_Narcotics, Quantity);
      Entry.Item.Cost := Quantity * (GoodsMarket[Ord(t_Narcotics)].AveragePrice div 2);
      if Self.DockedTo <> nil then
        Entry.LocationOwner := Self.DockedTo
      else
        Entry.LocationOwner := Self.CurrentPlanet;
      Entry.SlotIndex := 0;
    end;
    21:
    begin
      SetMoney(RoundAndTruncateToTens(SeededRandomFloatRange(Galaxy.GenerationSeed, 0.2, 0.3) * InitialMoney));
      ChangePlanetRelations(nil, rcmRaiseTo, 70, [oiMaloc, oiPeleng, oiHuman, oiFeyan, oiGaal]);
      CreateAndEquipHull(NextRandomIntRange(230, 250, RandomState), 2, OwnerId, -1, False);
      CreateAndEquipFuelTanks(Round(FuelTanksBaseSize * EquipmentSizeFactors[5]), 1, OwnerId);
      CreateAndEquipEngine(Round(EngineBaseSize * EquipmentSizeFactors[2]), 1, OwnerId);
      CreateAndEquipRadar(Round(RadarBaseSize * EquipmentSizeFactors[2]), 1, OwnerId);
      CreateAndEquipCargoHook(Round(CargoHookBaseSize * EquipmentSizeFactors[3]), 2, OwnerId);
      CreateAndEquipWeapon(t_IndustrialLaser, Round(WeaponInfos[t_IndustrialLaser].AverageSize * EquipmentSizeFactors[3]), 3, OwnerId);
      CreateAndEquipWeapon(
          t_FragmentationCannon,
          Round(WeaponInfos[t_FragmentationCannon].AverageSize * EquipmentSizeFactors[3]),
          2,
          OwnerId
      );
    end;
    22:
    begin
      SetMoney(RoundAndTruncateToTens(SeededRandomFloatRange(Galaxy.GenerationSeed, 1.2, 1.3) * InitialMoney));
      ChangePlanetRelations(nil, rcmRaiseTo, 60, [oiMaloc, oiPeleng, oiHuman, oiFeyan, oiGaal]);
      CreateAndEquipHull(NextRandomIntRange(220, 230, RandomState), 1, OwnerId, -1, False);
      CreateAndEquipFuelTanks(Round(FuelTanksBaseSize * EquipmentSizeFactors[5]), 1, OwnerId);
      CreateAndEquipEngine(Round(EngineBaseSize * EquipmentSizeFactors[3]), 1, OwnerId);
      CreateAndEquipRadar(Round(RadarBaseSize * EquipmentSizeFactors[3]), 1, OwnerId);
      CreateAndEquipScanner(Round(ScannerBaseSize * EquipmentSizeFactors[4]), 1, OwnerId);
      CreateAndEquipCargoHook(Round(CargoHookBaseSize * EquipmentSizeFactors[3]), 1, OwnerId);
      CreateAndEquipWeapon(t_IndustrialLaser, Round(WeaponInfos[t_IndustrialLaser].AverageSize * EquipmentSizeFactors[3]), 1, OwnerId);
    end;
    23:
    begin
      SetMoney(RoundAndTruncateToTens(SeededRandomFloatRange(Galaxy.GenerationSeed, 0.8, 1.2) * InitialMoney));
      ChangePlanetRelations(nil, rcmCapAt, 5, [oiMaloc]);
      CreateAndEquipHull(NextRandomIntRange(280, 310, RandomState), 1, OwnerId, -1, False);
      CreateAndEquipFuelTanks(Round(FuelTanksBaseSize * EquipmentSizeFactors[5]), 1, OwnerId);
      CreateAndEquipEngine(Round(EngineBaseSize * EquipmentSizeFactors[2]), 1, OwnerId);
      CreateAndEquipRadar(Round(RadarBaseSize * EquipmentSizeFactors[2]), 1, OwnerId);
      CreateAndEquipScanner(Round(ScannerBaseSize * EquipmentSizeFactors[2]), 1, OwnerId);
      CreateAndEquipCargoHook(Round(CargoHookBaseSize * EquipmentSizeFactors[3]), 1, OwnerId);
      CreateAndEquipWeapon(t_IndustrialLaser, Round(WeaponInfos[t_IndustrialLaser].AverageSize * EquipmentSizeFactors[2]), 1, OwnerId);
      New(Entry);
      Self.StorageEntries.Add(Entry);
      Entry.Item := TGoods.Create;
      Quantity := NextRandomIntRange(15, 30, RandomState);
      (Entry.Item as TGoods).Init(t_Luxury, Quantity);
      Entry.Item.Cost := Quantity * (GoodsMarket[Ord(t_Luxury)].AveragePrice div 2);
      if Self.DockedTo <> nil then
        Entry.LocationOwner := Self.DockedTo
      else
        Entry.LocationOwner := Self.CurrentPlanet;
      Entry.SlotIndex := 0;
    end;
    24:
    begin
      SetMoney(RoundAndTruncateToTens(SeededRandomFloatRange(Galaxy.GenerationSeed, 0.9, 1.2) * InitialMoney));
      ChangePlanetRelations(nil, rcmCapAt, 35, [oiMaloc, oiPeleng, oiHuman, oiFeyan]);
      CreateAndEquipHull(NextRandomIntRange(250, 260, RandomState), 1, OwnerId, -1, False);
      CreateAndEquipFuelTanks(Round(FuelTanksBaseSize * EquipmentSizeFactors[5]), 1, OwnerId);
      CreateAndEquipEngine(Round(EngineBaseSize * EquipmentSizeFactors[1]), 1, OwnerId);
      CreateAndEquipRadar(Round(RadarBaseSize * EquipmentSizeFactors[2]), 1, OwnerId);
      CreateAndEquipScanner(Round(ScannerBaseSize * EquipmentSizeFactors[2]), 1, OwnerId);
      CreateAndEquipCargoHook(Round(CargoHookBaseSize * EquipmentSizeFactors[3]), 2, OwnerId);
      CreateAndEquipRepairRobot(Round(RepairRobotBaseSize * EquipmentSizeFactors[3]), 2, OwnerId);
      CreateAndEquipWeapon(t_IndustrialLaser, Round(WeaponInfos[t_IndustrialLaser].AverageSize * EquipmentSizeFactors[3]), 1, OwnerId);
      New(Entry);
      Self.StorageEntries.Add(Entry);
      Entry.Item := TGoods.Create;
      Quantity := NextRandomIntRange(10, 20, RandomState);
      (Entry.Item as TGoods).Init(t_Alcohol, Quantity);
      Entry.Item.Cost := Quantity * (GoodsMarket[Ord(t_Alcohol)].AveragePrice div 2);
      if Self.DockedTo <> nil then
        Entry.LocationOwner := Self.DockedTo
      else
        Entry.LocationOwner := Self.CurrentPlanet;
      Entry.SlotIndex := 0;
    end;
    25:
    begin
      SetMoney(RoundAndTruncateToTens(SeededRandomFloatRange(Galaxy.GenerationSeed, 0.9, 1.2) * InitialMoney));
      ChangePlanetRelations(nil, rcmCapAt, 15, [oiMaloc, oiPeleng, oiFeyan]);
      CreateAndEquipHull(NextRandomIntRange(280, 300, RandomState), 1, OwnerId, -1, False);
      CreateAndEquipFuelTanks(Round(FuelTanksBaseSize * EquipmentSizeFactors[3]), 1, OwnerId);
      GetFuelTanks.ConditionPercent := NextRandomIntRange(10, 50, RandomState);
      CreateAndEquipEngine(Round(EngineBaseSize * EquipmentSizeFactors[1]), 2, OwnerId);
      GetEngine.ConditionPercent := NextRandomIntRange(10, 50, RandomState);
      CreateAndEquipRadar(Round(RadarBaseSize * EquipmentSizeFactors[2]), 1, OwnerId);
      GetRadar.ConditionPercent := NextRandomIntRange(10, 50, RandomState);
      CreateAndEquipCargoHook(Round(CargoHookBaseSize * EquipmentSizeFactors[2]), 1, OwnerId);
      GetCargoHook.ConditionPercent := NextRandomIntRange(10, 50, RandomState);
      CreateAndEquipWeapon(t_IndustrialLaser, Round(WeaponInfos[t_IndustrialLaser].AverageSize * EquipmentSizeFactors[2]), 1, OwnerId)
              .ConditionPercent :=
          NextRandomIntRange(10, 50, RandomState);
    end;
  end;
  GetHull.Weight :=
      RoundAndTruncateToTens(
          GetHull.Weight * HullCapacityScale / GalaxyDifficultyTuning[Galaxy.DifficultyLevels[7]].QuestTimeAndExperienceFactor
      );
  RefreshDerivedStats(True);
  while CargoFreeSpace < 15.0 / GalaxyDifficultyTuning[Galaxy.DifficultyLevels[7]].GoodsEventDurationFactor do
  begin
    Inc(GetHull.Weight, 5);
    RefreshDerivedStats(True);
  end;
  case Galaxy.DifficultyLevels[7] of
    0: Inc(GetHull.Weight, 30);
    1: Inc(GetHull.Weight, 10);
    2: Inc(GetHull.Weight, 5);
  end;
  GetHull.HullPoints := GetHull.Weight;
  RefreshDerivedStats(True);
  RefreshGraphicSize;
  RefreshAssignedItemSlots;
  HomePlanet.ChangeRelationToRanger(Self, 100);
  for I := 1 to 24 do
    StatusEffectSourceNames[TCaptainHealthEffect(I)] := '';
end;

procedure TPlayer.NextDay;
var
  SavedTextHuman: TObject;
  I, J, LastDisease, FirstDisease, TargetValue: Integer;
  LocationId: Cardinal;
  Found: Integer;
  Ship: TShip;
  Star: TStar;
  Item: TEquipment;
  Text: WideString;
  ResistanceFactor: Single;
  Binding: TScriptShip;
  LocalSeed: Cardinal;
  StimulantExcess, Stage: Integer;
begin
  SavedTextHuman := EnterTextHuman(Self);
  try
    Stage := 0;
    try
      if (Galaxy.CurrentTurn <= LastProcessedTurn) and (Galaxy.StasisModEnabled <> 1) then
        Exit;
      begin
        inherited NextDay;
        Stage := 1;
        if ScriptShipBindings <> nil then
        begin
          I := ScriptShipBindings.Count - 1;
          while I >= 0 do
          begin
            if ScriptShipBindings.Count <= I then
              I := ScriptShipBindings.Count - 1
            else
            begin
              Binding := ScriptShipBindings[I];
              if Binding.Script <> nil then
                Binding.Script.RunShipState(Binding);
              Dec(I);
            end;
          end;
        end;
        Stage := 2;
        if (Galaxy.CurrentTurn mod (((Integer(Galaxy.GenerationSeed) + Galaxy.CurrentTurn) div 1000) mod 10 + 2) = 0)
            and (DiseaseImmunity > 0) then
          Dec(DiseaseImmunity);
        if DiseaseImmunity > 100 then
          DiseaseImmunity := 100;
        if not InNormalSpace then
          AchievementStats.StarFuelCollected := 0;
        if MedicalPolicyTicks > 0 then
        begin
          Dec(MedicalPolicyTicks);
          LastMedicalPolicyTicks := MedicalPolicyTicks;
          if MedicalPolicyTicks = 0 then
            AddOrUpdatePlayerBubbleFor(Self, 
                pmGalaxyNews,
                Galaxy.CurrentTurn,
                PickLocalizedTextVariant('GalaxyNews.MedPolicy.End', Galaxy.CurrentTurn div 10),
                ''
            );
        end;
        if PendingPirateLicenseCash > 0 then
        begin
          GainExperience(Round(PendingPirateLicenseCash * CareerStatus[rcPirate] * 0.001), esNormalShips);
          Inc(PirateLicenseCash, PendingPirateLicenseCash);
          PendingPirateLicenseCash := 0;
          if PirateLicenseCash > MaxMonetaryValue then
            PirateLicenseCash := MaxMonetaryValue;
        end;
        if PirateLicenseTicks > 0 then
        begin
          Dec(PirateLicenseTicks);
          if PirateLicenseTicks = 0 then
            AddOrUpdatePlayerBubbleFor(Self, 
                pmGalaxyNews,
                Galaxy.CurrentTurn,
                PickLocalizedTextVariant('GalaxyNews.PirateLicense.End', Galaxy.CurrentTurn div 10),
                ''
            )
          else if Galaxy.ShipTypeCounts[rstDominion] <= 0 then
          begin
            Found := 0;
            for I := 0 to Galaxy.Stars.Count - 1 do
            begin
              Star := Galaxy.Stars[I];
              for J := 0 to Star.Ships.Count - 1 do
                if TShip(Star.Ships[J]).TypeId = rstDominion then
                begin
                  Inc(Found);
                  Break;
                end;
              if Found > 0 then
                Break;
            end;
            if Found = 0 then
            begin
              PirateLicenseTicks := 0;
              AddOrUpdatePlayerBubbleFor(Self, 
                  pmGalaxyNews,
                  Galaxy.CurrentTurn,
                  PickLocalizedTextVariant('GalaxyNews.PirateLicense.DeadAllCB', Galaxy.CurrentTurn div 10),
                  ''
              );
            end;
          end;
        end;
        if (PirateLicenseCash > 0) and (PirateLicenseTicks <= 0) then
        begin
          if PirateLicenseCash <= 1000 then
            PirateLicenseCash := 0
          else if PirateLicenseCash <= 20000 then
            Dec(PirateLicenseCash, 1000)
          else
            PirateLicenseCash := Round(PirateLicenseCash * 0.95);
        end;
        if Money < 0 then
          SetMoney(0)
        else if Money > MaxMonetaryValue then
          SetMoney(MaxMonetaryValue);
        Stage := 3;
        if InNormalSpace then
          for I := 0 to CurrentStar.Ships.Count - 1 do
          begin
            Ship := CurrentStar.Ships[I];
            if Ship.InNormalSpace then
              Ship.DaysSincePlayerSeen := 0;
          end;
        Stage := 4;
        for I := 0 to Inventory.Count - 1 do
        begin
          Item := Inventory[I];
          if (Item.ItemType = t_Engine) and (Item.EquippedFlag = 0) then
          begin
            if (Item as TEngine).OutputPercent + 10 > 100 then
              (Item as TEngine).OutputPercent := 100
            else
              Inc((Item as TEngine).OutputPercent, 10);
          end;
        end;
        Stage := 5;
        RechargeTransmitters;
        ApplyBioArtefactHealthEffects;
        RefreshNewsAtLocation;
        Stage := 6;
        if (CountActiveDiseases < 3)
            and (((CurrentPlanet <> nil) and not HasDiseaseFromCurrentPlanet)
                or ((DockedTo <> nil) and not HasDiseaseFromCurrentDockedShip)
                or InNormalSpace) then
        begin
          FirstDisease := 1;
          LastDisease := 12;
          I := NextRandomIntRange(FirstDisease, LastDisease, RandomState);
          for J := FirstDisease to LastDisease do
          begin
            IncrementWrapped(I, FirstDisease, LastDisease);
            with CaptainHealthDefinitions[TCaptainHealthEffect(I)] do
            begin
              if (Galaxy.CurrentTurn < GalaxyWarmupTurns) or CaptainHealthDefinitions[TCaptainHealthEffect(I)].Disabled then
                Continue;
              if (CurrentPlanet <> nil) and not (hlPlanet in CaptainHealthDefinitions[TCaptainHealthEffect(I)].Locations) then
                Continue;
              if (DockedTo <> nil) and not (hlDocked in CaptainHealthDefinitions[TCaptainHealthEffect(I)].Locations) then
                Continue;
              if InNormalSpace
                  and not (hlNormalSpace in CaptainHealthDefinitions[TCaptainHealthEffect(I)].Locations)
                  and not (hlCombat in CaptainHealthDefinitions[TCaptainHealthEffect(I)].Locations) then
                Continue;
              if InNormalSpace and (hlCombat in CaptainHealthDefinitions[TCaptainHealthEffect(I)].Locations) then
                if (EnemyShip = nil)
                    or not EnemyShip.IsAttackingShip(Self)
                    or (GetHullIntegrityPercent > 50)
                    or ((TCaptainHealthEffect(I) = heHolyFanaticism) and (EnemyShip.OwnerId <> oiDominator)) then
                  Continue;
              if (CurrentPlanet <> nil)
                  and not (CurrentPlanet.OwnerId in CaptainHealthDefinitions[TCaptainHealthEffect(I)].AllowedLocationOwners) then
                if (CurrentPlanet.OwnerId = oiUninhabited)
                    or not (RaceToOwner(CurrentPlanet.RaceId) in CaptainHealthDefinitions[TCaptainHealthEffect(I)].AllowedLocationOwners) then
                  Continue;
              if (DockedTo <> nil)
                  and not (RaceToOwner(DockedTo.PilotRace) in CaptainHealthDefinitions[TCaptainHealthEffect(I)].AllowedLocationOwners)
                  and not (DockedTo.OwnerId in CaptainHealthDefinitions[TCaptainHealthEffect(I)].AllowedLocationOwners) then
                Continue;
              if (RaceToOwner(PilotRace) in AllowedOwners)
                  and (GetRangerRatingBand in AllowedRatingBands)
                  and (Rank in AllowedRanks)
                  and (GetDominantCareer in AllowedCareers)
                  and (CaptainHealth[TCaptainHealthEffect(I)].Progress <= 0.0)
                  and (CaptainHealth[TCaptainHealthEffect(I)].ExpireTurn + TurnsPerYear <= Galaxy.CurrentTurn) then
              begin
                if IsHealthEffectActive(heComplexImmunocide) then
                  ResistanceFactor := 0.1
                else
                  ResistanceFactor := 1.0;
                if IsHealthEffectActive(heBloodDjogar) then
                  ResistanceFactor := ResistanceFactor * 5.0;
                ResistanceFactor := (CountActiveArtefacts(t_ArtBio) + 1) * ResistanceFactor;
                if CurrentPlanet <> nil then
                  LocationId := CurrentPlanet.Id
                else if DockedTo <> nil then
                  LocationId := DockedTo.Id
                else
                  LocationId := CurrentStar.Id;
                LocalSeed := Galaxy.GenerationSeed + Cardinal(I) + LocationId + Cardinal(Galaxy.CurrentTurn div 3);
                if NextRandomFloatRange(0.0, 1.0, LocalSeed) * RemapClamped(DiseaseImmunity, 0.0, 100.0, 50.0, 300.0) * ResistanceFactor
                    <= InfectionChance * 2.0 * GalaxyDifficultyTuning[Galaxy.DifficultyLevels[7]].GoodsEventDurationFactor then
                begin
                  CaptainHealth[TCaptainHealthEffect(I)].Progress := 0.1;
                  if InNormalSpace and (hlCombat in CaptainHealthDefinitions[TCaptainHealthEffect(I)].Locations) then
                    CaptainHealth[TCaptainHealthEffect(I)].Progress := 99.9999;
                  CaptainHealth[TCaptainHealthEffect(I)].AppliedTurn := Galaxy.CurrentTurn;
                  CaptainHealth[TCaptainHealthEffect(I)].ExpireTurn :=
                      Galaxy.CurrentTurn
                          + Round(
                              RemapClamped(SeededRandomUnitFloat(Integer(Galaxy.GenerationSeed) + I + Galaxy.CurrentTurn), 0.0, 1.0, 0.5, 3.0)
                                  * CaptainHealthDefinitions[TCaptainHealthEffect(I)].Duration);
                  if CurrentPlanet <> nil then
                    StatusEffectSourceNames[TCaptainHealthEffect(I)] := CurrentPlanet.GetFullName(' ')
                  else if DockedTo <> nil then
                    StatusEffectSourceNames[TCaptainHealthEffect(I)] := DockedTo.GetName
                  else
                    StatusEffectSourceNames[TCaptainHealthEffect(I)] := CurrentStar.Name;
                end;
              end;
            end;
          end;
        end;
        Stage := 7;
        for I := 1 to 12 do
          if CaptainHealth[TCaptainHealthEffect(I)].Progress <> 0.0 then
          begin
            if CaptainHealth[TCaptainHealthEffect(I)].Progress < 100.0 then
            begin
              if I in [1..3] then
              begin
                if (CurrentPlanet <> nil) or (DockedTo <> nil) then
                  CaptainHealth[TCaptainHealthEffect(I)].Progress := 100.0;
              end
              else
                CaptainHealth[TCaptainHealthEffect(I)].Progress :=
                    SeededRandomUnitFloat(Integer(Galaxy.GenerationSeed) - I + Galaxy.CurrentTurn)
                            * CaptainHealthDefinitions[TCaptainHealthEffect(I)].DevelopmentRate
                            * 2.0
                        + CaptainHealth[TCaptainHealthEffect(I)].Progress
                        + 0.01;
              if CaptainHealth[TCaptainHealthEffect(I)].Progress >= 100.0 then
              begin
                CaptainHealth[TCaptainHealthEffect(I)].Progress := 100.0;
                Inc(CaptainHealth[TCaptainHealthEffect(I)].ApplicationCount);
                CaptainHealth[TCaptainHealthEffect(I)].ExpireTurn :=
                    Galaxy.CurrentTurn
                        + Round(
                            RemapClamped(SeededRandomUnitFloat(Integer(Galaxy.GenerationSeed) + I + Galaxy.CurrentTurn), 0.0, 1.0, 0.9, 2.0)
                                * CaptainHealthDefinitions[TCaptainHealthEffect(I)].Duration);
                Text := LocalizedColorText(WideString('Illness.Illness.' + IntToStr(I - 1) + '.Start'));
                AddOrUpdatePlayerBubbleFor(Self, 
                    pmGalaxyNews,
                    Galaxy.CurrentTurn,
                    FormatText2(
                        Text,
                        TextHighlightColorTag,
                        '<Date>',
                        Galaxy.FormatTurnDate(-1),
                        '<Name>',
                        CaptainHealthDefinitions[TCaptainHealthEffect(I)].Name
                    ),
                    ''
                );
                AchievementStats.CheckAllDiseasesAchievement;
                Inc(DiseaseContractionCount);
              end;
            end
            else if (CaptainHealth[TCaptainHealthEffect(I)].ExpireTurn <= Galaxy.CurrentTurn)
                and (not (I in [1..3]) or not CurrentStar.RecordingTurnFilm) then
            begin
              CaptainHealth[TCaptainHealthEffect(I)].Progress := 0.0;
              StatusEffectSourceNames[TCaptainHealthEffect(I)] := '';
              Text := LocalizedColorText(WideString('Illness.Illness.' + IntToStr(I - 1) + '.End'));
              AddOrUpdatePlayerBubbleFor(Self, 
                  pmGalaxyNews,
                  Galaxy.CurrentTurn,
                  FormatText2(
                      Text,
                      TextHighlightColorTag,
                      '<Date>',
                      Galaxy.FormatTurnDate(-1),
                      '<Name>',
                      CaptainHealthDefinitions[TCaptainHealthEffect(I)].Name
                  ),
                  ''
              );
            end;
          end;
        Stage := 8;
        for I := 13 to 24 do
          if (CaptainHealth[TCaptainHealthEffect(I)].Progress = 100.0)
              and (CaptainHealth[TCaptainHealthEffect(I)].ExpireTurn <= Galaxy.CurrentTurn) then
          begin
            Text := LocalizedColorText(WideString('Illness.Stimulant.' + IntToStr(I - 12 - 1) + '.End'));
            AddOrUpdatePlayerBubbleFor(Self, 
                pmGalaxyNews,
                Galaxy.CurrentTurn,
                FormatText1(Text, TextHighlightColorTag, '<Date>', Galaxy.FormatTurnDate(-1)),
                ''
            );
            CaptainHealth[TCaptainHealthEffect(I)].Progress := 0.0;
          end;
        Stage := 9;
        for I := 1 to 1 do
          if (RadiationHealth[I].Progress <> 0.0) and (RadiationHealth[I].ExpireTurn <= Galaxy.CurrentTurn) then
          begin
            Text := LocalizedColorText(WideString('Illness.ExtraIllness.' + IntToStr(I) + '.End'));
            AddOrUpdatePlayerBubbleFor(Self, 
                pmGalaxyNews,
                Galaxy.CurrentTurn,
                FormatText1(Text, TextHighlightColorTag, '<Date>', Galaxy.FormatTurnDate(-1)),
                ''
            );
            RadiationHealth[I].Progress := 0.0;
          end;
        Stage := 10;
        StimulantExcess := CountActiveStimulants - Self.GetTotalStatBonus(bonStimCapacity);
        { The native one-pass loop retains its dormant footer after Break. }
        while StimulantExcess >= 2 do
        begin
          I := 6;
          if CaptainHealth[TCaptainHealthEffect(I)].Progress <= 0.0 then
          begin
            LocalSeed := Galaxy.GenerationSeed + Cardinal(Galaxy.CurrentTurn);
            if Sqr(Max(0, StimulantExcess - CountActiveArtefacts(t_ArtBio))) * 0.4 > NextRandomFloatRange(0.0, 1000.0, LocalSeed) then
              if (RaceToOwner(PilotRace) in CaptainHealthDefinitions[TCaptainHealthEffect(I)].AllowedOwners)
                  and (GetRangerRatingBand in CaptainHealthDefinitions[TCaptainHealthEffect(I)].AllowedRatingBands)
                  and (Rank in CaptainHealthDefinitions[TCaptainHealthEffect(I)].AllowedRanks)
                  and (GetDominantCareer in CaptainHealthDefinitions[TCaptainHealthEffect(I)].AllowedCareers) then
              begin
                CaptainHealth[TCaptainHealthEffect(I)].Progress := 100.0;
                CaptainHealth[TCaptainHealthEffect(I)].ExpireTurn :=
                    Galaxy.CurrentTurn
                        + Round(
                            RemapClamped(SeededRandomUnitFloat(Integer(Galaxy.GenerationSeed) + I + Galaxy.CurrentTurn), 0.0, 1.0, 0.5, 3.0)
                                * CaptainHealthDefinitions[TCaptainHealthEffect(I)].Duration);
                Inc(CaptainHealth[TCaptainHealthEffect(I)].ApplicationCount);
                Text := LocalizedColorText(WideString('Illness.Illness.' + IntToStr(I - 1) + '.Start'));
                AddOrUpdatePlayerBubbleFor(Self, 
                    pmGalaxyNews,
                    Galaxy.CurrentTurn,
                    FormatText2(
                        Text,
                        TextHighlightColorTag,
                        '<Date>',
                        Galaxy.FormatTurnDate(-1),
                        '<Name>',
                        CaptainHealthDefinitions[TCaptainHealthEffect(I)].Name
                    ),
                    ''
                );
                Inc(DiseaseContractionCount);
                AchievementStats.CheckAllDiseasesAchievement;
              end;
          end;
          Break;
        end;
        Stage := 11;
        if IsHealthEffectActive(heMysteriousLuatanza)
            and (Galaxy.CurrentTurn > CaptainHealth[heMysteriousLuatanza].AppliedTurn + 15)
            and (Galaxy.CurrentTurn mod 14 = 0) then
        begin
          if SeededRandomUnitFloat(Integer(Galaxy.GenerationSeed) + 1736605 + Galaxy.CurrentTurn) > 0.8 then
          begin
            TargetValue :=
                NextRandomIntRange(Galaxy.ComputeScaledSmallMoney(oiHuman), Galaxy.ComputeScaledAverageMoney(oiHuman), RandomState);
            SetMoney(TargetValue + Money);
            SoundManager.PlaySound('Sound.Sell');
            AddOrUpdatePlayerBubbleFor(Self, 
                pmGalaxyNews,
                Galaxy.CurrentTurn,
                FormatText2(
                    PickLocalizedTextVariant('GalaxyNews.IllNews.IllLuatan', Seed * Cardinal(Galaxy.CurrentTurn div 10)),
                    TextHighlightColorTag,
                    '<Date>',
                    Galaxy.FormatTurnDate(-1),
                    '<Money>',
                    WideString(IntToStr(TargetValue))
                ),
                ''
            );
          end
          else
            AddOrUpdatePlayerBubbleFor(Self, 
                pmGalaxyNews,
                Galaxy.CurrentTurn,
                FormatText1(
                    PickLocalizedTextVariant('GalaxyNews.IllNews.IllLuatanNo', Seed * Cardinal(Galaxy.CurrentTurn div 10)),
                    TextHighlightColorTag,
                    '<Date>',
                    Galaxy.FormatTurnDate(-1)
                ),
                ''
            );
        end;
        Stage := 12;
        if IsHealthEffectActive(heAkaSezyanka)
            and InNormalSpace
            and HasCargoGoods
            and (SeededRandomUnitFloat(Integer(Galaxy.GenerationSeed) + 135432 + Galaxy.CurrentTurn) > 0.8)
            and (Galaxy.CurrentTurn mod 21 = 0) then
        begin
          TargetValue := NextRandomIntRange(Galaxy.ComputeScaledMiniMoney(oiHuman), Galaxy.ComputeScaledBigMoney(oiHuman), RandomState);
          JettisonCargoGoodsTowardTargetValue(TargetValue);
          SoundManager.PlaySound('Sound.Sell');
          AddOrUpdatePlayerBubbleFor(Self, 
              pmGalaxyNews,
              Galaxy.CurrentTurn,
              FormatText1(
                  PickLocalizedTextVariant('GalaxyNews.IllNews.IllSeciyanka', Seed * Cardinal(Galaxy.CurrentTurn div 10)),
                  TextHighlightColorTag,
                  '<Date>',
                  Galaxy.FormatTurnDate(-1)
              ),
              ''
          );
        end;
        Stage := 13;
        RefreshDerivedStats(True);
      end;
    except
      on E: Exception do
      begin
        AddGameExceptionContext(E, 'TPlayer.NextDay; stage=' + IntToStr(Stage));
        raise;
      end;
    end;
  finally
    LeaveTextHuman(SavedTextHuman);
  end;
end;

function TPlayer.ComputeDepositAccruedValue: Integer;
var
  Base, Exponent, LimitRatio: Extended;
begin
  Result := 0;
  if DepositAmount > 0 then
  begin
    Base := 0.01 * DepositInterestRate / 12 + 1;
    Exponent := DepositDayCount / TurnsPerYear * 12;
    LimitRatio := MaxMonetaryValue / DepositAmount;
    if Ln(Base) * Exponent > Ln(LimitRatio) then
      Result := MaxMonetaryValue
    else
      Result := Round(Power(Base, Exponent) * DepositAmount);
  end;
end;

procedure TPlayer.RechargeTransmitters;
var
  Item: TItem;
  Transmitter: TArtefactTransmitter;
  I: Integer;
begin
  for I := 0 to Self.Artefacts.Count - 1 do
  begin
    Item := Self.Artefacts[I];
    if Item.ItemType = t_ArtefactTransmitter then
    begin
      Transmitter := Item as TArtefactTransmitter;
      Inc(Transmitter.Power);
    end;
  end;
end;

procedure TPlayer.ApplyBioArtefactHealthEffects;
var
  Selected: Integer;
  I: TCaptainHealthEffect;
  Count, J: Integer;
begin
  for J := 1 to CountActiveArtefacts(t_ArtBio) do
  begin
    if HasActiveDisease and (NextRandomIntRange(1, 100, RandomState) <= 20) then
    begin
      Selected := NextRandomIntRange(1, CountActiveDiseases, RandomState);
      Count := 0;
      for I := Low(TCaptainDisease) to High(TCaptainDisease) do
        if CaptainHealth[I].Progress = 100.0 then
        begin
          Inc(Count);
          if Count = Selected then
          begin
            Dec(CaptainHealth[I].ExpireTurn);
            Break;
          end;
        end;
    end;
    if HasActiveStimulant and (NextRandomIntRange(1, 100, RandomState) <= 50) then
    begin
      Selected := NextRandomIntRange(1, CountActiveStimulants, RandomState);
      Count := 0;
      for I := Low(TCaptainStimulant) to High(TCaptainStimulant) do
        if CaptainHealth[I].Progress = 100.0 then
        begin
          Inc(Count);
          if Count = Selected then
          begin
            Inc(CaptainHealth[I].ExpireTurn);
            Break;
          end;
        end;
    end;
  end;
end;

function TPlayer.MayTakeSubCrack: Boolean;
begin
  Result :=
      Galaxy.IsDominatorSeriesUnresolved(dsTerron)
          and (Galaxy.CurrentTurn > 2000)
          and ((Galaxy.CurrentTurn mod (Galaxy.CurrentTurn mod 11 + 20) = 0) or (Galaxy.CurrentTurn > 4000))
          and not HasProgram(prgSabCrack);
end;

function TPlayer.GetSubCrackCost: Integer;
begin
  Result := Round(100000.0 / GalaxyDifficultyTuning[Galaxy.DifficultyLevels[7]].QuestMoneyFactor);
end;

function TPlayer.GetPirateServiceDiscount: TPercent;
begin
  Result := Round(CareerStatus[rcPirate] / 1.3) + 1;
end;

function TPlayer.CountProgramRewardStocks: Integer;
var
  I: TProgramIndex;
begin
  Result := 0;
  for I := Low(ProgramRewardStocks) to High(ProgramRewardStocks) do
    Inc(Result, ProgramRewardStocks[I]);
end;

function TPlayer.TryAwardDominatorPrograms(Victim: TShip): Boolean;
var
  SavedTextHuman: TObject;
  ProgramIndex: TProgramIndex;
  Count: Integer;
begin
  SavedTextHuman := EnterTextHuman(Self);
  try
    Inc(DestroyedDominatorHullMass, Victim.GetHull.Weight);
    if ((Victim as TKling).KlingType in [ktEquantor..ktSmersh, ktBertor])
        and (DestroyedDominatorHullMass
            > Galaxy.ScaleIntByTechLevel(500, 3000) * GalaxyDifficultyTuning[Galaxy.DifficultyLevels[7]].GoodsEventDurationFactor)
        and (Galaxy.CurrentTurn
            > TurnsPerYear * GalaxyDifficultyTuning[Galaxy.DifficultyLevels[7]].GoodsEventDurationFactor
                + LastDominatorProgramRewardTurn) then
    begin
      LastDominatorProgramRewardTurn := Galaxy.CurrentTurn;
      DestroyedDominatorHullMass := 0;
      ProgramIndex := SelectProgramReward;
      Count := GetProgramRewardCount(ProgramIndex);
      Inc(ProgramRewardStocks[ProgramIndex], Count);
      if Galaxy.CoalitionDefeatedTurn = 0 then
        AddOrUpdatePlayerBubbleFor(Self, 
            pmGalaxyNews,
            Galaxy.CurrentTurn,
            FormatText2(
                PickLocalizedTextVariant('GalaxyNews.WB.NewProgramm', Seed * Cardinal(Galaxy.CurrentTurn div 10)),
                TextHighlightColorTag,
                '<Count>',
                IntToStr(Count),
                '<Programm>',
                GetProgramName(ProgramIndex)
            ),
            ''
        );
      Result := True;
    end
    else
      Result := False;
  finally
    LeaveTextHuman(SavedTextHuman);
  end;
end;

function TPlayer.FindProfitableTradeRoute(
    Nearby: Boolean;
    Seed: Cardinal;
    var PurchasePlanet, SalePlanet: TPlanet;
    var Good: Byte;
    GoodsMask: TItemTypeMask
): Boolean;
var
  I, J, JumpRange: Integer;
  BuyPlanet, SellPlanet, BestBuyPlanet, BestSellPlanet: TPlanet;
  BestGood, Kind: Byte;
  Score, BestScore: Single;
begin
  if GetEngine <> nil then
    JumpRange := Max(Galaxy.ScaleIntByTechLevel(8, 20), GetEngine.JumpRange)
  else
    JumpRange := Galaxy.ScaleIntByTechLevel(8, 30);
  Score := 0;
  BestScore := Score;
  BestBuyPlanet := nil;
  BestSellPlanet := nil;
  BestGood := 0;
  for I := 0 to Galaxy.Planets.Count - 1 do
  begin
    BuyPlanet := Galaxy.Planets[I];
    if not BuyPlanet.CurrentStar.IsConstellationVisible then
      Continue;
    if not (BuyPlanet.OwnerId in PlanetOwnerMasks.Coalition) then
      Continue;
    for J := 0 to Galaxy.Planets.Count - 1 do
    begin
      SellPlanet := Galaxy.Planets[J];
      if not SellPlanet.CurrentStar.IsConstellationVisible then
        Continue;
      if not (SellPlanet.OwnerId in PlanetOwnerMasks.Coalition) then
        Continue;
      if (PurchasePlanet = BuyPlanet) or (SalePlanet = SellPlanet) or (SellPlanet = BuyPlanet) then
        Continue;
      if Nearby then
      begin
        if PointDistance(CurrentStar.Position, BuyPlanet.CurrentStar.Position) > Min(JumpRange, 20) then
          Continue;
        if PointDistance(CurrentStar.Position, SellPlanet.CurrentStar.Position) > Min(2 * JumpRange, 40) then
          Continue;
      end
      else
      begin
        Score :=
            PointDistance(CurrentStar.Position, BuyPlanet.CurrentStar.Position)
                + PointDistance(BuyPlanet.CurrentStar.Position, SellPlanet.CurrentStar.Position);
        if (Score < 40)
            or (PointDistance(CurrentStar.Position, BuyPlanet.CurrentStar.Position) < 20)
            or (PointDistance(CurrentStar.Position, SellPlanet.CurrentStar.Position) < 30) then
          Continue;
        if (Score < 70)
            and (PointDistance(CurrentStar.Position, BuyPlanet.CurrentStar.Position) < Min(30, JumpRange))
            and (PointDistance(BuyPlanet.CurrentStar.Position, SellPlanet.CurrentStar.Position) < Min(30, JumpRange)) then
          Continue;
      end;
      for Kind := 0 to 7 do
        if Kind in GoodsMask then
          if GoodsLegalOnPlanet[Kind, BuyPlanet.RaceId, BuyPlanet.Government] then
            if GoodsLegalOnPlanet[Kind, SellPlanet.RaceId, SellPlanet.Government] then
              if (BuyPlanet.RelationToShip(Self) >= 20)
                  and (SellPlanet.RelationToShip(Self) >= 20)
                  and (SeededRandomUnitFloat(Kind * Seed * BuyPlanet.GenerationSeed + SellPlanet.GenerationSeed) >= 0.2) then
              begin
                Score := ShopGoodsSellPrice(Kind, SellPlanet) / ShopGoodsPurchasePrice(Kind, BuyPlanet);
                if Score >= 1.11 then
                  if (ShopGoodsSellPrice(Kind, SellPlanet) - 5 >= ShopGoodsPurchasePrice(Kind, BuyPlanet))
                      and (GoodsMarket[Kind].BaseStock div 3 <= BuyPlanet.Goods[Kind].Count) then
                  begin
                    Score :=
                        Score
                            * RemapClamped(
                                BuyPlanet.Goods[Kind].Count,
                                GoodsMarket[Kind].BaseStock div 3,
                                GoodsMarket[Kind].BaseStock * 1.1,
                                0.7,
                                1.5);
                    Score :=
                        Score * RemapClamped(PointDistance(CurrentStar.Position, BuyPlanet.CurrentStar.Position) / JumpRange, 0, 2, 1.3, 1);
                    Score :=
                        Score
                            * RemapClamped(
                                PointDistance(BuyPlanet.CurrentStar.Position, SellPlanet.CurrentStar.Position) / JumpRange,
                                0,
                                3,
                                1.3,
                                1);
                    Score := Score * SeededRandomFloatRange(Kind * BuyPlanet.GenerationSeed * SellPlanet.GenerationSeed + Seed * J, 1, 2.1);
                    if Score > BestScore then
                    begin
                      BestScore := Score;
                      BestBuyPlanet := BuyPlanet;
                      BestSellPlanet := SellPlanet;
                      BestGood := Kind;
                    end;
                  end;
              end;
    end;
  end;
  if BestScore > 0 then
  begin
    PurchasePlanet := BestBuyPlanet;
    SalePlanet := BestSellPlanet;
    Good := BestGood;
    Result := True;
  end
  else
    Result := False;
end;

function TPlayer.HasDeployedSatellites: Boolean;
var
  I: Integer;
  Satellite: TSatellite;
begin
  for I := 0 to Satellites.Count - 1 do
  begin
    Satellite := Self.Satellites[I];
    if Satellite.TargetPlanet <> nil then
    begin
      Result := True;
      Exit;
    end;
  end;
  Result := False;
end;

function TPlayer.HasSatelliteOnPlanet(Planet: TPlanet): Boolean;
var
  I: Integer;
  Satellite: TSatellite;
begin
  for I := 0 to Satellites.Count - 1 do
  begin
    Satellite := Self.Satellites[I];
    if Satellite.TargetPlanet = Planet then
    begin
      Result := True;
      Exit;
    end;
  end;
  Result := False;
end;

function TPlayer.GetStorageColumnHeaderText: WideString;
var
  Text: WideString;
begin
  Text := TextHighlightColorTag;
  Text :=
      Text
          + '<td='
          + IntToStr(StorageHeaderColumns[GiResourceVariant].Size)
          + '><align=right>'
          + LocalizedText('FormShip.StorageInfo.Size')
          + '</align>';
  Text :=
      Text
          + '<td='
          + IntToStr(StorageHeaderColumns[GiResourceVariant].Cost)
          + '><align=right>'
          + LocalizedText('FormShip.StorageInfo.Cost')
          + '</align>';
  Text := Text + EndColorTag;
  Result := Text;
end;

function TPlayer.GetStorageDividerText: WideString;
begin
  Result := WrapTextInColor(StringOfChar('-', StorageDividerLengths[GiResourceVariant]), GrayColorTag);
end;

function TPlayer.BuildDeployedSatelliteSummary(var LineCount: Integer): WideString;
var
  I, J, HeaderCount, Condition, ExplorationTurns: Integer;
  Satellite: TSatellite;
  Text, RemainingText, SizeText, ExplorationText, ConditionText, StatusText, TempText, Divider: WideString;
  Planet: TPlanet;
begin
  Divider := GetStorageDividerText;
  Text := '';
  LineCount := 0;
  for I := 0 to Galaxy.Planets.Count - 1 do
  begin
    HeaderCount := 0;
    Planet := Galaxy.Planets[I];
    for J := 0 to Satellites.Count - 1 do
    begin
      Satellite := Self.Satellites[J];
      if Satellite.TargetPlanet = Planet then
      begin
        if HeaderCount = 0 then
        begin
          TempText :=
              FormatText1(LocalizedText('FormShip.StorageInfo.Star'), '', '<Star>', (Satellite.TargetPlanet as TPlanet).CurrentStar.Name);
          TempText :=
              WrapTextInColor(TempText + '. ', TextHighlightColorTag)
                  + WrapTextInColor((Satellite.TargetPlanet as TPlanet).GetFullName(' ') + '.', TextHighlightColorTag);
          RemainingText := ' ' + LocalizedText('FormShip.StorageInfo.PlanetNO');
          if Planet.WaterTiles - Planet.WaterExplored > 0 then
            ReplaceTextToken(RemainingText, '<Water>', IntToStr(Planet.WaterTiles - Planet.WaterExplored), AzureColorTag)
          else
            ReplaceTextToken(RemainingText, '<Water>', '-', GrayColorTag);
          if Planet.LandTiles - Planet.LandExplored > 0 then
            ReplaceTextToken(RemainingText, '<Land>', IntToStr(Planet.LandTiles - Planet.LandExplored), GreenColorTag)
          else
            ReplaceTextToken(RemainingText, '<Land>', '-', GrayColorTag);
          if Planet.HillTiles - Planet.HillExplored > 0 then
            ReplaceTextToken(RemainingText, '<Hill>', IntToStr(Planet.HillTiles - Planet.HillExplored), GoldColorTag)
          else
            ReplaceTextToken(RemainingText, '<Hill>', '-', GrayColorTag);
          TempText := TempText + RemainingText;
          Text :=
              Text
                  + #13#10
                  + Divider
                  + #13#10
                  + '<td='
                  + IntToStr(ProbeSummaryColumns[GiResourceVariant].Heading)
                  + '><align=center>'
                  + TempText
                  + '</align>'
                  + #13#10
                  + Divider
                  + #13#10;
          Inc(HeaderCount);
          Inc(LineCount);
        end;
        SizeText := WrapTextInColor(IntToStr(Satellite.Weight), GreenColorTag);
        TempText := '';
        if Satellite.WaterExplorationRate > 0 then
          TempText := TempText + WrapTextInColor(IntToStr(Satellite.WaterExplorationRate), AzureColorTag)
        else
          TempText := TempText + WrapTextInColor('-', GrayColorTag);
        TempText := TempText + '/';
        if Satellite.LandExplorationRate > 0 then
          TempText := TempText + WrapTextInColor(IntToStr(Satellite.LandExplorationRate), GreenColorTag)
        else
          TempText := TempText + WrapTextInColor('-', GrayColorTag);
        TempText := TempText + '/';
        if Satellite.HillExplorationRate > 0 then
          TempText := TempText + WrapTextInColor(IntToStr(Satellite.HillExplorationRate), GoldColorTag)
        else
          TempText := TempText + WrapTextInColor('-', GrayColorTag);
        ExplorationText := TempText;
        Condition := Trunc(Satellite.ConditionPercent);
        if Satellite.ConditionPercent > 0 then
          TempText := IntToStr(Condition) + '.' + IntToStr(Trunc(Satellite.ConditionPercent * 10) mod 10) + '%'
        else
          TempText := '0.0%';
        if Condition > 75 then
          TempText := WrapTextInColor(TempText, GreenColorTag)
        else if Condition > 50 then
          TempText := WrapTextInColor(TempText, TextHighlightColorTag)
        else if Condition > 25 then
          TempText := WrapTextInColor(TempText, GoldColorTag)
        else
          TempText := WrapTextInColor(TempText, RedColorTag);
        ConditionText := TempText;
        StatusText := '';
        ExplorationTurns := GetSatelliteExplorationTurns(Satellite);
        if ExplorationTurns = 0 then
          StatusText := ' ' + WrapTextInColor(LocalizedText('Items.Satellite.WorkEnd'), RedColorTag);
        Text := Text + '- ' + Satellite.GetDisplayName;
        Text := Text + '<td=' + IntToStr(ProbeSummaryColumns[GiResourceVariant].Size) + '><align=right>' + SizeText + '</align>';
        Text :=
            Text + '<td=' + IntToStr(ProbeSummaryColumns[GiResourceVariant].Exploration) + '><align=right>' + ExplorationText + '</align>';
        Text := Text + '<td=' + IntToStr(ProbeSummaryColumns[GiResourceVariant].Condition) + '><align=right>' + ConditionText + '</align>';
        Text := Text + '<td=' + IntToStr(ProbeSummaryColumns[GiResourceVariant].Status) + '>' + StatusText + #13#10;
        Inc(LineCount);
      end;
    end;
  end;
  Result := Text;
end;

function TPlayer.GetSatelliteExplorationTurns(Satellite: TSatellite): Integer;
var
  I, Water, Land, Hill: Integer;
  Probe: TSatellite;
  Planet: TPlanet;
begin
  Result := 0;
  if Satellite.TargetPlanet = nil then
    Exit;
  if Satellite.BrokenFlag <> 0 then
    Exit;
  Planet := Satellite.TargetPlanet as TPlanet;
  Water := 0;
  Land := 0;
  Hill := 0;
  for I := 0 to Self.Satellites.Count - 1 do
  begin
    Probe := Self.Satellites[I];
    if (Satellite.TargetPlanet = Probe.TargetPlanet) and (Probe.BrokenFlag = 0) then
    begin
      Water := Min(Planet.WaterTiles - Planet.WaterExplored, Water + Probe.WaterExplorationRate);
      Land := Min(Planet.LandTiles - Planet.LandExplored, Land + Probe.LandExplorationRate);
      Hill := Min(Planet.HillTiles - Planet.HillExplored, Hill + Probe.HillExplorationRate);
    end;
  end;
  if Water > 0 then
    Water := Min(999, Ceil((Planet.WaterTiles - Planet.WaterExplored) / Water));
  if Land > 0 then
    Land := Min(999, Ceil((Planet.LandTiles - Planet.LandExplored) / Land));
  if Hill > 0 then
    Hill := Min(999, Ceil((Planet.HillTiles - Planet.HillExplored) / Hill));
  if (Satellite.WaterExplorationRate > 0) and (Water > 0) then
    Result := Water;
  if (Satellite.LandExplorationRate > 0) and (Land > 0) then
    Result := Max(Result, Land);
  if (Satellite.HillExplorationRate > 0) and (Hill > 0) then
    Result := Max(Result, Hill);
end;

function TPlayer.CanAccessSurfaceLootItem(Item: TItem): Boolean;
begin
  Result := True;
end;

procedure TPlayer.ReportIdleSatellites(Star: TStar);
var
  I, J, Remaining: Integer;
  Satellite: TSatellite;
  Text: WideString;
  Found: Boolean;
  Planets: array[1..3] of TPlanet;
begin
  Found := False;
  Text := '';
  Planets[1] := nil;
  Planets[2] := nil;
  Planets[3] := nil;
  for I := 0 to Self.Satellites.Count - 1 do
  begin
    Satellite := Self.Satellites[I];
    if (Satellite.TargetPlanet <> nil) and ((Satellite.TargetPlanet as TPlanet).CurrentStar = Star) then
    begin
      Remaining := GetSatelliteExplorationTurns(Satellite);
      if Remaining <= 0 then
      begin
        for J := 1 to 3 do
        begin
          if Planets[J] = Satellite.TargetPlanet then
            Break;
          if Planets[J] = nil then
          begin
            Planets[J] := TPlanet(Satellite.TargetPlanet);
            Break;
          end;
        end;
        Text := Text + #13#10 + Satellite.GetIdleInfoText;
        Found := True;
      end;
    end;
  end;
  if Found then
    with AddOrUpdatePlayerBubbleFor(Self, pmGalaxyNews, Galaxy.CurrentTurn, Text, '') do
    begin
      if Planets[1] <> nil then
        Targets[0].PlanetId := Planets[1].Id;
      if Planets[2] <> nil then
        Targets[1].PlanetId := Planets[2].Id;
      if Planets[3] <> nil then
        Targets[2].PlanetId := Planets[3].Id;
    end;
end;

function TPlayer.CanAccessHoldGoods(Good: Byte): Boolean;
begin
  Result := True;
end;

function TPlayer.CanAccessStoredItem(Item: TItem): Boolean;
begin
  Result := True;
end;

function TPlayer.CountStoredItemUnits(Location: TObject; ItemType: TItemType): Integer;
var
  I: Integer;
  Entry: PStorageEntry;
begin
  Result := 0;
  for I := 0 to StorageEntries.Count - 1 do
  begin
    Entry := StorageEntries[I];
    if CanAccessStoredItem(Entry.Item) and ((Location = nil) or (Entry.LocationOwner = Location)) then
    begin
      if (ItemType in [t_Food..t_Narcotics]) or (ItemType in [t_Protoplasm, t_UselessCountableItem]) then
      begin
        if Entry.Item.ItemType = ItemType then
          Inc(Result, Entry.Item.Weight);
      end
      else if Entry.Item.ItemType = ItemType then
        Inc(Result);
    end;
  end;
end;

procedure TPlayer.RepairDuplicateStorageSlots(Location: TObject);
var
  I, J, Count: Integer;
  Entry, Other: PStorageEntry;
begin
  Count := StorageEntries.Count;
  for I := 0 to Count - 1 do
  begin
    Entry := StorageEntries[I];
    if (Entry.LocationOwner = Location) and CanAccessStoredItem(Entry.Item) then
      for J := I + 1 to Count - 1 do
      begin
        Other := StorageEntries[J];
        if (Other.LocationOwner = Location) and CanAccessStoredItem(Other.Item) then
          if Entry.SlotIndex = Other.SlotIndex then
            Other.SlotIndex := FindNextStorageSlot(Location);
      end;
  end;
end;

function TPlayer.FindNextStorageSlot(Location: TObject): Integer;
var
  I, Count: Integer;
  Entry: PStorageEntry;
begin
  Result := 0;
  Count := StorageEntries.Count;
  while True do
  begin
    I := 0;
    while I < Count do
    begin
      Entry := StorageEntries[I];
      if (Entry.LocationOwner = Location) and CanAccessStoredItem(Entry.Item) and (Entry.SlotIndex = Result) then
        Break;
      Inc(I);
    end;
    if I >= Count then
      Break;
    Inc(Result);
  end;
end;

function TPlayer.GetStorageSlotExtent(Location: TObject): Integer;
var
  I: Integer;
  Entry: PStorageEntry;
begin
  Result := 0;
  for I := 0 to StorageEntries.Count - 1 do
  begin
    Entry := StorageEntries[I];
    if not ((Entry.LocationOwner = Location) and CanAccessStoredItem(Entry.Item)) then
      Continue;
    Result := Max(Result, Entry.SlotIndex + 1);
  end;
end;

function TPlayer.FindStorageIndexByLocationAndSlot(Location: TObject; Slot: Integer): Integer;
var
  I: Integer;
  Entry: PStorageEntry;
begin
  for I := 0 to StorageEntries.Count - 1 do
  begin
    Entry := StorageEntries[I];
    if (Entry.LocationOwner = Location) and CanAccessStoredItem(Entry.Item) and (Entry.SlotIndex = Slot) then
    begin
      Result := I;
      Exit;
    end;
  end;
  Result := -1;
end;

function TPlayer.FindStorageGoodsByLocationAndType(Location: TObject; Good: Byte): Integer;
var
  I: Integer;
  Entry: PStorageEntry;
begin
  for I := 0 to StorageEntries.Count - 1 do
  begin
    Entry := StorageEntries[I];
    if (Entry.LocationOwner = Location) and (Byte(Entry.Item.ItemType) = Good) then
    begin
      Result := I;
      Exit;
    end;
  end;
  Result := -1;
end;

function TPlayer.FindMergeableStorageItemByLocation(Location: TObject; Item: TCountableItem): Integer;
var
  I: Integer;
  Entry: PStorageEntry;
begin
  for I := 0 to StorageEntries.Count - 1 do
  begin
    Entry := StorageEntries[I];
    if (Entry.LocationOwner = Location) and Item.CanMerge(Entry.Item) then
    begin
      Result := I;
      Exit;
    end;
  end;
  Result := -1;
end;

procedure TPlayer.ShiftStorageSlotsAtOrAfter(Location: TObject; Slot: Integer);
var
  I: Integer;
  Entry: PStorageEntry;
begin
  for I := 0 to StorageEntries.Count - 1 do
  begin
    Entry := StorageEntries[I];
    if (Entry.LocationOwner = Location) and CanAccessStoredItem(Entry.Item) and (Entry.SlotIndex >= Slot) then
      Inc(Entry.SlotIndex);
  end;
end;

procedure TPlayer.CloseVacantStorageSlot(Location: TObject; Slot: Integer);
var
  I: Integer;
  Entry: PStorageEntry;
begin
  if FindStorageIndexByLocationAndSlot(Location, Slot) < 0 then
    for I := 0 to StorageEntries.Count - 1 do
    begin
      Entry := StorageEntries[I];
      if (Entry.LocationOwner = Location) and CanAccessStoredItem(Entry.Item) then
        if Entry.SlotIndex >= Slot then
          Dec(Entry.SlotIndex);
    end;
end;

function TPlayer.HasAccessibleStorageAt(Location: TObject): Boolean;
var
  I: Integer;
  Entry: PStorageEntry;
begin
  if Location = nil then
  begin
    Result := StorageEntries.Count <= 0;
    Exit;
  end;
  for I := 0 to StorageEntries.Count - 1 do
  begin
    Entry := StorageEntries[I];
    if (Entry.LocationOwner = Location) and CanAccessStoredItem(Entry.Item) then
    begin
      Result := True;
      Exit;
    end;
  end;
  Result := False;
end;

function TPlayer.CountPartnersInNormalSpace: Byte;
var
  I: Integer;
  Ship: TShip;
begin
  Result := 0;
  for I := 0 to CurrentStar.Ships.Count - 1 do
  begin
    Ship := CurrentStar.Ships[I];
    if (Ship.PartnerShip = Self) and Ship.InNormalSpace then
      Inc(Result);
  end;
end;

function TPlayer.GetShipRatingComparison(Ship: TShip): Byte;
var
  Ranger: TRanger;
begin
  Result := 0;
  if Ship.TypeId = stRanger then
  begin
    Galaxy.RefreshRangerRatingPlaces;
    Ranger := Ship as TRanger;
    case Round(RemapClamped(Ranger.TotalExperience, Self.PlaceInRating / 3, 3 * Self.PlaceInRating, 0, 100)) of
      0..20: Result := 1;
      21..40: Result := 2;
      41..60: Result := 3;
      61..80: Result := 4;
      81..100: Result := 5;
    else
      RaiseWideMessage('Ошибк?? в рейтинге корабля в сравнении с игроком');
    end;
  end;
end;

function TPlayer.GetShipRankComparison(Ship: TShip): Byte;
var
  Normal: TNormalShip;
begin
  Result := 0;
  if Ship is TNormalShip then
  begin
    Normal := Ship as TNormalShip;
    case Normal.Rank - Self.Rank of
      -7..-2: Result := 1;
      -1: Result := 2;
      0: Result := 3;
      1: Result := 4;
      2..7: Result := 5;
    else
      RaiseWideMessage('Error in ранк корабля в сравнении с игроком');
    end;
  end;
end;

function TPlayer.GetShipPirateRankComparison(Ship: TShip): Byte;
var
  Normal: TNormalShip;
begin
  Result := 0;
  if Ship is TNormalShip then
  begin
    Normal := Ship as TNormalShip;
    case Normal.PirateRank - Self.PirateRank of
      -8..-2: Result := 1;
      -1: Result := 2;
      0: Result := 3;
      1: Result := 4;
      2..8: Result := 5;
    else
      RaiseWideMessage('Error in ранк корабля в сравнении с игроком');
    end;
  end;
end;

function TPlayer.GetShipStrengthComparison(Ship: TShip): Byte;
begin
  Result := 0;
  case Round(RemapClamped(Ship.Strength, Self.Strength / 3, Self.Strength * 3, 0, 100)) of
    0..20: Result := 1;
    21..40: Result := 2;
    41..60: Result := 3;
    61..80: Result := 4;
    81..100: Result := 5;
  else
    RaiseWideMessage('Error in сила корабля в сравнении с игроком');
  end;
end;

function TPlayer.BuildTranclucatorStorageSummary(var LineCount: Integer): WideString;
var
  I, J, HeaderCount: Integer;
  Ship: TShip;
  Text, Heading, Divider: WideString;
  Star: TStar;
begin
  Divider := GetStorageDividerText;
  Text := '';
  LineCount := 0;
  for I := 0 to Galaxy.Stars.Count - 1 do
  begin
    HeaderCount := 0;
    Star := Galaxy.Stars[I];
    for J := 0 to Star.Ships.Count - 1 do
    begin
      Ship := Star.Ships[J];
      if Ship.TypeId = stTranclucator then
        if ((Ship as TTranclucator).OwnerShip = Self) and not Ship.IsHullDestroyed then
        begin
          if HeaderCount = 0 then
          begin
            Heading :=
                WrapTextInColor(FormatText1(LocalizedText('FormShip.StorageInfo.Star'), '', '<Star>', Star.Name), TextHighlightColorTag);
            Text :=
                Text
                    + #13#10
                    + Divider
                    + #13#10
                    + '<td='
                    + IntToStr(TranclucatorSummaryWidths[GiResourceVariant])
                    + '><align=center>'
                    + Heading
                    + '</align>'
                    + #13#10
                    + Divider
                    + #13#10;
            Inc(HeaderCount);
            Inc(LineCount);
          end;
          Text := Text + '- ' + Ship.GetName + #13#10;
          Inc(LineCount);
        end;
    end;
  end;
  Result := Text;
end;

function TPlayer.CompareStorageEntries(Left, Right: PStorageEntry): Integer;
var
  LeftStarId, RightStarId: Cardinal;
  LeftPriority, RightPriority: Integer;
begin
  if Left.LocationOwner is TPlanet then
    LeftStarId := (Left.LocationOwner as TPlanet).CurrentStar.Id
  else
    LeftStarId := (Left.LocationOwner as TShip).CurrentStar.Id;
  if Right.LocationOwner is TPlanet then
    RightStarId := (Right.LocationOwner as TPlanet).CurrentStar.Id
  else
    RightStarId := (Right.LocationOwner as TShip).CurrentStar.Id;
  if LeftStarId < RightStarId then
  begin
    Result := -1;
    Exit
  end;
  if LeftStarId > RightStarId then
  begin
    Result := 1;
    Exit
  end;
  if (Left.LocationOwner is TPlanet) and (Right.LocationOwner is TShip) then
  begin
    Result := -1;
    Exit
  end;
  if (Left.LocationOwner is TShip) and (Right.LocationOwner is TPlanet) then
  begin
    Result := 1;
    Exit
  end;
  if Left.LocationOwner is TPlanet then
  begin
    if (Left.LocationOwner as TPlanet).Id < (Right.LocationOwner as TPlanet).Id then
    begin
      Result := -1;
      Exit
    end;
    if (Left.LocationOwner as TPlanet).Id > (Right.LocationOwner as TPlanet).Id then
    begin
      Result := 1;
      Exit
    end;
  end
  else
  begin
    if (Left.LocationOwner as TShip).Id < (Right.LocationOwner as TShip).Id then
    begin
      Result := -1;
      Exit
    end;
    if (Left.LocationOwner as TShip).Id > (Right.LocationOwner as TShip).Id then
    begin
      Result := 1;
      Exit
    end;
  end;
  if Integer(Left.Item.ItemType) < Integer(Right.Item.ItemType) then
  begin
    Result := -1;
    Exit
  end;
  if Integer(Left.Item.ItemType) > Integer(Right.Item.ItemType) then
  begin
    Result := 1;
    Exit
  end;
  if (Left.Item.ItemType = t_MicroModule) and (Right.Item.ItemType = t_MicroModule) then
  begin
    LeftPriority := GetMicroModulePriorityColorTier((Left.Item as TMicroModule).MicroModuleIndex - 1);
    RightPriority := GetMicroModulePriorityColorTier((Right.Item as TMicroModule).MicroModuleIndex - 1);
    if LeftPriority > RightPriority then
    begin
      Result := -1;
      Exit
    end;
    if LeftPriority < RightPriority then
    begin
      Result := 1;
      Exit
    end;
    if (Left.Item as TMicroModule).MicroModuleIndex < (Right.Item as TMicroModule).MicroModuleIndex then
    begin
      Result := -1;
      Exit
    end;
    if (Left.Item as TMicroModule).MicroModuleIndex > (Right.Item as TMicroModule).MicroModuleIndex then
    begin
      Result := 1;
      Exit
    end;
  end;
  if Left.Item.Weight < Right.Item.Weight then
  begin
    Result := -1;
    Exit
  end;
  if Left.Item.Weight > Right.Item.Weight then
  begin
    Result := 1;
    Exit
  end;
  if Left.Item.Cost < Right.Item.Cost then
  begin
    Result := -1;
    Exit
  end;
  if Left.Item.Cost > Right.Item.Cost then
  begin
    Result := 1;
    Exit
  end;
  Result := 0;
end;

procedure TPlayer.SortStorageEntries;
var
  I, J: Integer;
  Temp: PStorageEntry;
begin
  for I := 0 to StorageEntries.Count - 2 do
    for J := I + 1 to StorageEntries.Count - 1 do
      if CompareStorageEntries(StorageEntries[I], StorageEntries[J]) > 0 then
      begin
        Temp := StorageEntries[I];
        StorageEntries[I] := StorageEntries[J];
        StorageEntries[J] := Temp;
      end;
end;

procedure TPlayer.RefreshStorageBubbles;
begin
  BuildStorageBubbles;
end;

procedure TPlayer.BuildStorageBubbles;
var
  I, LineCount, AddedLines, Page: Integer;
  Text, Heading, ConditionText, Divider: WideString;
  Entry: PStorageEntry;
  PreviousLocation: TObject;
begin
  SortStorageEntries;
  Divider := GetStorageDividerText;
  Page := 1;
  if StorageEntries.Count <= 0 then
  begin
    Heading := BuildTranclucatorStorageSummary(AddedLines);
    if HasDeployedSatellites or (Length(Heading) > 0) then
    begin
      Text := WrapTextInColor(LocalizedText('FormShip.StorageInfo.Main'), GreenColorTag) + #13#10;
      Text := Text + BuildDeployedSatelliteSummary(AddedLines);
      Text := Text + Heading;
      AddOrUpdatePlayerBubbleFor(Self, pmStorage, Galaxy.CurrentTurn, Text, 'sys_storage1');
    end
    else
      RemovePlayerBubblePagesFor(Self, 'sys_storage', 0);
  end
  else
  begin
    PreviousLocation := nil;
    LineCount := 0;
    Text := WrapTextInColor(LocalizedText('FormShip.StorageInfo.Main') + 'onepage' + GetStorageColumnHeaderText, GreenColorTag) + #13#10;
    for I := 0 to StorageEntries.Count - 1 do
    begin
      Entry := StorageEntries[I];
      if (PreviousLocation <> Entry.LocationOwner) or (LineCount > 40) then
      begin
        if LineCount > 40 then
        begin
          if Page = 1 then
            ReplaceTextToken(
                Text,
                'onepage',
                ' (' + LocalizedText('FormShip.StorageInfo.Page') + ' ' + WrapTextInColor(IntToStr(Page), MagentaColorTag) + ')',
                ''
            );
          AddOrUpdatePlayerBubbleFor(Self, pmStorage, Galaxy.CurrentTurn, Text, 'sys_storage' + IntToStr(Page));
          Inc(Page);
          Text :=
              WrapTextInColor(
                      LocalizedText('FormShip.StorageInfo.Main')
                          + ' ('
                          + LocalizedText('FormShip.StorageInfo.Page')
                          + ' '
                          + WrapTextInColor(IntToStr(Page), MagentaColorTag)
                          + ')',
                      GreenColorTag)
                  + GetStorageColumnHeaderText
                  + #13#10;
          LineCount := 0;
        end;
        if Entry.LocationOwner is TPlanet then
        begin
          Heading :=
              FormatText1(LocalizedText('FormShip.StorageInfo.Star'), '', '<Star>', (Entry.LocationOwner as TPlanet).CurrentStar.Name);
          Heading :=
              WrapTextInColor(Heading + '. ', TextHighlightColorTag)
                  + WrapTextInColor((Entry.LocationOwner as TPlanet).GetFullName(' ') + '.', TextHighlightColorTag);
          Text :=
              Text
                  + Divider
                  + #13#10
                  + '<td='
                  + IntToStr(StorageItemColumns[GiResourceVariant].Heading)
                  + '><align=center>'
                  + Heading
                  + '</align>'
                  + #13#10
                  + Divider
                  + #13#10;
          Inc(LineCount, 3);
        end
        else if Entry.LocationOwner is TShip then
        begin
          Heading := FormatText1(LocalizedText('FormShip.StorageInfo.Star'), '', '<Star>', (Entry.LocationOwner as TShip).CurrentStar.Name);
          Heading :=
              WrapTextInColor(Heading + '. ', TextHighlightColorTag)
                  + WrapTextInColor((Entry.LocationOwner as TShip).GetFullName(' ') + '.', TextHighlightColorTag);
          Text :=
              Text
                  + Divider
                  + #13#10
                  + '<td='
                  + IntToStr(StorageItemColumns[GiResourceVariant].Heading)
                  + '><align=center>'
                  + Heading
                  + '</align>'
                  + #13#10
                  + Divider
                  + #13#10;
          Inc(LineCount, 3);
        end;
      end;
      PreviousLocation := Entry.LocationOwner;
      if Entry.Item is TEquipment then
        ConditionText := ' ' + (Entry.Item as TEquipment).GetConditionText(False)
      else
        ConditionText := '';
      Text := Text + '- ' + Entry.Item.GetDisplayName + ConditionText;
      Text :=
          Text
              + '<td='
              + IntToStr(StorageItemColumns[GiResourceVariant].Size)
              + '><align=right>'
              + WrapTextInColor(IntToStr(Entry.Item.Weight), GreenColorTag)
              + '</align>';
      Text :=
          Text
              + '<td='
              + IntToStr(StorageItemColumns[GiResourceVariant].Cost)
              + '><align=right>'
              + WrapTextInColor(IntToStr(Entry.Item.Cost), CyanColorTag)
              + '</align>';
      Text := Text + #13#10;
      Inc(LineCount);
    end;
    if HasDeployedSatellites then
    begin
      // Native computes the probe text once for its line count, then again below.
      BuildDeployedSatelliteSummary(AddedLines);
      if AddedLines + LineCount > 45 then
      begin
        if Page = 1 then
          ReplaceTextToken(
              Text,
              'onepage',
              ' (' + LocalizedText('FormShip.StorageInfo.Page') + ' ' + WrapTextInColor(IntToStr(Page), MagentaColorTag) + ')',
              ''
          );
        AddOrUpdatePlayerBubbleFor(Self, pmStorage, Galaxy.CurrentTurn, Text, 'sys_storage' + IntToStr(Page));
        Inc(Page);
        Text :=
            WrapTextInColor(
                    LocalizedText('FormShip.StorageInfo.Main')
                        + ' ('
                        + LocalizedText('FormShip.StorageInfo.Page')
                        + ' '
                        + WrapTextInColor(IntToStr(Page), MagentaColorTag)
                        + ')',
                    GreenColorTag)
                + #13#10;
      end;
      if HasDeployedSatellites then
        Text := Text + BuildDeployedSatelliteSummary(AddedLines);
    end;
    Heading := BuildTranclucatorStorageSummary(AddedLines);
    if Length(Heading) > 0 then
    begin
      if AddedLines + LineCount > 45 then
      begin
        if Page = 1 then
          ReplaceTextToken(
              Text,
              'onepage',
              ' (' + LocalizedText('FormShip.StorageInfo.Page') + ' ' + WrapTextInColor(IntToStr(Page), MagentaColorTag) + ')',
              ''
          );
        AddOrUpdatePlayerBubbleFor(Self, pmStorage, Galaxy.CurrentTurn, Text, 'sys_storage' + IntToStr(Page));
        Inc(Page);
        Text :=
            WrapTextInColor(
                    LocalizedText('FormShip.StorageInfo.Main')
                        + ' ('
                        + LocalizedText('FormShip.StorageInfo.Page')
                        + ' '
                        + WrapTextInColor(IntToStr(Page), MagentaColorTag)
                        + ')',
                    GreenColorTag)
                + #13#10;
      end;
      Text := Text + Heading;
    end;
    if Page = 1 then
      ReplaceTextToken(Text, 'onepage', '', '');
    AddOrUpdatePlayerBubbleFor(Self, pmStorage, Galaxy.CurrentTurn, Text, 'sys_storage' + IntToStr(Page));
  end;
  RemovePlayerBubblePagesFor(Self, 'sys_storage', Page + 1);
  RemovePlayerBubbleByKeyFor(Self, 'sys_storage');
end;

function TPlayer.SelectPlanetBattleMap: Integer;
var
  I, MapIndex, Count: Integer;
  Candidates: array of Integer;
begin
  Result := -1;
  if IsInstallFeatureEnabled('Robot') then
    if Self.IsOnPlanet
        and ((Galaxy.BlazerSeriesResolvedTurn <= 0)
            or (Galaxy.KellerSeriesResolvedTurn <= 0)
            or (Galaxy.TerronSeriesResolvedTurn <= 0)
            or CoopTestBattles) then
      // Co-op test aid --coop-test-battles (CoopTestBattles): no pause between battles, and
      // the race, career and Dominator-war conditions below are skipped.
      if (LastPlanetBattleTurn <= Galaxy.CurrentTurn - RemapClamped(High(PlanetBattleHistory), 0, High(RobotMapDefinitions), 130, 360))
          or CoopTestBattles then
      begin
        for I := 0 to High(RobotMapDefinitions) do
          RobotMapDefinitions[I].PlayerPlayCount := 0;
        for I := 0 to High(PlanetBattleHistory) do
        begin
          MapIndex := FindRobotMapById(PlanetBattleHistory[I].MapId);
          if MapIndex >= 0 then
            Inc(RobotMapDefinitions[MapIndex].PlayerPlayCount);
        end;
        SetLength(Candidates, High(RobotMapDefinitions) + 1);
        Count := 0;
        for I := 0 to High(RobotMapDefinitions) do
        begin
          if not CoopTestBattles then
          begin
            if (RobotMapDefinitions[I].PlanetRace <> []) and not (CurrentPlanet.RaceId in RobotMapDefinitions[I].PlanetRace) then
              Continue;
            if (RobotMapDefinitions[I].PlayerRace <> []) and not (PilotRace in RobotMapDefinitions[I].PlayerRace) then
              Continue;
            if (RobotMapDefinitions[I].PlayerStatus <> []) and not (GetDominantCareer in RobotMapDefinitions[I].PlayerStatus) then
              Continue;
          end;
          if High(PlanetBattleHistory) = -1 then
          begin
            if (RobotMapDefinitions[I].MinWins <> 0) or (RobotMapDefinitions[I].MaxWins <> 0) then
              Continue;
          end
          else
          begin
            MapIndex := High(PlanetBattleHistory) + 1;
            if not (((RobotMapDefinitions[I].MinWins <= MapIndex) or (RobotMapDefinitions[I].MinWins = 0))
                and ((RobotMapDefinitions[I].MaxWins >= MapIndex) or (RobotMapDefinitions[I].MaxWins = 0))) then
              Continue;
            if CoopTestBattles then
            else if RobotMapDefinitions[I].AfterLiberation then
            begin
              if not ((Galaxy.CurrentTurn - Self.CurrentStar.LastLiberationRewardsTurn <= 40)
                  and (Self.CurrentStar.LastLiberationRewardsTurn <= Self.CurrentStar.LastDominatorPresenceTurn)) then
                Continue;
            end
            else if not (Galaxy.CurrentTurn - Self.CurrentStar.LastDominatorPresenceTurn in [30..120]) then
              Continue;
          end;
          if (RobotMapDefinitions[I].PlayerPlayCount < RobotMapDefinitions[I].Reiteration)
              and not RobotMapDefinitions[I].Terron
              and not RobotMapDefinitions[I].Demo
              and ((Count <= 0) or (RobotMapDefinitions[I].PlayerPlayCount <= RobotMapDefinitions[Candidates[0]].PlayerPlayCount)) then
          begin
            if (Count > 0) and (RobotMapDefinitions[I].PlayerPlayCount < RobotMapDefinitions[Candidates[0]].PlayerPlayCount) then
              Count := 0;
            Candidates[Count] := I;
            Inc(Count);
          end;
        end;
        if Count <= 0 then
        begin
          Candidates := nil;
          Exit;
        end;
        Result := RobotMapDefinitions[Candidates[SeededRandomIntRange(0, Count - 1, CurrentPlanet.GenerationSeed)]].Id;
        Candidates := nil;
      end;
end;

procedure TPlayer.SaveEquipmentConfiguration(Index: Integer);
var
  I, NextSlot, Slot: Integer;
  Weapon: TWeapon;
  Item: TEquipment;
  Artefact: TArtefact;
begin
  with EquipmentConfigurations[Index] do
  begin
    for I := 0 to 11 do
      EquipmentIds[I] := 0;
    for I := 0 to 31 do
      ArtefactIds[I] := 0;
    for I := 1 to 5 do
    begin
      Weapon := Weapons[I];
      if (Weapon = nil) or (Weapon.EquippedFlag = 0) then
        Continue;
      Slot := Weapon.AssignedSlotData and EquipmentSlotIndexMask;
      if (Slot >= 0) and (Slot <= 4) then
        EquipmentIds[Slot] := Weapon.Id;
    end;
    NextSlot := 5;
    for I := 1 to Inventory.Count - 1 do
    begin
      Item := Inventory[I];
      if not (Item is TWeapon) and (Item.EquippedFlag <> 0) and (ItemTypeToSlotKind(Item.ItemType) <> sskUnsupported) then
      begin
        EquipmentIds[NextSlot] := Item.Id;
        Inc(NextSlot);
        if NextSlot > 11 then
          Break;
      end;
    end;
    for I := 0 to Artefacts.Count - 1 do
    begin
      Artefact := Artefacts[I];
      if Artefact.EquippedFlag = 0 then
        Continue;
      Slot := Artefact.AssignedSlotData and EquipmentSlotIndexMask;
      if (Slot >= 0) and (DefaultHullSlotCounts[sskArtefact] > Slot) then
        ArtefactIds[Slot] := Artefact.Id;
    end;
  end;
end;

procedure TPlayer.ApplyEquipmentConfiguration(Index: Integer);

  function IsEmpty: Boolean; { Nested in ApplyEquipmentConfiguration; caller-popped static link, player -4 and preset index -8. }
  var
    I: Integer;
  begin
    Result := True;
    with EquipmentConfigurations[Index] do
    begin
      for I := 0 to 11 do
        if EquipmentIds[I] <> 0 then
        begin
          Result := False;
          Exit;
        end;
      for I := 0 to 31 do
        if ArtefactIds[I] <> 0 then
        begin
          Result := False;
          Exit;
        end;
    end;
  end;

  function SupportsItem(
      Item: TItem
  ): Boolean; { Nested in ApplyEquipmentConfiguration; caller-popped static link, player -4 and preset index -8. }
  begin
    Result := True;
    if Item is TArtefact then
      Exit;
    if Item is TWeapon then
      Exit;
    if Item is TFuelTanks then
      Exit;
    if Item is TEngine then
      Exit;
    if Item is TRadar then
      Exit;
    if Item is TScaner then
      Exit;
    if Item is TRepairRobot then
      Exit;
    if Item is TCargoHook then
      Exit;
    if Item is TDefGenerator then
      Exit;
    Result := False;
  end;

  function FindSlot(
      Item: TItem
  ): Integer; { Nested in ApplyEquipmentConfiguration; caller-popped static link, player -4 and preset index -8. }
  var
    I: Integer;
  begin
    Result := -1;
    if SupportsItem(Item) then
      with EquipmentConfigurations[Index] do
      begin
        if Item is TArtefact then
        begin
          for I := 0 to 31 do
            if (Item as TArtefact).Id = ArtefactIds[I] then
            begin
              Result := I;
              Exit;
            end;
        end
        else if Item is TEquipment then
          for I := 0 to 11 do
            if (Item as TEquipment).Id = EquipmentIds[I] then
            begin
              Result := I;
              Exit;
            end;
      end;
  end;

  procedure UnequipAll; { Nested in ApplyEquipmentConfiguration; caller-popped static link, player -4 and preset index -8. }
  var
    I: Integer;
    Item: TEquipment;
    Artefact: TArtefact;
  begin
    for I := 0 to Inventory.Count - 1 do
    begin
      Item := Inventory[I];
      if Item.ItemType in [t_Hull..t_CustomWeapon] then
        Item.Unequip;
    end;
    for I := 0 to Artefacts.Count - 1 do
    begin
      Artefact := Artefacts[I];
      Artefact.Unequip;
    end;
    WeaponCount := 0;
    for I := 1 to 5 do
      Weapons[I] := nil;
  end;

  procedure ReleaseStorageEntry(
      Entry: PStorageEntry
  ); { Nested in ApplyEquipmentConfiguration; caller-popped static link, player -4 and preset index -8. }
  begin
    Entry.Item := nil;
    Self.StorageEntries.Delete(Self.StorageEntries.IndexOf(Entry));
    Dispose(Entry);
  end;

  procedure TakeStoredItem(
      Entry: PStorageEntry;
      Slot: Integer
  ); { Nested in ApplyEquipmentConfiguration; caller-popped static link, player -4 and preset index -8. }
  var
    Item: TItem;
    Artefact: TArtefact;
    Equipment: TEquipment;
  begin
    Item := Entry.Item;
    if Item is TArtefact then
    begin
      Artefacts.Add(Item);
      ReleaseStorageEntry(Entry);
      Artefact := Item as TArtefact;
      Artefact.Equip;
      Artefact.AssignedSlotData := (Artefact.AssignedSlotData and EquipmentSecondaryFireFlag) or Cardinal(Slot);
    end
    else if Item is TEquipment then
    begin
      Inventory.Add(Item);
      ReleaseStorageEntry(Entry);
      Equipment := Item as TEquipment;
      Equipment.Equip;
      if Item is TWeapon then
        Equipment.AssignedSlotData := (Equipment.AssignedSlotData and EquipmentSecondaryFireFlag) or Cardinal(Slot);
    end;
  end;

  procedure EquipCarriedItems; { Nested in ApplyEquipmentConfiguration; caller-popped static link, player -4 and preset index -8. }
  var
    I, Slot: Integer;
    Equipment: TEquipment;
    Artefact: TArtefact;
  begin
    for I := 1 to Inventory.Count - 1 do
    begin
      Equipment := Inventory[I];
      Slot := FindSlot(Equipment);
      if Slot >= 0 then
      begin
        Equipment.Equip;
        Equipment.AssignedSlotData := (Equipment.AssignedSlotData and EquipmentSecondaryFireFlag) or Cardinal(Slot);
      end;
    end;
    for I := 0 to Artefacts.Count - 1 do
    begin
      Artefact := Artefacts[I];
      Slot := FindSlot(Artefact);
      if Slot >= 0 then
      begin
        Artefact.Equip;
        Artefact.AssignedSlotData := (Artefact.AssignedSlotData and EquipmentSecondaryFireFlag) or Cardinal(Slot);
      end;
    end;
  end;

  procedure EquipStoredItems; { Nested in ApplyEquipmentConfiguration; caller-popped static link, player -4 and preset index -8. }
  var
    I, Slot: Integer;
    Entry: PStorageEntry;
  begin
    if (StorageEntries <> nil) and (IsDockedToShip or IsOnPlanet) then
      for I := StorageEntries.Count - 1 downto 0 do
      begin
        Entry := StorageEntries[I];
        if (Entry <> nil) and (Entry.Item <> nil) and ((DockedTo = Entry.LocationOwner) or (CurrentPlanet = Entry.LocationOwner)) then
        begin
          Slot := FindSlot(Entry.Item);
          if Slot >= 0 then
            TakeStoredItem(Entry, Slot);
        end;
      end;
  end;
begin
  if not IsEmpty then
  begin
    UnequipAll;
    EquipCarriedItems;
    EquipStoredItems;
    RebuildEquipmentCache;
  end;
end;

function TPlayer.HasEquipmentConfiguration(Index: Integer): Boolean;
var
  I: Integer;
begin
  Result := False;
  with EquipmentConfigurations[Index] do
  begin
    for I := 0 to 11 do
      if EquipmentIds[I] <> 0 then
      begin
        Result := True;
        Exit;
      end;
    for I := 0 to 31 do
      if ArtefactIds[I] <> 0 then
      begin
        Result := True;
        Exit;
      end;
  end;
end;

function TPlayer.GetAvailableNodeCount(Carrier: TShip): Integer;
var
  I: Integer;
  Entry: PStorageEntry;
begin
  if Carrier <> nil then
    Result := Carrier.GetCarriedNodeCount
  else
    Result := GetCarriedNodeCount;
  if IsOnPlanet then
    for I := 0 to StorageEntries.Count - 1 do
    begin
      Entry := StorageEntries[I];
      if (Entry.LocationOwner = CurrentPlanet) and (Entry.Item.ItemType = t_Protoplasm) then
        Inc(Result, Entry.Item.Weight);
    end;
  if IsDockedToShip then
    for I := 0 to StorageEntries.Count - 1 do
    begin
      Entry := StorageEntries[I];
      if (Entry.LocationOwner = DockedTo) and (Entry.Item.ItemType = t_Protoplasm) then
        Inc(Result, Entry.Item.Weight);
    end;
end;

procedure TPlayer.ConsumeAvailableNodes(Count: Integer; Carrier: TShip);
var
  I, Remaining: Integer;
  Item: TItem;
  Entry: PStorageEntry;
begin
  if Count <= 0 then
    Exit;
  if Carrier = nil then
    Carrier := Self;
  for I := Carrier.Inventory.Count - 1 downto 1 do
  begin
    Item := Carrier.Inventory[I];
    if Item.ItemType = t_Protoplasm then
    begin
      if Item.Weight > Count then
      begin
        Remaining := Item.Weight - Count;
        Dec((Item as TProtoplasm).StackCount, Count);
        Item.Cost := Round(Item.Cost / Item.Weight * Remaining);
        Item.Weight := Remaining;
        Count := 0;
      end
      else
      begin
        Dec(Count, Item.Weight);
        Carrier.Inventory.Delete(I);
        Item.Free;
      end;
    end;
    if Count = 0 then
      Break;
  end;
  if IsOnPlanet and (Count > 0) then
    for I := StorageEntries.Count - 1 downto 0 do
    begin
      Entry := StorageEntries[I];
      if (Entry.LocationOwner = CurrentPlanet) and (Entry.Item.ItemType = t_Protoplasm) then
      begin
        if Entry.Item.Weight > Count then
        begin
          Remaining := Entry.Item.Weight - Count;
          Dec((Entry.Item as TProtoplasm).StackCount, Count);
          Entry.Item.Cost := Round(Entry.Item.Cost / Entry.Item.Weight * Remaining);
          Entry.Item.Weight := Remaining;
          Count := 0;
        end
        else
        begin
          Dec(Count, Entry.Item.Weight);
          StorageEntries.Delete(I);
          Entry.Item.Free;
          Dispose(Entry);
        end;
      end;
      if Count = 0 then
        Break;
    end;
  if IsDockedToShip and (Count > 0) then
    for I := StorageEntries.Count - 1 downto 0 do
    begin
      Entry := StorageEntries[I];
      if (Entry.LocationOwner = DockedTo) and (Entry.Item.ItemType = t_Protoplasm) then
      begin
        if Entry.Item.Weight > Count then
        begin
          Remaining := Entry.Item.Weight - Count;
          Dec((Entry.Item as TProtoplasm).StackCount, Count);
          Entry.Item.Cost := Round(Entry.Item.Cost / Entry.Item.Weight * Remaining);
          Entry.Item.Weight := Remaining;
          Count := 0;
        end
        else
        begin
          Dec(Count, Entry.Item.Weight);
          StorageEntries.Delete(I);
          Entry.Item.Free;
          Dispose(Entry);
        end;
      end;
      if Count = 0 then
        Break;
    end;
  RefreshDerivedStats(True);
end;

function TPlayer.GetMaxPiratePartners: Integer;
begin
  Result := 0;
  if CareerStatus[rcPirate] > 60 then
    Inc(Result);
  if CareerStatus[rcPirate] > 75 then
    Inc(Result);
  if Galaxy.EminentCareerShips[rcPirate] = Self then
    Inc(Result);
  if PirateLicenseTicks > 0 then
    Inc(Result);
end;

function TPlayer.GetMaxDominionShips: Integer;
begin
  Result := 0;
  if CareerStatus[rcPirate] > 50 then
    Inc(Result);
  if CareerStatus[rcPirate] > 60 then
    Inc(Result);
  if CareerStatus[rcPirate] > 75 then
    Inc(Result);
  if Galaxy.EminentCareerShips[rcPirate] = Self then
    Inc(Result);
  if PirateLicenseTicks > 0 then
    Inc(Result);
end;

procedure TPlayer.AddJournalRecord(Text: WideString);
var
  Entry: TJournalRecord;
begin
  Entry := TJournalRecord.Create;
  JournalRecords.Add(Entry);
  Entry.Text := Text;
  Entry.DateTurn := Galaxy.CurrentTurn;
end;

procedure TPlayer.DeleteJournalRecord(Index: Integer);
begin
  if (Index >= 0) and (JournalRecords.Count >= Index) then
  begin
    TJournalRecord(JournalRecords[Index]).Free;
    JournalRecords.Delete(Index);
  end;
end;

procedure TPlayer.ClearJournal;
begin
  while JournalRecords.Count > 0 do
    DeleteJournalRecord(JournalRecords.Count - 1);
end;

function TPlayer.ExportJournal: WideString;
var
  I: Integer;
  Contents, FileName: AnsiString;
  Entry: TJournalRecord;
  Year, Month, Day: Word;
begin
  Contents := '';
  for I := 0 to JournalRecords.Count - 1 do
  begin
    Entry := JournalRecords[I];
    Contents := Contents + Galaxy.FormatTurnDate(Entry.DateTurn) + #13#10;
    Contents := Contents + RemoveTextTagsW(Entry.Text) + #13#10;
    Contents := Contents + #13#10;
  end;
  DecodeDate(Galaxy.TurnToDateTime(-1), Year, Month, Day);
  FileName := GetGameUserDirectory + 'Save\Journal_' + Format('%d_%.2d_%.2d', [Year, Month, Day]) + '.txt';
  WriteTextFileThreadSafe(FileName, Contents);
  Result := FileName;
end;

procedure TPlayer.SortNewsEntries;
var
  I, J: Integer;
  First, Second: PPlanetNewsEntry;
  Temp: Pointer;
begin
  for I := 0 to NewsEntries.Count - 1 do
    for J := I + 1 to NewsEntries.Count - 1 do
    begin
      First := PPlanetNewsEntry(NewsEntries[I]);
      Second := PPlanetNewsEntry(NewsEntries[J]);
      if First.Id > Second.Id then
      begin
        Temp := NewsEntries[I];
        NewsEntries[I] := NewsEntries[J];
        NewsEntries[J] := Temp;
      end;
    end;
end;

procedure TPlayer.TrimNewsEntries(KeepCount: Integer);
var
  I: Integer;
  Entry: PPlanetNewsEntry;
begin
  for I := NewsEntries.Count - KeepCount - 1 downto 0 do
  begin
    Entry := PPlanetNewsEntry(NewsEntries[I]);
    NewsEntries.Delete(I);
    Dispose(Entry);
  end;
end;

function TPlayer.ExportNews: WideString;
var
  I: Integer;
  Contents, FileName: AnsiString;
  Entry: PPlanetNewsEntry;
  Year, Month, Day: Word;
begin
  Contents := '';
  for I := 0 to NewsEntries.Count - 1 do
  begin
    Entry := NewsEntries[I];
    Contents := Contents + Galaxy.FormatTurnDate(Entry.Turn) + #13#10;
    Contents := Contents + RemoveTextTagsW(Entry.Text) + #13#10;
    Contents := Contents + #13#10;
  end;
  DecodeDate(Galaxy.TurnToDateTime(-1), Year, Month, Day);
  FileName := 'Save\News_' + Format('%d_%.2d_%.2d', [Year, Month, Day]) + '.txt';
  WriteTextFileThreadSafe(FileName, Contents);
  Result := FileName;
end;

procedure TPlayer.MergeGalaxyNews;
var
  I, J: Integer;
  Found: Boolean;
  Source, Entry: PPlanetNewsEntry;
begin
  for I := 0 to Galaxy.PlanetNews.Count - 1 do
  begin
    Source := PPlanetNewsEntry(Galaxy.PlanetNews[I]);
    Found := False;
    for J := 0 to NewsEntries.Count - 1 do
    begin
      Entry := PPlanetNewsEntry(NewsEntries[J]);
      if Source.Id = Entry.Id then
      begin
        Found := True;
        Break;
      end;
    end;
    if not Found then
    begin
      New(Entry);
      Entry.Id := Source.Id;
      Entry.Turn := Source.Turn;
      Entry.NewsType := Source.NewsType;
      Entry.Text := Source.Text;
      NewsEntries.Add(Entry);
    end;
  end;
end;

procedure TPlayer.RefreshNewsAtLocation;
begin
  if (Galaxy.CurrentTurn > GalaxyWarmupTurns) and (IsOnPlanet or IsDockedToShip) then
    if (CurrentPlanet = nil)
        or ((CurrentPlanet.OwnerId in [oiMaloc..oiGaal, oiPirate]) and (CurrentPlanet.GetRelationLevelToShip(Self) > rlBad)) then
    begin
      MergeGalaxyNews;
      SortNewsEntries;
      TrimNewsEntries(100);
    end;
end;

function TPlayer.CalculateSpeed: Integer;
begin
  Result := inherited CalculateSpeed;
end;

// Co-op: inside TPlayer methods the original wrote GetPlayer for Self (one player); with
// several humans that is another player, e.g. this proxy went into the active player's
// star and was then removed from this one's. All such uses in TPlayer methods are Self now.
procedure TPlayer.CreateRuinsProxy;
begin
  RuinsProxy := TRuins.Create;
  (RuinsProxy as TRuins).Init(rstMilitaryBase, Self.CurrentStar, '');
  CurrentStar.Ships.Delete(CurrentStar.Ships.IndexOf(RuinsProxy));
end;

procedure TPlayer.EnterRuinsMode(Mode: Integer);
var
  SelectedMode: Integer;
begin
  if InHyperspace then
    Exit;
  if Mode > 0 then
    SelectedMode := Mode
  else
    SelectedMode := GetHull.CapitalShip;
  if SelectedMode = 0 then
    Exit;
  if RuinsMode = 0 then
  begin
    if TemporaryShopSlots <> nil then
      RestoreTemporaryShopStock;
    RuinsSavedPlanet := CurrentPlanet;
    RuinsSavedDockedTo := DockedTo;
    if RuinsProxy = nil then
      CreateRuinsProxy;
    DockedTo := RuinsProxy;
    CurrentPlanet := nil;
    RuinsProxy.CurrentStar := CurrentStar;
    BuildTemporaryShopSlotGrid;
  end;
  RuinsMode := SelectedMode;
  RequestedScreenId := screenRuinsTalk;
  TMessageLoopGI(RegisteredScreens[CurrentScreenId]).RequestClose(1);
end;

procedure TPlayer.CloseRuinsModeScreen;
begin
  RuinsStatusText := '';
  if (RuinsSavedPlanet = nil) and (RuinsSavedDockedTo = nil) then
  begin
    RequestedScreenId := screenStarMap;
    if TemporaryShopSlots <> nil then
    begin
      Galaxy.CheckIntegrityChecksum(403);
      CurrentPlanet := nil;
      DockedTo := RuinsProxy;
      RestoreTemporaryShopStock;
      Galaxy.PrimeIntegrityChecksum(404);
    end;
  end
  else
  begin
    if RuinsSavedDockedTo <> nil then
      RequestedScreenId := screenRuinsTalk
    else if RuinsSavedPlanet.OwnerId <> oiUninhabited then
      RequestedScreenId := screenPlanet
    else
      RequestedScreenId := screenPlanetNO;
    ExitRuinsMode;
  end;
  TMessageLoopGI(RegisteredScreens[CurrentScreenId]).RequestClose(1);
end;

procedure TPlayer.ExitRuinsMode;
begin
  Galaxy.CheckIntegrityChecksum(403);
  if TemporaryShopSlots <> nil then
  begin
    CurrentPlanet := nil;
    DockedTo := RuinsProxy;
    RestoreTemporaryShopStock;
  end;
  CurrentPlanet := RuinsSavedPlanet;
  RuinsSavedPlanet := nil;
  DockedTo := RuinsSavedDockedTo;
  RuinsSavedDockedTo := nil;
  RuinsMode := 0;
  BuildTemporaryShopSlotGrid;
  Galaxy.PrimeIntegrityChecksum(404);
end;

procedure TPlayer.RefreshCurrentStanding;
begin
  if IsInPrison then
    CurrentStanding := ssNeutral
  else if OwnerId <> oiPirate then
  begin
    if (CurrentSystemKills.Pirate > 0) or (CurrentStar.ControlFaction = sfCoalition) then
      CurrentStanding := ssCoalitionActive
    else
      CurrentStanding := ssCoalitionPassive;
  end
  else
  begin
    if (CurrentSystemKills.Normal > 0) or (CurrentStar.ControlFaction = sfPirates) then
      CurrentStanding := ssPirateActive
    else
      CurrentStanding := ssPiratePassive;
  end;
  if (CurrentStanding = ssCoalitionActive) and (MainPiratePlanet <> nil) and (MainPiratePlanet.CurrentStar = CurrentStar) then
    CurrentStanding := ssCoalitionMilitary;
end;

function TPlayer.CanSelectShipTarget(Ship: TShip): Boolean;
var
  Faction: TStarFaction;
begin
  Result := False;
  if (Ship.TargetingRestriction = 1) and (Ship.EnemyShip <> Self) and (EnemyShip <> Ship) then
    Exit;
  if (Ship is TKling) and (ChameleonLogic[TKling(Ship).DominatorSeries] >= 2) and (Ship.EnemyShip <> Self) and (EnemyShip <> Ship) then
    Exit;
  if Ship.TypeId in [rstRangerCenter..rstCustomStation] then
  begin
    for Faction := Low(TStarFaction) to High(TStarFaction) do
      if (OwnerId in PlanetOwnerMasks.ByFaction[Faction])
          and (Ship.CurrentStanding in NonTargetableStationStandingMasks[Faction])
          and ((Ship.ScriptShip = nil) or (Ship.OwnerId in PlanetOwnerMasks.ByFaction[Faction])) then
        Exit;
  end;
  Result := True;
end;

function TPlayer.CanScanShip(Ship: TShip): Boolean;
begin
  Result := True;
  if Galaxy.UltraScanModEnabled = 0 then
  begin
    if Ship is TRuins then
      Result := False
    else if (Ship is TKling) and not Ship.HasIndependentScriptFaction then
    begin
      if (Self.GetScanner = nil)
          or (Self.GetScanner.OwnerId <> oiDominator)
          or (Self.GetScanner.DominatorSeries <> TKling(Ship).DominatorSeries) then
        Result := False;
    end;
    Result := Self.ScriptItemsAct(satOnScanPossibility, Ship, nil, Ord(Result)) <> 0;
  end;
end;

end.
