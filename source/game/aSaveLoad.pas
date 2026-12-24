unit aSaveLoad;

{$I GameOptions.inc}

interface

uses
  GameSystem,
  EC_Buf,
  EC_Thread,
  GI_MessageLoop,
  Classes,
  SyncObjs;

type

  TSaver = class;

  TSaver = class(TThreadEC)
    FileName: WideString;
    SaveTurn: Integer;
    HeaderBuffer: TBufEC;
    PreviewBuffer: TBufEC;
    SecondaryPreviewBuffer: TBufEC;
    GameStateBuffer: TBufEC;
    FilmBuffer: TBufEC;
    procedure Execute; override;
    procedure QueueSave(
        AFileName: WideString;
        ATurn: Integer;
        Header: TBufEC;
        Preview: TBufEC;
        SecondaryPreview: TBufEC;
        GameState: TBufEC;
        Films: TBufEC
    );
  end;

var

  MemorySnapshotBuffer: TBufEC = nil;

  SaveLoadLock: TCriticalSection = nil;

  SaveWriter: TSaver = nil;

  // p12-seamless: a network client replaces its galaxy each day (StepRetiredGalaxy).
  CoopRetireGalaxies: Boolean = False;

  MemorySnapshotXorSeed: Integer;

  // Private in-memory object token, not a serialized save field.
  MemorySnapshotGalaxyToken: PtrUInt;

function SaveGameToFile(FileName: WideString; Description: WideString): Boolean;

// Co-op (checklist p3-snapshot): the parts of a save of the current game, as SaveGameToFile
// makes them: header, previews, game state, films. The screen saved is
// SaveManagerReturnScreenId. Previews are left empty unless WithPreviews (they come from the
// graphs CaptureSavePreview made). The caller owns the buffers.
procedure CaptureSaveParts(
    const Description: WideString;
    WithPreviews: Boolean;
    out Header, Preview, SecondaryPreview, GameState, Films: TBufEC
);

// Co-op (checklist p3-snapshot): the bytes of a save file made of the parts (compressed and
// checked as on disk); the parts are changed in place. Seed masks the game state; the file
// writer takes a random one, the network a fixed one, so as not to touch the game's Random.
function ComposeSaveImage(Header, Preview, SecondaryPreview, GameState, Films: TBufEC; Seed: Integer): TBufEC;

// p13-delta: a save's bytes with the game state as it is, neither packed nor masked, and no films: the
// history of films stays as it is at the loading. ComposeImageHead makes the part before the state.
function ComposeImageHead(Header, Preview, SecondaryPreview: TBufEC): TBufEC;
procedure AddRawState(Image, GameState: TBufEC);

procedure LoadGameFromSaveBuffer(Buffer: TBufEC);

function LoadGameFromFile(FileName: WideString): Boolean;

// Co-op (checklist p3-snapshot): loads the game from the bytes of a save file in memory, as
// LoadGameFromFile does from disk. SourceName only names it in the log.
function LoadGameFromSaveImage(Image: TBufEC; const SourceName: WideString): Boolean;

// p12-seamless: the next day of a network game, loaded in parts while the film of the day before plays.
// PrepareSaveAhead unpacks the save on a thread; StepSaveAhead then loads its stars, for about BudgetMs at a
// time, on the UI thread; LoadGameFromSaveImage takes what is ready and loads the rest. Image stays the
// caller's and must not go before DropSaveAhead or the loading.
procedure PrepareSaveAhead(Image: TBufEC);
procedure StepSaveAhead(BudgetMs: Double);
procedure DropSaveAhead;
// Once for each day ahead, when its stars are there: the images of the star StarId that are not in memory
// yet (a ship that has just come), for the cache's own thread. nil if there is nothing to load.
function TakeAheadImages(StarId, ShipId: Cardinal; Owner: TObjectGI): TList;
// Image is the one being prepared.
function IsSaveAhead(Image: TBufEC): Boolean;

// The galaxy that LoadGameFromSaveImage replaced (CoopRetireGalaxies) goes in parts too.
procedure StepRetiredGalaxy(BudgetMs: Double);
procedure FinishRetiredGalaxy;

procedure SaveGameToMemorySnapshot;

procedure RestoreGameFromMemorySnapshot;

procedure InitializeSaveWriter;

procedure FinalizeSaveWriter(RaiseOnFailure: Boolean = True);

implementation

uses
  aPlanet,
  GameEvents,
  GameDiagnostics,
  aMyFunction,
  aGalaxyStruct,
  aKling,
  Types,
  SysUtils,
  EC_File,
  EC_Str,
  EC_BlockPar,
  aGalaxy,
  aConst,
  aPlayer,
  CoopLoadMarks,
  GR_Main,
  Globals,
  GlobalsV,
  fSaveManager,
  fShip2,
  fStarMap,
  fFilmFile,
  GI_Main,
  GI_MessageBox,
  EC_Struct,
  aShip,
  aRuins,
  fGov,
  fEquipmentShop,
  fCount2,
  fRating2,
  fJournal,
  fSelectFace,
  fScaner,
  fGalaxy2,
  fGameMenu,
  fRewards,
  fChameleon,
  fTalk,
  ab_MainForm,
  fLoad,
  fGameLoad,
  fHangar,
  fPlanet,
  fPlanetNO,
  fPlanetQuest,
  fGoodsShop2,
  fRuinsTalk,
  fInfo,
  fJump;

procedure TSaver.Execute;
var
  F: TFileEC;
  Image: TBufEC;
  I, Seed: Integer;
  StartedAt: QWord;
  SourceName, TargetName, NewName, OldName, Prefix, AutoName, TurnName, QuickName, TempName: WideString;
begin
  SaveLoadLock.Enter;
  try
    StartedAt := GetTickCount64;
    AutoName := SaveManagerScreen.GetAutoSavePath;
    TurnName := SaveManagerScreen.GetTurnSavePath;
    QuickName := SaveManagerScreen.GetQuickSavePath(1);
    CreateDir(NativeGamePath(GetGameUserDirectory + 'Save'));
    F := nil;
    Image := nil;
    try
      F := TFileEC.Create;
      TempName := GetGameUserDirectory + 'Save\save.tmp';
      if FileExists(NativeGamePath(TempName)) then
        SysUtils.DeleteFile(NativeGamePath(TempName));
      F.SetFileName(TempName);
      F.CreateNew;
      Seed := RandomIntRange(0, 2000000000);
      Image := ComposeSaveImage(HeaderBuffer, PreviewBuffer, SecondaryPreviewBuffer, GameStateBuffer, FilmBuffer, Seed);
      Image.SaveToFile(F);
      FreeAndNil(Image);
      F.ReleaseHandle;
      SourceName := TempName;
      TargetName := FileName;
      if (FileName = QuickName) and (QuickSaveExtraSlots > 0) then
      begin
        Prefix := TrimWideString(ExtractFileDirW(QuickName)) + '\' + TrimWideString(ExtractFileNameNoExtW(QuickName));
        NewName := Prefix + IntToWideString(QuickSaveExtraSlots + 1) + '.sav';
        for I := QuickSaveExtraSlots downto 1 do
        begin
          if I > 1 then
            OldName := Prefix + IntToWideString(I) + '.sav'
          else
            OldName := QuickName;
          if FileExists(NativeGamePath(NewName)) then
            SysUtils.DeleteFile(NativeGamePath(NewName));
          RenameFile(NativeGamePath(OldName), NativeGamePath(NewName));
          NewName := OldName;
        end;
      end;
      if FileExists(NativeGamePath(TargetName)) then
        SysUtils.DeleteFile(NativeGamePath(TargetName));
      if not RenameFile(NativeGamePath(SourceName), NativeGamePath(TargetName)) then
        RaiseLastOSError;
      LogGameMessage(
          gllInfo,
          'save',
          'Saved "'
              + ExtractFileName(NativeGamePath(FileName))
              + '"; turn='
              + IntToStr(SaveTurn)
              + '; elapsed='
              + IntToStr(GetTickCount64 - StartedAt)
              + ' ms'
      );
    except
      on E: Exception do
      begin
        LogCurrentGameException('save', 'Writing save "' + ExtractFileName(NativeGamePath(FileName)) + '"; turn=' + IntToStr(SaveTurn));
        if FileName = AutoName then
          Galaxy.ShowLocalizedWarning('Warning.AutoSaveFailed');
        if FileName = TurnName then
          Galaxy.ShowLocalizedWarning('Warning.TurnSaveFailed');
        if FileName = QuickName then
          Galaxy.ShowLocalizedWarning('Warning.QuickSaveFailed');
      end;
    end;
    if Image <> nil then
      Image.Free;
    if F <> nil then
      F.Free;
    if FileExists(NativeGamePath(TempName)) then
      SysUtils.DeleteFile(NativeGamePath(TempName));
    if HeaderBuffer <> nil then
      HeaderBuffer.Free;
    HeaderBuffer := nil;
    if PreviewBuffer <> nil then
      PreviewBuffer.Free;
    PreviewBuffer := nil;
    if SecondaryPreviewBuffer <> nil then
      SecondaryPreviewBuffer.Free;
    SecondaryPreviewBuffer := nil;
    if GameStateBuffer <> nil then
      GameStateBuffer.Free;
    GameStateBuffer := nil;
    if FilmBuffer <> nil then
      FilmBuffer.Free;
    FilmBuffer := nil;
  finally
    SaveLoadLock.Leave;
  end;
end;

procedure TSaver.QueueSave(AFileName: WideString; ATurn: Integer; Header, Preview, SecondaryPreview, GameState, Films: TBufEC);
begin
  if IsRunning then
    WaitForIdle(INFINITE);
  FileName := AFileName;
  // Capture the serialized turn before the simulation resumes on another thread.
  SaveTurn := ATurn;
  HeaderBuffer := Header;
  PreviewBuffer := Preview;
  SecondaryPreviewBuffer := SecondaryPreview;
  GameStateBuffer := GameState;
  FilmBuffer := Films;
  Start;
end;

// The save header's pilot name: the active human's, or every human's name of a co-op game.
function CoopSaveRangerNames: WideString;
var
  I: Integer;
begin
  Result := GetPlayer.Name;
  if (Galaxy = nil) or (Galaxy.HumanPlayers.Count < 2) then
    Exit;
  Result := '';
  for I := 0 to Galaxy.HumanPlayers.Count - 1 do
  begin
    if I > 0 then
      Result := Result + ', ';
    Result := Result + TPlayer(Galaxy.HumanPlayers[I]).Name;
  end;
end;

procedure CaptureSaveParts(
    const Description: WideString;
    WithPreviews: Boolean;
    out Header, Preview, SecondaryPreview, GameState, Films: TBufEC
);
var
  FilmEntry: TBufEC;
  Size, I, Count: Integer;
  Message: TMessagePlayer;
  Entry: TPlayerHoldUnit;
begin
  Header := nil;
  Preview := nil;
  SecondaryPreview := nil;
  GameState := nil;
  Films := nil;
  FilmEntry := nil;
  try
    Header := TBufEC.Create;
    Header.AddWideStringZ('RSG');
    Header.AddWideStringZ('v' + IntToStr(CurrentSaveVersion));
    Header.AddWideStringZ(Description);
    Header.AddWideStringZ(IntToStr(Galaxy.CurrentTurn));
    Header.AddWideStringZ(IntToStr(GetPlayer.Money));
    // Co-op (checklist p9-continue): a game of several humans names them all, so the save list
    // shows whose game it is (the field is shown, never read back).
    Header.AddWideStringZ(CoopSaveRangerNames);
    if GetPlayer.OwnerId = oiPirate then
      Header.AddWideStringZ(OwnerInfo[oiPirate].InternalName + OwnerInfo[RaceToOwner(GetPlayer.PilotRace)].InternalName)
    else
      Header.AddWideStringZ(OwnerInfo[GetPlayer.OwnerId].InternalName);
    Header.AddWideStringZ('EZ');
    Preview := TBufEC.Create;
    if WithPreviews and (SavePreviewGraph <> nil) then
      SavePreviewGraph.SaveToBuffer(Preview);
    SecondaryPreview := TBufEC.Create;
    if WithPreviews and (SecondarySavePreviewGraph <> nil) then
      SecondarySavePreviewGraph.SaveToBuffer(SecondaryPreview);
    GameState := TBufEC.Create;
    GameState.AddIntegerValue(Ord(SaveManagerReturnScreenId));
    GameState.AddIntegerValue(StarMapScreen.GetMapCenter.X);
    GameState.AddIntegerValue(StarMapScreen.GetMapCenter.Y);
    GameState.AddBoolean(StarMapWeaponPanelOpen);
    GameState.AddAnsiChar(#0);
    GameState.AddBoolean(FilmCameraFollow);
    GameState.AddAnsiChar(#0);
    GameState.AddAnsiChar(#0);
    GameState.AddAnsiChar(#0);
    GameState.AddBoolean(False);
    GameState.AddBoolean(PlayerStarDayPrepared);
    GameState.AddDWord(ShownPlayerTips);
    GameState.AddIntegerValue(0);
    Count := CountPersistentPlayerMessages;
    GameState.AddIntegerValue(Count);
    Message := PlayerMessages.First;
    while Message <> nil do
    begin
      Message.SaveToBuffer(GameState);
      Message := Message.Next;
    end;
    PlayerHoldShip := GetPlayer;
    RefreshPlayerHoldView(False);
    Count := PlayerHoldEntries.Count;
    GameState.AddWideChar(WideChar(Count));
    for I := 0 to Count - 1 do
    begin
      Entry := PlayerHoldEntries[I];
      GameState.AddAnsiChar(AnsiChar(Entry.Kind));
      GameState.AddAnsiChar(AnsiChar(Entry.GoodsIndex));
      GameState.AddDWord(Entry.ItemId);
    end;
    Galaxy.SaveToBuffer(GameState);
    Films := TBufEC.Create;
    FilmEntry := TBufEC.Create;
    Count := FilmHistory.GetCount;
    Films.AddBytes(@Count, 4);
    for I := 0 to Count - 1 do
    begin
      FilmHistory.SaveEntryToBuffer(FilmHistory.GetEntry(I), FilmEntry);
      Size := FilmEntry.DataSize;
      Films.AddBytes(@Size, 4);
      if Size > 0 then
        Films.AddBytes(FilmEntry.Data, Size);
    end;
    FilmEntry.Free;
  except
    FilmEntry.Free;
    FreeAndNil(Header);
    FreeAndNil(Preview);
    FreeAndNil(SecondaryPreview);
    FreeAndNil(GameState);
    FreeAndNil(Films);
    raise;
  end;
end;

const
  // The seed of a state that is not masked (its size is negative too).
  RawSeed = Low(Integer);

function ComposeImageHead(Header, Preview, SecondaryPreview: TBufEC): TBufEC;
var
  Size: Integer;
begin
  Result := TBufEC.Create;
  try
    if Header.DataSize > 0 then
      Result.AddBytes(Header.Data, Header.DataSize);
    if Preview.DataSize > 0 then
      Preview.CompressZlibPayloadInPlace(False);
    Size := Preview.DataSize;
    Result.AddBytes(@Size, SizeOf(Size));
    if Size > 0 then
      Result.AddBytes(Preview.Data, Size);
    if SecondaryPreview.DataSize > 0 then
      SecondaryPreview.CompressZlibPayloadInPlace(False);
    Size := SecondaryPreview.DataSize;
    Result.AddBytes(@Size, SizeOf(Size));
    if Size > 0 then
      Result.AddBytes(SecondaryPreview.Data, Size);
  except
    Result.Free;
    raise;
  end;
end;

procedure AddRawState(Image, GameState: TBufEC);
var
  Size, Seed: Integer;
  Crc: Cardinal;
begin
  Crc := 0;
  Seed := RawSeed;
  Size := -GameState.DataSize;
  Image.AddBytes(@Crc, SizeOf(Crc));
  Image.AddBytes(@Seed, SizeOf(Seed));
  Image.AddBytes(@Size, SizeOf(Size));
  Image.AddBytes(GameState.Data, GameState.DataSize);
end;

function ComposeSaveImage(Header, Preview, SecondaryPreview, GameState, Films: TBufEC; Seed: Integer): TBufEC;
var
  Size: Integer;
  Crc: Cardinal;
begin
  Result := ComposeImageHead(Header, Preview, SecondaryPreview);
  try
    GameState.CompressZlibPayloadInPlace(False);
    Crc := GameState.ComputeCrc32;
    Result.AddBytes(@Crc, SizeOf(Crc));
    GameState.ApplyDatXorCipher(Seed);
    Result.AddBytes(@Seed, SizeOf(Seed));
    Size := GameState.DataSize;
    Result.AddBytes(@Size, SizeOf(Size));
    if Size > 0 then
      Result.AddBytes(GameState.Data, Size);
    Films.CompressZlibPayloadInPlace(False);
    if Films.DataSize > 0 then
      Result.AddBytes(Films.Data, Films.DataSize);
  except
    Result.Free;
    raise;
  end;
end;

function SaveGameToFile(FileName, Description: WideString): Boolean;
var
  Header, Preview, SecondaryPreview, GameState, Films: TBufEC;
  AutoName, TurnName, QuickName: WideString;
begin
  Result := False;
  if (Galaxy <> nil) and (GetPlayer <> nil) then
  begin
    AutoName := SaveManagerScreen.GetAutoSavePath;
    TurnName := SaveManagerScreen.GetTurnSavePath;
    QuickName := SaveManagerScreen.GetQuickSavePath(1);
    if FileName = AutoName then
      Description := SaveManagerScreen.BuildCurrentSaveDescription;
    try
      CaptureSaveParts(Description, True, Header, Preview, SecondaryPreview, GameState, Films);
      SaveWriter.QueueSave(FileName, Galaxy.CurrentTurn, Header, Preview, SecondaryPreview, GameState, Films);
      if Galaxy.CampaignFlag183 <> 0 then
      begin
        EditableSaveFileName := SaveManagerScreen.GetSaveConfigPath(FileName);
        if (UserSettingsConfig.CountParams('UnicodeDump') > 0)
            and ParseEnabledNameGI(TrimWideString(UserSettingsConfig.GetParamByPathOrMarker('UnicodeDump'))) then
          EditableSaveBlock.SaveTextFile(PWideChar(EditableSaveFileName), False, False)
        else
          EditableSaveBlock.SaveTextFile(PWideChar(EditableSaveFileName), True, False);
        EditableSaveBlock.Clear;
        Galaxy.CampaignFlag183 := 0;
      end;
      Result := True;
    except
      on E: Exception do
      begin
        LogCurrentGameException('save', 'Preparing save ' + ExtractFileName(NativeGamePath(FileName)));
        if FileName = AutoName then
          Galaxy.ShowLocalizedWarning('Warning.AutoSaveFailed');
        if FileName = TurnName then
          Galaxy.ShowLocalizedWarning('Warning.TurnSaveFailed');
        if FileName = QuickName then
          Galaxy.ShowLocalizedWarning('Warning.QuickSaveFailed');
      end;
    end;
    if Result = True then
      FreeSavePreviewBuffers;
  end;
end;

procedure LoadGameFromSaveBuffer(Buffer: TBufEC);
var
  I, Count: Integer;
  Entry: TPlayerHoldUnit;
  LoadingGalaxy: TGalaxy;
begin
  InitializePlayerHoldView;
  Count := Buffer.GetWord;
  for I := 0 to Count - 1 do
  begin
    Entry := TPlayerHoldUnit.Create;
    PlayerHoldEntries.Add(Entry);
    Entry.Kind := TPlayerHoldKind(Buffer.GetByte);
    Entry.GoodsIndex := Buffer.GetByte;
    Entry.ItemId := Buffer.GetUInt32;
  end;
  LoadingGalaxy := Galaxy;
  Galaxy := nil;
  LoadingGalaxy.LoadFromBuffer(Buffer);
  if ApplyEditableSaveOnLoad then
  begin
    Galaxy.ApplyEditableState;
    ApplyEditableSaveOnLoad := False;
    Galaxy.PrimeIntegrityChecksum(101);
  end;
  Galaxy.RunConfigOnLoadHandlers;
end;

// Reads a whole save file into memory; nil if it cannot be opened.
function ReadSaveFile(const FileName: WideString): TBufEC;
var
  F: TFileEC;
begin
  Result := nil;
  F := TFileEC.Create;
  try
    F.SetFileName(FileName);
    if not F.TryAcquireReadHandle(False) then
      Exit;
    Result := TBufEC.Create;
    try
      Result.SetSize(F.GetSize);
      if Result.DataSize > 0 then
        F.ReadBuffer(Result.Data, Result.DataSize);
    except
      if ExceptObject is Exception then
        AddGameExceptionContext(Exception(ExceptObject), 'Reading ' + ExtractFileName(NativeGamePath(FileName)));
      FreeAndNil(Result);
      raise;
    end;
  finally
    F.Free;
  end;
end;

// The galaxy's part of a save file, still packed; the version of the save.
function ReadPackedGalaxy(Image, PackedPart: TBufEC; const SourceName: WideString; out Seed: Integer; out Crc: Cardinal): Integer;
var
  Size: Integer;
begin
  Image.SetPosition(0);
  if Image.ReadWideString <> 'RSG' then
    raise EAbort.Create('Bad pre-signature of file' + SourceName);
  Result := ExtractDigitsToIntW(Image.ReadWideString);
  Image.ReadWideString;
  StrToInt(Image.ReadWideString);
  StrToInt(Image.ReadWideString);
  Image.ReadWideString;
  Image.ReadWideString;
  if Image.ReadWideString <> 'EZ' then
    raise EAbort.Create('Bad post-signature of file' + SourceName);
  Image.ReadBytes(@Size, SizeOf(Size));
  if Size > 0 then
    Image.SetPosition(Image.Position + Size);
  Image.ReadBytes(@Size, SizeOf(Size));
  if Size > 0 then
    Image.SetPosition(Image.Position + Size);
  Image.ReadBytes(@Crc, SizeOf(Crc));
  Image.ReadBytes(@Seed, SizeOf(Seed));
  Image.ReadBytes(@Size, SizeOf(Size));
  if (Size < 0) <> (Seed = RawSeed) then
    raise EAbort.Create('Bad size of the galaxy in ' + SourceName);
  Size := Abs(Size);
  if Size > 0 then
  begin
    PackedPart.SetSize(Size);
    try
      Image.ReadBytes(PackedPart.Data, Size);
    except
      if ExceptObject is Exception then
        AddGameExceptionContext(Exception(ExceptObject), 'Reading compressed galaxy from ' + SourceName);
      raise;
    end;
  end;
end;

procedure UnpackGalaxy(Buffer: TBufEC; Seed: Integer; Crc: Cardinal);
begin
  if Seed = RawSeed then
    Exit;
  Buffer.ApplyDatXorCipher(Seed);
  if Buffer.ComputeCrc32 <> Crc then
    raise EAbort.Create('Integrity check fail');
  Buffer.ExpandZlibPayloadInPlace;
end;

type
  TUnpackThread = class(TThread)
    Buffer: TBufEC;
    Seed: Integer;
    Crc: Cardinal;
    Failed: string;
  protected
    procedure Execute; override;
  end;

var
  AheadImage: TBufEC = nil;
  AheadImagePosition: Integer;
  AheadVersion: Integer;
  AheadThread: TUnpackThread = nil;
  AheadGalaxy: TGalaxy = nil;
  AheadImagesTaken: Boolean;
  RetiredGalaxy: TGalaxy = nil;

procedure TUnpackThread.Execute;
begin
  try
    UnpackGalaxy(Buffer, Seed, Crc);
  except
    on E: Exception do
      Failed := E.Message;
  end;
end;

function IsSaveAhead(Image: TBufEC): Boolean;
begin
  Result := (Image <> nil) and (Image = AheadImage);
end;

procedure DropSaveAhead;
begin
  if AheadImage = nil then
    Exit;
  AheadImage := nil;
  AheadThread.WaitFor;
  FreeAndNil(AheadThread.Buffer);
  FreeAndNil(AheadThread);
  // A galaxy whose references are still numbers cannot be destroyed. It is left in memory: a day that is
  // dropped while it loads is rare (the session ends during a film).
  if AheadGalaxy <> nil then
    LogGameMessage(gllInfo, 'save', 'A day loaded ahead was not needed');
  AheadGalaxy := nil;
end;

procedure PrepareSaveAhead(Image: TBufEC);
begin
  if IsSaveAhead(Image) then
    Exit;
  DropSaveAhead;
  AheadImagesTaken := False;
  AheadThread := TUnpackThread.Create(True);
  AheadThread.Buffer := TBufEC.Create;
  AheadImage := Image;
  try
    AheadVersion := ReadPackedGalaxy(Image, AheadThread.Buffer, 'the next day', AheadThread.Seed, AheadThread.Crc);
  except
    // The loading itself will say what is wrong.
    on E: Exception do
      AheadThread.Failed := E.Message;
  end;
  AheadImagePosition := Image.Position;
  AheadThread.Start;
end;

// To the beginning of the galaxy in the unpacked save, over what LoadSaveLocked and LoadGameFromSaveBuffer
// read before it.
procedure SkipToGalaxy(Buffer: TBufEC);
var
  I, Count: Integer;
  Message: TMessagePlayer;
begin
  Buffer.SetPosition(0);
  Buffer.GetInt32;
  Buffer.GetInt32;
  Buffer.GetInt32;
  for I := 1 to 8 do
    Buffer.GetByte;
  Buffer.GetUInt32;
  Buffer.GetInt32;
  Count := Buffer.GetInt32;
  for I := 0 to Count - 1 do
  begin
    Message := TMessagePlayer.Create;
    try
      Message.LoadFromBuffer(Buffer);
    finally
      Message.Free;
    end;
  end;
  Count := Buffer.GetWord;
  for I := 0 to Count - 1 do
  begin
    Buffer.GetByte;
    Buffer.GetByte;
    Buffer.GetUInt32;
  end;
end;

procedure StepSaveAhead(BudgetMs: Double);
var
  EndAt: Double;
  SavedGalaxy: TGalaxy;
  SavedPirates: TPlanet;
  SavedVersion: Integer;
  Buffer: TBufEC;
begin
  if (AheadImage = nil) or not AheadThread.Finished or (AheadThread.Failed <> '')
      or ((AheadGalaxy <> nil) and (AheadGalaxy.StarsToLoad = 0)) then
    Exit;
  EndAt := GamePreciseMs + BudgetMs;
  Buffer := AheadThread.Buffer;
  SavedGalaxy := Galaxy;
  SavedPirates := MainPiratePlanet;
  SavedVersion := LoadedSaveVersion;
  // As while a save loads: objects take no numbers of their own.
  Galaxy := nil;
  LoadedSaveVersion := AheadVersion;
  try
    try
      if AheadGalaxy = nil then
      begin
        CoopGalaxyAhead := True;
        try
          AheadGalaxy := TGalaxy.Create;
        finally
          CoopGalaxyAhead := False;
        end;
        SkipToGalaxy(Buffer);
        AheadGalaxy.LoadHead(Buffer);
      end
      else
      begin
        Buffer.SetPosition(AheadGalaxy.AheadPosition);
        MainPiratePlanet := TPlanet(AheadGalaxy.AheadPiratePlanet);
      end;
      while (AheadGalaxy.StarsToLoad > 0) and (GamePreciseMs < EndAt) do
        AheadGalaxy.LoadNextStar(Buffer);
      AheadGalaxy.AheadPosition := Buffer.Position;
      AheadGalaxy.AheadPiratePlanet := MainPiratePlanet;
    except
      on E: Exception do
      begin
        LogCurrentGameException('save', 'Loading a day ahead');
        AheadThread.Failed := E.Message;
        AheadGalaxy := nil;
      end;
    end;
  finally
    Galaxy := SavedGalaxy;
    MainPiratePlanet := SavedPirates;
    LoadedSaveVersion := SavedVersion;
  end;
end;

function TakeAheadImages(StarId, ShipId: Cardinal; Owner: TObjectGI): TList;
var
  SavedGalaxy: TGalaxy;
  I, J: Integer;
begin
  Result := nil;
  if AheadImagesTaken or (AheadGalaxy = nil) or (AheadGalaxy.StarsToLoad > 0) then
    Exit;
  AheadImagesTaken := True;
  SavedGalaxy := Galaxy;
  // Its black holes come later; they are the same every day.
  Galaxy := AheadGalaxy;
  try
    // The star the ranger is in on that day: another one after a jump (p13-arrival).
    for I := 0 to AheadGalaxy.Stars.Count - 1 do
      for J := 0 to TStar(AheadGalaxy.Stars[I]).Ships.Count - 1 do
        if TShip(TStar(AheadGalaxy.Stars[I]).Ships[J]).Id = ShipId then
          StarId := TStar(AheadGalaxy.Stars[I]).Id;
    for I := 0 to AheadGalaxy.Stars.Count - 1 do
      if TStar(AheadGalaxy.Stars[I]).Id = StarId then
      begin
        Result := TList.Create;
        TStar(AheadGalaxy.Stars[I]).QueueSpaceImageLoads(Result, Owner);
        // Half a second of a jump's arrival (p13-arrival).
        GlobalCache.QueueNamedLoadIfMissing(Result, 'GAI', TStar(AheadGalaxy.Stars[I]).GetBackgroundImagePath(J));
        if Result.Count = 0 then
          FreeAndNil(Result);
        Exit;
      end;
  finally
    Galaxy := SavedGalaxy;
  end;
end;

// LoadSaveLocked: the prepared parts instead of its own unpacking; False if the preparation failed.
function TakeSaveAhead(var Buffer: TBufEC; var Made: TGalaxy): Boolean;
begin
  AheadThread.WaitFor;
  Result := AheadThread.Failed = '';
  if not Result then
  begin
    LogGameMessage(gllWarning, 'save', 'A day prepared ahead: ' + AheadThread.Failed);
    DropSaveAhead;
    Exit;
  end;
  Buffer := AheadThread.Buffer;
  AheadThread.Buffer := nil;
  FreeAndNil(AheadThread);
  Made := AheadGalaxy;
  AheadGalaxy := nil;
  LoadedSaveVersion := AheadVersion;
  AheadImage.SetPosition(AheadImagePosition);
  AheadImage := nil;
  Buffer.SetPosition(0);
end;

procedure StepRetiredGalaxy(BudgetMs: Double);
var
  EndAt: Double;
  SavedGalaxy, Old: TGalaxy;
begin
  if RetiredGalaxy = nil then
    Exit;
  EndAt := GamePreciseMs + BudgetMs;
  Old := RetiredGalaxy;
  SavedGalaxy := Galaxy;
  Galaxy := Old;
  try
    repeat
      if not Old.DestroyPart then
      begin
        RetiredGalaxy := nil;
        Old.Free;
        Exit;
      end;
    until GamePreciseMs >= EndAt;
  finally
    Galaxy := SavedGalaxy;
  end;
end;

procedure FinishRetiredGalaxy;
begin
  while RetiredGalaxy <> nil do
    StepRetiredGalaxy(1000);
end;

// LoadGameFromFile and LoadGameFromSaveImage, with SaveLoadLock held: loads the save in
// Image, or, when Image is nil, reads it from FileName first.
function LoadSaveLocked(const FileName: WideString; Image: TBufEC): Boolean;
var
  OwnImage: TBufEC;
  MadeAhead: TGalaxy;
  Buffer, Films: TBufEC;
  Center: TPoint;
  Size, I, Count, Seed: Integer;
  Crc: Cardinal;
  Message: TMessagePlayer;
  StartedAt: QWord;
  SourceName: WideString;
begin
  Result := False;
  StartedAt := GetTickCount64;
  OwnImage := nil;
  Buffer := nil;
  if Image <> nil then
    SourceName := FileName
  else
    SourceName := ExtractFileName(NativeGamePath(FileName));
  try
    if MemorySnapshotBuffer <> nil then
      MemorySnapshotBuffer.Free;
    MemorySnapshotBuffer := nil;
    MemorySnapshotActive := False;
    CoopLoadMark('');
    FinishRetiredGalaxy;
    if (Galaxy <> nil) and not Galaxy.Destroying then
      if CoopRetireGalaxies then
      begin
        Galaxy.Retire;
        RetiredGalaxy := Galaxy;
      end
      else
        Galaxy.Free;
    Galaxy := nil;
    CoopLoadMark('free');
    if Image = nil then
    begin
      OwnImage := ReadSaveFile(FileName);
      if OwnImage = nil then
        raise EAbort.Create('Cannot open file ' + FileName);
      Image := OwnImage;
    end;
    MadeAhead := nil;
    if not IsSaveAhead(Image) or not TakeSaveAhead(Buffer, MadeAhead) then
    begin
      DropSaveAhead;
      Buffer := TBufEC.Create;
      LoadedSaveVersion := ReadPackedGalaxy(Image, Buffer, SourceName, Seed, Crc);
      UnpackGalaxy(Buffer, Seed, Crc);
    end;
    CoopLoadMark('unpack');
    ActiveLoadBuffer := Buffer;
    RequestedScreenId := TGameScreenId(Buffer.GetInt32);
    if MadeAhead <> nil then
    begin
      Galaxy := MadeAhead;
      Galaxy.ResetSharedState;
    end
    else
      Galaxy := TGalaxy.Create;
    Center.X := Buffer.GetInt32;
    Center.Y := Buffer.GetInt32;
    SpaceViewPosition := PointToPointF(Center);
    StarMapScreen.SetMapCenterManually(Center);
    StarMapWeaponPanelOpen := Buffer.GetBoolean;
    Buffer.GetByte;
    FilmCameraFollow := Buffer.GetBoolean;
    Buffer.GetByte;
    Buffer.GetByte;
    Buffer.GetByte;
    Buffer.GetBoolean;
    PlayerStarDayPrepared := Buffer.GetBoolean;
    ShownPlayerTips := Buffer.GetUInt32;
    Buffer.GetInt32;
    Count := Buffer.GetInt32;
    for I := 0 to Count - 1 do
    begin
      Message := CreatePersistentPlayerMessage;
      Message.LoadFromBuffer(Buffer);
    end;
    CoopLoadMark('create');
    LoadGameFromSaveBuffer(Buffer);
    CoopLoadMark('last');
    Films := nil;
    try
      Films := TBufEC.Create;
      Films.Clear;
      Size := Image.DataSize - Image.Position;
      if Size > 0 then
      begin
        Films.SetSize(Size);
        Image.ReadBytes(Films.Data, Size);
        Films.ExpandZlibPayloadInPlace;
        FilmHistory.Clear;
        Films.ReadBytes(@Count, 4);
        LoadingFilmCount := Count;
        LoadedFilmCount := 0;
        for I := 0 to Count - 1 do
        begin
          Films.ReadBytes(@Size, 4);
          if Size > 0 then
          begin
            Buffer.SetSize(Size);
            Films.ReadBytes(Buffer.Data, Size);
            Buffer.SetPosition(0);
            FilmHistory.LoadEntryFromBuffer(Buffer);
          end;
          Inc(LoadedFilmCount);
        end;
        LoadingFilmCount := -1;
      end;
    finally
      if Films <> nil then
        Films.Free;
    end;
    LoadingFilmCount := -1;
    PreviousFilmActivity := 0;
    Result := True;
    LogGameMessage(
        gllInfo,
        'save',
        'Loaded "'
            + SourceName
            + '"; turn='
            + IntToStr(Galaxy.CurrentTurn)
            + '; seed='
            + IntToStr(Integer(Galaxy.GenerationSeed))
            + '; save version='
            + IntToStr(LoadedSaveVersion)
            + '; elapsed='
            + IntToStr(GetTickCount64 - StartedAt)
            + ' ms'
    );
  except
    LogCurrentGameException('save', 'Loading save ' + SourceName);
    if MemorySnapshotBuffer <> nil then
      MemorySnapshotBuffer.Free;
    MemorySnapshotBuffer := nil;
    MemorySnapshotActive := False;
    if (Galaxy <> nil) and not Galaxy.Destroying then
    begin
      try
        Galaxy.Free;
      finally
        Galaxy := nil;
      end;
    end;
    if EditableSaveBlock <> nil then
      EditableSaveBlock.Clear;
  end;
  LoadingFilmCount := -1;
  ActiveLoadBuffer := nil;
  if Buffer <> nil then
    Buffer.Free;
  if OwnImage <> nil then
    OwnImage.Free;
end;

function LoadGameFromFile(FileName: WideString): Boolean;
begin
  LoadedSaveModSet := SelectedMods;
  SaveLoadLock.Enter;
  try
    Result := LoadSaveLocked(FileName, nil);
  finally
    SaveLoadLock.Leave;
  end;
end;

function LoadGameFromSaveImage(Image: TBufEC; const SourceName: WideString): Boolean;
begin
  LoadedSaveModSet := SelectedMods;
  SaveLoadLock.Enter;
  try
    Result := LoadSaveLocked(SourceName, Image);
  finally
    SaveLoadLock.Leave;
  end;
end;

procedure SaveGameToMemorySnapshot;
var
  I, Count: Integer;
  Message: TMessagePlayer;
  Entry: TPlayerHoldUnit;
  Loop: TMessageLoopGI;
begin
  MemorySnapshotBuffer := TBufEC.Create;
  Galaxy.ClearIntegrityStatus;
  if (CurrentScreenId <> screenPlanetQuest)
      and ((CurrentScreenId <> screenGovernment) or (GovernmentScreen.PendingTransition = 0))
      and ((CurrentScreenId <> screenStarMap) or (StarMapScreen.PlanetBattleState = 0)) then
    (RegisteredScreens[CurrentScreenId] as TMessageLoopGI).OnClose;
  for I := MessageLoopStack.Count - 1 downto 0 do
  begin
    Loop := MessageLoopStack[I];
    if Loop is TfShip2 then
      (Loop as TfShip2).ReturnSelectedHoldEntry;
  end;
  Galaxy.ClearIntegrityStatus;
  if (GetPlayer.IsOnPlanet and (GetPlayer.CurrentPlanet.OwnerId <> oiUninhabited))
      or (GetPlayer.IsDockedToShip and (GetPlayer.DockedTo is TRuins)) then
    RestoreTemporaryShopStock;
  Count := CountPersistentPlayerMessages;
  MemorySnapshotBuffer.AddIntegerValue(Count);
  Message := PlayerMessages.First;
  while Message <> nil do
  begin
    Message.SaveToBuffer(MemorySnapshotBuffer);
    Message := Message.Next;
  end;
  MemorySnapshotBuffer.AddDWord(ShownPlayerTips);
  PlayerHoldShip := GetPlayer;
  RefreshPlayerHoldView(False);
  Count := PlayerHoldEntries.Count;
  MemorySnapshotBuffer.AddWideChar(WideChar(Count));
  for I := 0 to Count - 1 do
  begin
    Entry := PlayerHoldEntries[I];
    MemorySnapshotBuffer.AddAnsiChar(AnsiChar(Entry.Kind));
    MemorySnapshotBuffer.AddAnsiChar(AnsiChar(Entry.GoodsIndex));
    MemorySnapshotBuffer.AddDWord(Entry.ItemId);
  end;
  Dec(Galaxy.SaveCount);
  Galaxy.SaveToBuffer(MemorySnapshotBuffer);
  if Galaxy.ContainsShipReference(TalkShip) then
    MemorySnapshotBuffer.AddDWord(TalkShip.Id)
  else
    MemorySnapshotBuffer.AddDWord(0);
  if Galaxy.ContainsPlanetReference(TalkPlanet) then
    MemorySnapshotBuffer.AddDWord(TalkPlanet.Id)
  else
    MemorySnapshotBuffer.AddDWord(0);
  if Galaxy.ContainsShipReference(ShipScreen.ShipToInspect) then
    MemorySnapshotBuffer.AddDWord(ShipScreen.ShipToInspect.Id)
  else
    MemorySnapshotBuffer.AddDWord(0);
  MemorySnapshotXorSeed := RandomIntRange(0, 2000000000);
  MemorySnapshotBuffer.ApplyDatXorCipher(MemorySnapshotXorSeed);
  GetPlayer.SetMoney(0);
  Galaxy.ObfuscateProtectedState;
  MemorySnapshotGalaxyToken := PtrUInt(Galaxy) + $17557455;
  Galaxy := nil;
  BlazerShip := nil;
  KellerShip := nil;
  TerronShip := nil;
  MemorySnapshotActive := True;
end;

procedure RestoreGameFromMemorySnapshot;
var
  ReopenScreen: Boolean;
  I, Count: Integer;
  Entry: TPlayerHoldUnit;
  Message: TMessagePlayer;
  Loop: TMessageLoopGI;
begin
  ReopenScreen := True;
  Galaxy := TGalaxy(MemorySnapshotGalaxyToken - $17557455);
  Galaxy.RestoreProtectedState;
  if DominatorSpawnPlanet <> nil then
  begin
    DominatorSpawnPlanet.Free;
    DominatorSpawnPlanet := nil;
  end;
  Galaxy.Free;
  MemorySnapshotBuffer.SetPosition(0);
  MemorySnapshotBuffer.ApplyDatXorCipher(MemorySnapshotXorSeed);
  MemorySnapshotActive := True;
  Galaxy := TGalaxy.Create;
  LoadedSaveVersion := CurrentSaveVersion;
  Count := MemorySnapshotBuffer.GetInt32;
  for I := 0 to Count - 1 do
  begin
    Message := CreatePersistentPlayerMessage;
    Message.LoadFromBuffer(MemorySnapshotBuffer);
  end;
  ShownPlayerTips := MemorySnapshotBuffer.GetUInt32;
  InitializePlayerHoldView;
  Count := MemorySnapshotBuffer.GetWord;
  for I := 0 to Count - 1 do
  begin
    Entry := TPlayerHoldUnit.Create;
    PlayerHoldEntries.Add(Entry);
    Entry.Kind := TPlayerHoldKind(MemorySnapshotBuffer.GetByte);
    Entry.GoodsIndex := MemorySnapshotBuffer.GetByte;
    Entry.ItemId := MemorySnapshotBuffer.GetUInt32;
  end;
  Galaxy.LoadFromBuffer(MemorySnapshotBuffer);
  Dec(Galaxy.LoadCount);
  TalkShip := TShip(Galaxy.IdToShip(MemorySnapshotBuffer.GetUInt32, True));
  TalkPlanet := TPlanet(Galaxy.IdToPlanet(MemorySnapshotBuffer.GetUInt32));
  ShipScreen.ShipToInspect := TShip(Galaxy.IdToShip(MemorySnapshotBuffer.GetUInt32, True));
  for I := MessageLoopStack.Count - 1 downto 0 do
  begin
    Loop := MessageLoopStack[I];
    if Loop is TMessageBoxGI then
      Loop.RequestClose(254)
    else if Loop is TfCount2 then
      Loop.RequestClose(254)
    else if (Loop is TfStarMap) and (StarMapScreen.PlanetBattleState <> 0) then
      ReopenScreen := False
    else if Loop is TfRating2 then
      Loop.RequestClose(1)
    else if Loop is TfJournal then
      Loop.RequestClose(1)
    else if Loop is TfSelectFace then
      Loop.RequestClose(254)
    else if Loop is TfScaner then
    begin
      RequestedScreenId := ScannerReturnScreenId;
      Loop.RequestClose(1);
      ReopenScreen := False;
    end
    else if (Loop is TfShip2) and not GetPlayer.InNormalSpace then
      Loop.RequestClose(1)
    else if (Loop is TfGalaxy2) and not GetPlayer.InNormalSpace then
      Loop.RequestClose(1)
    else if (Loop is TfShip2) and GetPlayer.InNormalSpace then
    begin
      RequestedScreenId := ShipReturnScreenId;
      Loop.RequestClose(1);
    end
    else if (Loop is TfGalaxy2) and GetPlayer.InNormalSpace then
    begin
      RequestedScreenId := GalaxyReturnScreenId;
      Loop.RequestClose(1);
    end
    else if Loop is TfGameMenu then
    begin
      RequestedScreenId := GameMenuReturnScreenId;
      Loop.RequestClose(1);
    end
    else if Loop is TfSaveManager then
    begin
      RequestedScreenId := SaveManagerReturnScreenId;
      Loop.RequestClose(1);
    end
    else if Loop is TfRewards then
      Loop.RequestClose(254)
    else if Loop is TfChameleon then
      Loop.RequestClose(254)
    else if Loop is TfTalk then
    begin
      RequestedScreenId := TalkReturnScreenId;
      if TalkScripted then
        RaiseWideMessage('gtalk AI');
      Loop.RequestClose(1);
    end
    else if Loop is TfAB then
    begin
      RequestedScreenId := screenMainMenu;
      Loop.RequestClose(1);
      ReopenScreen := False;
    end
    else if Loop is TfLoad then
    begin
      if GetPlayer.InNormalSpace then
      begin
        RequestedScreenId := screenStarMap;
        StarMapScreen.ResumeMode := smrOrders;
      end;
      PostLoadScreenId := RequestedScreenId;
      Loop.RequestClose(1);
    end
    else if Loop is TfGameLoad then
    begin
      Loop.RequestClose(1);
      ReopenScreen := False;
    end
    else if GetPlayer.InNormalSpace
        and ((Loop is TfHangar)
            or (Loop is TfPlanet)
            or (Loop is TfPlanetNO)
            or (Loop is TfGov)
            or (Loop is TfPlanetQuest)
            or (Loop is TfEquipmentShop)
            or (Loop is TfGoodsShop2)
            or (Loop is TfRuinsTalk)
            or (Loop is TfInfo)) then
    begin
      RequestedScreenId := screenStarMap;
      StarMapScreen.ResumeMode := smrOrders;
      if Loop is TfGoodsShop2 then
      begin
        Loop.RequestClose(2);
        TalkScreen.ModalTransition := tmtNone;
        GoodsShopScreen.ReopenRequested := False;
        StarMapScreen.RequestClose(1);
      end
      else
        Loop.RequestClose(1);
      ReopenScreen := False;
    end
    else if (GetPlayer.IsOnPlanet or GetPlayer.IsDockedToShip) and (Loop is TfStarMap) then
    begin
      Loop.RequestClose(1);
      if GetPlayer.IsOnPlanet and (GetPlayer.CurrentPlanet.OwnerId = oiUninhabited) then
        RequestedScreenId := screenPlanetNO
      else if GetPlayer.IsOnPlanet and (GetPlayer.CurrentPlanet.OwnerId <> oiUninhabited) then
        RequestedScreenId := screenPlanet
      else if GetPlayer.IsDockedToShip then
        RequestedScreenId := screenRuinsTalk;
    end
    else if GetPlayer.InHyperspace and (GetPlayer.Order = soJumpHole) and ((Loop is TfStarMap) or (Loop is TfAB)) then
    begin
      RequestedScreenId := screenMainMenu;
      Loop.RequestClose(1);
      ReopenScreen := False;
    end
    else if GetPlayer.InHyperspace and (GetPlayer.Order = soJump) and (Loop is TfStarMap) then
    begin
      RequestedScreenId := screenJump;
      Loop.RequestClose(1);
      ReopenScreen := False;
    end
    else if Loop is TfPlanetQuest then
      ReopenScreen := False
    else if (Loop is TfGov) and (GovernmentScreen.PendingTransition <> 0) then
      ReopenScreen := False
    else if Loop is TfJump then
      JumpScreen.RestoreOrdersOnArrival := True;
  end;
  if (GetPlayer.IsOnPlanet and (GetPlayer.CurrentPlanet.OwnerId <> oiUninhabited))
      or (GetPlayer.IsDockedToShip and (GetPlayer.DockedTo is TRuins)) then
    BuildTemporaryShopSlotGrid;
  if ReopenScreen then
    (RegisteredScreens[CurrentScreenId] as TMessageLoopGI).OnOpen;
  Galaxy.ClearIntegrityStatus;
  Galaxy.PrimeIntegrityChecksum(1);
  MemorySnapshotBuffer.Free;
  MemorySnapshotBuffer := nil;
  MemorySnapshotActive := False;
  Galaxy.RunConfigOnLoadHandlers;
end;

procedure InitializeSaveWriter;
begin
  SaveWriter := TSaver.Create('save');
end;

procedure FinalizeSaveWriter(RaiseOnFailure: Boolean);
begin
  if SaveWriter <> nil then
  begin
    // Finish even a queued save, then retain its diagnostics before destruction.
    WaitGameEvent(SaveWriter.IdleEvent, INFINITE);
    try
      try
        SaveWriter.CheckFailure;
      except
        on E: EWorkerFailure do
        begin
          if RaiseOnFailure then
            raise;
          // Fatal teardown must keep the primary error and finish cleanup.
          LogCurrentGameException('save', 'Save writer during cleanup');
        end;
      end;
    finally
      FreeAndNil(SaveWriter);
    end;
  end;
end;

end.
