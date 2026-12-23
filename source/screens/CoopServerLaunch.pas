unit CoopServerLaunch;

{$I GameOptions.inc}

// Checklist p8-launch: the lobby's "Create game" starts the server itself. The server is this same
// game in a second process (--coop-server, no window, no sound), with its own profile folder
// (<user dir>\CoopServer: its log, settings and autosaves apart from the player's); the player's
// game then joins it on this computer as a guest, and is its administrator (a loopback guest,
// p8-admin). The server gets the player's CFG.TXT (mods, game options) and newgame.txt (the galaxy
// of the last New Game screen), and --coop-owner=<pid>: a server started this way ends by itself
// once it has had no guest for CoopOwnedIdleSeconds, so a player whose game crashed can come back
// to it and an abandoned one does not stay. Its manual saves (/save) go to the player's Save
// folder (--coop-save-dir), where the lobby's "Load game" finds them. The process id goes to
// CoopServer\server.pid, so the next lobby knows a server of this computer is still running.

interface

const
  // A started server's guests have left: it waits this long for them (a crashed game restarted).
  CoopOwnedIdleSeconds = 300;

var
  // This game started the server it plays on (the lobby): leaving the game asks about the server.
  CoopOwnServer: Boolean = False;
  // Arguments of this game's command line that a server it starts gets too (the tests'
  // --coop-owner-idle).
  CoopServerExtraArgs: UnicodeString = '';

// Whether this platform can start a server process (Windows); elsewhere the lobby hosts in process.
function CoopCanLaunchServer: Boolean;
function CoopServerDirectory: WideString;
// A server this computer's lobby started is still running.
function CoopOwnServerRunning: Boolean;
// Its administrator key (p8-admin), made at its start and kept in its pid file, so that this
// computer's game is its administrator, a game restarted after a crash too; '' if none runs.
function CoopOwnServerKey: UnicodeString;
// Ends it (the lobby's question, or its room left before a game was made); with GraceMs, the
// server has that long to end by itself first (its administrator's /stop).
procedure CoopStopOwnServer(GraceMs: Cardinal = 0);
// The co-op port is free on this computer (no other host or server listens there).
function CoopServerPortFree(out Error: UnicodeString): Boolean;
// Starts the server: a new campaign of Players rangers, or SaveFile's game; TimerSeconds the turn
// timer (0 none).
function CoopLaunchServer(Players, TimerSeconds: Integer; const SaveFile: UnicodeString;
    out Error: UnicodeString): Boolean;

implementation

uses
  SysUtils,
  Classes,
{$IFDEF MSWINDOWS}
  Windows,
{$ENDIF}
  CoopNet,
  CoopSocket,
  GameDiagnostics,
  GameSystem,
  GR_Main;

{$IFDEF MSWINDOWS}
const
  PROCESS_QUERY_LIMITED_INFORMATION = $1000;

function QueryFullProcessImageNameW(Process: THandle; Flags: DWORD; Name: PWideChar; Size: PDWORD): BOOL; stdcall;
    external 'kernel32.dll' name 'QueryFullProcessImageNameW';
{$ENDIF}

function CoopCanLaunchServer: Boolean;
begin
{$IFDEF MSWINDOWS}
  Result := True;
{$ELSE}
  Result := False;
{$ENDIF}
end;

function CoopServerDirectory: WideString;
begin
  Result := GetGameUserDirectory + 'CoopServer\';
end;

function PidFile: WideString;
begin
  Result := CoopServerDirectory + 'server.pid';
end;

function ReadServerLine(Index: Integer): string;
var
  Lines: TStringList;
begin
  Result := '';
  if not FileExists(NativeGamePath(PidFile)) then
    Exit;
  Lines := TStringList.Create;
  try
    try
      Lines.LoadFromFile(NativeGamePath(PidFile));
      if Lines.Count > Index then
        Result := Trim(Lines[Index]);
    except
      Result := '';
    end;
  finally
    Lines.Free;
  end;
end;

function ReadServerPid: Cardinal;
var
  Lines: TStringList;
begin
  Result := 0;
  if not FileExists(NativeGamePath(PidFile)) then
    Exit;
  Lines := TStringList.Create;
  try
    try
      Lines.LoadFromFile(NativeGamePath(PidFile));
      if Lines.Count > 0 then
        Result := StrToIntDef(Trim(Lines[0]), 0);
    except
      Result := 0;
    end;
  finally
    Lines.Free;
  end;
end;

{$IFDEF MSWINDOWS}
// The process Pid, if it is this game's executable and still running (a pid can be reused).
function OpenServerProcess(Pid: Cardinal; Access: DWORD): THandle;
var
  Name: array[0..1023] of WideChar;
  Size, Code: DWORD;
begin
  Result := 0;
  if Pid = 0 then
    Exit;
  Result := OpenProcess(Access or PROCESS_QUERY_LIMITED_INFORMATION, False, Pid);
  if Result = 0 then
    Exit;
  Size := Length(Name);
  if not GetExitCodeProcess(Result, Code) or (Code <> STILL_ACTIVE)
      or not QueryFullProcessImageNameW(Result, 0, @Name[0], @Size)
      or not SameText(UTF8Encode(WideString(Name)), UTF8Encode(UTF8Decode(GameArgument(0)))) then
  begin
    CloseHandle(Result);
    Result := 0;
  end;
end;
{$ENDIF}

function CoopOwnServerRunning: Boolean;
{$IFDEF MSWINDOWS}
var
  Process: THandle;
begin
  Process := OpenServerProcess(ReadServerPid, 0);
  Result := Process <> 0;
  if Result then
    CloseHandle(Process);
end;
{$ELSE}
begin
  Result := False;
end;
{$ENDIF}

function CoopOwnServerKey: UnicodeString;
begin
  if CoopOwnServerRunning then
    Result := UnicodeString(ReadServerLine(1))
  else
    Result := '';
end;

procedure CoopStopOwnServer(GraceMs: Cardinal);
{$IFDEF MSWINDOWS}
var
  Process: THandle;
  Pid: Cardinal;
begin
  Pid := ReadServerPid;
  Process := OpenServerProcess(Pid, PROCESS_TERMINATE or SYNCHRONIZE);
  if Process = 0 then
    Exit;
  if (GraceMs > 0) and (WaitForSingleObject(Process, GraceMs) = WAIT_OBJECT_0) then
    LogGameMessage(gllInfo, 'net', Format('The server this computer started (process %d) has ended', [Pid]))
  else
  begin
    LogGameMessage(gllInfo, 'net', Format('The server this computer started (process %d) is stopped', [Pid]));
    TerminateProcess(Process, 1);
    WaitForSingleObject(Process, 5000);
  end;
  CloseHandle(Process);
  SysUtils.DeleteFile(NativeGamePath(PidFile));
end;
{$ELSE}
begin
end;
{$ENDIF}

function CoopServerPortFree(out Error: UnicodeString): Boolean;
var
  Listener: TCoopSocket;
  Text: string;
begin
  Error := '';
  Listener := CoopListen(CoopDefaultPort, Text);
  Result := Listener <> CoopNoSocket;
  if Result then
    CoopCloseSocket(Listener)
  else
    Error := UnicodeString(Text);
end;

// Copies the player's file to the server's folder; a missing one is left out (the server makes
// its own from the game's defaults).
procedure CopyToServer(const Name: WideString);
var
  Source: TFileStream;
  Target: TFileStream;
begin
  if not FileExists(NativeGamePath(GetGameUserDirectory + Name)) then
    Exit;
  Source := TFileStream.Create(NativeGamePath(GetGameUserDirectory + Name), fmOpenRead or fmShareDenyNone);
  try
    Target := TFileStream.Create(NativeGamePath(CoopServerDirectory + Name), fmCreate);
    try
      Target.CopyFrom(Source, 0);
    finally
      Target.Free;
    end;
  finally
    Source.Free;
  end;
end;

function Quoted(const Text: UnicodeString): UnicodeString;
begin
  Result := '"' + Text + '"';
end;

function CoopLaunchServer(Players, TimerSeconds: Integer; const SaveFile: UnicodeString;
    out Error: UnicodeString): Boolean;
{$IFDEF MSWINDOWS}
var
  Exe, CommandLine, Directory: UnicodeString;
  Startup: TStartupInfoW;
  Info: TProcessInformation;
  Lines: TStringList;
  Key: string;
begin
  Result := False;
  Error := '';
  Randomize;
  Key := Format('%.8x%.8x', [Cardinal(Random($7FFFFFFF)) xor Cardinal(GetTickCount64), Cardinal(Random($7FFFFFFF))]);
  try
    ForceDirectories(NativeGamePath(CoopServerDirectory));
    CopyToServer('CFG.TXT');
    CopyToServer('newgame.txt');
  except
    on E: Exception do
    begin
      Error := UnicodeString(E.Message);
      Exit;
    end;
  end;
  Exe := UTF8Decode(GameArgument(0));
  Directory := GameCurrentDirectory;
  CommandLine := Quoted(Exe) + ' ' + Quoted('--game-dir=' + Directory) + ' '
      + Quoted('--user-dir=' + ExcludeTrailingPathDelimiter(CoopServerDirectory)) + ' '
      + '--language=' + UnicodeString(SelectedLanguage) + ' --coop-server'
      + ' --coop-owner=' + UnicodeString(IntToStr(GetCurrentProcessId))
      + ' --coop-turn-timer=' + UnicodeString(IntToStr(TimerSeconds))
      + ' --coop-admin-key=' + UnicodeString(Key)
      + ' ' + Quoted('--coop-save-dir=' + GetGameUserDirectory + 'Save');
  if CoopServerExtraArgs <> '' then
    CommandLine := CommandLine + CoopServerExtraArgs;
  if SaveFile <> '' then
    CommandLine := CommandLine + ' ' + Quoted('--load=' + SaveFile)
  else
    CommandLine := CommandLine + ' --coop-players=' + UnicodeString(IntToStr(Players));
  FillChar(Startup, SizeOf(Startup), 0);
  Startup.cb := SizeOf(Startup);
  FillChar(Info, SizeOf(Info), 0);
  UniqueString(CommandLine);
  LogGameMessage(gllInfo, 'net', 'Starting the server: '
      + UnicodeStringReplace(CommandLine, UnicodeString(Key), '<key>', []));
  if not CreateProcessW(PWideChar(Exe), PWideChar(CommandLine), nil, nil, False, 0, nil,
      PWideChar(Directory), Startup, Info) then
  begin
    Error := UnicodeString(Format('error %d', [GetLastError]));
    LogGameMessage(gllError, 'net', 'Cannot start the server: ' + Error);
    Exit;
  end;
  CloseHandle(Info.hThread);
  CloseHandle(Info.hProcess);
  Lines := TStringList.Create;
  try
    Lines.Add(IntToStr(Info.dwProcessId));
    Lines.Add(Key);
    try
      Lines.SaveToFile(NativeGamePath(PidFile));
    except
      on E: Exception do
        LogGameMessage(gllWarning, 'net', 'Cannot write ' + PidFile + ': ' + UnicodeString(E.Message));
    end;
  finally
    Lines.Free;
  end;
  LogGameMessage(gllInfo, 'net', Format('The server runs as process %d', [Info.dwProcessId]));
  CoopOwnServer := True;
  Result := True;
end;
{$ELSE}
begin
  Error := 'not supported on this platform';
  Result := False;
end;
{$ENDIF}

end.
