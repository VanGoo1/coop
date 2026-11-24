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
  Classes,
  aConst,
  aGalaxy,
  aGalaxyStruct,
  aItem,
  aPlanet,
  aRuins;

type
  // A star the dominion may jump to: drawn DrawCount times, which lowers its price.
  TDominionTravelOffer = record
    Star: TStar;
    DrawCount: Integer;
    Cost: Integer;
  end;
  TDominionTravelOffers = array[1..4] of TDominionTravelOffer;

  // Offer 1..3 as the screen numbers its choices.
  TStationQuote3 = array[1..3] of Integer;
  TStimulantOffers = set of 8..39;

  // A business centre's investment project of one kind: offered or not, where (the star of a
  // new station, the planet of a war subsidy) and for how much.
  TInvestmentOffer = record
    Available: Boolean;
    Star: TStar;
    Planet: TPlanet;
    Cost: Integer;
  end;
  TInvestmentOffers = array[cpCreateRangerCenter..cpWarSubsidy] of TInvestmentOffer;

  // What an investment did, for the screen's text.
  TInvestmentResult = record
    Station: TRuins;            // the new station
    Experience: Integer;        // a new ranger centre
    RankPoints: Integer;        // a new military base
    Count: Integer;             // the warriors of a war subsidy
    ShipNames: WideString;      // their names, a line each
  end;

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

// Business centre: the investment projects offered today (not those used too recently).
procedure BusinessInvestmentOffers(out Offers: TInvestmentOffers);
// The project paid for: a station built, a subsidy paid out, the news and the relations.
function MakeInvestment(Kind: TCoalitionProject; const Offer: TInvestmentOffer): TInvestmentResult;
// Trade advice: the price of routes near and far, the trader's discount in percent.
procedure TradeAdviceCosts(out Nearby, Distant, Discount: Integer);
// Up to three profitable trade routes (Galaxy.RandomState moves on); Paths the screen's text.
function FindTradeAdviceRoutes(Nearby: Boolean; out Paths: WideString): Integer;
// The advice paid for: Paths as a note in the ranger's messages.
procedure BuyTradeAdvice(Nearby: Boolean; Cost: Integer; const Paths: WideString);

// Science base (and the dominion's improvement): an item the ranger may improve there, the
// nodes it also costs (dominator items), the improvement made.
function CanImproveAtStation(Item: TEquipment): Boolean;
function StationImprovementNodes(Item: TEquipment; Kind: TImprovementKind): Integer;
procedure ImproveAtStation(Item: TEquipment; Kind: TImprovementKind; Detail: Integer);
// Pirate, military or science base repair: the money it costs (a pirate base's discount taken
// off) and the nodes; 0 money: nothing to repair. The repair made.
procedure StationRepairQuote(out Cost, Nodes: Integer);
procedure RepairAtStation(Cost, Nodes: Integer);
// The satellite the science base sells, bought (nil: no money or too many satellites).
function BuyStationSatellite: TItem;
// Dominator remains and equipment given to a research section; the money paid out.
function IsResearchSaleItem(Item: TEquipment): Boolean;
function SellResearchRemains(Series: TDominatorSeries): Integer;
function SellResearchEquipment(Series: TDominatorSeries): Integer;
function SellResearchItem(Series: TDominatorSeries; Item: TEquipment): Integer;
// The program a finished research sells (logical negation, dematerializer, energotron).
function ResearchProgramOffered(Series: TDominatorSeries): Boolean;
function ResearchProgramCost(Series: TDominatorSeries): Integer;
procedure BuyResearchProgram(Series: TDominatorSeries; Cost: Integer);

// Pirate base. A new face, race and name (Race the race chosen, Cost from NationalityCost).
function NationalityCost(Race: TOwnerId): Integer;
procedure ChangeNationality(Race: TOwnerId; Portrait: Integer; const Name: WideString; Cost: Integer);
// From the coalition to the pirates or back.
function SideChangeCost: Integer;
procedure ChangeSide(Cost: Integer);
// Nodes from the base's reserve: how many, the price after the discount.
procedure PirateNodeQuote(out Count, Cost: Integer);
procedure BuyPirateNodes(Count, Cost: Integer);
// A batch of a program for nodes (in the hold first, then the centres').
function PirateProgramCost(Index: TProgramIndex): Integer;
procedure BuyPirateProgram(Index: TProgramIndex; Cost: Integer);
// Sub-crack: the full price or half of it.
procedure BuySubCrack(Cost: Integer);
function ChameleonCost(Series: TDominatorSeries): Integer;
procedure BuyChameleon(Series: TDominatorSeries; Cost: Integer);

// Military base. The programs the ranger earned against dominators, handed out.
procedure CollectProgramRewards;
// A liberation operation: its price; whether a group was sent (the small price if not).
procedure WarOperationCosts(out Cost, FailCost: Integer);
function OrderWarOperation(Cost, FailCost: Integer): Boolean;
// A promotion the ranger earned, given when the base's screen opens: the new rank's
// equipment (and the Akrin amplifier at rank 7). False: no promotion. A piece of equipment that
// is not a weapon is of a random type; ItemType (Ord, >= 0) asks for that one instead (the
// co-op host repeating the client's promotion).
function PromoteAtMilitaryBase(out Item, Module: TItem; ItemType: Integer = -1): Boolean;

// Ranger centre: a dominator series beaten since the last visit (its quest message closed) and
// the medal for it. False: none (Series, Medal undefined).
function ClaimDominatorVictoryMedal(out Series: TDominatorSeries; out Medal: WideString): Boolean;

// Dominion (the base of a ranger on the pirates' side, checklist p3-gov, sixth part). Its war
// orders cost more for each such order in the last 60 days.
function DominionOrderSurcharge(Cost: Single): Integer;
function DominionRelocationCost(Star: TStar): Integer;
// The ranger's standing for a service: 0 granted, 1 the pirate rank is too low, 2 too little
// credit (license cash) for its CreditCost.
function DominionStanding(RequiredRank: TShipRank; CreditCost: Single): Integer;
// The dominion is flying somewhere, teleporting or held by a script.
function DominionBusy: Boolean;
procedure SpendDominionCredit(CreditCost: Single);
// A ship built of the items chosen (hull to defence generator, then weapons, in the order
// the screen took them; Sources: 0 the hold, 1 the storage here, 2 the dominion's shop) for
// the price of the shop's items (a TPirate). Partner: it became the ranger's partner for Months.
function DominionShipShopPrice(const Items: array of TEquipment; const Sources: array of Byte): Integer;
function BuildDominionShip(const Items: array of TEquipment; const Sources: array of Byte; Price: Integer;
    out Partner: Boolean; out Months: Integer): TObject;
// The major improvement of an item at the discount; the nodes for a dominator item.
function DominionImprovementCost(Item: TEquipment; out Nodes: Integer): Integer;
procedure ImproveAtDominion(Item: TEquipment; Cost, Nodes: Integer);
function PirateLicenseCost: Integer;
procedure BuyPirateLicense(Cost: Integer);
// The stars the dominion may jump to (1..Count) with their prices.
function DominionTravelOffers(out Offers: TDominionTravelOffers): Integer;
procedure OrderDominionTravel(Star: TStar; Cost: Integer);
// The stars the dominion may move to (Assault false) or assault (Faction's stars), in the order
// the screen lists them.
procedure DominionTargetStars(Assault: Boolean; Faction: TStarFaction; Stars: TList);
function DominionAssaultCost(Star: TStar): Integer;
procedure RelocateDominion(Star: TStar; Cost: Integer);
procedure OrderDominionAssault(Star: TStar; Cost: Integer);
// The coalition's next operation the pirates could ambush (nil: none) and its day.
function DominionAmbushTarget(out Turn: Integer): TStar;
function DominionAmbushCost(Star: TStar): Integer;
procedure OrderDominionAmbush(Star: TStar; Cost: Integer);
// A pirate raid: the star raided (nil: too few pirates, only the money spent) and the raiders'
// names. Draws from the dominion's RandomState.
function DominionWarOperationCost: Integer;
function OrderDominionWarOperation(Cost: Integer; out Names: WideString): TStar;

implementation

uses
  Math,
  SysUtils,
  Achievements,
  GR_Main,
  Globals,
  aMyFunction,
  aGalaxyEvent,
  aGroup,
  aKling,
  aPirate,
  aPlayer,
  aScript,
  aRanger,
  aShip,
  aWarrior;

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

{ business centre: investments }

type
  TStationInvestmentTerms = record
    StationType: TShipType;
    ShareOfStars: Single;      // no offer while there are more such stations than this share of the coalition's stars
    Salt: Cardinal;            // in the seed that rules a star out
    MaxStationsInStar: Integer;
    PirateStarsToo: Boolean;   // a pirate base may go to a pirate star, and to a star in a battle
    LowDivisor, HighFactor: Integer;
    CostSeed: Integer;
  end;

const
  StationInvestmentTerms: array[cpCreateRangerCenter..cpCreateMedicalBase] of TStationInvestmentTerms = (
      (StationType: rstRangerCenter; ShareOfStars: 0.33; Salt: 7281; MaxStationsInStar: 2; PirateStarsToo: False;
          LowDivisor: 2; HighFactor: 2; CostSeed: 1171),
      (StationType: rstPirateBase; ShareOfStars: 0.22; Salt: 113223; MaxStationsInStar: 1; PirateStarsToo: True;
          LowDivisor: 2; HighFactor: 2; CostSeed: 1171),
      (StationType: rstMilitaryBase; ShareOfStars: 0.22; Salt: 17823; MaxStationsInStar: 1; PirateStarsToo: False;
          LowDivisor: 2; HighFactor: 3; CostSeed: 1171),
      (StationType: rstScienceBase; ShareOfStars: 0.15; Salt: 11123; MaxStationsInStar: 1; PirateStarsToo: False;
          LowDivisor: 1; HighFactor: 4; CostSeed: 1172),
      (StationType: rstBusinessCenter; ShareOfStars: 0.1; Salt: 9112323; MaxStationsInStar: 1; PirateStarsToo: False;
          LowDivisor: 2; HighFactor: 2; CostSeed: 1173),
      (StationType: rstMedicalBase; ShareOfStars: 0.15; Salt: 1123087; MaxStationsInStar: 1; PirateStarsToo: False;
          LowDivisor: 2; HighFactor: 2; CostSeed: 1174)
  );

function HugeMoney: Integer;
begin
  Result := Galaxy.ComputeScaledHugeMoney(RaceToOwner(GetPlayer.PilotRace));
end;

procedure StationInvestmentOffer(Kind: TCoalitionProject; Index: Integer; var Offer: TInvestmentOffer);
const
  StationTypes = [rstRangerCenter..rstDominion];
var
  I, BestScore, Score: Integer;
  Star, BestStar: TStar;
  Terms: TStationInvestmentTerms;
begin
  Terms := StationInvestmentTerms[Kind];
  if Galaxy.ShipTypeCounts[Terms.StationType] > Galaxy.CountFactionStars(sfCoalition) * Terms.ShareOfStars then
    Exit;
  BestStar := nil;
  BestScore := 0;
  for I := 1 to Galaxy.Stars.Count - 1 do
  begin
    IncrementWrapped(Index, 1, Galaxy.Stars.Count - 1);
    Star := GetPlayer.CurrentStar.StarDistances[Index].Star;
    if (SeededRandomUnitFloat(GetPlayer.DockedTo.Seed + Star.GenerationSeed + Galaxy.CurrentTurn div 60 + Terms.Salt) >= 0.6)
        and (Star.Constellation.Id <> 20)
        and (Star.Constellation.ShipTypeCounts[Terms.StationType] <= 0)
        and (Star.Constellation.CountShipsByTypeMask(StationTypes) < Star.Constellation.Stars.Count)
        and (Star.ShipTypeCounts[Terms.StationType] <= 0)
        and (Star.CountShipsByTypeMask(StationTypes) <= Terms.MaxStationsInStar)
        and (Star.ShipTypeCounts[stKling] <= 0)
        and ((Star.ControlFaction = sfCoalition) or (Terms.PirateStarsToo and (Star.ControlFaction = sfPirates)))
        and (Terms.PirateStarsToo or (Star.Battle = 0) or (Star.CountPirateShips(False) <= 0))
        and (Star.Status.CustomFaction = '')
        and (GetPlayer.CurrentStar <> Star)
        and (Star.DaysSincePlayerVisit >= 30)
        and Star.IsConstellationVisible then
    begin
      Score :=
          Min(40, Star.DaysSincePlayerVisit)
              + 200
              - SeededRandomIntRange(1, 50, Star.GenerationSeed)
              - 10 * Star.Constellation.ShipTypeCounts[Terms.StationType]
              - Star.CountShipsByTypeMask(StationTypes)
              - Round(PointDistance(GetPlayer.CurrentStar.Position, Star.Position));
      if BestScore <= Score then
      begin
        BestScore := Score;
        BestStar := Star;
      end;
    end;
  end;
  if BestStar = nil then
    Exit;
  Offer.Available := True;
  Offer.Star := BestStar;
  Offer.Cost :=
      SeededRandomIntRange(
          HugeMoney div Terms.LowDivisor,
          Terms.HighFactor * HugeMoney,
          Terms.CostSeed * (Integer(Kind) + 13) + BestStar.GenerationSeed
      );
end;

procedure WarSubsidyOffer(Kind: TCoalitionProject; var Offer: TInvestmentOffer);
var
  I, Index, BestScore, Score: Integer;
  Planet, BestPlanet: TPlanet;
begin
  BestPlanet := nil;
  BestScore := 0;
  Index :=
      SeededRandomIntRange(
          0,
          Galaxy.Planets.Count - 1,
          GetPlayer.DockedTo.Seed + Galaxy.GenerationSeed + Galaxy.CurrentTurn div 60 + 174313 + 73163 * Integer(Kind)
      );
  for I := 0 to Galaxy.Planets.Count - 1 do
  begin
    IncrementWrapped(Index, 0, Galaxy.Planets.Count - 1);
    Planet := Galaxy.Planets[Index];
    if Planet.IsCoalitionOwned
        and not Planet.IsMainPiratePlanet
        and (SeededRandomUnitFloat(GetPlayer.DockedTo.Seed + Planet.GenerationSeed + Galaxy.CurrentTurn div 60 + 5889) >= 0.9)
        and (Planet.CurrentStar.ShipTypeCounts[stKling] <= 0)
        and (Planet.OwnerId <> oiPirate)
        and ((Planet.CurrentStar.Battle = 0) or (Planet.CurrentStar.CountPirateShips(False) <= 0))
        and (Planet.CurrentStar.DaysSincePlayerVisit >= 30)
        and Planet.CurrentStar.IsConstellationVisible then
    begin
      Score :=
          Min(40, Planet.CurrentStar.DaysSincePlayerVisit)
              + 200
              - SeededRandomIntRange(1, 50, Planet.GenerationSeed)
              - 10 * Planet.Warriors.Count
              - Round(PointDistance(GetPlayer.CurrentStar.Position, Planet.CurrentStar.Position));
      if BestScore <= Score then
      begin
        BestScore := Score;
        BestPlanet := Planet;
      end;
    end;
  end;
  if BestPlanet = nil then
    Exit;
  Offer.Available := True;
  Offer.Planet := BestPlanet;
  Offer.Cost := SeededRandomIntRange(HugeMoney, 5 * HugeMoney, 1178 * (Integer(Kind) + 13) + BestPlanet.GenerationSeed);
end;

procedure BusinessInvestmentOffers(out Offers: TInvestmentOffers);
var
  Kind: TCoalitionProject;
  Index: Integer;
begin
  for Kind := Low(Offers) to High(Offers) do
  begin
    Offers[Kind].Available := False;
    Offers[Kind].Star := nil;
    Offers[Kind].Planet := nil;
    Offers[Kind].Cost := 0;
    Index :=
        SeededRandomIntRange(
            1,
            Galaxy.Stars.Count - 1,
            GetPlayer.DockedTo.Seed + Galaxy.GenerationSeed + Galaxy.CurrentTurn div 60 + 1743 + 731 * Integer(Kind)
        );
    if GetPlayer.StationServiceLastUseTurns[Kind] > Galaxy.CurrentTurn - StationServiceRepeatPeriods[Kind] then
      Continue;
    case Kind of
      cpCreateRangerCenter..cpCreateMedicalBase:
        StationInvestmentOffer(Kind, Index, Offers[Kind]);
      cpRangersSubsidy:
        if (Galaxy.CountEligibleRangers >= 20)
            and (SeededRandomUnitFloat(Galaxy.CurrentTurn div 71 + GetPlayer.DockedTo.Seed + 16689) >= 0.5) then
        begin
          Offers[Kind].Available := True;
          Offers[Kind].Cost := SeededRandomIntRange(HugeMoney div 4, 2 * HugeMoney, 1123475 * (Integer(Kind) + 13));
        end;
      cpPiratesSubsidy:
        if SeededRandomUnitFloat(Galaxy.CurrentTurn div 71 + GetPlayer.DockedTo.Seed + 5789) >= 0.7 then
        begin
          Offers[Kind].Available := True;
          Offers[Kind].Cost := SeededRandomIntRange(HugeMoney div 2, 2 * HugeMoney, 1175234 * (Integer(Kind) + 13));
        end;
      cpTransportSubsidy:
        if SeededRandomUnitFloat(Galaxy.CurrentTurn div 71 + GetPlayer.DockedTo.Seed + 23739) >= 0.5 then
        begin
          Offers[Kind].Available := True;
          Offers[Kind].Cost := SeededRandomIntRange(HugeMoney div 4, HugeMoney, 117627 * (Integer(Kind) + 13));
        end;
      cpLostSubsidy:
        begin
          Offers[Kind].Available := True;
          Offers[Kind].Cost := SeededRandomIntRange(HugeMoney, 4 * HugeMoney, 1177961 * (Integer(Kind) + 13));
        end;
      cpWarSubsidy:
        WarSubsidyOffer(Kind, Offers[Kind]);
    end;
  end;
end;

function MakeInvestment(Kind: TCoalitionProject; const Offer: TInvestmentOffer): TInvestmentResult;
const
  RangerTypes = [htRanger];
  FriendlyTypes = [htRanger, htTransport..htDiplomat];
  PirateTypes = [htPirate];
  TransportTypes = [htRanger..htFlagship] - [htRanger..htPirate, htDiplomat..htFlagship];
  NewsKeys: array[cpCreateRangerCenter..cpCreateMedicalBase] of WideString = ('RC', 'PB', 'WB', 'SB', 'BK', 'MC');
var
  I, J, Count, Cost: Integer;
  Star: TStar;
  Ship: TShip;
  Ranger: TRanger;
  Warrior: TWarrior;
  Text: WideString;
begin
  Result.Station := nil;
  Result.Experience := 0;
  Result.RankPoints := 0;
  Result.Count := 0;
  Result.ShipNames := '';
  Cost := Offer.Cost;
  GetPlayer.StationServiceLastUseTurns[Kind] := Galaxy.CurrentTurn;
  GetPlayer.SetMoney(GetPlayer.Money - Cost);
  case Kind of
    cpCreateRangerCenter..cpCreateMedicalBase:
      begin
        Result.Station := TRuins.Create;
        Result.Station.Init(StationInvestmentTerms[Kind].StationType, Offer.Star, '');
        Galaxy.AddPlanetNewsWithPlayerBubble(
            gnStationCreated,
            FormatText3(
                PickLocalizedTextVariant('GalaxyNews.CreateNewObject.' + NewsKeys[Kind], Galaxy.CurrentTurn div 10 * GetPlayer.DockedTo.Seed),
                TextHighlightColorTag,
                '<Name>',
                Result.Station.GetName,
                '<Star>',
                Result.Station.CurrentStar.Name,
                '<Sector>',
                Result.Station.CurrentStar.Constellation.GetName
            )
        );
        case Kind of
          cpCreateRangerCenter:
            begin
              Result.Experience := SeededRandomIntRange(1000, 1500, Result.Station.Seed);
              GetPlayer.GainExperience(Result.Experience, esUnscaled);
              Galaxy.UpdateConstellationMilitaryStats;
              GetPlayer.ChangePlanetRelations(nil, rcmIncrease, 10, PlanetOwnerMasks.Coalition);
              GetPlayer.ChangeShipRelations(nil, rcmIncrease, 40, RangerTypes, PlanetOwnerMasks.Coalition);
            end;
          cpCreatePirateBase:
            begin
              Galaxy.UpdateConstellationMilitaryStats;
              GetPlayer.ChangePlanetRelations(nil, rcmDecreaseWithFloor20, 30, [oiFeyan, oiGaal]);
              GetPlayer.ChangePlanetRelations(nil, rcmDecreaseWithFloor20, 10, [oiMaloc, oiHuman]);
              GetPlayer.ChangePlanetRelations(nil, rcmIncrease, 20, [oiPeleng]);
            end;
          cpCreateMilitaryBase:
            begin
              if GetPlayer.OwnerId <> oiPirate then
              begin
                Result.RankPoints := SeededRandomIntRange(50, 200, Result.Station.Seed);
                GetPlayer.AddRankPoints(Result.RankPoints);
              end;
              Galaxy.UpdateConstellationMilitaryStats;
              GetPlayer.ChangePlanetRelations(nil, rcmIncrease, 30, PlanetOwnerMasks.Coalition);
              GetPlayer.ChangeShipRelations(nil, rcmIncrease, 10, FriendlyTypes, PlanetOwnerMasks.Coalition);
              GetPlayer.ChangeShipRelations(nil, rcmDecreaseWithFloor20, 30, PirateTypes, PlanetOwnerMasks.Coalition);
            end;
          cpCreateScienceBase:
            begin
              Galaxy.UpdateConstellationMilitaryStats;
              GetPlayer.ChangeShipRelations(nil, rcmIncrease, 25, RangerTypes, PlanetOwnerMasks.Coalition);
            end;
          cpCreateBusinessCenter:
            begin
              Galaxy.UpdateConstellationMilitaryStats;
              GetPlayer.ChangeShipRelations(nil, rcmIncrease, 30, TransportTypes, PlanetOwnerMasks.Coalition);
            end;
          cpCreateMedicalBase:
            begin
              Galaxy.UpdateConstellationMilitaryStats;
              GetPlayer.ChangeShipRelations(nil, rcmIncrease, 30, FriendlyTypes, PlanetOwnerMasks.Coalition);
            end;
        end;
        if Kind <> cpCreatePirateBase then
          TryAddAchievementProgress('RUINS', 1);
      end;
    cpRangersSubsidy:
      begin
        Count := 0;
        for I := 1 to Galaxy.Rangers.Count - 1 do
        begin
          Ranger := Galaxy.Rangers[I];
          if (GetPlayer <> Ranger) and not Ranger.ExcludedFromRating and (Ranger.Wealth <= Galaxy.AverageRangerCapital) then
            Inc(Count);
        end;
        for I := 1 to Galaxy.Rangers.Count - 1 do
        begin
          Ranger := Galaxy.Rangers[I];
          if (GetPlayer <> Ranger) and not Ranger.ExcludedFromRating and (Ranger.Wealth <= Galaxy.AverageRangerCapital) then
            Ranger.SetMoney(Ranger.Money + Round(Cost / Count));
        end;
        Galaxy.AddPlanetNewsWithPlayerBubble(
            gnCoalitionInvestment,
            FormatText1(
                PickLocalizedTextVariant(
                    'Investment.' + CoalitionProjectNames[Kind] + '.GalaxyMessage',
                    Integer(Kind) + Galaxy.CurrentTurn div 10 * GetPlayer.DockedTo.Seed
                ),
                TextHighlightColorTag,
                '<Money>',
                IntToStr(Cost)
            )
        );
      end;
    cpPiratesSubsidy, cpTransportSubsidy:
      begin
        if Kind = cpPiratesSubsidy then
          Count := Max(1, Galaxy.ShipTypeCounts[stPirate])
        else
          Count := Max(1, Galaxy.ShipTypeCounts[stTransport]);
        for I := 0 to Galaxy.Stars.Count - 1 do
        begin
          Star := Galaxy.Stars[I];
          for J := 0 to Star.Ships.Count - 1 do
          begin
            Ship := Star.Ships[J];
            if ((Kind = cpPiratesSubsidy) and (Ship.TypeId = stPirate))
                or ((Kind = cpTransportSubsidy) and (Ship.TypeId = stTransport)) then
              Ship.SetMoney(Ship.Money + Cost div Count);
          end;
        end;
      end;
    cpWarSubsidy:
      begin
        Result.Count := SeededRandomIntRange(4, 7, Offer.Planet.GenerationSeed + Galaxy.CurrentTurn div 60);
        Result.ShipNames := #13#10;
        for I := 1 to Result.Count do
        begin
          Warrior := TObject(Offer.Planet.BuyWarrior(100)) as TWarrior;
          Warrior.Name := Warrior.Name + ' ' + GetPlayer.Name;
          Result.ShipNames := Result.ShipNames + Warrior.GetName + #13#10;
        end;
        Text :=
            PickLocalizedTextVariant(
                'Investment.' + CoalitionProjectNames[Kind] + '.GalaxyMessage',
                Integer(Kind) + Galaxy.CurrentTurn div 10 * GetPlayer.DockedTo.Seed
            );
        ReplaceTextToken(Text, '<BK>', GetPlayer.DockedTo.Name, TextHighlightColorTag);
        ReplaceTextToken(Text, '<Count>', IntToStr(Result.Count), TextHighlightColorTag);
        ReplaceTextToken(Text, '<Planet>', Offer.Planet.Name, TextHighlightColorTag);
        ReplaceTextToken(Text, '<Star>', Offer.Planet.CurrentStar.Name, TextHighlightColorTag);
        ReplaceTextToken(Text, '<Money>', IntToStr(Cost), TextHighlightColorTag);
        Galaxy.AddPlanetNewsWithPlayerBubble(gnCoalitionInvestment, Text);
        Offer.Planet.ChangeRelationToRanger(GetPlayer, 100);
        GetPlayer.ChangePlanetRelations(nil, rcmIncrease, 20, PlanetOwnerMasks.Coalition);
        GetPlayer.ChangeShipRelations(nil, rcmDecreaseWithFloor20, 30, PirateTypes, PlanetOwnerMasks.Coalition);
      end;
  end;
  if Kind in [cpPiratesSubsidy, cpTransportSubsidy, cpLostSubsidy] then
    Galaxy.AddPlanetNewsWithPlayerBubble(
        gnCoalitionInvestment,
        FormatText2(
            PickLocalizedTextVariant(
                'Investment.' + CoalitionProjectNames[Kind] + '.GalaxyMessage',
                Integer(Kind) + Galaxy.CurrentTurn div 10 * GetPlayer.DockedTo.Seed
            ),
            TextHighlightColorTag,
            '<Money>',
            IntToStr(Cost),
            '<BK>',
            GetPlayer.DockedTo.Name
        )
    );
  if Kind = cpLostSubsidy then
  begin
    GetPlayer.ChangePlanetRelations(nil, rcmIncrease, 30, PlanetOwnerMasks.Coalition);
    GetPlayer.ChangeShipRelations(nil, rcmIncrease, 20, FriendlyTypes, PlanetOwnerMasks.Coalition);
    GetPlayer.ChangeShipRelations(nil, rcmDecreaseWithFloor20, 20, PirateTypes, PlanetOwnerMasks.Coalition);
  end;
end;

{ business centre: trade advice }

procedure TradeAdviceCosts(out Nearby, Distant, Discount: Integer);
begin
  Nearby :=
      RoundAndTruncateToTens(
          Min(
                  GetPlayer.Money div 100,
                  SeededRandomIntRange(
                      Galaxy.ComputeScaledMiniMoney(oiHuman) div 2,
                      2 * Galaxy.ComputeScaledMiniMoney(oiHuman),
                      Galaxy.GenerationSeed + Galaxy.CurrentTurn div 10
                  ))
              + 30
      );
  Distant :=
      RoundAndTruncateToTens(
          SeededRandomIntRange(Nearby div 3, Nearby div 2, Galaxy.GenerationSeed + Galaxy.CurrentTurn div 10 + 1231341) + 10
      );
  Discount := Round(GetPlayer.CareerStatus[rcTrader] / 1.3) + 1;
  Nearby := Max(Int64(10), Nearby - Round(Nearby / 100 * Discount));
  Distant := Max(Int64(5), Distant - Round(Distant / 100 * Discount));
end;

function FindTradeAdviceRoutes(Nearby: Boolean; out Paths: WideString): Integer;
type
  TRoute = record
    FromPlanet, ToPlanet: TPlanet;
    GoodsIndex: Byte;
  end;
var
  I, Attempts, J: Integer;
  GoodsMask: TItemTypeMask;
  Routes: array[1..3] of TRoute;
  Found: Boolean;
  Text: WideString;
begin
  Result := 0;
  Paths := '';
  GoodsMask := [Ord(t_Food)..Ord(t_Narcotics)];
  for I := Low(Routes) to High(Routes) do
  begin
    Routes[I].FromPlanet := nil;
    Routes[I].ToPlanet := nil;
  end;
  for I := Low(Routes) to High(Routes) do
  begin
    Attempts := 0;
    repeat
      Inc(Attempts);
      if Attempts > 100 then
      begin
        if I = Low(Routes) then
        begin
          Result := 0;
          Paths := '';
        end;
        Exit;
      end;
      Found :=
          GetPlayer.FindProfitableTradeRoute(
              Nearby,
              AdvanceRandomSeed(Galaxy.RandomState) + Byte(Nearby),
              Routes[I].FromPlanet,
              Routes[I].ToPlanet,
              Routes[I].GoodsIndex,
              GoodsMask
          );
      for J := Low(Routes) to I - 1 do
        if Routes[I].GoodsIndex = Routes[J].GoodsIndex then
          Found := False;
    until Found;
    Exclude(GoodsMask, Routes[I].GoodsIndex);
    Inc(Result);
    Text := LocalizedColorText('FormRuins.BK.Trade.BKFindTradePath');
    ReplaceTextToken(Text, '<Num>', IntToStr(I), '');
    ReplaceTextToken(Text, '<Goods>', GoodsMarket[Routes[I].GoodsIndex].DisplayName, TextHighlightColorTag);
    ReplaceTextToken(Text, '<FromPlanet>', Routes[I].FromPlanet.Name, TextHighlightColorTag);
    ReplaceTextToken(Text, '<FromStar>', Routes[I].FromPlanet.CurrentStar.Name, TextHighlightColorTag);
    ReplaceTextToken(
        Text,
        '<Buy>',
        IntToStr(GetPlayer.ShopGoodsPurchasePrice(Routes[I].GoodsIndex, Routes[I].FromPlanet)),
        TextHighlightColorTag
    );
    ReplaceTextToken(Text, '<Cnt>', IntToStr(Routes[I].FromPlanet.Goods[Routes[I].GoodsIndex].Count), TextHighlightColorTag);
    ReplaceTextToken(Text, '<ToPlanet>', Routes[I].ToPlanet.Name, TextHighlightColorTag);
    ReplaceTextToken(Text, '<ToStar>', Routes[I].ToPlanet.CurrentStar.Name, TextHighlightColorTag);
    ReplaceTextToken(Text, '<Sale>', IntToStr(GetPlayer.ShopGoodsSellPrice(Routes[I].GoodsIndex, Routes[I].ToPlanet)), TextHighlightColorTag);
    if Paths = '' then
      Paths := Text
    else
      Paths := Paths + #13#10 + Text;
  end;
end;

procedure BuyTradeAdvice(Nearby: Boolean; Cost: Integer; const Paths: WideString);
var
  Panel: WideString;
begin
  if Nearby then
    Panel := LocalizedColorText('FormRuins.BK.Trade.BKAfterOkNeaPanel')
  else
    Panel := LocalizedColorText('FormRuins.BK.Trade.BKAfterOkFarPanel');
  ReplaceTextToken(Panel, '<Date>', Galaxy.FormatTurnDate(Galaxy.CurrentTurn), GreenColorTag);
  ReplaceTextToken(Panel, '<BK>', GetPlayer.DockedTo.Name, GreenColorTag);
  GetPlayer.SetMoney(GetPlayer.Money - Cost);
  AddOrUpdatePlayerBubbleFor(GetPlayer, pmUserNote, Galaxy.CurrentTurn, Panel + #13#10 + Paths, '');
end;

{ science base }

function CanImproveAtStation(Item: TEquipment): Boolean;
var
  I: Integer;
  Artefact: TItem;
begin
  Result := False;
  if Item = nil then
    Exit;
  if GetPlayer.Inventory.IndexOf(Item) >= 0 then
    Exit((Item.ItemType in [t_Hull..t_CustomWeapon])
        and Item.CanImprove
        and GetPlayer.CanUseEquipmentTech(Item)
        and GetPlayer.CanRepairEquipmentTech(Item));
  for I := 0 to GetPlayer.Artefacts.Count - 1 do
  begin
    Artefact := GetPlayer.Artefacts[I];
    if (Artefact is TArtefactTranclucator) and (TShip(TArtefactTranclucator(Artefact).Ship).GetHull = Item) then
      Exit(Item.CanImprove);
  end;
end;

function StationImprovementNodes(Item: TEquipment; Kind: TImprovementKind): Integer;
begin
  if Item.OwnerId = oiDominator then
    Result := Round(Item.CalculateImprovementCost(Kind) * 0.01)
  else
    Result := 0;
end;

procedure ImproveAtStation(Item: TEquipment; Kind: TImprovementKind; Detail: Integer);
begin
  GetPlayer.SetMoney(GetPlayer.Money - Item.CalculateImprovementCost(Kind));
  if Item.OwnerId = oiDominator then
    GetPlayer.ConsumeAvailableNodes(StationImprovementNodes(Item, Kind), nil);
  Item.DetailImprovement := Detail;
  Item.Improve(Kind);
  GetPlayer.RefreshDerivedStats(True);
end;

// The nodes a repair of the equipped dominator weapons takes (1 at least when there is one).
function StationRepairNodes: Integer;
var
  I: Integer;
  Item: TEquipment;
begin
  Result := 0;
  for I := 0 to GetPlayer.Inventory.Count - 1 do
  begin
    Item := GetPlayer.Inventory[I];
    if Item.EquippedFlag <> 0 then
      if (Item is TWeapon) and (TWeapon(Item).GetWeaponInfo.Availability = waNotSoldAndNodeRepair) and Item.NeedsRepair then
        if Station.CanRepairEquipmentTech(Item) then
          Inc(Result, Item.CalculateRepairCost);
  end;
  if Result > 0 then
  begin
    Result := Round(Result * 0.0025);
    if Result = 0 then
      Result := 1;
  end;
end;

procedure StationRepairQuote(out Cost, Nodes: Integer);
var
  EquipmentCost: Integer;
begin
  Nodes := 0;
  case Station.TypeId of
    rstPirateBase:
      begin
        Nodes := StationRepairNodes;
        Cost := Station.GetRepairCost(GetPlayer);
        if Cost <> 0 then
          Cost := Max(Int64(1), Cost - Round(Cost / 100 * GetPlayer.GetPirateServiceDiscount));
      end;
    rstMilitaryBase:
      Cost := Station.GetRepairCost(GetPlayer);
    rstScienceBase:
      begin
        Nodes := StationRepairNodes;
        Cost := Station.CalculateRepairCost(GetPlayer, EquipmentCost);
      end;
  else
    Cost := 0;
  end;
end;

procedure RepairAtStation(Cost, Nodes: Integer);
begin
  if Nodes > 0 then
    GetPlayer.ConsumeAvailableNodes(Nodes, nil);
  if Station.TypeId = rstPirateBase then
    GetPlayer.SetMoney(GetPlayer.Money + (Station.GetRepairCost(GetPlayer) - Cost));
  Station.RepairShipEquipment(GetPlayer);
  GetPlayer.RefreshDerivedStats(True);
  if Station.TypeId = rstPirateBase then
    GetPlayer.AddPirateCareerActivity(4);
end;

function BuyStationSatellite: TItem;
var
  Satellite: TSatellite;
begin
  Result := nil;
  Satellite := Station.SatelliteOffer;
  if (Satellite = nil) or (Galaxy.CountExistingSatellites >= GetPlayer.GetSatelliteLimit) or (GetPlayer.Money < Satellite.Cost) then
    Exit;
  GetPlayer.SetMoney(GetPlayer.Money - Satellite.Cost);
  GetPlayer.Inventory.Add(Satellite);
  Station.SatelliteOffer := nil;
  Station.RegenerateSatelliteOffer;
  Result := Satellite;
end;

function IsResearchLetter(Item: TItem): Boolean;
var
  I: Integer;
  Quest: PQuest;
begin
  Result := False;
  if (Item is TUselessItem) and (Item.ScriptItem = nil) then
    for I := 0 to GetPlayer.Quests.Count - 1 do
    begin
      Quest := GetPlayer.Quests[I];
      if Quest.QuestType = qtSendLetter then
        if LocalizedColorText(WideString('Quest.SendLetter.' + IntToStr(Quest.QuestNumber) + '.SysName'))
            = (Item as TUselessItem).ConfigBlockName then
          Result := True;
    end;
end;

function IsResearchSaleItem(Item: TEquipment): Boolean;
begin
  Result :=
      (Item.OwnerId = oiDominator)
          and (Item.EquippedFlag = 0)
          and (Item.NoDropFlag = 0)
          and (Item.CustomFaction = '')
          and not (Item is THull);
end;

function SellResearchRemains(Series: TDominatorSeries): Integer;
var
  I: Integer;
  Item: TEquipment;
begin
  Result := 0;
  for I := GetPlayer.Inventory.Count - 1 downto 0 do
  begin
    Item := GetPlayer.Inventory[I];
    if (Item.OwnerId = oiDominator) and (Item.DominatorSeries = Series) and (Item.NoDropFlag = 0) and (Item is TUselessItem) then
      if not IsResearchLetter(Item) and (Item.CustomFaction = '') then
      begin
        Inc(Galaxy.DominatorResearch[Series].Material, Item.Weight);
        Inc(Result, 2 * Item.Cost);
        GetPlayer.Inventory.Delete(I);
        Item.Free;
      end;
  end;
  GetPlayer.SetMoney(GetPlayer.Money + Result);
  GetPlayer.RefreshDerivedStats(True);
end;

function SellResearchEquipment(Series: TDominatorSeries): Integer;
var
  I: Integer;
  Item: TEquipment;
begin
  Result := 0;
  for I := GetPlayer.Inventory.Count - 1 downto 0 do
  begin
    Item := GetPlayer.Inventory[I];
    if (Item.OwnerId = oiDominator)
        and not (Item is TUselessItem)
        and (Item.EquippedFlag = 0)
        and (Item.NoDropFlag = 0)
        and (Item.ItemType <> t_Protoplasm)
        and (Item.ItemType <> t_MicroModule)
        and (Item.CustomFaction = '') then
    begin
      Inc(Galaxy.DominatorResearch[Series].Material, Item.Weight);
      Inc(Result, Item.Cost);
      GetPlayer.Inventory.Delete(I);
      Item.Free;
    end;
  end;
  GetPlayer.SetMoney(GetPlayer.Money + Result);
  GetPlayer.RefreshDerivedStats(True);
end;

function SellResearchItem(Series: TDominatorSeries; Item: TEquipment): Integer;
begin
  Inc(Galaxy.DominatorResearch[Series].Material, Item.Weight);
  if (Item.DominatorSeries = Series) and (Item is TUselessItem) then
    Result := Item.Cost * 2
  else
    Result := Item.Cost;
  GetPlayer.SetMoney(GetPlayer.Money + Result);
  GetPlayer.Inventory.Delete(GetPlayer.Inventory.IndexOf(Item));
  GetPlayer.RefreshDerivedStats(True);
  Item.Free;
end;

const
  ResearchPrograms: array[TDominatorSeries] of TProgramIndex = (prgLogicalNegation, prgDematerial, prgEnergotron);

function ResearchProgramOffered(Series: TDominatorSeries): Boolean;
begin
  Result :=
      Galaxy.IsDominatorSeriesUnresolved(Series)
          and Galaxy.IsDominatorResearchComplete([Series])
          and not GetPlayer.HasProgram(ResearchPrograms[Series]);
end;

function ResearchProgramCost(Series: TDominatorSeries): Integer;
begin
  Result :=
      RoundAndTruncateToHundreds(
          Min(Galaxy.ComputeScaledHugeMoney(oiHuman) * 2, GetPlayer.Wealth div 30) * ResearchProgramCostFactors[Series]
      );
end;

procedure BuyResearchProgram(Series: TDominatorSeries; Cost: Integer);
begin
  GetPlayer.SetMoney(GetPlayer.Money - Cost);
  GetPlayer.ProgramCounts[ResearchPrograms[Series]] := 1;
end;

{ pirate base }

// Each change of nationality (side) in the last year makes the next one half as dear again.
function RecentChangeFactor(const EventType: WideString): Double;
var
  I: Integer;
begin
  Result := 1;
  for I := Galaxy.GalaxyEvents.Count - 1 downto 0 do
  begin
    if TGalaxyEvent(Galaxy.GalaxyEvents[I]).Turn + TurnsPerYear < Galaxy.CurrentTurn then
      Break;
    if TGalaxyEvent(Galaxy.GalaxyEvents[I]).EventType = EventType then
      Result := Result * 1.5;
  end;
end;

function NationalityCost(Race: TOwnerId): Integer;
begin
  Result := Round(Galaxy.ComputeScaledBigMoney(Race) * RecentChangeFactor('PlayerChangesNationality'));
end;

procedure ChangeNationality(Race: TOwnerId; Portrait: Integer; const Name: WideString; Cost: Integer);
const
  RelationShipTypes = [htRanger, htPirate..htDiplomat];
var
  RangerIndex, J: Integer;
  Event: TGalaxyEvent;
begin
  GetPlayer.PortraitFaceId := Portrait;
  GetPlayer.PilotRace := Race;
  if GetPlayer.OwnerId <> oiPirate then
    GetPlayer.OwnerId := RaceToOwner(Race);
  GetPlayer.Name := Name;
  GetPlayer.SetMoney(Max(0, GetPlayer.Money - Max(0, Cost)));
  GetPlayer.AddPirateCareerActivity(8);
  Inc(GetPlayer.NationalityChangeCount);
  TryAddAchievementProgress('MANYFACES', 1);
  for J := 1 to 12 do
    if not CaptainHealthDefinitions[TCaptainHealthEffect(J)].Disabled then
      if not (RaceToOwner(GetPlayer.PilotRace) in CaptainHealthDefinitions[TCaptainHealthEffect(J)].AllowedOwners)
          and (GetPlayer.CaptainHealth[TCaptainHealthEffect(J)].Progress < 100) then
      begin
        GetPlayer.CaptainHealth[TCaptainHealthEffect(J)].Progress := 0;
        GetPlayer.StatusEffectSourceNames[TCaptainHealthEffect(J)] := '';
      end;
  GetPlayer.ChangePlanetRelations(nil, rcmRaiseTo, 70, PlanetOwnerMasks.Coalition);
  GetPlayer.ChangeShipRelations(nil, rcmRaiseTo, 70, RelationShipTypes, PlanetOwnerMasks.Coalition);
  if MainPiratePlanet <> nil then
  begin
    RangerIndex := Galaxy.Rangers.IndexOf(GetPlayer);
    if Byte(MainPiratePlanet.RangerRelations[RangerIndex]) < 45 then
      MainPiratePlanet.RangerRelations[RangerIndex] := Pointer(45);
  end;
  GetPlayer.ChangeShipRelations(nil, rcmRaiseTo, 45, RelationShipTypes, PlanetOwnerMasks.PirateClan);
  Event := AddGalaxyEvent('PlayerChangesNationality');
  Event.AddData(Ord(GetPlayer.PilotRace));
end;

function SideChangeCost: Integer;
var
  I: Integer;
begin
  Result := Galaxy.ComputeScaledHugeMoney(oiHuman);
  for I := Galaxy.GalaxyEvents.Count - 1 downto 0 do
  begin
    if TGalaxyEvent(Galaxy.GalaxyEvents[I]).Turn + TurnsPerYear < Galaxy.CurrentTurn then
      Break;
    if TGalaxyEvent(Galaxy.GalaxyEvents[I]).EventType = 'PlayerChangesSide' then
      Result := Min(Int64(MaxMonetaryValue), Round(Result * 1.5));
  end;
end;

procedure ChangeSide(Cost: Integer);
const
  RelationShipTypes = [htRanger, htPirate..htDiplomat];
var
  Event: TGalaxyEvent;
  RangerIndex: Integer;
  Relation: Byte;
begin
  if GetPlayer.OwnerId = oiPirate then
    GetPlayer.OwnerId := RaceToOwner(GetPlayer.PilotRace)
  else
    GetPlayer.OwnerId := oiPirate;
  GetPlayer.SetMoney(GetPlayer.Money - Cost);
  Inc(GetPlayer.SideChangeCount);
  TrySetAchievementProgress('SIDECHANGER', GetPlayer.SideChangeCount);
  RangerIndex := Galaxy.Rangers.IndexOf(GetPlayer);
  if MainPiratePlanet <> nil then
    Relation := Byte(MainPiratePlanet.RangerRelations[RangerIndex])
  else
    Relation := 0;
  if GetPlayer.OwnerId = oiPirate then
  begin
    if (Relation < 45) and (MainPiratePlanet <> nil) then
      MainPiratePlanet.RangerRelations[RangerIndex] := Pointer(45);
    GetPlayer.ChangeShipRelations(nil, rcmRaiseTo, 45, RelationShipTypes, PlanetOwnerMasks.PirateClan);
    GetPlayer.ChangePlanetRelations(nil, rcmCapAt, 20, PlanetOwnerMasks.Coalition);
    GetPlayer.ChangeShipRelations(nil, rcmCapAt, 20, RelationShipTypes, PlanetOwnerMasks.Coalition);
  end
  else
  begin
    GetPlayer.ChangePlanetRelations(nil, rcmRaiseTo, 45, PlanetOwnerMasks.Coalition);
    GetPlayer.ChangeShipRelations(nil, rcmRaiseTo, 45, RelationShipTypes, PlanetOwnerMasks.Coalition);
    if (Relation > 20) and (MainPiratePlanet <> nil) then
      MainPiratePlanet.RangerRelations[RangerIndex] := Pointer(20);
    GetPlayer.ChangeShipRelations(nil, rcmCapAt, 20, RelationShipTypes, PlanetOwnerMasks.PirateClan);
  end;
  Event := AddGalaxyEvent('PlayerChangesSide');
  Event.AddData(Ord(GetPlayer.OwnerId = oiPirate));
end;

procedure PirateNodeQuote(out Count, Cost: Integer);
var
  FullCost: Integer;
begin
  Count := Station.GetNodeSaleBatchSize;
  FullCost := Galaxy.ScaleGoodsPriceByGalaxyAge(Count * 10 * 3);
  Cost := Max(Int64(1), FullCost - Round(FullCost / 100 * GetPlayer.GetPirateServiceDiscount));
end;

procedure BuyPirateNodes(Count, Cost: Integer);
var
  Stack: TProtoplasm;
  Item: TItem;
  I: Integer;
begin
  GetPlayer.SetMoney(GetPlayer.Money - Cost);
  Dec(GetPlayer.DockedTo.NodeReserve, Count);
  GetPlayer.AddPirateCareerActivity(4);
  for I := 1 to GetPlayer.Inventory.Count - 1 do
  begin
    Item := GetPlayer.Inventory[I];
    if Item is TProtoplasm then
    begin
      Stack := Item as TProtoplasm;
      Stack.Init(Stack.StackCount + Count, 1);
      Exit;
    end;
  end;
  Stack := TProtoplasm.Create;
  Stack.Init(Count, 1);
  GetPlayer.Inventory.Add(Stack);
end;

function PirateProgramCost(Index: TProgramIndex): Integer;
begin
  Result :=
      Max(Int64(100), PirateProgramBaseCosts[Index] - Round(PirateProgramBaseCosts[Index] / 100 * GetPlayer.GetPirateServiceDiscount));
end;

procedure BuyPirateProgram(Index: TProgramIndex; Cost: Integer);
var
  CarriedNodes: Integer;
begin
  CarriedNodes := GetPlayer.GetAvailableNodeCount(nil);
  if CarriedNodes > 0 then
    GetPlayer.ConsumeAvailableNodes(Cost, nil);
  if Cost > CarriedNodes then
    GetPlayer.BaseNodes := Max(0, GetPlayer.BaseNodes - (Cost - CarriedNodes));
  Inc(GetPlayer.ProgramCounts[Index], PirateProgramBatchSizes[Index]);
  GetPlayer.AddPirateCareerActivity(3);
end;

procedure BuySubCrack(Cost: Integer);
begin
  GetPlayer.SetMoney(GetPlayer.Money - Cost);
  GetPlayer.ProgramCounts[prgSabCrack] := 1;
end;

function ChameleonCost(Series: TDominatorSeries): Integer;
var
  BaseCost, SeriesCost: Single;
begin
  BaseCost := Max(1000, Galaxy.ComputeScaledBigMoney(GetPlayer.DockedTo.OwnerId));
  case Series of
    dsKeller: SeriesCost := BaseCost * 1.1;
    dsBlazer: SeriesCost := BaseCost * 1.2;
  else
    SeriesCost := BaseCost * 1.3;
  end;
  Result := Round(SeriesCost + GetPlayer.ChameleonCharges[Series] * SeriesCost * 0.1);
end;

procedure BuyChameleon(Series: TDominatorSeries; Cost: Integer);
begin
  Inc(GetPlayer.ChameleonCharges[Series]);
  GetPlayer.SetMoney(Max(0, GetPlayer.Money - Cost));
end;

{ military base }

procedure CollectProgramRewards;
var
  I: TProgramIndex;
begin
  for I := Low(ProgramNames) to High(ProgramNames) do
    if GetPlayer.ProgramRewardStocks[I] > 0 then
    begin
      Inc(GetPlayer.ProgramCounts[I], GetPlayer.ProgramRewardStocks[I]);
      GetPlayer.ProgramRewardStocks[I] := 0;
    end;
  GetPlayer.LastDominatorProgramRewardTurn := Galaxy.CurrentTurn;
  GetPlayer.DestroyedDominatorHullMass := 0;
end;

procedure WarOperationCosts(out Cost, FailCost: Integer);
begin
  FailCost := RoundAndTruncateToTens(Galaxy.ComputeScaledSmallMoney(oiHuman));
  Cost := RoundAndTruncateToHundreds(Galaxy.ComputeScaledHugeMoney(oiHuman));
  Cost :=
      RoundAndTruncateToHundreds(
          Cost
              * RemapClamped(
                  Galaxy.CurrentTurn - GetPlayer.StationServiceLastUseTurns[cpWarOperation],
                  0,
                  StationServiceRepeatPeriods[cpWarOperation],
                  7.7,
                  1)
      );
end;

function OrderWarOperation(Cost, FailCost: Integer): Boolean;
begin
  Result := Galaxy.TryCreateLiberationGroup;
  if Result then
  begin
    GetPlayer.SetMoney(GetPlayer.Money - Cost);
    GetPlayer.StationServiceLastUseTurns[cpWarOperation] := Galaxy.CurrentTurn;
    GetPlayer.ChangePlanetRelations(nil, rcmIncrease, 25, [oiMaloc]);
    GetPlayer.ChangePlanetRelations(nil, rcmIncrease, 15, [oiHuman, oiFeyan, oiGaal]);
    GetPlayer.ChangePlanetRelations(nil, rcmIncrease, 5, [oiPeleng]);
  end
  else
    GetPlayer.SetMoney(GetPlayer.Money - FailCost);
end;

function PromoteAtMilitaryBase(out Item, Module: TItem; ItemType: Integer): Boolean;
var
  ModuleIndex, Weight, Level: Integer;
  Seed: Cardinal;
  Kind: TItemType;
  Info: PWeaponInfo;
  MinimumSizeFactor, MaximumSizeFactor: Single;
begin
  Item := nil;
  Module := nil;
  Result := (GetPlayer.OwnerId <> oiPirate) and GetPlayer.TryPromoteRank;
  if not Result then
    Exit;
  GetPlayer.AchievementStats.CheckCommanderAchievement;
  if GetPlayer.Rank = 7 then
  begin
    ModuleIndex := FindMicroModuleTemplateByCustomTag('AkrinAmplifier');
    Module := TMicroModule.Create;
    if ModuleIndex >= 0 then
      (Module as TMicroModule).Init(ModuleIndex)
    else
      (Module as TMicroModule)
          .Init(Galaxy.SelectMicroModule(1, 15, Galaxy.GenerationSeed + Cardinal(Galaxy.CurrentTurn), GetPlayer.DockedTo));
    GetPlayer.Inventory.Add(Module);
  end;
  Seed := Galaxy.CurrentTurn div 50 * (GetPlayer.DockedTo.Id * (GetPlayer.Rank + 11));
  MinimumSizeFactor := EquipmentSizeFactors[4];
  MaximumSizeFactor := EquipmentSizeFactors[2];
  if NextRandomIntRange(1, 100, Seed) > 70 then
  begin
    Info :=
        Galaxy.SelectWeaponInfo(
            Seed,
            [waFree, waCoalitionOnly, OwnerWeaponAvailability[GetPlayer.DockedTo.OwnerId]],
            Min(Galaxy.TechLevel + 2, 8),
            Galaxy.TechLevel
        );
    Seed := Galaxy.CurrentTurn div 33 * (GetPlayer.DockedTo.Id * (GetPlayer.Rank + 17));
    Weight := NextRandomIntRange(Round(Info.AverageSize * MinimumSizeFactor), Round(Info.AverageSize * MaximumSizeFactor), Seed);
    Level := Round(RemapClamped(Round(RemapClamped(Ord(GetPlayer.Rank), 0, 7, 1, 5)), 1, 5, 3, 8));
    Item := CreateGeneratedWeapon(Info, Weight, Level, GetPlayer.DockedTo.OwnerId);
  end
  else
  begin
    if (ItemType >= Ord(Low(TItemType))) and (ItemType <= Ord(High(TItemType))) and (TItemType(ItemType) in UtilityEquipmentTypes) then
      Kind := TItemType(ItemType)
    else
      Kind := TItemType(PickRandomItemType(UtilityEquipmentTypes));
    Seed := Galaxy.CurrentTurn div 33 * (GetPlayer.DockedTo.Id * (GetPlayer.Rank + 17));
    Weight :=
        NextRandomIntRange(
            Round(GetAverageItemSize(Kind) * MinimumSizeFactor),
            Round(GetAverageItemSize(Kind) * MaximumSizeFactor),
            Seed
        );
    Level := Round(RemapClamped(Ord(GetPlayer.Rank), 0, 7, 3, 8));
    Item := CreateGeneratedEquipment(Kind, Weight, Level, GetPlayer.DockedTo.OwnerId);
  end;
  if Item = nil then
    raise Exception.Create('eq=nil');
  GetPlayer.Inventory.Add(Item);
end;

{ ranger centre }

function ClaimDominatorVictoryMedal(out Series: TDominatorSeries; out Medal: WideString): Boolean;
const
  Keys: array[TDominatorSeries] of WideString = ('BlazerWin', 'KellerWin', 'TerronWin');
var
  MessageEntry: TMessagePlayer;
  Candidate: TDominatorSeries;
begin
  Result := False;
  if (Galaxy.TerronSeriesResolvedTurn = 0) and (Galaxy.KellerSeriesResolvedTurn = 0) and (Galaxy.BlazerSeriesResolvedTurn = 0) then
    Exit;
  for Candidate := dsBlazer to dsTerron do
  begin
    MessageEntry := FindPlayerBubbleByKeyFor(GetPlayer, Keys[Candidate], False);
    if (MessageEntry <> nil) and (MessageEntry.Kind = pmQuestActive) then
    begin
      MessageEntry.Kind := pmQuestSucceeded;
      MessageEntry.WasRead := False;
      Series := Candidate;
      Medal := GetPlayer.AwardRandomMedal;
      Exit(True);
    end;
  end;
end;

{ dominion }

function DominionOrderSurcharge(Cost: Single): Integer;
var
  I: Integer;
  EventType: WideString;
begin
  for I := Galaxy.GalaxyEvents.Count - 1 downto 0 do
  begin
    if TGalaxyEvent(Galaxy.GalaxyEvents[I]).Turn + 60 < Galaxy.CurrentTurn then
      Break;
    EventType := TGalaxyEvent(Galaxy.GalaxyEvents[I]).EventType;
    if (EventType = 'PlayerOrdersPirateAmbush') or (EventType = 'PlayerOrdersPirateRaid') or (EventType = 'PlayerOrdersPirateAssault') then
      Cost := Min(100000000.0, Cost * 1.5);
  end;
  Result := RoundAndTruncateToHundreds(Cost);
end;

function DominionRelocationCost(Star: TStar): Integer;
var
  Discount: Byte;
begin
  Discount := GetPlayer.GetPirateServiceDiscount;
  Result :=
      Min(
          MaxMonetaryValue,
          Round(
              (PointDistanceSquared(GetPlayer.DockedTo.CurrentStar.Position, Star.Position) + 6400)
                  * SeededRandomIntRange(
                      Galaxy.ComputeScaledHugeMoney(oiHuman) div 2,
                      Galaxy.ComputeScaledHugeMoney(oiHuman) * 2,
                      Star.GenerationSeed + 1171 + GetPlayer.DockedTo.CurrentStar.GenerationSeed)
                  / 6400
                  * (100 - Discount)
                  / 100
          )
      );
end;

function DominionStanding(RequiredRank: TShipRank; CreditCost: Single): Integer;
begin
  if GetPlayer.PirateRank < RequiredRank then
    Result := 1
  else if (Galaxy.AverageRangerCapital * CreditCost / 600 > GetPlayer.PirateLicenseCash) and (GetPlayer.PirateRank < 7) then
    Result := 2
  else
    Result := 0;
end;

function DominionBusy: Boolean;
begin
  Result := (Station.FlyToStar <> nil) or (Station.Order = soTeleport) or Station.HasScriptControl;
end;

procedure SpendDominionCredit(CreditCost: Single);
begin
  GetPlayer.PirateLicenseCash := Max(0, Round((GetPlayer.PirateLicenseCash - Galaxy.AverageRangerCapital * CreditCost / 600) * 0.85));
end;

function DominionShipShopPrice(const Items: array of TEquipment; const Sources: array of Byte): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to High(Items) do
    if Sources[I] = 2 then
      Inc(Result, Items[I].Cost);
end;

function BuildDominionShip(const Items: array of TEquipment; const Sources: array of Byte; Price: Integer;
    out Partner: Boolean; out Months: Integer): TObject;
var
  Ship: TPirate;
  Planet: TPlanet;
  TotalCost, I, J: Integer;
  Item: TEquipment;
  Entry: PStorageEntry;
begin
  if Price > 0 then
    GetPlayer.SetMoney(Max(0, GetPlayer.Money - Price));
  Ship := TPirate.Create;
  Planet := GetPlayer.DockedTo.CurrentStar.SelectRandomInhabitedPlanet;
  TotalCost := 0;
  for I := 0 to High(Items) do
  begin
    Item := Items[I];
    case Sources[I] of
      0: GetPlayer.Inventory.Delete(GetPlayer.Inventory.IndexOf(Item));
      1:
        for J := 0 to GetPlayer.StorageEntries.Count - 1 do
        begin
          Entry := GetPlayer.StorageEntries[J];
          if (Entry <> nil) and (Entry.Item = Item) then
          begin
            GetPlayer.StorageEntries.Delete(J);
            GetPlayer.RefreshStorageBubbles;
            Dispose(Entry);
            Break;
          end;
        end;
    else
      if Station.EquipmentShop.IndexOf(Item) >= 0 then
        Station.EquipmentShop.Delete(Station.EquipmentShop.IndexOf(Item));
    end;
    Ship.Inventory.Add(Item);
    Ship.EquipItem(Item);
    Inc(TotalCost, Item.Cost);
  end;
  Ship.InitGenerated(Planet, TotalCost div 10 + 1000, 0);
  Ship.DockedTo := GetPlayer.DockedTo;
  Ship.TrainSkillsAutomatically;
  Ship.RefreshEquipmentEvaluationMetrics;
  Ship.ChangeRelationToRanger(GetPlayer, 100);
  Partner := GetPlayer.GetMaxDominionShips > GetPlayer.PiratePartners.Count;
  Months := 0;
  if Partner then
  begin
    Ship.PartnerShip := GetPlayer;
    Months := Ship.CalculatePartnershipMonths(TotalCost, Ship);
    Ship.PartnershipDaysRemaining := 30 * Months;
    GetPlayer.PiratePartners.Add(Ship);
    GetPlayer.AchievementStats.CheckMasterAchievement;
  end;
  Result := Ship;
end;

function DominionImprovementCost(Item: TEquipment; out Nodes: Integer): Integer;
var
  Discount: Byte;
begin
  Discount := GetPlayer.GetPirateServiceDiscount;
  Result := Item.CalculateImprovementCost(ikMajor);
  if Item.OwnerId = oiDominator then
    Nodes := Round(Result * 0.01 * 1.5 * (100 - Discount) / 100)
  else
    Nodes := 0;
  Result := Round(Result * (100 - Discount) / 100);
end;

procedure ImproveAtDominion(Item: TEquipment; Cost, Nodes: Integer);
begin
  GetPlayer.SetMoney(GetPlayer.Money - Cost);
  if Item.OwnerId = oiDominator then
    GetPlayer.ConsumeAvailableNodes(Nodes, nil);
  Item.ImproveAtScientificBase;
  GetPlayer.RefreshDerivedStats(True);
end;

function PirateLicenseCost: Integer;
begin
  Result := RoundAndTruncateToTens(RemapClamped(GetPlayer.PirateLicenseTicks, 0, TurnsPerYear, Galaxy.ComputeScaledAverageMoney(oiHuman), 0));
  Result := Round(Result * (100 - GetPlayer.GetPirateServiceDiscount) / 100);
end;

procedure BuyPirateLicense(Cost: Integer);
begin
  GetPlayer.SetMoney(GetPlayer.Money - Cost);
  GetPlayer.PirateLicenseTicks := TurnsPerYear;
end;

function DominionTravelOffers(out Offers: TDominionTravelOffers): Integer;
var
  Seed: Cardinal;
  Star: TStar;
  I, J: Integer;
  Duplicate: Boolean;
  Discount: Byte;

  function QuoteCost(Index: Integer): Integer;
  begin
    Result :=
        Min(
            MaxMonetaryValue,
            Round(
                Galaxy.ComputeScaledHugeMoney(oiHuman)
                    / Offers[Index].DrawCount
                    * PointDistanceSquared(GetPlayer.CurrentStar.Position, Offers[Index].Star.Position)
                    / 1600
                    * (100 - Discount)
                    / 100
            )
        );
  end;
begin
  Discount := GetPlayer.GetPirateServiceDiscount;
  Seed := GetPlayer.DockedTo.Seed + Galaxy.CurrentTurn div 31 + GetPlayer.CurrentStar.GenerationSeed;
  Result := 0;
  for I := 1 to 4 do
  begin
    Star := Galaxy.Stars[NextRandomIntRange(0, Galaxy.Stars.Count - 1, Seed)];
    if (GetPlayer.CurrentStar <> Star)
        and Star.IsConstellationVisible
        and ((Star.Constellation.Id <> 20) or (Galaxy.CoalitionDefeatedTurn <> 0)) then
    begin
      Duplicate := False;
      for J := 1 to Result do
        if Offers[J].Star = Star then
        begin
          Duplicate := True;
          Inc(Offers[J].DrawCount);
          Offers[J].Cost := QuoteCost(J);
        end;
      if not Duplicate then
      begin
        Inc(Result);
        Offers[Result].Star := Star;
        Offers[Result].DrawCount := 1;
        Offers[Result].Cost := QuoteCost(Result);
      end;
    end;
  end;
end;

procedure OrderDominionTravel(Star: TStar; Cost: Integer);
begin
  GetPlayer.QueuedTravelTarget := Star;
  GetPlayer.SetMoney(GetPlayer.Money - Cost);
  SpendDominionCredit(0.5);
  Station.RelocationAge := (Station.RelocationAge - 45) div 2;
end;

procedure DominionTargetStars(Assault: Boolean; Faction: TStarFaction; Stars: TList);
const
  StationMask = [rstRangerCenter..rstDominion];
var
  I, Index, First, Last: Integer;
  Star: TStar;
  Constellations: TList;
  Fits: Boolean;
begin
  First := 1;
  Last := Galaxy.Stars.Count - 1;
  Index := SeededRandomIntRange(First, Last, GetPlayer.DockedTo.Seed + Galaxy.GenerationSeed + Galaxy.CurrentTurn div 60 + 1141);
  Constellations := TList.Create;
  try
    for I := 1 to Galaxy.Stars.Count - 1 do
      if not GetPlayer.NoJump then
      begin
        IncrementWrapped(Index, First, Last);
        Star := GetPlayer.CurrentStar.StarDistances[Index].Star;
        if Star.NoComeKling or (Constellations.IndexOf(Star.Constellation) >= 0) then
          Continue;
        if Assault then
          Fits :=
              (SeededRandomUnitFloat(GetPlayer.DockedTo.Seed + Star.GenerationSeed + Galaxy.CurrentTurn div 60 + 1387) >= 0.8)
                  and (Star.Constellation.Id <> 20)
                  and (Star.Constellation.ShipTypeCounts[rstDominion] <= 0)
                  and (Star.Dominion = nil)
                  and (Star.ControlFaction = Faction)
                  and (Star.Status.CustomFaction = '')
                  and (GetPlayer.DockedTo.CurrentStar <> Star)
                  and Star.IsConstellationVisible
        else
          Fits :=
              (SeededRandomUnitFloat(GetPlayer.DockedTo.Seed + Star.GenerationSeed + Galaxy.CurrentTurn div 60 + 1387) >= 0.6)
                  and (Star.Constellation.Id <> 20)
                  and ((Star.Constellation.ShipTypeCounts[rstDominion] <= 0)
                      or (GetPlayer.DockedTo.CurrentStar.Constellation = Star.Constellation))
                  and (Star.Constellation.CountShipsByTypeMask(StationMask) < Star.Constellation.Stars.Count)
                  and (Star.Dominion = nil)
                  and (Star.CountShipsByTypeMask(StationMask) <= 2)
                  and (Star.ShipTypeCounts[stKling] <= 0)
                  and (Star.ControlFaction = sfPirates)
                  and (Star.Battle = 0)
                  and (Star.Status.CustomFaction = '')
                  and (GetPlayer.DockedTo.CurrentStar <> Star)
                  and Star.IsConstellationVisible;
        if Fits then
        begin
          Stars.Add(Star);
          Constellations.Add(Star.Constellation);
        end;
      end;
  finally
    Constellations.Free;
  end;
end;

function DominionAssaultCost(Star: TStar): Integer;
begin
  Result := DominionOrderSurcharge(DominionRelocationCost(Star) * 2.5);
end;

procedure RelocateDominion(Star: TStar; Cost: Integer);
begin
  GetPlayer.SetMoney(GetPlayer.Money - Cost);
  SpendDominionCredit(1);
  Station.RelocationAge := (Station.RelocationAge - 150) div 2;
  GetPlayer.DockedTo.OrderTeleport(Star, Station.SelectTeleportArrivalPoint(Star), 10, True);
  GetPlayer.DockedTo.CurrentStar.Dominion := nil;
  Star.Dominion := GetPlayer.DockedTo;
end;

procedure OrderDominionAssault(Star: TStar; Cost: Integer);
begin
  GetPlayer.SetMoney(GetPlayer.Money - Cost);
  SpendDominionCredit(1);
  Station.RelocationAge := (Station.RelocationAge - 150) div 2;
  Station.FlyToStar := Star;
  Station.FlyDate := Galaxy.CurrentTurn + 12;
end;

function DominionAmbushTarget(out Turn: Integer): TStar;
var
  I: Integer;
  Star: TStar;
  Group: TGroup;
  Base: TRuins;
  Entry: TGroupRouteOrder;
begin
  Result := nil;
  Turn := 0;
  for I := 0 to Galaxy.LiberationGroups.Count - 1 do
  begin
    Group := Galaxy.LiberationGroups[I];
    if (Group = nil) or (Group.Ships.Count <= 0) then
      Continue;
    Entry := Group.Route[Length(Group.Route) - 1];
    if Entry.Kind = soJump then
    begin
      Star := TStar(Entry.Target);
      if Star = nil then
        Continue;
      if Star.IsConstellationVisible
          and ((Star.ControlFaction <> sfCoalition) or (Star.Status.CustomFaction <> ''))
          and ((Group.Route[2].WaitUntilTurn < Turn) or (Result = nil)) then
      begin
        Result := Star;
        Turn := Group.Route[2].WaitUntilTurn;
      end;
    end;
  end;
  Base := Galaxy.FindMilitaryBaseInTransit;
  if Base <> nil then
  begin
    Star := Base.FlyToStar;
    // The native fallback is outside the destination eligibility conjunction.
    if ((Star <> nil)
            and Star.IsConstellationVisible
            and ((Star.ControlFaction <> sfCoalition) or (Star.Status.CustomFaction <> ''))
            and (Base.FlyDate < Turn))
        or (Result = nil) then
    begin
      Result := Star;
      Turn := Base.FlyDate;
    end;
  end;
end;

function DominionAmbushCost(Star: TStar): Integer;
begin
  Result := DominionOrderSurcharge(DominionRelocationCost(Star) * 1.5);
end;

procedure OrderDominionAmbush(Star: TStar; Cost: Integer);
var
  Event: TGalaxyEvent;
begin
  Event := AddGalaxyEvent('PlayerOrdersPirateAmbush');
  Event.AddData(Star.Id);
  GetPlayer.SetMoney(GetPlayer.Money - Cost);
  SpendDominionCredit(1.5);
  Station.RelocationAge := (Station.RelocationAge - 150) div 2;
  Station.FlyToStar := Star;
  if Star.ControlFaction = sfPirates then
    Station.FlyDate := Galaxy.CurrentTurn + 12
  else
    Station.FlyDate := Galaxy.CurrentTurn + 16;
end;

function DominionWarOperationCost: Integer;
begin
  Result := DominionOrderSurcharge(Galaxy.ComputeScaledHugeMoney(oiHuman));
end;

function OrderDominionWarOperation(Cost: Integer; out Names: WideString): TStar;
var
  I, J, K, Available, BestAvailable, Total, BestTotal: Integer;
  Ship: TShip;
  Strength: Extended;
  Target, Candidate, Origin: TStar;
  Event: TGalaxyEvent;

  function CanReach(Ship: TShip; Origin: TStar): Boolean;
  begin
    Result :=
        not ((Ship.GetFuelTanks = nil)
            or (Ship.GetEngine = nil)
            or (PointDistance(Origin.Position, Target.Position) > Min(Ship.GetFuelTanks.Capacity, Ship.GetEngine.JumpRange) + 10));
  end;

  function IsFree(Ship: TShip): Boolean;
  begin
    Result := not Ship.OrderAbsolute and (Ship.AbsoluteScriptOrder = 0) and not Ship.IsOutsideStarSpace and (Ship.ScriptShip = nil);
  end;

  function IsPirateOrigin(Origin: TStar): Boolean;
  begin
    Result :=
        (Origin.ControlFaction = sfPirates)
            and (Origin.Status.CustomFaction = '')
            and (Origin.Battle = 0)
            and (Origin.CountForcesByOwnerGroups(Strength, True, True, False, False) <= 0);
  end;

begin
  Names := '';
  GetPlayer.SetMoney(GetPlayer.Money - Cost);
  if MainPiratePlanet <> nil then
    MainPiratePlanet.ChangeRelationToRanger(GetPlayer, 10);
  Result := nil;
  BestAvailable := 0;
  BestTotal := 0;
  for I := 0 to Galaxy.Stars.Count - 1 do
  begin
    Candidate := Galaxy.Stars[I];
    if (Candidate.Constellation.Id <> 20)
        and Candidate.IsConstellationVisible
        and not Candidate.NoComeKling
        and not IsStarProtectedByScript(Candidate)
        and (Candidate.ControlFaction <> sfPirates) then
    begin
      Available := 0;
      Total := 0;
      Target := Candidate;
      for J := 0 to Galaxy.Stars.Count - 1 do
      begin
        Origin := Galaxy.Stars[J];
        if (Candidate <> Origin) and IsPirateOrigin(Origin) then
          for K := 0 to Origin.Ships.Count - 1 do
          begin
            Ship := Origin.Ships[K];
            if (Ship is TPirate) and (Ship.OwnerId = oiPirate) and (Ship.PartnerShip = nil) and CanReach(Ship, Origin) then
            begin
              Inc(Total);
              if IsFree(Ship) then
                Inc(Available);
            end;
          end;
      end;
      if Available > BestAvailable then
      begin
        BestAvailable := Available;
        BestTotal := Total;
        Result := Candidate;
      end;
    end;
  end;
  if (Result = nil) or (BestTotal < 10) or (BestAvailable < 7) then
    Exit(nil);
  Target := Result;
  BestAvailable := Min(GetPlayer.PirateRank + 7, BestAvailable);
  // Native completes each pass even after the requested ship count is reached.
  while BestAvailable > 0 do
    for J := 1 to Galaxy.Stars.Count - 1 do
    begin
      Origin := Target.StarDistances[J].Star;
      if IsPirateOrigin(Origin) then
        for K := 0 to Origin.Ships.Count - 1 do
        begin
          Ship := Origin.Ships[K];
          if (Ship is TPirate) and (Ship.OwnerId = oiPirate) and (Ship.PartnerShip = nil) and CanReach(Ship, Origin) and IsFree(Ship) then
            if NextRandomIntRange(1, 10, GetPlayer.DockedTo.RandomState) < 3 then
            begin
              Ship.OrderJump(Target, True);
              TPirate(Ship).RaidPressure := TPirate(Ship).RaidPressure + 10;
              if Names = '' then
                Names := Ship.GetFullName(' ')
              else
                Names := Names + #13#10 + Ship.GetFullName(' ');
              Dec(BestAvailable);
            end;
        end;
    end;
  Event := AddGalaxyEvent('PlayerOrdersPirateRaid');
  Event.AddData(Target.Id);
end;

end.
