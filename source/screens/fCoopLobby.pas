unit fCoopLobby;

{$I GameOptions.inc}

interface

uses GI_MessageLoop;

procedure AddCoopMenuButton(Parent: TMessageLoopGI; OnClick: TObjectNotifyEventGI);
// The lobby's result: 1 the host sets up a new campaign, 3 a guest has the host's game,
// 4 the host loads a saved game (CoopContinuePending; checklist p7-save), else nothing. A
// server's administrator asks for its campaign in the room window (p9-settings).
function ShowCoopLobby(Parent: TMessageLoopGI): Integer;
// p8-launch: the main menu opens the lobby again by itself (back from the save list with a save
// for the server).
function CoopLobbyResumeDue: Boolean;
// p8-launch: the save list's load while the lobby's "Create game" waits for a save: the server is
// started with it, and the main menu opens the lobby to join it. False: a load as usual.
function CoopLobbyTakesSave(const FileName: WideString): Boolean;

implementation

uses
  Classes, Math, SysUtils, Types, aConst, aGalaxyStruct, CoopMenuArt, CoopServerLaunch, CoopSession, GameDiagnostics,
  GameInput, Globals, GlobalsV, GR_Main, GI_Main, GI_MessageBox, GI_GraphButton, GI_GraphBuf, GI_GAI, GI_Image,
  GI_Label, GI_Panel, GI_Edit, GR_GraphBuf, fCoopRoom;

const
  // Turn timer choices of the host (CoopTurnTimerSeconds), 0: none.
  TurnTimerChoices: array[0..5] of Integer = (0, 60, 120, 180, 300, 600);
  ServerAddress = '127.0.0.1';

type
  // p8-launch: how the lobby opens: as the player left it, or joining the server just started
  // with a save, or after that failed.
  TLobbyResume = (lrNone, lrJoin, lrFailed);

var
  // The lobby's choices, kept while the main menu reopens it (Resume).
  Chosen: Boolean = False;
  ChosenHosting, ChosenSaved: Boolean;
  ChosenPlayers, ChosenSlot: Integer;
  ChosenName, ChosenAddress: WideString;
  Resume: TLobbyResume = lrNone;
  // The lobby's "Create game" with "Load game" waits for the save list's choice.
  SavePending: Boolean = False;

type
  TCoopLobby = class(TMessageLoopGI)
    Hosting, Waiting, Saved: Boolean;
    // p8-launch: "Create game" starts a server and joins it (not with --coop-lobby-host); this
    // lobby did, and waits on it as its guest.
    UseServer, Launched: Boolean;
    // The place asked for, or CoopAnyPlace.
    Players, RangerSlot: Integer;
    Frame: TPanelGI;
    // The parts of the form: which game, its room, the server's address, this player's ranger;
    // while the room is waited for, its state in their place.
    GamePart, RoomPart, ServerPart, RangerPart, WaitPart: TPanelGI;
    Address, RangerName: TEditGI;
    HostTab, JoinTab, NewCard, SavedCard, Accept, Back: TGraphButtonGI;
    CountLess, CountMore, TimerLess, TimerMore, SlotLess, SlotMore: TGraphButtonGI;
    CountValue, TimerValue, SlotValue, WaitTitle, Status, Message: TLabelGI;
    HowLines: array[0..2] of TLabelGI;
    MessageMark: TImageGI;
    procedure Say(const Text: WideString; Problem: Boolean = False);
    procedure OnOpen; override;
    procedure ProcessCallbackTimers; override;
    procedure Change(Sender: TObjectGI);
    procedure Confirm(Sender: TObjectGI);
    procedure Cancel(Sender: TObjectGI);
    procedure KeyDown(Sender: TObjectGI; Key: Cardinal);
    procedure Refresh;
    function TakeChoice(out Choice: TCoopRangerChoice): Boolean;
    procedure Remember;
    procedure JoinServer;
  end;

function CoopLobbyResumeDue: Boolean;
begin
  Result := Resume <> lrNone;
end;

function CoopLobbyTakesSave(const FileName: WideString): Boolean;
var
  Error: UnicodeString;
begin
  Result := SavePending;
  if not Result then
    Exit;
  SavePending := False;
  if CoopLaunchServer(0, CoopTurnTimerSeconds, FileName, Error) then
    Resume := lrJoin
  else
    Resume := lrFailed;
end;

function TextButton(Owner: TObjectGI; const Name, Text: WideString; X, Y, W: Integer;
    OnClick: TObjectNotifyEventGI): TGraphButtonGI;
begin
  Result := TGraphButtonGI.Create(Owner);
  Result.SetName(Name);
  Result.SetPosition(Classes.Point(X, Y));
  Result.SetSize(Classes.Point(W, 27));
  Result.SetCaptionFontName(NormalFontName);
  Result.SetCaption(Text);
  Result.SetCaptionColor(CurrentPixelFormat.PackRgbBytes(17, 43, 48));
  Result.CaptionColors[1] := CurrentPixelFormat.PackRgbBytes(120, 46, 8);
  Result.HitKind := gbhRect;
  Result.UpOnlyDown := True;
  Result.EnterSound := 'Sound.ButtonEnter';
  Result.ClickSound := 'Sound.ButtonClick';
  Result.UpCallback := OnClick;
end;

// The entry is the menu's first, above "New game". The game's entries go half a step down, so that
// the column keeps its middle (the circle's) and stays clear of the game's title.
procedure AddCoopMenuButton(Parent: TMessageLoopGI; OnClick: TObjectNotifyEventGI);
const
  Entries: array[0..6] of WideString = ('New', 'Load', 'Settings', 'Score', 'Achievements', 'About', 'Exit');
var
  First, Entry: TObjectGI;
  Button: TGraphButtonGI;
  Name: WideString;
  Step: Integer;
begin
  First := Parent.GetByName('New');
  Step := Parent.GetByName('Load').LocalPosition.Y - First.LocalPosition.Y;
  for Name in Entries do
  begin
    Entry := Parent.GetByName(Name);
    Entry.SetPosition(Classes.Point(Entry.LocalPosition.X, Entry.LocalPosition.Y + Step div 2));
  end;
  Button := TextButton(First.Parent, 'CoopLobby', '', First.LocalPosition.X, First.LocalPosition.Y - Step,
      First.ClientSize.X, OnClick);
  Button.SetDepth(First.Depth);
  Button.SetSize(First.ClientSize);
  if not MakeCoopMenuPictures(Parent, Button) then
  begin
    Button.SetCaptionFontName(SmoothHugeFontName);
    Button.SetCaption(WideUpperCase(LocalizedText('Coop.Lobby')));
    Button.SetCaptionColor(CurrentPixelFormat.PackRgbBytes(255, 221, 146));
    Button.CaptionColors[1] := CurrentPixelFormat.PackRgbBytes(255, 255, 211);
    Button.SetCaptionShadowOffset(2);
  end;
  Button.UpdateStateVisuals;
end;

// p11-lobby: the window is the save list's: its frame over the darkened menu, the form on the large
// screen, what comes next on the upper right one, noise on the lower one (no link yet), messages
// on the bottom screen, the two buttons in their sockets. From the top down: create or join, then
// which game or whose, the room, this player's ranger.
procedure TCoopLobby.OnOpen;
const
  FrameWidth = 973;
  FrameHeight = 655;
  FormLeft = 94;       // the cards' column, 440 wide
  FormWidth = 440;
var
  Ink, Head, Bright: Cardinal;
  I: Integer;
  Noise: TPanelGI;
  Backdrop, Glass: TGraphBufGI;

  function Caption(Owner: TObjectGI; const Text: WideString; X, Y, W, H: Integer; Color: Cardinal): TLabelGI;
  begin
    Result := TLabelGI.Create(Owner);
    Result.SetFontName(NormalFontName);
    Result.SetPosition(Classes.Point(X, Y));
    Result.SetSize(Classes.Point(W, H));
    Result.SetTextAlignX(taxLeft);
    Result.SetTextAlignY(tayCenterEx);
    Result.SetTextColor(Color);
    Result.SetText(Text);
    Result.SetDepth(2);
  end;

  // A part of the form with its heading and a thin line under it.
  function Part(const Name, Text: WideString; Y, H: Integer): TPanelGI;
  var
    Rule: TImageGI;
    Line: TGraphBufGR;
  begin
    Result := TPanelGI.Create(Frame);
    Result.SetName(Name);
    Result.SetPosition(Classes.Point(FormLeft, Y));
    Result.SetSize(Classes.Point(FormWidth, H));
    Result.SetDepth(10);
    Caption(Result, WideUpperCase(LocalizedText(Text)), 0, 0, FormWidth, 16, Head).SetFontName(RangerFontName);
    Line := TGraphBufGR.Create(False);
    Line.AllocateRgbaTight(FormWidth, 1);
    Line.FillRect32(Rect(0, 0, FormWidth, 1), $FF507888);
    Rule := TImageGI.Create(Result);
    Rule.SetPosition(Classes.Point(0, 19));
    Rule.SetDepth(3);
    Rule.SetImagePath('GraphBuf');
    TakePicture(Rule, Line);
  end;

  function PartOf(Path: WideString): WideString;
  begin
    Result := 'GI,Bm.FormOptions2.2' + Path;
  end;

  function Key(Owner: TObjectGI; const Name, Art: WideString; X, Y: Integer): TGraphButtonGI;
  begin
    Result := TextButton(Owner, Name, '', X, Y, 28, Change);
    Result.SetKind(gbkDisable);
    Result.SetImageNormalPath(PartOf(Art + 'N'));
    Result.SetImageNormalActivePath(PartOf(Art + 'A'));
    Result.SetImageDownPath(PartOf(Art + 'D'));
    Result.SetImageDisabledPath(PartOf(Art + 'H'));
    // The key's picture is 20 high; the 28 around it take the click.
    Result.NormalOffset := Classes.Point(0, 4);
    Result.NormalActiveOffset := Result.NormalOffset;
    Result.DownOffset := Result.NormalOffset;
    Result.DisabledOffset := Result.NormalOffset;
    Result.SetSize(Classes.Point(28, 28));
    Result.SetDepth(2);
    Result.UpdateStateVisuals;
  end;

  // A value with a key on each side.
  function Stepper(Owner: TObjectGI; const Text, LessName, MoreName: WideString; Y: Integer;
      out Less, More: TGraphButtonGI): TLabelGI;
  begin
    Caption(Owner, LocalizedText(Text), 0, Y, 190, 28, Ink);
    Less := Key(Owner, LessName, 'TrackLeft', 200, Y);
    More := Key(Owner, MoreName, 'TrackRight', FormWidth - 28, Y);
    Result := Caption(Owner, '', 228, Y, FormWidth - 256, 28, Ink);
    Result.SetTextAlignX(taxCenter);
  end;

  function Edit(Owner: TObjectGI; const Name, Text: WideString; Y, Limit: Integer): TEditGI;
  begin
    Result := TEditGI.Create(Owner);
    Result.SetName(Name);
    Result.SetPosition(Classes.Point(200, Y));
    Result.SetSize(Classes.Point(FormWidth - 200, 26));
    Result.SetFontName(NormalFontName);
    Result.SetBorderEnabled(True);
    Result.SetBorderLightColor(CurrentPixelFormat.PackRgbBytes(28, 84, 104));
    Result.SetBorderDarkColor(CurrentPixelFormat.PackRgbBytes(28, 84, 104));
    Result.SetTextColor(Ink);
    Result.MaxLength := Limit;
    Result.SetText(Text);
    Result.SetDepth(2);
  end;

  // It stays pressed while it is the choice (Refresh).
  procedure Choosable(Button: TGraphButtonGI);
  begin
    Button.SetKind(gbkFix);
    Button.DownCallback := Change;
  end;

  function Tab(const Name, Text, Art: WideString; X: Integer): TGraphButtonGI;
  begin
    Result := TextButton(Frame, Name, WideUpperCase(LocalizedText(Text)), X, 64, 203, Change);
    Choosable(Result);
    Result.SetCaptionFontName(RangerFontName);
    Result.SetCaptionColor(CurrentPixelFormat.PackRgbBytes(0, 30, 48));
    Result.CaptionColors[1] := CurrentPixelFormat.PackRgbBytes(255, 255, 255);
    Result.CaptionColors[2] := CurrentPixelFormat.PackRgbBytes(120, 250, 255);
    Result.CaptionColors[3] := Result.CaptionColors[2];
    Result.SetImageNormalPath(PartOf(Art + 'N'));
    Result.SetImageDownPath(PartOf(Art + 'D'));
    Result.SetSize(Classes.Point(203, 51));
    Result.CaptionOffsets := Rect(0, 0, 0, 0);
    Result.SetDepth(10);
    Result.UpdateStateVisuals;
  end;

  function Card(const Name, Text: WideString; Y: Integer): TGraphButtonGI;
  begin
    Result := TextButton(GamePart, Name, LocalizedText(Text), 0, Y, FormWidth, Change);
    Choosable(Result);
    Result.SetCaptionColor(Ink);
    Result.CaptionColors[2] := CurrentPixelFormat.PackRgbBytes(255, 255, 255);
    Result.CaptionColors[3] := Result.CaptionColors[2];
    Result.SetImageNormalPath('GraphBuf');
    TakePicture(Result.ImageNormal, MakeLobbyCard(csRest));
    Result.SetImageNormalActivePath('GraphBuf');
    TakePicture(Result.ImageNormalActive, MakeLobbyCard(csLit));
    Result.SetImageDownPath('GraphBuf');
    TakePicture(Result.ImageDown, MakeLobbyCard(csChosen));
    Result.SetSize(Result.GetMaxStateImageSize);
    Result.SetDepth(2);
    Result.UpdateStateVisuals;
  end;

  // A button of the save list, with its caption's colours.
  function Socket(const Name, Art: WideString; Y: Integer; Click: TObjectNotifyEventGI): TGraphButtonGI;
  var
    State: Integer;
  begin
    Result := TextButton(Frame, Name, ' ', 638, Y, 110, Click);
    Result.SetKind(gbkDisable);
    Result.SetCaptionFontName(RangerFontName);
    Result.SetCaptionShadowOffset(1);
    for State := 0 to 5 do
    begin
      Result.CaptionColors[State] := CurrentPixelFormat.PackRgbBytes(0, 44, 70);
      Result.CaptionShadowColors[State] := CurrentPixelFormat.PackRgbBytes(37, 178, 189);
    end;
    Result.CaptionColors[1] := CurrentPixelFormat.PackRgbBytes(50, 240, 252);
    Result.CaptionShadowColors[1] := 0;
    for State := 4 to 5 do
    begin
      Result.CaptionColors[State] := CurrentPixelFormat.PackRgbBytes(120, 170, 200);
      Result.CaptionShadowColors[State] := 0;
    end;
    Result.SetImageNormalPath('GI,Bm.FormSave2.2' + Art + 'N');
    Result.SetImageDownPath('GI,Bm.FormSave2.2' + Art + 'D');
    if Art = 'Save' then
      Result.SetImageDisabledPath('GI,Bm.FormSave2.2SaveH');
    Result.SetSize(Result.GetMaxStateImageSize);
    Result.CaptionOffsets := Rect(0, -2, 1, 0);
    Result.SetDepth(1);
    Result.UpdateStateVisuals;
  end;

begin
  // A lobby the player opens starts from the defaults; one the main menu reopens (p8-launch) goes
  // on with the choices it had.
  if Resume = lrNone then
    Chosen := False;
  if not Chosen then
  begin
    Chosen := True;
    ChosenHosting := True;
    ChosenSaved := False;
    ChosenPlayers := 2;
    ChosenSlot := CoopAnyPlace;
    ChosenName := LocalizedText('Coop.Ranger');
    ChosenAddress := ServerAddress;
  end;
  UseServer := CoopCanLaunchServer and not CoopLobbyInProcess;
  Hosting := ChosenHosting;
  Saved := ChosenSaved;
  Players := ChosenPlayers;
  RangerSlot := ChosenSlot;
  Ink := CurrentPixelFormat.PackRgbBytes(8, 28, 35);
  Head := CurrentPixelFormat.PackRgbBytes(0, 62, 88);
  Bright := CurrentPixelFormat.PackRgbBytes(205, 226, 236);
  ContentPanel.KeyDownCallback := KeyDown;
  ViewportRect := Rect(0, 0, GameScreenWidth, GameScreenHeight);
  ContentPanel.SetSize(Classes.Point(GameScreenWidth, GameScreenHeight));
  Backdrop := TGraphBufGI.Create(ContentPanel, False);
  Backdrop.SetSize(Classes.Point(GameScreenWidth, GameScreenHeight));
  Backdrop.SetDepth(100);
  Backdrop.BindExternalGraphBuf(AuxRenderBuffer);
  Frame := TPanelGI.Create(ContentPanel);
  Frame.SetName('LobbyFrame');
  Frame.SetSize(Classes.Point(FrameWidth, FrameHeight));
  Frame.SetPosition(Classes.Point((GameScreenWidth - FrameWidth) div 2, (GameScreenHeight - FrameHeight) div 2 - 35 + 17));
  Frame.SetDepth(10);
  // Dark glass on both right screens, noise on the lower one, both behind the frame.
  Glass := TGraphBufGI.Create(Frame, False);
  Glass.GraphBuf.AllocateRgbaTight(300, 444);
  Glass.GraphBuf.FillRect32(Rect(0, 0, 300, 444), $E6040E18);
  Glass.SourceHasPerPixelAlpha := True;
  Glass.SetPosition(Classes.Point(619, 47));
  Glass.SetSize(Classes.Point(300, 444));
  Glass.SetDepth(99);
  Noise := TPanelGI.Create(Frame);
  Noise.SetPosition(Classes.Point(618, 276));
  Noise.SetSize(Classes.Point(302, 215));
  Noise.SetDepth(98);
  with TgaiGI.Create(Noise) do
  begin
    SetImagePath('Bm.FormSave2.2Anim');
    SetSize(Classes.Point(302, 444));
    SetPosition(Classes.Point(0, 47 - 276));
    SequenceIndex := 0;
    UpdateAutoGeometry;
    RestartPlayback;
  end;
  with TImageGI.Create(Frame) do
  begin
    SetDepth(97);
    SetImagePath('GraphBuf');
    TakePicture(TImageGI(Frame.LastChild), MakeLobbyFrame);
  end;
  with Caption(Frame, WideUpperCase(LocalizedText('Coop.Lobby')), 337, 14, 300, 25, CurrentPixelFormat.PackRgbBytes(50, 240, 252)) do
  begin
    SetFontName(RangerFontName);
    SetTextAlignX(taxCenter);
  end;
  HostTab := Tab('LobbyHost', 'Coop.Create', 'Planet', FormLeft + 13);
  JoinTab := Tab('LobbyJoin', 'Coop.Join', 'Space', FormLeft + 224);
  GamePart := Part('LobbyGamePart', 'Coop.TabGame', 136, 126);
  NewCard := Card('LobbyNew', 'Coop.LobbyNew', 28);
  SavedCard := Card('LobbyGame', 'Coop.LobbySaved', 78);
  RoomPart := Part('LobbyRoomPart', 'Coop.LobbyRoom', 284, 90);
  CountValue := Stepper(RoomPart, 'Coop.LobbyPlayers', 'LobbyCountLess', 'LobbyCount', 26, CountLess, CountMore);
  TimerValue := Stepper(RoomPart, 'Coop.TurnTime', 'LobbyTimerLess', 'LobbyTimer', 58, TimerLess, TimerMore);
  ServerPart := Part('LobbyServerPart', 'Coop.LobbyServer', 136, 60);
  Caption(ServerPart, LocalizedText('Coop.Address'), 0, 28, 190, 26, Ink);
  Address := Edit(ServerPart, 'LobbyAddress', ChosenAddress, 28, 64);
  RangerPart := Part('LobbyRangerPart', 'Coop.Ranger', 394, 92);
  Caption(RangerPart, LocalizedText('Coop.LobbyName'), 0, 28, 190, 26, Ink);
  RangerName := Edit(RangerPart, 'LobbyName', ChosenName, 28, 24);
  SlotValue := Stepper(RangerPart, 'Coop.Slot', 'LobbySlotLess', 'LobbySlot', 60, SlotLess, SlotMore);
  WaitPart := TPanelGI.Create(Frame);
  WaitPart.SetName('LobbyWait');
  WaitPart.SetPosition(Classes.Point(FormLeft, 100));
  WaitPart.SetSize(Classes.Point(FormWidth, 380));
  WaitPart.SetDepth(10);
  WaitTitle := Caption(WaitPart, '', 0, 0, FormWidth, 30, Ink);
  WaitTitle.SetFontName(SmoothBigFontName);
  Status := Caption(WaitPart, '', 0, 48, FormWidth, 320, Ink);
  Status.SetTextAlignY(tayTop);
  Status.SetWordWrapEnabled(True);
  with Caption(Frame, WideUpperCase(LocalizedText('Coop.LobbyHow')), 640, 70, 258, 18, CurrentPixelFormat.PackRgbBytes(50, 200, 226)) do
    SetFontName(RangerFontName);
  for I := 0 to High(HowLines) do
  begin
    with Caption(Frame, IntToStr(I + 1), 640, 100 + I * 52, 20, 18, CurrentPixelFormat.PackRgbBytes(255, 200, 110)) do
      SetFontName(NormalFontName);
    HowLines[I] := Caption(Frame, '', 662, 100 + I * 52, 236, 48, Bright);
    HowLines[I].SetTextAlignY(tayTop);
    HowLines[I].SetWordWrapEnabled(True);
  end;
  MessageMark := TImageGI.Create(Frame);
  MessageMark.SetImagePath(PartOf('Warning'));
  MessageMark.SetSize(MessageMark.GetContentSize);
  MessageMark.SetPosition(Classes.Point(FormLeft, 556));
  MessageMark.SetDepth(2);
  Message := Caption(Frame, '', FormLeft, 540, FormWidth, 50, Ink);
  Message.SetName('LobbyMessage');
  Message.SetWordWrapEnabled(True);
  Accept := Socket('LobbyAccept', 'Save', 507, Confirm);
  Back := Socket('LobbyBack', 'Cancel', 589, Cancel);
  with TextButton(Frame, 'LobbyClose', '', 891, 564, 59, Cancel) do
  begin
    SetImageNormalPath('GI,Bm.FormSave2.2CloseN');
    SetImageNormalActivePath('GI,Bm.FormSave2.2CloseA');
    SetImageDownPath('GI,Bm.FormSave2.2CloseD');
    SetSize(GetMaxStateImageSize);
    SetDepth(1);
    UpdateStateVisuals;
  end;
  case Resume of
    lrJoin:
      begin
        Hosting := True;
        Saved := True;
        JoinServer;
      end;
    lrFailed:
      begin
        Hosting := True;
        Saved := True;
      end;
  end;
  Refresh;
  if Resume = lrFailed then
    Say(LocalizedText('Coop.LaunchFailed'), True);
  Resume := lrNone;
  ContentPanel.UpdateAbsolutePosition;
  ContentPanel.UpdateSubtreeHitBounds;
end;

// The message on the bottom screen; a problem has the warning sign beside it.
procedure TCoopLobby.Say(const Text: WideString; Problem: Boolean);
var
  Left: Integer;
begin
  Left := 94;
  if Problem then
    Inc(Left, 30);
  if (Message.TextLines.Text = Text) and (Message.LocalPosition.X = Left) then
    Exit;
  MessageMark.SetActive(Problem);
  Message.SetPosition(Classes.Point(Left, Message.LocalPosition.Y));
  Message.SetSize(Classes.Point(534 - Left, Message.ClientSize.Y));
  if Problem then
    Message.SetTextColor(CurrentPixelFormat.PackRgbBytes(120, 24, 0))
  else
    Message.SetTextColor(CurrentPixelFormat.PackRgbBytes(8, 28, 35));
  Message.SetText(Text);
  Frame.UpdateAbsolutePosition;
  Frame.UpdateSubtreeHitBounds;
end;

procedure TCoopLobby.Refresh;
var
  I: Integer;
  How, Action: WideString;
begin
  HostTab.SetActive(not Waiting);
  JoinTab.SetActive(not Waiting);
  HostTab.SetDown(Hosting);
  JoinTab.SetDown(not Hosting);
  GamePart.SetActive(not Waiting and Hosting);
  NewCard.SetDown(not Saved);
  SavedCard.SetDown(Saved);
  RoomPart.SetActive(not Waiting and Hosting);
  ServerPart.SetActive(not Waiting and not Hosting);
  // A server's creator is its guest too: it has a ranger's name and place here.
  RangerPart.SetActive(not Waiting and (not Hosting or UseServer));
  WaitPart.SetActive(Waiting);
  if Hosting then
    RangerPart.SetPosition(Classes.Point(RangerPart.LocalPosition.X, 394))
  else
    RangerPart.SetPosition(Classes.Point(RangerPart.LocalPosition.X, 218));
  // A save has its own number of rangers.
  CountLess.SetDisabled(Saved or (Players <= 2));
  CountMore.SetDisabled(Saved or (Players >= MaxHumanPlayers));
  if Saved then
    CountValue.SetText(LocalizedText('Coop.LobbyAsSaved'))
  else
    CountValue.SetText(IntToStr(Players));
  TimerLess.SetDisabled(CoopTurnTimerSeconds <= 0);
  TimerMore.SetDisabled(CoopTurnTimerSeconds >= TurnTimerChoices[High(TurnTimerChoices)]);
  if CoopTurnTimerSeconds > 0 then
    TimerValue.SetText(IntToStr(CoopTurnTimerSeconds div 60) + ' ' + LocalizedText('Coop.Minutes'))
  else
    TimerValue.SetText(LocalizedText('Coop.TurnTimeOff'));
  if RangerSlot = CoopAnyPlace then
    SlotValue.SetText(LocalizedText('Coop.LobbyAnyPlace'))
  else
    SlotValue.SetText(IntToStr(RangerSlot + 1));
  if not Hosting then
    How := 'Join'
  else if Saved then
    How := 'Saved'
  else
    How := 'New';
  for I := 0 to High(HowLines) do
    HowLines[I].SetText(LocalizedText('Coop.LobbyHow' + How + IntToStr(I + 1)));
  // The in-process host goes on from its room here; the others only wait.
  if Waiting and Hosting and not Launched then
    Action := 'Next'
  else if not Hosting then
    Action := 'Join'
  else if Saved then
    Action := 'Choose'
  else
    Action := 'Create';
  Accept.SetCaption(WideUpperCase(LocalizedText('Coop.LobbyDo' + Action)));
  if Waiting then
    Back.SetCaption(WideUpperCase(LocalizedText('Coop.LobbyDoCancel')))
  else
    Back.SetCaption(WideUpperCase(LocalizedText('Coop.LobbyDoBack')));
  Accept.SetDisabled(Waiting);
  if Waiting then
  begin
    WaitTitle.SetText(LocalizedText('Coop.Connecting'));
    Status.SetText('');
    if Hosting then
      Say('')
    else
      Say(LocalizedText('Coop.LobbyHintWait'));
  end
  else
    Say(LocalizedText('Coop.LobbyHint' + How));
  ContentPanel.UpdateAbsolutePosition;
  ContentPanel.UpdateSubtreeHitBounds;
  ContentPanel.Invalidate;
end;

procedure TCoopLobby.Change(Sender: TObjectGI);
var
  I, Step: Integer;
begin
  if (Sender = TimerLess) or (Sender = TimerMore) then
  begin
    Step := 0;
    for I := 0 to High(TurnTimerChoices) do
      if TurnTimerChoices[I] <= CoopTurnTimerSeconds then
        Step := I;
    if Sender = TimerMore then
      Inc(Step)
    else if TurnTimerChoices[Step] = CoopTurnTimerSeconds then
      Dec(Step);
    CoopTurnTimerSeconds := TurnTimerChoices[EnsureRange(Step, 0, High(TurnTimerChoices))];
  end
  else if Sender = HostTab then Hosting := True
  else if Sender = JoinTab then Hosting := False
  else if Sender = NewCard then Saved := False
  else if Sender = SavedCard then Saved := True
  else if Sender = CountLess then Players := Max(2, Players - 1)
  else if Sender = CountMore then Players := Min(MaxHumanPlayers, Players + 1)
  else if Sender = SlotMore then
  begin
    // Any, 1, 2, 3, 4 and around.
    if RangerSlot = CoopAnyPlace then RangerSlot := 0
    else if RangerSlot = MaxHumanPlayers - 1 then RangerSlot := CoopAnyPlace
    else Inc(RangerSlot);
  end
  else if Sender = SlotLess then
  begin
    if RangerSlot = CoopAnyPlace then RangerSlot := MaxHumanPlayers - 1
    else if RangerSlot = 0 then RangerSlot := CoopAnyPlace
    else Dec(RangerSlot);
  end;
  Refresh;
end;

function TCoopLobby.TakeChoice(out Choice: TCoopRangerChoice): Boolean;
begin
  Choice := CoopDefaultRangerChoice(Trim(RangerName.Text));
  Result := ValidCoopRangerName(Choice.Name);
  if not Result then
  begin
    Say(LocalizedText('FormGameSet2.Common.ErrorName'), True);
    Exit;
  end;
end;

procedure TCoopLobby.Remember;
begin
  ChosenHosting := Hosting;
  ChosenSaved := Saved;
  ChosenPlayers := Players;
  ChosenSlot := RangerSlot;
  ChosenName := Trim(RangerName.Text);
  ChosenAddress := Trim(Address.Text);
end;

// p8-launch: the player's game joins the server it started, as a guest of this computer (its
// administrator, p8-admin).
procedure TCoopLobby.JoinServer;
var
  Choice: TCoopRangerChoice;
begin
  Choice := CoopDefaultRangerChoice(ChosenName);
  CoopAdminKey := CoopOwnServerKey;
  JoinCoopRoom(ServerAddress, ChosenSlot, Choice);
  Launched := True;
  Waiting := True;
end;

procedure TCoopLobby.Confirm(Sender: TObjectGI);
var
  Choice: TCoopRangerChoice;
  Error: UnicodeString;
begin
  if Waiting then
  begin
    // A server's guest: its new campaign is asked for in the room window (p9-settings).
    if not Launched and Hosting and LockCoopRoom then RequestClose(1);
    Exit;
  end;
  if Hosting and UseServer then
  begin
    if not TakeChoice(Choice) then
      Exit;
    Remember;
    if CoopOwnServerRunning then
    begin
      if ShowMessageBoxGI(Self, LocalizedText('Coop.ServerRunning'), mbgOK or mbgCancel or mbgQuestion) <> mbgResultOK then
        Exit;
      CoopStopOwnServer;
    end;
    if not CoopServerPortFree(Error) then
    begin
      LogGameMessage(gllWarning, 'net', 'The co-op port is taken: ' + Error);
      Say(LocalizedText('Coop.PortBusy'), True);
      Exit;
    end;
    if Saved then
    begin
      // The save list picks the server's game (CoopLobbyTakesSave).
      SavePending := True;
      RequestClose(4);
      Exit;
    end;
    if not CoopLaunchServer(Players, CoopTurnTimerSeconds, '', Error) then
    begin
      Say(LocalizedText('Coop.LaunchFailed'), True);
      Exit;
    end;
    JoinServer;
    Refresh;
    Exit;
  end;
  if Hosting and Saved then
  begin
    // The room opens once the save is loaded: its rangers make it (CoopAfterGameLoaded).
    Remember;
    CoopContinuePending := True;
    RequestClose(4);
    Exit;
  end;
  if Hosting then
  begin
    Remember;
    if not OpenCoopRoom(Players) then
    begin
      Say(CoopRoomStatus, True);
      LeaveCoopRoom;
      Exit;
    end;
  end
  else
  begin
    if not TakeChoice(Choice) then
      Exit;
    if Trim(Address.Text) = '' then
    begin
      Say(LocalizedText('Coop.LobbyNoAddress'), True);
      Exit;
    end;
    Remember;
    // Back to this computer's own server (after a crash): its administrator key.
    if CoopOwnServerKey <> '' then
      CoopAdminKey := CoopOwnServerKey;
    JoinCoopRoom(string(Trim(Address.Text)), RangerSlot, Choice);
  end;
  Waiting := True;
  Refresh;
end;

procedure TCoopLobby.Cancel(Sender: TObjectGI);
begin
  // Back to the form; the cross closes the window.
  if Waiting and not Hosting and ((Sender = nil) or (Sender = Back)) then
  begin
    LeaveCoopRoom;
    Waiting := False;
    Refresh;
    Exit;
  end;
  RequestClose(2);
end;

procedure TCoopLobby.KeyDown(Sender: TObjectGI; Key: Cardinal);
begin
  if Key = VK_ESCAPE then Cancel(nil)
  else if Key = VK_RETURN then Confirm(nil);
end;

procedure TCoopLobby.ProcessCallbackTimers;
var
  Title, Text: WideString;
begin
  inherited ProcessCallbackTimers;
  if not Waiting or (ExitCode <> 0) then Exit;
  // A guest in a new campaign's room goes on in the room window (p9-window), so does one in a
  // server's save room that has not begun (p9-continue); a save's room that has (a guest back in
  // its game) or the in-process host's waits here for the galaxy.
  if (CoopRole = crClient) and not CoopJoinRefused and (CoopRoomOwnPlace >= 0)
      and (not CoopRoomIsSave or CoopRoomSaveOpen) then
  begin
    RequestClose(6);
    Exit;
  end;
  // The connection's state in the heading, the room's rangers or what went wrong under it.
  Text := CoopRoomStatus;
  if CoopJoinRefused then
    Title := 'Coop.JoinFailed'
  else if (CoopRole = crClient) and (CoopRoomOwnPlace < 0) then
    Title := 'Coop.Connecting'
  else if Launched and CoopServerStartSent then
    Title := 'Coop.ServerMaking'
  else if Hosting and not Launched and CoopRoomFull then
    Title := 'Coop.Configure'
  else if Hosting then
    Title := 'Coop.WaitPlayers'
  else
    Title := 'Coop.Wait';
  Title := LocalizedText(Title);
  if Text = Title then
    Text := '';
  if (Text = '') and not Hosting then
    Text := LocalizedText('Coop.Address') + ': ' + ChosenAddress;
  WaitTitle.SetText(Title);
  Status.SetText(Text);
  if CoopJoinRefused and not Hosting then
  begin
    Say(LocalizedText('Coop.LobbyHintRefused'), True);
    Back.SetCaption(WideUpperCase(LocalizedText('Coop.LobbyDoBack')));
  end;
  Accept.SetDisabled(Launched or not Hosting or not CoopRoomFull);
  if (Launched or not Hosting) and CoopRoomHasSnapshot then
    RequestClose(3);
end;

function ShowCoopLobby(Parent: TMessageLoopGI): Integer;
var
  Dialog: TCoopLobby;
  Cursor: TCursorStateGI;
  Code: Integer;
  Launched: Boolean;
begin
  Parent.RootUiObject.OnModalSuspend;
  Parent.CaptureCursorState(@Cursor);
  Parent.SetCursorActive(False);
  // The menu, darkened, stays behind the window, as behind the save list.
  Parent.Present;
  CaptureScreenBackground(True, 0);
  Launched := False;
  Dialog := TCoopLobby.Create;
  Parent.ChildLoop := Dialog;
  try
    Dialog.ParentLoop := Parent;
    Dialog.InitializeDefaults;
    Code := Dialog.Run;
    Launched := Dialog.Launched;
  finally
    Parent.ChildLoop := nil;
    Dialog.Free;
    Parent.InvalidateViewport;
    Parent.RestoreCursorState(@Cursor);
    Parent.UpdateCursorPosition;
    Parent.RootUiObject.OnModalResume;
  end;
  if Code = 6 then
    Code := ShowCoopRoom(Parent, ChosenName);
  // A server this lobby started and left before its game: it goes too.
  if Launched and (Code <> 3) then
    CoopStopOwnServer;
  if not (Code in [1, 3, 4]) then LeaveCoopRoom;
  Result := Code;
end;

end.
