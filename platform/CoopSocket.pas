unit CoopSocket;

{$I GameOptions.inc}

// Co-op (checklist p3-tcp): the few blocking TCP socket calls the network layer needs,
// IPv4 only (LAN play). Windows uses ws2_32; Unix uses libc (not tried yet: Linux and macOS
// builds were not run when this was written); other targets have no sockets and every call
// fails. All calls may be made from any thread; a socket closed from another thread makes a
// blocked call return with a failure.

interface

type
  TCoopSocket = PtrInt;

const
  CoopNoSocket = TCoopSocket(-1);

// False when the platform has no sockets or they could not be started.
function CoopSocketsAvailable: Boolean;

// A socket listening on Port of every local address; CoopNoSocket and Error on failure.
function CoopListen(Port: Word; out Error: string): TCoopSocket;

// Waits for the next connection; CoopNoSocket when the listener was closed or failed.
// Address is the peer's "a.b.c.d:port".
function CoopAccept(Listener: TCoopSocket; out Address: string): TCoopSocket;

// Connects to Host (a dotted IPv4 address, "localhost", or on Windows a host name).
function CoopConnect(const Host: string; Port: Word; out Error: string): TCoopSocket;

// Sends or receives exactly Size bytes; False when the connection failed or was closed.
function CoopSendAll(Socket: TCoopSocket; Data: Pointer; Size: Integer): Boolean;
function CoopReceiveAll(Socket: TCoopSocket; Data: Pointer; Size: Integer): Boolean;
// Receives what has come, up to Size bytes (blocks until something has); 0 or less when the
// connection failed or was closed.
function CoopReceiveSome(Socket: TCoopSocket; Data: Pointer; Size: Integer): Integer;

// Shuts the connection down both ways: blocked sends and receives on other threads fail.
procedure CoopShutdownSocket(Socket: TCoopSocket);

// Shuts the connection down and frees the socket.
procedure CoopCloseSocket(Socket: TCoopSocket);

// Address (network byte order) of a dotted IPv4 address or "localhost"; False otherwise.
function CoopParseIPv4(const Host: string; out Address: Cardinal): Boolean;

// A socket listening on 127.0.0.1 at a port the system picks (returned in Port): for helper
// processes on this computer (the planetary battle host, checklist rh-ipc).
function CoopListenLoopback(out Port: Word; out Error: string): TCoopSocket;

// Waits up to TimeoutMs for data (or a closed connection) on Socket: 1 ready, 0 timed out,
// -1 failed.
function CoopWaitReadable(Socket: TCoopSocket; TimeoutMs: Integer): Integer;

implementation

uses
  SysUtils;

const
  AF_INET = 2;
  SOCK_STREAM = 1;
  IPPROTO_TCP = 6;
  TCP_NODELAY = 1;
  SHUT_RDWR = 2;

type
  // sockaddr_in; BSD systems start with a length byte and a one-byte family.
  TSockAddrIn = packed record
{$IFDEF DARWIN}
    sin_len: Byte;
    sin_family: Byte;
{$ELSE}
    sin_family: Word;
{$ENDIF}
    sin_port: Word;      // network byte order
    sin_addr: Cardinal;  // network byte order
    sin_zero: array[0..7] of Byte;
  end;

{$IF Defined(MSWINDOWS)}

const
  SOL_SOCKET = $FFFF;
  SO_EXCLUSIVEADDRUSE = not Integer(4);
  NoFlags = 0;

type
  TAddrInfo = record
    ai_flags: Integer;
    ai_family: Integer;
    ai_socktype: Integer;
    ai_protocol: Integer;
    ai_addrlen: PtrUInt;
    ai_canonname: PAnsiChar;
    ai_addr: Pointer;
    ai_next: Pointer;
  end;
  PAddrInfo = ^TAddrInfo;

function WSAStartup(Version: Word; Data: Pointer): Integer; stdcall; external 'ws2_32.dll' name 'WSAStartup';
function WSAGetLastError: Integer; stdcall; external 'ws2_32.dll' name 'WSAGetLastError';
function sock_socket(Family, Kind, Protocol: Integer): TCoopSocket; stdcall; external 'ws2_32.dll' name 'socket';
function sock_bind(S: TCoopSocket; Addr: Pointer; Len: Integer): Integer; stdcall; external 'ws2_32.dll' name 'bind';
function sock_listen(S: TCoopSocket; Backlog: Integer): Integer; stdcall; external 'ws2_32.dll' name 'listen';
function sock_accept(S: TCoopSocket; Addr: Pointer; Len: PInteger): TCoopSocket; stdcall; external 'ws2_32.dll' name 'accept';
function sock_connect(S: TCoopSocket; Addr: Pointer; Len: Integer): Integer; stdcall; external 'ws2_32.dll' name 'connect';
function sock_send(S: TCoopSocket; Buf: Pointer; Len, Flags: Integer): Integer; stdcall; external 'ws2_32.dll' name 'send';
function sock_recv(S: TCoopSocket; Buf: Pointer; Len, Flags: Integer): Integer; stdcall; external 'ws2_32.dll' name 'recv';
function sock_shutdown(S: TCoopSocket; How: Integer): Integer; stdcall; external 'ws2_32.dll' name 'shutdown';
function sock_close(S: TCoopSocket): Integer; stdcall; external 'ws2_32.dll' name 'closesocket';
function sock_setsockopt(S: TCoopSocket; Level, Name: Integer; Value: Pointer; Len: Integer): Integer; stdcall; external 'ws2_32.dll' name 'setsockopt';
function getaddrinfo(Node, Service: PAnsiChar; Hints: Pointer; Res: Pointer): Integer; stdcall; external 'ws2_32.dll' name 'getaddrinfo';
procedure freeaddrinfo(Info: Pointer); stdcall; external 'ws2_32.dll' name 'freeaddrinfo';
function sock_getsockname(S: TCoopSocket; Addr: Pointer; Len: PInteger): Integer; stdcall; external 'ws2_32.dll' name 'getsockname';

type
  TFDSet = record
    fd_count: Cardinal;
    fd_array: array[0..63] of TCoopSocket;
  end;
  TTimeVal = record
    tv_sec, tv_usec: LongInt;
  end;

function sock_select(Count: Integer; ReadSet, WriteSet, ErrorSet: Pointer; Timeout: Pointer): Integer; stdcall; external 'ws2_32.dll' name 'select';

var
  Started: Integer = 0;   // 0 not tried, 1 running, -1 failed

function CoopSocketsAvailable: Boolean;
var
  Data: array[0..1023] of Byte;   // WSADATA, whose layout differs between Win32 and Win64
begin
  if Started = 0 then
  begin
    if WSAStartup($0202, @Data) = 0 then
      Started := 1
    else
      Started := -1;
  end;
  Result := Started = 1;
end;

function LastErrorText: string;
begin
  Result := 'WSA error ' + IntToStr(WSAGetLastError);
end;

{$ELSEIF Defined(UNIX)}

const
{$IFDEF DARWIN}
  SOL_SOCKET = $FFFF;
  SO_REUSEADDR = 4;
  SO_NOSIGPIPE = $1022;
  NoFlags = 0;
{$ELSE}
  SOL_SOCKET = 1;
  SO_REUSEADDR = 2;
  NoFlags = $4000;   // MSG_NOSIGNAL: a closed peer must not kill the game with SIGPIPE
{$ENDIF}

function sock_socket(Family, Kind, Protocol: Integer): Integer; cdecl; external 'c' name 'socket';
function sock_bind(S: Integer; Addr: Pointer; Len: Cardinal): Integer; cdecl; external 'c' name 'bind';
function sock_listen(S: Integer; Backlog: Integer): Integer; cdecl; external 'c' name 'listen';
function sock_accept(S: Integer; Addr: Pointer; Len: PCardinal): Integer; cdecl; external 'c' name 'accept';
function sock_connect(S: Integer; Addr: Pointer; Len: Cardinal): Integer; cdecl; external 'c' name 'connect';
function sock_send(S: Integer; Buf: Pointer; Len: PtrUInt; Flags: Integer): PtrInt; cdecl; external 'c' name 'send';
function sock_recv(S: Integer; Buf: Pointer; Len: PtrUInt; Flags: Integer): PtrInt; cdecl; external 'c' name 'recv';
function sock_shutdown(S: Integer; How: Integer): Integer; cdecl; external 'c' name 'shutdown';
function sock_close(S: Integer): Integer; cdecl; external 'c' name 'close';
function sock_setsockopt(S: Integer; Level, Name: Integer; Value: Pointer; Len: Cardinal): Integer; cdecl; external 'c' name 'setsockopt';
function sock_getsockname(S: Integer; Addr: Pointer; Len: PCardinal): Integer; cdecl; external 'c' name 'getsockname';

type
  TPollFD = record
    fd: Integer;
    events, revents: SmallInt;
  end;

function sock_poll(Fds: Pointer; Count: PtrUInt; Timeout: Integer): Integer; cdecl; external 'c' name 'poll';

function CoopSocketsAvailable: Boolean;
begin
  Result := True;
end;

function LastErrorText: string;
begin
  Result := 'errno ' + IntToStr(GetLastOSError);
end;

{$ENDIF}

function SwapPort(Port: Word): Word;
begin
  Result := Word((Port shr 8) or (Port shl 8));
end;

function CoopParseIPv4(const Host: string; out Address: Cardinal): Boolean;
var
  Parts: array[0..3] of Integer;
  I, Part, Digits: Integer;
begin
  Address := 0;
  if SameText(Host, 'localhost') then
  begin
    Address := $0100007F;   // 127.0.0.1 in network order
    Exit(True);
  end;
  Result := False;
  Part := 0;
  Digits := 0;
  FillChar(Parts, SizeOf(Parts), 0);
  for I := 1 to Length(Host) do
    if Host[I] in ['0'..'9'] then
    begin
      Parts[Part] := Parts[Part] * 10 + Ord(Host[I]) - Ord('0');
      Inc(Digits);
      if (Parts[Part] > 255) or (Digits > 3) then
        Exit;
    end
    else if (Host[I] = '.') and (Digits > 0) and (Part < 3) then
    begin
      Inc(Part);
      Digits := 0;
    end
    else
      Exit;
  if (Part <> 3) or (Digits = 0) then
    Exit;
  Address := Cardinal(Parts[0]) or (Cardinal(Parts[1]) shl 8) or (Cardinal(Parts[2]) shl 16) or (Cardinal(Parts[3]) shl 24);
  Result := True;
end;

function AddressText(const Addr: TSockAddrIn): string;
begin
  Result := Format('%d.%d.%d.%d:%d', [Addr.sin_addr and $FF, (Addr.sin_addr shr 8) and $FF,
      (Addr.sin_addr shr 16) and $FF, Addr.sin_addr shr 24, SwapPort(Addr.sin_port)]);
end;

{$IF Defined(MSWINDOWS) or Defined(UNIX)}

procedure FillAddress(out Addr: TSockAddrIn; Address: Cardinal; Port: Word);
begin
  FillChar(Addr, SizeOf(Addr), 0);
{$IFDEF DARWIN}
  Addr.sin_len := SizeOf(Addr);
{$ENDIF}
  Addr.sin_family := AF_INET;
  Addr.sin_port := SwapPort(Port);
  Addr.sin_addr := Address;
end;

procedure SetOption(S: TCoopSocket; Level, Name, Value: Integer);
begin
  sock_setsockopt(S, Level, Name, @Value, SizeOf(Value));
end;

function NewSocket(out Error: string): TCoopSocket;
begin
  Result := CoopNoSocket;
  if not CoopSocketsAvailable then
  begin
    Error := 'sockets are not available';
    Exit;
  end;
  Result := sock_socket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
  if Result < 0 then
  begin
    Error := 'socket: ' + LastErrorText;
    Result := CoopNoSocket;
    Exit;
  end;
{$IFDEF DARWIN}
  SetOption(Result, SOL_SOCKET, SO_NOSIGPIPE, 1);
{$ENDIF}
end;

function CoopListen(Port: Word; out Error: string): TCoopSocket;
var
  Addr: TSockAddrIn;
begin
  Error := '';
  Result := NewSocket(Error);
  if Result = CoopNoSocket then
    Exit;
  // Windows: a second game on the same port must fail rather than share it. Unix: a port
  // left in TIME_WAIT by the last session may be reused at once.
{$IFDEF MSWINDOWS}
  SetOption(Result, SOL_SOCKET, SO_EXCLUSIVEADDRUSE, 1);
{$ELSE}
  SetOption(Result, SOL_SOCKET, SO_REUSEADDR, 1);
{$ENDIF}
  FillAddress(Addr, 0, Port);
  if sock_bind(Result, @Addr, SizeOf(Addr)) <> 0 then
  begin
    Error := Format('bind to port %d: %s', [Port, LastErrorText]);
    sock_close(Result);
    Exit(CoopNoSocket);
  end;
  if sock_listen(Result, 8) <> 0 then
  begin
    Error := 'listen: ' + LastErrorText;
    sock_close(Result);
    Exit(CoopNoSocket);
  end;
end;

function CoopAccept(Listener: TCoopSocket; out Address: string): TCoopSocket;
var
  Addr: TSockAddrIn;
{$IFDEF MSWINDOWS}
  Len: Integer;
{$ELSE}
  Len: Cardinal;
{$ENDIF}
begin
  Address := '';
  FillChar(Addr, SizeOf(Addr), 0);
  Len := SizeOf(Addr);
  Result := sock_accept(Listener, @Addr, @Len);
  if Result < 0 then
    Exit(CoopNoSocket);
  SetOption(Result, IPPROTO_TCP, TCP_NODELAY, 1);
{$IFDEF DARWIN}
  SetOption(Result, SOL_SOCKET, SO_NOSIGPIPE, 1);
{$ENDIF}
  Address := AddressText(Addr);
end;

function ResolveHost(const Host: string; out Address: Cardinal; out Error: string): Boolean;
{$IFDEF MSWINDOWS}
var
  Hints: TAddrInfo;
  Info: PAddrInfo;
  Name: AnsiString;
  Code: Integer;
{$ENDIF}
begin
  Error := '';
  if CoopParseIPv4(Host, Address) then
    Exit(True);
  Result := False;
{$IFDEF MSWINDOWS}
  // A guest joining by computer name calls Winsock before creating its first socket.
  if not CoopSocketsAvailable then
  begin
    Error := 'sockets are not available';
    Exit;
  end;
  FillChar(Hints, SizeOf(Hints), 0);
  Hints.ai_family := AF_INET;
  Hints.ai_socktype := SOCK_STREAM;
  Info := nil;
  Name := AnsiString(Host);
  Code := getaddrinfo(PAnsiChar(Name), nil, @Hints, @Info);
  if (Code <> 0) or (Info = nil) then
  begin
    Error := Format('cannot resolve %s: WSA error %d', [Host, Code]);
    Exit;
  end;
  Address := TSockAddrIn(Info^.ai_addr^).sin_addr;
  freeaddrinfo(Info);
  Result := True;
{$ELSE}
  Error := 'not an IPv4 address: ' + Host;
{$ENDIF}
end;

function CoopConnect(const Host: string; Port: Word; out Error: string): TCoopSocket;
var
  Addr: TSockAddrIn;
  Address: Cardinal;
begin
  Error := '';
  if not ResolveHost(Host, Address, Error) then
    Exit(CoopNoSocket);
  Result := NewSocket(Error);
  if Result = CoopNoSocket then
    Exit;
  FillAddress(Addr, Address, Port);
  if sock_connect(Result, @Addr, SizeOf(Addr)) <> 0 then
  begin
    Error := Format('connect to %s:%d: %s', [Host, Port, LastErrorText]);
    sock_close(Result);
    Exit(CoopNoSocket);
  end;
  SetOption(Result, IPPROTO_TCP, TCP_NODELAY, 1);
end;

function CoopSendAll(Socket: TCoopSocket; Data: Pointer; Size: Integer): Boolean;
var
  Sent: PtrInt;
begin
  while Size > 0 do
  begin
    Sent := sock_send(Socket, Data, Size, NoFlags);
    if Sent <= 0 then
      Exit(False);
    Inc(PByte(Data), Sent);
    Dec(Size, Sent);
  end;
  Result := True;
end;

function CoopReceiveAll(Socket: TCoopSocket; Data: Pointer; Size: Integer): Boolean;
var
  Received: PtrInt;
begin
  while Size > 0 do
  begin
    Received := sock_recv(Socket, Data, Size, 0);
    if Received <= 0 then
      Exit(False);
    Inc(PByte(Data), Received);
    Dec(Size, Received);
  end;
  Result := True;
end;

function CoopReceiveSome(Socket: TCoopSocket; Data: Pointer; Size: Integer): Integer;
begin
  Result := sock_recv(Socket, Data, Size, 0);
end;

procedure CoopShutdownSocket(Socket: TCoopSocket);
begin
  if Socket <> CoopNoSocket then
    sock_shutdown(Socket, SHUT_RDWR);
end;

function CoopListenLoopback(out Port: Word; out Error: string): TCoopSocket;
var
  Addr: TSockAddrIn;
{$IFDEF MSWINDOWS}
  Len: Integer;
{$ELSE}
  Len: Cardinal;
{$ENDIF}
begin
  Error := '';
  Port := 0;
  Result := NewSocket(Error);
  if Result = CoopNoSocket then
    Exit;
  FillAddress(Addr, $0100007F, 0);
  if sock_bind(Result, @Addr, SizeOf(Addr)) <> 0 then
  begin
    Error := 'bind to 127.0.0.1: ' + LastErrorText;
    sock_close(Result);
    Exit(CoopNoSocket);
  end;
  Len := SizeOf(Addr);
  if (sock_getsockname(Result, @Addr, @Len) <> 0) or (sock_listen(Result, 1) <> 0) then
  begin
    Error := 'listen on 127.0.0.1: ' + LastErrorText;
    sock_close(Result);
    Exit(CoopNoSocket);
  end;
  Port := SwapPort(Addr.sin_port);
end;

function CoopWaitReadable(Socket: TCoopSocket; TimeoutMs: Integer): Integer;
var
{$IFDEF MSWINDOWS}
  ReadSet: TFDSet;
  Timeout: TTimeVal;
{$ELSE}
  Poll: TPollFD;
{$ENDIF}
begin
  if Socket = CoopNoSocket then
    Exit(-1);
  if TimeoutMs < 0 then
    TimeoutMs := 0;
{$IFDEF MSWINDOWS}
  ReadSet.fd_count := 1;
  ReadSet.fd_array[0] := Socket;
  Timeout.tv_sec := TimeoutMs div 1000;
  Timeout.tv_usec := (TimeoutMs mod 1000) * 1000;
  Result := sock_select(0, @ReadSet, nil, nil, @Timeout);
{$ELSE}
  Poll.fd := Socket;
  Poll.events := 1;   // POLLIN
  Poll.revents := 0;
  Result := sock_poll(@Poll, 1, TimeoutMs);
{$ENDIF}
  if Result > 0 then
    Result := 1
  else if Result < 0 then
    Result := -1;
end;

procedure CoopCloseSocket(Socket: TCoopSocket);
begin
  if Socket = CoopNoSocket then
    Exit;
  sock_shutdown(Socket, SHUT_RDWR);
  sock_close(Socket);
end;

{$ELSE}

function CoopSocketsAvailable: Boolean;
begin
  Result := False;
end;

function CoopListen(Port: Word; out Error: string): TCoopSocket;
begin
  Error := 'this platform has no sockets';
  Result := CoopNoSocket;
end;

function CoopAccept(Listener: TCoopSocket; out Address: string): TCoopSocket;
begin
  Address := '';
  Result := CoopNoSocket;
end;

function CoopConnect(const Host: string; Port: Word; out Error: string): TCoopSocket;
begin
  Error := 'this platform has no sockets';
  Result := CoopNoSocket;
end;

function CoopSendAll(Socket: TCoopSocket; Data: Pointer; Size: Integer): Boolean;
begin
  Result := False;
end;

function CoopReceiveAll(Socket: TCoopSocket; Data: Pointer; Size: Integer): Boolean;
begin
  Result := False;
end;

function CoopReceiveSome(Socket: TCoopSocket; Data: Pointer; Size: Integer): Integer;
begin
  Result := -1;
end;

procedure CoopShutdownSocket(Socket: TCoopSocket);
begin
end;

function CoopListenLoopback(out Port: Word; out Error: string): TCoopSocket;
begin
  Port := 0;
  Error := 'this platform has no sockets';
  Result := CoopNoSocket;
end;

function CoopWaitReadable(Socket: TCoopSocket; TimeoutMs: Integer): Integer;
begin
  Result := -1;
end;

procedure CoopCloseSocket(Socket: TCoopSocket);
begin
end;

{$ENDIF}

end.
