# UI screens that change game state (checklist `r-ui`)

Which screens write to the game state directly instead of only showing it. In co-op the
client must not do that: each such place becomes a command to the host (phase 3), and
the host answers with the new state. Produced 2026-11-21 by
`tools/coop/ui_state_writes.py`: it collects the 1315 methods of game classes
(`source/game`, `source/script`) and lists, per screen, calls of methods that are not
queries (`Get*`, `Is*`, `Can*`, ...) and assignments to fields of game objects.
Widget methods with the same names and presentation-only refreshes are filtered out.
It is a heuristic: it may miss a write hidden behind a query-like name.

## Summary

22 of 45 screens write to the game state. The other 23 (menus, settings, rating,
achievements, load and save screens, counters, text boxes) only read it.

| Screen | Writes | Routines | Integrity checks |
|---|---|---|---|
| `fEquipmentShop.pas` | 37 | 6 | 15 |
| `fGalaxy2.pas` | 14 | 4 | 10 |
| `fGameSettings.pas` | 182 | 1 | 0 |
| `fGoodsShop2.pas` | 13 | 4 | 10 |
| `fGov.pas` | 64 | 24 | 11 |
| `fHangar.pas` | 18 | 8 | 23 |
| `fInfo.pas` | 4 | 3 | 8 |
| `fJournal.pas` | 9 | 6 | 4 |
| `fJump.pas` | 7 | 1 | 0 |
| `fPanelMain.pas` | 4 | 1 | 14 |
| `fPanelRuins.pas` | 6 | 1 | 1 |
| `fPlanet.pas` | 4 | 2 | 8 |
| `fPlanetNO.pas` | 26 | 10 | 26 |
| `fRating2.pas` | 2 | 2 | 7 |
| `fRuinsTalk.pas` | 253 | 69 | 16 |
| `fSaveManager.pas` | 1 | 1 | 0 |
| `fScaner.pas` | 7 | 4 | 5 |
| `fShip2.pas` | 207 | 30 | 136 |
| `fStarMap.pas` | 140 | 23 | 97 |
| `fTalk.pas` | 160 | 52 | 0 |
| `fPlanetQuest.pas` | 18 | 8 | 6 |
| `ab_MainForm.pas` | 68 | 11 | 19 |

## Commands this gives for phase 3

| Checklist | Screens | Commands |
|---|---|---|
| `p3-goods` | `fGoodsShop2` | buy/sell goods (`GoodsMouseUp` calls `BuyGoodsFromLocation`/`SellGoodsToLocation`) |
| `p3-equip` | `fEquipmentShop`, `fHangar`, `fShip2`, `fPlanetNO` | buy/sell equipment; repair, refuel; equip/unequip, split/merge, drop outside; storage put/take; train skill; equipment configurations; rockets; satellites and research map |
| `p3-gov` | `fGov`, `fTalk`, `fRuinsTalk`, `fPlanetQuest` | quest request/accept, bribe, bail, prison; ship talk (extortion, truce, attack request, partnership, partner and tranclucator orders, gifts); station services (bank debt and deposit, investment, medical centre, pirate/military/science base services, dominion services, special ships); text quest result |
| `p3-orders` | `fStarMap`, `fGalaxy2`, `fTalk` | move, follow, land, take off, attack, interceptors, afterburner, pickup targets; jump and jump through a hole |
| phase 4 (`Ready`) | `fPanelMain.EndTurnClicked`, `fStarMap` (`EndTurnClicked`, `ProcessTurnFilm`, `UpdateTurnCalculation`, `WaitForTurnOrTalk`), `fJump`, `fHangar.TryTakeOff`, `fPanelRuins`, `fPlanetNO.TakeoffClicked`, `fPlanetQuest.AdvanceDays`, `ab_MainForm.FinishCampaignTransition` | these screens start the day calculation themselves (`Calculate*TurnAndWait`, `Queue*TurnCalculation`); in co-op they send "ready" |
| host only | `fGameSettings` (`TThreadCreateNewGame.Execute`, 182 writes) | new galaxy creation; runs on the host, then once per player for the start |
| minigame result | `ab_MainForm` (arcade) | the arcade copies the ship into its own state on open and writes hull, items and statistics back on exit: send that result to the host (`p5-arcade`) |

## Findings that change the plan

- **Dialogs run game scripts on the client.** `fTalk`, `fGov` and `fRuinsTalk` call
  `ExecuteDialogAnswer`, `CallDialogMessage`, `CallDialogByVariable` and
  `RunDialogCode`: script code runs inside the screen and changes the state. In co-op
  a dialog must run on the host: the client asks for the text and choices, sends the
  chosen answer, and gets the next text. This is a remote dialog protocol, not a set of
  simple commands; it affects `p3-gov` and phase 6.
- **Script hooks on every screen.** Almost every screen calls `ScriptItemsAct` in
  `OnOpen`/`OnClose`, and item info panels call `RunActionCode`. Scripts may react to
  a screen being opened, so "player opened screen X" has to reach the host as an event.
- **Integrity checks.** 458 calls (in `source/`, nearly all in screens) of `Prime/CheckIntegrityChecksum` (`aGalaxy.pas:4410`)
  around screen actions take a checksum of the galaxy before an action and compare it
  after. A state snapshot from the host arriving while a screen is open would trip it.
  It is part of the anti-cheat and must go with `p0-xor`. Each call also waits for the
  day calculation thread (`WaitForTurnCalculationUI`).
- **The heaviest screens** are `fRuinsTalk` (69 routines: all station services, bank,
  medical centre, dominion), `fTalk` (52), `fShip2` (30), `fStarMap` (23) and `fGov`
  (24). Together that is roughly 200 routines to turn into commands or remote dialogs.
- `fJournal` edits the player's own journal and news; it is personal data and can stay
  local if the journal is per player (`p1-separate`).

## All writes by screen and routine

### screens/fEquipmentShop.pas

| Routine | Line | Writes | Operations |
|---|---|---|---|
| `GetShopItemIconName` | 349 | 2 | OwnerId x2 |
| `TfEquipmentShop.OnOpen` | 605 | 1 | ScriptItemsAct |
| `TfEquipmentShop.OnClose` | 631 | 1 | ScriptItemsAct |
| `TfEquipmentShop.ItemMouseUp` | 1293 | 25 | AddTextData x4, SetMoney x3, PendingEquipmentPurchasePrice x2, AddGalaxyEvent x2, ScriptItemsAct x2, RunActionCode x2 |
| `TfEquipmentShop.PositionItemInfo` | 1604 | 2 | TopLeft, BottomRight |
| `TfEquipmentShop.RefreshItemInfo` | 1675 | 6 | RunActionCode x4, RunItemConfigActionCode x2 |

### screens/fGalaxy2.pas

| Routine | Line | Writes | Operations |
|---|---|---|---|
| `TfGalaxy2.OnOpen` | 256 | 2 | ScriptItemsAct, RefreshDerivedStats |
| `TfGalaxy2.OnClose` | 802 | 1 | ScriptItemsAct |
| `TfGalaxy2.JumpClicked` | 1357 | 8 | OrderNone, OrderJump, InitializeGraphic, SetState, OrderJumpHole, Energy |
| `TfGalaxy2.ShowStarInfo` | 1464 | 3 | ScriptItemsAct, TopLeft, BottomRight |

### screens/fGameSettings.pas

| Routine | Line | Writes | Operations |
|---|---|---|---|
| `TThreadCreateNewGame.Execute` | 121 | 182 | PreferredCareer x10, CareerStatus[rcWarrior] x10, CareerStatus[rcPirate] x10, CareerStatus[rcTrader] x10, BackgroundImage x4, BuyWarrior x4 |

### screens/fGoodsShop2.pas

| Routine | Line | Writes | Operations |
|---|---|---|---|
| `TfGoodsShop2.OnOpen` | 541 | 1 | ScriptItemsAct |
| `TfGoodsShop2.OnClose` | 552 | 1 | ScriptItemsAct |
| `TfGoodsShop2.GoodsMouseUp` | 934 | 5 | SetMoney x2, RefreshDerivedStats, BuyGoodsFromLocation, SellGoodsToLocation |
| `TfGoodsShop2.BuildPriceText` | 1290 | 6 | CurrentPlanet x4, DockedTo x2 |

### screens/fGov.pas

| Routine | Line | Writes | Operations |
|---|---|---|---|
| `TfGov.OnOpen` | 318 | 13 | LastPlanetBattleTurn x3, AddGalaxyEvent x2, SetMoney x2, AddTextData, PendingDockDialogue, ChangeRelationToRanger |
| `TfGov.OnClose` | 660 | 1 | ScriptItemsAct |
| `TfGov.RefreshGovernmentDialog` | 1067 | 5 | EnemyShip x2, InPrison, CollectLiberationRewards, BuildGovernmentGreeting |
| `TfGov.BuildGovernmentChoices` | 1122 | 6 | CallDialogByVariable x2, CollectScriptDialogChoices, TryTurnInAnyQuest, RunDialogCode, SetDword |
| `TfGov.ContinueScriptDialog` | 1258 | 1 | CallDialogByVariable |
| `TfGov.StartScriptMessage` | 1315 | 1 | CallDialogMessage |
| `TfGov.RunScriptAnswer` | 1322 | 2 | ExecuteDialogAnswer, CallDialogMessage |
| `TfGov.RunScriptTakeoffAnswer` | 1340 | 1 | ExecuteDialogAnswer |
| `TfGov.RunScriptPlanetAnswer` | 1348 | 1 | ExecuteDialogAnswer |
| `TfGov.RunScriptGoodsAnswer` | 1355 | 1 | ExecuteDialogAnswer |
| `TfGov.RunScriptShopAnswer` | 1362 | 1 | ExecuteDialogAnswer |
| `TfGov.RunScriptHangarAnswer` | 1369 | 1 | ExecuteDialogAnswer |
| `TfGov.RunScriptNewsExitAnswer` | 1376 | 1 | ExecuteDialogAnswer |
| `TfGov.EnterPrison` | 1390 | 10 | ChangeRelationToRanger x3, ChangePlanetRelations x2, InPrison, Normal, Pirate, EnemyShip |
| `TfGov.PayBribe` | 1488 | 5 | ChangeRelationToRanger x3, SetMoney, ChangePlanetRelations |
| `TfGov.RequestQuest` | 1561 | 1 | GenerateQuestOffer |
| `TfGov.AcceptQuest` | 1641 | 1 | PublishQuestStatus |
| `TfGov.DeclinePlanetBattle` | 1698 | 1 | LastPlanetBattleTurn |
| `TfGov.DeclineAllPlanetBattles` | 1713 | 1 | DeclinePlanetBattleOffers |
| `TfGov.ChoosePrisonInsteadOfBattle` | 1805 | 1 | SetRelationLevelToRanger |
| `TfGov.BuyMap` | 1867 | 1 | SetMoney |
| `TfGov.PayPrisonBail` | 1941 | 4 | SetMoney, ClearPrisonTerm, ChangeRelationToRanger, OrderTakeoff |
| `TfGov.RunInjectedAnswer` | 1993 | 3 | SetDword, CallDialogByVariable, CallDialogMessage |
| `TfGov.RunScriptRestartAnswer` | 2011 | 1 | ExecuteDialogAnswer |

### screens/fHangar.pas

| Routine | Line | Writes | Operations |
|---|---|---|---|
| `TfHangar.OnOpen` | 394 | 1 | ScriptItemsAct |
| `TfHangar.OnClose` | 406 | 1 | ScriptItemsAct |
| `TfHangar.TryTakeOff` | 523 | 6 | OrderTakeoff, RunTurnCode, EnableDominatorSurfaces, DisableDominatorSurfaces, CalculatePlayerStarTurnAndWait, CalculateGalaxyTurnAndWait |
| `TfHangar.RepairHullClicked` | 776 | 4 | SetMoney x3, HullPoints |
| `TfHangar.RefuelClicked` | 842 | 3 | SetMoney, Fuel, RefreshDerivedStats |
| `TfHangar.RefreshTakeOffStatus` | 905 | 1 | RefreshDerivedStats |
| `TfHangar.MainRightButtonDown` | 1376 | 1 | ConvertToStoredArtefact |
| `TfHangar.ShowShipInfo` | 1429 | 1 | ScriptItemsAct |

### screens/fInfo.pas

| Routine | Line | Writes | Operations |
|---|---|---|---|
| `TfInfo.OnOpen` | 384 | 1 | ScriptItemsAct |
| `TfInfo.OnClose` | 392 | 1 | ScriptItemsAct |
| `TfInfo.RunSearch` | 1417 | 2 | DaysSincePlayerSeen, SetMoney |

### screens/fJournal.pas

| Routine | Line | Writes | Operations |
|---|---|---|---|
| `TfJournal.OnOpen` | 136 | 2 | RefreshNewsAtLocation, ScriptItemsAct |
| `TfJournal.OnClose` | 180 | 1 | ScriptItemsAct |
| `TfJournal.DeleteEntryClicked` | 499 | 1 | DeleteJournalRecord |
| `TfJournal.ClearEntriesConfirmed` | 519 | 2 | ClearJournal, TrimNewsEntries |
| `TfJournal.ExportEntriesConfirmed` | 547 | 2 | ExportJournal, ExportNews |
| `TfJournal.AddRecordClicked` | 701 | 1 | AddJournalRecord |

### screens/fJump.pas

| Routine | Line | Writes | Operations |
|---|---|---|---|
| `TfJump.AdvanceTravel` | 226 | 7 | QueueGalaxyTurnCalculation x4, ClearJumpGates x2, QueuePlayerStarTurnCalculation |

### screens/fPanelMain.pas

| Routine | Line | Writes | Operations |
|---|---|---|---|
| `TfPanelMain.EndTurnClicked` | 586 | 4 | CalculatePlayerStarTurnAndWait, CalculateGalaxyTurnAndWait, AddGalaxyEvent, AddTextData |

### screens/fPanelRuins.pas

| Routine | Line | Writes | Operations |
|---|---|---|---|
| `TfPanelRuins.TakeOffForStationTravel` | 212 | 6 | OrderTakeoff, RunTurnCode, EnableDominatorSurfaces, DisableDominatorSurfaces, CalculatePlayerStarTurnAndWait, QueueGalaxyTurnCalculation |

### screens/fPlanet.pas

| Routine | Line | Writes | Operations |
|---|---|---|---|
| `TfPlanet.OnOpen` | 145 | 3 | AddGalaxyEvent, AddTextData, ScriptItemsAct |
| `TfPlanet.OnClose` | 187 | 1 | ScriptItemsAct |

### screens/fPlanetNO.pas

| Routine | Line | Writes | Operations |
|---|---|---|---|
| `TfPlanetNO.OnOpen` | 269 | 1 | ScriptItemsAct |
| `TfPlanetNO.OnClose` | 278 | 1 | ScriptItemsAct |
| `TfPlanetNO.TakeoffClicked` | 295 | 7 | RefreshDerivedStats, OrderTakeoff, RunTurnCode, EnableDominatorSurfaces, DisableDominatorSurfaces, CalculatePlayerStarTurnAndWait |
| `TfPlanetNO.ShipClicked` | 533 | 1 | AssignSatelliteIndicesFromHoldOrder |
| `TfPlanetNO.OpenResearchPanel` | 578 | 3 | RepairDuplicateSatelliteTrajectoryIndices, CompactSatelliteTrajectoryIndices, AssignSatelliteIndicesFromHoldOrder |
| `TfPlanetNO.RefreshResearchPanel` | 1132 | 1 | RepairDuplicateSatelliteTrajectoryIndices |
| `TfPlanetNO.SatelliteInventoryMouseDown` | 1310 | 5 | RefreshDerivedStats x2, InsertSatelliteTrajectoryIndex, RemoveEmptySatelliteTrajectoryIndex, ArrangeHoldSatellitesByTrajectoryIndex |
| `TfPlanetNO.ResearchMapMouseDown` | 1377 | 3 | RefreshDerivedStats, SurfaceLootEntries, TrajectoryIndex |
| `TfPlanetNO.ReturnHeldSatellite` | 1466 | 1 | RefreshDerivedStats |
| `TfPlanetNO.UpdateItemInfoPopup` | 1586 | 3 | RunActionCode x2, RunItemConfigActionCode |

### screens/fRating2.pas

| Routine | Line | Writes | Operations |
|---|---|---|---|
| `TfRating2.OnOpen` | 155 | 1 | ScriptItemsAct |
| `TfRating2.OnClose` | 200 | 1 | ScriptItemsAct |

### screens/fRuinsTalk.pas

| Routine | Line | Writes | Operations |
|---|---|---|---|
| `TfRuinsTalk.OnOpen` | 630 | 3 | CurrentPlanet, PendingDockDialogue, ScriptItemsAct |
| `TfRuinsTalk.OnClose` | 789 | 1 | ScriptItemsAct |
| `TfRuinsTalk.M_Main` | 1705 | 9 | CallDialogByVariable x2, PublishShipContext, RefreshRangerRatingPlaces, MayTakeSubCrack, TryPromoteRank, RunDialogCode |
| `TfRuinsTalk.CloseHullMode` | 2141 | 1 | CloseRuinsModeScreen |
| `TfRuinsTalk.ToggleImpulseShields` | 2146 | 2 | ImpulseShieldsEnabled, Energy |
| `TfRuinsTalk.RecallInterceptorsFromTarget` | 2310 | 1 | ClearIncomingInterceptors |
| `TfRuinsTalk.RecallAllInterceptors` | 2330 | 1 | ClearIncomingInterceptors |
| `TfRuinsTalk.IncreaseInterceptorPassCount` | 2357 | 1 | InterceptorPassCountOverride |
| `TfRuinsTalk.DecreaseInterceptorPassCount` | 2363 | 1 | InterceptorPassCountOverride |
| `TfRuinsTalk.SelectInterceptorTarget` | 2399 | 1 | InterceptorTarget |
| `TfRuinsTalk.ClearInterceptorTarget` | 2405 | 1 | InterceptorTarget |
| `TfRuinsTalk.SelectInterceptorStrategy` | 2476 | 1 | InterceptorTargetingStrategy |
| `TfRuinsTalk.BuildBuiltinServiceOptions` | 2570 | 1 | MayTakeSubCrack |
| `TfRuinsTalk.ContinueScriptDialog` | 2754 | 1 | ExecuteDialogAnswer |
| `TfRuinsTalk.SelectScriptDialog` | 2790 | 1 | CallDialogMessage |
| `TfRuinsTalk.RunScriptAnswer` | 2797 | 2 | ExecuteDialogAnswer, CallDialogMessage |
| `TfRuinsTalk.RunScriptTakeoff` | 2815 | 1 | ExecuteDialogAnswer |
| `TfRuinsTalk.RunScriptNewsExit` | 2823 | 1 | ExecuteDialogAnswer |
| `TfRuinsTalk.RunScriptHangar` | 2829 | 1 | ExecuteDialogAnswer |
| `TfRuinsTalk.RunScriptGoods` | 2840 | 1 | ExecuteDialogAnswer |
| `TfRuinsTalk.RunScriptGameEnd` | 2846 | 1 | ExecuteDialogAnswer |
| `TfRuinsTalk.OpenStationModernization` | 2867 | 2 | SetMoney, ModernizationSponsor |
| `TfRuinsTalk.DepositNodesAtRangerCenter` | 2919 | 2 | DepositCarriedNodes, RefreshRangerRatingPlaces |
| `TfRuinsTalk.BuyRangerCenterMicroModule` | 3062 | 1 | AddGalaxyEvent |
| `TfRuinsTalk.ExchangeMicroModuleForNodes` | 3238 | 1 | RefreshDerivedStats |
| `TfRuinsTalk.AcceptPirateBaseNationality` | 3365 | 12 | ChangeShipRelations x2, PortraitFaceId, PilotRace, OwnerId, Name, SetMoney |
| `TfRuinsTalk.AcceptPirateBaseSideChange` | 3460 | 10 | ChangeShipRelations x4, OwnerId x2, ChangePlanetRelations x2, SetMoney, AddGalaxyEvent |
| `TfRuinsTalk.ShowPirateBaseNodeDialog` | 3524 | 1 | ScaleGoodsPriceByGalaxyAge |
| `TfRuinsTalk.BuyPirateBaseNodes` | 3564 | 3 | ScaleGoodsPriceByGalaxyAge, SetMoney, AddPirateCareerActivity |
| `TfRuinsTalk.BuyPirateBaseProgram` | 3674 | 3 | ConsumeAvailableNodes, BaseNodes, AddPirateCareerActivity |
| `TfRuinsTalk.AcceptPirateBaseRepair` | 3784 | 5 | ConsumeAvailableNodes, SetMoney, RepairShipEquipment, RefreshDerivedStats, AddPirateCareerActivity |
| `TfRuinsTalk.BuyPirateBaseSubCrack` | 3837 | 2 | SetMoney, ProgramCounts[prgSabCrack] |
| `TfRuinsTalk.BuyPirateBaseSubCrackHalfPrice` | 3853 | 2 | SetMoney, ProgramCounts[prgSabCrack] |
| `TfRuinsTalk.BuyPirateBaseChameleon` | 3934 | 1 | SetMoney |
| `TfRuinsTalk.AcceptMilitaryBaseRepair` | 4073 | 2 | RepairShipEquipment, RefreshDerivedStats |
| `TfRuinsTalk.AcceptMilitaryBasePrograms` | 4129 | 3 | ProgramRewardStocks[I], LastDominatorProgramRewardTurn, DestroyedDominatorHullMass |
| `TfRuinsTalk.AcceptMilitaryBaseWarOperation` | 4189 | 7 | ChangePlanetRelations x3, SetMoney x2, TryCreateLiberationGroup, StationServiceLastUseTurns[cpWarOperation] |
| `TfRuinsTalk.AcceptScienceBaseImprovement` | 4510 | 5 | SetMoney, ConsumeAvailableNodes, DetailImprovement, Improve, RefreshDerivedStats |
| `TfRuinsTalk.AcceptScienceBaseRepair` | 4620 | 3 | ConsumeAvailableNodes, RepairShipEquipment, RefreshDerivedStats |
| `TfRuinsTalk.BuyScienceBaseSatellite` | 4685 | 2 | SetMoney, RegenerateSatelliteOffer |
| `TfRuinsTalk.SellResearchRemains` | 4794 | 2 | SetMoney, RefreshDerivedStats |
| `TfRuinsTalk.SellResearchEquipment` | 4843 | 2 | SetMoney, RefreshDerivedStats |
| `TfRuinsTalk.SellResearchItem` | 4879 | 2 | SetMoney, RefreshDerivedStats |
| `TfRuinsTalk.AcceptScienceBaseResearchProgram` | 4952 | 4 | SetMoney, ProgramCounts[prgLogicalNegation], ProgramCounts[prgDematerial], ProgramCounts[prgEnergotron] |
| `TfRuinsTalk.AcceptBusinessCenterDebtQuote` | 5101 | 8 | DebtAmount x3, DebtDueTurn x3, DebtDefaultCount, SetMoney |
| `TfRuinsTalk.RepayBusinessCenterDebt` | 5146 | 4 | DebtDefaultCount, SetMoney, DebtAmount, DebtDueTurn |
| `TfRuinsTalk.AcceptBusinessCenterDepositQuote` | 5210 | 7 | DepositAmount x3, DepositInterestRate, DepositDayCount, DepositStartTurn, SetMoney |
| `TfRuinsTalk.WithdrawBusinessCenterDeposit` | 5244 | 5 | SetMoney, DepositAmount, DepositStartTurn, DepositDayCount, DepositInterestRate |
| `TfRuinsTalk.BuyBusinessCenterMedicalPolicy` | 5280 | 2 | SetMoney, MedicalPolicyTicks |
| `TfRuinsTalk.DeclineBusinessCenterPolicy` | 5301 | 1 | TurnToDateTime |
| `TfRuinsTalk.AcceptBusinessCenterInvestment` | 6080 | 52 | SetMoney x14, AddPlanetNewsWithPlayerBubble x11, ChangeShipRelations x9, ChangePlanetRelations x7, UpdateConstellationMilitaryStats x6, StationServiceLastUseTurns[Kind] |
| `TfRuinsTalk.BuyBusinessCenterTradeAdvice` | 6615 | 2 | SetMoney x2 |
| `TfRuinsTalk.TreatSelectedDiseaseAtMedicalCenter` | 6811 | 6 | GraphDominatorSurfacesEnabled, DisableDominatorSurfaces, Progress, StatusEffectSourceNames[TCaptainHealthEffect(I)], SetMoney, DiseaseImmunity |
| `TfRuinsTalk.TreatAllDiseasesAtMedicalCenter` | 6860 | 6 | GraphDominatorSurfacesEnabled, DisableDominatorSurfaces, Progress, StatusEffectSourceNames[TCaptainHealthEffect(I)], SetMoney, DiseaseImmunity |
| `TfRuinsTalk.BuySelectedStimulantAtMedicalCenter` | 7049 | 6 | Progress, StatusEffectSourceNames[TCaptainHealthEffect(I)], AppliedTurn, ExpireTurn, SetMoney, DiseaseImmunity |
| `TfRuinsTalk.BuyStationSpecialShip` | 7315 | 7 | AddItemToPlayerStorage x2, ChangePlanetRelations x2, ChangeShipRelations x2, SetMoney |
| `TfRuinsTalk.RunInjectedDialog` | 7355 | 4 | PublishCurrentShip, SetDword, CallDialogByVariable, CallDialogMessage |
| `TfRuinsTalk.RunScriptRestart` | 7374 | 1 | ExecuteDialogAnswer |
| `TfRuinsTalk.CloseRuinsMode` | 7385 | 1 | CloseRuinsModeScreen |
| `TfRuinsTalk.CompleteDominionConstruction` | 7833 | 10 | EquipItem x2, SetMoney, InitGenerated, DockedTo, TrainSkillsAutomatically, RefreshEquipmentEvaluationMetrics |
| `TfRuinsTalk.AcceptDominionImprovement` | 8012 | 4 | SetMoney, ConsumeAvailableNodes, ImproveAtScientificBase, RefreshDerivedStats |
| `TfRuinsTalk.BuyDominionPirateLicense` | 8074 | 2 | SetMoney, PirateLicenseTicks |
| `TfRuinsTalk.SpendDominionServiceCredit` | 8116 | 1 | PirateLicenseCash |
| `TfRuinsTalk.AcceptDominionTravel` | 8260 | 2 | QueuedTravelTarget, SetMoney |
| `TfRuinsTalk.CancelDominionTravel` | 8286 | 1 | QueuedTravelTarget |
| `TfRuinsTalk.AcceptDominionRelocation` | 8420 | 4 | Dominion x2, SetMoney, OrderTeleport |
| `TfRuinsTalk.AcceptDominionWarOperation` | 8595 | 4 | SetMoney, ChangeRelationToRanger, OrderJump, AddGalaxyEvent |
| `TfRuinsTalk.AcceptDominionAmbush` | 8838 | 2 | AddGalaxyEvent, SetMoney |
| `TfRuinsTalk.AcceptDominionAssault` | 8968 | 1 | SetMoney |

### screens/fSaveManager.pas

| Routine | Line | Writes | Operations |
|---|---|---|---|
| `TfSaveManager.OnClose` | 230 | 1 | CampaignFlag183 |

### screens/fScaner.pas

| Routine | Line | Writes | Operations |
|---|---|---|---|
| `TfScaner.OnOpen` | 224 | 2 | ScriptItemsAct x2 |
| `TfScaner.OnClose` | 444 | 1 | ScriptItemsAct |
| `TfScaner.Update` | 991 | 1 | RefreshAssignedItemSlots |
| `TfScaner.ShowItemInfo` | 1429 | 3 | RunActionCode x2, RunItemConfigActionCode |

### screens/fShip2.pas

| Routine | Line | Writes | Operations |
|---|---|---|---|
| `TfShip2.OnOpen` | 1144 | 5 | ScriptItemsAct x4, RepairDuplicateStorageSlots |
| `TfShip2.OnClose` | 1631 | 6 | ScriptItemsAct x2, FreeExperience, RefreshDerivedStats, OrderNone, RunShipState |
| `TfShip2.RefreshShipView` | 2324 | 17 | RunActionCode x12, RunItemConfigActionCode x3, RefreshAssignedItemSlots, RefreshDerivedStats |
| `TfShip2.RefreshActionPanels` | 2980 | 1 | ScaleIntByTechLevel |
| `TfShip2.TrainSkillClicked` | 3072 | 3 | TrainSkill, FreeExperience, ScriptItemsAct |
| `TfShip2.EquipmentSlotMouseDown` | 3141 | 18 | RunActionCode x6, RefreshDerivedStats x5, UnequipItem x2, RunItemConfigActionCode x2, RebuildEquipmentCache, ScriptItemsAct |
| `TfShip2.ArtefactSlotMouseDown` | 3317 | 4 | Unequip x2, RefreshDerivedStats, Equip |
| `TfShip2.UseOnArtefactSlot` | 3384 | 11 | RunActionCode x6, RunItemConfigActionCode x3, RefreshDerivedStats x2 |
| `TfShip2.RemoteHoldItemMouseDown` | 3507 | 39 | RefreshDerivedStats x14, RunActionCode x14, RunItemConfigActionCode x6, Merge x3, Split, ScriptItemsAct |
| `TfShip2.HullMouseDown` | 4262 | 20 | RunActionCode x8, RefreshDerivedStats x5, ScriptItemsAct x2, RunItemConfigActionCode, AddItemToPlayerStorage, RefreshAssignedItemSlots |
| `TfShip2.ConfigureChameleon` | 4441 | 2 | AssignWeaponTargetsInStar, RefreshGraphic |
| `TfShip2.ReturnSelectedHoldEntry` | 4611 | 6 | AddGoodsToPlayerStorage x2, AddItemToPlayerStorage x2, Equip, RefreshDerivedStats |
| `TfShip2.SelectEquipmentConfiguration` | 4684 | 3 | SaveEquipmentConfiguration, ApplyEquipmentConfiguration, ScriptItemsAct |
| `TfShip2.MainKeyDown` | 4734 | 4 | RefreshDerivedStats x2, SaveEquipmentConfiguration, EnterRuinsMode |
| `TfShip2.MainRightButtonDown` | 5293 | 1 | CloseVacantStorageSlot |
| `TfShip2.TryDeployTranclucator` | 5478 | 5 | CurrentPlanet, DockedTo, CurrentStar, OrderNone, OrderStateData |
| `TfShip2.DropSelectedOutside` | 5549 | 7 | RunActionCode x2, Split, X, Y, ScriptItemsAct, RunItemConfigActionCode |
| `TfShip2.DropSelectedInArcade` | 5836 | 1 | Split |
| `TfShip2.SpecialSlot1Clicked` | 6003 | 5 | Equip x2, ConsumeAvailableNodes, SetMoney, Repair |
| `TfShip2.SpecialSlot2Clicked` | 6200 | 7 | SetMoney x2, AddTextData x2, Split, AddGalaxyEvent, SellGoodsToLocation |
| `TfShip2.SpecialSlot3Clicked` | 6532 | 5 | SetMoney x3, ScaleIntByTechLevel, Equip |
| `TfShip2.RepairAllClicked` | 6784 | 5 | Equip x2, ConsumeAvailableNodes, SetMoney, Repair |
| `TfShip2.LoadRockets` | 6957 | 4 | Equip x2, SetMoney, AddGalaxyEvent |
| `TfShip2.ToggleAfterburner` | 7018 | 1 | RefreshDerivedStats |
| `TfShip2.ShowEquipmentInfo` | 7474 | 3 | RunActionCode x2, RunItemConfigActionCode |
| `TfShip2.StorageItemMouseUp` | 8452 | 6 | Split, MergeItemIntoPlayerStorage, AddItemToPlayerStorage, AddGoodsToPlayerStorage, ScriptItemsAct, CloseVacantStorageSlot |
| `TfShip2.StorageToShipClicked` | 9100 | 1 | RetrieveStoredItems |
| `TfShip2.ShipToStorageClicked` | 9160 | 1 | StoreLooseInventoryAt |
| `TfShip2.SellAllItems` | 9463 | 15 | Count x4, TotalCost x4, SellGoodsToLocation x3, AddTextData x2, AddGalaxyEvent, SetMoney |
| `TfShip2.EnterBridgeClicked` | 9683 | 1 | EnterRuinsMode |

### screens/fStarMap.pas

| Routine | Line | Writes | Operations |
|---|---|---|---|
| `TfStarMap.OnOpen` | 733 | 16 | ClearIntegrityStatus x2, OrderTakeoff x2, EnableDominatorSurfaces x2, DisableDominatorSurfaces x2, CalculatePlayerStarTurnAndWait x2, CalculateGalaxyTurnAndWait x2 |
| `TfStarMap.OnClose` | 1185 | 2 | ScriptItemsAct, ClearIntegrityStatus |
| `TfStarMap.RestorePendingSceneObjects` | 1231 | 1 | SetState |
| `TfStarMap.SaveSpaceImageState` | 1387 | 6 | ImageIndex, OrbitCenter, Position, Unknown38, OrbitStepDegrees, FrameIndex |
| `TfStarMap.EndTurnClicked` | 1428 | 5 | OrderNone, ProcessPendingPlayerFollowTargeting, NextDay, QueuePlayerStarTurnCalculation, QueueGalaxyTurnCalculation |
| `TfStarMap.MapKeyDown` | 1532 | 2 | TogglePickupTargets x2 |
| `TfStarMap.BuildShipPathOverlay` | 1784 | 15 | BuildFullPathTo x6, ClearMovementPath x5, OrderDestination, BuildPlanetLandingPath, BuildOrderMovementPath, AddUnit |
| `TfStarMap.ShowAsteroidPath` | 2073 | 2 | WritePredictedPositions x2 |
| `TfStarMap.RebuildPartnerButtons` | 2187 | 1 | UsesVeteranHumanRangerAppearance |
| `TfStarMap.ShipClicked` | 2832 | 1 | ClearIntegrityStatus |
| `TfStarMap.StartOrderMode` | 2843 | 2 | ClearIntegrityStatus, BuildOrderMovementPath |
| `TfStarMap.MapLeftButtonDown` | 3212 | 35 | BuildOrderMovementPath x8, OrderMove x6, OrderNone x4, InterceptorTarget x3, OrderDestination x3, RunActionCode x2 |
| `TfStarMap.MapMiddleButtonDown` | 3823 | 16 | OrderDestination x3, BuildOrderMovementPath x3, OrderLanding x2, OrderFollowShip x2, OrderMove x2, OrderJumpHole |
| `TfStarMap.MapRightButtonDown` | 4044 | 4 | OrderFollowShip x2, BuildOrderMovementPath, OrderNone |
| `TfStarMap.OrderKeyDown` | 4231 | 9 | AfterburnerActive x2, RefreshDerivedStats x2, BuildOrderMovementPath x2, RunShipState x2, EnterRuinsMode |
| `TfStarMap.ShowObjectInfo` | 4436 | 8 | RunActionCode x4, ScriptItemsAct x2, RunItemConfigActionCode x2 |
| `TfStarMap.UpdateActionCursor` | 6443 | 3 | RunActionCode x2, RunItemConfigActionCode |
| `TfStarMap.ProcessMouseWheel` | 6748 | 3 | OrderFollowShip x2, OrderNone |
| `TfStarMap.ProcessTurnFilm` | 7020 | 5 | QueueGalaxyTurnCalculation x3, RunTurnCode, ApplyItemDegradation |
| `TfStarMap.UpdateTurnCalculation` | 7235 | 1 | QueuePlayerStarTurnCalculation |
| `TfStarMap.WaitForTurnOrTalk` | 8825 | 1 | QueueGalaxyTurnCalculation |
| `TfStarMap.UpdateTerronTransformation` | 8880 | 1 | TerronToStarTurn |
| `TfStarMap.TerronTransformationFinished` | 8980 | 1 | TerronToStarTurn |

### screens/fTalk.pas

| Routine | Line | Writes | Operations |
|---|---|---|---|
| `TfTalk.OnClose` | 558 | 3 | ProgramCounts[prgIntercom], ScriptItemsAct, ScriptNextDay |
| `RunTalk` | 1176 | 4 | ScriptItemsAct x4 |
| `TfTalk.BuildStandardChoices` | 1211 | 9 | PublishCurrentShip x2, CallDialogMessage x2, PublishShipContext, CallDialog, RunDialogCode, SetDword |
| `TfTalk.BuildBuiltinChoices` | 1371 | 1 | AcceptsRansomDemandFrom |
| `TfTalk.CodeMsgOut` | 1722 | 7 | CallDialogMessage x4, PublishCurrentShip, PublishShipContext, CallDialogByVariable |
| `TfTalk.RunScriptAnswer` | 1831 | 2 | ExecuteDialogAnswer, CallDialogMessage |
| `TfTalk.RunScriptExitAnswer` | 1857 | 1 | ExecuteDialogAnswer |
| `TfTalk.ShowMoneyDemand` | 1961 | 5 | ReactToExtortionDemand x3, AcceptsRansomDemandFrom x2 |
| `TfTalk.DemandMoney` | 2014 | 1 | BuildMoneyExtortionResponse |
| `TfTalk.DemandCargo` | 2036 | 1 | BuildCargoExtortionResponse |
| `TfTalk.ShowTruceOffer` | 2051 | 2 | RefusesFactionNegotiation, BuildTrucePaymentResponse |
| `TfTalk.AcceptTruceOffer` | 2093 | 1 | BuildTrucePaymentResponse |
| `TfTalk.ShowAttackTargets` | 2152 | 1 | TrustsAttackRequester |
| `TfTalk.RequestAttackTarget` | 2218 | 2 | BuildAttackRequestResponse, AddGalaxyEvent |
| `TfTalk.AcceptJointAttack` | 2254 | 1 | SetJointAttackTarget |
| `TfTalk.RequestProtection` | 2288 | 23 | ShowMessageToPlayer x5, ChangeRelationToRanger x3, OrderNone x2, SetMoney x2, RefusesFactionNegotiation, AcceptsAppealFrom |
| `TfTalk.RequestPreserveItems` | 2410 | 2 | RecomputeFearState, AcceptsAppealFrom |
| `TfTalk.ShowPartnerOffer` | 2462 | 2 | BuildPartnershipOfferResponse x2 |
| `TfTalk.AcceptPartnerOffer` | 2493 | 1 | AcceptPartnershipOffer |
| `TfTalk.OrderPartnerFollow` | 2515 | 1 | OrderFollowShip |
| `TfTalk.OrderPartnerLand` | 2536 | 1 | OrderLanding |
| `TfTalk.OrderPartnerJump` | 2560 | 1 | OrderJump |
| `TfTalk.OrderPartnerDropCargo` | 2585 | 4 | ChangeRelationToRanger x2, NextRandomInteger, DropUnequippedItemsAndGoods |
| `TfTalk.GivePartnerGift` | 2643 | 3 | SetMoney x2, ChangeRelationToRanger |
| `TfTalk.ApplyOrderToAllPartners` | 2676 | 4 | OrderFollowShip, SetJointAttackTarget, OrderLanding, OrderJump |
| `TfTalk.OrderTranclucatorFollow` | 2698 | 3 | OrderFollowShip, FollowOwner, SeekItems |
| `TfTalk.OrderTranclucatorReturn` | 2712 | 3 | OrderFollowShip, FollowOwner, SeekItems |
| `TfTalk.OrderTranclucatorSeekItems` | 2726 | 3 | FollowOwner, SeekItems, TryCollectPreferredFloatingLoot |
| `TfTalk.CancelTranclucatorSeekItems` | 2741 | 3 | FollowOwner, SeekItems, UpdateFreeFlightOrder |
| `TfTalk.ShowTranclucatorOptions` | 2880 | 4 | AutoArrange x2, SetCollectionPermission, SetStoragePermission |
| `TfTalk.OrderTranclucatorDropCargo` | 2932 | 4 | FollowOwner, SeekItems, DropUnequippedItemsAndGoods, UpdateFreeFlightOrder |
| `TfTalk.OrderTranclucatorLand` | 2947 | 4 | FollowOwner, SeekItems, StoreOnLanding, OrderLanding |
| `TfTalk.OrderTranclucatorStoreCargo` | 2967 | 4 | FollowOwner, SeekItems, StoreOnLanding, OrderLanding |
| `TfTalk.ApplyOrderToAllTranclucators` | 3011 | 11 | FollowOwner, SeekItems, StoreOnLanding, Order, OrderStateData, OrderTarget |
| `TfTalk.ShowPiratePartnerOffer` | 3062 | 2 | BuildPartnershipOfferResponse x2 |
| `TfTalk.AcceptPiratePartnerOffer` | 3093 | 1 | AcceptPartnershipOffer |
| `TfTalk.OrderPiratePartnerAttack` | 3146 | 1 | SetJointAttackTarget |
| `TfTalk.OrderPiratePartnerFollow` | 3165 | 1 | OrderFollowShip |
| `TfTalk.OrderPiratePartnerLand` | 3201 | 1 | OrderLanding |
| `TfTalk.OrderPiratePartnerJump` | 3236 | 1 | OrderJump |
| `TfTalk.GivePiratePartnerGift` | 3300 | 3 | SetMoney x2, ChangeRelationToRanger |
| `TfTalk.ShipDismissAct` | 3351 | 3 | OrderNone, ChangeRelationToRanger, EngageEnemyShip |
| `TfTalk.RunDominatorProgram` | 3377 | 6 | DetectAttackingPlayer x2, ProgramCounts[ProgramIndex], DropItemsForDominatorProgram, OrderNone, ClearWeaponTargets |
| `TfTalk.RunInjectedAnswer` | 3535 | 4 | PublishCurrentShip, SetDword, CallDialogByVariable, CallDialogMessage |
| `TfTalk.StartScriptMessage` | 3558 | 1 | CallDialogMessage |
| `TfTalk.AcceptMilitaryHullRepair` | 3682 | 3 | ConsumeAvailableNodes, AddCombatStatusStrength, RefreshDerivedStats |
| `TfTalk.AcceptMilitaryEquipmentRepair` | 3763 | 4 | ConsumeAvailableNodes, ConditionPercent, BrokenFlag, RefreshDerivedStats |
| `TfTalk.SellAllMilitaryRemains` | 3878 | 1 | SetMoney |
| `TfTalk.SellIndividualMilitaryRemains` | 3902 | 1 | SetMoney |
| `TfTalk.AcceptMilitaryBuff` | 3959 | 3 | ConsumeAvailableNodes, AddCombatStatusStrength, RefreshDerivedStats |
| `TfTalk.DiscussOldHull` | 4001 | 1 | ChangeRelationToRanger |
| `TfTalk.RunScriptRestartAnswer` | 4041 | 1 | ExecuteDialogAnswer |

### quests/fPlanetQuest.pas

| Routine | Line | Writes | Operations |
|---|---|---|---|
| `TfPlanetQuest.OnOpen` | 1580 | 1 | ScriptItemsAct |
| `TfPlanetQuest.OnClose` | 1754 | 3 | ScriptItemsAct, SetMoney, ProcessQuestTimersAndOutcomes |
| `TfPlanetQuest.CompleteQuestSuccess` | 2254 | 3 | TextQuestId, ChangeRelationToRanger, SetRelationLevelToRanger |
| `TfPlanetQuest.CompleteQuestFailure` | 2293 | 6 | SetRelationLevelToRanger x2, InPrison, PublishQuestStatus, TextQuestId, ArchiveQuest |
| `TfPlanetQuest.ExportMoneyToPlayer` | 2440 | 1 | SetMoney |
| `TfPlanetQuest.ExportExternalParameters` | 2481 | 1 | SetInt |
| `TfPlanetQuest.ImportExternalParameters` | 2508 | 1 | SetInt |
| `TTextQuestPlayerInterface.AdvanceDays` | 2641 | 2 | CalculatePlayerStarTurnAndWait, QueueGalaxyTurnCalculation |

### arcade/ab_MainForm.pas

| Routine | Line | Writes | Operations |
|---|---|---|---|
| `TfAB.OnOpen` | 662 | 40 | MaxHealth x5, Health x5, SlotData x5, PrimaryWeapon x5, MaxSpeed x4, TurnSpeed x4 |
| `TfAB.BattleKeyDown` | 971 | 1 | ApplyDamage |
| `TfAB.UpdateWeaponPanel` | 1491 | 2 | MicroModuleIndex x2 |
| `TfAB.ReportSurvivingShips` | 1852 | 4 | AddGalaxyEvent x2, AddTextData x2 |
| `TfAB.TimerTakt` | 3327 | 2 | PublishShipContext, CallDialogByVariable |
| `TfAB.FinishCampaignTransition` | 3528 | 5 | QueueGalaxyTurnCalculation x2, QueuePlayerStarTurnCalculation, ClearJumpGates, InHyperspace |
| `TfAB.BuildShipPathImages` | 4536 | 4 | ImageIndex x2, AddUnit, UserData |
| `TfAB.BeginBattleExit` | 4609 | 2 | HullPoints, InHyperspace |
| `TfAB.ShowItemInfo` | 4879 | 3 | RunActionCode x2, RunItemConfigActionCode |
| `TfAB.OpenShipEquipment` | 5024 | 1 | HullPoints |
| `TfAB.PickUpItem` | 5115 | 4 | ReleaseGraphObject, Item, Merge, RefreshDerivedStats |
