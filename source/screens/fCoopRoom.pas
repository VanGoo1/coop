unit fCoopRoom;

{$I GameOptions.inc}

// The lobby's room window (checklist p9-window; DECISIONS.md 2026-12-16 "The real lobby"). It is
// the new game screen with the same layout from the game's data: the player's own ranger on its
// own panels (PanelChar: name, race, career, portrait; PanelSkills: starting skills and
// equipment), the room's places where the difficulty panel is (portrait, name, race, career, and
// ready, administrator or no link), a "Ready" switch where Iron Will is (no Iron Will in a network
// game), and Next for the administrator, which goes on to the galaxy's settings. The window reads
// the room only from its messages (CoopRoomPlace), the same on every guest, and sends its changes
// as RoomChange: the ranger as it changes (the name once typed), the ready mark, a free place
// clicked. A save's room keeps the lobby's dialog until p9-continue; so does the in-process host.

interface

uses GI_MessageLoop;

// The room window over Parent, for a guest of a new campaign's room. Name: the lobby's ranger
// name; FromRoom: back from the new game screen, the ranger as the room has it. The result: 2 the
// player left the room, 3 the campaign's first snapshot came, 5 the administrator goes on to set
// the galaxy (CoopServerSetup).
function ShowCoopRoom(Parent: TMessageLoopGI; const Name: WideString; FromRoom: Boolean): Integer;

implementation

uses
  Classes, SysUtils, Types, aConst, aGalaxyStruct, CoopSession, EC_Str, GameInput, Globals, GlobalsV,
  GR_Main, GI_Main, GI_Window, GI_GraphButton, GI_Label, GI_Image, GI_Panel, GI_Edit, fGameSettings2;

const
  PlacesHeight = 212;
  CardWidth = 110;
  CardGap = 6;
  FaceWidth = 99;
  FaceHeight = 110;
  // A typed name goes to the room once the player stops typing for this long.
  NameSettleMs = 700;
  RefusalShownMs = 6000;

type
  TfCoopRoom = class(TfGameSettings2)
    LobbyName: WideString;
    FromRoom: Boolean;
    Places: TPanelGI;
    PlaceButtons: array[0..MaxHumanPlayers - 1] of TGraphButtonGI;
    Faces: array[0..MaxHumanPlayers - 1] of TImageGI;
    Names, Races, Careers, Marks: array[0..MaxHumanPlayers - 1] of TLabelGI;
    Status: TLabelGI;
    ReadyImage: TImageGI;
    ReadyLabel: TLabelGI;
    // The choice this window last sent (or found in the room).
    Sent: TCoopRangerChoice;
    NameShown: WideString;
    NameChangedAt: QWord;
    RefusalsSeen: Integer;
    RefusalText: WideString;
    RefusalUntil: QWord;
    ShownRevision: Cardinal;
    ShownStatus: WideString;
    ShownReady: Integer;
    procedure InitializeLayout; override;
    procedure OnOpen; override;
    procedure ProcessCallbackTimers; override;
    function NameEdit: TEditGI;
    function OwnReady: Boolean;
    function CurrentChoice: TCoopRangerChoice;
    procedure ApplyChoice(const Choice: TCoopRangerChoice);
    procedure SendChoice(NameSettled: Boolean);
    procedure RefreshPlaces;
    procedure RefreshControls;
    procedure ReadyMouseDown(Sender: TObjectGI; KeyState: Cardinal; Point: TPoint);
    procedure ReadyMouseEnter(Sender: TObjectGI);
    procedure ReadyMouseLeave(Sender: TObjectGI);
    procedure PlaceClicked(Sender: TObjectGI);
    procedure NextClicked(Sender: TObjectGI);
    procedure LeaveClicked(Sender: TObjectGI);
    procedure RoomKeyDown(Sender: TObjectGI; Key: Cardinal);
  end;

function SameChoice(const A, B: TCoopRangerChoice): Boolean;
begin
  Result := (A.Name = B.Name) and (A.Race = B.Race) and (A.Preset = B.Preset) and (A.Portrait = B.Portrait)
      and (A.Skills[0] = B.Skills[0]) and (A.Skills[1] = B.Skills[1]) and (A.Items[0] = B.Items[0])
      and (A.Items[1] = B.Items[1]);
end;

function RaceText(Race: TOwnerId): WideString;
begin
  Result := LocalizedText('FormGameSet2.Common.' + OwnerInfo[RaceToOwner(Race)].InternalName);
end;

function SwitchPath(const State: WideString): WideString;
begin
  Result := 'GI,Bm.FormOptions2.' + GiResourceSuffix + 'Switch' + State;
end;

function TfCoopRoom.NameEdit: TEditGI;
begin
  Result := GetByName('PlayerName') as TEditGI;
end;

function TfCoopRoom.OwnReady: Boolean;
var
  Own: Integer;
begin
  Own := CoopRoomOwnPlace;
  Result := (Own >= 0) and CoopRoomPlace(Own).Ready;
end;

procedure TfCoopRoom.InitializeLayout;
var
  Origin: TPoint;
  I: Integer;
  Owner: TObjectGI;

  function TextLabel(Name: WideString; Font: WideString): TLabelGI;
  begin
    Result := TLabelGI.Create(Places);
    Result.SetName(Name);
    Result.SetFontName(Font);
    Result.SetSize(Classes.Point(CardWidth + CardGap, 16));
    Result.SetTextAlignX(taxCenter);
    Result.SetDepth(5);
  end;

begin
  inherited InitializeLayout;
  GetByName('MainPanel').KeyDownCallback := RoomKeyDown;
  (GetByName('Ok') as TGraphButtonGI).UpCallback := NextClicked;
  (GetByName('Cancel') as TGraphButtonGI).UpCallback := LeaveClicked;
  // The places take the difficulty panel's corner; the game's settings come with p9-settings.
  Origin := GetByName('PanelLevels').LocalPosition;
  Places := TPanelGI.Create(GetByName('MainPanel'));
  Places.SetName('RoomPlaces');
  Places.SetPosition(Origin);
  Places.SetSize(Classes.Point(GetByName('PanelLevels').ClientSize.X, PlacesHeight));
  Places.SetDepth(45);
  with TWindowGI.Create(Places) do
  begin
    SetDepth(20);
    SetConfigPath('Style.Window.' + GiResourceSuffix + 'Simple');
    SetSize(Places.ClientSize);
    UpdateAutoGeometry;
  end;
  for I := 0 to MaxHumanPlayers - 1 do
  begin
    Faces[I] := TImageGI.Create(Places);
    Faces[I].SetName('RoomFace' + IntToStr(I + 1));
    Faces[I].SetSize(Classes.Point(FaceWidth, FaceHeight));
    Faces[I].SetDepth(10);
    Names[I] := TextLabel('RoomName' + IntToStr(I + 1), NormalFontName);
    Races[I] := TextLabel('RoomRace' + IntToStr(I + 1), RangerFontName);
    Careers[I] := TextLabel('RoomCareer' + IntToStr(I + 1), RangerFontName);
    Marks[I] := TextLabel('RoomMark' + IntToStr(I + 1), RangerFontName);
    // The place's card as one button on top: a free place is taken by a click.
    PlaceButtons[I] := TGraphButtonGI.Create(Places);
    PlaceButtons[I].SetName('RoomPlace' + IntToStr(I + 1));
    PlaceButtons[I].SetSize(Classes.Point(CardWidth, PlacesHeight - 30));
    PlaceButtons[I].SetDepth(1);
    PlaceButtons[I].HitKind := gbhRect;
    PlaceButtons[I].UpOnlyDown := True;
    PlaceButtons[I].UserValue := I;
    PlaceButtons[I].UpCallback := PlaceClicked;
  end;
  Status := TLabelGI.Create(Places);
  Status.SetName('RoomStatus');
  Status.SetFontName(RangerFontName);
  Status.SetPosition(Classes.Point(12, PlacesHeight - 22));
  Status.SetSize(Classes.Point(Places.ClientSize.X - 24, 18));
  Status.SetTextAlignX(taxCenter);
  Status.SetDepth(5);
  // "Ready" where the original screen has Iron Will, in its look.
  Owner := GetByName('PanelChar');
  ReadyImage := TImageGI.Create(Owner);
  ReadyImage.SetName('RoomReady');
  ReadyImage.SetImagePath(SwitchPath('N'));
  ReadyImage.SetPosition(Classes.Point(302, 518));
  ReadyImage.SetSize(ReadyImage.GetContentSize);
  ReadyImage.SetImageKindY(ikyCenter);
  ReadyImage.HelpText := LocalizedText('Coop.ReadyHelp');
  ReadyImage.LeftButtonDownCallback := ReadyMouseDown;
  ReadyImage.MouseEnterCallback := ReadyMouseEnter;
  ReadyImage.MouseLeaveCallback := ReadyMouseLeave;
  ReadyLabel := TLabelGI.Create(Owner);
  ReadyLabel.SetName('RoomReadyLabel');
  ReadyLabel.SetFontName(RangerFontName);
  ReadyLabel.SetPositionModeW(False);
  ReadyLabel.SetPosition(Classes.Point(302 + ReadyImage.GetContentSize.X + 2, 518 + GiScalePixelsEx(2, 1)));
  ReadyLabel.SetSize(Classes.Point(GiScalePixelsEx(300, 200), 1));
  ReadyLabel.SetTextAlignX(taxAuto);
  ReadyLabel.SetTextAlignY(tayAuto);
  ReadyLabel.HelpText := ReadyImage.HelpText;
  ReadyLabel.SetText(LocalizedText('Coop.ReadyMark'));
  ReadyLabel.LeftButtonDownCallback := ReadyMouseDown;
  ReadyLabel.MouseEnterCallback := ReadyMouseEnter;
  ReadyLabel.MouseLeaveCallback := ReadyMouseLeave;
end;

procedure TfCoopRoom.OnOpen;
var
  Own: Integer;
begin
  inherited OnOpen;
  if AutoApplyTimer <> nil then
  begin
    CancelCallbackTimer(AutoApplyTimer);
    AutoApplyTimer := nil;
  end;
  // No Iron Will in a network game (the capsule replaces death): "Ready" takes its place.
  IronWill := False;
  IronWillImage.SetActive(False);
  IronWillLabel.SetActive(False);
  GetByName('PanelLevels').SetActive(False);
  GetByName('PanelExtended').SetActive(False);
  // The ranger's own choices start from the player's last new game (newgame.txt), its name from
  // the lobby; back from the new game screen, as the room has them.
  PlayerNameEdited := True;
  Own := CoopRoomOwnPlace;
  Sent := Default(TCoopRangerChoice);
  if Own >= 0 then
    Sent := CoopRoomPlace(Own).Choice;
  if FromRoom and (Sent.Name <> '') and ValidCoopRangerChoice(Sent) then
    ApplyChoice(Sent)
  else
  begin
    NameEdit.SetText(LobbyName);
    PlayerNameChanged(nil);
  end;
  NameShown := NameEdit.Text;
  NameChangedAt := 0;
  RefusalsSeen := CoopRoomRefusals;
  ShownRevision := High(Cardinal);
  ShownReady := -1;
  ShownStatus := '#';
  RefreshPlaces;
  RefreshControls;
end;

function TfCoopRoom.CurrentChoice: TCoopRangerChoice;
begin
  Result := CoopDefaultRangerChoice(UnicodeString(TrimWideString(NameEdit.Text)));
  Result.Race := PlayerRace;
  Result.Preset := CharacterPreset;
  Result.Portrait := CaptainPortraitIndex;
  Result.Skills[0] := StartingSkills[0];
  Result.Skills[1] := StartingSkills[1];
  Result.Items[0] := StartingItemChoices[0];
  Result.Items[1] := StartingItemChoices[1];
end;

procedure TfCoopRoom.ApplyChoice(const Choice: TCoopRangerChoice);
var
  Button: WideString;
begin
  case Choice.Race of
    oiMaloc: Button := 'RaceMaloc';
    oiPeleng: Button := 'RacePeleng';
    oiFeyan: Button := 'RaceFei';
    oiGaal: Button := 'RaceGaal';
  else
    Button := 'RacePeople';
  end;
  RaceClicked(GetByName(Button));
  CaptainPortraitIndex := Choice.Portrait;
  RefreshPortrait;
  CharacterPresetClicked(GetByName('Char' + IntToStr(Choice.Preset)));
  StartingSkills[0] := Choice.Skills[0];
  StartingSkills[1] := Choice.Skills[1];
  SelectedSkillSlot := 0;
  RefreshStartingSkills;
  StartingItemChoices[0] := Choice.Items[0];
  StartingItemChoices[1] := Choice.Items[1];
  SelectedItemSlot := 0;
  RefreshStartingItems;
  NameEdit.SetText(Choice.Name);
  PlayerNameChanged(nil);
end;

// The ranger as this window shows it goes to the room when it differs from what was sent; a
// typed name waits until the player stops typing.
procedure TfCoopRoom.SendChoice(NameSettled: Boolean);
var
  Choice: TCoopRangerChoice;
begin
  Choice := CurrentChoice;
  if SameChoice(Choice, Sent) then
    Exit;
  if (Choice.Name <> Sent.Name) and not NameSettled then
    Exit;
  if not ValidCoopRangerName(Choice.Name) or not ValidCoopRangerChoice(Choice) then
    Exit;
  CoopRoomSetChoice(Choice);
  Sent := Choice;
end;

procedure TfCoopRoom.RefreshPlaces;
var
  I, Count, Own, Left, X: Integer;
  Place: TCoopRoomPlace;
  Shown: Boolean;
begin
  Count := CoopRoomPlaces;
  Own := CoopRoomOwnPlace;
  Left := (Places.ClientSize.X - Count * CardWidth - (Count - 1) * CardGap) div 2;
  for I := 0 to MaxHumanPlayers - 1 do
  begin
    Shown := I < Count;
    PlaceButtons[I].SetActive(Shown);
    Names[I].SetActive(Shown);
    Races[I].SetActive(Shown);
    Careers[I].SetActive(Shown);
    Marks[I].SetActive(Shown);
    Faces[I].SetActive(False);
    if not Shown then
      Continue;
    X := Left + I * (CardWidth + CardGap);
    PlaceButtons[I].SetPosition(Classes.Point(X, 8));
    Faces[I].SetPosition(Classes.Point(X + (CardWidth - FaceWidth) div 2, 12));
    Names[I].SetPosition(Classes.Point(X - CardGap div 2, 126));
    Races[I].SetPosition(Classes.Point(X - CardGap div 2, 145));
    Careers[I].SetPosition(Classes.Point(X - CardGap div 2, 159));
    Marks[I].SetPosition(Classes.Point(X - CardGap div 2, 173));
    Place := CoopRoomPlace(I);
    PlaceButtons[I].HelpText := '';
    if Place.Choice.Name = '' then
    begin
      Names[I].SetTextColor(CurrentPixelFormat.PackRgbBytes(97, 149, 168));
      Names[I].SetText(LocalizedText('Coop.EmptySlot'));
      Races[I].SetText('');
      Careers[I].SetText('');
      Marks[I].SetText('');
      if (I <> Own) and not Place.Taken then
        PlaceButtons[I].HelpText := LocalizedText('Coop.TakePlace');
      Continue;
    end;
    Faces[I].SetImagePath('GI,Bm.Captain.' + GiResourceSuffix + OwnerInfo[RaceToOwner(Place.Choice.Race)].InternalName
        + IntToStr(Place.Choice.Portrait) + 'i');
    Faces[I].SetImageKindX(ikxCenter);
    Faces[I].SetImageKindY(ikyCenter);
    Faces[I].SetActive(True);
    // This player's own place in the name edit's colour.
    if I = Own then
      Names[I].SetTextColor(CurrentPixelFormat.PackRgbBytes(247, 148, 29))
    else
      Names[I].SetTextColor(CurrentPixelFormat.PackRgbBytes(254, 255, 255));
    Names[I].SetText(Place.Choice.Name);
    Races[I].SetTextColor(CurrentPixelFormat.PackRgbBytes(97, 149, 168));
    Races[I].SetText(RaceText(Place.Choice.Race));
    Careers[I].SetTextColor(CurrentPixelFormat.PackRgbBytes(97, 149, 168));
    Careers[I].SetText(LocalizedText('FormGameSet2.Common.Char' + IntToStr(Place.Choice.Preset)));
    if Place.Admin then
    begin
      Marks[I].SetTextColor(CurrentPixelFormat.PackRgbBytes(255, 221, 146));
      Marks[I].SetText(LocalizedText('Coop.Admin'));
    end
    else if Place.Host then
    begin
      Marks[I].SetTextColor(CurrentPixelFormat.PackRgbBytes(255, 221, 146));
      Marks[I].SetText(WideLowerCase(LocalizedText('Coop.Host')));
    end
    else if not Place.Taken then
    begin
      Marks[I].SetTextColor(CurrentPixelFormat.PackRgbBytes(255, 80, 60));
      Marks[I].SetText(WideLowerCase(LocalizedText('Coop.Offline')));
    end
    else if Place.Ready then
    begin
      Marks[I].SetTextColor(CurrentPixelFormat.PackRgbBytes(0, 200, 0));
      Marks[I].SetText(LocalizedText('Coop.Ready'));
    end
    else
    begin
      Marks[I].SetTextColor(CurrentPixelFormat.PackRgbBytes(127, 127, 127));
      Marks[I].SetText(LocalizedText('Coop.NotReady'));
    end;
  end;
  Places.UpdateAbsolutePosition;
  Places.UpdateSubtreeHitBounds;
  Places.Invalidate;
end;

// The ready switch, Next and the status line, as the room and this window's ranger stand.
procedure TfCoopRoom.RefreshControls;
var
  Admin, Ready, Valid: Boolean;
  Text: WideString;
  Ok: TGraphButtonGI;
begin
  Admin := CoopRoomOwnAdmin;
  Ready := OwnReady;
  Valid := ValidCoopRangerName(UnicodeString(TrimWideString(NameEdit.Text)));
  // The administrator needs no ready mark: Next is its.
  ReadyImage.SetActive(not Admin);
  ReadyLabel.SetActive(not Admin);
  if Ord(Ready) <> ShownReady then
  begin
    ShownReady := Ord(Ready);
    if Ready then
    begin
      ReadyImage.SetImagePath(SwitchPath('D'));
      ReadyLabel.SetTextColor(CurrentPixelFormat.PackRgbBytes(0, 200, 0));
    end
    else
    begin
      ReadyImage.SetImagePath(SwitchPath('N'));
      ReadyLabel.SetTextColor(CurrentPixelFormat.PackRgbBytes(97, 149, 168));
    end;
  end;
  Ok := GetByName('Ok') as TGraphButtonGI;
  if Admin then
  begin
    Ok.HelpText := LocalizedText('FormGameSet2.Common.HelpOk');
    Ok.SetDisabled(not Valid or not CoopRoomReadyToStart);
  end
  else
  begin
    Ok.HelpText := LocalizedText('Coop.ReadyHelp');
    Ok.SetDisabled(not Valid or Ready);
  end;
  if GetTickCount64 < RefusalUntil then
    Text := '<color=255,80,60>' + RefusalText + '</color>'
  else if CoopServerStartSent then
    Text := LocalizedText('Coop.ServerMaking')
  else if Admin and CoopRoomReadyToStart then
    Text := LocalizedText('Coop.RoomAllReady')
  else if Admin or Ready then
    Text := LocalizedText('Coop.WaitPlayers')
  else
    Text := LocalizedText('Coop.RoomChoose');
  if Text <> ShownStatus then
  begin
    ShownStatus := Text;
    Status.SetTextColor(CurrentPixelFormat.PackRgbBytes(97, 149, 168));
    Status.SetText(Text);
  end;
end;

procedure TfCoopRoom.ProcessCallbackTimers;
var
  Now: QWord;
begin
  inherited ProcessCallbackTimers;
  if ExitCode <> 0 then
    Exit;
  if CoopRoomHasSnapshot then
  begin
    RequestClose(3);
    Exit;
  end;
  if (CoopRole = crNone) or CoopJoinRefused then
  begin
    RequestClose(2);
    Exit;
  end;
  Now := GetTickCount64;
  if NameEdit.Text <> NameShown then
  begin
    NameShown := NameEdit.Text;
    NameChangedAt := Now;
  end;
  SendChoice(Now - NameChangedAt >= NameSettleMs);
  if CoopRoomRefusals <> RefusalsSeen then
  begin
    RefusalsSeen := CoopRoomRefusals;
    case CoopRoomRefusalReason of
      rrNameTaken: RefusalText := LocalizedText('Coop.NameTaken');
      rrPlaceTaken: RefusalText := LocalizedText('Coop.PlaceTaken');
    else
      RefusalText := LocalizedText('Coop.CommandRefused');
    end;
    RefusalUntil := Now + RefusalShownMs;
  end;
  if CoopRoomRevision <> ShownRevision then
  begin
    ShownRevision := CoopRoomRevision;
    RefreshPlaces;
  end;
  RefreshControls;
end;

procedure TfCoopRoom.ReadyMouseDown(Sender: TObjectGI; KeyState: Cardinal; Point: TPoint);
begin
  // The ranger as shown goes first, so the mark is for it.
  SendChoice(True);
  CoopRoomSetReady(not OwnReady);
  SoundManager.PlaySound('Sound.ButtonClick');
end;

procedure TfCoopRoom.ReadyMouseEnter(Sender: TObjectGI);
begin
  if not OwnReady then
    ReadyImage.SetImagePath(SwitchPath('A'));
end;

procedure TfCoopRoom.ReadyMouseLeave(Sender: TObjectGI);
begin
  if not OwnReady then
    ReadyImage.SetImagePath(SwitchPath('N'));
end;

procedure TfCoopRoom.PlaceClicked(Sender: TObjectGI);
var
  Index: Integer;
  Place: TCoopRoomPlace;
begin
  Index := Sender.UserValue;
  Place := CoopRoomPlace(Index);
  if (Index <> CoopRoomOwnPlace) and (Place.Choice.Name = '') and not Place.Taken then
  begin
    SoundManager.PlaySound('Sound.ButtonClick');
    CoopRoomTakePlace(Index);
  end;
end;

procedure TfCoopRoom.NextClicked(Sender: TObjectGI);
begin
  if (GetByName('Ok') as TGraphButtonGI).Disabled then
    Exit;
  SendChoice(True);
  if CoopRoomOwnAdmin then
  begin
    // The room is full: the galaxy is set on the new game screen, and the server makes it.
    if CoopRoomReadyToStart then
      RequestClose(5);
  end
  else if not OwnReady then
    CoopRoomSetReady(True);
end;

procedure TfCoopRoom.LeaveClicked(Sender: TObjectGI);
begin
  RequestClose(2);
end;

procedure TfCoopRoom.RoomKeyDown(Sender: TObjectGI; Key: Cardinal);
begin
  if IsVirtualKeyDown(VK_CONTROL) or IsVirtualKeyDown(VK_SHIFT) or IsVirtualKeyDown(VK_MENU) then
    Exit;
  if Key = VK_RETURN then
    NextClicked(nil)
  else if Key = VK_ESCAPE then
    LeaveClicked(nil);
end;

function ShowCoopRoom(Parent: TMessageLoopGI; const Name: WideString; FromRoom: Boolean): Integer;
var
  Room: TfCoopRoom;
  Cursor: TCursorStateGI;
begin
  Parent.RootUiObject.OnModalSuspend;
  Parent.CaptureCursorState(@Cursor);
  Parent.SetCursorActive(False);
  Parent.DrawQueuedUpdateRects;
  Room := TfCoopRoom.Create;
  Parent.ChildLoop := Room;
  try
    Room.ParentLoop := Parent;
    Room.LobbyName := Name;
    Room.FromRoom := FromRoom;
    Room.InitializeFromConfig(UiStyleConfig, 'GameSettings', True);
    // The loader lays out the registered screens itself (fLoad); this one is not one of them.
    Room.InitializeLayout;
    Result := Room.Run;
  finally
    Parent.ChildLoop := nil;
    Room.Free;
    Parent.InvalidateViewport;
    Parent.RestoreCursorState(@Cursor);
    Parent.UpdateCursorPosition;
    Parent.RootUiObject.OnModalResume;
  end;
end;

end.
