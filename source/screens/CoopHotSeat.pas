unit CoopHotSeat;

{$I GameOptions.inc}

// Co-op hot-seat on one computer (checklist p1-hotseat). The humans give their orders one
// after another in HumanPlayers order; the day is computed after the last of them, and
// that one starts the next round (it has just seen the film of its star). The screens
// that end a turn ask HotSeatTurnPasses first; when it is True they do only the player's
// own end-of-turn work and call HotSeatPassTurn instead of computing the day.
// Humans who cannot act (hyperspace, days of a text quest: TGalaxy.IsHumanBusy) are skipped
// by the round; the hyperspace screen (fJump) hands the turn over while its human flies.

interface

function HotSeatTurnPasses: Boolean;
procedure HotSeatPassTurn(CloseScreen: Boolean = True);

implementation

uses
  GI_MessageBox,
  GI_MessageLoop,
  GR_DX,
  Globals,
  GlobalsV,
  ThreadCalc,
  aConst,
  aGalaxy,
  aGalaxyStruct,
  aPlanet,
  aPlayer,
  aScript,
  fEquipmentShop,
  fPanelLoad,
  fShip2,
  fStarMap;

function HotSeatTurnPasses: Boolean;
begin
  Result := (Galaxy <> nil) and (GetPlayer <> nil) and Galaxy.HotSeatTurnPasses;
end;

// The screen where Player goes on: the station or planet it is at, or space.
function PlayerScreen(Player: TPlayer): TGameScreenId;
begin
  if Player.IsDockedToShip then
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
  NeedsPreparation: Boolean;
  Target: TGameScreenId;
begin
  Screen := TMessageLoopGI(RegisteredScreens[CurrentScreenId]);
  if IsTurnCalculationRunning then
    WaitForTurnCalculation;
  // The temporary shop grid belongs to the planet or station of the player who leaves.
  RestoreTemporaryShopStock;
  NeedsPreparation := Galaxy.HotSeatHandOver;
  PlayerHoldShip := GetPlayer;
  RefreshPlayerHoldView(False);
  StarMapWeaponPanelOpen := False;
  Target := PlayerScreen(GetPlayer);
  // The star map opens centred on the new player's ship, as after a jump (fJump).
  SpaceViewPosition := GetPlayer.Position;
  // The text names the new active player (<Player>).
  ShowMessageBoxGI(Screen, LocalizedText('Coop.HotSeat.Turn'), mbgOK);
  if NeedsPreparation then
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
    ActiveLoadPanel.SelectBackgroundStyle(0);
    ActiveLoadPanel.RefreshBackgroundImages;
    ActiveLoadPanel.StartClosingShutters;
  end
  else
    Screen.RequestClose(1);
  ReleaseAllTextureSurfaces;
end;

end.
