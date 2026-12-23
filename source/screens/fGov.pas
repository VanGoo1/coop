unit fGov;

{$I GameOptions.inc}

interface

uses
  GameEvents,
  GI_MessageLoop,
  aRanger,
  fPanelLoad,
  fPanelMain,
  fPanelPlanet,
  EC_Str,
  EC_BlockPar,
  EC_CacheFont,
  GI_Label,
  aGalaxyStruct,
  aItem,
  aShip,
  Types;

type

  TfGov = class;

  TfGov = class(TMessageLoopGIWithMainPanel)
    PlanetPanel: TfPanelPlanet;
    LoadPanel: TfPanelLoad;
    DialogText: WideString;
    // How the battle that the words shown now are about ended (PendingTransition 2..4), 0 once the
    // player answered; KeptOutcome: they are shown again when the screen opens on day KeptTurn.
    BattleOutcome, KeptOutcome, KeptTurn: Integer;
    BattleText: WideString;
    FormattedTextLength: Integer;
    DialogRefreshTimer: PCallbackTimerGI;
    NextChoiceTop: Integer;
    AnimationRestartRequested: Boolean;
    QuestOffer: TQuest;
    QuestNegotiationLevel: Integer;
    QuestRewardStep: Integer;
    QuestDurationStep: Integer;
    // Co-op: the prison is chosen after a planetary battle was cancelled (ChoosePrisonInsteadOfBattle).
    PrisonAfterBattle: Boolean;
    ScriptDialogNames: TStringsEC;
    ScriptDialogCursor: Integer;
    PlanetBattleMapId: Integer;
    PendingTransition: Integer;
    UseHdPortrait: Boolean;
    UseClassicPortrait: Boolean;
    PortraitPanel: TObjectGI;
    SavedChoiceScroll: Integer;
    procedure OnOpen; override;
    procedure OnClose; override;
    procedure SelectMusic; override;
    procedure ProcessMouseWheel(KeyState: Cardinal; Point: TPoint; Delta: Integer); override;
    procedure InitializeLayout; override;
    procedure ExecuteUiCode(Block: TBlockParEC; Key: Cardinal); override;
    constructor Create;
    destructor Destroy; override;
    procedure EndTurnClicked(Sender: TObjectGI);
    procedure ShipClicked(Sender: TObjectGI);
    procedure RequestAnimationRestart;
    procedure PortraitAnimationComplete(Sender: TObjectGI);
    procedure UpdatePortraitAnimation(Talking: Boolean);
    procedure RememberChoiceScroll;
    procedure ClearDialogChoices;
    procedure BuildCancelledBattleChoices;
    // The day of the galaxy that comes next has the battle's result: the screen says the same on it.
    procedure KeepBattleOutcome(Turn: Integer);
    procedure AddChoice(Text: WideString; Value: PtrInt; Callback: TDialogChoiceEventGI);
    procedure ChoiceMouseEnter(Sender: TObjectGI);
    procedure ChoiceMouseLeave(Sender: TObjectGI);
    procedure ChoiceMouseDown(Sender: TObjectGI; KeyState: Cardinal; Point: TPoint);
    procedure ChoiceMouseUp(Sender: TObjectGI; KeyState: Cardinal; Point: TPoint);
    procedure RestartTextPresentation(RestartAnimation: Boolean);
    procedure AdvanceTextPresentation(Timer: PCallbackTimerGI; UserData: PtrInt);
    function CreateDialogObject(LabelControl: TLabelGI; Item: PFontObjectEC): TObjectGI;
    procedure MainPanelKeyDown(Sender: TObjectGI; Key: Cardinal);
    procedure AddMessageClicked(Sender: TObjectGI);
    procedure RefreshGovernmentDialog;
    procedure BuildGovernmentChoices(SkipScriptResponseText: Boolean);
    function TurnInAnyQuest(var ResponseText: WideString): Boolean;
    procedure AddBuiltinGovernmentChoices;
    procedure ContinueScriptDialog;
    procedure AddScriptTakeoffChoice(Caption: WideString);
    procedure AddScriptPlanetChoice(Caption: WideString);
    procedure AddScriptGoodsChoice(Caption: WideString);
    procedure AddScriptShopChoice(Caption: WideString);
    procedure AddScriptHangarChoice(Caption: WideString);
    procedure AddScriptNewsExitChoice(Caption: WideString);
    procedure BuildQuestOfferChoices;
    procedure StartScriptMessage(Action: PtrInt);
    procedure RunScriptAnswer(Answer: PtrInt);
    procedure RunScriptAnswerKeepingScroll(Answer: PtrInt);
    procedure RunScriptTakeoffAnswer(Answer: PtrInt);
    procedure RunScriptPlanetAnswer(Answer: PtrInt);
    procedure RunScriptGoodsAnswer(Answer: PtrInt);
    procedure RunScriptShopAnswer(Answer: PtrInt);
    procedure RunScriptHangarAnswer(Answer: PtrInt);
    procedure RunScriptNewsExitAnswer(Answer: PtrInt);
    procedure EnterPrison(Action: PtrInt);
    procedure ContinueAfterPrison(Action: PtrInt);
    procedure ShowBribeOffer(Action: PtrInt);
    procedure PayBribe(Action: PtrInt);
    procedure DeclineBribe(Action: PtrInt);
    procedure RequestQuest(Action: PtrInt);
    procedure MakeQuestEasier(Action: PtrInt);
    procedure MakeQuestHarder(Action: PtrInt);
    procedure AcceptQuest(Action: PtrInt);
    procedure RejectQuest(Action: PtrInt);
    procedure PermanentlyDeclineQuest(Action: PtrInt);
    procedure DeclinePlanetBattle(Action: PtrInt);
    procedure ConfirmDeclineAllPlanetBattles(Action: PtrInt);
    procedure DeclineAllPlanetBattles(Action: PtrInt);
    procedure CancelDeclineAllPlanetBattles(Action: PtrInt);
    procedure ShowPlanetBattleSupport(Action: PtrInt);
    procedure StartPlanetBattleWithoutSupport(Action: PtrInt);
    procedure StartPlanetBattleWithReinforcements(Action: PtrInt);
    procedure StartPlanetBattleWithBombardment(Action: PtrInt);
    procedure DeclineBattleAndLeave(Action: PtrInt);
    procedure ChoosePrisonInsteadOfBattle(Action: PtrInt);
    procedure ShowMapOffer(Action: PtrInt);
    procedure BuyMap(Action: PtrInt);
    procedure DeclineMapOffer(Action: PtrInt);
    procedure ShowPrisonBail(Action: PtrInt);
    procedure PayPrisonBail(Action: PtrInt);
    procedure CancelPrisonBail(Action: PtrInt);
    procedure ReturnToPlanet(Action: PtrInt);
    procedure ExitGovernment(Action: PtrInt);
    procedure RunInjectedAnswer(Answer: PtrInt);
    procedure RunInjectedAnswerKeepingScroll(Answer: PtrInt);
    procedure RunScriptRestartAnswer(Answer: PtrInt);
    procedure AddScriptRestartChoice(Caption: WideString);
  end;

var

  GovernmentBattleDifficulty: Integer;

// Government actions shared by the screen and the co-op host (CoopCommands, checklist p3-gov):
// each changes the state for GetPlayer at the planet where it is landed, as the screen did.
// Cost of the bribe that the government asks (ShowBribeOffer).
function GovernmentBribeCost: Integer;
procedure PayGovernmentBribe(Cost: Integer);
// Cost of the map of the uncharted neighbour constellation (ShowMapOffer).
function GovernmentMapCost: Integer;
procedure BuyGovernmentMap(Cost: Integer);
// Ship is a prisoner of this planet that the screen lists for bail (ShowPrisonBail).
function IsBailablePrisoner(Ship: TShip): Boolean;
procedure BailOutPrisoner(Ship: TShip);
// The quest offered is taken; a letter to deliver (qtSendLetter) is put into the hold and returned.
function TakeGovernmentQuest(const Offer: TQuest): TItem;
// A text quest offered is closed for good (the government does not offer it again).
procedure CloseGovernmentQuest(const Offer: TQuest);
// The planetary battle BattleMapId is declined.
procedure RecordDeclinedPlanetBattle(BattleMapId: Integer);
// The government's planetary battle BattleMapId has ended: Mode 2 lost, 3 won, 4 cancelled, at
// Difficulty (1 without support, 2 with reinforcements, 3 with bombardment); BattleStatistics from the
// battle. The money (a loss pays a little too), the relation, the reward of a win, the battle
// history. Returns the government's text for a loss or a win; Money: what the ranger got.
function FinishGovernmentPlanetBattle(BattleMapId, Difficulty, Mode: Integer;
    const BattleStatistics: TPlanetBattleStatistics; out Money: Integer): WideString;
// The ranger goes to the planet's prison, and leaves it after its term (the prison quest).
procedure GoToPrison;
procedure LeavePrison;

implementation

uses
  GameDiagnostics,
  CoopDialogs,
  GI_MessageBox,
  aGalaxyEvent,
  fEquipmentShop,
  fGalaxy2,
  Classes,
  SysUtils,
  Math,
  GameInput,
  Globals,
  GlobalsV,
  GR_Main,
  GI_Main,
  GI_DialogueLayout,
  GI_Panel,
  GI_Image,
  GI_GAI,
  GI_PanelScrollBar,
  GI_ScrollBar,
  GI_GraphButton,
  aGalaxy,
  aConst,
  aPlayer,
  aPlanet,
  aScript,
  aMyFunction,
  aSaveLoad,
  fSaveManager,
  fHangar,
  fShip2,
  fTalk,
  ThreadCalc,
  aCalc,
  Achievements,
  aPirate,
  aNormalShip,
  Robot,
  fPlanetQuest,
  CoopCommands,
  CoopSession;

{ Government actions shared with the co-op host }

function GovernmentBribeCost: Integer;
var
  RelationDeficit: Integer;
begin
  RelationDeficit := 100 - GetPlayer.CurrentPlanet.RelationToShip(GetPlayer);
  Result :=
      Round(
          RemapClamped(RelationDeficit, 0, 100, 1, 5)
              * (Galaxy.AverageRangerCapital div 100)
              * OwnerInfo[GetPlayer.CurrentPlanet.OwnerId].FuelPriceFactor
      );
end;

procedure PayGovernmentBribe(Cost: Integer);
begin
  GetPlayer.SetMoney(GetPlayer.Money - Cost);
  if GetPlayer.CurrentPlanet.OwnerId = oiPirate then
  begin
    if MainPiratePlanet <> nil then
      MainPiratePlanet.ChangeRelationToRanger(GetPlayer, 100)
    else
      GetPlayer.CurrentPlanet.ChangeRelationToRanger(GetPlayer, 100);
  end
  else
  begin
    GetPlayer.CurrentPlanet.ChangeRelationToRanger(GetPlayer, 100);
    GetPlayer.ChangePlanetRelations(GetPlayer.CurrentStar, rcmIncrease, 20, PlanetOwnerMasks.Coalition);
  end;
end;

function GovernmentMapCost: Integer;
begin
  Result := RoundAndTruncateToTens(Min(GetPlayer.Wealth div 40, Galaxy.ComputeScaledBigMoney(GetPlayer.CurrentPlanet.OwnerId)) + 50);
end;

procedure BuyGovernmentMap(Cost: Integer);
begin
  GetPlayer.SetMoney(GetPlayer.Money - Cost);
  (TObject(GetPlayer.CurrentPlanet.FindUnchartedNeighborConstellation) as TConstellation).Visible := True;
  GetPlayer.AchievementStats.CheckMapBuilderAchievement;
end;

function IsBailablePrisoner(Ship: TShip): Boolean;
begin
  Result := (GetPlayer.CurrentPlanet = Ship.CurrentPlanet)
      and ((Ship.ScriptShip = nil) or ((Ship.ScriptShip as TScriptShip).State.StateKind = sskNormalAI))
      and Ship.IsInPrison
      and (Ship.GetPrisonTermRemaining > 0);
end;

procedure BailOutPrisoner(Ship: TShip);
begin
  if Ship.IsInPrison then
  begin
    GetPlayer.SetMoney(Max(0, GetPlayer.Money - Ship.GetPrisonReleaseCost));
    Ship.ClearPrisonTerm;
    Ship.ChangeRelationToRanger(GetPlayer, 100);
    Ship.OrderTakeoff;
    Inc(GetPlayer.AchievementStats.PrisonersBailedOut);
    TrySetAchievementProgress('PRISONBAIL', GetPlayer.AchievementStats.PrisonersBailedOut);
  end;
end;

function TakeGovernmentQuest(const Offer: TQuest): TItem;
var
  Quest: PQuest;
  Item: TUselessItem;
begin
  Result := nil;
  New(Quest);
  Quest^ := Offer;
  Quest.Description := GetPlayer.BuildQuestText(Quest^, qtkOffer);
  Quest.CompletionText := GetPlayer.BuildQuestText(Quest^, qtkCompletion);
  GetPlayer.Quests.Add(Quest);
  GetPlayer.PublishQuestStatus(Quest, 0);
  if Quest.QuestType = qtSendLetter then
  begin
    Item := TUselessItem.Create;
    Item.Init(LookupLocalizedTextByKey(WideString('Quest.SendLetter.' + IntToStr(Quest.QuestNumber) + '.SysName')), dsBlazer, 0, False);
    GetPlayer.Inventory.Add(Item);
    Result := Item;
  end;
end;

procedure CloseGovernmentQuest(const Offer: TQuest);
var
  Quest: PPlayerOldQuest;
begin
  New(Quest);
  Quest.QuestType := Offer.QuestType;
  Quest.QuestNumber := Offer.QuestNumber;
  Quest.Planet := Offer.Planet;
  Quest.Description := 'PlanetQuestClose';
  Quest.Successful := False;
  Quest.Declined := True;
  GetPlayer.OldQuests.Add(Quest);
end;

procedure RecordDeclinedPlanetBattle(BattleMapId: Integer);
begin
  SetLength(GetPlayer.PlanetBattleHistory, High(GetPlayer.PlanetBattleHistory) + 1 + 1);
  with GetPlayer.PlanetBattleHistory[High(GetPlayer.PlanetBattleHistory)] do
  begin
    MapId := BattleMapId;
    Statistics.SignedTimeMs := 0;
    Statistics.RobotsBuilt := 0;
    Statistics.RobotsDestroyed := 0;
    Statistics.TurretsBuilt := 0;
    Statistics.TurretsDestroyed := 0;
    Statistics.BuildingsDestroyed := 0;
    ResultCode := 1;
    CompletionMode := 0;
    DateTurn := Galaxy.CurrentTurn;
  end;
  GetPlayer.LastPlanetBattleTurn := Galaxy.CurrentTurn;
end;

function FinishGovernmentPlanetBattle(BattleMapId, Difficulty, Mode: Integer;
    const BattleStatistics: TPlanetBattleStatistics; out Money: Integer): WideString;
var
  MapIndex, ExperienceAwarded: Integer;
  Event: TGalaxyEvent;
begin
  Result := '';
  Money := 0;
  MapIndex := FindRobotMapById(BattleMapId);
  if Mode = 2 then
  begin
    Money :=
        RoundAndTruncateToTens(
            Min(GetPlayer.Wealth * 0.03, Min(Galaxy.ComputeScaledAverageMoney(oiHuman) * 7, Galaxy.ComputeScaledHugeMoney(oiHuman) * 1.5))
        );
    Money := Round(Money * GalaxyDifficultyTuning[Galaxy.DifficultyLevels[5]].ArcadeRewardScale);
    case Difficulty of
      1: Money := RoundAndTruncateToTens(Money * 0.5);
      2: Money := RoundAndTruncateToTens(Money * 0.2);
      3: Money := RoundAndTruncateToTens(Money * 0.1);
    end;
    GetPlayer.SetMoney(GetPlayer.Money + Money);
    GetPlayer.CurrentPlanet.ChangeRelationToRanger(GetPlayer, -40);
    Result := RobotMapDefinitions[MapIndex].GovTextLoss;
  end
  else if Mode = 3 then
  begin
    Money := RoundAndTruncateToTens(Max(GetPlayer.Wealth * 0.03, Galaxy.ComputeScaledBigMoney(oiHuman)));
    Money := Round(Money * GalaxyDifficultyTuning[Galaxy.DifficultyLevels[5]].QuestMoneyFactor);
    if GetPlayer.IsHealthEffectActive(heDoubleplex) then
      Money :=
          Round(SeededRandomFloatRange((Integer(GetPlayer.CurrentPlanet.GenerationSeed) + Galaxy.CurrentTurn) div 33, 1.3, 2.3) * Money);
    Inc(Money, Round(Money * GetPlayer.GetEffectiveSkillLevel(psCharisma) * 0.1));
    case Difficulty of
      1: Money := RoundAndTruncateToTens(Money * 4.0);
      2: Money := RoundAndTruncateToTens(Money * 1.6);
      3: Money := RoundAndTruncateToTens(Money * 0.8);
    end;
    GetPlayer.SetMoney(GetPlayer.Money + Money);
    Result := RobotMapDefinitions[MapIndex].GovTextWin;
  end
  else
    GetPlayer.CurrentPlanet.SetRelationLevelToRanger(GetPlayer, rlBad);
  if Result <> '' then
  begin
    ReplaceTextToken(Result, '<Star>', GetPlayer.CurrentStar.Name, TextHighlightColorTag);
    ReplaceTextToken(Result, '<Planet>', GetPlayer.CurrentPlanet.Name, TextHighlightColorTag);
    ReplaceTextToken(Result, '<Player>', GetPlayer.Name, TextHighlightColorTag);
    ReplaceTextToken(Result, '<Money>', WideString(IntToStr(Money)), TextHighlightColorTag);
  end;
  if Mode = 3 then
  begin
    ExperienceAwarded := 0;
    Result := Result + GetPlayer.GrantPlanetQuestReward(Difficulty, ExperienceAwarded);
    Event := AddGalaxyEvent('PlayerFinishesPlanetaryBattle');
    Event.AddData(BattleMapId);
    Event.AddData(Money);
    Event.AddData(ExperienceAwarded);
  end;
  SetLength(GetPlayer.PlanetBattleHistory, High(GetPlayer.PlanetBattleHistory) + 1 + 1);
  with GetPlayer.PlanetBattleHistory[High(GetPlayer.PlanetBattleHistory)] do
  begin
    MapId := BattleMapId;
    Statistics := BattleStatistics;
    ResultCode := Difficulty;
    CompletionMode := Mode;
    DateTurn := Galaxy.CurrentTurn;
  end;
  GetPlayer.LastPlanetBattleTurn := Galaxy.CurrentTurn;
  if Mode = 3 then
    Inc(GetPlayer.PlanetBattles);
end;

procedure GoToPrison;
var
  I: Integer;
  Ship: TShip;
begin
  GetPlayer.InPrison := True;
  GetPlayer.CurrentSystemKills.Normal := 0;
  GetPlayer.CurrentSystemKills.Pirate := 0;
  if GetPlayer.CurrentPlanet.OwnerId = oiPirate then
  begin
    if MainPiratePlanet <> nil then
      MainPiratePlanet.ChangeRelationToRanger(GetPlayer, 80)
    else
      GetPlayer.CurrentPlanet.ChangeRelationToRanger(GetPlayer, 80);
  end
  else
  begin
    GetPlayer.CurrentPlanet.ChangeRelationToRanger(GetPlayer, 80);
    GetPlayer.ChangePlanetRelations(nil, rcmRaiseTo, 20, PlanetOwnerMasks.Coalition);
    GetPlayer.ChangePlanetRelations(GetPlayer.CurrentStar.Constellation, rcmIncrease, 30, PlanetOwnerMasks.Coalition);
  end;
  for I := 0 to GetPlayer.CurrentStar.Ships.Count - 1 do
  begin
    Ship := GetPlayer.CurrentStar.Ships[I];
    if ((Ship.TypeId = stWarrior) or ((Ship.TypeId = stPirate) and (TPirate(Ship).PirateType <> 0))) and (GetPlayer = Ship.EnemyShip) then
    begin
      Ship.EnemyShip := nil;
      if GetPlayer = Ship.OrderTarget then
        Ship.OrderNone(False);
    end;
  end;
end;

procedure LeavePrison;
var
  I, J: Integer;
  Planet: TPlanet;
  Ship: TShip;
begin
  GetPlayer.InPrison := False;
  Inc(GetPlayer.PrisonStaysCompleted);
  TryAddAchievementProgress('PRISON', 1);
  for I := 0 to Galaxy.Planets.Count - 1 do
  begin
    Planet := Galaxy.Planets[I];
    for J := 0 to Planet.Warriors.Count - 1 do
    begin
      Ship := Planet.Warriors[J];
      if GetPlayer = Ship.EnemyShip then
        Ship.EnemyShip := nil;
      if GetPlayer.EnemyShip = Ship then
        GetPlayer.EnemyShip := nil;
    end;
  end;
end;

constructor TfGov.Create;
begin
  inherited Create;
  PlanetPanel := TfPanelPlanet.Create;
  ScriptDialogNames := TStringsEC.Create;
  LoadPanel := TfPanelLoad.Create;
end;

destructor TfGov.Destroy;
begin
  if LoadPanel <> nil then
  begin
    LoadPanel.Free;
    LoadPanel := nil;
  end;
  if PlanetPanel <> nil then
  begin
    PlanetPanel.Free;
    PlanetPanel := nil;
  end;
  if ScriptDialogNames <> nil then
  begin
    ScriptDialogNames.Free;
    ScriptDialogNames := nil;
  end;
  inherited Destroy;
end;

procedure TfGov.InitializeLayout;
var
  HalfWidth: Integer;
  Owner: TOwnerId;

  procedure LayoutPortrait(Name: WideString; Screen: TMessageLoopGI); { Nested in TfGov.InitializeLayout; captures half-width and Self. }
  var
    I, PortraitX, PortraitY, TableY, Bottom, DeltaX, DeltaY: Integer;
    Panel: TObjectGI;
  begin
    Panel := Screen.FindControlByPath(Name);
    if Panel <> nil then
    begin
      Panel.SetSize(Point(GameScreenWidth, GameScreenHeight));
      PortraitY := Cardinal(GameScreenHeight) div 10;
      TableY := PortraitY + (Panel.FindByNameRecursive('Gov_Anim0').ClientSize.Y div 10) * 6;
      Bottom := TableY + (Panel.FindByNameRecursive('Table').ClientSize.Y div 10) * 9;
      DeltaX := Panel.FindByNameRecursive('Gov_Anim0').LocalPosition.X - Panel.FindByNameRecursive('Gov_Anim1').LocalPosition.X;
      DeltaY := Panel.FindByNameRecursive('Gov_Anim0').ClientSize.Y - Panel.FindByNameRecursive('Gov_Anim1').ClientSize.Y;
      if GameScreenHeight > Bottom then
      begin
        PortraitY := PortraitY + GameScreenHeight - Bottom;
        TableY := TableY + GameScreenHeight - Bottom;
      end;
      with Panel.FindByNameRecursive('Table') do
      begin
        SetPosition(Point(HalfWidth + (HalfWidth - ClientSize.X) div 2, TableY));
        SetActive(UseClassicPortrait);
      end;
      if Panel.FindByNameRecursive('Table2') <> nil then
        with Panel.FindByNameRecursive('Table2') do
        begin
          SetPosition(Point(HalfWidth + (HalfWidth - ClientSize.X) div 2, TableY));
          SetActive(False);
        end;
      PortraitX := (HalfWidth div 2) * 3 - Panel.FindByNameRecursive('Gov_Anim0').ClientSize.X div 2;
      for I := 0 to 1 do
      begin
        with Panel.FindByNameRecursive(WideString('Gov_Anim' + IntToStr(I))) do
          if not UseClassicPortrait then
            SetPosition(Point(LocalPosition.X + ExtraScreenWidth, LocalPosition.Y + ExtraScreenHeight))
          else
            SetPosition(Point(PortraitX - I * DeltaX, PortraitY + I * DeltaY));
        with Panel.FindByNameRecursive(WideString('GovHD_Anim' + IntToStr(I))) do
          SetPosition(Point(HalfWidth + (HalfWidth - ClientSize.X) div 2, LocalPosition.Y + ExtraScreenHeight));
      end;
      Panel.FindByNameRecursive('BG').SetSize(Point(GameScreenWidth, GameScreenHeight));
    end;
  end;
begin
  inherited InitializeLayout;
  MainPanel.InitializeLayout(Self);
  PlanetPanel.InitializeLayout(Self);
  LoadPanel.InitializeLayout(Self);
  LogGameMessage(gllDebug, 'ui', 'Initializing layout fGov');
  ViewportRect := Classes.Rect(0, 0, GameScreenWidth, GameScreenHeight);
  with GetByName('MainPanel') do
  begin
    SetSize(Point(GameScreenWidth, GameScreenHeight));
    HalfWidth := Cardinal(GameScreenWidth) div 2;
    UseHdPortrait := False;
    UseClassicPortrait := False;
    if (Cardinal(GameScreenWidth) >= 1280) and (Cardinal(GameScreenHeight) >= 960) then
    begin
      UseHdPortrait := True;
      UseClassicPortrait := UseTablesForGov;
    end;
    for Owner := oiMaloc to oiPirate do
      LayoutPortrait('Gov' + OwnerInfo[Owner].InternalName, Self);
    PrepareDialoguePanel(FindByNameRecursive('PanelTalk'), MainPanel.ContentLayoutHeight, MainPanel.ContentBounds);
  end;
  GetByName('MainPanel').KeyDownCallback := MainPanelKeyDown;
  with GetByName('UserMsgAdd') as TGraphButtonGI do
    UpCallback := AddMessageClicked;
  with GetByName('ButFormClose') as TGraphButtonGI do
    UpCallback := PlanetPanel.PlanetClicked;
end;

procedure TfGov.OnOpen;
var
  Owner: TOwnerId;
  MapIndex, Money, ExperienceAwarded: Integer;
  Text, WinText, LossText, TerronName: WideString;
  Holder: UnicodeString;
  Event: TGalaxyEvent;
  Stage: Integer;
  Failed: Boolean;
  BattleFailure: TGameExceptionReport;
  Portrait: TObjectGI;
begin
  Stage := 0;
  SetDialogScreen(dscGovernment);
  try
    if not MusicInPlanetEnabled then
      MusicManager.RequestFadeOut;
    MainPanel.OnOpen;
    PlanetPanel.OnOpen;
    LoadPanel.OnOpen;
    SavedChoiceScroll := -1;
    Stage := 1;
    (GetByName('PM_EndTurn') as TGraphButtonGI).UpCallback := EndTurnClicked;
    (GetByName('PM_Ship') as TGraphButtonGI).UpCallback := ShipClicked;
    if GetPlayer.CurrentPlanet.IsMainPiratePlanet then
      SoundSection := 0
    else
      SoundSection := Ord(GetPlayer.CurrentPlanet.RaceId) + 1;
    Stage := 2;
    if GetPlayer.CurrentPlanet <> TemporaryShopPlanet then
    begin
      SelectMusic;
      if TemporaryShopSlots <> nil then
        RestoreTemporaryShopStock;
      CoopRunGlobalScripts(GetPlayer.CurrentStar, 0);
      PruneExpiredPersistentPlayerMessages;
      BuildTemporaryShopSlotGrid;
    end;
    Stage := 3;
    // Co-op (p5-conflicts): a network client's ranger goes up to orbit instead.
    if CoopLeaveCapturedPlanet(Self) then
      Exit;
    if (GetPlayer = nil) or ((GetPlayer.CurrentPlanet <> nil) and (GetPlayer.CurrentStar.ControlFaction = sfDominators)) then
    begin
      Event := AddGalaxyEvent('PlayerDeath');
      Event.AddTextData('PlanetCaptured');
      GameEndReason := gerPlayerDeath;
      RequestedScreenId := screenGameEnd;
      RequestClose(1);
      Exit;
    end;
    if GetPlayer.PendingDockDialogue = 1 then
      GetPlayer.PendingDockDialogue := 0;
    Stage := 4;
    for Owner := oiMaloc to oiPirate do
    begin
      Portrait := FindControlByPath('Gov' + OwnerInfo[Owner].InternalName);
      if Portrait <> nil then
        Portrait.SetActive(False);
    end;
    if GetPlayer.CurrentPlanet.IsMainPiratePlanet and (GetPlayer.CurrentPlanet.OwnerId = oiPirate) then
      PortraitPanel := GetByName('GovPirateClan')
    else
      PortraitPanel := GetByName('Gov' + OwnerInfo[RaceToOwner(GetPlayer.CurrentPlanet.RaceId)].InternalName);
    PortraitPanel.SetActive(True);
    with PortraitPanel do
    begin
      if FindByNameRecursive('Table2') <> nil then
      begin
        FindByNameRecursive('Table').SetActive((GetPlayer.CurrentPlanet.OwnerId <> oiPirate) and UseHdPortrait and UseClassicPortrait);
        FindByNameRecursive('Table2').SetActive((GetPlayer.CurrentPlanet.OwnerId = oiPirate) and UseHdPortrait and UseClassicPortrait);
      end
      else
        FindByNameRecursive('Table').SetActive(UseHdPortrait and UseClassicPortrait);
      with FindByNameRecursive('BG') as TImageGI do
        if GetPlayer.CurrentPlanet.IsMainPiratePlanet then
          SetImagePath('GI,Bm.Gov.PirateBG')
        else if GetPlayer.CurrentPlanet.OwnerId = oiPirate then
          SetImagePath('GI,Bm.Gov.' + OwnerInfo[RaceToOwner(GetPlayer.CurrentPlanet.RaceId)].InternalName + 'PirateBG')
        else
          SetImagePath('GI,Bm.Gov.2' + OwnerInfo[RaceToOwner(GetPlayer.CurrentPlanet.RaceId)].InternalName + 'BGi');
      if UseHdPortrait and not UseClassicPortrait then
      begin
        with FindByNameRecursive('GovHD_Anim0') as TgaiGI do
        begin
          FirstFrameOnly := AnimGov = 0;
          PrimeImageCaches;
        end;
        if AnimGov = 2 then
          with FindByNameRecursive('GovHD_Anim1') as TgaiGI do
          begin
            FirstFrameOnly := AnimGov = 0;
            PrimeImageCaches;
          end;
      end
      else
      begin
        with FindByNameRecursive('Gov_Anim0') as TgaiGI do
        begin
          FirstFrameOnly := AnimGov = 0;
          PrimeImageCaches;
        end;
        if AnimGov = 2 then
          with FindByNameRecursive('Gov_Anim1') as TgaiGI do
          begin
            FirstFrameOnly := AnimGov = 0;
            PrimeImageCaches;
          end;
      end;
    end;
    Stage := 5;
    Stage := 6;
    with GetByName('TalkText') as TLabelGI do
    begin
      SetText('');
      if FontDialog = 0 then
        SetFontName(NormalFontName)
      else if FontDialog = 1 then
        SetFontName(SmoothBigFontName)
      else if FontDialog = 2 then
        SetFontName(SmoothHugeFontName)
      else if FontDialog >= 3 then
        SetFontName(SmoothIntroFontName);
    end;
    UpdatePortraitAnimation(True);
    Stage := 7;
    // Co-op (checklist p5-lock): one battle per planet at a time; the host decides who was first.
    if (PendingTransition = 1) and not CoopClaimPlanetBattle(Holder) then
    begin
      DialogText := LocalizedText('Coop.BattleTaken');
      ReplaceTextToken(DialogText, '<Planet>', GetPlayer.CurrentPlanet.Name, TextHighlightColorTag);
      ReplaceTextToken(DialogText, '<Ranger>', Holder, TextHighlightColorTag);
      BuildGovernmentChoices(True);
      PendingTransition := 5;  // keeps this text: no greeting below

    end;
    if PendingTransition = 1 then
    begin
      Stage := 8;
      MapIndex := FindRobotMapById(PlanetBattleMapId);
      Text := RobotMapDefinitions[MapIndex].RobotsStart;
      ReplaceTextToken(Text, '<Star>', GetPlayer.CurrentStar.Name, TextHighlightColorTag);
      ReplaceTextToken(Text, '<Planet>', GetPlayer.CurrentPlanet.Name, TextHighlightColorTag);
      ReplaceTextToken(Text, '<Player>', GetPlayer.Name, TextHighlightColorTag);
      ExpandLocalizedTextMarkupAndPrefixLines(Text);
      Text := WideString(IntToStr(GovernmentBattleDifficulty)) + Text;
      Text := WideString(IntToStr(Min(Galaxy.GetDifficultyTierIndex, 3) + 1)) + Text;
      Text := WideString(IntToStr(Ord(GetPlayer.CurrentPlanet.RaceId) + 1)) + Text;
      WinText := RobotMapDefinitions[MapIndex].RobotsWin;
      ReplaceTextToken(WinText, '<Star>', GetPlayer.CurrentStar.Name, TextHighlightColorTag);
      ReplaceTextToken(WinText, '<Planet>', GetPlayer.CurrentPlanet.Name, TextHighlightColorTag);
      ReplaceTextToken(WinText, '<Player>', GetPlayer.Name, TextHighlightColorTag);
      ExpandLocalizedTextMarkupAndPrefixLines(WinText);
      LossText := RobotMapDefinitions[MapIndex].RobotsLoss;
      ReplaceTextToken(LossText, '<Star>', GetPlayer.CurrentStar.Name, TextHighlightColorTag);
      ReplaceTextToken(LossText, '<Planet>', GetPlayer.CurrentPlanet.Name, TextHighlightColorTag);
      ReplaceTextToken(LossText, '<Player>', GetPlayer.Name, TextHighlightColorTag);
      ExpandLocalizedTextMarkupAndPrefixLines(LossText);
      TerronName :=
          GetPlayer.CurrentPlanet.GetFullName(' ')
              + ', '
              + LookupLocalizedTextOrEmpty('FormShip.StorageInfo.StarInfo')
              + ' '
              + GetPlayer.CurrentStar.Name;
      Stage := 9;
      if IsTurnCalculationRunning and (WaitGameEvent(ScriptUiRequestEvent, 0) <> WAIT_OBJECT_0) then
        WaitForTurnCalculation;
      CoopBattleStarted;
      if not MemorySnapshotActive then
        SaveGameToMemorySnapshot;
      LoadPanel.OnOpen;
      LoadPanel.SelectBackgroundStyle(3);
      LoadPanel.RefreshBackgroundImages;
      Stage := 10;
      BattleFailure := nil;
      try
        try
          Failed := False;
          PendingTransition := FRun(RobotMapDefinitions[MapIndex].Map, Text, WinText, LossText, TerronName);
        except
          on E: Exception do
          begin
            BattleFailure := CaptureGameException('Running government planetary battle ' + RobotMapDefinitions[MapIndex].Map);
            // Record before restoration, which can itself fail.
            LogGameException(BattleFailure, 'robots', gllWarning);
            Failed := True;
          end;
        end;
        Stage := 11;
        if MemorySnapshotActive then
          RestoreGameFromMemorySnapshot;
        Stage := 12;
        if Failed then
        begin
          if ShowMessageBoxGI(Self, LocalizedColorText('FormGov.BattlePlanetQuestCrashed'), mbgOK or mbgCancel or mbgQuestion)
              = mbgResultOK then
            PendingTransition := 3
          else
            raise EGameDiagnosticException.Create(BattleFailure.Clone);
        end;
      finally
        BattleFailure.Free;
      end;
      // Co-op (checklist rh-crash): robot_host failed, the battle did not take place. Again, or
      // back to the government as before the offer; nothing is recorded either way. A client
      // still tells the host (a result that changes nothing): the host played days meanwhile, and
      // takes this screen's next steps of the battle's day only after a result.
      if PendingTransition = RobotBattleFailed then
      begin
        CoopSendBattleResult(pbGovernment, PlanetBattleMapId, GovernmentBattleDifficulty, RobotBattleFailed,
            RobotBattleStatistics, 0);
        LogGameMessage(gllInfo, 'robots', 'Government planetary battle not counted: ' + RobotBattleFailure);
        if ShowMessageBoxGI(Self, LocalizedColorText('Coop.BattleHostFailed'), mbgOK or mbgCancel or mbgQuestion)
            = mbgResultOK then
          PendingTransition := 1
        else
          PendingTransition := 0;
        RequestedScreenId := screenGovernment;
        RequestClose(1);
        Exit;
      end;
      if PendingTransition in [0, 1] then
        CoopBattleLeft;
      if PendingTransition = 0 then
        Exit;
      if PendingTransition = 1 then
      begin
        PendingTransition := 0;
        if MemorySnapshotBuffer <> nil then
          MemorySnapshotBuffer.Free;
        MemorySnapshotBuffer := nil;
        MemorySnapshotActive := False;
        if (Galaxy <> nil) and not Galaxy.Destroying then
          Galaxy.Free;
        Galaxy := nil;
        ScreenLoadMode := 4;
        PostLoadScreenId := screenMainMenu;
        RequestedScreenId := screenLoad;
        RequestClose(1);
        Exit;
      end;
      RequestedScreenId := screenGovernment;
      RequestClose(1);
      Exit;
    end;
    if PendingTransition in [2, 3, 4] then
    begin
      Stage := 13;
      DialogText := FinishGovernmentPlanetBattle(PlanetBattleMapId, GovernmentBattleDifficulty, PendingTransition,
          RobotBattleStatistics, Money);
      // Co-op (checklist p5-robots): what the battle changed goes to the host.
      CoopSendBattleResult(pbGovernment, PlanetBattleMapId, GovernmentBattleDifficulty, PendingTransition,
          RobotBattleStatistics, Money);
      Stage := 14;
      if PendingTransition = 2 then
      begin
        SoundManager.PlaySound('Sound.Sell');
        BuildGovernmentChoices(True);
      end
      else if PendingTransition = 3 then
      begin
        SoundManager.PlaySound('Sound.LiberationSystem');
        BuildGovernmentChoices(True);
        TryAddAchievementProgress('IRONMAN', 1);
        LoadRobotScreen.LoadCompletionData;
        if GovernmentBattleDifficulty = 1 then
          LoadRobotScreen.RecordCompletion(PlanetBattleMapId, -RobotBattleStatistics.SignedTimeMs div 1000, 2)
        else
          LoadRobotScreen.RecordCompletion(PlanetBattleMapId, -RobotBattleStatistics.SignedTimeMs div 1000, 1);
        LoadRobotScreen.SaveCompletionData;
      end
      else
      begin
        DialogText :=
            PickLocalizedTextVariant(
                'FormGov.PlanetBattle.GovAfterCancel',
                (Galaxy.CurrentTurn div 10) * GetPlayer.CurrentPlanet.GenerationSeed + 124
            );
        BuildCancelledBattleChoices;
      end;
      BattleOutcome := PendingTransition;
      BattleText := DialogText;
      Stage := 25;
    end;
    Stage := 26;
    // Co-op client (p12-refusals): the same words on the day with the battle's result.
    if (PendingTransition = 0) and (KeptOutcome <> 0) and (KeptTurn = Galaxy.CurrentTurn) then
    begin
      DialogText := BattleText;
      if KeptOutcome = 4 then
        BuildCancelledBattleChoices
      else
        BuildGovernmentChoices(True);
    end
    else if PendingTransition = 0 then
      RefreshGovernmentDialog;
    KeptOutcome := 0;
    PendingTransition := 0;
    Stage := 27;
    RestartTextPresentation(False);
    Stage := 28;
    with GetByName('TalkPA') as TPanelScrollBarGI do
      SetVerticalScrollbarEnabled(False);
    AnimationRestartRequested := False;
    MainPanel.RebuildMessageButtons(False);
    Stage := 29;
    if GetPlayer <> nil then
      GetPlayer.ScriptItemsAct(satOnEnteringForm, nil, nil, 0);
    Galaxy.PrimeIntegrityChecksum(170);
  except
    on E: Exception do
    begin
      AddGameExceptionContext(E, 'Opening government screen at stage ' + IntToStr(Stage));
      raise;
    end;
  end;
end;

procedure TfGov.BuildCancelledBattleChoices;
begin
  ClearDialogChoices;
  AddChoice(
      PickLocalizedTextVariant(
          'FormGov.PlanetBattle.PlayerAfterCancelNormal',
          (Galaxy.CurrentTurn div 10) * GetPlayer.CurrentPlanet.GenerationSeed + 123
      ),
      0,
      DeclineBattleAndLeave
  );
  AddChoice(
      PickLocalizedTextVariant(
          'FormGov.PlanetBattle.PlayerAfterCancelPrison',
          (Galaxy.CurrentTurn div 10) * GetPlayer.CurrentPlanet.GenerationSeed + 123
      ),
      0,
      ChoosePrisonInsteadOfBattle
  );
end;

procedure TfGov.KeepBattleOutcome(Turn: Integer);
begin
  KeptOutcome := BattleOutcome;
  KeptTurn := Turn;
end;

procedure TfGov.OnClose;
begin
  if Galaxy <> nil then
    Galaxy.CheckIntegrityChecksum(171);
  if GetPlayer <> nil then
    GetPlayer.ScriptItemsAct(satOnLeavingForm, nil, nil, 0);
  LoadPanel.OnClose;
  ScriptDialogIndex := -1;
  ClearDialogChoices;
  MainPanel.OnClose;
  PlanetPanel.OnClose;
  ScriptDialogNames.Clear;
end;

procedure TfGov.EndTurnClicked(Sender: TObjectGI);
var
  Player: TObject;
begin
  if (GetPlayer.CurrentPlanet.GetRelationLevelToShip(GetPlayer) > rlHostile) and (GetPlayer.PendingDockDialogue <= 1) then
  begin
    Galaxy.CheckIntegrityChecksum(172);
    RestoreTemporaryShopStock;
    Player := GetPlayer;
    MainPanel.EndTurnClicked(Sender);
    // Co-op hot-seat: the turn went to another human, whose screen opens next. A co-op server's
    // guest took off or undocked in the day: ServerFollowActiveHuman opens its screen.
    if (GetPlayer <> Player) or (GetPlayer.CurrentPlanet = nil) then
      Exit;
    MainPanel.RebuildMessageButtons(False);
    if ExitCode = 0 then
    begin
      BuildTemporaryShopSlotGrid;
      UpdatePortraitAnimation(True);
      RefreshGovernmentDialog;
      Galaxy.PrimeIntegrityChecksum(173);
      RestartTextPresentation(True);
      AnimationRestartRequested := False;
    end;
  end;
end;

procedure TfGov.ShipClicked(Sender: TObjectGI);
begin
  MainPanel.ShipClicked(Sender);
  if ShipScreen.ShipStateChanged then
  begin
    Galaxy.CheckIntegrityChecksum(302);
    RefreshGovernmentDialog;
    Galaxy.PrimeIntegrityChecksum(303);
    RestartTextPresentation(True);
    MainPanel.RebuildMessageButtons(False);
  end;
end;

procedure TfGov.RequestAnimationRestart;
begin
  AnimationRestartRequested := True;
end;

procedure TfGov.PortraitAnimationComplete(Sender: TObjectGI);
begin
  if AnimationRestartRequested then
  begin
    UpdatePortraitAnimation(True);
    AnimationRestartRequested := False;
  end
  else
    UpdatePortraitAnimation(False);
end;

procedure TfGov.UpdatePortraitAnimation(Talking: Boolean);
begin
  if AnimGov <> 2 then
    Talking := False;
  if UseHdPortrait and not UseClassicPortrait then
  begin
    with PortraitPanel.FindByNameRecursive('GovHD_Anim0') as TgaiGI do
    begin
      CycleCompleteCallback := PortraitAnimationComplete;
      SetSequenceFrame(0);
      StopAutoPlayback;
      if not Talking then
        RestartPlayback
      else
        StopAutoPlayback;
      SetActive(not Talking);
    end;
    with PortraitPanel.FindByNameRecursive('GovHD_Anim1') as TgaiGI do
    begin
      CycleCompleteCallback := PortraitAnimationComplete;
      SetSequenceFrame(0);
      StopAutoPlayback;
      if Talking then
        RestartPlayback
      else
        StopAutoPlayback;
      SetActive(Talking);
    end;
  end
  else
  begin
    with PortraitPanel.FindByNameRecursive('Gov_Anim0') as TgaiGI do
    begin
      CycleCompleteCallback := PortraitAnimationComplete;
      SetSequenceFrame(0);
      StopAutoPlayback;
      if not Talking then
        RestartPlayback
      else
        StopAutoPlayback;
      SetActive(not Talking);
    end;
    with PortraitPanel.FindByNameRecursive('Gov_Anim1') as TgaiGI do
    begin
      CycleCompleteCallback := PortraitAnimationComplete;
      SetSequenceFrame(0);
      StopAutoPlayback;
      if Talking then
        RestartPlayback
      else
        StopAutoPlayback;
      SetActive(Talking);
    end;
  end;
end;

procedure TfGov.RememberChoiceScroll;
begin
  SavedChoiceScroll := (GetByName('TalkPA') as TPanelScrollBarGI).VerticalScrollBar.Position;
end;

procedure TfGov.ClearDialogChoices;
var
  Child, Panel: TObjectGI;
begin
  BattleOutcome := 0;
  NextChoiceTop := 0;
  Panel := GetByName('TalkPA');
  Child := Panel.FirstChild;
  while Child <> nil do
  begin
    TObject(Child.UserValue).Free;
    Child := Child.NextSibling;
  end;
  Panel.FreeOwnedChildren;
  Panel.Invalidate;
end;

procedure TfGov.AddChoice(Text: WideString; Value: PtrInt; Callback: TDialogChoiceEventGI);
var
  Panel: TPanelScrollBarGI;
  Choice: TfTalkA;
  I: Integer;
  Row: TPanelGI;
  Highlight: TImageGI;
  BlockMode: Byte;
begin
  BlockMode := 0;
  if ScriptDialogBlocks <> nil then
    for I := 0 to ScriptDialogBlocks.Count - 1 do
      if FindTextOffsetW(Text, PScriptDialogBlock(ScriptDialogBlocks[I]).Text) >= 0 then
        BlockMode := Max(BlockMode, PScriptDialogBlock(ScriptDialogBlocks[I]).Mode);
  if BlockMode >= 2 then
    Exit;
  Panel := GetByName('TalkPA') as TPanelScrollBarGI;
  I := 0;
  while I < Length(Text) do
  begin
    if (Text[I + 1] <> '-') and (Text[I + 1] <> ' ') then
      Break;
    Inc(I);
  end;
  if I > 0 then
    Text := Copy(Text, I + 1, Length(Text) - I);
  Choice := TfTalkA.Create;
  Choice.Callback := Callback;
  Choice.Value := Value;
  if BlockMode > 0 then
    Choice.Callback := nil;
  Row := TPanelGI.Create(Panel);
  Row.UserValue := PtrInt(Choice);
  Row.SetPosition(Point(0, NextChoiceTop));
  Row.SetSize(Point(Panel.ClientSize.X, 20));
  Row.SetPositionModeW(True);
  Row.MouseEnterCallback := ChoiceMouseEnter;
  Row.MouseLeaveCallback := ChoiceMouseLeave;
  Row.TouchInteraction := tiTap;
  Row.LeftButtonDownCallback := ChoiceMouseDown;
  Row.LeftButtonUpCallback := ChoiceMouseUp;
  Highlight := TImageGI.Create(Row);
  Highlight.SetDepth(3);
  Highlight.SetPosition(Point(0, 0));
  Highlight.SetSize(Point(Panel.ClientSize.X, 20));
  Highlight.SetImagePath('GI,Bm.FormGov2.' + GiResourceSuffix + 'Line');
  Highlight.SetImageKindX(ikxLeftFill);
  Highlight.SetImageKindY(ikyTopFill);
  Highlight.SetActive(False);
  with TLabelGI.Create(Row) do
  begin
    if FontDialog = 0 then
      SetFontName(NormalFontName)
    else if FontDialog = 1 then
      SetFontName(SmoothBigFontName)
    else if FontDialog = 2 then
      SetFontName(SmoothHugeFontName)
    else if FontDialog >= 3 then
      SetFontName(SmoothIntroFontName);
    SetSize(Point(Panel.ClientSize.X - GiScalePixels(20), 20));
    SetPosition(Point(GiScalePixels(10), 0));
    SetWordWrapEnabled(True);
    SetTextAlignX(taxLeft);
    SetTextAlignY(tayAuto);
    if not Assigned(Callback) then
      Text := RemoveTextTagsW(Text);
    SetText('<Object=0,20,14,0>' + ReplaceAllWideString(Text, TextHighlightColorTag, DialogHighlightColorTag));
    SetTextColor(CurrentPixelFormat.PackRgbBytes(0, 0, 0));
    if not Assigned(Choice.Callback) then
      SetTextColor(CurrentPixelFormat.PackRgbBytes(127, 127, 127));
    CreateEmbeddedControl := CreateDialogObject;
    SetTextAlignY(tayCenterEx);
    Row.SetSize(Point(Row.ClientSize.X, ClientSize.Y + 2 * GiScalePixelsEx(2, 2)));
    SetSize(Point(ClientSize.X, Row.ClientSize.Y));
    Highlight.SetSize(Row.ClientSize);
    Inc(NextChoiceTop, ClientSize.Y);
  end;
end;

procedure TfGov.ChoiceMouseEnter(Sender: TObjectGI);
begin
  Sender.FirstChild.SetActive(True);
end;

procedure TfGov.ChoiceMouseLeave(Sender: TObjectGI);
begin
  Sender.FirstChild.SetActive(False);
end;

procedure TfGov.ChoiceMouseDown(Sender: TObjectGI; KeyState: Cardinal; Point: TPoint);
begin
  if (Sender.FirstChild <> nil)
      and (Sender.FirstChild.NextSibling <> nil)
      and (Sender.FirstChild.NextSibling.FirstChild <> nil)
      and (Sender.FirstChild.NextSibling.FirstChild.FirstChild <> nil) then
    Sender.FirstChild.NextSibling.FirstChild.FirstChild.SetPosition(Classes.Point(2, 0));
end;

procedure TfGov.ChoiceMouseUp(Sender: TObjectGI; KeyState: Cardinal; Point: TPoint);
var
  Choice: TfTalkA;
begin
  if (Sender.FirstChild <> nil)
      and (Sender.FirstChild.NextSibling <> nil)
      and (Sender.FirstChild.NextSibling.FirstChild <> nil)
      and (Sender.FirstChild.NextSibling.FirstChild.FirstChild <> nil) then
    Sender.FirstChild.NextSibling.FirstChild.FirstChild.SetPosition(Classes.Point(0, 0));
  Galaxy.CheckIntegrityChecksum(174);
  Choice := TfTalkA(Sender.UserValue);
  if Assigned(Choice.Callback) then
    Choice.Callback(Choice.Value)
  else if Assigned(Choice.FallbackCallback) then
    Choice.FallbackCallback(Choice.FallbackText)
  else
  begin
    Galaxy.PrimeIntegrityChecksum(176);
    Exit;
  end;
  Galaxy.PrimeIntegrityChecksum(175);
  RestartTextPresentation(True);
  MainPanel.RefreshMoneyAndCargo;
  MainPanel.RebuildMessageButtons(False);
  BreakUiMessage;
end;

procedure TfGov.RestartTextPresentation(RestartAnimation: Boolean);
begin
  if RestartAnimation then
    RequestAnimationRestart;
  (GetByName('TalkPA') as TPanelScrollBarGI).SetActive(False);
  FormattedTextLength := 0;
  if DialogRefreshTimer <> nil then
  begin
    CancelCallbackTimer(DialogRefreshTimer);
    DialogRefreshTimer := nil;
  end;
  DialogRefreshTimer := ScheduleCallbackTimer(10, 10, AdvanceTextPresentation);
end;

procedure TfGov.AdvanceTextPresentation(Timer: PCallbackTimerGI; UserData: PtrInt);
var
  Choices, TextPanel: TPanelScrollBarGI;
begin
  if FormattedTextLength >= Length(DialogText) then
  begin
    FitDialogueChoices(GetByName('PanelTalk'), NextChoiceTop);
    Choices := GetByName('TalkPA') as TPanelScrollBarGI;
    ShowDialogueChoices(Choices, NextChoiceTop, (GetByName('TalkText') as TLabelGI).GetLineHeight, SavedChoiceScroll);
    if DialogRefreshTimer <> nil then
    begin
      CancelCallbackTimer(DialogRefreshTimer);
      DialogRefreshTimer := nil;
    end;
    PostMouseMoveMessage;
  end
  else
  begin
    DialogText := LocalizedTextLinePrefix + TrimWideString(DialogText);
    DialogText := ReplaceAllWideString(DialogText, #13#10 + LocalizedTextLinePrefix, #13#10);
    DialogText := ReplaceAllWideString(DialogText, #13#10, #13#10 + LocalizedTextLinePrefix);
    FormattedTextLength := Length(DialogText);
    DialogText := ReplaceAllWideString(DialogText, TextHighlightColorTag, DialogHighlightColorTag);
    TextPanel := GetByName('TextScroll') as TPanelScrollBarGI;
    RefreshDialogueText(TextPanel, GetByName('TalkText') as TLabelGI, DialogText);
    (GetByName('UserMsgAdd') as TGraphButtonGI).SetDisabled(False);
  end;
end;

procedure TfGov.ProcessMouseWheel(KeyState: Cardinal; Point: TPoint; Delta: Integer);
var
  Panel: TPanelScrollBarGI;
begin
  Panel := GetByName('TalkPA') as TPanelScrollBarGI;
  if not Panel.ContainsPoint(Point) then
    Panel := GetByName('TextScroll') as TPanelScrollBarGI;
  if Delta = WHEEL_DELTA then
    Panel.VerticalScrollBar.SetPosition(Panel.VerticalScrollBar.Position - Panel.VerticalScrollBar.SmallChange)
  else if Delta = -WHEEL_DELTA then
    Panel.VerticalScrollBar.SetPosition(Panel.VerticalScrollBar.Position + Panel.VerticalScrollBar.SmallChange);
end;

function TfGov.CreateDialogObject(LabelControl: TLabelGI; Item: PFontObjectEC): TObjectGI;
var
  Image: TImageGI;
begin
  Result := TImageGI.Create(LabelControl);
  Image := Result as TImageGI;
  Image.SetImagePath('GI,Bm.FormGov2.' + GiResourceSuffix + 'Answer');
  Image.SetImageKindX(ikxLeft);
end;

procedure TfGov.MainPanelKeyDown(Sender: TObjectGI; Key: Cardinal);
var
  Panel: TPanelScrollBarGI;
  Button: TGraphButtonGI;
begin
  if IsVirtualKeyDown(VK_CONTROL) or IsVirtualKeyDown(VK_SHIFT) or IsVirtualKeyDown(VK_MENU) or (ExitCode <> 0) then
    Exit;
  Panel := GetByName('TextScroll') as TPanelScrollBarGI;
  if Key = VK_SPACE then
  begin
    if GetByName('PM_EndTurn').Active then
      EndTurnClicked(nil);
  end
  else if Key = Ord('S') then
    ShipClicked(nil)
  else if Key = VK_UP then
    Panel.VerticalScrollBar.SetPosition(Panel.VerticalScrollBar.Position - Panel.VerticalScrollBar.SmallChange)
  else if Key = VK_DOWN then
    Panel.VerticalScrollBar.SetPosition(Panel.VerticalScrollBar.Position + Panel.VerticalScrollBar.SmallChange)
  else if Key = VK_PRIOR then
    Panel.VerticalScrollBar.SetPosition(Panel.VerticalScrollBar.Position - Panel.VerticalScrollBar.LargeChange)
  else if Key = VK_NEXT then
    Panel.VerticalScrollBar.SetPosition(Panel.VerticalScrollBar.Position + Panel.VerticalScrollBar.LargeChange)
  else if Key = VK_INSERT then
  begin
    Button := GetByName('UserMsgAdd') as TGraphButtonGI;
    AddMessageClicked(Button);
  end
  else
  begin
    MainPanel.ProcessKeyDown(Key);
    PlanetPanel.ProcessKeyDown(Key);
  end;
end;

procedure TfGov.AddMessageClicked(Sender: TObjectGI);
var
  Text: WideString;
begin
  Text := (GetByName('TalkText') as TLabelGI).GetText;
  Text := ReplaceAllWideString(Text, DialogHighlightColorTag, TextHighlightColorTag);
  (Sender as TGraphButtonGI).SetDisabled(True);
  SoundManager.PlaySound('Sound.UserMsgAdd');
  AddOrUpdatePlayerBubble(pmUserNote, Galaxy.CurrentTurn, Text, '');
  MainPanel.RebuildMessageButtons(False);
  BreakUiMessage;
end;

procedure TfGov.SelectMusic;
begin
  if (ActiveLoadPanel <> nil) and (ActiveLoadPanel.GetShutterDirection = -1) then
    Exit;
  // Co-op server: its active guest may have left the planet already (p10-stops), as in TfPlanet.
  if (GetPlayer = nil) or (GetPlayer.CurrentPlanet = nil) then
    Exit;
  if not MusicInPlanetEnabled then
    MusicManager.RequestFadeOut
  else if GetPlayer.CurrentPlanet.OwnerId = oiPirate then
  begin
    if not GetPlayer.CurrentPlanet.IsMainPiratePlanet then
      MusicManager.PlayCategory('Nation.' + OwnerInfo[RaceToOwner(GetPlayer.CurrentPlanet.RaceId)].InternalName + 'Pirate')
    else
      MusicManager.PlayCategory('Nation.PiratePlanetMain');
  end
  else
    MusicManager.PlayCategory('Nation.' + OwnerInfo[GetPlayer.CurrentPlanet.OwnerId].InternalName);
end;

procedure TfGov.RefreshGovernmentDialog;
var
  ItemsBefore: TItemIds;
begin
  if IsTurnCalculationRunningUI then
    WaitForTurnCalculationUI;
  if ExitCode = 0 then
  begin
    if GetPlayer.InPrison then
    begin
      if GetPlayer.CurrentPlanet.OwnerId <> oiPirate then
        DialogText := LocalizedColorText('FormGov.Prison.GovAfterPrison')
      else
        DialogText := LocalizedColorText('FormGov.PirateClanPrison.GovAfterPrison');
      LeavePrison;
      CoopSendGovernmentAction(gaLeavePrison);
      ClearDialogChoices;
      AddChoice(LocalizedColorText('FormGov.I_Continue'), 0, ContinueAfterPrison);
    end
    else if (GetPlayer.CurrentPlanet.GetRelationLevelToShip(GetPlayer) = rlHostile)
        and not HasPendingScriptRequests
        and not GetPlayer.CurrentPlanet.IsMainPiratePlanet then
    begin
      if GetPlayer.OwnerId <> oiPirate then
        DialogText := LocalizedColorText('FormGov.Prison.GovBeforePrison')
      else
        DialogText := LocalizedColorText('FormGov.PirateClanPrison.GovBeforePrison');
      ClearDialogChoices;
      if GetPlayer.CurrentPlanet.OwnerId <> oiPirate then
        AddChoice(LocalizedColorText('FormGov.Prison.PlayerGoToPrison'), 0, EnterPrison)
      else
        AddChoice(LocalizedColorText('FormGov.PirateClanPrison.PlayerGoToPrison'), 0, EnterPrison);
    end
    else if GetPlayer.PendingLiberationCeremonyPlanet = GetPlayer.CurrentPlanet then
    begin
      ItemsBefore := HumanItemIds(GetPlayer);
      DialogText := TNormalShip(GetPlayer).CollectLiberationRewards;
      CoopSendGovernmentAction(gaLiberation, 0, 0, 0, 0, 0, 0, NewHumanItems(GetPlayer, ItemsBefore));
      ClearDialogChoices;
      AddChoice(LocalizedColorText('FormGov.PlayerAfterCongratulationsLiberator'), 0, ExitGovernment);
    end
    else
    begin
      DialogText := GetPlayer.CurrentPlanet.BuildGovernmentGreeting;
      BuildGovernmentChoices(False);
    end;
  end;
end;

procedure TfGov.BuildGovernmentChoices(SkipScriptResponseText: Boolean);
var
  Script: TScript;
  Text, Mode: WideString;
  I, J, Selected, Priority, PartCount: Integer;
  Swapped: Pointer;
begin
  ClearScriptDialogRules;
  ClearDialogChoices;
  GetPlayer.CurrentPlanet.CollectScriptDialogChoices(ScriptDialogNames);
  ScriptDialogCursor := 0;
  Script := nil;
  ScriptDialogIndex := -1;
  while ScriptDialogCursor < ScriptDialogNames.GetCount do
  begin
    Script := TScript(ScriptDialogNames.GetDataAt(ScriptDialogCursor));
    CoopCallDialog(Script, ScriptDialogNames.GetTextAt(ScriptDialogCursor));
    if ScriptDialogIndex >= 0 then
      Break;
    Inc(ScriptDialogCursor);
  end;
  if TurnInAnyQuest(Text) then
    DialogText := Text;
  if ScriptDialogIndex < 0 then
  begin
    for I := 0 to Galaxy.Scripts.Count - 1 do
    begin
      Script := Galaxy.Scripts[I];
      CoopRunDialogCode(Script);
    end;
    if ScriptDialogOverrides.Count > 0 then
    begin
      Selected := 0;
      Priority := PScriptDialogOverride(ScriptDialogOverrides[0]).Priority;
      for I := 0 to ScriptDialogOverrides.Count - 1 do
        if PScriptDialogOverride(ScriptDialogOverrides[I]).Priority > Priority then
        begin
          Selected := I;
          Priority := PScriptDialogOverride(ScriptDialogOverrides[I]).Priority;
        end;
      Script := PScriptDialogOverride(ScriptDialogOverrides[Selected]).Script;
      CoopSetAnswerData(Script, PScriptDialogOverride(ScriptDialogOverrides[Selected]).AnswerData);
      Text := PScriptDialogOverride(ScriptDialogOverrides[Selected]).DialogName;
      if Text <> '' then
      begin
        CoopCallDialog(Script, Text);
        if ScriptDialogIndex < 0 then
          LogGameMessage(gllWarning, 'script', 'Dialog failed to start: ' + Text + '; script=' + Script.ScriptFileName);
      end;
      if ScriptDialogIndex < 0 then
        AddBuiltinGovernmentChoices
      else
      begin
        StartScriptMessage(PtrInt(Script));
      end;
    end
    else
    begin
      Selected := -1;
      Priority := 0;
      if not SkipScriptResponseText then
        for I := 0 to ScriptDialogInjections.Count - 1 do
          if PScriptDialogInjection(ScriptDialogInjections[I]).ReplaceGreeting then
            if (Selected < 0) or (PScriptDialogInjection(ScriptDialogInjections[I]).Priority > Priority) then
            begin
              Priority := PScriptDialogInjection(ScriptDialogInjections[I]).Priority;
              Selected := I;
            end;
      if Selected >= 0 then
        DialogText := PScriptDialogInjection(ScriptDialogInjections[Selected]).Text;
      for I := 1 to ScriptDialogInjections.Count - 1 do
        for J := ScriptDialogInjections.Count - 1 downto I do
          if PScriptDialogInjection(ScriptDialogInjections[J]).Priority
              > PScriptDialogInjection(ScriptDialogInjections[J - 1]).Priority then
          begin
            Swapped := ScriptDialogInjections[J];
            ScriptDialogInjections[J] := ScriptDialogInjections[J - 1];
            ScriptDialogInjections[J - 1] := Swapped;
          end;
      for I := 0 to ScriptDialogInjections.Count - 1 do
      begin
        if not PScriptDialogInjection(ScriptDialogInjections[I]).ReplaceGreeting then
        begin
          Text := PScriptDialogInjection(ScriptDialogInjections[I]).Text;
          if (Text <> '') and not SkipScriptResponseText then
            DialogText := DialogText + #13#10 + Text;
        end;
        Text := PScriptDialogInjection(ScriptDialogInjections[I]).Answer;
        if Text <> '' then
        begin
          Mode := '';
          PartCount := CountDelimitedPartsW(Text, '~');
          if PartCount > 1 then
          begin
            Mode := ExtractDelimitedPartW(Text, 0, '~');
            Text := ExtractDelimitedRangeW(Text, 1, PartCount - 1, '~');
          end;
          if Mode = 'block' then
            AddChoice(Text, 0, ScriptDialogBlockCallback)
          else if Mode = 'snap' then
            AddChoice(Text, PtrInt(ScriptDialogInjections[I]), RunInjectedAnswerKeepingScroll)
          else
            AddChoice(PScriptDialogInjection(ScriptDialogInjections[I]).Answer, PtrInt(ScriptDialogInjections[I]), RunInjectedAnswer);
        end;
      end;
      AddBuiltinGovernmentChoices;
    end;
  end
  else if not Script.SkipGreeting then
    AddChoice(LocalizedColorText('FormGov.I_Continue'), PtrInt(Script), StartScriptMessage)
  else
  begin
    Script.SkipGreeting := False;
    StartScriptMessage(PtrInt(Script));
  end;
end;

// TRanger.TryTurnInAnyQuest; the quest turned in and the items it brought go to the co-op host.
function TfGov.TurnInAnyQuest(var ResponseText: WideString): Boolean;
var
  I: Integer;
  Quest: TQuest;
  ItemsBefore: TItemIds;
begin
  Result := False;
  ResponseText := '';
  ItemsBefore := HumanItemIds(GetPlayer);
  for I := 0 to GetPlayer.Quests.Count - 1 do
  begin
    Quest := PQuest(GetPlayer.Quests[I])^;
    if GetPlayer.TryTurnInQuest(I, ResponseText) then
    begin
      CoopSendGovernmentAction(gaTurnInQuest, 0, Ord(Quest.QuestType), Quest.QuestNumber, 0, Quest.RewardMoney, 0,
          NewHumanItems(GetPlayer, ItemsBefore));
      Result := True;
      Exit;
    end;
  end;
end;

procedure TfGov.AddBuiltinGovernmentChoices;
begin
  if (GetPlayer.CurrentPlanet.CurrentStar.Constellation.Id <> 20)
      or (not GetPlayer.CurrentPlanet.IsMainPiratePlanet and (GetPlayer.CurrentPlanet.OwnerId in PlanetOwnerMasks.Coalition)) then
    AddChoice(LocalizedColorText('FormGov.I_QueryQuest'), 0, RequestQuest);
  if (GetPlayer.CurrentPlanet.GetRelationLevelToShip(GetPlayer) <= rlNormal) and not GetPlayer.CurrentPlanet.IsMainPiratePlanet then
    AddChoice(
        PickLocalizedTextVariant('FormGov.Bribe.I_Bribe', (Galaxy.CurrentTurn div 10) * GetPlayer.CurrentPlanet.GenerationSeed + 239516),
        0,
        ShowBribeOffer
    );
  if GetPlayer.CurrentPlanet.FindUnchartedNeighborConstellation <> nil then
    AddChoice(LocalizedColorText('FormGov.BuyMap.I_BuyMap'), 0, ShowMapOffer);
  if GetPlayer.CurrentPlanet.CountBailablePrisoners > 0 then
    AddChoice(LocalizedColorText('FormGov.GuarantPrison.PlayerAsk'), 0, ShowPrisonBail);
  AddChoice(LocalizedColorText('FormGov.I_Exit'), 0, ReturnToPlanet);
end;

procedure TfGov.ContinueScriptDialog;
var
  Script: TScript;
begin
  ScriptDialogIndex := -1;
  Inc(ScriptDialogCursor);
  Script := nil;
  while ScriptDialogCursor < ScriptDialogNames.GetCount do
  begin
    Script := ScriptDialogNames.GetDataAt(ScriptDialogCursor);
    CoopCallDialog(Script, ScriptDialogNames.GetTextAt(ScriptDialogCursor));
    if ScriptDialogIndex >= 0 then
      Break;
    Inc(ScriptDialogCursor);
  end;
  if ScriptDialogIndex < 0 then
    BuildGovernmentChoices(True)
  else
    AddChoice(LocalizedColorText('FormGov.I_Continue'), PtrInt(Script), StartScriptMessage);
end;

procedure TfGov.AddScriptTakeoffChoice(Caption: WideString);
begin
  AddChoice(Caption, CurrentScript.CurrentAnswer, RunScriptTakeoffAnswer);
end;

procedure TfGov.AddScriptPlanetChoice(Caption: WideString);
begin
  AddChoice(Caption, CurrentScript.CurrentAnswer, RunScriptPlanetAnswer);
end;

procedure TfGov.AddScriptGoodsChoice(Caption: WideString);
begin
  AddChoice(Caption, CurrentScript.CurrentAnswer, RunScriptGoodsAnswer);
end;

procedure TfGov.AddScriptShopChoice(Caption: WideString);
begin
  AddChoice(Caption, CurrentScript.CurrentAnswer, RunScriptShopAnswer);
end;

procedure TfGov.AddScriptHangarChoice(Caption: WideString);
begin
  AddChoice(Caption, CurrentScript.CurrentAnswer, RunScriptHangarAnswer);
end;

procedure TfGov.AddScriptNewsExitChoice(Caption: WideString);
begin
  AddChoice(Caption, CurrentScript.CurrentAnswer, RunScriptNewsExitAnswer);
end;

procedure TfGov.BuildQuestOfferChoices;
begin
  ClearDialogChoices;
  AddChoice(LocalizedColorText('FormGov.I_QuestAccept'), 0, AcceptQuest);
  AddChoice(LocalizedColorText('FormGov.I_QuestReject'), 0, RejectQuest);
  AddChoice(LocalizedColorText('FormGov.I_QuestEasy'), 0, MakeQuestEasier);
  AddChoice(LocalizedColorText('FormGov.I_QuestDifficult'), 0, MakeQuestHarder);
  if QuestOffer.QuestType = qtPlanetQuest then
    AddChoice(LocalizedColorText('FormGov.I_PlanetQuestClose'), 0, PermanentlyDeclineQuest);
  AddChoice(LocalizedColorText('FormGov.I_Exit'), 0, ReturnToPlanet);
end;

procedure TfGov.StartScriptMessage(Action: PtrInt);
begin
  ClearDialogChoices;
  CurrentScript := TScript(Action);
  CoopCallDialogMessage(CurrentScript, ScriptDialogIndex);
end;

procedure TfGov.RunScriptAnswer(Answer: PtrInt);
begin
  ClearDialogChoices;
  ScriptDialogIndex := -1;
  CoopExecuteDialogAnswer(CurrentScript, Answer);
  if ScriptDialogIndex < 0 then
    RaiseWideMessage('I_Script');
  CoopCallDialogMessage(CurrentScript, ScriptDialogIndex);
end;

procedure TfGov.RunScriptAnswerKeepingScroll(Answer: PtrInt);
begin
  RememberChoiceScroll;
  RunScriptAnswer(Answer);
end;

procedure TfGov.RunScriptTakeoffAnswer(Answer: PtrInt);
begin
  CaptureSavePreview;
  CaptureGalaxyPreview(Self);
  SaveManagerReturnScreenId := FormToId(Self);
  SaveGameToFile(SaveManagerScreen.GetAutoSavePath, 'as');
  CoopExecuteDialogAnswer(CurrentScript, Answer);
  if not HangarScreen.TryTakeOff then
    RequestedScreenId := screenHangar;
  RequestClose(1);
end;

procedure TfGov.RunScriptPlanetAnswer(Answer: PtrInt);
begin
  CoopExecuteDialogAnswer(CurrentScript, Answer);
  RequestedScreenId := screenPlanet;
  RequestClose(1);
end;

procedure TfGov.RunScriptGoodsAnswer(Answer: PtrInt);
begin
  CoopExecuteDialogAnswer(CurrentScript, Answer);
  RequestedScreenId := screenGoodsShop;
  RequestClose(1);
end;

procedure TfGov.RunScriptShopAnswer(Answer: PtrInt);
begin
  CoopExecuteDialogAnswer(CurrentScript, Answer);
  RequestedScreenId := screenEquipmentShop;
  RequestClose(1);
end;

procedure TfGov.RunScriptHangarAnswer(Answer: PtrInt);
begin
  CoopExecuteDialogAnswer(CurrentScript, Answer);
  RequestedScreenId := screenHangar;
  RequestClose(1);
end;

procedure TfGov.RunScriptNewsExitAnswer(Answer: PtrInt);
begin
  CoopExecuteDialogAnswer(CurrentScript, Answer);
  RequestedScreenId := screenInfo;
  RequestClose(1);
end;

procedure TfGov.EnterPrison(Action: PtrInt);
begin
  CaptureSavePreview;
  CaptureGalaxyPreview(Self);
  SaveManagerReturnScreenId := FormToId(Self);
  SaveGameToFile(SaveManagerScreen.GetAutoSavePath, 'as');
  GoToPrison;
  CoopSendGovernmentAction(gaPrison, 0, Ord(PrisonAfterBattle));
  PrisonAfterBattle := False;
  StandaloneQuestMode := False;
  QuestReturnScreenId := FormToId(Self);
  RequestedScreenId := screenPlanetQuest;
  RequestClose(1);
end;

procedure TfGov.ContinueAfterPrison(Action: PtrInt);
begin
  if GetPlayer.CurrentPlanet.OwnerId <> oiPirate then
    DialogText := LocalizedColorText('FormGov.Prison.GovAfterPrisonNext')
  else
    DialogText := LocalizedColorText('FormGov.PirateClanPrison.GovAfterPrisonNext');
  BuildGovernmentChoices(True);
end;

procedure TfGov.ShowBribeOffer(Action: PtrInt);
var
  Cost: Integer;
  Text: WideString;
begin
  if GetPlayer.CurrentPlanet.OwnerId <> oiPirate then
  begin
    Cost := GovernmentBribeCost;
    Text :=
        PickLocalizedTextVariant('FormGov.Bribe.Question', (Galaxy.CurrentTurn div 10) * GetPlayer.CurrentPlanet.GenerationSeed + 223429);
    ReplaceTextToken(Text, '<Money>', WideString(IntToStr(Cost)), TextHighlightColorTag);
    DialogText := Text;
    ClearDialogChoices;
    if GetPlayer.Money >= Cost then
      AddChoice(
          FormatText2(
              PickLocalizedTextVariant('FormGov.Bribe.Ok', (Galaxy.CurrentTurn div 5) * GetPlayer.CurrentPlanet.GenerationSeed + 8168236),
              TextHighlightColorTag,
              '<Money>',
              WideString(IntToStr(Cost)),
              '<Planet>',
              GetPlayer.CurrentPlanet.Name
          ),
          0,
          PayBribe
      );
    AddChoice(
        PickLocalizedTextVariant('FormGov.Bribe.No', (Galaxy.CurrentTurn div 5) * GetPlayer.CurrentPlanet.GenerationSeed + 23985),
        0,
        DeclineBribe
    );
  end
  else
  begin
    DialogText :=
        PickLocalizedTextVariant('FormGov.Bribe.GotoPB', (Galaxy.CurrentTurn div 10) * GetPlayer.CurrentPlanet.GenerationSeed + 112);
    BuildGovernmentChoices(True);
  end;
end;

procedure TfGov.PayBribe(Action: PtrInt);
var
  Cost: Integer;
begin
  Cost := GovernmentBribeCost;
  PayGovernmentBribe(Cost);
  CoopSendGovernmentAction(gaBribe, 0, 0, 0, 0, Cost);
  SoundManager.PlaySound('Sound.Sell');
  DialogText :=
      PickLocalizedTextVariant('FormGov.Bribe.QuestionOk', (Galaxy.CurrentTurn div 5) * GetPlayer.CurrentPlanet.GenerationSeed + 7156317);
  ReplaceTextToken(DialogText, '<Money>', WideString(IntToStr(Cost)), TextHighlightColorTag);
  ReplaceTextToken(DialogText, '<Planet>', GetPlayer.CurrentPlanet.Name, TextHighlightColorTag);
  BuildGovernmentChoices(True);
end;

procedure TfGov.DeclineBribe(Action: PtrInt);
begin
  DialogText :=
      PickLocalizedTextVariant('FormGov.Bribe.QuestionNo', (Galaxy.CurrentTurn div 5) * GetPlayer.CurrentPlanet.GenerationSeed + 92874253);
  BuildGovernmentChoices(True);
end;

procedure TfGov.RequestQuest(Action: PtrInt);
var
  ResponseText: WideString;
  MapIndex, MapId: Integer;
begin
  if (GetPlayer.CurrentPlanet.CurrentStar.Battle <> 0) and (GetPlayer.CurrentPlanet.OwnerId = oiPirate) then
  begin
    DialogText :=
        PickLocalizedTextVariant(
            'FormGov.DontQuest.WarInSystemPirate',
            (Galaxy.CurrentTurn div 5) * GetPlayer.CurrentPlanet.GenerationSeed + 118123
        );
    BuildGovernmentChoices(True);
  end
  else if GetPlayer.CurrentPlanet.CurrentStar.Battle <> 0 then
  begin
    DialogText :=
        PickLocalizedTextVariant(
            'FormGov.DontQuest.WarInSystem',
            (Galaxy.CurrentTurn div 5) * GetPlayer.CurrentPlanet.GenerationSeed + 118123
        );
    BuildGovernmentChoices(True);
  end
  else
  begin
    if GetPlayer.DeclinePlanetBattleOffers then
      MapId := -1
    else
      MapId := GetPlayer.SelectPlanetBattleMap;
    // Co-op (checklist p5-lock): another human fights the planet's battle now; the government
    // offers a quest instead, as when no battle is due.
    if (MapId >= 0) and (ForcedPlanetQuestId < 0) and (CoopPlanetBattleHolder <> '') then
      MapId := -1;
    if (MapId >= 0) and (ForcedPlanetQuestId < 0) then
    begin
      MapIndex := FindRobotMapById(MapId);
      DialogText := RobotMapDefinitions[MapIndex].GovTextStart;
      ReplaceTextToken(DialogText, '<Star>', GetPlayer.CurrentStar.Name, TextHighlightColorTag);
      ReplaceTextToken(DialogText, '<Planet>', GetPlayer.CurrentPlanet.Name, TextHighlightColorTag);
      ReplaceTextToken(DialogText, '<Player>', GetPlayer.Name, TextHighlightColorTag);
      ClearDialogChoices;
      if (RobotInterface = nil) or (RobotInterface.Support() = 0) then
        AddChoice(LocalizedColorText('FormGov.I_QuestAccept'), MapId, ShowPlanetBattleSupport)
      else
        AddChoice(LocalizedColorText('FormGov.I_QuestAccept'), 0, ScriptDialogBlockCallback);
      AddChoice(LocalizedColorText('FormGov.I_PlanetBattleQuestClose'), MapId, DeclinePlanetBattle);
      AddChoice(LocalizedColorText('FormGov.I_PlanetBattleRejectAll'), 0, ConfirmDeclineAllPlanetBattles);
      AddChoice(LocalizedColorText('FormGov.I_Exit'), 0, ReturnToPlanet);
    end
    else if not GetPlayer.GenerateQuestOffer(QuestOffer, ResponseText) then
    begin
      DialogText := ResponseText;
      BuildGovernmentChoices(True);
    end
    else
    begin
      QuestNegotiationLevel := 0;
      DialogText := GetPlayer.BuildQuestText(QuestOffer, qtkOffer);
      if (QuestOffer.QuestType = qtPlanetQuest) and (QuestOffer.QuestNumber >= FirstLicensedQuestId) then
        if (LanguageDataConfig.GetBlock('PlanetQuest').CountBlocks('PlanetQuestLic') <= 0)
            or (LanguageDataConfig
                    .GetBlock('PlanetQuest')
                    .GetBlock('PlanetQuestLic')
                    .GetParamOrMarker(WideString(IntToStr(QuestOffer.QuestNumber)))
                <> PlanetQuestScreen.GetQuestContentHash(QuestOffer.QuestNumber)) then
          DialogText := DialogText + #13#10 + ' ' + #13#10 + LocalizedText('FormGov.QuestCertificate.NotCertificate');
      QuestRewardStep := Round(QuestOffer.RewardMoney * 0.3);
      QuestDurationStep := Round((QuestOffer.DeadlineTurn - Galaxy.CurrentTurn) * 0.5);
      BuildQuestOfferChoices;
    end;
  end;
end;

procedure TfGov.MakeQuestEasier(Action: PtrInt);
begin
  Dec(QuestNegotiationLevel);
  case QuestOffer.QuestType of
    qtSendLetter..qtPlanetQuest: Inc(QuestOffer.DeadlineTurn, QuestDurationStep);
    qtDefendSystem..qtDefendShip: Dec(QuestOffer.DeadlineTurn, QuestDurationStep);
  end;
  Dec(QuestOffer.RewardMoney, QuestRewardStep);
  DialogText := LocalizedColorText('FormGov.CheckQuest.Easy') + #13#10 + GetPlayer.BuildQuestText(QuestOffer, qtkOffer);
  if QuestNegotiationLevel <= -1 then
  begin
    ClearDialogChoices;
    AddChoice(LocalizedColorText('FormGov.I_QuestAccept'), 0, AcceptQuest);
    AddChoice(LocalizedColorText('FormGov.I_QuestReject'), 0, RejectQuest);
    AddChoice(LocalizedColorText('FormGov.I_QuestDifficult'), 0, MakeQuestHarder);
    if QuestOffer.QuestType = qtPlanetQuest then
      AddChoice(LocalizedColorText('FormGov.I_PlanetQuestClose'), 0, PermanentlyDeclineQuest);
    AddChoice(LocalizedColorText('FormGov.I_Exit'), 0, ReturnToPlanet);
  end
  else
    BuildQuestOfferChoices;
end;

procedure TfGov.MakeQuestHarder(Action: PtrInt);
begin
  Inc(QuestNegotiationLevel);
  case QuestOffer.QuestType of
    qtSendLetter..qtPlanetQuest: Dec(QuestOffer.DeadlineTurn, QuestDurationStep);
    qtDefendSystem..qtDefendShip: Inc(QuestOffer.DeadlineTurn, QuestDurationStep);
  end;
  Inc(QuestOffer.RewardMoney, QuestRewardStep);
  DialogText := LocalizedColorText('FormGov.CheckQuest.Difficult') + #13#10 + GetPlayer.BuildQuestText(QuestOffer, qtkOffer);
  if QuestNegotiationLevel >= 1 then
  begin
    ClearDialogChoices;
    AddChoice(LocalizedColorText('FormGov.I_QuestAccept'), 0, AcceptQuest);
    AddChoice(LocalizedColorText('FormGov.I_QuestReject'), 0, RejectQuest);
    AddChoice(LocalizedColorText('FormGov.I_QuestEasy'), 0, MakeQuestEasier);
    if QuestOffer.QuestType = qtPlanetQuest then
      AddChoice(LocalizedColorText('FormGov.I_PlanetQuestClose'), 0, PermanentlyDeclineQuest);
    AddChoice(LocalizedColorText('FormGov.I_Exit'), 0, ReturnToPlanet);
  end
  else
    BuildQuestOfferChoices;
end;

procedure TfGov.AcceptQuest(Action: PtrInt);
var
  Letter: TItem;
begin
  Letter := TakeGovernmentQuest(QuestOffer);
  if Letter <> nil then
    CoopSendGovernmentAction(gaAcceptQuest, 0, Ord(QuestOffer.QuestType), QuestOffer.QuestNumber, QuestNegotiationLevel,
        QuestOffer.RewardMoney, QuestOffer.DeadlineTurn, [Letter])
  else
    CoopSendGovernmentAction(gaAcceptQuest, 0, Ord(QuestOffer.QuestType), QuestOffer.QuestNumber, QuestNegotiationLevel,
        QuestOffer.RewardMoney, QuestOffer.DeadlineTurn);
  DialogText :=
      PickLocalizedTextVariant(
          'FormGov.AfterPlayerTakeQuest',
          (Galaxy.CurrentTurn div 10) * GetPlayer.CurrentPlanet.GenerationSeed + 902983
      );
  ClearDialogChoices;
  AddChoice(LocalizedColorText('FormGov.I_Exit'), 0, ReturnToPlanet);
end;

procedure TfGov.RejectQuest(Action: PtrInt);
begin
  DialogText := LocalizedColorText('FormGov.PlayerDontTakeQuest');
  ClearDialogChoices;
  AddChoice(LocalizedColorText('FormGov.I_Exit'), 0, ReturnToPlanet);
end;

procedure TfGov.PermanentlyDeclineQuest(Action: PtrInt);
begin
  DialogText := LocalizedColorText('FormGov.GovAfterPlanetQuestClose');
  CloseGovernmentQuest(QuestOffer);
  CoopSendGovernmentAction(gaCloseQuest, 0, Ord(QuestOffer.QuestType), QuestOffer.QuestNumber);
  BuildGovernmentChoices(True);
end;

procedure TfGov.DeclinePlanetBattle(Action: PtrInt);
begin
  PlanetBattleMapId := Action;
  DialogText := LocalizedColorText('FormGov.GovAfterBattlePlanetQuestClose');
  RecordDeclinedPlanetBattle(PlanetBattleMapId);
  CoopSendGovernmentAction(gaDeclineBattle, 0, PlanetBattleMapId);
  BuildGovernmentChoices(True);
end;

procedure TfGov.ConfirmDeclineAllPlanetBattles(Action: PtrInt);
begin
  DialogText := LocalizedColorText('FormGov.I_PlanetBattleRejectAllConfirm');
  ClearDialogChoices;
  AddChoice(LocalizedColorText('FormGov.I_PlanetBattleRejectAllConfirmYes'), Action, DeclineAllPlanetBattles);
  AddChoice(LocalizedColorText('FormGov.I_PlanetBattleRejectAllConfirmNo'), Action, CancelDeclineAllPlanetBattles);
end;

procedure TfGov.DeclineAllPlanetBattles(Action: PtrInt);
begin
  DialogText := LocalizedColorText('FormGov.I_PlanetBattleRejectAllConfirmAfterYes');
  GetPlayer.DeclinePlanetBattleOffers := True;
  CoopSendGovernmentAction(gaDeclineAllBattles);
  BuildGovernmentChoices(True);
end;

procedure TfGov.CancelDeclineAllPlanetBattles(Action: PtrInt);
begin
  DialogText := LocalizedColorText('FormGov.I_PlanetBattleRejectAllConfirmAfterNo');
  BuildGovernmentChoices(True);
end;

procedure TfGov.ShowPlanetBattleSupport(Action: PtrInt);
var
  MapIndex: Integer;
begin
  MapIndex := FindRobotMapById(Action);
  if RobotMapDefinitions[MapIndex].ReinforcementsDisabled then
    DialogText :=
        PickLocalizedTextVariant(
            'FormGov.PlanetBattle.GovBeforeBattleNoReinforcements',
            (Galaxy.CurrentTurn div 10) * GetPlayer.CurrentPlanet.GenerationSeed + 81263
        )
  else
    DialogText :=
        PickLocalizedTextVariant(
            'FormGov.PlanetBattle.GovBeforeBattle',
            (Galaxy.CurrentTurn div 10) * GetPlayer.CurrentPlanet.GenerationSeed + 81263
        );
  ClearDialogChoices;
  AddChoice(LocalizedColorText('FormGov.PlanetBattle.PlayerBeforeBattleNone'), Action, StartPlanetBattleWithoutSupport);
  if not RobotMapDefinitions[MapIndex].ReinforcementsDisabled then
    AddChoice(LocalizedColorText('FormGov.PlanetBattle.PlayerBeforeBattleHelp'), Action, StartPlanetBattleWithReinforcements);
  AddChoice(LocalizedColorText('FormGov.PlanetBattle.PlayerBeforeBattleDamage'), Action, StartPlanetBattleWithBombardment);
end;

procedure TfGov.StartPlanetBattleWithoutSupport(Action: PtrInt);
begin
  CaptureSavePreview;
  CaptureGalaxyPreview(Self);
  SaveManagerReturnScreenId := FormToId(Self);
  SaveGameToFile(SaveManagerScreen.GetAutoSavePath, 'as');
  GovernmentBattleDifficulty := 1;
  PlanetBattleMapId := Action;
  PendingTransition := 1;
  RequestedScreenId := screenGovernment;
  LoadPanel.SelectBackgroundStyle(3);
  LoadPanel.RefreshBackgroundImages;
  LoadPanel.StartClosingShutters;
end;

procedure TfGov.StartPlanetBattleWithReinforcements(Action: PtrInt);
begin
  CaptureSavePreview;
  CaptureGalaxyPreview(Self);
  SaveManagerReturnScreenId := FormToId(Self);
  SaveGameToFile(SaveManagerScreen.GetAutoSavePath, 'as');
  GovernmentBattleDifficulty := 2;
  PlanetBattleMapId := Action;
  PendingTransition := 1;
  RequestedScreenId := screenGovernment;
  LoadPanel.SelectBackgroundStyle(3);
  LoadPanel.RefreshBackgroundImages;
  LoadPanel.StartClosingShutters;
end;

procedure TfGov.StartPlanetBattleWithBombardment(Action: PtrInt);
begin
  CaptureSavePreview;
  CaptureGalaxyPreview(Self);
  SaveManagerReturnScreenId := FormToId(Self);
  SaveGameToFile(SaveManagerScreen.GetAutoSavePath, 'as');
  GovernmentBattleDifficulty := 3;
  PlanetBattleMapId := Action;
  PendingTransition := 1;
  RequestedScreenId := screenGovernment;
  LoadPanel.SelectBackgroundStyle(3);
  LoadPanel.RefreshBackgroundImages;
  LoadPanel.StartClosingShutters;
end;

procedure TfGov.DeclineBattleAndLeave(Action: PtrInt);
begin
  DialogText :=
      PickLocalizedTextVariant(
          'FormGov.PlanetBattle.GovBeforeNormal',
          (Galaxy.CurrentTurn div 10) * GetPlayer.CurrentPlanet.GenerationSeed + 81263
      );
  ClearDialogChoices;
  AddChoice(LocalizedColorText('FormGov.I_Exit'), 0, ReturnToPlanet);
end;

procedure TfGov.ChoosePrisonInsteadOfBattle(Action: PtrInt);
begin
  GetPlayer.CurrentPlanet.SetRelationLevelToRanger(GetPlayer, rlHostile);
  PrisonAfterBattle := True;
  if GetPlayer.CurrentPlanet.OwnerId = oiPirate then
  begin
    DialogText :=
        PickLocalizedTextVariant(
            'FormGov.PlanetBattle.GovBeforePrisonPirateClan',
            (Galaxy.CurrentTurn div 10) * GetPlayer.CurrentPlanet.GenerationSeed + 81263
        );
    ClearDialogChoices;
    AddChoice(
        PickLocalizedTextVariant(
            'FormGov.PlanetBattle.PlayerGoToPrisonPirateClan',
            (Galaxy.CurrentTurn div 10) * GetPlayer.CurrentPlanet.GenerationSeed + 61253
        ),
        0,
        EnterPrison
    );
  end
  else
  begin
    DialogText :=
        PickLocalizedTextVariant(
            'FormGov.PlanetBattle.GovBeforePrison',
            (Galaxy.CurrentTurn div 10) * GetPlayer.CurrentPlanet.GenerationSeed + 81263
        );
    ClearDialogChoices;
    AddChoice(
        PickLocalizedTextVariant(
            'FormGov.PlanetBattle.PlayerGoToPrison',
            (Galaxy.CurrentTurn div 10) * GetPlayer.CurrentPlanet.GenerationSeed + 61253
        ),
        0,
        EnterPrison
    );
  end;
end;

procedure TfGov.ShowMapOffer(Action: PtrInt);
var
  Cost: Integer;
begin
  Cost := GovernmentMapCost;
  DialogText :=
      FormatText2(
          PickLocalizedTextVariant('FormGov.BuyMap.GovAsk', (Galaxy.CurrentTurn div 10) * GetPlayer.CurrentPlanet.GenerationSeed),
          TextHighlightColorTag,
          '<Name>',
          (TObject(GetPlayer.CurrentPlanet.FindUnchartedNeighborConstellation) as TConstellation).GetName,
          '<Money>',
          WideString(IntToStr(Cost))
      );
  ClearDialogChoices;
  if GetPlayer.Money >= Cost then
    AddChoice(LocalizedColorText('FormGov.BuyMap.PlayerOk'), 0, BuyMap);
  AddChoice(LocalizedColorText('FormGov.BuyMap.PlayerNO'), 0, DeclineMapOffer);
end;

procedure TfGov.BuyMap(Action: PtrInt);
var
  Cost: Integer;
  Constellation: TConstellation;
begin
  Cost := GovernmentMapCost;
  Constellation := TObject(GetPlayer.CurrentPlanet.FindUnchartedNeighborConstellation) as TConstellation;
  BuyGovernmentMap(Cost);
  CoopSendGovernmentAction(gaBuyMap, Constellation.Id, 0, 0, 0, Cost);
  SoundManager.PlaySound('Sound.Sell');
  DialogText :=
      PickLocalizedTextVariant('FormGov.BuyMap.GovAfterOk', (Galaxy.CurrentTurn div 10) * GetPlayer.CurrentPlanet.GenerationSeed + 711);
  BuildGovernmentChoices(True);
end;

procedure TfGov.DeclineMapOffer(Action: PtrInt);
begin
  DialogText :=
      PickLocalizedTextVariant('FormGov.BuyMap.GovAfterNo', (Galaxy.CurrentTurn div 10) * GetPlayer.CurrentPlanet.GenerationSeed + 112);
  BuildGovernmentChoices(True);
end;

procedure TfGov.ShowPrisonBail(Action: PtrInt);
var
  Text, RowText: WideString;
  Ship: TShip;
  I, Cost: Integer;
  Ships: TList;
begin
  DialogText := LocalizedColorText('FormGov.GuarantPrison.PlanetAsk');
  Text := '';
  Ships := TList.Create;
  for I := 0 to GetPlayer.CurrentStar.Ships.Count - 1 do
  begin
    Ship := GetPlayer.CurrentStar.Ships[I];
    if IsBailablePrisoner(Ship) then
    begin
      RowText :=
          FormatText2(
              LocalizedColorText('FormGov.GuarantPrison.ShipRow'),
              TextHighlightColorTag,
              '<Ship>',
              Ship.GetFullName(' '),
              '<Cost>',
              WideString(IntToStr(Ship.GetPrisonReleaseCost))
          );
      Text := Text + #13#10 + ' - ' + RowText;
      Ships.Add(Ship);
    end;
  end;
  DialogText := DialogText + Text;
  ClearDialogChoices;
  for I := 0 to Ships.Count - 1 do
  begin
    Ship := Ships[I];
    if Ship.IsInPrison then
    begin
      Cost := Ship.GetPrisonReleaseCost;
      Text := LocalizedColorText('FormGov.GuarantPrison.PlayerOk');
      Text := FormatText2(Text, TextHighlightColorTag, '<Ship>', Ship.GetFullName(' '), '<Cost>', WideString(IntToStr(Cost)));
      if GetPlayer.Money >= Cost then
        AddChoice(Text, PtrInt(Ship), PayPrisonBail)
      else
        AddChoice(Text, 0, ScriptDialogBlockCallback);
    end;
  end;
  AddChoice(LocalizedColorText('FormGov.GuarantPrison.PlayerNo'), 0, CancelPrisonBail);
  Ships.Free;
end;

procedure TfGov.PayPrisonBail(Action: PtrInt);
var
  Ship: TShip;
  Cost: Integer;
begin
  Ship := TShip(Action);
  if Ship.IsInPrison then
  begin
    Cost := Ship.GetPrisonReleaseCost;
    BailOutPrisoner(Ship);
    CoopSendGovernmentAction(gaBail, Ship.Id, 0, 0, 0, Cost);
  end;
  SoundManager.PlaySound('Sound.Sell');
  DialogText := LocalizedColorText('FormGov.GuarantPrison.PlanetAfterOk');
  BuildGovernmentChoices(True);
end;

procedure TfGov.CancelPrisonBail(Action: PtrInt);
begin
  DialogText := LocalizedColorText('FormGov.GuarantPrison.PlanetAfterNo');
  BuildGovernmentChoices(True);
end;

procedure TfGov.ReturnToPlanet(Action: PtrInt);
begin
  RequestedScreenId := screenPlanet;
  RequestClose(1);
end;

procedure TfGov.ExitGovernment(Action: PtrInt);
begin
  RequestedScreenId := screenPlanet;
  RequestClose(1);
end;

procedure TfGov.RunInjectedAnswer(Answer: PtrInt);
var
  Injection: PScriptDialogInjection;
  Text: WideString;
  PartCount: Integer;
begin
  Injection := PScriptDialogInjection(Answer);
  if Injection.ActionCode <> '' then
  begin
    CoopExecuteScriptText(Injection.ActionScript, Injection.ActionCode);
  end;
  Text := Injection.Answer;
  PartCount := CountDelimitedPartsW(Text, '~');
  if PartCount > 1 then
  begin
    Text := ExtractDelimitedPartW(WideString(LowerCase(AnsiString(Text))), 0, '~');
    if Text = 'snap' then
      RememberChoiceScroll;
  end;
  ClearDialogChoices;
  CurrentScript := Injection.Script;
  CoopSetAnswerData(CurrentScript, Injection.AnswerData);
  ScriptDialogIndex := -1;
  CoopCallDialog(CurrentScript, Injection.DialogName);
  if ScriptDialogIndex < 0 then
    BuildGovernmentChoices(True)
  else
    CoopCallDialogMessage(CurrentScript, ScriptDialogIndex);
end;

procedure TfGov.RunInjectedAnswerKeepingScroll(Answer: PtrInt);
begin
  RememberChoiceScroll;
  RunInjectedAnswer(Answer);
end;

procedure TfGov.RunScriptRestartAnswer(Answer: PtrInt);
begin
  DialogText := '';
  CoopExecuteDialogAnswer(CurrentScript, Answer);
  RefreshGovernmentDialog;
end;

procedure TfGov.AddScriptRestartChoice(Caption: WideString);
begin
  AddChoice('- ' + Caption, CurrentScript.CurrentAnswer, RunScriptRestartAnswer);
end;

procedure TfGov.ExecuteUiCode(Block: TBlockParEC; Key: Cardinal);
begin
  if MainPanel.NavigationLocked then
    Exit;
  if ExitScreenLoop then
    Exit;
  if TurnCalculationPhase in [tcpIdle, tcpGalaxyFinished, tcpPlayerStarFinished, tcpPlayerStarPrepared] then
  begin
    Galaxy.CheckIntegrityChecksum(10008);
    ExecuteGameplayUiCode(Block, Key);
    Galaxy.PrimeIntegrityChecksum(20008);
  end;
end;

end.
