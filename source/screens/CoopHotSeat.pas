unit CoopHotSeat;

{$I GameOptions.inc}

// Co-op hot-seat on one computer (checklist p1-hotseat). The humans give their orders one
// after another in HumanPlayers order; the day is computed after the last of them, and
// that one starts the next round (it has just seen the film of its star). The screens
// that end a turn ask HotSeatTurnPasses first; when it is True they do only the player's
// own end-of-turn work and call HotSeatPassTurn instead of computing the day.
// Humans who cannot act (hyperspace, days of a text quest: TGalaxy.IsHumanBusy) are skipped
// by the round; the hyperspace screen (fJump) hands the turn over while its human flies.
// A human who went into hyperspace while another one was active gets one turn in hyperspace
// (checklist p2-jump): its departure film, then the hyperspace screen or the hole's arcade
// battle, as the active human would after its film.

// A network client (CoopSession) computes no days: every end of turn "passes", sends the
// client's orders and reopens its screen; the host's next snapshot brings the day.

interface

uses
  aPlayer,
  GlobalsV;

function HotSeatTurnPasses: Boolean;
procedure HotSeatPassTurn(CloseScreen: Boolean = True);

// The screen where Player goes on: the station or planet it is at, or space (also when docked with
// the Terron: its battle starts from the star map).
function PlayerScreen(Player: TPlayer): TGameScreenId;

implementation

uses
  aKling,
  CoopFilms,
  GI_MessageBox,
  GI_MessageLoop,
  GR_DX,
  Globals,
  EC_Struct,
  GameDiagnostics,
  SysUtils,
  ThreadCalc,
  aConst,
  aGalaxy,
  aGalaxyStruct,
  aPlanet,
  aScript,
  aShip,
  CoopSession,
  fEquipmentShop,
  fPanelLoad,
  fShip2,
  fStarMap;

function HotSeatTurnPasses: Boolean;
begin
  Result := (Galaxy <> nil) and (GetPlayer <> nil) and (CoopIsNetworkClient or Galaxy.HotSeatTurnPasses);
end;

function PlayerScreen(Player: TPlayer): TGameScreenId;
begin
  if Player.IsDockedToShip and (Player.DockedTo = TerronShip) then
    Result := screenStarMap
  else if Player.IsDockedToShip then
    Result := screenRuinsTalk
  else if Player.IsOnPlanet then
  begin
    if Player.CurrentPlanet.OwnerId = oiUninhabited then
      Result := screenPlanetNO
    else
      Result := screenPlanet;
  end
  else
    Result := screenStarMap;
end;

// Hands the turn to the next human and opens that human's screen. CloseScreen = False when
// the caller closes the screen itself (TfHangar.TryTakeOff: its callers do).
procedure HotSeatPassTurn(CloseScreen: Boolean);
var
  Screen: TMessageLoopGI;
  NeedsPreparation, Replay, Departure: Boolean;
  Target: TGameScreenId;
  FilmView: TPointF;
  OldStar, FilmStar: TStar;
begin
  Screen := TMessageLoopGI(RegisteredScreens[CurrentScreenId]);
  if CoopIsNetworkClient then
  begin
    if CoopWaitForNextSnapshot then
    begin
      // The caller may still need to close its shutters. The loader opens the
      // location from the host's new day after the current screen has closed.
      if CloseScreen then Screen.RequestClose(1);
      Exit;
    end;
    // The connection was lost, or the host gave the orders back (p4-ui). Restore a usable
    // screen: the client reconnects, or its human gives the orders again.
    Target := PlayerScreen(GetPlayer);
    LogGameMessage(gllInfo, 'net', WideFormat('%s goes back to its orders on a client', [GetPlayer.Name]));
    // The star map's end of turn has left its order mode, so the star map opens again.
    if CloseScreen and (Target = CurrentScreenId) and (Target <> screenStarMap) then
      Exit;
    if Target = screenStarMap then
    begin
      StarMapScreen.ResumeMode := smrNormal;
      ScreenLoadMode := 2;
      PostLoadScreenId := screenStarMap;
      RequestedScreenId := screenLoad;
    end
    else
      RequestedScreenId := Target;
    if CloseScreen then
      Screen.RequestClose(1);
    Exit;
  end;
  if IsTurnCalculationRunning then
    WaitForTurnCalculation;
  // The temporary shop grid belongs to the planet or station of the player who leaves.
  RestoreTemporaryShopStock;
  OldStar := PlayerStar;
  NeedsPreparation := Galaxy.HotSeatHandOver;
  // Busy humans never get the turn: one in hyperspace is owed its departure turn.
  Departure := GetPlayer.InHyperspace;
  // The space background is made for the player star (the original makes it on a jump).
  if PlayerStar <> OldStar then
    Galaxy.GenerateSpaceBackground(PlayerStar.BackgroundImage);
  // The hyperspace screen runs the arrival scripts a day before the landing, while its human
  // is active; one that handed the turn over in hyperspace gets them now, before its orders.
  if not Departure and GetPlayer.CoopArrivalScriptsDue then
  begin
    GetPlayer.CoopArrivalScriptsDue := False;
    LogGameMessage(gllInfo, 'hotseat', WideFormat('%s arrived in %s: arrival scripts',
        [GetPlayer.Name, GetPlayer.CurrentStar.Name]));
    PruneExpiredPersistentPlayerMessages;
    RunGlobalScriptsForContext(GetPlayer.CurrentStar, 3);
  end;
  PlayerHoldShip := GetPlayer;
  RefreshPlayerHoldView(False);
  StarMapWeaponPanelOpen := False;
  Target := PlayerScreen(GetPlayer);
  // The star map opens centred on the new player's ship, as after a jump (fJump).
  SpaceViewPosition := GetPlayer.Position;
  // Checklist p2-film: the new player first watches what happened in its star on the last
  // day (its star ran after the others' orders, into a film of its own). The star map plays
  // it as the film of a computed day; at its end the star prepares the next day and the
  // orders begin, as after any film (TfStarMap.ProcessTurnFilm). The day was computed
  // already, so the replay must not start one (TfStarMap.CoopReplayingFilm).
  // A departure was filmed in the star the ship left (TransitOriginStar), if this human was
  // the film's viewer; it plays with that star as the player star (the star map shows the
  // player star), which becomes the destination again when the film stops
  // (TfStarMap.CoopDepartureReplay). Without such a film (another human watched it, or the
  // star was the active player's) the hyperspace screen comes at once, as after the film.
  if Departure then
  begin
    FilmStar := DepartureStar(GetPlayer);
    Replay := Galaxy.TakePendingStarFilm(FilmStar, GetPlayer, FilmView);
  end
  else
  begin
    FilmStar := GetPlayer.CurrentStar;
    Replay := NeedsPreparation and Galaxy.TakePendingStarFilm(FilmStar, nil, FilmView);
  end;
  if Replay then
  begin
    SpaceViewPosition := FilmView;
    Target := screenStarMap;
    LogGameMessage(gllInfo, 'hotseat', WideFormat('%s watches the film of day %d in %s: %d commands',
        [GetPlayer.Name, PrimaryFilm.Turn, FilmStar.Name, PrimaryFilm.CommandCount]));
    if Departure then
    begin
      PlayerStar := FilmStar;
      Galaxy.GenerateSpaceBackground(PlayerStar.BackgroundImage);
    end;
  end
  else if Departure then
  begin
    StarMapScreen.RequestHyperspaceScreen(Ord(screenStarMap));
    Target := RequestedScreenId;
    LogGameMessage(gllInfo, 'hotseat', WideFormat('%s is in hyperspace to %s: screen %d',
        [GetPlayer.Name, GetPlayer.CurrentStar.Name, Ord(Target)]));
  end;
  // The text names the new active player (<Player>).
  ShowMessageBoxGI(Screen, LocalizedText('Coop.HotSeat.Turn'), mbgOK);
  if Replay then
  begin
    StarMapScreen.ResumeMode := smrTurnFilm;
    StarMapScreen.CoopReplayingFilm := True;
    StarMapScreen.CoopDepartureReplay := Departure;
  end
  else if Departure then
  begin
    // As after a film that ends in hyperspace: the arcade battle or the hyperspace screen
    // goes on with the days (the star is not prepared: the ship waits in hyperspace).
  end
  else if NeedsPreparation then
  begin
    // As at the end of a turn film: in space, planets and ships may ask for a talk while
    // the day is prepared, so the star map waits for it (smrWaitForTurn); elsewhere they
    // cannot, and the preparation is awaited here.
    StartPlayerStarPreparation;
    if Target = screenStarMap then
    begin
      StartScriptRequestThread;
      StarMapScreen.ResumeMode := smrWaitForTurn;
    end
    else
      WaitForTurnCalculation;
  end
  else if Target = screenStarMap then
    StarMapScreen.ResumeMode := smrNormal;
  if Target = screenStarMap then
  begin
    ScreenLoadMode := 2;
    PostLoadScreenId := screenStarMap;
    RequestedScreenId := screenLoad;
  end
  else
    RequestedScreenId := Target;
  if not CloseScreen then
    Exit;
  if ActiveLoadPanel <> nil then
  begin
    if Departure and not Replay then
    begin
      if GetPlayer.Order = soJumpHole then
        ActiveLoadPanel.SelectBackgroundStyle(2)
      else
        ActiveLoadPanel.SelectBackgroundStyle(1);
    end
    else
      ActiveLoadPanel.SelectBackgroundStyle(0);
    ActiveLoadPanel.RefreshBackgroundImages;
    ActiveLoadPanel.StartClosingShutters;
  end
  else
    Screen.RequestClose(1);
  ReleaseAllTextureSurfaces;
end;

end.
