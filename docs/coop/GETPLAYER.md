# GetPlayer inventory (checklist `r-getplayer`)

Every `GetPlayer` reference in `aShip`, `aGalaxy`, `aRanger` and `aNormalShip`, sorted by
what it has to become when the galaxy holds several human rangers. Produced 2026-11-21 by
`tools/coop/getplayer_inventory.py` (automatic first pass plus a manual role for every
routine that is not a plain identity check). Full per-reference list:
[getplayer-inventory.csv](getplayer-inventory.csv). Line numbers are for the commit this
file was written on; rerun the script after the code moves.

## Summary

1032 references (the decompilation count was ~920 lines; the port has 916 lines with
1032 tokens).

| Group | Role | Refs | What to do |
|---|---|---|---|
| 1. "is it the player?" -> "is it a human?" | `identity` | 382 | `GetPlayer = X` becomes `IsHumanPlayer(X)` |
| | `follow` | 146 | `GetPlayer.Y` right after such a check becomes `TPlayer(X).Y` |
| 2. "reacts to the player" -> "for each / for which human" | `each` | 289 | loop over all humans, or aggregate (best rating, max strength) |
| | `param` | 87 | the code needs to know which human (speaker, viewer, quest taker): pass it in |
| | `global` | 51 | one-per-game state: save format, turn control, the detailed star, seeds |
| 3. UI, stays local | `ui` | 77 | achievements, film camera, radar, storage bubbles, scene |

Group 1 is mechanical. Group 2 is where phase 1 spends its time.

Outside these four files, the other logic units (`aPlanet` 76, `aPirate` 65, `aPlayer` 56,
`aTransport` 44, `aKling` 35, `aSaveLoad` 34, `aWarrior` 33, `aRuins` 33, `aItem` 20,
`aTranclucator` 15 and a few small ones) hold 434 more references. The automatic pass
puts 82 of them in identity and 343 in "world"; they are not reviewed by hand yet, and
judging by the four files about half of the "world" ones will turn out to be `follow`.
Scripts (`aScriptFun` 315, `aScript` 21) are phase 6. UI screens (`fRuinsTalk`, `fTalk`,
`fStarMap`, `fShip2`, ...) keep `GetPlayer` as "the local player".

## Group 2 in detail

### `each`: the world reacts to every human

| File | Routine | Refs |
|---|---|---|
| `aGalaxy` | `TGalaxy.ProcessBankDebtAndDeposits` | 31 |
| `aGalaxy` | `TStar.NextDay` | 31 |
| `aGalaxy` | `TGalaxy.CompleteDay` | 16 |
| `aRanger` | `TRanger.SimulateUnseenProgression` | 15 |
| `aGalaxy` | `TGalaxy.NextDay` | 13 |
| `aGalaxy` | `TGalaxy.ProcessPlayerSatelliteExploration` | 9 |
| `aGalaxy` | `TGalaxy.ProcessRangerCenterNewYearEvent` | 9 |
| `aRanger` | `TRanger.AssignWeaponTargetsInStar` | 7 |
| `aRanger` | `TRanger.SelectEnemyShipInStar` | 7 |
| `aShip` | `TShip.ApplyDamage` | 7 |
| `aGalaxy` | `TGalaxy.TryAwardDepositPrize` | 6 |
| `aNormalShip` | `ProcessSystemLiberationRewards` | 6 |
| `aNormalShip` | `TNormalShip.NextDay` | 6 |
| `aShip` | `TShip.NotifyFearCargoDrop` | 6 |
| `aShip` | `TShip.NotifyPartnerBreak` | 6 |
| `aShip` | `TShip.NotifyPartnerRebellion` | 6 |
| `aShip` | `TShip.NotifyPartnershipExpired` | 6 |
| `aShip` | `TShip.NotifyPiratePartnerRatingBreak` | 6 |
| `aShip` | `TShip.NotifyPiratePartnerRebellion` | 6 |
| `aShip` | `TShip.NotifyPiratePartnerRelationBreak` | 6 |
| `aShip` | `TShip.NotifyPiratePartnershipExpired` | 6 |
| `aShip` | `TShip.Destroy` | 5 |
| `aShip` | `TShip.NotifyAttackRequest` | 5 |
| `aShip` | `TShip.NotifyCargoDemand` | 5 |
| `aShip` | `TShip.NotifyMoneyDemand` | 5 |
| `aShip` | `TShip.NotifyPartnershipOffer` | 5 |
| `aShip` | `TShip.NotifyTruceOffer` | 5 |
| `aGalaxy` | `TStar.HandleObjectLeavingStar` | 4 |
| `aGalaxy` | `TStar.UpdateControlFaction` | 4 |
| `aShip` | `TShip.ApplyExplosionDamage` | 4 |
| `aShip` | `TShip.ApplyStarHeatDamage` | 4 |
| `aGalaxy` | `TGalaxy.ProcessCoalitionDefeat` | 3 |
| `aShip` | `TShip.GetCaptainPortraitResourceBase` | 3 |
| `aShip` | `TShip.TryRelocateUnseenShip` | 3 |
| `aGalaxy` | `TGalaxy.CountExistingSatellites` | 2 |
| `aGalaxy` | `TGalaxy.IdToShip` | 2 |
| `aGalaxy` | `TGalaxy.TryCreateLiberationGroup` | 2 |
| `aRanger` | `TRanger.NextDayLogic` | 2 |
| `aRanger` | `TRanger.ProcessPrisonAndHostileCheck/Imprison` | 2 |
| `aShip` | `TShip.GenerateExtraWeapon` | 2 |
| `aShip` | `TShip.ImproveRandomEquipment` | 2 |
| `aShip` | `TShip.TryExtortShip` | 2 |
| `aGalaxy` | `TGalaxy.AssignTextQuestsToPlanets` | 1 |
| `aGalaxy` | `TGalaxy.ReplenishStationType` | 1 |
| `aGalaxy` | `TStar.GetControlPresence` | 1 |
| `aRanger` | `TRanger.TryOfferRansomToPursuer` | 1 |
| `aRanger` | `TRanger.TryRecruitWingman` | 1 |
| `aShip` | `TShip.ApplyAsteroidImpactDamage` | 1 |
| `aShip` | `TShip.DropRandomValuableItemsOnDestruction/SelectValuableItem` | 1 |

Recurring shapes:
- **Notifications in radar range** (`TShip.Notify*`, 11 routines, ~65 refs): "if the
  player is in this star, in normal space and within radar range, show the message". One
  helper "humans who can see this" replaces all of them.
- **Destruction quests** (`ApplyDamage`, `Apply*Damage`, `TStar.NextDay`):
  `GetPlayer.ProcessShipDestructionQuests(Ship)` must run for every human.
- **Per-player daily bookkeeping** (`ProcessBankDebtAndDeposits`, `TryAwardDepositPrize`,
  `ProcessRangerCenterNewYearEvent`, `ProcessPlayerSatelliteExploration`): loop over humans.
- **AI scaled to the player** (`SimulateUnseenProgression`, `ImproveRandomEquipment`,
  `GenerateExtraWeapon`, `TryCreateLiberationGroup`, `NextDayLogic`): needs a design
  decision per case: the best human, the average, or the sum.
- **"Not in the player's star"** (`TryRelocateUnseenShip`, `ReplenishStationType`,
  `HandleObjectLeavingStar`): becomes "not in any human's star".

### `param`: which human

| File | Routine | Refs |
|---|---|---|
| `aNormalShip` | `TNormalShip.SelectSituationalMessage` | 43 |
| `aRanger` | `TRanger.GenerateQuestOffer` | 13 |
| `aShip` | `TShip.GetGreetingText` | 11 |
| `aShip` | `TShip.SelectTreasureMapPlanet` | 5 |
| `aGalaxy` | `TStar.ProcessPlayerAsteroidKill` | 4 |
| `aShip` | `TShip.GetSpaceInfoText` | 3 |
| `aShip` | `TShip.OpenPlayerConversation` | 3 |
| `aShip` | `TShip.IsPlayerChameleonEffectiveAgainstSelf` | 2 |
| `aShip` | `TShip.LookupVisibleTalkText` | 2 |
| `aShip` | `TShip.ShowMessageToPlayer` | 1 |

`SelectSituationalMessage` alone has 43: the condition table of ship chatter compares the
ship with "the player" (race, rating, goods, prices, relations). `GetGreetingText`,
`GenerateQuestOffer`, `GetSpaceInfoText`, `OpenPlayerConversation` and
`LookupVisibleTalkText` are the same idea. Most are called from a UI action, so on the
client "the local player" is correct; on the host they need the player as a parameter.

### `global`: one per game

| File | Routine | Refs |
|---|---|---|
| `aGalaxy` | `EstimatePlayerTravelTurns` | 18 |
| `aGalaxy` | `ShouldContinuePlayerTravel` | 12 |
| `aGalaxy` | `TGalaxy.LoadFromBuffer` | 6 |
| `aGalaxy` | `TGalaxy.ApplyEditableState` | 4 |
| `aGalaxy` | `TGalaxy.SaveToBuffer` | 3 |
| `aGalaxy` | `TGalaxy.AssignSpecialStationService` | 2 |
| `aGalaxy` | `TStar.PrepareNextDay` | 2 |
| `aGalaxy` | `TStar.RefreshMovementStepParameters` | 2 |
| `aGalaxy` | `TGalaxy.InitializeConstellationDistanceTiers` | 1 |
| `aGalaxy` | `TGalaxy.SaveEditableState` | 1 |

Save and load belong to `p1-save`; `ShouldContinuePlayerTravel` and
`EstimatePlayerTravelTurns` are turn control (phase 4); `PrepareNextDay` and
`RefreshMovementStepParameters` are the detailed star (phase 2);
`AssignSpecialStationService` and `InitializeConstellationDistanceTiers` only need one
fixed player (the host's).

## Group 1 routines with the most references

| File | Routine | Refs |
|---|---|---|
| `aNormalShip` | `TNormalShip.ProcessShipKill` | 18 |
| `aShip` | `TShip.PrepareTurnMovement` | 12 |
| `aShip` | `TShip.GainExperience` | 10 |
| `aShip` | `TShip.AddGoodsToPlayerStorage` | 9 |
| `aRanger` | `TRanger.BuildMoneyExtortionResponse/AcceptMoneyDemand` | 8 |
| `aShip` | `TShip.MergeItemIntoPlayerStorage` | 8 |
| `aShip` | `TShip.ScriptItemsAct` | 6 |
| `aRanger` | `TRanger.BuildTrucePaymentResponse/AcceptTrucePayment` | 4 |
| `aShip` | `TShip.AddItemToPlayerStorage` | 4 |
| `aShip` | `TShip.RetrieveStoredItems` | 4 |
| `aNormalShip` | `TNormalShip.CollectLiberationRewards` | 3 |
| `aRanger` | `TRanger.GrantPlanetQuestReward` | 3 |
| `aRanger` | `TRanger.TryTurnInQuest` | 3 |
| `aShip` | `TShip.AppendPathToWithTurnPadding` | 3 |
| `aShip` | `TShip.AppendStarAvoidingPathWithTurnPadding` | 3 |

## Where a player's death is handled (for the rescue capsule)

- `PlayerDeath` events: `aShip.pas:4565` (beam), `:4624` (missile), `:5354`
  (interceptor), `:5432` (asteroid), `:5518` (explosion), `:5573` (star heat),
  `aGalaxy.pas:15504` (the station the player is docked at is destroyed).
- Removal: `TStar.NextDay`, `aGalaxy.pas:15568-15576`. For the player the day thread
  waits in a `Sleep` loop until the score screen is dismissed, then `Ships.Delete` and
  `Ship.Free`. `TShip.Destroy` (`aShip.pas:1042`) and `TRanger.Destroy` (`aRanger.pas:285`)
  call `SetPlayer(nil)`. For the capsule, a destroyed human must skip this removal and
  become a capsule instead, and the host thread must never wait for a UI screen.

## Estimate for phase 1

- Group 1, 528 refs in ~180 routines: mechanical, 3-4 days including the other units.
- `each` + `param`, 376 refs in ~60 routines plus the unreviewed half of the other units:
  every routine needs a decision, ~3 weeks.
- `global`: counted in `p1-save` (about a week) and in phases 2 and 4.
- Testing hot-seat with two players: about a week.

Total about 5-6 weeks: the upper half of the plan's 3-6 weeks. The capsule is extra and
belongs with phase 5.

## Progress

- 2026-11-21, group 1 first pass: `tools/coop/getplayer_convert.py` rewrote 117 `if`
  statements (173 references) to `IsHumanPlayer(X)` / `TPlayer(X).Y`; method, skip rules
  and the single-player equivalence check are in RESEARCH.md section 4. In the four files
  `GetPlayer` went from 1032 to 942 references (the per-player globals moved into `TPlayer`
  added some `GetPlayer.X`); `IsHumanPlayer` now appears 118 times.
- What blocks most of the rest of group 1: the player branch shows something to the
  player (camera anchors, galaxy events, message bubbles, achievements, score screen).
  Those need a recipient: per-player messages and events (`p1-separate`) come first,
  then the same tool can take them.
- 2026-11-21, second pass after per-player bubbles and events: 19 more statements, 21
  bubble/event calls now addressed to X. In the four files `GetPlayer` is at 909
  references, `IsHumanPlayer` at 137. Still "shows to the player": 134, mostly the film
  camera (23, PlayerStar work), achievements (27, stay local to the machine), score screen
  (8) and talk/screen state; they are not messages and need their own decision.
- 2026-11-22, `each` group, combat (RESEARCH.md section 4, "combat `each` group"): target
  choice, chameleon and camouflage, truce, pirate rules, junk, boss day logic, `ApplyDamage`
  and the destruction quests now hold for every human. `GetPlayer` in the four files: 866
  (`aShip` 362, `aGalaxy` 304, `aRanger` 114, `aNormalShip` 86); outside them `aPirate`
  65 -> 45, `aKling` 35 -> 14, `aWarrior` 33 -> 12, `aTransport` 44 -> 33. Next in `each`:
  the `Notify*` radar messages (one "humans who can see this" helper), the daily bookkeeping
  (`ProcessBankDebtAndDeposits`, `CompleteDay`, `TStar.NextDay`) and "not in the player's
  star".
- 2026-11-22, `each` group, radio messages and daily bookkeeping (RESEARCH.md section 4):
  the 11 `Notify*` routines and `NotifyCompanionDeath`, the bank, deposit prize, New Year
  micromodule, satellite exploration and count, `CompleteDay`, the per-human parts of
  `TGalaxy.NextDay` and `ProcessCoalitionDefeat` now hold for every human. `GetPlayer` in the
  four files: 680 (`aShip` 255, `aGalaxy` 225, `aRanger` 114, `aNormalShip` 86). Next in
  `each`: `TStar.NextDay` (31), `TRanger.SimulateUnseenProgression` and the other AI scaled
  to the player (needs a decision: best, average or sum of the humans), "not in the player's
  star"; then the `param` group.
- 2026-11-22, AI kept up with the best human per axis and the Dominators' early grace for
  every human (decision in DECISIONS.md). Four files: 662 (`aShip` 251, `aGalaxy` 223, `aRanger`
  102, `aNormalShip` 86); `aPirate` 38, `aKling` 5, `aWarrior` 8, `aTransport` 29. Next:
  `TStar.NextDay`, "not in the player's star", then `param`.
- 2026-11-22, `TStar.NextDay` and the liberation rewards. Four files: 605 (`aShip` 250, `aGalaxy` 182, `aRanger` 102, `aNormalShip` 71). Next: "not in the
  player's star" outside `NextDay` (`TryRelocateUnseenShip`, `ReplenishStationType`,
  `HandleObjectLeavingStar`), then `param`.
- 2026-11-22, "not in the player's star", `param` and the final pass of `p1-logic` (details
  and what is left on the active human in RESEARCH.md section 4, "p1-logic, the rest of the
  four files"). Four files: 440 (`aShip` 199, `aGalaxy` 165, `aRanger` 67, `aNormalShip` 9);
  `IsHumanPlayer` 217. By role: identity 154, follow 89, each 69, param 5, global 62, ui 61.
  The final pass went through every `if` the converter skips (212: 110 "shows to the
  player", the rest by shape) and converted the logic among them; what remains is the active
  human on purpose (talk screens, extortion talks, film, camera, sounds, achievements, death,
  save/load, turn control, the debug simulation mode). References outside an `if` (`follow`,
  `TPlayer` fields) were not reviewed one by one. The converter has no real match left (one
  false positive in `TGalaxy.SaveHumanPlayers`).
  Next outside `p1-logic`: the 281 references in the other logic units (`aRuins`
  `RuinsProxy` first), the extortion talks with a remote UI, the death of a human (phase 5).
