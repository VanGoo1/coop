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
//   ckStoreTranclucator: u32 ship id of the human's tranclucator docked or landed with it,
//     u32 id of the artefact the client packed it into
//   ckShipLayout: what the human has: the hull and the equipment (Inventory), the artefacts,
//     each a u16 count and possessions; per good i32 count, i32 total cost in the hold; the
//     storage's owner (u8 kind: 1 planet, 2 the ship docked to, 0 none; u32 id) and its
//     entries there, u16 count and per entry i32 slot and a possession
//   ckRepairItems: location, i32 money paid, i32 nodes (protoplasm) used, u16 count and u32 ids
//     of the items repaired (the ship screen's special slot 1 or its "repair all")
//   ckBuyFuel: location, u32 id of the human's tanks or cistern, i32 units, i32 price paid
//   ckBuyMissiles: location, u32 id of the human's weapon, i32 missiles, i32 price paid
//   ckTrainSkill: u8 skill (TPilotSkill)
//   ckItemAction: u8 action (ia*), u32 source (an item id; for iaGoodsOnItem the good), i32 count
//     (iaGoodsOnItem: the units offered to the target), i32 held (iaGoodsOnItem: the units taken
//     up), u32 target item id (0 none), i32 the result the client's scripts gave (iaUse: sent
//     before the item's code runs, 0)
//   ckEquipmentSet: u8 configuration (0..9), u8 flags (ec*)
// A location is u8 kind (1 planet, 2 station, 0 none) and u32 id. A possession is u8 kind:
//   pkGoods (storage only): u8 good, i32 quantity, i32 cost; else u32 item id, u8 equipped,
//   u32 assigned slot, then for pkCountable u8 item type, str config block, i32 dominator
//   series, i32 units, for pkFuel (tanks, cistern) i32 fuel, for pkPlain nothing.
// Ids of items a client made since its snapshot are noted on the host (ForgetClientItemIds).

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
  ckRepairItems = 10;
  ckBuyFuel = 11;
  ckBuyMissiles = 12;
  ckTrainSkill = 13;
  ckItemAction = 14;
  ckEquipmentSet = 15;

  sfSellAll = 1;

  // What the ship screen did with an item taken up (ckItemAction).
  iaMicroModule = 1;      // a micromodule built into the target
  iaOnItem = 2;           // the item used on the target: the two items' scripts
  iaGoodsOnItem = 3;      // goods used on the target: its script
  iaUse = 4;              // the item's "use" code
  iaHullFromStorage = 5;  // a hull from the storage here replaces the ship's hull
  iaDrop = 6;             // the item thrown out (count: of a stack, 0 the whole item)
  iaDropGoods = 7;        // count units of the good thrown out (held 1: taken from storage)

  // ckEquipmentSet flags.
  ecSaveOnly = 1;         // Ctrl+digit: the equipment kept as the configuration
  ecNoApply = 2;          // chosen with Ctrl held: not put on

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

// The ship screen's repairs: Items mended for Price, Nodes of protoplasm used.
procedure WriteRepair(Buffer: TBufEC; Human: TPlayer; const Items: array of TItem; Price, Nodes: Integer);

// Units of fuel bought into Item (tanks or a cistern) for Price.
procedure WriteFuelPurchase(Buffer: TBufEC; Human: TPlayer; Item: TItem; Units, Price: Integer);

// Missiles bought for Weapon for Price.
procedure WriteMissilePurchase(Buffer: TBufEC; Human: TPlayer; Weapon: TItem; Count, Price: Integer);

// Human trained Skill with its free experience.
procedure WriteSkillTraining(Buffer: TBufEC; Human: TPlayer; Skill: Byte);

// Something the ship screen did with an item taken up (ia*): Source is the item (nil for goods),
// Good, Count and Held the goods, Target the item it was used on (nil none), Outcome the result of
// the client's scripts.
procedure WriteItemAction(Buffer: TBufEC; Human: TPlayer; Action: Byte; Source: TItem; Good: Byte;
    Count, Held: Integer; Target: TItem; Outcome: Integer);

// The ship screen's equipment configuration Index chosen or kept (Flags ec*).
procedure WriteEquipmentSet(Buffer: TBufEC; Human: TPlayer; Index, Flags: Byte);

// Item has a script that may answer being used on another item or having one used on it (its
// script item, or an artefact's or useless item's action code).
function ItemHasActionCode(Item: TItem): Boolean;

// Human has packed its tranclucator Ship into an artefact in its storage here.
procedure WriteStoreTranclucator(Buffer: TBufEC; Human: TPlayer; Ship: TShip);

// Human's client has loaded a snapshot (nil: every client): the ids of items it made before are
// gone.
procedure ForgetClientItemIds(Human: TPlayer);

// How Human's items are arranged: which are equipped, in which slots, in which order. Changed in
// the ship screen; the host takes it when Human has the same items.
procedure WriteShipLayout(Buffer: TBufEC; Human: TPlayer);

// Repeats a command for Human. False (and nothing changed) when it cannot apply; Text says
// what was done or why not. Later: nothing done, the command has to be tried again (ShopGridBusy).
function ApplyHumanCommand(Human: TPlayer; Buffer: TBufEC; out Text: UnicodeString; out Later: Boolean): Boolean;

implementation

uses
  Classes,
  Math,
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
  SE_Space,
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

procedure WriteRepair(Buffer: TBufEC; Human: TPlayer; const Items: array of TItem; Price, Nodes: Integer);
var
  I: Integer;
begin
  Buffer.AddByte(ckRepairItems);
  Buffer.AddDWord(Human.Id);
  WriteLocation(Buffer, Human);
  Buffer.AddInt32(Price);
  Buffer.AddInt32(Nodes);
  Buffer.AddWord(Length(Items));
  for I := 0 to High(Items) do
    Buffer.AddDWord(Items[I].Id);
end;

procedure WriteFuelPurchase(Buffer: TBufEC; Human: TPlayer; Item: TItem; Units, Price: Integer);
begin
  Buffer.AddByte(ckBuyFuel);
  Buffer.AddDWord(Human.Id);
  WriteLocation(Buffer, Human);
  Buffer.AddDWord(Item.Id);
  Buffer.AddInt32(Units);
  Buffer.AddInt32(Price);
end;

procedure WriteMissilePurchase(Buffer: TBufEC; Human: TPlayer; Weapon: TItem; Count, Price: Integer);
begin
  Buffer.AddByte(ckBuyMissiles);
  Buffer.AddDWord(Human.Id);
  WriteLocation(Buffer, Human);
  Buffer.AddDWord(Weapon.Id);
  Buffer.AddInt32(Count);
  Buffer.AddInt32(Price);
end;

procedure WriteSkillTraining(Buffer: TBufEC; Human: TPlayer; Skill: Byte);
begin
  Buffer.AddByte(ckTrainSkill);
  Buffer.AddDWord(Human.Id);
  Buffer.AddByte(Skill);
end;

procedure WriteItemAction(Buffer: TBufEC; Human: TPlayer; Action: Byte; Source: TItem; Good: Byte;
    Count, Held: Integer; Target: TItem; Outcome: Integer);
begin
  Buffer.AddByte(ckItemAction);
  Buffer.AddDWord(Human.Id);
  Buffer.AddByte(Action);
  if Source <> nil then
    Buffer.AddDWord(Source.Id)
  else
    Buffer.AddDWord(Good);
  Buffer.AddInt32(Count);
  Buffer.AddInt32(Held);
  if Target <> nil then
    Buffer.AddDWord(Target.Id)
  else
    Buffer.AddDWord(0);
  Buffer.AddInt32(Outcome);
end;

procedure WriteEquipmentSet(Buffer: TBufEC; Human: TPlayer; Index, Flags: Byte);
begin
  Buffer.AddByte(ckEquipmentSet);
  Buffer.AddDWord(Human.Id);
  Buffer.AddByte(Index);
  Buffer.AddByte(Flags);
end;

function ItemHasActionCode(Item: TItem): Boolean;
begin
  Result := (Item <> nil)
      and ((Item.ScriptItem <> nil)
          or ((Item is TArtefact) and (TArtefact(Item).GetActionCode <> nil))
          or ((Item is TUselessItem) and (TUselessItem(Item).GetActionCode <> nil)));
end;

// The packed tranclucator Ship in Human's storage, nil if there is none.
function PackedTranclucator(Human: TPlayer; Ship: TObject): TItem;
var
  I: Integer;
  Entry: PStorageEntry;
begin
  for I := 0 to Human.StorageEntries.Count - 1 do
  begin
    Entry := Human.StorageEntries[I];
    if (Entry.Item is TArtefactTranclucator) and (TArtefactTranclucator(Entry.Item).Ship = Ship) then
      Exit(Entry.Item);
  end;
  Result := nil;
end;

procedure WriteStoreTranclucator(Buffer: TBufEC; Human: TPlayer; Ship: TShip);
var
  Artefact: TItem;
begin
  Buffer.AddByte(ckStoreTranclucator);
  Buffer.AddDWord(Human.Id);
  Buffer.AddDWord(Ship.Id);
  Artefact := PackedTranclucator(Human, Ship);
  if Artefact <> nil then
    Buffer.AddDWord(Artefact.Id)
  else
    Buffer.AddDWord(0);
end;

{ Item ids made on a client }

// A client makes items of its own between two snapshots (a stack split in the ship screen, a
// packed tranclucator); their ids come from its copy of Galaxy.NextItemId and need not match the
// host's. The host notes which of its items such an id stands for, until that client loads the
// next snapshot.
type
  TItemAlias = record
    HumanId, ClientId, HostId: Cardinal;
  end;

var
  Aliases: array of TItemAlias;

procedure ForgetClientItemIds(Human: TPlayer);
var
  I, Kept: Integer;
begin
  Kept := 0;
  for I := 0 to High(Aliases) do
    if (Human <> nil) and (Aliases[I].HumanId <> Human.Id) then
    begin
      Aliases[Kept] := Aliases[I];
      Inc(Kept);
    end;
  SetLength(Aliases, Kept);
end;

procedure NoteClientItemId(Human: TPlayer; ClientId, HostId: Cardinal);
var
  I: Integer;
begin
  for I := 0 to High(Aliases) do
    if (Aliases[I].HumanId = Human.Id) and (Aliases[I].ClientId = ClientId) then
    begin
      if Aliases[I].HostId <> HostId then
        LogGameMessage(gllInfo, 'net', WideFormat('Item %d of %s''s client is now the host''s item %d', [ClientId, UnicodeString(Human.Name), HostId]));
      Aliases[I].HostId := HostId;
      Exit;
    end;
  LogGameMessage(gllInfo, 'net', WideFormat('Item %d of %s''s client is the host''s item %d', [ClientId, UnicodeString(Human.Name), HostId]));
  SetLength(Aliases, Length(Aliases) + 1);
  Aliases[High(Aliases)].HumanId := Human.Id;
  Aliases[High(Aliases)].ClientId := ClientId;
  Aliases[High(Aliases)].HostId := HostId;
end;

function HostItemId(Human: TPlayer; Id: Cardinal): Cardinal;
var
  I: Integer;
begin
  for I := 0 to High(Aliases) do
    if (Aliases[I].HumanId = Human.Id) and (Aliases[I].ClientId = Id) then
      Exit(Aliases[I].HostId);
  Result := Id;
end;

{ The ship's layout: writing }

const
  pkPlain = 0;
  pkCountable = 1;
  pkFuel = 2;
  pkGoods = 3;

  lpInventory = 0;
  lpArtefacts = 1;
  lpStorage = 2;

  OwnerPlanet = 1;
  OwnerDockedShip = 2;

// Where Human's storage is open: the planet it is landed on or the ship it is docked to
// (TfShip2.GetLocalStorageOwner).
function StorageOwner(Human: TPlayer): TObject;
begin
  if Human.IsOnPlanet then
    Result := Human.CurrentPlanet
  else if Human.IsDockedToShip then
    Result := Human.DockedTo
  else
    Result := nil;
end;

function PossessionKind(Item: TItem): Byte;
begin
  if Item is TGoods then
    Result := pkGoods
  else if Item is TCountableItem then
    Result := pkCountable
  else if (Item is TFuelTanks) or (Item is TCistern) then
    Result := pkFuel
  else
    Result := pkPlain;
end;

function ItemFuel(Item: TItem): Integer;
begin
  if Item is TFuelTanks then
    Result := TFuelTanks(Item).Fuel
  else if Item is TCistern then
    Result := TCistern(Item).Fuel
  else
    Result := 0;
end;

procedure WritePossession(Buffer: TBufEC; Item: TItem);
var
  Kind: Byte;
begin
  Kind := PossessionKind(Item);
  Buffer.AddByte(Kind);
  if Kind = pkGoods then
  begin
    Buffer.AddByte(Byte(Item.ItemType));
    Buffer.AddInt32(TGoods(Item).Quantity);
    Buffer.AddInt32(Item.Cost);
    Exit;
  end;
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
  case Kind of
    pkCountable:
      begin
        Buffer.AddByte(Byte(Item.ItemType));
        Buffer.AddWideStringZ(TCountableItem(Item).ConfigBlockName);
        Buffer.AddInt32(Ord(TCountableItem(Item).DominatorSeries));
        Buffer.AddInt32(TCountableItem(Item).StackCount);
      end;
    pkFuel:
      Buffer.AddInt32(ItemFuel(Item));
  end;
end;

procedure WriteItemList(Buffer: TBufEC; List: TObjectList);
var
  I: Integer;
begin
  Buffer.AddWord(List.Count);
  for I := 0 to List.Count - 1 do
    WritePossession(Buffer, List[I]);
end;

procedure WriteShipLayout(Buffer: TBufEC; Human: TPlayer);
var
  Good: TGoodsIndex;
  Owner: TObject;
  Entry: PStorageEntry;
  I, Count: Integer;
begin
  Buffer.AddByte(ckShipLayout);
  Buffer.AddDWord(Human.Id);
  WriteItemList(Buffer, Human.Inventory);
  WriteItemList(Buffer, Human.Artefacts);
  for Good := Low(TGoodsIndex) to High(TGoodsIndex) do
  begin
    Buffer.AddInt32(Human.CargoGoods[Good].Count);
    Buffer.AddInt32(Human.CargoGoods[Good].TotalCost);
  end;
  Owner := StorageOwner(Human);
  if Owner is TPlanet then
  begin
    Buffer.AddByte(OwnerPlanet);
    Buffer.AddDWord(TPlanet(Owner).Id);
  end
  else if Owner is TShip then
  begin
    Buffer.AddByte(OwnerDockedShip);
    Buffer.AddDWord(TShip(Owner).Id);
  end
  else
  begin
    Buffer.AddByte(0);
    Buffer.AddDWord(0);
  end;
  Count := 0;
  if Owner <> nil then
    for I := 0 to Human.StorageEntries.Count - 1 do
      if PStorageEntry(Human.StorageEntries[I]).LocationOwner = Owner then
        Inc(Count);
  Buffer.AddWord(Count);
  if Owner <> nil then
    for I := 0 to Human.StorageEntries.Count - 1 do
    begin
      Entry := Human.StorageEntries[I];
      if Entry.LocationOwner = Owner then
      begin
        Buffer.AddInt32(Entry.SlotIndex);
        WritePossession(Buffer, Entry.Item);
      end;
    end;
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
  Id := HostItemId(Human, Id);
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

function StoreTranclucator(Human: TPlayer; ShipId, ClientArtefactId: Cardinal; out Text: UnicodeString): Boolean;
var
  Ship: TObject;
  Artefact: TItem;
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
    Artefact := PackedTranclucator(Human, Ship);
    if (Artefact <> nil) and (ClientArtefactId <> 0) then
      NoteClientItemId(Human, ClientArtefactId, Artefact.Id);
    Result := True;
  end;
end;

{ The ship screen's services }

// A planet that dislikes the ranger serves it not (TfShip2.SpecialSlot1Clicked and the others).
function PlanetRefuses(Human: TPlayer): Boolean;
begin
  Result := Human.IsOnPlanet and (Human.CurrentPlanet.GetRelationLevelToShip(Human) <= rlBad)
      and not Human.CurrentPlanet.IsMainPiratePlanet;
end;

function IsNodeWeapon(Item: TItem): Boolean;
begin
  Result := (Item is TWeapon) and (TWeapon(Item).GetWeaponInfo.Availability = waNotSoldAndNodeRepair);
end;

// Special slot 1 (one item, taken up) and "repair all" (TfShip2.RepairAllClicked): a node
// weapon needs a place that repairs artefacts and protoplasm, a quarter of a percent of its cost.
function RepairItems(Human: TPlayer; Buffer: TBufEC; out Text: UnicodeString): Boolean;
var
  Location: TObject;
  Price, Nodes, Count, I, Index, Cost, NodeCost, Expected: Integer;
  Items: array of TEquipment;
  Item: TItem;
  Place: TItemPlace;
begin
  Result := False;
  Text := ReadLocation(Buffer, Human);
  Price := Buffer.GetInt32;
  Nodes := Buffer.GetInt32;
  Count := Buffer.GetWord;
  SetLength(Items, Count);
  Location := HumanLocation(Human);
  for I := 0 to Count - 1 do
  begin
    Item := FindHumanItem(Human, Location, Buffer.GetUInt32, Place, Index);
    if (Text = '') and not (Item is TEquipment) then
      Text := 'the ranger has no such item here';
    Items[I] := TEquipment(Item);
  end;
  if Text <> '' then
    Exit;
  if PlanetRefuses(Human) then
  begin
    Text := 'the planet does not trade with the ranger';
    Exit;
  end;
  Cost := 0;
  NodeCost := 0;
  for I := 0 to Count - 1 do
  begin
    if not Items[I].NeedsRepair then
      Text := WideFormat('%s needs no repair', [ItemName(Items[I])])
    else if not Human.CanRepairEquipmentTech(Items[I]) then
      Text := WideFormat('%s is too advanced to repair', [ItemName(Items[I])])
    else if ((Items[I] is TArtefact) or IsNodeWeapon(Items[I])) and not Human.CanRepairArtefactsAtLocation then
      Text := WideFormat('%s cannot be repaired here', [ItemName(Items[I])]);
    if Text <> '' then
      Exit;
    if IsNodeWeapon(Items[I]) then
      Inc(NodeCost, Items[I].CalculateRepairCost)
    else
      Inc(Cost, Items[I].CalculateRepairCost);
  end;
  Expected := 0;
  if NodeCost > 0 then
    Expected := Max(1, Round(NodeCost * 0.0025));
  if Cost + NodeCost <> Price then
    Text := WideFormat('the repair costs %d, the client paid %d', [Cost + NodeCost, Price])
  else if Nodes <> Expected then
    Text := WideFormat('the repair needs %d nodes, the client used %d', [Expected, Nodes])
  else if Human.Money < Price then
    Text := WideFormat('the repair costs %d, the ranger has %d', [Price, Human.Money])
  else if Human.GetAvailableNodeCount(Human) < Nodes then
    Text := WideFormat('the repair needs %d nodes, the ranger has %d', [Nodes, Human.GetAvailableNodeCount(Human)]);
  if Text <> '' then
    Exit;
  Human.ConsumeAvailableNodes(Nodes, Human);
  Human.SetMoney(Human.Money - Price);
  for I := 0 to Count - 1 do
    Items[I].Repair;
  Human.RefreshDerivedStats(True);
  Text := WideFormat('%d items repaired at %s for %d and %d nodes', [Count, LocationName(Human), Price, Nodes]);
  Result := True;
end;

// Special slot 3: fuel into tanks or a cistern taken up, missiles for a weapon taken up.
function BuyFuelOrMissiles(Human: TPlayer; Missiles: Boolean; Buffer: TBufEC; out Text: UnicodeString): Boolean;
var
  Item: TItem;
  Place: TItemPlace;
  Index, Units, Price, Cost, Room: Integer;
  UnitPrice: Single;
  Owner: TOwnerId;
begin
  Result := False;
  Text := ReadLocation(Buffer, Human);
  Item := FindHumanItem(Human, HumanLocation(Human), Buffer.GetUInt32, Place, Index);
  Units := Buffer.GetInt32;
  Price := Buffer.GetInt32;
  if Text <> '' then
    Exit;
  if Item = nil then
  begin
    Text := 'the ranger has no such item here';
    Exit;
  end;
  if Missiles then
  begin
    if not (Item is TWeapon) or not (TWeapon(Item).GetWeaponInfo.ShotType in [wstTorpedo..wstRocket]) then
    begin
      Text := WideFormat('%s fires no missiles', [ItemName(Item)]);
      Exit;
    end;
    if PlanetRefuses(Human) then
    begin
      Text := 'the planet does not trade with the ranger';
      Exit;
    end;
    Room := TWeapon(Item).AmmoCapacity - TWeapon(Item).Ammo;
    UnitPrice := Galaxy.ScaleIntByTechLevel(10, 100);
    Cost := Round(Units * UnitPrice);
  end
  else
  begin
    if Item is TFuelTanks then
      Room := TFuelTanks(Item).Capacity - TFuelTanks(Item).Fuel
    else if Item is TCistern then
      Room := TCistern(Item).Capacity - TCistern(Item).Fuel
    else
    begin
      Text := WideFormat('%s holds no fuel', [ItemName(Item)]);
      Exit;
    end;
    if Human.IsOnPlanet then
      Owner := Human.CurrentPlanet.OwnerId
    else
      Owner := oiUninhabited;
    Cost := CalculateRoundedFuelCost(Units, Owner);
  end;
  if (Units < 1) or (Units > Room) then
    Text := WideFormat('%s has room for %d, the client bought %d', [ItemName(Item), Room, Units])
  else if Cost <> Price then
    Text := WideFormat('%d cost %d, the client paid %d', [Units, Cost, Price])
  else if Human.Money < Cost then
    Text := WideFormat('%d cost %d, the ranger has %d', [Units, Cost, Human.Money]);
  if Text <> '' then
    Exit;
  Human.SetMoney(Human.Money - Cost);
  if Missiles then
    Inc(TWeapon(Item).Ammo, Units)
  else if Item is TFuelTanks then
    Inc(TFuelTanks(Item).Fuel, Units)
  else
    Inc(TCistern(Item).Fuel, Units);
  Human.RefreshDerivedStats(True);
  if Missiles then
    Text := 'missiles'
  else
    Text := 'fuel';
  Text := WideFormat('%d %s for %s at %s for %d', [Units, Text, ItemName(Item), LocationName(Human), Cost]);
  Result := True;
end;

function TrainSkill(Human: TPlayer; Skill: Byte; out Text: UnicodeString): Boolean;
begin
  Result := False;
  if Skill > Ord(High(TPilotSkill)) then
    Text := WideFormat('unknown skill %d', [Skill])
  else if not Human.TrainSkill(TPilotSkill(Skill)) then
    Text := WideFormat('skill %d: level %d, free experience %d', [Skill, Human.BaseSkills[TPilotSkill(Skill)], Human.FreeExperience])
  else
  begin
    Human.ScriptItemsAct(satOnPlayerSkillIncrease, nil, nil, 0);
    Human.RefreshDerivedStats(True);
    Text := WideFormat('skill %d trained to %d, free experience %d', [Skill, Human.BaseSkills[TPilotSkill(Skill)], Human.FreeExperience]);
    Result := True;
  end;
end;

{ Items used in the ship screen }

// The item goes back where TakeOutItem took it from, unequipped: the client still holds it, and
// its next layout says where it goes.
procedure PutBackItem(Human: TPlayer; Item: TItem; Place: TItemPlace; Index: Integer; Owner: TObject; Slot: Integer);
var
  Entry: PStorageEntry;
begin
  case Place of
    ipInventory:
      begin
        Human.Inventory.Insert(Min(Index, Human.Inventory.Count), Item);
        Human.RebuildEquipmentCache;
        Human.RefreshDerivedStats(True);
      end;
    ipArtefacts:
      begin
        Human.Artefacts.Insert(Min(Index, Human.Artefacts.Count), Item);
        Human.RefreshDerivedStats(True);
      end;
    ipStorage:
      begin
        New(Entry);
        Entry.LocationOwner := Owner;
        Entry.SlotIndex := Slot;
        Entry.Item := Item;
        Human.StorageEntries.Insert(Min(Index, Human.StorageEntries.Count), Entry);
      end;
  end;
end;

// The scripts of TfShip2's item-on-item clicks (hull, equipment slot, artefact slot, hold): the
// used item's, then the target's. An action code runs only for artefacts and useless items, so
// the screen's variants come to the same calls.
function RunItemOnItem(Human: TPlayer; Source, Target: TItem): Integer;
begin
  Result := 0;
  if Source.ScriptItem <> nil then
    Result := TScriptItem(Source.ScriptItem).RunActionCode(satOnAnotherItem, Human, Target, nil, Result);
  Result := RunItemConfigActionCode(Source, satOnAnotherItem, Human, Target, nil, Result);
  if Target.ScriptItem <> nil then
    Result := TScriptItem(Target.ScriptItem).RunActionCode(satOnAnotherItem2, Human, Source, nil, Result);
  Result := RunItemConfigActionCode(Target, satOnAnotherItem2, Human, Source, nil, Result);
end;

// Goods used on Target (TfShip2: the hull, a slot, a hold item): how many the target took.
function RunGoodsOnItem(Human: TPlayer; Good: Byte; Count: Integer; Target: TItem): Integer;
begin
  if Target.ScriptItem <> nil then
    Result := TScriptItem(Target.ScriptItem).RunActionCode(satOnAnotherGoods, Human, TObject(PtrInt(Good)), TObject(PtrInt(Count)), 0)
  else
    Result := RunItemConfigActionCode(Target, satOnAnotherGoods, Human, TObject(PtrInt(Good)), TObject(PtrInt(Count)), 0);
end;

// A hull from the storage here becomes the ship's hull, the old one goes into that storage
// (TfShip2.HullMouseDown).
function ChangeHull(Human: TPlayer; Hull: THull; Place: TItemPlace; Index: Integer; out Text: UnicodeString): Boolean;
var
  Owner: TObject;
  OldHull: THull;
begin
  Result := False;
  Owner := StorageOwner(Human);
  if Place <> ipStorage then
    Text := WideFormat('%s is not in the storage here', [ItemName(Hull)])
  else if (Human.GetHull <> nil) and (Human.GetHull.NoDropFlag > 0) then
    Text := WideFormat('%s cannot be taken off', [ItemName(Human.GetHull)])
  else
  begin
    TakeOutItem(Human, Hull, Place, Index);
    Human.ScriptItemsAct(satOnPlayerChangeHull, Hull, Human.GetHull, 0);
    OldHull := Human.GetHull;
    Human.Inventory.Insert(0, Hull);
    Human.Hull := Hull;
    Hull.OwnerShip := Human;
    Hull.AssignedSlotData := 0;
    Hull.EquippedFlag := 1;
    if OldHull <> nil then
    begin
      OldHull.OwnerShip := nil;
      Human.Inventory.Delete(Human.Inventory.IndexOf(OldHull));
      Human.AddItemToPlayerStorage(OldHull, Owner, -1);
    end;
    if Hull.ScriptItem <> nil then
      TScriptItem(Hull.ScriptItem).RunActionCode(satOnPlayerChangeHull, Human, Hull, OldHull, 0);
    Human.RefreshAssignedItemSlots;
    Human.RebuildEquipmentCache;
    Human.RefreshDerivedStats(True);
    if not Human.ScriptChameleon then
    begin
      ReleaseSpaceObject(Human.Graphic);
      Human.RefreshGraphic;
    end;
    Text := WideFormat('hull %s taken from the storage at %s', [ItemName(Hull), LocationName(Human)]);
    Result := True;
  end;
end;

{ Items thrown out and equipment configurations }

// TfShip2.DropSelectedOutside: on a planet or at a ship (not the ruins' own dock) the item is
// gone; in space it floats 100 away from the ship, or burns up within the star's damage radius.
function DropsIntoSpace(Human: TPlayer): Boolean;
begin
  Result := (not Human.IsOnPlanet and not Human.IsDockedToShip)
      or ((Human.RuinsMode > 0) and (Human.RuinsSavedDockedTo = nil) and (Human.RuinsSavedPlanet = nil));
end;

// Item's place 100 away from Human, by the screen's seed.
procedure PlaceNear(Human: TPlayer; Item: TItem; Seed: Integer);
var
  Angle: Double;
begin
  Angle := SeededRandomIntRange(0, 360, Seed) * Pi / 180;
  Item.Position.X := Sin(Angle) * 100 + Human.Position.X;
  Item.Position.Y := Human.Position.Y - Cos(Angle) * 100;
end;

// Item, placed and in the star's items, floats there; False when it is within the star's damage
// radius: then it is taken out and freed.
function FloatItem(Star: TStar; Item: TItem): Boolean;
begin
  if Star.DamageRadius * Star.DamageRadius > Sqr(Item.Position.X) + Sqr(Item.Position.Y) then
  begin
    Star.Items.Delete(Star.Items.IndexOf(Item));
    Item.Free;
    Exit(False);
  end;
  Item.GetGraphObject.SetPosition(Item.Position);
  Result := True;
end;

function DropItem(Human: TPlayer; ItemId: Cardinal; Count: Integer; out Text: UnicodeString): Boolean;
var
  Owner: TObject;
  Item, Part: TItem;
  Place: TItemPlace;
  Index, Outcome, Slot: Integer;
  Star: TStar;
begin
  Result := False;
  Owner := StorageOwner(Human);
  Item := FindHumanItem(Human, Owner, ItemId, Place, Index);
  if Item = nil then
  begin
    Text := WideFormat('the ranger has no item %d here', [ItemId]);
    Exit;
  end;
  if ((Place = ipInventory) and (Index = 0)) or (Item.NoDropFlag > 0) then
  begin
    Text := WideFormat('%s cannot be thrown out', [ItemName(Item)]);
    Exit;
  end;
  Star := Human.CurrentStar;
  if Count > 0 then
  begin
    // Part of a stack; what is left stays with the ranger (the client holds it).
    if not (Item is TCountableItem) or (Count > TCountableItem(Item).StackCount) then
    begin
      Text := WideFormat('%s: cannot throw out %d of it', [ItemName(Item), Count]);
      Exit;
    end;
    Part := TCountableItem(Item).Split(Count);
    if TCountableItem(Item).StackCount < 1 then
    begin
      TakeOutItem(Human, Item, Place, Index);
      Item.Free;
    end;
    Text := WideFormat('%d of %s thrown out', [Count, ItemName(Part)]);
    if DropsIntoSpace(Human) then
    begin
      Star.Items.Add(Part);
      PlaceNear(Human, Part, Star.GenerationSeed * Galaxy.CurrentTurn * Integer(Part.Id));
      if not FloatItem(Star, Part) then
        Text := Text + ', burnt up';
    end
    else
      Part.Free;
    Human.RefreshDerivedStats(True);
    Exit(True);
  end;
  Slot := -1;
  if Place = ipStorage then
    Slot := PStorageEntry(Human.StorageEntries[Index]).SlotIndex;
  TakeOutItem(Human, Item, Place, Index);
  if ((Item.ItemType = t_FuelTanks) and (Human.GetFuelTanks = nil))
      or ((Item.ItemType = t_Engine) and (Human.GetEngine = nil)) then
  begin
    PutBackItem(Human, Item, Place, Index, Owner, Slot);
    Text := WideFormat('the ship cannot do without %s', [ItemName(Item)]);
    Exit;
  end;
  if Item is TArtefactTranclucator then
    TTranclucator(TArtefactTranclucator(Item).Ship).OwnerShip := nil;
  if Item is TWeapon then
    TWeapon(Item).Target := nil;
  Text := WideFormat('%s thrown out', [ItemName(Item)]);
  if not DropsIntoSpace(Human) then
    Item.Free
  else
  begin
    Star.Items.Add(Item);
    PlaceNear(Human, Item, Star.GenerationSeed * Galaxy.CurrentTurn * Integer(Item.Id));
    Outcome := Human.ScriptItemsAct(satOnDropItemFixed, Item, nil, 0);
    Outcome := RunItemConfigActionCode(Item, satOnDropItemFixed, Human, Item, nil, Outcome);
    if Item.ScriptItem <> nil then
      Outcome := TScriptItem(Item.ScriptItem).RunActionCode(satOnDropItemFixed, Human, Item, nil, Outcome);
    if Outcome = 0 then
    begin
      if not FloatItem(Star, Item) then
        Text := Text + ', burnt up';
    end
    else
    begin
      Star.Items.Delete(Star.Items.IndexOf(Item));
      Text := Text + WideFormat(', its script said %d', [Outcome]);
      if Outcome < 0 then
        Item.Free;
    end;
  end;
  Human.RefreshDerivedStats(True);
  Result := True;
end;

// Count units of Good thrown out, taken up from the hold or (FromStorage) from the storage here.
function DropGoods(Human: TPlayer; Good: Cardinal; Count: Integer; FromStorage: Boolean; out Text: UnicodeString): Boolean;
var
  Goods, Stored: TGoods;
  Entry: PStorageEntry;
  Star: TStar;
  Cost, I, J, Index: Integer;
  Free: Boolean;
  Angle: Double;
begin
  Result := False;
  Stored := nil;
  Index := -1;
  if FromStorage and (Good <= Ord(High(TGoodsIndex))) then
    for I := 0 to Human.StorageEntries.Count - 1 do
    begin
      Entry := Human.StorageEntries[I];
      if (Entry.LocationOwner = StorageOwner(Human)) and (Entry.Item is TGoods) and (Ord(Entry.Item.ItemType) = Integer(Good)) then
      begin
        Stored := TGoods(Entry.Item);
        Index := I;
        Break;
      end;
    end;
  if (Good > Ord(High(TGoodsIndex))) or (Count < 1)
      or (FromStorage and ((Stored = nil) or (Stored.Quantity < Count)))
      or (not FromStorage and (Human.CargoGoods[Good].Count < Count)) then
  begin
    Text := WideFormat('the ranger has not %d of good %d here', [Count, Good]);
    Exit;
  end;
  if FromStorage then
  begin
    Cost := Round(Count / Stored.Quantity * Stored.Cost);
    if Count = Stored.Quantity then
    begin
      TakeOutItem(Human, Stored, ipStorage, Index);
      Stored.Free;
    end
    else
    begin
      Dec(Stored.Cost, Cost);
      Dec(Stored.Quantity, Count);
      Stored.Weight := Stored.Quantity;
    end;
  end
  else
  begin
    Cost := Round(Count / Human.CargoGoods[Good].Count * Human.CargoGoods[Good].TotalCost);
    Dec(Human.CargoGoods[Good].TotalCost, Cost);
    Dec(Human.CargoGoods[Good].Count, Count);
    Human.RefreshDerivedStats(True);
  end;
  Text := WideFormat('%d of good %d thrown out', [Count, Good]);
  if not DropsIntoSpace(Human) then
    Exit(True);
  Star := Human.CurrentStar;
  Goods := TGoods.Create;
  Goods.Init(TItemType(Good), Count);
  Goods.Cost := Cost;
  // The first of 21 places with no item within 10 (TfShip2.DropSelectedOutside).
  for I := 0 to 20 do
  begin
    Angle := SeededRandomIntRange(0, 360, Star.GenerationSeed * Galaxy.CurrentTurn * (Integer(Good) + I)) * Pi / 180;
    Goods.Position.X := Sin(Angle) * 100 + Human.Position.X;
    Goods.Position.Y := Human.Position.Y - Cos(Angle) * 100;
    Free := True;
    for J := 0 to Star.Items.Count - 1 do
      if PointDistanceSquared(TItem(Star.Items[J]).Position, Goods.Position) < 100 then
      begin
        Free := False;
        Break;
      end;
    if Free then
      Break;
  end;
  Star.Items.Add(Goods);
  Goods.GetGraphObject.SetPosition(Goods.Position);
  Result := True;
end;

// TfShip2.SelectEquipmentConfiguration and its Ctrl+digit: Flags ecSaveOnly keeps the ship's
// equipment as configuration Index; else Index becomes the selected one (the old one saved), and
// is put on unless ecNoApply (Ctrl held on the button) or it is empty.
function SetEquipmentConfiguration(Human: TPlayer; Index, Flags: Byte; out Text: UnicodeString): Boolean;
begin
  Result := False;
  if Index > High(Human.EquipmentConfigurations) then
  begin
    Text := WideFormat('no configuration %d', [Index]);
    Exit;
  end;
  if Flags and ecSaveOnly <> 0 then
  begin
    Human.SaveEquipmentConfiguration(Index);
    Text := WideFormat('equipment kept as configuration %d', [Index + 1]);
    Exit(True);
  end;
  if Human.InHyperspace or (Human.SelectedEquipmentConfiguration = Index) then
  begin
    Text := WideFormat('configuration %d cannot be chosen now', [Index + 1]);
    Exit;
  end;
  Human.SaveEquipmentConfiguration(Human.SelectedEquipmentConfiguration);
  Human.SelectedEquipmentConfiguration := Index;
  Text := WideFormat('configuration %d chosen', [Index + 1]);
  if Human.HasEquipmentConfiguration(Index) and (Flags and ecNoApply = 0) then
  begin
    Human.ApplyEquipmentConfiguration(Index);
    Human.RefreshDerivedStats(True);
    Text := Text + ' and put on';
  end;
  Human.ScriptItemsAct(satOnNonStandartEqChange, nil, nil, 0);
  Result := True;
end;

function ItemAction(Human: TPlayer; Buffer: TBufEC; out Text: UnicodeString): Boolean;
var
  Action: Byte;
  SourceId, TargetId: Cardinal;
  Count, Held, Outcome, Got, Index, TargetIndex, Slot, Taken: Integer;
  Owner: TObject;
  Source, Target: TItem;
  Place, TargetPlace: TItemPlace;
  Hull: Boolean;
begin
  Result := False;
  Action := Buffer.GetByte;
  SourceId := Buffer.GetUInt32;
  Count := Buffer.GetInt32;
  Held := Buffer.GetInt32;
  TargetId := Buffer.GetUInt32;
  Outcome := Buffer.GetInt32;
  Owner := StorageOwner(Human);
  Target := nil;
  if TargetId <> 0 then
  begin
    Target := FindHumanItem(Human, Owner, TargetId, TargetPlace, TargetIndex);
    if (Target = nil) or (TargetPlace = ipStorage) then
    begin
      Text := WideFormat('the ranger has no item %d on its ship', [TargetId]);
      Exit;
    end;
  end;
  if Action = iaDropGoods then
    Exit(DropGoods(Human, SourceId, Count, Held <> 0, Text));
  if Action = iaGoodsOnItem then
  begin
    if (SourceId > Ord(High(TGoodsIndex))) or (Target = nil) or (Count < 1) or (Held < Count)
        or (Human.CargoGoods[SourceId].Count < Held) then
    begin
      Text := WideFormat('the ranger has not %d of good %d in the hold', [Held, SourceId]);
      Exit;
    end;
    Got := RunGoodsOnItem(Human, SourceId, Count, Target);
    Taken := Min(Count, Abs(Got));
    if Taken > 0 then
    begin
      Dec(Human.CargoGoods[SourceId].TotalCost,
          Round(Taken / Human.CargoGoods[SourceId].Count * Human.CargoGoods[SourceId].TotalCost));
      Dec(Human.CargoGoods[SourceId].Count, Taken);
      Human.RefreshDerivedStats(True);
    end;
    Text := WideFormat('%d of good %d used on %s, %d taken (the client''s scripts said %d)',
        [Count, SourceId, ItemName(Target), Taken, Outcome]);
    Exit(True);
  end;
  Source := FindHumanItem(Human, Owner, SourceId, Place, Index);
  if Source = nil then
  begin
    Text := WideFormat('the ranger has no item %d here', [SourceId]);
    Exit;
  end;
  if (Target = Source) or ((Action in [iaMicroModule, iaOnItem]) and (Target = nil)) then
  begin
    Text := WideFormat('%s: no item to use it on', [ItemName(Source)]);
    Exit;
  end;
  Slot := -1;
  if Place = ipStorage then
    Slot := PStorageEntry(Human.StorageEntries[Index]).SlotIndex;
  // The ship screen takes the hull up without taking it out of the ship.
  Hull := (Place = ipInventory) and (Index = 0);
  case Action of
    iaMicroModule:
      begin
        if not (Source is TMicroModule) or not (Target is TEquipment)
            or not TMicroModule(Source).CanInstallOn(TEquipment(Target)) then
        begin
          Text := WideFormat('%s cannot be built into %s', [ItemName(Source), ItemName(Target)]);
          Exit;
        end;
        TakeOutItem(Human, Source, Place, Index);
        Human.ScriptItemsAct(satOnPlayerUseMM, Target, Source, 0);
        ApplyMicroModule(TMicroModule(Source).MicroModuleIndex - 1, TEquipment(Target));
        Text := WideFormat('%s built into %s', [ItemName(Source), ItemName(Target)]);
        Source.Free;
        Human.RefreshDerivedStats(True);
        Result := True;
      end;
    iaOnItem:
      begin
        if not Hull then
          TakeOutItem(Human, Source, Place, Index);
        Got := RunItemOnItem(Human, Source, Target);
        Text := WideFormat('%s used on %s: %d (the client''s scripts said %d)', [ItemName(Source), ItemName(Target), Got, Outcome]);
        if (Got in [1, 3]) and not Hull then
          Source.Free
        else if not Hull then
          PutBackItem(Human, Source, Place, Index, Owner, Slot);
        Human.RefreshDerivedStats(True);
        Result := True;
      end;
    iaUse:
      begin
        Got := RunItemUseCode(Source, Human);
        Text := WideFormat('%s used: %d', [ItemName(Source), Got]);
        if HasPendingScriptRequests then
          Text := Text + '; its script asks the host''s screen for something';
        Human.RefreshDerivedStats(True);
        Result := True;
      end;
    iaDrop:
      Result := DropItem(Human, SourceId, Count, Text);
    iaHullFromStorage:
      if not (Source is THull) then
        Text := WideFormat('%s is not a hull', [ItemName(Source)])
      else
        Result := ChangeHull(Human, THull(Source), Place, Index, Text);
  else
    Text := WideFormat('unknown item action %d', [Action]);
  end;
end;

{ The ship's layout: taking it on the host }

// What the client says it has: its hull and equipment (Inventory), its artefacts, its hold's
// goods and its storage where it is. The host takes it when nothing is created or lost: every
// item other than a stack is the same item, the units of each kind of stack, the goods of each
// kind and the fuel of tanks and cisterns add up as before. Stacks are told apart only by kind
// (TCountableItem.CanMerge), as the client splits and merges them with ids of its own.
type
  TPossession = record
    Kind, Place: Byte;
    Slot: Integer;              // the storage slot
    Id: Cardinal;
    Equipped: Byte;
    SlotData: Cardinal;
    ItemType: Byte;             // a stack's or the goods' kind
    Config: WideString;
    Series: Integer;
    Count: Integer;             // a stack's units, the goods' quantity
    Fuel: Integer;
    Cost: Integer;              // the goods' cost
    Item: TItem;                // the host's item
    Made: Boolean;              // a stack the host makes for it
  end;

  THeldItem = record
    Item: TItem;
    Place: Byte;
    Claimed: Boolean;
  end;

procedure ReadPossession(Buffer: TBufEC; Place: Byte; var P: TPossession);
begin
  P.Place := Place;
  P.Kind := Buffer.GetByte;
  if P.Kind > pkGoods then
    raise Exception.CreateFmt('unknown possession kind %d', [P.Kind]);
  if (P.Kind = pkGoods) and (Place <> lpStorage) then
    raise Exception.Create('goods among the items');
  P.Item := nil;
  P.Made := False;
  if P.Kind = pkGoods then
  begin
    P.ItemType := Buffer.GetByte;
    P.Count := Buffer.GetInt32;
    P.Cost := Buffer.GetInt32;
    Exit;
  end;
  P.Id := Buffer.GetUInt32;
  P.Equipped := Buffer.GetByte;
  P.SlotData := Buffer.GetUInt32;
  case P.Kind of
    pkCountable:
      begin
        P.ItemType := Buffer.GetByte;
        P.Config := Buffer.ReadWideString;
        P.Series := Buffer.GetInt32;
        P.Count := Buffer.GetInt32;
      end;
    pkFuel:
      P.Fuel := Buffer.GetInt32;
  end;
end;

// The stack Item and the one described by P merge (TCountableItem.CanMerge).
function SameStack(Item: TItem; const P: TPossession): Boolean;
begin
  Result := (Item is TCountableItem) and (Byte(Item.ItemType) = P.ItemType)
      and (TCountableItem(Item).ConfigBlockName = P.Config)
      and ((Item.ItemType <> t_Protoplasm) or (Ord(TCountableItem(Item).DominatorSeries) = P.Series));
end;

function SameStackItems(A, B: TItem): Boolean;
begin
  Result := (A is TCountableItem) and (B is TCountableItem) and (A.ItemType = B.ItemType)
      and (TCountableItem(A).ConfigBlockName = TCountableItem(B).ConfigBlockName)
      and ((A.ItemType <> t_Protoplasm) or (TCountableItem(A).DominatorSeries = TCountableItem(B).DominatorSeries));
end;

function PossessionWeight(const P: TPossession): Integer;
begin
  if P.Kind = pkCountable then
    Result := TCountableItem(P.Item).GetUnitSize * P.Count
  else
    Result := P.Item.Weight;
end;

function ApplyShipLayout(Human: TPlayer; Buffer: TBufEC; out Text: UnicodeString): Boolean;
var
  Client: array of TPossession;
  Held: array of THeldItem;
  HeldGoods: array of TGoods;
  HoldCount, HoldCost: array[TGoodsIndex] of Integer;
  Owner: TObject;

  procedure ReadList(Place: Byte);
  var
    I, Count, First: Integer;
  begin
    Count := Buffer.GetWord;
    First := Length(Client);
    SetLength(Client, First + Count);
    for I := First to First + Count - 1 do
    begin
      if Place = lpStorage then
        Client[I].Slot := Buffer.GetInt32
      else
        Client[I].Slot := -1;
      ReadPossession(Buffer, Place, Client[I]);
    end;
  end;

  procedure Hold(Item: TItem; Place: Byte);
  begin
    SetLength(Held, Length(Held) + 1);
    Held[High(Held)].Item := Item;
    Held[High(Held)].Place := Place;
    Held[High(Held)].Claimed := False;
  end;

  // The held item with Id that nothing has claimed yet, -1 if none.
  function FindHeld(Id: Cardinal): Integer;
  begin
    for Result := 0 to High(Held) do
      if (Held[Result].Item.Id = Id) and not Held[Result].Claimed then
        Exit;
    Result := -1;
  end;

  function WasIn(Item: TItem; Place: Byte): Boolean;
  var
    I: Integer;
  begin
    for I := 0 to High(Held) do
      if Held[I].Item = Item then
        Exit(Held[I].Place = Place);
    Result := False;
  end;

  // '' when the client's possessions can be the host's ones rearranged.
  function Match: UnicodeString;
  var
    I, J, Index, ClientUnits, HostUnits, ClientFuel, HostFuel, Free, Inventory: Integer;
    Good: TGoodsIndex;
    ClientGoods, HostGoods: array[TGoodsIndex] of Integer;
    Item: TItem;
  begin
    Result := '';
    // Every item but a stack by its id.
    for I := 0 to High(Client) do
      if Client[I].Kind in [pkPlain, pkFuel, pkCountable] then
      begin
        Index := FindHeld(HostItemId(Human, Client[I].Id));
        if (Index >= 0) and (Client[I].Kind = pkCountable) and not SameStack(Held[Index].Item, Client[I]) then
          Index := -1;
        if Client[I].Kind = pkCountable then
        begin
          if Client[I].Count < 1 then
            Exit(WideFormat('a stack of %d units', [Client[I].Count]));
          if Index < 0 then
            Continue;
        end
        else if Index < 0 then
          Exit(WideFormat('the ranger has no item %d', [Client[I].Id]))
        else if (Held[Index].Item is TCountableItem) or ((Client[I].Kind = pkFuel) <> (PossessionKind(Held[Index].Item) = pkFuel)) then
          Exit(WideFormat('item %d is not what the client says', [Client[I].Id]));
        Held[Index].Claimed := True;
        Client[I].Item := Held[Index].Item;
      end;
    for I := 0 to High(Held) do
      if not Held[I].Claimed and not (Held[I].Item is TCountableItem) then
        Exit(WideFormat('the client''s layout has no %s (%d)', [ItemName(Held[I].Item), Held[I].Item.Id]));
    // Stacks by kind: an unknown id takes an unclaimed stack of its kind (one with a script
    // first), or the host makes one.
    for I := 0 to High(Client) do
      if (Client[I].Kind = pkCountable) and (Client[I].Item = nil) then
      begin
        Index := -1;
        for J := 0 to High(Held) do
          if not Held[J].Claimed and SameStack(Held[J].Item, Client[I])
              and ((Index < 0) or ((Held[Index].Item.ScriptItem = nil) and (Held[J].Item.ScriptItem <> nil))) then
            Index := J;
        if Index >= 0 then
        begin
          Held[Index].Claimed := True;
          Client[I].Item := Held[Index].Item;
        end
        else
        begin
          for J := 0 to High(Held) do
            if SameStack(Held[J].Item, Client[I]) then
              Client[I].Item := Held[J].Item;
          if Client[I].Item = nil then
            Exit(WideFormat('the ranger has no stack of %s', [UnicodeString(Client[I].Config)]));
          Client[I].Made := True;
        end;
      end;
    for I := 0 to High(Held) do
      if Held[I].Item is TCountableItem then
      begin
        HostUnits := 0;
        for J := 0 to High(Held) do
          if SameStackItems(Held[J].Item, Held[I].Item) then
            Inc(HostUnits, TCountableItem(Held[J].Item).StackCount);
        ClientUnits := 0;
        for J := 0 to High(Client) do
          if (Client[J].Kind = pkCountable) and SameStack(Held[I].Item, Client[J]) then
            Inc(ClientUnits, Client[J].Count);
        if ClientUnits <> HostUnits then
          Exit(WideFormat('%s: the client has %d units, the host %d', [ItemName(Held[I].Item), ClientUnits, HostUnits]));
      end;
    // Goods.
    for Good := Low(TGoodsIndex) to High(TGoodsIndex) do
    begin
      if HoldCount[Good] < 0 then
        Exit('a negative count of goods');
      ClientGoods[Good] := HoldCount[Good];
      HostGoods[Good] := Human.CargoGoods[Good].Count;
    end;
    for I := 0 to High(Client) do
      if Client[I].Kind = pkGoods then
      begin
        if (Client[I].ItemType > High(TGoodsIndex)) or (Client[I].Count < 1) then
          Exit(WideFormat('goods %d, quantity %d', [Client[I].ItemType, Client[I].Count]));
        Inc(ClientGoods[Client[I].ItemType], Client[I].Count);
      end;
    for I := 0 to High(HeldGoods) do
      Inc(HostGoods[Byte(HeldGoods[I].ItemType)], HeldGoods[I].Quantity);
    for Good := Low(TGoodsIndex) to High(TGoodsIndex) do
      if ClientGoods[Good] <> HostGoods[Good] then
        Exit(WideFormat('%s: the client has %d, the host %d', [UnicodeString(GoodsMarket[Good].TradeName), ClientGoods[Good], HostGoods[Good]]));
    // Fuel.
    ClientFuel := 0;
    HostFuel := 0;
    for I := 0 to High(Client) do
      if Client[I].Kind = pkFuel then
      begin
        Item := Client[I].Item;
        if (Client[I].Fuel < 0) or ((Item is TFuelTanks) and (Client[I].Fuel > TFuelTanks(Item).Capacity))
            or ((Item is TCistern) and (Client[I].Fuel > TCistern(Item).Capacity)) then
          Exit(WideFormat('%s cannot hold %d fuel', [ItemName(Item), Client[I].Fuel]));
        Inc(ClientFuel, Client[I].Fuel);
        Inc(HostFuel, ItemFuel(Item));
      end;
    if ClientFuel <> HostFuel then
      Exit(WideFormat('fuel: the client has %d, the host %d', [ClientFuel, HostFuel]));
    // Places: the hull first, artefacts in their list, nothing equipped or undroppable put into
    // storage, the hold not overloaded more than it was.
    Inventory := 0;
    Free := Human.GetHull.Weight;
    for I := 0 to High(Client) do
    begin
      Item := Client[I].Item;
      case Client[I].Place of
        lpInventory:
          begin
            if (Inventory = 0) <> (Item = Human.GetHull) then
              Exit('the hull is not first');
            if (Item is TArtefact) and not WasIn(Item, lpInventory) then
              Exit(WideFormat('%s is an artefact', [ItemName(Item)]));
            if Inventory > 0 then
              Dec(Free, PossessionWeight(Client[I]));
            Inc(Inventory);
          end;
        lpArtefacts:
          begin
            if not (Item is TArtefact) and not WasIn(Item, lpArtefacts) then
              Exit(WideFormat('%s is not an artefact', [ItemName(Item)]));
            Dec(Free, PossessionWeight(Client[I]));
          end;
        lpStorage:
          if Client[I].Kind <> pkGoods then
          begin
            if Owner = nil then
              Exit('the ranger has no storage here');
            // A hull taken off for one from storage keeps its flag there (TfShip2.HullMouseDown;
            // the host's ckItemAction stored it already).
            if (Client[I].Equipped <> 0) and not WasIn(Item, lpStorage) then
              Exit(WideFormat('%s is equipped in storage', [ItemName(Item)]));
            if (Item.NoDropFlag > 0) and not WasIn(Item, lpStorage) then
              Exit(WideFormat('%s cannot be dropped', [ItemName(Item)]));
          end
          else if Owner = nil then
            Exit('the ranger has no storage here');
      end;
    end;
    if Inventory = 0 then
      Exit('the hull is not first');
    for Good := Low(TGoodsIndex) to High(TGoodsIndex) do
      Dec(Free, HoldCount[Good]);
    if (Free < 0) and (Free < Human.GetCargoFreeSpace) then
      Exit(WideFormat('the hold would be %d over', [-Free]));
  end;

var
  I, J, Kind, Changed, Units, Stored: Integer;
  Id: Cardinal;
  Good: TGoodsIndex;
  Entry: PStorageEntry;
  Item, Template: TItem;
  Goods: TGoods;
  StackCost: Int64;
  ClientCost, HostCost: array[TGoodsIndex] of Int64;
  OldCost: array of Integer;
begin
  Result := False;
  Client := nil;
  Held := nil;
  HeldGoods := nil;
  ReadList(lpInventory);
  ReadList(lpArtefacts);
  for Good := Low(TGoodsIndex) to High(TGoodsIndex) do
  begin
    HoldCount[Good] := Buffer.GetInt32;
    HoldCost[Good] := Buffer.GetInt32;
  end;
  Kind := Buffer.GetByte;
  Id := Buffer.GetUInt32;
  ReadList(lpStorage);
  Owner := StorageOwner(Human);
  if ((Kind = 0) and (Owner <> nil)) or ((Kind = OwnerPlanet) and not ((Owner is TPlanet) and (TPlanet(Owner).Id = Id)))
      or ((Kind = OwnerDockedShip) and not ((Owner is TShip) and (TShip(Owner).Id = Id))) or (Kind > OwnerDockedShip) then
  begin
    Text := 'the ranger is not where the client says';
    Exit;
  end;
  for I := 0 to Human.Inventory.Count - 1 do
    Hold(Human.Inventory[I], lpInventory);
  for I := 0 to Human.Artefacts.Count - 1 do
    Hold(Human.Artefacts[I], lpArtefacts);
  if Owner <> nil then
    for I := 0 to Human.StorageEntries.Count - 1 do
    begin
      Entry := Human.StorageEntries[I];
      if Entry.LocationOwner <> Owner then
        Continue;
      if Entry.Item is TGoods then
      begin
        SetLength(HeldGoods, Length(HeldGoods) + 1);
        HeldGoods[High(HeldGoods)] := TGoods(Entry.Item);
      end
      else
        Hold(Entry.Item, lpStorage);
    end;
  Text := Match;
  if Text <> '' then
    Exit;

  // The stacks' cost is shared out by units, the kind's total kept.
  SetLength(OldCost, Length(Held));
  for I := 0 to High(Held) do
    OldCost[I] := Held[I].Item.Cost;
  // Taken off what comes off, out of every list.
  Changed := 0;
  for I := 0 to High(Client) do
  begin
    Item := Client[I].Item;
    if (Item = nil) or Client[I].Made or not (Item is TEquipment) then
      Continue;
    if (TEquipment(Item).EquippedFlag <> Client[I].Equipped) or (TEquipment(Item).AssignedSlotData <> Client[I].SlotData)
        or not WasIn(Item, Client[I].Place) then
    begin
      Inc(Changed);
      if Item is TWeapon then
        TWeapon(Item).Target := nil;
    end;
    if (TEquipment(Item).EquippedFlag <> 0) and ((Client[I].Equipped = 0) or (Client[I].Place = lpStorage)) then
      TEquipment(Item).Unequip;
  end;
  for I := 0 to High(Held) do
    if not Held[I].Claimed and (Held[I].Item is TEquipment) and (TEquipment(Held[I].Item).EquippedFlag <> 0) then
      TEquipment(Held[I].Item).Unequip;
  Human.Inventory.Clear;
  Human.Artefacts.Clear;
  if Owner <> nil then
    for I := Human.StorageEntries.Count - 1 downto 0 do
    begin
      Entry := Human.StorageEntries[I];
      if Entry.LocationOwner = Owner then
      begin
        Human.StorageEntries.Delete(I);
        Entry.LocationOwner := nil;
        Entry.Item := nil;
        Dispose(Entry);
      end;
    end;
  // Stacks: the host's own ones made where the client has new ones, the units and the cost.
  for I := 0 to High(Client) do
    if Client[I].Made then
    begin
      Template := Client[I].Item;
      Client[I].Item := TCountableItem(Template).Split(1);
      Inc(TCountableItem(Template).StackCount);
      NoteClientItemId(Human, Client[I].Id, Client[I].Item.Id);
    end
    else if (Client[I].Kind = pkCountable) and (Client[I].Item.Id <> Client[I].Id) then
      NoteClientItemId(Human, Client[I].Id, Client[I].Item.Id);
  for I := 0 to High(Client) do
    if Client[I].Kind = pkCountable then
    begin
      Units := 0;
      StackCost := 0;
      for J := 0 to High(Held) do
        if SameStackItems(Held[J].Item, Client[I].Item) then
        begin
          Inc(Units, TCountableItem(Held[J].Item).StackCount);
          Inc(StackCost, OldCost[J]);
        end;
      // Units is the client's total too (Match).
      Client[I].Cost := Max(1, Round(StackCost * Client[I].Count / Max(1, Units)));
    end;
  for I := 0 to High(Client) do
    if Client[I].Kind = pkCountable then
    begin
      TCountableItem(Client[I].Item).StackCount := Client[I].Count;
      Client[I].Item.Weight := TCountableItem(Client[I].Item).GetUnitSize * Client[I].Count;
      Client[I].Item.Cost := Client[I].Cost;
    end;
  for I := 0 to High(Held) do
    if not Held[I].Claimed then
    begin
      LogGameMessage(gllInfo, 'net', WideFormat('Stack %d of %s merged into another', [Held[I].Item.Id, ItemName(Held[I].Item)]));
      Held[I].Item.Free;
      Held[I].Item := nil;
    end;
  // Goods: the client's split of them; their cost too when it adds up as the host's.
  for Good := Low(TGoodsIndex) to High(TGoodsIndex) do
  begin
    ClientCost[Good] := HoldCost[Good];
    HostCost[Good] := Human.CargoGoods[Good].TotalCost;
  end;
  for I := 0 to High(Client) do
    if Client[I].Kind = pkGoods then
      Inc(ClientCost[Client[I].ItemType], Client[I].Cost);
  for I := 0 to High(HeldGoods) do
    Inc(HostCost[Byte(HeldGoods[I].ItemType)], HeldGoods[I].Cost);
  for Good := Low(TGoodsIndex) to High(TGoodsIndex) do
    if (ClientCost[Good] <> HostCost[Good]) and (ClientCost[Good] > 0) then
    begin
      HoldCost[Good] := Round(HoldCost[Good] * HostCost[Good] / ClientCost[Good]);
      for I := 0 to High(Client) do
        if (Client[I].Kind = pkGoods) and (Client[I].ItemType = Good) then
          Client[I].Cost := Round(Client[I].Cost * HostCost[Good] / ClientCost[Good]);
    end;
  for Good := Low(TGoodsIndex) to High(TGoodsIndex) do
  begin
    Human.CargoGoods[Good].Count := HoldCount[Good];
    Human.CargoGoods[Good].TotalCost := HoldCost[Good];
  end;
  // The lists in the client's order.
  Stored := 0;
  for I := 0 to High(Client) do
  begin
    case Client[I].Place of
      lpInventory:
        Human.Inventory.Add(Client[I].Item);
      lpArtefacts:
        Human.Artefacts.Add(Client[I].Item);
      lpStorage:
        begin
          if Client[I].Kind = pkGoods then
          begin
            Goods := nil;
            for J := 0 to High(HeldGoods) do
              if (HeldGoods[J] <> nil) and (Byte(HeldGoods[J].ItemType) = Client[I].ItemType) then
              begin
                Goods := HeldGoods[J];
                HeldGoods[J] := nil;
                Break;
              end;
            if Goods = nil then
            begin
              Goods := TGoods.Create;
              Goods.Init(TItemType(Client[I].ItemType), Client[I].Count);
            end;
            Goods.Quantity := Client[I].Count;
            Goods.Weight := Client[I].Count;
            Goods.Cost := Client[I].Cost;
            Client[I].Item := Goods;
          end;
          New(Entry);
          Entry.LocationOwner := Owner;
          Entry.SlotIndex := Client[I].Slot;
          Entry.Item := Client[I].Item;
          Human.StorageEntries.Add(Entry);
          Inc(Stored);
        end;
    end;
    if Client[I].Item is TEquipment then
      TEquipment(Client[I].Item).AssignedSlotData := Client[I].SlotData;
    if Client[I].Kind = pkFuel then
      if Client[I].Item is TFuelTanks then
        TFuelTanks(Client[I].Item).Fuel := Client[I].Fuel
      else
        TCistern(Client[I].Item).Fuel := Client[I].Fuel;
  end;
  for I := 0 to High(HeldGoods) do
    HeldGoods[I].Free;
  // Put on what goes on; a packed tranclucator is the ranger's while it is carried.
  for I := 0 to High(Client) do
  begin
    Item := Client[I].Item;
    if (Client[I].Place <> lpStorage) and (Item is TEquipment) and (Client[I].Equipped <> 0)
        and (TEquipment(Item).EquippedFlag = 0) then
      TEquipment(Item).Equip;
    if Item is TArtefactTranclucator then
      if Client[I].Place = lpStorage then
        TTranclucator(TArtefactTranclucator(Item).Ship).OwnerShip := nil
      else
        TTranclucator(TArtefactTranclucator(Item).Ship).OwnerShip := Human;
  end;
  // What went into storage hears of it, as with TShip.AddItemToPlayerStorage.
  for I := 0 to High(Client) do
  begin
    Item := Client[I].Item;
    if (Client[I].Place <> lpStorage) or (Client[I].Kind = pkGoods) or WasIn(Item, lpStorage) then
      Continue;
    if Item is TEquipmentWithActCode then
      RunItemConfigActionCode(Item, satOnMovingItemToStorage, nil, Item, Owner, 0);
    if Item.ScriptItem <> nil then
      TScriptItem(Item.ScriptItem).RunActionCode(satOnMovingItemToStorage, nil, Item, Owner, 0);
    Human.ScriptItemsAct(satOnMovingItemToStorage, Item, Owner, 0);
  end;
  Human.RebuildEquipmentCache;
  Human.RefreshDerivedStats(True);
  Text := WideFormat('layout of %d items and %d artefacts, %d in storage, %d changed',
      [Human.Inventory.Count, Human.Artefacts.Count, Stored, Changed]);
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
          begin
            Id := Buffer.GetUInt32;
            ItemId := Buffer.GetUInt32;
            Result := StoreTranclucator(Human, Id, ItemId, Text);
          end;
        ckShipLayout:
          Result := ApplyShipLayout(Human, Buffer, Text);
        ckRepairItems:
          Result := RepairItems(Human, Buffer, Text);
        ckBuyFuel, ckBuyMissiles:
          Result := BuyFuelOrMissiles(Human, Kind = ckBuyMissiles, Buffer, Text);
        ckTrainSkill:
          Result := TrainSkill(Human, Buffer.GetByte, Text);
        ckItemAction:
          Result := ItemAction(Human, Buffer, Text);
        ckEquipmentSet:
          begin
            Good := Buffer.GetByte;
            Flags := Buffer.GetByte;
            Result := SetEquipmentConfiguration(Human, Good, Flags, Text);
          end;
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
