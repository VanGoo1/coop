unit CoopNet;

{$I GameOptions.inc}

// Co-op network transport (checklist p3-tcp). The host listens, clients connect over TCP.
// A connection carries frames: a 12-byte header (magic "SRCP", payload size, message kind,
// two reserved bytes; all little-endian) and the payload. Each peer has a reader thread,
// which turns frames into TCoopMessage objects in one shared inbox, and a writer thread,
// which sends the queued frames, so the UI thread never waits for the network.
//
// Peers are made by the network threads (accept, connect) and announced with a cmConnected
// message; from then on the UI thread owns them. The reader of a peer always posts
// cmDisconnected as its last message, whether the other side left, a send failed or Close
// was called, and the UI thread frees the peer when it takes that message. CoopStopNetwork
// frees everything at once (end of the game).
//
// Link check (checklist p7-reconnect): a writer with nothing to send for PingIntervalMs sends
// an empty cmPing frame, which the other side's reader drops. A reader that has heard nothing for
// CoopLinkTimeoutMs closes its peer with LinkLost set: a pulled cable or a peer that froze is
// noticed by both sides, as TCP alone may wait for many minutes.
//
// Ping (p9-chat): a link check frame carries the writer's tick (4 bytes); the other side's reader
// sends it back at once as cmPingEcho, and the reader that takes the echo keeps the round trip in
// RoundTripMs. Neither frame reaches the UI thread, so a busy screen does not count.

interface

uses
  Classes,
  SyncObjs,
  SysUtils,
  EC_Buf,
  CoopSocket;

const
  CoopProtocolVersion = 52;
  CoopDefaultPort = 47100;
  PingIntervalMs = 2000;
  CoopFrameMagic = $50435253;   // "SRCP"
  CoopFrameHeaderSize = 12;
  CoopMaxPayload = 128 * 1024 * 1024;

  // Message kinds on the wire (payloads: CoopSession).
  cmHello = 1;
  cmWelcome = 2;
  cmReject = 3;
  cmRoomState = 4;      // host -> client: the whole room (p9-room)
  cmPing = 5;           // empty; the reader drops it (link check)
  cmRoomChange = 6;     // client -> host: a change of its place, choice, ready mark, or a setting (p9-room)
  cmRoomRefused = 7;    // host -> client: that change was refused (p9-room)
  cmPingEcho = 8;       // a link check's tick sent back (p9-chat); the reader drops it
  cmSnapshot = 10;
  cmSnapshotAck = 11;
  cmFilm = 12;
  cmOrders = 20;
  cmOrdersTaken = 21;
  cmTurnStatus = 22;
  cmWithdraw = 23;
  cmWithdrawn = 24;
  cmPark = 25;
  cmParkAnswer = 26;
  cmCommand = 30;
  cmCommandResult = 31;
  cmChat = 40;
  cmAchievement = 41;   // host -> client: an achievement of the client's human (p6-ratings)
  cmAdminReply = 42;    // server -> client: what a server command did (p8-admin)
  cmServerStart = 43;   // client -> server: its administrator makes the full room's campaign (p8-launch)
  cmPings = 44;         // host -> clients: each slot's link and round trip, every few seconds (p9-chat)

  cmClock = 45;         // both ways: the game's speed and pause (p10-clock)
  cmDayRequest = 46;    // client -> host: the day as it is now, please (p10-screens)
  cmNotes = 47;         // client -> host: its bubbles closed or read, bookmarks, journal (p13-bubbles, CoopNotes)

  // Inbox events, never sent.
  cmConnected = $FF00;
  cmDisconnected = $FF01;

var
  // The port of a room made or joined from the lobby; tests take another one (--coop-lobby-port), so as not
  // to meet a game that is being played on this PC.
  CoopLobbyPort: Word = CoopDefaultPort;
  // Nothing heard from a peer for this long closes it (LinkLost); 0: never. --coop-link-timeout.
  CoopLinkTimeoutMs: Integer = 10000;
  // Autotest (netcut): 1, the network is "unplugged": frames are neither sent nor taken, no
  // connection is made or accepted; the link check then closes the peers on both sides. 2, only what
  // comes in is lost (answers that never arrive); no connection is made either.
  CoopNetCut: LongInt = 0;

type
  TCoopPeer = class;

  TCoopMessage = class
    Peer: TCoopPeer;
    Kind: Word;
    Payload: TBufEC;   // positioned at 0; nil for events
    destructor Destroy; override;
  end;

  TCoopPeer = class
  private
    FSocket: TCoopSocket;
    FLock: TCriticalSection;
    FOutbox: TList;
    FWake: TEvent;
    FReader: TThread;
    FWriter: TThread;
    FClosed: LongInt;
    FStopWriter: Boolean;
    function TakeFrame: TBufEC;
  public
    Id: Integer;
    Address: string;
    // Set by the reader before its cmDisconnected when nothing came for CoopLinkTimeoutMs.
    LinkLost: Boolean;
    // Session state (CoopSession), UI thread only.
    Welcomed: Boolean;
    Slot: Integer;
    PlayerName: UnicodeString;
    NeedsSnapshot: Boolean;
    SentTurn: Integer;    // the day of the last snapshot sent, -1 none
    HyperFilmTurn: Integer;   // the day its ranger, in hyperspace, was sent a film to watch, -1 none
    OrdersTurn: Integer;  // the day of Orders, -1 none
    OrdersFrom: Integer;  // the day of the client's copy they were given on (p10-screens)
    OrdersCrc: Cardinal;  // of those orders' bytes: the same sent again, or changed ones (p10-orders)
    Orders: TBufEC;       // the client's last orders (CoopOrders), owned
    Notes: TList;         // the client's note changes not done yet (cmNotes), TBufEC, owned
    Commands: TList;      // the client's commands not applied yet (CoopSession), TBufEC, owned
    Parked: Byte;         // the client's ranger is in a minigame (CoopSession, cmPark), 0 none
    ParkPlanet: Cardinal; // the planet of its quest or battle (p5-lock), 0 none
    ResultTurn: Integer;  // the day a minigame of the client's began, whose result the host took
                          // (CoopSession, p5-questres); -1 none. Its commands of that day are
                          // taken until it loads a snapshot again.
    Admin: Boolean;       // a server's guest that may give it commands (CoopSession, p8-admin)
    PlayerId: UnicodeString;  // the guest's profile's player id (CoopSession, p9-continue)
    DropAt: QWord;        // told to leave (kicked, server stopped): closed at this tick, 0 never
    // The galaxy last sent to this peer or received from it (p13-delta, CoopDelta), owned; nil none. The next
    // one is sent as its difference from it: nothing gets lost or changes places on a connection.
    BaseState: TBufEC;
    BaseSequence: Cardinal;
    // The last link check's round trip in ms, -1 none yet (p9-chat); the reader sets it.
    RoundTripMs: LongInt;
    constructor Create(ASocket: TCoopSocket; const AAddress: string);
    destructor Destroy; override;
    // Queues one frame with a copy of Payload (nil: empty); any thread. Dropped once closed.
    procedure Send(Kind: Word; Payload: TBufEC);
    // Closes the connection; the reader then posts cmDisconnected. Any thread.
    procedure Close;
    function IsClosed: Boolean;
  end;

// Called on the peer's reader thread for each message before it goes to the inbox; may put another payload in
// its place. An exception closes the connection.
type
  TCoopArrival = procedure(Peer: TCoopPeer; Kind: Word; var Payload: TBufEC);
var
  CoopArrival: TCoopArrival = nil;

// The next message of the inbox, nil if none. The caller frees it. UI thread.
function CoopTakeMessage: TCoopMessage;

// Host: listens on Port; every accepted connection comes as cmConnected.
function CoopStartListening(Port: Word; out Error: string): Boolean;

// Client: connects to Host:Port in the background, trying again every RetryMs until it
// succeeds or the network stops; the connection comes as cmConnected.
procedure CoopStartConnecting(const Host: string; Port: Word; RetryMs: Integer);

// True while a client connection attempt is running.
function CoopConnecting: Boolean;

// Closes the listener, stops connecting, frees the given peers and empties the inbox.
procedure CoopStopNetwork(Peers: TList);

implementation

uses
  GameDiagnostics;

type
  TFrameHeader = packed record
    Magic: Cardinal;
    Size: Cardinal;
    Kind: Word;
    Reserved: Word;
  end;

  TReaderThread = class(TThread)
    Peer: TCoopPeer;
    procedure Execute; override;
  end;

  TWriterThread = class(TThread)
    Peer: TCoopPeer;
    procedure Execute; override;
  end;

  TListenerThread = class(TThread)
    Listener: TCoopSocket;
    procedure Execute; override;
  end;

  TConnectorThread = class(TThread)
    Generation: Integer;
    Host: string;
    Port: Word;
    RetryMs: Integer;
    procedure Execute; override;
  end;

var
  InboxLock: TCriticalSection = nil;
  Inbox: TList = nil;
  NextPeerId: LongInt = 0;
  ListenerSocket: TCoopSocket = CoopNoSocket;
  ListenerThread: TListenerThread = nil;
  // The connector is not waited for (a connect to an absent LAN host can block for many
  // seconds); it checks the generation when it wakes and drops a connection made too late.
  ConnectorGeneration: LongInt = 0;
  ConnectorRunning: LongInt = 0;

procedure Post(Peer: TCoopPeer; Kind: Word; Payload: TBufEC);
var
  Message: TCoopMessage;
begin
  Message := TCoopMessage.Create;
  Message.Peer := Peer;
  Message.Kind := Kind;
  Message.Payload := Payload;
  InboxLock.Enter;
  try
    Inbox.Add(Message);
  finally
    InboxLock.Leave;
  end;
end;

function CoopTakeMessage: TCoopMessage;
begin
  Result := nil;
  InboxLock.Enter;
  try
    if Inbox.Count > 0 then
    begin
      Result := TCoopMessage(Inbox[0]);
      Inbox.Delete(0);
    end;
  finally
    InboxLock.Leave;
  end;
end;

destructor TCoopMessage.Destroy;
begin
  Payload.Free;
  inherited Destroy;
end;

{ TCoopPeer }

constructor TCoopPeer.Create(ASocket: TCoopSocket; const AAddress: string);
begin
  inherited Create;
  FSocket := ASocket;
  Address := AAddress;
  Id := InterLockedIncrement(NextPeerId);
  Slot := -1;
  SentTurn := -1;
  HyperFilmTurn := -1;
  OrdersTurn := -1;
  OrdersFrom := -1;
  ResultTurn := -1;
  RoundTripMs := -1;
  Commands := TList.Create;
  Notes := TList.Create;
  FLock := TCriticalSection.Create;
  FOutbox := TList.Create;
  FWake := TEvent.Create(nil, False, False, '');
  FWriter := TWriterThread.Create(True);
  TWriterThread(FWriter).Peer := Self;
  FReader := TReaderThread.Create(True);
  TReaderThread(FReader).Peer := Self;
  FWriter.Start;
  FReader.Start;
end;

destructor TCoopPeer.Destroy;
var
  I: Integer;
begin
  Close;
  FStopWriter := True;
  FWake.SetEvent;
  // Closing the handle as well makes sure a blocked recv returns on every platform.
  CoopCloseSocket(FSocket);
  FWriter.WaitFor;
  FReader.WaitFor;
  FWriter.Free;
  FReader.Free;
  for I := 0 to FOutbox.Count - 1 do
    TBufEC(FOutbox[I]).Free;
  FOutbox.Free;
  FWake.Free;
  FLock.Free;
  Orders.Free;
  BaseState.Free;
  for I := 0 to Commands.Count - 1 do
    TBufEC(Commands[I]).Free;
  Commands.Free;
  for I := 0 to Notes.Count - 1 do
    TBufEC(Notes[I]).Free;
  Notes.Free;
  inherited Destroy;
end;

procedure TCoopPeer.Send(Kind: Word; Payload: TBufEC);
var
  Frame: TBufEC;
  Header: TFrameHeader;
begin
  if IsClosed then
    Exit;
  Header.Magic := CoopFrameMagic;
  Header.Size := 0;
  if Payload <> nil then
    Header.Size := Payload.DataSize;
  Header.Kind := Kind;
  Header.Reserved := 0;
  Frame := TBufEC.Create;
  Frame.AddBytes(@Header, SizeOf(Header));
  if Header.Size > 0 then
    Frame.AddBytes(Payload.Data, Header.Size);
  FLock.Enter;
  try
    FOutbox.Add(Frame);
  finally
    FLock.Leave;
  end;
  FWake.SetEvent;
end;

function TCoopPeer.TakeFrame: TBufEC;
begin
  Result := nil;
  FLock.Enter;
  try
    if FOutbox.Count > 0 then
    begin
      Result := TBufEC(FOutbox[0]);
      FOutbox.Delete(0);
    end;
  finally
    FLock.Leave;
  end;
end;

procedure TCoopPeer.Close;
begin
  if InterLockedExchange(FClosed, 1) = 0 then
  begin
    // Shutdown unblocks the reader's recv and the writer's send; the handle stays valid
    // until Destroy, so no thread can use a handle number the system gave to another socket.
    CoopShutdownSocket(FSocket);
    FWake.SetEvent;
  end;
end;

function TCoopPeer.IsClosed: Boolean;
begin
  Result := FClosed <> 0;
end;

{ threads }

procedure TReaderThread.Execute;
var
  Header: TFrameHeader;
  Payload: TBufEC;
  Reason: string;
  LastHeard: QWord;
  TimedOut: Boolean;

  // Exactly Size bytes, waiting at most CoopLinkTimeoutMs for the first byte since the last
  // ones heard. Bytes taken while the network is cut (autotest) do not count as heard.
  function ReadExact(Data: PByte; Size: Integer): Boolean;
  var
    Ready, Got: Integer;
  begin
    Result := False;
    while Size > 0 do
    begin
      if Peer.IsClosed then
        Exit;
      if (CoopLinkTimeoutMs > 0) and (GetTickCount64 - LastHeard > QWord(CoopLinkTimeoutMs)) then
      begin
        TimedOut := True;
        Exit;
      end;
      Ready := CoopWaitReadable(Peer.FSocket, 250);
      if Ready < 0 then
        Exit;
      if Ready = 0 then
        Continue;
      Got := CoopReceiveSome(Peer.FSocket, Data, Size);
      if Got <= 0 then
        Exit;
      if CoopNetCut = 0 then
        LastHeard := GetTickCount64;
      Inc(Data, Got);
      Dec(Size, Got);
    end;
    Result := True;
  end;

begin
  Reason := 'connection closed';
  LastHeard := GetTickCount64;
  TimedOut := False;
  try
    while not Peer.IsClosed do
    begin
      if not ReadExact(@Header, SizeOf(Header)) then
      begin
        if TimedOut then
          Reason := Format('nothing heard for %d ms: link lost', [CoopLinkTimeoutMs]);
        Break;
      end;
      if Header.Magic <> CoopFrameMagic then
      begin
        Reason := Format('bad frame magic %.8x', [Header.Magic]);
        Break;
      end;
      if Header.Size > CoopMaxPayload then
      begin
        Reason := Format('frame of %d bytes is too large', [Header.Size]);
        Break;
      end;
      Payload := nil;
      if Header.Size > 0 then
      begin
        Payload := TBufEC.Create;
        Payload.SetSize(Header.Size);
        if not ReadExact(Payload.Data, Header.Size) then
        begin
          Payload.Free;
          if TimedOut then
            Reason := Format('nothing heard for %d ms: link lost', [CoopLinkTimeoutMs]);
          Break;
        end;
        Payload.SetPosition(0);
        if Assigned(CoopArrival) then
          try
            CoopArrival(Peer, Header.Kind, Payload);
          except
            on E: Exception do
            begin
              Payload.Free;
              Reason := Format('message %d cannot be read: %s', [Header.Kind, E.Message]);
              Break;
            end;
          end;
      end;
      if (CoopNetCut = 0) and (Header.Kind = cmPing) and (Payload <> nil) and (Header.Size = 4) then
        Peer.Send(cmPingEcho, Payload)
      else if (CoopNetCut = 0) and (Header.Kind = cmPingEcho) and (Payload <> nil) and (Header.Size = 4) then
        Peer.RoundTripMs := LongInt((Cardinal(GetTickCount64) - Payload.GetUInt32) and $7FFFFFFF);
      if (Header.Kind = cmPing) or (Header.Kind = cmPingEcho) or (CoopNetCut <> 0) then
        Payload.Free
      else
        Post(Peer, Header.Kind, Payload);
    end;
  except
    on E: Exception do
      Reason := E.ClassName + ': ' + E.Message;
  end;
  Peer.LinkLost := TimedOut;
  if not Peer.IsClosed then
    LogGameMessage(gllInfo, 'net', Format('Peer %d (%s): %s', [Peer.Id, Peer.Address, Reason]));
  Peer.Close;
  Post(Peer, cmDisconnected, nil);
end;

procedure TWriterThread.Execute;
var
  Frame: TBufEC;
  Failed: Boolean;
  LastSent: QWord;
  Header: TFrameHeader;
  Tick: Cardinal;
begin
  Failed := False;
  LastSent := GetTickCount64;
  while not Peer.FStopWriter do
  begin
    Frame := Peer.TakeFrame;
    if Frame = nil then
    begin
      Peer.FWake.WaitFor(500);
      if (GetTickCount64 - LastSent >= PingIntervalMs) and not Failed and not Peer.IsClosed
          and not Peer.FStopWriter then
      begin
        LastSent := GetTickCount64;
        if CoopNetCut <> 1 then
        begin
          Header.Magic := CoopFrameMagic;
          Header.Size := 4;
          Header.Kind := cmPing;
          Header.Reserved := 0;
          Tick := Cardinal(GetTickCount64);
          if not CoopSendAll(Peer.FSocket, @Header, SizeOf(Header))
              or not CoopSendAll(Peer.FSocket, @Tick, SizeOf(Tick)) then
          begin
            Failed := True;
            Peer.Close;
          end;
        end;
      end;
      Continue;
    end;
    LastSent := GetTickCount64;
    if CoopNetCut = 1 then
    begin
      Frame.Free;
      Continue;
    end;
    if not Failed and not Peer.IsClosed then
      if not CoopSendAll(Peer.FSocket, Frame.Data, Frame.DataSize) then
      begin
        Failed := True;
        if not Peer.IsClosed then
          LogGameMessage(gllInfo, 'net', Format('Peer %d (%s): send failed', [Peer.Id, Peer.Address]));
        Peer.Close;
      end;
    Frame.Free;
  end;
end;

procedure TListenerThread.Execute;
var
  Socket: TCoopSocket;
  Address: string;
  Peer: TCoopPeer;
begin
  while not Terminated do
  begin
    Socket := CoopAccept(Listener, Address);
    if Socket = CoopNoSocket then
      Break;
    if Terminated then
    begin
      CoopCloseSocket(Socket);
      Break;
    end;
    if CoopNetCut <> 0 then
    begin
      CoopCloseSocket(Socket);
      Continue;
    end;
    // The reader must not post a greeting or disconnect before the UI owns this peer.
    InboxLock.Enter;
    try
      Peer := TCoopPeer.Create(Socket, Address);
      Post(Peer, cmConnected, nil);
      LogGameMessage(gllInfo, 'net', Format('Peer %d connected from %s', [Peer.Id, Address]));
    finally
      InboxLock.Leave;
    end;
  end;
end;

procedure TConnectorThread.Execute;
var
  Attempts: Integer;
  Socket: TCoopSocket;
  Error: string;
  Peer: TCoopPeer;
  Waited: Integer;
begin
  Attempts := 0;
  try
    while ConnectorGeneration = Generation do
    begin
      if CoopNetCut <> 0 then
      begin
        Sleep(50);
        Continue;
      end;
      Inc(Attempts);
      Socket := CoopConnect(Host, Port, Error);
      if Socket <> CoopNoSocket then
      begin
        InboxLock.Enter;
        try
          if ConnectorGeneration <> Generation then
            CoopCloseSocket(Socket)
          else
          begin
            Peer := TCoopPeer.Create(Socket, Format('%s:%d', [Host, Port]));
            Post(Peer, cmConnected, nil);
            LogGameMessage(gllInfo, 'net', Format('Connected to %s:%d (attempt %d), peer %d', [Host, Port, Attempts, Peer.Id]));
          end;
        finally
          InboxLock.Leave;
        end;
        Break;
      end;
      if (Attempts = 1) or (Attempts mod 30 = 0) then
        LogGameMessage(gllInfo, 'net', Format('Attempt %d: %s; trying again every %d ms', [Attempts, Error, RetryMs]));
      Waited := 0;
      while (Waited < RetryMs) and (ConnectorGeneration = Generation) do
      begin
        Sleep(50);
        Inc(Waited, 50);
      end;
    end;
  finally
    InterLockedExchange(ConnectorRunning, 0);
  end;
end;

{ public }

function CoopStartListening(Port: Word; out Error: string): Boolean;
begin
  Result := False;
  if ListenerThread <> nil then
  begin
    Error := 'already listening';
    Exit;
  end;
  ListenerSocket := CoopListen(Port, Error);
  if ListenerSocket = CoopNoSocket then
    Exit;
  ListenerThread := TListenerThread.Create(True);
  ListenerThread.Listener := ListenerSocket;
  ListenerThread.Start;
  Result := True;
end;

procedure CoopStartConnecting(const Host: string; Port: Word; RetryMs: Integer);
var
  Thread: TConnectorThread;
begin
  if InterLockedExchange(ConnectorRunning, 1) <> 0 then
    Exit;
  Thread := TConnectorThread.Create(True);
  Thread.Generation := ConnectorGeneration;
  Thread.Host := Host;
  Thread.Port := Port;
  Thread.RetryMs := RetryMs;
  Thread.FreeOnTerminate := True;
  Thread.Start;
end;

function CoopConnecting: Boolean;
begin
  Result := ConnectorRunning <> 0;
end;

procedure CoopStopNetwork(Peers: TList);
var
  I: Integer;
  Message: TCoopMessage;
begin
  InboxLock.Enter;
  try
    InterLockedIncrement(ConnectorGeneration);
  finally
    InboxLock.Leave;
  end;
  if ListenerThread <> nil then
  begin
    ListenerThread.Terminate;
    CoopCloseSocket(ListenerSocket);
    ListenerThread.WaitFor;
    FreeAndNil(ListenerThread);
    ListenerSocket := CoopNoSocket;
  end;
  if Peers <> nil then
  begin
    for I := 0 to Peers.Count - 1 do
      TCoopPeer(Peers[I]).Free;
    Peers.Clear;
  end;
  repeat
    Message := CoopTakeMessage;
    if Message = nil then
      Break;
    // A peer announced but not yet taken by the session is freed with its message.
    if Message.Kind = cmConnected then
      Message.Peer.Free;
    Message.Free;
  until False;
end;

initialization
  InboxLock := TCriticalSection.Create;
  Inbox := TList.Create;

end.
