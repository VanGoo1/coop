unit fCoopRoom;

{$I GameOptions.inc}

// The lobby's room window (checklists p9-window, p9-settings; DECISIONS.md 2026-12-16 "The real
// lobby", 2026-12-19). It is the new game screen with the same layout from the game's data, in two
// parts. "Ranger": the player's own ranger on its own panels (PanelChar: name, race, career,
// portrait; PanelSkills: starting skills and equipment), the room's places where the difficulty
// panel is (portrait, name, race, career, and ready, administrator or no link), a "Ready" switch
// where Iron Will is (no Iron Will in a network game). "Game": the game's settings, the
// administrator's, seen by all: the difficulty panel (PanelLevels) in its place, its advanced
// adjustment (PanelExtended, a page of its own as in the original), and a panel of the room's own:
// places, turn time, the rescue capsule's rules. The places move to the left there. On a small
// screen tabs at the top switch the two parts; a wide one shows both side by side. Next of the
// administrator asks the server for the campaign once every guest is ready.
//
// p9-chat: the room's chat is a panel of its own under the difficulty panel (the game's part): the
// lines written in the room and its settings' changes, the game's own scroll bar, an input line
// ("/" or a click puts it in focus, Enter sends and keeps it, Esc leaves it). What is written in
// the room stays there: the history is cleared when the game begins (CoopClearChat).
//
// The window reads the room only from its messages (CoopRoomPlace, CoopRoomSetting), the same on
// every guest, and sends its changes as RoomChange: the ranger as it changes (the name once typed),
// the ready mark, a free place clicked, the administrator's settings once it stops changing them
// (a difficulty preset's eight values as one change). A guest's settings controls follow the room:
// it cannot change them.
//
// A server's save room that has not begun (p9-continue) has only the game's part: the places are the
// save's rangers (name, race, portrait), a free one is taken by a click, its panel shows the save's
// name and day, the turn time (the administrator's), the save's settings (seen, not changed) and
// the ready switch. Next of the administrator starts the saved game. The in-process host's save
// room keeps the lobby's dialog.

interface

uses GI_MessageLoop;

// The room window over Parent, for a guest of a new campaign's room or of a server's save room that
// has not begun. Name: the lobby's ranger name. The result: 2 the player left the room, 3 the
// campaign's first snapshot came.
function ShowCoopRoom(Parent: TMessageLoopGI; const Name: WideString): Integer;

implementation

uses
  Classes, SysUtils, Types, Math, aConst, aGalaxy, aGalaxyStruct, aMyFunction, CoopRules, CoopSession, EC_Str, EC_Struct,
  GameInput, Globals, GlobalsV, GR_Main, GI_Main, GI_Window, GI_GraphButton, GI_Label, GI_Image,
  GI_Panel, GI_Edit, GI_CountBar, GI_ScrollBar, fGameSettings2;

const
  PlacesHeight = 212;
  CardWidth = 110;
  CardGap = 6;
  FaceWidth = 99;
  FaceHeight = 110;
  // The room's own settings panel under the places on the "Game" part.
  RulesHeight = 372;
  RulesPadding = 16;
  SliderWidth = 199;
  // A typed name goes to the room once the player stops typing for this long; so do the
  // administrator's settings once it stops changing them.
  NameSettleMs = 700;
  SettingSettleMs = 350;
  RefusalShownMs = 6000;
  // A screen this much wider than 1024 shows both parts side by side, spread over it (LayOutWide).
  WideExtraWidth = 500;
  // p11-room: the visible sizes of the new game screen's panels: the ranger's (its left edge is
  // CharLeft inside the panel) and the difficulty's; the height of the footer; and what the wide
  // screen's places have around their cards more than the small one's.
  CharLeft = 14;
  CharWidth = 458;
  CharHeight = 665;
  LevelsHeight = 185;
  FooterHeight = 103;
  WidePlacesPad = 10;
  WideGapMax = 72;
  WideRowGapMax = 48;
  // The turn timer's slider: seconds at each position (0: no limit).
  TimerSteps: array[0..14] of Integer = (0, 30, 60, 90, 120, 180, 240, 300, 420, 600, 900, 1200, 1800, 2700, 3600);
  // p9-chat: the room's chat panel.
  ChatTop = 68;          // under the window's dotted line (58)
  ChatInputHeight = 22;
  ChatBottom = 24;       // the input line is clear of the window's cut corner
  ChatWideHeight = 200;  // the least; ChatWideMax on a tall screen
  ChatWideMax = 260;
  VkSlash = $BF;         // the "/ ?" key (VK_OEM_2)
  VkDivide = $6F;        // numeric keypad "/"

type
  TRowKind = (rowLevel, rowCustom, rowOption, rowSlider);

  // A setting of the room and its control in this window. Applied: the control's value as the room
  // has it (or as this administrator sent it); LastRaw: as it was last seen, for the settle time.
  TSettingRow = record
    Key: UnicodeString;
    Kind: TRowKind;
    Group: Integer;
    Control: WideString;
    Slider: TCountBarGI;
    ValueLabel: TLabelGI;
    Shown, Applied, LastRaw, Room: Integer;
    Known: Boolean;
  end;

  TfCoopRoom = class(TfGameSettings2)
    LobbyName: WideString;
    Places: TPanelGI;
    PlaceButtons: array[0..MaxHumanPlayers - 1] of TGraphButtonGI;
    Faces: array[0..MaxHumanPlayers - 1] of TImageGI;
    Names, Races, Careers, Marks: array[0..MaxHumanPlayers - 1] of TLabelGI;
    Status: TLabelGI;
    ReadyImage: TImageGI;
    ReadyLabel: TLabelGI;
    // p9-settings: the parts, the room's own settings panel.
    Wide: Boolean;
    Page: Integer;
    ExtendedOpen: Boolean;
    PlacesRangerAt, PlacesGameAt: TPoint;
    // p11-room: the wide layout's: the room's panel, the chat and its height, the cards' offset.
    RulesAt, ChatAt: TPoint;
    ChatHeight, PlacesPad: Integer;
    TabRanger, TabGame: TGraphButtonGI;
    Rules: TPanelGI;
    CustomLabel: TLabelGI;
    OpenButton: TGraphButtonGI;
    Hint: TLabelGI;
    Rows: array of TSettingRow;
    Applying: Boolean;
    LevelsDirty: Boolean;
    LastEditAt: QWord;
    AdminShown: Integer;
    CustomShown: Integer;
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
    // p9-continue: a save's room that has not begun; its save's name and day.
    SaveRoom: Boolean;
    SaveLabel: TLabelGI;
    // p9-chat: the room's chat. ChatBack: lines hidden under the newest one; ChatFirst, ChatShown:
    // the lines in view; ChatTotalShown: CoopChatTotal when they were laid out.
    Chat: TPanelGI;
    ChatHistory: TLabelGI;
    ChatBar: TScrollBarGI;
    ChatInput: TEditGI;
    ChatFit, ChatBack, ChatFirst, ChatShown, ChatTotalShown, ChatBackShown: Integer;
    ChatSwallowUntil: QWord;
    procedure LayOutWide;
    procedure BuildChat;
    procedure RefreshChat(Force: Boolean);
    procedure ChatBarChanged(Sender: TObjectGI);
    procedure ChatHistoryDown(Sender: TObjectGI; KeyState: Cardinal; Point: TPoint);
    function ChatAcceptChar(Sender: TObjectGI; Character: WideChar): Boolean;
    function ChatFocused: Boolean;
    procedure FocusChat;
    procedure ProcessMouseWheel(KeyState: Cardinal; Point: TPoint; Delta: Integer); override;
    procedure InitializeLayout; override;
    procedure OnOpen; override;
    procedure ProcessCallbackTimers; override;
    procedure BuildRules;
    function AddRuleRow(const Key: UnicodeString; Minimum, Maximum, Y: Integer; const Help: WideString): Integer;
    function NewButton(Owner: TObjectGI; const Name: WideString; Source: TGraphButtonGI; const Caption: WideString): TGraphButtonGI;
    procedure ShowPage;
    function NameEdit: TEditGI;
    function OwnReady: Boolean;
    function CanEditRules: Boolean;
    function CanEditRow(Index: Integer): Boolean;
    function CurrentChoice: TCoopRangerChoice;
    procedure ApplyChoice(const Choice: TCoopRangerChoice);
    procedure SendChoice(NameSettled: Boolean);
    procedure RefreshPlaces;
    procedure RefreshControls;
    function RowRaw(Index: Integer): Integer;
    function RowValue(Index, Raw: Integer): Integer;
    function RowRawOf(Index, Value: Integer): Integer;
    procedure SetRowRaw(Index, Raw: Integer);
    procedure ShowRowValue(Index: Integer);
    procedure ApplyRoomSettings(Force: Boolean);
    procedure SendSettings(Now: QWord; Settled: Boolean);
    procedure RefreshSettingsControls;
    procedure SaveNewGameSettings;
    procedure RuleSliderChanged(Sender: TObjectGI);
    procedure RoomLevelClicked(Sender: TObjectGI);
    procedure RoomPresetClicked(Sender: TObjectGI);
    procedure RoomCustomClicked(Sender: TObjectGI);
    procedure TabClicked(Sender: TObjectGI);
    procedure OpenExtendedClicked(Sender: TObjectGI);
    procedure CloseExtendedClicked(Sender: TObjectGI);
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

// The game's settings are the administrator's, a new campaign's only (a save keeps its own); the
// turn time is the administrator's in either room.
function TfCoopRoom.CanEditRules: Boolean;
begin
  Result := CoopRoomOwnAdmin and not SaveRoom;
end;

function TfCoopRoom.CanEditRow(Index: Integer): Boolean;
begin
  Result := CoopRoomOwnAdmin and (not SaveRoom or (Rows[Index].Key = CoopRoomSettingTimer));
end;

// A button in the look of one of the screen's own (the advanced adjustment's group buttons).
function TfCoopRoom.NewButton(Owner: TObjectGI; const Name: WideString; Source: TGraphButtonGI;
    const Caption: WideString): TGraphButtonGI;

  function PathOf(Image: TImageGI): WideString;
  begin
    if Image = nil then
      Result := ''
    else
      Result := Image.GetImagePath;
  end;

begin
  Result := TGraphButtonGI.Create(Owner);
  Result.SetName(Name);
  Result.SetKind(Source.Kind);
  if PathOf(Source.ImageNormal) <> '' then Result.SetImageNormalPath(PathOf(Source.ImageNormal));
  if PathOf(Source.ImageNormalActive) <> '' then Result.SetImageNormalActivePath(PathOf(Source.ImageNormalActive));
  if PathOf(Source.ImageDown) <> '' then Result.SetImageDownPath(PathOf(Source.ImageDown));
  if PathOf(Source.ImageDownActive) <> '' then Result.SetImageDownActivePath(PathOf(Source.ImageDownActive));
  if PathOf(Source.ImageDisabled) <> '' then Result.SetImageDisabledPath(PathOf(Source.ImageDisabled));
  if PathOf(Source.ImageDisabledActive) <> '' then Result.SetImageDisabledActivePath(PathOf(Source.ImageDisabledActive));
  Result.NormalOffset := Source.NormalOffset;
  Result.NormalActiveOffset := Source.NormalActiveOffset;
  Result.DownOffset := Source.DownOffset;
  Result.DownActiveOffset := Source.DownActiveOffset;
  Result.DisabledOffset := Source.DisabledOffset;
  Result.DisabledActiveOffset := Source.DisabledActiveOffset;
  Result.EnterSound := Source.EnterSound;
  Result.LeaveSound := Source.LeaveSound;
  Result.ClickSound := Source.ClickSound;
  Result.CaptionOffsets := Source.CaptionOffsets;
  Result.CaptionColors := Source.CaptionColors;
  Result.CaptionShadowColors := Source.CaptionShadowColors;
  Result.CaptionAlignX := Source.CaptionAlignX;
  Result.CaptionAlignY := Source.CaptionAlignY;
  Result.SetSize(Source.ClientSize);
  Result.SetCaptionFontName(RangerFontName);
  Result.SetCaption(Caption);
  Result.SetDepth(5);
end;

// p11-room: three columns with room between them, as much as the screen has: the ranger; the places
// over the starting bonuses; the difficulty, the room's settings and the chat. In the middle of
// what the footer leaves, their tops in one line.
procedure TfCoopRoom.LayOutWide;
var
  Column, Gap, RowGap, Total, X, Y, Free: Integer;
begin
  Column := GetByName('PanelLevels').ClientSize.X;
  PlacesPad := WidePlacesPad;
  Gap := EnsureRange((GameScreenWidth - CharWidth - 2 * Column) div 8, 14, WideGapMax);
  ChatHeight := EnsureRange(ChatWideHeight + (GameScreenHeight - 900) div 4, ChatWideHeight, ChatWideMax);
  Free := GameScreenHeight - FooterHeight;
  Total := LevelsHeight + RulesHeight + ChatHeight;
  RowGap := EnsureRange((Free - Total) div 4, 8, WideRowGapMax);
  Total := Max(CharHeight, Total + 2 * RowGap);
  X := (GameScreenWidth - CharWidth - 2 * Column - 2 * Gap) div 2;
  Y := Max(4, (Free - Total) div 2);
  GetByName('PanelChar').SetPosition(Classes.Point(X - CharLeft, Y));
  Inc(X, CharWidth + Gap);
  PlacesRangerAt := Classes.Point(X, Y);
  PlacesGameAt := PlacesRangerAt;
  with GetByName('PanelSkills') do
    SetPosition(Classes.Point(X + (Column - ClientSize.X) div 2, Y + PlacesHeight + 2 * PlacesPad + RowGap));
  Inc(X, Column + Gap);
  GetByName('PanelLevels').SetPosition(Classes.Point(X, Y));
  RulesAt := Classes.Point(X, Y + LevelsHeight + RowGap);
  ChatAt := Classes.Point(X, RulesAt.Y + RulesHeight + RowGap);
end;

procedure TfCoopRoom.InitializeLayout;
var
  Origin: TPoint;
  I, J: Integer;

  function TextLabel(Name: WideString; Font: WideString): TLabelGI;
  begin
    Result := TLabelGI.Create(Places);
    Result.SetName(Name);
    Result.SetFontName(Font);
    Result.SetSize(Classes.Point(CardWidth + CardGap, 16));
    Result.SetTextAlignX(taxCenter);
    Result.SetDepth(5);
  end;

  procedure MakeReady(Owner: TObjectGI; X, Y: Integer);
  begin
    ReadyImage := TImageGI.Create(Owner);
    ReadyImage.SetName('RoomReady');
    ReadyImage.SetImagePath(SwitchPath('N'));
    ReadyImage.SetPosition(Classes.Point(X, Y));
    ReadyImage.SetSize(ReadyImage.GetContentSize);
    ReadyImage.SetImageKindY(ikyCenter);
    ReadyImage.SetDepth(5);
    ReadyImage.HelpText := LocalizedText('Coop.ReadyHelp');
    ReadyImage.LeftButtonDownCallback := ReadyMouseDown;
    ReadyImage.MouseEnterCallback := ReadyMouseEnter;
    ReadyImage.MouseLeaveCallback := ReadyMouseLeave;
    ReadyLabel := TLabelGI.Create(Owner);
    ReadyLabel.SetName('RoomReadyLabel');
    ReadyLabel.SetFontName(RangerFontName);
    ReadyLabel.SetPositionModeW(False);
    ReadyLabel.SetPosition(Classes.Point(X + ReadyImage.GetContentSize.X + 2, Y + GiScalePixelsEx(2, 1)));
    ReadyLabel.SetSize(Classes.Point(GiScalePixelsEx(300, 200), 1));
    ReadyLabel.SetTextAlignX(taxAuto);
    ReadyLabel.SetTextAlignY(tayAuto);
    ReadyLabel.SetDepth(5);
    ReadyLabel.HelpText := ReadyImage.HelpText;
    ReadyLabel.SetText(LocalizedText('Coop.ReadyMark'));
    ReadyLabel.LeftButtonDownCallback := ReadyMouseDown;
    ReadyLabel.MouseEnterCallback := ReadyMouseEnter;
    ReadyLabel.MouseLeaveCallback := ReadyMouseLeave;
  end;

begin
  inherited InitializeLayout;
  SaveRoom := CoopRoomSaveOpen;
  GetByName('MainPanel').KeyDownCallback := RoomKeyDown;
  (GetByName('Ok') as TGraphButtonGI).UpCallback := NextClicked;
  (GetByName('Cancel') as TGraphButtonGI).UpCallback := LeaveClicked;
  // The parts: side by side on a wide screen (the ranger's to the left, the game's to the right),
  // else one at a time. The places are above the starting bonuses on the ranger's part, at the top
  // of the left column on the game's.
  Wide := (ExtraScreenWidth >= WideExtraWidth) and not SaveRoom;
  if Wide then
    LayOutWide
  else
  begin
    PlacesRangerAt := GetByName('PanelLevels').LocalPosition;
    // The places are higher than the original's difficulty: the bonuses under them go down a little.
    with GetByName('PanelSkills') do
      SetPosition(Classes.Point(LocalPosition.X, LocalPosition.Y + 16));
    with GetByName('PanelChar') do
      PlacesGameAt := Classes.Point(LocalPosition.X + (ClientSize.X - GetByName('PanelLevels').ClientSize.X) div 2,
          PlacesRangerAt.Y);
  end;
  Origin := PlacesRangerAt;
  Places := TPanelGI.Create(GetByName('MainPanel'));
  Places.SetName('RoomPlaces');
  Places.SetPosition(Origin);
  Places.SetSize(Classes.Point(GetByName('PanelLevels').ClientSize.X, PlacesHeight + 2 * PlacesPad));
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
    PlaceButtons[I].SetSize(Classes.Point(CardWidth, PlacesHeight - 30 + PlacesPad));
    PlaceButtons[I].SetDepth(1);
    PlaceButtons[I].HitKind := gbhRect;
    PlaceButtons[I].UpOnlyDown := True;
    PlaceButtons[I].UserValue := I;
    PlaceButtons[I].UpCallback := PlaceClicked;
  end;
  Status := TLabelGI.Create(Places);
  Status.SetName('RoomStatus');
  Status.SetFontName(RangerFontName);
  Status.SetPosition(Classes.Point(12, PlacesHeight - 22 + PlacesPad));
  Status.SetSize(Classes.Point(Places.ClientSize.X - 24, 18));
  Status.SetTextAlignX(taxCenter);
  Status.SetDepth(5);
  // "Ready" where the original screen has Iron Will, in its look; in a save's room (no ranger
  // panels) at the bottom of the room's panel.
  if not SaveRoom then
    MakeReady(GetByName('PanelChar'), 302, 518);
  // The game's settings follow the room: a guest's clicks on them change nothing (the help texts
  // still show), the administrator's go to the room.
  for I := 1 to 4 do
  begin
    for J := 0 to 7 do
      with GetByName('Level' + IntToStr(I) + '_' + IntToStr(J)) as TGraphButtonGI do
      begin
        UpCallback := RoomLevelClicked;
        DownCallback := RoomLevelClicked;
      end;
    with GetByName('Level' + IntToStr(I)) as TGraphButtonGI do
    begin
      UpCallback := RoomPresetClicked;
      DownCallback := RoomPresetClicked;
    end;
  end;
  with GetByName('ButExtended') as TGraphButtonGI do
  begin
    UpCallback := RoomCustomClicked;
    DownCallback := RoomCustomClicked;
  end;
  (GetByName('ButCloseExt') as TGraphButtonGI).UpCallback := CloseExtendedClicked;
  BuildRules;
  BuildChat;
  if SaveRoom then
    MakeReady(Rules, RulesPadding, RulesHeight - 36);
  if not Wide and not SaveRoom then
  begin
    TabRanger := NewButton(GetByName('MainPanel'), 'RoomTabRanger', GetByName('ButGroup0') as TGraphButtonGI,
        LocalizedText('Coop.Ranger'));
    TabGame := NewButton(GetByName('MainPanel'), 'RoomTabGame', GetByName('ButGroup0') as TGraphButtonGI,
        LocalizedText('Coop.TabGame'));
    TabRanger.SetPosition(Classes.Point(GameScreenWidth div 2 - TabRanger.ClientSize.X - 6, 10));
    TabGame.SetPosition(Classes.Point(GameScreenWidth div 2 + 6, 10));
    TabRanger.UserValue := 0;
    TabGame.UserValue := 1;
    TabRanger.UpCallback := TabClicked;
    TabRanger.DownCallback := TabClicked;
    TabGame.UpCallback := TabClicked;
    TabGame.DownCallback := TabClicked;
    TabRanger.SetDepth(50);
    TabGame.SetDepth(50);
  end;
end;

// The room's own settings: places, turn time, the rescue capsule; the advanced adjustment's state
// with a button to its page; for a guest, who changes them.
procedure TfCoopRoom.BuildRules;
var
  I, Width: Integer;
  Title: TLabelGI;
begin
  SetLength(Rows, CoopRuleCount + 2);
  for I := 0 to CoopRuleCount - 1 do
  begin
    Rows[I] := Default(TSettingRow);
    Rows[I].Key := CoopRule(I).Key;
    Rows[I].Group := CoopRule(I).Group;
    Rows[I].Control := CoopRule(I).Control;
    case CoopRule(I).Kind of
      crkLevel: Rows[I].Kind := rowLevel;
      crkCustom: Rows[I].Kind := rowCustom;
      crkOption: Rows[I].Kind := rowOption;
    else
      Rows[I].Kind := rowSlider;
    end;
  end;
  Rows[CoopRuleCount] := Default(TSettingRow);
  Rows[CoopRuleCount].Key := CoopRoomSettingPlayers;
  Rows[CoopRuleCount].Kind := rowSlider;
  Rows[CoopRuleCount + 1] := Default(TSettingRow);
  Rows[CoopRuleCount + 1].Key := CoopRoomSettingTimer;
  Rows[CoopRuleCount + 1].Kind := rowSlider;
  Width := GetByName('PanelLevels').ClientSize.X;
  Rules := TPanelGI.Create(GetByName('MainPanel'));
  Rules.SetName('RoomRules');
  if Wide then
    Rules.SetPosition(RulesAt)
  else
    Rules.SetPosition(Classes.Point(PlacesGameAt.X, PlacesGameAt.Y + PlacesHeight + 8));
  Rules.SetSize(Classes.Point(Width, RulesHeight));
  Rules.SetDepth(45);
  with TWindowGI.Create(Rules) do
  begin
    SetDepth(20);
    SetConfigPath('Style.Window.' + GiResourceSuffix + 'Simple');
    SetSize(Rules.ClientSize);
    UpdateAutoGeometry;
  end;
  Title := TLabelGI.Create(Rules);
  Title.SetName('RoomRulesTitle');
  Title.SetFontName(RangerFontName);
  Title.SetPosition(Classes.Point(RulesPadding, 22));
  Title.SetSize(Classes.Point(Width - 2 * RulesPadding, 18));
  Title.SetTextAlignX(taxCenter);
  Title.SetTextColor(CurrentPixelFormat.PackRgbBytes(97, 149, 168));
  Title.SetText(WideUpperCase(LocalizedText('Coop.RoomSettings')));
  Title.SetDepth(5);
  AddRuleRow(CoopRoomSettingPlayers, 2, MaxHumanPlayers, 70, LocalizedText('Coop.PlayersHelp'));
  AddRuleRow(CoopRoomSettingTimer, 0, High(TimerSteps), 104, LocalizedText('Coop.TurnTimeHelp'));
  Title := TLabelGI.Create(Rules);
  Title.SetName('RoomRulesCapsule');
  Title.SetFontName(RangerFontName);
  Title.SetPosition(Classes.Point(RulesPadding, 148));
  Title.SetSize(Classes.Point(Width - 2 * RulesPadding, 18));
  Title.SetTextAlignX(taxCenter);
  Title.SetTextColor(CurrentPixelFormat.PackRgbBytes(97, 149, 168));
  Title.SetText(WideUpperCase(LocalizedText('Coop.Capsule')));
  Title.SetDepth(5);
  AddRuleRow(CoopRule(CoopRuleCapsuleDays).Key, CoopRule(CoopRuleCapsuleDays).Minimum,
      CoopRule(CoopRuleCapsuleDays).Maximum, 178, LocalizedText('Coop.RuleCapsuleDaysHelp'));
  AddRuleRow(CoopRule(CoopRuleCapsuleFee).Key, CoopRule(CoopRuleCapsuleFee).Minimum,
      CoopRule(CoopRuleCapsuleFee).Maximum, 212, LocalizedText('Coop.RuleCapsuleFeeHelp'));
  AddRuleRow(CoopRule(CoopRuleCapsuleCall).Key, CoopRule(CoopRuleCapsuleCall).Minimum,
      CoopRule(CoopRuleCapsuleCall).Maximum, 246, LocalizedText('Coop.RuleCapsuleCallHelp'));
  OpenButton := NewButton(Rules, 'RoomRulesOpen', GetByName('ButReset') as TGraphButtonGI, LocalizedText('Coop.RulesOpen'));
  OpenButton.SetKind(gbkNormal);
  OpenButton.SetPosition(Classes.Point(Width - RulesPadding - OpenButton.ClientSize.X, 296));
  OpenButton.UpCallback := OpenExtendedClicked;
  OpenButton.HelpText := LocalizedText('Coop.RulesOpenHelp');
  CustomLabel := TLabelGI.Create(Rules);
  CustomLabel.SetName('RoomRulesCustom');
  CustomLabel.SetFontName(NormalFontName);
  CustomLabel.SetPosition(Classes.Point(RulesPadding, 296));
  CustomLabel.SetSize(Classes.Point(OpenButton.LocalPosition.X - RulesPadding - 8, OpenButton.ClientSize.Y));
  CustomLabel.SetTextAlignX(taxLeft);
  CustomLabel.SetTextAlignY(tayCenterEx);
  CustomLabel.SetTextColor(CurrentPixelFormat.PackRgbBytes(205, 205, 205));
  CustomLabel.HelpText := LocalizedText('FormGameSet2.Extended.HelpButton');
  CustomLabel.SetDepth(5);
  Hint := TLabelGI.Create(Rules);
  Hint.SetName('RoomRulesHint');
  Hint.SetFontName(RangerFontName);
  Hint.SetPosition(Classes.Point(RulesPadding, RulesHeight - 34));
  Hint.SetSize(Classes.Point(Width - 2 * RulesPadding, 18));
  Hint.SetTextAlignX(taxCenter);
  Hint.SetTextColor(CurrentPixelFormat.PackRgbBytes(97, 149, 168));
  Hint.SetDepth(5);
  // p9-continue: a save's room: its name and day where the places' number is (the save's); its
  // settings are the save's, seen, not changed (the advanced adjustment's options are not shown);
  // the ready switch where the hint is.
  if SaveRoom then
  begin
    Title := GetByName('RoomRulesTitle') as TLabelGI;
    Title.SetText(WideUpperCase(LocalizedText('Coop.SaveGame')));
    for I := 0 to High(Rows) do
      if Rows[I].Key = CoopRoomSettingPlayers then
      begin
        Rows[I].Slider.SetActive(False);
        Rows[I].ValueLabel.SetActive(False);
      end;
    SaveLabel := TLabelGI.Create(Rules);
    SaveLabel.SetName('RoomSaveName');
    SaveLabel.SetFontName(NormalFontName);
    SaveLabel.SetPosition(Classes.Point(RulesPadding, 70));
    SaveLabel.SetSize(Classes.Point(Width - 2 * RulesPadding, 20));
    SaveLabel.SetTextAlignX(taxLeft);
    SaveLabel.SetTextAlignY(tayCenterEx);
    SaveLabel.SetTextColor(CurrentPixelFormat.PackRgbBytes(205, 205, 205));
    SaveLabel.SetDepth(5);
    OpenButton.SetActive(False);
    Hint.SetActive(False);
  end;
end;

// p9-chat: the room's chat under the difficulty panel, as high as the room's settings panel beside
// it (on a wide screen, where that panel is under the difficulty, under it).
procedure TfCoopRoom.BuildChat;
var
  Width, Height, BarWidth, HistoryHeight: Integer;
  Title: TLabelGI;
begin
  Width := GetByName('PanelLevels').ClientSize.X;
  Chat := TPanelGI.Create(GetByName('MainPanel'));
  Chat.SetName('RoomChat');
  if Wide then
  begin
    Height := ChatHeight;
    Chat.SetPosition(ChatAt);
  end
  else
  begin
    Height := RulesHeight;
    Chat.SetPosition(Classes.Point(GetByName('PanelLevels').LocalPosition.X, Rules.LocalPosition.Y));
  end;
  Chat.SetSize(Classes.Point(Width, Height));
  Chat.SetDepth(45);
  with TWindowGI.Create(Chat) do
  begin
    SetDepth(20);
    SetConfigPath('Style.Window.' + GiResourceSuffix + 'Simple');
    SetSize(Chat.ClientSize);
    UpdateAutoGeometry;
  end;
  Title := TLabelGI.Create(Chat);
  Title.SetName('RoomChatTitle');
  Title.SetFontName(RangerFontName);
  Title.SetPosition(Classes.Point(RulesPadding, 22));
  Title.SetSize(Classes.Point(Width - 2 * RulesPadding, 18));
  Title.SetTextAlignX(taxCenter);
  Title.SetTextColor(CurrentPixelFormat.PackRgbBytes(97, 149, 168));
  Title.SetText(WideUpperCase(LocalizedText('Coop.Chat')));
  Title.SetDepth(5);
  HistoryHeight := Height - ChatTop - ChatInputHeight - ChatBottom - 10;
  // The game's own scroll bar (its lists' look) at the right of the lines.
  ChatBar := TScrollBarGI.Create(Chat);
  ChatBar.SetName('RoomChatBar');
  ChatBar.SetOrientation(soVertical);
  ChatBar.SetKindCalcMode(1);
  ChatBar.SetConfigPath('Style.ScrollBar.' + GiResourceSuffix + 'PQS2');
  ChatBar.UpdateSizeForOrientation;
  BarWidth := ChatBar.ClientSize.X;
  TObjectGI(ChatBar).SetPosition(Classes.Point(Width - RulesPadding - BarWidth, ChatTop));
  ChatBar.SetSize(Classes.Point(BarWidth, HistoryHeight));
  ChatBar.SetSmallChange(1);
  ChatBar.SetDepth(5);
  ChatBar.PositionChangedCallback := ChatBarChanged;
  ChatHistory := TLabelGI.Create(Chat);
  ChatHistory.SetName('RoomChatLines');
  ChatHistory.SetFontName(NormalFontName);
  ChatHistory.SetPosition(Classes.Point(RulesPadding, ChatTop));
  ChatHistory.SetSize(Classes.Point(Width - 2 * RulesPadding - BarWidth - 6, HistoryHeight));
  ChatHistory.SetWordWrapEnabled(True);
  ChatHistory.SetTextAlignX(taxLeft);
  ChatHistory.SetTextAlignY(tayBottom);
  ChatHistory.SetDepth(5);
  ChatHistory.LeftButtonDownCallback := ChatHistoryDown;
  ChatFit := Max(1, HistoryHeight div Max(12, ChatHistory.GetLineHeight));
  ChatInput := TEditGI.Create(Chat);
  ChatInput.SetName('RoomChatInput');
  ChatInput.SetPosition(Classes.Point(RulesPadding, Height - ChatBottom - ChatInputHeight));
  ChatInput.SetSize(Classes.Point(Width - 2 * RulesPadding, ChatInputHeight));
  ChatInput.SetFontName(NormalFontName);
  ChatInput.SetTextColor(CurrentPixelFormat.PackRgbBytes(236, 246, 250));
  ChatInput.SetBorderEnabled(True);
  ChatInput.SetBorderLightColor(CurrentPixelFormat.PackRgbBytes(97, 149, 168));
  ChatInput.SetBorderDarkColor(CurrentPixelFormat.PackRgbBytes(28, 52, 64));
  ChatInput.MaxLength := CoopChatMaxLength;
  ChatInput.ClearFocusOnEnter := False;
  ChatInput.AcceptCharCallback := ChatAcceptChar;
  ChatInput.HelpText := LocalizedText('Coop.ChatEmpty');
  ChatInput.SetDepth(5);
  ChatInput.SetText('');
  ChatTotalShown := -1;
  ChatBackShown := -1;
end;

// The lines from the newest in view (ChatBack from the end) back, as many as fit wrapped.
procedure TfCoopRoom.RefreshChat(Force: Boolean);
var
  Count, Total, Last, I: Integer;
  Text, Candidate: UnicodeString;
begin
  if Chat = nil then
    Exit;
  Count := CoopChatCount;
  Total := CoopChatTotal;
  if not Force and (Total = ChatTotalShown) and (ChatBack = ChatBackShown) then
    Exit;
  // New lines keep a scrolled view where it is.
  if (ChatTotalShown >= 0) and (Total > ChatTotalShown) and (ChatBack > 0) then
    Inc(ChatBack, Total - ChatTotalShown);
  ChatBack := EnsureRange(ChatBack, 0, Max(0, Count - 1));
  ChatTotalShown := Total;
  ChatBackShown := ChatBack;
  Last := Count - 1 - ChatBack;
  ChatFirst := Last + 1;
  Text := '';
  for I := Last downto 0 do
  begin
    Candidate := CoopChatLine(I);
    if Text <> '' then
      Candidate := Candidate + #13#10 + Text;
    ChatHistory.SetText(Candidate);
    if (Text <> '') and (ChatHistory.GetRenderedLineCount > ChatFit) then
      Break;
    Text := Candidate;
    ChatFirst := I;
  end;
  // Scrolled up to the first line: the room left at the bottom takes the next ones.
  if ChatFirst = 0 then
    while Last + 1 < Count do
    begin
      Candidate := Text + #13#10 + CoopChatLine(Last + 1);
      ChatHistory.SetText(Candidate);
      if ChatHistory.GetRenderedLineCount > ChatFit then
        Break;
      Text := Candidate;
      Inc(Last);
      Dec(ChatBack);
      ChatBackShown := ChatBack;
    end;
  ChatShown := Last - ChatFirst + 1;
  if Count = 0 then
  begin
    ChatHistory.SetTextColor(CurrentPixelFormat.PackRgbBytes(97, 149, 168));
    Text := LocalizedText('Coop.ChatEmpty');
  end
  else
    ChatHistory.SetTextColor(CurrentPixelFormat.PackRgbBytes(205, 205, 205));
  ChatHistory.SetText(Text);
  ChatBar.SetRange(0, Max(0, Count - 1));
  ChatBar.SetPageSize(Max(1, ChatShown));
  ChatBar.SetLargeChange(Max(1, ChatShown));
  ChatBar.SetPositionInternal(Max(0, ChatFirst));
  Chat.Invalidate;
end;

procedure TfCoopRoom.ChatBarChanged(Sender: TObjectGI);
begin
  ChatBack := Max(0, CoopChatCount - (ChatBar.Position + Max(1, ChatShown)));
  RefreshChat(True);
end;

procedure TfCoopRoom.ChatHistoryDown(Sender: TObjectGI; KeyState: Cardinal; Point: TPoint);
begin
  FocusChat;
end;

// The character of the "/" key that put the input line in focus stays out of it.
function TfCoopRoom.ChatAcceptChar(Sender: TObjectGI; Character: WideChar): Boolean;
begin
  Result := GetTickCount64 >= ChatSwallowUntil;
  ChatSwallowUntil := 0;
end;

function TfCoopRoom.ChatFocused: Boolean;
begin
  Result := (ChatInput <> nil) and (FocusedControl = ChatInput);
end;

procedure TfCoopRoom.FocusChat;
begin
  if (Chat <> nil) and Chat.Active then
    SetFocusedControl(ChatInput);
end;

procedure TfCoopRoom.ProcessMouseWheel(KeyState: Cardinal; Point: TPoint; Delta: Integer);
var
  P: TPoint;
begin
  if (Chat <> nil) and Chat.Active then
  begin
    P := Chat.ScreenToLogicalPoint(Point);
    if (P.X >= Chat.AbsolutePosition.X) and (P.Y >= Chat.AbsolutePosition.Y)
        and (P.X < Chat.AbsolutePosition.X + Chat.ClientSize.X) and (P.Y < Chat.AbsolutePosition.Y + Chat.ClientSize.Y) then
    begin
      if Delta > 0 then
        Inc(ChatBack)
      else if Delta < 0 then
        Dec(ChatBack);
      RefreshChat(True);
      Exit;
    end;
  end;
  inherited ProcessMouseWheel(KeyState, Point, Delta);
end;

// A setting with a slider in the look of the advanced adjustment's: its name and value at the
// left, the slider at the right.
function TfCoopRoom.AddRuleRow(const Key: UnicodeString; Minimum, Maximum, Y: Integer; const Help: WideString): Integer;
var
  Slider: TCountBarGI;
  ValueLabel: TLabelGI;
begin
  Result := 0;
  while Rows[Result].Key <> Key do
    Inc(Result);
  ValueLabel := TLabelGI.Create(Rules);
  ValueLabel.SetName('RoomSetLabel_' + Key);
  ValueLabel.SetFontName(NormalFontName);
  ValueLabel.SetPositionModeW(False);
  ValueLabel.SetPosition(Classes.Point(RulesPadding, Y));
  ValueLabel.SetSize(Classes.Point(Rules.ClientSize.X - 2 * RulesPadding - SliderWidth - 8, 20));
  ValueLabel.SetTextAlignX(taxLeft);
  ValueLabel.SetTextAlignY(tayCenterEx);
  ValueLabel.SetTextColor(CurrentPixelFormat.PackRgbBytes(205, 205, 205));
  ValueLabel.HelpText := Help;
  ValueLabel.SetDepth(5);
  Slider := TCountBarGI.Create(Rules);
  Slider.SetPositionModeW(False);
  Slider.SetSize(Classes.Point(SliderWidth, 20));
  TObjectGI(Slider).SetPosition(Classes.Point(Rules.ClientSize.X - RulesPadding - SliderWidth, Y));
  Slider.DecreaseButton.SetKind(gbkDisable);
  Slider.DecreaseButton.SetImageNormalPath('GI,Bm.FormOptions2.2TrackLeftN');
  Slider.DecreaseButton.SetImageNormalActivePath('GI,Bm.FormOptions2.2TrackLeftA');
  Slider.DecreaseButton.SetImageDownPath('GI,Bm.FormOptions2.2TrackLeftD');
  Slider.DecreaseButton.SetImageDisabledPath('GI,Bm.FormOptions2.2TrackLeftH');
  Slider.DecreaseButton.EnterSound := 'Sound.ButtonEnter';
  Slider.DecreaseButton.LeaveSound := 'Sound.ButtonLeave';
  Slider.DecreaseButton.ClickSound := 'Sound.ButtonClick';
  Slider.IncreaseButton.SetKind(gbkDisable);
  Slider.IncreaseButton.SetImageNormalPath('GI,Bm.FormOptions2.2TrackRightN');
  Slider.IncreaseButton.SetImageNormalActivePath('GI,Bm.FormOptions2.2TrackRightA');
  Slider.IncreaseButton.SetImageDownPath('GI,Bm.FormOptions2.2TrackRightD');
  Slider.IncreaseButton.SetImageDisabledPath('GI,Bm.FormOptions2.2TrackRightH');
  Slider.IncreaseButton.EnterSound := 'Sound.ButtonEnter';
  Slider.IncreaseButton.LeaveSound := 'Sound.ButtonLeave';
  Slider.IncreaseButton.ClickSound := 'Sound.ButtonClick';
  Slider.MarkerImage.SetImagePath('GI,Bm.FormOptions2.2TrackUp');
  Slider.MarkerImage.SetSize(Slider.MarkerImage.GetContentSize);
  Slider.MarkerImage.SetOrigin(HalfPoint(Slider.MarkerImage.ClientSize));
  Slider.AfterThumbImage.SetImagePath('GI,Bm.FormOptions2.2TrackLeft');
  Slider.BeforeThumbImage.SetImagePath('GI,Bm.FormOptions2.2TrackRight');
  Slider.ThumbButton.SetImageNormalPath('GI,Bm.FormOptions2.2TrackPol');
  Slider.ThumbButton.SetImageNormalActivePath('GI,Bm.FormOptions2.2TrackPol');
  Slider.ThumbButton.SetImageDownPath('GI,Bm.FormOptions2.2TrackPol');
  Slider.UpdateLayout;
  Slider.SetRange(Minimum, Maximum);
  Slider.SetPositionInternal(Minimum);
  Slider.SetName('RoomSet_' + Key);
  Slider.UserValue := Result;
  Slider.SetDepth(5);
  Slider.PositionChangedCallback := RuleSliderChanged;
  Rows[Result].Slider := Slider;
  Rows[Result].ValueLabel := ValueLabel;
end;

procedure TfCoopRoom.OnOpen;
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
  // The ranger's own choices start from the player's last new game (newgame.txt), its name from
  // the lobby; the game's settings are the room's.
  PlayerNameEdited := True;
  Sent := Default(TCoopRangerChoice);
  if CoopRoomOwnPlace >= 0 then
    Sent := CoopRoomPlace(CoopRoomOwnPlace).Choice;
  NameEdit.SetText(LobbyName);
  PlayerNameChanged(nil);
  NameShown := NameEdit.Text;
  NameChangedAt := 0;
  RefusalsSeen := CoopRoomRefusals;
  ShownRevision := High(Cardinal);
  ShownReady := -1;
  ShownStatus := '#';
  AdminShown := -1;
  CustomShown := -1;
  // A save's room has only the game's part.
  Page := Ord(SaveRoom);
  ExtendedOpen := False;
  ApplyRoomSettings(True);
  ShowPage;
  RefreshPlaces;
  RefreshControls;
  RefreshSettingsControls;
end;

// The parts as the screen and the tabs have them; the advanced adjustment's page over all.
procedure TfCoopRoom.ShowPage;
var
  Ranger, Game: Boolean;
begin
  Ranger := not ExtendedOpen and not SaveRoom and (Wide or (Page = 0));
  Game := not ExtendedOpen and (Wide or (Page = 1));
  GetByName('PanelExtended').SetActive(ExtendedOpen);
  GetByName('PanelChar').SetActive(Ranger);
  GetByName('PanelSkills').SetActive(Ranger);
  GetByName('PanelLevels').SetActive(Game);
  Rules.SetActive(Game);
  Chat.SetActive(Game);
  if not Game and ChatFocused then
    SetFocusedControl(nil);
  Places.SetActive(not ExtendedOpen);
  if Ranger then
    Places.SetPosition(PlacesRangerAt)
  else
    Places.SetPosition(PlacesGameAt);
  if TabRanger <> nil then
  begin
    TabRanger.SetActive(not ExtendedOpen);
    TabGame.SetActive(not ExtendedOpen);
    TabRanger.SetDown(Page = 0);
    TabGame.SetDown(Page = 1);
  end;
  with GetByName('MainPanel') do
  begin
    UpdateAbsolutePosition;
    UpdateSubtreeHitBounds;
    Invalidate;
  end;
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
  // A save's rangers are the save's: nothing to choose but the place.
  if SaveRoom then
    Exit;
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
    Faces[I].SetPosition(Classes.Point(X + (CardWidth - FaceWidth) div 2, 12 + PlacesPad));
    Names[I].SetPosition(Classes.Point(X - CardGap div 2, 126 + PlacesPad));
    Races[I].SetPosition(Classes.Point(X - CardGap div 2, 145 + PlacesPad));
    Careers[I].SetPosition(Classes.Point(X - CardGap div 2, 159 + PlacesPad));
    Marks[I].SetPosition(Classes.Point(X - CardGap div 2, 173 + PlacesPad));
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
    if Place.Choice.Preset in [1..5] then
      Careers[I].SetText(LocalizedText('FormGameSet2.Common.Char' + IntToStr(Place.Choice.Preset)))
    else
      Careers[I].SetText('');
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
    else if Place.Ended then
    begin
      Marks[I].SetTextColor(CurrentPixelFormat.PackRgbBytes(127, 127, 127));
      Marks[I].SetText(LocalizedText('Coop.PlaceEnded'));
    end
    // p9-continue: a save's ranger nobody has is free for anyone in a room that has not begun.
    else if not Place.Taken and SaveRoom then
    begin
      Marks[I].SetTextColor(CurrentPixelFormat.PackRgbBytes(97, 149, 168));
      Marks[I].SetText(WideLowerCase(LocalizedText('Coop.Free')));
      PlaceButtons[I].HelpText := LocalizedText('Coop.TakeRanger');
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
  Valid := SaveRoom or ValidCoopRangerName(UnicodeString(TrimWideString(NameEdit.Text)));
  if SaveLabel <> nil then
    SaveLabel.SetText(CoopRoomSaveTitle + '  ' + TextHighlightColorTag + FormatGameTurnDate(CoopRoomSaveDay) + EndColorTag);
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
    if SaveRoom then
      Ok.HelpText := LocalizedText('Coop.ContinueHelp')
    else
      Ok.HelpText := LocalizedText('Coop.StartHelp');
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
  else if Admin and CoopRoomReadyToStart and SaveRoom then
    Text := LocalizedText('Coop.RoomAllReadySave')
  else if Admin and CoopRoomReadyToStart then
    Text := LocalizedText('Coop.RoomAllReady')
  else if Admin or Ready then
    Text := LocalizedText('Coop.WaitPlayers')
  else if SaveRoom then
    Text := LocalizedText('Coop.RoomChooseSave')
  else
    Text := LocalizedText('Coop.RoomChoose');
  if Text <> ShownStatus then
  begin
    ShownStatus := Text;
    Status.SetTextColor(CurrentPixelFormat.PackRgbBytes(97, 149, 168));
    Status.SetText(Text);
  end;
end;

// A setting's control value now.
function TfCoopRoom.RowRaw(Index: Integer): Integer;
var
  OldGroup: Integer;
begin
  case Rows[Index].Kind of
    rowLevel:
      Result := DifficultyLevels[Rows[Index].Group];
    rowCustom:
      Result := Ord((GetByName('ButExtended') as TGraphButtonGI).Down);
    rowOption:
      begin
        OldGroup := ActiveExtendedGroup;
        ActiveExtendedGroup := Rows[Index].Group;
        try
          try
            Result := GetExtendedOptionValue(Rows[Index].Control);
          except
            Result := Rows[Index].Applied;
          end;
        finally
          ActiveExtendedGroup := OldGroup;
        end;
      end;
  else
    Result := Rows[Index].Slider.Position;
  end;
end;

// The room's value of a control value, and back: the same but for the turn timer's steps.
function TfCoopRoom.RowValue(Index, Raw: Integer): Integer;
begin
  if Rows[Index].Key = CoopRoomSettingTimer then
    Result := TimerSteps[EnsureRange(Raw, 0, High(TimerSteps))]
  else
    Result := Raw;
end;

function TfCoopRoom.RowRawOf(Index, Value: Integer): Integer;
var
  I: Integer;
begin
  Result := Value;
  if Rows[Index].Key = CoopRoomSettingTimer then
  begin
    Result := 0;
    for I := 1 to High(TimerSteps) do
      if Abs(TimerSteps[I] - Value) < Abs(TimerSteps[Result] - Value) then
        Result := I;
  end;
end;

procedure TfCoopRoom.SetRowRaw(Index, Raw: Integer);
var
  OldGroup: Integer;
begin
  Applying := True;
  try
    case Rows[Index].Kind of
      rowLevel:
        begin
          DifficultyLevels[Rows[Index].Group] := Raw;
          LevelsDirty := True;
        end;
      rowCustom:
        (GetByName('ButExtended') as TGraphButtonGI).SetDown(Raw <> 0);
      rowOption:
        begin
          OldGroup := ActiveExtendedGroup;
          ActiveExtendedGroup := Rows[Index].Group;
          try
            SetExtendedOptionValue(Rows[Index].Control, Raw);
          finally
            ActiveExtendedGroup := OldGroup;
          end;
        end;
    else
      Rows[Index].Slider.SetPosition(Raw);
    end;
  finally
    Applying := False;
  end;
end;

procedure TfCoopRoom.ShowRowValue(Index: Integer);
begin
  with Rows[Index] do
    if ValueLabel <> nil then
      ValueLabel.SetText(CoopRoomSettingCaption(Key) + ' ' + TextHighlightColorTag
          + CoopRoomSettingValueText(Key, Shown) + EndColorTag);
end;

procedure TfCoopRoom.RuleSliderChanged(Sender: TObjectGI);
var
  Index: Integer;
begin
  Index := Sender.UserValue;
  if (Index < 0) or (Index > High(Rows)) or Applying then
    Exit;
  Rows[Index].Shown := RowValue(Index, TCountBarGI(Sender).Position);
  ShowRowValue(Index);
end;

// The room's settings into the controls: those it changed (all when Force: a refusal, the first
// time). The administrator's own change not sent yet stays as it is: it goes to the room later.
procedure TfCoopRoom.ApplyRoomSettings(Force: Boolean);
var
  I, Value, Raw, Current: Integer;
begin
  LevelsDirty := False;
  for I := 0 to High(Rows) do
  begin
    Value := CoopRoomSetting(Rows[I].Key);
    if not Force and Rows[I].Known and (Value = Rows[I].Room) then
      Continue;
    Rows[I].Room := Value;
    Rows[I].Known := True;
    Raw := RowRawOf(I, Value);
    Current := RowRaw(I);
    if Force or not CanEditRow(I) or (Current = Rows[I].Applied) then
    begin
      if Current <> Raw then
        SetRowRaw(I, Raw);
      Rows[I].Applied := Raw;
      Rows[I].LastRaw := Raw;
      Rows[I].Shown := Value;
      ShowRowValue(I);
    end;
  end;
  if LevelsDirty then
  begin
    RefreshDifficultyHelp;
    RefreshDifficulty;
    LevelsDirty := False;
  end;
end;

// The administrator's changes go to the room once it has stopped making them (Settled: at once);
// controls the player may not change go back to the room's values.
procedure TfCoopRoom.SendSettings(Now: QWord; Settled: Boolean);
var
  I, Raw, Count: Integer;
  Keys: array of UnicodeString;
  Values: array of Integer;
begin
  LevelsDirty := False;
  for I := 0 to High(Rows) do
    if Rows[I].Known and not CanEditRow(I) and (RowRaw(I) <> Rows[I].Applied) then
      SetRowRaw(I, Rows[I].Applied);
  if LevelsDirty then
  begin
    RefreshDifficultyHelp;
    RefreshDifficulty;
    LevelsDirty := False;
  end;
  if not CoopRoomOwnAdmin then
    Exit;
  for I := 0 to High(Rows) do
  begin
    if not CanEditRow(I) then
      Continue;
    Raw := RowRaw(I);
    if Raw <> Rows[I].LastRaw then
    begin
      Rows[I].LastRaw := Raw;
      LastEditAt := Now;
    end;
  end;
  if not Settled and (Now - LastEditAt < SettingSettleMs) then
    Exit;
  Count := 0;
  SetLength(Keys, Length(Rows));
  SetLength(Values, Length(Rows));
  for I := 0 to High(Rows) do
    if Rows[I].Known and CanEditRow(I) and (Rows[I].LastRaw <> Rows[I].Applied) then
    begin
      Keys[Count] := Rows[I].Key;
      Values[Count] := RowValue(I, Rows[I].LastRaw);
      Rows[I].Applied := Rows[I].LastRaw;
      Inc(Count);
    end;
  if Count = 0 then
    Exit;
  SetLength(Keys, Count);
  SetLength(Values, Count);
  CoopRoomChangeSettings(Keys, Values);
end;

// Who may change the settings, and the advanced adjustment's state in the room's panel.
procedure TfCoopRoom.RefreshSettingsControls;
var
  Admin: Boolean;
  I, Custom: Integer;
begin
  Admin := CoopRoomOwnAdmin;
  if Ord(Admin) <> AdminShown then
  begin
    AdminShown := Ord(Admin);
    for I := 0 to High(Rows) do
      if Rows[I].Slider <> nil then
        Rows[I].Slider.SetHitTestDisabled(not CanEditRow(I));
    for I := 0 to 2 do
      if ExtendedGroupPanels[I] <> nil then
        ExtendedGroupPanels[I].SetHitTestDisabled(not CanEditRules);
    GetByName('ButReset').SetActive(CanEditRules);
    if Admin or SaveRoom then
      Hint.SetText('')
    else
      Hint.SetText(LocalizedText('Coop.RulesAdmin'));
  end;
  Custom := Ord((GetByName('ButExtended') as TGraphButtonGI).Down);
  if Custom <> CustomShown then
  begin
    CustomShown := Custom;
    CustomLabel.SetText(CoopRoomSettingCaption(CoopRule(CoopRuleCustom).Key) + ' ' + TextHighlightColorTag
        + CoopRoomSettingValueText(CoopRule(CoopRuleCustom).Key, Custom) + EndColorTag);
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
  RefreshChat(False);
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
    // A refused setting: the controls show the room's again.
    ApplyRoomSettings(True);
  end;
  if CoopRoomRevision <> ShownRevision then
  begin
    ShownRevision := CoopRoomRevision;
    RefreshPlaces;
    ApplyRoomSettings(False);
  end;
  SendSettings(Now, False);
  RefreshControls;
  RefreshSettingsControls;
end;

// The administrator's newgame.txt as it asks for the campaign: its ranger and the room's settings,
// as the new game screen's Ok saves them; the server makes the galaxy of the room's settings.
procedure TfCoopRoom.SaveNewGameSettings;
var
  I: Integer;
  Values: TCoopRuleValues;
begin
  NewGameSettingsConfig.SetOrAddParam('Name', TrimWideString(NameEdit.Text));
  NewGameSettingsConfig.SetOrAddParam('Race', OwnerInfo[RaceToOwner(PlayerRace)].InternalName);
  NewGameSettingsConfig.SetOrAddParam('Char', IntToStr(CharacterPreset));
  NewGameSettingsConfig.SetOrAddParam('Face', IntToStr(CaptainPortraitIndex));
  NewGameSettingsConfig.SetOrAddParam('Skill1', IntToStr(Ord(StartingSkills[0])));
  NewGameSettingsConfig.SetOrAddParam('Skill2', IntToStr(Ord(StartingSkills[1])));
  NewGameSettingsConfig.SetOrAddParam('Item1', IntToStr(StartingItemChoices[0]));
  NewGameSettingsConfig.SetOrAddParam('Item2', IntToStr(StartingItemChoices[1]));
  for I := 0 to CoopRuleCount - 1 do
    Values[I] := CoopRoomSetting(CoopRule(I).Key);
  WriteCoopRules(Values);
  NewGameSettingsConfig.SaveTextFile(PWideChar(GetGameUserDirectory + 'newgame.txt'), True, False);
end;

procedure TfCoopRoom.RoomLevelClicked(Sender: TObjectGI);
begin
  if CanEditRules then
    DifficultyComponentClicked(Sender)
  else
    RefreshDifficulty;
end;

procedure TfCoopRoom.RoomPresetClicked(Sender: TObjectGI);
begin
  if CanEditRules then
    DifficultyPresetClicked(Sender)
  else
    RefreshDifficulty;
end;

procedure TfCoopRoom.RoomCustomClicked(Sender: TObjectGI);
var
  Index: Integer;
begin
  Index := CoopRuleCustom;
  if not CanEditRules then
    (GetByName('ButExtended') as TGraphButtonGI).SetDown(Rows[Index].Applied <> 0);
end;

procedure TfCoopRoom.TabClicked(Sender: TObjectGI);
begin
  Page := Sender.UserValue;
  ShowPage;
end;

procedure TfCoopRoom.OpenExtendedClicked(Sender: TObjectGI);
begin
  ExtendedOpen := True;
  RefreshExtendedGroup;
  ShowPage;
end;

procedure TfCoopRoom.CloseExtendedClicked(Sender: TObjectGI);
begin
  ExtendedOpen := False;
  ShowPage;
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
  // A new campaign's empty place, or a save's ranger nobody has (p9-continue).
  if (Index <> CoopRoomOwnPlace) and not Place.Taken and not Place.Ended and ((Place.Choice.Name = '') or SaveRoom) then
  begin
    SoundManager.PlaySound('Sound.ButtonClick');
    CoopRoomTakePlace(Index);
  end;
end;

procedure TfCoopRoom.NextClicked(Sender: TObjectGI);
begin
  if ExtendedOpen then
  begin
    CloseExtendedClicked(nil);
    Exit;
  end;
  if (GetByName('Ok') as TGraphButtonGI).Disabled then
    Exit;
  SendChoice(True);
  if CoopRoomOwnAdmin then
  begin
    // The room is full: the server makes the campaign of the room's settings (its own changes
    // go first).
    if CoopRoomReadyToStart then
    begin
      SendSettings(GetTickCount64, True);
      // A save's room: the server goes on with its save (its settings are the save's).
      if not SaveRoom then
        SaveNewGameSettings;
      CoopSendServerStart;
    end;
  end
  else if not OwnReady then
    CoopRoomSetReady(True);
end;

procedure TfCoopRoom.LeaveClicked(Sender: TObjectGI);
begin
  if ExtendedOpen then
    CloseExtendedClicked(nil)
  else
    RequestClose(2);
end;

procedure TfCoopRoom.RoomKeyDown(Sender: TObjectGI; Key: Cardinal);
begin
  // p9-chat: the chat's input line: Enter sends the line and keeps the focus, an empty one or Esc
  // leaves it.
  if ChatFocused then
  begin
    if Key = VK_RETURN then
    begin
      if Trim(ChatInput.Text) <> '' then
      begin
        CoopSendChat(ChatInput.Text);
        ChatInput.SetText('');
        ChatBack := 0;
        RefreshChat(True);
      end
      else
        SetFocusedControl(nil);
    end
    else if Key = VK_ESCAPE then
      SetFocusedControl(nil);
    Exit;
  end;
  if IsVirtualKeyDown(VK_CONTROL) or IsVirtualKeyDown(VK_SHIFT) or IsVirtualKeyDown(VK_MENU) then
    Exit;
  // "/" goes to the chat while it is in view, the name's edit box too (the screen keeps it in focus,
  // and a name has no "/").
  if ((Key = VkSlash) or (Key = VkDivide)) and (Chat <> nil) and Chat.Active then
  begin
    ChatSwallowUntil := GetTickCount64 + 200;
    FocusChat;
    Exit;
  end;
  if Key = VK_RETURN then
    NextClicked(nil)
  else if Key = VK_ESCAPE then
    LeaveClicked(nil);
end;

function ShowCoopRoom(Parent: TMessageLoopGI; const Name: WideString): Integer;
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
    Room.InitializeFromConfig(UiStyleConfig, 'GameSettings', True);
    // The loader lays out the registered screens itself (fLoad); this one is not one of them.
    Room.InitializeLayout;
    Result := Room.Run;
    // p9-chat: the game begins; what was written in the room stays there.
    if Result = 3 then
      CoopClearChat;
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
