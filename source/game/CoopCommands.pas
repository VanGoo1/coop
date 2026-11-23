unit CoopCommands;

{$I GameOptions.inc}

// Co-op network commands (checklist p3-goods): what a network client's human did in a screen
// between two snapshots, besides its ship's orders (CoopOrders). The client does it on its own
// copy of the galaxy as in single player and sends a command; the host checks it against its
// galaxy, which may have changed meanwhile (the host's own ranger or another client traded at
// the same market), and repeats it for that human. A refused command is undone on the client by
// the next snapshot.
//
// Format (little-endian; strings UTF-16 with a zero terminator):
//   u8 kind, u32 ship id of the human, then by kind
//   ckBuyGoods, ckSellGoods: u8 location kind (1 planet, 2 station), u32 location id,
//     u8 good (TGoodsIndex), i32 count, i32 unit price the client saw
//   ckPriceNote: str key, str text (the market's prices as a note on the main panel)

interface

uses
  EC_Buf,
  aPlayer;

const
  ckBuyGoods = 1;
  ckSellGoods = 2;
  ckPriceNote = 3;

// A purchase (Buy) or sale of Count units of Good at the market where Human is (a planet or
// a station), at UnitPrice each; written before the trade is made.
procedure WriteGoodsTrade(Buffer: TBufEC; Human: TPlayer; Buy: Boolean; Good: Byte; Count, UnitPrice: Integer);

// The prices of a market saved as a note (the goods shop's "save prices" button).
procedure WritePriceNote(Buffer: TBufEC; Human: TPlayer; const Key, Text: WideString);

// Repeats a command for Human. False (and nothing changed) when it cannot apply; Text says
// what was done or why not.
function ApplyHumanCommand(Human: TPlayer; Buffer: TBufEC; out Text: UnicodeString): Boolean;

implementation

uses
  SysUtils,
  Globals,
  aConst,
  aGalaxy,
  aGalaxyStruct,
  aPlanet,
  aRuins,
  aShip;

const
  LocationPlanet = 1;
  LocationStation = 2;

procedure WriteGoodsTrade(Buffer: TBufEC; Human: TPlayer; Buy: Boolean; Good: Byte; Count, UnitPrice: Integer);
begin
  if Buy then
    Buffer.AddByte(ckBuyGoods)
  else
    Buffer.AddByte(ckSellGoods);
  Buffer.AddDWord(Human.Id);
  if Human.IsOnPlanet then
  begin
    Buffer.AddByte(LocationPlanet);
    Buffer.AddDWord(Human.CurrentPlanet.Id);
  end
  else if Human.DockedTo is TRuins then
  begin
    Buffer.AddByte(LocationStation);
    Buffer.AddDWord(Human.DockedTo.Id);
  end
  else
  begin
    Buffer.AddByte(0);
    Buffer.AddDWord(0);
  end;
  Buffer.AddByte(Good);
  Buffer.AddInt32(Count);
  Buffer.AddInt32(UnitPrice);
end;

procedure WritePriceNote(Buffer: TBufEC; Human: TPlayer; const Key, Text: WideString);
begin
  Buffer.AddByte(ckPriceNote);
  Buffer.AddDWord(Human.Id);
  Buffer.AddWideStringZ(Key);
  Buffer.AddWideStringZ(Text);
end;

function LocationName(Human: TPlayer): UnicodeString;
begin
  if Human.IsOnPlanet then
    Result := Human.CurrentPlanet.Name
  else
    Result := Human.DockedTo.Name;
end;

// Checks a trade against the host's galaxy; '' when it can be made.
function CheckGoodsTrade(Human: TPlayer; Buy: Boolean; LocationKind: Byte; LocationId: Cardinal;
    Good: Byte; Count, UnitPrice: Integer): UnicodeString;
var
  Price: Integer;
begin
  Result := '';
  case LocationKind of
    LocationPlanet:
      if not Human.IsOnPlanet or (Human.CurrentPlanet.Id <> LocationId) then
        Exit('the ranger is not on that planet');
    LocationStation:
      if not (Human.DockedTo is TRuins) or (Human.DockedTo.Id <> LocationId) then
        Exit('the ranger is not docked to that station');
  else
    Exit(WideFormat('unknown market kind %d', [LocationKind]));
  end;
  if Good > High(TGoodsIndex) then
    Exit(WideFormat('unknown good %d', [Good]));
  if Count <= 0 then
    Exit(WideFormat('count %d', [Count]));
  if Buy then
  begin
    Price := Human.ShopGoodsPurchasePrice(Good, nil);
    if Price <> UnitPrice then
      Exit(WideFormat('the price is %d, the client saw %d', [Price, UnitPrice]));
    if Human.GetLocationGoodsEntry(Good).Count < Count then
      Exit(WideFormat('the market has %d', [Human.GetLocationGoodsEntry(Good).Count]));
    if Int64(Price) * Count > Human.Money then
      Exit(WideFormat('%d units cost %d, the ranger has %d', [Count, Int64(Price) * Count, Human.Money]));
    if Human.GetCargoFreeSpace < Count then
      Exit(WideFormat('the hold has %d free', [Human.GetCargoFreeSpace]));
  end
  else
  begin
    Price := Human.ShopGoodsSellPrice(Good, nil);
    if Price <> UnitPrice then
      Exit(WideFormat('the price is %d, the client saw %d', [Price, UnitPrice]));
    if Human.CargoGoods[Good].Count < Count then
      Exit(WideFormat('the hold has %d', [Human.CargoGoods[Good].Count]));
  end;
end;

function ApplyHumanCommand(Human: TPlayer; Buffer: TBufEC; out Text: UnicodeString): Boolean;
var
  Kind, LocationKind, Good: Byte;
  Id, LocationId: Cardinal;
  Count, UnitPrice: Integer;
  Key, Note: WideString;
  Buy: Boolean;
  Active: TPlayer;
begin
  Result := False;
  try
    Kind := Buffer.GetByte;
    Id := Buffer.GetUInt32;
    if Id <> Human.Id then
      raise Exception.CreateFmt('command for ship %d, the human is %d', [Id, Human.Id]);
    case Kind of
      ckBuyGoods, ckSellGoods:
        begin
          Buy := Kind = ckBuyGoods;
          LocationKind := Buffer.GetByte;
          LocationId := Buffer.GetUInt32;
          Good := Buffer.GetByte;
          Count := Buffer.GetInt32;
          UnitPrice := Buffer.GetInt32;
          Text := CheckGoodsTrade(Human, Buy, LocationKind, LocationId, Good, Count, UnitPrice);
          if Text <> '' then
            Exit;
          // The trade is made as the active player, as the client made it: the planet's
          // events, the scripts and the anti-tamper checks ask GetPlayer.
          Active := GetPlayer;
          SetActivePlayer(Human);
          try
            if Buy then
              Human.BuyGoodsFromLocation(Good, Count)
            else
              Human.SellGoodsToLocation(Good, Count);
          finally
            SetActivePlayer(Active);
          end;
          if Buy then
            Text := 'bought'
          else
            Text := 'sold';
          Text := WideFormat('%s %d of %s at %s for %d each', [Text, Count,
              UnicodeString(GoodsMarket[Good].TradeName), LocationName(Human), UnitPrice]);
        end;
      ckPriceNote:
        begin
          Key := Buffer.ReadWideString;
          Note := Buffer.ReadWideString;
          AddOrUpdatePlayerBubbleFor(Human, pmUserNote, Galaxy.CurrentTurn, Note, Key);
          Text := 'price note ' + UnicodeString(Key);
        end;
    else
      raise Exception.CreateFmt('unknown command %d', [Kind]);
    end;
    Result := True;
  except
    on E: Exception do
      Text := UnicodeString(E.Message);
  end;
end;

end.
