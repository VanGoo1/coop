unit fCoopCapsule;

{$I GameOptions.inc}

// Co-op rescue capsule panel (DECISIONS.md 2026-12-07). On the star map, while the active human
// sits in its rescue capsule, a small window in the game's message box style shows the days until
// the rescue service comes and its fee, and a button that calls it now for twice the fee
// (TPlayer.CallRescueNow; a client sends it to the host as ckCapsuleCall).

interface

uses GI_MessageLoop;

// Shows (Show and the active human is in its capsule) or hides the panel over Screen.
procedure RefreshCapsulePanel(Screen: TMessageLoopGI; Show: Boolean);
// Puts the wrecks of the rescue capsules in the active human's star back into the star map's
// space, a little faded and with their engines dark: the day's film took the destroyed ships out
// of it. Returns how many there are.
function ShowCapsuleWrecks: Integer;
// Takes the capsules' sprites out of space again (the star map stops taking orders).
procedure HidePods;

implementation

uses
  Classes, SysUtils, Types, aConst, aMyFunction, aPlayer, CoopSession, GameDiagnostics,
  Globals, GlobalsV, GR_Main, GI_Main, GI_Window, GI_GraphButton, GI_Label, GI_Panel, SE_Space, SE_Ship2, SE_Process, aGalaxy, aShip;

const
  PanelName = 'CoopCapsule';
  PanelWidth = 360;
  PanelHeight = 170;

type
  TCapsulePanelHandler = class
    Screen: TMessageLoopGI;
    procedure CallClicked(Sender: TObjectGI);
  end;

const
  // The capsule's sprite in space: the largest of the game's rotating item containers.
  CoopCapsuleSprite = 'Item.c3_0';

var
  Handler: TCapsulePanelHandler = nil;
  Pods: TList = nil;

function DarkText: Cardinal;
begin
  Result := CurrentPixelFormat.PackRgbBytes(8, 28, 35);
end;

function NewLabel(Parent: TObjectGI; const Name: WideString; X, Y, W, H: Integer; Big: Boolean): TLabelGI;
begin
  Result := TLabelGI.Create(Parent);
  Result.SetName(Name);
  Result.HitTestDisabled := True;
  if Big then
    Result.SetFontName(SmoothBigFontName)
  else
    Result.SetFontName(NormalFontName);
  Result.SetPosition(Classes.Point(X, Y));
  Result.SetSize(Classes.Point(W, H));
  Result.SetTextColor(DarkText);
  Result.SetWordWrapEnabled(True);
  Result.SetTextAlignX(taxLeft);
  Result.SetTextAlignY(tayTop);
end;

function BuildPanel(Screen: TMessageLoopGI): TPanelGI;
var
  Window: TWindowGI;
  Size: TPoint;
  Button: TGraphButtonGI;
  Path: WideString;
begin
  if Handler = nil then
    Handler := TCapsulePanelHandler.Create;
  Result := TPanelGI.Create(Screen.OverlayPanel);
  Result.SetName(PanelName);
  Window := TWindowGI.Create(Result);
  Window.SetDepth(1);
  Window.SetConfigPath('Style.Window.' + GiResourceSuffix + 'MessageBox');
  Window.SetSize(Classes.Point(PanelWidth, PanelHeight));
  Window.UpdateAutoGeometry;
  Size := Window.ClientSize;
  Result.SetSize(Size);
  Result.SetPosition(Classes.Point(12, GameScreenHeight - Size.Y - 80));

  NewLabel(Result, 'CoopCapsuleTitle', 30, 22, Size.X - 60, 28, True).SetText(LocalizedText('Coop.Capsule'));
  NewLabel(Result, 'CoopCapsuleText', 30, 52, Size.X - 60, Size.Y - 52 - 66, False);

  Button := TGraphButtonGI.Create(Result);
  Button.SetName('CoopCapsuleCall');
  Path := 'GI,Bm.FormMessageBox.' + GiResourceSuffix + 'Ok';
  Button.SetImageNormalPath(Path + 'N');
  Button.SetImageNormalActivePath(Path + 'A');
  Button.SetImageDownPath(Path + 'D');
  Button.SetSize(Button.GetMaxStateImageSize);
  Button.SetPosition(Classes.Point(30, Size.Y - 58));
  Button.HitKind := gbhRect;
  Button.UpOnlyDown := True;
  Button.ClickSound := 'Sound.ButtonClick';
  Button.UpdateStateImagePlacement;
  Button.UpdateStateVisuals;
  Button.UpCallback := Handler.CallClicked;
  NewLabel(Result, 'CoopCapsuleCallText', 30 + Button.GetMaxStateImageSize.X + 10, Size.Y - 52,
      Size.X - 70 - Button.GetMaxStateImageSize.X, 40, False);
end;

procedure SetLabel(Panel: TObjectGI; const Name: WideString; const Text: WideString);
var
  Control: TObjectGI;
begin
  Control := Panel.FindByNameRecursive(Name);
  if (Control is TLabelGI) and (TLabelGI(Control).GetText <> Text) then
    TLabelGI(Control).SetText(Text);
end;

// The first teammate whose capsule Human carries, nil if none.
function FirstCarriedCapsule(Human: TPlayer): TPlayer;
var
  I: Integer;
begin
  Result := nil;
  if (Human = nil) or (Galaxy = nil) then
    Exit;
  for I := 0 to Galaxy.HumanPlayers.Count - 1 do
    if IsHumanInCapsule(Galaxy.HumanPlayers[I]) and (TPlayer(Galaxy.HumanPlayers[I]).CapsuleCarrier = Human) then
    begin
      Result := TPlayer(Galaxy.HumanPlayers[I]);
      Exit;
    end;
end;

function CapsuleText(const Key: WideString; const Ranger: WideString; Money: Integer): WideString;
begin
  Result := LocalizedText(Key);
  ReplaceTextToken(Result, '<Ranger>', Ranger, '');
  ReplaceTextToken(Result, '<Money>', IntToStr(Money), '');
end;

procedure RefreshCapsulePanel(Screen: TMessageLoopGI; Show: Boolean);
var
  Panel: TPanelGI;
  Human, Carried: TPlayer;
  Text: WideString;
  Call: TObjectGI;
  CanCall: Boolean;
begin
  if (Screen = nil) or (Screen.RootUiObject = nil) or (Screen.OverlayPanel = nil) then
    Exit;
  Human := GetPlayer;
  Carried := FirstCarriedCapsule(Human);
  Show := Show and (Human <> nil) and (IsHumanInCapsule(Human) or (Carried <> nil));
  Panel := TPanelGI(Screen.OverlayPanel.FindByNameRecursive(PanelName));
  if not Show then
  begin
    if (Panel <> nil) and Panel.Active then
    begin
      Panel.SetActive(False);
      FullFrameRedrawRequested := True;
    end;
    Exit;
  end;
  if Panel = nil then
    Panel := BuildPanel(Screen);
  Handler.Screen := Screen;
  CanCall := IsHumanInCapsule(Human) and not Human.CapsuleCalled;
  if not IsHumanInCapsule(Human) then
    // A teammate's capsule on this ranger's board (DECISIONS.md 2026-12-07, step 3).
    Text := CapsuleText('Coop.CapsuleOnBoard', Carried.Name, Carried.CapsuleCarryFee)
  else if Human.CapsuleCalled then
    Text := LocalizedText('Coop.CapsuleCalled')
  else
  begin
    Text := LocalizedText('Coop.CapsuleDays') + ': ' + IntToStr(Human.CapsuleDaysLeft) + #13#10
        + LocalizedText('Coop.CapsuleFee') + ': ' + IntToStr(Human.CapsuleRescueFee(False));
    if Human.CapsuleCarrier <> nil then
      Text := CapsuleText('Coop.CapsuleCarried', Human.CapsuleCarrier.Name, Human.CapsuleCarryFee) + #13#10 + Text;
  end;
  SetLabel(Panel, 'CoopCapsuleText', Text);
  SetLabel(Panel, 'CoopCapsuleCallText', LocalizedText('Coop.CapsuleCall') + ': '
      + IntToStr(Human.CapsuleRescueFee(True)));
  Call := Panel.FindByNameRecursive('CoopCapsuleCall');
  if Call <> nil then
    Call.SetActive(CanCall);
  Call := Panel.FindByNameRecursive('CoopCapsuleCallText');
  if Call <> nil then
    Call.SetActive(CanCall);
  // The text takes the button's room when there is no button.
  Call := Panel.FindByNameRecursive('CoopCapsuleText');
  if Call <> nil then
    if CanCall then
      Call.SetSize(Classes.Point(Panel.ClientSize.X - 60, Panel.ClientSize.Y - 52 - 66))
    else
      Call.SetSize(Classes.Point(Panel.ClientSize.X - 60, Panel.ClientSize.Y - 52 - 16));
  Panel.SetActive(True);
  Panel.UpdateAbsolutePosition;
  Panel.UpdateSubtreeHitBounds;
  FullFrameRedrawRequested := True;
end;

// The capsules' own sprites: a rotating grey container of the game's items ('Item.c3_N'), made
// when the star map starts taking orders and taken away when it stops (the film shows the wreck).
procedure HidePods;
var
  I: Integer;
  Pod: TObjectSE;
begin
  for I := 0 to Pods.Count - 1 do
  begin
    Pod := TObjectSE(Pods[I]);
    if Pod.Space <> nil then
      Pod.DetachFromSpace;
    ReleaseSpaceObject(Pod);
  end;
  Pods.Clear;
end;

function ShowCapsuleWrecks: Integer;
var
  I: Integer;
  Ship: TShip;
  Pod: TObjectSE;
begin
  Result := 0;
  HidePods;
  if (PlayerStar = nil) or (SpaceProcess = nil) or (SpaceProcess.Space = nil) then
    Exit;
  for I := 0 to PlayerStar.Ships.Count - 1 do
  begin
    Ship := PlayerStar.Ships[I];
    // A capsule on a teammate's board is not out in space.
    if not IsCapsuleInSpace(Ship) or (Ship.Graphic = nil) then
      Continue;
    Inc(Result);
    // The ship stays in space, unseen, where clicks on the capsule find it.
    Ship.Graphic.SetPosition(Ship.Position);
    Ship.Graphic.SetAlpha(0);
    if Ship.Graphic is TShip2SE then
      TShip2SE(Ship.Graphic).SetTailMode(0);
    if Ship.Graphic.Space = nil then
      Ship.Graphic.AttachToSpace(SpaceProcess.Space);
    Pod := nil;
    RetainSpaceObject(Pod, CreateSpaceObjectByName('Container', CoopCapsuleSprite, Classes.Point(0, 0)));
    Pod.SetPosition(Ship.Position);
    Pod.AttachToSpace(SpaceProcess.Space);
    Pods.Add(Pod);
  end;
  if Result > 0 then
    LogGameMessage(gllInfo, 'capsule', WideFormat('%d rescue capsules shown in %s', [Result, PlayerStar.Name]));
end;

procedure TCapsulePanelHandler.CallClicked(Sender: TObjectGI);
var
  Human: TPlayer;
begin
  Human := GetPlayer;
  if (Human = nil) or not Human.CallRescueNow then
    Exit;
  if CoopRole = crClient then
    CoopSendCapsuleCall;
  RefreshCapsulePanel(Screen, True);
end;

initialization
  Pods := TList.Create;

finalization
  FreeAndNil(Handler);
  FreeAndNil(Pods);

end.
