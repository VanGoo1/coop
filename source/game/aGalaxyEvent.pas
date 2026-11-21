unit aGalaxyEvent;

{$I GameOptions.inc}

interface

uses
  Classes,
  EC_Buf,
  EC_Struct,
  aGalaxy;

type

  TGalaxyEvent = class;

  TGalaxyEvent = class(TObjectEx)
    EventType: WideString;
    Turn: Integer;
    Data: TList;
    TextData: TList;
    // Co-op: Id of the human ranger the event is about (0: galaxy-wide, or unknown because
    // it came from a save older than CoopSaveVersion).
    PlayerId: Cardinal;
    constructor Create(EventType: WideString);
    destructor Destroy; override;
    procedure AddData(Value: Integer);
    procedure AddTextData(Value: WideString);
    function GetData(Index: Integer): Integer;
    function GetTextData(Index: Integer): WideString;
    procedure ClearData;
    procedure ClearTextData;
    procedure LoadFromBuffer(Buffer: TBufEC);
    procedure SaveToBuffer(Buffer: TBufEC);
    // Co-op: True if the event may be about Ship (an event of unknown player counts for all).
    function IsAbout(Ship: TObject): Boolean;
  end;

// Player: the human the event is about. Left nil, "Player..." events are about the active
// player, as in the original, and other events are galaxy-wide.
function AddGalaxyEvent(EventType: WideString; Galaxy: TGalaxy = nil; Player: TObject = nil): TGalaxyEvent;

implementation

uses
  aConst,
  aPlayer,
  aShip,
  GlobalsV;

constructor TGalaxyEvent.Create(EventType: WideString);
begin
  Self.EventType := EventType;
  Turn := 0;
  PlayerId := 0;
  Data := nil;
  TextData := nil;
end;

destructor TGalaxyEvent.Destroy;
begin
  ClearData;
  ClearTextData;
end;

procedure TGalaxyEvent.AddData(Value: Integer);
begin
  if Data = nil then
    Data := TList.Create;
  Data.Add(Pointer(Value));
end;

procedure TGalaxyEvent.AddTextData(Value: WideString);
var
  Cell: PWideString;
begin
  if TextData = nil then
    TextData := TList.Create;
  New(Cell);
  Cell^ := Value;
  TextData.Add(Cell);
end;

function TGalaxyEvent.GetData(Index: Integer): Integer;
begin
  Result := 0;
  if Data = nil then
    Exit;
  if Index < 0 then
    Exit;
  if Data.Count <= Index then
    Exit;
  Result := Integer(Data[Index]);
end;

function TGalaxyEvent.GetTextData(Index: Integer): WideString;
begin
  Result := '';
  if TextData = nil then
    Exit;
  if Index < 0 then
    Exit;
  if TextData.Count <= Index then
    Exit;
  Result := PWideString(TextData[Index])^;
end;

procedure TGalaxyEvent.ClearData;
begin
  if Data <> nil then
  begin
    Data.Clear;
    Data.Free;
    Data := nil;
  end;
end;

procedure TGalaxyEvent.ClearTextData;
var
  i, Count: Integer;
begin
  if TextData <> nil then
  begin
    Count := TextData.Count;
    for i := 0 to Count - 1 do
      Dispose(TextData[i]);
    TextData.Clear;
    TextData.Free;
    TextData := nil;
  end;
end;

procedure TGalaxyEvent.LoadFromBuffer(Buffer: TBufEC);
var
  i, Count: Integer;
  Cell: PWideString;
begin
  EventType := Buffer.ReadWideString;
  Turn := Buffer.GetInt32;
  PlayerId := 0;
  Data := nil;
  Count := Buffer.GetInt32;
  if Count > 0 then
  begin
    Data := TList.Create;
    for i := 0 to Count - 1 do
      Data.Add(Pointer(Buffer.GetInt32));
  end;
  TextData := nil;
  Count := Buffer.GetInt32;
  if Count > 0 then
  begin
    TextData := TList.Create;
    for i := 0 to Count - 1 do
    begin
      New(Cell);
      Cell^ := Buffer.ReadWideString;
      TextData.Add(Cell);
    end;
  end;
  if LoadedSaveVersion >= CoopSaveVersion then
    PlayerId := Buffer.GetUInt32;
end;

procedure TGalaxyEvent.SaveToBuffer(Buffer: TBufEC);
var
  i, Count: Integer;
begin
  Buffer.AddWideStringZ(EventType);
  Buffer.AddIntegerValue(Turn);
  if Data = nil then
    Buffer.AddIntegerValue(0)
  else
  begin
    Count := Data.Count;
    Buffer.AddIntegerValue(Count);
    for i := 0 to Count - 1 do
      Buffer.AddIntegerValue(Integer(Data[i]));
  end;
  if TextData = nil then
    Buffer.AddIntegerValue(0)
  else
  begin
    Count := TextData.Count;
    Buffer.AddIntegerValue(Count);
    for i := 0 to Count - 1 do
      Buffer.AddWideStringZ(PWideString(TextData[i])^);
  end;
  if CurrentSaveVersion >= CoopSaveVersion then
    Buffer.AddDWord(PlayerId);
end;

function TGalaxyEvent.IsAbout(Ship: TObject): Boolean;
begin
  Result := (PlayerId = 0) or ((Ship is TShip) and (TShip(Ship).Id = PlayerId));
end;

function AddGalaxyEvent(EventType: WideString; Galaxy: TGalaxy; Player: TObject): TGalaxyEvent;
var
  Target: TGalaxy;
begin
  if Galaxy <> nil then
    Target := Galaxy
  else
    Target := aGalaxy.Galaxy;
  if Target = nil then
  begin
    Result := nil;
    Exit;
  end;
  Result := TGalaxyEvent.Create(EventType);
  Result.Turn := Target.CurrentTurn;
  if (Player = nil) and (Copy(EventType, 1, 6) = 'Player') then
    Player := GetPlayer;
  if Player is TShip then
    Result.PlayerId := TShip(Player).Id;
  Target.GalaxyEvents.Add(Result);
  while Target.GalaxyEvents.Count >= 10000 do
  begin
    TObject(Target.GalaxyEvents[0]).Free;
    Target.GalaxyEvents.Delete(0);
  end;
end;

end.
