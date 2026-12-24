unit ThreadCalc;

{$I GameOptions.inc}

interface

uses
  GameEvents,
  EC_Thread;

type

  TThreadCalc = class;

  {$Z4}
  TTurnCalculationJob = (tcjGalaxy = 1, tcjPlayerStar = 2, tcjPreparePlayerStar = 3);

  {$Z4}
  TTurnCalculationPhase = (
      tcpIdle = 0,
      tcpGalaxyRunning = 1,
      tcpGalaxyFinished = 2,
      tcpPlayerStarRunning = 3,
      tcpPlayerStarFinished = 4,
      tcpPlayerStarPreparationRunning = 5,
      tcpPlayerStarPrepared = 6,
      tcpNotStarted = 4294967295
  );

  TThreadCalc = class(TThreadEC)
    Job: TTurnCalculationJob;
    procedure Execute; override;
  end;

var

  AdaptiveBeginCalcNextTurn: Single = 0.5;

  LastGalaxyTurnDuration: Integer;

  // Co-op (checklists p2-timing, p2-bench): how long the last jobs took, in ms. The
  // player-star half runs every detailed star: the active human's and the other humans'
  // (CoopOtherStarCount of them, Galaxy.RunDeferredHumanStars).
  LastPlayerStarTurnDuration: Integer;
  CoopGalaxyHalfMs, CoopPlayerStarJobMs, CoopOwnStarMs, CoopOtherStarsMs, CoopPreparationMs: Double;
  CoopOtherStarCount: Integer;

procedure StartGalaxyTurnCalculation;

// Co-op network host (checklist p3-orders): called on the UI thread before every day of the
// player star starts, to wait for the network clients' orders and apply them (CoopSession).
var
  CoopBeforePlayerStarTurn: procedure = nil;

procedure StartPlayerStarTurnCalculation;

procedure StartPlayerStarPreparation;

function IsTurnCalculationRunning: Boolean;

procedure WaitForTurnCalculation;

procedure ProcessPlayerStarTurn;

implementation

uses
  aCalc,
  Types,
  GameSystem,
  GameDiagnostics,
  SysUtils,
  Math,
  Globals,
  GlobalsV,
  GR_Main,
  aGalaxy,
  aPlayer,
  aShip,
  aGalaxyStruct;

procedure StartGalaxyTurnCalculation;
begin
  TurnCalculationThread.Job := tcjGalaxy;
  TurnCalculationThread.Start;
end;

procedure StartPlayerStarTurnCalculation;
begin
  if Assigned(CoopBeforePlayerStarTurn) then
    CoopBeforePlayerStarTurn;
  TurnCalculationThread.Job := tcjPlayerStar;
  TurnCalculationThread.Start;
end;

procedure StartPlayerStarPreparation;
begin
  TurnCalculationThread.Job := tcjPreparePlayerStar;
  TurnCalculationThread.Start;
end;

function IsTurnCalculationRunning: Boolean;
begin
  if TurnCalculationThread = nil then
    Result := False
  else
    Result := TurnCalculationThread.IsRunning;
end;

procedure WaitForTurnCalculation;
begin
  // Screen close handlers can wait before the top-level shutdown runs. Once
  // the UI loop is exiting, release any conversation the worker is waiting on.
  if ExitScreenLoop then
    TurnCalculationThread.RequestStop;
  if TurnCalculationThread.IsRunning then
    TurnCalculationThread.WaitForIdle(INFINITE);
end;

procedure ProcessPlayerStarTurn;
var
  RecordFilm: Boolean;
  Stage: Integer;
  Started, OwnDone: Double;
  Viewer: TObject;
begin
  Stage := 0;
  try
    // A server may have prepared the day with the last film still in it (CoopSession.PrepareStarsAtRest).
    if not PlayerStarDayPrepared or CoopServerMode then
      PrimaryFilm.Clear;
    Stage := 1;
    RecordFilm := IsHumanFilmed(GetPlayer);
    Galaxy.NoteHyperspaceEntries(True);
    Started := GamePreciseMs;
    // Co-op (checklist p4-film): a player on a planet or a station is not filmed, but another
    // human of its star in space gets the day as a film of the star's own, as a deferred star
    // does.
    Viewer := nil;
    if not RecordFilm then
      Viewer := Galaxy.FilmedOtherHuman(PlayerStar);
    if not RecordFilm and (Viewer = nil) then
      RecordFilm := IsHumanWatchingAhead(GetPlayer);
    if Viewer <> nil then
      Galaxy.RecordStarDayFilm(PlayerStar, Viewer)
    else
      PlayerStar.NextDay(RecordFilm);
    OwnDone := GamePreciseMs;
    CoopOtherStarCount := Galaxy.DeferredHumanStars.Count;
    if Galaxy.DeferredHumanStars.IndexOf(PlayerStar) >= 0 then
      Dec(CoopOtherStarCount);
    // Co-op: the stars of the other humans, now that their orders are in.
    Galaxy.RunDeferredHumanStars(PlayerStar);
    CoopOwnStarMs := OwnDone - Started;
    CoopOtherStarsMs := GamePreciseMs - OwnDone;
    Galaxy.NoteHyperspaceEntries(False);
    // The day is computed: a new hot-seat round starts with the active player.
    Galaxy.HotSeatPassed := 0;
    Galaxy.PayTimeDebts;
    Stage := 2;
    if Galaxy.StasisModEnabled <> 1 then
      Galaxy.CompleteDay(RecordFilm);
    Stage := 3;
    Galaxy.TransferShipsInTransit;
    Stage := 4;
    PlayerStarDayPrepared := False;
  except
    on E: Exception do
    begin
      AddGameExceptionContext(E, 'Player-star turn; stage=' + IntToStr(Stage));
      raise;
    end;
  end;
end;

procedure TThreadCalc.Execute;
var
  StartTick, EndTick: Cardinal;
  FrameMs, Cost: Integer;
  FailureContext: string;
  Started: Double;
begin
  try
    if IsStopRequested then
      Exit;
    // $133F and $FCFF selects nearest rounding, single x87 precision and masked exceptions.
    // Fixed-precision CPUs retain their native precision through FPC.
    ClearExceptions(False);
    SetExceptionMask([exInvalidOp, exDenormalized, exZeroDivide, exOverflow, exUnderflow, exPrecision]);
    SetRoundMode(rmNearest);
    SetPrecisionMode(pmSingle);
    if Job = tcjGalaxy then
    begin
      TurnCalculationPhase := tcpGalaxyRunning;
      if Galaxy.StasisModEnabled <> 1 then
      begin
        Started := GamePreciseMs;
        if (GetPlayer <> nil) and GetPlayer.InNormalSpace then
        begin
          StartTick := GameTickCount;
          Galaxy.NextDay;
          EndTick := GameTickCount;
          LastGalaxyTurnDuration := EndTick - StartTick;
          if FilmSpeed = 0 then
            FrameMs := 16
          else if FilmSpeed = 1 then
            FrameMs := 12
          else
            FrameMs := 8;
          // AdaptiveBeginCalcNextTurn is the point of the film (TfStarMap.UpdateTurnCalculation)
          // where a day that goes on by itself queues the next player-star half, which must be
          // over when the film ends. The original reserves the galaxy half's time for it. Co-op:
          // that half runs every detailed star, so it reserves the longer of the two.
          Cost := LastGalaxyTurnDuration;
          if Galaxy.HumanPlayers.Count > 1 then
            Cost := Max(Cost, LastPlayerStarTurnDuration);
          AdaptiveBeginCalcNextTurn :=
              Math.Min(
                  0.9,
                  (AdaptiveBeginCalcNextTurn + 1 - Math.Min(1, (Cost + 100) / (BaseMovementStepsPerTurn * FrameMs))) / 2
              );
        end
        else
          Galaxy.NextDay;
        Galaxy.TransferShipsInTransit;
        CoopGalaxyHalfMs := GamePreciseMs - Started;
      end;
      TurnCalculationPhase := tcpGalaxyFinished;
    end
    else if Job = tcjPlayerStar then
    begin
      TurnCalculationPhase := tcpPlayerStarRunning;
      Started := GamePreciseMs;
      ProcessPlayerStarTurn;
      CoopPlayerStarJobMs := GamePreciseMs - Started;
      LastPlayerStarTurnDuration := Round(CoopPlayerStarJobMs);
      // Not for the warm-up days of a new game.
      if (Galaxy.HumanPlayers.Count > 1) and (Galaxy.CurrentTurn > GalaxyWarmupTurns) then
        LogGameMessage(gllInfo, 'timing', Format(
            'Day %d: player-star half %.1f ms (own star %.1f, %d other detailed stars %.1f); last galaxy half %.1f ms, last preparation %.1f ms; adaptive start %.2f',
            [Galaxy.CurrentTurn, CoopPlayerStarJobMs, CoopOwnStarMs, CoopOtherStarCount, CoopOtherStarsMs,
             CoopGalaxyHalfMs, CoopPreparationMs, AdaptiveBeginCalcNextTurn]));
      TurnCalculationPhase := tcpPlayerStarFinished;
    end
    else
    begin
      TurnCalculationPhase := tcpPlayerStarPreparationRunning;
      Started := GamePreciseMs;
      PlayerStarDayPrepared := True;
      PrimaryFilm.Clear;
      if Galaxy.StasisModEnabled <> 1 then
      begin
        PlayerStar.PrepareNextDay;
        if CoopServerMode and CoopStandingOrders then
          Galaxy.PrepareDeferredHumanStars;
      end;
      CoopPreparationMs := GamePreciseMs - Started;
      TurnCalculationPhase := tcpPlayerStarPrepared;
    end;
  except
    on E: Exception do
    begin
      FailureContext := 'Turn calculation failed, job = ' + IntToStr(Ord(Job));
      if Galaxy <> nil then
        FailureContext :=
            FailureContext + ', seed = ' + IntToStr(Integer(Galaxy.GenerationSeed)) + ', turn = ' + IntToStr(Galaxy.CurrentTurn);
      AddGameExceptionContext(E, FailureContext);
      raise;
    end;
  end;
end;

end.
