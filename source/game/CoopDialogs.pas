unit CoopDialogs;

{$I GameOptions.inc}

// Co-op script dialogues (checklist p3-gov, second part): what a network client's screen runs of
// the scripts. A government's dialogue (and later a station's and a talk's) is the client's to
// play: its screen calls the scripts as in single player and answers at once. Every call the
// screen makes into script code goes through a wrapper here, which records it as a step: which
// script, which entry point (a dialogue started, a message shown, an answer's action, the
// dialogue code of a script, the answer data set, a piece of script text run, the global
// scripts of a screen opened), the galaxy's random state before it, and what the script functions
// gave the screen (the kinds of answers, injected answers; ScriptDialogEmit). The steps go to the
// host as one command (ckDialog) at the next quiet moment or before the client's next command; a
// command the screen sends while a step runs (a quest turned in) rides inside the trace at its
// place. The host repeats the steps as the client's human with the screens left out
// (ScriptReplayActive) and stops at the first step whose answers differ from the client's.
//
// A step of a screen call made from inside another step (a "continue" answer that starts the
// next dialogue) is its own step and comes after the outer one on the host, where the outer
// step's screen call is left out.
//
// ckDialog after the command kind and the human's ship id (see CoopCommands for location):
//   location, u8 screen (dsc*), u16 step count, then per step
//     u8 kind (st*), i16 script index (-1 none), str its file name, i16 index of the current
//     script, i32 argument (stShipContext: the ship id), str text (stShipContext: 'binding' for
//     PublishShipContext), u32 star id, u32 random state before, i32 dialogue index
//     before; u8 flags (sfNested: other steps ran inside it), i32 dialogue index after, u16
//     script count after, u32 checksum and u16 count of what the script functions gave the
//     screen; for stCommand instead of all after the kind: u32 size and the command
//   for the talk steps (stTalk*) i16 the talk screen's routine (TalkCallbackIndex) at the end;
//   u32 fingerprint of the scripts' state after the steps (ScriptsFingerprint), u16 count and
//   u32 ids of the items the client's human got meanwhile.
//
// The ship talk screen (fTalk, checklist p3-gov, seventh part) is traced at the level of its
// own routines instead: the talk opened with a ship or planet (stTalkEnter, stTalkOpen), each
// choice clicked (stTalkChoice: its place in the list, its routine, its value as an object id,
// the amounts asked), the return from trading (stTalkResume), the end (stTalkClose). The host
// repeats them on its own talk screen, which is not shown, and checks that its list offers the
// same choice; the scripts the routines call run there as they did on the client.

interface

uses
  EC_Buf,
  aGalaxy,
  aItem,
  aPlayer,
  aScript,
  aShip;

const
  // Screens whose dialogues are traced (ckDialog).
  dscGovernment = 1;
  dscStation = 2;
  dscTalk = 3;
  dscPlanet = 4;

  // Talk steps (fTalk): see the unit header.
  stTalkEnter = 10;
  stTalkOpen = 11;
  stTalkChoice = 12;
  stTalkResume = 13;
  stTalkClose = 14;

type
  // The host's repetition of a command carried in a trace.
  TEmbeddedCommandProc = function(Human: TPlayer; Command: TBufEC; out Text: UnicodeString): Boolean;
  // Host: repeats a talk step on the talk screen; '' when it went as on the client.
  TTalkReplayProc = function(Human: TPlayer; Kind: Byte; Arg: Integer; Key: Cardinal; Callback: Integer;
      const Text: WideString): UnicodeString;
  // Host: Start the talk screen's state is saved before a talk is repeated, else restored.
  TTalkReplayScopeProc = procedure(Start: Boolean);
  TTalkBusyFunc = function: Boolean;

var
  // Client: set by the session while the client's galaxy comes from the host; the wrappers
  // record only then.
  DialogTraceEnabled: Boolean = False;

  // Host: dialogues whose scripts ended in another state than on the client.
  DialogStateDiffs: Integer = 0;
  // Host: dialogue steps of an older day whose script had ended since.
  DialogStepsSkipped: Integer = 0;
  // Host: the humans (bit = index) whose commands it applied since its last snapshot. A guest's
  // dialogue ends in the client's scripts' state only when no other human changed them meanwhile
  // (a server's guests talk on the same day; p8-tests): else the states are not compared.
  DialogChangedHumans: Cardinal = 0;

  // Set by the talk screen (fTalk).
  TalkReplayStep: TTalkReplayProc = nil;
  TalkReplayScope: TTalkReplayScopeProc = nil;
  // Host: its own talk screen is open (a talk's steps wait).
  TalkScreenBusy: TTalkBusyFunc = nil;

  // Client: a talk (and the trading it opens) is on: commands ride inside its steps, and the
  // steps go when it ends.
  TalkSessionOpen: Boolean = False;

// Wrappers for the screens' calls into script code; recorded on a network client. A script owned
// by another human than the active one (checklist p6-owner, ScriptOwnedByOther) has no dialogue
// for it: CoopCallDialog starts none (ScriptDialogIndex -1) and CoopRunDialogCode runs nothing;
// but for a team line's script whose lead the active player may take over (ScriptDialoguesOffered:
// no quest item of it with another human), which passes to it when its dialogue shows.
procedure CoopCallDialog(Script: TScript; const Name: WideString);
procedure CoopCallDialogMessage(Script: TScript; Index: Integer);
procedure CoopExecuteDialogAnswer(Script: TScript; Index: Integer);
procedure CoopRunDialogCode(Script: TScript);
procedure CoopSetAnswerData(Script: TScript; Value: Cardinal);
// Text run in Script's variables (nil: none) with Script the current script.
procedure CoopExecuteScriptText(Script: TScript; const Text: WideString);
procedure CoopRunGlobalScripts(Star: TStar; RunFrom: Integer);
// Ship becomes the script's current ship (CurShip); Binding: with its script binding's end state
// (TScript.PublishShipContext), else TScript.PublishCurrentShip.
procedure CoopPublishShip(Script: TScript; Ship: TShip; Binding: Boolean);

// Client: the screen Screen (dsc*) calls scripts from now on; a batch of steps that starts
// meanwhile is its.
procedure SetDialogScreen(Screen: Byte);

// Client: a talk step begins (see the unit header); its index for TalkStepEnd, -1 when nothing is
// recorded.
function TalkStepBegin(Kind: Byte; Arg: Integer; Key: Cardinal; Callback: Integer; const Text: WideString): Integer;
procedure TalkStepEnd(Step: Integer);

// Client: a step runs now (a command sent meanwhile has to ride inside the trace).
function DialogTraceOpen: Boolean;
// Client: steps wait to be sent.
function DialogTracePending: Boolean;
// Client: Command (kind, ship id, ...) made while a step runs goes into the trace at its place.
procedure EmbedCommand(Command: TBufEC);
// Client: the recorded steps as a ckDialog command for Human into Command; their number (0:
// nothing written). The trace starts anew.
function TakeDialogTrace(Command: TBufEC; Human: TPlayer): Integer;
// Client: the recorded steps are dropped (a snapshot replaces the galaxy they were made on).
procedure DropDialogTrace;
// Client: Items came with a command of their own (the promotion's equipment, sent with the
// station action), not with the steps recorded so far, so the steps do not list them.
procedure ExcludeFromDialogTrace(const Items: array of TItem);

// Host: repeats the steps of a ckDialog command (after the location) as Human, the active
// player. Embedded runs a command carried in the trace. False: a step went otherwise than on
// the client (the steps before it stay done) or could not run; Text says what was done.
function ReplayDialogTrace(Human: TPlayer; Buffer: TBufEC; Embedded: TEmbeddedCommandProc;
    out Text: UnicodeString): Boolean;

// The state of every script that both copies share: names, variables other than object
// addresses, the planets whose government a script has a dialogue at.
function ScriptsFingerprint: Cardinal;

implementation

uses
  Classes,
  SysUtils,
  CrcUnit,
  EC_Expression,
  GameDiagnostics,
  Globals,
  GlobalsV,
  aMyFunction,
  CoopCommands,
  CoopHails;

const
  stGlobalScripts = 1;
  stCallDialog = 2;
  stMessage = 3;
  stAnswer = 4;
  stDialogCode = 5;
  stAnswerData = 6;
  stText = 7;
  stCommand = 8;
  stShipContext = 9;

  sfNested = 1;

type
  TTraceStep = record
    Kind: Byte;
    Script, Current: Integer;
    ScriptName, CurrentName: WideString;
    Arg: Integer;
    Text: WideString;
    StarId: Cardinal;
    RandomBefore: Cardinal;
    DialogBefore: Integer;
    Flags: Byte;
    DialogAfter: Integer;
    ScriptsAfter: Integer;
    Sum: Cardinal;
    Emits: Integer;
    Callback: Integer;
    Payload: TBytes;
  end;

var
  Steps: array of TTraceStep;
  Stack: array of Integer;
  TraceScreen: Byte = 0;
  ActiveScreen: Byte = 0;
  TraceLocation: TBufEC = nil;
  TraceItemsBefore: TItemIds;
  // Host: the step being repeated gets the emissions.
  ReplaySum: Cardinal;
  ReplayEmits: Integer;

function Mix(Sum: Cardinal; const Data; Size: Integer): Cardinal;
var
  P: PByte;
  I: Integer;
begin
  // FNV-1a.
  Result := Sum;
  P := @Data;
  for I := 0 to Size - 1 do
  begin
    Result := (Result xor P^) * 16777619;
    Inc(P);
  end;
end;

function MixText(Sum: Cardinal; const Text: WideString): Cardinal;
var
  Size: Integer;
begin
  Size := Length(Text);
  Result := Mix(Sum, Size, SizeOf(Size));
  if Size > 0 then
    Result := Mix(Result, Text[1], Size * SizeOf(WideChar));
end;

function MixInt(Sum: Cardinal; Value: Integer): Cardinal;
begin
  Result := Mix(Sum, Value, SizeOf(Value));
end;

const
  SumSeed = Cardinal(2166136261);

function ScriptIndex(Script: TScript): Integer;
begin
  if (Script = nil) or (Galaxy = nil) then
    Result := -1
  else
    Result := Galaxy.Scripts.IndexOf(Script);
end;

function ScriptsFingerprint: Cardinal;
var
  I, J, K: Integer;
  Script: TScript;
  Cell: TVarEC;
  Star: TScriptStar;
  Value: Double;
begin
  Result := SumSeed;
  if Galaxy = nil then
    Exit;
  Result := MixInt(Result, Galaxy.Scripts.Count);
  for I := 0 to Galaxy.Scripts.Count - 1 do
  begin
    Script := Galaxy.Scripts[I];
    Result := MixText(Result, Script.ScriptFileName);
    for J := 0 to Script.InitCode.LocalVar.Count - 1 do
    begin
      Cell := Script.InitCode.LocalVar[J];
      case Cell.Kind of
        vkInt:
          begin
            Result := MixText(Result, Cell.Name);
            Result := MixInt(Result, Cell.AsInteger);
          end;
        vkFloat:
          begin
            Result := MixText(Result, Cell.Name);
            Value := Cell.AsFloat;
            Result := Mix(Result, Value, SizeOf(Value));
          end;
        vkString:
          begin
            Result := MixText(Result, Cell.Name);
            Result := MixText(Result, Cell.AsString);
          end;
      end;
    end;
    for J := 0 to Script.Stars.Count - 1 do
    begin
      Star := Script.Stars[J];
      for K := 0 to High(Star.Planets) do
        if (Star.Planets[K].Planet <> nil) and (Star.Planets[K].DialogChoiceText <> '') then
        begin
          Result := MixInt(Result, Integer(Star.Planets[K].Planet.Id));
          Result := MixText(Result, Star.Planets[K].DialogChoiceText);
        end;
    end;
  end;
end;

{ client }

procedure RecordEmit(const Key: WideString; Value: Integer);
var
  Index: Integer;
begin
  if Length(Stack) = 0 then
    Exit;
  Index := Stack[High(Stack)];
  Steps[Index].Sum := MixInt(MixText(Steps[Index].Sum, Key), Value);
  Inc(Steps[Index].Emits);
end;

function Tracing: Boolean;
begin
  Result := DialogTraceEnabled and not ScriptReplayActive and (Galaxy <> nil) and (GetPlayer <> nil);
end;

function NewStep(Kind: Byte; Script: TScript): Integer;
begin
  if Length(Steps) = 0 then
  begin
    // The batch's place and the human's items before it (the ranger may take off before the
    // steps go).
    FreeAndNil(TraceLocation);
    TraceLocation := TBufEC.Create;
    WriteHumanLocation(TraceLocation, GetPlayer);
    TraceItemsBefore := HumanItemIds(GetPlayer);
    TraceScreen := ActiveScreen;
    if TraceScreen = 0 then
      TraceScreen := dscGovernment;
  end;
  if Length(Stack) > 0 then
    Steps[Stack[High(Stack)]].Flags := Steps[Stack[High(Stack)]].Flags or sfNested;
  Result := Length(Steps);
  SetLength(Steps, Result + 1);
  Steps[Result].Kind := Kind;
  Steps[Result].Script := ScriptIndex(Script);
  if Script <> nil then
    Steps[Result].ScriptName := Script.ScriptFileName
  else
    Steps[Result].ScriptName := '';
  Steps[Result].Current := ScriptIndex(CurrentScript);
  if (CurrentScript <> nil) and (Steps[Result].Current >= 0) then
    Steps[Result].CurrentName := CurrentScript.ScriptFileName
  else
    Steps[Result].CurrentName := '';
  Steps[Result].Arg := 0;
  Steps[Result].Text := '';
  Steps[Result].StarId := 0;
  Steps[Result].RandomBefore := Galaxy.RandomState;
  Steps[Result].DialogBefore := ScriptDialogIndex;
  Steps[Result].Flags := 0;
  Steps[Result].Sum := SumSeed;
  Steps[Result].Emits := 0;
  Steps[Result].Callback := 0;
  SetLength(Stack, Length(Stack) + 1);
  Stack[High(Stack)] := Result;
  ScriptDialogEmitHook := RecordEmit;
end;

procedure EndStep(Index: Integer);
begin
  Steps[Index].DialogAfter := ScriptDialogIndex;
  if Galaxy <> nil then
    Steps[Index].ScriptsAfter := Galaxy.Scripts.Count
  else
    Steps[Index].ScriptsAfter := 0;
  SetLength(Stack, Length(Stack) - 1);
end;

procedure CoopCallDialog(Script: TScript; const Name: WideString);
var
  Index: Integer;
  Cell: TVarEC;
begin
  // Checklist p6-owner: another human's script has no dialogue for the active player, but for a
  // team line's whose lead it may take over (ScriptDialoguesOffered).
  if not ScriptDialoguesOffered(Script) then
  begin
    ScriptDialogIndex := -1;
    Exit;
  end;
  if not Tracing then
  begin
    Script.CallDialogByVariable(Name);
    Exit;
  end;
  Index := NewStep(stCallDialog, Script);
  Steps[Index].Text := Name;
  Cell := Script.InitCode.LocalVar.GetVarNE(Name);
  if Cell <> nil then
    Steps[Index].Arg := Cell.AsInteger
  else
    Steps[Index].Arg := -1;
  try
    Script.CallDialogByVariable(Name);
  finally
    EndStep(Index);
  end;
end;

procedure CoopCallDialogMessage(Script: TScript; Index: Integer);
var
  Step: Integer;
begin
  if not Tracing then
  begin
    Script.CallDialogMessage(Index);
    Exit;
  end;
  Step := NewStep(stMessage, Script);
  Steps[Step].Arg := Index;
  try
    Script.CallDialogMessage(Index);
  finally
    EndStep(Step);
  end;
end;

procedure CoopExecuteDialogAnswer(Script: TScript; Index: Integer);
var
  Step: Integer;
begin
  if not Tracing then
  begin
    Script.ExecuteDialogAnswer(Index);
    Exit;
  end;
  Step := NewStep(stAnswer, Script);
  Steps[Step].Arg := Index;
  try
    Script.ExecuteDialogAnswer(Index);
  finally
    EndStep(Step);
  end;
end;

procedure CoopRunDialogCode(Script: TScript);
var
  Step: Integer;
begin
  // Checklist p6-owner: another human's script offers the active player nothing, but a team
  // line's whose lead it may take over (ScriptDialoguesOffered).
  if not ScriptDialoguesOffered(Script) then
    Exit;
  if not Tracing then
  begin
    Script.RunDialogCode;
    Exit;
  end;
  Step := NewStep(stDialogCode, Script);
  try
    Script.RunDialogCode;
  finally
    EndStep(Step);
  end;
end;

procedure CoopSetAnswerData(Script: TScript; Value: Cardinal);
var
  Step: Integer;
begin
  if not Tracing then
  begin
    Script.InitCode.LocalVar.GetVar('GAnswerData').SetDword(Value);
    Exit;
  end;
  Step := NewStep(stAnswerData, Script);
  Steps[Step].Arg := Integer(Value);
  try
    Script.InitCode.LocalVar.GetVar('GAnswerData').SetDword(Value);
  finally
    EndStep(Step);
  end;
end;

procedure RunText(Script: TScript; const Text: WideString);
begin
  CurrentScript := Script;
  if Script <> nil then
    ExecuteScriptText(Text, Script.InitCode.LocalVar)
  else
    ExecuteScriptText(Text, nil);
end;

procedure CoopExecuteScriptText(Script: TScript; const Text: WideString);
var
  Step: Integer;
begin
  if not Tracing then
  begin
    RunText(Script, Text);
    Exit;
  end;
  Step := NewStep(stText, Script);
  Steps[Step].Text := Text;
  try
    RunText(Script, Text);
  finally
    EndStep(Step);
  end;
end;

procedure CoopRunGlobalScripts(Star: TStar; RunFrom: Integer);
var
  Step: Integer;
begin
  if not Tracing or (Star = nil) then
  begin
    RunGlobalScriptsForContext(Star, RunFrom);
    Exit;
  end;
  Step := NewStep(stGlobalScripts, nil);
  Steps[Step].Arg := RunFrom;
  Steps[Step].StarId := Star.Id;
  try
    RunGlobalScriptsForContext(Star, RunFrom);
  finally
    EndStep(Step);
  end;
end;

procedure PublishShip(Script: TScript; Ship: TShip; Binding: Boolean);
begin
  if Binding then
    Script.PublishShipContext(TScriptShip(Ship.ScriptShip))
  else
    Script.PublishCurrentShip(Ship);
end;

procedure CoopPublishShip(Script: TScript; Ship: TShip; Binding: Boolean);
var
  Step: Integer;
begin
  if not Tracing then
  begin
    PublishShip(Script, Ship, Binding);
    Exit;
  end;
  Step := NewStep(stShipContext, Script);
  Steps[Step].Arg := Integer(Ship.Id);
  if Binding then
    Steps[Step].Text := 'binding';
  try
    PublishShip(Script, Ship, Binding);
  finally
    EndStep(Step);
  end;
end;

procedure SetDialogScreen(Screen: Byte);
begin
  ActiveScreen := Screen;
  if Length(Steps) = 0 then
    TraceScreen := Screen;
end;

function DialogTraceOpen: Boolean;
begin
  Result := (Length(Stack) > 0) or (TalkSessionOpen and (Length(Steps) > 0));
end;

function DialogTracePending: Boolean;
begin
  Result := (Length(Steps) > 0) and (Length(Stack) = 0) and not TalkSessionOpen;
end;

function TalkStepBegin(Kind: Byte; Arg: Integer; Key: Cardinal; Callback: Integer; const Text: WideString): Integer;
begin
  Result := -1;
  if not Tracing then
    Exit;
  Result := NewStep(Kind, nil);
  Steps[Result].Arg := Arg;
  Steps[Result].StarId := Key;
  Steps[Result].Callback := Callback;
  Steps[Result].Text := Text;
end;

procedure TalkStepEnd(Step: Integer);
begin
  if Step >= 0 then
    EndStep(Step);
end;

procedure EmbedCommand(Command: TBufEC);
var
  Index: Integer;
begin
  Index := Length(Steps);
  SetLength(Steps, Index + 1);
  FillChar(Steps[Index], SizeOf(Steps[Index]), 0);
  Steps[Index].Kind := stCommand;
  SetLength(Steps[Index].Payload, Command.DataSize);
  if Command.DataSize > 0 then
    Move(Command.Data^, Steps[Index].Payload[0], Command.DataSize);
  if Length(Stack) > 0 then
    Steps[Stack[High(Stack)]].Flags := Steps[Stack[High(Stack)]].Flags or sfNested;
end;

procedure DropDialogTrace;
begin
  if Length(Stack) > 0 then
    Exit;
  SetLength(Steps, 0);
  TraceScreen := 0;
  FreeAndNil(TraceLocation);
end;

procedure ExcludeFromDialogTrace(const Items: array of TItem);
var
  I, N: Integer;
begin
  if Length(Steps) = 0 then
    Exit;
  N := Length(TraceItemsBefore);
  SetLength(TraceItemsBefore, N + Length(Items));
  for I := 0 to High(Items) do
    TraceItemsBefore[N + I] := Items[I].Id;
end;

function TakeDialogTrace(Command: TBufEC; Human: TPlayer): Integer;
var
  I: Integer;
  Items: TItemArray;
begin
  Result := 0;
  if (Length(Steps) = 0) or (Length(Stack) > 0) or (TraceLocation = nil) then
    Exit;
  Result := Length(Steps);
  Command.AddByte(ckDialog);
  Command.AddDWord(Human.Id);
  Command.AddBytes(TraceLocation.Data, TraceLocation.DataSize);
  Command.AddByte(TraceScreen);
  Command.AddWord(Length(Steps));
  for I := 0 to High(Steps) do
  begin
    Command.AddByte(Steps[I].Kind);
    if Steps[I].Kind = stCommand then
    begin
      Command.AddDWord(Length(Steps[I].Payload));
      if Length(Steps[I].Payload) > 0 then
        Command.AddBytes(@Steps[I].Payload[0], Length(Steps[I].Payload));
      Continue;
    end;
    Command.AddWord(Word(SmallInt(Steps[I].Script)));
    Command.AddWideStringZ(Steps[I].ScriptName);
    Command.AddWord(Word(SmallInt(Steps[I].Current)));
    Command.AddWideStringZ(Steps[I].CurrentName);
    Command.AddInt32(Steps[I].Arg);
    Command.AddWideStringZ(Steps[I].Text);
    Command.AddDWord(Steps[I].StarId);
    Command.AddDWord(Steps[I].RandomBefore);
    Command.AddInt32(Steps[I].DialogBefore);
    Command.AddByte(Steps[I].Flags);
    Command.AddInt32(Steps[I].DialogAfter);
    Command.AddWord(Steps[I].ScriptsAfter);
    Command.AddDWord(Steps[I].Sum);
    Command.AddWord(Steps[I].Emits);
    if Steps[I].Kind in [stTalkEnter..stTalkClose] then
      Command.AddWord(Word(SmallInt(Steps[I].Callback)));
  end;
  Command.AddDWord(ScriptsFingerprint);
  Items := NewHumanItems(Human, TraceItemsBefore);
  Command.AddWord(Length(Items));
  for I := 0 to High(Items) do
    Command.AddDWord(Items[I].Id);
  SetLength(Steps, 0);
  TraceScreen := 0;
  FreeAndNil(TraceLocation);
end;

{ host }

procedure ReplayEmit(const Key: WideString; Value: Integer);
begin
  ReplaySum := MixInt(MixText(ReplaySum, Key), Value);
  Inc(ReplayEmits);
end;

function FindStar(Id: Cardinal): TStar;
var
  I: Integer;
begin
  for I := 0 to Galaxy.Stars.Count - 1 do
    if TStar(Galaxy.Stars[I]).Id = Id then
      Exit(TStar(Galaxy.Stars[I]));
  Result := nil;
end;

function StepName(Kind: Byte): string;
begin
  case Kind of
    stGlobalScripts: Result := 'global scripts';
    stCallDialog: Result := 'dialogue';
    stMessage: Result := 'message';
    stAnswer: Result := 'answer';
    stDialogCode: Result := 'dialogue code';
    stAnswerData: Result := 'answer data';
    stText: Result := 'script text';
    stCommand: Result := 'command';
    stShipContext: Result := 'ship context';
    stTalkEnter: Result := 'talk with';
    stTalkOpen: Result := 'talk opened';
    stTalkChoice: Result := 'talk choice';
    stTalkResume: Result := 'talk after trading';
    stTalkClose: Result := 'talk closed';
  else
    Result := 'step ' + IntToStr(Kind);
  end;
end;

// The script of a client's step. On the day its copy is of, the one at its place in the list; on a
// later day scripts may have ended and others started since (p12-dialog-script: a guest's last answer
// at a station came six days late and met another script at that place), so it is looked for by its name:
// Human's own, then one that is nobody's, then another human's that is not made for each human. nil if gone.
function FindStepScript(Human: TPlayer; Index: Integer; const Name: WideString): TScript;
var
  I, Rank, BestRank: Integer;
  Script: TScript;
begin
  Result := nil;
  if (Index >= 0) and (Index < Galaxy.Scripts.Count) and not CoopFromOlderDay then
    Exit(TScript(Galaxy.Scripts[Index]));
  if (Index < 0) or not CoopFromOlderDay then
    Exit;
  BestRank := 0;
  for I := 0 to Galaxy.Scripts.Count - 1 do
  begin
    Script := TScript(Galaxy.Scripts[I]);
    if Script.ScriptFileName <> Name then
      Continue;
    if Script.CoopOwner = Human then
      Rank := 6
    else if Script.CoopOwner = nil then
      Rank := 4
    else if not CoopPerHumanScript(Name) then
      Rank := 2
    else
      Continue;
    if I = Index then
      Inc(Rank);
    if Rank > BestRank then
    begin
      BestRank := Rank;
      Result := Script;
    end;
  end;
end;

// One step as the client made it; '' when it went the same way.
function ReplayStep(Human: TPlayer; const Step: TTraceStep; Embedded: TEmbeddedCommandProc): UnicodeString;
var
  Script, Current: TScript;
  Star: TStar;
  Cell: TVarEC;
  Command: TBufEC;
  Text: UnicodeString;
  Ship: TObject;
begin
  Result := '';
  if Step.Kind = stCommand then
  begin
    Command := TBufEC.Create;
    try
      if Length(Step.Payload) > 0 then
        Command.AddBytes(@Step.Payload[0], Length(Step.Payload));
      Command.SetPosition(0);
      if not Embedded(Human, Command, Text) then
        Result := 'its command was refused: ' + Text
      else
        LogGameMessage(gllInfo, 'net', 'Command in a dialogue: ' + Text);
    finally
      Command.Free;
    end;
    Exit;
  end;
  Script := nil;
  if Step.Script >= 0 then
  begin
    Script := FindStepScript(Human, Step.Script, Step.ScriptName);
    if (Script = nil) and CoopFromOlderDay then
    begin
      // It ended since: there is nobody to hear the answer.
      Inc(DialogStepsSkipped);
      LogGameMessage(gllInfo, 'net', WideFormat('A dialogue step (%s) of %s skipped: %s has ended since the client''s day',
          [UnicodeString(StepName(Step.Kind)), Human.Name, Step.ScriptName]));
      Exit;
    end;
    if Script = nil then
      Exit(WideFormat('script %d (%s) is not there', [Step.Script, Step.ScriptName]));
    if Script.ScriptFileName <> Step.ScriptName then
      Exit(WideFormat('script %d is %s, the client''s is %s', [Step.Script, Script.ScriptFileName, Step.ScriptName]));
  end
  else if not (Step.Kind in [stGlobalScripts, stText, stTalkEnter..stTalkClose]) then
    Exit('no script');
  Current := FindStepScript(Human, Step.Current, Step.CurrentName);
  Galaxy.RandomState := Step.RandomBefore;
  ScriptDialogIndex := Step.DialogBefore;
  CurrentScript := Current;
  ReplaySum := SumSeed;
  ReplayEmits := 0;
  case Step.Kind of
    stGlobalScripts:
      begin
        Star := FindStar(Step.StarId);
        if Star = nil then
          Exit(WideFormat('no star %d', [Step.StarId]));
        RunGlobalScriptsForContext(Star, Step.Arg);
      end;
    stCallDialog:
      begin
        Cell := Script.InitCode.LocalVar.GetVarNE(Step.Text);
        if (Cell = nil) or (Cell.AsInteger <> Step.Arg) then
          Exit(WideFormat('dialogue %s of %s is not %d', [Step.Text, Step.ScriptName, Step.Arg]));
        // The client opened a dialogue the script had started in the day (CoopHails).
        CoopTakeScriptTalk(Human, Step.ScriptName, Step.Text);
        Script.CallDialog(Step.Arg);
      end;
    stMessage:
      Script.CallDialogMessage(Step.Arg);
    stAnswer:
      Script.ExecuteDialogAnswer(Step.Arg);
    stDialogCode:
      Script.RunDialogCode;
    stAnswerData:
      Script.InitCode.LocalVar.GetVar('GAnswerData').SetDword(Cardinal(Step.Arg));
    stText:
      RunText(Script, Step.Text);
    stShipContext:
      begin
        Ship := Galaxy.IdToShip(Cardinal(Step.Arg), False);
        if not (Ship is TShip) then
          Exit(WideFormat('no ship %d', [Cardinal(Step.Arg)]));
        if Step.Text = 'binding' then
        begin
          if not (TShip(Ship).ScriptShip is TScriptShip) then
            Exit(WideFormat('ship %d has no script binding for %s', [Cardinal(Step.Arg), Human.Name]));
          if TScriptShip(TShip(Ship).ScriptShip).Script <> Script then
            Exit(WideFormat('ship %d for %s: server script %d, client script %d (%s)',
                [Cardinal(Step.Arg), Human.Name, Galaxy.Scripts.IndexOf(TScriptShip(TShip(Ship).ScriptShip).Script),
                 Step.Script, Step.ScriptName]));
        end;
        PublishShip(Script, TShip(Ship), Step.Text = 'binding');
      end;
    stTalkEnter..stTalkClose:
      begin
        if not Assigned(TalkReplayStep) then
          Exit('no talk screen');
        Text := TalkReplayStep(Human, Step.Kind, Step.Arg, Step.StarId, Step.Callback, Step.Text);
        if Text <> '' then
          Exit(Text);
      end;
  else
    Exit(WideFormat('unknown step %d', [Step.Kind]));
  end;
  if (ReplaySum <> Step.Sum) or (ReplayEmits <> Step.Emits) then
    Exit(WideFormat('the scripts gave the screen %d things, the client''s %d (or other ones)', [ReplayEmits, Step.Emits]));
  if Step.Flags and sfNested = 0 then
  begin
    if ScriptDialogIndex <> Step.DialogAfter then
      Exit(WideFormat('dialogue message %d, the client''s %d', [ScriptDialogIndex, Step.DialogAfter]));
    if not CoopFromOlderDay and (Galaxy.Scripts.Count <> Step.ScriptsAfter) then
      Exit(WideFormat('%d scripts, the client has %d', [Galaxy.Scripts.Count, Step.ScriptsAfter]));
  end;
end;

function ReplayDialogTrace(Human: TPlayer; Buffer: TBufEC; Embedded: TEmbeddedCommandProc;
    out Text: UnicodeString): Boolean;
var
  Screen: Byte;
  Count, I, Size, Done: Integer;
  Trace: array of TTraceStep;
  Fingerprint: Cardinal;
  // What the host had while the client's dialogue is repeated.
  SavedReplay: Boolean;
  SavedHook: procedure(const Key: WideString; Value: Integer);
  SavedScript, SavedResuming, SavedStagedScript: TScript;
  SavedDialog: Integer;
  SavedScreen: TGameScreenId;
  SavedRandom: Cardinal;
  SavedOverrides, SavedInjections, SavedBlocks, SavedStaged: TObjectList;
  SavedQuests, SavedArcade, SavedBattles, SavedVideos: TList;
  SavedTakeoff, SavedEndTurn: Boolean;
  Problem, Dropped: UnicodeString;
begin
  Result := False;
  Screen := Buffer.GetByte;
  Count := Buffer.GetWord;
  SetLength(Trace, Count);
  for I := 0 to Count - 1 do
  begin
    Trace[I].Kind := Buffer.GetByte;
    if Trace[I].Kind = stCommand then
    begin
      Size := Buffer.GetUInt32;
      SetLength(Trace[I].Payload, Size);
      if Size > 0 then
        Buffer.ReadBytes(@Trace[I].Payload[0], Size);
      Continue;
    end;
    Trace[I].Script := SmallInt(Buffer.GetWord);
    Trace[I].ScriptName := Buffer.ReadWideString;
    Trace[I].Current := SmallInt(Buffer.GetWord);
    Trace[I].CurrentName := Buffer.ReadWideString;
    Trace[I].Arg := Buffer.GetInt32;
    Trace[I].Text := Buffer.ReadWideString;
    Trace[I].StarId := Buffer.GetUInt32;
    Trace[I].RandomBefore := Buffer.GetUInt32;
    Trace[I].DialogBefore := Buffer.GetInt32;
    Trace[I].Flags := Buffer.GetByte;
    Trace[I].DialogAfter := Buffer.GetInt32;
    Trace[I].ScriptsAfter := Buffer.GetWord;
    Trace[I].Sum := Buffer.GetUInt32;
    Trace[I].Emits := Buffer.GetWord;
    if Trace[I].Kind in [stTalkEnter..stTalkClose] then
      Trace[I].Callback := SmallInt(Buffer.GetWord);
  end;
  Fingerprint := Buffer.GetUInt32;

  SavedReplay := ScriptReplayActive;
  SavedHook := ScriptDialogEmitHook;
  SavedScript := CurrentScript;
  SavedDialog := ScriptDialogIndex;
  SavedScreen := RequestedScreenId;
  SavedRandom := Galaxy.RandomState;
  SavedOverrides := ScriptDialogOverrides;
  SavedInjections := ScriptDialogInjections;
  SavedBlocks := ScriptDialogBlocks;
  SavedQuests := QueuedTextQuests;
  SavedArcade := QueuedArcadeBattles;
  SavedBattles := QueuedPlanetaryBattles;
  SavedVideos := QueuedVideos;
  SavedStaged := StagedArcadeShips;
  SavedResuming := ResumingScript;
  SavedStagedScript := StagedArcadeShipScript;
  SavedTakeoff := ScriptTakeoffRequested;
  SavedEndTurn := ScriptEndTurnRequested;
  ScriptDialogOverrides := nil;
  ScriptDialogInjections := nil;
  ScriptDialogBlocks := nil;
  QueuedTextQuests := TList.Create;
  QueuedArcadeBattles := TList.Create;
  QueuedPlanetaryBattles := TList.Create;
  QueuedVideos := TList.Create;
  StagedArcadeShips := TObjectList.Create;
  ResumingScript := nil;
  StagedArcadeShipScript := nil;
  ScriptTakeoffRequested := False;
  ScriptEndTurnRequested := False;
  ScriptReplayActive := True;
  ScriptDialogEmitHook := ReplayEmit;
  if (Screen = dscTalk) and Assigned(TalkReplayScope) then
    TalkReplayScope(True);
  Done := 0;
  Problem := '';
  Dropped := '';
  try
    try
      for I := 0 to Count - 1 do
      begin
        Problem := ReplayStep(Human, Trace[I], Embedded);
        if Problem <> '' then
        begin
          Problem := WideFormat('step %d of %d (%s) went otherwise: ', [I + 1, Count, StepName(Trace[I].Kind)]) + Problem;
          Break;
        end;
        Inc(Done);
      end;
    except
      on E: Exception do
        Problem := WideFormat('step %d of %d (%s) failed: %s', [Done + 1, Count, StepName(Trace[Done].Kind), UnicodeString(E.Message)]);
    end;
    // What the scripts asked the screens to show next is the client's to show. Its text quests,
    // arcades and planetary battles wait in the host's queues as well, for Human (the active player
    // now): the result the client sends resumes the script here, and the snapshots carry them
    // meanwhile.
    if Problem = '' then
    begin
      if (QueuedTextQuests.Count > 0) or (QueuedArcadeBattles.Count > 0) or (QueuedPlanetaryBattles.Count > 0) then
        Dropped := WideFormat('; waiting for the client''s ranger: %d text quests, %d arcades, %d planetary battles',
            [QueuedTextQuests.Count, QueuedArcadeBattles.Count, QueuedPlanetaryBattles.Count]);
      while QueuedTextQuests.Count > 0 do
      begin
        SavedQuests.Add(QueuedTextQuests[0]);
        QueuedTextQuests.Delete(0);
      end;
      while QueuedArcadeBattles.Count > 0 do
      begin
        SavedArcade.Add(QueuedArcadeBattles[0]);
        QueuedArcadeBattles.Delete(0);
      end;
      while QueuedPlanetaryBattles.Count > 0 do
      begin
        SavedBattles.Add(QueuedPlanetaryBattles[0]);
        QueuedPlanetaryBattles.Delete(0);
      end;
    end;
    if HasPendingScriptRequests then
      Dropped := Dropped + WideFormat('; left to the client: %d text quests, %d arcade battles, %d planetary battles, %d videos%s',
          [QueuedTextQuests.Count, QueuedArcadeBattles.Count, QueuedPlanetaryBattles.Count, QueuedVideos.Count,
          BoolToStr(ScriptTakeoffRequested, ', a take-off', '')]);
  finally
    if (Screen = dscTalk) and Assigned(TalkReplayScope) then
      TalkReplayScope(False);
    ClearPendingScriptRequests;
    QueuedTextQuests.Free;
    QueuedArcadeBattles.Free;
    QueuedPlanetaryBattles.Free;
    QueuedVideos.Free;
    StagedArcadeShips.Free;
    ClearScriptDialogRules;
    ScriptDialogOverrides.Free;
    ScriptDialogInjections.Free;
    ScriptDialogBlocks.Free;
    ScriptDialogOverrides := SavedOverrides;
    ScriptDialogInjections := SavedInjections;
    ScriptDialogBlocks := SavedBlocks;
    QueuedTextQuests := SavedQuests;
    QueuedArcadeBattles := SavedArcade;
    QueuedPlanetaryBattles := SavedBattles;
    QueuedVideos := SavedVideos;
    StagedArcadeShips := SavedStaged;
    ResumingScript := SavedResuming;
    StagedArcadeShipScript := SavedStagedScript;
    ScriptTakeoffRequested := SavedTakeoff;
    ScriptEndTurnRequested := SavedEndTurn;
    ScriptReplayActive := SavedReplay;
    ScriptDialogEmitHook := SavedHook;
    CurrentScript := SavedScript;
    ScriptDialogIndex := SavedDialog;
    RequestedScreenId := SavedScreen;
    Galaxy.RandomState := SavedRandom;
  end;
  if Problem <> '' then
  begin
    Text := Problem + Dropped;
    Exit;
  end;
  Result := True;
  Text := WideFormat('%d dialogue steps of screen %d at %s%s', [Count, Screen, UnicodeString(LocationName(Human)), Dropped]);
  if CoopFromOlderDay then
    Text := Text + '; made on an older day: the scripts'' state not compared'
  else if DialogChangedHumans and not (Cardinal(1) shl Galaxy.HumanPlayers.IndexOf(Human)) <> 0 then
    Text := Text + '; another human acted since the snapshot: the scripts'' state not compared'
  else if ScriptsFingerprint <> Fingerprint then
  begin
    Inc(DialogStateDiffs);
    Text := Text + '; the scripts'' state differs from the client''s';
  end;
end;

end.
