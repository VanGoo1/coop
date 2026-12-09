unit Achievements;

{$I GameOptions.inc}

interface

uses
  EC_BlockPar,
  EC_Buf,
  WStringUtils;

type

  PointerToTAchievementData = ^TAchievementData;

  TAchievementData = record
    Name: PStartupWideString;
    Description: PStartupWideString;
    Achieved: Boolean;
    HasProgress: Boolean;
    Reserved0C: Integer;
    MaxValue: Integer;
    Value: Integer;
    IconPath: PStartupWideString;
    Date: Int64;
  end;

  PAchievementData = PointerToTAchievementData;

  TAchievementInfo = record
    Key: AnsiString;
    MaxValue: Integer;
  end;

  TAchievementDefinitionTable = array[0..82] of TAchievementInfo;

const

  AchievementDefinitionTable: TAchievementDefinitionTable = (
      (Key: 'NONE'; MaxValue: 0),
      (Key: 'AGENT'; MaxValue: 50),
      (Key: 'ARCHEOLOGY'; MaxValue: 30000),
      (Key: 'BLACKHEAD'; MaxValue: 200),
      (Key: 'BREZHNEV'; MaxValue: 0),
      (Key: 'BUMMER'; MaxValue: 0),
      (Key: 'CHAMPION'; MaxValue: 0),
      (Key: 'DOLGOZHID'; MaxValue: 0),
      (Key: 'HOLEMAN'; MaxValue: 500),
      (Key: 'ILL'; MaxValue: 0),
      (Key: 'KIBERMAN'; MaxValue: 0),
      (Key: 'MANYFACES'; MaxValue: 30),
      (Key: 'MONEY'; MaxValue: 0),
      (Key: 'NARKOMAN'; MaxValue: 0),
      (Key: 'OLDFAG'; MaxValue: 5000000),
      (Key: 'PEACELOVER'; MaxValue: 0),
      (Key: 'PIECECREATOR'; MaxValue: 0),
      (Key: 'PRISON'; MaxValue: 10),
      (Key: 'SHIELD'; MaxValue: 500),
      (Key: 'SPEED'; MaxValue: 0),
      (Key: 'SPRINTER'; MaxValue: 0),
      (Key: 'TERMINATOR'; MaxValue: 0),
      (Key: 'MASTER'; MaxValue: 0),
      (Key: 'POSTMAN'; MaxValue: 10),
      (Key: 'HULL'; MaxValue: 0),
      (Key: 'PIRATE'; MaxValue: 10),
      (Key: 'FRY'; MaxValue: 10),
      (Key: 'COALLITION'; MaxValue: 0),
      (Key: 'DEALER'; MaxValue: 5000000),
      (Key: 'JUMPER'; MaxValue: 500),
      (Key: 'DEFENDER'; MaxValue: 20),
      (Key: 'NEGOCIANT'; MaxValue: 15),
      (Key: 'HATER'; MaxValue: 0),
      (Key: 'CREDITOR'; MaxValue: 3),
      (Key: 'HOLEPEACE'; MaxValue: 0),
      (Key: 'SKILL'; MaxValue: 0),
      (Key: 'GUARD'; MaxValue: 30),
      (Key: 'SCIENCE'; MaxValue: 0),
      (Key: 'IRONMAN'; MaxValue: 40),
      (Key: 'BOMBER'; MaxValue: 0),
      (Key: 'ROCKET'; MaxValue: 150),
      (Key: 'CONTRABAND'; MaxValue: 200),
      (Key: 'ASTEROID'; MaxValue: 100),
      (Key: 'QUEST'; MaxValue: 30),
      (Key: 'KELLERRESEARCH'; MaxValue: 0),
      (Key: 'KELLERDESTROY'; MaxValue: 0),
      (Key: 'BLAZERPROGRAM'; MaxValue: 0),
      (Key: 'BLAZERPIECE'; MaxValue: 0),
      (Key: 'TERRONSTAR'; MaxValue: 0),
      (Key: 'TERRONBATTLE'; MaxValue: 0),
      (Key: 'PIRATESYSTEMS'; MaxValue: 0),
      (Key: 'NODES'; MaxValue: 0),
      (Key: 'RATING'; MaxValue: 0),
      (Key: 'RUINS'; MaxValue: 20),
      (Key: 'PIRATEWIN'; MaxValue: 0),
      (Key: 'BEST'; MaxValue: 0),
      (Key: 'COMMANDOR'; MaxValue: 0),
      (Key: 'BARON'; MaxValue: 0),
      (Key: 'GIRLSQUEST'; MaxValue: 0),
      (Key: 'GIRLSHIRE'; MaxValue: 0),
      (Key: 'SHU'; MaxValue: 0),
      (Key: 'SIDECHANGER'; MaxValue: 15),
      (Key: 'ENERGY'; MaxValue: 250),
      (Key: 'SCRATCHDAMAGE'; MaxValue: 0),
      (Key: 'SPLINTER'; MaxValue: 200),
      (Key: 'EXPLORER'; MaxValue: 100),
      (Key: 'TRANCLUCATORS'; MaxValue: 0),
      (Key: 'SUNFUEL'; MaxValue: 0),
      (Key: 'TERRORIST'; MaxValue: 30),
      (Key: 'COUNTERTERRORIST'; MaxValue: 30),
      (Key: 'BLUEKILLS'; MaxValue: 500),
      (Key: 'GREENKILLS'; MaxValue: 500),
      (Key: 'REDKILLS'; MaxValue: 500),
      (Key: 'BERTORSLAYER'; MaxValue: 50),
      (Key: 'MAPBUILDER'; MaxValue: 0),
      (Key: 'HACKER'; MaxValue: 100),
      (Key: 'DELIVERY'; MaxValue: 50),
      (Key: 'INVESTOR'; MaxValue: 0),
      (Key: 'INSURANCE'; MaxValue: 0),
      (Key: 'PRISONBAIL'; MaxValue: 30),
      (Key: 'ROBBER'; MaxValue: 100),
      (Key: 'WARRIORKILLS'; MaxValue: 100),
      (Key: 'DRAIN'; MaxValue: 10000)
  );

type

  TAchievementStats = class;

  // A TPlayer (aPlayer uses this unit).
  TPlayerRef = TObject;

  TAchievementStats = class(TObject)
    AsteroidsDestroyed: Integer;
    EnemiesDestroyedByStarHeat: Integer;
    SystemsDefended: Integer;
    SystemsCapturedForPirates: Integer;
    CompletedResearchPrograms: Byte;
    SuccessfulDominatorHacks: Integer;
    PrisonersBailedOut: Integer;
    DrainedHullPoints: Integer;
    StarFuelCollected: Cardinal;
    StarFuelTankId: Cardinal;
    UninhabitedPlanetsVisited: Integer;
    // Co-op (checklist p6-ratings): the human (TPlayer) these stats are of; its checks count for it.
    Owner: TObject;
    constructor Create;
    function Human: TPlayerRef;
    destructor Destroy; override;
    procedure LoadFromBuffer(Buffer: TBufEC);
    procedure SaveToBuffer(Buffer: TBufEC);
    procedure CheckBomberAchievement(KillsThisTurn: Integer);
    procedure CheckAllAwardsAchievement;
    procedure CheckNoQuestVictoryAchievement;
    procedure CheckChampionVictoryAchievement(Score: Integer);
    procedure CheckNoLoadVictoryAchievement;
    procedure CheckNoShotsArcadeVictoryAchievement;
    procedure CheckMoneyAchievement;
    procedure CheckMasterAchievement;
    procedure CheckNodesAchievement;
    procedure CheckLongGameVictoryAchievement(Score: Integer; FinishedTurn: Integer);
    procedure CheckPacifistVictoryAchievement;
    procedure CheckAllPirateSystemsAchievement;
    procedure CheckFirstPlaceRatingAchievement;
    procedure CheckAllSkillsAchievement;
    procedure CheckSpeedAchievement;
    procedure CheckFastVictoryAchievement;
    procedure CheckScienceAchievement;
    procedure CheckBaronAchievement;
    procedure CheckCommanderAchievement;
    procedure CheckHaterAchievement;
    procedure CheckBestEquipmentAchievement;
    procedure CheckAllDiseasesAchievement;
    procedure CheckAllDrugsAchievement;
    procedure CheckScratchDamageAchievement(HitsReceived: Integer);
    procedure CheckStarFuelAchievement;
    procedure CheckMapBuilderAchievement;
    procedure CheckInvestorAchievement(Amount: Integer);
    procedure CheckTranclucatorFleetAchievement;
  end;

var

  AchievementDefinitions: TBlockParEC = nil;

function GetCurrentAchievementProgress(Key: WideString; StoredValue: Integer): Integer;

procedure InitializeAchievementDefinitions;

function GetAvailableAchievementCount: Integer;

// Co-op host: set while it repeats a client's command (CoopCommands); the achievements go to
// the client's own profile, not to this one.
var
  LocalAchievementsSuspended: Boolean = False;

// Co-op (checklist p6-ratings): an achievement belongs to the human whose deed it is. Where it goes:
const
  arLocal = 0;    // this machine's profile (single play, hot-seat, a network copy's own human)
  arRemote = 1;   // the human plays on another machine: the host sends it there
  arNowhere = 2;  // a network client: another human's machine counts it
  aoUnlock = 0;
  aoAdd = 1;
  aoSet = 2;

var
  // CoopSession sets both for a network game; nil means arLocal for every human. AchievementSend
  // may be called on the day's thread.
  AchievementRoute: function(Human: TObject): Integer = nil;
  AchievementSend: procedure(Human: TObject; Op: Byte; const Key: WideString; Value: Integer) = nil;

// For the active player (GetPlayer), as the original did.
function TryUnlockAchievement(Key: WideString): Boolean;

function TryAddAchievementProgress(Key: WideString; Amount: Integer): Boolean;

function TrySetAchievementProgress(Key: WideString; Value: Integer): Boolean;

// For Human (a TPlayer): nothing for an AI ship; nil counts as the original did with no player.
function TryUnlockAchievementFor(Human: TObject; Key: WideString): Boolean;

function TryAddAchievementProgressFor(Human: TObject; Key: WideString; Amount: Integer): Boolean;

function TrySetAchievementProgressFor(Human: TObject; Key: WideString; Value: Integer): Boolean;

// A galaxy-wide deed (the shared war): for every human of the galaxy.
procedure TryUnlockAchievementForEveryHuman(Key: WideString);

// Co-op client: the host sent an achievement of this copy's human (aoUnlock, aoAdd, aoSet with
// Value), counted in the local profile. The host checked it may be counted; no galaxy needed.
function ApplyAchievementFromHost(Op: Byte; const Key: WideString; Value: Integer): Boolean;

function GetAchievementData(Key: WideString): PAchievementData;

function CreateAchievementData: PAchievementData;

procedure FreeAchievementData(Data: PAchievementData);

implementation

uses
  aRanger,
  aShip,
  aTranclucator,
  SysUtils,
  Math,
  LocalAchievements,
  GlobalsV,
  aPlayer,
  aGalaxy,
  aPlanet,
  aGalaxyStruct,
  GR_Main;

function GetCurrentAchievementProgress(Key: WideString; StoredValue: Integer): Integer;
var
  Stats: TAchievementStats;
begin
  Result := 0;
  if (Galaxy <> nil) and not Galaxy.Destroying and (GetPlayer <> nil) then
  begin
    Stats := GetPlayer.AchievementStats;
    if Key = 'ASTEROID' then
      Result := Stats.AsteroidsDestroyed
    else if Key = 'FRY' then
      Result := Stats.EnemiesDestroyedByStarHeat
    else if Key = 'DEFENDER' then
      Result := Stats.SystemsDefended
    else if Key = 'PIRATE' then
      Result := Stats.SystemsCapturedForPirates
    else if Key = 'SCIENCE' then
      Result := Stats.CompletedResearchPrograms
    else if Key = 'HACKER' then
      Result := Stats.SuccessfulDominatorHacks
    else if Key = 'PRISONBAIL' then
      Result := Stats.PrisonersBailedOut
    else if Key = 'DRAIN' then
      Result := Stats.DrainedHullPoints
    else if Key = 'BERTORSLAYER' then
      Result := GetPlayer.DominatorKillsByType[ktBertor]
    else if Key = 'SIDECHANGER' then
      Result := GetPlayer.SideChangeCount;
    if Result = StoredValue then
      Result := 0;
  end;
end;

constructor TAchievementStats.Create;
begin
  inherited Create;
  AsteroidsDestroyed := 0;
  EnemiesDestroyedByStarHeat := 0;
  SystemsDefended := 0;
  SystemsCapturedForPirates := 0;
  CompletedResearchPrograms := 0;
  SuccessfulDominatorHacks := 0;
  PrisonersBailedOut := 0;
  DrainedHullPoints := 0;
  StarFuelCollected := 0;
  StarFuelTankId := 0;
  UninhabitedPlanetsVisited := 0;
end;

function TAchievementStats.Human: TPlayerRef;
begin
  if Owner <> nil then
    Result := Owner
  else
    Result := GetPlayer;
end;

destructor TAchievementStats.Destroy;
begin
  inherited Destroy;
end;

procedure TAchievementStats.LoadFromBuffer(Buffer: TBufEC);
begin
  if LoadedSaveVersion >= 99 then
  begin
    AsteroidsDestroyed := Buffer.GetUInt32;
    EnemiesDestroyedByStarHeat := Buffer.GetUInt32;
    SystemsDefended := Buffer.GetUInt32;
    SystemsCapturedForPirates := Buffer.GetUInt32;
    CompletedResearchPrograms := Buffer.GetByte;
    SuccessfulDominatorHacks := Buffer.GetUInt32;
    PrisonersBailedOut := Buffer.GetUInt32;
    DrainedHullPoints := Buffer.GetUInt32;
    StarFuelCollected := Buffer.GetUInt32;
    StarFuelTankId := Buffer.GetUInt32;
    UninhabitedPlanetsVisited := Buffer.GetUInt32;
  end
  else
  begin
    AsteroidsDestroyed := Buffer.GetUInt32;
    Buffer.GetUInt32;
    Buffer.GetUInt32;
    Buffer.GetUInt32;
    EnemiesDestroyedByStarHeat := Buffer.GetUInt32;
    Buffer.GetUInt32;
    Buffer.GetUInt32;
    SystemsDefended := Buffer.GetUInt32;
    SystemsCapturedForPirates := Buffer.GetUInt32;
    CompletedResearchPrograms := Buffer.GetByte;
    Buffer.GetUInt32;
    Buffer.GetUInt32;
    Buffer.GetUInt32;
    SuccessfulDominatorHacks := 0;
    PrisonersBailedOut := 0;
    DrainedHullPoints := 0;
    StarFuelCollected := 0;
    StarFuelTankId := 0;
    UninhabitedPlanetsVisited := 0;
  end;
end;

procedure TAchievementStats.SaveToBuffer(Buffer: TBufEC);
begin
  Buffer.AddDWord(AsteroidsDestroyed);
  Buffer.AddDWord(EnemiesDestroyedByStarHeat);
  Buffer.AddDWord(SystemsDefended);
  Buffer.AddDWord(SystemsCapturedForPirates);
  Buffer.AddAnsiChar(AnsiChar(CompletedResearchPrograms));
  Buffer.AddDWord(SuccessfulDominatorHacks);
  Buffer.AddDWord(PrisonersBailedOut);
  Buffer.AddDWord(DrainedHullPoints);
  Buffer.AddDWord(StarFuelCollected);
  Buffer.AddDWord(StarFuelTankId);
  Buffer.AddDWord(UninhabitedPlanetsVisited);
end;

procedure TAchievementStats.CheckBomberAchievement(KillsThisTurn: Integer);
begin
  if Human = nil then
    Exit;
  if Galaxy = nil then
    Exit;
  if KillsThisTurn >= 5 then
    TryUnlockAchievementFor(Human, 'BOMBER');
end;

procedure TAchievementStats.CheckAllAwardsAchievement;
var
  I, LastAward: Integer;
  AllPresent: Boolean;
  AwardId: Byte;
  Present: array[Byte] of Boolean;
begin
  { Native argument order is reversed: count zero leaves this buffer uninitialized. }
  FillChar(Present, 0, SizeOf(Present));
  LastAward := StrToInt(LookupLocalizedTextByKey('Reward.Count')) - 1;
  AllPresent := True;
  if (Human <> nil) and (TPlayer(Human).AwardIds <> nil) then
  begin
    for I := 0 to TPlayer(Human).AwardIds.Count - 1 do
    begin
      AwardId := Byte(TPlayer(Human).AwardIds[I]);
      Present[AwardId] := True;
    end;
    for I := 0 to LastAward do
      AllPresent := AllPresent and Present[I];
    if AllPresent then
      TryUnlockAchievementFor(Human, 'BREZHNEV');
  end;
end;

procedure TAchievementStats.CheckNoQuestVictoryAchievement;
var
  I: Integer;
  Quest: PPlayerOldQuest;
begin
  if Human <> nil then
    if TPlayer(Human).OldQuests <> nil then
      for I := 0 to TPlayer(Human).OldQuests.Count - 1 do
      begin
        Quest := TPlayer(Human).OldQuests[I];
        if Quest.Successful then
          Exit;
      end;
  TryUnlockAchievementFor(Human, 'BUMMER');
end;

procedure TAchievementStats.CheckChampionVictoryAchievement(Score: Integer);
begin
  if (Human <> nil) and (Galaxy <> nil) and (Score >= 50000) then
    TryUnlockAchievementFor(Human, 'CHAMPION');
end;

procedure TAchievementStats.CheckNoLoadVictoryAchievement;
begin
  if (Galaxy <> nil) and (Galaxy.LoadCount = 0) then
    TryUnlockAchievementFor(Human, 'KIBERMAN');
end;

procedure TAchievementStats.CheckNoShotsArcadeVictoryAchievement;
begin
  if (Human <> nil) and (Galaxy <> nil) then
    TryUnlockAchievementFor(Human, 'HOLEPEACE');
end;

procedure TAchievementStats.CheckMoneyAchievement;
begin
  if (Human <> nil) and (Galaxy <> nil) and (TPlayer(Human).Money >= 10000000) then
    TryUnlockAchievementFor(Human, 'MONEY');
end;

procedure TAchievementStats.CheckMasterAchievement;
begin
  if (Human <> nil) and (Galaxy <> nil) and (TPlayer(Human).CountWingmen >= 6) then
    TryUnlockAchievementFor(Human, 'MASTER');
end;

procedure TAchievementStats.CheckNodesAchievement;
begin
  if (Human <> nil) and (Galaxy <> nil) and (TPlayer(Human).BaseNodes >= 25000) then
    TryUnlockAchievementFor(Human, 'NODES');
end;

procedure TAchievementStats.CheckLongGameVictoryAchievement(Score, FinishedTurn: Integer);
begin
  if (Human <> nil) and (Score >= 20000) and (FinishedTurn >= 36800) then
    TryUnlockAchievementFor(Human, 'DOLGOZHID');
end;

procedure TAchievementStats.CheckPacifistVictoryAchievement;
begin
  if (Human <> nil) and (Galaxy <> nil) and (TPlayer(Human).TotalShipKillCount = 0) then
    TryUnlockAchievementFor(Human, 'PEACELOVER');
end;

procedure TAchievementStats.CheckAllPirateSystemsAchievement;
var
  Index: Integer;
  Star: TStar;
  AllPirateSystems: Boolean;
begin
  AllPirateSystems := True;
  for Index := 0 to Galaxy.Stars.Count - 1 do
  begin
    Star := Galaxy.Stars[Index];
    if Star.ControlFaction <> sfPirates then
    begin
      AllPirateSystems := False;
      Break;
    end;
  end;
  if AllPirateSystems then
    TryUnlockAchievementFor(Human, 'PIRATESYSTEMS');
end;

procedure TAchievementStats.CheckFirstPlaceRatingAchievement;
begin
  if (Human <> nil) and (Galaxy <> nil) and (Galaxy.CurrentTurn >= GalaxyWarmupTurns) and (TPlayer(Human).PlaceInRating = 1) then
    TryUnlockAchievementFor(Human, 'RATING');
end;

procedure TAchievementStats.CheckAllSkillsAchievement;
var
  Skill: TPilotSkill;
  Complete: Boolean;
begin
  Complete := True;
  if (Human <> nil) and (Galaxy <> nil) then
  begin
    for Skill := Low(TPilotSkill) to High(TPilotSkill) do
      if TPlayer(Human).GetBaseSkillLevel(Skill) < High(TPilotSkillLevel) then
        Complete := False;
    if Complete then
      TryUnlockAchievementFor(Human, 'SKILL');
  end;
end;

procedure TAchievementStats.CheckSpeedAchievement;
begin
  if (Human <> nil) and (Galaxy <> nil) and (TPlayer(Human).CalculateSpeed >= 2300) then
    TryUnlockAchievementFor(Human, 'SPEED');
end;

procedure TAchievementStats.CheckFastVictoryAchievement;
var
  Elapsed: Integer;
begin
  if Galaxy <> nil then
  begin
    Elapsed := Galaxy.CurrentTurn - GalaxyWarmupTurns;
    if Elapsed / 365.0 < 7.0 then
      TryUnlockAchievementFor(Human, 'SPRINTER');
  end;
end;

procedure TAchievementStats.CheckScienceAchievement;
begin
  if (Human <> nil) and (Galaxy <> nil) and (CompletedResearchPrograms >= 3) then
    TryUnlockAchievementFor(Human, 'SCIENCE');
end;

procedure TAchievementStats.CheckBaronAchievement;
begin
  if (Human <> nil) and (Galaxy <> nil) and (TPlayer(Human).PirateRank = High(TShipRank)) then
    TryUnlockAchievementFor(Human, 'BARON');
end;

procedure TAchievementStats.CheckCommanderAchievement;
begin
  if (Human <> nil) and (Galaxy <> nil) and (TPlayer(Human).Rank = High(TShipRank)) then
    TryUnlockAchievementFor(Human, 'COMMANDOR');
end;

procedure TAchievementStats.CheckHaterAchievement;
var
  I, J, Count: Integer;
  Star: TStar;
  Planet: TPlanet;
begin
  Count := 0;
  if (Human = nil) or (Galaxy = nil) then
    Exit;
  for I := 0 to Galaxy.Stars.Count - 1 do
  begin
    Star := Galaxy.Stars[I];
    if Star.ControlFaction = sfCoalition then
      for J := 0 to Star.Planets.Count - 1 do
      begin
        Planet := Star.Planets[J];
        if Planet.OwnerId <> oiUninhabited then
        begin
          Inc(Count);
          if Planet.GetRelationLevelToShip(TPlayer(Human)) > rlHostile then
            Exit;
        end;
      end;
  end;
  if Count > 0 then
    TryUnlockAchievementFor(Human, 'HATER');
end;

procedure TAchievementStats.CheckBestEquipmentAchievement;
var
  I: Integer;
begin
  if (Human = nil) or (Galaxy = nil) then
    Exit;
  if TPlayer(Human).GetHull.HasStandardStats then
    Exit;
  if (TPlayer(Human).GetFuelTanks = nil) or TPlayer(Human).GetFuelTanks.HasStandardStats then
    Exit;
  if (TPlayer(Human).GetEngine = nil) or TPlayer(Human).GetEngine.HasStandardStats then
    Exit;
  if (TPlayer(Human).GetRadar = nil) or TPlayer(Human).GetRadar.HasStandardStats then
    Exit;
  if (TPlayer(Human).GetScanner = nil) or TPlayer(Human).GetScanner.HasStandardStats then
    Exit;
  if (TPlayer(Human).GetRepairRobot = nil) or TPlayer(Human).GetRepairRobot.HasStandardStats then
    Exit;
  if (TPlayer(Human).GetCargoHook = nil) or TPlayer(Human).GetCargoHook.HasStandardStats then
    Exit;
  if (TPlayer(Human).GetDefGenerator = nil) or TPlayer(Human).GetDefGenerator.HasStandardStats then
    Exit;
  if TPlayer(Human).CountEquippedWeapons < 5 then
    Exit;
  for I := Low(TPlayer(Human).Weapons) to High(TPlayer(Human).Weapons) do
    if TPlayer(Human).Weapons[I].HasStandardStats then
      Exit;
  TryUnlockAchievementFor(Human, 'BEST');
end;

procedure TAchievementStats.CheckAllDiseasesAchievement;
var
  I: TCaptainHealthEffect;
begin
  if (Human <> nil) and (Galaxy <> nil) then
  begin
    for I := Low(TCaptainDisease) to High(TCaptainDisease) do
      if TPlayer(Human).CaptainHealth[I].ApplicationCount = 0 then
        Exit;
    TryUnlockAchievementFor(Human, 'ILL');
  end;
end;

procedure TAchievementStats.CheckAllDrugsAchievement;
var
  I: TCaptainHealthEffect;
begin
  if (Human <> nil) and (Galaxy <> nil) then
  begin
    for I := Low(TCaptainStimulant) to High(TCaptainStimulant) do
      if TPlayer(Human).CaptainHealth[I].ApplicationCount = 0 then
        Exit;
    TryUnlockAchievementFor(Human, 'NARKOMAN');
  end;
end;

procedure TAchievementStats.CheckScratchDamageAchievement(HitsReceived: Integer);
begin
  if (Human <> nil) and (Galaxy <> nil) and (HitsReceived >= 20) then
    TryUnlockAchievementFor(Human, 'SCRATCHDAMAGE');
end;

procedure TAchievementStats.CheckStarFuelAchievement;
begin
  if (Human <> nil) and (Galaxy <> nil) and (StarFuelCollected >= 40) then
    TryUnlockAchievementFor(Human, 'SUNFUEL');
end;

procedure TAchievementStats.CheckMapBuilderAchievement;
var
  I: Integer;
  Constellation: TConstellation;
  Year, Month, Day: Word;
begin
  if (Human <> nil) and (Galaxy <> nil) then
  begin
    DecodeDate(GameTurnToDateTime(Galaxy.CurrentTurn - GalaxyWarmupTurns), Year, Month, Day);
    if Year > 3304 then
      Exit;
    if (Year = 3304) and ((Month > 1) or (Day > 1)) then
      Exit;
    for I := 0 to Galaxy.Constellations.Count - 1 do
    begin
      Constellation := Galaxy.Constellations[I];
      if (not Constellation.Visible) and (Constellation.Id <> 20) then
        Exit;
    end;
    TryUnlockAchievementFor(Human, 'MAPBUILDER');
  end;
end;

procedure TAchievementStats.CheckInvestorAchievement(Amount: Integer);
begin
  if (Human <> nil) and (Galaxy <> nil) and (Amount >= 300000) then
    TryUnlockAchievementFor(Human, 'INVESTOR');
end;

procedure TAchievementStats.CheckTranclucatorFleetAchievement;
var
  I, Count: Integer;
  Ship: TShip;
  Star: TStar;
begin
  if Human = nil then
    Exit;
  if Galaxy = nil then
    Exit;
  Count := 0;
  Star := TPlayer(Human).CurrentStar;
  for I := 0 to Star.Ships.Count - 1 do
  begin
    Ship := Star.Ships[I];
    if Ship.InNormalSpace and not Ship.IsHullDestroyed and (Ship is TTranclucator) and ((Ship as TTranclucator).OwnerShip = Human) then
      Inc(Count);
  end;
  if Count >= 10 then
    TryUnlockAchievementFor(Human, 'TRANCLUCATORS');
end;

procedure InitializeAchievementDefinitions;
var
  Index: Integer;
  Block: TBlockParEC;
begin
  AchievementDefinitions := TBlockParEC.Create;
  // Entry zero is the native NONE sentinel and is not registered.
  for Index := 1 to High(AchievementDefinitionTable) do
  begin
    Block := AchievementDefinitions.AddChildBlock(WideString(AchievementDefinitionTable[Index].Key));
    Block.AddParam('Id', WideString(AchievementDefinitionTable[Index].Key));
    Block.AddParam('Num', WideString(IntToStr(Index - 1)));
    Block.AddParam('MaxValue', WideString(IntToStr(AchievementDefinitionTable[Index].MaxValue)));
    Block.AddParam('Value', '0');
    Block.AddParam('Achieved', 'No');
    Block.AddParam('Date', '0');
  end;
end;

function GetAvailableAchievementCount: Integer;
begin
  Result := High(AchievementDefinitionTable);
end;

// Where Human's achievement goes; False when it goes nowhere or was awarded to Human in this
// game already (the save's list).
function AchievementTarget(Human: TObject; const Key: WideString; out Player: TPlayer; out Route: Integer): Boolean;
begin
  Result := False;
  Player := nil;
  Route := arLocal;
  if (Galaxy = nil) or LocalAchievementsSuspended then
    Exit;
  if not Galaxy.CanRecordAchievements then
    Exit;
  if Human <> nil then
  begin
    // An AI ship's deed is nobody's achievement.
    if not IsHumanPlayer(Human) then
      Exit;
    Player := TPlayer(Human);
    if Player.AwardedAchievementKeys.CountBlocks(Key) > 0 then
      Exit;
    if Assigned(AchievementRoute) then
      Route := AchievementRoute(Human);
    if Route = arNowhere then
      Exit;
  end;
  if GetAvailableAchievementCount <= 0 then
    Exit;
  Result := AchievementDefinitions.FindBlock(Key) <> nil;
end;

function TryUnlockAchievementFor(Human: TObject; Key: WideString): Boolean;
var
  Player: TPlayer;
  Route: Integer;
begin
  Result := False;
  if not AchievementTarget(Human, Key, Player, Route) then
    Exit;
  if Route = arRemote then
  begin
    // The human's machine unlocks it; the save remembers it was sent.
    if Assigned(AchievementSend) then
      AchievementSend(Player, aoUnlock, Key, 0);
    Player.AwardedAchievementKeys.AddChildBlock(Key);
    Exit(True);
  end;
  Result := UnlockLocalAchievement(AchievementDefinitions.FindBlock(Key));
  if Result and (Player <> nil) then
    Player.AwardedAchievementKeys.AddChildBlock(Key);
end;

// Notes in Player's save that the local profile completed Key.
procedure NoteLocalAchievement(Player: TPlayer; const Key: WideString);
var
  Data: PAchievementData;
begin
  Data := GetAchievementData(Key);
  if (Player <> nil) and Data.Achieved then
    Player.AwardedAchievementKeys.AddChildBlock(Key);
  FreeAchievementData(Data);
end;

function TryAddAchievementProgressFor(Human: TObject; Key: WideString; Amount: Integer): Boolean;
var
  Data: PAchievementData;
  Increment: Integer;
  Player: TPlayer;
  Route: Integer;
begin
  Result := False;
  if not AchievementTarget(Human, Key, Player, Route) then
    Exit;
  if Route = arRemote then
  begin
    if Assigned(AchievementSend) then
      AchievementSend(Player, aoAdd, Key, Amount);
    Exit(True);
  end;
  Data := GetAchievementData(Key);
  if Amount + Data.Value <= Data.MaxValue then
    Increment := Amount
  else
    Increment := Data.MaxValue - Data.Value;
  FreeAchievementData(Data);
  Result := IncreaseLocalAchievementProgress(AchievementDefinitions.FindBlock(Key), Increment);
  NoteLocalAchievement(Player, Key);
end;

function TrySetAchievementProgressFor(Human: TObject; Key: WideString; Value: Integer): Boolean;
var
  Data: PAchievementData;
  Increment: Integer;
  Player: TPlayer;
  Route: Integer;
begin
  Result := False;
  if not AchievementTarget(Human, Key, Player, Route) then
    Exit;
  if Route = arRemote then
  begin
    if Assigned(AchievementSend) then
      AchievementSend(Player, aoSet, Key, Value);
    Exit(True);
  end;
  Data := GetAchievementData(Key);
  if (Value > Data.Value) and (Value <= Data.MaxValue) then
    Increment := Value - Data.Value
  else if Value > Data.MaxValue then
    Increment := Data.MaxValue - Data.Value
  else
  begin
    FreeAchievementData(Data);
    Exit;
  end;
  FreeAchievementData(Data);
  Result := IncreaseLocalAchievementProgress(AchievementDefinitions.FindBlock(Key), Increment);
  NoteLocalAchievement(Player, Key);
end;

function TryUnlockAchievement(Key: WideString): Boolean;
begin
  Result := TryUnlockAchievementFor(GetPlayer, Key);
end;

function TryAddAchievementProgress(Key: WideString; Amount: Integer): Boolean;
begin
  Result := TryAddAchievementProgressFor(GetPlayer, Key, Amount);
end;

function TrySetAchievementProgress(Key: WideString; Value: Integer): Boolean;
begin
  Result := TrySetAchievementProgressFor(GetPlayer, Key, Value);
end;

procedure TryUnlockAchievementForEveryHuman(Key: WideString);
var
  I: Integer;
begin
  if Galaxy = nil then
    Exit;
  for I := 0 to Galaxy.HumanPlayers.Count - 1 do
    TryUnlockAchievementFor(TObject(Galaxy.HumanPlayers[I]), Key);
end;

function ApplyAchievementFromHost(Op: Byte; const Key: WideString; Value: Integer): Boolean;
var
  Block: TBlockParEC;
  Data: PAchievementData;
  Increment: Integer;
begin
  Result := False;
  Block := AchievementDefinitions.FindBlock(Key);
  if Block = nil then
    Exit;
  if Op = aoUnlock then
    Exit(UnlockLocalAchievement(Block));
  Data := GetAchievementData(Key);
  if Op = aoAdd then
    Increment := Min(Value, Data.MaxValue - Data.Value)
  else
    Increment := Min(Value, Data.MaxValue) - Data.Value;
  FreeAchievementData(Data);
  if Increment > 0 then
    Result := IncreaseLocalAchievementProgress(Block, Increment);
end;

function GetAchievementData(Key: WideString): PAchievementData;
var
  Block: TBlockParEC;
begin
  Result := nil;
  Block := AchievementDefinitions.FindBlock(Key);
  if Block <> nil then
  begin
    Result := CreateAchievementData;
    GetLocalAchievementData(Key, Result);
  end;
end;

function CreateAchievementData: PAchievementData;
begin
  New(Result);
  Result.Name := AllocateStartupWideString(0);
  Result.Description := AllocateStartupWideString(0);
  Result.Achieved := False;
  Result.HasProgress := False;
  Result.Reserved0C := 0;
  Result.MaxValue := 0;
  Result.Value := 0;
  Result.IconPath := AllocateStartupWideString(0);
  Result.Date := 0;
end;

procedure FreeAchievementData(Data: PAchievementData);
begin
  if Data <> nil then
  begin
    FreeStartupWideString(Data.Name);
    FreeStartupWideString(Data.Description);
    FreeStartupWideString(Data.IconPath);
    Dispose(Data);
  end;
end;

end.
