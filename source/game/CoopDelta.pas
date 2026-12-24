unit CoopDelta;

{$I GameOptions.inc}

// The galaxy a host sends to its guests each day (checklist p13-delta): only what differs from the galaxy
// it sent them before. A day changes about 1% of the galaxy's bytes, but nearly every planet and ship has
// some of them, and whole it was about 1 MB for each guest: 0.6 to 1 s of the host's upload, all of it a
// pause for everybody.
//
// The new bytes are laid along the old ones: pieces of the new galaxy, each with the place in the old one it
// goes along (things added or gone shift what follows). Every byte is XORed with the old one beside it, so
// nearly all are zeros, and zlib packs them.

interface

uses
  EC_Buf;

// A snapshot's frame: Head (the session's fields), ImageHead (the save's beginning up to its galaxy) and the
// galaxy State, against Base, the State of the snapshot BaseSequence (nil and 0: whole).
function PackSnapshot(Sequence: Cardinal; Head, ImageHead, State: TBufEC; BaseSequence: Cardinal; Base: TBufEC): TBufEC;

// The base a frame needs and its own sequence.
procedure ReadSnapshotFrame(Frame: TBufEC; out Sequence, BaseSequence: Cardinal);

// Undoes PackSnapshot. State comes back for the next frame's base. False: the bytes are not the host's.
function UnpackSnapshot(Frame, Base: TBufEC; out Head, ImageHead, State: TBufEC): Boolean;

// Pieces of the last PackSnapshot.
var
  DeltaPieces: Integer = 0;

implementation

uses
  SysUtils,
  Math;

type
  TPiece = record
    Size: Integer;    // bytes of the new galaxy
    Shift: Integer;   // old place - new place
  end;
  TPieces = array of TPiece;
  PBytes = ^TBytesArea;
  TBytesArea = array[0..MaxInt - 1] of Byte;

const
  Window = 16;
  IndexStep = 8;
  IndexBits = 18;
  MaxTries = 24;
  GoodMatch = 32;
  LongMatch = 1024;

function WindowHash(P: PByte): Cardinal; inline;
var
  A, B: UInt64;
begin
  Move(P^, A, 8);
  Move((P + 8)^, B, 8);
  {$PUSH}{$Q-}{$R-}
  A := (A xor (B shl 23) xor (B shr 41)) * UInt64($9E3779B97F4A7C15);
  {$POP}
  Result := Cardinal(A shr (64 - IndexBits));
end;

// The same byte all over: found everywhere, says nothing.
function Flat(P: PByte): Boolean; inline;
var
  A, B: UInt64;
begin
  Move(P^, A, 8);
  Move((P + 8)^, B, 8);
  Result := (A = B) and ((A = 0) or (A = High(UInt64)));
end;

function FindPieces(Old: PBytes; OldSize: Integer; New: PBytes; NewSize: Integer): TPieces;
var
  First, Next: array of Integer;
  Count, P, Shift, Bad, RunStart, S, I, Slot, Q, Tries, Length_, Best, BestShift, From, PieceStart: Integer;
  Found: Boolean;

  procedure Close(At, NewShift: Integer);
  begin
    if At > PieceStart then
    begin
      if Count >= Length(Result) then
        SetLength(Result, Count * 2 + 64);
      Result[Count].Size := At - PieceStart;
      Result[Count].Shift := Shift;
      Inc(Count);
      PieceStart := At;
    end;
    Shift := NewShift;
  end;

begin
  Result := nil;
  Count := 0;
  PieceStart := 0;
  Shift := 0;
  SetLength(First, 1 shl IndexBits);
  SetLength(Next, OldSize div IndexStep + 1);
  for I := (OldSize - Window) div IndexStep downto 0 do
    if (I * IndexStep + Window <= OldSize) and not Flat(@Old^[I * IndexStep]) then
    begin
      Slot := WindowHash(@Old^[I * IndexStep]);
      Next[I] := First[Slot];
      First[Slot] := I + 1;
    end;
  P := 0;
  Bad := 0;
  RunStart := 0;
  while P < NewSize do
  begin
    Q := P + Shift;
    if (Q >= 0) and (Q < OldSize) and (New^[P] = Old^[Q]) then
    begin
      if Bad > 0 then
        Dec(Bad);
      Inc(P);
      Continue;
    end;
    if Bad = 0 then
      RunStart := P;
    Inc(Bad, 4);
    Inc(P);
    if (Bad <= 40) and (Q >= 0) and (Q < OldSize) then
      Continue;
    // Not beside its old bytes any more: where do the next ones go on?
    Found := False;
    S := RunStart;
    while not Found and (S + Window <= NewSize) do
    begin
      if not Flat(@New^[S]) then
      begin
        Best := 0;
        BestShift := 0;
        Tries := 0;
        I := First[WindowHash(@New^[S])];
        while (I > 0) and (Tries < MaxTries) do
        begin
          Q := (I - 1) * IndexStep;
          Length_ := 0;
          while (Length_ < LongMatch) and (Q + Length_ < OldSize) and (S + Length_ < NewSize)
              and (Old^[Q + Length_] = New^[S + Length_]) do
            Inc(Length_);
          if (Length_ > Best) or ((Length_ = Best) and (Abs(Q - S - Shift) < Abs(BestShift - Shift))) then
          begin
            Best := Length_;
            BestShift := Q - S;
          end;
          I := Next[I - 1];
          Inc(Tries);
        end;
        if Best >= GoodMatch then
        begin
          Found := True;
          From := S;
          while (From > RunStart) and (From + BestShift > 0) and (Old^[From - 1 + BestShift] = New^[From - 1]) do
            Dec(From);
          if BestShift <> Shift then
            Close(From, BestShift);
          P := S + Best;
        end;
      end;
      Inc(S);
    end;
    Bad := 0;
    if not Found then
      Break;
  end;
  Close(NewSize, 0);
  SetLength(Result, Count);
end;

procedure XorPieces(const Pieces: TPieces; Old: PBytes; OldSize: Integer; Data: PBytes; Size: Integer);
var
  I, J, At, From, Till, Shift: Integer;
begin
  At := 0;
  for I := 0 to High(Pieces) do
  begin
    Shift := Pieces[I].Shift;
    From := Max(At, -Shift);
    Till := Min(At + Pieces[I].Size, OldSize - Shift);
    J := From;
    while J + 8 <= Till do
    begin
      PUInt64(@Data^[J])^ := PUInt64(@Data^[J])^ xor PUInt64(@Old^[J + Shift])^;
      Inc(J, 8);
    end;
    while J < Till do
    begin
      Data^[J] := Data^[J] xor Old^[J + Shift];
      Inc(J);
    end;
    Inc(At, Pieces[I].Size);
  end;
end;

// Packed if that makes it smaller: its size, whether it is packed, the bytes. Part stays as it was.
procedure AddPart(Dest, Part: TBufEC);
var
  Data: TBufEC;
  IsPacked: Boolean;
begin
  Data := TBufEC.Create;
  try
    if Part.DataSize > 0 then
      Data.AddBytes(Part.Data, Part.DataSize);
    IsPacked := Data.CompressZlibPayloadInPlace(False);
    Dest.AddInt32(Data.DataSize);
    Dest.AddBoolean(IsPacked);
    if Data.DataSize > 0 then
      Dest.AddBytes(Data.Data, Data.DataSize);
  finally
    Data.Free;
  end;
end;

function TakePart(Source: TBufEC): TBufEC;
var
  Size: Integer;
  IsPacked: Boolean;
begin
  Size := Source.GetInt32;
  IsPacked := Source.GetBoolean;
  if (Size < 0) or (Size > Source.DataSize - Source.Position) then
    raise EAbort.Create('bad snapshot part');
  Result := TBufEC.Create;
  Result.SetSize(Size);
  if Size > 0 then
    Source.ReadBytes(Result.Data, Size);
  if IsPacked and not Result.ExpandZlibPayloadInPlace then
  begin
    Result.Free;
    raise EAbort.Create('a snapshot part does not unpack');
  end;
  Result.SetPosition(0);
end;

function PackSnapshot(Sequence: Cardinal; Head, ImageHead, State: TBufEC; BaseSequence: Cardinal; Base: TBufEC): TBufEC;
var
  Pieces: TPieces;
  Data: TBufEC;
  I: Integer;
begin
  Pieces := nil;
  if Base = nil then
    BaseSequence := 0
  else
    Pieces := FindPieces(Base.Data, Base.DataSize, State.Data, State.DataSize);
  DeltaPieces := Length(Pieces);
  Result := TBufEC.Create;
  Data := TBufEC.Create;
  try
    Result.AddDWord(Sequence);
    Result.AddDWord(BaseSequence);
    AddPart(Result, Head);
    AddPart(Result, ImageHead);
    Result.AddInt32(State.DataSize);
    Result.AddDWord(State.ComputeCrc32);
    Result.AddInt32(Length(Pieces));
    for I := 0 to High(Pieces) do
    begin
      Result.AddInt32(Pieces[I].Size);
      Result.AddInt32(Pieces[I].Shift);
    end;
    Data.SetSize(State.DataSize);
    if State.DataSize > 0 then
      Move(State.Data^, Data.Data^, State.DataSize);
    if Base <> nil then
      XorPieces(Pieces, Base.Data, Base.DataSize, Data.Data, Data.DataSize);
    AddPart(Result, Data);
  finally
    Data.Free;
  end;
end;

procedure ReadSnapshotFrame(Frame: TBufEC; out Sequence, BaseSequence: Cardinal);
begin
  Frame.SetPosition(0);
  Sequence := Frame.GetUInt32;
  BaseSequence := Frame.GetUInt32;
end;

function UnpackSnapshot(Frame, Base: TBufEC; out Head, ImageHead, State: TBufEC): Boolean;
var
  Sequence, BaseSequence, Crc: Cardinal;
  Pieces: TPieces;
  I, Size, Count: Integer;
  Total: Int64;
begin
  Head := nil;
  ImageHead := nil;
  State := nil;
  Result := False;
  try
    ReadSnapshotFrame(Frame, Sequence, BaseSequence);
    Head := TakePart(Frame);
    ImageHead := TakePart(Frame);
    Size := Frame.GetInt32;
    Crc := Frame.GetUInt32;
    Count := Frame.GetInt32;
    if (Count < 0) or (Count > (Frame.DataSize - Frame.Position) div 8) then
      raise EAbort.Create('bad snapshot pieces');
    SetLength(Pieces, Count);
    Total := 0;
    for I := 0 to Count - 1 do
    begin
      Pieces[I].Size := Frame.GetInt32;
      Pieces[I].Shift := Frame.GetInt32;
      if (Pieces[I].Size <= 0) or (Abs(Int64(Pieces[I].Shift)) > 1 shl 30) then
        raise EAbort.Create('bad snapshot piece');
      Inc(Total, Pieces[I].Size);
    end;
    State := TakePart(Frame);
    State.SetPosition(0);
    if (State.DataSize <> Size) or ((BaseSequence <> 0) and ((Base = nil) or (Total <> Size))) then
      raise EAbort.Create('bad snapshot size');
    if BaseSequence <> 0 then
      XorPieces(Pieces, Base.Data, Base.DataSize, State.Data, State.DataSize);
    Result := State.ComputeCrc32 = Crc;
  finally
    if not Result then
    begin
      FreeAndNil(Head);
      FreeAndNil(ImageHead);
      FreeAndNil(State);
    end;
  end;
end;

end.
