unit StationServices;

{$I GameOptions.inc}

// A station's own services (checklist p3-gov, stations): the offers the station screen
// (fRuinsTalk) quotes and what taking one does, for GetPlayer docked at the station. The screen
// and the co-op host (CoopCommands, ckStation) run the same lines; the host makes the client's
// human the active player first. Only the screen's texts, sounds and choices stay in fRuinsTalk.
// The offers are seeded by the station, the day and the ranger, not by Random, so the host
// quotes what the client's screen quoted.

interface

uses
  aConst,
  aGalaxyStruct,
  aItem;

type
  // Offer 1..3 as the screen numbers its choices.
  TStationQuote3 = array[1..3] of Integer;
  TStimulantOffers = set of 8..39;

// Ranger centre: micromodules for nodes. Offer 1 the cheapest (a common module), 2, 3 the dearest.
procedure RangerCenterModuleOffers(out Modules, Costs: TStationQuote3);
// The node prices a micromodule handed in is weighed with (TMicroModule.CalculateNodeExchangeValue).
procedure RangerCenterExchangeCosts(out LowCost, MediumCost: Integer);
// The nodes in the hold handed in; their count.
function DepositNodesAtStation: Integer;
function BuyRangerCenterModule(ModuleIndex, Cost: Integer): TMicroModule;
// Module leaves the hold for nodes; their number.
function ExchangeModuleForNodes(Module: TMicroModule; LowCost, MediumCost: Integer): Integer;

// Business centre. Why no loan is offered: 0 one is, 1 a battle in the star, 2 the ranger killed
// a ship of the centre's (no loan until Day).
function BusinessLoanRefusal(out Day: Integer): Integer;
// Offer 1 the largest sum with the shortest term, 3 the smallest with the longest.
procedure BusinessLoanQuotes(out Amounts, Debts, DueTurns: TStationQuote3);
procedure TakeBusinessLoan(Amount, Debt, DueTurn: Integer);
procedure RepayBusinessLoan;
// Offer 1 all the money, 2 half, 3 a quarter (at least 1000, at most 10000000).
procedure BusinessDepositQuotes(out Amounts: TStationQuote3; out Rate: Single);
procedure OpenBusinessDeposit(Amount: Integer; Rate: Single);
// The deposit with its interest back into the money; what was paid out.
function WithdrawBusinessDeposit: Integer;
function MedicalPolicyCost: Integer;
procedure BuyMedicalPolicy(Cost: Integer);

// Medical centre. Disease 1..12; its price without and with the ranger's medical policy.
function DiseaseBaseCost(Index: Integer): Integer;
function DiseaseTreatmentCost(Index: Integer): Integer;
function TreatAllDiseasesCost: Integer;
// The doctor looks at the captain: every disease not yet full-blown counts as seen once more
// (achievements). The screen does it each time it lists the diseases.
procedure ExamineDiseases;
procedure TreatDisease(Index, Cost: Integer);
procedure TreatAllDiseases(Cost: Integer);
// Stimulants 13..24 offered today, how many the ranger may have here and by law.
procedure StimulantOffers(out Offers: TStimulantOffers; out MaxStimulants, LawStimulants: Integer);
function StimulantDuration(Index: Integer): Integer;
function StimulantCost(Index: Integer): Integer;
procedure TakeStimulant(Index, Cost: Integer);

// Any station: its modernization paid for (the ranger then refits the station's ship).
procedure SponsorStationModernization(Cost: Integer);
// Pirate, military or science base: the special hull it sells (a new item, freed by the caller
// unless bought), whether the ranger qualifies, and the purchase (nil: not enough money).
function NewStationSpecialHull: THull;
function MeetsStationSpecialShipTerms: Boolean;
function BuyStationSpecialHull: THull;

implementation

uses
  Math,
  SysUtils,
  GR_Main,
  aMyFunction,
  aGalaxy,
  aGalaxyEvent,
  aPlayer,
  aRanger,
  aRuins,
  aShip;

function Station: TRuins;
begin
  Result := GetPlayer.DockedTo as TRuins;
end;

{ ranger centre }

procedure RangerCenterModuleOffers(out Modules, Costs: TStationQuote3);
var
  I, LowModule, MediumModule, HighModule, LowCost, MediumCost, HighCost: Integer;
begin
  LowModule := 0;
  for I := 0 to 50 do
  begin
    LowModule := Station.SelectServiceMicroModule(2, I, False);
    if GetPlayer.NeedsMicroModule(LowModule + 1) then
      Break;
  end;
  LowCost := Round(RemapClamped(MicroModuleTemplates[LowModule].Priority, 0, 100, 2000, 100));
  LowCost := SeededRandomIntRange(Round(LowCost * 0.8), Round(LowCost * 1.2), LowCost + GetPlayer.DockedTo.Id);
  LowCost := RoundAndTruncateToHundreds(LowCost / 1.5);
  MediumModule := 0;
  for I := 0 to 50 do
  begin
    MediumModule := Station.SelectServiceMicroModule(1, I, False);
    if GetPlayer.NeedsMicroModule(MediumModule + 1) then
      Break;
  end;
  MediumCost := Round(RemapClamped(MicroModuleTemplates[MediumModule].Priority, 0, 100, 2000, 100));
  MediumCost := SeededRandomIntRange(Round(MediumCost * 0.8), Round(MediumCost * 1.2), MediumCost + GetPlayer.DockedTo.Id);
  MediumCost := RoundAndTruncateToHundreds(Min(LowCost div 2, MediumCost / 1.5));
  HighModule := 0;
  for I := 0 to 50 do
  begin
    HighModule := Station.SelectServiceMicroModule(0, I, False);
    if GetPlayer.NeedsMicroModule(HighModule + 1) then
      Break;
  end;
  HighCost := Round(RemapClamped(MicroModuleTemplates[HighModule].Priority, 0, 100, 2000, 100));
  HighCost := SeededRandomIntRange(Round(HighCost * 0.8), Round(HighCost * 1.2), HighCost + GetPlayer.DockedTo.Id);
  HighCost := RoundAndTruncateToTens(Min(MediumCost div 2, HighCost / 1.5));
  Modules[1] := HighModule;
  Costs[1] := HighCost;
  Modules[2] := MediumModule;
  Costs[2] := MediumCost;
  Modules[3] := LowModule;
  Costs[3] := LowCost;
end;

procedure RangerCenterExchangeCosts(out LowCost, MediumCost: Integer);
var
  Attempts, LowModule, MediumModule: Integer;
begin
  Attempts := 1;
  repeat
    Inc(Attempts);
    if (Cardinal(Galaxy.CurrentTurn) + GetPlayer.RandomState) mod 33 = 0 then
      LowModule :=
          Galaxy.SelectMicroModule(0, 20, 17 * Attempts + (Galaxy.CurrentTurn div 57 + 2938629) + GetPlayer.DockedTo.Id, GetPlayer.DockedTo)
    else
      LowModule :=
          Galaxy.SelectMicroModule(10, 30, 17 * Attempts + (Galaxy.CurrentTurn div 57 + 32465621) + GetPlayer.DockedTo.Id, GetPlayer.DockedTo);
    if Attempts > 50 then
      Break;
  until GetPlayer.NeedsMicroModule(LowModule + 1);
  LowCost := Round(RemapClamped(MicroModuleTemplates[LowModule].Priority, 0, 100, 2000, 100));
  LowCost := SeededRandomIntRange(Round(LowCost * 0.8), Round(LowCost * 1.2), LowCost + GetPlayer.DockedTo.Id);
  LowCost := RoundAndTruncateToHundreds(LowCost / 1.5);
  Attempts := 1;
  repeat
    Inc(Attempts);
    MediumModule :=
        Galaxy.SelectMicroModule(31, 69, 17 * Attempts + (Galaxy.CurrentTurn div 57 + 2351417) + GetPlayer.DockedTo.Id, GetPlayer.DockedTo);
    if Attempts > 50 then
      Break;
  until GetPlayer.NeedsMicroModule(MediumModule + 1);
  MediumCost := Round(RemapClamped(MicroModuleTemplates[MediumModule].Priority, 0, 100, 2000, 100));
  MediumCost := SeededRandomIntRange(Round(MediumCost * 0.8), Round(MediumCost * 1.2), MediumCost + GetPlayer.DockedTo.Id);
  MediumCost := RoundAndTruncateToHundreds(Min(LowCost div 2, MediumCost / 1.5));
end;

function DepositNodesAtStation: Integer;
begin
  Result := GetPlayer.GetCarriedNodeCount;
  GetPlayer.DepositCarriedNodes;
  GetPlayer.AchievementStats.CheckNodesAchievement;
  Galaxy.RefreshRangerRatingPlaces;
end;

function BuyRangerCenterModule(ModuleIndex, Cost: Integer): TMicroModule;
var
  BaseNodes: Integer;
  Event: TGalaxyEvent;
begin
  BaseNodes := GetPlayer.BaseNodes;
  Dec(GetPlayer.BaseNodes, Cost);
  if (GetPlayer.BaseNodes <> BaseNodes - Cost) and not GR_Main.CCInterface.GetTamperDetected then
    GR_Main.CCInterface.SetTamperDetected(True);
  BaseNodes := GetPlayer.BaseNodes;
  Result := TMicroModule.Create;
  Result.Init(ModuleIndex);
  GetPlayer.Inventory.Add(Result);
  Event := AddGalaxyEvent('PlayerReceivesMM');
  Event.AddData(Result.Id);
  Event.AddData(ModuleIndex);
  Event.AddData(Cost);
  if (GetPlayer.BaseNodes <> BaseNodes) and not GR_Main.CCInterface.GetTamperDetected then
    GR_Main.CCInterface.SetTamperDetected(True);
end;

function ExchangeModuleForNodes(Module: TMicroModule; LowCost, MediumCost: Integer): Integer;
begin
  Result := Module.CalculateNodeExchangeValue(LowCost, MediumCost);
  GetPlayer.Inventory.Delete(GetPlayer.Inventory.IndexOf(Module));
  Module.Free;
  Inc(GetPlayer.BaseNodes, Result);
  GetPlayer.AchievementStats.CheckNodesAchievement;
  GetPlayer.RefreshDerivedStats(True);
end;

{ business centre }

function BusinessLoanRefusal(out Day: Integer): Integer;
var
  I: Integer;
  Event: TGalaxyEvent;
begin
  Day := 0;
  Result := 0;
  if GetPlayer.CurrentStar.Battle <> 0 then
    Exit(1);
  for I := Galaxy.GalaxyEvents.Count - 1 downto 0 do
  begin
    Event := Galaxy.GalaxyEvents[I];
    if Event.Turn + 1825 < Galaxy.CurrentTurn then
      Break;
    if ((Event.EventType = 'PlayerKillsShip')
            or (Event.EventType = 'PlayerCompanionKillsShip')
            or (Event.EventType = 'PlayerTranclucatorKillsShip'))
        and (Event.GetData(0) = 10) then
    begin
      Day := Event.Turn + 1825;
      Exit(2);
    end;
  end;
end;

procedure BusinessLoanQuotes(out Amounts, Debts, DueTurns: TStationQuote3);
var
  I, Days, Small, Medium, Large: Integer;
  Event: TGalaxyEvent;
  Factor: Double;
begin
  Factor := 1;
  for I := Galaxy.GalaxyEvents.Count - 1 downto 0 do
  begin
    Event := Galaxy.GalaxyEvents[I];
    if Event.Turn + 1095 < Galaxy.CurrentTurn then
      Break;
    if Event.EventType = 'PlayerDebtNullified' then
      Factor := Factor * 0.5;
  end;
  Medium :=
      RoundAndTruncateToHundreds(
          Min(
                  Int64(1000000),
                  Galaxy.AverageRangerCapital
                      div Round(RemapClamped(SeededRandomUnitFloat(Galaxy.CurrentTurn div 191 + GetPlayer.DockedTo.Seed), 0, 1, 3, 6)))
              * Factor
      );
  Small := RoundAndTruncateToHundreds(Medium div 2);
  Large := Medium * 2;
  Days := Round(RemapClamped(SeededRandomUnitFloat(Galaxy.CurrentTurn div 377 + GetPlayer.DockedTo.Seed), 0, 1, 1, 3) * 360);
  Amounts[1] := Large;
  Debts[1] := Round(Large * 1.2);
  DueTurns[1] := Galaxy.CurrentTurn + Days div 2;
  Amounts[2] := Medium;
  Debts[2] := Round(Medium * 1.15);
  DueTurns[2] := Galaxy.CurrentTurn + Days;
  Amounts[3] := Small;
  Debts[3] := Round(Small * 1.1);
  DueTurns[3] := Galaxy.CurrentTurn + Days * 3;
end;

procedure TakeBusinessLoan(Amount, Debt, DueTurn: Integer);
begin
  GetPlayer.DebtAmount := Debt;
  GetPlayer.DebtDueTurn := DueTurn;
  GetPlayer.DebtDefaultCount := 0;
  GetPlayer.SetMoney(GetPlayer.Money + Amount);
end;

procedure RepayBusinessLoan;
begin
  GetPlayer.DebtDefaultCount := 0;
  GetPlayer.SetMoney(GetPlayer.Money - GetPlayer.DebtAmount);
  GetPlayer.DebtAmount := 0;
  GetPlayer.DebtDueTurn := 0;
end;

procedure BusinessDepositQuotes(out Amounts: TStationQuote3; out Rate: Single);
begin
  Amounts[1] := Min(10000000, Max(1000, GetPlayer.Money));
  Amounts[2] := Min(10000000, Max(1000, GetPlayer.Money div 2));
  Amounts[3] := Min(10000000, Max(1000, GetPlayer.Money div 4));
  Rate := RoundTo(RemapClamped(Galaxy.GetFactionControlPercent(sfDominators), 5, 95, 7, 1), -1);
end;

procedure OpenBusinessDeposit(Amount: Integer; Rate: Single);
begin
  GetPlayer.DepositAmount := Amount;
  GetPlayer.DepositInterestRate := Rate;
  GetPlayer.DepositDayCount := 0;
  GetPlayer.DepositStartTurn := Galaxy.CurrentTurn;
  GetPlayer.SetMoney(Max(0, GetPlayer.Money - GetPlayer.DepositAmount));
end;

function WithdrawBusinessDeposit: Integer;
var
  Profit: Integer;
begin
  Result := GetPlayer.ComputeDepositAccruedValue;
  Profit := Result - GetPlayer.DepositAmount;
  GetPlayer.SetMoney(GetPlayer.Money + Result);
  GetPlayer.AchievementStats.CheckInvestorAchievement(Profit);
  GetPlayer.DepositAmount := 0;
  GetPlayer.DepositStartTurn := 0;
  GetPlayer.DepositDayCount := 0;
  GetPlayer.DepositInterestRate := 0;
end;

function MedicalPolicyCost: Integer;
begin
  Result := Galaxy.ComputeScaledAverageMoney(oiHuman);
end;

procedure BuyMedicalPolicy(Cost: Integer);
begin
  GetPlayer.SetMoney(GetPlayer.Money - Cost);
  GetPlayer.MedicalPolicyTicks := 1825;
end;

{ medical centre }

function PolicyHalves: Boolean;
begin
  Result := (GetPlayer.MedicalPolicyTicks > 0) and (GetPlayer.DockedTo.CurrentStar.ControlFaction <> sfPirates);
end;

function DiseaseBaseCost(Index: Integer): Integer;
begin
  Result :=
      GenerateValueForSizeLevel(
          CaptainHealthDefinitions[TCaptainHealthEffect(Index)].MedicalPriceSizeLevel,
          Galaxy.ComputeScaledMiniMoney(GetPlayer.DockedTo.OwnerId),
          Galaxy.ComputeScaledAverageMoney(GetPlayer.DockedTo.OwnerId),
          50,
          (Galaxy.CurrentTurn div 10) * Galaxy.GenerationSeed * Index
      );
end;

function DiseaseTreatmentCost(Index: Integer): Integer;
begin
  Result := DiseaseBaseCost(Index);
  if PolicyHalves then
    Result := Result div 2;
end;

function TreatAllDiseasesCost: Integer;
var
  I, Total: Integer;
begin
  Total := 0;
  for I := 1 to 12 do
    if GetPlayer.CaptainHealth[TCaptainHealthEffect(I)].Progress <> 0 then
      Inc(Total, DiseaseBaseCost(I));
  Result := Total div 3 + Galaxy.ComputeScaledSmallMoney(GetPlayer.DockedTo.OwnerId);
end;

procedure ExamineDiseases;
var
  I: Integer;
begin
  if not GetPlayer.HasPresentDisease then
    Exit;
  for I := 1 to 12 do
    if (GetPlayer.CaptainHealth[TCaptainHealthEffect(I)].Progress <> 0)
        and (GetPlayer.CaptainHealth[TCaptainHealthEffect(I)].Progress < 100) then
    begin
      Inc(GetPlayer.CaptainHealth[TCaptainHealthEffect(I)].ApplicationCount);
      GetPlayer.AchievementStats.CheckAllDiseasesAchievement;
    end;
end;

procedure CureDisease(Index: Integer);
begin
  if Index = 3 then
  begin
    Galaxy.GraphDominatorSurfacesEnabled := True;
    Galaxy.DisableDominatorSurfaces;
  end;
  GetPlayer.CaptainHealth[TCaptainHealthEffect(Index)].Progress := 0;
  GetPlayer.StatusEffectSourceNames[TCaptainHealthEffect(Index)] := '';
end;

procedure TreatDisease(Index, Cost: Integer);
begin
  CureDisease(Index);
  GetPlayer.SetMoney(GetPlayer.Money - Cost);
  GetPlayer.DiseaseImmunity := Min(100, GetPlayer.DiseaseImmunity + 40);
end;

procedure TreatAllDiseases(Cost: Integer);
var
  I: Integer;
begin
  for I := 1 to 12 do
    if GetPlayer.CaptainHealth[TCaptainHealthEffect(I)].Progress <> 0 then
      CureDisease(I);
  GetPlayer.SetMoney(GetPlayer.Money - Cost);
  GetPlayer.DiseaseImmunity := Min(100, GetPlayer.DiseaseImmunity + 80);
end;

procedure StimulantOffers(out Offers: TStimulantOffers; out MaxStimulants, LawStimulants: Integer);
var
  I, OfferCount, Bonus: Integer;
  Seed: Cardinal;
  Rank: TShipRank;
begin
  Offers := [];
  OfferCount := 0;
  Seed := Galaxy.GenerationSeed * (Galaxy.CurrentTurn div 13);
  if GetPlayer.DockedTo.CurrentStar.ControlFaction = sfPirates then
    Rank := GetPlayer.PirateRank
  else
    Rank := GetPlayer.Rank;
  while True do
  begin
    AdvanceRandomSeed(Seed);
    I := SeededRandomIntRange(13, 24, Seed);
    if not (I in Offers) and (SeededRandomUnitFloat(Seed) <= CaptainHealthDefinitions[TCaptainHealthEffect(I)].InfectionChance) then
    begin
      Include(Offers, I);
      Inc(OfferCount);
      if OfferCount > Max(2, (Rank shr 1) + 1) then
        Break;
    end;
  end;
  Bonus := GetPlayer.GetTotalStatBonus(bonStimCapacity) + GetPlayer.CountActiveArtefacts(t_ArtBio);
  MaxStimulants :=
      Max(
          GetPlayer.CountActiveStimulants,
          Floor(
                  SeededRandomFloatRange(Galaxy.CurrentTurn div 70 * GetPlayer.DockedTo.Id, 0, 1)
                      * (Max(2, Max(2, Integer(Rank)) + Bonus) - 1))
              + 2
      );
  LawStimulants := Max(2, Rank);
end;

function StimulantDuration(Index: Integer): Integer;
begin
  Result :=
      CaptainHealthDefinitions[TCaptainHealthEffect(Index)].Duration
          + SeededRandomIntRange(
              CaptainHealthDefinitions[TCaptainHealthEffect(Index)].Duration div 10,
              CaptainHealthDefinitions[TCaptainHealthEffect(Index)].Duration div 3,
              GetPlayer.DockedTo.Id + Index + Galaxy.CurrentTurn div 13);
  Result := Round(Result / GalaxyDifficultyTuning[Galaxy.DifficultyLevels[7]].GoodsEventDurationFactor);
end;

function StimulantCost(Index: Integer): Integer;
begin
  Result :=
      GenerateValueForSizeLevel(
          CaptainHealthDefinitions[TCaptainHealthEffect(Index)].MedicalPriceSizeLevel,
          Galaxy.ComputeScaledSmallMoney(GetPlayer.DockedTo.OwnerId),
          2 * Galaxy.ComputeScaledAverageMoney(GetPlayer.DockedTo.OwnerId),
          50,
          (Galaxy.CurrentTurn div 13) * Galaxy.GenerationSeed * Index
      );
  if PolicyHalves then
    Result := Result div 2;
end;

procedure TakeStimulant(Index, Cost: Integer);
begin
  GetPlayer.CaptainHealth[TCaptainHealthEffect(Index)].Progress := 100;
  GetPlayer.StatusEffectSourceNames[TCaptainHealthEffect(Index)] := '';
  GetPlayer.CaptainHealth[TCaptainHealthEffect(Index)].AppliedTurn := Galaxy.CurrentTurn;
  GetPlayer.CaptainHealth[TCaptainHealthEffect(Index)].ExpireTurn := StimulantDuration(Index) + Galaxy.CurrentTurn;
  GetPlayer.SetMoney(GetPlayer.Money - Cost);
  GetPlayer.DiseaseImmunity := Max(0, GetPlayer.DiseaseImmunity - 20);
  Inc(GetPlayer.StimulantPurchaseCount);
  Inc(GetPlayer.CaptainHealth[TCaptainHealthEffect(Index)].ApplicationCount);
  GetPlayer.AchievementStats.CheckAllDrugsAchievement;
end;

{ any station }

procedure SponsorStationModernization(Cost: Integer);
begin
  GetPlayer.SetMoney(Max(0, GetPlayer.Money - Cost));
  Station.ModernizationSponsor := True;
end;

function NewStationSpecialHull: THull;
var
  Tag: string;
begin
  case GetPlayer.DockedTo.TypeId of
    rstPirateBase: Tag := 'SuperHullPB';
    rstMilitaryBase: Tag := 'SuperHullWB';
    rstScienceBase: Tag := 'SuperHullSB';
  else
    raise Exception.Create('no special ship at this station');
  end;
  Result := THull.Create;
  Result.Init(1000, 8, GetPlayer.DockedTo.OwnerId, htSpecial, -1, False);
  ApplySpecialMicroModule(FindMicroModuleTemplateByCustomTag(Tag), Result);
end;

function MeetsStationSpecialShipTerms: Boolean;
var
  I, CompletedQuests: Integer;
begin
  case GetPlayer.DockedTo.TypeId of
    rstPirateBase:
      Result := (GetPlayer.CivilianKillCount >= 100) and (GetPlayer.GetDominantCareer = rcPirate) and (GetPlayer.Rank >= 5);
    rstMilitaryBase:
      Result := (GetPlayer.PirateKillCount >= 50) and (GetPlayer.GetDominantCareer = rcWarrior) and (GetPlayer.Rank >= 5);
    rstScienceBase:
      begin
        CompletedQuests := 0;
        for I := 0 to GetPlayer.OldQuests.Count - 1 do
          if PPlayerOldQuest(GetPlayer.OldQuests[I]).Successful then
            Inc(CompletedQuests);
        Result := (GetPlayer.DominatorKillCount >= 500) and (GetPlayer.Rank >= 5) and (CompletedQuests >= 20);
      end;
  else
    Result := False;
  end;
end;

function BuyStationSpecialHull: THull;
const
  RelationShipTypes = [htRanger, htPirate..htDiplomat];
  PirateOwners = [oiPeleng];
  CoalitionOwners = [oiMaloc, oiHuman..oiGaal];
var
  Price: Integer;
begin
  Station.SpecialServiceActive := False;
  Result := NewStationSpecialHull;
  Price := Result.GetConditionAdjustedCost;
  if GetPlayer.Money < Price then
  begin
    FreeAndNil(Result);
    Exit;
  end;
  GetPlayer.SetMoney(GetPlayer.Money - Price);
  if GetPlayer.IsOnPlanet then
    GetPlayer.AddItemToPlayerStorage(Result, GetPlayer.CurrentPlanet, -1)
  else
    GetPlayer.AddItemToPlayerStorage(Result, GetPlayer.DockedTo, -1);
  if GetPlayer.DockedTo.TypeId = rstPirateBase then
  begin
    GetPlayer.ChangePlanetRelations(nil, rcmIncrease, 30, [oiPeleng]);
    GetPlayer.ChangeShipRelations(nil, rcmIncrease, 30, RelationShipTypes, PirateOwners);
    GetPlayer.ChangePlanetRelations(nil, rcmDecreaseWithFloor20, 50, [oiMaloc, oiHuman, oiFeyan, oiGaal]);
    GetPlayer.ChangeShipRelations(nil, rcmDecreaseWithFloor20, 50, RelationShipTypes, CoalitionOwners);
  end;
end;

end.
