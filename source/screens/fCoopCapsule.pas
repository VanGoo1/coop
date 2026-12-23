unit fCoopCapsule;

{$I GameOptions.inc}

// Co-op rescue capsule panel (DECISIONS.md 2026-12-07). On the star map, while the active human
// sits in its rescue capsule, a small window in the game's message box style shows the days until
// the rescue service comes and its fee, and a button that calls it now for twice the fee
// (TPlayer.CallRescueNow; a client sends it to the host as ckCapsuleCall).

interface

uses EC_Struct, GI_MessageLoop, aEFilm;

// Shows (Show and the active human is in its capsule) or hides the panel over Screen.
procedure RefreshCapsulePanel(Screen: TMessageLoopGI; Show: Boolean);
// Puts the wrecks of the rescue capsules in the active human's star back into the star map's
// space, a little faded and with their engines dark: the day's film took the destroyed ships out
// of it. Returns how many there are.
function ShowCapsuleWrecks: Integer;
// The same during a day's film, after each of its steps: the film draws the ship of a ranger in its
// capsule as any other one. A pod is there from the moment the ship is destroyed, and to the end of the
// film of the day in which the capsule is rescued or taken on board; the active human's capsule panel
// comes with its pod. FirstStep: the film begins. Returns how many pods there are.
function UpdateFilmPods(Screen: TMessageLoopGI; Film: TEFilm; FirstStep: Boolean): Integer;
// Takes the capsules' sprites out of space again (the star map stops taking orders, a film ends).
procedure HidePods;
// Where the pods shown now are.
function PodCount: Integer;
function PodPosition(Index: Integer): EC_Struct.TPointF;

implementation

uses
  Classes, Math, SysUtils, Types, aConst, aMyFunction, aPlayer, CoopSession, GameDiagnostics,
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
  // The human of each pod.
  PodHumans: array of Cardinal;
  // The capsules out in space as the last film or the order screen showed them: one that is gone in the
  // galaxy at the end of a film's day was still there during that day.
  Shown: array[0..MaxHumanPlayers - 1] of record
    HumanId, StarId: Cardinal;
    Turn: Integer;
    Position: EC_Struct.TPointF;
  end;
  // The film's ship of a human destroyed in its day was seen in space (then it is gone: destroyed).
  SeenAlive: array[0..MaxHumanPlayers - 1] of Boolean;
  FilmPanelShown: Boolean = False;
  // The rescue service called on this copy: the next day's copy may not have it yet.
  CalledDay: Integer = -1;
  CalledCapsule: Integer = -1;

function RescueCalled(Human: TPlayer): Boolean;
begin
  Result := Human.CapsuleCalled
      or ((CalledCapsule = Human.CapsuleDay) and (CalledDay >= 0) and (Galaxy.CurrentTurn - CalledDay in [0, 1]));
end;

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
  CanCall := IsHumanInCapsule(Human) and not RescueCalled(Human);
  if not IsHumanInCapsule(Human) then
    // A teammate's capsule on this ranger's board (DECISIONS.md 2026-12-07, step 3).
    Text := CapsuleText('Coop.CapsuleOnBoard', Carried.Name, Carried.CapsuleCarryFee)
  else if RescueCalled(Human) then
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

// The capsules' own sprites: a rotating grey container of the game's items ('Item.c3_N').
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
  SetLength(PodHumans, 0);
end;

function PodCount: Integer;
begin
  Result := Pods.Count;
end;

function PodPosition(Index: Integer): EC_Struct.TPointF;
begin
  Result := TObjectSE(Pods[Index]).Position;
end;

procedure AddPod(Human: TPlayer; Position: EC_Struct.TPointF);
var
  Pod: TObjectSE;
begin
  Pod := nil;
  RetainSpaceObject(Pod, CreateSpaceObjectByName('Container', CoopCapsuleSprite, Classes.Point(0, 0)));
  Pod.SetPosition(Position);
  Pod.AttachToSpace(SpaceProcess.Space);
  Pods.Add(Pod);
  Insert(Human.Id, PodHumans, Length(PodHumans));
end;

procedure NoteShown(Human: TPlayer; Turn: Integer; Position: EC_Struct.TPointF);
var
  Index: Integer;
begin
  Index := Galaxy.HumanPlayers.IndexOf(Human);
  if (Index < 0) or (Index > High(Shown)) then
    Exit;
  Shown[Index].HumanId := Human.Id;
  Shown[Index].StarId := PlayerStar.Id;
  Shown[Index].Turn := Turn;
  Shown[Index].Position := Position;
end;

procedure HideShip(Scene: TObjectSE);
begin
  if Scene = nil then
    Exit;
  Scene.SetAlpha(0);
  if Scene is TShip2SE then
    TShip2SE(Scene).SetTailMode(0);
end;

function UpdateFilmPods(Screen: TMessageLoopGI; Film: TEFilm; FirstStep: Boolean): Integer;
var
  I, J: Integer;
  Human: TPlayer;
  Obj: TEFilmObj;
  Scene: TObjectSE;
  Position: EC_Struct.TPointF;
  Pod, HasPod, OwnPod: Boolean;
begin
  if FirstStep then
  begin
    HidePods;
    FillChar(SeenAlive, SizeOf(SeenAlive), 0);
  end;
  Result := 0;
  if (Film = nil) or (Galaxy = nil) or (Galaxy.HumanPlayers.Count < 2) or (PlayerStar = nil) or (SpaceProcess = nil)
      or (SpaceProcess.Space = nil) then
    Exit;
  OwnPod := False;
  for I := 0 to Min(Galaxy.HumanPlayers.Count - 1, High(Shown)) do
  begin
    Human := TPlayer(Galaxy.HumanPlayers[I]);
    Obj := Film.FindObjectById('Ship2', Human.Id);
    if Obj <> nil then
      Scene := Obj.SceneObject
    else
      Scene := nil;
    Position := Human.Position;
    Pod := False;
    if IsCapsuleInSpace(Human) and (Human.CurrentStar = PlayerStar) then
    begin
      if Human.CapsuleDay < Film.Turn then
        Pod := True
      else if Human.CapsuleDay = Film.Turn then
      begin
        if (Scene <> nil) and Scene.IsAttachedToSpace then
          SeenAlive[I] := True
        else
          Pod := SeenAlive[I];
      end;
      if Pod then
        NoteShown(Human, Film.Turn, Position);
    end
    // Rescued or taken on board in this film's day: a capsule to its end.
    else if (Shown[I].HumanId = Human.Id) and (Shown[I].StarId = PlayerStar.Id)
        and ((Shown[I].Turn = Film.Turn) or (Shown[I].Turn = Film.Turn - 1))
        and not (IsHumanInCapsule(Human) and (Human.CapsuleDay >= Film.Turn)) then
    begin
      Pod := True;
      Position := Shown[I].Position;
      // The next film has it no more.
      Shown[I].Turn := Film.Turn - 1;
    end;
    if not Pod then
      Continue;
    HideShip(Scene);
    HasPod := False;
    for J := 0 to High(PodHumans) do
      if PodHumans[J] = Human.Id then
        HasPod := True;
    if not HasPod then
    begin
      AddPod(Human, Position);
      LogGameMessage(gllInfo, 'capsule', WideFormat('The capsule of %s is shown in the film of day %d in %s%s',
          [Human.Name, Film.Turn, PlayerStar.Name, Copy(' from its start', 1, 15 * Ord(FirstStep))]));
    end;
    if Human = GetPlayer then
      OwnPod := IsHumanInCapsule(Human);
  end;
  Result := Pods.Count;
  if FirstStep or (OwnPod <> FilmPanelShown) then
  begin
    FilmPanelShown := OwnPod;
    RefreshCapsulePanel(Screen, OwnPod);
  end;
end;

function ShowCapsuleWrecks: Integer;
var
  I: Integer;
  Ship: TShip;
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
    HideShip(Ship.Graphic);
    if Ship.Graphic.Space = nil then
      Ship.Graphic.AttachToSpace(SpaceProcess.Space);
    AddPod(TPlayer(Ship), Ship.Position);
    NoteShown(TPlayer(Ship), Galaxy.CurrentTurn, Ship.Position);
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
  CalledDay := Galaxy.CurrentTurn;
  CalledCapsule := Human.CapsuleDay;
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
