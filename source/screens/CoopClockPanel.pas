unit CoopClockPanel;

{$I GameOptions.inc}

// The clock's controls (checklist p10-clock; DECISIONS.md 2026-12-20): at the bottom right of every
// screen with the main panel, the speed switch above the End Turn button (a plate that carries the
// panel on over its ribbed strip, with 5 raised keys, the chosen one sunk), and the button itself as
// play/pause. A pause shows who made it at the top of the screen.
//
// Keys: Space pauses and goes on during a day's film and in the dialog that waits for the others'
// orders (at a ranger's orders it ends the turn, as always); Pause does it everywhere; + and - of the
// main row step the speed, the numeric keypad's too except where the star map takes orders (p10-orders:
// also during a day's film), where they choose weapons as in the original.
//
// The controls are children of the main panel's bar, so they move, scale and go with it.
// CoopSession calls CoopClockTick every frame, and the key preview after the chat panel's.

interface

uses Types, GI_MessageLoop;

procedure CoopClockTick;
// A key for the clock: True when it took it.
function CoopClockKey(Loop: TMessageLoopGI; Key: Cardinal): Boolean;
// A press of the left button over the dialog that waits for the others' orders (between two films it
// is there for a moment each day) or a screen that closes: the switch and the button work. True when it
// took it.
function CoopClockMouse(Loop: TMessageLoopGI; Message: Cardinal; Point: TPoint): Boolean;
// The switch covers this point of the star map: a click there is no order to fly.
function CoopClockCovers(Loop: TMessageLoopGI; Point: TPoint): Boolean;
// The y under the pause's text at the top of the screen; 0 without one.
function CoopPauseBottom: Integer;
procedure CoopClockRemoveAll;
// A loop that takes a picture of this one as its background follows (the wait for orders).
procedure CoopClockLeave(Loop: TMessageLoopGI);
// Where the End Turn button was last seen on the screen; False before it was.
function CoopClockButton(out Rect: TRect): Boolean;

implementation

uses
  Classes, SysUtils, aConst, CoopSession, GameInput, Globals, GlobalsV, GR_Main, GR_DX, Direct3D9,
  GI_Main, GI_GraphButton, GI_Edit, GI_Image, GI_Label, fPanelMain, fStarMap;

const
  SwitchName = 'CoopClock';
  PauseLabelName = 'CoopClockPause';
  PauseReasonName = 'CoopClockPauseReason';
  PauseTop = 50;
  // The pause's title blinks slowly: one beat, and how faint it gets.
  PauseBeatMs = 1400;
  PauseFaintest = 170;
  PlateName = 'CoopClockPlate';
  // The plate against the End Turn button's corner: it carries the panel's left part on over the
  // ribbed strip and falls to the next block. The keys on it.
  PlateLeft = -23;
  PlateTop = -26;
  KeysLeft = 18;
  KeysTop = 5;
  KeyStep = 16;
  KeysWidth = 90;        // the part that takes the mouse, to the plate's right end

{$I CoopClockPictures.inc}

type
  TCoopSpeedSegment = class(TObjectGI)
    procedure Pressed(Sender: TObjectGI; KeyState: Cardinal; Point: TPoint);
    procedure Entered(Sender: TObjectGI);
    procedure Left(Sender: TObjectGI);
  end;

  TCoopClockSwitch = class;

  // Draws the plate and the keys; takes no mouse (it lies beside the slanted galaxy button).
  TCoopClockPlate = class(TObjectGI)
    Switch: TCoopClockSwitch;
    procedure Draw(ClipRect: TRect); override;
  end;

  // The keys' part of the plate: nothing under it gets a click.
  TCoopClockSwitch = class(TObjectGI)
    Plate: TCoopClockPlate;
    Panel: TfPanelMain;
    BreakButton: TGraphButtonGI;
    // The button's own help, given back when the switch goes.
    BreakHelp: WideString;
    // Its pictures (the pause sign): normal, under the mouse, pressed, pressed under the mouse.
    BreakImages: array[0..3] of WideString;
    ShownSpeed, HoverSpeed: Integer;
    ShownPaused: Boolean;
    procedure ShowPlay(Play: Boolean);
  end;

var
  SpaceHeld: Boolean = False;
  PauseHeld: Boolean = False;
  LastLoop: TMessageLoopGI = nil;
  PlateTexture: IDirect3DTexture9 = nil;
  KeyTextures: array[0..3] of IDirect3DTexture9;   // raised, under the mouse, sunk, sunk in a pause
  // Where the keys and the button are on the screen: the dialog that waits for the orders takes the
  // main panel into its own tree.
  KeyRects: array[1..CoopClockSpeeds] of TRect;
  ButtonRect: TRect;

function LoopAlive(Loop: TMessageLoopGI): Boolean;
begin
  Result := (Loop <> nil) and (MessageLoopStack <> nil) and (MessageLoopStack.IndexOf(Pointer(Loop)) >= 0);
end;

function TopLoop: TMessageLoopGI;
begin
  Result := nil;
  if (MessageLoopStack <> nil) and (MessageLoopStack.Count > 0) then
    Result := TMessageLoopGI(MessageLoopStack[MessageLoopStack.Count - 1]);
end;

function MainPanelOf(Loop: TMessageLoopGI): TfPanelMain;
begin
  Result := nil;
  if (Loop is TMessageLoopGIWithMainPanel) and (Loop.RootUiObject <> nil) and (Loop.ExitCode = 0) then
    Result := TMessageLoopGIWithMainPanel(Loop).MainPanel;
  if (Result <> nil) and ((Result.Panel = nil) or (Result.EndTurnButton = nil)) then
    Result := nil;
end;

function FindSwitch(Panel: TfPanelMain): TCoopClockSwitch;
begin
  Result := TCoopClockSwitch(Panel.EndTurnButton.Parent.FindByNameRecursive(SwitchName));
end;

procedure Redraw(Control: TObjectGI);
begin
  Control.Invalidate;
  if (Control.MessageLoop <> nil) and Control.MessageLoop.ContinuousLoop then
    FullFrameRedrawRequested := True;
end;

function ImagePath(Image: TImageGI): WideString;
begin
  Result := '';
  if Image <> nil then
    Result := Image.GetImagePath;
end;

{ TCoopSpeedSegment }

procedure TCoopSpeedSegment.Pressed(Sender: TObjectGI; KeyState: Cardinal; Point: TPoint);
begin
  CoopSetSpeed(UserValue);
end;

procedure TCoopSpeedSegment.Entered(Sender: TObjectGI);
begin
  TCoopClockSwitch(Parent).HoverSpeed := UserValue;
  Redraw(TCoopClockSwitch(Parent).Plate);
end;

procedure TCoopSpeedSegment.Left(Sender: TObjectGI);
begin
  if TCoopClockSwitch(Parent).HoverSpeed = UserValue then
    TCoopClockSwitch(Parent).HoverSpeed := 0;
  Redraw(TCoopClockSwitch(Parent).Plate);
end;

{ TCoopClockSwitch }

// Paused, the film's button shows the End Turn button's play sign.
procedure TCoopClockSwitch.ShowPlay(Play: Boolean);
begin
  if BreakButton = nil then
    Exit;
  if Play then
  begin
    BreakButton.SetImageNormalPath(ImagePath(Panel.EndTurnButton.ImageNormal));
    BreakButton.SetImageNormalActivePath(ImagePath(Panel.EndTurnButton.ImageNormalActive));
    BreakButton.SetImageDownPath(ImagePath(Panel.EndTurnButton.ImageDown));
    BreakButton.SetImageDownActivePath(ImagePath(Panel.EndTurnButton.ImageDownActive));
  end
  else
  begin
    BreakButton.SetImageNormalPath(BreakImages[0]);
    BreakButton.SetImageNormalActivePath(BreakImages[1]);
    BreakButton.SetImageDownPath(BreakImages[2]);
    BreakButton.SetImageDownActivePath(BreakImages[3]);
  end;
  BreakButton.UpdateStateVisuals(False);
  Redraw(BreakButton);
end;

procedure MakeTextures;

  function Make(Pixels: Pointer; Width, Height: Integer): IDirect3DTexture9;
  begin
    Result := CreateTextureFromPixels(Width, Height, 21, Pixels, Width * 4, 1);   // A8R8G8B8, managed
  end;

begin
  if PlateTexture <> nil then
    Exit;
  PlateTexture := Make(@PlatePixels, PlateWidth, PlateHeight);
  KeyTextures[0] := Make(@KeyRaisedPixels, KeyWidth, KeyHeight);
  KeyTextures[1] := Make(@KeyHoverPixels, KeyWidth, KeyHeight);
  KeyTextures[2] := Make(@KeySunkPixels, KeyWidth, KeyHeight);
  KeyTextures[3] := Make(@KeyPausedPixels, KeyWidth, KeyHeight);
end;

procedure TCoopClockPlate.Draw(ClipRect: TRect);
var
  I, State: Integer;
begin
  inherited Draw(ClipRect);
  if not HardwareRenderingEnabled then
    Exit;
  MakeTextures;
  DrawTexture(PlateTexture, HitTestBounds.Left, HitTestBounds.Top, 255, RgbWhite, @ClipRect, False, False);
  for I := 1 to CoopClockSpeeds do
  begin
    if I = Switch.ShownSpeed then
      State := 2 + Ord(Switch.ShownPaused)
    else
      State := Ord(I = Switch.HoverSpeed);
    DrawTexture(KeyTextures[State], HitTestBounds.Left + KeysLeft + (I - 1) * KeyStep, HitTestBounds.Top + KeysTop,
        255, RgbWhite, @ClipRect, False, False);
  end;
end;

function CreateSwitch(Panel: TfPanelMain): TCoopClockSwitch;
var
  I: Integer;
  Bar, Button: TObjectGI;
  Segment: TCoopSpeedSegment;
begin
  Bar := Panel.EndTurnButton.Parent;
  Result := TCoopClockSwitch.Create(Bar);
  Result.SetName(SwitchName);
  Result.SetDepth(Panel.EndTurnButton.Depth - 10);
  Result.Panel := Panel;
  Result.SetSize(Classes.Point(KeysWidth, PlateHeight));
  Result.SetPosition(Classes.Point(Panel.EndTurnButton.LocalPosition.X + PlateLeft + KeysLeft,
      Panel.EndTurnButton.LocalPosition.Y + PlateTop));
  Result.Plate := TCoopClockPlate.Create(Bar);
  Result.Plate.SetName(PlateName);
  Result.Plate.Switch := Result;
  Result.Plate.HitTestDisabled := True;
  Result.Plate.SetDepth(Panel.EndTurnButton.Depth - 9);
  Result.Plate.SetSize(Classes.Point(PlateWidth, PlateHeight));
  Result.Plate.SetPosition(Classes.Point(Panel.EndTurnButton.LocalPosition.X + PlateLeft,
      Panel.EndTurnButton.LocalPosition.Y + PlateTop));
  for I := 1 to CoopClockSpeeds do
  begin
    Segment := TCoopSpeedSegment.Create(Result);
    Segment.SetName('CoopSpeed' + IntToStr(I));
    Segment.UserValue := I;
    Segment.SetPosition(Classes.Point((I - 1) * KeyStep, KeysTop - 2));
    Segment.SetSize(Classes.Point(KeyStep + 1, KeyHeight + 3));
    Segment.LeftButtonDownCallback := Segment.Pressed;
    Segment.MouseEnterCallback := Segment.Entered;
    Segment.MouseLeaveCallback := Segment.Left;
    Segment.HelpText := LocalizedText('Coop.ClockSpeedHelp') + ': ' + IntToStr(I) + ' (+ / -)';
    Segment.HelpCallback := Panel.ShowControlHelp;
  end;
  Button := Bar.FindByNameRecursive('PM_Break');
  if Button is TGraphButtonGI then
  begin
    Result.BreakButton := TGraphButtonGI(Button);
    Result.BreakHelp := Button.HelpText;
    Result.BreakImages[0] := ImagePath(Result.BreakButton.ImageNormal);
    Result.BreakImages[1] := ImagePath(Result.BreakButton.ImageNormalActive);
    Result.BreakImages[2] := ImagePath(Result.BreakButton.ImageDown);
    Result.BreakImages[3] := ImagePath(Result.BreakButton.ImageDownActive);
  end;
  Result.ShownSpeed := -1;
  Result.Plate.UpdateAbsolutePosition;
  Result.Plate.UpdateSubtreeHitBounds;
  Result.UpdateAbsolutePosition;
  Result.UpdateSubtreeHitBounds;
end;

// A centred line (or lines) of the pause's text over the screen; '' takes it away.
procedure ShowPauseText(Loop: TMessageLoopGI; const Name: WideString; const Text: UnicodeString; const Font: WideString;
    Top, Transparency: Integer);
var
  PauseLabel: TLabelGI;
begin
  PauseLabel := TLabelGI(Loop.OverlayPanel.FindByNameRecursive(Name));
  if PauseLabel = nil then
  begin
    if Text = '' then
      Exit;
    PauseLabel := TLabelGI.Create(Loop.OverlayPanel);
    PauseLabel.SetName(Name);
    PauseLabel.HitTestDisabled := True;
    PauseLabel.SetFontName(Font);
    PauseLabel.SetTextBorderWidth(1);
    PauseLabel.SetPosition(Classes.Point(12, Top));
    PauseLabel.SetSize(Classes.Point(GameScreenWidth - 24, 140));
    PauseLabel.SetTextAlignX(taxCenter);
    PauseLabel.SetTextAlignY(tayTop);
  end
  else if (PauseLabel.Active = (Text <> '')) and (PauseLabel.GetText = Text)
      and ((Text = '') or (Abs(PauseLabel.Transparency - Transparency) < 6)) then
    Exit;
  PauseLabel.Transparency := Transparency;
  PauseLabel.SetText(Text);
  PauseLabel.SetActive(Text <> '');
  Redraw(PauseLabel);
end;

function PauseTitleHeight: Integer;
begin
  with MeasureLabelTextBounds(CoopPauseTitle, BigFontName) do
    Result := Bottom - Top + 4;
end;

procedure UpdatePauseLabel(Loop: TMessageLoopGI);
var
  Beat, Faint: Integer;
  Reasons: UnicodeString;
begin
  if Loop.OverlayPanel = nil then
    Exit;
  Beat := GetTickCount64 mod PauseBeatMs;
  if Beat > PauseBeatMs div 2 then
    Beat := PauseBeatMs - Beat;
  Faint := PauseFaintest * Beat div (PauseBeatMs div 2);
  ShowPauseText(Loop, PauseLabelName, CoopPauseTitle, BigFontName, PauseTop, Faint);
  Reasons := CoopPauseReasons;
  if Reasons <> '' then
    ShowPauseText(Loop, PauseReasonName, Reasons, NormalBoldFontName, PauseTop + PauseTitleHeight, 0)
  else
    ShowPauseText(Loop, PauseReasonName, '', NormalBoldFontName, PauseTop, 0);
end;

function CoopPauseBottom: Integer;
begin
  Result := 0;
  if CoopPauseTitle = '' then
    Exit;
  Result := PauseTop + PauseTitleHeight + 8;
  if CoopPauseReasons <> '' then
    with MeasureLabelLinesBounds(CoopPauseReasons, NormalBoldFontName) do
      Inc(Result, Bottom - Top);
end;

procedure RemoveFrom(Loop: TMessageLoopGI);
var
  Panel: TfPanelMain;
  Switch: TCoopClockSwitch;
  PauseLabel: TObjectGI;
begin
  if not LoopAlive(Loop) then
    Exit;
  if Loop.OverlayPanel <> nil then
  begin
    PauseLabel := Loop.OverlayPanel.FindByNameRecursive(PauseLabelName);
    if PauseLabel <> nil then
      Loop.OverlayPanel.FreeOwnedChild(PauseLabel);
    PauseLabel := Loop.OverlayPanel.FindByNameRecursive(PauseReasonName);
    if PauseLabel <> nil then
      Loop.OverlayPanel.FreeOwnedChild(PauseLabel);
  end;
  Panel := MainPanelOf(Loop);
  if Panel = nil then
    Exit;
  Switch := FindSwitch(Panel);
  if Switch = nil then
    Exit;
  if Switch.BreakButton <> nil then
  begin
    if Switch.ShownPaused then
      Switch.ShowPlay(False);
    Switch.BreakButton.HelpText := Switch.BreakHelp;
  end;
  Redraw(Switch.Plate);
  Switch.Parent.FreeOwnedChild(Switch.Plate);
  Switch.Parent.FreeOwnedChild(Switch);
end;

function ScreenRect(Control: TObjectGI): TRect;
begin
  Control.UpdateHitTestBounds;
  Result.TopLeft := Control.LogicalToScreenPoint(Control.HitTestBounds.TopLeft);
  Result.BottomRight := Control.LogicalToScreenPoint(Control.HitTestBounds.BottomRight);
end;

procedure RememberRects(Panel: TfPanelMain; Switch: TCoopClockSwitch);
var
  I: Integer;
  Segment: TObjectGI;
begin
  for I := 1 to CoopClockSpeeds do
  begin
    Segment := Switch.FindByNameRecursive('CoopSpeed' + IntToStr(I));
    if Segment <> nil then
      KeyRects[I] := ScreenRect(Segment);
  end;
  ButtonRect := ScreenRect(Panel.EndTurnButton);
end;

procedure CoopClockTick;
var
  Loop: TMessageLoopGI;
  Panel: TfPanelMain;
  Switch: TCoopClockSwitch;
begin
  if SpaceHeld and not IsVirtualKeyDown(VK_SPACE) then
    SpaceHeld := False;
  if PauseHeld and not IsVirtualKeyDown(VK_PAUSE) then
    PauseHeld := False;
  Loop := TopLoop;
  if not CoopClockRuns or not CoopChatAvailable or not CoopChatPanelAllowed then
  begin
    if LastLoop <> nil then
      RemoveFrom(LastLoop);
    LastLoop := nil;
    Exit;
  end;
  if CoopIsOrderWait(Loop) and (Loop.ExitCode = 0) then
    UpdatePauseLabel(Loop);
  Panel := MainPanelOf(Loop);
  if Panel = nil then
    Exit;
  LastLoop := Loop;
  UpdatePauseLabel(Loop);
  Switch := FindSwitch(Panel);
  if Switch = nil then
    Switch := CreateSwitch(Panel);
  if (Switch.ShownSpeed <> CoopClockSpeed) or (Switch.ShownPaused <> CoopClockPaused) then
  begin
    if Switch.ShownPaused <> CoopClockPaused then
      Switch.ShowPlay(CoopClockPaused);
    Switch.ShownSpeed := CoopClockSpeed;
    Switch.ShownPaused := CoopClockPaused;
    if Switch.BreakButton <> nil then
      if CoopClockPaused then
        Switch.BreakButton.HelpText := LocalizedText('Coop.ClockResumeHelp')
      else
        Switch.BreakButton.HelpText := LocalizedText('Coop.ClockPauseHelp');
    Redraw(Switch.Plate);
  end;
  RememberRects(Panel, Switch);
end;

function CoopClockKey(Loop: TMessageLoopGI; Key: Cardinal): Boolean;
var
  Waiting, OnMap, Repeated: Boolean;
begin
  Result := False;
  // A held key repeats: one press is one change, also one begun on another screen.
  Repeated := False;
  if Key = VK_SPACE then
  begin
    Repeated := SpaceHeld;
    SpaceHeld := True;
  end
  else if Key = VK_PAUSE then
  begin
    Repeated := PauseHeld;
    PauseHeld := True;
  end;
  if not CoopClockRuns or not CoopChatAvailable or (Loop.FocusedControl is TEditGI) then
    Exit;
  if IsVirtualKeyDown(VK_CONTROL) or IsVirtualKeyDown(VK_MENU) then
    Exit;
  // A screen that closes as a day begins (LastLoop: it had the switch) counts as the wait.
  Waiting := CoopIsOrderWait(Loop) or ((Loop.ExitCode <> 0) and (Loop = LastLoop));
  if not Waiting and (MainPanelOf(Loop) = nil) then
    Exit;
  OnMap := (CurrentScreenId = screenStarMap) and (Loop = StarMapScreen);
  if Key = VK_PAUSE then
  begin
    if not Repeated then
      CoopSetPaused(not CoopClockPaused);
    Result := True;
  end
  else if Key = VK_SPACE then
  begin
    if OnMap and ((StarMapScreen.Mode = smmTurnFilm) or StarMapScreen.WaitsForDay) then
    begin
      Result := True;
      if not Repeated then
        CoopSetPaused(not CoopClockPaused);
    end
    // Between two films, the turn about to end by itself: the pause, not End Turn.
    else if Waiting or (OnMap and (StarMapScreen.DeferredEndTurnTimer <> nil) and not CoopClockPaused) then
    begin
      Result := True;
      if not Repeated then
        CoopSetPaused(not CoopClockPaused);
    end;
  end
  else if (Key = VK_OEM_PLUS) or (Key = VK_OEM_MINUS) or (((Key = VK_ADD) or (Key = VK_SUBTRACT))
      and not (OnMap and StarMapScreen.TakesOrders)) then
  begin
    Result := True;
    if (Key = VK_OEM_PLUS) or (Key = VK_ADD) then
      CoopSetSpeed(CoopClockSpeed + 1)
    else
      CoopSetSpeed(CoopClockSpeed - 1);
  end;
end;

function CoopClockMouse(Loop: TMessageLoopGI; Message: Cardinal; Point: TPoint): Boolean;
const
  WM_LBUTTONDOWN = $0201;
  WM_LBUTTONDBLCLK = $0203;
var
  I: Integer;
begin
  Result := False;
  if (Message <> WM_LBUTTONDOWN) and (Message <> WM_LBUTTONDBLCLK) then
    Exit;
  if not CoopClockRuns or not CoopChatAvailable or not LoopAlive(LastLoop) then
    Exit;
  if not CoopIsOrderWait(Loop) and ((Loop.ExitCode = 0) or (Loop <> LastLoop)) then
    Exit;
  for I := 1 to CoopClockSpeeds do
    if PtInRect(KeyRects[I], Point) then
    begin
      CoopSetSpeed(I);
      Exit(True);
    end;
  if PtInRect(ButtonRect, Point) then
  begin
    CoopSetPaused(not CoopClockPaused);
    Result := True;
  end;
end;

function CoopClockCovers(Loop: TMessageLoopGI; Point: TPoint): Boolean;
var
  Panel: TfPanelMain;
  Switch: TCoopClockSwitch;
begin
  Result := False;
  Panel := MainPanelOf(Loop);
  if Panel = nil then
    Exit;
  Switch := FindSwitch(Panel);
  Result := (Switch <> nil) and PtInRect(Switch.Plate.HitTestBounds, Point);
end;

procedure CoopClockLeave(Loop: TMessageLoopGI);
begin
  if not LoopAlive(Loop) or (Loop.OverlayPanel = nil) then
    Exit;
  ShowPauseText(Loop, PauseLabelName, '', BigFontName, PauseTop, 0);
  ShowPauseText(Loop, PauseReasonName, '', NormalBoldFontName, PauseTop, 0);
end;

function CoopClockButton(out Rect: TRect): Boolean;
begin
  Rect := ButtonRect;
  Result := Rect.Right > Rect.Left;
end;

procedure CoopClockRemoveAll;
var
  I: Integer;
begin
  if MessageLoopStack <> nil then
    for I := 0 to MessageLoopStack.Count - 1 do
      RemoveFrom(TMessageLoopGI(MessageLoopStack[I]));
  LastLoop := nil;
  PlateTexture := nil;
  for I := 0 to High(KeyTextures) do
    KeyTextures[I] := nil;
end;

end.
