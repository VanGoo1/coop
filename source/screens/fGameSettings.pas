unit fGameSettings;

{$I GameOptions.inc}

interface

uses
  Types,
  EC_Thread,
  aConst,
  aGalaxyStruct;

type

  TThreadCreateNewGame = class;

  TThreadCreateNewGame = class(TThreadEC)
  protected
    procedure WaitForCalculation;
  public
    StartOnIntroduction: Boolean;
    PlayerRace: TOwnerId;
    DifficultyLevels: TGalaxyDifficultyLevels;
    CaptainPortraitIndex: Integer;
    PlayerName: WideString;
    CharacterPreset: Integer;
    // Lobby choices per slot; slot 0 is set only by a server's room (p8-slots): then it, not the
    // new game screen, makes human 0.
    Guests: array[0..MaxHumanPlayers - 1] of TCoopRangerChoice;
    StartingItemTypes: array[0..1] of Byte;
    StartingSkills: array[0..1] of TPilotSkill;
    IronWill: Boolean;
    procedure Execute; override;
  end;

implementation

uses
  CoopAutotest,
  GameDiagnostics,
  Classes,
  GameEvents,
  SysUtils,
  Math,
  EC_Str,
  EC_Struct,
  GI_GraphButton,
  GI_Edit,
  GI_PanelScrollBar,
  GI_Main,
  GR_Main,
  Globals,
  GlobalsV,
  aMyFunction,
  fFilmFile,
  GI_GAI,
  GR_DX,
  aGalaxy,
  aPlayer,
  aPlanet,
  aRanger,
  aShip,
  aItem,
  aKling,
  aRuins,
  fIntroduction,
  ThreadCalc,
  aScript;

procedure TThreadCreateNewGame.WaitForCalculation;
var
  Events: array[0..1] of TGameEventHandle;
begin
  Events[0] := StopEvent;
  Events[1] := TurnCalculationThread.IdleEvent;
  if WaitGameEvents(Length(Events), @Events, False, INFINITE) = WAIT_OBJECT_0 then
    TurnCalculationThread.RequestStop;
  TurnCalculationThread.WaitForIdle(INFINITE);
end;

procedure TThreadCreateNewGame.Execute;
const
  InitialDominatorShipMask = [stKling];
var
  I, J, K, N: Integer;
  Star, OtherStar: TStar;
  Planet: TPlanet;
  Constellation: TConstellation;
  Ship: TShip;
  Ranger: TRanger;
  SpecialStar: TStar;
  HomePlanet: TPlanet;
  ReservedGuests: Integer;
  Preset, StartItemType: Integer;
  Distance, MaximumDistance: Integer;
  EdgeDistance, OtherEdgeDistance: Single;
  Skill: Byte;
  Entry: PStorageEntry;
  Item: TEquipment;
  Player: TPlayer;
  Stage, Value: Integer;
  Saved: TObject;
  Center: TPointF;
  StartStar: TStar;
  OwnerId: TOwnerId;
  NameLists: array[TOwnerId] of TList;
  FailureContext: string;
  DifficultyText: UnicodeString;
  StartedAt: QWord;
  Hole: THole;
  Angle, Radius: Single;
  Pirate: TShip;
  PirateCount: Integer;
  StationKind: TShipType;
  Station: TRuins;

  function StartingPlanet(First: TPlanet; Race: TOwnerId): TPlanet;
  var
    I: Integer;
    Star, StartStar: TStar;
    Center: TPointF;
    Score: Single;
  begin
    Result := First;
    if Galaxy.CustomRules.StartInCenter then
    begin
      Center.X := GalaxySizeX * 0.5;
      Center.Y := GalaxySizeY * 0.5;
      StartStar := Result.CurrentStar;
      Score :=
          PointDistanceSquared(Center, StartStar.Position)
              - (StartStar.Planets.Count - StartStar.CountPlanetsByOwner(oiUninhabited)) * 10
              - PointDistanceSquared(SpecialStar.Position, StartStar.Position) * 0.25;
      for I := 0 to Galaxy.Stars.Count - 1 do
      begin
        Star := Galaxy.Stars[I];
        if (Star <> SpecialStar) and (Star <> StartStar) and (Star.CountPlanetsByOwner(RaceToOwner(Race)) >= 2) then
          if PointDistanceSquared(Center, Star.Position)
                  - (Star.Planets.Count - Star.CountPlanetsByOwner(oiUninhabited)) * 10
                  - PointDistanceSquared(SpecialStar.Position, Star.Position) * 0.25
              < Score then
          begin
            StartStar := Star;
            Score :=
                PointDistanceSquared(Center, Star.Position)
                    - (Star.Planets.Count - Star.CountPlanetsByOwner(oiUninhabited)) * 10
                    - PointDistanceSquared(SpecialStar.Position, Star.Position) * 0.25;
          end;
      end;
      if StartStar <> Result.CurrentStar then
        for I := 0 to StartStar.Planets.Count - 1 do
          if TPlanet(StartStar.Planets[I]).OwnerId = RaceToOwner(Race) then
          begin
            Result := StartStar.Planets[I];
            Break;
          end;
    end;
  end;

  function GuestPlanet(Race: TOwnerId): TPlanet;
  var
    S, P: Integer;
    SystemStar: TStar;
    Candidate: TPlanet;
  begin
    if Race = PlayerRace then Exit(HomePlanet);
    Result := nil;
    for S := 0 to Galaxy.Stars.Count - 1 do
    begin
      SystemStar := Galaxy.Stars[S];
      for P := 0 to SystemStar.Planets.Count - 1 do
      begin
        Candidate := SystemStar.Planets[P];
        if (Candidate.OwnerId <> oiUninhabited) and (Candidate.RaceId = Race) then
        begin
          if Result = nil then Result := Candidate;
          if (SystemStar.ControlFaction = sfCoalition) and (Candidate.OwnerId = Race) then
            Exit(StartingPlanet(Candidate, Race));
        end;
      end;
    end;
    if Result <> nil then Exit;
    raise Exception.Create('No starting planet for ' + string(OwnerInfo[Race].InternalName));
  end;

  // The career a character preset gives; the new game rolls it before and after
  // InitializePlayerAtPlanet, which resets it.
  procedure RollCareer(Human: TPlayer; CareerPreset: Integer);
  begin
    case CareerPreset of
      1:
      begin
        Human.PreferredCareer := rcWarrior;
        Human.CareerStatus[rcWarrior] := NextRandomIntRange(70, 90, Galaxy.RandomState);
        Human.CareerStatus[rcPirate] := (100 - Human.CareerStatus[rcWarrior]) div NextRandomIntRange(2, 3, Galaxy.RandomState);
        Human.CareerStatus[rcTrader] := 100 - Human.CareerStatus[rcWarrior] - Human.CareerStatus[rcPirate];
      end;
      2:
      begin
        Human.PreferredCareer := rcWarrior;
        Human.CareerStatus[rcWarrior] := NextRandomIntRange(60, 70, Galaxy.RandomState);
        Human.CareerStatus[rcPirate] := (100 - Human.CareerStatus[rcWarrior]) div NextRandomIntRange(3, 4, Galaxy.RandomState);
        Human.CareerStatus[rcTrader] := 100 - Human.CareerStatus[rcWarrior] - Human.CareerStatus[rcPirate];
      end;
      3:
      begin
        Human.PreferredCareer := rcTrader;
        Human.CareerStatus[rcTrader] := NextRandomIntRange(70, 90, Galaxy.RandomState);
        Human.CareerStatus[rcPirate] := (100 - Human.CareerStatus[rcTrader]) div NextRandomIntRange(2, 3, Galaxy.RandomState);
        Human.CareerStatus[rcWarrior] := 100 - Human.CareerStatus[rcTrader] - Human.CareerStatus[rcPirate];
      end;
      4:
      begin
        Human.PreferredCareer := rcPirate;
        Human.CareerStatus[rcPirate] := NextRandomIntRange(60, 70, Galaxy.RandomState);
        Human.CareerStatus[rcTrader] := (100 - Human.CareerStatus[rcPirate]) div NextRandomIntRange(2, 3, Galaxy.RandomState);
        Human.CareerStatus[rcWarrior] := 100 - Human.CareerStatus[rcPirate] - Human.CareerStatus[rcTrader];
      end;
      5:
      begin
        Human.PreferredCareer := rcPirate;
        Human.CareerStatus[rcPirate] := NextRandomIntRange(70, 90, Galaxy.RandomState);
        Human.CareerStatus[rcTrader] := (100 - Human.CareerStatus[rcPirate]) div NextRandomIntRange(2, 3, Galaxy.RandomState);
        Human.CareerStatus[rcWarrior] := 100 - Human.CareerStatus[rcPirate] - Human.CareerStatus[rcTrader];
      end;
    end;
  end;

  procedure AddGuest(Slot: Integer);
  var
    Guest: TPlayer;
    Home: TPlanet;
    CareerPreset: Integer;
    StartSystem: TStar;
  begin
    Home := HomePlanet;
    CareerPreset := CharacterPreset;
    Guest := TPlayer.Create;
    Guest.PortraitFaceId := CaptainPortraitIndex;
    if Guests[Slot].Name <> '' then
    begin
      Home := GuestPlanet(Guests[Slot].Race);
      CareerPreset := Guests[Slot].Preset;
      Guest.PortraitFaceId := Guests[Slot].Portrait;
    end;
    RollCareer(Guest, CareerPreset);
    Guest.InitializePlayerAtPlanet(Home, GalaxyDifficultyTuning[Galaxy.DifficultyLevels[1]].StartingPlayerMoney, CareerPreset);
    RollCareer(Guest, CareerPreset);
    Galaxy.AddHuman(Guest);
    Home.ChangeRelationToRanger(Guest, 100);
    if Guests[Slot].Name = '' then
      Guest.Name := PlayerName + ' ' + IntToStr(Slot + 1)
    else
    begin
      Guest.Name := Guests[Slot].Name;
      // If every home of this race was conquered, embark at the host's centre.
      if Guest.CurrentStar.ControlFaction <> sfCoalition then
      begin
        Guest.CurrentStar.Ships.Remove(Guest);
        Guest.CurrentPlanet := HomePlanet;
        Guest.CurrentStar := HomePlanet.CurrentStar;
        Guest.CurrentStar.Ships.Add(Guest);
      end;
      StartSystem := Guest.CurrentStar;
      StartSystem.RefreshShipTypeCounts;
      if StartSystem.ShipTypeCounts[rstRangerCenter] = 0 then
        TRuins.Create.Init(rstRangerCenter, StartSystem, '');
      // The start script (MS_Begin) needs all three at the ranger's start star, as the first human's has.
      if StartSystem.ShipTypeCounts[rstScienceBase] = 0 then
        TRuins.Create.Init(rstScienceBase, StartSystem, '');
      if StartSystem.ShipTypeCounts[rstMedicalBase] = 0 then
        TRuins.Create.Init(rstMedicalBase, StartSystem, '');
    end;
  end;

begin
  Stage := 0;
  StartedAt := GetTickCount64;
  // Co-op (checklist p6-owner): the scripts a new galaxy starts are the whole galaxy's, not the
  // first human's: the start scripts MS_* (started by ScriptRun from script code early in the
  // generation) and the global ones of the new game's context (PC_part*, PC_final, ...). One
  // instance per human, such as the start script's, is not done yet.
  ScriptsStartUnowned := True;
  try
  try
    if IsStopRequested then
      Exit;
    // A server's first ranger is its guest's (p8-slots), as the room has it (p9-room).
    if Guests[0].Name <> '' then
    begin
      PlayerName := Guests[0].Name;
      PlayerRace := Guests[0].Race;
      CharacterPreset := Guests[0].Preset;
      CaptainPortraitIndex := Guests[0].Portrait;
      for I := 0 to 1 do
      begin
        StartingSkills[I] := Guests[0].Skills[I];
        StartingItemTypes[I] := 42 + Guests[0].Items[I];
      end;
    end;
    // $133F and $FCFF selects nearest rounding, single x87 precision and masked exceptions.
    // Fixed-precision CPUs retain their native precision through FPC.
    ClearExceptions(False);
    SetExceptionMask([exInvalidOp, exDenormalized, exZeroDivide, exOverflow, exUnderflow, exPrecision]);
    SetRoundMode(rmNearest);
    SetPrecisionMode(pmSingle);
    NewGameGenerationStage := 0;
    PlayerStarDayPrepared := True;
    Galaxy := TGalaxy.Create;
    for Skill := 0 to 7 do
      Galaxy.DifficultyLevels[Skill] := DifficultyLevels[Skill];
    Galaxy.CustomRules.Enabled :=
        (NewGameSettingsConfig.CountParamsByPath('UseCustomRules') > 0)
            and ParseEnabledNameGI(NewGameSettingsConfig.GetParamByPathOrMarker('UseCustomRules'));
    if Galaxy.CustomRules.Enabled and (NewGameSeedText <> '') then
    begin
      Galaxy.GenerationSeed := ExtractDigitsToIntW(NewGameSeedText);
      Galaxy.RandomState := Galaxy.GenerationSeed;
    end;
    if AutotestNewGameSeed <> 0 then
    begin
      Galaxy.GenerationSeed := AutotestNewGameSeed;
      Galaxy.RandomState := Galaxy.GenerationSeed;
      AutotestNewGameSeed := 0;
    end;
    NewGameSeedText := '';
    Galaxy.SetCheatPoints(0);
    if not Galaxy.CustomRules.Enabled then
    begin
      Galaxy.CustomRules.DominatorStrength := 0;
      Galaxy.CustomRules.DominatorAggression := 0;
      Galaxy.CustomRules.DominatorSpawn := 0;
      Galaxy.CustomRules.PirateAggression := 0;
      Galaxy.CustomRules.CoalitionAggression := 0;
      Galaxy.CustomRules.AsteroidModifier := 8;
      Galaxy.CustomRules.SunDamageModifier := 8;
      Galaxy.CustomRules.ExtraInventions := 0;
      Galaxy.CustomRules.AcrynModifier := 16;
      Galaxy.CustomRules.NodeDropModifier := 8;
      Galaxy.CustomRules.ArcadeDropValueModifier := 8;
      Galaxy.CustomRules.DropValueModifier := 8;
      Galaxy.CustomRules.AgriculturalPlanetWeight := 1;
      Galaxy.CustomRules.MixedPlanetWeight := 1;
      Galaxy.CustomRules.IndustrialPlanetWeight := 1;
      Galaxy.CustomRules.ExtraRangers := 0;
      Galaxy.CustomRules.ArcadeHitpointsModifier := 8;
      Galaxy.CustomRules.ArcadeDamageModifier := 8;
      Galaxy.CustomRules.AIJunkTolerance := 7;
      Galaxy.CustomRules.ChaoticRandom := False;
      Galaxy.CustomRules.UnrestrictedEquipmentKnowledge := False;
      Galaxy.CustomRules.StationsNearStars := False;
      Galaxy.CustomRules.FullStationTargeting := False;
      Galaxy.CustomRules.SpecialShips := False;
      Galaxy.CustomRules.ZeroStartingExperience := False;
      Galaxy.CustomRules.ArcadeBattleRoyale := False;
      Galaxy.CustomRules.DominatorRacialWeapons := False;
      Galaxy.CustomRules.MaxRangeMissiles := False;
      Galaxy.CustomRules.OldHyperspace := False;
      Galaxy.CustomRules.PirateNodes := False;
      Galaxy.CustomRules.AIUseShops := False;
      Galaxy.CustomRules.StationsUseShop := False;
      Galaxy.CustomRules.DuplicateArtefacts := False;
      Galaxy.CustomRules.HullGrowth := 0;
      Galaxy.CustomRules.ArcadeEquipmentChange := False;
      Galaxy.CustomRules.OldSpeedCalculation := False;
      Galaxy.CustomRules.OldMissileBonuses := False;
    end
    else
    begin
      with NewGameSettingsConfig.GetBlockByPath('CustomRules') do
      begin
        Value := StrToInt(GetParamByPath('KlingStrength'));
        if Value < 0 then
        begin
          Value := 0;
          for Skill := 0 to 7 do
            Value := Value + Galaxy.DifficultyLevels[Skill];
        end;
        Galaxy.CustomRules.DominatorStrength := Value;
        Value := StrToInt(GetParamByPath('KlingAggro'));
        if Value < 0 then
        begin
          Value := 0;
          for Skill := 0 to 7 do
            Value := Value + Galaxy.DifficultyLevels[Skill];
        end;
        Galaxy.CustomRules.DominatorAggression := Value;
        Value := StrToInt(GetParamByPath('KlingSpawn'));
        if Value < 0 then
        begin
          Value := 0;
          for Skill := 0 to 7 do
            Value := Value + Galaxy.DifficultyLevels[Skill];
        end;
        Galaxy.CustomRules.DominatorSpawn := Value;
        Value := StrToInt(GetParamByPath('PirateAggro'));
        if Value < 0 then
          Galaxy.CustomRules.PirateAggression := Galaxy.DifficultyLevels[0] * 8
        else
          Galaxy.CustomRules.PirateAggression := Value;
        Galaxy.CustomRules.CoalitionAggression := StrToInt(GetParamByPath('CoalAggro'));
        Galaxy.CustomRules.AsteroidModifier := StrToInt(GetParamByPath('AsteroidMod'));
        Galaxy.CustomRules.SunDamageModifier := StrToInt(GetParamByPath('SunDamageMod'));
        Galaxy.CustomRules.ExtraInventions := StrToInt(GetParamByPath('ExtraInventions'));
        Galaxy.CustomRules.AcrynModifier := StrToInt(GetParamByPath('AkrinMod'));
        Galaxy.CustomRules.NodeDropModifier := StrToInt(GetParamByPath('NodeDropMod'));
        Galaxy.CustomRules.ArcadeDropValueModifier := StrToInt(GetParamByPath('ABDropValueMod'));
        Galaxy.CustomRules.DropValueModifier := StrToInt(GetParamByPath('DropValueMod'));
        Galaxy.CustomRules.AgriculturalPlanetWeight := StrToInt(GetParamByPath('AgPlanets'));
        Galaxy.CustomRules.MixedPlanetWeight := StrToInt(GetParamByPath('MiPlanets'));
        Galaxy.CustomRules.IndustrialPlanetWeight := StrToInt(GetParamByPath('InPlanets'));
        Galaxy.CustomRules.ExtraRangers := StrToInt(GetParamByPath('ExtraRangers'));
        Galaxy.CustomRules.ArcadeHitpointsModifier := StrToInt(GetParamByPath('ABHitpointsMod'));
        Galaxy.CustomRules.ArcadeDamageModifier := StrToInt(GetParamByPath('ABDamageMod'));
        Galaxy.CustomRules.AIJunkTolerance := StrToInt(GetParamByPath('AITolerateJunk'));
        Galaxy.CustomRules.ChaoticRandom := ParseEnabledNameGI(GetParamByPathOrMarker('RndChaotic'));
        Galaxy.CustomRules.UnrestrictedEquipmentKnowledge := ParseEnabledNameGI(GetParamByPathOrMarker('EqKnowledgeUnRestricted'));
        Galaxy.CustomRules.StationsNearStars := ParseEnabledNameGI(GetParamByPathOrMarker('RuinsNearStars'));
        Galaxy.CustomRules.FullStationTargeting := ParseEnabledNameGI(GetParamByPathOrMarker('RuinsTargettingFull'));
        Galaxy.CustomRules.SpecialShips := ParseEnabledNameGI(GetParamByPathOrMarker('SpecialShipsInGame'));
        Galaxy.CustomRules.ZeroStartingExperience := ParseEnabledNameGI(GetParamByPathOrMarker('ZeroStartExp'));
        Galaxy.CustomRules.ArcadeBattleRoyale := ParseEnabledNameGI(GetParamByPathOrMarker('ABattleRoyale'));
        Galaxy.CustomRules.DominatorRacialWeapons := ParseEnabledNameGI(GetParamByPathOrMarker('KlingRacialWeapons'));
        Galaxy.CustomRules.StartInCenter := ParseEnabledNameGI(GetParamByPathOrMarker('StartCenter'));
        Galaxy.CustomRules.MaxRangeMissiles := ParseEnabledNameGI(GetParamByPathOrMarker('MaxRangeMissiles'));
        Galaxy.CustomRules.OldHyperspace := ParseEnabledNameGI(GetParamByPathOrMarker('OldHyper'));
        Galaxy.CustomRules.PirateNodes := ParseEnabledNameGI(GetParamByPathOrMarker('PirateNodes'));
        Galaxy.CustomRules.AIUseShops := ParseEnabledNameGI(GetParamByPathOrMarker('AIUseShops'));
        Galaxy.CustomRules.StationsUseShop := ParseEnabledNameGI(GetParamByPathOrMarker('RuinsUseShop'));
        Galaxy.CustomRules.DuplicateArtefacts := ParseEnabledNameGI(GetParamByPathOrMarker('DuplicateArts'));
        Galaxy.CustomRules.HullGrowth := StrToInt(GetParamByPathOrMarker('HullGrowth'));
        Galaxy.CustomRules.ArcadeEquipmentChange := ParseEnabledNameGI(GetParamByPathOrMarker('ABChangeEq'));
        Galaxy.CustomRules.OldSpeedCalculation := ParseEnabledNameGI(GetParamByPathOrMarker('OldSpeedCalc'));
        Galaxy.CustomRules.OldMissileBonuses := ParseEnabledNameGI(GetParamByPathOrMarker('OldMissileBonuses'));
      end;
    end;
    DifficultyText := '';
    for Skill := Low(DifficultyLevels) to High(DifficultyLevels) do
    begin
      if DifficultyText <> '' then
        DifficultyText := DifficultyText + ',';
      DifficultyText := DifficultyText + IntToStr(DifficultyLevels[Skill]);
    end;
    LogGameMessage(
        gllInfo,
        'game',
        'Generating new game; seed='
            + IntToStr(Integer(Galaxy.GenerationSeed))
            + '; stars='
            + IntToStr(GalaxyStarCount)
            + '; difficulty=['
            + DifficultyText
            + ']; custom rules='
            + BoolToStr(Galaxy.CustomRules.Enabled, True)
    );
    Galaxy.GenerationMachineHash := ComputeMachineFingerprintCRC;
    Galaxy.InitializeCampaignState;
    NewGameGenerationStage := 1;
    PlayerStar := nil;
    Stage := 1;
    if IsStopRequested then
      Exit;
    for I := 1 to GalaxyStarCount do
    begin
      Star := TStar.Create;
      Galaxy.Stars.Add(Star);
    end;
    Galaxy.GenerateGalaxyLayout(PlayerRace);
    Stage := 2;
    if IsStopRequested then
      Exit;
    for I := 0 to Galaxy.Stars.Count - 1 do
    begin
      Star := Galaxy.Stars[I];
      Star.BackgroundImage := -1;
    end;
    Stage := 3;
    if IsStopRequested then
      Exit;
    TStar(Galaxy.Stars[0]).BackgroundImage := 14;
    TStar(Galaxy.Stars[1]).BackgroundImage := 5;
    TStar(Galaxy.Stars[2]).BackgroundImage := 70;
    TStar(Galaxy.Stars[3]).BackgroundImage := 11;
    TStar(Galaxy.Stars[4]).BackgroundImage := 3;
    TStar(Galaxy.Stars[70]).BackgroundImage := 72;
    TStar(Galaxy.Stars[71]).BackgroundImage := 72;
    for I := 0 to 5 do
    begin
      repeat
        J := NextRandomIntRange(0, Galaxy.Stars.Count - 1, Galaxy.RandomState);
        Star := Galaxy.Stars[J];
      until Star.BackgroundImage < 0;
      Star.BackgroundImage := 50 + I;
    end;
    Stage := 4;
    if IsStopRequested then
      Exit;
    for I := 0 to Galaxy.Stars.Count - 1 do
    begin
      Star := Galaxy.Stars[I];
      if Star.BackgroundImage < 0 then
        Star.BackgroundImage := NextRandomIntRange(0, 15, Galaxy.RandomState);
    end;
    Stage := 5;
    if IsStopRequested then
      Exit;
    NewGameGenerationStage := 2;
    SpecialStar := nil;
    HomePlanet := nil;
    MaximumDistance := 0;
    N := 0;
    for I := 0 to Galaxy.Stars.Count - 1 do
    begin
      Star := Galaxy.Stars[I];
      if Star <> SpecialStar then
        Star.GenerateSystemContents(False)
      else
      begin
        Star.BackgroundImage := 71;
        Star.GenerateSystemContents(True);
      end;
      if HomePlanet = nil then
        for J := 0 to Star.Planets.Count - 1 do
        begin
          Planet := Star.Planets[J];
          if RaceToOwner(PlayerRace) = Planet.OwnerId then
          begin
            HomePlanet := Planet;
            Inc(N);
            if N = 1 then
              Continue;
            for K := I + 1 to Galaxy.Stars.Count - 1 do
            begin
              OtherStar := Galaxy.Stars[K];
              Distance := Round(PointDistance(OtherStar.Position, HomePlanet.CurrentStar.Position));
              if Distance > MaximumDistance then
              begin
                MaximumDistance := Distance;
                SpecialStar := OtherStar;
              end
              else if Distance = MaximumDistance then
              begin
                EdgeDistance :=
                    Sqr(Min(GalaxySizeX - SpecialStar.Position.X, SpecialStar.Position.X))
                        + Sqr(Min(GalaxySizeY - SpecialStar.Position.Y, SpecialStar.Position.Y));
                OtherEdgeDistance :=
                    Sqr(Min(GalaxySizeX - OtherStar.Position.X, OtherStar.Position.X))
                        + Sqr(Min(GalaxySizeY - OtherStar.Position.Y, OtherStar.Position.Y));
                if OtherEdgeDistance < EdgeDistance then
                  SpecialStar := OtherStar;
              end;
            end;
            Break;
          end;
        end;
    end;
    TStar(Galaxy.Stars[Galaxy.Stars.Count - 1]).Name := SpecialStar.Name;
    for OwnerId := oiMaloc to oiPirate do
    begin
      NameLists[OwnerId] := TList.Create;
      if LanguageDataConfig.GetBlock('PlanetName').CountBlocks(OwnerInfo[OwnerId].InternalName) > 0 then
      begin
        J := LanguageDataConfig.GetBlock('PlanetName').GetBlock(OwnerInfo[OwnerId].InternalName).GetParamCount;
        for K := 0 to J - 1 do
          NameLists[OwnerId].Add(Pointer(K));
      end;
    end;
    for I := 0 to Galaxy.Stars.Count - 1 do
    begin
      Star := Galaxy.Stars[I];
      for J := 0 to Star.Planets.Count - 1 do
      begin
        Planet := Star.Planets[J];
        if Planet.Name = '' then
        begin
          OwnerId := Planet.OwnerId;
          if I < 5 then
            K := 0
          else if NameLists[OwnerId].Count > 0 then
            K := NextRandomIntRange(0, NameLists[OwnerId].Count - 1, Galaxy.RandomState)
          else
            K := -1;
          if K >= 0 then
          begin
            Planet.Name :=
                LanguageDataConfig
                    .GetBlock('PlanetName')
                    .GetBlock(OwnerInfo[OwnerId].InternalName)
                    .GetParamValue(Integer(NameLists[OwnerId][K]));
            NameLists[OwnerId].Delete(K);
          end
          else
            Planet.Name := Star.Name + '-' + IntToStr(J + 1);
        end;
      end;
    end;
    for OwnerId := oiMaloc to oiPirate do
      NameLists[OwnerId].Free;
    HomePlanet := StartingPlanet(HomePlanet, PlayerRace);
    Galaxy.HideSpecialConstellation;
    Stage := 6;
    if IsStopRequested then
      Exit;
    Galaxy.RefreshTechLevel;
    Galaxy.RebuildStarDistances;
    Stage := 7;
    if IsStopRequested then
      Exit;
    Player := TPlayer.Create;
    Player.PortraitFaceId := CaptainPortraitIndex;
    Planet := HomePlanet;
    PlayerStar := Planet.CurrentStar;
    RollCareer(Player, CharacterPreset);
    Player.InitializePlayerAtPlanet(Planet, GalaxyDifficultyTuning[Galaxy.DifficultyLevels[1]].StartingPlayerMoney, CharacterPreset);
    RollCareer(Player, CharacterPreset);
    SetPlayer(Player, Galaxy);
    GetPlayer.HomePlanet.ChangeRelationToRanger(GetPlayer, 100);
    GetPlayer.Name := PlayerName;
    LastLoadedPlayerName := PlayerName;
    // Menu guests join the playable galaxy after its 300 days of simulated history.
    ReservedGuests := 0;
    if Guests[1].Name <> '' then
      ReservedGuests := CoopNewGamePlayers - 1
    else
      for K := 2 to CoopNewGamePlayers do
        AddGuest(K - 1);
    Stage := 8;
    if IsStopRequested then
      Exit;
    Galaxy.RefreshRangerWealthStats;
    Galaxy.RefreshRangerStrengthStats;
    Stage := 9;
    if IsStopRequested then
      Exit;
    Star := GetPlayer.CurrentStar.StarDistances[Galaxy.Stars.Count - 1].Star;
    Galaxy.CreateDominatorSpawnProxy(Star);
    I := 0;
    while I < Galaxy.Stars.Count do
    begin
      Star := SpecialStar.StarDistances[I].Star;
      if GetPlayer.CurrentStar = Star then
        Inc(I)
      else
      begin
        // Co-op test aid --coop-test-terron: the nearest star instead. The loop still takes
        // the same index, so the Blazer and the Keller keep their stars.
        if CoopTestTerron then
          Star := GetPlayer.CurrentStar.StarDistances[1].Star;
        TerronShip := TKling.Create;
        TerronShip.InitTerron(Star);
        if CoopTestTerron then
        begin
          // The turn counter is still 0 here; the game only tests these for non-zero.
          Galaxy.TerronLandingLockTurn := Max(Galaxy.CurrentTurn, 1);
          Galaxy.TerronWeaponLockTurn := Max(Galaxy.CurrentTurn, 1);
          LogGameMessage(gllInfo, 'test', WideFormat('Terron at star %d %s (start star %d %s), open for landing',
              [Star.Id, Star.Name, GetPlayer.CurrentStar.Id, GetPlayer.CurrentStar.Name]));
        end;
        PieceCreatorTargetStarId := Star.Id;
        Inc(I);
        Break;
      end;
    end;
    while I < Galaxy.Stars.Count do
    begin
      Star := SpecialStar.StarDistances[I].Star;
      if GetPlayer.CurrentStar = Star then
        Inc(I)
      else
      begin
        BlazerShip := TKling.Create;
        BlazerShip.InitBlazer(Star);
        Inc(I);
        Break;
      end;
    end;
    while I < Galaxy.Stars.Count do
    begin
      Star := SpecialStar.StarDistances[I].Star;
      if GetPlayer.CurrentStar = Star then
        Inc(I)
      else
      begin
        KellerShip := TKling.Create;
        KellerShip.InitKeller(Star);
        Break;
      end;
    end;
    Stage := 10;
    if IsStopRequested then
      Exit;
    N := Round(Galaxy.GetInitialDominatorControlPercent * (Galaxy.Stars.Count / 100));
    if N > Galaxy.Stars.Count - 1 then
      N := Galaxy.Stars.Count - 1;
    for I := 0 to N do
    begin
      Star := BlazerShip.CurrentStar.StarDistances[I].Star;
      if (GetPlayer.CurrentStar.Constellation <> Star.Constellation)
          and (GetPlayer.CurrentStar.StarDistances[1].Star <> Star)
          and (Star.Constellation.Id <> 20) then
      begin
        if (BlazerShip.CurrentStar = Star) or (KellerShip.CurrentStar = Star) or (TerronShip.CurrentStar = Star) then
          Star.ControlFaction := sfDominators;
        if ((Galaxy.Constellations.IndexOf(Star.Constellation) >= 5) or (NextRandomUnitFloat(Galaxy.RandomState) >= 0.4))
            and ((N div 2 > I) or (NextRandomUnitFloat(Galaxy.RandomState) < 0.8)) then
          Star.ControlFaction := sfDominators;
      end;
    end;
    Stage := 11;
    if IsStopRequested then
      Exit;
    N := Round((Galaxy.Stars.Count / 100) * GalaxyDifficultyTuning[Galaxy.DifficultyLevels[0]].InitialPirateControlPercent);
    for I := 0 to N do
    begin
      Star := Galaxy.Stars[70];
      Star := Star.StarDistances[I].Star;
      if (GetPlayer.CurrentStar.Constellation <> Star.Constellation)
          and (GetPlayer.CurrentStar.StarDistances[1].Star <> Star)
          and (Star.Constellation.Id <> 20)
          and ((Galaxy.Constellations.IndexOf(Star.Constellation) >= 5) or (NextRandomUnitFloat(Galaxy.RandomState) >= 0.4))
          and ((N div 2 > I) or (NextRandomUnitFloat(Galaxy.RandomState) < 0.8)) then
        Star.ControlFaction := sfPirates;
    end;
    TStar(Galaxy.Stars[70]).ControlFaction := sfPirates;
    TStar(Galaxy.Stars[71]).ControlFaction := sfPirates;
    Stage := 12;
    if IsStopRequested then
      Exit;
    NewGameGenerationStage := 3;
    Galaxy.AssignTextQuestsToPlanets;
    Galaxy.InitializeConstellationDistanceTiers;
    for I := 0 to Galaxy.Constellations.Count - 1 do
    begin
      Constellation := Galaxy.Constellations[I];
      Constellation.ShowToAll(False);
    end;
    for I := 0 to Galaxy.HumanPlayers.Count - 1 do
      Galaxy.OpenHomeSectors(Galaxy.HumanPlayers[I]);
    Stage := 13;
    if IsStopRequested then
      Exit;
    NewGameGenerationStage := 4;
    for I := 0 to Galaxy.Planets.Count - 1 do
    begin
      Planet := Galaxy.Planets[I];
      if (Planet.IsCoalitionOwned or (Planet.OwnerId = oiPirate)) and (Planet.CurrentStar.ControlFaction = sfDominators) then
      begin
        Planet.OwnerId := oiDominator;
        Planet.UpdateOwnerFlags;
      end;
      if (Planet.OwnerId <> oiUninhabited) and (Planet.CurrentStar.ControlFaction = sfPirates) then
      begin
        Planet.OwnerId := oiPirate;
        Planet.UpdateOwnerFlags;
      end;
      case Planet.OwnerId of
        oiMaloc..oiGaal:
        begin
          Planet.SpawnTransport(0, 100);
          Planet.SpawnTransport(0, 100);
          Planet.BuyWarrior(100);
          if Galaxy.Rangers.Count + ReservedGuests < Galaxy.CountFactionStars(sfCoalition) * 1.2 then
          begin
            Planet.BuyRanger(100);
            Galaxy.RefreshRangerStrengthStats;
          end;
        end;
        oiDominator:
          while (Planet.CurrentStar.ShipTypeCounts[stKling] < 10)
              and ((Planet.CurrentStar.SumBestRangerRelativeStrength(InitialDominatorShipMask)
                      < DominatorRetreatStrengthByTier[Planet.CurrentStar.Constellation.HomeDistanceTier])
                  or (Planet.CurrentStar.ShipTypeCounts[stKling] < 8)) do
            Planet.SpawnWeightedDominatorShip;
        oiPirate:
        begin
          Planet.BuyPirate(100);
          Planet.BuyPirate(100);
          Planet.BuyWarrior(100);
          Planet.BuyWarrior(100);
          Planet.BuyWarrior(100);
        end;
      end;
    end;
    Stage := 14;
    if IsStopRequested then
      Exit;
    NewGameGenerationStage := 5;
    TRuins.Create.Init(rstRangerCenter, GetPlayer.CurrentStar, '');
    TRuins.Create.Init(rstScienceBase, GetPlayer.CurrentStar, '');
    TRuins.Create.Init(rstMedicalBase, GetPlayer.CurrentStar, '');
    TRuins.Create.Init(rstPirateBase, GetPlayer.CurrentStar.StarDistances[3].Star, '');
    TRuins.Create.Init(rstBusinessCenter, GetPlayer.CurrentStar.StarDistances[1].Star, '');
    TRuins.Create.Init(rstMilitaryBase, GetPlayer.CurrentStar.StarDistances[2].Star, '');
    Galaxy.UpdateConstellationMilitaryStats;
    Stage := 15;
    if IsStopRequested then
      Exit;
    // Rangers[0] is the first human. Co-op: the other humans have no AI past either.
    for I := 1 to Galaxy.Rangers.Count - 1 do
    begin
      Ranger := Galaxy.Rangers[I];
      if IsHumanPlayer(Ranger) then
        Continue;
      for N := 1 to Round(RemapClamped(NextRandomIntRange(0, 1000, Ranger.RandomState), 0, 1000, 5, 50)) do
        Ranger.SimulateUnseenProgression;
    end;
    Stage := 16;
    if IsStopRequested then
      Exit;
    Galaxy.RunConfigOnStartHandlers;
    NewGameGenerationStage := 6;
    Stage := 17;
    if IsStopRequested or ExitScreenLoop then
      Exit;
    for I := 1 to GalaxyWarmupTurns do
    begin
      if I mod 20 = 0 then
        SysUtils.Sleep(1);
      StartGalaxyTurnCalculation;
      WaitForCalculation;
      if IsStopRequested or ExitScreenLoop then
        Exit;
      StartPlayerStarTurnCalculation;
      WaitForCalculation;
      if IsStopRequested or ExitScreenLoop then
        Exit;
    end;
    Stage := 18;
    if IsStopRequested then
      Exit;
    for K := 1 to ReservedGuests do
    begin
      AddGuest(K);
      Galaxy.OpenHomeSectors(Galaxy.HumanPlayers[K]);
    end;
    if ReservedGuests > 0 then
      Galaxy.RunStartHandlersForGuests;
    // This galaxy half opens the first playable day. Its list of stars waiting
    // for orders must already include the newly created guests' systems.
    StartGalaxyTurnCalculation;
    WaitForCalculation;
    if IsStopRequested or ExitScreenLoop then Exit;
    Galaxy.IronWill := NewGameGenerationThread.IronWill;
    // Co-op (checklist p1-hotseat, step C): every human starts the same way, the first
    // one first, as in the original.
    for K := 0 to Galaxy.HumanPlayers.Count - 1 do
    begin
      Player := TPlayer(Galaxy.HumanPlayers[K]);
      Player.CurrentPlanet := nil;
      Player.DockedTo := nil;
      for I := 0 to Player.CurrentStar.Ships.Count - 1 do
      begin
        Ship := Player.CurrentStar.Ships[I];
        if Ship.TypeId = rstRangerCenter then
        begin
          Player.DockedTo := Ship;
          Break;
        end;
      end;
      if Player.DockedTo = nil then
      begin
        LogGameMessage(
            gllWarning,
            'game',
            'New game has no ranger center in the starting star; choosing a planet; seed=' + IntToStr(Integer(Galaxy.GenerationSeed))
        );
        if Player.CurrentStar.ControlFaction <> sfDominators then
          for I := 0 to Player.CurrentStar.Planets.Count - 1 do
            if TPlanet(Player.CurrentStar.Planets[I]).OwnerId <> oiUninhabited then
            begin
              Player.CurrentPlanet := Player.CurrentStar.Planets[I];
              Break;
            end;
        if Player.CurrentPlanet = nil then
          for I := 0 to Player.CurrentStar.Planets.Count - 1 do
            if TPlanet(Player.CurrentStar.Planets[I]).OwnerId = oiUninhabited then
            begin
              Player.CurrentPlanet := Player.CurrentStar.Planets[I];
              Break;
            end;
        if Player.CurrentPlanet = nil then
          Player.CurrentPlanet := Player.CurrentStar.Planets[0];
      end;
      // Each guest of a room starts with its own skills and items (p9-room); the host's screen
      // chooses those of its own ranger and of the hot-seat's.
      for I := 0 to 1 do
        if (K > 0) and (Guests[K].Name <> '') then
          Inc(Player.BaseSkills[Guests[K].Skills[I]])
        else
          Inc(Player.BaseSkills[StartingSkills[I]]);
      for I := 0 to 1 do
      begin
        StartItemType := StartingItemTypes[I];
        if (K > 0) and (Guests[K].Name <> '') then
          StartItemType := 42 + Guests[K].Items[I];
        case StartItemType of
          43:
          begin
            Item := TFuelTanks.Create;
            (Item as TFuelTanks).Init(Round(FuelTanksBaseSize * EquipmentSizeFactors[4]), 2, Player.OwnerId);
          end;
          44:
          begin
            Item := TEngine.Create;
            (Item as TEngine).Init(Round(EngineBaseSize * EquipmentSizeFactors[3]), 2, Player.OwnerId);
          end;
          45:
          begin
            Item := TRadar.Create;
            (Item as TRadar).Init(Round(RadarBaseSize * EquipmentSizeFactors[3]), 2, Player.OwnerId);
          end;
          46:
          begin
            Item := TScaner.Create;
            (Item as TScaner).Init(Round(ScannerBaseSize * EquipmentSizeFactors[4]), 2, Player.OwnerId);
          end;
          47:
          begin
            Item := TRepairRobot.Create;
            (Item as TRepairRobot).Init(Round(RepairRobotBaseSize * EquipmentSizeFactors[3]), 2, Player.OwnerId);
          end;
          48:
          begin
            Item := TCargoHook.Create;
            (Item as TCargoHook).Init(Round(CargoHookBaseSize * EquipmentSizeFactors[3]), 2, Player.OwnerId);
          end;
          49:
          begin
            Item := TDefGenerator.Create;
            (Item as TDefGenerator).Init(Round(DefGeneratorBaseSize * EquipmentSizeFactors[3]), 2, Player.OwnerId);
          end;
          50:
          begin
            Item := TWeapon.Create;
            (Item as TWeapon)
                .Init(t_IndustrialLaser, Round(WeaponInfos[t_IndustrialLaser].AverageSize * EquipmentSizeFactors[4]), 3, Player.OwnerId);
          end;
          51:
          begin
            Item := TWeapon.Create;
            (Item as TWeapon)
                .Init(
                    t_FragmentationCannon,
                    Round(WeaponInfos[t_FragmentationCannon].AverageSize * EquipmentSizeFactors[3]),
                    2,
                    Player.OwnerId);
          end;
          52:
          begin
            Item := TWeapon.Create;
            (Item as TWeapon).Init(t_Flux, Round(WeaponInfos[t_Flux].AverageSize * EquipmentSizeFactors[2]), 2, Player.OwnerId);
          end;
          53:
          begin
            Item := TWeapon.Create;
            (Item as TWeapon)
                .Init(t_MissileLauncher, Round(WeaponInfos[t_MissileLauncher].AverageSize * EquipmentSizeFactors[3]), 1, Player.OwnerId);
          end;
          54:
          begin
            Item := TWeapon.Create;
            (Item as TWeapon).Init(t_Treton, Round(WeaponInfos[t_Treton].AverageSize * EquipmentSizeFactors[4]), 1, Player.OwnerId);
          end;
        else
          Item := TRadar.Create;
          (Item as TRadar).Init(Round(RadarBaseSize * EquipmentSizeFactors[4]), 2, Player.OwnerId);
        end;
        case Galaxy.DifficultyLevels[7] of
          0: Item.Improve(ikMajor);
          1: Item.Improve(ikMedium);
          2: Item.Improve(ikMinor);
        end;
        GetMem(Entry, SizeOf(Entry^));
        Player.StorageEntries.Add(Entry);
        if Player.DockedTo <> nil then
          Entry.LocationOwner := Player.DockedTo
        else
          Entry.LocationOwner := Player.CurrentPlanet;
        Entry.Item := Item;
        Entry.SlotIndex := 0;
      end;
      Stage := 19;
      if IsStopRequested then
        Exit;
      // Native code passes the last planet visited by the population loop above.
      Preset := CharacterPreset;
      if (K > 0) and (Guests[K].Name <> '') then Preset := Guests[K].Preset;
      Player.ApplyCharacterPreset(Planet, GalaxyDifficultyTuning[Galaxy.DifficultyLevels[1]].StartingPlayerMoney, Preset);
      Player.RefreshStorageBubbles;
    end;
    // Co-op test aid --coop-test-hole: a black hole like the random ones (type 1, an arcade
    // battle inside), placed as the HOLE cheat does: outwards from the home planet, past the
    // safe radius. It leads to the nearest other star that is not the --coop-test-terron one.
    if CoopTestHole then
    begin
      Hole := THole.Create;
      Hole.InitializeGraphic('');
      Hole.HoleType := 1;
      Hole.CreatedTurn := Galaxy.CurrentTurn;
      Hole.ArcadeMapName := '';
      Hole.Star1 := GetPlayer.CurrentStar;
      Hole.Star2 := GetPlayer.CurrentStar.StarDistances[1].Star;
      if (TerronShip <> nil) and (TerronShip.CurrentStar = Hole.Star2) then
        Hole.Star2 := GetPlayer.CurrentStar.StarDistances[2].Star;
      Center := GetPlayer.HomePlanet.GetPosition;
      Angle := ArcTan2(Center.X, -Center.Y);
      Radius := Max(Hole.Star1.SafeRadius + 100, Sqrt(PointDistanceSquared(Center, MakePointF(0, 0))) + 200);
      Hole.Position1 := MakePointF(Sin(Angle) * Radius, -Cos(Angle) * Radius);
      Radius := Hole.Star2.MapDiameter * 0.5 * 0.8;
      Hole.Position2 := MakePointF(0, -Radius);
      Galaxy.Holes.Add(Hole);
      LogGameMessage(gllInfo, 'test', WideFormat('Black hole from star %d %s at (%d, %d) to star %d %s',
          [Hole.Star1.Id, Hole.Star1.Name, Round(Hole.Position1.X), Round(Hole.Position1.Y), Hole.Star2.Id, Hole.Star2.Name]));
    end;
    // Co-op test aid --coop-test-pirates: 4 pirates on the coalition planets of the start star,
    // as the PIRATES cheat makes them (BuyPirate), hostile to every human (relation 0). They
    // take off from their planets on the next days.
    if CoopTestPirates then
    begin
      StartStar := GetPlayer.CurrentStar;
      PirateCount := 0;
      I := 0;
      while (PirateCount < 4) and (I < 4 * StartStar.Planets.Count) do
      begin
        Planet := StartStar.Planets[I mod StartStar.Planets.Count];
        Inc(I);
        if not (Planet.OwnerId in [oiMaloc..oiGaal]) then
          Continue;
        Pirate := TShip(Planet.BuyPirate(100));
        for J := 0 to Galaxy.HumanPlayers.Count - 1 do
          Pirate.RangerRelations[Galaxy.Rangers.IndexOf(Galaxy.HumanPlayers[J])] := Pointer(0);
        Inc(PirateCount);
        LogGameMessage(gllInfo, 'test', WideFormat('Pirate %d %s on planet %s of star %d %s, cargo hook %s',
            [Pirate.Id, Pirate.GetName, Planet.Name, StartStar.Id, StartStar.Name,
             BoolToStr(Pirate.GetCargoHook <> nil, 'yes', 'no')]));
      end;
    end;
    // Co-op test aid --coop-test-stations: the stations a ranger docks at for services.
    if CoopTestStations then
    begin
      StartStar := GetPlayer.CurrentStar;
      for StationKind := rstRangerCenter to rstDominion do
      begin
        if (StationKind = rstPirateBase) and not CoopTestPirateBase then
          Continue;
        if (StationKind = rstDominion) and not CoopTestDominion then
          Continue;
        if StartStar.ShipTypeCounts[StationKind] > 0 then
          Continue;
        Station := TRuins.Create;
        Station.Init(StationKind, StartStar, '');
        LogGameMessage(gllInfo, 'test', WideFormat('Station %d %s (%s) in star %d %s',
            [Station.Id, Station.GetName, ShipTypeNames[StationKind].Name, StartStar.Id, StartStar.Name]));
      end;
    end;
    RunGlobalScriptsForContext(GetPlayer.CurrentStar, 0);
    // Co-op (DECISIONS.md 2026-12-08): the global scripts again for each further human, where they
    // start only the ones every human has for themself (PC_part0, the pirates' offer).
    for I := 1 to Galaxy.HumanPlayers.Count - 1 do
    begin
      Saved := EnterScriptPlayer(Galaxy.HumanPlayers[I]);
      ScriptStartPerHumanPass := True;
      try
        RunGlobalScriptsForContext(TPlayer(Galaxy.HumanPlayers[I]).CurrentStar, 0);
      finally
        ScriptStartPerHumanPass := False;
        LeaveScriptOwner(Saved);
      end;
    end;
    NewGameGenerationStage := 8;
    LogGameMessage(
        gllInfo,
        'game',
        'New game ready; seed='
            + IntToStr(Integer(Galaxy.GenerationSeed))
            + '; turn='
            + IntToStr(Galaxy.CurrentTurn)
            + '; elapsed='
            + IntToStr(GetTickCount64 - StartedAt)
            + ' ms'
    );
  except
    on E: Exception do
    begin
      FailureContext := 'Generating galaxy; stage=' + IntToStr(Stage);
      if Galaxy <> nil then
        FailureContext := FailureContext + ', seed = ' + IntToStr(Integer(Galaxy.GenerationSeed));
      AddGameExceptionContext(E, FailureContext);
      raise;
    end;
  end;
  finally
    ScriptsStartUnowned := False;
  end;
end;

end.
