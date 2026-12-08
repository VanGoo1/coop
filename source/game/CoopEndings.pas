unit CoopEndings;

{$I GameOptions.inc}

// Co-op (DECISIONS.md 2026-12-08 "Endings one human chooses; a victory scene for each", step 4 of
// the team lines). With 2+ humans the story's endings that the scripts choose (EndGame, the
// Terron's exit_end) are of two kinds:
// - A human's own: every scene of PC_final (each human has their own instance: retiring, a post
//   as the pirates' or the Coalition's leader, the victory concert) and PC_part6's honourable
//   retirement. Only that human leaves the game (TPlayer.CoopEnded, CoopEndReason); it sees the game
//   end screen and the others play on. A human who left is busy for good (TGalaxy.IsHumanBusy):
//   the hot-seat round skips it and the host does not wait for it; a host whose own human left
//   goes on computing the days for the clients.
// - The world's: PC_part7's (the Coalition destroyed) and the Terron's conversion (MS_Terron's
//   exit_end). The game ends for every human (TGalaxy.CoopGameOver); the host sends its galaxy to
//   the clients at once, whose copies then show the same ending.
// When no human plays on, the game ends as in the original. A network client tells the host
// (CoopCommands ckGameEnd) and leaves the session after its game end screen.

interface

type
  TCoopEndingShown = (cesNone, cesOwn, cesWorld);

var
  // What the game end screen shows (fGameEnd): set when an ending is shown on this copy.
  CoopEndingShown: TCoopEndingShown = cesNone;
  // Set by CoopSession: a network client sends its ending to the host.
  CoopSendGameEndHook: procedure(Reason: Integer; World: Boolean) = nil;
  // Set by CoopSession: the host sends its galaxy to every client now (a world ending).
  CoopPublishNowHook: procedure = nil;

// The galaxy has 2+ humans: the endings work as above.
function CoopEndingsActive: Boolean;
// The ending EndGame gives in Script (a TScript; nil: none) is the world's (PC_part7).
function CoopEndingIsWorld(Script: TObject): Boolean;
// The state of an ending (on the host, in hot-seat, or a client's own copy): Human (a TPlayer)
// leaves the game, or (World) the game ends for all. Repeating it changes nothing.
procedure CoopApplyEnding(Human: TObject; Reason: Integer; World: Boolean);
// The humans who still play (not CoopEnded).
function CoopHumansPlaying: Integer;
// An ending chosen on this copy by the active human (GetPlayer): its state, the host told when
// this is a network client, and the game end screen requested. Returns False when it is not
// the co-op case (fewer than 2 humans): the caller goes on as the original.
function CoopEndGame(Reason: Integer; World: Boolean): Boolean;
// The game end screen of this copy for Reason (from the current screen).
procedure CoopShowEnding(Reason: Integer; World: Boolean);
// The game end screen's Continue: True when the game goes on on this copy (another human plays
// on here: hot-seat, or the host); the screen to go to has been requested then.
function CoopContinueAfterEnding: Boolean;

implementation

uses
  SysUtils,
  GameDiagnostics,
  GI_MessageLoop,
  Globals,
  GlobalsV,
  aGalaxy,
  aPlayer,
  aScript;

function CoopEndingsActive: Boolean;
begin
  Result := (Galaxy <> nil) and (Galaxy.HumanPlayers.Count > 1);
end;

function CoopEndingIsWorld(Script: TObject): Boolean;
var
  Name: WideString;
begin
  Result := False;
  if not (Script is TScript) then
    Exit;
  Name := TScript(Script).ScriptFileName;
  if Copy(Name, 1, 7) = 'Script.' then
    Delete(Name, 1, 7);
  Result := Name = 'PC_part7';
end;

function CoopHumansPlaying: Integer;
var
  I: Integer;
begin
  Result := 0;
  if Galaxy <> nil then
    for I := 0 to Galaxy.HumanPlayers.Count - 1 do
      if not TPlayer(Galaxy.HumanPlayers[I]).CoopEnded then
        Inc(Result);
end;

procedure CoopApplyEnding(Human: TObject; Reason: Integer; World: Boolean);
var
  I: Integer;
  Script: TScript;
begin
  if Galaxy = nil then
    Exit;
  if World then
  begin
    if Galaxy.CoopGameOver then
      Exit;
    Galaxy.CoopGameOver := True;
    Galaxy.CoopGameOverReason := Reason;
    LogGameMessage(gllInfo, 'coop', WideFormat('The game ends for every human: ending %d', [Reason]));
    Exit;
  end;
  if not (Human is TPlayer) or TPlayer(Human).CoopEnded then
    Exit;
  TPlayer(Human).CoopEnded := True;
  TPlayer(Human).CoopEndReason := Reason;
  // Its team lines go back to the galaxy: the first teammate to talk with their characters takes
  // them (TakeOverScriptLead). Its own per-human scripts stay its.
  for I := 0 to Galaxy.Scripts.Count - 1 do
  begin
    Script := TScript(Galaxy.Scripts[I]);
    if (Script.CoopOwner = Human) and not CoopPerHumanScript(Script.ScriptFileName) then
      Script.CoopOwner := nil;
  end;
  LogGameMessage(gllInfo, 'coop', WideFormat('%s leaves the game: ending %d; %d humans play on',
      [TPlayer(Human).Name, Reason, CoopHumansPlaying]));
  // Nobody plays on: the game is over, with the last human's ending.
  if CoopHumansPlaying = 0 then
  begin
    Galaxy.CoopGameOver := True;
    Galaxy.CoopGameOverReason := Reason;
  end;
end;

procedure CoopShowEnding(Reason: Integer; World: Boolean);
begin
  if World then
    CoopEndingShown := cesWorld
  else
    CoopEndingShown := cesOwn;
  GameEndReason := Reason;
  RequestedScreenId := screenGameEnd;
  TMessageLoopGI(RegisteredScreens[CurrentScreenId]).RequestClose(1);
end;

function CoopEndGame(Reason: Integer; World: Boolean): Boolean;
begin
  Result := CoopEndingsActive and (GetPlayer <> nil);
  if not Result then
    Exit;
  LogGameMessage(gllInfo, 'coop', WideFormat('%s chose ending %d (%s)',
      [GetPlayer.Name, Reason, BoolToStr(World, 'the world''s', 'its own')]));
  CoopApplyEnding(GetPlayer, Reason, World);
  if CoopNetworkClient then
  begin
    if Assigned(CoopSendGameEndHook) then
      CoopSendGameEndHook(Reason, World);
  end
  else if World and CoopNetworkHost and Assigned(CoopPublishNowHook) then
    CoopPublishNowHook;
  // The last human who played: the game ends for all, as in the original.
  CoopShowEnding(Reason, World or (CoopHumansPlaying = 0));
end;

function CoopContinueAfterEnding: Boolean;
begin
  Result := (CoopEndingShown = cesOwn) and not CoopNetworkClient and (Galaxy <> nil)
      and not Galaxy.CoopGameOver and (CoopHumansPlaying > 0);
  CoopEndingShown := cesNone;
end;

end.
