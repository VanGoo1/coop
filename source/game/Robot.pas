unit Robot;

{$I GameOptions.inc}

interface

uses
  Dynlibs,
  GameWindow,
  Types,
  GR_Sound,
  GR_GraphBuf,
  aGalaxyStruct;

type

  PointerToTRobotTextImage = ^TRobotTextImage;

  PointerToTRobotCallbacks = ^TRobotCallbacks;

  PointerToTRobotDisplaySettingsPrefix = ^TRobotDisplaySettingsPrefix;

  PointerToTRobotInterfacePrefix = ^TRobotInterfacePrefix;

  TRobotTextImage = record
    Buffer: TGraphBufGR;
    Pixels: Pointer;
    Pitch: Integer;
    Width: Integer;
    Height: Integer;
  end;

  PRobotTextImage = PointerToTRobotTextImage;

  TRobotPlaySound = procedure(Name: PWideChar); stdcall;

  TRobotCreateSound = function(Name: PWideChar; Group: Integer; Looping: Integer): TSoundBufferControl; stdcall;

  TRobotSoundAction = procedure(Sound: TSoundBufferControl); stdcall;

  TRobotSoundQuery = function(Sound: TSoundBufferControl): Integer; stdcall;

  TRobotSoundSetValue = procedure(Sound: TSoundBufferControl; Value: Single); stdcall;

  TRobotSoundGetValue = function(Sound: TSoundBufferControl): Single; stdcall;

  TRobotRenderText =
      procedure(
          Text: PWideChar;
          FontName: PWideChar;
          Color: Cardinal;
          Width: Integer;
          Height: Integer;
          AlignX: Integer;
          AlignY: Integer;
          Wrap: Integer;
          OffsetX: Integer;
          OffsetY: Integer;
          Clip: PRect;
          Image: PRobotTextImage
      ); stdcall;

  TRobotFreeText = procedure(Image: PRobotTextImage); stdcall;

  TRobotProgress = procedure(Fraction: Single); stdcall;

  TRobotAction = procedure; stdcall;

  TRobotGetVolume = function: Single; stdcall;

  TRobotSetVolume = procedure(Value: Single); stdcall;

  TRobotCallbacks = record
    PlaySound: TRobotPlaySound;
    CreateSound: TRobotCreateSound;
    FreeSound: TRobotSoundAction;
    StartSound: TRobotSoundAction;
    IsSoundPlaying: TRobotSoundQuery;
    SetSoundVolume: TRobotSoundSetValue;
    SetSoundPan: TRobotSoundSetValue;
    GetSoundVolume: TRobotSoundGetValue;
    GetSoundPan: TRobotSoundGetValue;
    RenderText: TRobotRenderText;
    FreeText: TRobotFreeText;
    SetProgress: TRobotProgress;
    PlayMusic: TRobotAction;
    ReleaseTextures: TRobotAction;
    GetMusicVolume: TRobotGetVolume;
    SetMusicVolume: TRobotSetVolume;
  end;

  PRobotCallbacks = PointerToTRobotCallbacks;

  TRobotDisplaySettingsPrefix = record
    Direct3D: Pointer;
    Device: Pointer;
    ShowStencilShadows: Boolean;
    ShowProjShadows: Boolean;
    SelectEx: Boolean;
    LandTexturesGloss: Boolean;
    ObjTexturesGloss: Boolean;
    SoftwareCursor: Boolean;
    Sky: Byte;
    RobotShadow: Byte;
    ColorDepth: Integer;
    ScreenWidth: Integer;
    ScreenHeight: Integer;
    RefreshRate: Integer;
    Brightness: Single;
    Contrast: Single;
    FSAASamples: Integer;
    Anisotropy: Integer;
    MaxDistance: Single;
    VSync: Boolean;
  end;

  PRobotDisplaySettings = PointerToTRobotDisplaySettingsPrefix;

  TRobotInitialize = procedure(Callbacks: PRobotCallbacks); stdcall;

  TRobotSupportQuery = function: Integer; stdcall;

  TRobotRun =
      function(
          Instance: Cardinal;
          Window: Cardinal;
          MapName: PWideChar;
          Settings: PRobotDisplaySettings;
          Language: PWideChar;
          StartText: PWideChar;
          WinText: PWideChar;
          LossText: PWideChar;
          TerronName: PWideChar;
          Statistics: PPlanetBattleStatistics
      ): Integer; stdcall;

  TRobotInterfacePrefix = record
    Initialize: TRobotInitialize;
    Finalize: TRobotAction;
    Support: TRobotSupportQuery;
    Run: TRobotRun;
  end;

  PRobotInterfacePrefix = PointerToTRobotInterfacePrefix;

  TGetRobotInterface = function: PRobotInterfacePrefix; stdcall;

var

  RobotInterface: PRobotInterfacePrefix = nil;

  RobotCallbacks: TRobotCallbacks;

  RobotBattleStatistics: TPlanetBattleStatistics;

  // Test aid (autotest "cheat battleresult", checklist p5-robots): while no battle engine is
  // loaded, FRun ends every battle this way (2 lost, 3 won, 4 cancelled) with made-up statistics;
  // 0 is the plain victory with none.
  RobotTestResult: Integer = 0;
  // Test aid (autotest "cheat battlehold", checklist p5-lock): such a test battle lasts this many
  // ms, as a real one keeps the game in the battle engine.
  RobotTestHoldMs: Integer = 0;
  // Co-op (checklist rh-port): battles run in robot_host.exe next to the game's exe. Autotests
  // turn this off (their battles end at once, as above) unless a script asks for real ones.
  RobotHostDisabled: Boolean = False;
  // Test aid (autotest "cheat realbattles <plan>"): robot_host ends the battle itself with keys
  // (surrender or exit), its window off screen and never active.
  RobotTestPlay: string = '';
  // Test aid (autotest "cheat battlemap <file>"): every battle robot_host runs is played on this
  // map instead of its own (an easy one for playtests); what it changes goes where the battle's
  // own result would.
  RobotTestMap: WideString = '';
  // Co-op: called about every 50 ms while a battle keeps the game away from its screens (the
  // galaxy is in the memory snapshot then, Galaxy = nil). A network client takes its messages
  // there, so a long battle does not pile up the host's snapshots.
  RobotBattleIdleHook: procedure = nil;

const
  // Co-op (checklist rh-crash): FRun's result when robot_host failed (would not start, crashed,
  // lost the connection) before the battle had a result. The battle did not take place: no
  // statistics, and the game's own data is untouched, since the engine ran in another process.
  RobotBattleFailed = -1;

var
  // Why the last battle failed (the log has it too).
  RobotBattleFailure: UnicodeString = '';

  SupportedMultiSamples: array of Integer;

  RobotSettings: TRobotDisplaySettingsPrefix = (
      Direct3D: nil;
      Device: nil;
      ShowStencilShadows: True;
      ShowProjShadows: True;
      SelectEx: False;
      LandTexturesGloss: True;
      ObjTexturesGloss: True;
      SoftwareCursor: False;
      Sky: 2;
      RobotShadow: 1;
      ColorDepth: 32;
      ScreenWidth: 1024;
      ScreenHeight: 768;
      RefreshRate: 0;
      Brightness: 0.5;
      Contrast: 0.5;
      FSAASamples: 0;
      Anisotropy: 0;
      MaxDistance: 0;
      VSync: False
  );

  RobotSound: Boolean = True;

  RobotMusic: Boolean = True;

  RobotVSync: Boolean = False;

  RobotFSAASamples: Integer = 0;

  RobotAnisotropy: Integer = 0;

  RobotMaxDistance: Integer = 0;

  SupportedMultiSampleCount: Integer = 0;

  MaximumAnisotropy: Cardinal = 0;

  RobotModule: TLibHandle = 0;

function GetRobotMultiSampleIndex: Integer;

procedure InitializeRobotRuntime;

procedure FinalizeRobotRuntime;

function CheckRobotRuntimeAvailable: Boolean;

// robot_host.exe beside the game, MatrixGame.dll in the game folder, a platform that can run them.
function RobotHostAvailable: Boolean;

function RobotHostExecutable: UnicodeString;

procedure RobotPlaySound(Name: PWideChar); stdcall;

function RobotCreateSound(Name: PWideChar; Group: Integer; Looping: Integer): TSoundBufferControl; stdcall;

procedure RobotFreeSound(Sound: TSoundBufferControl); stdcall;

procedure RobotStartSound(Sound: TSoundBufferControl); stdcall;

function RobotIsSoundPlaying(Sound: TSoundBufferControl): Integer; stdcall;

procedure RobotSetSoundVolume(Sound: TSoundBufferControl; Value: Single); stdcall;

procedure RobotSetSoundPan(Sound: TSoundBufferControl; Value: Single); stdcall;

function RobotGetSoundVolume(Sound: TSoundBufferControl): Single; stdcall;

function RobotGetSoundPan(Sound: TSoundBufferControl): Single; stdcall;

procedure RobotRenderText(
    Text: PWideChar;
    FontName: PWideChar;
    Color: Cardinal;
    Width: Integer;
    Height: Integer;
    AlignX: Integer;
    AlignY: Integer;
    Wrap: Integer;
    OffsetX: Integer;
    OffsetY: Integer;
    Clip: PRect;
    Image: PRobotTextImage
); stdcall;

procedure RobotFreeText(Image: PRobotTextImage); stdcall;

procedure RobotSetProgress(Fraction: Single); stdcall;

function RobotGetMusicVolume: Single; stdcall;

procedure RobotSetMusicVolume(Value: Single); stdcall;

procedure RobotPlayMusic; stdcall;

procedure RobotReleaseTextures; stdcall;

function FRun(
    const MapName: WideString;
    const StartText: WideString;
    const WinText: WideString;
    const LossText: WideString;
    const TerronName: WideString
): Integer;

implementation

uses
  GameDiagnostics,
  GameSystem,
  GR_Main,
  GlobalsV,
  EC_Mem,
  EC_Str,
  GR_Music,
  GR_DX,
  fPanelLoad,
  SysUtils,
  Classes,
  EC_Cache,
  EC_CacheFont,
  GI_MessageLoop,
  EC_HsFile,
  GameInput,
  RobotHostLink,
  GI_Main,
  GI_Image,
  GI_GI,
  aGalaxy;

function GetRobotMultiSampleIndex: Integer;
var
  I: Integer;
begin
  for I := 0 to SupportedMultiSampleCount - 1 do
    if SupportedMultiSamples[I] = RobotFSAASamples then
    begin
      Result := I;
      Exit;
    end;
  Result := 0;
end;

procedure InitializeRobotRuntime;
begin
  FinalizeRobotRuntime;
  if IsInstallFeatureEnabled('Robot') then
  begin
    FillChar(RobotCallbacks, SizeOf(RobotCallbacks), 0);
    RobotCallbacks.PlaySound := RobotPlaySound;
    RobotCallbacks.CreateSound := RobotCreateSound;
    RobotCallbacks.FreeSound := RobotFreeSound;
    RobotCallbacks.StartSound := RobotStartSound;
    RobotCallbacks.IsSoundPlaying := RobotIsSoundPlaying;
    RobotCallbacks.SetSoundVolume := RobotSetSoundVolume;
    RobotCallbacks.SetSoundPan := RobotSetSoundPan;
    RobotCallbacks.GetSoundVolume := RobotGetSoundVolume;
    RobotCallbacks.GetSoundPan := RobotGetSoundPan;
    RobotCallbacks.RenderText := RobotRenderText;
    RobotCallbacks.FreeText := RobotFreeText;
    RobotCallbacks.SetProgress := RobotSetProgress;
    RobotCallbacks.PlayMusic := RobotPlayMusic;
    RobotCallbacks.ReleaseTextures := RobotReleaseTextures;
    RobotCallbacks.GetMusicVolume := RobotGetMusicVolume;
    RobotCallbacks.SetMusicVolume := RobotSetMusicVolume;
  end;
end;

function CheckRobotRuntimeAvailable: Boolean;
begin
  // Standalone battles require an engine; quest battles use FRun's fallback.
  Result := ((RobotInterface <> nil) and (RobotInterface.Support() = 0)) or RobotHostAvailable;
end;

function RobotHostExecutable: UnicodeString;
begin
  Result := UnicodeString(ExtractFilePath(ParamStr(0))) + 'robot_host.exe';
end;

function RobotEngineDirectory: UnicodeString;
begin
  Result := UnicodeString(GetCurrentDir);
  if (InstallConfig <> nil) and (InstallConfig.CountParams('RobotPath') > 0) then
    Result := NativeGamePath(UnicodeString(InstallConfig.GetParam('RobotPath')));
  Result := IncludeTrailingPathDelimiter(Result);
end;

function RobotHostAvailable: Boolean;
begin
  Result :=
      not RobotHostDisabled
          and IsInstallFeatureEnabled('Robot')
          and RobotHostSupported
          and FileExists(RobotHostExecutable)
          and FileExists(RobotEngineDirectory + 'MatrixGame.dll');
end;

procedure FinalizeRobotRuntime;
var
  Instance: PRobotInterfacePrefix;
  Module: TLibHandle;
begin
  Instance := RobotInterface;
  Module := RobotModule;
  RobotInterface := nil;
  RobotModule := 0;
  try
    if (Instance <> nil) and Assigned(Instance.Finalize) then
      Instance.Finalize;
  finally
    if Module <> 0 then
      FreeLibrary(Module);
  end;
end;

procedure RobotPlaySound(Name: PWideChar); stdcall;
begin
  SoundManager.PlaySound(WideString(Name));
end;

function RobotCreateSound(Name: PWideChar; Group, Looping: Integer): TSoundBufferControl; stdcall;
var
  Sound: TSoundBufferControl;
begin
  Sound := TSoundBufferControl.Create;
  if RobotSound then
    Sound.Configure(WideString(Name), Group, Looping <> 0);
  Result := Sound;
end;

procedure RobotFreeSound(Sound: TSoundBufferControl); stdcall;
begin
  if Sound <> nil then
    Sound.Free;
end;

procedure RobotStartSound(Sound: TSoundBufferControl); stdcall;
begin
  if Sound <> nil then
    if RobotSound then
      Sound.Play;
end;

function RobotIsSoundPlaying(Sound: TSoundBufferControl): Integer; stdcall;
begin
  Result := 0;
  if Sound <> nil then
    Result := Integer(Sound.IsPlaying);
end;

procedure RobotSetSoundVolume(Sound: TSoundBufferControl; Value: Single); stdcall;
begin
  if Sound <> nil then
    Sound.SetVolume(Value);
end;

procedure RobotSetSoundPan(Sound: TSoundBufferControl; Value: Single); stdcall;
begin
  if Sound <> nil then
    Sound.SetPan(Value);
end;

function RobotGetSoundVolume(Sound: TSoundBufferControl): Single; stdcall;
begin
  if Sound = nil then
    Result := 0
  else
    Result := Sound.Volume;
end;

function RobotGetSoundPan(Sound: TSoundBufferControl): Single; stdcall;
begin
  if Sound = nil then
    Result := 0
  else
    Result := Sound.Pan;
end;

function CenterSpan(SpanStart, SpanEnd, ContentStart, ContentEnd: Integer): Integer; inline;
begin
  Result := SpanStart + (SpanEnd - SpanStart) div 2 - (ContentEnd - ContentStart) div 2;
end;

procedure RobotRenderText(
    Text, FontName: PWideChar;
    Color: Cardinal;
    Width, Height, AlignX, AlignY, Wrap, OffsetX, OffsetY: Integer;
    Clip: PRect;
    Image: PRobotTextImage
); stdcall;
var
  TopAdjustment: Integer;
  Lines: TStringsEC;
  Font: TCFontEC;
  WrappedLines: TStringsEC;
  Buffer: TGraphBufGR;
  Control: TCFontControlEC;
  DrawX, DrawY, CurrentY: Integer;
  ImageSize: TPoint;
  DrawClip, Bounds, SourceClip: TRect;

  function MeasureRobotTextSize: TPoint;
  var
    Y: Integer;
    First: Boolean;
    MergedBounds, LineBounds: TRect;
  begin
    MergedBounds.Left := 0;
    MergedBounds.Right := 0;
    MergedBounds.Top := 0;
    MergedBounds.Bottom := 0;
    Y := 0;
    Lines.First;
    if Wrap = 0 then
    begin
      if not Lines.IsAtEnd then
      begin
        MergedBounds := Font.MeasureTaggedTextBounds(Lines.GetCurrentText, 0, Y, @TopAdjustment);
        Inc(Y, Font.GetLineHeight);
        Lines.Next;
      end;
      while not Lines.IsAtEnd do
      begin
        LineBounds := Font.MeasureTaggedTextBounds(Lines.GetCurrentText, 0, Y, nil);
        Types.UnionRect(MergedBounds, MergedBounds, LineBounds);
        Inc(Y, Font.GetLineHeight);
        Lines.Next;
      end;
    end
    else
    begin
      First := True;
      while not Lines.IsAtEnd do
      begin
        Font.WrapTaggedTextIntoLines(WrappedLines, Lines.GetCurrentText, Width - 4);
        if not WrappedLines.IsEmpty then
        begin
          WrappedLines.First;
          if First then
          begin
            MergedBounds := Font.MeasureTaggedTextBounds(WrappedLines.GetCurrentText, 0, Y, @TopAdjustment);
            First := False;
            Inc(Y, Font.GetLineHeight);
            WrappedLines.Next;
          end;
          while not WrappedLines.IsAtEnd do
          begin
            LineBounds := Font.MeasureTaggedTextBounds(WrappedLines.GetCurrentText, 0, Y, nil);
            Types.UnionRect(MergedBounds, MergedBounds, LineBounds);
            Inc(Y, Font.GetLineHeight);
            WrappedLines.Next;
          end;
        end;
        Lines.Next;
      end;
    end;
    Result := Classes.Point(MergedBounds.Right - MergedBounds.Left, MergedBounds.Bottom - MergedBounds.Top);
  end;

begin
  Control := nil;
  Font := nil;
  Lines := nil;
  WrappedLines := nil;
  try
    Lines := TStringsEC.Create;
    Lines.SetText(WideString(Text));
    Control := TCFontControlEC.Create;
    GlobalCache.ResetControl(Control);
    Control.SetCacheKey(WideString(FontName));
    Font := AcquireCachedFont(Control);
    Font.ResetTextMeasureState;
    Font.UseARGBColors := True;
    Font.ColorTagsEnabled := False;
    if Wrap <> 0 then
      WrappedLines := TStringsEC.Create;
    if (Width = 0) and (Wrap <> 0) then
      RaiseWideMessage('robot text');
    ImageSize := MeasureRobotTextSize;
    SourceClip := Clip^;
    if Width = 0 then
    begin
      Width := ImageSize.X + 4;
      SourceClip.Right := Width;
    end;
    if Height = 0 then
    begin
      Height := ImageSize.Y + 4;
      SourceClip.Bottom := Height;
    end;
    Buffer := TGraphBufGR.Create(False);
    Buffer.AllocateRgbaTight(Width, Height);
    Buffer.ClearPixels;
    Image.Buffer := Buffer;
    Image.Pixels := Buffer.GetPixels;
    Image.Pitch := Buffer.PitchBytes;
    Image.Width := Buffer.Width;
    Image.Height := Buffer.Height;
    DrawClip := Classes.Rect(0, 0, Width, Height);
    if not Types.IntersectRect(DrawClip, DrawClip, SourceClip) then
      Exit;
    DrawX := 0;
    DrawY := 0;
    if (AlignX = 0) or (Wrap <> 0) then
      DrawX := 2
    else if AlignX = 2 then
      DrawX := Width - ImageSize.X - 2
    else if AlignX = 1 then
      DrawX := Width div 2 - ImageSize.X div 2
    else if AlignX = 3 then
      DrawX := 2;
    if AlignY = 0 then
      DrawY := TopAdjustment + 2
    else if AlignY = 2 then
      DrawY := Height - ImageSize.Y - 2 + TopAdjustment
    else if AlignY = 1 then
      DrawY := Height div 2 - ImageSize.Y div 2 + TopAdjustment
    else if AlignY = 3 then
      DrawY := TopAdjustment + 2;
    Font.ColorTagsEnabled := True;
    Font.DefaultColor := Color;
    if Wrap = 0 then
    begin
      if AlignY = 1 then
        CurrentY := Height div 2 - (Font.GetLineHeight * (Lines.GetCount - 1) + Font.GetCenteringHeight) div 2 + Font.GetCenteringHeight
      else
        CurrentY := Font.AboveBaseline + DrawY - 2;
      Lines.First;
      while not Lines.IsAtEnd do
      begin
        Font.DrawTaggedText32(Buffer.GetPixels, Buffer.PitchBytes, DrawX + OffsetX, CurrentY + OffsetY, Lines.GetCurrentText, DrawClip);
        Inc(CurrentY, Font.GetLineHeight);
        Lines.Next;
      end;
    end
    else
    begin
      CurrentY := Font.AboveBaseline + DrawY - 2;
      Lines.First;
      while not Lines.IsAtEnd do
      begin
        Font.WrapTaggedTextIntoLines(WrappedLines, Lines.GetCurrentText, Width - 4);
        WrappedLines.First;
        while not WrappedLines.IsAtEnd do
        begin
          if AlignX = 0 then
            Font.DrawTaggedText32(
                Buffer.GetPixels,
                Buffer.PitchBytes,
                DrawX + OffsetX,
                CurrentY + OffsetY,
                WrappedLines.GetCurrentText,
                DrawClip
            )
          else if AlignX = 2 then
          begin
            Bounds := Font.MeasureTaggedTextBounds(WrappedLines.GetCurrentText, 0, 0, nil);
            Font.DrawTaggedText32(
                Buffer.GetPixels,
                Buffer.PitchBytes,
                Width - (Bounds.Right - Bounds.Left) - 2 + OffsetX,
                CurrentY + OffsetY,
                WrappedLines.GetCurrentText,
                DrawClip
            );
          end
          else if AlignX = 1 then
          begin
            Bounds := Font.MeasureTaggedTextBounds(WrappedLines.GetCurrentText, 0, 0, nil);
            Font.DrawTaggedText32(
                Buffer.GetPixels,
                Buffer.PitchBytes,
                CenterSpan(0, Width, Bounds.Left, Bounds.Right) + OffsetX,
                CurrentY + OffsetY,
                WrappedLines.GetCurrentText,
                DrawClip
            );
          end
          else if (AlignX = 3) and not WrappedLines.IsAtLast then
            Font.DrawJustifiedTaggedText32(
                Buffer.GetPixels,
                Buffer.PitchBytes,
                DrawX + OffsetX,
                CurrentY + OffsetY,
                WrappedLines.GetCurrentText,
                Width - 4,
                DrawClip
            )
          else
            Font.DrawTaggedText32(
                Buffer.GetPixels,
                Buffer.PitchBytes,
                DrawX + OffsetX,
                CurrentY + OffsetY,
                WrappedLines.GetCurrentText,
                DrawClip
            );
          Inc(CurrentY, Font.GetLineHeight);
          WrappedLines.Next;
        end;
        Lines.Next;
      end;
    end;
  finally
    if Font <> nil then
      Control.Release;
    if Control <> nil then
      Control.Free;
    if Lines <> nil then
      Lines.Free;
    if WrappedLines <> nil then
      WrappedLines.Free;
  end;
end;

procedure RobotFreeText(Image: PRobotTextImage); stdcall;
begin
  if Image.Buffer <> nil then
    Image.Buffer.Free;
  FillChar(Image^, SizeOf(TRobotTextImage), 0);
end;

procedure RobotSetProgress(Fraction: Single); stdcall;
var
  Panel: TfPanelLoad;
begin
  if Direct3DDevice <> nil then
    if ActiveLoadPanel <> nil then
    begin
      Panel := ActiveLoadPanel;
      Panel.SelectBackgroundStyle(3);
      Panel.RefreshBackgroundImages;
      Panel.SetShutterOpenFraction(0);
      Panel.SetProgress(Fraction);
      Panel.Show;
      TMessageLoopGI(RegisteredScreens[CurrentScreenId]).SetCursorActive(False);
      TMessageLoopGI(RegisteredScreens[CurrentScreenId]).InvalidateViewport;
      TMessageLoopGI(RegisteredScreens[CurrentScreenId]).Present;
      Panel.Hide;
    end;
end;

function RobotGetMusicVolume: Single; stdcall;
begin
  Result := MusicVolumeScale;
end;

procedure RobotSetMusicVolume(Value: Single); stdcall;
var
  Buffer: TSoundBuffer;
begin
  MusicVolumeScale := Value;
  if SoundManager <> nil then
  begin
    Buffer := SoundManager.FirstBuffer;
    while Buffer <> nil do
    begin
      if Buffer.Streaming then
        Buffer.SetVolume(MusicVolume * MusicVolumeScale);
      Buffer := Buffer.Next;
    end;
  end;
end;

procedure RobotPlayMusic; stdcall;
begin
  if MusicEnabled and RobotMusic and not MusicManager.HasSelectedMusic then
  begin
    MusicManager.HasSelectedMusic;
    MusicManager.PlayCategory('Robot');
  end;
end;

procedure RobotReleaseTextures; stdcall;
begin
  ReleaseAllTextureSurfaces;
end;

type
  // One battle in robot_host.exe (checklists rh-ipc, rh-port): the host's callbacks arrive as
  // messages and run the game's own callback code above.
  TRobotHostSession = class
  private
    Link: TRobotHostLink;
    Sounds: array of TSoundBufferControl;
    Watched: array of Cardinal;
    WatchedCount: Integer;
    WindowHidden, Released: Boolean;
    FrameSent, PictureLogged: Boolean;
    LastFrameTick, LastHousekeeping: QWord;
    GotResult: Boolean;
    TextCount, FrameCount: Integer;
    function SoundById(Id: Cardinal): TSoundBufferControl;
    procedure Watch(Id: Cardinal);
    procedure Unwatch(Id: Cardinal);
    procedure Housekeeping;
    procedure SendTextImage(var Reader: TRobotMessageReader);
    procedure SendProgressFrame(Fraction: Single);
    procedure Handle(var Reader: TRobotMessageReader);
  public
    ResultCode: Integer;
    Failure: UnicodeString;
    function Run(const MapName, Language, StartText, WinText, LossText, TerronName: WideString): Boolean;
    destructor Destroy; override;
  end;

destructor TRobotHostSession.Destroy;
var
  I: Integer;
begin
  for I := 0 to High(Sounds) do
    if Sounds[I] <> nil then
      RobotFreeSound(Sounds[I]);
  Sounds := nil;
  Link.Free;
  inherited Destroy;
end;

function TRobotHostSession.SoundById(Id: Cardinal): TSoundBufferControl;
begin
  Result := nil;
  if Id < Cardinal(Length(Sounds)) then
    Result := Sounds[Id];
end;

procedure TRobotHostSession.Watch(Id: Cardinal);
var
  I: Integer;
begin
  for I := 0 to WatchedCount - 1 do
    if Watched[I] = Id then
      Exit;
  if WatchedCount = Length(Watched) then
    SetLength(Watched, WatchedCount * 2 + 16);
  Watched[WatchedCount] := Id;
  Inc(WatchedCount);
end;

procedure TRobotHostSession.Unwatch(Id: Cardinal);
var
  I: Integer;
begin
  for I := 0 to WatchedCount - 1 do
    if Watched[I] = Id then
    begin
      Watched[I] := Watched[WatchedCount - 1];
      Dec(WatchedCount);
      Exit;
    end;
end;

var
  LastBattleIdle: QWord = 0;

procedure CallBattleIdleHook;
begin
  if not Assigned(RobotBattleIdleHook) or (GetTickCount64 - LastBattleIdle < 50) then
    Exit;
  LastBattleIdle := GetTickCount64;
  RobotBattleIdleHook();
end;

// A test battle's hold (cheat battlehold): the game stays in the battle, as with a real one.
procedure RobotBattleWait(Ms: Integer);
var
  Deadline: QWord;
begin
  Deadline := GetTickCount64 + QWord(Ms);
  while GetTickCount64 < Deadline do
  begin
    Sleep(10);
    CallBattleIdleHook;
  end;
end;

procedure TRobotHostSession.Housekeeping;
var
  I: Integer;
  Sound: TSoundBufferControl;
  Writer: TRobotMessageWriter;
  Message: TGameMessage;
begin
  // The host answers the DLL's "is it playing" itself; the game tells it when a sound ends.
  I := 0;
  while I < WatchedCount do
  begin
    Sound := SoundById(Watched[I]);
    if (Sound = nil) or not Sound.IsPlaying then
    begin
      Writer.Start(rmSoundEnded);
      Writer.Card(Watched[I]);
      Link.Send(Writer);
      Watched[I] := Watched[WatchedCount - 1];
      Dec(WatchedCount);
    end
    else
      Inc(I);
  end;
  if SoundManager <> nil then
    SoundManager.UpdateFades;
  // The game window is covered or hidden: its input is not for the game.
  while PollGameMessage(Message) do
    ;
  CallBattleIdleHook;
end;

procedure TRobotHostSession.SendTextImage(var Reader: TRobotMessageReader);
var
  Text, Font: UnicodeString;
  Color: Cardinal;
  Width, Height, AlignX, AlignY, Wrap, OffsetX, OffsetY, Y: Integer;
  Clip: TRect;
  Image: TRobotTextImage;
  Writer: TRobotMessageWriter;
begin
  Text := Reader.Text;
  Font := Reader.Text;
  Color := Reader.Card;
  Width := Reader.Int;
  Height := Reader.Int;
  AlignX := Reader.Int;
  AlignY := Reader.Int;
  Wrap := Reader.Int;
  OffsetX := Reader.Int;
  OffsetY := Reader.Int;
  if Reader.Int <> 0 then
  begin
    Clip.Left := Reader.Int;
    Clip.Top := Reader.Int;
    Clip.Right := Reader.Int;
    Clip.Bottom := Reader.Int;
  end
  else
    Clip := Classes.Rect(0, 0, 1 shl 20, 1 shl 20);
  FillChar(Image, SizeOf(Image), 0);
  Inc(TextCount);
  try
    RobotRenderText(PWideChar(Text), PWideChar(Font), Color, Width, Height, AlignX, AlignY, Wrap, OffsetX, OffsetY, @Clip, @Image);
  except
    on E: Exception do
    begin
      LogGameMessage(gllWarning, 'robots', 'Battle text failed (' + Font + '): ' + UnicodeString(E.Message));
      RobotFreeText(@Image);
    end;
  end;
  Writer.Start(rmTextImage);
  if Image.Pixels = nil then
  begin
    Writer.Int(0);
    Writer.Int(0);
  end
  else
  begin
    Writer.Int(Image.Width);
    Writer.Int(Image.Height);
    for Y := 0 to Image.Height - 1 do
      Writer.Raw(PByte(Image.Pixels) + PtrInt(Y) * Image.Pitch, Image.Width * 4);
  end;
  RobotFreeText(@Image);
  Link.Send(Writer);
end;

// Where the loading screen's background picture lies on the screen. On a screen wider than
// the picture the rest still shows the screen the battle started from (the main menu): the
// host gets only the picture and puts black bars around it.
function LoadingPictureRect(ScreenWidth, ScreenHeight: Integer): TRect;
var
  Control: TObjectGI;
  Gi: TgiGI;
  Size: TPoint;
  Bounds: TRect;
begin
  Result := Classes.Rect(0, 0, ScreenWidth, ScreenHeight);
  if ActiveLoadPanel = nil then
    Exit;
  Control := ActiveLoadPanel.BackgroundImage;
  if not (Control is TImageGI) or (TImageGI(Control).GiImageControl = nil) then
    Exit;
  Gi := TImageGI(Control).GiImageControl;
  Size := Gi.GetContentSize;
  Bounds := Gi.HitTestBounds;
  if (Size.X <= 0) or (Size.Y <= 0) or (GameScreenWidth <= 0) or (GameScreenHeight <= 0) then
    Exit;
  case Gi.ImageKindX of
    ikxLeft: Bounds.Right := Bounds.Left + Size.X;
    ikxRight: Bounds.Left := Bounds.Right - Size.X;
    ikxCenter:
    begin
      Bounds.Left := (Bounds.Right - Bounds.Left) div 2 + Bounds.Left - Size.X div 2;
      Bounds.Right := Bounds.Left + Size.X;
    end;
  end;
  // Only the width: the picture (2048x910 at 2560x1440) is the cockpit's window, the cockpit
  // image below and the screen's top are part of the loading screen too.
  Bounds.Left := Int64(Bounds.Left) * ScreenWidth div GameScreenWidth;
  Bounds.Right := Int64(Bounds.Right) * ScreenWidth div GameScreenWidth;
  if Bounds.Left < 0 then Bounds.Left := 0;
  if Bounds.Right > ScreenWidth then Bounds.Right := ScreenWidth;
  if Bounds.Right - Bounds.Left >= 16 then
  begin
    Result.Left := Bounds.Left;
    Result.Right := Bounds.Right;
  end;
end;

procedure TRobotHostSession.SendProgressFrame(Fraction: Single);
var
  Buffer: TGraphBufGR;
  Writer: TRobotMessageWriter;
  Y: Integer;
  Now: QWord;
  Picture: TRect;
begin
  // The original drew the game's loading screen on the battle's own device; here the game
  // draws it as before and the host shows a copy until the battle starts.
  RobotSetProgress(Fraction);
  Writer.Start(rmProgressFrame);
  Now := GetTickCount64;
  Buffer := nil;
  try
    if (not FrameSent) or (Now - LastFrameTick >= 40) or (Fraction >= 0.999) then
    begin
      Buffer := TGraphBufGR.Create(False);
      Buffer.LoadFromScreen(0, True);
    end;
    if (Buffer = nil) or (Buffer.GetPixels = nil) then
    begin
      Writer.Int(0);
      Writer.Int(0);
    end
    else
    begin
      Picture := LoadingPictureRect(Buffer.Width, Buffer.Height);
      if not PictureLogged then
      begin
        LogGameMessage(gllInfo, 'robots', Format('Loading picture %d,%d-%d,%d of the %dx%d screen',
          [Picture.Left, Picture.Top, Picture.Right, Picture.Bottom, Buffer.Width, Buffer.Height]));
        PictureLogged := True;
      end;
      Writer.Int(Picture.Right - Picture.Left);
      Writer.Int(Picture.Bottom - Picture.Top);
      for Y := Picture.Top to Picture.Bottom - 1 do
        Writer.Raw(PByte(Buffer.GetPixels) + PtrInt(Y) * Buffer.PitchBytes + PtrInt(Picture.Left) * 4,
          (Picture.Right - Picture.Left) * 4);
      FrameSent := True;
      LastFrameTick := Now;
      Inc(FrameCount);
    end;
  finally
    Buffer.Free;
  end;
  Link.Send(Writer);
end;

procedure TRobotHostSession.Handle(var Reader: TRobotMessageReader);
var
  Id: Cardinal;
  Name: UnicodeString;
  Group, Looping: Integer;
  Value: Single;
begin
  case Reader.Kind of
    rmPlaySound:
    begin
      Name := Reader.Text;
      RobotPlaySound(PWideChar(Name));
    end;
    rmCreateSound:
    begin
      Id := Reader.Card;
      Name := Reader.Text;
      Group := Reader.Int;
      Looping := Reader.Int;
      if Id >= 1 shl 24 then
        raise ERobotLinkError.Create('robot host sound id out of range');
      if Id >= Cardinal(Length(Sounds)) then
        SetLength(Sounds, Id * 2 + 64);
      if Sounds[Id] <> nil then
        RobotFreeSound(Sounds[Id]);
      Sounds[Id] := RobotCreateSound(PWideChar(Name), Group, Looping);
    end;
    rmFreeSound:
    begin
      Id := Reader.Card;
      Unwatch(Id);
      if SoundById(Id) <> nil then
      begin
        RobotFreeSound(Sounds[Id]);
        Sounds[Id] := nil;
      end;
    end;
    rmStartSound:
    begin
      Id := Reader.Card;
      RobotStartSound(SoundById(Id));
      Watch(Id);
    end;
    rmSetSoundVolume:
    begin
      Id := Reader.Card;
      Value := Reader.Float;
      RobotSetSoundVolume(SoundById(Id), Value);
    end;
    rmSetSoundPan:
    begin
      Id := Reader.Card;
      Value := Reader.Float;
      RobotSetSoundPan(SoundById(Id), Value);
    end;
    rmRenderText:
      SendTextImage(Reader);
    rmSetProgress:
      SendProgressFrame(Reader.Float);
    rmPlayMusic:
      RobotPlayMusic;
    rmBegin:
      LogGameMessage(gllInfo, 'robots', Format('Battle loaded (%d loading frames sent)', [FrameCount]));
    rmSetMusicVolume:
      RobotSetMusicVolume(Reader.Float);
    rmShown:
      // The battle's window covers the game's: hide it (a visible one under the battle came
      // up on Alt+Tab with the loading screen in it).
      if not WindowHidden then
      begin
        SetGameWindowVisible(False);
        WindowHidden := True;
      end;
    rmResult:
    begin
      ResultCode := Reader.Int;
      RobotBattleStatistics.SignedTimeMs := Reader.Int;
      RobotBattleStatistics.RobotsBuilt := Reader.Int;
      RobotBattleStatistics.RobotsDestroyed := Reader.Int;
      RobotBattleStatistics.TurretsBuilt := Reader.Int;
      RobotBattleStatistics.TurretsDestroyed := Reader.Int;
      RobotBattleStatistics.BuildingsDestroyed := Reader.Int;
      GotResult := True;
    end;
    rmLog:
      LogGameMessage(gllInfo, 'robots', 'host: ' + Reader.Text);
    rmReleased:
      Released := True;
  else
    LogGameMessage(gllWarning, 'robots', Format('Unknown battle host message %d', [Reader.Kind]));
  end;
end;

function TRobotHostSession.Run(const MapName, Language, StartText, WinText, LossText, TerronName: WideString): Boolean;
var
  Writer: TRobotMessageWriter;
  Reader: TRobotMessageReader;
  Error: string;
  Received, Drained: Integer;
  Started: QWord;
  HostArguments: string;
begin
  Result := False;
  ResultCode := 1;
  HostArguments := '"--log=' + GameUserDirectory + 'robot_host.log"';
  if RobotTestPlay <> '' then
    HostArguments := HostArguments + ' --test-play=' + RobotTestPlay;
  Link := TRobotHostLink.Create;
  if not Link.Launch(RobotHostExecutable, RobotEngineDirectory, HostArguments, Error) then
  begin
    Failure := UnicodeString(Error);
    Exit;
  end;
  LogGameMessage(gllInfo, 'robots', Format('Battle host started (process %d)', [Link.ProcessId]));
  Writer.Start(rmStart);
  Writer.Text(MapName);
  Writer.Text(Language);
  Writer.Text(StartText);
  Writer.Text(WinText);
  Writer.Text(LossText);
  Writer.Text(TerronName);
  Writer.Card(Cardinal(GetGameWindowNativeHandle));
  Writer.Int(Ord(RobotSettings.ShowStencilShadows));
  Writer.Int(Ord(RobotSettings.ShowProjShadows));
  Writer.Int(Ord(RobotSettings.SelectEx));
  Writer.Int(Ord(RobotSettings.LandTexturesGloss));
  Writer.Int(Ord(RobotSettings.ObjTexturesGloss));
  Writer.Int(Ord(RobotSettings.SoftwareCursor));
  Writer.Int(RobotSettings.Sky);
  Writer.Int(RobotSettings.RobotShadow);
  Writer.Int(RobotSettings.ColorDepth);
  Writer.Int(RobotSettings.ScreenWidth);
  Writer.Int(RobotSettings.ScreenHeight);
  Writer.Int(RobotSettings.RefreshRate);
  Writer.Float(RobotSettings.Brightness);
  Writer.Float(RobotSettings.Contrast);
  Writer.Int(RobotSettings.FSAASamples);
  Writer.Int(RobotSettings.Anisotropy);
  Writer.Float(RobotSettings.MaxDistance);
  Writer.Int(Ord(RobotSettings.VSync));
  Writer.Float(MusicVolumeScale);
  if not Link.Send(Writer) then
  begin
    Failure := 'the battle host closed the connection';
    Link.Kill;
    Exit;
  end;
  try
    repeat
      Received := Link.Receive(5, Reader);
      Drained := 0;
      while Received = 1 do
      begin
        Handle(Reader);
        Inc(Drained);
        if GotResult or (Drained >= 64) then
          Break;
        Received := Link.Receive(0, Reader);
      end;
      if GetTickCount64 - LastHousekeeping >= 10 then
      begin
        Housekeeping;
        LastHousekeeping := GetTickCount64;
      end;
    until GotResult or (Received < 0);
  except
    on E: Exception do
    begin
      Failure := 'battle host link: ' + UnicodeString(E.Message);
      Link.Kill;
    end;
  end;
  if not GotResult then
  begin
    if Failure = '' then
    begin
      Link.WaitProcess(2000);
      Failure := UnicodeString(Format('the battle host ended without a result (exit code %d)', [Link.ProcessExitCode]));
    end;
    Link.Kill;
    if WindowHidden then
      SetGameWindowVisible(True);
    Exit;
  end;
  // The host leaves its fullscreen while its window still covers the screen (rmReleased);
  // until then this device is lost and cannot draw. Then the game draws its screen without
  // the loading panel, shows its window under the host's without the focus (taking it then
  // left the game minimized) and the host hands the focus over (rmReady).
  Writer.Start(rmClose);
  Link.Send(Writer);
  Started := GetTickCount64;
  try
    repeat
      Received := Link.Receive(10, Reader);
      if Received = 1 then
        Handle(Reader);
      Housekeeping;
    until Released or (Received < 0) or (GetTickCount64 - Started > 10000);
  except
    on E: Exception do
      LogGameMessage(gllWarning, 'robots', 'Battle host link after the battle: ' + UnicodeString(E.Message));
  end;
  if WindowHidden then
  begin
    if Released and (Direct3DDevice <> nil) and (CurrentScreenId <> screenNone)
      and (RegisteredScreens[CurrentScreenId] <> nil) then
      try
        TMessageLoopGI(RegisteredScreens[CurrentScreenId]).InvalidateViewport;
        TMessageLoopGI(RegisteredScreens[CurrentScreenId]).Present;
      except
        on E: Exception do
          LogGameMessage(gllWarning, 'robots', 'Redraw after the battle failed: ' + UnicodeString(E.Message));
      end;
    ShowGameWindowInactive;
  end;
  Writer.Start(rmReady);
  Link.Send(Writer);
  Started := GetTickCount64;
  while not Link.WaitProcess(10) do
  begin
    Housekeeping;
    if GetTickCount64 - Started > 10000 then
    begin
      LogGameMessage(gllWarning, 'robots', 'The battle host did not exit after the battle');
      Link.Kill;
      Break;
    end;
  end;
  // Once more after the host's window is gone, in case the system gave the focus elsewhere.
  if WindowHidden then
    SetGameWindowVisible(True);
  LogGameMessage(gllInfo, 'robots', Format('Battle host finished: %d texts, %d loading frames, exit code %d', [TextCount, FrameCount, Link.ProcessExitCode]));
  Result := True;
end;

function FRunMap(const MapName, StartText, WinText, LossText, TerronName: WideString): Integer;
var
  SavedDirectory: AnsiString;
  SavedSoundVolume, SavedMusicVolume: Single;
  Failed: Boolean;
  FailureReport: TGameExceptionReport;
  PendingFailure: EGameDiagnosticException;
  CursorState: TCursorStateGI;
  Memory: TMemoryStatusEx;
  Session: TRobotHostSession;
  Language: WideString;
begin
  // Without a battle engine (no robot_host.exe, or an autotest), battles end at once as
  // victories, or as a test result.
  if (RobotInterface = nil) and ((RobotTestResult in [2..4]) or not RobotHostAvailable) then
  begin
    FillChar(RobotBattleStatistics, SizeOf(RobotBattleStatistics), 0);
    if RobotTestResult in [2..4] then
    begin
      // The engine negates the time of a won battle.
      RobotBattleStatistics.SignedTimeMs := 95000;
      if RobotTestResult = 3 then
        RobotBattleStatistics.SignedTimeMs := -95000;
      RobotBattleStatistics.RobotsBuilt := 7;
      RobotBattleStatistics.RobotsDestroyed := 5;
      RobotBattleStatistics.TurretsBuilt := 2;
      RobotBattleStatistics.TurretsDestroyed := 3;
      if RobotTestHoldMs > 0 then
        RobotBattleWait(RobotTestHoldMs);
      LogGameMessage(gllInfo, 'robots', Format('Test battle on %s ends with %d', [AnsiString(MapName), RobotTestResult]));
      Exit(RobotTestResult);
    end;
    Exit(3);
  end;
  FailureReport := nil;
  try
    if MusicEnabled and MusicManager.HasSelectedMusic then
      MusicManager.RequestFadeOut;
    LogGameMessage(gllInfo, 'robots', 'Preparing planetary battle: ' + MapName);
    SavedDirectory := GetCurrentDir;
    LooseFileRoot := SavedDirectory + '\';
    try
      TMessageLoopGI(RegisteredScreens[CurrentScreenId]).CaptureCursorState(@CursorState);
      if InstallConfig.CountParams('RobotPath') > 0 then
      begin
        SetCurrentDir(NativeGamePath(AnsiString(InstallConfig.GetParam('RobotPath'))));
        GetCurrentDir;
      end;
      RobotSetProgress(0);
      Memory.Length := SizeOf(Memory);
      QueryGameMemory(Memory);
      if MemorySnapshotActive or (Galaxy <> nil) or ((Int64(Memory.AvailPhys) shr 30) <= 0) then
        GlobalCache.TrimToBudget(0);
      Result := 1;
      SavedSoundVolume := SoundVolume;
      SavedMusicVolume := MusicVolume;
      SoundVolume := RobotSoundVolume;
      MusicVolume := RobotMusicVolume;
      RobotSettings.Brightness := RobotBrightness / 2 + 0.5;
      RobotSettings.Contrast := RobotContrast / 2 + 0.5;
      RobotSettings.ColorDepth := 32;
      if Direct3DPresentParameters.Windowed then
      begin
        if AlternateViewportEnabled then
        begin
          RobotSettings.ScreenWidth := PresentationWidth;
          RobotSettings.ScreenHeight := PresentationHeight;
        end
        else
        begin
          RobotSettings.ScreenWidth := GameScreenWidth;
          RobotSettings.ScreenHeight := GameScreenHeight;
        end;
        RobotSettings.RefreshRate := 0;
      end
      else
      begin
        if RobotDisplayModes[SelectedRobotDisplayMode].Width = 0 then
        begin
          if AlternateViewportEnabled then
          begin
            RobotSettings.ScreenWidth := PresentationWidth;
            RobotSettings.ScreenHeight := PresentationHeight;
          end
          else
          begin
            RobotSettings.ScreenWidth := GameScreenWidth;
            RobotSettings.ScreenHeight := GameScreenHeight;
          end;
          RobotSettings.RefreshRate := GameDisplayModes[SelectedGameDisplayMode].RefreshRate;
        end
        else
        begin
          RobotSettings.ScreenWidth := RobotDisplayModes[SelectedRobotDisplayMode].Width;
          RobotSettings.ScreenHeight := RobotDisplayModes[SelectedRobotDisplayMode].Height;
          RobotSettings.RefreshRate := RobotDisplayModes[SelectedRobotDisplayMode].RefreshRate;
        end;
      end;
      RobotSettings.VSync := RobotVSync;
      RobotSettings.FSAASamples := RobotFSAASamples;
      RobotSettings.Anisotropy := RobotAnisotropy;
      RobotSettings.MaxDistance := RobotMaxDistance / 100;
      RobotBattleStatistics.SignedTimeMs := 0;
      RobotBattleStatistics.RobotsBuilt := 0;
      RobotBattleStatistics.RobotsDestroyed := 0;
      RobotBattleStatistics.TurretsBuilt := 0;
      RobotBattleStatistics.TurretsDestroyed := 0;
      RobotBattleStatistics.BuildingsDestroyed := 0;
      RobotSettings.Direct3D := Pointer(Direct3D);
      RobotSettings.Device := Pointer(Direct3DDevice);
      LogGameMessage(gllInfo, 'robots', 'Starting planetary battle');
      RobotBattleActive := True;
      Failed := False;
      try
        if RobotInterface <> nil then
        begin
          if LanguageDataConfig.GetBlock('RobotsMap').CountParams('CfgOverride') > 0 then
            Result :=
                RobotInterface.Run(
                    HInstance,
                    MainWindowHandle,
                    PWideChar(MapName),
                    @RobotSettings,
                    PWideChar(LanguageDataConfig.GetBlock('RobotsMap').GetParam('CfgOverride')),
                    PWideChar(StartText),
                    PWideChar(WinText),
                    PWideChar(LossText),
                    PWideChar(TerronName),
                    @RobotBattleStatistics
                )
          else
            Result :=
                RobotInterface.Run(
                    HInstance,
                    MainWindowHandle,
                    PWideChar(MapName),
                    @RobotSettings,
                    PWideChar(LanguageInstallConfig.GetParam('Lang')),
                    PWideChar(StartText),
                    PWideChar(WinText),
                    PWideChar(LossText),
                    PWideChar(TerronName),
                    @RobotBattleStatistics
                );
        end
        else
        begin
          // Co-op (checklist rh-port): MatrixGame.dll is 32-bit and owns its window and
          // Direct3D device, so it runs in robot_host.exe. A failed host is no failure of the
          // game (checklist rh-crash): the original raised here and asked whether to go on
          // with possibly damaged data; now the callers offer the battle again.
          if LanguageDataConfig.GetBlock('RobotsMap').CountParams('CfgOverride') > 0 then
            Language := LanguageDataConfig.GetBlock('RobotsMap').GetParam('CfgOverride')
          else
            Language := LanguageInstallConfig.GetParam('Lang');
          RobotBattleFailure := '';
          Session := TRobotHostSession.Create;
          try
            if Session.Run(MapName, Language, StartText, WinText, LossText, TerronName) then
              Result := Session.ResultCode
            else
            begin
              RobotBattleFailure := Session.Failure;
              LogGameMessage(gllWarning, 'robots', 'Planetary battle host failed: ' + Session.Failure);
              FillChar(RobotBattleStatistics, SizeOf(RobotBattleStatistics), 0);
              Result := RobotBattleFailed;
            end;
          finally
            Session.Free;
          end;
        end;
      except
        on E: Exception do
        begin
          FailureReport := CaptureGameException('Running planetary battle');
          LogGameException(FailureReport, 'robots');
          Failed := True;
        end;
      end;
      if Result >= 100 then
      begin
        Dec(Result, 100);
        if Result >= 1 then
          LogGameMessage(gllWarning, 'robots', 'Planetary battle engine reported an error during shutdown');
        if Result = 0 then
          Failed := True;
      end;
      RobotBattleActive := False;
      LogGameMessage(gllInfo, 'robots', 'Planetary battle finished with result ' + IntToStr(Result));
      GR_DXReset;
      SetGameWindowTitle('Rangers');
      ApplyGammaRamp(DisplayBrightness, DisplayContrast);
      SoundVolume := SavedSoundVolume;
      MusicVolume := SavedMusicVolume;
      MusicVolumeScale := 1;
      if (Result = 0) and not Failed then
      begin
        ExitScreenLoop := True;
        RequestedScreenId := screenNone;
        TMessageLoopGI(RegisteredScreens[CurrentScreenId]).RequestClose(1);
        Result := 0;
        Exit;
      end;
      TMessageLoopGI(RegisteredScreens[CurrentScreenId]).RestoreCursorState(@CursorState);
      if ShowSystemMouse then
        while ShowGameCursor(True) < 0 do
      else
        while ShowGameCursor(False) >= 0 do
          ;
      TMessageLoopGI(RegisteredScreens[CurrentScreenId]).InvalidateViewport;
    finally
      SetCurrentDir(NativeGamePath(SavedDirectory));
      LooseFileRoot := '';
    end;
    if MusicEnabled and MusicManager.HasSelectedMusic then
      MusicManager.RequestFadeOut;
    if Failed then
    begin
      if FailureReport = nil then
        raise EGameDiagnosticException.Create('The planetary battle engine reported a failure during shutdown');
      PendingFailure := EGameDiagnosticException.Create(FailureReport);
      FailureReport := nil;
      raise PendingFailure;
    end;
  finally
    FailureReport.Free;
  end;
end;

function FRun(const MapName, StartText, WinText, LossText, TerronName: WideString): Integer;
begin
  if (RobotTestMap <> '') and (RobotTestMap <> MapName) then
  begin
    LogGameMessage(gllInfo, 'robots', 'Test aid: ' + MapName + ' played on ' + RobotTestMap);
    Result := FRunMap(RobotTestMap, StartText, WinText, LossText, TerronName);
  end
  else
    Result := FRunMap(MapName, StartText, WinText, LossText, TerronName);
end;

end.
