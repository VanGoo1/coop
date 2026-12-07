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

implementation

uses
  Classes, SysUtils, Types, aConst, aMyFunction, aPlayer, CoopSession, GameDiagnostics,
  Globals, GlobalsV, GR_Main, GI_Main, GI_Window, GI_GraphButton, GI_Label, GI_Panel, SE_Space, SE_Ship2, aGalaxy, aShip;

const
  PanelName = 'CoopCapsule';
  PanelWidth = 360;
  PanelHeight = 170;

type
  TCapsulePanelHandler = class
    Screen: TMessageLoopGI;
    procedure CallClicked(Sender: TObjectGI);
  end;

var
  Handler: TCapsulePanelHandler = nil;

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

procedure RefreshCapsulePanel(Screen: TMessageLoopGI; Show: Boolean);
var
  Panel: TPanelGI;
  Human: TPlayer;
  Text: WideString;
  Call: TObjectGI;
begin
  if (Screen = nil) or (Screen.RootUiObject = nil) or (Screen.OverlayPanel = nil) then
    Exit;
  Human := GetPlayer;
  Show := Show and (Human <> nil) and IsHumanInCapsule(Human);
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
  if Human.CapsuleCalled then
    Text := LocalizedText('Coop.CapsuleCalled')
  else
    Text := LocalizedText('Coop.CapsuleDays') + ': ' + IntToStr(Human.CapsuleDaysLeft) + #13#10
        + LocalizedText('Coop.CapsuleFee') + ': ' + IntToStr(Human.CapsuleRescueFee(False));
  SetLabel(Panel, 'CoopCapsuleText', Text);
  SetLabel(Panel, 'CoopCapsuleCallText', LocalizedText('Coop.CapsuleCall') + ': '
      + IntToStr(Human.CapsuleRescueFee(True)));
  Call := Panel.FindByNameRecursive('CoopCapsuleCall');
  if Call <> nil then
    Call.SetActive(not Human.CapsuleCalled);
  Call := Panel.FindByNameRecursive('CoopCapsuleCallText');
  if Call <> nil then
    Call.SetActive(not Human.CapsuleCalled);
  Panel.SetActive(True);
  Panel.UpdateAbsolutePosition;
  Panel.UpdateSubtreeHitBounds;
  FullFrameRedrawRequested := True;
end;

function ShowCapsuleWrecks: Integer;
var
  I: Integer;
  Ship: TShip;
begin
  Result := 0;
  if (PlayerStar = nil) or (SpaceProcess = nil) or (SpaceProcess.Space = nil) then
    Exit;
  for I := 0 to PlayerStar.Ships.Count - 1 do
  begin
    Ship := PlayerStar.Ships[I];
    if not IsHumanInCapsule(Ship) or (Ship.Graphic = nil) or not Ship.InNormalSpace then
      Continue;
    Inc(Result);
    Ship.Graphic.SetPosition(Ship.Position);
    Ship.Graphic.SetAlpha(CoopCapsuleAlpha);
    if Ship.Graphic is TShip2SE then
      TShip2SE(Ship.Graphic).SetTailMode(0);
    if Ship.Graphic.Space = nil then
    begin
      Ship.Graphic.AttachToSpace(SpaceProcess.Space);
      LogGameMessage(gllInfo, 'capsule', WideFormat('The wreck of %s is shown at %.0f,%.0f in %s',
          [TPlayer(Ship).Name, Ship.Position.X, Ship.Position.Y, PlayerStar.Name]));
    end;
  end;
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

finalization
  FreeAndNil(Handler);

end.
