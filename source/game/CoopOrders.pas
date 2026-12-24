unit CoopOrders;

{$I GameOptions.inc}

// Co-op network orders (checklist p3-orders): what a human ordered its ship to do on the day,
// as a network client gives it and the host applies it before computing the day. The client
// gives its orders in the ordinary screens on its own copy of the galaxy (the host's last
// snapshot); at the end of its turn the order fields of its ship travel as they are, since
// both copies were the same when the client gave them. The host checks that the objects named
// still exist and that no script holds the ship.
//
// Format (little-endian):
//   u32 ship id, u8 flags (1: take off from the planet or station)
//   u8 order, i32 order state, u32 order target (as a save writes it), f32 x, f32 y,
//   u8 absolute
//   u32 follow target ship id (0: none), u32 interceptor target ship id (0: none)
//   u8 weapon slots, per slot u8 target kind (0 none, 1 ship, 2 item, 3 asteroid,
//   4 missile) and u32 id
//   u8 afterburner
//   u16 items to pick up, u32 id each (p10-orders)

interface

uses
  EC_Buf,
  aPlayer;

procedure WriteHumanOrders(Human: TPlayer; Buffer: TBufEC);

// Applies orders written by WriteHumanOrders to Human. False (and nothing changed) when they
// cannot apply; Text says what was applied or why not, Aimed how many weapons got a target.
// Lenient: given on a copy of the day before (p10-orders), a weapon's target that is gone is left out.
function ApplyHumanOrders(Human: TPlayer; Buffer: TBufEC; out Text: UnicodeString; out Aimed: Integer;
  Lenient: Boolean = False): Boolean;

implementation

uses
  SysUtils,
  EC_Struct,
  aAsteroid,
  aConst,
  aGalaxy,
  aGalaxyStruct,
  aItem,
  aMissile,
  aPlanet,
  aShip;

const
  FlagTakeOff = 1;
  WeaponSlots = 5;
  OrderNames: array[TShipOrder] of string = ('none', 'move', 'land', 'jump', 'hole', 'takeoff', 'follow', 'teleport');

type
  TWeaponTarget = record
    Kind: Byte;
    Target: TObject;
  end;

function OrderTargetId(Ship: TShip): Cardinal;
begin
  Result := 0;
  if Ship.OrderTarget = nil then
    Exit;
  case Ship.Order of
    soJump, soTeleport:
      Result := (Ship.OrderTarget as TStar).Id;
    soJumpHole:
      Result := (Ship.OrderTarget as THole).Id;
    soLand:
      if Ship.OrderTarget is TShip then
        Result := TShip(Ship.OrderTarget).Id or OrderTargetShipFlag
      else
        Result := (Ship.OrderTarget as TPlanet).Id;
    soFollowShip:
      Result := (Ship.OrderTarget as TShip).Id;
  end;
end;

// The object a save's order target names, or an exception when it is gone.
function ResolveOrderTarget(Order: TShipOrder; Id: Cardinal): TObject;
begin
  Result := nil;
  if Id = 0 then
    Exit;
  case Order of
    soJump, soTeleport:
      Result := Galaxy.IdToStar(Id);
    soJumpHole:
      Result := Galaxy.IdToHole(Id);
    soLand:
      if (Id and OrderTargetShipFlag) = OrderTargetShipFlag then
        Result := Galaxy.IdToShip(Id and TaggedObjectIdMask, True)
      else
        Result := Galaxy.IdToPlanet(Id, True);
    soFollowShip:
      Result := Galaxy.IdToShip(Id, True);
  end;
  if Result = nil then
    raise Exception.CreateFmt('order target %d is gone', [Id]);
end;

function ResolveShip(Id: Cardinal): TShip;
begin
  Result := nil;
  if Id <> 0 then
    Result := Galaxy.IdToShip(Id, True) as TShip;
end;

procedure WriteHumanOrders(Human: TPlayer; Buffer: TBufEC);
var
  I: Integer;
  Weapon: TWeapon;
  Target: TObject;
begin
  Buffer.AddDWord(Human.Id);
  if (Human.Order = soTakeoff) and ((Human.CurrentPlanet <> nil) or (Human.DockedTo <> nil)) then
    Buffer.AddByte(FlagTakeOff)
  else
    Buffer.AddByte(0);
  Buffer.AddByte(Ord(Human.Order));
  Buffer.AddInt32(Human.OrderStateData);
  Buffer.AddDWord(OrderTargetId(Human));
  Buffer.AddSingle(Human.OrderDestination.X);
  Buffer.AddSingle(Human.OrderDestination.Y);
  Buffer.AddBoolean(Human.OrderAbsolute);
  if Human.FollowTarget <> nil then
    Buffer.AddDWord(Human.FollowTarget.Id)
  else
    Buffer.AddDWord(0);
  if (Human.GetHull <> nil) and (Human.GetHull.InterceptorTarget is TShip) then
    Buffer.AddDWord(TShip(Human.GetHull.InterceptorTarget).Id)
  else
    Buffer.AddDWord(0);
  Buffer.AddByte(WeaponSlots);
  for I := 0 to WeaponSlots - 1 do
  begin
    Weapon := Human.FindEquippedItemInSlot(WeaponCategoryItemType, I) as TWeapon;
    Target := nil;
    if Weapon <> nil then
      Target := Weapon.Target;
    if Target is TShip then
    begin
      Buffer.AddByte(1);
      Buffer.AddDWord(TShip(Target).Id);
    end
    else if Target is TItem then
    begin
      Buffer.AddByte(2);
      Buffer.AddDWord(TItem(Target).Id);
    end
    else if Target is TAsteroid then
    begin
      Buffer.AddByte(3);
      Buffer.AddDWord(TAsteroid(Target).Id);
    end
    else if Target is TMissile then
    begin
      Buffer.AddByte(4);
      Buffer.AddDWord(TMissile(Target).Id);
    end
    else
    begin
      Buffer.AddByte(0);
      Buffer.AddDWord(0);
    end;
  end;
  Buffer.AddBoolean(Human.AfterburnerActive);
  if Human.PickupTargets = nil then
    Buffer.AddWord(0)
  else
  begin
    Buffer.AddWord(Human.PickupTargets.Count);
    for I := 0 to Human.PickupTargets.Count - 1 do
      Buffer.AddDWord(TItem(Human.PickupTargets[I]).Id);
  end;
end;

function ApplyHumanOrders(Human: TPlayer; Buffer: TBufEC; out Text: UnicodeString; out Aimed: Integer;
  Lenient: Boolean): Boolean;
var
  Flags, OrderByte, Slots, Kind: Byte;
  Order: TShipOrder;
  StateData: Integer;
  TargetId, Id: Cardinal;
  Destination: TPointF;
  Absolute, Afterburner: Boolean;
  Target: TObject;
  Follow, Interceptor: TShip;
  Weapons: array of TWeaponTarget;
  Pickups: array of TItem;
  Weapon: TWeapon;
  Docked: Boolean;
  I: Integer;
begin
  Result := False;
  Aimed := 0;
  // A landed or docked ranger may give its orders on a copy of an older day (p10-screens): what its
  // weapons were last aimed at may be gone.
  Docked := (Human.CurrentPlanet <> nil) or (Human.DockedTo <> nil);
  try
    Id := Buffer.GetUInt32;
    if Id <> Human.Id then
      raise Exception.CreateFmt('orders for ship %d, the human is %d', [Id, Human.Id]);
    Flags := Buffer.GetByte;
    OrderByte := Buffer.GetByte;
    if OrderByte > Ord(High(TShipOrder)) then
      raise Exception.CreateFmt('unknown order %d', [OrderByte]);
    Order := TShipOrder(OrderByte);
    StateData := Buffer.GetInt32;
    TargetId := Buffer.GetUInt32;
    Destination.X := Buffer.GetSingle;
    Destination.Y := Buffer.GetSingle;
    Absolute := Buffer.GetBoolean;
    Follow := ResolveShip(Buffer.GetUInt32);
    Interceptor := ResolveShip(Buffer.GetUInt32);
    Slots := Buffer.GetByte;
    SetLength(Weapons, Slots);
    for I := 0 to Slots - 1 do
    begin
      Kind := Buffer.GetByte;
      Id := Buffer.GetUInt32;
      Weapons[I].Kind := Kind;
      case Kind of
        0: Weapons[I].Target := nil;
        1: Weapons[I].Target := Galaxy.IdToShip(Id, True);
        2: Weapons[I].Target := TObject(Galaxy.IdToItem(Id, True));
        3: Weapons[I].Target := TObject(Galaxy.IdToAsteroid(Id));
        4: Weapons[I].Target := TObject(Galaxy.IdToMissile(Id));
      else
        raise Exception.CreateFmt('unknown weapon target kind %d', [Kind]);
      end;
      if (Kind <> 0) and (Weapons[I].Target = nil) and not Docked and not Lenient then
        raise Exception.CreateFmt('weapon target %d is gone', [Id]);
    end;
    Afterburner := Buffer.GetBoolean;
    // Another ship may have taken an item since: it is just not picked up.
    SetLength(Pickups, Buffer.GetWord);
    for I := 0 to High(Pickups) do
      Pickups[I] := TObject(Galaxy.IdToItem(Buffer.GetUInt32, True)) as TItem;
    if (Flags and FlagTakeOff) <> 0 then
      Target := nil
    else
      Target := ResolveOrderTarget(Order, TargetId);
  except
    on E: Exception do
    begin
      Text := UnicodeString(E.Message);
      Exit;
    end;
  end;
  if Human.AbsoluteScriptOrder > 0 then
  begin
    Text := 'a script holds the ship';
    Exit;
  end;

  // p13-hyperspace: a ship in hyperspace has no other order than its jump, which counts the days left: the
  // first landing or flight written over it left the ranger there for good (the first game of three).
  if Human.InHyperspace and not Docked then
  begin
    Text := WideFormat('in hyperspace, it flies on (%s asked for)', [OrderNames[Order]]);
    Result := True;
    Exit;
  end;
  if (Flags and FlagTakeOff) <> 0 then
  begin
    if (Human.CurrentPlanet <> nil) or (Human.DockedTo <> nil) then
      Human.OrderTakeoff;
    Text := 'take off';
  end
  else
  begin
    Human.Order := Order;
    Human.OrderStateData := StateData;
    Human.OrderTarget := Target;
    Human.OrderDestination := Destination;
    Human.OrderAbsolute := Absolute;
    Text := WideFormat('%s (%d) to %.0f,%.0f', [OrderNames[Order], TargetId and TaggedObjectIdMask, Destination.X, Destination.Y]);
  end;
  Human.FollowTarget := Follow;
  if Human.GetHull <> nil then
    Human.GetHull.InterceptorTarget := Interceptor;
  for I := 0 to Slots - 1 do
  begin
    Weapon := Human.FindEquippedItemInSlot(WeaponCategoryItemType, I) as TWeapon;
    if Weapon <> nil then
    begin
      Weapon.Target := Weapons[I].Target;
      if Weapons[I].Target <> nil then
      begin
        Inc(Aimed);
        Text := Text + WideFormat(', weapon %d at %s', [I + 1, Weapons[I].Target.ClassName]);
      end;
    end;
  end;
  Human.AfterburnerActive := Afterburner;
  if not Docked then
  begin
    Human.ClearPickupTargets;
    for I := 0 to High(Pickups) do
      if (Pickups[I] <> nil) and CanCargoHookHandleItem(Pickups[I], Human) then
        Human.AddPickupTarget(Pickups[I], False);
    if Human.PickupTargets <> nil then
      Text := Text + WideFormat(', %d items to pick up', [Human.PickupTargets.Count]);
  end;
  if Human.InNormalSpace and (Human.CurrentStar <> nil) then
    Human.BuildOrderMovementPath(Human.CurrentStar.MovementStepCount);
  Result := True;
end;

end.
