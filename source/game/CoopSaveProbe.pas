unit CoopSaveProbe;

{$I GameOptions.inc}

interface

function CoopSaveProbeRequested: Boolean;
procedure RunCoopSaveProbe;

implementation

uses
  Classes, SysUtils, GameSystem, GameDiagnostics, GR_Main, Globals, GlobalsV,
  aCalc, aConst, aGalaxy, aGalaxyStruct, aPlanet, aPlayer, aSaveLoad, fGameSettings, fIntroduction;

function CoopSaveProbeRequested: Boolean;
var
  I: Integer;
begin
  for I := 1 to ParamCount do
    if ParamStr(I) = '--coop-save-probe' then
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

procedure RunCoopSaveProbe;
var
  Directory, Role, Path, State, Ack: string;
  Observer: TStringList;
  Sequence, PreviousTurn: Integer;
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
    if Role = 'host' then
    begin
      GenerateCampaign;
      CheckProtectedStateNotMasked;
    end;
    PreviousTurn := -1;
    for Sequence := 1 to 5 do
    begin
      Path := Directory + 'day-' + IntToStr(Sequence) + '.sav';
      Ack := Path + '.ack';
      if Role = 'host' then
      begin
        PreviousTurn := Galaxy.CurrentTurn;
        CalculatePlayerStarTurnAndWait;
        CalculateGalaxyTurnAndWait;
        if Galaxy.CurrentTurn <> PreviousTurn + 1 then
          raise Exception.Create('Host day did not advance');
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
      State := StateFields;
      LogGameMessage(gllInfo, 'probe', Format('%s,%d,%d,%s', [Role, Sequence, Elapsed, State]));
      if Role = 'host' then
      begin
        WaitForFile(Ack);
        Observer.LoadFromFile(Ack);
        if Trim(Observer.Text) <> State then
          raise Exception.Create('Viewer state differs on ' + Path);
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
  LogGameMessage(gllInfo, 'probe', 'Completed five consecutive days');
  RequestedScreenId := screenNone;
  PostLoadScreenId := screenNone;
end;

end.
