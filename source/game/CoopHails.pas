unit CoopHails;

{$I GameOptions.inc}

// Co-op (DECISIONS.md 2026-12-15, checklist p8-nohost): a ship hails a network guest's human during
// the host's day. In single play a ship's money or goods demand, its truce offer or its call to a
// joint attack opens the talk screen in the middle of the day's film and holds the day's thread
// until the player answers (TShip.ShowPlayerDialogue). On the host the guest's human sits at
// another computer: holding the day for it would hold every human, so the hail waits instead.
// - The day goes on as if the human had not answered yet: the ranger's Build*Response returns
//   False with no answer (a demand not met; the ship acts on it as on a refusal), and the hail is
//   kept on the human (TPlayer.CoopHails, saved in the co-op block, so the snapshot carries it).
// - The guest's copy shows each hail after the day, on the star map with its orders: the talk
//   screen with the same choices as single play (TfTalk.BuildBuiltinChoices). The answer goes to
//   the host as a command (ckHailAnswer) and is done on both copies at once (CoopAnswerHail): the
//   ranger's Build*Response under CoopHailReplay does only what the accepting choice of the talk
//   would do (AcceptMoneyDemand, AcceptCargoDemand, AcceptTrucePayment, SetJointAttackTarget).
// - What has changed since the hail is checked (the ship is gone, in another star, the money or
//   the goods are no longer there): the answer is refused then. Hails not answered when the host
//   starts the next day are dropped (CoopDropHails): it may hail again.
// The host's own human and every human in hot-seat still get the talk in the film as before.
//
// Script talks (checklist p10-scripttalk): a script starts a dialogue of its own in the day
// (Dialog(), SF_Dialog) for a guest's human. It waits in the same list, Kind CoopScriptTalk, with
// the script, the dialogue and the ship; none of the dialogue's code has run on the host then.
// - The guest's copy opens it after the day as its own script dialogue: the dialogue's code, the
//   messages and the answers are steps of a ckDialog command (CoopDialogs), repeated by the host.
//   Starting it takes the talk off the human on both copies (CoopTakeScriptTalk).
// - A script that asks again every day until it was answered keeps one talk. One that asks only
//   once would lose it, so an unanswered talk is not dropped with the hails: it waits while the ship
//   is there to talk with (CoopScriptTalkCheck).
// - PC_part2 destroys the ship right after its talk: the ship stays until the talk is over
//   (CoopHoldShipDestroy).

interface

uses
  EC_Buf,
  aPlayer,
  aShip;

var
  // Set while a guest's accepted hail is repeated (CoopAnswerHail): the ranger's Build*Response
  // only does what the talk screen's accepting choice does.
  CoopHailReplay: Boolean = False;

// The human's ranger answers hails after the day: a network guest's human on the host, not under
// automatic control, flying.
function CoopHailGoesToGuest(Human: TShip): Boolean;

// Called by the ranger's Build*Response: True if Human answers after the day; then the hail is
// kept on it (one per ship and kind, the newest) and the response is no answer.
function CoopDeferHail(Human, Ship: TShip; Kind: Byte; Amount: Integer; Target: TShip): Boolean;

// The hailing ship's words, as ShowPlayerDialogue gets them.
function CoopHailText(Ship, Target: TShip; const Hail: TCoopHail): WideString;

// Why the human can no longer accept the hail ('' when it can).
function CoopHailCheck(Human: TPlayer; const Hail: TCoopHail; out Ship, Target: TShip): UnicodeString;

// The human's answer (0 declined, 1 accepted): the hail is taken off the human, and an accepted one
// done. False with a reason if there is no such hail or it can no longer be accepted.
function CoopAnswerHail(Human: TPlayer; ShipId: Cardinal; Kind, Answer: Byte; out Text: UnicodeString): Boolean;

// The host starts a new day: hails nobody answered are dropped.
procedure CoopDropHails;

procedure SaveCoopHails(Buffer: TBufEC; Human: TPlayer);
procedure LoadCoopHails(Buffer: TBufEC; Human: TPlayer);

function CoopHailKindName(Kind: Byte): UnicodeString;

const
  // TCoopHail.Kind of a dialogue a script started (the ships' own hails have their TTalkKind).
  CoopScriptTalk = 100;

// Host: a script's dialogue for Human, whose copy is a guest's, waits for it after the day.
procedure CoopDeferScriptTalk(Human: TPlayer; const Script, Dialog: WideString; Ship: TShip);

// Why the waiting dialogue cannot be held ('' when it can); Ship its ship.
function CoopScriptTalkCheck(Human: TPlayer; const Talk: TCoopHail; out Ship: TShip): UnicodeString;

// Human's dialogue starts (its own copy, then the host's repetition) or is given up: it is taken off
// the human, and a ship its script destroyed meanwhile goes with the next day.
procedure CoopTakeScriptTalk(Human: TPlayer; const Script, Dialog: WideString);

// Host: a script destroys Ship. True if a dialogue with it, started this day, waits for a guest: the
// ship is destroyed once that is over.
function CoopHoldShipDestroy(Ship: TShip): Boolean;

// The nearest ship of the human's star with no truce with it (a pirate's first), for the test aids.
function CoopNearestShip(Human: TPlayer; Skip: TShip; PiratesFirst: Boolean): TShip;

// Co-op test aid (autotest "cheat hail <human> <money|goods|truce|attack>"): on the next day the
// nearest ship of the human's star with no truce with it (a pirate's first) hails it, as TryExtortShip and the joint
// attack's request do: a money demand for a 30th of the ship's wealth, a truce offer of 100, a
// joint attack on the next nearest ship. CoopRunTestHail is called by TGalaxy.NextDay.
var
  CoopTestHailHuman: TObject = nil;
  CoopTestHailKind: Integer = -1;
  // Run once in the next day (autotest "cheat scripttalk").
  CoopTestInDay: procedure = nil;

procedure CoopRunTestHail;

implementation

uses
  SysUtils,
  GameDiagnostics,
  Globals,
  aGalaxy,
  aGalaxyStruct,
  aMyFunction,
  aRuins;

function CoopHailGoesToGuest(Human: TShip): Boolean;
begin
  Result := (Galaxy <> nil)
      and (Human is TPlayer)
      and Galaxy.IsRemoteHuman(Human)
      and not TPlayer(Human).AutomaticControl
      and not TPlayer(Human).CoopEnded
      and (TPlayer(Human).CapsuleDay = 0)
      and Human.InNormalSpace;
end;

function CoopHailKindName(Kind: Byte): UnicodeString;
begin
  case Kind of
    Ord(tkMoneyDemand): Result := 'money demand';
    Ord(tkGoodsDemand): Result := 'goods demand';
    Ord(tkTruceOffer): Result := 'truce offer';
    Ord(tkAttack): Result := 'joint attack';
    CoopScriptTalk: Result := 'script dialogue';
  else
    Result := 'hail ' + IntToStr(Kind);
  end;
end;

function FindHail(Human: TPlayer; ShipId: Cardinal; Kind: Byte): Integer;
var
  I: Integer;
begin
  for I := 0 to High(Human.CoopHails) do
    if (Human.CoopHails[I].ShipId = ShipId) and (Human.CoopHails[I].Kind = Kind) then
      Exit(I);
  Result := -1;
end;

function CoopDeferHail(Human, Ship: TShip; Kind: Byte; Amount: Integer; Target: TShip): Boolean;
var
  Player: TPlayer;
  I: Integer;
begin
  Result := not CoopHailReplay and CoopHailGoesToGuest(Human);
  // --coop-no-auto-pause (tests of the clock): declined at once, so a chance hail stops nobody.
  if not Result or not CoopAutoPause then
    Exit;
  Player := TPlayer(Human);
  I := FindHail(Player, Ship.Id, Kind);
  if I < 0 then
  begin
    I := Length(Player.CoopHails);
    SetLength(Player.CoopHails, I + 1);
  end;
  Player.CoopHails[I].Kind := Kind;
  Player.CoopHails[I].ShipId := Ship.Id;
  if Target <> nil then
    Player.CoopHails[I].TargetId := Target.Id
  else
    Player.CoopHails[I].TargetId := 0;
  Player.CoopHails[I].Amount := Amount;
  Player.CoopHails[I].Day := Galaxy.CurrentTurn;
  LogGameMessage(gllInfo, 'net', WideFormat('Day %d: %s from %s to %s waits for its answer after the day', [
      Galaxy.CurrentTurn, CoopHailKindName(Kind), Ship.GetFullName(' '), Player.Name]));
end;

function CoopHailText(Ship, Target: TShip; const Hail: TCoopHail): WideString;
begin
  case Hail.Kind of
    Ord(tkMoneyDemand):
      Result := FormatText1(Ship.LookupTalkText('Talk.Money.Send'), TextHighlightColorTag, '<Money>', IntToStr(Hail.Amount));
    Ord(tkGoodsDemand):
      Result := Ship.LookupTalkText('Talk.Goods.Send');
    Ord(tkTruceOffer):
      Result := FormatText1(
          Ship.LookupTalkText('Talk.Truce.' + Ship.GetTypeNameKey + 'Send'), TextHighlightColorTag, '<Money>', IntToStr(Hail.Amount));
    Ord(tkAttack):
      if Target <> nil then
        Result := FormatText1(
            Ship.LookupTalkText('Talk.Attack.' + Ship.GetTypeNameKey + 'Send'),
            TextHighlightColorTag,
            '<Target>',
            Target.GetName + GetLocalObjectLink(Target, False))
      else
        Result := '';
  else
    Result := '';
  end;
end;

function CoopHailCheck(Human: TPlayer; const Hail: TCoopHail; out Ship, Target: TShip): UnicodeString;
var
  Found: TObject;
begin
  Result := '';
  Ship := nil;
  Target := nil;
  Found := Galaxy.IdToShip(Hail.ShipId, False);
  if not (Found is TShip) then
    Exit('the ship that hailed is gone');
  Ship := TShip(Found);
  if not Human.InNormalSpace or (Human.CurrentStar = nil) then
    Exit('the ranger is not in a star''s space');
  if not Ship.InNormalSpace or (Ship.CurrentStar <> Human.CurrentStar) then
    Exit('the ship that hailed is no longer in the ranger''s star');
  if Hail.TargetId <> 0 then
  begin
    Found := Galaxy.IdToShip(Hail.TargetId, False);
    if Found is TShip then
      Target := TShip(Found);
  end;
  case Hail.Kind of
    Ord(tkMoneyDemand):
      if Ship.TruceShip = Human then
        Result := 'the ship has a truce with the ranger already'
      else if Human.Money < Hail.Amount then
        Result := 'the ranger has not the money';
    Ord(tkGoodsDemand):
      if Ship.TruceShip = Human then
        Result := 'the ship has a truce with the ranger already'
      else if not Human.HasCargoGoods then
        Result := 'the ranger has no goods';
    Ord(tkTruceOffer):
      if Human.TruceShip = Ship then
        Result := 'the ranger has a truce with the ship already'
      else if Ship.Money < Hail.Amount then
        Result := 'the ship has not the money';
    Ord(tkAttack):
      if (Target = nil) or not Target.InNormalSpace or (Target.CurrentStar <> Human.CurrentStar) then
        Result := 'the ship to attack is no longer in the ranger''s star';
  else
    Result := 'unknown hail';
  end;
end;

function CoopAnswerHail(Human: TPlayer; ShipId: Cardinal; Kind, Answer: Byte; out Text: UnicodeString): Boolean;
var
  I, J: Integer;
  Hail: TCoopHail;
  Ship, Target: TShip;
  Response: WideString;
begin
  Result := False;
  I := FindHail(Human, ShipId, Kind);
  if I < 0 then
  begin
    Text := WideFormat('no %s from ship %d waits for the ranger''s answer', [CoopHailKindName(Kind), ShipId]);
    Exit;
  end;
  Hail := Human.CoopHails[I];
  for J := I to High(Human.CoopHails) - 1 do
    Human.CoopHails[J] := Human.CoopHails[J + 1];
  SetLength(Human.CoopHails, Length(Human.CoopHails) - 1);
  if Answer = 0 then
  begin
    Text := CoopHailKindName(Kind) + ' declined';
    Result := True;
    Exit;
  end;
  Text := CoopHailCheck(Human, Hail, Ship, Target);
  if Text <> '' then
  begin
    Text := CoopHailKindName(Kind) + ' cannot be accepted: ' + Text;
    Exit;
  end;
  Response := '';
  CoopHailReplay := True;
  try
    case Kind of
      Ord(tkMoneyDemand): Human.BuildMoneyExtortionResponse(Ship, Response, Hail.Amount);
      Ord(tkGoodsDemand): Human.BuildCargoExtortionResponse(Ship, Response);
      Ord(tkTruceOffer): Human.BuildTrucePaymentResponse(Ship, Response, Hail.Amount);
      Ord(tkAttack): Human.BuildAttackRequestResponse(Ship, Response, Target);
    end;
  finally
    CoopHailReplay := False;
  end;
  Text := WideFormat('%s of %s accepted', [CoopHailKindName(Kind), Ship.GetFullName(' ')]);
  Result := True;
end;

procedure RemoveHail(Human: TPlayer; Index: Integer);
var
  I: Integer;
begin
  for I := Index to High(Human.CoopHails) - 1 do
    Human.CoopHails[I] := Human.CoopHails[I + 1];
  SetLength(Human.CoopHails, Length(Human.CoopHails) - 1);
end;

function FindScriptTalk(Human: TPlayer; const Script, Dialog: WideString): Integer;
var
  I: Integer;
begin
  for I := 0 to High(Human.CoopHails) do
    if (Human.CoopHails[I].Kind = CoopScriptTalk) and (Human.CoopHails[I].Script = Script)
        and (Human.CoopHails[I].Dialog = Dialog) then
      Exit(I);
  Result := -1;
end;

procedure DestroyTalkShip(const Talk: TCoopHail);
var
  Ship: TObject;
begin
  if not Talk.DestroyShip then
    Exit;
  Ship := Galaxy.IdToShip(Talk.ShipId, False);
  if Ship is TShip then
    TShip(Ship).DestroyQueued := True;
end;

procedure CoopDeferScriptTalk(Human: TPlayer; const Script, Dialog: WideString; Ship: TShip);
var
  I: Integer;
begin
  I := FindScriptTalk(Human, Script, Dialog);
  if I < 0 then
  begin
    I := Length(Human.CoopHails);
    SetLength(Human.CoopHails, I + 1);
  end
  else if Human.CoopHails[I].ShipId <> Ship.Id then
    DestroyTalkShip(Human.CoopHails[I]);
  Human.CoopHails[I].Kind := CoopScriptTalk;
  Human.CoopHails[I].ShipId := Ship.Id;
  Human.CoopHails[I].TargetId := 0;
  Human.CoopHails[I].Amount := 0;
  Human.CoopHails[I].Day := Galaxy.CurrentTurn;
  Human.CoopHails[I].Script := Script;
  Human.CoopHails[I].Dialog := Dialog;
  Human.CoopHails[I].DestroyShip := False;
  LogGameMessage(gllInfo, 'net', WideFormat('Day %d: dialogue %s of %s with %s waits for %s after the day', [
      Galaxy.CurrentTurn, Dialog, Script, Ship.GetFullName(' '), Human.Name]));
end;

function CoopScriptTalkCheck(Human: TPlayer; const Talk: TCoopHail; out Ship: TShip): UnicodeString;
var
  Found: TObject;
begin
  Result := '';
  Ship := nil;
  Found := Galaxy.IdToShip(Talk.ShipId, False);
  if not (Found is TShip) then
    Exit('the ship is gone');
  Ship := TShip(Found);
  if Human.CoopEnded or (Human.CapsuleDay <> 0) then
    Result := 'the ranger is out of the game or in its capsule'
  else if not Human.InNormalSpace or (Human.CurrentStar = nil) then
    Result := 'the ranger is not in a star''s space'
  else if Ship.CurrentStar <> Human.CurrentStar then
    Result := 'the ship is not in the ranger''s star';
end;

procedure CoopTakeScriptTalk(Human: TPlayer; const Script, Dialog: WideString);
var
  I: Integer;
begin
  I := FindScriptTalk(Human, Script, Dialog);
  if I < 0 then
    Exit;
  DestroyTalkShip(Human.CoopHails[I]);
  RemoveHail(Human, I);
end;

function CoopHoldShipDestroy(Ship: TShip): Boolean;
var
  I, J: Integer;
  Human: TPlayer;
begin
  Result := False;
  if (Galaxy = nil) or not CoopNetworkHost then
    Exit;
  for I := 0 to Galaxy.HumanPlayers.Count - 1 do
  begin
    Human := TPlayer(Galaxy.HumanPlayers[I]);
    for J := 0 to High(Human.CoopHails) do
      if (Human.CoopHails[J].Kind = CoopScriptTalk) and (Human.CoopHails[J].ShipId = Ship.Id)
          and (Human.CoopHails[J].Day = Galaxy.CurrentTurn) then
      begin
        Human.CoopHails[J].DestroyShip := True;
        Result := True;
      end;
  end;
end;

procedure CoopDropHails;
var
  I, J, Dropped: Integer;
  Human: TPlayer;
  Ship: TShip;
  Reason: UnicodeString;
begin
  if Galaxy = nil then
    Exit;
  for I := 0 to Galaxy.HumanPlayers.Count - 1 do
  begin
    Human := TPlayer(Galaxy.HumanPlayers[I]);
    Dropped := 0;
    for J := High(Human.CoopHails) downto 0 do
    begin
      if Human.CoopHails[J].Kind = CoopScriptTalk then
      begin
        Reason := CoopScriptTalkCheck(Human, Human.CoopHails[J], Ship);
        if Reason = '' then
          Continue;
        LogGameMessage(gllInfo, 'net', WideFormat('Dialogue %s of %s with %s given up: %s', [
            Human.CoopHails[J].Dialog, Human.CoopHails[J].Script, Human.Name, Reason]));
        DestroyTalkShip(Human.CoopHails[J]);
      end
      else
        Inc(Dropped);
      RemoveHail(Human, J);
    end;
    if Dropped > 0 then
      LogGameMessage(gllInfo, 'net', WideFormat('%d hails to %s not answered before day %d', [
          Dropped, Human.Name, Galaxy.CurrentTurn]));
  end;
end;

function CoopNearestShip(Human: TPlayer; Skip: TShip; PiratesFirst: Boolean): TShip;
var
  I: Integer;
  Ship: TShip;
  Best: Single;
  Pirate: Boolean;
  BestPirate: Boolean;
begin
  Result := nil;
  Best := 0;
  BestPirate := False;
  for I := 0 to Human.CurrentStar.Ships.Count - 1 do
  begin
    Ship := TShip(Human.CurrentStar.Ships[I]);
    if (Ship = Human) or (Ship = Skip) or (Ship is TRuins) or IsHumanPlayer(Ship) or not Ship.InNormalSpace
        or (Ship.TruceShip = Human) or (Human.TruceShip = Ship) then
      Continue;
    Pirate := PiratesFirst and (Ship.TypeId = stPirate);
    if (Result = nil)
        or (Pirate and not BestPirate)
        or ((Pirate = BestPirate) and (PointDistanceSquared(Ship.Position, Human.Position) < Best)) then
    begin
      Result := Ship;
      Best := PointDistanceSquared(Ship.Position, Human.Position);
      BestPirate := Pirate;
    end;
  end;
end;

procedure CoopRunTestHail;
var
  Human: TPlayer;
  Ship, Target: TShip;
  Response: WideString;
  Accepted: Boolean;
  InDay: procedure;
begin
  if Assigned(CoopTestInDay) then
  begin
    InDay := CoopTestInDay;
    CoopTestInDay := nil;
    InDay();
  end;
  if (CoopTestHailHuman = nil) or (CoopTestHailKind < 0) then
    Exit;
  Human := TPlayer(CoopTestHailHuman);
  CoopTestHailHuman := nil;
  if not Human.InNormalSpace then
  begin
    LogGameMessage(gllInfo, 'test', WideFormat('[test] no hail: %s is not in a star''s space', [Human.Name]));
    Exit;
  end;
  Ship := CoopNearestShip(Human, nil, CoopTestHailKind in [Ord(tkMoneyDemand), Ord(tkGoodsDemand)]);
  if Ship = nil then
  begin
    LogGameMessage(gllInfo, 'test', WideFormat('[test] no hail: no ship near %s', [Human.Name]));
    Exit;
  end;
  Response := '';
  Accepted := False;
  case CoopTestHailKind of
    Ord(tkMoneyDemand): Accepted := Human.BuildMoneyExtortionResponse(Ship, Response, Round(Ship.Wealth / 30));
    Ord(tkGoodsDemand): Accepted := Human.BuildCargoExtortionResponse(Ship, Response);
    Ord(tkTruceOffer):
      begin
        Human.TurnsSinceLastRequest := 7;
        // A poor ship could not pay what it offers.
        if Ship.Money < 1000 then
          Ship.SetMoney(1000);
        Accepted := Human.BuildTrucePaymentResponse(Ship, Response, 100);
      end;
    Ord(tkAttack):
      begin
        Target := CoopNearestShip(Human, Ship, False);
        if Target = nil then
        begin
          LogGameMessage(gllInfo, 'test', WideFormat('[test] no hail: no second ship near %s', [Human.Name]));
          Exit;
        end;
        Accepted := Human.BuildAttackRequestResponse(Ship, Response, Target);
      end;
  end;
  LogGameMessage(gllInfo, 'test', WideFormat('[test] %s from %s (id %d) to %s: accepted %d, hails waiting %d', [
      CoopHailKindName(CoopTestHailKind), Ship.GetFullName(' '), Ship.Id, Human.Name, Ord(Accepted),
      Length(Human.CoopHails)]));
end;

procedure SaveCoopHails(Buffer: TBufEC; Human: TPlayer);
var
  I: Integer;
begin
  Buffer.AddWord(Length(Human.CoopHails));
  for I := 0 to High(Human.CoopHails) do
    with Human.CoopHails[I] do
    begin
      Buffer.AddByte(Kind);
      Buffer.AddDWord(ShipId);
      Buffer.AddDWord(TargetId);
      Buffer.AddInt32(Amount);
      Buffer.AddInt32(Day);
      if Kind = CoopScriptTalk then
      begin
        Buffer.AddWideStringZ(Script);
        Buffer.AddWideStringZ(Dialog);
        Buffer.AddBoolean(DestroyShip);
      end;
    end;
end;

procedure LoadCoopHails(Buffer: TBufEC; Human: TPlayer);
var
  I: Integer;
begin
  SetLength(Human.CoopHails, Buffer.GetWord);
  for I := 0 to High(Human.CoopHails) do
    with Human.CoopHails[I] do
    begin
      Kind := Buffer.GetByte;
      ShipId := Buffer.GetUInt32;
      TargetId := Buffer.GetUInt32;
      Amount := Buffer.GetInt32;
      Day := Buffer.GetInt32;
      Script := '';
      Dialog := '';
      DestroyShip := False;
      if Kind = CoopScriptTalk then
      begin
        Script := Buffer.ReadWideString;
        Dialog := Buffer.ReadWideString;
        DestroyShip := Buffer.GetBoolean;
      end;
    end;
end;

end.
