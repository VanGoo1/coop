# PlayerStar inventory (checklist `r-playerstar`)

Every reference to the global `PlayerStar` and to the `PlayerStarDayPrepared` flag in
`source/`, with what it becomes when several stars hold human players. Produced
2026-11-21 by `tools/coop/playerstar_inventory.py`; rerun it after the code moves.

## How the player's star differs today

There is no separate "detailed" simulation. Every star runs the same
`TStar.NextDay(RecordFilm)` (`aGalaxy.pas:12926`). The player's star differs in four ways:

1. **Movement resolution.** `TStar.RefreshMovementStepParameters` (`aGalaxy.pas:12085`)
   gives it `BaseMovementStepsPerTurn` = 200 steps per day; every other star gets 50.
   Ship paths there are resampled to 200 nodes (`TShip.Append*Path*`), and only there
   `AvoidShipPathCollisions` runs (`aGalaxy.pas:13692`).
2. **Film.** Only the player's star is run with `RecordFilm = True` and writes into the
   single global `PrimaryFilm` (531 references in 9 files: `aShip` 230, `aGalaxy` 204,
   `aScriptFun` 39, `aMissile` 32, `aPlanet` 10, ...).
3. **Day order.** `TThreadCalc` (`ThreadCalc.pas`) has three jobs:
   - `tcjGalaxy`: `Galaxy.NextDay` runs `Star.NextDay(False)` for every star except the
     player's (`aGalaxy.pas:2769`), then scripts and the rest of the galaxy;
   - `tcjPreparePlayerStar`: `PlayerStar.PrepareNextDay` (planets, news, presence) and sets
     `PlayerStarDayPrepared`;
   - `tcjPlayerStar`: `PlayerStar.NextDay(RecordFilm)`, `Galaxy.CompleteDay`,
     `TransferShipsInTransit`.
   The galaxy job for the next day starts while the film of the current day is still
   playing (`fStarMap.pas:7229`, `AdaptiveBeginCalcNextTurn`).
4. **Travel flags on the star.** `InterruptLongTravel`, `PlayerCombatOccurred` and
   `KeepFilmRunning` decide whether multi-day travel continues without asking the player.

## Summary

| Role | Refs | Becomes |
|---|---|---|
| `view` | 63 | the star the local player looks at: `GetPlayer.CurrentStar` on the client, no change in meaning |
| `pipeline` | 20 | the host runs `NextDay` once per star that holds a human (phase 2, `p2-turn`) |
| `switch` | 16 | "PlayerStar := GetPlayer.CurrentStar" after a jump: recompute the set of detailed stars in one place (`p2-jump`) |
| `detail` | 13 | `PlayerStar = Self` becomes `Star.IsDetailed` (any human present) |
| `travel` | 10 | the flags move from the star to each player, because two players in one star travel independently |
| `film` | 7 | script effects go into the film of the star where they happen |

Consequences for phase 2:
- Making N stars "detailed" is mostly the 13 `detail` places plus the 200-step
  resolution; the simulation itself does not change.
- `PrimaryFilm` becomes a film per star (`Star.Film`). Nearly all of its 531 uses sit
  inside `if RecordFilm` branches of `TStar.NextDay` and `TShip` methods, so they can
  use `CurrentStar.Film`. Two players in one star share one film, as planned.
- `Galaxy.NextDay` must skip every star with a human, and the host then runs each of
  them with film. The overlap of "compute next day while the film plays" can stay for the
  galaxy part, which does not depend on players' orders.
- The `view` group (fStarMap 40, fFilm 12 and others) is client-side and keeps working
  if `PlayerStar` there means "the local player's star".

## All references

### `detail`

| Place | Routine | Code |
|---|---|---|
| `game/aGalaxy.pas:5592` | `TStar.DropMinerals` | `if (PlayerStar = Self) and (CurrentStepIndex > SimulationStepCount - 20) then` |
| `game/aGalaxy.pas:13668` | `TStar.NextDay` | `if (Angle < 175.0) and ((OwnerShip.Speed >= 200) and (OwnerShip.CurrentStar = PlayerStar)) then` |
| `game/aGalaxy.pas:13692` | `TStar.NextDay` | `if PlayerStar = Self then` |
| `game/aGalaxy.pas:14281` | `TStar.NextDay` | `if (PlayerStar = Self) and (Count - 20 < PathStep) then` |
| `game/aGalaxy.pas:14362` | `TStar.NextDay` | `if (PlayerStar = Self) and (Count - 20 < PathStep) then` |
| `game/aShip.pas:11825` | `TShip.PrepareTurnMovement` | `if PlayerStar = CurrentStar then` |
| `game/aShip.pas:11956` | `TShip.PrepareTurnMovement` | `if PlayerStar = CurrentStar then` |
| `game/aShip.pas:12686` | `TShip.BuildOrderMovementPath` | `if (PlayerStar = CurrentStar) and (GetPlayer = Self) then` |
| `game/aShip.pas:12863` | `TShip.BuildOrderMovementPath` | `if (Angle < 175) and (Speed >= 200) and (PlayerStar = CurrentStar) then` |
| `game/aShip.pas:12901` | `TShip.AppendPathToWithTurnPadding` | `if (PlayerStar = CurrentStar)` |
| `game/aShip.pas:12932` | `TShip.AppendStarAvoidingPathWithTurnPadding` | `if (PlayerStar = CurrentStar)` |
| `game/aShip.pas:12972` | `TShip.AppendOrbitalPath` | `if (CurrentStar = PlayerStar) and (MovementPath.NodeCount < BaseMovementStepsPerTurn) then` |
| `game/aShip.pas:13193` | `TShip.AppendHyperspaceTransitionPath` | `if PlayerStar = CurrentStar then` |

### `pipeline`

| Place | Routine | Code |
|---|---|---|
| `game/aGalaxy.pas:774` | `<unit>` | `PlayerStar: TStar;` |
| `game/aGalaxy.pas:1420` | `TGalaxy.SaveToBuffer` | `Buffer.AddDWord(PlayerStar.Id);` |
| `game/aGalaxy.pas:1899` | `TGalaxy.LoadFromBuffer` | `PlayerStar := TStar(Buffer.GetUInt32);` |
| `game/aGalaxy.pas:1955` | `TGalaxy.LoadFromBuffer` | `PlayerStar := TObject(IdToStar(Cardinal(PlayerStar))) as TStar;` |
| `game/aGalaxy.pas:13175` | `TStar.NextDay` | `if not Globals.PlayerStarDayPrepared then` |
| `game/aGalaxy.pas:13185` | `TStar.NextDay` | `if not Globals.PlayerStarDayPrepared then` |
| `game/aGalaxy.pas:13189` | `TStar.NextDay` | `if not Globals.PlayerStarDayPrepared and (Galaxy.StasisModEnabled <> 1) then` |
| `game/aGalaxy.pas:13199` | `TStar.NextDay` | `if not Globals.PlayerStarDayPrepared then` |
| `game/aGalaxy.pas:15687` | `TStar.NextDay` | `if not Globals.PlayerStarDayPrepared and (Galaxy.StasisModEnabled <> 1) then` |
| `game/aNormalShip.pas:267` | `TNormalShip.NextDay` | `and PlayerStarDayPrepared` |
| `game/aSaveLoad.pas:298` | `SaveGameToFile` | `GameState.AddBoolean(PlayerStarDayPrepared);` |
| `game/aSaveLoad.pas:471` | `LoadGameFromFile` | `PlayerStarDayPrepared := Buffer.GetBoolean;` |
| `game/ThreadCalc.pas:113` | `ProcessPlayerStarTurn` | `if not PlayerStarDayPrepared then` |
| `game/ThreadCalc.pas:120` | `ProcessPlayerStarTurn` | `PlayerStar.NextDay(RecordFilm);` |
| `game/ThreadCalc.pas:127` | `ProcessPlayerStarTurn` | `PlayerStarDayPrepared := False;` |
| `game/ThreadCalc.pas:190` | `TThreadCalc.Execute` | `PlayerStarDayPrepared := True;` |
| `game/ThreadCalc.pas:193` | `TThreadCalc.Execute` | `PlayerStar.PrepareNextDay;` |
| `Globals.pas:336` | `<unit>` | `PlayerStarDayPrepared: Boolean = False;` |
| `screens/fStarMap.pas:1441` | `TfStarMap.EndTurnClicked` | `if not PlayerStarDayPrepared then` |
| `screens/fStarMap.pas:8814` | `TfStarMap.WaitForTurnOrTalk` | `if PlayerStarDayPrepared then` |

### `travel`

| Place | Routine | Code |
|---|---|---|
| `game/aGalaxy.pas:2902` | `TGalaxy.CompleteDay` | `PlayerStar.InterruptLongTravel := True;` |
| `game/aGalaxy.pas:6376` | `ShouldContinuePlayerTravel` | `if PlayerStar.KeepFilmRunning then` |
| `game/aGalaxy.pas:6397` | `ShouldContinuePlayerTravel` | `if PlayerAutomaticControl or ((PendingPlayerFollowTarget <> nil) and not PlayerStar.InterruptLongTravel) then` |
| `game/aGalaxy.pas:6402` | `ShouldContinuePlayerTravel` | `if not PlayerStar.PlayerCombatOccurred` |
| `game/aGalaxy.pas:6403` | `ShouldContinuePlayerTravel` | `and not PlayerStar.InterruptLongTravel` |
| `game/aGalaxy.pas:6427` | `EstimatePlayerTravelTurns` | `if PlayerStar.PlayerCombatOccurred or PlayerStar.InterruptLongTravel then` |
| `game/aRanger.pas:3326` | `TRanger.BuildMoneyExtortionResponse` | `PlayerStar.InterruptLongTravel := True;` |
| `game/aRanger.pas:3423` | `TRanger.BuildCargoExtortionResponse` | `PlayerStar.InterruptLongTravel := True;` |
| `game/aRanger.pas:3508` | `TRanger.BuildTrucePaymentResponse` | `PlayerStar.InterruptLongTravel := True;` |
| `game/aRanger.pas:3565` | `TRanger.BuildAttackRequestResponse` | `PlayerStar.InterruptLongTravel := True;` |

### `switch`

| Place | Routine | Code |
|---|---|---|
| `arcade/ab_MainForm.pas:3540` | `TfAB.FinishCampaignTransition` | `SavedStar := PlayerStar;` |
| `arcade/ab_MainForm.pas:3541` | `TfAB.FinishCampaignTransition` | `PlayerStar := GetPlayer.CurrentStar;` |
| `arcade/ab_MainForm.pas:3542` | `TfAB.FinishCampaignTransition` | `PlayerStar.RebuildShipMovementPaths;` |
| `game/aGalaxy.pas:1126` | `TGalaxy.Destroy` | `PlayerStar := nil;` |
| `game/aShip.pas:3240` | `TShip.TransferToStar` | `PlayerStar := Star;` |
| `screens/fGameSettings.pas:118` | `TThreadCreateNewGame.Execute` | `PlayerStarDayPrepared := True;` |
| `screens/fGameSettings.pas:263` | `TThreadCreateNewGame.Execute` | `PlayerStar := nil;` |
| `screens/fGameSettings.pas:448` | `TThreadCreateNewGame.Execute` | `PlayerStar := Planet.CurrentStar;` |
| `screens/fJump.pas:240` | `TfJump.AdvanceTravel` | `PreviousStar := PlayerStar;` |
| `screens/fJump.pas:241` | `TfJump.AdvanceTravel` | `PlayerStar := GetPlayer.CurrentStar;` |
| `screens/fJump.pas:242` | `TfJump.AdvanceTravel` | `PlayerStar.RebuildShipMovementPaths;` |
| `screens/fJump.pas:265` | `TfJump.AdvanceTravel` | `PreviousStar := PlayerStar;` |
| `screens/fJump.pas:266` | `TfJump.AdvanceTravel` | `PlayerStar := GetPlayer.CurrentStar;` |
| `screens/fJump.pas:267` | `TfJump.AdvanceTravel` | `PlayerStar.RebuildShipMovementPaths;` |
| `script/aScriptFun.pas:13852` | `SF_ShipChangeStar` | `PlayerStar := GetPlayer.CurrentStar;` |
| `script/aScriptFun.pas:13853` | `SF_ShipChangeStar` | `PlayerStar.RefreshMovementStepParameters;` |

### `film`

| Place | Routine | Code |
|---|---|---|
| `script/aScriptFun.pas:13876` | `SF_FilmFlags` | `Star := PlayerStar;` |
| `script/aScriptFun.pas:13960` | `SF_ShowEffect` | `if (PlayerStar <> nil) and PlayerStar.RecordingTurnFilm then` |
| `script/aScriptFun.pas:14013` | `SF_ShowEffect` | `Step := PlayerStar.CurrentStepIndex;` |
| `script/aScriptFun.pas:14116` | `SF_ShowStaticEffect` | `if (PlayerStar <> nil) and PlayerStar.RecordingTurnFilm then` |
| `script/aScriptFun.pas:14121` | `SF_ShowStaticEffect` | `Step := PlayerStar.CurrentStepIndex;` |
| `script/aScriptFun.pas:14184` | `SF_FilmSound` | `if (PlayerStar = nil) or not PlayerStar.RecordingTurnFilm or (PrimaryFilm = nil) then` |
| `script/aScriptFun.pas:14211` | `SF_FilmSound` | `Step := PlayerStar.CurrentStepIndex;` |

### `view`

| Place | Routine | Code |
|---|---|---|
| `game/aGalaxy.pas:3852` | `TGalaxy.GenerateSpaceBackground` | `StarRadius := PlayerStar.MapDiameter div 2;` |
| `game/aGalaxy.pas:3854` | `TGalaxy.GenerateSpaceBackground` | `RadiusFraction := (PlayerStar.MapDiameter div 2 - MinRadius) / (MaxRadius - MinRadius);` |
| `game/aGalaxy.pas:3861` | `TGalaxy.GenerateSpaceBackground` | `NearDepth := RemapClamped(PlayerStar.MapDiameter div 2, MinRadius, MaxRadius, 5.1, 7.1);` |
| `game/aGalaxy.pas:3862` | `TGalaxy.GenerateSpaceBackground` | `FarDepth := RemapClamped(PlayerStar.MapDiameter div 2, MinRadius, MaxRadius, 7, 10);` |
| `game/aGalaxy.pas:3863` | `TGalaxy.GenerateSpaceBackground` | `DepthScale := RemapClamped(PlayerStar.MapDiameter div 2, MinRadius, MaxRadius, 1, 1.5);` |
| `game/aGalaxy.pas:3934` | `TGalaxy.GenerateSpaceBackground` | `J := Round(PlayerStar.MapDiameter * 0.8);` |
| `scene/fFilm.pas:392` | `TfFilm.CopyLiveVisualStateToFilm` | `Obj := CurrentFilm.FindObject(ClassSEtoName(PlayerStar.Graphic), PlayerStar.Graphic.GraphKey, PlayerStar.Id);` |
| `scene/fFilm.pas:394` | `TfFilm.CopyLiveVisualStateToFilm` | `(Obj.SceneObject as TStarSE).SetSequenceFrameIndex(TStarSE(PlayerStar.Graphic).GetSequenceFrameIndex);` |
| `scene/fFilm.pas:395` | `TfFilm.CopyLiveVisualStateToFilm` | `Count := PlayerStar.Planets.Count;` |
| `scene/fFilm.pas:398` | `TfFilm.CopyLiveVisualStateToFilm` | `Planet := PlayerStar.Planets[Index];` |
| `scene/fFilm.pas:419` | `TfFilm.CopyLiveVisualStateToFilm` | `Count := PlayerStar.Asteroids.Count;` |
| `scene/fFilm.pas:422` | `TfFilm.CopyLiveVisualStateToFilm` | `Asteroid := PlayerStar.Asteroids[Index];` |
| `scene/fFilm.pas:437` | `TfFilm.CopyFilmVisualStateToLive` | `Obj := CurrentFilm.FindObject(ClassSEtoName(PlayerStar.Graphic), PlayerStar.Graphic.GraphKey, PlayerStar.Id);` |
| `scene/fFilm.pas:439` | `TfFilm.CopyFilmVisualStateToLive` | `TStarSE(PlayerStar.Graphic).SetSequenceFrameIndex((Obj.SceneObject as TStarSE).GetSequenceFrameIndex);` |
| `scene/fFilm.pas:440` | `TfFilm.CopyFilmVisualStateToLive` | `Count := PlayerStar.Planets.Count;` |
| `scene/fFilm.pas:443` | `TfFilm.CopyFilmVisualStateToLive` | `Planet := PlayerStar.Planets[Index];` |
| `scene/fFilm.pas:464` | `TfFilm.CopyFilmVisualStateToLive` | `Count := PlayerStar.Asteroids.Count;` |
| `scene/fFilm.pas:467` | `TfFilm.CopyFilmVisualStateToLive` | `Asteroid := PlayerStar.Asteroids[Index];` |
| `screens/fCfgSettings.pas:2083` | `TfCfgSettings.ApplyClicked` | `Galaxy.GenerateSpaceBackground(PlayerStar.BackgroundImage);` |
| `screens/fHangar.pas:536` | `TfHangar.TryTakeOff` | `PlayerStar.RefreshSpaceObjectPositions;` |
| `screens/fLoad.pas:136` | `QueueSpaceLoadingAssets` | `PlayerStar.QueueSpaceImageLoads(PendingLoads, Owner);` |
| `screens/fLoad.pas:152` | `QueueSpaceLoadingAssets` | `GlobalCache.QueueNamedLoadIfMissing(PendingLoads, 'GAI', PlayerStar.GetBackgroundImagePath(I));` |
| `screens/fLoad.pas:161` | `QueueHyperspaceLoadingAssets` | `PlayerStar.QueueHyperspaceShipImageLoads(PendingLoads, Owner);` |
| `screens/fPanelRuins.pas:217` | `TfPanelRuins.TakeOffForStationTravel` | `PlayerStar.RefreshSpaceObjectPositions;` |
| `screens/fPlanetNO.pas:336` | `TfPlanetNO.TakeoffClicked` | `PlayerStar.RefreshSpaceObjectPositions;` |
| `screens/fStarMap.pas:842` | `TfStarMap.OnOpen` | `PlayerStar.RefreshSpaceObjectPositions;` |
| `screens/fStarMap.pas:894` | `TfStarMap.OnOpen` | `PlayerStar.RefreshSpaceObjectPositions;` |
| `screens/fStarMap.pas:935` | `TfStarMap.OnOpen` | `PlayerStar.OpenSpaceScene(MapControls, GetByName('MapPanel'), Self);` |
| `screens/fStarMap.pas:937` | `TfStarMap.OnOpen` | `PlayerStar.RefreshSpaceObjectPositions;` |
| `screens/fStarMap.pas:941` | `TfStarMap.OnOpen` | `PlayerStar.GenerationSeed,` |
| `screens/fStarMap.pas:942` | `TfStarMap.OnOpen` | `PlayerStar.BackgroundImage` |
| `screens/fStarMap.pas:1002` | `TfStarMap.OnOpen` | `PlayerStar.RefreshMovementStepParameters;` |
| `screens/fStarMap.pas:1048` | `TfStarMap.TouchItemSelectionValid` | `and (PlayerStar <> nil)` |
| `screens/fStarMap.pas:1049` | `TfStarMap.TouchItemSelectionValid` | `and (PlayerStar = TouchItemStar)` |
| `screens/fStarMap.pas:1051` | `TfStarMap.TouchItemSelectionValid` | `and (PlayerStar.Items.IndexOf(TouchItem) >= 0)` |
| `screens/fStarMap.pas:1252` | `TfStarMap.BuildSpaceBackground` | `Radius := Round(PlayerStar.ComputeMapDiameter div 2);` |
| `screens/fStarMap.pas:1253` | `TfStarMap.BuildSpaceBackground` | `Diameter := PlayerStar.ComputeMapDiameter;` |
| `screens/fStarMap.pas:1296` | `TfStarMap.BuildSpaceBackground` | `System.RandSeed := PlayerStar.GenerationSeed;` |
| `screens/fStarMap.pas:2409` | `TfStarMap.FindObjectAtCursor` | `Count := PlayerStar.Missiles.Count;` |
| `screens/fStarMap.pas:2412` | `TfStarMap.FindObjectAtCursor` | `Missile := PlayerStar.Missiles[Index];` |
| `screens/fStarMap.pas:2423` | `TfStarMap.FindObjectAtCursor` | `Count := PlayerStar.Ships.Count;` |
| `screens/fStarMap.pas:2426` | `TfStarMap.FindObjectAtCursor` | `Ship := PlayerStar.Ships[Index];` |
| `screens/fStarMap.pas:2435` | `TfStarMap.FindObjectAtCursor` | `Count := PlayerStar.Items.Count;` |
| `screens/fStarMap.pas:2438` | `TfStarMap.FindObjectAtCursor` | `Item := PlayerStar.Items[Index];` |
| `screens/fStarMap.pas:2448` | `TfStarMap.FindObjectAtCursor` | `Count := PlayerStar.Ships.Count;` |
| `screens/fStarMap.pas:2451` | `TfStarMap.FindObjectAtCursor` | `Ship := PlayerStar.Ships[Index];` |
| `screens/fStarMap.pas:2460` | `TfStarMap.FindObjectAtCursor` | `Count := PlayerStar.Asteroids.Count;` |
| `screens/fStarMap.pas:2463` | `TfStarMap.FindObjectAtCursor` | `Asteroid := PlayerStar.Asteroids[Index];` |
| `screens/fStarMap.pas:2473` | `TfStarMap.FindObjectAtCursor` | `Count := PlayerStar.Planets.Count;` |
| `screens/fStarMap.pas:2476` | `TfStarMap.FindObjectAtCursor` | `Planet := PlayerStar.Planets[Index];` |
| `screens/fStarMap.pas:2497` | `TfStarMap.FindObjectAtCursor` | `if Point.X * Point.X + Point.Y * Point.Y < Sqr(PlayerStar.Radius) then` |
| `screens/fStarMap.pas:2500` | `TfStarMap.FindObjectAtCursor` | `Classes.Point(Round(PlayerStar.Graphic.Position.X) - GetMapCenter.X, Round(PlayerStar.Graphic.Position.Y) - Ge` |
| `screens/fStarMap.pas:2502` | `TfStarMap.FindObjectAtCursor` | `Result := PlayerStar;` |
| `screens/fStarMap.pas:2508` | `TfStarMap.FindObjectAtCursor` | `if ((Hole.Star1 = PlayerStar) or (Hole.Star2 = PlayerStar)) and (Hole.Graphic <> nil) then` |
| `screens/fStarMap.pas:3159` | `TfStarMap.MapLeftButtonDown` | `TouchItemStar := PlayerStar;` |
| `screens/fStarMap.pas:3198` | `TfStarMap.MapLeftButtonDown` | `if THole(CursorObject).Star1 = PlayerStar then` |
| `screens/fStarMap.pas:4474` | `TfStarMap.ShowObjectInfo` | `TScriptItem(ItemObject.ScriptItem).RunActionCode(satOnShowingItemInfo, nil, PlayerStar, nil, 0);` |
| `screens/fStarMap.pas:4476` | `TfStarMap.ShowObjectInfo` | `RunItemConfigActionCode(ItemObject, satOnShowingItemInfo, nil, PlayerStar, nil, 0);` |
| `screens/fStarMap.pas:4770` | `TfStarMap.ShowObjectInfo` | `TScriptItem(ItemObject.ScriptItem).RunActionCode(satOnShowingItemInfo, nil, PlayerStar, nil, 0);` |
| `screens/fStarMap.pas:4772` | `TfStarMap.ShowObjectInfo` | `RunItemConfigActionCode(ItemObject, satOnShowingItemInfo, nil, PlayerStar, nil, 0);` |
| `screens/fStarMap.pas:5724` | `TfStarMap.CenterOnDominator` | `for Index := 0 to PlayerStar.Ships.Count - 1 do` |
| `screens/fStarMap.pas:5726` | `TfStarMap.CenterOnDominator` | `Ship := PlayerStar.Ships[Index];` |
| `screens/fStarMap.pas:6426` | `TfStarMap.UpdateActionCursor` | `if THole(Obj).Star1 = PlayerStar then` |
