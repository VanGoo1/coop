unit aScript;

{$I GameOptions.inc}

interface

uses
  SysUtils,
  Types,
  GameScriptLibrary,
  Classes,
  EC_BlockPar,
  EC_Buf,
  EC_Ether,
  EC_Expression,
  EC_Str,
  EC_Struct,
  EC_Thread,
  GameInput,
  aGalaxy,
  aGalaxyStruct,
  aItem,
  aMyFunction,
  aPlanet,
  aShip;

const

  spkPolar = 0;

  spkPlanetPosition = 1;

  spkDockedPlanet = 2;

  spkStarDirection = 3;

  spkScriptItem = 4;

  spkGroupCentroid = 5;

  spkCoordinates = 6;

  sskIdle = 0;

  sskMoveToPlace = 1;

  sskFollowGroup = 2;

  sskJumpToStar = 3;

  sskLandOnPlanet = 4;

  sskNormalAI = 5;

  sidEquipment = 0;
  sidWeapon = 1;
  sidGoods = 2;
  sidArtefact = 3;
  sidCustomItem = 4;

  AllScriptStepTypes = [0..11];
  ScriptSpawnPlaceKinds = [spkPolar, spkPlanetPosition, spkStarDirection, spkGroupCentroid, spkCoordinates];

type

  TLibraryCache = class;

  TLibraryHandler = class;

  TScript = class;

  TScriptCache = class;

  TScriptCacheUnit = class;

  TScriptConstellation = class;

  TScriptDialog = class;

  TScriptDialogAnswer = class;

  TScriptDialogMsg = class;

  TScriptGICache = class;

  TScriptGICacheUnit = class;

  TScriptGroup = class;

  TScriptItem = class;

  TScriptPlace = class;

  TScriptShip = class;

  TScriptStar = class;

  TScriptState = class;

  TScriptThread = class;

  PointerToTScriptPlanet = ^TScriptPlanet;

  PointerToTScriptTQRequest = ^TScriptTQRequest;

  PointerToTScriptABRequest = ^TScriptABRequest;

  PointerToTDialogBlock = ^TDialogBlock;

  PointerToTDialogInject = ^TDialogInject;

  PointerToTDialogOverride = ^TDialogOverride;

  PointerToTScriptPBRequest = ^TScriptPBRequest;

  PointerToTScriptShipOtb = ^TScriptShipOtb;

  PointerToTScriptVDRequest = ^TScriptVDRequest;

  TScriptActionTypeSet = set of TScriptActionType;

  TScriptStepTypeSet = set of 0..11;

  TScriptShipTypeMask = set of THullType;

  TScriptDominatorMasks = array[TKlingType] of TDominatorSeriesMask;

  TScriptStarConstraint = record
    OtherStar: TScriptStar;
    MinDistance: Integer;
    MaxDistance: Integer;
    RequireBlackHole: Boolean;
  end;

  TDialogOverride = packed record
    DialogName: WideString;
    Priority: Integer;
    Script: TScript;
    // Runtime GAnswerData can carry an object address.
    AnswerData: PtrUInt;
  end;

  PScriptPlanetBinding = PointerToTScriptPlanet;

  PScriptShipRequirement = PointerToTScriptShipOtb;

  TDialogInject = record
    Script: TScript;
    DialogName: WideString;
    Text: WideString;
    Answer: WideString;
    Priority: Integer;
    // Runtime GAnswerData can carry an object address.
    AnswerData: PtrUInt;
    ReplaceGreeting: Boolean;
    ActionCode: WideString;
    ActionScript: TScript;
  end;

  TScriptGroupRelation = packed record
    Group1: Integer;
    Group2: Integer;
    Relation1To2: Integer;
    Relation2To1: Integer;
    MinCombatBalance: Single;
    MaxCombatBalance: Single;
  end;

  TDialogBlock = record
    Text: WideString;
    Script: TScript;
    Mode: Byte;
  end;

  TScriptPlanet = packed record
    Name: WideString;
    RaceMask: TOwnerMask;
    OwnerMask: TOwnerMask;
    EconomyMask: TPlanetEconomies;
    GovernmentMask: TPlanetGovernments;
    MinOrbitPercent: Integer;
    MaxOrbitPercent: Integer;
    DialogChoiceText: WideString;
    Planet: TPlanet;
  end;

  TScriptShipOtb = packed record
    Count: Integer;
    OwnerMask: TOwnerMask;
    ShipTypeMask: TScriptShipTypeMask;
    PlayerOnly: Boolean;
    MinSpeed: Integer;
    MaxSpeed: Integer;
    WeaponRequirement: Integer;
    MinCargoHookLevel: Integer;
    MinFreeCargoSpace: Integer;
    MinTraderStatus: Integer;
    MaxTraderStatus: Integer;
    MinWarriorStatus: Integer;
    MaxWarriorStatus: Integer;
    MinPirateStatus: Integer;
    MaxPirateStatus: Integer;
    MinStrength: Single;
    MaxStrength: Single;
    StationNames: WideString;
    DominatorMasks: TScriptDominatorMasks;
  end;

  TScriptStar = class(TObjectEx)
    Name: WideString;
    ConstellationIndex: Integer;
    RejectHostilePresence: Boolean;
    ProtectStar: Boolean;
    Constraints: array of TScriptStarConstraint;
    Planets: array of TScriptPlanet;
    ShipRequirements: array of TScriptShipOtb;
    Star: TStar;
    constructor Create;
    destructor Destroy; override;
  end;

  TScriptConstellation = class(TObjectEx)
    Constellation: TConstellation;
    constructor Create;
    destructor Destroy; override;
  end;

  TScriptShip = class(TRegisteredGameObject)
    Script: TScript;
    GroupIndex: Integer;
    Ship: TShip;
    Data: array[0..3] of Dword;
    State: TScriptState;
    StateText: WideString;
    EndState: Boolean;
    Hit: Boolean;
    HitPlayer: Boolean;
    constructor Create;
    destructor Destroy; override;
    function GetGroup: TScriptGroup;
    function RunActionCode(ActionType: TScriptActionType; Ship: TShip; Object1: TObject; Object2: TObject; Param: PtrInt): PtrInt;
  end;

  TScriptPlace = class(TObjectEx)
    Script: TScript;
    Name: WideString;
    OriginVarName: WideString;
    OriginStar: TStar;
    PlaceKind: Integer;
    AngleOffset: Single;
    DistanceScale: Single;
    Radius: Integer;
    TargetVarName: WideString;
    TargetValue: PtrUInt;
    TargetVarName2: WideString;
    TargetValue2: TVarEC;
    constructor Create;
    destructor Destroy; override;
    function GetPoint: TPointF;
    function GetRandomPoint(Seed: Cardinal): TPointF;
    function ShipInPlace(Ship: TShip): Boolean;
  end;

  TScriptItem = class(TObjectEx)
    Name: WideString;
    LocationVarName: WideString;
    DefinitionKind: Integer;
    DefinitionType: Integer;
    Weight: Integer;
    Level: Integer;
    DefinitionValue1C: Integer;
    OwnerId: TOwnerId;
    ConfigName: WideString;
    Item: TItem;
    CanSell: Boolean;
    Data: array[1..3] of Integer;
    TextData1: WideString;
    TextData2: WideString;
    TextData3: WideString;
    OnUseText: WideString;
    OnActionText: WideString;
    ActionCode: TCodeEC;
    ActionTypeMask: TScriptActionTypeSet;
    StepTypeMask: TScriptStepTypeSet;
    ActionCodeInitialized: Boolean;
    Script: TScript;
    constructor Create;
    destructor Destroy; override;
    procedure CompileActionCode;
    function RunActionCode(ActionType: TScriptActionType; Ship: TShip; Object1: TObject; Object2: TObject; Param: PtrInt): PtrInt;
    function FormatDataText(Text: WideString; ColorTag: WideString): WideString;
  end;

  TScriptGroup = class(TObjectEx)
    Name: WideString;
    PlanetVarName: WideString;
    Planet: TPlanet;
    InitialStateIndex: Integer;
    OwnerMask: TOwnerMask;
    ShipTypeMask: TScriptShipTypeMask;
    MinCount: Integer;
    MaxCount: Integer;
    MinSpeed: Integer;
    MaxSpeed: Integer;
    WeaponRequirement: Integer;
    MinCargoHookLevel: Integer;
    MinFreeCargoSpace: Integer;
    IncludePlayer: Boolean;
    StationNames: WideString;
    DominatorMasks: TScriptDominatorMasks;
    MinStrength: Single;
    MaxStrength: Single;
    MinTraderStatus: Integer;
    MaxTraderStatus: Integer;
    MinWarriorStatus: Integer;
    MaxWarriorStatus: Integer;
    MinPirateStatus: Integer;
    MaxPirateStatus: Integer;
    MaxDistanceFromPlanet: Integer;
    StationDialogVariable: WideString;
    Ships: TList;
    constructor Create;
    destructor Destroy; override;
  end;

  TScriptState = class(TRegisteredGameObject)
    Name: WideString;
    StateKind: Integer;
    TargetVarName: WideString;
    TargetValue: PtrUInt;
    EnemyGroupNames: array of WideString;
    EnemyGroupIndices: array of Integer;
    PickupItemVarName: WideString;
    PickupItem: TScriptItem;
    PickUpNearbyItems: Boolean;
    DialogTextOrVariable: WideString;
    DialogCode: TCodeEC;
    OnActionText: WideString;
    ActionCode: TCodeEC;
    ActionTypeMask: TScriptActionTypeSet;
    StepTypeMask: TScriptStepTypeSet;
    EntryCode: TCodeEC;
    StateCode: TCodeEC;
    constructor Create;
    destructor Destroy; override;
  end;

  TScriptDialog = class(TObjectEx)
    Name: WideString;
    Code: TCodeEC;
    constructor Create;
    destructor Destroy; override;
  end;

  TScriptDialogMsg = class(TObjectEx)
    Name: WideString;
    Code: TCodeEC;
    constructor Create;
    destructor Destroy; override;
  end;

  TScriptDialogAnswer = class(TObjectEx)
    Name: WideString;
    AnswerCode: TCodeEC;
    ActionCode: TCodeEC;
    constructor Create;
    destructor Destroy; override;
  end;

  TScript = class(TRegisteredGameObject)
    ClassId: Integer;
    ScriptFileName: WideString;
    Constellations: TList;
    Stars: TList;
    Places: TList;
    Items: TList;
    Groups: TList;
    Ships: TList;
    States: TList;
    Dialogs: TList;
    DialogMessages: TList;
    DialogAnswers: TList;
    InitCode: TCodeEC;
    TurnCode: TCodeEC;
    DialogCode: TCodeEC;
    Ether: TEther;
    CurrentShip: TShip;
    CurrentDialog: Integer;
    CurrentAnswer: Integer;
    SkipGreeting: Boolean;
    GroupRelations: array of TScriptGroupRelation;
    AnchorPlanet: TPlanet;
    EtherIds: TStringsEC;
    // Co-op (checklist p6-owner): the human (a TPlayer) the script was started for, nil for a
    // script of the whole galaxy (the ones a new galaxy starts, or loaded from a save without
    // owners). Its turn and ship-state code run as this human (EnterScriptOwner); its dialogues
    // are this human's only (ScriptOwnedByOther), and so are its requests (ScriptRequestIsLocal).
    // Saved in the co-op block (TGalaxy.SaveHumanPlayers).
    CoopOwner: TShip;
    constructor Create;
    destructor Destroy; override;
    procedure Clear;
    procedure PublishShipContext(Binding: TScriptShip);
    procedure PublishCurrentShip(Ship: TShip);
    function GetStar(Name: WideString): TScriptStar;
    function GetPlanetBinding(Name: WideString): PScriptPlanetBinding;
    function GetItem(Name: WideString): TScriptItem;
    procedure RunShipState(Binding: TScriptShip);
    procedure RunTurnCode;
    procedure RunDialogCode;
    procedure CallDialog(Index: Integer);
    procedure CallDialogByVariable(Name: WideString);
    procedure CallDialogMessage(Index: Integer);
    procedure BuildDialogAnswer(Index: Integer);
    procedure ExecuteDialogAnswer(Index: Integer);
    procedure BindShip(GroupIndex: Integer; Ship: TShip);
    procedure UnbindShip(Ship: TShip);
    procedure ClearShipBindings;
    procedure ChangeState(Binding: TScriptShip; StateIndex: Integer);
    procedure SetGroupRelation(SourceGroup: Integer; TargetGroup: Integer; Level: TRelationLevel);
    procedure SetPlanetRelation(GroupIndex: Integer; Planet: TPlanet; Level: TRelationLevel);
    function TryBindStars(StarIndex: Integer): Boolean;
    function LoadFromBuffer(Buffer: TBufEC; AnchorStar: TStar; FirstPlanet: TPlanet; CreateObjects: Boolean): Boolean;
    function LoadFromFile(FileName: WideString; AnchorStar: TStar; FirstPlanet: TPlanet; CreateObjects: Boolean): Boolean;
    procedure SaveState(Buffer: TBufEC);
    procedure LoadState(Buffer: TBufEC; Galaxy: TGalaxy);
    procedure BindImportedFunctions;
    procedure ResolveLoadedReferences(Galaxy: TGalaxy);
  end;

  TScriptThread = class(TThreadEC)
    procedure Execute; override;
    constructor Create;
  end;

  TScriptCacheUnit = class(TObject)
    Name: WideString;
    SourceText: WideString;
    Code: TCodeEC;
    ActionTypeMask: TScriptActionTypeSet;
    StepTypeMask: TScriptStepTypeSet;
    constructor Create;
    destructor Destroy; override;
    procedure Initialize(Name: WideString; SourceText: WideString; ActionTypes: WideString; StepTypes: WideString);
  end;

  TScriptCache = class(TObject)
    Entries: TObjectList;
    constructor Create;
    destructor Destroy; override;
    function GetOrCompile(Name: WideString; Config: TBlockParEC): TScriptCacheUnit;
  end;

  TScriptGICacheUnit = class(TObject)
    Block: TBlockParEC;
    SourceText: WideString;
    Code: TCodeEC;
    constructor Create;
    destructor Destroy; override;
    procedure Initialize(Block: TBlockParEC; SourceText: WideString);
  end;

  {$Z4}
  TScriptQuestStatus = (sqsNone = 0, sqsQueued = 1, sqsSuccess = 2, sqsFailure = 3);

  TScriptGICache = class(TObject)
    Entries: TObjectList;
    constructor Create;
    destructor Destroy; override;
    function GetOrCompile(Block: TBlockParEC): TScriptGICacheUnit;
  end;

  PScriptABRequest = PointerToTScriptABRequest;

  TLibraryHandler = class(TObject)
    LibraryName: WideString;
    ModuleHandle: Cardinal;
    DefinitionBlock: TBlockParEC;
    constructor Create(LibraryName: WideString; ModuleHandle: Cardinal; DefinitionBlock: TBlockParEC);
    destructor Destroy; override;
    procedure InitFunction(Cell: TVarEC);
    procedure InitAllFunctions(Scope: TVarArrayEC);
  end;

  PScriptPBRequest = PointerToTScriptPBRequest;

  TLibraryCache = class(TObject)
    Libraries: TObjectList;
    constructor Create;
    destructor Destroy; override;
    function GetLib(Name: WideString): TLibraryHandler;
    procedure InitFunction(Cell: TVarEC);
  end;

  PScriptVDRequest = PointerToTScriptVDRequest;

  TScriptTQRequest = packed record
    Name: WideString;
    SuccessCaption: WideString;
    FailureCaption: WideString;
    Script: TScript;
    // Co-op: the human the request is for (QueuedRequestHuman); last in each of the four records.
    CoopHuman: TObject;
  end;

  PQueuedTextQuest = PointerToTScriptTQRequest;

  TScriptABRequest = packed record
    MapName: WideString;
    Ships: TObjectList;
    BackgroundId: Integer;
    BackgroundMapName: WideString;
    Script: TScript;
    CoopHuman: TObject;
    // Co-op: on a network client, the ships the host's script staged, as the snapshot carries them
    // (WriteArcadeShipRecipes); the arcade makes them when it opens (TakeArcadeShipRecipes). nil
    // elsewhere: Ships holds them.
    CoopShips: TBufEC;
  end;

  PScriptDialogOverride = PointerToTDialogOverride;

  TScriptPBRequest = packed record
    MapName: WideString;
    StartText: WideString;
    SuccessText: WideString;
    FailureText: WideString;
    PlaceText: WideString;
    Script: TScript;
    CoopHuman: TObject;
  end;

  PScriptDialogInjection = PointerToTDialogInject;

  TScriptVDRequest = packed record
    Video: WideString;
    Soundtrack: WideString;
    Script: TScript;
    CoopHuman: TObject;
  end;

  PScriptDialogBlock = PointerToTDialogBlock;

  TScriptContextSnapshot = record
    Script: TScript;
    CurrentShip: TShip;
    EndState: Boolean;
  end;

var

  CurrentScript: TScript;

  QueuedArcadeBattles: TList;

  QueuedPlanetaryBattles: TList;

  // The GRobotStatus the last script battle gave its script (2 won, 3 failed; autotest word
  // scriptbattle: the script may end in the same frame).
  LastScriptBattleStatus: Integer = 0;

  QueuedTextQuests: TList;

  QueuedVideos: TList;

  ResumingScript: TScript = nil;

  StagedArcadeShipScript: TScript = nil;

  ScriptArcadeReturnScreenId: Byte = 0;

  ScriptTakeoffRequested: Boolean = False;

  // Co-op (checklist p6-owner): the human the script that asked for the take-off or the end of the
  // turn ran as (GetPlayer then); the request is that human's.
  ScriptTakeoffHuman: TObject = nil;
  ScriptEndTurnHuman: TObject = nil;

  // Co-op (checklist p6-owner): set while a new galaxy starts its scripts (TfGameSettings): they are
  // the whole galaxy's, not the first human's.
  ScriptsStartUnowned: Boolean = False;

  StagedArcadeShips: TObjectList;

  ScriptEndTurnRequested: Boolean = False;

  ScriptFunctionScope: TVarArrayEC;

  ScriptProcess: TCodeProcessEC;

  ScriptDialogOverrides: TObjectList;

  ScriptLibraryCache: TLibraryCache = nil;

  ArtefactScriptCache: TScriptCache = nil;

  ArtefactKindScriptCache: TScriptCache = nil;

  UselessItemScriptCache: TScriptCache = nil;

  CustomShipInfoScriptCache: TScriptCache = nil;

  GameplayUiScriptCache: TScriptGICache = nil;

  CurrentScriptState: TScriptState = nil;

  ScriptDialogInjections: TObjectList;

  ScriptDialogBlocks: TObjectList;

  ScriptRequestThread: TScriptThread;

  // Co-op (CoopDialogs, checklist p3-gov): set while the host repeats script code that a network
  // client's screen ran (a dialogue). The screens, boxes and videos that code would reach are the
  // client's, so the script functions that show something leave it out (ScriptUiMuted).
  ScriptReplayActive: Boolean = False;

  // Co-op: told what a dialogue's script functions gave the screen (an answer, an injected
  // answer, a talk asked for), so that the host can compare its repetition with the client's.
  ScriptDialogEmitHook: procedure(const Key: WideString; Value: Integer) = nil;

// True while the host repeats a client's dialogue (ScriptReplayActive): the script function Name
// shows nothing then. Logged.
function ScriptUiMuted(const Name: string): Boolean;

// A dialogue's script function gave the screen something (ScriptDialogEmitHook).
procedure ScriptDialogEmit(const Key: WideString; Value: Integer);

procedure AddScriptCallHistory(E: Exception);

// Co-op (checklist p6-owner): the script code that follows on this thread runs as Script's owner
// when that human is not the active player (GetPlayer and the active player's messages mean the
// owner; ScriptUiMuted shows nothing). Returns what LeaveScriptOwner must be given back.
function EnterScriptOwner(Script: TScript): TObject;
procedure LeaveScriptOwner(Saved: TObject);
// The same for a human given directly (Player: a TPlayer); nil or the active player does nothing.
function EnterScriptPlayer(Player: TObject): TObject;

// Co-op (DECISIONS.md 2026-12-08): a script every human of a co-op galaxy runs for themself, one
// instance each (the start's MS_Begin and the science base's and the bar's tales: MS_SB1,
// MS_SB2, MS_PB; the pirates' offer to join the clan with a hull as a gift, PC_part0; the
// victory's scene and choice, PC_final, CoopEndings). Other scripts have one instance per galaxy,
// as in the original.
function CoopPerHumanScript(const TemplateName: WideString): Boolean;

// The running instance of the template TemplateIndex that script code means, as an index into
// Galaxy.Scripts, or -1: the template's active one (ActiveScriptIndex); for a per-human
// script the instance of the human the code runs for (GetPlayer), or an unowned one.
function ActiveScriptIndexOf(TemplateIndex: Integer): Integer;

// After an instance of the template TemplateIndex left Galaxy.Scripts: the index of another
// human's instance of a per-human script to keep as the active one, else -1 (the original).
function OtherScriptInstanceIndex(TemplateIndex: Integer): Integer;

// Co-op: set while the new galaxy's start code (Main.dat BV.OnStart) runs again for each further
// human (TGalaxy.RunConfigOnStartHandlers): ScriptRun starts only the per-human scripts then.
// Co-op (DECISIONS.md 2026-12-08): a global script variable of the per-human scripts (MS_Begin_*,
// MS_SB1_*, MS_SB2_*, MS_PB_*), such as MS_Begin_FirstOk, the start dialogue done. Each human has
// their own value.
function CoopPerHumanVariable(const Name: WideString): Boolean;

// Co-op: SharedScriptVariables gets Human's values of the per-human variables, and the values
// there now are kept as the previous holder's (CoopVarsHolder; nil: Humans[0], the first human,
// whose they are in a new galaxy). Humans: the galaxy's HumanPlayers. Nothing with one human.
procedure SwitchPerHumanScriptVariables(Human: TObject; Humans: TList);

// Co-op save block: whose values SharedScriptVariables holds, then every other human's.
procedure SavePerHumanScriptVariables(Buffer: TBufEC; Humans: TList);
procedure LoadPerHumanScriptVariables(Buffer: TBufEC; Humans: TList);
// No human's values are kept (a new or loaded galaxy starts from here).
procedure ResetPerHumanScriptVariables(Humans: TList);

var
  CoopVarsHolder: TObject = nil;
  ScriptStartPerHumanPass: Boolean = False;
  // The script whose ships are being chosen (TScript.LoadFromBuffer).
  ScriptLoadingInstance: TScript = nil;

// Co-op (checklist p6-owner): Script belongs to a human other than the active one. Its dialogues
// are not offered (CoopDialogs) and its requests wait for its owner (ScriptRequestIsLocal).
function ScriptOwnedByOther(Script: TScript): Boolean;

// Co-op (DECISIONS.md 2026-12-08, "Story lines belong to the team", step 3): a team line's script
// (CoopTeamLineScript) that another human of the team leads passes to the active player when it
// talks with the line's character, unless one of the script's quest items (LinkItemToScript) is
// with another human (ScriptItemHolder): its quest goes on only with the item, so its leader keeps
// it. All humans are one team until the teams of PvP exist.
// The human (a TPlayer) other than the active player that has one of Script's quest items in its
// ship (hold, equipment) or its storage; nil if none.
function ScriptItemHolder(Script: TScript): TObject;
// The human (a TPlayer) that has Item in its ship or its storage; nil if none.
function HumanHoldingItem(Item: TObject): TObject;
// The active player may take Script's lead over: a team line's script another human leads, whose
// condition the active player meets (CoopTeamLineOpenTo: the pirate career for pirates of its
// rank), with no quest item at another human.
function ScriptLeadTakeable(Script: TScript): Boolean;
// The active player is offered Script's dialogues: its own script, the galaxy's (a team line's
// only if it meets the line's condition, with 2+ humans), or a team line's whose lead it may take
// over (ScriptLeadTakeable).
function ScriptDialoguesOffered(Script: TScript): Boolean;
// Script shows the active player a dialogue: a team line's script another human leads passes to it,
// and an unowned one (CoopTeamLineClaimable) becomes its, the first to take it, with 2+ humans.
procedure TakeOverScriptLead(Script: TScript);

// Co-op (checklist p6-owner): a request (a text quest, an arcade or planetary battle, a video) that
// Script queued is shown on this copy now: the script has no owner, or its owner is the active
// player. Another human's waits for that human's turn (hot-seat) or goes to its copy (a network
// client: CoopSession).
function ScriptRequestIsLocal(Script: TScript): Boolean;

procedure ClearPendingScriptRequests;

function HasPendingScriptRequests: Boolean;
// Co-op host (p10-screens): a script waits for Human to play or see something (whichever copy shows it).
function HumanHasScriptRequest(Human: TObject): Boolean;

function TryShowQueuedArcadeBattle: Boolean;

function TryShowQueuedTextQuest: Boolean;

function TryRunQueuedPlanetaryBattle: Boolean;

function TryShowQueuedVideo: Boolean;

function TryDispatchScriptTakeoff: Boolean;

function TryDispatchScriptEndTurn: Boolean;

function TryDispatchResumingScriptRequest: Boolean;

function DispatchPendingScriptRequests: Boolean;

procedure StartScriptRequestThread;
procedure StopScriptRequestThread;

procedure CompleteQueuedArcadeBattle(Status: Integer);

// Co-op: CompleteQueuedArcadeBattle for one request of the queue: the host completes a network
// client's script arcade with the status it sent (CoopCommands). The script resumes as its owner.
procedure CompleteScriptArcadeBattle(Request: PScriptABRequest; Status: Integer);

// Co-op: a network client's script arcade is over on the client: the request leaves its queue
// without the script's sequel, which is the host's (the result goes there, CoopSession).
procedure DropScriptArcadeBattle(Request: PScriptABRequest);

// Co-op: the arcade request this copy shows now (moved to the front of the queue), or nil: another
// human's requests wait for it.
function LocalArcadeRequest: PScriptABRequest;

// Frees an arcade request with its ships.
procedure DisposeArcadeRequest(Request: PScriptABRequest);

procedure CompleteQueuedTextQuest(Status: TScriptQuestStatus);

// Co-op: CompleteQueuedTextQuest for one request of the queue: the host completes a network
// client's script quest with the status it sent (CoopCommands). The script resumes as its owner.
procedure CompleteScriptTextQuest(Request: PQueuedTextQuest; Status: TScriptQuestStatus);

// Co-op: a network client's script quest is over on the client: the request leaves its queue
// without the script's sequel, which is the host's (the result goes there, CoopSession).
procedure DropScriptTextQuest(Request: PQueuedTextQuest);

// Co-op: the human a request queued now is for (GetPlayer: a script's owner while its code runs
// as that human, the client whose dialogue the host repeats); nil without a galaxy.
function CoopRequestHuman: TObject;

procedure CompleteQueuedPlanetaryBattle(Status: Integer);

// Co-op (checklist p6-owner): CompleteQueuedPlanetaryBattle for one request of the queue, not only
// the first: the host completes a network client's script battle with the result it sent
// (CoopCommands). The script resumes as its owner (TScript.RunTurnCode).
procedure CompleteScriptPlanetaryBattle(Request: PScriptPBRequest; Status: Integer);

procedure CompleteQueuedVideo(Status: Integer);

procedure LogScriptStepCount(ExpressionCount: Integer);

procedure InitializeScriptEngine;

procedure FinalizeScriptEngine;

procedure RunGlobalScriptsForContext(Star: TStar; RunFrom: Integer);

function TryStartScriptByName(AnchorStar: TStar; AnchorPlanet: TPlanet; Name: WideString): Boolean;

function TryStartScriptInstanceFromTemplate(AnchorStar: TStar; AnchorPlanet: TPlanet; TemplateIndex: Integer): Boolean;

function TryRestartScript(Script: TScript; AnchorStar: TStar; AnchorPlanet: TPlanet): Boolean;

procedure CompileScriptTemplateCondition(TemplateIndex: Integer);

function IsStarProtectedByScript(Star: TStar): Boolean;

function ScriptDefinitionBit(Value: Cardinal; BitIndex: Integer): Boolean;

function DecodeScriptRaceMask(Value: Cardinal): TOwnerMask;

function DecodeScriptOwnerMask(Value: Cardinal): TOwnerMask;

function DecodeScriptEconomyMask(Value: Cardinal): TPlanetEconomies;

function DecodeScriptGovernmentMask(Value: Cardinal): TPlanetGovernments;

function DecodeScriptShipTypeMask(Value: Cardinal): TScriptShipTypeMask;

function DecodeScriptDominatorMask(Value: Cardinal; KlingType: TKlingType): TDominatorSeriesMask;

function DecodeScriptItemOwner(Value: Integer): TOwnerId;

function DecodeScriptRelationLevel(Value: Integer): TRelationLevel;

function ScriptShipMatchesType(
    Ship: TShip;
    ShipTypeMask: TScriptShipTypeMask;
    StationNames: WideString;
    DominatorMasks: array of TDominatorSeriesMask
): Boolean;

function CollectScriptCandidateShips(Star: TStar): TList;

function FindScriptGroupCandidate(Candidates: TList; Group: TScriptGroup): TShip;

function GetScriptShipBindingForContext(Ship: TShip; Script: TScript): TScriptShip;

procedure ClearScriptDialogRules;

procedure ExecuteScriptText(SourceText: WideString; Scope: TVarArrayEC);

function CompileScriptText(SourceText: WideString): TCodeEC;

procedure RunScriptCode(ContextName: WideString; Code: TCodeEC; ParentCode: TCodeEC);

function GetCachedActionCode(var Cache: TScriptCache; Name: WideString; Config: TBlockParEC): TScriptCacheUnit;

procedure ExecuteGameplayUiCode(Block: TBlockParEC; VirtualKey: Cardinal);

procedure ScriptSnap(out Snapshot: TScriptContextSnapshot);

procedure ScriptUnSnap(Snapshot: TScriptContextSnapshot);

function RunItemUseCode(Item: TItem; Ship: TShip): Integer;

function RunItemConfigActionCode(
    Item: TItem;
    ActionType: TScriptActionType;
    Ship: TShip;
    Object1: TObject;
    Object2: TObject;
    Param: PtrInt
): PtrInt;

function RunCustomShipInfoActionCode(
    Info: PCustomShipInfo;
    ActionType: TScriptActionType;
    Ship: TShip;
    Object1: TObject;
    Object2: TObject;
    Param: PtrInt
): PtrInt;

function GetScriptContextDescription: WideString;

implementation

uses
  GameDiagnostics,
{$IFDEF NATIVE_SCRIPT_MODS}
  NativeScriptLibrary,
{$ENDIF}
  GI_MessageLoop,
  GI_MessageBox,
  GI_XviD,
  GameSystem,
  GameEvents,
  Robot,
  fPanelMain,
  fShip2,
  fStarMap,
  BreakMessageGIException,
  EC_Cache,
  EC_CacheBuf,
  GR_Main,
  Globals,
  GlobalsV,
  aConst,
  aKling,
  aPlayer,
  aRanger,
  aRuins,
  aScriptFun,
  aTranclucator,
  aWarrior,
  CoopCommands,
  CoopSession,
  CoopTeamJournal;

procedure AddScriptCallHistory(E: Exception);
var
  I, Position, Count: Integer;
  Cell: TVarEC;
  Text, Name: UnicodeString;
begin
  if (E = nil) or (E is EBreakMessageGI) then
    Exit;
  try
    Count := ScriptCallTraceCount;
    if Count > Length(ScriptCallTrace) then
      Count := Length(ScriptCallTrace);
    Position := (ScriptCallTracePosition - Count + Length(ScriptCallTrace)) mod Length(ScriptCallTrace);
    Text := '';
    for I := 1 to Count do
    begin
      Cell := ScriptCallTrace[Position];
      if Cell <> nil then
      begin
        Name := Copy(Cell.Name, 1, 80);
        if Length(Text) + Length(Name) > 960 then
        begin
          Text := Text + ' > ...';
          Break;
        end;
        if Text <> '' then
          Text := Text + ' > ';
        Text := Text + Name;
      end;
      Position := (Position + 1) mod Length(ScriptCallTrace);
    end;
    if Text <> '' then
      AddGameExceptionContext(E, 'Script calls (oldest first): ' + Text);
  except
    // Diagnostics must not replace the script's original exception.
  end;
end;

// A piece of a script's source text; SR_SCRIPT_SOURCE=<part of a script's file name> logs it (for
// finding out what a script does, e.g. when its dialogue starts).
function ReadScriptSource(Buffer: TBufEC; const FileName, Part: WideString): WideString;
var
  Wanted: string;
begin
  Result := Buffer.ReadWideString;
  Wanted := LowerCase(GetEnvironmentVariable('SR_SCRIPT_SOURCE'));
  if (Wanted <> '') and (Pos(Wanted, LowerCase(string(FileName))) > 0) then
    LogGameMessage(gllInfo, 'script', FileName + ' ' + Part + ': ' + Result);
end;

function ScriptUiMuted(const Name: string): Boolean;
begin
  Result := ScriptReplayActive;
  if Result then
  begin
    LogGameMessage(gllInfo, 'script', Name + ' left out: the host repeats a client''s dialogue');
    Exit;
  end;
  // Co-op (checklist p6-owner): the code of another human's script; that human is not looking.
  Result := (CoopScriptPlayerUsers > 0) and (CoopScriptPlayer <> nil);
  if Result then
    LogGameMessage(gllInfo, 'script', Name + ' left out: the script runs for ' + TPlayer(CoopScriptPlayer).Name
        + ', who is not the active player');
end;

function EnterScriptOwner(Script: TScript): TObject;
begin
  if Script = nil then
    Result := EnterScriptPlayer(nil)
  else
    Result := EnterScriptPlayer(Script.CoopOwner);
end;

function EnterScriptPlayer(Player: TObject): TObject;
begin
  Result := nil;
  if (CoopScriptPlayerUsers > 0) then
    Result := CoopScriptPlayer;
  if (Player = nil) or (Player = GetPlayer) or not IsHumanPlayer(Player) then
    Exit;
  if Result = nil then
    InterlockedIncrement(CoopScriptPlayerUsers);
  CoopScriptPlayer := Player;
  if Galaxy <> nil then
    SwitchPerHumanScriptVariables(Player, Galaxy.HumanPlayers);
end;

function CoopPerHumanScript(const TemplateName: WideString): Boolean;
var
  Name: WideString;
begin
  // A template's name (MS_Begin) or a running script's file name (Script.MS_Begin).
  Name := TemplateName;
  if Copy(Name, 1, 7) = 'Script.' then
    Name := Copy(Name, 8, MaxInt);
  Result := (Galaxy <> nil) and (Galaxy.HumanPlayers.Count > 1)
      and ((Name = 'MS_Begin') or (Name = 'MS_SB1') or (Name = 'MS_SB2') or (Name = 'MS_PB')
      or (Name = 'PC_part0') or (Name = 'PC_final'));
end;

function ActiveScriptIndexOf(TemplateIndex: Integer): Integer;
var
  Template: TScriptTemplUnit;
  Script: TScript;
  I: Integer;
begin
  Template := ScriptTemplates[TemplateIndex];
  Result := Template.ActiveScriptIndex;
  if (Result < 0) or not CoopPerHumanScript(Template.Name) then
    Exit;
  for I := 0 to Galaxy.Scripts.Count - 1 do
  begin
    Script := Galaxy.Scripts[I];
    if (Script.ScriptFileName = Template.FileName)
        and ((Script.CoopOwner = nil) or (Script.CoopOwner = GetPlayer)) then
      Exit(I);
  end;
  Result := -1;
end;

function CoopPerHumanVariable(const Name: WideString): Boolean;
begin
  Result := (Copy(Name, 1, 9) = 'MS_Begin_') or (Copy(Name, 1, 7) = 'MS_SB1_')
      or (Copy(Name, 1, 7) = 'MS_SB2_') or (Copy(Name, 1, 6) = 'MS_PB_');
end;

function PerHumanBank(Human: TObject; CreateIt: Boolean): TVarArrayEC;
begin
  Result := TVarArrayEC(TPlayer(Human).CoopScriptVars);
  if (Result = nil) and CreateIt then
  begin
    Result := TVarArrayEC.Create;
    TPlayer(Human).CoopScriptVars := Result;
  end;
end;

procedure SwitchPerHumanScriptVariables(Human: TObject; Humans: TList);
var
  I: Integer;
  Cell, Kept: TVarEC;
  Bank: TVarArrayEC;
begin
  if (Human = nil) or (Humans = nil) or (Humans.Count < 2) or (Humans.IndexOf(Human) < 0)
      or (SharedScriptVariables = nil) then
    Exit;
  if (CoopVarsHolder = nil) or (Humans.IndexOf(CoopVarsHolder) < 0) then
    CoopVarsHolder := Humans[0];
  if CoopVarsHolder = Human then
    Exit;
  Bank := PerHumanBank(CoopVarsHolder, True);
  Bank.Clear;
  for I := 0 to SharedScriptVariables.Count - 1 do
  begin
    Cell := SharedScriptVariables.GetItemNE(I);
    if (Cell <> nil) and CoopPerHumanVariable(Cell.Name) then
      Bank.Add(Cell.Name, Cell.Kind).AssignFrom(Cell, True);
  end;
  Bank := PerHumanBank(Human, False);
  for I := 0 to SharedScriptVariables.Count - 1 do
  begin
    Cell := SharedScriptVariables.GetItemNE(I);
    if (Cell = nil) or not CoopPerHumanVariable(Cell.Name) then
      Continue;
    Kept := nil;
    if Bank <> nil then
      Kept := Bank.GetVarNE(Cell.Name);
    if Kept = nil then
      Kept := GlobalScriptVariables.GetVarNE(Cell.Name);
    if Kept <> nil then
      Cell.AssignFrom(Kept, True);
  end;
  CoopVarsHolder := Human;
end;

procedure SavePerHumanScriptVariables(Buffer: TBufEC; Humans: TList);
var
  I: Integer;
  Bank: TVarArrayEC;
begin
  Buffer.AddByte(Byte(Humans.IndexOf(CoopVarsHolder) + 1));
  for I := 0 to Humans.Count - 1 do
  begin
    Bank := PerHumanBank(Humans[I], False);
    Buffer.AddBoolean((Humans[I] <> CoopVarsHolder) and (Bank <> nil));
    if (Humans[I] <> CoopVarsHolder) and (Bank <> nil) then
      Bank.SaveToBuffer(Buffer);
  end;
end;

procedure ResetPerHumanScriptVariables(Humans: TList);
var
  I: Integer;
begin
  CoopVarsHolder := nil;
  if Humans <> nil then
    for I := 0 to Humans.Count - 1 do
      FreeAndNil(TPlayer(Humans[I]).CoopScriptVars);
end;

procedure LoadPerHumanScriptVariables(Buffer: TBufEC; Humans: TList);
var
  I, Holder: Integer;
begin
  ResetPerHumanScriptVariables(Humans);
  Holder := Buffer.GetByte;
  if Holder > Humans.Count then
    raise EAbort.Create('Err in human players load: script variables holder');
  if Holder > 0 then
    CoopVarsHolder := Humans[Holder - 1];
  for I := 0 to Humans.Count - 1 do
    if Buffer.GetBoolean then
      PerHumanBank(Humans[I], True).LoadFromBuffer(Buffer);
end;

function OtherScriptInstanceIndex(TemplateIndex: Integer): Integer;
var
  Template: TScriptTemplUnit;
  I: Integer;
begin
  Result := -1;
  Template := ScriptTemplates[TemplateIndex];
  if not CoopPerHumanScript(Template.Name) then
    Exit;
  for I := 0 to Galaxy.Scripts.Count - 1 do
    if TScript(Galaxy.Scripts[I]).ScriptFileName = Template.FileName then
      Exit(I);
end;

procedure LeaveScriptOwner(Saved: TObject);
begin
  if (CoopScriptPlayerUsers > 0) and (CoopScriptPlayer <> nil) and (Saved = nil) then
  begin
    CoopScriptPlayer := nil;
    InterlockedDecrement(CoopScriptPlayerUsers);
  end
  else if Saved <> nil then
    CoopScriptPlayer := Saved;
  if Galaxy <> nil then
    SwitchPerHumanScriptVariables(GetPlayer, Galaxy.HumanPlayers);
end;

function ScriptOwnedByOther(Script: TScript): Boolean;
begin
  Result := (Script <> nil) and (Script.CoopOwner <> nil) and (Script.CoopOwner <> GetPlayer)
      and IsHumanPlayer(Script.CoopOwner);
end;

function ScriptRequestIsLocal(Script: TScript): Boolean;
begin
  Result := not ScriptOwnedByOther(Script);
end;

function HumanHoldingItem(Item: TObject): TObject;
var
  I, J: Integer;
  Human: TPlayer;
begin
  Result := nil;
  if (Item = nil) or (Galaxy = nil) then
    Exit;
  for I := 0 to Galaxy.HumanPlayers.Count - 1 do
  begin
    Human := TPlayer(Galaxy.HumanPlayers[I]);
    if (Human.Inventory.IndexOf(Item) >= 0) or (Human.Artefacts.IndexOf(Item) >= 0) then
      Exit(Human);
    if Human.StorageEntries <> nil then
      for J := 0 to Human.StorageEntries.Count - 1 do
        if PStorageEntry(Human.StorageEntries[J]).Item = Item then
          Exit(Human);
  end;
end;

function ScriptItemHolder(Script: TScript): TObject;
var
  I: Integer;
  ScriptItem: TScriptItem;
begin
  Result := nil;
  if (Script = nil) or (Script.Items = nil) then
    Exit;
  for I := 0 to Script.Items.Count - 1 do
  begin
    ScriptItem := TScriptItem(Script.Items[I]);
    if ScriptItem.Item = nil then
      Continue;
    Result := HumanHoldingItem(ScriptItem.Item);
    if (Result <> nil) and (Result <> GetPlayer) then
      Exit;
    Result := nil;
  end;
end;

function CoopSeveralHumans: Boolean;
begin
  Result := (Galaxy <> nil) and (Galaxy.HumanPlayers.Count > 1);
end;

function ScriptLeadTakeable(Script: TScript): Boolean;
begin
  Result := ScriptOwnedByOther(Script) and CoopTeamLineScript(Script.ScriptFileName)
      and CoopTeamLineOpenTo(Script.ScriptFileName, GetPlayer) and (ScriptItemHolder(Script) = nil);
end;

function ScriptDialoguesOffered(Script: TScript): Boolean;
begin
  // Co-op (CoopEndings): a human who left the game with its own ending talks with nobody.
  if (GetPlayer <> nil) and GetPlayer.CoopEnded and CoopSeveralHumans then
    Exit(False);
  if ScriptOwnedByOther(Script) then
    Result := ScriptLeadTakeable(Script)
  else
    // A human's own line stays its own as in the original (a leader that left the clan keeps it).
    Result := (Script = nil) or (Script.CoopOwner <> nil) or not CoopSeveralHumans
        or CoopTeamLineOpenTo(Script.ScriptFileName, GetPlayer);
end;

procedure TakeOverScriptLead(Script: TScript);
var
  Holder: TObject;
begin
  if (Script <> nil) and (Script.CoopOwner = nil) and CoopSeveralHumans
      and CoopTeamLineClaimable(Script.ScriptFileName) then
  begin
    if not CoopTeamLineOpenTo(Script.ScriptFileName, GetPlayer) then
    begin
      LogGameMessage(gllWarning, 'script', Script.ScriptFileName + ' shows ' + GetPlayer.Name
          + ' a dialogue though it does not meet the line''s condition; it stays the galaxy''s');
      Exit;
    end;
    LogGameMessage(gllInfo, 'script', Script.ScriptFileName + ': ' + GetPlayer.Name + ' takes the lead (the first)');
    Script.CoopOwner := GetPlayer;
    Exit;
  end;
  if not ScriptOwnedByOther(Script) or not CoopTeamLineScript(Script.ScriptFileName) then
    Exit;
  if not CoopTeamLineOpenTo(Script.ScriptFileName, GetPlayer) then
  begin
    // The screens do not offer such a script's dialogues (ScriptDialoguesOffered).
    LogGameMessage(gllWarning, 'script', Script.ScriptFileName + ' shows ' + GetPlayer.Name
        + ' a dialogue though it does not meet the line''s condition; its lead stays with '
        + TPlayer(Script.CoopOwner).Name);
    Exit;
  end;
  Holder := ScriptItemHolder(Script);
  if Holder <> nil then
  begin
    // The screens do not offer such a script's dialogues (ScriptDialoguesOffered).
    LogGameMessage(gllWarning, 'script', Script.ScriptFileName + ' shows ' + GetPlayer.Name
        + ' a dialogue while its quest item is with ' + TPlayer(Holder).Name + '; its lead stays with '
        + TPlayer(Script.CoopOwner).Name);
    Exit;
  end;
  LogGameMessage(gllInfo, 'script', Script.ScriptFileName + ': ' + GetPlayer.Name + ' takes the lead over from '
      + TPlayer(Script.CoopOwner).Name);
  Script.CoopOwner := GetPlayer;
end;

procedure ScriptDialogEmit(const Key: WideString; Value: Integer);
begin
  if Assigned(ScriptDialogEmitHook) then
    ScriptDialogEmitHook(Key, Value);
end;

procedure ClearPendingScriptRequests;
begin
  ResumingScript := nil;
  while QueuedTextQuests.Count > 0 do
  begin
    Dispose(PQueuedTextQuest(QueuedTextQuests[0]));
    QueuedTextQuests.Delete(0);
  end;
  while QueuedArcadeBattles.Count > 0 do
  begin
    DisposeArcadeRequest(QueuedArcadeBattles[0]);
    QueuedArcadeBattles.Delete(0);
  end;
  while QueuedPlanetaryBattles.Count > 0 do
  begin
    Dispose(PScriptPBRequest(QueuedPlanetaryBattles[0]));
    QueuedPlanetaryBattles.Delete(0);
  end;
  while QueuedVideos.Count > 0 do
  begin
    Dispose(PScriptVDRequest(QueuedVideos[0]));
    QueuedVideos.Delete(0);
  end;
  ScriptTakeoffRequested := False;
  ScriptEndTurnRequested := False;
  ScriptTakeoffHuman := nil;
  ScriptEndTurnHuman := nil;
  StagedArcadeShips.Clear;
  StagedArcadeShipScript := nil;
end;

// Co-op (checklist p6-owner): the script of request Index of Queue (each queue has its own record).
function QueuedRequestScript(Queue: TList; Index: Integer): TScript;
begin
  if Queue = QueuedTextQuests then
    Result := PQueuedTextQuest(Queue[Index]).Script
  else if Queue = QueuedArcadeBattles then
    Result := PScriptABRequest(Queue[Index]).Script
  else if Queue = QueuedPlanetaryBattles then
    Result := PScriptPBRequest(Queue[Index]).Script
  else
    Result := PScriptVDRequest(Queue[Index]).Script;
end;

function QueuedRequestHuman(Queue: TList; Index: Integer): TObject;
begin
  if Queue = QueuedTextQuests then
    Result := PQueuedTextQuest(Queue[Index]).CoopHuman
  else if Queue = QueuedArcadeBattles then
    Result := PScriptABRequest(Queue[Index]).CoopHuman
  else if Queue = QueuedPlanetaryBattles then
    Result := PScriptPBRequest(Queue[Index]).CoopHuman
  else
    Result := PScriptVDRequest(Queue[Index]).CoopHuman;
end;

function CoopRequestHuman: TObject;
begin
  if Galaxy = nil then
    Result := nil
  else
    Result := GetPlayer;
end;

function ScriptHumanIsLocal(Human: TObject): Boolean; forward;

// Co-op: request Index of Queue is shown on this copy now. Its human decides (the one the script
// ran as when it asked: its owner, a client whose dialogue the host repeats, or the active player
// for a script of the whole galaxy); a request without one (an older save) goes by its script.
function RequestIsLocal(Queue: TList; Index: Integer): Boolean;
var
  Human: TObject;
begin
  Human := QueuedRequestHuman(Queue, Index);
  if Human <> nil then
    Result := ScriptHumanIsLocal(Human)
  else
    Result := ScriptRequestIsLocal(QueuedRequestScript(Queue, Index));
end;

// Co-op (checklist p6-owner): the first request of Queue that is shown on this copy now
// (RequestIsLocal) is moved to the front, where the screens read it. False if there is none:
// another human's requests wait for it. With one human the front one is always local.
function BringLocalRequestToFront(Queue: TList): Boolean;
var
  I: Integer;
  Request: Pointer;
begin
  for I := 0 to Queue.Count - 1 do
    if RequestIsLocal(Queue, I) then
    begin
      if I > 0 then
      begin
        Request := Queue[I];
        Queue.Delete(I);
        Queue.Insert(0, Request);
      end;
      Exit(True);
    end;
  Result := False;
end;

function HasLocalRequest(Queue: TList): Boolean;
var
  I: Integer;
begin
  for I := 0 to Queue.Count - 1 do
    if RequestIsLocal(Queue, I) then
      Exit(True);
  Result := False;
end;

// The take-off or end of turn a script asked for is the active player's (or nobody's in
// particular: the request came before co-op knew whose it was).
function ScriptHumanIsLocal(Human: TObject): Boolean;
begin
  Result := (Human = nil) or (Human = GetPlayer) or not IsHumanPlayer(Human);
end;

function HasPendingScriptRequests: Boolean;
begin
  // Co-op (checklist p6-owner): only the requests shown on this copy now.
  Result :=
      HasLocalRequest(QueuedArcadeBattles)
          or HasLocalRequest(QueuedTextQuests)
          or HasLocalRequest(QueuedPlanetaryBattles)
          or HasLocalRequest(QueuedVideos)
          or (ScriptTakeoffRequested and ScriptHumanIsLocal(ScriptTakeoffHuman))
          or (ScriptEndTurnRequested and ScriptHumanIsLocal(ScriptEndTurnHuman));
end;

function HumanHasScriptRequest(Human: TObject): Boolean;

  function InQueue(Queue: TList): Boolean;
  var
    I: Integer;
    Owner: TObject;
  begin
    for I := 0 to Queue.Count - 1 do
    begin
      Owner := QueuedRequestHuman(Queue, I);
      if (Owner = nil) and (QueuedRequestScript(Queue, I) <> nil) then
        Owner := QueuedRequestScript(Queue, I).CoopOwner;
      if Owner = Human then
        Exit(True);
    end;
    Result := False;
  end;

begin
  Result := InQueue(QueuedArcadeBattles) or InQueue(QueuedTextQuests) or InQueue(QueuedPlanetaryBattles)
      or InQueue(QueuedVideos) or (ScriptTakeoffRequested and (ScriptTakeoffHuman = Human))
      or (ScriptEndTurnRequested and (ScriptEndTurnHuman = Human));
end;

function TryShowQueuedArcadeBattle: Boolean;
var
  Request: PScriptABRequest;
begin
  Result := False;
  if BringLocalRequestToFront(QueuedArcadeBattles) then
  begin
    Request := QueuedArcadeBattles[0];
    ArcadeBattleScreen.SelectedMapName := Request.MapName;
    case CurrentScreenId of
      screenEquipmentShop, screenGovernment, screenInfo, screenGoodsShop:
        if GetPlayer.CurrentPlanet <> nil then
          ScriptArcadeReturnScreenId := Ord(screenPlanet)
        else
          ScriptArcadeReturnScreenId := Ord(screenRuinsTalk);
    else
      ScriptArcadeReturnScreenId := Ord(CurrentScreenId);
    end;
    RequestedScreenId := screenArcadeBattle;
    TMessageLoopGI(RegisteredScreens[CurrentScreenId]).RequestClose(1);
    Result := True;
  end;
end;

function TryShowQueuedTextQuest: Boolean;
begin
  Result := False;
  if BringLocalRequestToFront(QueuedTextQuests) then
  begin
    StandaloneQuestMode := False;
    case CurrentScreenId of
      screenEquipmentShop, screenGovernment, screenInfo, screenGoodsShop:
        if GetPlayer.CurrentPlanet <> nil then
          QuestReturnScreenId := screenPlanet
        else
          QuestReturnScreenId := screenRuinsTalk;
    else
      QuestReturnScreenId := CurrentScreenId;
    end;
    RequestedScreenId := screenPlanetQuest;
    TMessageLoopGI(RegisteredScreens[CurrentScreenId]).RequestClose(1);
    Result := True;
  end;
end;

function TryRunQueuedPlanetaryBattle: Boolean;
var
  Request: PScriptPBRequest;
  Status, ScriptIndex: Integer;
  Failed: Boolean;
  BattleFailure: TGameExceptionReport;
begin
  Result := False;
  if BringLocalRequestToFront(QueuedPlanetaryBattles) then
  begin
    Status := 0;
    Request := QueuedPlanetaryBattles[0];
    BattleFailure := nil;
    try
      try
        Failed := False;
        // Co-op (p5-robots): the ranger is parked meanwhile. A network client's result goes to the
        // host below (checklist p6-owner), so the client leaves the park with it.
        CoopBattleStarted;
        try
          Status := FRun(Request.MapName, Request.StartText, Request.SuccessText, Request.FailureText, Request.PlaceText);
        finally
          if not CoopIsNetworkClient then
            CoopBattleLeft;
        end;
      except
        on E: Exception do
        begin
          if CoopIsNetworkClient then
            CoopBattleLeft;
          BattleFailure := CaptureGameException('running planetary battle ' + Request.MapName);
          LogGameException(BattleFailure, 'robots', gllWarning);
          Failed := True;
        end;
      end;
      if Failed then
      begin
        if ShowMessageBoxGI(
                TMessageLoopGI(RegisteredScreens[CurrentScreenId]),
                LocalizedColorText('FormGov.BattlePlanetQuestCrashed'),
                mbgOK or mbgCancel or mbgQuestion)
            = mbgResultOK then
          Status := 3
        else
          raise EGameDiagnosticException.Create(BattleFailure.Clone);
      end;
    finally
      BattleFailure.Free;
    end;
    // Co-op (checklist p6-owner): on a network client the script's sequel is the host's: the
    // client sends how the battle ended and drops its request; the host's snapshot brings the rest
    // (the request again, if the battle did not take place).
    if CoopIsNetworkClient and (Status <> 0) and (Status <> 1) then
    begin
      ScriptIndex := Galaxy.Scripts.IndexOf(Request.Script);
      if (Status = RobotBattleFailed) and (ShowMessageBoxGI(
              TMessageLoopGI(RegisteredScreens[CurrentScreenId]),
              LocalizedColorText('Coop.BattleHostFailedScript'),
              mbgOK or mbgCancel or mbgQuestion)
          <> mbgResultOK) then
        Status := 2;
      LogGameMessage(gllInfo, 'robots', Format('Script planetary battle on %s (script %d): %d, the result goes to the host',
          [AnsiString(Request.MapName), ScriptIndex, Status]));
      CoopSendBattleResult(pbScript, RobotMapIdByFile(Request.MapName), ScriptIndex, Status, RobotBattleStatistics, 0);
      if Status = 3 then
        LastScriptBattleStatus := 2
      else if Status <> RobotBattleFailed then
        LastScriptBattleStatus := 3;
      QueuedPlanetaryBattles.Delete(0);
      Dispose(Request);
      if not HasPendingScriptRequests then
        ResumingScript := nil;
      RequestedScreenId := CurrentScreenId;
      TMessageLoopGI(RegisteredScreens[CurrentScreenId]).RequestClose(1);
      Result := True;
      Exit;
    end;
    if CoopIsNetworkClient then
      CoopBattleLeft;
    // Co-op (checklist rh-crash): robot_host failed, the battle did not take place. Again (the
    // request stays queued and the screen reopens into it), or the script gets a lost battle:
    // it waits for a result, and a crash should not leave its quest hanging.
    if Status = RobotBattleFailed then
    begin
      LogGameMessage(gllInfo, 'robots', 'Script planetary battle not counted: ' + RobotBattleFailure);
      if ShowMessageBoxGI(
              TMessageLoopGI(RegisteredScreens[CurrentScreenId]),
              LocalizedColorText('Coop.BattleHostFailedScript'),
              mbgOK or mbgCancel or mbgQuestion)
          = mbgResultOK then
      begin
        RequestedScreenId := CurrentScreenId;
        TMessageLoopGI(RegisteredScreens[CurrentScreenId]).RequestClose(1);
        Result := True;
        Exit;
      end;
      Status := 2;
    end;
    if Status = 0 then
      Exit;
    if Status = 1 then
    begin
      RequestedScreenId := screenMainMenu;
      TMessageLoopGI(RegisteredScreens[CurrentScreenId]).RequestClose(1);
      Exit;
    end;
    if Status = 3 then
      Status := 2
    else
      Status := 3;
    RequestedScreenId := CurrentScreenId;
    TMessageLoopGI(RegisteredScreens[CurrentScreenId]).RequestClose(1);
    LogGameMessage(gllInfo, 'robots', Format('Script planetary battle on %s: GRobotStatus %d',
        [AnsiString(Request.MapName), Status]));
    LastScriptBattleStatus := Status;
    CompleteQueuedPlanetaryBattle(Status);
    Result := True;
  end;
end;

function TryShowQueuedVideo: Boolean;
var
  Request: PScriptVDRequest;
  Video: TxvidGI;
begin
  Result := False;
  if BringLocalRequestToFront(QueuedVideos) then
  begin
    Request := QueuedVideos[0];
    if not SkipVideo and (RegisteredScreens[CurrentScreenId] = RuinsTalkScreen) then
    begin
      Video := TMessageLoopGI(RegisteredScreens[CurrentScreenId]).GetByName('Film') as TxvidGI;
      Video.SetActive(True);
      if Video.ImageOpen(Request.Video, False) then
      begin
        if MusicEnabled then
        begin
          MusicManager.StopImmediately;
          while MusicManager.IsPlaying do
            SysUtils.Sleep(1);
        end;
        if MusicEnabled then
        begin
          MusicManager.PlayCategory(Request.Soundtrack);
          while not MusicManager.IsPlaying do
            SysUtils.Sleep(1);
        end;
        RuinsTalkScreen.ScriptVideoStartedAt := GameTickCount;
        if RuinsTalkScreen.ScriptVideoTimer <> nil then
        begin
          RuinsTalkScreen.CancelCallbackTimer(RuinsTalkScreen.ScriptVideoTimer);
          RuinsTalkScreen.ScriptVideoTimer := nil;
        end;
        RuinsTalkScreen.ScriptVideoTimer := RuinsTalkScreen.ScheduleCallbackTimer(5, 5, RuinsTalkScreen.AdvanceScriptVideo);
      end
      else
        CompleteQueuedVideo(3);
    end
    else
      CompleteQueuedVideo(3);
    Result := True;
  end;
end;

function TryDispatchScriptTakeoff: Boolean;
begin
  Result := False;
  if ScriptTakeoffRequested and ScriptHumanIsLocal(ScriptTakeoffHuman) then
  begin
    ScriptTakeoffRequested := False;
    ScriptTakeoffHuman := nil;
    if (GetPlayer.CurrentPlanet <> nil) or (GetPlayer.DockedTo <> nil) then
    begin
      GetPlayer.OrderTakeoff;
      Galaxy.PrimeIntegrityChecksum(212);
      if GetPlayer.Order = soTakeoff then
      begin
        HangarScreen.TryTakeOff;
        ScriptEndTurnRequested := False;
        TMessageLoopGI(RegisteredScreens[CurrentScreenId]).RequestClose(1);
        Result := True;
      end;
    end;
  end;
end;

function TryDispatchScriptEndTurn: Boolean;
begin
  Result := False;
  if ScriptEndTurnRequested and ScriptHumanIsLocal(ScriptEndTurnHuman) then
  begin
    ScriptEndTurnRequested := False;
    ScriptEndTurnHuman := nil;
    if CurrentScreenId = screenRuinsTalk then
      TMessageLoopGIWithMainPanel(RegisteredScreens[CurrentScreenId]).MainPanel.EndTurnClicked(nil)
    else if CurrentScreenId = screenPlanet then
      TMessageLoopGIWithMainPanel(RegisteredScreens[CurrentScreenId]).MainPanel.EndTurnClicked(nil)
    else if CurrentScreenId = screenPlanetNO then
      TMessageLoopGIWithMainPanel(RegisteredScreens[CurrentScreenId]).MainPanel.EndTurnClicked(nil)
    else if CurrentScreenId = screenStarMap then
      TfStarMap(RegisteredScreens[CurrentScreenId]).EndTurnAfterOpen := True;
    Result := True;
  end;
end;

function TryDispatchResumingScriptRequest: Boolean;
var
  I: Integer;
  Quest, Arcade, Planetary, Video: PQueuedTextQuest;
begin
  Result := False;
  // Co-op (checklist p6-owner): another human's script resumes on that human's turn or copy.
  if (ResumingScript = nil) or ((Galaxy.Scripts.IndexOf(ResumingScript) >= 0) and not ScriptRequestIsLocal(ResumingScript)) then
    Exit;
  // Native code uses the text-quest record view for all four queues. The
  // $0C comparison is therefore not the Script field of the other records;
  // for video requests it even reads beyond their declared $0C allocation.
  for I := 0 to QueuedVideos.Count - 1 do
  begin
    Video := QueuedVideos[I];
    if Video.Script <> ResumingScript then
      Continue;
    if I > 0 then
    begin
      QueuedVideos.Delete(I);
      QueuedVideos.Insert(0, Video);
    end;
    TryShowQueuedVideo;
    Result := True;
    Exit;
  end;
  for I := 0 to QueuedTextQuests.Count - 1 do
  begin
    Quest := QueuedTextQuests[I];
    if Quest.Script <> ResumingScript then
      Continue;
    if I > 0 then
    begin
      QueuedTextQuests.Delete(I);
      QueuedTextQuests.Insert(0, Quest);
    end;
    TryShowQueuedTextQuest;
    Result := True;
    Exit;
  end;
  for I := 0 to QueuedArcadeBattles.Count - 1 do
  begin
    Arcade := QueuedArcadeBattles[I];
    if Arcade.Script <> ResumingScript then
      Continue;
    if I > 0 then
    begin
      QueuedArcadeBattles.Delete(I);
      QueuedArcadeBattles.Insert(0, Arcade);
    end;
    TryShowQueuedArcadeBattle;
    Result := True;
    Exit;
  end;
  for I := 0 to QueuedPlanetaryBattles.Count - 1 do
  begin
    Planetary := QueuedPlanetaryBattles[I];
    if Planetary.Script <> ResumingScript then
      Continue;
    if I > 0 then
    begin
      QueuedPlanetaryBattles.Delete(I);
      QueuedPlanetaryBattles.Insert(0, Planetary);
    end;
    TryRunQueuedPlanetaryBattle;
    Result := True;
    Exit;
  end;
end;

function DispatchPendingScriptRequests: Boolean;
begin
  Result := True;
  if (TurnCalculationThread <> nil) and TurnCalculationThread.IsRunning then
    TurnCalculationThread.WaitForIdle(INFINITE);
  if TryDispatchResumingScriptRequest then
    Exit;
  if TryShowQueuedArcadeBattle then
    Exit;
  if TryShowQueuedTextQuest then
    Exit;
  if TryRunQueuedPlanetaryBattle then
    Exit;
  if TryShowQueuedVideo then
    Exit;
  if TryDispatchScriptTakeoff then
    Exit;
  TryDispatchScriptEndTurn;
  Result := False;
end;

procedure StartScriptRequestThread;
begin
  if ScriptRequestThread <> nil then
    if not ScriptRequestThread.IsRunning then
      ScriptRequestThread.Start;
end;

procedure StopScriptRequestThread;
begin
  if ScriptRequestThread <> nil then
  begin
    ScriptRequestThread.RequestStop;
    // Teardown must join even when the worker has already reported a failure.
    WaitGameEvent(ScriptRequestThread.IdleEvent, INFINITE);
  end;
end;

constructor TScriptThread.Create;
begin
  inherited Create('script');
end;

procedure TScriptThread.Execute;
var
  Events: array[0..1] of TGameEventHandle;
begin
  if IsStopRequested then
    Exit;
  if (TurnCalculationThread <> nil) and TurnCalculationThread.IsRunning then
  begin
    // Shutdown must be able to join this worker while calculation is still
    // waiting for the UI. Keep the calculation's events alive until we leave.
    Events[0] := StopEvent;
    Events[1] := TurnCalculationThread.IdleEvent;
    if WaitGameEvents(Length(Events), @Events, False, INFINITE) = WAIT_OBJECT_0 then
      Exit;
    TurnCalculationThread.WaitForIdle(0);
  end;
  if IsStopRequested then
    Exit;
  if HasPendingScriptRequests then
  begin
    if CurrentScreenId = screenShip then
    begin
      ShipReturnScreenId := screenStarMap;
      TfShip2(RegisteredScreens[CurrentScreenId]).CloseClicked(nil);
      Exit;
    end;
    if GetPlayer.DockedTo <> nil then
      RequestedScreenId := screenRuinsTalk
    else if GetPlayer.CurrentPlanet <> nil then
    begin
      if GetPlayer.CurrentPlanet.OwnerId = oiUninhabited then
        RequestedScreenId := screenPlanetNO
      else
        RequestedScreenId := screenPlanet;
    end
    else
      RequestedScreenId := screenStarMap;
    TMessageLoopGI(RegisteredScreens[CurrentScreenId]).RequestClose(1);
  end;
end;

procedure DisposeArcadeRequest(Request: PScriptABRequest);
begin
  Request.Ships.Clear;
  Request.Ships.Free;
  Request.CoopShips.Free;
  Dispose(Request);
end;

function LocalArcadeRequest: PScriptABRequest;
begin
  if BringLocalRequestToFront(QueuedArcadeBattles) then
    Result := QueuedArcadeBattles[0]
  else
    Result := nil;
end;

procedure DropScriptArcadeBattle(Request: PScriptABRequest);
begin
  if QueuedArcadeBattles.IndexOf(Request) < 0 then
    Exit;
  QueuedArcadeBattles.Remove(Request);
  DisposeArcadeRequest(Request);
  if not HasPendingScriptRequests then
    ResumingScript := nil;
end;

procedure CompleteQueuedArcadeBattle(Status: Integer);
begin
  CompleteScriptArcadeBattle(QueuedArcadeBattles[0], Status);
end;

procedure CompleteScriptArcadeBattle(Request: PScriptABRequest; Status: Integer);
begin
  QueuedArcadeBattles.Remove(Request);
  ResumingScript := Request.Script;
  if Request.Script <> nil then
  begin
    Request.Script.InitCode.LocalVar.NamedItems['GABStatus'].AsInteger := Status;
    Request.Script.RunTurnCode;
    if Request.Script.InitCode.LocalVar.NamedItems['GABStatus'].AsInteger = Status then
      Request.Script.InitCode.LocalVar.NamedItems['GABStatus'].AsInteger := 0;
  end;
  DisposeArcadeRequest(Request);
  if not HasPendingScriptRequests then
    ResumingScript := nil;
end;

procedure CompleteQueuedTextQuest(Status: TScriptQuestStatus);
begin
  CompleteScriptTextQuest(QueuedTextQuests[0], Status);
end;

procedure DropScriptTextQuest(Request: PQueuedTextQuest);
var
  Index: Integer;
begin
  Index := QueuedTextQuests.IndexOf(Request);
  if Index < 0 then
    Exit;
  QueuedTextQuests.Delete(Index);
  Dispose(Request);
  if not HasPendingScriptRequests then
    ResumingScript := nil;
end;

procedure CompleteScriptTextQuest(Request: PQueuedTextQuest; Status: TScriptQuestStatus);
var
  Index: Integer;
begin
  Index := QueuedTextQuests.IndexOf(Request);
  if Index >= 0 then
    QueuedTextQuests.Delete(Index);
  ResumingScript := Request.Script;
  if Request.Script <> nil then
  begin
    Request.Script.InitCode.LocalVar.NamedItems['GQuestStatus'].AsInteger := Integer(Status);
    Request.Script.RunTurnCode;
    if TScriptQuestStatus(Request.Script.InitCode.LocalVar.NamedItems['GQuestStatus'].AsInteger) = Status then
      Request.Script.InitCode.LocalVar.NamedItems['GQuestStatus'].AsInteger := Ord(sqsNone);
  end;
  Dispose(Request);
  if not HasPendingScriptRequests then
    ResumingScript := nil;
end;

procedure CompleteQueuedPlanetaryBattle(Status: Integer);
begin
  CompleteScriptPlanetaryBattle(QueuedPlanetaryBattles[0], Status);
end;

procedure CompleteScriptPlanetaryBattle(Request: PScriptPBRequest; Status: Integer);
var
  Index: Integer;
begin
  Index := QueuedPlanetaryBattles.IndexOf(Request);
  if Index >= 0 then
    QueuedPlanetaryBattles.Delete(Index);
  ResumingScript := Request.Script;
  if Request.Script <> nil then
  begin
    Request.Script.InitCode.LocalVar.NamedItems['GRobotStatus'].AsInteger := Status;
    Request.Script.RunTurnCode;
    if Request.Script.InitCode.LocalVar.NamedItems['GRobotStatus'].AsInteger = Status then
      Request.Script.InitCode.LocalVar.NamedItems['GRobotStatus'].AsInteger := 0;
  end;
  Dispose(Request);
  if not HasPendingScriptRequests then
    ResumingScript := nil;
end;

procedure CompleteQueuedVideo(Status: Integer);
var
  Request: PScriptVDRequest;
begin
  if GetPlayer = nil then
    Exit;
  Request := QueuedVideos[0];
  QueuedVideos.Delete(0);
  ResumingScript := Request.Script;
  if Request.Script <> nil then
  begin
    Request.Script.InitCode.LocalVar.NamedItems['GVideoStatus'].AsInteger := Status;
    Request.Script.RunTurnCode;
    if Request.Script.InitCode.LocalVar.NamedItems['GVideoStatus'].AsInteger = Status then
      Request.Script.InitCode.LocalVar.NamedItems['GVideoStatus'].AsInteger := 0;
  end;
  Dispose(Request);
  if not HasPendingScriptRequests then
    ResumingScript := nil;
end;

procedure LogScriptStepCount(ExpressionCount: Integer);
begin
  if GameLogEnabled(gllDebug) then
    LogGameMessage(gllDebug, 'script', 'Executing ' + GetScriptContextDescription + '; expressions=' + IntToWideString(ExpressionCount));
end;

procedure InitializeScriptEngine;
begin
  ScriptProcess := TCodeProcessEC.Create;
  CurrentScript := nil;
  ScriptFunctionScope := TVarArrayEC.Create;
  InitializeScriptBuiltinsAndConstants(ScriptFunctionScope);
  SetScriptStepCallback(LogScriptStepCount, 100000);
end;

procedure FinalizeScriptEngine;
begin
  FreeAndNil(ScriptRequestThread);
  if ScriptFunctionScope <> nil then
  begin
    ScriptFunctionScope.Free;
    ScriptFunctionScope := nil;
  end;
  if ScriptProcess <> nil then
  begin
    ScriptProcess.Free;
    ScriptProcess := nil;
  end;
end;

procedure RunGlobalScriptsForContext(Star: TStar; RunFrom: Integer);
var
  Template: TScriptTemplUnit;
  Candidates: TList;
  I: Integer;
begin
  SharedScriptVariables.NamedItems['GRunFrom'].AsInteger := RunFrom;
  SharedScriptVariables.NamedItems['GRunStar'].AsDword := PtrUInt(Star);
  Candidates := TList.Create;
  CollectInactiveScriptTemplates(Candidates);
  // Co-op: a per-human script another human runs is still inactive for this one (GetPlayer).
  for I := 0 to ScriptTemplates.Count - 1 do
    if (Candidates.IndexOf(ScriptTemplates[I]) < 0)
        and CoopPerHumanScript(TScriptTemplUnit(ScriptTemplates[I]).Name)
        and (ActiveScriptIndexOf(I) < 0) then
      Candidates.Add(ScriptTemplates[I]);
  // Co-op: the new galaxy's global scripts again for a further human start only the per-human ones.
  if ScriptStartPerHumanPass then
    for I := Candidates.Count - 1 downto 0 do
      if not CoopPerHumanScript(TScriptTemplUnit(Candidates[I]).Name) then
        Candidates.Delete(I);
  for I := 0 to Candidates.Count - 1 do
  begin
    Template := Candidates[I];
    ScriptTemplateStartRequested := False;
    try
      Template.ConditionCode.Run(ScriptProcess);
    except
      on E: EBreakMessageGI do
        ;
      on E: Exception do
      begin
        AddScriptCallHistory(E);
        AddGameExceptionContext(E, 'global code of script ' + Template.FileName);
        raise;
      end;
    end;
    if ScriptTemplateStartRequested then
      TryStartScriptInstanceFromTemplate(Star, nil, ScriptTemplates.IndexOf(Template));
  end;
  Candidates.Free;
end;

function TryStartScriptByName(AnchorStar: TStar; AnchorPlanet: TPlanet; Name: WideString): Boolean;
var
  Index: Integer;
begin
  Index := FindScriptTemplateIndex(Name);
  if Index < 0 then
    Result := False
  else
    Result := TryStartScriptInstanceFromTemplate(AnchorStar, AnchorPlanet, Index);
end;

function TryStartScriptInstanceFromTemplate(AnchorStar: TStar; AnchorPlanet: TPlanet; TemplateIndex: Integer): Boolean;
var
  Template: TScriptTemplUnit;
  Script: TScript;
  Index: Integer;
begin
  Template := ScriptTemplates[TemplateIndex];
  Script := TScript.Create;
  Galaxy.Scripts.Add(Script);
  Template.ActiveScriptIndex := Galaxy.Scripts.Count - 1;
  Script.ClassId := Template.ClassId;
  // Co-op (checklist p6-owner): the human it starts for (a government's quest given, a star
  // entered); a new galaxy's own scripts belong to nobody.
  if not ScriptsStartUnowned or CoopPerHumanScript(Template.Name) then
    Script.CoopOwner := GetPlayer;
  if Script.LoadFromFile(Template.FileName, AnchorStar, AnchorPlanet, True) then
  begin
    Template.LastTurn := Galaxy.CurrentTurn;
    Inc(Template.UseCount);
    Result := True;
    if Script.CoopOwner = nil then
      LogGameMessage(gllInfo, 'script', 'Script ' + Template.Name + ' started for the whole galaxy')
    else
      LogGameMessage(gllInfo, 'script', 'Script ' + Template.Name + ' started for ' + TPlayer(Script.CoopOwner).Name);
  end
  else
  begin
    Index := Galaxy.Scripts.IndexOf(Script);
    if Index >= 0 then
    begin
      Galaxy.Scripts.Delete(Index);
      Script.Free;
    end;
    Template.ActiveScriptIndex := -1;
    Result := False;
  end;
end;

function TryRestartScript(Script: TScript; AnchorStar: TStar; AnchorPlanet: TPlanet): Boolean;
var
  Template: TScriptTemplUnit;
  NewScript: TScript;
  Index, I: Integer;
  Message: TMessagePlayer;
begin
  Result := False;
  if Script = nil then
    Exit;
  Index := FindScriptTemplateIndex(Script.ScriptFileName);
  if Index < 0 then
    Exit;
  Template := ScriptTemplates[Index];
  I := Galaxy.Scripts.IndexOf(Script);
  NewScript := TScript.Create;
  Galaxy.Scripts[I] := NewScript;
  NewScript.ClassId := Template.ClassId;
  NewScript.CoopOwner := Script.CoopOwner;
  if NewScript.LoadFromFile(Template.FileName, AnchorStar, AnchorPlanet, True) then
  begin
    Template.LastTurn := Galaxy.CurrentTurn;
    Inc(Template.UseCount);
    Result := True;
    for I := 0 to Script.EtherIds.GetCount - 1 do
    begin
      Message := FindPlayerBubbleByKey(Script.EtherIds.GetTextAt(I), False);
      if (Message <> nil) and (Message.Kind = pmQuestActive) then
      begin
        Message.Kind := pmQuestCancelled;
        Message.WasRead := False;
      end;
    end;
    Script.Free;
  end
  else
  begin
    Galaxy.Scripts[I] := Script;
    NewScript.Free;
  end;
end;

procedure CompileScriptTemplateCondition(TemplateIndex: Integer);
var
  Template: TScriptTemplUnit;
  Control: TCBufControlEC;
  CachedBuffer: TCBufEC;
  Buffer: TBufEC;
  Analyzer: TCodeAnalyzerEC;
  ErrorText: WideString;
  Version: Cardinal;
begin
  Template := ScriptTemplates[TemplateIndex];
  Control := nil;
  try
    Control := TCBufControlEC.Create;
    GlobalCache.ResetControl(Control);
    Control.SetCacheKey(Template.FileName);
    CachedBuffer := AcquireOrCreateBuffer(Control);
    Buffer := CachedBuffer.Buffer;
    Version := Buffer.GetUInt32;
    if (Version < 5) or (Version > 8) then
    begin
      RaiseWideMessage('Script file incorrect version');
      Exit;
    end;
    Buffer.GetUInt32;
    GlobalScriptVariables.AppendFromBuffer(Buffer);
    Analyzer := TCodeAnalyzerEC.Create;
    Analyzer.Tokenize(Buffer.ReadWideString);
    Analyzer.RemoveComments;
    Analyzer.RemoveNewlines;
    Analyzer.RemoveWhitespace;
    Analyzer.ValidateDelimiters;
    ErrorText := Template.ConditionCode.Compile(Analyzer, nil, nil, nil, nil);
    Analyzer.Free;
    if ErrorText <> '' then
      RaiseWideMessage('ScriptFirstLoad.Compiler. Error=' + ErrorText);
    Template.ConditionCode.LocalVar.Add('GScriptName', vkString).AsString := Template.Name;
  finally
    if Control <> nil then
    begin
      Control.Release;
      Control.Free;
    end;
  end;
end;

function IsStarProtectedByScript(Star: TStar): Boolean;
var
  I, J: Integer;
  Script: TScript;
  Binding: TScriptStar;
begin
  if Star.NoComeKling then
  begin
    Result := True;
    Exit;
  end;
  for I := 0 to Galaxy.Scripts.Count - 1 do
  begin
    Script := Galaxy.Scripts[I];
    for J := 0 to Script.Stars.Count - 1 do
    begin
      Binding := Script.Stars[J];
      if Binding.ProtectStar and (Binding.Star = Star) then
      begin
        Result := True;
        Exit;
      end;
    end;
  end;
  Result := False;
end;

function ScriptDefinitionBit(Value: Cardinal; BitIndex: Integer): Boolean;
begin
  Result := Boolean((Value shr BitIndex) and 1);
end;

function DecodeScriptRaceMask(Value: Cardinal): TOwnerMask;
begin
  if not ScriptDefinitionBit(Value, 0) then
  begin
    Result := [oiMaloc..oiGaal];
    Exit;
  end;
  Result := [];
  if ScriptDefinitionBit(Value, 1) then
    Result := Result + [oiMaloc];
  if ScriptDefinitionBit(Value, 2) then
    Result := Result + [oiPeleng];
  if ScriptDefinitionBit(Value, 3) then
    Result := Result + [oiHuman];
  if ScriptDefinitionBit(Value, 4) then
    Result := Result + [oiFeyan];
  if ScriptDefinitionBit(Value, 5) then
    Result := Result + [oiGaal];
end;

function DecodeScriptOwnerMask(Value: Cardinal): TOwnerMask;
begin
  if not ScriptDefinitionBit(Value, 0) then
  begin
    Result := [oiMaloc..oiPirate];
    Exit;
  end;
  Result := [];
  if ScriptDefinitionBit(Value, 1) then
    Result := Result + [oiMaloc];
  if ScriptDefinitionBit(Value, 2) then
    Result := Result + [oiPeleng];
  if ScriptDefinitionBit(Value, 3) then
    Result := Result + [oiHuman];
  if ScriptDefinitionBit(Value, 4) then
    Result := Result + [oiFeyan];
  if ScriptDefinitionBit(Value, 5) then
    Result := Result + [oiGaal];
  if ScriptDefinitionBit(Value, 6) then
    Result := Result + [oiDominator];
  if ScriptDefinitionBit(Value, 7) then
    Result := Result + [oiUninhabited];
  if ScriptDefinitionBit(Value, 8) then
    Result := Result + [oiPirate];
  if ScriptDefinitionBit(Value, 9) and (GetPlayer <> nil) then
    Result := Result + [GetPlayer.OwnerId];
end;

function DecodeScriptEconomyMask(Value: Cardinal): TPlanetEconomies;
begin
  if not ScriptDefinitionBit(Value, 0) then
  begin
    Result := [peAgricultural..peIndustrial];
    Exit;
  end;
  Result := [];
  if ScriptDefinitionBit(Value, 1) then
    Result := Result + [peAgricultural];
  if ScriptDefinitionBit(Value, 2) then
    Result := Result + [peIndustrial];
  if ScriptDefinitionBit(Value, 3) then
    Result := Result + [peMixed];
end;

function DecodeScriptGovernmentMask(Value: Cardinal): TPlanetGovernments;
begin
  if not ScriptDefinitionBit(Value, 0) then
  begin
    Result := [pgAnarchy..pgDemocracy];
    Exit;
  end;
  Result := [];
  if ScriptDefinitionBit(Value, 1) then
    Result := Result + [pgAnarchy];
  if ScriptDefinitionBit(Value, 2) then
    Result := Result + [pgDictatorship];
  if ScriptDefinitionBit(Value, 3) then
    Result := Result + [pgMonarchy];
  if ScriptDefinitionBit(Value, 4) then
    Result := Result + [pgRepublic];
  if ScriptDefinitionBit(Value, 5) then
    Result := Result + [pgDemocracy];
end;

function DecodeScriptShipTypeMask(Value: Cardinal): TScriptShipTypeMask;
var
  I: Integer;
begin
  if not ScriptDefinitionBit(Value, 0) then
  begin
    Result := [htRanger..htStation];
    Exit;
  end;
  Result := [];
  if ScriptDefinitionBit(Value, 1) then
    Result := Result + [htRanger];
  if ScriptDefinitionBit(Value, 2) then
    Result := Result + [htWarrior];
  if ScriptDefinitionBit(Value, 3) then
    Result := Result + [htPirate];
  if ScriptDefinitionBit(Value, 4) then
    Result := Result + [htTransport];
  if ScriptDefinitionBit(Value, 5) then
    Result := Result + [htLiner];
  if ScriptDefinitionBit(Value, 6) then
    Result := Result + [htDiplomat];
  if ScriptDefinitionBit(Value, 25) then
    Result := Result + [htTranclucator];
  for I := 7 to 24 do
    if ScriptDefinitionBit(Value, I) then
    begin
      Result := Result + [htKling];
      Break;
    end;
end;

function DecodeScriptDominatorMask(Value: Cardinal; KlingType: TKlingType): TDominatorSeriesMask;
begin
  if not ScriptDefinitionBit(Value, 0) then
  begin
    Result := [dsBlazer..dsTerron];
    Exit;
  end;
  Result := [];
  case KlingType of
    ktBoss:
    begin
      if ScriptDefinitionBit(Value, 7) then
        Result := Result + [dsBlazer];
      if ScriptDefinitionBit(Value, 13) then
        Result := Result + [dsKeller];
      if ScriptDefinitionBit(Value, 19) then
        Result := Result + [dsTerron];
    end;
    ktEquantor:
    begin
      if ScriptDefinitionBit(Value, 8) then
        Result := Result + [dsBlazer];
      if ScriptDefinitionBit(Value, 14) then
        Result := Result + [dsKeller];
      if ScriptDefinitionBit(Value, 20) then
        Result := Result + [dsTerron];
    end;
    ktUrgant:
    begin
      if ScriptDefinitionBit(Value, 9) then
        Result := Result + [dsBlazer];
      if ScriptDefinitionBit(Value, 15) then
        Result := Result + [dsKeller];
      if ScriptDefinitionBit(Value, 21) then
        Result := Result + [dsTerron];
    end;
    ktSmersh:
    begin
      if ScriptDefinitionBit(Value, 10) then
        Result := Result + [dsBlazer];
      if ScriptDefinitionBit(Value, 16) then
        Result := Result + [dsKeller];
      if ScriptDefinitionBit(Value, 22) then
        Result := Result + [dsTerron];
    end;
    ktMenoc:
    begin
      if ScriptDefinitionBit(Value, 11) then
        Result := Result + [dsBlazer];
      if ScriptDefinitionBit(Value, 17) then
        Result := Result + [dsKeller];
      if ScriptDefinitionBit(Value, 23) then
        Result := Result + [dsTerron];
    end;
    ktShtip:
    begin
      if ScriptDefinitionBit(Value, 12) then
        Result := Result + [dsBlazer];
      if ScriptDefinitionBit(Value, 18) then
        Result := Result + [dsKeller];
      if ScriptDefinitionBit(Value, 24) then
        Result := Result + [dsTerron];
    end;
    ktBertor:
    begin
      if ScriptDefinitionBit(Value, 26) then
        Result := Result + [dsBlazer];
      if ScriptDefinitionBit(Value, 28) then
        Result := Result + [dsKeller];
      if ScriptDefinitionBit(Value, 30) then
        Result := Result + [dsTerron];
    end;
    ktKlig:
    begin
      if ScriptDefinitionBit(Value, 27) then
        Result := Result + [dsBlazer];
      if ScriptDefinitionBit(Value, 29) then
        Result := Result + [dsKeller];
      if ScriptDefinitionBit(Value, 31) then
        Result := Result + [dsTerron];
    end;
  end;
end;

function DecodeScriptItemOwner(Value: Integer): TOwnerId;
begin
  if Value = 0 then
    Result := oiMaloc
  else if Value = 1 then
    Result := oiPeleng
  else if Value = 2 then
    Result := oiHuman
  else if Value = 3 then
    Result := oiFeyan
  else if Value = 4 then
    Result := oiGaal
  else if Value = 5 then
    Result := oiDominator
  else if Value = 6 then
    Result := oiUninhabited
  else if Value = 7 then
    Result := oiPirate
  else
    Result := oiUninhabited;
end;

function DecodeScriptRelationLevel(Value: Integer): TRelationLevel;
begin
  if Value = 0 then
    Result := rlHostile
  else if Value = 1 then
    Result := rlBad
  else if Value = 2 then
    Result := rlNormal
  else if Value = 3 then
    Result := rlGood
  else if Value = 4 then
    Result := rlExcellent
  else
    Result := rlHostile;
end;

function ScriptShipMatchesType(
    Ship: TShip;
    ShipTypeMask: TScriptShipTypeMask;
    StationNames: WideString;
    DominatorMasks: array of TDominatorSeriesMask
): Boolean;
var
  Name: WideString;
  I, Count: Integer;
begin
  Result := False;
  if not (ShipToHullType(Ship) in ShipTypeMask) then
    Exit;
  if (Ship is TRuins) and (htStation in ShipTypeMask) then
  begin
    Name := '';
    if not (Ship.TypeId in [rstRangerCenter..rstCustomStation]) then
      Exit;
    if TRuins(Ship).NoLanding then
      Exit;
    if Ship.TypeNameOverrideKey <> '' then
      Name := Ship.TypeNameOverrideKey
    else
      Name := ShipTypeNames[Ship.TypeId].Name;
    Count := CountDelimitedPartsW(StationNames, ',');
    I := 0;
    while I < Count do
    begin
      if ExtractDelimitedPartW(StationNames, I, ',') = Name then
        Break;
      Inc(I);
    end;
    if I >= Count then
      Exit;
  end;
  if Ship is TKling then
    if not ((Ship as TKling).DominatorSeries in DominatorMasks[Ord((Ship as TKling).KlingType)]) then
      Exit;
  Result := True;
end;

// Co-op: a ship that only other humans' per-human scripts bind (the ranger centre of their
// MS_Begin, the science base their MS_SB1 took over) can be bound again by the per-human script
// being loaded (ScriptLoadingInstance).
function ShipSharableWithLoadingScript(Ship: TShip): Boolean;
var
  I: Integer;
  Other: TScript;
begin
  Result := False;
  if (ScriptLoadingInstance = nil) or (ScriptLoadingInstance.CoopOwner = nil)
      or not CoopPerHumanScript(ScriptLoadingInstance.ScriptFileName) then
    Exit;
  for I := 0 to Ship.ScriptShipCount - 1 do
  begin
    Other := TScriptShip(Ship.ScriptShipAt(I)).Script;
    if (Other = nil) or not CoopPerHumanScript(Other.ScriptFileName) or (Other.CoopOwner = nil)
        or (Other.CoopOwner = ScriptLoadingInstance.CoopOwner) then
      Exit;
  end;
  Result := True;
end;

function CollectScriptCandidateShips(Star: TStar): TList;
var
  Ship, OtherShip: TShip;
  Planet: TPlanet;
  Candidates: TList;
  I, J, K, ShipCount, PlanetCount: Integer;
  Strict: Boolean;
begin
  Candidates := TList.Create;
  ShipCount := Star.Ships.Count;
  for I := 0 to ShipCount - 1 do
  begin
    Ship := Star.Ships[I];
    if Ship.LiberationGroup <> nil then
      Continue;
    Strict := (GetPlayer <> Ship) and (not (Ship is TKling) or ((Ship as TKling).KlingType <> ktBoss));
    if (Ship.ScriptShip <> nil) and not ShipSharableWithLoadingScript(Ship) then
      Continue;
    if Ship.AbsoluteScriptOrder > 0 then
      Continue;
    if (Ship is TTranclucator) and (TTranclucator(Ship).OwnerShip <> nil) then
      Continue;
    if Strict and Ship.InHyperspace then
      Continue;
    if Strict and not (Ship is TRuins) and (Ship.EnemyShip <> nil) and (Ship.EnemyShip.CurrentStar = Ship.CurrentStar) then
      Continue;
    if Strict and not (Ship is TRuins) and (Ship.PartnerShip <> nil) then
      Continue;
    if Strict and not (Ship is TRuins) and (Ship.GetHull.HullPoints < Ship.GetHull.Weight div 2) then
      Continue;
    if Strict and Ship.InNormalSpace and (Sqr(Star.SafeRadius) > PointDistanceSquared(Ship.Position, MakePointF(0, 0))) then
      Continue;
    if Strict then
    begin
      // Native $64F4B5 advances even for self; exhaustion gives ShipCount and accepts.
      // An enemy/partner match breaks before the increment and rejects the candidate.
      J := 0;
      while J < ShipCount do
      begin
        OtherShip := Star.Ships[J];
        if (OtherShip <> Ship) and ((OtherShip.EnemyShip = Ship) or (OtherShip.PartnerShip = Ship)) then
          Break;
        Inc(J);
      end;
      if J < ShipCount then
        Continue;
    end;
    Candidates.Add(Ship);
  end;
  PlanetCount := Star.Planets.Count;
  for K := 0 to PlanetCount - 1 do
  begin
    Planet := Star.Planets[K];
    ShipCount := Planet.Warriors.Count;
    for I := 0 to ShipCount - 1 do
    begin
      Ship := Planet.Warriors[I];
      if Ship.ScriptShip <> nil then
        Continue;
      if Ship.AbsoluteScriptOrder > 0 then
        Continue;
      if Candidates.IndexOf(Ship) >= 0 then
        Continue;
      if Ship.GetHull.HullPoints < Ship.GetHull.Weight div 2 then
        Continue;
      Candidates.Add(Ship);
    end;
  end;
  Result := Candidates;
end;

function FindScriptGroupCandidate(Candidates: TList; Group: TScriptGroup): TShip;
var
  I: Integer;
  Ship: TShip;
  Point: TPointF;
  DistanceSquared: Single;
begin
  for I := 0 to Candidates.Count - 1 do
  begin
    Ship := Candidates[I];
    if Ship.LiberationGroup <> nil then
      Continue;
    if not (Ship.OwnerId in Group.OwnerMask) then
      Continue;
    if not ScriptShipMatchesType(Ship, Group.ShipTypeMask, Group.StationNames, Group.DominatorMasks) then
      Continue;
    if Ship = GetPlayer then
      Continue;
    if (Ship <> BlazerShip)
        and (Ship <> KellerShip)
        and (Ship <> TerronShip)
        and ((Ship.Speed < Group.MinSpeed) or (Ship.Speed > Group.MaxSpeed)) then
      Continue;
    if (Group.WeaponRequirement = 1) and (Ship.WeaponCount <= 0) then
      Continue;
    if (Group.WeaponRequirement = 2) and (Ship.WeaponCount > 0) then
      Continue;
    if Group.MinCargoHookLevel > 0 then
    begin
      if Ship.GetCargoHook = nil then
        Continue;
      if Ship.GetCargoHook.GetLevel < Group.MinCargoHookLevel then
        Continue;
    end;
    if Ship.CargoFreeSpace < Group.MinFreeCargoSpace then
      Continue;
    if Ship is TRanger then
    begin
      if (TRanger(Ship).CareerStatus[rcTrader] < Group.MinTraderStatus)
          or (TRanger(Ship).CareerStatus[rcTrader] > Group.MaxTraderStatus) then
        Continue;
      if (TRanger(Ship).CareerStatus[rcWarrior] < Group.MinWarriorStatus)
          or (TRanger(Ship).CareerStatus[rcWarrior] > Group.MaxWarriorStatus) then
        Continue;
      if (TRanger(Ship).CareerStatus[rcPirate] < Group.MinPirateStatus)
          or (TRanger(Ship).CareerStatus[rcPirate] > Group.MaxPirateStatus) then
        Continue;
    end;
    if (Group.MaxDistanceFromPlanet < 10000) and (Ship.CurrentPlanet <> Group.Planet) then
    begin
      Point := Group.Planet.GetPosition;
      if Ship.CurrentPlanet <> nil then
        DistanceSquared := PointDistanceSquared(Point, Ship.CurrentPlanet.GetPosition)
      else
        DistanceSquared := PointDistanceSquared(Point, Ship.Position);
      if DistanceSquared > Sqr(Group.MaxDistanceFromPlanet) then
        Continue;
    end;
    if (Group.MinStrength <> 0) or (Group.MaxStrength <> 0) then
    begin
      if Ship.StrengthInBestRanger < Group.MinStrength then
        Continue;
      if Ship.StrengthInBestRanger > Group.MaxStrength then
        Continue;
    end;
    Result := Ship;
    Exit;
  end;
  Result := nil;
end;

function GetScriptShipBindingForContext(Ship: TShip; Script: TScript): TScriptShip;
var
  I: Integer;
begin
  Result := nil;
  if Ship is TPlayer then
  begin
    for I := 0 to TPlayer(Ship).ScriptShipBindings.Count - 1 do
    begin
      Result := TPlayer(Ship).ScriptShipBindings[I];
      if Result.Script = Script then
        Break;
      Result := nil;
    end;
  end
  else
    Result := TScriptShip(Ship.ScriptShip);
end;

constructor TScriptStar.Create;
begin
  inherited Create;
  Constraints := nil;
  Planets := nil;
  ShipRequirements := nil;
end;

destructor TScriptStar.Destroy;
begin
  ShipRequirements := nil;
  Planets := nil;
  Constraints := nil;
  inherited Destroy;
end;

constructor TScriptConstellation.Create;
begin
  inherited Create;
end;

destructor TScriptConstellation.Destroy;
begin
  inherited Destroy;
end;

constructor TScriptShip.Create;
begin
  inherited Create;
end;

destructor TScriptShip.Destroy;
begin
  if Ship <> nil then
  begin
    Ship.ReleaseScriptShip(Self);
    Ship := nil;
  end;
  inherited Destroy;
end;

function TScriptShip.GetGroup: TScriptGroup;
begin
  Result := Script.Groups[GroupIndex];
end;

constructor TScriptPlace.Create;
begin
  inherited Create;
end;

destructor TScriptPlace.Destroy;
begin
  inherited Destroy;
end;

function TScriptPlace.GetPoint: TPointF;
var
  Distance, Angle: Single;
  I, Count: Integer;
  Binding: TScriptShip;
  Center: TPointF;
begin
  if PlaceKind = spkPolar then
  begin
    Angle := HeadingDegreesToRadians(AngleOffset);
    Distance := OriginStar.MapDiameter / 2 * DistanceScale;
    Result.X := System.Sin(Angle) * Distance;
    Result.Y := System.Cos(Angle) * -Distance;
  end
  else if PlaceKind = spkPlanetPosition then
    Result := TPlanet(TargetValue).GetPosition
  else if PlaceKind = spkDockedPlanet then
    Result := MakePointF(0, 0)
  else if PlaceKind = spkStarDirection then
  begin
    Angle :=
        HeadingDegreesToRadians(WrapHeadingDegrees(PointBearingDegrees(OriginStar.Position, TStar(TargetValue).Position) + AngleOffset));
    Distance := OriginStar.MapDiameter / 2 * DistanceScale;
    Result.X := System.Sin(Angle) * Distance;
    Result.Y := System.Cos(Angle) * -Distance;
  end
  else if PlaceKind = spkScriptItem then
  begin
    if TScriptItem(TargetValue).Item = nil then
      Result := MakePointF(0, 0)
    else
      Result := TScriptItem(TargetValue).Item.Position;
  end
  else if PlaceKind = spkGroupCentroid then
  begin
    Count := 0;
    Center := MakePointF(0, 0);
    for I := 0 to Script.Ships.Count - 1 do
    begin
      Binding := Script.Ships[I];
      if Binding.GroupIndex = Integer(TargetValue) then
      begin
        Center := AddPointsF(Center, Binding.Ship.Position);
        Inc(Count);
      end;
    end;
    if Count < 1 then
      Result := MakePointF(0, 0)
    else
    begin
      Center.X := Center.X / Count;
      Center.Y := Center.Y / Count;
      Angle := HeadingDegreesToRadians(WrapHeadingDegrees(PointBearingDegrees(Center, MakePointF(0, 0)) + AngleOffset));
      Distance := OriginStar.MapDiameter / 2 * DistanceScale;
      Result.X := System.Sin(Angle) * Distance + Center.X;
      Result.Y := Center.Y - System.Cos(Angle) * Distance;
    end;
  end
  else if PlaceKind = spkCoordinates then
  begin
    Center := MakePointF(TVarEC(TargetValue).AsFloat, TargetValue2.AsFloat);
    Angle := HeadingDegreesToRadians(WrapHeadingDegrees(PointBearingDegrees(Center, MakePointF(0, 0)) + AngleOffset));
    Distance := OriginStar.MapDiameter / 2 * DistanceScale;
    Result.X := System.Sin(Angle) * Distance + Center.X;
    Result.Y := Center.Y - System.Cos(Angle) * Distance;
  end;
  if PlaceKind in [spkScriptItem, spkGroupCentroid] then
    if Result.X * Result.X + Result.Y * Result.Y < 0.0001 then
    begin
      Angle := HeadingDegreesToRadians(0);
      Result.X := System.Sin(Angle) * (OriginStar.SafeRadius * 1.5);
      Result.Y := System.Cos(Angle) * (OriginStar.SafeRadius * 1.5);
    end
    else
      while Result.X * Result.X + Result.Y * Result.Y < 2 * OriginStar.SafeRadius * OriginStar.SafeRadius do
      begin
        Result.X := Result.X * 1.05;
        Result.Y := Result.Y * 1.05;
      end;
end;

function TScriptPlace.GetRandomPoint(Seed: Cardinal): TPointF;
var
  Angle: Single;
begin
  Result := GetPoint;
  if Radius <> 0 then
  begin
    Angle := HeadingDegreesToRadians(SeededRandomIntRange(0, 360, Seed));
    Result.X := Result.X + System.Sin(Angle) * (Radius * 0.9);
    Result.Y := Result.Y + -System.Cos(Angle) * (Radius * 0.9);
    if (PlaceKind in [spkScriptItem, spkGroupCentroid])
        and (Result.X * Result.X + Result.Y * Result.Y < 2 * OriginStar.SafeRadius * OriginStar.SafeRadius) then
    begin
      Result.X := Result.X - System.Sin(Angle) * (Radius * 1.8);
      Result.Y := Result.Y - -System.Cos(Angle) * (Radius * 1.8);
    end;
  end;
end;

function TScriptPlace.ShipInPlace(Ship: TShip): Boolean;
begin
  if PlaceKind = spkDockedPlanet then
    Result := Ship.CurrentPlanet = TPlanet(TargetValue)
  else if not Ship.InNormalSpace then
    Result := False
  else
    Result := PointDistanceSquared(GetPoint, Ship.Position) <= Sqr(Radius);
end;

constructor TScriptItem.Create;
begin
  inherited Create;
  ActionCode := nil;
  ActionCodeInitialized := False;
  Script := nil;
end;

destructor TScriptItem.Destroy;
begin
  if Item <> nil then
  begin
    Item.ScriptItem := nil;
    Item := nil;
  end;
  if ActionCode <> nil then
    ActionCode.Free;
  ActionCode := nil;
  inherited Destroy;
end;

constructor TScriptGroup.Create;
begin
  inherited Create;
end;

destructor TScriptGroup.Destroy;
begin
  if Ships <> nil then
  begin
    Ships.Free;
    Ships := nil;
  end;
  inherited Destroy;
end;

constructor TScriptState.Create;
begin
  inherited Create;
  StateCode := TCodeEC.Create;
  ActionCode := nil;
end;

destructor TScriptState.Destroy;
begin
  EnemyGroupNames := nil;
  EnemyGroupIndices := nil;
  if StateCode <> nil then
  begin
    StateCode.Free;
    StateCode := nil;
  end;
  if DialogCode <> nil then
  begin
    DialogCode.Free;
    DialogCode := nil;
  end;
  if ActionCode <> nil then
  begin
    ActionCode.Free;
    ActionCode := nil;
  end;
  if EntryCode <> nil then
  begin
    EntryCode.Free;
    EntryCode := nil;
  end;
  inherited Destroy;
end;

constructor TScriptDialog.Create;
begin
  inherited Create;
  Code := TCodeEC.Create;
end;

destructor TScriptDialog.Destroy;
begin
  if Code <> nil then
  begin
    Code.Free;
    Code := nil;
  end;
  inherited Destroy;
end;

constructor TScriptDialogMsg.Create;
begin
  inherited Create;
  Code := TCodeEC.Create;
end;

destructor TScriptDialogMsg.Destroy;
begin
  if Code <> nil then
  begin
    Code.Free;
    Code := nil;
  end;
  inherited Destroy;
end;

constructor TScriptDialogAnswer.Create;
begin
  inherited Create;
  AnswerCode := TCodeEC.Create;
  ActionCode := TCodeEC.Create;
end;

destructor TScriptDialogAnswer.Destroy;
begin
  if AnswerCode <> nil then
  begin
    AnswerCode.Free;
    AnswerCode := nil;
  end;
  if ActionCode <> nil then
  begin
    ActionCode.Free;
    ActionCode := nil;
  end;
  inherited Destroy;
end;

constructor TScript.Create;
begin
  inherited Create;
  InitCode := TCodeEC.Create;
  TurnCode := TCodeEC.Create;
  DialogCode := TCodeEC.Create;
  Constellations := TList.Create;
  Stars := TList.Create;
  Places := TList.Create;
  Items := TList.Create;
  Groups := TList.Create;
  Ships := TList.Create;
  States := TList.Create;
  Dialogs := TList.Create;
  DialogMessages := TList.Create;
  DialogAnswers := TList.Create;
  Ether := TEther.Create;
  EtherIds := TStringsEC.Create;
  CurrentAnswer := -1;
end;

destructor TScript.Destroy;
begin
  if CurrentScript = Self then
    CurrentScript := nil;
  Clear;
  if Constellations <> nil then
  begin
    Constellations.Free;
    Constellations := nil;
  end;
  if Groups <> nil then
  begin
    Groups.Free;
    Groups := nil;
  end;
  if Items <> nil then
  begin
    Items.Free;
    Items := nil;
  end;
  if Places <> nil then
  begin
    Places.Free;
    Places := nil;
  end;
  if Stars <> nil then
  begin
    Stars.Free;
    Stars := nil;
  end;
  if States <> nil then
  begin
    States.Free;
    States := nil;
  end;
  if Ships <> nil then
  begin
    Ships.Free;
    Ships := nil;
  end;
  if Dialogs <> nil then
  begin
    Dialogs.Free;
    Dialogs := nil;
  end;
  if DialogMessages <> nil then
  begin
    DialogMessages.Free;
    DialogMessages := nil;
  end;
  if DialogAnswers <> nil then
  begin
    DialogAnswers.Free;
    DialogAnswers := nil;
  end;
  if TurnCode <> nil then
  begin
    TurnCode.Free;
    TurnCode := nil;
  end;
  if DialogCode <> nil then
  begin
    DialogCode.Free;
    DialogCode := nil;
  end;
  if InitCode <> nil then
  begin
    InitCode.Free;
    InitCode := nil;
  end;
  if Ether <> nil then
  begin
    Ether.Free;
    Ether := nil;
  end;
  if EtherIds <> nil then
  begin
    EtherIds.Free;
    EtherIds := nil;
  end;
  GroupRelations := nil;
  inherited Destroy;
end;

procedure TScript.Clear;
var
  I: Integer;
  StateCount: Integer;
  State: TScriptState;
  Binding: TScriptShip;
  Dialog: TScriptDialog;
begin
  if States <> nil then
  begin
    StateCount := States.Count;
    for I := 0 to StateCount - 1 do
    begin
      State := States[I];
      State.Free;
    end;
    States.Clear;
  end;
  if Groups <> nil then
  begin
    for I := 0 to Groups.Count - 1 do
      TObject(Groups[I]).Free;
    Groups.Clear;
  end;
  if Items <> nil then
  begin
    for I := 0 to Items.Count - 1 do
      TObject(Items[I]).Free;
    Items.Clear;
  end;
  if Places <> nil then
  begin
    for I := 0 to Places.Count - 1 do
      TObject(Places[I]).Free;
    Places.Clear;
  end;
  if Stars <> nil then
  begin
    for I := 0 to Stars.Count - 1 do
      TObject(Stars[I]).Free;
    Stars.Clear;
  end;
  if Constellations <> nil then
  begin
    for I := 0 to Constellations.Count - 1 do
      TObject(Constellations[I]).Free;
    Constellations.Clear;
  end;
  if Ships <> nil then
  begin
    for I := 0 to Ships.Count - 1 do
    begin
      Binding := Ships[I];
      Binding.Free;
    end;
    Ships.Clear;
  end;
  if Dialogs <> nil then
  begin
    for I := 0 to Dialogs.Count - 1 do
    begin
      Dialog := Dialogs[I];
      Dialog.Free;
    end;
    Dialogs.Clear;
  end;
  if DialogMessages <> nil then
  begin
    for I := 0 to DialogMessages.Count - 1 do
      TObject(DialogMessages[I]).Free;
    DialogMessages.Clear;
  end;
  if DialogAnswers <> nil then
  begin
    for I := 0 to DialogAnswers.Count - 1 do
      TObject(DialogAnswers[I]).Free;
    DialogAnswers.Clear;
  end;
  if Ether <> nil then
    Ether.Clear;
  if InitCode <> nil then
    InitCode.Clear;
  if TurnCode <> nil then
    TurnCode.Clear;
  if DialogCode <> nil then
    DialogCode.Clear;
  if EtherIds <> nil then
    EtherIds.Clear;
  GroupRelations := nil;
end;

procedure TScript.PublishShipContext(Binding: TScriptShip);
begin
  CurrentShip := Binding.Ship;
  CurrentScript := Self;
  InitCode.LocalVar.NamedItems['EndState'].AsInteger := Ord(Binding.EndState);
  InitCode.LocalVar.NamedItems['CurShip'].AsDword := PtrUInt(CurrentShip);
end;

procedure TScript.PublishCurrentShip(Ship: TShip);
begin
  CurrentShip := Ship;
  CurrentScript := Self;
  InitCode.LocalVar.NamedItems['CurShip'].AsDword := PtrUInt(CurrentShip);
end;

function TScript.GetStar(Name: WideString): TScriptStar;
var
  I, Count: Integer;
  Star: TScriptStar;
begin
  Count := Stars.Count;
  for I := 0 to Count - 1 do
  begin
    Star := Stars[I];
    if Name = Star.Name then
    begin
      Result := Star;
      Exit;
    end;
  end;
  raise Exception.Create(AnsiString('Error.Script. Not found star =' + Name));
end;

function TScript.GetPlanetBinding(Name: WideString): PScriptPlanetBinding;
var
  I, Count, J: Integer;
  Star: TScriptStar;
begin
  Count := Stars.Count;
  for I := 0 to Count - 1 do
  begin
    Star := Stars[I];
    if Star.Planets <> nil then
      for J := 0 to High(Star.Planets) do
        if Name = Star.Planets[J].Name then
        begin
          Result := @Star.Planets[J];
          Exit;
        end;
  end;
  raise Exception.Create(AnsiString('Error.Script. Not found planet =' + Name));
end;

function TScript.GetItem(Name: WideString): TScriptItem;
var
  Item: TScriptItem;
  I: Integer;
begin
  for I := 0 to Items.Count - 1 do
  begin
    Item := Items[I];
    if Item.Name = Name then
    begin
      Result := Item;
      Exit;
    end;
  end;
  raise Exception.Create(AnsiString('Error.Script. Not found item =' + Name));
end;

procedure TScript.RunShipState(Binding: TScriptShip);
var
  SavedScript: TScript;
  SavedState, State: TScriptState;
  SavedOwner: TObject;
begin
  State := Binding.State;
  try
    if (State <> nil) and (State.StateCode <> nil) then
    begin
      SavedScript := CurrentScript;
      CurrentScript := Self;
      PublishShipContext(Binding);
      SavedState := CurrentScriptState;
      CurrentScriptState := State;
      SavedOwner := EnterScriptOwner(Self);
      try
        State.StateCode.Run(ScriptProcess);
      finally
        LeaveScriptOwner(SavedOwner);
      end;
      CurrentScriptState := SavedState;
      CurrentScript := SavedScript;
    end;
  except
    on E: EBreakMessageGI do
      ;
    on E: Exception do
    begin
      AddScriptCallHistory(E);
      AddGameExceptionContext(
          E,
          'state code of script ' + ScriptFileName + ' state #' + WideString(IntToStr(States.IndexOf(State))) + '(' + State.Name + ')'
      );
      raise;
    end;
  end;
end;

procedure TScript.RunTurnCode;
var
  SavedOwner: TObject;
begin
  SavedOwner := EnterScriptOwner(Self);
  try
    try
      CurrentScript := Self;
      TurnCode.Run(ScriptProcess);
    except
      on E: EBreakMessageGI do
        ;
      on E: Exception do
      begin
        AddScriptCallHistory(E);
        AddGameExceptionContext(E, 'turn code of script ' + ScriptFileName);
        raise;
      end;
    end;
  finally
    LeaveScriptOwner(SavedOwner);
  end;
end;

procedure TScript.RunDialogCode;
begin
  try
    CurrentScript := Self;
    DialogCode.Run(ScriptProcess);
  except
    on E: EBreakMessageGI do
      ;
    on E: Exception do
    begin
      AddScriptCallHistory(E);
      AddGameExceptionContext(E, 'dialog code of script ' + ScriptFileName);
      raise;
    end;
  end;
end;

procedure TScript.CallDialog(Index: Integer);
begin
  if (Index < 0) or (Index >= Dialogs.Count) then
    raise Exception.Create(AnsiString('Error.Script.CallDialog ' + IntToWideString(Index) + ' ' + ScriptFileName));
  CurrentScript := Self;
  CurrentDialog := Index;
  SkipGreeting := False;
  ScriptDialogIndex := -1;
  try
    TScriptDialog(Dialogs[Index]).Code.Run(ScriptProcess);
  except
    on E: EBreakMessageGI do
      ;
    on E: Exception do
    begin
      AddScriptCallHistory(E);
      AddGameExceptionContext(E, 'call dialog code of script ' + ScriptFileName + ' (' + TScriptDialog(Dialogs[Index]).Name + ')');
      raise;
    end;
  end;
end;

procedure TScript.CallDialogByVariable(Name: WideString);
var
  Cell: TVarEC;
begin
  Cell := InitCode.LocalVar.GetVarNE(Name);
  if Cell = nil then
    raise Exception.Create(AnsiString('Dialog ' + Name + ' not found in script ' + ScriptFileName));
  CallDialog(Cell.AsInteger);
end;

procedure TScript.CallDialogMessage(Index: Integer);
begin
  if (Index < 0) or (Index >= DialogMessages.Count) then
    raise Exception.Create(AnsiString('Error.Script.CallDialogMsg ' + ScriptFileName));
  // Co-op: a teammate talking with a team line's character takes its lead over.
  TakeOverScriptLead(Self);
  try
    TScriptDialogMsg(DialogMessages[Index]).Code.Run(ScriptProcess);
  except
    on E: EBreakMessageGI do
      ;
    on E: Exception do
    begin
      AddScriptCallHistory(E);
      AddGameExceptionContext(E, 'call dialog message code of script ' + ScriptFileName + ' (message ' + IntToWideString(Index) + ')');
      raise;
    end;
  end;
end;

procedure TScript.BuildDialogAnswer(Index: Integer);
begin
  if (Index < 0) or (Index >= DialogAnswers.Count) then
    raise Exception.Create(AnsiString('Error.Script.CallDialogAnswerAnswer ' + ScriptFileName));
  CurrentAnswer := Index;
  try
    TScriptDialogAnswer(DialogAnswers[Index]).AnswerCode.Run(ScriptProcess);
    CurrentAnswer := -1;
  except
    on E: EBreakMessageGI do
      ;
    on E: Exception do
    begin
      AddScriptCallHistory(E);
      AddGameExceptionContext(E, 'call answer code of script ' + ScriptFileName + ' (answer ' + IntToWideString(Index) + ')');
      raise;
    end;
  end;
end;

procedure TScript.ExecuteDialogAnswer(Index: Integer);
begin
  if Index = -1 then
    Exit;
  if (Index < 0) or (Index >= DialogAnswers.Count) then
    raise Exception.Create(AnsiString('Error.Script.CallDialogAnswerCode ' + ScriptFileName));
  // Co-op (DECISIONS.md 2026-12-08): the chosen answer into the team's journal.
  TeamJournalAnswerChosen(Self, Index);
  try
    TScriptDialogAnswer(DialogAnswers[Index]).ActionCode.Run(ScriptProcess);
  except
    on E: EBreakMessageGI do
      ;
    on E: Exception do
    begin
      AddScriptCallHistory(E);
      AddGameExceptionContext(E, 'add answer code of script ' + ScriptFileName + ' (answer ' + IntToWideString(Index) + ')');
      raise;
    end;
  end;
end;

procedure TScript.BindShip(GroupIndex: Integer; Ship: TShip);
var
  Binding: TScriptShip;
begin
  Binding := TScriptShip.Create;
  Ships.Add(Binding);
  Binding.GroupIndex := GroupIndex;
  Binding.Script := Self;
  Binding.Ship := Ship;
  if Ship is TPlayer then
    TPlayer(Ship).ScriptShipBindings.Add(Binding)
  else
    Ship.ScriptShip := Binding;
  if (Ship is TWarrior) and (Ship.CurrentStar.Ships.IndexOf(Ship) = -1) then
    Ship.CurrentStar.Ships.Add(Ship);
end;

procedure TScript.UnbindShip(Ship: TShip);
var
  I, Index: Integer;
  Binding: TScriptShip;
begin
  if Ship is TPlayer then
  begin
    I := 0;
    while I < TPlayer(Ship).ScriptShipBindings.Count do
    begin
      Index := Ships.IndexOf(TPlayer(Ship).ScriptShipBindings[I]);
      if Index >= 0 then
      begin
        Binding := Ships[Index];
        Binding.Free;
        Ships.Delete(Index);
        TPlayer(Ship).ScriptShipBindings.Delete(I);
      end
      else
        Inc(I);
    end;
  end
  else
  begin
    // Co-op: this script's own binding of the ship; another human's instance of a per-human
    // script may bind it too (TShip.CoopExtraScriptShips).
    Index := Ships.Count - 1;
    while (Index >= 0) and (TScriptShip(Ships[Index]).Ship <> Ship) do
      Dec(Index);
    if Index >= 0 then
    begin
      Binding := Ships[Index];
      Ships.Delete(Index);
      Binding.Free;
    end
    else
      Ship.ScriptShip := nil;
  end;
end;

procedure TScript.ClearShipBindings;
var
  I, Index: Integer;
  Binding: TScriptShip;
  Ship: TShip;
begin
  if GetPlayer <> nil then
    for I := GetPlayer.ScriptShipBindings.Count - 1 downto 0 do
    begin
      Index := Ships.IndexOf(GetPlayer.ScriptShipBindings[I]);
      if Index < 0 then
        Continue;
      Binding := Ships[Index];
      Binding.Free;
      Ships.Delete(Index);
      GetPlayer.ScriptShipBindings.Delete(I);
    end;
  for I := Ships.Count - 1 downto 0 do
  begin
    Binding := Ships[I];
    Ship := Binding.Ship;
    Binding.Free;    // drops its own binding of Ship (TScriptShip.Destroy)
    Ships.Delete(I);
    if Ship <> nil then
      Ship.ReleaseScriptShip(Binding);
  end;
end;

procedure TScript.ChangeState(Binding: TScriptShip; StateIndex: Integer);
begin
  if Binding = nil then
    Exit;
  Binding.State := States[StateIndex];
  if Binding.State.EntryCode <> nil then
    Binding.State.EntryCode.Run(ScriptProcess);
  if not (Binding.Ship is TPlayer) then
    Binding.Ship.InitializeScriptStateOrders;
  if Binding.State.StateCode <> nil then
  begin
    PublishShipContext(Binding);
    Binding.State.StateCode.Run(ScriptProcess);
  end;
end;

procedure TScript.SetGroupRelation(SourceGroup, TargetGroup: Integer; Level: TRelationLevel);
var
  Source, Target: TScriptShip;
  I, J: Integer;
begin
  if SourceGroup = TargetGroup then
    Exit;
  for I := 0 to Ships.Count - 1 do
  begin
    Source := Ships[I];
    if Source.GroupIndex = SourceGroup then
      for J := 0 to Ships.Count - 1 do
      begin
        Target := Ships[J];
        if (Target.GroupIndex = TargetGroup) and (Target.Ship is TRanger) then
          Source.Ship.SetStoredRangerRelationLevel(TRanger(Target.Ship), Level);
      end;
  end;
end;

procedure TScript.SetPlanetRelation(GroupIndex: Integer; Planet: TPlanet; Level: TRelationLevel);
var
  Binding: TScriptShip;
  I: Integer;
begin
  for I := 0 to Ships.Count - 1 do
  begin
    Binding := Ships[I];
    if (Binding.GroupIndex = GroupIndex) and (Binding.Ship is TRanger) then
      Planet.SetRelationLevelToRanger(TRanger(Binding.Ship), Level);
  end;
end;

function TScript.TryBindStars(StarIndex: Integer): Boolean;
var
  Binding: TScriptStar;
  Star: TStar;
  J, K, I, Count, DistanceSquared: Integer;
  Bearing: Single;
  Candidates: TList;
  Hole: THole;
  ConstellationBinding: TScriptConstellation;
  Constellation: TConstellation;
  MinOrbitSquared, MaxOrbitSquared, OrbitSquared: Single;
  Planet: TPlanet;
  Ship: TShip;
  Requirement: PScriptShipRequirement;
  Indent: WideString;
  Constraint: TScriptStarConstraint;
begin
  Indent := '';
  for J := 0 to StarIndex - 1 do
    Indent := Indent + '    ';
  Result := False;
  Binding := Stars[StarIndex];
  Star := Binding.Star;
  if Binding.RejectHostilePresence and Star.HasHostilePresenceForScriptBinding then
    Exit;
  if StarIndex < 2 then
    Bearing := 0
  else
    Bearing := PointBearingDegrees(TScriptStar(Stars[0]).Star.Position, TScriptStar(Stars[1]).Star.Position);
  for J := 0 to High(Binding.Constraints) do
  begin
    Constraint := Binding.Constraints[J];
    with Constraint do
    begin
      if RequireBlackHole then
      begin
        Count := aGalaxy.Galaxy.Holes.Count;
        K := 0;
        while K < Count do
        begin
          Hole := aGalaxy.Galaxy.Holes[K];
          if (Hole.Star1 = Star) and (Hole.Star2 = OtherStar.Star) then
            Break;
          if (Hole.Star1 = OtherStar.Star) and (Hole.Star2 = Star) then
            Break;
          Inc(K);
        end;
        if K >= Count then
          Exit;
      end;
      if (MinDistance > 0) or (MaxDistance < 150) then
      begin
        DistanceSquared := Round(PointDistanceSquared(Star.Position, OtherStar.Star.Position));
        if (DistanceSquared < Sqr(MinDistance)) or (DistanceSquared > Sqr(MaxDistance)) then
          Exit;
      end;
    end;
  end;
  if Binding.Planets <> nil then
  begin
    Count := High(Binding.Planets) + 1;
    for K := 0 to Count - 1 do
    begin
      if (StarIndex = 0) and (K = 0) and (AnchorPlanet <> nil) then
      begin
        Binding.Planets[0].Planet := AnchorPlanet;
        Continue;
      end;
      if Star.Status.CustomFaction <> '' then
        Exit;
      MinOrbitSquared := Sqr(Binding.Planets[K].MinOrbitPercent / 100 * (Star.MapDiameter / 2));
      MaxOrbitSquared := Sqr(Binding.Planets[K].MaxOrbitPercent / 100 * (Star.MapDiameter / 2));
      Binding.Planets[K].Planet := nil;
      for J := 0 to Star.Planets.Count - 1 do
      begin
        Planet := Star.Planets[J];
        if Planet.NoLanding then
          Continue;
        if not (Planet.RaceId in Binding.Planets[K].RaceMask) then
          Continue;
        if not (Planet.OwnerId in Binding.Planets[K].OwnerMask) then
          Continue;
        if not (Planet.Economy in Binding.Planets[K].EconomyMask) then
          Continue;
        if not (Planet.Government in Binding.Planets[K].GovernmentMask) then
          Continue;
        I := 0;
        while I < K do
        begin
          if Binding.Planets[I].Planet = Planet then
            Break;
          Inc(I);
        end;
        if I < K then
          Continue;
        OrbitSquared := PointDistanceSquared(Planet.GetPosition, MakePointF(0, 0));
        if OrbitSquared < MinOrbitSquared then
          Continue;
        // Native search stops at the first eligible orbit beyond the upper bound.
        if OrbitSquared > MaxOrbitSquared then
          Break;
        Binding.Planets[K].Planet := Planet;
        Break;
      end;
      if Binding.Planets[K].Planet = nil then
        Exit;
    end;
  end;
  if Binding.ShipRequirements <> nil then
  begin
    Candidates := CollectScriptCandidateShips(Star);
    Count := High(Binding.ShipRequirements) + 1;
    // The original early rejection leaves Candidates allocated here.
    if Candidates.Count < Count then
      Exit;
    for K := 0 to Count - 1 do
    begin
      Requirement := @Binding.ShipRequirements[K];
      for J := 0 to Requirement.Count - 1 do
      begin
        I := 0;
        while I < Candidates.Count do
        begin
          Ship := Candidates[I];
          Inc(I);
          if Requirement.PlayerOnly and (GetPlayer <> Ship) then
            Continue;
          if Ship.LiberationGroup <> nil then
            Continue;
          if not (Ship.OwnerId in Requirement.OwnerMask) then
            Continue;
          if not ScriptShipMatchesType(Ship, Requirement.ShipTypeMask, Requirement.StationNames, Requirement.DominatorMasks) then
            Continue;
          if Ship.Speed < Requirement.MinSpeed then
            Continue;
          if Ship.Speed > Requirement.MaxSpeed then
            Continue;
          if (Requirement.WeaponRequirement = 1) and (Ship.WeaponCount <= 0) then
            Continue;
          if (Requirement.WeaponRequirement = 2) and (Ship.WeaponCount > 0) then
            Continue;
          if Requirement.MinCargoHookLevel > 0 then
          begin
            if Ship.GetCargoHook = nil then
              Continue;
            if Ship.GetCargoHook.GetLevel < Requirement.MinCargoHookLevel then
              Continue;
          end;
          if (Ship.CargoFreeSpace < Requirement.MinFreeCargoSpace) and (GetPlayer <> Ship) then
            Continue;
          if (Ship.CargoFreeSpace < Requirement.MinFreeCargoSpace) and (Requirement.MinFreeCargoSpace > 0) then
            Continue;
          if Ship is TRanger then
          begin
            if TRanger(Ship).CareerStatus[rcTrader] < Requirement.MinTraderStatus then
              Continue;
            if TRanger(Ship).CareerStatus[rcTrader] > Requirement.MaxTraderStatus then
              Continue;
            if TRanger(Ship).CareerStatus[rcWarrior] < Requirement.MinWarriorStatus then
              Continue;
            if TRanger(Ship).CareerStatus[rcWarrior] > Requirement.MaxWarriorStatus then
              Continue;
            if TRanger(Ship).CareerStatus[rcPirate] < Requirement.MinPirateStatus then
              Continue;
            if TRanger(Ship).CareerStatus[rcPirate] > Requirement.MaxPirateStatus then
              Continue;
          end;
          if (Requirement.MinStrength <> 0) or (Requirement.MaxStrength <> 0) then
          begin
            if Ship.StrengthInBestRanger < Requirement.MinStrength then
              Continue;
            if Ship.StrengthInBestRanger > Requirement.MaxStrength then
              Continue;
          end;
          Dec(I);
          Break;
        end;
        if I >= Candidates.Count then
        begin
          Candidates.Free;
          Exit;
        end;
        Candidates.Delete(I);
      end;
    end;
    Candidates.Free;
  end;
  Inc(StarIndex);
  if StarIndex >= Stars.Count then
  begin
    Result := True;
    Exit;
  end;
  Binding := Stars[StarIndex];
  if Binding.ConstellationIndex = -1 then
  begin
    Count := aGalaxy.Galaxy.Stars.Count;
    for K := 0 to Count - 1 do
    begin
      Star := TStar(TScriptStar(Stars[0]).Star.StarDistances[K].Star);
      if Binding.RejectHostilePresence and Star.HasHostilePresenceForScriptBinding then
        Continue;
      J := 0;
      while J < StarIndex do
      begin
        if TScriptStar(Stars[J]).Star = Star then
          Break;
        Inc(J);
      end;
      if J < StarIndex then
        Continue;
      Binding.Star := Star;
      Result := TryBindStars(StarIndex);
      if Result then
        Exit;
    end;
  end
  else if (Binding.ConstellationIndex >= 0) and (TScriptConstellation(Constellations[Binding.ConstellationIndex]).Constellation = nil) then
  begin
    Count := aGalaxy.Galaxy.Stars.Count;
    for K := 0 to Count - 1 do
    begin
      Star := aGalaxy.Galaxy.Stars[K];
      if Binding.RejectHostilePresence and Star.HasHostilePresenceForScriptBinding then
        Continue;
      J := 0;
      while J < StarIndex do
      begin
        if TScriptStar(Stars[J]).Star = Star then
          Break;
        Inc(J);
      end;
      if J < StarIndex then
        Continue;
      J := 0;
      while J < Constellations.Count do
      begin
        ConstellationBinding := Constellations[J];
        if ConstellationBinding.Constellation <> nil then
          if ConstellationBinding.Constellation = Star.Constellation then
            Break;
        Inc(J);
      end;
      if J < Constellations.Count then
        Continue;
      ConstellationBinding := Constellations[Binding.ConstellationIndex];
      ConstellationBinding.Constellation := Star.Constellation;
      Binding.Star := Star;
      Result := TryBindStars(StarIndex);
      if Result then
        Exit;
      ConstellationBinding.Constellation := nil;
    end;
  end
  else if Binding.ConstellationIndex >= 0 then
  begin
    if TScriptConstellation(Constellations[Binding.ConstellationIndex]).Constellation <> nil then
    begin
      Constellation := TScriptConstellation(Constellations[Binding.ConstellationIndex]).Constellation;
      Count := Constellation.Stars.Count;
      for K := 0 to Count - 1 do
      begin
        Star := Constellation.Stars[K];
        if Binding.RejectHostilePresence and Star.HasHostilePresenceForScriptBinding then
          Continue;
        J := 0;
        while J < StarIndex do
        begin
          if TScriptStar(Stars[J]).Star = Star then
            Break;
          Inc(J);
        end;
        if J < StarIndex then
          Continue;
        Binding.Star := Star;
        Result := TryBindStars(StarIndex);
        if Result then
          Exit;
      end;
    end;
  end;
  Result := False;
end;

function TScript.LoadFromBuffer(Buffer: TBufEC; AnchorStar: TStar; FirstPlanet: TPlanet; CreateObjects: Boolean): Boolean;
var
  Candidates: TList;
  I, Count, J, SubCount, K: Integer;
  Balance, Radius: Single;
  Text, ErrorText: WideString;
  Constellation: TScriptConstellation;
  Star: TScriptStar;
  PlanetBinding: PScriptPlanetBinding;
  Place: TScriptPlace;
  ScriptItem: TScriptItem;
  Group: TScriptGroup;
  Ship: TShip;
  State: TScriptState;
  Binding: TScriptShip;
  Dialog: TScriptDialog;
  DialogMessage: TScriptDialogMsg;
  DialogAnswer: TScriptDialogAnswer;
  Analyzer: TCodeAnalyzerEC;
  Item, OtherItem: TItem;
  Planet: TPlanet;
  Version, Mask: Cardinal;
  KlingType: TKlingType;

  procedure CompileStateActionCode(State: TScriptState); { Nested helper; captures Self at ParentFrame-4. Caller removes ParentFrame. }
  var
    SourceText, ActionTypes, StepTypes: WideString;
    I, Count: Integer;
    Step: Cardinal;
    Action: TScriptActionType;
  begin
    if State.OnActionText[1] = '[' then
    begin
      I := FindTextPosW(']', State.OnActionText);
      SourceText := CopyWideStringUnchecked(State.OnActionText, I + 1, Length(State.OnActionText) - I);
      ActionTypes := CopyWideStringUnchecked(State.OnActionText, 2, I - 2);
      StepTypes := ExtractDelimitedPartW(ActionTypes, 1, '|');
      ActionTypes := ExtractDelimitedPartW(ActionTypes, 0, '|');
      State.ActionCode := CompileScriptText(SourceText);
      if ((ActionTypes = '') and (StepTypes = '')) or (ActionTypes = 'Any') then
        State.ActionTypeMask := [satOnStep..satOnDeath]
      else if ActionTypes = '' then
        State.ActionTypeMask := [satOnStep]
      else
      begin
        if StepTypes <> '' then
          State.ActionTypeMask := [satOnStep]
        else
          State.ActionTypeMask := [];
        ActionTypes := ',' + ActionTypes + ',';
        for Action := Low(ScriptActionTypeNames) to High(ScriptActionTypeNames) do
          if Pos(',' + ScriptActionTypeNames[Action] + ',', ActionTypes) > 0 then
            Include(State.ActionTypeMask, Action);
      end;
      if (StepTypes = '') or (StepTypes = 'Any') then
        State.StepTypeMask := AllScriptStepTypes
      else
      begin
        State.StepTypeMask := [];
        Count := CountDelimitedPartsW(StepTypes, ',');
        for I := 0 to Count - 1 do
        begin
          Step := ExtractDigitsToIntW(ExtractDelimitedPartW(StepTypes, I, ','));
          if Step in AllScriptStepTypes then
            Include(State.StepTypeMask, Step);
        end;
      end;
    end
    else
    begin
      State.ActionCode := CompileScriptText(State.OnActionText);
      State.ActionTypeMask := [satOnStep..satOnDeath];
      State.StepTypeMask := AllScriptStepTypes;
    end;
    State.ActionCode.LinkAll(ScriptFunctionScope, False);
    State.ActionCode.LinkAll(SharedScriptVariables, False);
    State.ActionCode.LinkAll(InitCode.LocalVar, False);
    State.ActionCode.ScriptFunLinked := True;
  end;

begin
  Clear;
  AnchorPlanet := FirstPlanet;
  Result := False;
  Version := Buffer.GetUInt32;
  if (Version < 5) or (Version > 8) then
  begin
    RaiseWideMessage('Script file incorrect version');
    Exit;
  end;
  Buffer.SetPosition(Buffer.GetWord);
  CurrentScript := Self;
  InitCode.LocalVar.AppendFromBuffer(Buffer);
  Text := 'ScriptLibs.' + ExtractDelimitedPartW(ScriptFileName, 1, '.');
  if GameDataConfig.CountParamsByPath(Text) > 0 then
  begin
    if ScriptLibraryCache = nil then
      ScriptLibraryCache := TLibraryCache.Create;
    Text := GameDataConfig.GetParamByPath(Text);
    Count := CountDelimitedPartsW(Text, ',');
    for I := 0 to Count - 1 do
      ScriptLibraryCache.GetLib(ExtractDelimitedPartW(Text, I, ',')).InitAllFunctions(InitCode.LocalVar);
  end;
  Count := Buffer.GetInt32;
  for I := 0 to Count - 1 do
  begin
    Constellation := TScriptConstellation.Create;
    Constellations.Add(Constellation);
  end;
  Count := Buffer.GetInt32;
  for I := 0 to Count - 1 do
  begin
    Star := TScriptStar.Create;
    Stars.Add(Star);
    Star.Name := Buffer.ReadWideString;
    Star.ConstellationIndex := Buffer.GetInt32;
    if Version < 7 then
      Buffer.GetBoolean;
    Star.RejectHostilePresence := Buffer.GetBoolean;
    Star.ProtectStar := Buffer.GetBoolean;
    SubCount := Buffer.GetInt32;
    if SubCount > 0 then
    begin
      SetLength(Star.Constraints, SubCount);
      if Version >= 7 then
        for J := 0 to SubCount - 1 do
        begin
          Star.Constraints[J].OtherStar := Stars[Buffer.GetInt32];
          Star.Constraints[J].MinDistance := Buffer.GetInt32;
          Star.Constraints[J].MaxDistance := Buffer.GetInt32;
          Star.Constraints[J].RequireBlackHole := Buffer.GetBoolean;
        end
      else
        for J := 0 to SubCount - 1 do
        begin
          Star.Constraints[J].OtherStar := Stars[Buffer.GetInt32];
          Buffer.GetInt32;
          Star.Constraints[J].MinDistance := Buffer.GetInt32;
          Star.Constraints[J].MaxDistance := Buffer.GetInt32;
          Buffer.GetInt32;
          Buffer.GetInt32;
          Buffer.GetInt32;
          Star.Constraints[J].RequireBlackHole := Buffer.GetBoolean;
        end;
    end;
    SubCount := Buffer.GetInt32;
    if SubCount > 0 then
    begin
      SetLength(Star.Planets, SubCount);
      for J := 0 to SubCount - 1 do
      begin
        Star.Planets[J].Name := Buffer.ReadWideString;
        Star.Planets[J].RaceMask := DecodeScriptRaceMask(Buffer.GetUInt32);
        Star.Planets[J].OwnerMask := DecodeScriptOwnerMask(Buffer.GetUInt32);
        Star.Planets[J].EconomyMask := DecodeScriptEconomyMask(Buffer.GetUInt32);
        Star.Planets[J].GovernmentMask := DecodeScriptGovernmentMask(Buffer.GetUInt32);
        Star.Planets[J].MinOrbitPercent := Buffer.GetInt32;
        Star.Planets[J].MaxOrbitPercent := Buffer.GetInt32;
        Star.Planets[J].DialogChoiceText := Buffer.ReadWideString;
      end;
    end;
    SubCount := Buffer.GetInt32;
    if SubCount > 0 then
    begin
      SetLength(Star.ShipRequirements, SubCount);
      for J := 0 to SubCount - 1 do
      begin
        Star.ShipRequirements[J].Count := Buffer.GetInt32;
        Star.ShipRequirements[J].OwnerMask := DecodeScriptOwnerMask(Buffer.GetUInt32);
        Mask := Buffer.GetUInt32;
        Star.ShipRequirements[J].ShipTypeMask := DecodeScriptShipTypeMask(Mask);
        for KlingType := Low(TKlingType) to High(TKlingType) do
          Star.ShipRequirements[J].DominatorMasks[KlingType] := DecodeScriptDominatorMask(Mask, KlingType);
        Star.ShipRequirements[J].PlayerOnly := Buffer.GetBoolean;
        Star.ShipRequirements[J].MinSpeed := Buffer.GetInt32;
        Star.ShipRequirements[J].MaxSpeed := Buffer.GetInt32;
        Star.ShipRequirements[J].WeaponRequirement := Buffer.GetInt32;
        Star.ShipRequirements[J].MinCargoHookLevel := Buffer.GetInt32;
        Star.ShipRequirements[J].MinFreeCargoSpace := Buffer.GetInt32;
        if Version < 7 then
        begin
          Buffer.GetInt32;
          Buffer.GetInt32;
        end;
        Star.ShipRequirements[J].MinTraderStatus := Buffer.GetInt32;
        Star.ShipRequirements[J].MaxTraderStatus := Buffer.GetInt32;
        Star.ShipRequirements[J].MinWarriorStatus := Buffer.GetInt32;
        Star.ShipRequirements[J].MaxWarriorStatus := Buffer.GetInt32;
        Star.ShipRequirements[J].MinPirateStatus := Buffer.GetInt32;
        Star.ShipRequirements[J].MaxPirateStatus := Buffer.GetInt32;
        if Version < 7 then
        begin
          Buffer.GetInt32;
          Buffer.GetInt32;
        end;
        Star.ShipRequirements[J].MinStrength := Buffer.GetSingle;
        Star.ShipRequirements[J].MaxStrength := Buffer.GetSingle;
        Star.ShipRequirements[J].StationNames := TrimWideString(Buffer.ReadWideString);
        if Star.ShipRequirements[J].StationNames <> '' then
          Star.ShipRequirements[J].ShipTypeMask := Star.ShipRequirements[J].ShipTypeMask + [htStation];
      end;
    end;
  end;
  if CreateObjects then
  begin
    Star := Stars[0];
    Star.Star := AnchorStar;
    if Star.ConstellationIndex >= 0 then
    begin
      Constellation := Constellations[Star.ConstellationIndex];
      Constellation.Constellation := AnchorStar.Constellation;
    end;
    if not TryBindStars(0) then
      Exit;
    for I := 0 to Stars.Count - 1 do
    begin
      Star := Stars[I];
      InitCode.LocalVar.NamedItems[Star.Name].AsDword := PtrUInt(Star.Star);
      if Star.Planets <> nil then
        for J := 0 to High(Star.Planets) do
        begin
          PlanetBinding := @Star.Planets[J];
          InitCode.LocalVar.NamedItems[PlanetBinding.Name].AsDword := PtrUInt(PlanetBinding.Planet);
        end;
    end;
  end;
  Count := Buffer.GetInt32;
  for I := 0 to Count - 1 do
  begin
    Place := TScriptPlace.Create;
    Places.Add(Place);
    Place.Script := Self;
    Place.Name := Buffer.ReadWideString;
    Place.OriginVarName := Buffer.ReadWideString;
    Place.PlaceKind := Buffer.GetInt32;
    if Place.PlaceKind = spkPolar then
    begin
      Place.AngleOffset := Buffer.GetSingle;
      Place.DistanceScale := Buffer.GetSingle;
      Place.Radius := Buffer.GetInt32;
    end
    else if Place.PlaceKind = spkPlanetPosition then
    begin
      Place.TargetVarName := Buffer.ReadWideString;
      Place.Radius := Buffer.GetInt32;
    end
    else if Place.PlaceKind = spkDockedPlanet then
      Place.TargetVarName := Buffer.ReadWideString
    else if Place.PlaceKind = spkStarDirection then
    begin
      Place.TargetVarName := Buffer.ReadWideString;
      Place.DistanceScale := Buffer.GetSingle;
      Place.Radius := Buffer.GetInt32;
      Place.AngleOffset := Buffer.GetSingle;
    end
    else if Place.PlaceKind = spkScriptItem then
    begin
      Place.TargetVarName := Buffer.ReadWideString;
      Place.Radius := Buffer.GetInt32;
    end
    else if Place.PlaceKind = spkGroupCentroid then
    begin
      Place.TargetVarName := Buffer.ReadWideString;
      Place.DistanceScale := Buffer.GetSingle;
      Place.Radius := Buffer.GetInt32;
      Place.AngleOffset := Buffer.GetSingle;
    end
    else if Place.PlaceKind = spkCoordinates then
    begin
      Place.TargetVarName := Buffer.ReadWideString;
      Place.TargetVarName2 := Buffer.ReadWideString;
      Place.Radius := Buffer.GetInt32;
    end
    else
      RaiseWideMessage('Script.Place.Type');
    if CreateObjects then
      InitCode.LocalVar.NamedItems[Place.Name].AsDword := PtrUInt(Place);
  end;
  Count := Buffer.GetInt32;
  for I := 0 to Count - 1 do
  begin
    ScriptItem := TScriptItem.Create;
    ScriptItem.Script := Self;
    Items.Add(ScriptItem);
    ScriptItem.Name := Buffer.ReadWideString;
    ScriptItem.LocationVarName := Buffer.ReadWideString;
    ScriptItem.DefinitionKind := Buffer.GetInt32;
    ScriptItem.DefinitionType := Buffer.GetInt32;
    ScriptItem.Weight := Buffer.GetInt32;
    ScriptItem.Level := Buffer.GetInt32;
    ScriptItem.DefinitionValue1C := Buffer.GetInt32;
    ScriptItem.OwnerId := DecodeScriptItemOwner(Buffer.GetInt32);
    ScriptItem.ConfigName := Buffer.ReadWideString;
    ScriptItem.CanSell := False;
    ScriptItem.Data[1] := 0;
    ScriptItem.Data[2] := 0;
    ScriptItem.Data[3] := 0;
    ScriptItem.TextData1 := '';
    ScriptItem.TextData2 := '';
    ScriptItem.TextData3 := '';
    ScriptItem.OnUseText := '';
    ScriptItem.OnActionText := '';
    InitCode.LocalVar.NamedItems[ScriptItem.Name].AsDword := PtrUInt(ScriptItem);
  end;
  Count := Buffer.GetInt32;
  for I := 0 to Count - 1 do
  begin
    Group := TScriptGroup.Create;
    Groups.Add(Group);
    Group.Name := Buffer.ReadWideString;
    Group.PlanetVarName := Buffer.ReadWideString;
    Group.InitialStateIndex := Buffer.GetInt32;
    Group.OwnerMask := DecodeScriptOwnerMask(Buffer.GetUInt32);
    Mask := Buffer.GetUInt32;
    Group.ShipTypeMask := DecodeScriptShipTypeMask(Mask);
    for KlingType := Low(TKlingType) to High(TKlingType) do
      Group.DominatorMasks[KlingType] := DecodeScriptDominatorMask(Mask, KlingType);
    Group.MinCount := Buffer.GetInt32;
    Group.MaxCount := Buffer.GetInt32;
    Group.MinSpeed := Buffer.GetInt32;
    Group.MaxSpeed := Buffer.GetInt32;
    Group.WeaponRequirement := Buffer.GetInt32;
    Group.MinCargoHookLevel := Buffer.GetInt32;
    Group.MinFreeCargoSpace := Buffer.GetInt32;
    if Version < 7 then
      Buffer.GetInt32;
    Group.IncludePlayer := Buffer.GetBoolean;
    if Version < 7 then
    begin
      Buffer.GetInt32;
      Buffer.GetInt32;
      Buffer.GetInt32;
      Buffer.GetInt32;
    end;
    Group.MinTraderStatus := Buffer.GetInt32;
    Group.MaxTraderStatus := Buffer.GetInt32;
    Group.MinWarriorStatus := Buffer.GetInt32;
    Group.MaxWarriorStatus := Buffer.GetInt32;
    Group.MinPirateStatus := Buffer.GetInt32;
    Group.MaxPirateStatus := Buffer.GetInt32;
    Group.MaxDistanceFromPlanet := Buffer.GetInt32;
    Group.StationDialogVariable := Buffer.ReadWideString;
    Group.MinStrength := Buffer.GetSingle;
    Group.MaxStrength := Buffer.GetSingle;
    Group.StationNames := TrimWideString(Buffer.ReadWideString);
    if Group.StationNames <> '' then
      Group.ShipTypeMask := Group.ShipTypeMask + [htStation];
  end;
  Count := Buffer.GetInt32;
  if Count > 0 then
  begin
    SetLength(GroupRelations, Count);
    for I := 0 to Count - 1 do
    begin
      GroupRelations[I].Group1 := Buffer.GetInt32;
      GroupRelations[I].Group2 := Buffer.GetInt32;
      GroupRelations[I].Relation1To2 := Buffer.GetInt32;
      GroupRelations[I].Relation2To1 := Buffer.GetInt32;
      GroupRelations[I].MinCombatBalance := Buffer.GetSingle;
      GroupRelations[I].MaxCombatBalance := Buffer.GetSingle;
    end;
  end;
  if CreateObjects then
  begin
    for I := 0 to Groups.Count - 1 do
    begin
      Group := Groups[I];
      Group.Ships := TList.Create;
      Group.Planet := TPlanet(InitCode.LocalVar.NamedItems[Group.PlanetVarName].AsDword);
      ScriptLoadingInstance := Self;
      try
        Candidates := CollectScriptCandidateShips(Group.Planet.CurrentStar);
      finally
        ScriptLoadingInstance := nil;
      end;
      SubCount := Group.MinCount;
      if Group.IncludePlayer then
        Dec(SubCount);
      for J := 0 to SubCount - 1 do
      begin
        Ship := FindScriptGroupCandidate(Candidates, Group);
        if Ship = nil then
        begin
          Ship := TObject(Group.Planet.GenerateShipForScriptGroup(Group)) as TShip;
          if Ship = nil then
          begin
            Candidates.Free;
            Exit;
          end;
        end;
        BindShip(I, Ship);
        Group.Ships.Add(Ship);
        if Candidates.IndexOf(Ship) >= 0 then
          Candidates.Delete(Candidates.IndexOf(Ship));
      end;
      if Group.IncludePlayer then
        BindShip(I, GetPlayer);
      Candidates.Free;
    end;
    while True do
    begin
      I := 0;
      Group := nil;
      while I <= High(GroupRelations) do
      begin
        if (GroupRelations[I].MinCombatBalance > 0) or (GroupRelations[I].MaxCombatBalance < 1000) then
        begin
          Balance :=
              CompareShipGroupsStrength(
                  TScriptGroup(Groups[GroupRelations[I].Group1]).Ships,
                  TScriptGroup(Groups[GroupRelations[I].Group2]).Ships
              );
          if Balance < GroupRelations[I].MinCombatBalance then
          begin
            Group := Groups[GroupRelations[I].Group1];
            if Group.Ships.Count < Group.MaxCount then
              Break;
          end
          else if Balance > GroupRelations[I].MaxCombatBalance then
          begin
            Group := Groups[GroupRelations[I].Group2];
            if Group.Ships.Count < Group.MaxCount then
              Break;
          end;
          Group := nil;
        end;
        Inc(I);
      end;
      if Group = nil then
        Break;
      Candidates := CollectScriptCandidateShips(Group.Planet.CurrentStar);
      Ship := FindScriptGroupCandidate(Candidates, Group);
      if Ship = nil then
      begin
        Ship := TObject(Group.Planet.GenerateShipForScriptGroup(Group)) as TShip;
        if Ship = nil then
        begin
          Candidates.Free;
          Exit;
        end;
      end;
      BindShip(Groups.IndexOf(Group), Ship);
      Group.Ships.Add(Ship);
      Candidates.Free;
    end;
    for I := 0 to High(GroupRelations) do
      if (GroupRelations[I].MinCombatBalance > 0) or (GroupRelations[I].MaxCombatBalance < 1000) then
      begin
        Balance :=
            CompareShipGroupsStrength(
                TScriptGroup(Groups[GroupRelations[I].Group1]).Ships,
                TScriptGroup(Groups[GroupRelations[I].Group2]).Ships
            );
        if (Balance < GroupRelations[I].MinCombatBalance) or (Balance > GroupRelations[I].MaxCombatBalance) then
          Exit;
      end;
  end;
  if CreateObjects then
    for I := 0 to High(GroupRelations) do
    begin
      if GroupRelations[I].Relation1To2 <> 5 then
        SetGroupRelation(GroupRelations[I].Group1, GroupRelations[I].Group2, DecodeScriptRelationLevel(GroupRelations[I].Relation1To2));
      if GroupRelations[I].Relation2To1 <> 5 then
        SetGroupRelation(GroupRelations[I].Group2, GroupRelations[I].Group1, DecodeScriptRelationLevel(GroupRelations[I].Relation2To1));
    end;
  Analyzer := TCodeAnalyzerEC.Create;
  Analyzer.Tokenize(ReadScriptSource(Buffer, ScriptFileName, 'init'));
  Analyzer.RemoveComments;
  Analyzer.RemoveNewlines;
  Analyzer.RemoveWhitespace;
  Analyzer.ValidateDelimiters;
  ErrorText := InitCode.Compile(Analyzer, nil, nil, nil, nil);
  Analyzer.Free;
  if ErrorText <> '' then
    RaiseWideMessage('CodeInit.Compiler. Error=' + ErrorText);
  InitCode.LocalVar.Add('EndState', vkInt).AsInteger := 0;
  InitCode.LocalVar.Add('CurShip', vkDword).AsInteger := 0;
  InitCode.LocalVar.Add('GABStatus', vkInt).AsInteger := 0;
  InitCode.LocalVar.Add('GQuestStatus', vkInt).AsInteger := Ord(sqsNone);
  InitCode.LocalVar.Add('GRobotStatus', vkInt).AsInteger := 0;
  InitCode.LocalVar.Add('GVideoStatus', vkInt).AsInteger := 0;
  InitCode.LocalVar.Add('GAnswerData', vkDword).AsInteger := 0;
  InitCode.LinkAll(ScriptFunctionScope, False);
  InitCode.LinkAll(SharedScriptVariables, False);
  InitCode.LinkAll(InitCode.LocalVar, False);
  InitCode.ScriptFunLinked := True;
  if CreateObjects then
    try
      InitCode.Run(ScriptProcess);
    except
      on E: EBreakMessageGI do
        ;
      on E: Exception do
      begin
        AddScriptCallHistory(E);
        AddGameExceptionContext(E, 'init code of script ' + ScriptFileName);
        raise;
      end;
    end;
  Analyzer := TCodeAnalyzerEC.Create;
  Analyzer.Tokenize(ReadScriptSource(Buffer, ScriptFileName, 'turn'));
  Analyzer.RemoveComments;
  Analyzer.RemoveNewlines;
  Analyzer.RemoveWhitespace;
  Analyzer.ValidateDelimiters;
  ErrorText := TurnCode.Compile(Analyzer, nil, nil, nil, nil);
  Analyzer.Free;
  if ErrorText <> '' then
    RaiseWideMessage('CodeTurn.Compiler. Error=' + ErrorText);
  TurnCode.LinkAll(ScriptFunctionScope, False);
  TurnCode.LinkAll(SharedScriptVariables, False);
  TurnCode.LinkAll(InitCode.LocalVar, False);
  TurnCode.ScriptFunLinked := True;
  if Version > 5 then
  begin
    Analyzer := TCodeAnalyzerEC.Create;
    Analyzer.Tokenize(ReadScriptSource(Buffer, ScriptFileName, 'dialogue code'));
    Analyzer.RemoveComments;
    Analyzer.RemoveNewlines;
    Analyzer.RemoveWhitespace;
    Analyzer.ValidateDelimiters;
    ErrorText := DialogCode.Compile(Analyzer, nil, nil, nil, nil);
    Analyzer.Free;
    if ErrorText <> '' then
      RaiseWideMessage('CodeTurn.Compiler. Error=' + ErrorText);
    DialogCode.LinkAll(ScriptFunctionScope, False);
    DialogCode.LinkAll(SharedScriptVariables, False);
    DialogCode.LinkAll(InitCode.LocalVar, False);
    DialogCode.ScriptFunLinked := True;
  end;
  Count := Buffer.GetInt32;
  for I := 0 to Count - 1 do
  begin
    State := TScriptState.Create;
    States.Add(State);
    State.Name := Buffer.ReadWideString;
    State.StateKind := Buffer.GetInt32;
    if (State.StateKind <> sskIdle) and (State.StateKind <> sskNormalAI) then
      State.TargetVarName := Buffer.ReadWideString;
    SubCount := Buffer.GetInt32;
    if SubCount > 0 then
    begin
      SetLength(State.EnemyGroupNames, SubCount);
      SetLength(State.EnemyGroupIndices, SubCount);
      for J := 0 to SubCount - 1 do
        State.EnemyGroupNames[J] := Buffer.ReadWideString;
    end;
    State.PickupItemVarName := Buffer.ReadWideString;
    if State.PickupItemVarName <> '' then
      State.PickupItem := TScriptItem(InitCode.LocalVar.NamedItems[State.PickupItemVarName].AsDword);
    State.PickUpNearbyItems := Buffer.GetBoolean;
    State.DialogTextOrVariable := Buffer.ReadWideString;
    if (State.DialogTextOrVariable <> '') and (InitCode.LocalVar.GetVarNE(State.DialogTextOrVariable) = nil) then
    begin
      State.DialogCode := TCodeEC.Create;
      Analyzer := TCodeAnalyzerEC.Create;
      Analyzer.Tokenize(State.DialogTextOrVariable);
      Analyzer.RemoveComments;
      Analyzer.RemoveNewlines;
      Analyzer.RemoveWhitespace;
      Analyzer.ValidateDelimiters;
      ErrorText := State.DialogCode.Compile(Analyzer, nil, nil, nil, nil);
      Analyzer.Free;
      if ErrorText <> '' then
        RaiseWideMessage('StateCodeText.Compiler. Error=' + ErrorText + ' State=' + State.Name);
      State.DialogCode.LinkAll(ScriptFunctionScope, False);
      State.DialogCode.LinkAll(SharedScriptVariables, False);
      State.DialogCode.LinkAll(InitCode.LocalVar, False);
      State.DialogCode.ScriptFunLinked := True;
    end;
    State.OnActionText := Buffer.ReadWideString;
    if (State.OnActionText <> '')
        and (Length(State.OnActionText) < 32)
        and (InitCode.LocalVar.GetVarNE(State.DialogTextOrVariable) <> nil) then
      State.OnActionText := '';
    if State.OnActionText <> '' then
      CompileStateActionCode(State);
    Text := Buffer.ReadWideString;
    if Text <> '' then
    begin
      State.EntryCode := TCodeEC.Create;
      Analyzer := TCodeAnalyzerEC.Create;
      Analyzer.Tokenize(Text);
      Analyzer.RemoveComments;
      Analyzer.RemoveNewlines;
      Analyzer.RemoveWhitespace;
      Analyzer.ValidateDelimiters;
      ErrorText := State.EntryCode.Compile(Analyzer, nil, nil, nil, nil);
      Analyzer.Free;
      if ErrorText <> '' then
        RaiseWideMessage('StateCodeEther.Compiler. Error=' + ErrorText + ' State=' + State.Name);
      State.EntryCode.LinkAll(ScriptFunctionScope, False);
      State.EntryCode.LinkAll(SharedScriptVariables, False);
      State.EntryCode.LinkAll(InitCode.LocalVar, False);
      State.EntryCode.ScriptFunLinked := True;
    end;
    Analyzer := TCodeAnalyzerEC.Create;
    Analyzer.Tokenize(ReadScriptSource(Buffer, ScriptFileName, 'state ' + State.Name));
    Analyzer.RemoveComments;
    Analyzer.RemoveNewlines;
    Analyzer.RemoveWhitespace;
    Analyzer.ValidateDelimiters;
    ErrorText := State.StateCode.Compile(Analyzer, nil, nil, nil, nil);
    Analyzer.Free;
    if ErrorText <> '' then
      RaiseWideMessage('StateTurn.Compiler. Error=' + ErrorText + ' State=' + State.Name);
    State.StateCode.LinkAll(ScriptFunctionScope, False);
    State.StateCode.LinkAll(SharedScriptVariables, False);
    State.StateCode.LinkAll(InitCode.LocalVar, False);
    State.StateCode.ScriptFunLinked := True;
  end;
  Count := Buffer.GetInt32;
  for I := 0 to Count - 1 do
  begin
    Dialog := TScriptDialog.Create;
    Dialogs.Add(Dialog);
    Dialog.Name := Buffer.ReadWideString;
    Analyzer := TCodeAnalyzerEC.Create;
    Analyzer.Tokenize(ReadScriptSource(Buffer, ScriptFileName, 'dialogue ' + Dialog.Name));
    Analyzer.RemoveComments;
    Analyzer.RemoveNewlines;
    Analyzer.RemoveWhitespace;
    Analyzer.ValidateDelimiters;
    ErrorText := Dialog.Code.Compile(Analyzer, nil, nil, nil, nil);
    Analyzer.Free;
    if ErrorText <> '' then
      RaiseWideMessage('Dialog.Code.Compiler. Error=' + ErrorText + ' State=' + Dialog.Name);
    Dialog.Code.LinkAll(ScriptFunctionScope, False);
    Dialog.Code.LinkAll(SharedScriptVariables, False);
    Dialog.Code.LinkAll(InitCode.LocalVar, False);
    Dialog.Code.ScriptFunLinked := True;
    InitCode.LocalVar.NamedItems[Dialog.Name].AsInteger := I;
  end;
  Count := Buffer.GetInt32;
  for I := 0 to Count - 1 do
  begin
    DialogMessage := TScriptDialogMsg.Create;
    DialogMessages.Add(DialogMessage);
    DialogMessage.Name := Buffer.ReadWideString;
    Analyzer := TCodeAnalyzerEC.Create;
    Analyzer.Tokenize(ReadScriptSource(Buffer, ScriptFileName, 'message ' + IntToWideString(I) + ' ' + DialogMessage.Name));
    Analyzer.RemoveComments;
    Analyzer.RemoveNewlines;
    Analyzer.RemoveWhitespace;
    Analyzer.ValidateDelimiters;
    ErrorText := DialogMessage.Code.Compile(Analyzer, nil, nil, nil, nil);
    Analyzer.Free;
    if ErrorText <> '' then
      RaiseWideMessage('DialogMsg.Code.Compiler. Error=' + ErrorText + ' State=' + DialogMessage.Name);
    DialogMessage.Code.LinkAll(ScriptFunctionScope, False);
    DialogMessage.Code.LinkAll(SharedScriptVariables, False);
    DialogMessage.Code.LinkAll(InitCode.LocalVar, False);
    DialogMessage.Code.ScriptFunLinked := True;
  end;
  Count := Buffer.GetInt32;
  for I := 0 to Count - 1 do
  begin
    DialogAnswer := TScriptDialogAnswer.Create;
    DialogAnswers.Add(DialogAnswer);
    DialogAnswer.Name := Buffer.ReadWideString;
    Analyzer := TCodeAnalyzerEC.Create;
    Analyzer.Tokenize(ReadScriptSource(Buffer, ScriptFileName, 'answer ' + IntToWideString(I) + ' ' + DialogAnswer.Name));
    Analyzer.RemoveComments;
    Analyzer.RemoveNewlines;
    Analyzer.RemoveWhitespace;
    Analyzer.ValidateDelimiters;
    ErrorText := DialogAnswer.AnswerCode.Compile(Analyzer, nil, nil, nil, nil);
    Analyzer.Free;
    if ErrorText <> '' then
      RaiseWideMessage('DialogAnswer.CodeAnswer.Compiler. Error=' + ErrorText + ' State=' + DialogAnswer.Name);
    DialogAnswer.AnswerCode.LinkAll(ScriptFunctionScope, False);
    DialogAnswer.AnswerCode.LinkAll(SharedScriptVariables, False);
    DialogAnswer.AnswerCode.LinkAll(InitCode.LocalVar, False);
    DialogAnswer.AnswerCode.ScriptFunLinked := True;
    Analyzer := TCodeAnalyzerEC.Create;
    Analyzer.Tokenize(ReadScriptSource(Buffer, ScriptFileName, 'answer action ' + IntToWideString(I) + ' ' + DialogAnswer.Name));
    Analyzer.RemoveComments;
    Analyzer.RemoveNewlines;
    Analyzer.RemoveWhitespace;
    Analyzer.ValidateDelimiters;
    ErrorText := DialogAnswer.ActionCode.Compile(Analyzer, nil, nil, nil, nil);
    Analyzer.Free;
    if ErrorText <> '' then
      RaiseWideMessage('DialogAnswer.Code.Compiler. Error=' + ErrorText + ' State=' + DialogAnswer.Name);
    DialogAnswer.ActionCode.LinkAll(ScriptFunctionScope, False);
    DialogAnswer.ActionCode.LinkAll(SharedScriptVariables, False);
    DialogAnswer.ActionCode.LinkAll(InitCode.LocalVar, False);
    DialogAnswer.ActionCode.ScriptFunLinked := True;
  end;
  if CreateObjects then
  begin
    for I := 0 to States.Count - 1 do
    begin
      State := States[I];
      if State.TargetVarName <> '' then
        State.TargetValue := InitCode.LocalVar.NamedItems[State.TargetVarName].AsDword;
      if State.EnemyGroupIndices <> nil then
        for J := 0 to High(State.EnemyGroupIndices) do
          State.EnemyGroupIndices[J] := InitCode.LocalVar.NamedItems[State.EnemyGroupNames[J]].AsInteger;
    end;
    for I := 0 to Places.Count - 1 do
    begin
      Place := Places[I];
      if Place.OriginVarName <> '' then
        Place.OriginStar := TStar(InitCode.LocalVar.NamedItems[Place.OriginVarName].AsDword);
      if Place.PlaceKind = spkCoordinates then
      begin
        if Place.TargetVarName <> '' then
          Place.TargetValue := PtrUInt(InitCode.LocalVar.NamedItems[Place.TargetVarName]);
        if Place.TargetVarName2 <> '' then
          Place.TargetValue2 := InitCode.LocalVar.NamedItems[Place.TargetVarName2];
      end
      else if Place.TargetVarName <> '' then
        Place.TargetValue := InitCode.LocalVar.NamedItems[Place.TargetVarName].AsDword;
    end;
    for I := 0 to Items.Count - 1 do
    begin
      ScriptItem := Items[I];
      if ScriptItem.Name = '' then
        Continue;
      Item := nil;
      if (ScriptItem.DefinitionKind = sidEquipment) and (ScriptItem.DefinitionType = 0) then
      begin
        Item := TFuelTanks.Create;
        (Item as TFuelTanks).Init(ScriptItem.Weight, ScriptItem.Level, ScriptItem.OwnerId);
      end
      else if (ScriptItem.DefinitionKind = sidEquipment) and (ScriptItem.DefinitionType = 1) then
      begin
        Item := TEngine.Create;
        (Item as TEngine).Init(ScriptItem.Weight, ScriptItem.Level, ScriptItem.OwnerId);
      end
      else if (ScriptItem.DefinitionKind = sidEquipment) and (ScriptItem.DefinitionType = 2) then
      begin
        Item := TRadar.Create;
        (Item as TRadar).Init(ScriptItem.Weight, ScriptItem.Level, ScriptItem.OwnerId);
      end
      else if (ScriptItem.DefinitionKind = sidEquipment) and (ScriptItem.DefinitionType = 3) then
      begin
        Item := TScaner.Create;
        (Item as TScaner).Init(ScriptItem.Weight, ScriptItem.Level, ScriptItem.OwnerId);
      end
      else if (ScriptItem.DefinitionKind = sidEquipment) and (ScriptItem.DefinitionType = 4) then
      begin
        Item := TRepairRobot.Create;
        (Item as TRepairRobot).Init(ScriptItem.Weight, ScriptItem.Level, ScriptItem.OwnerId);
      end
      else if (ScriptItem.DefinitionKind = sidEquipment) and (ScriptItem.DefinitionType = 5) then
      begin
        Item := TCargoHook.Create;
        (Item as TCargoHook).Init(ScriptItem.Weight, ScriptItem.Level, ScriptItem.OwnerId);
      end
      else if (ScriptItem.DefinitionKind = sidEquipment) and (ScriptItem.DefinitionType = 6) then
      begin
        Item := TDefGenerator.Create;
        (Item as TDefGenerator).Init(ScriptItem.Weight, ScriptItem.Level, ScriptItem.OwnerId);
      end
      else if ScriptItem.DefinitionKind = sidEquipment then
        RaiseWideMessage('Script unknow item type')
      else if (ScriptItem.DefinitionKind = sidWeapon)
          and (ScriptItem.DefinitionType >= 0)
          and (ScriptItem.DefinitionType < CountItemTypesInMask([t_IndustrialLaser..t_Lirecron])) then
      begin
        Item := TWeapon.Create;
        (Item as TWeapon)
            .Init(
                GetItemTypeFromMask([t_IndustrialLaser..t_Lirecron], ScriptItem.DefinitionType + 1),
                ScriptItem.Weight,
                ScriptItem.Level,
                ScriptItem.OwnerId);
      end
      else if ScriptItem.DefinitionKind = sidWeapon then
        RaiseWideMessage('Script unknow item type')
      else if (ScriptItem.DefinitionKind = sidGoods) and (ScriptItem.DefinitionType >= 0) and (ScriptItem.DefinitionType <= 8) then
      begin
        Item := TGoods.Create;
        (Item as TGoods).Init(TItemType(Byte(ScriptItem.DefinitionType) - Byte(ScriptItem.DefinitionType > 4)), ScriptItem.Weight);
        (Item as TGoods).NaturalFlag := ScriptItem.DefinitionType = 5;
      end
      else if (ScriptItem.DefinitionKind = sidGoods) and (ScriptItem.DefinitionType = 9) then
        RaiseWideMessage('Script. Protoplasm not support')
      else if ScriptItem.DefinitionKind = sidGoods then
        RaiseWideMessage('Script unknow item type')
      else if (ScriptItem.DefinitionKind = sidArtefact)
          and (ScriptItem.DefinitionType >= 0)
          and (ScriptItem.DefinitionType < CountItemTypesInMask([t_ArtefactHull..t_ArtFastRacks])) then
        Item :=
            CreateConfiguredArtefactByItemType(
                GetItemTypeFromMask([t_ArtefactHull..t_ArtFastRacks], ScriptItem.DefinitionType + 1),
                ScriptItem.OwnerId
            )
      else if ScriptItem.DefinitionKind = sidArtefact then
        RaiseWideMessage('Script unknow item type')
      else if ScriptItem.DefinitionKind = sidCustomItem then
      begin
        Item := TUselessItem.Create;
        (Item as TUselessItem).Init(ScriptItem.ConfigName, dsBlazer, 0, False);
      end
      else if ScriptItem.DefinitionKind = 5 then
        Continue
      else
        RaiseWideMessage('Script unknow item type');
      Item.ScriptItem := ScriptItem;
      if InitCode.LocalVar.NamedItems[ScriptItem.LocationVarName].AsDword < 255 then
      begin
        Group := Groups[InitCode.LocalVar.NamedItems[ScriptItem.LocationVarName].AsDword];
        J := 0;
        while J < Group.Ships.Count do
        begin
          Ship := Group.Ships[J];
          if Ship.CargoFreeSpace >= Item.Weight then
            Break;
          Inc(J);
        end;
        if J < Group.Ships.Count then
        begin
          Ship := Group.Ships[J];
          if Item is TGoods then
          begin
            Inc(Ship.CargoGoods[Ord(Item.ItemType)].Count, TGoods(Item).Quantity);
            Item.Free;
            Item := nil;
          end
          else if Item is TArtefact then
          begin
            Ship.Artefacts.Add(Item);
            if Item is TArtefactTranclucator then
              ((Item as TArtefactTranclucator).Ship as TTranclucator).OwnerShip := Ship;
          end
          else
          begin
            Ship.Inventory.Add(Item);
            Ship.EquipItem(Item as TEquipment);
          end;
          Ship.RefreshDerivedStats(True);
        end
        else if Item is TGoods then
        begin
          for J := 0 to Group.Ships.Count - 1 do
          begin
            Ship := Group.Ships[J];
            if Ship.CargoFreeSpace < TGoods(Item).Quantity then
            begin
              Inc(Ship.CargoGoods[Ord(Item.ItemType)].Count, Ship.CargoFreeSpace);
              // Native code adds free space to the remaining quantity here.
              Inc(TGoods(Item).Quantity, Ship.CargoFreeSpace);
              Ship.RefreshDerivedStats(True);
            end
            else
            begin
              Inc(Ship.CargoGoods[Ord(Item.ItemType)].Count, TGoods(Item).Quantity);
              TGoods(Item).Quantity := 0;
              Ship.RefreshDerivedStats(True);
              Break;
            end;
          end;
          if TGoods(Item).Quantity > 0 then
          begin
            Ship := Group.Ships[0];
            Inc(Ship.CargoGoods[Ord(Item.ItemType)].Count, TGoods(Item).Quantity);
          end;
          Item.Free;
          Item := nil;
        end
        else
        begin
          Ship := Group.Ships[0];
          if Item is TArtefact then
            Ship.Artefacts.Add(Item)
          else
          begin
            Ship.Inventory.Add(Item);
            Ship.EquipItem(Item as TEquipment);
          end;
          Ship.RefreshDerivedStats(True);
        end;
      end
      else if TObject(InitCode.LocalVar.NamedItems[ScriptItem.LocationVarName].AsDword) is TPlanet then
      begin
        Planet := TPlanet(InitCode.LocalVar.NamedItems[ScriptItem.LocationVarName].AsDword);
        Planet.EquipmentShop.Add(Item);
      end
      else
      begin
        Place := TScriptPlace(InitCode.LocalVar.NamedItems[ScriptItem.LocationVarName].AsDword);
        if (Place.PlaceKind <> spkPolar)
            and (Place.PlaceKind <> spkPlanetPosition)
            and (Place.PlaceKind <> spkStarDirection)
            and (Place.PlaceKind <> spkGroupCentroid) then
          RaiseWideMessage('Script error place type');
        Item.Position := Place.GetPoint;
        for K := 0 to 3 do
        begin
          SubCount := Place.OriginStar.Items.Count;
          J := 0;
          while J < SubCount do
          begin
            OtherItem := Place.OriginStar.Items[J];
            if PointDistanceSquared(Item.Position, OtherItem.Position) < 16 - 2 * K then
              Break;
            Inc(J);
          end;
          if J >= SubCount then
            Break;
          Balance :=
              HeadingDegreesToRadians(
                  SeededRandomIntRange(0, 360, aGalaxy.Galaxy.GenerationSeed * aGalaxy.Galaxy.CurrentTurn * (I + K + 1))
              );
          Radius :=
              SeededRandomIntRange(0, Place.Radius, aGalaxy.Galaxy.GenerationSeed * aGalaxy.Galaxy.CurrentTurn * (I + K + 1 + 457) * 341);
          Item.Position := Place.GetPoint;
          Item.Position.X := Item.Position.X + Sin(Balance) * Radius;
          Item.Position.Y := Item.Position.Y - Cos(Balance) * Radius;
        end;
        Place.OriginStar.Items.Add(Item);
      end;
      ScriptItem.Item := Item;
    end;
    for I := Ships.Count - 1 downto 0 do
    begin
      Binding := Ships[I];
      ChangeState(Binding, TScriptGroup(Groups[Binding.GroupIndex]).InitialStateIndex);
    end;
    for I := 0 to Stars.Count - 1 do
    begin
      Star := Stars[I];
      if Star.ProtectStar then
        aGalaxy.Galaxy.CancelEnemyJumpsToStar(Star.Star);
    end;
  end;
  Result := True;
end;

function TScript.LoadFromFile(FileName: WideString; AnchorStar: TStar; FirstPlanet: TPlanet; CreateObjects: Boolean): Boolean;
var
  Control: TCBufControlEC;
  CachedBuffer: TCBufEC;
begin
  Control := nil;
  ScriptFileName := FileName;
  try
    try
      Control := TCBufControlEC.Create;
      GlobalCache.ResetControl(Control);
      Control.SetCacheKey(FileName);
      CachedBuffer := AcquireOrCreateBuffer(Control);
      Result := LoadFromBuffer(CachedBuffer.Buffer, AnchorStar, FirstPlanet, CreateObjects);
    except
      on E: Exception do
      begin
        AddGameExceptionContext(E, 'loading script resource ' + FileName);
        raise;
      end;
    end;
  finally
    if Control <> nil then
    begin
      Control.Release;
      Control.EvictData(TCBufEC);
      Control.Free;
    end;
  end;
end;

procedure TScript.SaveState(Buffer: TBufEC);
var
  I, J, Count: Integer;
  Binding: TScriptShip;
  Cell: TVarEC;
  Kind: TVarKind;
  Star: TScriptStar;
  ScriptItem: TScriptItem;
begin
  Buffer.AddWideStringZ(ScriptFileName);
  Ether.SaveToBuffer(Buffer);
  Count := InitCode.LocalVar.Count;
  Buffer.AddWideChar(WideChar(Count));
  for I := 0 to Count - 1 do
  begin
    Cell := InitCode.LocalVar[I];
    Kind := Cell.Kind;
    if Kind = vkEmpty then
    begin
      Buffer.AddWideStringZ(Cell.Name);
      Buffer.AddAnsiChar(AnsiChar(Kind));
    end
    else if Kind = vkInt then
    begin
      Buffer.AddWideStringZ(Cell.Name);
      Buffer.AddAnsiChar(AnsiChar(Kind));
      Buffer.AddIntegerValue(Cell.AsInteger);
    end
    else if Kind = vkDword then
    begin
      Buffer.AddWideStringZ(Cell.Name);
      Buffer.AddAnsiChar(AnsiChar(Kind));
      Buffer.AddDWord(Cell.AsDword);
    end
    else if Kind = vkFloat then
    begin
      Buffer.AddWideStringZ(Cell.Name);
      Buffer.AddAnsiChar(AnsiChar(Kind));
      Buffer.AddDouble(Cell.AsFloat);
    end
    else if Kind = vkString then
    begin
      Buffer.AddWideStringZ(Cell.Name);
      Buffer.AddAnsiChar(AnsiChar(Kind));
      Buffer.AddWideStringZ(Cell.AsString);
    end
    else if Kind = vkArray then
    begin
      Buffer.AddWideStringZ(Cell.Name);
      Buffer.AddAnsiChar(AnsiChar(Kind));
      Cell.AsArray.SaveToBuffer(Buffer);
    end
    else if (Kind = vkLibraryFun) and (Cell.AsString <> '') then
    begin
      Buffer.AddWideStringZ(Cell.Name);
      Buffer.AddAnsiChar(AnsiChar(Kind));
      Buffer.AddWideStringZ(Cell.AsString);
    end
    else
    begin
      Buffer.AddWideStringZ(Cell.Name);
      Kind := vkEmpty;
      Buffer.AddAnsiChar(AnsiChar(Kind));
    end;
  end;
  Count := TurnCode.LocalVar.Count;
  Buffer.AddWideChar(WideChar(Count));
  for I := 0 to Count - 1 do
  begin
    Cell := TurnCode.LocalVar[I];
    Kind := Cell.Kind;
    if Kind = vkEmpty then
    begin
      Buffer.AddWideStringZ(Cell.Name);
      Buffer.AddAnsiChar(AnsiChar(Kind));
    end
    else if Kind = vkInt then
    begin
      Buffer.AddWideStringZ(Cell.Name);
      Buffer.AddAnsiChar(AnsiChar(Kind));
      Buffer.AddIntegerValue(Cell.AsInteger);
    end
    else if Kind = vkDword then
    begin
      Buffer.AddWideStringZ(Cell.Name);
      Buffer.AddAnsiChar(AnsiChar(Kind));
      Buffer.AddDWord(Cell.AsDword);
    end
    else if Kind = vkFloat then
    begin
      Buffer.AddWideStringZ(Cell.Name);
      Buffer.AddAnsiChar(AnsiChar(Kind));
      Buffer.AddDouble(Cell.AsFloat);
    end
    else if Kind = vkString then
    begin
      Buffer.AddWideStringZ(Cell.Name);
      Buffer.AddAnsiChar(AnsiChar(Kind));
      Buffer.AddWideStringZ(Cell.AsString);
    end
    else if Kind = vkArray then
    begin
      Buffer.AddWideStringZ(Cell.Name);
      Buffer.AddAnsiChar(AnsiChar(Kind));
      Cell.AsArray.SaveToBuffer(Buffer);
    end
    else if (Kind = vkLibraryFun) and (Cell.AsString <> '') then
    begin
      Buffer.AddWideStringZ(Cell.Name);
      Buffer.AddAnsiChar(AnsiChar(Kind));
      Buffer.AddWideStringZ(Cell.AsString);
    end
    else
    begin
      Buffer.AddWideStringZ(Cell.Name);
      Kind := vkEmpty;
      Buffer.AddAnsiChar(AnsiChar(Kind));
    end;
  end;
  Buffer.AddIntegerValue(Stars.Count);
  for I := 0 to Stars.Count - 1 do
  begin
    Star := Stars[I];
    Buffer.AddWideStringZ(Star.Name);
    Buffer.AddDWord(Star.Star.Id);
    if Star.Planets = nil then
      Buffer.AddIntegerValue(0)
    else
    begin
      Buffer.AddIntegerValue(High(Star.Planets) + 1);
      for J := 0 to High(Star.Planets) do
      begin
        Buffer.AddWideStringZ(Star.Planets[J].Name);
        Buffer.AddDWord(Star.Planets[J].Planet.Id);
      end;
    end;
    Buffer.AddIntegerValue(0);
  end;
  Count := 0;
  for I := 0 to Items.Count - 1 do
  begin
    ScriptItem := Items[I];
    if (ScriptItem.Name = '') and (ScriptItem.Item = nil) then
      Continue;
    Inc(Count);
  end;
  Buffer.AddIntegerValue(Count);
  for I := 0 to Items.Count - 1 do
  begin
    ScriptItem := Items[I];
    if (ScriptItem.Name = '') and (ScriptItem.Item = nil) then
      Continue;
    Buffer.AddWideStringZ(ScriptItem.Name);
    Buffer.AddBoolean(ScriptItem.CanSell);
    Buffer.AddIntegerValue(ScriptItem.Data[1]);
    Buffer.AddIntegerValue(ScriptItem.Data[2]);
    Buffer.AddIntegerValue(ScriptItem.Data[3]);
    Buffer.AddWideStringZ(ScriptItem.TextData1);
    Buffer.AddWideStringZ(ScriptItem.TextData2);
    Buffer.AddWideStringZ(ScriptItem.TextData3);
    Buffer.AddWideStringZ(ScriptItem.OnUseText);
    Buffer.AddWideStringZ(ScriptItem.OnActionText);
    if ScriptItem.Item = nil then
      Buffer.AddDWord(0)
    else
      Buffer.AddDWord(ScriptItem.Item.Id);
  end;
  Count := Ships.Count;
  Buffer.AddWideChar(WideChar(Count));
  for I := 0 to Count - 1 do
  begin
    Binding := Ships[I];
    Buffer.AddIntegerValue(Binding.GroupIndex);
    Buffer.AddDWord(Binding.Ship.Id);
    Buffer.AddDWord(Binding.Data[0]);
    Buffer.AddDWord(Binding.Data[1]);
    Buffer.AddDWord(Binding.Data[2]);
    Buffer.AddDWord(Binding.Data[3]);
    Buffer.AddIntegerValue(States.IndexOf(Binding.State));
    Buffer.AddWideStringZ(Binding.StateText);
    Buffer.AddBoolean(Binding.Hit);
    Buffer.AddBoolean(Binding.HitPlayer);
  end;
  Buffer.AddWideChar(WideChar(EtherIds.GetCount));
  for I := 0 to EtherIds.GetCount - 1 do
    Buffer.AddWideStringZ(EtherIds.GetTextAt(I));
end;

procedure BindOptionalScriptFunction(Cell: TVarEC; const ScriptName: WideString);
var
  ImportName: WideString;
begin
  ImportName := Cell.AsString;
  if ScriptLibraryCache = nil then
    ScriptLibraryCache := TLibraryCache.Create;
  try
    ScriptLibraryCache.InitFunction(Cell);
  except
    on E: EScriptImportError do
    begin
      LogGameMessage(gllWarning, 'script', ScriptName + ': ' + UnicodeString(E.Message));
      Cell.ConvertToKind(vkEmpty);
    end;
  else
    begin
      LogCurrentGameException('script', 'Importing ' + ImportName + '; script=' + ScriptName, gllWarning);
      Cell.ConvertToKind(vkEmpty);
    end;
  end;
end;

procedure TScript.LoadState(Buffer: TBufEC; Galaxy: TGalaxy);
var
  I, J, K, Count, SubCount, StateIndex: Integer;
  Binding: TScriptShip;
  Name: WideString;
  Cell: TVarEC;
  TemporaryCell: Boolean;
  Kind: TVarKind;
  Star: TScriptStar;
  PlanetBinding: PScriptPlanetBinding;
  ScriptItem: TScriptItem;
begin
  if not LoadFromFile(Buffer.ReadWideString, nil, nil, False) then
    raise Exception.Create('Error. Script.GameLoad');
  Ether.LoadFromBuffer(Buffer);
  TemporaryCell := False;
  Count := Buffer.GetWord;
  for I := 0 to Count - 1 do
  begin
    Name := Buffer.ReadWideString;
    Cell := InitCode.LocalVar.GetVarNE(Name);
    if Cell = nil then
    begin
      Cell := TVarEC.Create(vkEmpty);
      TemporaryCell := True;
      LogGameMessage(gllWarning, 'script', 'Saved variable not found: ' + Name + '; script=' + ScriptFileName);
    end;
    Kind := TVarKind(Buffer.GetByte);
    // Definition-owned dialog/group handles must not be overwritten by saved pointers.
    if (Kind = vkDword) and not TemporaryCell then
    begin
      for J := 0 to Dialogs.Count - 1 do
        if TScriptDialog(Dialogs[J]).Name = Name then
        begin
          Cell := TVarEC.Create(vkEmpty);
          TemporaryCell := True;
          Break;
        end;
      if not TemporaryCell then
        for J := 0 to Groups.Count - 1 do
          if TScriptGroup(Groups[J]).Name = Name then
          begin
            Cell := TVarEC.Create(vkEmpty);
            TemporaryCell := True;
            Break;
          end;
    end;
    if (Kind = vkLibraryFun) and not TemporaryCell then
    begin
      Cell := TVarEC.Create(vkEmpty);
      TemporaryCell := True;
    end;
    if Kind = vkEmpty then
    begin
    end
    else if Kind = vkInt then
      Cell.AsInteger := Buffer.GetInt32
    else if Kind = vkDword then
      Cell.AsDword := Buffer.GetUInt32
    else if Kind = vkFloat then
      Cell.AsFloat := Buffer.GetDouble
    else if Kind = vkString then
      Cell.AsString := Buffer.ReadWideString
    else if Kind = vkArray then
    begin
      Cell.AsArray := TVarArrayEC.Create;
      Cell.AsArray.LoadFromBuffer(Buffer);
    end
    else if Kind = vkLibraryFun then
    begin
      Cell.ConvertToKind(vkLibraryFun);
      Name := Buffer.ReadWideString;
      Cell.AsString := Name;
      BindOptionalScriptFunction(Cell, ScriptFileName);
    end
    else
    begin
      if TemporaryCell then
        Cell.Free;
      raise Exception.Create('Error. Script. Unknown variable format.');
    end;
    if TemporaryCell then
    begin
      Cell.Free;
      TemporaryCell := False;
    end;
  end;
  Count := Buffer.GetWord;
  for I := 0 to Count - 1 do
  begin
    Name := Buffer.ReadWideString;
    Cell := TurnCode.LocalVar.GetVarNE(Name);
    if Cell = nil then
    begin
      Cell := TVarEC.Create(vkEmpty);
      TemporaryCell := True;
      LogGameMessage(gllWarning, 'script', 'Saved variable not found: ' + Name + '; script=' + ScriptFileName);
    end;
    Kind := TVarKind(Buffer.GetByte);
    if (Kind = vkLibraryFun) and not TemporaryCell then
    begin
      Cell := TVarEC.Create(vkEmpty);
      TemporaryCell := True;
    end;
    if Kind = vkEmpty then
    begin
    end
    else if Kind = vkInt then
      Cell.AsInteger := Buffer.GetInt32
    else if Kind = vkDword then
      Cell.AsDword := Buffer.GetUInt32
    else if Kind = vkFloat then
      Cell.AsFloat := Buffer.GetDouble
    else if Kind = vkString then
      Cell.AsString := Buffer.ReadWideString
    else if Kind = vkArray then
    begin
      Cell.AsArray := TVarArrayEC.Create;
      Cell.AsArray.LoadFromBuffer(Buffer);
    end
    else if Kind = vkLibraryFun then
    begin
      Cell.ConvertToKind(vkLibraryFun);
      Name := Buffer.ReadWideString;
      Cell.AsString := Name;
      BindOptionalScriptFunction(Cell, ScriptFileName);
    end
    else
    begin
      if TemporaryCell then
        Cell.Free;
      raise Exception.Create('Error. Script. Unknown variable format.');
    end;
    if TemporaryCell then
    begin
      Cell.Free;
      TemporaryCell := False;
    end;
  end;
  Count := Buffer.GetInt32;
  for I := 0 to Count - 1 do
  begin
    Name := Buffer.ReadWideString;
    Star := GetStar(Name);
    Star.Star := TObject(Galaxy.IdToStar(Buffer.GetUInt32)) as TStar;
    InitCode.LocalVar.NamedItems[Star.Name].AsDword := PtrUInt(Star.Star);
    SubCount := Buffer.GetInt32;
    for K := 0 to SubCount - 1 do
    begin
      Name := Buffer.ReadWideString;
      PlanetBinding := GetPlanetBinding(Name);
      PlanetBinding.Planet := Galaxy.IdToPlanet(Buffer.GetUInt32) as TPlanet;
      InitCode.LocalVar.NamedItems[PlanetBinding.Name].AsDword := PtrUInt(PlanetBinding.Planet);
    end;
    Buffer.GetInt32;
  end;
  Count := Buffer.GetInt32;
  for I := 0 to Count - 1 do
  begin
    Name := Buffer.ReadWideString;
    if Name = '' then
    begin
      ScriptItem := TScriptItem.Create;
      ScriptItem.Script := Self;
      Items.Add(ScriptItem);
    end
    else
      ScriptItem := GetItem(Name);
    if LoadedSaveVersion >= 162 then
      ScriptItem.CanSell := Buffer.GetBoolean;
    if LoadedSaveVersion >= 123 then
    begin
      ScriptItem.Data[1] := Buffer.GetInt32;
      ScriptItem.Data[2] := Buffer.GetInt32;
      ScriptItem.Data[3] := Buffer.GetInt32;
      ScriptItem.TextData1 := Buffer.ReadWideString;
      ScriptItem.TextData2 := Buffer.ReadWideString;
      ScriptItem.TextData3 := Buffer.ReadWideString;
    end;
    if LoadedSaveVersion >= 69 then
      ScriptItem.OnUseText := Buffer.ReadWideString
    else
      ScriptItem.OnUseText := '';
    if LoadedSaveVersion >= 87 then
      ScriptItem.OnActionText := Buffer.ReadWideString
    else
      ScriptItem.OnActionText := '';
    if Name <> '' then
      InitCode.LocalVar.NamedItems[Name].AsDword := PtrUInt(ScriptItem);
    try
      ScriptItem.Item := TObject(Galaxy.IdToItem(Buffer.GetUInt32, True)) as TItem;
    except
      on E: Exception do
      begin
        AddGameExceptionContext(E, 'Failed to load script item <' + Name + '> for script ' + ScriptFileName);
        raise;
      end;
    end;
    if ScriptItem.Item <> nil then
      ScriptItem.Item.ScriptItem := ScriptItem;
  end;
  Count := Buffer.GetWord;
  for I := 0 to Count - 1 do
  begin
    Binding := TScriptShip.Create;
    Ships.Add(Binding);
    Binding.Script := Self;
    Binding.GroupIndex := Buffer.GetInt32;
    // Kept as an ID until ResolveLoadedReferences runs after ship loading.
    Binding.Ship := TShip(Buffer.GetUInt32);
    Binding.Data[0] := Buffer.GetUInt32;
    Binding.Data[1] := Buffer.GetUInt32;
    Binding.Data[2] := Buffer.GetUInt32;
    Binding.Data[3] := Buffer.GetUInt32;
    StateIndex := Buffer.GetInt32;
    if StateIndex >= 0 then
      Binding.State := States[StateIndex]
    else
      Binding.State := nil;
    if LoadedSaveVersion >= 149 then
    begin
      Binding.StateText := Buffer.ReadWideString;
      if LoadedSaveVersion < 151 then
        Buffer.GetByte;
    end
    else
      Binding.StateText := '';
    Binding.Hit := Buffer.GetBoolean;
    Binding.HitPlayer := Buffer.GetBoolean;
  end;
  EtherIds.Clear;
  Count := Buffer.GetWord;
  for I := 0 to Count - 1 do
    EtherIds.Add(Buffer.ReadWideString);
end;

procedure TScript.BindImportedFunctions;
var
  I: Integer;
  Cell: TVarEC;
begin
  for I := 0 to InitCode.LocalVar.Count - 1 do
  begin
    Cell := InitCode.LocalVar.GetItemByNameOrder(I);
    if Cell.ValueKind <> vkLibraryFun then
      Continue;
    if Cell.AsString = '' then
      Continue;
    BindOptionalScriptFunction(Cell, ScriptFileName);
  end;
  for I := 0 to TurnCode.LocalVar.Count - 1 do
  begin
    Cell := TurnCode.LocalVar.GetItemByNameOrder(I);
    if Cell.ValueKind <> vkLibraryFun then
      Continue;
    if Cell.AsString = '' then
      Continue;
    BindOptionalScriptFunction(Cell, ScriptFileName);
  end;
end;

procedure TScript.ResolveLoadedReferences(Galaxy: TGalaxy);
var
  I, J, Count: Integer;
  Binding: TScriptShip;
  State: TScriptState;
  Place: TScriptPlace;
begin
  Count := Ships.Count;
  for I := 0 to Count - 1 do
  begin
    Binding := Ships[I];
    Binding.Ship := Galaxy.IdToShip(Cardinal(Binding.Ship), True) as TShip;
    if Binding.Ship is TPlayer then
      TPlayer(Binding.Ship).ScriptShipBindings.Add(Binding)
    else
      Binding.Ship.ScriptShip := Binding;
  end;
  for I := 0 to Places.Count - 1 do
  begin
    Place := Places[I];
    InitCode.LocalVar.NamedItems[Place.Name].AsDword := PtrUInt(Place);
    if Place.OriginVarName <> '' then
      Place.OriginStar := TStar(InitCode.LocalVar.NamedItems[Place.OriginVarName].AsDword);
    if Place.PlaceKind = spkCoordinates then
    begin
      if Place.TargetVarName <> '' then
        Place.TargetValue := PtrUInt(InitCode.LocalVar.NamedItems[Place.TargetVarName]);
      if Place.TargetVarName2 <> '' then
        Place.TargetValue2 := InitCode.LocalVar.NamedItems[Place.TargetVarName2];
    end
    else if Place.TargetVarName <> '' then
      Place.TargetValue := InitCode.LocalVar.NamedItems[Place.TargetVarName].AsDword;
  end;
  for I := 0 to States.Count - 1 do
  begin
    State := States[I];
    if State.TargetVarName <> '' then
      State.TargetValue := InitCode.LocalVar.NamedItems[State.TargetVarName].AsDword;
    if State.EnemyGroupIndices <> nil then
      for J := 0 to High(State.EnemyGroupIndices) do
        State.EnemyGroupIndices[J] := InitCode.LocalVar.NamedItems[State.EnemyGroupNames[J]].AsInteger;
  end;
end;

procedure ClearScriptDialogRules;
var
  I, Count: Integer;
begin
  if ScriptDialogOverrides <> nil then
  begin
    Count := ScriptDialogOverrides.Count;
    for I := 0 to Count - 1 do
      Dispose(PScriptDialogOverride(ScriptDialogOverrides[I]));
    ScriptDialogOverrides.Clear;
  end
  else
    ScriptDialogOverrides := TObjectList.Create;
  if ScriptDialogInjections <> nil then
  begin
    Count := ScriptDialogInjections.Count;
    for I := 0 to Count - 1 do
      Dispose(PScriptDialogInjection(ScriptDialogInjections[I]));
    ScriptDialogInjections.Clear;
  end
  else
    ScriptDialogInjections := TObjectList.Create;
  if ScriptDialogBlocks <> nil then
  begin
    Count := ScriptDialogBlocks.Count;
    for I := 0 to Count - 1 do
      Dispose(PScriptDialogBlock(ScriptDialogBlocks[I]));
    ScriptDialogBlocks.Clear;
  end
  else
    ScriptDialogBlocks := TObjectList.Create;
end;

constructor TLibraryHandler.Create(LibraryName: WideString; ModuleHandle: Cardinal; DefinitionBlock: TBlockParEC);
begin
  inherited Create;
  Self.LibraryName := LibraryName;
  Self.ModuleHandle := ModuleHandle;
  Self.DefinitionBlock := DefinitionBlock;
end;

destructor TLibraryHandler.Destroy;
begin
  if ModuleHandle <> 0 then
    FreeScriptLibrary(ModuleHandle);
  inherited Destroy;
end;

procedure TLibraryHandler.InitFunction(Cell: TVarEC);
var
  Name: WideString;
{$IFDEF NATIVE_SCRIPT_MODS}
  Signature, ExportName: WideString;
{$ENDIF}
begin
  Name := ExtractDelimitedPartW(Cell.AsString, 1, ',');
{$IFDEF NATIVE_SCRIPT_MODS}
  Signature := '';
  if (DefinitionBlock <> nil) and (DefinitionBlock.CountParams(Name) > 0) then
    Signature := DefinitionBlock.GetParam(Name);
  ExportName := Name;
  if Signature <> '' then
    ExportName := ExtractDelimitedPartW(Signature, 1, ',');
  if InitNativeScriptFunction(Cell, ModuleHandle, ExportName, Signature) then
    Exit;
{$ENDIF}
  raise EScriptImportError.Create('Library function not found: ' + LibraryName + '.' + Name);
end;

procedure TLibraryHandler.InitAllFunctions(Scope: TVarArrayEC);
var
  I, Count: Integer;
  Name: WideString;
  Cell: TVarEC;
begin
{$IFDEF NATIVE_SCRIPT_MODS}
  if DefinitionBlock = nil then
  begin
    InitAllNativeScriptFunctions(Scope, ModuleHandle);
    Exit;
  end;
{$ENDIF}
  Count := DefinitionBlock.GetParamCount;
  for I := 0 to Count - 1 do
  begin
    Name := DefinitionBlock.GetParamName(I);
    if Name = 'Path' then
      Continue;
    Cell := Scope.GetVarNE(Name);
    if Cell = nil then
      Cell := Scope.Add(Name, vkLibraryFun);
    if Cell.ValueKind = vkLibraryFun then
    begin
      Cell.AsString := LibraryName + ',' + Name;
      InitFunction(Cell);
    end;
  end;
end;

constructor TLibraryCache.Create;
begin
  inherited Create;
  Libraries := TObjectList.Create;
end;

destructor TLibraryCache.Destroy;
begin
  Libraries.Free;
  inherited Destroy;
end;

function TLibraryCache.GetLib(Name: WideString): TLibraryHandler;
var
  LowIndex, HighIndex, Middle, Comparison: Integer;
  Entry: TLibraryHandler;

  function LoadHandler: TLibraryHandler;
  var
    Module: Cardinal;
    Definition: TBlockParEC;
  begin
    Definition := nil;
    if GameDataConfig <> nil then
      Definition := GameDataConfig.FindBlockByPath('ScriptLibs.' + Name);
    if Definition = nil then
{$IFDEF NATIVE_SCRIPT_MODS}
      Module := LoadNativeScriptLibrary(Name)
{$ELSE}
      Module := 0
{$ENDIF}
    else
      Module := LoadScriptLibrary(Definition.GetParam('Path'));
    if Module = 0 then
      raise EScriptImportError.Create('Library unavailable: ' + Name);
    Result := TLibraryHandler.Create(Name, Module, Definition);
  end;

begin
  if Libraries.Count < 1 then
  begin
    Result := LoadHandler;
    Libraries.Add(Result);
    Exit;
  end;
  LowIndex := 0;
  Entry := TLibraryHandler(Libraries[0]);
  Comparison := CompareScriptNames(PWideChar(Name), PWideChar(Entry.LibraryName));
  if Comparison = 0 then
  begin
    Result := Entry;
    Exit;
  end;
  if Comparison < 0 then
  begin
    Result := LoadHandler;
    Libraries.Insert(0, Result);
    Exit;
  end;
  HighIndex := Libraries.Count - 1;
  Entry := TLibraryHandler(Libraries[HighIndex]);
  Comparison := CompareScriptNames(PWideChar(Name), PWideChar(Entry.LibraryName));
  if Comparison = 0 then
  begin
    Result := Entry;
    Exit;
  end;
  if Comparison > 0 then
  begin
    Result := LoadHandler;
    Libraries.Add(Result);
    Exit;
  end;
  while True do
  begin
    if HighIndex - LowIndex < 2 then
    begin
      Result := LoadHandler;
      Libraries.Insert(HighIndex, Result);
      Exit;
    end;
    Middle := (LowIndex + HighIndex) div 2;
    Entry := TLibraryHandler(Libraries[Middle]);
    Comparison := CompareScriptNames(PWideChar(Name), PWideChar(Entry.LibraryName));
    if Comparison = 0 then
    begin
      Result := Entry;
      Exit;
    end;
    if Comparison < 0 then
      HighIndex := Middle
    else
      LowIndex := Middle;
  end;
end;

procedure TLibraryCache.InitFunction(Cell: TVarEC);
begin
  GetLib(ExtractDelimitedPartW(Cell.AsString, 0, ',')).InitFunction(Cell);
end;

procedure ExecuteScriptText(SourceText: WideString; Scope: TVarArrayEC);
var
  Code: TCodeEC;
  SavedScript: TScript;
  ScriptScope: TVarArrayEC;
begin
  Code := CompileScriptText(SourceText);
  SavedScript := CurrentScript;
  if Scope = nil then
    CurrentScript := nil;
  Code.LinkAll(SharedScriptVariables, False);
  Code.LinkAll(ScriptFunctionScope, False);
  Code.ScriptFunLinked := True;
  if Scope <> nil then
    Code.LinkAll(Scope, False);
  if CurrentScript <> nil then
  begin
    ScriptScope := CurrentScript.InitCode.LocalVar;
    if ScriptScope <> Scope then
      Code.LinkAll(ScriptScope, False);
  end;
  try
    Code.Run(ScriptProcess);
  except
    on E: EBreakMessageGI do
      ;
    on E: Exception do
    begin
      AddScriptCallHistory(E);
      AddGameExceptionContext(E, 'executing script text: ' + Copy(SourceText, 1, 256));
      raise;
    end;
  end;
  CurrentScript := SavedScript;
  Code.Free;
end;

function CompileScriptText(SourceText: WideString): TCodeEC;
var
  Analyzer: TCodeAnalyzerEC;
  ErrorText: WideString;
begin
  Result := nil;
  Analyzer := TCodeAnalyzerEC.Create;
  try
    try
      Analyzer.Tokenize(SourceText);
      Analyzer.RemoveComments;
      Analyzer.RemoveNewlines;
      Analyzer.RemoveWhitespace;
      Analyzer.ValidateDelimiters;
      Result := TCodeEC.Create;
      ErrorText := Result.Compile(Analyzer, nil, nil, nil, nil);
      if ErrorText <> '' then
        RaiseWideMessage('Compiler. Error=' + ErrorText);
    except
      on E: Exception do
      begin
        AddGameExceptionContext(E, 'compiling script text: ' + Copy(SourceText, 1, 256));
        FreeAndNil(Result);
        raise;
      end;
    end;
  finally
    Analyzer.Free;
  end;
end;

procedure RunScriptCode(ContextName: WideString; Code, ParentCode: TCodeEC);
begin
  Code.LinkAll(SharedScriptVariables, False);
  if not Code.ScriptFunLinked then
  begin
    Code.LinkAll(ScriptFunctionScope, False);
    Code.ScriptFunLinked := True;
  end;
  if ParentCode <> nil then
    Code.LinkAll(ParentCode.LocalVar, False);
  try
    Code.Run(ScriptProcess);
  except
    on E: EBreakMessageGI do
      ;
    on E: Exception do
    begin
      AddScriptCallHistory(E);
      AddGameExceptionContext(E, 'executing script code: ' + Copy(ContextName, 1, 128));
      raise;
    end;
  end;
end;

constructor TScriptCache.Create;
begin
  inherited Create;
  Entries := TObjectList.Create;
end;

constructor TScriptGICache.Create;
begin
  inherited Create;
  Entries := TObjectList.Create;
end;

destructor TScriptCache.Destroy;
begin
  Entries.Free;
  Entries := nil;
  inherited Destroy;
end;

destructor TScriptGICache.Destroy;
begin
  Entries.Free;
  Entries := nil;
  inherited Destroy;
end;

function TScriptGICache.GetOrCompile(Block: TBlockParEC): TScriptGICacheUnit;
var
  LowIndex, HighIndex, Middle: Integer;
  Key: PtrUInt;
  Entry: TScriptGICacheUnit;

  function CreateUiCacheEntry: TScriptGICacheUnit; { Nested helper; captures Block at ParentFrame-4. }
  var
    Text: WideString;
  begin
    Result := nil;
    if Block = nil then
      Exit;
    Text := Block.ConcatenateValues;
    if Text = '' then
      Exit;
    Result := TScriptGICacheUnit.Create;
    Result.Initialize(Block, Text);
  end;

begin
  Result := nil;
  if Entries.Count < 1 then
  begin
    Entry := CreateUiCacheEntry;
    if Entry <> nil then
    begin
      Entries.Add(Entry);
      Result := Entry;
    end;
    Exit;
  end;
  Key := PtrUInt(Block);
  LowIndex := 0;
  Entry := TScriptGICacheUnit(Entries[0]);
  if Entry.Block = Block then
  begin
    Result := Entry;
    Exit;
  end;
  if Key < PtrUInt(Entry.Block) then
  begin
    Entry := CreateUiCacheEntry;
    if Entry <> nil then
    begin
      Entries.Insert(0, Entry);
      Result := Entry;
    end;
    Exit;
  end;
  HighIndex := Entries.Count - 1;
  Entry := TScriptGICacheUnit(Entries[HighIndex]);
  if Entry.Block = Block then
  begin
    Result := Entry;
    Exit;
  end;
  if Key > PtrUInt(Entry.Block) then
  begin
    Entry := CreateUiCacheEntry;
    if Entry <> nil then
    begin
      Entries.Add(Entry);
      Result := Entry;
    end;
    Exit;
  end;
  while True do
  begin
    if HighIndex - LowIndex < 2 then
    begin
      Entry := CreateUiCacheEntry;
      if Entry <> nil then
      begin
        Entries.Insert(HighIndex, Entry);
        Result := Entry;
      end;
      Exit;
    end;
    Middle := (LowIndex + HighIndex) div 2;
    Entry := TScriptGICacheUnit(Entries[Middle]);
    if Entry.Block = Block then
    begin
      Result := Entry;
      Exit;
    end;
    if Key < PtrUInt(Entry.Block) then
      HighIndex := Middle
    else
      LowIndex := Middle;
  end;
end;

function TScriptCache.GetOrCompile(Name: WideString; Config: TBlockParEC): TScriptCacheUnit;
var
  LowIndex, HighIndex, Middle, Comparison: Integer;
  Entry: TScriptCacheUnit;
  SourceBlock: TBlockParEC;

  function CreateEntry: TScriptCacheUnit; { Nested helper; captures source block, config, and name at ParentFrame-4, -8, and -12. Caller owns a non-nil result. }
  var
    Text, ActionTypes, StepTypes: WideString;
  begin
    Result := nil;
    Text := SourceBlock.ConcatenateValues;
    if Text = '' then
      Exit;
    Result := TScriptCacheUnit.Create;
    if Config.CountParams('OnActCodeTypes') > 0 then
      ActionTypes := Config.GetParam('OnActCodeTypes')
    else
      ActionTypes := '';
    if Config.CountParams('OnActStepTypes') > 0 then
      StepTypes := Config.GetParam('OnActStepTypes')
    else
      StepTypes := '';
    Result.Initialize(Name, Text, ActionTypes, StepTypes);
  end;

begin
  Result := nil;
  SourceBlock := Config.FindBlock('OnActCode');
  if SourceBlock = nil then
    Exit;
  if Entries.Count < 1 then
  begin
    Entry := CreateEntry;
    if Entry <> nil then
    begin
      Entries.Add(Entry);
      Result := Entry;
    end;
    Exit;
  end;
  LowIndex := 0;
  Entry := TScriptCacheUnit(Entries[0]);
  Comparison := CompareScriptNames(PWideChar(Name), PWideChar(Entry.Name));
  if Comparison = 0 then
  begin
    Result := Entry;
    Exit;
  end;
  if Comparison < 0 then
  begin
    Entry := CreateEntry;
    if Entry <> nil then
    begin
      Entries.Insert(0, Entry);
      Result := Entry;
    end;
    Exit;
  end;
  HighIndex := Entries.Count - 1;
  Entry := TScriptCacheUnit(Entries[HighIndex]);
  Comparison := CompareScriptNames(PWideChar(Name), PWideChar(Entry.Name));
  if Comparison = 0 then
  begin
    Result := Entry;
    Exit;
  end;
  if Comparison > 0 then
  begin
    Entry := CreateEntry;
    if Entry <> nil then
    begin
      Entries.Add(Entry);
      Result := Entry;
    end;
    Exit;
  end;
  while True do
  begin
    if HighIndex - LowIndex < 2 then
    begin
      Entry := CreateEntry;
      if Entry <> nil then
      begin
        Entries.Insert(HighIndex, Entry);
        Result := Entry;
      end;
      Exit;
    end;
    Middle := (LowIndex + HighIndex) div 2;
    Entry := TScriptCacheUnit(Entries[Middle]);
    Comparison := CompareScriptNames(PWideChar(Name), PWideChar(Entry.Name));
    if Comparison = 0 then
    begin
      Result := Entry;
      Exit;
    end;
    if Comparison < 0 then
      HighIndex := Middle
    else
      LowIndex := Middle;
  end;
end;

constructor TScriptCacheUnit.Create;
begin
  inherited Create;
  Code := nil;
end;

destructor TScriptCacheUnit.Destroy;
begin
  if Code <> nil then
    Code.Free;
  Code := nil;
  inherited Destroy;
end;

procedure TScriptCacheUnit.Initialize(Name, SourceText, ActionTypes, StepTypes: WideString);
var
  Action: TScriptActionType;
  I: Integer;
  Step: Cardinal;
  Count: Integer;
begin
  Self.Name := Name;
  Self.SourceText := SourceText;
  Code := CompileScriptText(SourceText);
  if ((ActionTypes = '') and (StepTypes = '')) or (ActionTypes = 'Any') then
    ActionTypeMask := [satOnStep..satOnDeath]
  else if ActionTypes = '' then
    ActionTypeMask := [satOnStep]
  else
  begin
    if StepTypes <> '' then
      ActionTypeMask := [satOnStep]
    else
      ActionTypeMask := [];
    ActionTypes := ',' + ActionTypes + ',';
    for Action := Low(ScriptActionTypeNames) to High(ScriptActionTypeNames) do
      if Pos(',' + ScriptActionTypeNames[Action] + ',', ActionTypes) > 0 then
        Include(ActionTypeMask, Action);
  end;
  if (StepTypes = '') or (StepTypes = 'Any') then
    StepTypeMask := AllScriptStepTypes
  else
  begin
    StepTypeMask := [];
    Count := CountDelimitedPartsW(StepTypes, ',');
    for I := 0 to Count - 1 do
    begin
      Step := ExtractDigitsToIntW(ExtractDelimitedPartW(StepTypes, I, ','));
      if Step in AllScriptStepTypes then
        Include(StepTypeMask, Step);
    end;
  end;
end;

constructor TScriptGICacheUnit.Create;
begin
  inherited Create;
  Code := nil;
end;

destructor TScriptGICacheUnit.Destroy;
begin
  if Code <> nil then
    Code.Free;
  Code := nil;
  inherited Destroy;
end;

procedure TScriptGICacheUnit.Initialize(Block: TBlockParEC; SourceText: WideString);
begin
  Self.Block := Block;
  Self.SourceText := SourceText;
  Code := CompileScriptText(SourceText);
end;

function GetCachedActionCode(var Cache: TScriptCache; Name: WideString; Config: TBlockParEC): TScriptCacheUnit;
begin
  Result := nil;
  if Config = nil then
    Exit;
  if Cache = nil then
    Cache := TScriptCache.Create;
  Result := Cache.GetOrCompile(Name, Config);
end;

procedure ExecuteGameplayUiCode(Block: TBlockParEC; VirtualKey: Cardinal);
var
  Entry: TScriptGICacheUnit;
  Code: TCodeEC;
  SavedScript: TScript;
  Text: WideString;
  Cell: TVarEC;
  KeyModifiers: Cardinal;
begin
  if Block = nil then
    Exit;
  if GameplayUiScriptCache = nil then
    GameplayUiScriptCache := TScriptGICache.Create;
  Entry := GameplayUiScriptCache.GetOrCompile(Block);
  if Entry = nil then
    Exit;
  Code := Entry.Code;
  Code.LinkAll(SharedScriptVariables, False);
  Code.LinkAll(ScriptFunctionScope, False);
  Code.ScriptFunLinked := True;
  SavedScript := CurrentScript;
  CurrentScript := nil;
  try
    if VirtualKey <> 0 then
    begin
      Cell := Code.LocalVar.GetVarNE('KEY');
      if Cell <> nil then
        Cell.AsDword := VirtualKey
      else
        Code.LocalVar.Add('KEY', vkDword).AsDword := VirtualKey;
      KeyModifiers := Ord(IsVirtualKeyDown(VK_SHIFT)) + Ord(IsVirtualKeyDown(VK_CONTROL)) * 2 + Ord(IsVirtualKeyDown(VK_MENU)) * 4;
      Cell := Code.LocalVar.GetVarNE('KEYMOD');
      if Cell <> nil then
        Cell.AsDword := KeyModifiers
      else
        Code.LocalVar.Add('KEYMOD', vkDword).AsDword := KeyModifiers;
    end;
    Code.Run(ScriptProcess);
  except
    on E: EBreakMessageGI do
      ;
    on E: Exception do
    begin
      AddScriptCallHistory(E);
      Text := Entry.SourceText;
      AddGameExceptionContext(E, 'executing UI script: ' + Copy(Text, 1, 256));
      raise;
    end;
  end;
  CurrentScript := SavedScript;
end;

procedure ScriptSnap(out Snapshot: TScriptContextSnapshot);
begin
  Snapshot.Script := CurrentScript;
  if CurrentScript <> nil then
  begin
    Snapshot.CurrentShip := CurrentScript.CurrentShip;
    Snapshot.EndState := CurrentScript.InitCode.LocalVar.NamedItems['EndState'].AsInteger <> 0;
  end;
end;

procedure ScriptUnSnap(Snapshot: TScriptContextSnapshot);
begin
  CurrentScript := Snapshot.Script;
  if CurrentScript <> nil then
  begin
    CurrentScript.CurrentShip := Snapshot.CurrentShip;
    CurrentScript.InitCode.LocalVar.NamedItems['CurShip'].AsDword := PtrUInt(Snapshot.CurrentShip);
    CurrentScript.InitCode.LocalVar.NamedItems['EndState'].AsInteger := Ord(Snapshot.EndState);
  end;
end;

procedure TScriptItem.CompileActionCode;
var
  I: Integer;
  Step: Cardinal;
  Count: Integer;
  Action: TScriptActionType;
  SourceText, ActionTypes, StepTypes: WideString;
begin
  ActionCodeInitialized := True;
  if OnActionText[1] = '[' then
  begin
    I := FindTextPosW(']', OnActionText);
    SourceText := CopyWideStringUnchecked(OnActionText, I + 1, Length(OnActionText) - I);
    ActionTypes := CopyWideStringUnchecked(OnActionText, 2, I - 2);
    StepTypes := ExtractDelimitedPartW(ActionTypes, 1, '|');
    ActionTypes := ExtractDelimitedPartW(ActionTypes, 0, '|');
    ActionCode := CompileScriptText(SourceText);
    ActionCode.LinkAll(ScriptFunctionScope, False);
    ActionCode.LinkAll(SharedScriptVariables, False);
    if Script <> nil then
      ActionCode.LinkAll(Script.InitCode.LocalVar, False);
    ActionCode.ScriptFunLinked := True;
    if ((ActionTypes = '') and (StepTypes = '')) or (ActionTypes = 'Any') then
      ActionTypeMask := [satOnStep..satOnDeath]
    else if ActionTypes = '' then
      ActionTypeMask := [satOnStep]
    else
    begin
      if StepTypes <> '' then
        ActionTypeMask := [satOnStep]
      else
        ActionTypeMask := [];
      ActionTypes := ',' + ActionTypes + ',';
      for Action := Low(ScriptActionTypeNames) to High(ScriptActionTypeNames) do
        if Pos(',' + ScriptActionTypeNames[Action] + ',', ActionTypes) > 0 then
          Include(ActionTypeMask, Action);
    end;
    if (StepTypes = '') or (StepTypes = 'Any') then
      StepTypeMask := AllScriptStepTypes
    else
    begin
      StepTypeMask := [];
      Count := CountDelimitedPartsW(StepTypes, ',');
      for I := 0 to Count - 1 do
      begin
        Step := ExtractDigitsToIntW(ExtractDelimitedPartW(StepTypes, I, ','));
        if Step in AllScriptStepTypes then
          Include(StepTypeMask, Step);
      end;
    end;
  end
  else
  begin
    ActionCode := CompileScriptText(OnActionText);
    ActionTypeMask := [satOnStep..satOnDeath];
    StepTypeMask := AllScriptStepTypes;
  end;
end;

function TScriptItem.RunActionCode(ActionType: TScriptActionType; Ship: TShip; Object1, Object2: TObject; Param: PtrInt): PtrInt;
var
  Snapshot: TScriptContextSnapshot;
begin
  Result := Param;
  if (ActionCode <> nil) and not ActionCodeInitialized then
  begin
    ActionCode.Free;
    ActionCode := nil;
  end;
  if OnActionText <> '' then
    try
      if ActionCode = nil then
        CompileActionCode;
      if not (ActionType in ActionTypeMask) then
        Exit;
      if (ActionType = satOnStep) and not (Param in StepTypeMask) then
        Exit;
      if Script <> nil then
      begin
        ScriptSnap(Snapshot);
        Script.PublishCurrentShip(Ship);
        ScriptItemContextStack.Add(Item);
        ScriptItemInfoContextStack.Add(nil);
        ScriptActionTypeStack.Add(Pointer(Ord(ActionType)));
        ScriptActionObject1Stack.Add(Object1);
        ScriptActionObject2Stack.Add(Object2);
        ScriptActionParamStack.Add(Pointer(Param));
        ScriptActionShipStack.Add(Ship);
        RunScriptCode(OnActionText, ActionCode, Script.InitCode);
        ScriptUnSnap(Snapshot);
        Result := PtrInt(ScriptActionParamStack[ScriptActionParamStack.Count - 1]);
        ScriptActionTypeStack.Delete(ScriptActionTypeStack.Count - 1);
        ScriptActionObject1Stack.Delete(ScriptActionObject1Stack.Count - 1);
        ScriptActionObject2Stack.Delete(ScriptActionObject2Stack.Count - 1);
        ScriptActionParamStack.Delete(ScriptActionParamStack.Count - 1);
        ScriptActionShipStack.Delete(ScriptActionShipStack.Count - 1);
        ScriptItemInfoContextStack.Delete(ScriptItemInfoContextStack.Count - 1);
        ScriptItemContextStack.Delete(ScriptItemContextStack.Count - 1);
        Exit;
      end;
    except
      on E: Exception do
      begin
        AddGameExceptionContext(E, 'script item action: ' + Item.GetDisplayName + ', script=' + Name);
        raise;
      end;
    end;
end;

function TScriptShip.RunActionCode(ActionType: TScriptActionType; Ship: TShip; Object1, Object2: TObject; Param: PtrInt): PtrInt;
var
  Snapshot: TScriptContextSnapshot;
begin
  Result := Param;
  if (State <> nil) and (State.OnActionText <> '') then
    if ActionType in State.ActionTypeMask then
      if (ActionType <> satOnStep) or (Param in State.StepTypeMask) then
        try
          ScriptSnap(Snapshot);
          Script.PublishCurrentShip(Ship);
          ScriptItemContextStack.Add(nil);
          ScriptItemInfoContextStack.Add(nil);
          ScriptActionTypeStack.Add(Pointer(Ord(ActionType)));
          ScriptActionObject1Stack.Add(Object1);
          ScriptActionObject2Stack.Add(Object2);
          ScriptActionParamStack.Add(Pointer(Param));
          ScriptActionShipStack.Add(Ship);
          RunScriptCode(State.OnActionText, State.ActionCode, Script.InitCode);
          ScriptUnSnap(Snapshot);
          Result := PtrInt(ScriptActionParamStack[ScriptActionParamStack.Count - 1]);
          ScriptActionTypeStack.Delete(ScriptActionTypeStack.Count - 1);
          ScriptActionObject1Stack.Delete(ScriptActionObject1Stack.Count - 1);
          ScriptActionObject2Stack.Delete(ScriptActionObject2Stack.Count - 1);
          ScriptActionParamStack.Delete(ScriptActionParamStack.Count - 1);
          ScriptActionShipStack.Delete(ScriptActionShipStack.Count - 1);
          ScriptItemInfoContextStack.Delete(ScriptItemInfoContextStack.Count - 1);
          ScriptItemContextStack.Delete(ScriptItemContextStack.Count - 1);
          // Native Exit leaves the compiler's dormant normal SEH unlink.
          Exit;
        except
          on E: Exception do
          begin
            AddGameExceptionContext(E, 'script ship action: state=' + State.Name + ', script=' + Script.ScriptFileName);
            raise;
          end;
        end;
end;

function RunItemUseCode(Item: TItem; Ship: TShip): Integer;
var
  Binding: TScriptItem;
  SavedScript, Script: TScript;
  Text: WideString;
  ParentCode: TCodeEC;
begin
  Result := 0;
  if Item = nil then
    Exit;
  ScriptUseItem := Item;
  Binding := Item.ScriptItem as TScriptItem;
  SavedScript := CurrentScript;
  CurrentScript := nil;
  ParentCode := nil;
  if Binding <> nil then
    Text := Binding.OnUseText
  else
    Text := '';
  if Text = '' then
    if Item is TUselessItem then
      Text := (Item as TUselessItem).GetOnUseCodeText
    else if Item is TArtefact then
      Text := (Item as TArtefact).GetOnUseCodeText;
  if (Text <> '') and (Binding <> nil) and (Binding.Script <> nil) then
  begin
    Script := Binding.Script;
    CurrentScript := Script;
    Script.CurrentShip := Ship;
    Script.InitCode.LocalVar.NamedItems['CurShip'].AsDword := PtrUInt(Ship);
    ParentCode := Script.InitCode;
  end;
  if Text <> '' then
  begin
    ScriptActionParamStack.Add(nil);
    ScriptActionShipStack.Add(Ship);
    if ParentCode <> nil then
      ExecuteScriptText(Text, ParentCode.LocalVar)
    else
      ExecuteScriptText(Text, nil);
    Result := PtrInt(ScriptActionParamStack[ScriptActionParamStack.Count - 1]);
    ScriptActionParamStack.Delete(ScriptActionParamStack.Count - 1);
    ScriptActionShipStack.Delete(ScriptActionShipStack.Count - 1);
  end;
  CurrentScript := SavedScript;
  ScriptUseItem := nil;
end;

function RunItemConfigActionCode(Item: TItem; ActionType: TScriptActionType; Ship: TShip; Object1, Object2: TObject; Param: PtrInt): PtrInt;
var
  Entry: TScriptCacheUnit;
  Binding: TScriptItem;
  ParentCode: TCodeEC;
  Snapshot: TScriptContextSnapshot;
begin
  Result := Param;
  Entry := nil;
  if Item is TArtefact then
    Entry := TScriptCacheUnit((Item as TArtefact).GetActionCode);
  if Item is TUselessItem then
    Entry := TScriptCacheUnit((Item as TUselessItem).GetActionCode);
  if Entry <> nil then
    if ActionType in Entry.ActionTypeMask then
      if (ActionType <> satOnStep) or (Param in Entry.StepTypeMask) then
      begin
        Binding := TScriptItem(Item.ScriptItem);
        ParentCode := nil;
        try
          ScriptItemContextStack.Add(Item);
          ScriptItemInfoContextStack.Add(nil);
          ScriptActionTypeStack.Add(Pointer(Ord(ActionType)));
          ScriptActionObject1Stack.Add(Object1);
          ScriptActionObject2Stack.Add(Object2);
          ScriptActionParamStack.Add(Pointer(Param));
          ScriptActionShipStack.Add(Ship);
          ScriptSnap(Snapshot);
          if (Binding <> nil) and (Binding.Script <> nil) then
          begin
            Binding.Script.PublishCurrentShip(Ship);
            ParentCode := CurrentScript.InitCode;
          end;
          RunScriptCode(Entry.SourceText, Entry.Code, ParentCode);
          ScriptUnSnap(Snapshot);
          Result := PtrInt(ScriptActionParamStack[ScriptActionParamStack.Count - 1]);
          ScriptActionTypeStack.Delete(ScriptActionTypeStack.Count - 1);
          ScriptActionObject1Stack.Delete(ScriptActionObject1Stack.Count - 1);
          ScriptActionObject2Stack.Delete(ScriptActionObject2Stack.Count - 1);
          ScriptActionParamStack.Delete(ScriptActionParamStack.Count - 1);
          ScriptActionShipStack.Delete(ScriptActionShipStack.Count - 1);
          ScriptItemInfoContextStack.Delete(ScriptItemInfoContextStack.Count - 1);
          ScriptItemContextStack.Delete(ScriptItemContextStack.Count - 1);
        except
          on E: Exception do
          begin
            AddGameExceptionContext(E, 'item action: ' + Item.GetDisplayName);
            if Item.ScriptItem <> nil then
              AddGameExceptionContext(E, 'script=' + TScriptItem(Item.ScriptItem).Name);
            raise;
          end;
        end;
      end;
end;

function RunCustomShipInfoActionCode(
    Info: PCustomShipInfo;
    ActionType: TScriptActionType;
    Ship: TShip;
    Object1, Object2: TObject;
    Param: PtrInt
): PtrInt;
var
  Config: TBlockParEC;
  Entry: TScriptCacheUnit;
  Snapshot: TScriptContextSnapshot;
begin
  Result := Param;
  Entry := TScriptCacheUnit(Info.ActionCode);
  if not Info.ActionCodeInitialized then
  begin
    Info.ActionCodeInitialized := True;
    Config := LanguageDataConfig.GetBlock('ShipInfo').GetBlock('AddInfo').GetBlock('CustomInfos').GetBlock(Info.TypeName);
    try
      Entry := GetCachedActionCode(CustomShipInfoScriptCache, Info.TypeName, Config);
    except
      on E: Exception do
      begin
        AddGameExceptionContext(E, 'custom ship action: type=' + Info.TypeName);
        AddScriptCallHistory(E);
        raise;
      end;
    end;
    Info.ActionCode := Entry;
  end;
  if Entry <> nil then
    if ActionType in Entry.ActionTypeMask then
      if (ActionType <> satOnStep) or (Param in Entry.StepTypeMask) then
      begin
        ScriptItemContextStack.Add(nil);
        ScriptItemInfoContextStack.Add(Info);
        ScriptActionTypeStack.Add(Pointer(Ord(ActionType)));
        ScriptActionObject1Stack.Add(Object1);
        ScriptActionObject2Stack.Add(Object2);
        ScriptActionParamStack.Add(Pointer(Param));
        ScriptActionShipStack.Add(Ship);
        try
          ScriptSnap(Snapshot);
          RunScriptCode(Entry.SourceText, Entry.Code, nil);
          ScriptUnSnap(Snapshot);
        except
          on E: Exception do
          begin
            AddGameExceptionContext(E, 'custom ship action: type=' + Info.TypeName);
            AddScriptCallHistory(E);
            raise;
          end;
        end;
        Result := PtrInt(ScriptActionParamStack[ScriptActionParamStack.Count - 1]);
        ScriptActionTypeStack.Delete(ScriptActionTypeStack.Count - 1);
        ScriptActionObject1Stack.Delete(ScriptActionObject1Stack.Count - 1);
        ScriptActionObject2Stack.Delete(ScriptActionObject2Stack.Count - 1);
        ScriptActionParamStack.Delete(ScriptActionParamStack.Count - 1);
        ScriptActionShipStack.Delete(ScriptActionShipStack.Count - 1);
        ScriptItemInfoContextStack.Delete(ScriptItemInfoContextStack.Count - 1);
        ScriptItemContextStack.Delete(ScriptItemContextStack.Count - 1);
      end;
end;

function TScriptItem.FormatDataText(Text, ColorTag: WideString): WideString;
begin
  Result := Text;
  ReplaceTextToken(Result, '<Data1>', WideString(IntToStr(Data[1])), ColorTag);
  ReplaceTextToken(Result, '<Data2>', WideString(IntToStr(Data[2])), ColorTag);
  ReplaceTextToken(Result, '<Data3>', WideString(IntToStr(Data[3])), ColorTag);
  ReplaceTextToken(Result, '<TextData1>', TextData1, ColorTag);
  ReplaceTextToken(Result, '<TextData2>', TextData2, ColorTag);
  ReplaceTextToken(Result, '<TextData3>', TextData3, ColorTag);
end;

function GetScriptContextDescription: WideString;
var
  Info: PCustomShipInfo;
  Item: TItem;
  Binding: TScriptItem;
begin
  if ScriptItemContextStack.Count > 0 then
  begin
    Info := ScriptItemInfoContextStack[ScriptItemInfoContextStack.Count - 1];
    if Info <> nil then
    begin
      Result := Info.TypeName;
      Exit;
    end;
    Item := ScriptItemContextStack[ScriptItemInfoContextStack.Count - 1];
    if Item <> nil then
    begin
      Binding := TScriptItem(Item.ScriptItem);
      if Binding <> nil then
      begin
        if Binding.Script <> nil then
          Result := Item.GetDisplayName + ' (' + Binding.Name + ', ' + Binding.Script.ScriptFileName + ')'
        else
          Result := Item.GetDisplayName + ' (' + Binding.Name + ', unknown script)';
      end
      else
        Result := Item.GetDisplayName;
      Exit;
    end;
    Result := 'unknown actcode';
  end;
  if CurrentScript <> nil then
  begin
    if CurrentScriptState <> nil then
      Result := CurrentScriptState.Name + ' (' + CurrentScript.ScriptFileName + ')'
    else
      Result := CurrentScript.ScriptFileName;
  end
  else if ScriptUseItem <> nil then
  begin
    Binding := TScriptItem(ScriptUseItem.ScriptItem);
    if Binding <> nil then
    begin
      if Binding.Script <> nil then
        Result := ScriptUseItem.GetDisplayName + ' (' + Binding.Name + ', ' + Binding.Script.ScriptFileName + ')'
      else
        Result := ScriptUseItem.GetDisplayName + ' (' + Binding.Name + ', unknown script)';
    end
    else
      Result := ScriptUseItem.GetDisplayName;
  end
  else
    Result := 'unknown source';
end;

end.
