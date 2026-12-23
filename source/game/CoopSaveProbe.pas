unit CoopSaveProbe;

{$I GameOptions.inc}

interface

function CoopSaveProbeRequested: Boolean;
procedure RunCoopSaveProbe;

implementation

uses
  Classes, SysUtils, Math, GameSystem, GameDiagnostics, GR_Main, Globals, GlobalsV,
  CrcUnit, EC_Buf, aCalc, aConst, aGalaxy, aGalaxyEvent, aGalaxyStruct, aPlanet, aPlayer, aRanger, aSaveLoad, aShip, aNormalShip, aKling, aMyFunction, EC_Struct, ThreadCalc, fGameSettings, fIntroduction, aEFilm, CoopFilms;

function CoopSaveProbeRequested: Boolean;
var
  I: Integer;
begin
  for I := 1 to ParamCount do
    if GameArgument(I) = '--coop-save-probe' then
      Exit(True);
  Result := False;
end;

procedure WaitForFile(const Path: string);
var
  Started: QWord;
begin
  Started := GetTickCount64;
  while not FileExists(Path) do
  begin
    if GetTickCount64 - Started > 120000 then
      raise Exception.Create('Timed out waiting for ' + Path);
    Sleep(10);
  end;
  // The file can be there while the host still writes or a scanner holds it: wait until it
  // opens without other writers ("Cannot open file" otherwise, seen in step C runs).
  Started := GetTickCount64;
  repeat
    try
      TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite).Free;
      Exit;
    except
      on EFOpenError do
        if GetTickCount64 - Started > 10000 then
          raise;
    end;
    Sleep(20);
  until False;
end;

procedure GenerateCampaign;
var
  I: Integer;
begin
  CurrentScreenId := screenIntroduction;
  NewGameGenerationThread := TThreadCreateNewGame.Create('generation');
  try
    with NewGameGenerationThread do
    begin
      PlayerName := 'CoopProbe';
      PlayerRace := oiHuman;
      CharacterPreset := 3;
      for I := Low(DifficultyLevels) to High(DifficultyLevels) do
        DifficultyLevels[I] := 1;
      StartingItemTypes[0] := 43;
      StartingItemTypes[1] := 44;
      StartingSkills[0] := psAccuracy;
      StartingSkills[1] := psTrading;
      Start;
      WaitForIdle(High(Cardinal));
    end;
  finally
    FreeAndNil(NewGameGenerationThread);
  end;
  if (NewGameGenerationStage <> 8) or (GetPlayer = nil) then
    raise Exception.Create('New game did not finish generating');
  if GetPlayer.DockedTo <> nil then
    CurrentScreenId := screenRuinsTalk
  else
    CurrentScreenId := screenPlanet;
end;

function StateFields: string;
var
  I: Integer;
  PlanetMoney: Int64;
begin
  PlanetMoney := 0;
  for I := 0 to Galaxy.Planets.Count - 1 do
    Inc(PlanetMoney, TPlanet(Galaxy.Planets[I]).Money);
  Result := Format('%d,%d,%d,%d,%d,%d,%d,%d,%d',
      [Galaxy.CurrentTurn, Galaxy.GenerationSeed, GetPlayer.Id, GetPlayer.Money,
       GetPlayer.CurrentStar.Id, Galaxy.Stars.Count, Galaxy.Planets.Count, Galaxy.Rangers.Count, PlanetMoney]);
end;

// Before a planetary battle the game hides the live galaxy and used to XOR-mask it
// (TGalaxy.ObfuscateProtectedState, called from SaveGameToMemorySnapshot). That routine
// needs the UI loop, so call the masking step directly and check that the state stays
// readable (checklist p0-xor).
procedure CheckProtectedStateNotMasked;
var
  Before: string;
  Turn: Integer;
begin
  Before := StateFields;
  Turn := Galaxy.CurrentTurn;
  Galaxy.ObfuscateProtectedState;
  try
    // Masking also scrambles object pointers, so test a plain number before
    // StateFields follows any pointer.
    if Galaxy.CurrentTurn <> Turn then
      raise Exception.Create('ObfuscateProtectedState still masks the galaxy');
    if StateFields <> Before then
      raise Exception.Create('ObfuscateProtectedState still masks the galaxy: ' + Before + ' -> ' + StateFields);
  finally
    Galaxy.RestoreProtectedState;
  end;
  if StateFields <> Before then
    raise Exception.Create('RestoreProtectedState changed the state');
  GR_Main.CCInterface.SetTamperDetected(True);
  if GR_Main.CCInterface.GetTamperDetected then
    raise Exception.Create('The tamper flag can still disqualify a game');
  LogGameMessage(gllInfo, 'probe', 'Protected state is not masked; tamper flag stays off');
end;

// Checklist p1-index / p1-ishuman: the galaxy keeps its humans in HumanPlayers. A
// single-player galaxy, new or loaded, has exactly the local player there, and it is
// one of Galaxy.Rangers (the original kept it as an index into that list).
procedure CheckHumanPlayers(const Context: string; Expected: Integer = 1);
var
  I, Humans: Integer;
  Other: TObject;
begin
  if (Galaxy.HumanPlayers.Count <> Expected) or (Galaxy.HumanPlayers[0] <> Pointer(GetPlayer)) then
    raise Exception.CreateFmt('%s: expected %d humans with the local player first, found %d',
        [Context, Expected, Galaxy.HumanPlayers.Count]);
  if not IsHumanPlayer(GetPlayer) or IsHumanPlayer(nil) then
    raise Exception.Create(Context + ': IsHumanPlayer is wrong for the local player or nil');
  Humans := 0;
  Other := nil;
  for I := 0 to Galaxy.Rangers.Count - 1 do
    if IsHumanPlayer(TObject(Galaxy.Rangers[I])) then
      Inc(Humans)
    else if Other = nil then
      Other := TObject(Galaxy.Rangers[I]);
  if Humans <> Expected then
    raise Exception.CreateFmt('%s: %d humans among %d rangers', [Context, Humans, Galaxy.Rangers.Count]);
  if Other = nil then
    raise Exception.Create(Context + ': no AI ranger to test with');
  // A second human joins and leaves; the local player stays and stays first.
  Galaxy.AddHuman(Other);
  Galaxy.AddHuman(Other);
  if (Galaxy.HumanPlayers.Count <> Expected + 1) or not IsHumanPlayer(Other) or (Galaxy.HumanPlayers[0] <> Pointer(GetPlayer)) then
    raise Exception.Create(Context + ': adding another human failed');
  Galaxy.RemoveHuman(Other);
  if (Galaxy.HumanPlayers.Count <> Expected) or IsHumanPlayer(Other) or not IsHumanPlayer(GetPlayer) then
    raise Exception.Create(Context + ': removing that human failed');
  LogGameMessage(gllInfo, 'probe', Format('Human players ok after %s: %d of %d rangers',
      [Context, Expected, Galaxy.Rangers.Count]));
end;

// Checklist p1-local: GetPlayer is the active one of several humans, and the state the
// original kept in globals (follow target, autopilot, request counters, quest history)
// stays with each human across switches and a galaxy day. The second human here is a
// bare test ship at the first player's home planet; joining a real player is p1-hotseat.
procedure CheckPlayerSwitch;
const
  ProbeQuestNumber = 65000;
var
  First, Second: TPlayer;
  OldQuest: PPlayerOldQuest;
  FirstQuests, PreviousTurn: Integer;
  FirstMoney, FirstCargo, FirstPirates, FirstJournal, SecondJournal: Integer;
  Event: TGalaxyEvent;
begin
  First := GetPlayer;
  Second := TPlayer.Create;
  Second.InitializePlayerAtPlanet(First.HomePlanet, 1000, 3);
  Second.ApplyCharacterPreset(First.HomePlanet, 1000, 3);
  Second.Name := 'CoopProbe2';
  Galaxy.AddHuman(Second);
  if not IsHumanPlayer(Second) or (GetPlayer <> First) or (Galaxy.HumanPlayers.Count <> 2) then
    raise Exception.Create('The second human did not join');
  FirstQuests := First.OldQuests.Count;
  First.AutomaticControl := False;
  First.TurnsSinceLastRequest := 11;
  First.FollowTarget := nil;
  Second.AutomaticControl := True;
  Second.TurnsSinceLastRequest := 22;
  Second.FollowTarget := First;
  New(OldQuest);
  OldQuest.Planet := Second.HomePlanet;
  OldQuest.Description := 'probe';
  OldQuest.Successful := True;
  OldQuest.Declined := False;
  OldQuest.QuestType := qtSendLetter;
  OldQuest.QuestNumber := ProbeQuestNumber;
  Second.OldQuests.Add(OldQuest);

  SetActivePlayer(Second);
  if (GetPlayer <> Second) or not GetPlayer.AutomaticControl or (GetPlayer.TurnsSinceLastRequest <> 22)
      or (GetPlayer.FollowTarget <> First) or (GetPlayer.OldQuests.Count <> 1)
      or not Galaxy.HasPlayerQuestHistory(qtSendLetter, ProbeQuestNumber) then
    raise Exception.Create('The second human does not see its own state');
  SetActivePlayer(First);
  if (GetPlayer <> First) or GetPlayer.AutomaticControl or (GetPlayer.TurnsSinceLastRequest <> 11)
      or (GetPlayer.FollowTarget <> nil) or (GetPlayer.OldQuests.Count <> FirstQuests)
      or Galaxy.HasPlayerQuestHistory(qtSendLetter, ProbeQuestNumber) then
    raise Exception.Create('Switching back did not restore the first human''s state');
  // A government asks the quest history of the ranger in front of it, active or not.
  if not Galaxy.HasPlayerQuestHistory(qtSendLetter, ProbeQuestNumber, Second)
      or Galaxy.HasPlayerQuestHistory(qtSendLetter, ProbeQuestNumber, First) then
    raise Exception.Create('Quest history is not per human');
  // Separate money, hold, rating, journal, message bubbles and events (checklist p1-separate).
  FirstMoney := First.Money;
  FirstCargo := First.CargoGoods[Low(TGoodsIndex)].Count;
  FirstPirates := First.ExperienceByPirates;
  FirstJournal := First.JournalRecords.Count;
  SecondJournal := Second.JournalRecords.Count;
  Second.SetMoney(FirstMoney + 777);
  Second.CargoGoods[Low(TGoodsIndex)].Count := FirstCargo + 5;
  Second.ExperienceByPirates := FirstPirates + 9;
  Second.AddJournalRecord('coop probe: second human');
  AddOrUpdatePlayerBubbleFor(Second, pmUserNote, Galaxy.CurrentTurn, 'coop probe: for the second human', 'coop_probe_second');
  AddOrUpdatePlayerBubble(pmUserNote, Galaxy.CurrentTurn, 'coop probe: for the first human', 'coop_probe_first');
  if (FindPlayerBubbleByKey('coop_probe_second', False) <> nil) or (FindPlayerBubbleByKey('coop_probe_first', False) = nil)
      or (FindPlayerBubbleByKeyFor(Second, 'coop_probe_first', False) <> nil)
      or (FindPlayerBubbleByKeyFor(Second, 'coop_probe_second', False) = nil) then
    raise Exception.Create('Message bubbles are shared between the humans');
  SetActivePlayer(Second);
  Event := AddGalaxyEvent('PlayerCoopProbe');
  if (FindPlayerBubbleByKey('coop_probe_second', False) = nil) or (FindPlayerBubbleByKey('coop_probe_first', False) <> nil)
      or (GetPlayer.Money <> FirstMoney + 777) or (GetPlayer.CargoGoods[Low(TGoodsIndex)].Count <> FirstCargo + 5)
      or (GetPlayer.ExperienceByPirates <> FirstPirates + 9) or (GetPlayer.JournalRecords.Count <> SecondJournal + 1) then
    raise Exception.Create('The second human does not see its own money, hold, rating, journal or messages');
  if (Event.PlayerId <> Second.Id) or Event.IsAbout(First) or not Event.IsAbout(Second)
      or not AddGalaxyEvent('CoopProbeGalaxyWide').IsAbout(First) then
    raise Exception.Create('Galaxy events are not attributed to the active human');
  SetActivePlayer(First);
  if (First.Money <> FirstMoney) or (First.CargoGoods[Low(TGoodsIndex)].Count <> FirstCargo)
      or (First.ExperienceByPirates <> FirstPirates) or (First.JournalRecords.Count <> FirstJournal)
      or (FindPlayerBubbleByKey('coop_probe_first', False) = nil)
      or (FindPlayerBubbleByKey('coop_probe_second', False) <> nil) then
    raise Exception.Create('The second human changed the first one''s money, hold, rating, journal or messages');
  RemovePlayerBubbleByKey('coop_probe_first');
  try
    SetActivePlayer(TPlayer(nil));
    raise Exception.Create('SetActivePlayer accepted a non-human');
  except
    on E: Exception do
      if Pos('not a human', E.Message) = 0 then
        raise;
  end;

  // One galaxy day with both humans: the request counters advance for each of them
  // (a ship may reset the active one's counter to 0 by asking it something).
  PreviousTurn := Galaxy.CurrentTurn;
  CalculatePlayerStarTurnAndWait;
  CalculateGalaxyTurnAndWait;
  if Galaxy.CurrentTurn <> PreviousTurn + 1 then
    raise Exception.Create('The day with two humans did not advance');
  if (Second.TurnsSinceLastRequest <> 23) or ((First.TurnsSinceLastRequest <> 0) and (First.TurnsSinceLastRequest <> 12)) then
    raise Exception.CreateFmt('Per-human counters after a day: first %d, second %d',
        [First.TurnsSinceLastRequest, Second.TurnsSinceLastRequest]);
  if not IsHumanPlayer(Second) or (GetPlayer <> First) then
    raise Exception.Create('The second human was lost during the day');

  // The second human leaves; anyone following it stops.
  First.FollowTarget := Second;
  Second.Free;
  if (Galaxy.HumanPlayers.Count <> 1) or (GetPlayer <> First) or (First.FollowTarget <> nil)
      or (FindPlayerBubbleByKey('coop_probe_second', False) <> nil) or (PlayerMessageBox(First) <> PlayerMessages) then
    raise Exception.Create('Destroying the second human left references behind');
  LogGameMessage(gllInfo, 'probe', Format('Player switch ok: two humans, day %d', [Galaxy.CurrentTurn]));
end;

// CRC of the whole serialized galaxy: equal fingerprints mean equal game state.
function GalaxyFingerprint: Cardinal;
var
  Buffer: TBufEC;
  Message: TMessagePlayer;
begin
  Buffer := TBufEC.Create;
  try
    // The original format (no co-op block), so the bytes compare with the unmodified game.
    CurrentSaveVersion := 167;
    try
      Galaxy.SaveToBuffer(Buffer);
    finally
      CurrentSaveVersion := CoopSaveVersion;
    end;
    // The active player's message bubbles are game state too (saved before the galaxy).
    Message := PlayerMessages.First;
    while Message <> nil do
    begin
      Message.SaveToBuffer(Buffer);
      Message := Message.Next;
    end;
    Result := ComputeCrc32(Buffer.Data, Buffer.DataSize);
    if GetEnvironmentVariable('SR_COOP_PROBE_DUMP') <> '' then
      with TFileStream.Create(IncludeTrailingPathDelimiter(GetEnvironmentVariable('SR_COOP_PROBE_DIR'))
          + Format('galaxy-%.8x.bin', [Result]), fmCreate) do
        try
          WriteBuffer(Buffer.Data^, Buffer.DataSize);
        finally
          Free;
        end;
  finally
    Buffer.Free;
  end;
end;

// Checklist p1-save: a second human with state of its own lives through the five saved
// days; the viewer must load it back from every save (format CoopSaveVersion).
const
  SavedHumanName = 'CoopProbeSaved';
  SavedHumanQuest = 65001;
  SavedHumanBubble = 'coop_probe_saved';
  SavedHumanEvent = 'PlayerCoopProbeSaved';
  SavedHumanJournal = 'coop probe: saved human';

function SavedHuman: TPlayer;
begin
  if Galaxy.HumanPlayers.Count < 2 then
    raise Exception.Create('The saved second human is missing');
  Result := TPlayer(Galaxy.HumanPlayers[1]);
end;

// A planet of the first player's race in another star that has a second such planet.
procedure FindPlanetsElsewhere(First: TPlayer; out Start, Target: TPlanet);
var
  I, J: Integer;
  A, B: TPlanet;
begin
  for I := 0 to Galaxy.Planets.Count - 1 do
  begin
    A := TPlanet(Galaxy.Planets[I]);
    if (A.CurrentStar = First.CurrentStar) or (A.OwnerId <> First.HomePlanet.OwnerId) then
      Continue;
    for J := 0 to Galaxy.Planets.Count - 1 do
    begin
      B := TPlanet(Galaxy.Planets[J]);
      if (B <> A) and (B.CurrentStar = A.CurrentStar) and (B.OwnerId = A.OwnerId) then
      begin
        Start := A;
        Target := B;
        Exit;
      end;
    end;
  end;
  raise Exception.Create('No star with two planets of the player''s race besides the start');
end;

// The star where the second human joins: it ran the join day before the join.
var
  JoinStar: TObject = nil;
  // SR_COOP_PROBE_PLAYERS=N (checklist p1-hotseat, step C): the new game starts with N
  // humans instead of the second one joining later.
  NewGameHumans: Integer = 0;
  // SR_COOP_PROBE_BUSY=1 with 3 or more new-game humans (checklist p1-hotseat, step D): the
  // second human jumps to the nearest star, the third sits out 3 days of a text quest, and
  // the round must skip them while they cannot act.
  BusyMode: Boolean = False;
  JumpTarget: TStar = nil;
  JumpArrivedDay: Integer = 0;
  ExpectedDebt: Integer = 0;
  // SR_COOP_PROBE_QUEST=1 with 2 or more new-game humans: the second human lands on its home
  // planet, and its government must offer a text quest under --coop-test-quests.
  QuestMode: Boolean = False;
  QuestOfferDay: Integer = 0;
  // SR_COOP_PROBE_PIRATES=1 with 2 or more new-game humans (checklist p1-ai): the new game
  // has --coop-test-pirates, every human takes off and stays in space under god mode, and the
  // pirates must pick and hit a human other than the active one.
  PiratesMode: Boolean = False;
  // Hand-overs of the next round already made when the previous day's round turned back to
  // the first human (PlayHotSeatDay).
  CarriedHandOvers: Integer = 0;
  // The human who starts that round cannot act (it has just jumped): it hands over too.
  CarriedStarterBusy: Boolean = False;
  // SR_COOP_PROBE_HOLE=1 with 3 or more new-game humans (checklist p2-jump): the second human
  // jumps to the nearest star; the third flies next to the test hole of the start star and
  // enters it on a day the second one computes from its new star, so it goes into hyperspace
  // while not active. It must get a departure turn (with its own film of the start star) and
  // come out at the hole's other star.
  HoleMode: Boolean = False;
  DiveHole: THole = nil;
  DiveExitStar: TStar = nil;
  DiveOrderDay: Integer = 0;
  DiveEnteredDay: Integer = 0;
  DiveArrivedDay: Integer = 0;
  // Turns given to humans in hyperspace who are owed one (TPlayer.CoopEnteredHyperspace): all
  // of them, and those of the hand-overs carried into the next round, whose humans are busy
  // by the time that round's humans are counted.
  DepartureTurns: Integer = 0;
  CarriedDepartures: Integer = 0;
  LastDepartureHuman: TObject = nil;
  // The human whose End Turn computed the last day.
  LastComputingHuman: TObject = nil;
  // SR_COOP_PROBE_BENCH=<1, 2 or 4> with 4 new-game humans (checklist p2-bench): every human
  // takes off (god mode keeps them alive); the human of index i jumps to the (i mod N)-th
  // nearest star (0: stays in the start star), so the humans end up in N detailed stars. On
  // every day with N detailed stars and every human in space the probe adds up the times of
  // the day's jobs (ThreadCalc); the last day logs the averages.
  BenchStars: Integer = 0;
  BenchMode: Boolean = False;
  BenchTargets: array[1..3] of TStar;
  BenchSamples: Integer = 0;
  BenchPlayerStar, BenchPlayerStarMax, BenchOwn, BenchOthers, BenchGalaxy, BenchPreparation: Double;

// The human that gets a move order and must fly it without any AI help.
function OrderedHuman: TPlayer;
begin
  if NewGameHumans > 1 then
    Result := TPlayer(Galaxy.HumanPlayers[1])
  else
    Result := SavedHuman;
end;

// Checklist p1-hotseat, step C: every human of the new game starts like the first one, with
// its own ship, equipment and storage.
procedure CheckNewGameHumans;
var
  I, J: Integer;
  First, Human: TPlayer;
  Name: WideString;
begin
  First := GetPlayer;
  if Galaxy.HumanPlayers.Count <> NewGameHumans then
    raise Exception.CreateFmt('The new game has %d humans, expected %d', [Galaxy.HumanPlayers.Count, NewGameHumans]);
  for I := 0 to Galaxy.HumanPlayers.Count - 1 do
  begin
    Human := TPlayer(Galaxy.HumanPlayers[I]);
    if I = 0 then
      Name := 'CoopProbe'
    else
      Name := 'CoopProbe ' + IntToStr(I + 1);
    if (I = 0) <> (Human = First) then
      raise Exception.Create('The first human is not the active one');
    if Human.Name <> Name then
      raise Exception.CreateFmt('Human %d is called %s', [I + 1, string(Human.Name)]);
    if (Human.CurrentStar <> First.CurrentStar) or (Human.HomePlanet <> First.HomePlanet)
        or (Human.DockedTo <> First.DockedTo) or (Human.CurrentPlanet <> First.CurrentPlanet)
        or (Human.OwnerId <> First.OwnerId) then
      raise Exception.CreateFmt('Human %d does not start where the first one does', [I + 1]);
    if (Human.PreferredCareer <> First.PreferredCareer) or (Human.Money <> First.Money)
        or (Human.BaseSkills[psAccuracy] < 1) or (Human.BaseSkills[psTrading] < 1) then
      raise Exception.CreateFmt('Human %d: career %d, money %d, skills %d/%d; the first one: career %d, money %d',
          [I + 1, Ord(Human.PreferredCareer), Human.Money, Human.BaseSkills[psAccuracy], Human.BaseSkills[psTrading],
           Ord(First.PreferredCareer), First.Money]);
    if (Human.StorageEntries.Count <> 2) or (Human.Inventory.Count <> First.Inventory.Count) or (Human.Inventory.Count = 0) then
      raise Exception.CreateFmt('Human %d: %d stored and %d equipped items, the first one %d equipped',
          [I + 1, Human.StorageEntries.Count, Human.Inventory.Count, First.Inventory.Count]);
    if Human <> First then
      for J := 0 to Human.Inventory.Count - 1 do
        if First.Inventory.IndexOf(Human.Inventory[J]) >= 0 then
          raise Exception.CreateFmt('Human %d shares equipment with the first one', [I + 1]);
    LogGameMessage(gllInfo, 'probe', Format('New game human %d: %s, ship %d, money %d, %d items, %d messages',
        [I + 1, string(Human.Name), Human.Id, Human.Money, Human.Inventory.Count, CountPersistentPlayerMessagesFor(Human)]));
  end;
  LogGameMessage(gllInfo, 'probe', Format('New game humans ok: %d of %d rangers', [NewGameHumans, Galaxy.Rangers.Count]));
end;

procedure JoinSavedHuman;
var
  First, Second: TPlayer;
  OldQuest: PPlayerOldQuest;
  Start, Target: TPlanet;
begin
  First := GetPlayer;
  // Checklist p1-hotseat: in another star, with an order, so that star waits for it.
  FindPlanetsElsewhere(First, Start, Target);
  Second := TPlayer.Create;
  Second.InitializePlayerAtPlanet(Start, 1000, 3);
  Second.ApplyCharacterPreset(Start, 1000, 3);
  Second.Name := SavedHumanName;
  Galaxy.AddHuman(Second);
  Second.TurnsSinceLastShipMessage := 5000;
  New(OldQuest);
  OldQuest.Planet := Second.HomePlanet;
  OldQuest.Description := 'probe';
  OldQuest.Successful := True;
  OldQuest.Declined := False;
  OldQuest.QuestType := qtSendLetter;
  OldQuest.QuestNumber := SavedHumanQuest;
  Second.OldQuests.Add(OldQuest);
  Second.AddJournalRecord(SavedHumanJournal);
  AddOrUpdatePlayerBubbleFor(Second, pmUserNote, Galaxy.CurrentTurn, 'coop probe: kept in the save', SavedHumanBubble);
  AddGalaxyEvent(SavedHumanEvent, nil, Second);
  Second.OrderTakeoff;
  // Its star ran this day already, in the galaxy half: for this day the new human counts as
  // having ended its turn, so the day comes when the first one ends it.
  Galaxy.HotSeatPassed := 1;
  JoinStar := Start.CurrentStar;
  LogGameMessage(gllInfo, 'probe', Format('Saved human joins at planet %d of star %d and takes off (first player in star %d)',
      [Start.Id, Start.CurrentStar.Id, First.CurrentStar.Id]));
end;

// Checklist p1-hotseat: the star of a human other than the active one is left out of the
// galaxy half of the day and simulated once, after the orders, in the player-star half.
// DaysSincePlayerVisit grows by one per simulated day of a star the active player is not in.
var
  SavedHumanGoal: TPointF;
  SavedHumanGoalSet: Boolean = False;

// Once it is in space the second human gets a move order; from then on its order may only
// be that move or none, and it must stop at the goal: no AI flies a human that is not
// the active player (checklist p1-hotseat).
procedure CheckSavedHumanOrder(Sequence: Integer);
var
  Second: TPlayer;
  Distance: Double;
begin
  Second := OrderedHuman;
  if not SavedHumanGoalSet then
  begin
    if Second.InNormalSpace and (Second.Order = soNone) then
    begin
      SavedHumanGoal := MakePointF(Second.Position.X + 400, Second.Position.Y);
      Second.OrderMove(SavedHumanGoal, True);
      SavedHumanGoalSet := True;
      LogGameMessage(gllInfo, 'probe', Format('Day %d: the second human is ordered to %.0f,%.0f',
          [Sequence, SavedHumanGoal.X, SavedHumanGoal.Y]));
    end
    else if Sequence >= 2 then
      raise Exception.CreateFmt('Day %d: the second human did not take off (order %d)', [Sequence, Ord(Second.Order)]);
    Exit;
  end;
  Distance := PointDistance(Second.Position, SavedHumanGoal);
  LogGameMessage(gllInfo, 'probe', Format('Day %d: the second human is %.0f from its goal, order %d',
      [Sequence, Distance, Ord(Second.Order)]));
  if not (Second.Order in [soNone, soMove]) or ((Second.Order = soNone) and (Distance > 30)) then
    raise Exception.CreateFmt('Day %d: something else gave the second human order %d, %.0f from its goal',
        [Sequence, Ord(Second.Order), Distance]);
  if (Sequence = 5) and (Distance > 30) then
    raise Exception.CreateFmt('The second human did not reach its goal: %.0f away', [Distance]);
end;

// Checklist p1-hotseat: the second human's star waits for the day in the deferred list;
// prepared when that human has handed the turn over this round (HotSeatPassed = 1), not yet
// when the galaxy half has just put it there.
procedure CheckDeferredStar(Sequence: Integer);
var
  Second: TPlayer;
  PlanetId: Cardinal;
  Prepared: Boolean;
begin
  Second := SavedHuman;
  if (Galaxy.DeferredHumanStars.Count <> 1) or (Galaxy.DeferredHumanStars[0] <> Pointer(Second.CurrentStar)) then
    raise Exception.CreateFmt('Day %d: %d deferred stars', [Sequence, Galaxy.DeferredHumanStars.Count]);
  Prepared := Galaxy.PreparedDeferredStars.IndexOf(Second.CurrentStar) >= 0;
  if (Galaxy.PreparedDeferredStars.Count > 1) or (Prepared <> (Galaxy.HotSeatPassed = 1)) then
    raise Exception.CreateFmt('Day %d: deferred star prepared %s with %d humans passed',
        [Sequence, BoolToStr(Prepared, True), Galaxy.HotSeatPassed]);
  if Second.CurrentPlanet = nil then
    PlanetId := 0
  else
    PlanetId := Second.CurrentPlanet.Id;
  LogGameMessage(gllInfo, 'probe', Format('Deferred star ok on day %d: star %d; second human: planet %d, order %d, at %.0f,%.0f',
      [Sequence, Second.CurrentStar.Id, PlanetId, Ord(Second.Order), Second.Position.X, Second.Position.Y]));
end;

procedure CheckSavedHuman(const Context: string);
var
  First, Second: TPlayer;
  I, Quests, Events: Integer;
  Journal: Boolean;
  Event: TGalaxyEvent;
begin
  First := GetPlayer;
  Second := SavedHuman;
  if (Second.Name <> SavedHumanName) or (Second = First) then
    raise Exception.Create(Context + ': the second human is not the saved one');
  // TurnsSinceLastShipMessage starts at 5000 but resets when a ship messages the second
  // human during its own turns; HumanFields compares it between host and viewer.
  Quests := 0;
  for I := 0 to Second.OldQuests.Count - 1 do
    if PPlayerOldQuest(Second.OldQuests[I]).QuestNumber = SavedHumanQuest then
      Inc(Quests);
  Journal := False;
  for I := 0 to Second.JournalRecords.Count - 1 do
    if TJournalRecord(Second.JournalRecords[I]).Text = SavedHumanJournal then
      Journal := True;
  if (Quests <> 1) or not Journal then
    raise Exception.Create(Context + ': the second human lost its old quest or journal');
  if (FindPlayerBubbleByKeyFor(Second, SavedHumanBubble, False) = nil)
      or (FindPlayerBubbleByKey(SavedHumanBubble, False) <> nil) then
    raise Exception.Create(Context + ': the second human''s message is lost or shown to the first');
  Events := 0;
  for I := 0 to Galaxy.GalaxyEvents.Count - 1 do
  begin
    Event := TGalaxyEvent(Galaxy.GalaxyEvents[I]);
    if Event.EventType = SavedHumanEvent then
    begin
      Inc(Events);
      if (Event.PlayerId <> Second.Id) or Event.IsAbout(First) then
        raise Exception.Create(Context + ': the second human''s event lost its player');
    end;
  end;
  if Events <> 1 then
    raise Exception.CreateFmt('%s: %d events of the second human', [Context, Events]);
  LogGameMessage(gllInfo, 'probe', Format('Saved human ok after %s: id %d, %d messages',
      [Context, Second.Id, CountPersistentPlayerMessagesFor(Second)]));
end;

// Every star runs exactly one day per probe day, and never prepares a day twice or runs
// one it has not prepared: CoopDaysPrepared - CoopDaysSimulated only grows by one while a
// prepared day waits for the orders. It is compared with its value at the first probe day,
// because the new-game generation already leaves it off by one for some stars.
// Counters are not saved: host only.
var
  StarDaysBefore: array of Cardinal;
  StarBehindBefore: array of Integer;
  StarHumanBefore: array of Boolean;
  StarAheadBase: array of Int64;

function PreparedDayWaits(Star: TStar): Boolean;
begin
  Result := ((Star = PlayerStar) and PlayerStarDayPrepared) or (Galaxy.PreparedDeferredStars.IndexOf(Star) >= 0);
end;

function StarAhead(Star: TStar): Int64;
begin
  Result := Int64(Star.CoopDaysPrepared) - Int64(Star.CoopDaysSimulated) - Ord(PreparedDayWaits(Star));
end;

// After the galaxy half, the player star and the stars waiting for other humans have not
// run the new day yet: one day behind the rest.
function StarBehind(Star: TStar): Integer;
begin
  Result := Ord((Star = PlayerStar) or (Galaxy.DeferredHumanStars.IndexOf(Star) >= 0));
end;

procedure RememberStarDays;
var
  I: Integer;
begin
  if Length(StarAheadBase) = 0 then
  begin
    SetLength(StarAheadBase, Galaxy.Stars.Count);
    for I := 0 to Galaxy.Stars.Count - 1 do
      StarAheadBase[I] := StarAhead(TStar(Galaxy.Stars[I]));
  end;
  SetLength(StarDaysBefore, Galaxy.Stars.Count);
  SetLength(StarBehindBefore, Galaxy.Stars.Count);
  SetLength(StarHumanBefore, Galaxy.Stars.Count);
  for I := 0 to Galaxy.Stars.Count - 1 do
  begin
    StarDaysBefore[I] := TStar(Galaxy.Stars[I]).CoopDaysSimulated;
    StarHumanBefore[I] := Galaxy.HasHuman(Galaxy.Stars[I]);
    StarBehindBefore[I] := StarBehind(TStar(Galaxy.Stars[I]));
  end;
end;

procedure CheckStarDays(Sequence: Integer);
var
  I: Integer;
  Star: TStar;
  Ahead: Int64;
  Expected: Cardinal;
begin
  for I := 0 to Galaxy.Stars.Count - 1 do
  begin
    Star := TStar(Galaxy.Stars[I]);
    // One day a day; a star that starts waiting for a human (it joined, or jumped there)
    // runs one less, and one that stops waiting runs the day it owed as well.
    Expected := 1 + StarBehindBefore[I] - StarBehind(Star);
    if Star.CoopDaysSimulated - StarDaysBefore[I] <> Expected then
      raise Exception.CreateFmt('Day %d: star %d ran %d days, expected %d',
          [Sequence, Star.Id, Star.CoopDaysSimulated - StarDaysBefore[I], Expected]);
    Ahead := StarAhead(Star);
    if Ahead <> StarAheadBase[I] then
      raise Exception.CreateFmt('Day %d: star %d prepared %d and ran %d days, waiting %s (base %d)',
          [Sequence, Star.Id, Star.CoopDaysPrepared, Star.CoopDaysSimulated,
           BoolToStr(PreparedDayWaits(Star), True), StarAheadBase[I]]);
  end;
  LogGameMessage(gllInfo, 'probe', Format('Star days ok on day %d: %d stars', [Sequence, Galaxy.Stars.Count]));
end;

// Checklist p2-set: a star that held a human for the whole day is detailed and moved at the
// player's resolution (200 steps), whichever human is active; a star without humans at 50.
// From day 2: on day 1 a human who joined after the galaxy half sits in a star that ran
// that day without it.
procedure CheckDetailedStars(Sequence: Integer);
var
  I, Detailed, Plain: Integer;
  Star: TStar;
  Human: Boolean;
begin
  if Sequence < 2 then
    Exit;
  Detailed := 0;
  Plain := 0;
  for I := 0 to Galaxy.Stars.Count - 1 do
  begin
    Star := TStar(Galaxy.Stars[I]);
    Human := Galaxy.HasHuman(Star);
    if Human and StarHumanBefore[I] then
    begin
      if (Star.MovementStepCount <> BaseMovementStepsPerTurn) or not Star.IsDetailed then
        raise Exception.CreateFmt('Day %d: star %d of a human moves at %d steps, detailed %s',
            [Sequence, Star.Id, Star.MovementStepCount, BoolToStr(Star.IsDetailed, True)]);
      Inc(Detailed);
    end
    else if not Human and not StarHumanBefore[I] and (Star <> PlayerStar) then
    begin
      if (Star.MovementStepCount <> 50) or Star.IsDetailed then
        raise Exception.CreateFmt('Day %d: star %d without humans moves at %d steps, detailed %s',
            [Sequence, Star.Id, Star.MovementStepCount, BoolToStr(Star.IsDetailed, True)]);
      Inc(Plain);
    end;
  end;
  LogGameMessage(gllInfo, 'probe', Format('Detailed stars ok on day %d: %d detailed, %d plain', [Sequence, Detailed, Plain]));
end;

// Checklist p2-film: right after the day, every human in normal space has a film of that day:
// the active one in PrimaryFilm, another one in a star of its own in that star's film, which
// shows its ship with its radar range and waits to be watched.
procedure CheckStarFilms(Sequence, DayTurn: Integer);
var
  I, Own, Radar, Commands: Integer;
  Human: TPlayer;
  Star: TStar;
  Film: TEFilm;
begin
  Own := 0;
  Commands := 0;
  if GetPlayer.InNormalSpace and (PrimaryFilm.Turn <> DayTurn) then
    raise Exception.CreateFmt('Day %d: the active human''s film is of day %d, not %d', [Sequence, PrimaryFilm.Turn, DayTurn]);
  for I := 0 to Galaxy.HumanPlayers.Count - 1 do
  begin
    Human := TPlayer(Galaxy.HumanPlayers[I]);
    Star := Human.CurrentStar;
    if (Human = GetPlayer) or (Star = PlayerStar) or not Human.InNormalSpace then
      Continue;
    Film := TEFilm(Star.CoopTurnFilm);
    if (Film = nil) or not Star.CoopTurnFilmPending then
      raise Exception.CreateFmt('Day %d: star %d of human %d has no film', [Sequence, Star.Id, Human.Id]);
    if (Film.Turn <> DayTurn) or (Film.FirstCommand = nil) then
      raise Exception.CreateFmt('Day %d: the film of star %d is of day %d, %d objects', [Sequence, Star.Id, Film.Turn, Film.ObjectCount]);
    if Film.FindObjectById('Ship2', Human.Id) = nil then
      raise Exception.CreateFmt('Day %d: the film of star %d does not show human %d', [Sequence, Star.Id, Human.Id]);
    if Human.IsEquipmentUsable(Human.GetRadar) then
      Radar := Human.GetRadarRange
    else
      Radar := 0;
    if Film.RadarRange <> Radar then
      raise Exception.CreateFmt('Day %d: the film of star %d has radar range %d, human %d has %d',
          [Sequence, Star.Id, Film.RadarRange, Human.Id, Radar]);
    if Film = PrimaryFilm then
      raise Exception.CreateFmt('Day %d: star %d recorded into the active player''s film', [Sequence, Star.Id]);
    Inc(Own);
    Inc(Commands, Film.CommandCount);
  end;
  // Checklist p2-jump: a human who went into hyperspace while not active is owed a turn; the
  // star it left has the film of its departure, unless that was the active player's star
  // (its film shows it) or the film follows another human of that star.
  for I := 0 to Galaxy.HumanPlayers.Count - 1 do
  begin
    Human := TPlayer(Galaxy.HumanPlayers[I]);
    if not Human.CoopEnteredHyperspace then
      Continue;
    if (Human = GetPlayer) or not Human.InHyperspace then
      raise Exception.CreateFmt('Day %d: human %d is owed a departure turn out of hyperspace', [Sequence, Human.Id]);
    Star := DepartureStar(Human);
    if (Star = nil) or (Star = PlayerStar) then
    begin
      LogGameMessage(gllInfo, 'probe', Format('Day %d: human %d went into hyperspace in the active player''s star', [Sequence, Human.Id]));
      Continue;
    end;
    Film := TEFilm(Star.CoopTurnFilm);
    if (Film = nil) or not Star.CoopTurnFilmPending or (Film.Turn <> DayTurn) then
      raise Exception.CreateFmt('Day %d: star %d left by human %d has no film of the day', [Sequence, Star.Id, Human.Id]);
    if Star.CoopTurnFilmViewer = Human then
    begin
      if Film.FindObjectById('Ship2', Human.Id) = nil then
        raise Exception.CreateFmt('Day %d: the departure film of star %d does not show human %d', [Sequence, Star.Id, Human.Id]);
      LogGameMessage(gllInfo, 'probe', Format('Day %d: departure film of human %d in star %d, %d commands',
          [Sequence, Human.Id, Star.Id, Film.CommandCount]));
    end
    else
      LogGameMessage(gllInfo, 'probe', Format('Day %d: human %d left star %d, whose film follows human %d',
          [Sequence, Human.Id, Star.Id, TPlayer(Star.CoopTurnFilmViewer).Id]));
  end;
  LogGameMessage(gllInfo, 'probe', Format('Star films ok on day %d: %d films of other humans'' stars with %d commands, %d commands in the active one''s',
      [Sequence, Own, Commands, PrimaryFilm.CommandCount]));
end;

// What the screens do (CoopHotSeat.HotSeatPassTurn) without the screens. A human who
// cannot act must never get the turn; one in hyperspace only when it is owed its departure
// turn (True), which prepares nothing: the hyperspace screen goes on from there (fJump).
function HandOverTurn: Boolean;
var
  NeedsPreparation, Owed: Boolean;
  Next: TPlayer;
  Skipped: Integer;
begin
  Next := TPlayer(Galaxy.HotSeatNextHuman(Skipped));
  Owed := (Next <> nil) and Next.CoopEnteredHyperspace;
  NeedsPreparation := Galaxy.HotSeatHandOver;
  Result := GetPlayer.InHyperspace;
  if Result then
  begin
    if not Owed or GetPlayer.CoopEnteredHyperspace then
      raise Exception.CreateFmt('A human in hyperspace got the turn without a departure: %d', [GetPlayer.Id]);
    // fJump and the arcade compute the player star's day only from tcpGalaxyFinished; the
    // probe's last job was the preparation of the previous human's star.
    if TurnCalculationPhase <> tcpGalaxyFinished then
      raise Exception.CreateFmt('Departure turn of human %d: its star waits %s, phase %d',
          [GetPlayer.Id, BoolToStr(NeedsPreparation, True), Ord(TurnCalculationPhase)]);
    Inc(DepartureTurns);
    LastDepartureHuman := GetPlayer;
    LogGameMessage(gllInfo, 'probe', Format('Departure turn of human %d, in hyperspace to star %d',
        [GetPlayer.Id, GetPlayer.CurrentStar.Id]));
    Exit;
  end;
  if Galaxy.IsHumanBusy(GetPlayer) then
    raise Exception.CreateFmt('A busy human got the turn: %d', [GetPlayer.Id]);
  if NeedsPreparation then
  begin
    StartPlayerStarPreparation;
    WaitForTurnCalculation;
  end;
end;

// The human whose End Turn will compute the next day: the last one of the round that starts
// with LastComputingHuman who can act (TGalaxy.HotSeatNextHuman), if all are free so far.
function NextComputingHuman: TObject;
var
  Index, Step, Count: Integer;
begin
  Count := Galaxy.HumanPlayers.Count;
  Index := Galaxy.HumanPlayers.IndexOf(LastComputingHuman);
  Result := LastComputingHuman;
  for Step := 1 to Count - 1 do
    if not Galaxy.IsHumanBusy(Galaxy.HumanPlayers[(Index + Step) mod Count]) then
      Result := Galaxy.HumanPlayers[(Index + Step) mod Count];
end;

// One hot-seat day as the UI plays it: the humans of the round hand the turn over, the
// last one's end of turn computes the day, its star prepares the next one (end of the
// film), and the turn goes round until the first human is active again for the save.
procedure PlayHotSeatDay(Sequence: Integer);
var
  HandOvers, I, Free, DayTurn, Departures: Integer;
  First: TObject;
  Jumped: Boolean;
  OldStar: TStar;
begin
  First := Galaxy.HumanPlayers[0];
  HandOvers := CarriedHandOvers;
  Free := 0;
  for I := 0 to Galaxy.HumanPlayers.Count - 1 do
    if not Galaxy.IsHumanBusy(Galaxy.HumanPlayers[I]) then
      Inc(Free);
  while Galaxy.HotSeatTurnPasses do
  begin
    HandOverTurn;
    Inc(HandOvers);
  end;
  // Every human who can act gets the turn once a round (the first human never is busy).
  if HandOvers <> Free - 1 + Ord(CarriedStarterBusy) + CarriedDepartures then
    raise Exception.CreateFmt('Day %d: %d hand-overs for %d humans who can act', [Sequence, HandOvers, Free]);
  HandOvers := 0;
  Departures := 0;
  DayTurn := Galaxy.CurrentTurn;
  LastComputingHuman := GetPlayer;
  CalculatePlayerStarTurnAndWait;
  CheckStarFilms(Sequence, DayTurn);
  // As fJump.AdvanceTravel when the active human has just jumped: its new star becomes the
  // player star before the galaxy half, the film is over and nothing is prepared; the
  // hand-over below is the one fJump makes at tcpGalaxyFinished.
  Jumped := GetPlayer.InHyperspace;
  if Jumped and (GetPlayer.CurrentStar <> PlayerStar) then
  begin
    LogGameMessage(gllInfo, 'probe', Format('Day %d: the active human %d is in hyperspace to star %d',
        [Sequence, GetPlayer.Id, GetPlayer.CurrentStar.Id]));
    OldStar := PlayerStar;
    PlayerStar := GetPlayer.CurrentStar;
    PlayerStar.RebuildShipMovementPaths;
    OldStar.RebuildShipMovementPaths;
  end;
  CalculateGalaxyTurnAndWait;
  if Galaxy.HotSeatPassed <> 0 then
    raise Exception.CreateFmt('Day %d: the round did not restart', [Sequence]);
  if not Jumped then
  begin
    StartPlayerStarPreparation;
    WaitForTurnCalculation;
  end;
  CarriedStarterBusy := Galaxy.IsHumanBusy(GetPlayer);
  while GetPlayer <> First do
  begin
    if HandOverTurn then
      Inc(Departures);
    Inc(HandOvers);
  end;
  CarriedHandOvers := HandOvers;
  CarriedDepartures := Departures;
  LogGameMessage(gllInfo, 'probe', Format('Hot-seat round ok on day %d: %d humans could act, %d hand-overs of the next round, %d of %d humans passed',
      [Sequence, Free, HandOvers, Galaxy.HotSeatPassed, Galaxy.HumanPlayers.Count]));
end;

// Checklist p1-hotseat, step D: every star with a human other than the active one waits
// for the day after the galaxy half (also a star a human has just jumped to).
procedure CheckHumanStarsDeferred(Sequence: Integer);
var
  I, Expected: Integer;
  Stars: TList;
  Star: TObject;
begin
  Stars := TList.Create;
  try
    for I := 0 to Galaxy.HumanPlayers.Count - 1 do
    begin
      Star := TPlayer(Galaxy.HumanPlayers[I]).CurrentStar;
      if (Star <> PlayerStar) and (Stars.IndexOf(Star) < 0) then
        Stars.Add(Star);
    end;
    Expected := Stars.Count;
    for I := 0 to Stars.Count - 1 do
      if Galaxy.DeferredHumanStars.IndexOf(Stars[I]) < 0 then
        raise Exception.CreateFmt('Day %d: star %d of a human does not wait for the day', [Sequence, TStar(Stars[I]).Id]);
  finally
    Stars.Free;
  end;
  if Galaxy.DeferredHumanStars.Count <> Expected then
    raise Exception.CreateFmt('Day %d: %d deferred stars, %d stars of other humans',
        [Sequence, Galaxy.DeferredHumanStars.Count, Expected]);
end;

// The nearest star the human can reach with its fuel.
function NearestReachableStar(Human: TPlayer): TStar;
var
  I: Integer;
  Star: TStar;
  Best, Distance: Double;
begin
  Result := nil;
  Best := 0;
  for I := 0 to Galaxy.Stars.Count - 1 do
  begin
    Star := TStar(Galaxy.Stars[I]);
    if Star = Human.CurrentStar then
      Continue;
    Distance := PointDistance(Star.Position, Human.CurrentStar.Position);
    if (Distance <= Human.GetFuelLimitedJumpRange) and ((Result = nil) or (Distance < Best)) then
    begin
      Result := Star;
      Best := Distance;
    end;
  end;
  if Result = nil then
    raise Exception.Create('No star in jump range of the jumping human');
end;

// The second human takes off, jumps to the nearest star and arrives there by itself while
// the others play; the third one's time debt goes down one per day after the quest day.
procedure CheckBusyHumans(Sequence: Integer);
var
  Jumper, Debtor: TPlayer;
begin
  Jumper := TPlayer(Galaxy.HumanPlayers[1]);
  Debtor := TPlayer(Galaxy.HumanPlayers[2]);
  if (JumpTarget = nil) and not (Jumper.InNormalSpace and (Jumper.Order = soNone)) then
  begin
    if Sequence >= 2 then
      raise Exception.CreateFmt('Day %d: the jumping human did not take off (order %d)', [Sequence, Ord(Jumper.Order)]);
  end
  else if JumpTarget = nil then
  begin
    JumpTarget := NearestReachableStar(Jumper);
    Jumper.OrderJump(JumpTarget, True);
    if Jumper.Order <> soJump then
      raise Exception.Create('The jumping human did not take the jump order');
    LogGameMessage(gllInfo, 'probe', Format('Day %d: human %d jumps from star %d to star %d, %d days of hyperspace',
        [Sequence, Jumper.Id, Jumper.CurrentStar.Id, JumpTarget.Id, Jumper.OrderStateData]));
  end
  else if JumpArrivedDay = 0 then
  begin
    if not Jumper.InHyperspace and (Jumper.CurrentStar = JumpTarget) then
    begin
      JumpArrivedDay := Sequence;
      LogGameMessage(gllInfo, 'probe', Format('Day %d: human %d arrived at star %d, order %d',
          [Sequence, Jumper.Id, JumpTarget.Id, Ord(Jumper.Order)]));
    end
    else if Jumper.Order <> soJump then
      raise Exception.CreateFmt('Day %d: the jumping human lost its order (order %d, star %d)',
          [Sequence, Ord(Jumper.Order), Jumper.CurrentStar.Id]);
  end
  else if Jumper.CurrentStar <> JumpTarget then
    raise Exception.CreateFmt('Day %d: the human left star %d after the jump', [Sequence, JumpTarget.Id]);
  if Sequence > 1 then
    ExpectedDebt := Max(0, ExpectedDebt - 1);
  if (Debtor.TimeDebt <> ExpectedDebt) or Debtor.TimeDebtFresh then
    raise Exception.CreateFmt('Day %d: time debt %d (fresh %s), expected %d',
        [Sequence, Debtor.TimeDebt, BoolToStr(Debtor.TimeDebtFresh, True), ExpectedDebt]);
  LogGameMessage(gllInfo, 'probe', Format('Busy humans ok on day %d: jumper in hyperspace %s at star %d, time debt %d',
      [Sequence, BoolToStr(Jumper.InHyperspace, True), Jumper.CurrentStar.Id, Debtor.TimeDebt]));
end;

// Checklist p2-jump (HoleMode): see HoleMode. Final: the last day of the run.
procedure CheckHoleDive(Sequence: Integer; Final: Boolean);
var
  Jumper, Diver: TPlayer;
  I: Integer;
  Distance: Double;
  Target: TPointF;
begin
  Jumper := TPlayer(Galaxy.HumanPlayers[1]);
  Diver := TPlayer(Galaxy.HumanPlayers[2]);
  if (JumpTarget = nil) and Jumper.InNormalSpace and (Jumper.Order = soNone) then
  begin
    JumpTarget := NearestReachableStar(Jumper);
    Jumper.OrderJump(JumpTarget, True);
    LogGameMessage(gllInfo, 'probe', Format('Day %d: human %d jumps from star %d to star %d',
        [Sequence, Jumper.Id, Jumper.CurrentStar.Id, JumpTarget.Id]));
  end
  else if (JumpTarget <> nil) and (JumpArrivedDay = 0) and not Jumper.InHyperspace and (Jumper.CurrentStar = JumpTarget) then
  begin
    JumpArrivedDay := Sequence;
    LogGameMessage(gllInfo, 'probe', Format('Day %d: human %d arrived at star %d', [Sequence, Jumper.Id, JumpTarget.Id]));
  end;
  if DiveOrderDay = 0 then
  begin
    if DiveHole = nil then
    begin
      for I := 0 to Galaxy.Holes.Count - 1 do
        if (THole(Galaxy.Holes[I]).HoleType = 1) and (THole(Galaxy.Holes[I]).Star1 = Diver.CurrentStar) then
          DiveHole := THole(Galaxy.Holes[I]);
      if DiveHole = nil then
        raise Exception.CreateFmt('Day %d: no test hole in star %d of the diving human', [Sequence, Diver.CurrentStar.Id]);
    end
    else if Galaxy.Holes.IndexOf(DiveHole) < 0 then
      raise Exception.CreateFmt('Day %d: the test hole closed before the human entered it', [Sequence]);
    if not Diver.InNormalSpace or (Diver.Order <> soNone) then
      Exit;
    Distance := PointDistance(Diver.Position, DiveHole.Position1);
    if Distance > 200 then
    begin
      // Next to the hole first, so that the dive itself takes less than a day.
      Target.X := DiveHole.Position1.X + (Diver.Position.X - DiveHole.Position1.X) / Distance * 100;
      Target.Y := DiveHole.Position1.Y + (Diver.Position.Y - DiveHole.Position1.Y) / Distance * 100;
      Diver.OrderMove(Target, True);
      Exit;
    end;
    // The next day is computed by the jumper in its new star: the diver's star waits for it
    // and records its own film, and the diver is not active when it enters.
    if (JumpArrivedDay = 0) or (NextComputingHuman <> Jumper) then
      Exit;
    DiveExitStar := DiveHole.Star2;
    Diver.OrderJumpHole(DiveHole, True);
    if Diver.Order <> soJumpHole then
      raise Exception.Create('The diving human did not take the hole order');
    DiveOrderDay := Sequence;
    LogGameMessage(gllInfo, 'probe', Format('Day %d: human %d flies into the hole of star %d to star %d, %.0f away',
        [Sequence, Diver.Id, Diver.CurrentStar.Id, DiveExitStar.Id, Distance]));
  end
  else if DiveEnteredDay = 0 then
  begin
    if not Diver.InHyperspace then
    begin
      if Diver.Order <> soJumpHole then
        raise Exception.CreateFmt('Day %d: the diving human lost the hole order (order %d)', [Sequence, Ord(Diver.Order)]);
      // Not there within the day: it goes on only while it will not be active when it enters.
      if NextComputingHuman <> Jumper then
      begin
        Diver.OrderNone(False);
        DiveOrderDay := 0;
        LogGameMessage(gllInfo, 'probe', Format('Day %d: human %d did not reach the hole yet: the dive waits', [Sequence, Diver.Id]));
      end;
      Exit;
    end;
    // Owed its turn, or given it already when the round turned back to the first human.
    if not Diver.CoopEnteredHyperspace and (LastDepartureHuman <> Diver) then
      raise Exception.CreateFmt('Day %d: the diving human entered the hole while active', [Sequence]);
    DiveEnteredDay := Sequence;
    LogGameMessage(gllInfo, 'probe', Format('Day %d: human %d entered the hole while not active', [Sequence, Diver.Id]));
  end
  else if (DiveArrivedDay = 0) and not Diver.InHyperspace then
  begin
    if Diver.CurrentStar <> DiveExitStar then
      raise Exception.CreateFmt('Day %d: the diving human came out at star %d, not %d', [Sequence, Diver.CurrentStar.Id, DiveExitStar.Id]);
    DiveArrivedDay := Sequence;
    LogGameMessage(gllInfo, 'probe', Format('Day %d: human %d came out of the hole at star %d', [Sequence, Diver.Id, DiveExitStar.Id]));
  end;
  if Final and ((DiveArrivedDay = 0) or (DepartureTurns = 0)) then
    raise Exception.CreateFmt('The dive did not finish: ordered on day %d, entered %d, arrived %d, %d departure turns',
        [DiveOrderDay, DiveEnteredDay, DiveArrivedDay, DepartureTurns]);
  LogGameMessage(gllInfo, 'probe', Format('Hole dive ok on day %d: ordered %d, entered %d, arrived %d, %d departure turns',
      [Sequence, DiveOrderDay, DiveEnteredDay, DiveArrivedDay, DepartureTurns]));
end;

// Test aid --coop-test-quests (CoopTestQuests): once the second human is on its home planet,
// TRanger.GenerateQuestOffer, as the government screen calls it, offers a text quest on a
// planet that has one. The offer is not taken, so the state stays as without the aid.
procedure CheckTestQuestOffer(Sequence: Integer);
var
  Human: TPlayer;
  Quest: TQuest;
  Text: WideString;
  Offered: Boolean;
  Target: TPlanet;
  MapId: Integer;
begin
  Human := TPlayer(Galaxy.HumanPlayers[1]);
  if QuestOfferDay > 0 then
    Exit;
  if not Human.IsOnPlanet then
  begin
    if Human.InNormalSpace and (Human.Order = soNone) then
    begin
      if Human.HomePlanet.CurrentStar <> Human.CurrentStar then
        raise Exception.Create('The home planet is in another star');
      Human.OrderLanding(Human.HomePlanet, True);
      LogGameMessage(gllInfo, 'probe', Format('Day %d: human %d lands on its home planet %d',
          [Sequence, Human.Id, Human.HomePlanet.Id]));
    end
    else if (Sequence >= 2) and (Human.Order <> soLand) then
      raise Exception.CreateFmt('Day %d: the second human does not land (order %d)', [Sequence, Ord(Human.Order)])
    else
      LogGameMessage(gllInfo, 'probe', Format('Day %d: human %d is %.0f from its home planet, order %d',
          [Sequence, Human.Id, PointDistance(Human.Position, Human.HomePlanet.GetPosition), Ord(Human.Order)]));
    Exit;
  end;
  Quest := Default(TQuest);
  Text := '';
  CoopTestQuests := True;
  try
    Offered := Human.GenerateQuestOffer(Quest, Text);
  finally
    CoopTestQuests := False;
  end;
  if not Offered then
    raise Exception.Create('No quest offered with --coop-test-quests: ' + UTF8Encode(Text));
  if Quest.QuestType <> qtPlanetQuest then
    raise Exception.CreateFmt('The offer is not a text quest: type %d', [Ord(Quest.QuestType)]);
  Target := Quest.ObjectiveTarget as TPlanet;
  if (Target = Human.CurrentPlanet) or (Target.CurrentStar <> Human.CurrentStar) then
    raise Exception.CreateFmt('The test quest is on planet %d of star %d, not on another planet of star %d',
        [Target.Id, Target.CurrentStar.Id, Human.CurrentStar.Id]);
  if Target.TextQuestId <> Quest.QuestNumber then
    raise Exception.CreateFmt('Text quest %d offered for planet %d, which has quest %d',
        [Quest.QuestNumber, Target.Id, Target.TextQuestId]);
  QuestOfferDay := Sequence;
  // Test aid --coop-test-battles: the same government offers a planetary battle.
  CoopTestBattles := True;
  try
    MapId := Human.SelectPlanetBattleMap;
  finally
    CoopTestBattles := False;
  end;
  if MapId < 0 then
    raise Exception.Create('No planetary battle offered with --coop-test-battles');
  LogGameMessage(gllInfo, 'probe', Format('Test battle offer ok on day %d: map %d (%s) on planet %d',
      [Sequence, MapId, UTF8Encode(RobotMapDefinitions[FindRobotMapById(MapId)].Map), Human.CurrentPlanet.Id]));
  LogGameMessage(gllInfo, 'probe', Format('Test quest offer ok on day %d: text quest %d on planet %d of star %d (the human is at star %d)',
      [Sequence, Quest.QuestNumber, Target.Id, Target.CurrentStar.Id, Human.CurrentStar.Id]));
end;

// Test aids --coop-test-terron and --coop-test-hole (on in quest mode): the Terron is in the
// star nearest to the start and open for landing, a type 1 hole leads from the start star to
// another star, and both are still there after the days.
procedure CheckTestTerronAndHole(const When: string);
var
  Start: TStar;
  Hole: THole;
  I, Found: Integer;
begin
  Start := GetPlayer.HomePlanet.CurrentStar;
  if TerronShip = nil then
    raise Exception.Create('No Terron ' + When);
  if TerronShip.CurrentStar <> Start.StarDistances[1].Star then
    raise Exception.CreateFmt('Terron in star %d, not the nearest %d %s',
        [TerronShip.CurrentStar.Id, Start.StarDistances[1].Star.Id, When]);
  if (Galaxy.TerronLandingLockTurn <= 0) or (Galaxy.TerronWeaponLockTurn <= 0) then
    raise Exception.Create('Terron not open for landing ' + When);
  Found := 0;
  for I := 0 to Galaxy.Holes.Count - 1 do
  begin
    Hole := Galaxy.Holes[I];
    if (Hole.HoleType = 1) and (Hole.Star1 = Start) then
    begin
      if (Hole.Star2 = Start) or (Hole.Star2 = TerronShip.CurrentStar) then
        raise Exception.CreateFmt('The test hole leads to star %d %s', [Hole.Star2.Id, When]);
      Inc(Found);
    end;
  end;
  if Found <> 1 then
    raise Exception.CreateFmt('%d test holes in the start star %s', [Found, When]);
  LogGameMessage(gllInfo, 'probe', Format('Test Terron and hole ok %s: Terron in star %d, start star %d (%s)',
      [When, TerronShip.CurrentStar.Id, Start.Id, Start.Name]));
end;

// Checklist p1-ai (PiratesMode): the humans stay in space of the start star; the counters
// of --coop-test-pirates say how often a pirate picked and hit a human who was not active.
procedure CheckTestPirates(Sequence: Integer);
var
  I: Integer;
  Human: TPlayer;
  Text: string;
begin
  Text := '';
  for I := 0 to Galaxy.HumanPlayers.Count - 1 do
  begin
    Human := TPlayer(Galaxy.HumanPlayers[I]);
    if (Sequence >= 2) and not Human.InNormalSpace then
      raise Exception.CreateFmt('Day %d: human %d is not in space', [Sequence, Human.Id]);
    Text := Text + Format(', human %d hull %d/%d', [Human.Id, Human.GetHull.HullPoints, Human.GetHull.Weight]);
  end;
  LogGameMessage(gllInfo, 'probe', Format('Day %d: pirates picked a non-active human %d times, hit one %d times%s',
      [Sequence, CoopTestPiratePicksOfInactive, CoopTestPirateHitsOfInactive, Text]));
end;

// Checklist p2-bench (BenchMode): see BenchStars. Final: the last day of the run.
procedure CheckBench(Sequence: Integer; Final: Boolean);
var
  I, Group: Integer;
  Human, First: TPlayer;
  Star, Candidate: TStar;
  Distance, Best: Double;
  Stars: TList;
  Spread: Boolean;
begin
  First := TPlayer(Galaxy.HumanPlayers[0]);
  if (BenchStars > 1) and (BenchTargets[1] = nil) then
    for Group := 1 to BenchStars - 1 do
    begin
      Candidate := nil;
      Best := 0;
      for I := 0 to Galaxy.Stars.Count - 1 do
      begin
        Star := TStar(Galaxy.Stars[I]);
        if (Star = First.CurrentStar) or (Star = BenchTargets[1]) or (Star = BenchTargets[2]) then
          Continue;
        Distance := PointDistance(Star.Position, First.CurrentStar.Position);
        if (Distance <= First.GetFuelLimitedJumpRange) and ((Candidate = nil) or (Distance < Best)) then
        begin
          Candidate := Star;
          Best := Distance;
        end;
      end;
      if Candidate = nil then
        raise Exception.CreateFmt('Bench: only %d stars in jump range of the start star', [Group - 1]);
      BenchTargets[Group] := Candidate;
    end;
  for I := 1 to Galaxy.HumanPlayers.Count - 1 do
  begin
    Group := I mod BenchStars;
    if Group = 0 then
      Continue;
    Human := TPlayer(Galaxy.HumanPlayers[I]);
    Star := BenchTargets[Group];
    if Human.InNormalSpace and (Human.CurrentStar <> Star) and (Human.Order <> soJump) then
    begin
      Human.OrderJump(Star, True);
      if Human.Order <> soJump then
        raise Exception.CreateFmt('Bench: human %d did not take the jump order to star %d', [Human.Id, Star.Id]);
      LogGameMessage(gllInfo, 'probe', Format('Bench day %d: human %d jumps from star %d to star %d',
          [Sequence, Human.Id, Human.CurrentStar.Id, Star.Id]));
    end;
  end;
  Stars := TList.Create;
  try
    Spread := True;
    for I := 0 to Galaxy.HumanPlayers.Count - 1 do
    begin
      Human := TPlayer(Galaxy.HumanPlayers[I]);
      if Human.InHyperspace or not Human.InNormalSpace then
        Spread := False
      else if Stars.IndexOf(Human.CurrentStar) < 0 then
        Stars.Add(Human.CurrentStar);
    end;
    Spread := Spread and (Stars.Count = BenchStars);
  finally
    Stars.Free;
  end;
  // The day's player-star half ran the stars the humans were in when it started: the day
  // after the last arrival is the first one to count.
  if Spread and (CoopOtherStarCount = BenchStars - 1) then
  begin
    Inc(BenchSamples);
    BenchPlayerStar := BenchPlayerStar + CoopPlayerStarJobMs;
    BenchPlayerStarMax := Max(BenchPlayerStarMax, CoopPlayerStarJobMs);
    BenchOwn := BenchOwn + CoopOwnStarMs;
    BenchOthers := BenchOthers + CoopOtherStarsMs;
    BenchGalaxy := BenchGalaxy + CoopGalaxyHalfMs;
    BenchPreparation := BenchPreparation + CoopPreparationMs;
    LogGameMessage(gllInfo, 'probe', Format('Bench day %d: %d detailed stars, player-star half %.1f ms (own %.1f, others %.1f), galaxy half %.1f ms, preparation %.1f ms',
        [Sequence, BenchStars, CoopPlayerStarJobMs, CoopOwnStarMs, CoopOtherStarsMs, CoopGalaxyHalfMs, CoopPreparationMs]));
  end
  else if Spread and (BenchSamples > 0) then
    raise Exception.CreateFmt('Bench day %d: %d other detailed stars in the player-star half, expected %d',
        [Sequence, CoopOtherStarCount, BenchStars - 1]);
  if Final then
  begin
    if BenchSamples < 8 then
      raise Exception.CreateFmt('Bench: only %d days with %d detailed stars', [BenchSamples, BenchStars]);
    LogGameMessage(gllInfo, 'probe', Format('Bench ok: %d detailed stars, %d days: player-star half %.1f ms (max %.1f; own star %.1f, other stars %.1f), galaxy half %.1f ms, preparation %.1f ms',
        [BenchStars, BenchSamples, BenchPlayerStar / BenchSamples, BenchPlayerStarMax, BenchOwn / BenchSamples,
         BenchOthers / BenchSamples, BenchGalaxy / BenchSamples, BenchPreparation / BenchSamples]));
  end;
end;

// What host and viewer must agree on about the humans, besides StateFields.
function HumanFields: string;
var
  I: Integer;
  Player: TPlayer;
begin
  Result := Format('humans %d, active messages %d, deferred stars %d, prepared %d, passed %d, player star %d',
      [Galaxy.HumanPlayers.Count, CountPersistentPlayerMessages, Galaxy.DeferredHumanStars.Count,
       Galaxy.PreparedDeferredStars.Count, Galaxy.HotSeatPassed, PlayerStar.Id]);
  for I := 0 to Galaxy.HumanPlayers.Count - 1 do
  begin
    Player := TPlayer(Galaxy.HumanPlayers[I]);
    Result := Result + Format('; %d %d %d %d %d %d, cargo free %d, %d items', [Player.Id, Player.Money, Player.TurnsSinceLastRequest,
        Player.TurnsSinceLastShipMessage, Player.OldQuests.Count, CountPersistentPlayerMessagesFor(Player),
        Player.GetCargoFreeSpace, Player.Inventory.Count]);
    Result := Result + Format(', star %d, hyperspace %s, debt %d %s', [Player.CurrentStar.Id,
        BoolToStr(Player.InHyperspace, True), Player.TimeDebt, BoolToStr(Player.TimeDebtFresh, True)]);
    if Player.FollowTarget <> nil then
      Result := Result + Format(' follows %d', [Player.FollowTarget.Id]);
  end;
end;

// Checklist p1-logic, radio messages and daily bookkeeping (plain N-player mode): on the first
// day the second human is in space and not active (the others are docked), a radio exchange
// with it and a wingman leaving it reach its own messages only, with no talk screen (that
// would hang the probe), and the bank counts a debt and a deposit for each human on its own.
// From then on the first human's deposit counts one day a day, whichever human is active when
// the day is computed.
var
  BookkeepingDay: Integer = 0;
  BookkeepingDeposit: Integer = 0;

// DECISIONS.md "the AI keeps up with the best human per axis": each axis takes the best of the
// humans, whichever is active. The values are put back afterwards.
procedure CheckBestHuman(First, Second: TPlayer);
var
  Wealth, Strength: array[0..1] of Single;
  Place, Rank, PirateRank: array[0..1] of Integer;
  Power: array[0..1] of Single;
  Humans: array[0..1] of TPlayer;
  I: Integer;
begin
  Humans[0] := First;
  Humans[1] := Second;
  for I := 0 to 1 do
  begin
    Wealth[I] := Humans[I].WealthInBestRanger;
    Strength[I] := Humans[I].StrengthInBestRanger;
    Place[I] := Humans[I].PlaceInRating;
    Rank[I] := Humans[I].Rank;
    PirateRank[I] := Humans[I].PirateRank;
    Power[I] := Humans[I].Strength;
  end;
  try
    // The non-active human is best on money, place and rank, the active one on strength; the
    // values are beyond anything the game produces, so other humans cannot be better.
    First.WealthInBestRanger := 0.1;
    Second.WealthInBestRanger := 5;
    First.StrengthInBestRanger := 5;
    Second.StrengthInBestRanger := 0.2;
    First.PlaceInRating := 20;
    Second.PlaceInRating := 0;
    First.Rank := 1;
    Second.Rank := 7;
    First.PirateRank := 0;
    Second.PirateRank := 7;
    First.Strength := 100;
    Second.Strength := 1e9;
    if (BestHumanWealthInBestRanger <> 5) or (BestHumanStrengthInBestRanger <> 5)
        or (BestHumanPlaceInRating <> 0) or (HighestHumanRank <> 7) or (HighestHumanPirateRank <> 7)
        or (StrongestHuman <> Second) or not IsHumanHomeStar(Second.HomePlanet.CurrentStar) then
      raise Exception.CreateFmt('Best human: wealth %.2f, strength %.2f, place %d, rank %d, pirate rank %d',
          [BestHumanWealthInBestRanger, BestHumanStrengthInBestRanger, BestHumanPlaceInRating,
           HighestHumanRank, HighestHumanPirateRank]);
  finally
    for I := 0 to 1 do
    begin
      Humans[I].WealthInBestRanger := Wealth[I];
      Humans[I].StrengthInBestRanger := Strength[I];
      Humans[I].PlaceInRating := Place[I];
      Humans[I].Rank := Rank[I];
      Humans[I].PirateRank := PirateRank[I];
      Humans[I].Strength := Power[I];
    end;
  end;
end;

// p1-logic, `param` group: talk texts and radio for the human they concern, and every human's
// storage at a destroyed station. Second is in space and not active, First is docked.
procedure CheckTalkAndStorage(Sequence: Integer; First, Second: TPlayer; Speaker: TShip);
var
  FirstTurns, SecondTurns, FirstCount, SecondCount, Count: Integer;
  Text: WideString;
  Location: TNormalShip;
  Entry: PStorageEntry;
begin
  FirstTurns := First.TurnsSinceLastShipMessage;
  SecondTurns := Second.TurnsSinceLastShipMessage;
  FirstCount := CountPersistentPlayerMessagesFor(First);
  SecondCount := CountPersistentPlayerMessagesFor(Second);
  First.TurnsSinceLastShipMessage := 9;
  Second.TurnsSinceLastShipMessage := 9;
  Speaker.ShowMessageToHuman(Second, 'coop probe chatter');
  if (CountPersistentPlayerMessagesFor(Second) <> SecondCount + Ord(not Second.NoTalk))
      or (CountPersistentPlayerMessagesFor(First) <> FirstCount)
      or (Second.TurnsSinceLastShipMessage <> 9 * Ord(Second.NoTalk)) or (First.TurnsSinceLastShipMessage <> 9) then
    raise Exception.CreateFmt('Day %d: chatter: the second human got %d, the first %d; counters %d and %d',
        [Sequence, CountPersistentPlayerMessagesFor(Second) - SecondCount, CountPersistentPlayerMessagesFor(First) - FirstCount,
         Second.TurnsSinceLastShipMessage, First.TurnsSinceLastShipMessage]);
  First.TurnsSinceLastShipMessage := FirstTurns;
  Second.TurnsSinceLastShipMessage := SecondTurns;
  // The texts a non-active human would see: built from its own relations, without errors.
  if Speaker is TNormalShip then
    TNormalShip(Speaker).SelectSituationalMessage(False, Second);
  Text := Speaker.GetSpaceInfoTextFor(Second);
  if Pos(Speaker.GetName, Text) <> 1 then
    raise Exception.CreateFmt('Day %d: tooltip for the second human: %s', [Sequence, Text]);
  if Speaker.GetGreetingTextFor(Second) = '' then
    raise Exception.CreateFmt('Day %d: no greeting for the second human', [Sequence]);
  // A storage entry of the second human at a location that is destroyed goes with it (a bare
  // ship stands in for the station: TShip.Destroy does the cleanup, TRuins needs a star).
  Location := TNormalShip.Create;
  New(Entry);
  Entry.LocationOwner := Location;
  Entry.SlotIndex := 0;
  Entry.Item := nil;
  Second.StorageEntries.Add(Entry);
  Count := Second.StorageEntries.Count;
  Location.Free;
  if (Second.StorageEntries.Count <> Count - 1) or (Second.StorageEntries.IndexOf(Entry) >= 0) then
    raise Exception.CreateFmt('Day %d: the second human''s storage at a destroyed station stayed (%d entries, was %d)',
        [Sequence, Second.StorageEntries.Count, Count]);
  LogGameMessage(gllInfo, 'probe', Format('Day %d: talk texts and storage ok for the non-active human %d', [Sequence, Second.Id]));
end;

procedure CheckBookkeeping(Sequence: Integer);
var
  First, Second: TPlayer;
  Speaker, Ship: TShip;
  I, FirstCount, SecondCount, FirstDays: Integer;
begin
  First := TPlayer(Galaxy.HumanPlayers[0]);
  Second := OrderedHuman;
  if BookkeepingDay <> 0 then
  begin
    if First.DepositDayCount <> BookkeepingDeposit + Sequence - BookkeepingDay then
      raise Exception.CreateFmt('Day %d: the first human''s deposit counted %d days, expected %d',
          [Sequence, First.DepositDayCount, BookkeepingDeposit + Sequence - BookkeepingDay]);
    LogGameMessage(gllInfo, 'probe', Format('Day %d: deposit days %d', [Sequence, First.DepositDayCount]));
    Exit;
  end;
  if (GetPlayer <> First) or not Second.InNormalSpace then
  begin
    if Sequence >= 3 then
      raise Exception.CreateFmt('Day %d: the second human is not in space', [Sequence]);
    Exit;
  end;
  for I := 0 to Galaxy.HumanPlayers.Count - 1 do
    if (Galaxy.HumanPlayers[I] <> Pointer(Second)) and TPlayer(Galaxy.HumanPlayers[I]).InNormalSpace then
      raise Exception.CreateFmt('Day %d: human %d is in space too', [Sequence, I + 1]);
  Speaker := nil;
  for I := 0 to Second.CurrentStar.Ships.Count - 1 do
  begin
    Ship := TShip(Second.CurrentStar.Ships[I]);
    if not IsHumanPlayer(Ship) and not Ship.NoTalk and Ship.InNormalSpace then
    begin
      Speaker := Ship;
      Break;
    end;
  end;
  if Speaker = nil then
    raise Exception.CreateFmt('Day %d: nobody to talk to in the second human''s star', [Sequence]);
  FirstCount := CountPersistentPlayerMessagesFor(First);
  SecondCount := CountPersistentPlayerMessagesFor(Second);
  Speaker.NotifyMoneyDemand(Second, 'coop probe answer', 54321);
  Speaker.NotifyPartnerBreak(Second);
  if (CountPersistentPlayerMessagesFor(Second) <> SecondCount + 2) or (CountPersistentPlayerMessagesFor(First) <> FirstCount) then
    raise Exception.CreateFmt('Day %d: radio messages: the second human got %d, the first %d (expected 2 and 0)',
        [Sequence, CountPersistentPlayerMessagesFor(Second) - SecondCount, CountPersistentPlayerMessagesFor(First) - FirstCount]);
  if Galaxy.ShipTypeCounts[rstBusinessCenter] = 0 then
    raise Exception.Create('The galaxy has no business center');
  Second.DebtAmount := 1000;
  Second.DebtDueTurn := Galaxy.CurrentTurn;
  Second.DebtDefaultCount := 0;
  First.DepositAmount := 5000;
  First.DebtAmount := 0;
  FirstDays := First.DepositDayCount;
  FirstCount := CountPersistentPlayerMessagesFor(First);
  SecondCount := CountPersistentPlayerMessagesFor(Second);
  Galaxy.ProcessBankDebtAndDeposits;
  if (Second.DebtDefaultCount <> 1) or (Second.DebtAmount <= 1000) or (Second.DebtDueTurn <= Galaxy.CurrentTurn)
      or (Second.DepositDayCount <> 0) or (CountPersistentPlayerMessagesFor(Second) <> SecondCount + 1)
      or (First.DebtDefaultCount <> 0) or (First.DepositDayCount <> FirstDays + 1)
      or (CountPersistentPlayerMessagesFor(First) <> FirstCount) then
    raise Exception.CreateFmt('Day %d: bank: second debt %d, defaults %d, due %d, deposit days %d, %d new messages; '
        + 'first defaults %d, deposit days %d (was %d), %d new messages',
        [Sequence, Second.DebtAmount, Second.DebtDefaultCount, Second.DebtDueTurn, Second.DepositDayCount,
         CountPersistentPlayerMessagesFor(Second) - SecondCount, First.DebtDefaultCount, First.DepositDayCount, FirstDays,
         CountPersistentPlayerMessagesFor(First) - FirstCount]);
  CheckBestHuman(First, Second);
  CheckTalkAndStorage(Sequence, First, Second, Speaker);
  // A non-active human's asteroid kill counts for it: the counter is its own, the first human's
  // money and counter stay as they were.
  FirstDays := First.AchievementStats.AsteroidsDestroyed;
  I := First.Money;
  SecondCount := Second.AchievementStats.AsteroidsDestroyed;
  Second.CurrentStar.ProcessPlayerAsteroidKill(Second, 100, Second.Position, 1);
  if (Second.AchievementStats.AsteroidsDestroyed <> SecondCount + 1)
      or (First.AchievementStats.AsteroidsDestroyed <> FirstDays) or (First.Money <> I) then
    raise Exception.CreateFmt('Day %d: asteroid kill: second counter %d (was %d), first counter %d (was %d), money %d (was %d)',
        [Sequence, Second.AchievementStats.AsteroidsDestroyed, SecondCount, First.AchievementStats.AsteroidsDestroyed,
         FirstDays, First.Money, I]);
  LogGameMessage(gllInfo, 'probe', Format('Day %d: radio and bank ok for the non-active human %d (speaker %d, debt %d)',
      [Sequence, Second.Id, Speaker.Id, Second.DebtAmount]));
  Second.DebtAmount := 0;
  Second.DebtDueTurn := 0;
  BookkeepingDay := Sequence;
  BookkeepingDeposit := First.DepositDayCount;
end;

procedure RunCoopSaveProbe;
var
  Directory, Role, Path, State, Ack: string;
  Seeded: Boolean;
  Humans: Integer;
  Observer: TStringList;
  Sequence, PreviousTurn, Attempt, Days, I: Integer;
  Started, Elapsed: QWord;
begin
  Directory := GetEnvironmentVariable('SR_COOP_PROBE_DIR');
  Role := GetEnvironmentVariable('SR_COOP_PROBE_ROLE');
  if not DirectoryExists(Directory) or ((Role <> 'host') and (Role <> 'viewer')) then
    raise Exception.Create('Missing save probe directory or role');
  Directory := IncludeTrailingPathDelimiter(Directory);
  if not SameFileName(ExcludeTrailingPathDelimiter(GameUserDirectory), Directory + Role) then
    raise Exception.Create('The save probe needs a separate profile for each process');
  Observer := TStringList.Create;
  try
    CoopForcedGenerationSeed := StrToIntDef(GetEnvironmentVariable('SR_COOP_PROBE_SEED'), 0);
    // The fixed-seed run compares with the unmodified game, so it keeps one human.
    Seeded := GetEnvironmentVariable('SR_COOP_PROBE_SEED') <> '';
    NewGameHumans := StrToIntDef(GetEnvironmentVariable('SR_COOP_PROBE_PLAYERS'), 0);
    BusyMode := not Seeded and (NewGameHumans >= 3) and (GetEnvironmentVariable('SR_COOP_PROBE_BUSY') = '1');
    HoleMode := not Seeded and not BusyMode and (NewGameHumans >= 3) and (GetEnvironmentVariable('SR_COOP_PROBE_HOLE') = '1');
    QuestMode := not Seeded and not BusyMode and not HoleMode and (NewGameHumans >= 2) and (GetEnvironmentVariable('SR_COOP_PROBE_QUEST') = '1');
    PiratesMode := not Seeded and not BusyMode and not HoleMode and not QuestMode and (NewGameHumans >= 2)
        and (GetEnvironmentVariable('SR_COOP_PROBE_PIRATES') = '1');
    BenchStars := StrToIntDef(GetEnvironmentVariable('SR_COOP_PROBE_BENCH'), 0);
    BenchMode := not Seeded and not BusyMode and not HoleMode and not QuestMode and not PiratesMode
        and (NewGameHumans = 4) and (BenchStars in [1, 2, 4]);
    if BusyMode or HoleMode then
      Days := 25
    else if BenchMode then
      // Leaving the start star takes about 12 days.
      Days := 30
    else if QuestMode or PiratesMode then
      Days := 20
    else
      Days := 5;
    if Seeded then
      Humans := 1
    else if NewGameHumans > 1 then
      Humans := NewGameHumans
    else
      Humans := 2;
    if Role = 'host' then
    begin
      if NewGameHumans > 1 then
        CoopNewGamePlayers := NewGameHumans;
      CoopTestTerron := QuestMode;
      CoopTestHole := QuestMode or HoleMode;
      CoopTestPirates := PiratesMode;
      GenerateCampaign;
      if QuestMode then
        CheckTestTerronAndHole('in the new game');
      if NewGameHumans > 1 then
      begin
        CheckHumanPlayers('new game', Humans);
        CheckNewGameHumans;
        OrderedHuman.OrderTakeoff;
        if PiratesMode then
        begin
          // God mode keeps the humans alive (ApplyDamage makes a human's damage 0); the
          // pirates still pick and shoot them.
          Galaxy.GodModEnabled := 1;
          for I := 0 to Galaxy.HumanPlayers.Count - 1 do
            if Galaxy.HumanPlayers[I] <> Pointer(OrderedHuman) then
              TPlayer(Galaxy.HumanPlayers[I]).OrderTakeoff;
        end;
        if HoleMode then
          TPlayer(Galaxy.HumanPlayers[2]).OrderTakeoff;
        if BenchMode then
        begin
          Galaxy.GodModEnabled := 1;
          for I := 0 to Galaxy.HumanPlayers.Count - 1 do
            if Galaxy.HumanPlayers[I] <> Pointer(OrderedHuman) then
              TPlayer(Galaxy.HumanPlayers[I]).OrderTakeoff;
        end;
        if BusyMode then
        begin
          // As TTextQuestPlayerInterface.AdvanceDays leaves it after a 3-day quest played
          // while others could act.
          ExpectedDebt := 3;
          TPlayer(Galaxy.HumanPlayers[2]).TimeDebt := ExpectedDebt;
          TPlayer(Galaxy.HumanPlayers[2]).TimeDebtFresh := True;
        end;
      end
      else
        CheckHumanPlayers('new game');
      if not Seeded and (NewGameHumans <= 1) then
      begin
        CheckPlayerSwitch;
        CheckHumanPlayers('player switch');
        JoinSavedHuman;
        CheckSavedHuman('join');
      end;
      CheckProtectedStateNotMasked;
    end;
    PreviousTurn := -1;
    // A human who joined after the galaxy half has ended this day's turn already.
    if Role = 'host' then
      CarriedHandOvers := Galaxy.HotSeatPassed;
    for Sequence := 1 to Days do
    begin
      Path := Directory + 'day-' + IntToStr(Sequence) + '.sav';
      Ack := Path + '.ack';
      if Role = 'host' then
      begin
        PreviousTurn := Galaxy.CurrentTurn;
        RememberStarDays;
        if Seeded then
        begin
          // As before co-op, so the fingerprint compares with the unmodified game.
          CalculatePlayerStarTurnAndWait;
          CalculateGalaxyTurnAndWait;
        end
        else
          PlayHotSeatDay(Sequence);
        if Galaxy.CurrentTurn <> PreviousTurn + 1 then
          raise Exception.Create('Host day did not advance');
        CheckStarDays(Sequence);
        if not Seeded then
        begin
          CheckDetailedStars(Sequence);
          if NewGameHumans > 1 then
            CheckHumanStarsDeferred(Sequence)
          else
            CheckDeferredStar(Sequence);
          if BusyMode then
            CheckBusyHumans(Sequence)
          else if HoleMode then
            CheckHoleDive(Sequence, Sequence = Days)
          else if QuestMode then
            CheckTestQuestOffer(Sequence)
          else if PiratesMode then
            CheckTestPirates(Sequence)
          else if BenchMode then
            CheckBench(Sequence, Sequence = Days)
          else
          begin
            CheckSavedHumanOrder(Sequence);
            if NewGameHumans > 1 then
              CheckBookkeeping(Sequence);
          end;
        end;
        // The follow target only has to survive the save: set it for the save and clear it
        // after the comparison, so it does not steer the second human.
        // Not in busy mode: the jumping human's saves are also played in the UI, where the
        // follow target would turn into an order at its End Turn.
        if not Seeded and not BusyMode and not HoleMode and not QuestMode and not PiratesMode and not BenchMode then
          OrderedHuman.FollowTarget := GetPlayer;
        SaveManagerReturnScreenId := CurrentScreenId;
        Started := GetTickCount64;
        if not SaveGameToFile(Path, 'Co-op spectator probe') then
          raise Exception.Create('Could not queue snapshot');
        SaveWriter.WaitForIdle(High(Cardinal));
        if not FileExists(Path) then
          raise Exception.Create('Snapshot was not published');
      end
      else
      begin
        WaitForFile(Path);
        CurrentScreenId := screenGameLoad;
        Started := GetTickCount64;
        if not LoadGameFromFile(Path) then
          raise Exception.Create('Could not load ' + Path);
        if (Sequence > 1) and (Galaxy.CurrentTurn <> PreviousTurn + 1) then
          raise Exception.Create('Viewer skipped a day');
        PreviousTurn := Galaxy.CurrentTurn;
      end;
      Elapsed := GetTickCount64 - Started;
      if Role = 'host' then
        LogGameMessage(gllInfo, 'probe', Format('fingerprint,%d,%.8x', [Sequence, GalaxyFingerprint]));
      CheckHumanPlayers(Role + ' day ' + IntToStr(Sequence), Humans);
      if not Seeded and (NewGameHumans <= 1) then
        CheckSavedHuman(Role + ' day ' + IntToStr(Sequence));
      State := StateFields;
      LogGameMessage(gllInfo, 'probe', Format('%s,%d,%d,%s', [Role, Sequence, Elapsed, State]));
      State := State + ' | ' + HumanFields;
      LogGameMessage(gllInfo, 'probe', Role + ' humans: ' + HumanFields);
      if Role = 'host' then
      begin
        WaitForFile(Ack);
        // The viewer renames the file into place; Windows can still hold it briefly.
        Attempt := 0;
        repeat
          try
            Observer.LoadFromFile(Ack);
            Break;
          except
            on EFOpenError do
            begin
              Inc(Attempt);
              if Attempt > 100 then
                raise;
              Sleep(10);
            end;
          end;
        until False;
        if Trim(Observer.Text) <> State then
          raise Exception.Create('Viewer state differs on ' + Path);
        if not Seeded and not BusyMode and not HoleMode and not QuestMode and not PiratesMode and not BenchMode then
          OrderedHuman.FollowTarget := nil;
      end
      else
      begin
        Observer.Text := State;
        Observer.SaveToFile(Ack + '.tmp');
        if not RenameFile(Ack + '.tmp', Ack) then
          raise Exception.Create('Could not acknowledge ' + Path);
      end;
    end;
  finally
    Observer.Free;
  end;
  if QuestMode and (Role = 'host') and (QuestOfferDay = 0) then
    raise Exception.Create('The second human never got to its government');
  if QuestMode and (Role = 'host') then
    CheckTestTerronAndHole(Format('after %d days', [Days]));
  if PiratesMode and (Role = 'host') then
    if (CoopTestPiratePicksOfInactive = 0) or (CoopTestPirateHitsOfInactive = 0) then
      raise Exception.CreateFmt('Pirates picked a non-active human %d times and hit one %d times in %d days',
          [CoopTestPiratePicksOfInactive, CoopTestPirateHitsOfInactive, Days])
    else
      LogGameMessage(gllInfo, 'probe', Format('Test pirates ok: a non-active human picked %d times, hit %d times',
          [CoopTestPiratePicksOfInactive, CoopTestPirateHitsOfInactive]));
  if (Role = 'host') and not Seeded and (NewGameHumans > 1) and not BusyMode and not HoleMode and not QuestMode and not PiratesMode
      and not BenchMode
      and (BookkeepingDay = 0) then
    raise Exception.Create('The radio and bank check never ran');
  if BusyMode and (Role = 'host') and (JumpArrivedDay = 0) then
    raise Exception.Create('The jumping human did not arrive');
  if Days = 5 then
    LogGameMessage(gllInfo, 'probe', 'Completed five consecutive days')
  else
    LogGameMessage(gllInfo, 'probe', Format('Completed %d consecutive days', [Days]));
  RequestedScreenId := screenNone;
  PostLoadScreenId := screenNone;
end;

end.
