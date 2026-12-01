unit RobotHostLink;

{$I GameOptions.inc}

// Co-op (checklists rh-ipc, rh-port): the link between the game and robot_host.exe, the
// 32-bit process that runs MatrixGame.dll (planetary battles). The game listens on a
// loopback port, starts the host with that port and a token, and both sides exchange framed
// messages: u32 size (kind byte + payload), u8 kind, payload. Integers and floats are
// little-endian, text is u32 length + UTF-16 units. The host forwards the DLL's 16 callbacks
// (sounds, music, text, loading progress) and its result; the game answers with its own
// sound, font and loading-screen code, as the original game did in process.
// Message layouts: robot_host/robot_host.c (the other side) and docs/coop/RESEARCH.md.

interface

uses
  CoopSocket,
  SysUtils;

const
  RobotLinkVersion = 2;

  // Host -> game.
  rmHello = 1;            // u32 version, u32 token
  rmPlaySound = 2;        // text name
  rmCreateSound = 3;      // u32 id, text name, i32 group, i32 looping
  rmFreeSound = 4;        // u32 id
  rmStartSound = 5;       // u32 id
  rmSetSoundVolume = 6;   // u32 id, f32
  rmSetSoundPan = 7;      // u32 id, f32
  rmRenderText = 8;       // text, font, u32 color, i32 width, height, alignX, alignY, wrap, offX, offY, i32 hasClip, 4 x i32 clip; answer rmTextImage
  rmSetProgress = 9;      // f32 fraction; answer rmProgressFrame
  rmPlayMusic = 10;
  rmBegin = 11;           // the DLL's ReleaseTextures: loading is over, the battle begins
  rmSetMusicVolume = 12;  // f32
  rmShown = 13;           // the host's window is visible over the game's
  rmResult = 14;          // i32 result, 6 x i32 statistics
  rmLog = 15;             // text
  rmReleased = 16;        // after rmClose: the host has left its fullscreen, its window still covers

  // Game -> host.
  rmStart = 101;          // see TRobotHostStart
  rmTextImage = 102;      // i32 width, height, width * height * 4 bytes ARGB
  rmSoundEnded = 103;     // u32 id
  rmProgressFrame = 104;  // i32 width, height (0 = no new frame), width * height * 4 bytes XRGB
  rmClose = 105;          // after rmResult: leave the fullscreen (answer rmReleased)
  rmReady = 106;          // the game's window is under the host's: hand it the focus and exit

type
  TRobotMessageWriter = record
    Data: TBytes;
    Size: Integer;
    procedure Start(Kind: Byte);
    procedure Int(Value: LongInt);
    procedure Card(Value: Cardinal);
    procedure Float(Value: Single);
    procedure Text(const Value: UnicodeString);
    procedure Raw(Source: Pointer; Count: Integer);
  private
    procedure Reserve(Count: Integer);
  end;

  TRobotMessageReader = record
    Data: TBytes;
    Position: Integer;
    Kind: Byte;
    function Int: LongInt;
    function Card: Cardinal;
    function Float: Single;
    function Text: UnicodeString;
    function Remaining: Integer;
    function RawPointer(Count: Integer): Pointer;
  end;

  ERobotLinkError = class(Exception);

  TRobotHostLink = class
  private
    FSocket: TCoopSocket;
    FProcess: THandle;
    FProcessId: Cardinal;
  public
    constructor Create;
    destructor Destroy; override;
    // Starts ExePath in WorkDir (more arguments in ExtraArgs) and waits for its hello; False
    // with Error when it fails.
    function Launch(const ExePath, WorkDir, ExtraArgs: UnicodeString; out Error: string): Boolean;
    function Send(var Writer: TRobotMessageWriter): Boolean;
    // 1 a message read, 0 none within TimeoutMs, -1 the connection is gone.
    function Receive(TimeoutMs: Integer; out Reader: TRobotMessageReader): Integer;
    function ProcessRunning: Boolean;
    function WaitProcess(TimeoutMs: Cardinal): Boolean;
    function ProcessExitCode: Integer;
    procedure Kill;
    procedure CloseConnection;
    property ProcessId: Cardinal read FProcessId;
  end;

// Whether this platform can start the battle host at all.
function RobotHostSupported: Boolean;

implementation

{$IFDEF MSWINDOWS}
uses
  Windows;

function AllowSetForegroundWindow(ProcessId: DWORD): BOOL; stdcall; external 'user32.dll';
{$ENDIF}

function RobotHostSupported: Boolean;
begin
{$IFDEF MSWINDOWS}
  Result := CoopSocketsAvailable;
{$ELSE}
  Result := False;
{$ENDIF}
end;

{ TRobotMessageWriter }

procedure TRobotMessageWriter.Reserve(Count: Integer);
var
  Needed: Integer;
begin
  Needed := Size + Count;
  if Needed > Length(Data) then
  begin
    if Needed < 256 then
      Needed := 256;
    if Needed < Length(Data) * 2 then
      Needed := Length(Data) * 2;
    SetLength(Data, Needed);
  end;
end;

procedure TRobotMessageWriter.Start(Kind: Byte);
begin
  Size := 0;
  Reserve(5);
  Size := 5;
  Data[4] := Kind;
end;

procedure TRobotMessageWriter.Raw(Source: Pointer; Count: Integer);
begin
  if Count <= 0 then
    Exit;
  Reserve(Count);
  Move(Source^, Data[Size], Count);
  Inc(Size, Count);
end;

procedure TRobotMessageWriter.Int(Value: LongInt);
begin
  Value := NtoLE(Value);
  Raw(@Value, 4);
end;

procedure TRobotMessageWriter.Card(Value: Cardinal);
begin
  Value := NtoLE(Value);
  Raw(@Value, 4);
end;

procedure TRobotMessageWriter.Float(Value: Single);
begin
  Raw(@Value, 4);
end;

procedure TRobotMessageWriter.Text(const Value: UnicodeString);
begin
  Card(Length(Value));
  if Value <> '' then
    Raw(@Value[1], Length(Value) * SizeOf(WideChar));
end;

{ TRobotMessageReader }

function TRobotMessageReader.Remaining: Integer;
begin
  Result := Length(Data) - Position;
end;

function TRobotMessageReader.RawPointer(Count: Integer): Pointer;
begin
  if (Count < 0) or (Remaining < Count) then
    raise ERobotLinkError.CreateFmt('robot host message %d is too short', [Kind]);
  if Count = 0 then
    Exit(nil);
  Result := @Data[Position];
  Inc(Position, Count);
end;

function TRobotMessageReader.Int: LongInt;
begin
  Move(RawPointer(4)^, Result, 4);
  Result := LEtoN(Result);
end;

function TRobotMessageReader.Card: Cardinal;
begin
  Move(RawPointer(4)^, Result, 4);
  Result := LEtoN(Result);
end;

function TRobotMessageReader.Float: Single;
begin
  Move(RawPointer(4)^, Result, 4);
end;

function TRobotMessageReader.Text: UnicodeString;
var
  Count: Cardinal;
begin
  Count := Card;
  if Count > Cardinal(Remaining div 2) then
    raise ERobotLinkError.CreateFmt('robot host message %d has a broken text', [Kind]);
  SetLength(Result, Count);
  if Count > 0 then
    Move(RawPointer(Count * 2)^, Result[1], Count * 2);
end;

{ TRobotHostLink }

constructor TRobotHostLink.Create;
begin
  inherited Create;
  FSocket := CoopNoSocket;
  FProcess := 0;
end;

destructor TRobotHostLink.Destroy;
begin
  CloseConnection;
{$IFDEF MSWINDOWS}
  if FProcess <> 0 then
    CloseHandle(FProcess);
{$ENDIF}
  FProcess := 0;
  inherited Destroy;
end;

procedure TRobotHostLink.CloseConnection;
begin
  if FSocket <> CoopNoSocket then
    CoopCloseSocket(FSocket);
  FSocket := CoopNoSocket;
end;

function TRobotHostLink.Launch(const ExePath, WorkDir, ExtraArgs: UnicodeString; out Error: string): Boolean;
{$IFDEF MSWINDOWS}
var
  Listener: TCoopSocket;
  Port: Word;
  Token: Cardinal;
  CommandLine: UnicodeString;
  Startup: TStartupInfoW;
  Info: TProcessInformation;
  Started: QWord;
  Address: string;
  Reader: TRobotMessageReader;
  Ready: Integer;
begin
  Result := False;
  Error := '';
  Listener := CoopListenLoopback(Port, Error);
  if Listener = CoopNoSocket then
    Exit;
  try
    Randomize;
    Token := Cardinal(Random($7FFFFFFF)) xor Cardinal(GetTickCount64);
    CommandLine := '"' + ExePath + '" --connect=' + UnicodeString(IntToStr(Port)) + ' --token='
        + UnicodeString(IntToStr(Token)) + ' --parent=' + UnicodeString(IntToStr(GetCurrentProcessId));
    if ExtraArgs <> '' then
      CommandLine := CommandLine + ' ' + ExtraArgs;
    FillChar(Startup, SizeOf(Startup), 0);
    Startup.cb := SizeOf(Startup);
    FillChar(Info, SizeOf(Info), 0);
    UniqueString(CommandLine);
    if not CreateProcessW(PWideChar(ExePath), PWideChar(CommandLine), nil, nil, False, 0, nil,
        PWideChar(WorkDir), Startup, Info) then
    begin
      Error := Format('cannot start %s: error %d', [AnsiString(ExePath), GetLastError]);
      Exit;
    end;
    CloseHandle(Info.hThread);
    FProcess := Info.hProcess;
    FProcessId := Info.dwProcessId;
    // The host's battle window must take the keyboard from the game.
    AllowSetForegroundWindow(FProcessId);
    Started := GetTickCount64;
    repeat
      Ready := CoopWaitReadable(Listener, 50);
      if Ready > 0 then
        Break;
      if (Ready < 0) or not ProcessRunning or (GetTickCount64 - Started > 20000) then
      begin
        if ProcessRunning then
          Error := 'the battle host did not connect'
        else
          Error := Format('the battle host exited with code %d before connecting', [ProcessExitCode]);
        Kill;
        Exit;
      end;
    until False;
    FSocket := CoopAccept(Listener, Address);
    if FSocket = CoopNoSocket then
    begin
      Error := 'accepting the battle host failed';
      Kill;
      Exit;
    end;
    if (Receive(20000, Reader) <> 1) or (Reader.Kind <> rmHello) then
    begin
      Error := 'the battle host sent no hello';
      Kill;
      Exit;
    end;
    if Reader.Card <> RobotLinkVersion then
    begin
      Error := 'the battle host speaks another protocol version';
      Kill;
      Exit;
    end;
    if Reader.Card <> Token then
    begin
      Error := 'the battle host sent a wrong token';
      Kill;
      Exit;
    end;
    Result := True;
  finally
    CoopCloseSocket(Listener);
  end;
end;
{$ELSE}
begin
  Error := 'planetary battles need Windows';
  Result := False;
end;
{$ENDIF}

function TRobotHostLink.Send(var Writer: TRobotMessageWriter): Boolean;
var
  Length32: Cardinal;
begin
  if FSocket = CoopNoSocket then
    Exit(False);
  Length32 := NtoLE(Cardinal(Writer.Size - 4));
  Move(Length32, Writer.Data[0], 4);
  Result := CoopSendAll(FSocket, @Writer.Data[0], Writer.Size);
  if not Result then
    CloseConnection;
end;

function TRobotHostLink.Receive(TimeoutMs: Integer; out Reader: TRobotMessageReader): Integer;
var
  Header: packed record
    Size: Cardinal;
    Kind: Byte;
  end;
  Size: Cardinal;
begin
  Reader.Data := nil;
  Reader.Position := 0;
  Reader.Kind := 0;
  if FSocket = CoopNoSocket then
    Exit(-1);
  Result := CoopWaitReadable(FSocket, TimeoutMs);
  if Result <= 0 then
  begin
    if Result < 0 then
      CloseConnection;
    Exit;
  end;
  if not CoopReceiveAll(FSocket, @Header, 5) then
  begin
    CloseConnection;
    Exit(-1);
  end;
  Size := LEtoN(Header.Size);
  if (Size < 1) or (Size > 64 * 1024 * 1024) then
  begin
    CloseConnection;
    Exit(-1);
  end;
  Reader.Kind := Header.Kind;
  SetLength(Reader.Data, Size - 1);
  if (Size > 1) and not CoopReceiveAll(FSocket, @Reader.Data[0], Size - 1) then
  begin
    CloseConnection;
    Exit(-1);
  end;
  Result := 1;
end;

function TRobotHostLink.ProcessRunning: Boolean;
begin
{$IFDEF MSWINDOWS}
  Result := (FProcess <> 0) and (WaitForSingleObject(FProcess, 0) = WAIT_TIMEOUT);
{$ELSE}
  Result := False;
{$ENDIF}
end;

function TRobotHostLink.WaitProcess(TimeoutMs: Cardinal): Boolean;
begin
{$IFDEF MSWINDOWS}
  Result := (FProcess = 0) or (WaitForSingleObject(FProcess, TimeoutMs) <> WAIT_TIMEOUT);
{$ELSE}
  Result := True;
{$ENDIF}
end;

function TRobotHostLink.ProcessExitCode: Integer;
{$IFDEF MSWINDOWS}
var
  Code: DWORD;
{$ENDIF}
begin
  Result := -1;
{$IFDEF MSWINDOWS}
  if (FProcess <> 0) and GetExitCodeProcess(FProcess, Code) then
    Result := Integer(Code);
{$ENDIF}
end;

procedure TRobotHostLink.Kill;
begin
  CloseConnection;
{$IFDEF MSWINDOWS}
  if ProcessRunning then
  begin
    TerminateProcess(FProcess, 99);
    WaitForSingleObject(FProcess, 3000);
  end;
{$ENDIF}
end;

end.
