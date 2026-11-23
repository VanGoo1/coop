unit CoopCommands;

{$I GameOptions.inc}

// Co-op network commands (checklists p3-goods, p3-equip): what a network client's human did in
// a screen between two snapshots, besides its ship's orders (CoopOrders). The client does it on
// its own copy of the galaxy as in single player and sends a command; the host checks it against
// its galaxy, which may have changed meanwhile (the host's own ranger or another client traded at
// the same market), and repeats it for that human as the active player. A refused command is
// undone on the client by the next snapshot.
//
// Format (little-endian; strings UTF-16 with a zero terminator):
//   u8 kind, u32 ship id of the human, then by kind
//   ckBuyGoods, ckSellGoods: location, u8 good (TGoodsIndex), i32 count, i32 unit price the
//     client saw
//   ckPriceNote: str key, str text (the market's prices as a note on the main panel)
//   ckBuyEquipment: location, u32 item id (in the location's equipment shop), i32 price paid
//   ckSellItem: location, u32 item id (in the human's hull, hold, artefacts or storage here),
//     i32 count (0: the whole item; else a stack is split and that many sold), i32 price got,
//     u8 flags (1: sold by "sell all", whose galaxy event has no location)
//   ckRepairHull, ckRefuel: location, i32 price paid
//   ckStoreTranclucator: u32 ship id of the human's tranclucator docked or landed with it
//   ckShipLayout: the human's items, u16 count and per item u32 id, u8 equipped,
//     u32 assigned slot; first the hull and the equipment (Inventory), then the artefacts
// A location is u8 kind (1 planet, 2 station, 0 none) and u32 id.

interface

uses
  EC_Buf,
  aItem,
  aPlayer,
  aShip;

const
  ckBuyGoods = 1;
  ckSellGoods = 2;
  ckPriceNote = 3;
  ckBuyEquipment = 4;
  ckSellItem = 5;
  ckRepairHull = 6;
  ckRefuel = 7;
  ckStoreTranclucator = 8;
  ckShipLayout = 9;

  sfSellAll = 1;

var
  // Set by the session while a dialog is open over the host's screen: a screen routine of the
  // host may then hold a slot of the shop grid (TemporaryShopSlots), so a command that has to
  // take the grid apart waits (ApplyHumanCommand's Later).
  ShopGridBusy: Boolean = False;

// A purchase (Buy) or sale of Count units of Good at the market where Human is (a planet or
// a station), at UnitPrice each; written before the trade is made.
procedure WriteGoodsTrade(Buffer: TBufEC; Human: TPlayer; Buy: Boolean; Good: Byte; Count, UnitPrice: Integer);

// The prices of a market saved as a note (the goods shop's "save prices" button).
procedure WritePriceNote(Buffer: TBufEC; Human: TPlayer; const Key, Text: WideString);

// Item bought from the equipment shop where Human is, for Price (ShopItemPurchasePrice).
procedure WriteEquipmentPurchase(Buffer: TBufEC; Human: TPlayer; Item: TItem; Price: Integer);

// Item of Human sold where it is for Price: whole (Count 0) or Count of a stack; Flags sf*.
procedure WriteItemSale(Buffer: TBufEC; Human: TPlayer; Item: TItem; Count, Price: Integer; Flags: Byte);

// The hangar's hull repair (Repair) or refuelling, Price paid.
procedure WriteHangarService(Buffer: TBufEC; Human: TPlayer; Repair: Boolean; Price: Integer);

// Human packs its tranclucator Ship into an artefact in its storage here.
procedure WriteStoreTranclucator(Buffer: TBufEC; Human: TPlayer; Ship: TShip);

// How Human's items are arranged: which are equipped, in which slots, in which order. Changed in
// the ship screen; the host takes it when Human has the same items.
procedure WriteShipLayout(Buffer: TBufEC; Human: TPlayer);

// Repeats a command for Human. False (and nothing changed) when it cannot apply; Text says
// what was done or why not. Later: nothing done, the command has to be tried again (ShopGridBusy).
function ApplyHumanCommand(Human: TPlayer; Buffer: TBufEC; out Text: UnicodeString; out Later: Boolean): Boolean;

implementation

uses
  Classes,
  SysUtils,
  GameDiagnostics,
  aMyFunction,
  Globals,
  GlobalsV,
  aConst,
  aGalaxy,
  aGalaxyEvent,
  aGalaxyStruct,
  aPlanet,
  aRuins,
  aScript,
  aTranclucator,
  fEquipmentShop,
  fHangar;

const
  LocationPlanet = 1;
  LocationStation = 2;

type
  ECommandLater = class(Exception);

var
  // The host's own ranger while a command is made as another human.
  HostPlayer: TPlayer;

function HumanLocation(Human: TPlayer): TObject;
begin
  if Human.IsOnPlanet then
    Result := Human.CurrentPlanet
  else if Human.DockedTo is TRuins then
    Result := Human.DockedTo
  else
    Result := nil;
end;

procedure WriteLocation(Buffer: TBufEC; Human: TPlayer);
begin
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
end;

// Reads a location and checks that Human is there; '' when it is.
function ReadLocation(Buffer: TBufEC; Human: TPlayer): UnicodeString;
var
  Kind: Byte;
  Id: Cardinal;
begin
  Result := '';
  Kind := Buffer.GetByte;
  Id := Buffer.GetUInt32;
  case Kind of
    LocationPlanet:
      if not Human.IsOnPlanet or (Human.CurrentPlanet.Id <> Id) then
        Result := 'the ranger is not on that planet';
    LocationStation:
      if not (Human.DockedTo is TRuins) or (Human.DockedTo.Id <> Id) then
        Result := 'the ranger is not docked to that station';
  else
    Result := WideFormat('unknown location kind %d', [Kind]);
  end;
end;

procedure WriteGoodsTrade(Buffer: TBufEC; Human: TPlayer; Buy: Boolean; Good: Byte; Count, UnitPrice: Integer);
begin
  if Buy then
    Buffer.AddByte(ckBuyGoods)
  else
    Buffer.AddByte(ckSellGoods);
  Buffer.AddDWord(Human.Id);
  WriteLocation(Buffer, Human);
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

procedure WriteEquipmentPurchase(Buffer: TBufEC; Human: TPlayer; Item: TItem; Price: Integer);
begin
  Buffer.AddByte(ckBuyEquipment);
  Buffer.AddDWord(Human.Id);
  WriteLocation(Buffer, Human);
  Buffer.AddDWord(Item.Id);
  Buffer.AddInt32(Price);
end;

procedure WriteItemSale(Buffer: TBufEC; Human: TPlayer; Item: TItem; Count, Price: Integer; Flags: Byte);
begin
  Buffer.AddByte(ckSellItem);
  Buffer.AddDWord(Human.Id);
  WriteLocation(Buffer, Human);
  Buffer.AddDWord(Item.Id);
  Buffer.AddInt32(Count);
  Buffer.AddInt32(Price);
  Buffer.AddByte(Flags);
end;

procedure WriteHangarService(Buffer: TBufEC; Human: TPlayer; Repair: Boolean; Price: Integer);
begin
  if Repair then
    Buffer.AddByte(ckRepairHull)
  else
    Buffer.AddByte(ckRefuel);
  Buffer.AddDWord(Human.Id);
  WriteLocation(Buffer, Human);
  Buffer.AddInt32(Price);
end;

procedure WriteStoreTranclucator(Buffer: TBufEC; Human: TPlayer; Ship: TShip);
begin
  Buffer.AddByte(ckStoreTranclucator);
  Buffer.AddDWord(Human.Id);
  Buffer.AddDWord(Ship.Id);
end;

procedure WriteItemList(Buffer: TBufEC; List: TObjectList);
var
  I: Integer;
  Item: TItem;
begin
  Buffer.AddWord(List.Count);
  for I := 0 to List.Count - 1 do
  begin
    Item := List[I];
    Buffer.AddDWord(Item.Id);
    if Item is TEquipment then
    begin
      Buffer.AddByte(TEquipment(Item).EquippedFlag);
      Buffer.AddDWord(TEquipment(Item).AssignedSlotData);
    end
    else
    begin
      Buffer.AddByte(0);
      Buffer.AddDWord(0);
    end;
  end;
end;

procedure WriteShipLayout(Buffer: TBufEC; Human: TPlayer);
begin
  Buffer.AddByte(ckShipLayout);
  Buffer.AddDWord(Human.Id);
  WriteItemList(Buffer, Human.Inventory);
  WriteItemList(Buffer, Human.Artefacts);
end;

function LocationName(Human: TPlayer): UnicodeString;
begin
  if Human.IsOnPlanet then
    Result := Human.CurrentPlanet.Name
  else
    Result := Human.DockedTo.Name;
end;

function ItemName(Item: TItem): UnicodeString;
begin
  Result := UnicodeString(Item.GetDisplayName);
end;

// Checks a trade against the host's galaxy; '' when it can be made.
function CheckGoodsTrade(Human: TPlayer; Buy: Boolean; Good: Byte; Count, UnitPrice: Integer): UnicodeString;
var
  Price: Integer;
begin
  Result := '';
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

{ The equipment shop of a location }

// The host's own screens keep the equipment shop of the place where the host's ranger is in a
// grid (TemporaryShopSlots, fEquipmentShop) while it is there; the location's list is empty
// meanwhile. TakeShopGrid puts the items back into the list when the grid is Location's, and
// ReturnShopGrid builds the grid again (and the shop screen, if it is open), with the host's
// ranger as the active player.
function GridHolds(Location: TObject): Boolean;
begin
  Result := (TemporaryShopSlots <> nil) and (Location <> nil)
      and ((Pointer(TemporaryShopPlanet) = Pointer(Location)) or (Pointer(TemporaryShopStation) = Pointer(Location)));
end;

// Before anything is changed: a command that will take the grid apart waits while it is busy.
procedure CheckShopGrid(Location: TObject);
begin
  if ShopGridBusy and GridHolds(Location) then
    raise ECommandLater.Create('a dialog is open over the host''s screen at that shop');
end;

function TakeShopGrid(Location: TObject): Boolean;
begin
  Result := GridHolds(Location);
  if not Result then
    Exit;
  LogGameMessage(gllInfo, 'net', 'The shop the host''s ranger is at is changed: its grid is built again');
  if CurrentScreenId = screenEquipmentShop then
  begin
    EquipmentShopScreen.RefreshItemInfo(nil);
    EquipmentShopScreen.ClearGoodsControls;
    EquipmentShopScreen.PreviewSlot := nil;
  end;
  RestoreTemporaryShopStock;
end;

procedure ReturnShopGrid(Taken: Boolean);
var
  Active: TPlayer;
begin
  if not Taken then
    Exit;
  Active := GetPlayer;
  SetActivePlayer(HostPlayer);
  try
    BuildTemporaryShopSlotGrid;
    if CurrentScreenId = screenEquipmentShop then
    begin
      EquipmentShopScreen.BuildGoodsControls;
      EquipmentShopScreen.UpdateScrollButtons;
    end;
  finally
    SetActivePlayer(Active);
  end;
end;

function ShopItems(Location: TObject): TList;
begin
  if Location is TPlanet then
    Result := TPlanet(Location).EquipmentShop
  else if Location is TRuins then
    Result := TRuins(Location).EquipmentShop
  else
    Result := nil;
end;

function FindListItem(List: TList; Id: Cardinal): Integer;
begin
  if List <> nil then
    for Result := 0 to List.Count - 1 do
      if TItem(List[Result]).Id = Id then
        Exit;
  Result := -1;
end;

// The purchase of the shop screen (TfEquipmentShop.ItemMouseUp) for Human, the active player.
function BuyEquipment(Human: TPlayer; ItemId: Cardinal; Price: Integer; out Text: UnicodeString): Boolean;
var
  Location: TObject;
  List: TList;
  Index, Cost: Integer;
  Item: TItem;
  Taken: Boolean;
begin
  Result := False;
  Location := HumanLocation(Human);
  CheckShopGrid(Location);
  Taken := TakeShopGrid(Location);
  try
    List := ShopItems(Location);
    Index := FindListItem(List, ItemId);
    if Index < 0 then
    begin
      Text := WideFormat('item %d is not in the shop', [ItemId]);
      Exit;
    end;
    Item := List[Index];
    Cost := ShopItemPurchasePrice(Item);
    Human.GetCargoFreeSpace;
    if Cost <> Price then
      Text := WideFormat('%s costs %d, the client paid %d', [ItemName(Item), Cost, Price])
    else if Human.Money < Cost then
      Text := WideFormat('%s costs %d, the ranger has %d', [ItemName(Item), Cost, Human.Money])
    else if not (Item is THull) and (Human.CargoFreeSpace < Item.Weight) then
      Text := WideFormat('%s weighs %d, the hold has %d free', [ItemName(Item), Item.Weight, Human.CargoFreeSpace])
    else
    begin
      List.Delete(Index);
      Text := WideFormat('bought %s at %s for %d', [ItemName(Item), LocationName(Human), Cost]);
      BuyShopItem(Item, nil);
      Result := True;
    end;
  finally
    ReturnShopGrid(Taken);
  end;
end;

{ Selling an item }

type
  TItemPlace = (ipNone, ipInventory, ipArtefacts, ipStorage);

// Where Human keeps the item with Id: its hull and equipment, its artefacts, or its storage at
// Location.
function FindHumanItem(Human: TPlayer; Location: TObject; Id: Cardinal; out Place: TItemPlace; out Index: Integer): TItem;
var
  I: Integer;
  Entry: PStorageEntry;
begin
  Result := nil;
  Place := ipNone;
  Index := FindListItem(Human.Inventory, Id);
  if Index >= 0 then
  begin
    Place := ipInventory;
    Exit(Human.Inventory[Index]);
  end;
  Index := FindListItem(Human.Artefacts, Id);
  if Index >= 0 then
  begin
    Place := ipArtefacts;
    Exit(Human.Artefacts[Index]);
  end;
  for I := 0 to Human.StorageEntries.Count - 1 do
  begin
    Entry := Human.StorageEntries[I];
    if (Entry.Item <> nil) and (Entry.Item.Id = Id) and (Entry.LocationOwner = Location) then
    begin
      Place := ipStorage;
      Index := I;
      Exit(Entry.Item);
    end;
  end;
  Index := -1;
end;

// The item leaves the place where the host keeps it, as the ship screen's pick-up does.
procedure TakeOutItem(Human: TPlayer; Item: TItem; Place: TItemPlace; Index: Integer);
var
  Entry: PStorageEntry;
begin
  case Place of
    ipInventory:
      begin
        if TEquipment(Item).EquippedFlag <> 0 then
          Human.UnequipItem(TEquipment(Item));
        Human.Inventory.Delete(Index);
        Human.RebuildEquipmentCache;
        Human.RefreshDerivedStats(True);
      end;
    ipArtefacts:
      begin
        if TEquipment(Item).EquippedFlag <> 0 then
          TEquipment(Item).Unequip;
        Human.Artefacts.Delete(Index);
        Human.RefreshDerivedStats(True);
      end;
    ipStorage:
      begin
        Entry := Human.StorageEntries[Index];
        Human.StorageEntries.Delete(Index);
        Entry.LocationOwner := nil;
        Entry.Item := nil;
        Dispose(Entry);
      end;
  end;
end;

// The sale of the ship screen's sale slot (TfShip2.SpecialSlot2Clicked) or its "sell all"
// (TfShip2.SellAllItems, Flags sfSellAll) for Human, the active player.
function SellItem(Human: TPlayer; ItemId: Cardinal; Count, Price: Integer; Flags: Byte; out Text: UnicodeString): Boolean;
var
  Location: TObject;
  Item: TItem;
  Part: TCountableItem;
  Place: TItemPlace;
  Index, Got: Integer;
  Event: TGalaxyEvent;
  Taken, Whole: Boolean;
begin
  Result := False;
  Location := HumanLocation(Human);
  CheckShopGrid(Location);
  if Human.IsOnPlanet and (Human.CurrentPlanet.GetRelationLevelToShip(Human) <= rlBad)
      and not Human.CurrentPlanet.IsMainPiratePlanet then
  begin
    Text := 'the planet does not trade with the ranger';
    Exit;
  end;
  Item := FindHumanItem(Human, Location, ItemId, Place, Index);
  if Item = nil then
  begin
    Text := WideFormat('the ranger has no item %d here', [ItemId]);
    Exit;
  end;
  if (Place = ipInventory) and (Index = 0) then
  begin
    Text := 'the ranger cannot sell the hull it flies';
    Exit;
  end;
  if Item.NoDropFlag > 0 then
  begin
    Text := WideFormat('%s cannot be dropped', [ItemName(Item)]);
    Exit;
  end;
  if (Flags and sfSellAll <> 0) and (Item.ScriptItem <> nil) and not TScriptItem(Item.ScriptItem).CanSell then
  begin
    Text := WideFormat('%s cannot be sold', [ItemName(Item)]);
    Exit;
  end;
  Whole := Count = 0;
  if not Whole then
  begin
    if not (Item is TCountableItem) or (Count < 1) or (Count > TCountableItem(Item).StackCount) then
    begin
      Text := WideFormat('%s: cannot sell %d of it', [ItemName(Item), Count]);
      Exit;
    end;
    Part := TCountableItem(Item).Split(Count);
    Got := Part.CalculateResaleValue(Human.GetEffectiveSkillLevel(psTrading));
    if Got <> Price then
    begin
      // Back as it was.
      Inc(TCountableItem(Item).StackCount, Part.StackCount);
      Part.Free;
      Text := WideFormat('%d of %s fetch %d, the client got %d', [Count, ItemName(Item), Got, Price]);
      Exit;
    end;
    Human.SetMoney(Human.Money + Got);
    Part.Free;
    Text := WideFormat('sold %d of %s at %s for %d', [Count, ItemName(Item), LocationName(Human), Got]);
    if TCountableItem(Item).StackCount > 0 then
      Exit(True);
    TakeOutItem(Human, Item, Place, Index);
    Item.Free;
    Exit(True);
  end;
  Got := Item.CalculateResaleValue(Human.GetEffectiveSkillLevel(psTrading));
  if Got <> Price then
  begin
    Text := WideFormat('%s fetches %d, the client got %d', [ItemName(Item), Got, Price]);
    Exit;
  end;
  TakeOutItem(Human, Item, Place, Index);
  Human.SetMoney(Human.Money + Got);
  if Item is TCountableItem then
    TCountableItem(Item).StackCount := 0;
  if not (Item is TCountableItem) then
  begin
    Event := AddGalaxyEvent('PlayerSellsEquipment');
    Event.AddData(Ord(Item.ItemType));
    Event.AddData(Item.CalculateResaleValue(Human.GetEffectiveSkillLevel(psTrading)));
    Event.AddData(Item.Weight);
    Event.AddData(Item.Id);
    if Flags and sfSellAll = 0 then
      if Human.CurrentPlanet <> nil then
      begin
        Event.AddData(0);
        Event.AddData(Human.CurrentPlanet.Id);
      end
      else if Human.DockedTo <> nil then
      begin
        Event.AddData(1);
        Event.AddData(Human.DockedTo.Id);
      end
      else
      begin
        Event.AddData(2);
        Event.AddData(0);
      end;
    Event.AddTextData(Item.GetDisplayName);
    Event.AddTextData(Item.GetCategoryConfigName);
  end;
  Text := WideFormat('sold %s at %s for %d', [ItemName(Item), LocationName(Human), Got]);
  if Item is TWeapon then
    TWeapon(Item).Target := nil;
  if (Item.ItemType = t_Hull) and (THull(Item).HullType = htSpecial) then
    Item.Free
  else if (Item.OwnerId in [oiMaloc..oiGaal, oiPirate])
      and ((Flags and sfSellAll <> 0) or not (Item is TArtefact))
      and (Item.ItemType in [t_Hull..t_CustomWeapon])
      and (not (Item is TWeapon) or (TWeapon(Item).GetWeaponInfo.Availability <> waNotSoldAndNodeRepair)) then
  begin
    Taken := TakeShopGrid(Location);
    try
      ShopItems(Location).Add(Item);
    finally
      ReturnShopGrid(Taken);
    end;
  end
  else
    Item.Free;
  Result := True;
end;

{ The hangar }

function HangarService(Human: TPlayer; Repair: Boolean; Price: Integer; out Text: UnicodeString): Boolean;
var
  Cost: Integer;
begin
  Result := False;
  if Repair then
  begin
    if Human.Money <= 0 then
      Exit(False);
    Cost := Human.GetHull.CalculateRepairCost;
    if Cost > Human.Money then
      Cost := Human.Money;
  end
  else
  begin
    Cost := Human.GetFullRefuelCost;
    if Cost > Human.Money then
    begin
      Text := WideFormat('refuelling costs %d, the ranger has %d', [Cost, Human.Money]);
      Exit;
    end;
  end;
  if Cost <> Price then
  begin
    Text := WideFormat('the service costs %d, the client paid %d', [Cost, Price]);
    Exit;
  end;
  if Repair then
  begin
    RepairHull;
    Text := WideFormat('hull repaired at %s for %d', [LocationName(Human), Cost]);
  end
  else
  begin
    RefuelTanks;
    Text := WideFormat('refuelled at %s for %d', [LocationName(Human), Cost]);
  end;
  Result := True;
end;

function StoreTranclucator(Human: TPlayer; ShipId: Cardinal; out Text: UnicodeString): Boolean;
var
  Ship: TObject;
begin
  Result := False;
  Ship := TObject(Galaxy.IdToShip(ShipId, False));
  if not (Ship is TTranclucator) or (TTranclucator(Ship).OwnerShip <> Human) then
    Text := WideFormat('ship %d is not the ranger''s tranclucator', [ShipId])
  else if (HumanLocation(Human) = nil)
      or ((TTranclucator(Ship).CurrentPlanet <> Human.CurrentPlanet) or (TTranclucator(Ship).DockedTo <> Human.DockedTo)) then
    Text := WideFormat('%s is not where the ranger is', [UnicodeString(TTranclucator(Ship).Name)])
  else if not TTranclucator(Ship).ConvertToStoredArtefact then
    Text := WideFormat('%s cannot be packed here', [UnicodeString(TTranclucator(Ship).Name)])
  else
  begin
    Text := WideFormat('tranclucator %d packed at %s', [ShipId, LocationName(Human)]);
    Result := True;
  end;
end;

{ The ship's layout }

type
  TLayoutEntry = record
    Item: TEquipment;
    Equipped: Byte;
    SlotData: Cardinal;
  end;
  TLayout = array of TLayoutEntry;

// Reads a list of the layout and finds each item in List; '' when List holds exactly them.
function ReadLayoutList(Buffer: TBufEC; List: TObjectList; out Layout: TLayout): UnicodeString;
var
  I, J, Count, Index: Integer;
  Id: Cardinal;
begin
  Result := '';
  Count := Buffer.GetWord;
  SetLength(Layout, Count);
  for I := 0 to Count - 1 do
  begin
    Id := Buffer.GetUInt32;
    Layout[I].Equipped := Buffer.GetByte;
    Layout[I].SlotData := Buffer.GetUInt32;
    Index := FindListItem(List, Id);
    if Index < 0 then
      Result := WideFormat('the ranger has no item %d', [Id])
    else if not (TObject(List[Index]) is TEquipment) then
      Result := WideFormat('item %d is not equipment', [Id])
    else
    begin
      Layout[I].Item := List[Index];
      for J := 0 to I - 1 do
        if Layout[J].Item = Layout[I].Item then
          Result := WideFormat('item %d twice', [Id]);
    end;
  end;
  if (Result = '') and (Count <> List.Count) then
    Result := WideFormat('the client has %d items, the host %d', [Count, List.Count]);
end;

// Arranges List as Layout says and returns how many items changed: those to be taken off are
// taken off first, as in the ship screen (TfShip2.EquipmentSlotMouseDown, ArtefactSlotMouseDown).
function ArrangeList(List: TObjectList; const Layout: TLayout): Integer;
var
  I: Integer;
  Item: TEquipment;
begin
  Result := 0;
  for I := 0 to High(Layout) do
  begin
    Item := Layout[I].Item;
    if (List.IndexOf(Item) <> I) or (Item.EquippedFlag <> Layout[I].Equipped) or (Item.AssignedSlotData <> Layout[I].SlotData) then
    begin
      Inc(Result);
      if Item is TWeapon then
        TWeapon(Item).Target := nil;
    end;
    if (Item.EquippedFlag <> 0) and (Layout[I].Equipped = 0) then
      Item.Unequip;
  end;
  for I := 0 to High(Layout) do
  begin
    List.Move(List.IndexOf(Layout[I].Item), I);
    Layout[I].Item.AssignedSlotData := Layout[I].SlotData;
  end;
  for I := 0 to High(Layout) do
    if (Layout[I].Item.EquippedFlag = 0) and (Layout[I].Equipped <> 0) then
      Layout[I].Item.Equip;
end;

function ApplyShipLayout(Human: TPlayer; Buffer: TBufEC; out Text: UnicodeString): Boolean;
var
  Equipment, Artefacts: TLayout;
  Changed: Integer;
begin
  Result := False;
  Text := ReadLayoutList(Buffer, Human.Inventory, Equipment);
  if Text = '' then
    Text := ReadLayoutList(Buffer, Human.Artefacts, Artefacts);
  if (Text = '') and ((Length(Equipment) = 0) or (Equipment[0].Item <> Human.GetHull)) then
    Text := 'the hull is not first';
  if Text <> '' then
    Exit;
  Changed := ArrangeList(Human.Inventory, Equipment) + ArrangeList(Human.Artefacts, Artefacts);
  Human.RebuildEquipmentCache;
  Human.RefreshDerivedStats(True);
  Text := WideFormat('layout of %d items and %d artefacts, %d changed', [Length(Equipment), Length(Artefacts), Changed]);
  Result := True;
end;

function ApplyHumanCommand(Human: TPlayer; Buffer: TBufEC; out Text: UnicodeString; out Later: Boolean): Boolean;
var
  Kind, Good, Flags: Byte;
  Id, ItemId: Cardinal;
  Count, UnitPrice, Price: Integer;
  Key, Note: WideString;
  Buy, Repair: Boolean;
  Active: TPlayer;
begin
  Result := False;
  Later := False;
  Active := GetPlayer;
  HostPlayer := Active;
  try
    Kind := Buffer.GetByte;
    Id := Buffer.GetUInt32;
    if Id <> Human.Id then
      raise Exception.CreateFmt('command for ship %d, the human is %d', [Id, Human.Id]);
    // Every command is made as the active player, as the client made it: the planet's events,
    // the scripts, the achievements and the anti-tamper checks ask GetPlayer.
    SetActivePlayer(Human);
    try
      case Kind of
        ckBuyGoods, ckSellGoods:
          begin
            Buy := Kind = ckBuyGoods;
            Text := ReadLocation(Buffer, Human);
            Good := Buffer.GetByte;
            Count := Buffer.GetInt32;
            UnitPrice := Buffer.GetInt32;
            if Text = '' then
              Text := CheckGoodsTrade(Human, Buy, Good, Count, UnitPrice);
            if Text <> '' then
              Exit;
            if Buy then
              Human.BuyGoodsFromLocation(Good, Count)
            else
              Human.SellGoodsToLocation(Good, Count);
            if Buy then
              Text := 'bought'
            else
              Text := 'sold';
            Text := WideFormat('%s %d of %s at %s for %d each', [Text, Count,
                UnicodeString(GoodsMarket[Good].TradeName), LocationName(Human), UnitPrice]);
            Result := True;
          end;
        ckPriceNote:
          begin
            Key := Buffer.ReadWideString;
            Note := Buffer.ReadWideString;
            AddOrUpdatePlayerBubbleFor(Human, pmUserNote, Galaxy.CurrentTurn, Note, Key);
            Text := 'price note ' + UnicodeString(Key);
            Result := True;
          end;
        ckBuyEquipment:
          begin
            Text := ReadLocation(Buffer, Human);
            ItemId := Buffer.GetUInt32;
            Price := Buffer.GetInt32;
            if Text = '' then
              Result := BuyEquipment(Human, ItemId, Price, Text);
          end;
        ckSellItem:
          begin
            Text := ReadLocation(Buffer, Human);
            ItemId := Buffer.GetUInt32;
            Count := Buffer.GetInt32;
            Price := Buffer.GetInt32;
            Flags := Buffer.GetByte;
            if Text = '' then
              Result := SellItem(Human, ItemId, Count, Price, Flags, Text);
          end;
        ckRepairHull, ckRefuel:
          begin
            Repair := Kind = ckRepairHull;
            Text := ReadLocation(Buffer, Human);
            Price := Buffer.GetInt32;
            if Text = '' then
              Result := HangarService(Human, Repair, Price, Text);
            if not Result and (Text = '') then
              Text := 'the ranger has no money';
          end;
        ckStoreTranclucator:
          Result := StoreTranclucator(Human, Buffer.GetUInt32, Text);
        ckShipLayout:
          Result := ApplyShipLayout(Human, Buffer, Text);
      else
        raise Exception.CreateFmt('unknown command %d', [Kind]);
      end;
    finally
      SetActivePlayer(Active);
    end;
  except
    on E: ECommandLater do
    begin
      Text := UnicodeString(E.Message);
      Later := True;
      Result := False;
    end;
    on E: Exception do
    begin
      Text := UnicodeString(E.Message);
      Result := False;
    end;
  end;
end;

end.
