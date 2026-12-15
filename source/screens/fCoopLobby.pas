unit fCoopLobby;

{$I GameOptions.inc}

interface

uses GI_MessageLoop;

procedure AddCoopMenuButton(Parent: TMessageLoopGI; OnClick: TObjectNotifyEventGI);
// The lobby's result: 1 the host sets up a new campaign, 3 a guest has the host's game,
// 4 the host loads a saved game (CoopContinuePending; checklist p7-save), 5 the server's
// administrator sets its campaign's galaxy on the new game screen (CoopServerSetup; p8-launch),
// else nothing.
function ShowCoopLobby(Parent: TMessageLoopGI): Integer;
// p8-launch: the main menu opens the lobby again by itself (back from the new game screen of a
// server's campaign, or from the save list with a save for the server).
function CoopLobbyResumeDue: Boolean;
// p8-launch: the save list's load while the lobby's "Create game" waits for a save: the server is
// started with it, and the main menu opens the lobby to join it. False: a load as usual.
function CoopLobbyTakesSave(const FileName: WideString): Boolean;

implementation

uses
  Classes, SysUtils, Types, aConst, aGalaxyStruct, CoopServerLaunch, CoopSession, GameDiagnostics,
  GameInput, Globals, GlobalsV, GR_Main, GI_Main, GI_MessageBox, GI_Window, GI_GraphButton, GI_Label,
  GI_Edit;

const
  // Turn timer choices of the host (CoopTurnTimerSeconds), 0: none.
  TurnTimerChoices: array[0..5] of Integer = (0, 60, 120, 180, 300, 600);
  Presets: array[0..2] of Byte = (1, 3, 5);
  ServerAddress = '127.0.0.1';

type
  // p8-launch: how the lobby opens: as the player left it, or back on its server's room (from
  // the new game screen), or joining the server just started with a save, or after that failed.
  TLobbyResume = (lrNone, lrRoom, lrJoin, lrFailed);

var
  // The lobby's choices, kept while the main menu reopens it (Resume).
  Chosen: Boolean = False;
  ChosenHosting, ChosenSaved: Boolean;
  ChosenPlayers, ChosenSlot, ChosenPreset: Integer;
  ChosenRace: TOwnerId;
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
    Players, RangerSlot, PresetIndex: Integer;
    Race: TOwnerId;
    Address, RangerName: TEditGI;
    HostTab, JoinTab, CountButton, GameButton, TimerButton, SlotButton, RaceButton, CareerButton: TGraphButtonGI;
    AddressLabel, NameLabel, Status, ActionLabel: TLabelGI;
    Accept: TGraphButtonGI;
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

procedure AddCoopMenuButton(Parent: TMessageLoopGI; OnClick: TObjectNotifyEventGI);
var
  NewButton: TObjectGI;
  Button: TGraphButtonGI;
begin
  NewButton := Parent.GetByName('New');
  Button := TextButton(NewButton.Parent, 'CoopLobby', WideUpperCase(LocalizedText('Coop.Lobby')),
      NewButton.LocalPosition.X, NewButton.LocalPosition.Y - 31, NewButton.ClientSize.X, OnClick);
  Button.SetDepth(NewButton.Depth - 1);
  Button.SetCaptionFontName(SmoothHugeFontName);
  Button.SetCaptionColor(CurrentPixelFormat.PackRgbBytes(255, 221, 146));
  Button.CaptionColors[1] := CurrentPixelFormat.PackRgbBytes(255, 255, 211);
  Button.SetCaptionShadowOffset(2);
end;

procedure TCoopLobby.OnOpen;
var
  Window: TWindowGI;
  Size: TPoint;

  function Caption(const Text: WideString; X, Y, W, H: Integer): TLabelGI;
  begin
    Result := TLabelGI.Create(ContentPanel);
    Result.SetFontName(NormalFontName);
    Result.SetPosition(Classes.Point(X, Y));
    Result.SetSize(Classes.Point(W, H));
    Result.SetTextColor(CurrentPixelFormat.PackRgbBytes(8, 28, 35));
    Result.SetText(Text);
  end;

  function ChoiceButton(const Name, Text, Art: WideString; X, Y, W: Integer): TGraphButtonGI;
  var
    Path: WideString;
  begin
    Result := TextButton(ContentPanel, Name, Text, X, Y, W, Change);
    Path := 'GI,Bm.FormOptions2.' + GiResourceSuffix + Art;
    Result.SetImageNormalPath(Path + 'N');
    Result.SetImageNormalActivePath(Path + 'A');
    Result.SetImageDownPath(Path + 'D');
    Result.NormalOffset := Classes.Point(0, (27 - Result.ImageNormal.ClientSize.Y) div 2);
    Result.NormalActiveOffset := Result.NormalOffset;
    Result.DownOffset := Result.NormalOffset;
    Result.CaptionOffsets := Rect(6, 0, 6, 0);
    Result.UpdateStateImagePlacement;
    Result.UpdateStateVisuals;
  end;

  function Edit(const Name, Text: WideString; Y, Limit: Integer): TEditGI;
  begin
    Result := TEditGI.Create(ContentPanel);
    Result.SetName(Name);
    Result.SetPosition(Classes.Point(172, Y));
    Result.SetSize(Classes.Point(230, 24));
    Result.SetFontName(NormalFontName);
    Result.SetBorderEnabled(True);
    Result.SetTextColor(CurrentPixelFormat.PackRgbBytes(8, 28, 35));
    Result.MaxLength := Limit;
    Result.SetText(Text);
  end;

  function Icon(const Name, Art: WideString; X: Integer; Click: TObjectNotifyEventGI): TGraphButtonGI;
  var
    Path: WideString;
  begin
    Result := TGraphButtonGI.Create(ContentPanel);
    Result.SetName(Name);
    Path := 'GI,Bm.FormMessageBox.' + GiResourceSuffix + Art;
    Result.SetImageNormalPath(Path + 'N');
    Result.SetImageNormalActivePath(Path + 'A');
    Result.SetImageDownPath(Path + 'D');
    Result.SetSize(Result.GetMaxStateImageSize);
    Result.SetPosition(Classes.Point(X, Size.Y - 50));
    Result.HitKind := gbhRect;
    Result.UpOnlyDown := True;
    Result.ClickSound := 'Sound.ButtonClick';
    Result.UpdateStateImagePlacement;
    Result.UpdateStateVisuals;
    Result.UpCallback := Click;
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
    ChosenSlot := 1;
    ChosenRace := oiHuman;
    ChosenPreset := 1;
    ChosenName := LocalizedText('Coop.Ranger');
    ChosenAddress := ServerAddress;
  end;
  UseServer := CoopCanLaunchServer and not CoopLobbyInProcess;
  Hosting := ChosenHosting;
  Saved := ChosenSaved;
  Players := ChosenPlayers;
  RangerSlot := ChosenSlot;
  Race := ChosenRace;
  PresetIndex := ChosenPreset;
  // The player hosting by itself plays slot 0; a server's guest may take any.
  if not UseServer and (RangerSlot = 0) then
    RangerSlot := 1;
  ContentPanel.KeyDownCallback := KeyDown;
  Window := TWindowGI.Create(ContentPanel);
  Window.SetDepth(1);
  Window.SetConfigPath('Style.Window.' + GiResourceSuffix + 'MessageBox');
  Window.SetSize(Classes.Point(448, 336));
  Window.UpdateAutoGeometry;
  Size := Window.ClientSize;
  ViewportRect := Bounds((GameScreenWidth - Size.X) div 2, (GameScreenHeight - Size.Y) div 2, Size.X, Size.Y);
  ContentPanel.SetPosition(ViewportRect.TopLeft);
  ContentPanel.SetSize(Size);
  Caption(LocalizedText('Coop.Lobby'), 34, 25, 380, 32).SetFontName(SmoothBigFontName);
  HostTab := ChoiceButton('LobbyHost', LocalizedText('Coop.Create'), 'Switch', 34, 60, 176);
  JoinTab := ChoiceButton('LobbyJoin', LocalizedText('Coop.Join'), 'Switch', 224, 60, 178);
  CountButton := ChoiceButton('LobbyCount', '', 'TrackRight', 34, 108, 176);
  GameButton := ChoiceButton('LobbyGame', '', 'TrackRight', 224, 108, 178);
  TimerButton := ChoiceButton('LobbyTimer', '', 'TrackRight', 34, 142, 260);
  AddressLabel := Caption(LocalizedText('Coop.Address'), 34, 108, 136, 24);
  Address := Edit('LobbyAddress', ChosenAddress, 104, 64);
  NameLabel := Caption(LocalizedText('Coop.Name'), 34, 142, 136, 24);
  RangerName := Edit('LobbyName', ChosenName, 138, 24);
  SlotButton := ChoiceButton('LobbySlot', '', 'TrackRight', 34, 177, 110);
  RaceButton := ChoiceButton('LobbyRace', '', 'TrackRight', 150, 177, 122);
  CareerButton := ChoiceButton('LobbyCareer', '', 'TrackRight', 278, 177, 124);
  Status := Caption('', 34, 108, 370, 116);
  ActionLabel := Caption('', 34, Size.Y - 78, 370, 24);
  ActionLabel.SetTextAlignX(taxCenter);
  Accept := Icon('LobbyAccept', 'Ok', Size.X div 2 - 54, Confirm);
  Icon('LobbyBack', 'Cancel', Size.X div 2 + 6, Cancel);
  case Resume of
    lrRoom:
      begin
        // Back from the new game screen: the room is the same, its galaxy set or not.
        CoopTakeKeptRoom;
        CoopServerSetup := False;
        Hosting := True;
        Launched := True;
        Waiting := True;
      end;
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
    ActionLabel.SetText(LocalizedText('Coop.LaunchFailed'));
  Resume := lrNone;
  ContentPanel.UpdateAbsolutePosition;
  ContentPanel.UpdateSubtreeHitBounds;
end;

procedure TCoopLobby.Refresh;
var
  Guest, Ranger: Boolean;
begin
  Guest := not Waiting and not Hosting;
  // A server's creator is its guest too: it chooses its ranger here (below the game's choices).
  Ranger := Guest or (not Waiting and Hosting and UseServer);
  HostTab.SetActive(not Waiting);
  JoinTab.SetActive(not Waiting);
  HostTab.SetDown(Hosting);
  JoinTab.SetDown(not Hosting);
  CountButton.SetActive(not Waiting and Hosting and not Saved);
  GameButton.SetActive(not Waiting and Hosting);
  TimerButton.SetActive(not Waiting and Hosting);
  AddressLabel.SetActive(Guest);
  Address.SetActive(Guest);
  if Hosting then
  begin
    NameLabel.SetPosition(Classes.Point(34, 215));
    RangerName.SetPosition(Classes.Point(172, 211));
  end
  else
  begin
    NameLabel.SetPosition(Classes.Point(34, 142));
    RangerName.SetPosition(Classes.Point(172, 138));
  end;
  NameLabel.SetActive(Ranger);
  RangerName.SetActive(Ranger);
  SlotButton.SetActive(Ranger);
  RaceButton.SetActive(Ranger);
  CareerButton.SetActive(Ranger);
  Status.SetActive(Waiting);
  ActionLabel.SetActive(True);
  CountButton.SetCaption(LocalizedText('Coop.Players') + ' ' + IntToStr(Players));
  if Saved then
    GameButton.SetCaption(LocalizedText('Coop.SavedGame'))
  else
    GameButton.SetCaption(LocalizedText('Coop.NewGame'));
  if CoopTurnTimerSeconds > 0 then
    TimerButton.SetCaption(LocalizedText('Coop.TurnTime') + ': ' + IntToStr(CoopTurnTimerSeconds div 60) + ' '
        + LocalizedText('Coop.Minutes'))
  else
    TimerButton.SetCaption(LocalizedText('Coop.TurnTime') + ': ' + LocalizedText('Coop.TurnTimeOff'));
  SlotButton.SetCaption(LocalizedText('Coop.Slot') + ' ' + IntToStr(RangerSlot + 1));
  RaceButton.SetCaption(OwnerInfo[Race].DisplayName);
  CareerButton.SetCaption(LocalizedText('Coop.Career' + IntToStr(PresetIndex)));
  ContentPanel.UpdateAbsolutePosition;
  ContentPanel.UpdateSubtreeHitBounds;
  Accept.SetActive((Hosting and not Launched) or not Waiting or (Launched and CoopRoomReadyToStart));
  if Launched and Waiting then ActionLabel.SetText(LocalizedText('Coop.Connecting'))
  else if Waiting and Hosting then ActionLabel.SetText(LocalizedText('Coop.Configure'))
  else if Waiting then ActionLabel.SetText(LocalizedText('Coop.Wait'))
  else if Hosting and Saved then ActionLabel.SetText(LocalizedText('Coop.SavedGame'))
  else if Hosting then ActionLabel.SetText(LocalizedText('Coop.Create'))
  else ActionLabel.SetText(LocalizedText('Coop.Join'));
  ContentPanel.Invalidate;
end;

procedure TCoopLobby.Change(Sender: TObjectGI);
var
  I, Next: Integer;
begin
  if Sender = TimerButton then
  begin
    Next := TurnTimerChoices[0];
    for I := High(TurnTimerChoices) downto 0 do
      if TurnTimerChoices[I] > CoopTurnTimerSeconds then
        Next := TurnTimerChoices[I];
    CoopTurnTimerSeconds := Next;
  end
  else if Sender = HostTab then Hosting := True
  else if Sender = JoinTab then Hosting := False
  else if Sender = GameButton then Saved := not Saved
  else if Sender = CountButton then Players := 2 + (Players - 1) mod (MaxHumanPlayers - 1)
  else if Sender = SlotButton then
  begin
    RangerSlot := (RangerSlot + 1) mod MaxHumanPlayers;
    if not UseServer and Hosting and (RangerSlot = 0) then RangerSlot := 1;
  end
  else if Sender = RaceButton then Race := TOwnerId((Ord(Race) + 1) mod (Ord(oiGaal) + 1))
  else if Sender = CareerButton then PresetIndex := (PresetIndex + 1) mod 3;
  Refresh;
end;

function TCoopLobby.TakeChoice(out Choice: TCoopRangerChoice): Boolean;
begin
  Choice := Default(TCoopRangerChoice);
  Choice.Name := Trim(RangerName.Text);
  Result := ValidCoopRangerName(Choice.Name);
  if not Result then
  begin
    ActionLabel.SetText(LocalizedText('FormGameSet2.Common.ErrorName'));
    Exit;
  end;
  Choice.Race := Race;
  Choice.Preset := Presets[PresetIndex];
end;

procedure TCoopLobby.Remember;
begin
  ChosenHosting := Hosting;
  ChosenSaved := Saved;
  ChosenPlayers := Players;
  ChosenSlot := RangerSlot;
  ChosenRace := Race;
  ChosenPreset := PresetIndex;
  ChosenName := Trim(RangerName.Text);
  ChosenAddress := Trim(Address.Text);
end;

// p8-launch: the player's game joins the server it started, as a guest of this computer (its
// administrator, p8-admin).
procedure TCoopLobby.JoinServer;
var
  Choice: TCoopRangerChoice;
begin
  Choice := Default(TCoopRangerChoice);
  Choice.Name := ChosenName;
  Choice.Race := ChosenRace;
  Choice.Preset := Presets[ChosenPreset];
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
    if Launched then
    begin
      // The room is full: its galaxy is set on the new game screen, and the server makes it.
      if CoopRoomReadyToStart then
      begin
        Resume := lrRoom;
        CoopKeepMenuRoom;
        RequestClose(5);
      end;
    end
    else if Hosting and LockCoopRoom then RequestClose(1);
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
      ActionLabel.SetText(LocalizedText('Coop.PortBusy'));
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
      ActionLabel.SetText(LocalizedText('Coop.LaunchFailed'));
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
      ActionLabel.SetText(CoopRoomStatus);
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
      ActionLabel.SetText(LocalizedText('Coop.Address'));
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
  if Waiting and not Hosting and CoopJoinRefused then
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
begin
  inherited ProcessCallbackTimers;
  if not Waiting or (ExitCode <> 0) then Exit;
  Status.SetText(CoopRoomStatus);
  if Launched then
  begin
    Accept.SetActive(CoopRoomReadyToStart);
    if CoopJoinRefused then ActionLabel.SetText(LocalizedText('Coop.JoinFailed'))
    else if CoopRoomReadyToStart then ActionLabel.SetText(LocalizedText('Coop.Configure'))
    else if CoopServerStartSent then ActionLabel.SetText(LocalizedText('Coop.ServerMaking'))
    else ActionLabel.SetText(LocalizedText('Coop.WaitPlayers'));
    if CoopRoomHasSnapshot then RequestClose(3);
  end
  else if Hosting then
  begin
    Accept.SetActive(CoopRoomFull);
    if CoopRoomFull then ActionLabel.SetText(LocalizedText('Coop.Configure'))
    else ActionLabel.SetText(LocalizedText('Coop.WaitPlayers'));
  end
  else
  begin
    ActionLabel.SetActive(not CoopJoinRefused);
    if CoopRoomHasSnapshot then RequestClose(3);
  end;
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
  Parent.DrawQueuedUpdateRects;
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
  // A server this lobby started and left before its game: it goes too.
  if Launched and not (Code in [3, 5]) then
    CoopStopOwnServer;
  if not (Code in [1, 3, 4, 5]) then LeaveCoopRoom;
  Result := Code;
end;

end.
