unit CoopChatPanel;

{$I GameOptions.inc}

// The co-op chat panel and the players' table (checklist p9-chat; DECISIONS.md 2026-12-20).
//
// The panel is a small dark semi-transparent rectangle at the bottom left of every full-screen
// game screen (the innermost loop whose view is the whole screen; a small dialog such as the
// wait for orders keeps the TAB-era chat window, fCoopChat, opened by "/"). A triangle button
// expands and collapses it. Collapsed, a new line shows the panel with as many earlier lines as
// fit, which fades out after a while; expanded, it has the input line and a scroll bar, and it
// fades out and collapses when nothing happened in it for a longer while. A click on the panel
// or the "/" key expands it and puts the input line in focus; Enter sends the line (a server's
// "/..." commands too) and keeps the focus for the next one; Enter on an empty line, Esc or a click
// elsewhere leaves it. While it has the focus the screen is not at rest (no new day loads).
//
// TAB held down shows the table of the session's rangers: portrait, name, race, what the ranger
// does and its link (ping). The panels live on each loop's OverlayPanel; CoopSession calls
// CoopChatPanelTick every frame, and the key and mouse previews of GI_MessageLoop.

interface

uses Types, GI_MessageLoop;

// Every frame (CoopSession.Tick): the panel on the innermost full-screen loop, its fading, the
// table while TAB is held.
procedure CoopChatPanelTick;
// A key for the panel (GameKeyPreview): True when it took it.
function CoopChatPanelKey(Loop: TMessageLoopGI; Key: Cardinal): Boolean;
// A button or wheel for the panel (GameMousePreview): True when it took it.
function CoopChatPanelMouse(Loop: TMessageLoopGI; Message: Cardinal; Point: TPoint; Delta: Integer): Boolean;
// The session ended: every panel and table goes.
procedure CoopChatPanelRemoveAll;
// A loop that takes a picture of this one as its background follows (the wait for orders).
procedure CoopChatPanelLeave(Loop: TMessageLoopGI);
// Autotest: the panel's state (net:chatpanel): 0 none, 1 collapsed and hidden, 2 collapsed
// showing new lines, 3 expanded; plus 4 when its input line has the focus.
function CoopChatPanelState: Integer;
// Autotest: rows of the players' table shown now (net:playertable), 0 when hidden.
function CoopPlayerTableRows: Integer;
// The panel's input line has the focus: the screen is not at rest (CoopSession.ScreenAtRest).
function CoopChatPanelFocused: Boolean;

implementation

uses
  Classes, SysUtils, Math, aConst, CoopSession, GameInput, Globals, GlobalsV, GR_Main, GR_DX,
  GI_Main, GI_Label, GI_Edit, GI_Image, GI_Window;

const
  PanelName = 'CoopChatPanel';
  TableName = 'CoopPlayerTable';
  PanelLeft = 6;
  PanelWidth = 420;
  PanelBottom = 684;     // above the bottom bar's left corner
  PanelLines = 11;
  RowHeight = 24;        // the input row
  ButtonSize = 18;
  ScrollWidth = 4;
  PopupShowMs = 10000;   // collapsed: a new line shows this long
  OpenShowMs = 30000;    // expanded: no new line, no use for this long fades it
  FadeMs = 1500;
  BackAlpha = 170;
  VkSlash = $BF;         // the "/ ?" key (VK_OEM_2)
  VkDivide = $6F;        // numeric keypad "/"
  // The players' table
  TableFaceWidth = 99;
  TableFaceHeight = 110;
  TableRowHeight = 118;
  TableWidth = 760;
  TableHeader = 66;      // the title, then the columns' names

type
  TCoopChatBack = class;

  TCoopChatPanel = class(TObjectGI)
    Back: TCoopChatBack;
    Lines: TLabelGI;
    Input: TEditGI;
    LineHeight: Integer;
    LinesTop: Integer;     // absolute
    ShownAlpha: Integer;   // 0..255, the panel's fade
    ShownText: UnicodeString;
    procedure Draw(ClipRect: TRect); override;
    function InputFocused: Boolean;
    function AcceptChar(Sender: TObjectGI; Character: WideChar): Boolean;
  end;

  // The panel's dark background, its first child (drawn under the lines).
  TCoopChatBack = class(TObjectGI)
    procedure Draw(ClipRect: TRect); override;
  end;

  TCoopPlayerTable = class(TObjectGI)
    RowCount: Integer;
    Origin: TPoint;        // the content's corner inside the window's frame
    procedure Draw(ClipRect: TRect); override;
  end;

var
  Expanded: Boolean = False;
  ScrollBack: Integer = 0;        // chat lines hidden under the bottom of the panel
  SeenCount: Integer = 0;         // chat lines when the panel last looked
  LastActivity: QWord = 0;        // the last new line or use of the panel
  SwallowCharUntil: QWord = 0;    // the "/" key's character does not go into the input line
  SavedInput: UnicodeString = '';
  // The screen whose input line the player writes in. A new day opens the star map again, which takes the
  // focus from it: the rest of the line went to the map's keys, ENTER and ESC too (p13-chat).
  WritingIn: TMessageLoopGI = nil;
  TabHeld: Boolean = False;
  TableSignature: UnicodeString = '';

// A filled rectangle as two triangles (Color: RGB, Alpha 0..255).
// GR_DX's coloured shapes set only X, Y and the colour of their vertices and leave the texture
// bound: a textured draw before them (a label's text) would tint them with a stale texel. The
// texture, depth and RHW are cleared here.
procedure ResetVertices;
var
  I: Integer;
begin
  if Direct3DDevice <> nil then
    Direct3DDevice.SetTexture(0, nil);
  for I := Low(DrawVertices) to High(DrawVertices) do
  begin
    DrawVertices[I].Z := 0;
    DrawVertices[I].RHW := 1;
  end;
end;

procedure FillRect(const R: TRect; Color: Cardinal; Alpha: Integer; Clip: PRect);
var
  C: Cardinal;
begin
  if (Alpha <= 0) or (R.Right <= R.Left) or (R.Bottom <= R.Top) then
    Exit;
  ResetVertices;
  C := ColorWithAlpha(Color, Alpha);
  DrawColoredTriangle(R.Left, R.Top, C, R.Right, R.Top, C, R.Right, R.Bottom, C, True, Clip);
  DrawColoredTriangle(R.Left, R.Top, C, R.Right, R.Bottom, C, R.Left, R.Bottom, C, True, Clip);
end;

function TextColor(R, G, B: Byte): Cardinal;
begin
  Result := CurrentPixelFormat.PackRgbBytes(R, G, B);
end;

{ TCoopChatPanel }

function TCoopChatPanel.InputFocused: Boolean;
begin
  Result := (Input <> nil) and (MessageLoop <> nil) and (MessageLoop.FocusedControl = Input);
end;

// The character of the "/" key that put the input line in focus stays out of it.
function TCoopChatPanel.AcceptChar(Sender: TObjectGI; Character: WideChar): Boolean;
begin
  Result := GetTickCount64 >= SwallowCharUntil;
  SwallowCharUntil := 0;
end;

function PanelTop(Panel: TCoopChatPanel): Integer;
begin
  Result := PanelBottom - RowHeight - 6 - Panel.LineHeight * PanelLines;
end;

procedure TCoopChatPanel.Draw(ClipRect: TRect);
var
  Top, Bottom, Track, Thumb, ThumbTop, Count, Visible, X, Y, A: Integer;
  Color: Cardinal;
begin
  inherited Draw(ClipRect);
  if HardwareRenderingEnabled then
  begin
    Top := PanelTop(Self);
    if ShownAlpha > 0 then
    begin
      if Expanded then
      begin
        // the input row's frame
        ResetVertices;
        DrawColoredRect(PanelLeft + 26, PanelBottom - RowHeight + 1, PanelWidth - 30, RowHeight - 4,
            $8CB4C8, 120 * ShownAlpha div 255, False, @ClipRect);
        // the scroll bar
        Count := CoopChatCount;
        Visible := PanelLines;
        Track := PanelLines * LineHeight;
        X := PanelLeft + PanelWidth - ScrollWidth - 3;
        FillRect(Bounds(X, LinesTop, ScrollWidth, Track), $8CB4C8, 60 * ShownAlpha div 255, @ClipRect);
        if Count > Visible then
        begin
          Thumb := Max(12, Track * Visible div Count);
          ThumbTop := LinesTop + (Track - Thumb) - (Track - Thumb) * ScrollBack div Max(1, Count - 1);
          FillRect(Bounds(X, ThumbTop, ScrollWidth, Thumb), $B4DCF0, 200 * ShownAlpha div 255, @ClipRect);
        end;
      end;
    end;
    // the triangle button: up when collapsed (expand), down when expanded
    X := PanelLeft + 4;
    Y := PanelBottom - RowHeight + 2;
    A := 210;
    FillRect(Bounds(X, Y, ButtonSize, ButtonSize), 0, 150, @ClipRect);
    Color := ColorWithAlpha($B4DCF0, A);
    ResetVertices;
    if Expanded then
      DrawColoredTriangle(X + 4, Y + 6, Color, X + ButtonSize - 4, Y + 6, Color, X + ButtonSize div 2, Y + ButtonSize - 5,
          Color, True, @ClipRect)
    else
      DrawColoredTriangle(X + 4, Y + ButtonSize - 6, Color, X + ButtonSize div 2, Y + 5, Color, X + ButtonSize - 4,
          Y + ButtonSize - 6, Color, True, @ClipRect);
  end;
end;

{ TCoopChatBack }

procedure TCoopChatBack.Draw(ClipRect: TRect);
var
  Panel: TCoopChatPanel;
  Bounds: TRect;
begin
  Panel := TCoopChatPanel(Parent);
  if HardwareRenderingEnabled and (Panel.ShownAlpha > 0) then
  begin
    Bounds := HitTestBounds;
    if not Expanded then
      Bounds.Bottom := Bounds.Bottom - RowHeight;
    FillRect(Bounds, 0, BackAlpha * Panel.ShownAlpha div 255, @ClipRect);
  end;
  inherited Draw(ClipRect);
end;

{ TCoopPlayerTable }

procedure TCoopPlayerTable.Draw(ClipRect: TRect);
var
  Bounds: TRect;
  I: Integer;
begin
  inherited Draw(ClipRect);
  // the rows' lines over the window's page
  if HardwareRenderingEnabled then
  begin
    Bounds := HitTestBounds;
    ResetVertices;
    for I := 0 to RowCount - 1 do
      DrawColoredRect(Bounds.Left + Origin.X + 8, Bounds.Top + Origin.Y + TableHeader + I * TableRowHeight - 2,
          TableWidth - 16, 1, $3C6E82, 150, True, @ClipRect);
  end;
end;

{ the panel }

function TopLoop: TMessageLoopGI;
begin
  Result := nil;
  if (MessageLoopStack <> nil) and (MessageLoopStack.Count > 0) then
    Result := TMessageLoopGI(MessageLoopStack[MessageLoopStack.Count - 1]);
end;

// The panel may be on this loop: its view is the whole screen.
function FullScreen(Loop: TMessageLoopGI): Boolean;
begin
  Result := (Loop <> nil) and (Loop.RootUiObject <> nil) and (Loop.OverlayPanel <> nil) and (Loop.ExitCode = 0)
      and not ((Loop.ViewportRect.Right > Loop.ViewportRect.Left)
          and ((Loop.ViewportRect.Right - Loop.ViewportRect.Left < GameScreenWidth)
              or (Loop.ViewportRect.Bottom - Loop.ViewportRect.Top < GameScreenHeight)));
end;

function FindPanel(Loop: TMessageLoopGI): TCoopChatPanel;
begin
  Result := nil;
  if (Loop <> nil) and (Loop.OverlayPanel <> nil) then
    Result := TCoopChatPanel(Loop.OverlayPanel.FindByNameRecursive(PanelName));
end;

function FindTable(Loop: TMessageLoopGI): TCoopPlayerTable;
begin
  Result := nil;
  if (Loop <> nil) and (Loop.OverlayPanel <> nil) then
    Result := TCoopPlayerTable(Loop.OverlayPanel.FindByNameRecursive(TableName));
end;

procedure Redraw(Loop: TMessageLoopGI; Control: TObjectGI);
begin
  Control.Invalidate;
  if Loop.ContinuousLoop then
    FullFrameRedrawRequested := True;
end;

function CreatePanel(Loop: TMessageLoopGI): TCoopChatPanel;
var
  Top: Integer;
begin
  Result := TCoopChatPanel.Create(Loop.OverlayPanel);
  Result.SetName(PanelName);
  Result.SetDepth(-1000);
  Result.HitTestDisabled := True;
  Result.Back := TCoopChatBack.Create(Result);
  Result.Back.HitTestDisabled := True;
  Result.Lines := TLabelGI.Create(Result);
  Result.Lines.SetName('ChatPanelLines');
  Result.Lines.HitTestDisabled := True;
  Result.Lines.SetFontName(NormalFontName);
  Result.Lines.SetTextColor(TextColor(220, 236, 244));
  Result.Lines.SetTextBorderWidth(1);
  Result.Lines.SetTextBorderColor(TextColor(0, 0, 0));
  Result.Lines.SetWordWrapEnabled(True);
  Result.Lines.SetTextAlignX(taxLeft);
  Result.Lines.SetTextAlignY(tayBottom);
  Result.LineHeight := Max(14, Result.Lines.GetLineHeight);
  Top := PanelTop(Result);
  Result.SetPosition(Classes.Point(PanelLeft, Top));
  Result.SetSize(Classes.Point(PanelWidth, PanelBottom - Top));
  Result.LinesTop := Top + 4;
  Result.Back.SetSize(Classes.Point(PanelWidth, PanelBottom - Top));
  Result.Lines.SetPosition(Classes.Point(6, 4));
  Result.Lines.SetSize(Classes.Point(PanelWidth - 6 - ScrollWidth - 8, Result.LineHeight * PanelLines));
  Result.Input := TEditGI.Create(Result);
  Result.Input.SetName('ChatInput');
  Result.Input.SetPosition(Classes.Point(32, PanelBottom - Top - RowHeight + 3));
  Result.Input.SetSize(Classes.Point(PanelWidth - 40, RowHeight - 6));
  Result.Input.SetFontName(NormalFontName);
  Result.Input.SetTextColor(TextColor(236, 246, 250));
  Result.Input.MaxLength := CoopChatMaxLength;
  Result.Input.ClearFocusOnEnter := False;
  Result.Input.AcceptCharCallback := Result.AcceptChar;
  Result.Input.SetText(SavedInput);
  Result.Input.SetActive(Expanded);
  Result.ShownAlpha := -1;
  Result.UpdateAbsolutePosition;
  Result.UpdateSubtreeHitBounds;
end;

// The chat lines from the newest one shown (ScrollBack from the end) back, as many as can fit.
function PanelText: UnicodeString;
var
  I, Last, First: Integer;
begin
  Result := '';
  Last := CoopChatCount - 1 - ScrollBack;
  First := Max(0, Last - PanelLines + 1);
  for I := First to Last do
  begin
    if Result <> '' then
      Result := Result + #13#10;
    Result := Result + CoopChatLine(I);
  end;
end;

procedure Touch;
begin
  LastActivity := GetTickCount64;
end;

procedure SetExpanded(Panel: TCoopChatPanel; Value: Boolean);
begin
  Expanded := Value;
  if not Value then
    ScrollBack := 0;
  if Panel <> nil then
  begin
    if not Value then
      WritingIn := nil;
    if not Value and Panel.InputFocused then
      Panel.MessageLoop.SetFocusedControl(nil);
    Panel.Input.SetActive(Value);
    Panel.ShownAlpha := -1;
    Redraw(Panel.MessageLoop, Panel);
  end;
  Touch;
end;

procedure FocusInput(Panel: TCoopChatPanel);
begin
  if not Expanded then
    SetExpanded(Panel, True);
  Panel.MessageLoop.SetFocusedControl(Panel.Input);
  WritingIn := Panel.MessageLoop;
  Touch;
end;

procedure LeaveInput(Panel: TCoopChatPanel);
begin
  WritingIn := nil;
  if Panel.InputFocused then
    Panel.MessageLoop.SetFocusedControl(nil);
  Touch;
end;

function PanelAlpha(Panel: TCoopChatPanel): Integer;
var
  Age, Keep: QWord;
begin
  if Expanded and (Panel.InputFocused or (Panel.Input.Text <> '')) then
    Exit(255);
  if (CoopChatCount = 0) and not Expanded then
    Exit(0);
  if Expanded then
    Keep := OpenShowMs
  else
    Keep := PopupShowMs;
  Age := GetTickCount64 - LastActivity;
  if Age <= Keep then
    Result := 255
  else if Age >= Keep + FadeMs then
    Result := 0
  else
    Result := 255 - Integer((Age - Keep) * 255 div FadeMs);
end;

procedure UpdatePanel(Loop: TMessageLoopGI; Panel: TCoopChatPanel);
var
  Alpha: Integer;
  Text: UnicodeString;
begin
  if CoopChatCount <> SeenCount then
  begin
    if CoopChatCount > SeenCount then
    begin
      if ScrollBack > 0 then
        Inc(ScrollBack, CoopChatCount - SeenCount);
      Touch;
    end;
    SeenCount := CoopChatCount;
  end;
  ScrollBack := EnsureRange(ScrollBack, 0, Max(0, CoopChatCount - 1));
  if Panel.Input.Active <> Expanded then
    Panel.Input.SetActive(Expanded);
  SavedInput := Panel.Input.Text;
  Alpha := PanelAlpha(Panel);
  // An expanded panel nobody used for long collapses as it fades out.
  if Expanded and (Alpha = 0) then
  begin
    SetExpanded(Panel, False);
    Alpha := PanelAlpha(Panel);
  end;
  Text := '';
  if Alpha > 0 then
    Text := PanelText;
  if (Alpha <> Panel.ShownAlpha) or (Text <> Panel.ShownText) then
  begin
    Panel.ShownAlpha := Alpha;
    Panel.ShownText := Text;
    Panel.Lines.Transparency := 255 - Alpha;
    Panel.Lines.SetText(Text);
    Panel.Lines.SetActive(Alpha > 0);
    Redraw(Loop, Panel);
  end;
end;

{ the players' table }

function RowsSignature(const Rows: TCoopPlayerRows): UnicodeString;
var
  I: Integer;
begin
  Result := IntToStr(Length(Rows));
  for I := 0 to High(Rows) do
    Result := Result + '|' + Rows[I].Name + #1 + Rows[I].Race + #1 + Rows[I].Portrait + #1 + Rows[I].State + #1
        + Rows[I].Link + #1 + IntToStr(Ord(Rows[I].Own));
end;

function AddLabel(Owner: TObjectGI; X, Y, W, H: Integer; const Text: UnicodeString; Font: WideString;
    Color: Cardinal): TLabelGI;
begin
  Result := TLabelGI.Create(Owner);
  Result.HitTestDisabled := True;
  Result.SetFontName(Font);
  Result.SetTextColor(Color);
  Result.SetWordWrapEnabled(True);
  Result.SetTextAlignX(taxLeft);
  Result.SetTextAlignY(tayCenter);
  Result.SetPosition(Classes.Point(X, Y));
  Result.SetSize(Classes.Point(W, H));
  Result.SetDepth(5);
  Result.SetText(Text);
end;

// The table on the game's light dialog page (Style.Window.<suffix>MessageBox: opaque, a dark blue
// frame, the look of a tablet), dark text on it.
procedure BuildTable(Loop: TMessageLoopGI; const Rows: TCoopPlayerRows);
var
  Table: TCoopPlayerTable;
  Window: TWindowGI;
  Face: TImageGI;
  I, X, Y, Height: Integer;
  Size: TPoint;
  Insets: TRect;
  Head, Dark, Own: Cardinal;
begin
  Table := FindTable(Loop);
  if Table <> nil then
    Loop.OverlayPanel.FreeOwnedChild(Table);
  Height := TableHeader + Length(Rows) * TableRowHeight + 6;
  Table := TCoopPlayerTable.Create(Loop.OverlayPanel);
  Table.SetName(TableName);
  Table.SetDepth(-1001);
  Table.HitTestDisabled := True;
  Table.RowCount := Length(Rows);
  Window := TWindowGI.Create(Table);
  Window.HitTestDisabled := True;
  Window.SetDepth(20);
  Window.SetConfigPath('Style.Window.' + GiResourceSuffix + 'MessageBox');
  Insets := Window.WorkSubRect;
  Window.SetSize(Classes.Point(TableWidth + Insets.Left + Insets.Right, Height + Insets.Top + Insets.Bottom));
  Window.UpdateAutoGeometry;
  Size := Window.ClientSize;
  Table.Origin := Classes.Point(Insets.Left + (Size.X - Insets.Left - Insets.Right - TableWidth) div 2,
      Insets.Top + (Size.Y - Insets.Top - Insets.Bottom - Height) div 2);
  Table.SetPosition(Classes.Point((GameScreenWidth - Size.X) div 2, Max(10, (GameScreenHeight - Size.Y) div 2 - 40)));
  Table.SetSize(Size);
  X := Table.Origin.X;
  Y := Table.Origin.Y;
  Head := TextColor(40, 88, 108);
  Dark := TextColor(8, 28, 35);
  Own := TextColor(170, 60, 0);
  AddLabel(Table, X + 16, Y + 6, TableWidth - 32, 26, LocalizedText('Coop.TableTitle'), NormalBoldFontName, Dark)
      .SetTextAlignX(taxCenter);
  AddLabel(Table, X + 16, Y + 34, 330, 26, LocalizedText('Coop.TableRanger'), NormalFontName, Head);
  AddLabel(Table, X + 360, Y + 34, 150, 26, LocalizedText('Coop.TableRace'), NormalFontName, Head);
  AddLabel(Table, X + 520, Y + 34, 230, 26, LocalizedText('Coop.TableLink'), NormalFontName, Head);
  for I := 0 to High(Rows) do
  begin
    Y := Table.Origin.Y + TableHeader + I * TableRowHeight;
    if Rows[I].Portrait <> '' then
    begin
      Face := TImageGI.Create(Table);
      Face.HitTestDisabled := True;
      Face.SetSize(Classes.Point(TableFaceWidth, TableFaceHeight));
      Face.SetPosition(Classes.Point(X + 16, Y + 2));
      Face.SetDepth(5);
      Face.SetImagePath(Rows[I].Portrait);
    end;
    if Rows[I].Own then
      AddLabel(Table, X + 130, Y, 220, TableRowHeight - 4, Rows[I].Name, NormalBoldFontName, Own)
    else
      AddLabel(Table, X + 130, Y, 220, TableRowHeight - 4, Rows[I].Name, NormalBoldFontName, Dark);
    AddLabel(Table, X + 360, Y, 150, TableRowHeight - 4, Rows[I].Race, NormalFontName, Dark);
    AddLabel(Table, X + 520, Y, 230, TableRowHeight - 4, Rows[I].State + #13#10 + Rows[I].Link, NormalFontName, Dark);
  end;
  Table.UpdateAbsolutePosition;
  Table.UpdateSubtreeHitBounds;
  Redraw(Loop, Table);
end;

procedure RemoveTable(Loop: TMessageLoopGI);
var
  Table: TCoopPlayerTable;
begin
  Table := FindTable(Loop);
  if Table <> nil then
  begin
    Redraw(Loop, Table);
    Loop.OverlayPanel.FreeOwnedChild(Table);
    if not Loop.ContinuousLoop then
      Loop.InvalidateViewport;
  end;
end;

procedure UpdateTable(Loop: TMessageLoopGI);
var
  Rows: TCoopPlayerRows;
  Signature: UnicodeString;
begin
  if TabHeld and not IsVirtualKeyDown(VK_TAB) then
    TabHeld := False;
  if not TabHeld or not CoopChatAvailable then
  begin
    TabHeld := False;
    TableSignature := '';
    RemoveTable(Loop);
    Exit;
  end;
  Rows := CoopPlayerRows;
  Signature := RowsSignature(Rows);
  if (Signature <> TableSignature) or (FindTable(Loop) = nil) then
  begin
    TableSignature := Signature;
    BuildTable(Loop, Rows);
  end;
end;

{ entry points }

var
  PanelLoop: TMessageLoopGI = nil;   // the loop the panel was last updated on

procedure RemoveFrom(Loop: TMessageLoopGI);
var
  Panel: TCoopChatPanel;
begin
  if (Loop = nil) or (Loop.OverlayPanel = nil) then
    Exit;
  RemoveTable(Loop);
  Panel := FindPanel(Loop);
  if Panel <> nil then
  begin
    SavedInput := Panel.Input.Text;
    Redraw(Loop, Panel);
    Loop.OverlayPanel.FreeOwnedChild(Panel);
  end;
end;

function LoopAlive(Loop: TMessageLoopGI): Boolean;
var
  I: Integer;
begin
  Result := False;
  if (Loop = nil) or (MessageLoopStack = nil) then
    Exit;
  for I := 0 to MessageLoopStack.Count - 1 do
    if MessageLoopStack[I] = Pointer(Loop) then
      Exit(True);
end;

procedure CoopChatPanelTick;
var
  Loop: TMessageLoopGI;
  Panel: TCoopChatPanel;
begin
  Loop := TopLoop;
  if not CoopChatAvailable or not CoopChatPanelAllowed then
  begin
    if LoopAlive(PanelLoop) then
      RemoveFrom(PanelLoop);
    PanelLoop := nil;
    // The connection is gone: a focus taken back after it would hold the new session's days. (Not at a
    // day's loading, which comes here too.)
    if not CoopChatAvailable then
      WritingIn := nil;
    TabHeld := False;
    Exit;
  end;
  if not FullScreen(Loop) then
    Exit;
  if (PanelLoop <> Loop) and LoopAlive(PanelLoop) then
    RemoveTable(PanelLoop);
  PanelLoop := Loop;
  Panel := FindPanel(Loop);
  if Panel = nil then
    Panel := CreatePanel(Loop);
  if WritingIn <> nil then
    if (WritingIn <> Loop) or not Expanded or ((Loop.FocusedControl <> nil) and not Panel.InputFocused) then
      WritingIn := nil
    else if not Panel.InputFocused then
      Loop.SetFocusedControl(Panel.Input);
  SavedInput := Panel.Input.Text;
  UpdatePanel(Loop, Panel);
  UpdateTable(Loop);
end;

function CoopChatPanelKey(Loop: TMessageLoopGI; Key: Cardinal): Boolean;
var
  Panel: TCoopChatPanel;
  Text: UnicodeString;
begin
  Result := False;
  if not CoopChatAvailable then
    Exit;
  Panel := FindPanel(Loop);
  if (Panel <> nil) and Panel.InputFocused then
  begin
    Result := True;
    Touch;
    if Key = VK_RETURN then
    begin
      Text := Trim(Panel.Input.Text);
      if Text <> '' then
      begin
        CoopSendChat(Text);
        Panel.Input.SetText('');
        SavedInput := '';
        ScrollBack := 0;
      end
      else
        LeaveInput(Panel);
    end
    else if Key = VK_ESCAPE then
      LeaveInput(Panel)
    else if Key = VK_TAB then
      TabHeld := True
    else
      Panel.Input.ProcessKeyDown(Key);
    Exit;
  end;
  if IsVirtualKeyDown(VK_CONTROL) or IsVirtualKeyDown(VK_MENU) then
    Exit;
  if Key = VK_TAB then
  begin
    if IsVirtualKeyDown(VK_SHIFT) or (Loop.FocusedControl is TEditGI) or (Panel = nil) then
      Exit;
    TabHeld := True;
    UpdateTable(Loop);
    Exit(True);
  end;
  if ((Key = VkSlash) or (Key = VkDivide)) and not IsVirtualKeyDown(VK_SHIFT) then
  begin
    if Loop.FocusedControl is TEditGI then
      Exit;
    if Panel <> nil then
    begin
      SwallowCharUntil := GetTickCount64 + 200;
      FocusInput(Panel);
      Exit(True);
    end;
    // A small dialog over the screen (the wait for orders): the chat window.
    Result := CoopOpenChatWindow(Loop);
  end;
end;

function InRect(const P: TPoint; X, Y, W, H: Integer): Boolean;
begin
  Result := (P.X >= X) and (P.Y >= Y) and (P.X < X + W) and (P.Y < Y + H);
end;

function CoopChatPanelMouse(Loop: TMessageLoopGI; Message: Cardinal; Point: TPoint; Delta: Integer): Boolean;
const
  WM_LBUTTONDOWN = $0201;
  WM_LBUTTONUP = $0202;
  WM_LBUTTONDBLCLK = $0203;
  WM_MOUSEWHEEL = $020A;
var
  Panel: TCoopChatPanel;
  Top, Bottom, Track: Integer;
  OnPanel, OnButton: Boolean;
begin
  Result := False;
  Panel := FindPanel(Loop);
  if (Panel = nil) or not CoopChatAvailable then
    Exit;
  Point := Panel.ScreenToLogicalPoint(Point);
  Top := PanelTop(Panel);
  Bottom := PanelBottom;
  if not Expanded then
    Bottom := PanelBottom - RowHeight;
  OnButton := InRect(Point, PanelLeft + 4, PanelBottom - RowHeight + 2, ButtonSize, ButtonSize);
  OnPanel := not OnButton and (Panel.ShownAlpha > 0) and InRect(Point, PanelLeft, Top, PanelWidth, Bottom - Top);
  if not OnButton and not OnPanel then
  begin
    // A click elsewhere leaves the input line; the screen gets it as well.
    if (Message = WM_LBUTTONDOWN) and Panel.InputFocused then
      LeaveInput(Panel);
    Exit;
  end;
  Result := True;
  Touch;
  if Message = WM_MOUSEWHEEL then
  begin
    if Delta > 0 then
      Inc(ScrollBack, 2)
    else if Delta < 0 then
      Dec(ScrollBack, 2);
    ScrollBack := EnsureRange(ScrollBack, 0, Max(0, CoopChatCount - 1));
    Panel.ShownAlpha := -1;
    Exit;
  end;
  if (Message <> WM_LBUTTONDOWN) and (Message <> WM_LBUTTONDBLCLK) then
    Exit;
  if OnButton then
  begin
    SetExpanded(Panel, not Expanded);
    if Expanded then
      FocusInput(Panel);
    Exit;
  end;
  // the scroll bar
  Track := PanelLines * Panel.LineHeight;
  if Expanded and (Point.X >= PanelLeft + PanelWidth - ScrollWidth - 8) and (Point.Y >= Panel.LinesTop)
      and (Point.Y < Panel.LinesTop + Track) and (CoopChatCount > PanelLines) then
  begin
    ScrollBack := (Panel.LinesTop + Track - Point.Y) * (CoopChatCount - 1) div Track;
    ScrollBack := EnsureRange(ScrollBack, 0, Max(0, CoopChatCount - 1));
    Panel.ShownAlpha := -1;
    Exit;
  end;
  FocusInput(Panel);
end;

procedure CoopChatPanelLeave(Loop: TMessageLoopGI);
begin
  if LoopAlive(Loop) then
    RemoveFrom(Loop);
end;

procedure CoopChatPanelRemoveAll;
var
  I: Integer;
begin
  if MessageLoopStack <> nil then
    for I := 0 to MessageLoopStack.Count - 1 do
      RemoveFrom(TMessageLoopGI(MessageLoopStack[I]));
  PanelLoop := nil;
  Expanded := False;
  ScrollBack := 0;
  SeenCount := 0;
  SavedInput := '';
  WritingIn := nil;
  TabHeld := False;
  TableSignature := '';
end;

function CoopChatPanelState: Integer;
var
  Panel: TCoopChatPanel;
begin
  Result := 0;
  if not LoopAlive(PanelLoop) then
    Exit;
  Panel := FindPanel(PanelLoop);
  if Panel = nil then
    Exit;
  if Expanded then
    Result := 3
  else if Panel.ShownAlpha > 0 then
    Result := 2
  else
    Result := 1;
  if Panel.InputFocused then
    Inc(Result, 4);
end;

function CoopChatPanelFocused: Boolean;
var
  Panel: TCoopChatPanel;
begin
  Result := False;
  if not LoopAlive(PanelLoop) then
    Exit;
  Panel := FindPanel(PanelLoop);
  Result := (Panel <> nil) and Panel.InputFocused;
end;

function CoopPlayerTableRows: Integer;
var
  Table: TCoopPlayerTable;
begin
  Result := 0;
  if not LoopAlive(PanelLoop) then
    Exit;
  Table := FindTable(PanelLoop);
  if Table <> nil then
    Result := Table.RowCount;
end;

end.
