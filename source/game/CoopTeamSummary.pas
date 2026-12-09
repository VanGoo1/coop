unit CoopTeamSummary;

{$I GameOptions.inc}

// Co-op (checklist p6-ratings, DECISIONS.md 2026-12-09 "The team's results on the game end
// screen"): every human's score by the original formula (TfScoreUnit) and the team's
// nominations, appended to the game end screen's text when the galaxy has 2+ humans.

interface

// The text to append, '' with fewer than 2 humans. Victory as the game end screen records the
// viewer's result (the shared war: the same for every human).
function CoopTeamSummaryText(Victory: Boolean): WideString;

var
  // The last text CoopTeamSummaryText made (autotest: summary, nominations).
  LastCoopTeamSummary: WideString = '';
  LastCoopNominations: Integer = 0;

// Line breaks in LastCoopTeamSummary.
function CoopTeamSummaryLines: Integer;

// The nomination's value for Human (a TPlayer); Kind 0..CoopNominationCount - 1.
function CoopNominationValue(Kind: Integer; Human: TObject): Int64;

const
  CoopNominationCount = 8;
  CoopNominationKeys: array[0..CoopNominationCount - 1] of string = (
    'Trader', 'PirateHunter', 'Liberator', 'DominatorSlayer', 'Quests', 'Battles', 'Rich', 'Awards');

implementation

uses
  Math,
  SysUtils,
  aConst,
  aGalaxy,
  aMyFunction,
  aPlayer,
  aRanger,
  fScore,
  GameDiagnostics,
  GlobalsV;

function CoopTeamSummaryLines: Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 1 to Length(LastCoopTeamSummary) do
    if LastCoopTeamSummary[I] = #10 then
      Inc(Result);
end;

function SuccessfulQuestCount(Human: TPlayer): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to Human.OldQuests.Count - 1 do
    if PPlayerOldQuest(Human.OldQuests[I]).Successful then
      Inc(Result);
end;

function CoopNominationValue(Kind: Integer; Human: TObject): Int64;
var
  Player: TPlayer;
begin
  Player := TPlayer(Human);
  case Kind of
    0: Result := Player.ExperienceByTraderCareer;
    1: Result := Player.PirateKillCount;
    2: Result := Player.LiberatedSystemCount;
    3: Result := Player.DominatorKillCount;
    4: Result := SuccessfulQuestCount(Player);
    5: Result := Player.PlanetBattles;
    6: Result := Player.Money;
    7:
      if Player.AwardIds = nil then
        Result := 0
      else
        Result := Player.AwardIds.Count;
  else
    Result := 0;
  end;
end;

function CoopTeamSummaryText(Victory: Boolean): WideString;
var
  Count, I, J, Kind: Integer;
  Scores: array of TfScoreUnit;
  Swap: TfScoreUnit;
  Line, Names: WideString;
  Best, Value: Int64;
begin
  Result := '';
  LastCoopTeamSummary := '';
  LastCoopNominations := 0;
  if (Galaxy = nil) or (Galaxy.HumanPlayers.Count < 2) then
    Exit;
  Count := Galaxy.HumanPlayers.Count;
  SetLength(Scores, Count);
  for I := 0 to Count - 1 do
  begin
    Scores[I] := TfScoreUnit.Create;
    Scores[I].CaptureHuman(TObject(Galaxy.HumanPlayers[I]), Victory);
  end;
  try
    // Highest score first; equal scores keep the join order.
    for I := 1 to Count - 1 do
    begin
      J := I;
      while (J > 0) and (Scores[J].TotalScore > Scores[J - 1].TotalScore) do
      begin
        Swap := Scores[J];
        Scores[J] := Scores[J - 1];
        Scores[J - 1] := Swap;
        Dec(J);
      end;
    end;
    Result := #13#10' '#13#10 + ReplaceColoredToken(LocalizedColorText('Coop.ResultsTitle'), '<Date>',
        FormatGameTurnDate(Galaxy.CurrentTurn), TextHighlightColorTag);
    for I := 0 to Count - 1 do
    begin
      Line := LocalizedColorText('Coop.ResultsLine');
      ReplaceTextToken(Line, '<Name>', Scores[I].PlayerName, TextHighlightColorTag);
      ReplaceTextToken(Line, '<Score>', WideString(IntToStr(Scores[I].TotalScore)), TextHighlightColorTag);
      ReplaceTextToken(Line, '<Exp>', WideString(IntToStr(Scores[I].TotalExperience)), TextHighlightColorTag);
      Result := Result + #13#10 + Line;
    end;
    Result := Result + #13#10' '#13#10 + LocalizedColorText('Coop.ResultsBest');
    for Kind := 0 to CoopNominationCount - 1 do
    begin
      Best := 0;
      for I := 0 to Count - 1 do
        Best := Max(Best, CoopNominationValue(Kind, TObject(Galaxy.HumanPlayers[I])));
      // Nobody earns a nomination for nothing; a tie names everyone tied, in join order.
      if Best <= 0 then
        Continue;
      Names := '';
      for I := 0 to Count - 1 do
      begin
        Value := CoopNominationValue(Kind, TObject(Galaxy.HumanPlayers[I]));
        if Value = Best then
        begin
          if Names <> '' then
            Names := Names + ', ';
          Names := Names + TPlayer(Galaxy.HumanPlayers[I]).Name;
        end;
      end;
      Line := LocalizedColorText('Coop.NomLine');
      ReplaceTextToken(Line, '<Nomination>', LocalizedColorText(WideString('Coop.Nom' + CoopNominationKeys[Kind])), '');
      ReplaceTextToken(Line, '<Names>', Names, TextHighlightColorTag);
      ReplaceTextToken(Line, '<Value>', WideString(IntToStr(Best)), TextHighlightColorTag);
      Result := Result + #13#10 + Line;
      Inc(LastCoopNominations);
    end;
    LastCoopTeamSummary := Result;
    LogGameMessage(gllInfo, 'coop', 'Team results: ' + Result);
  finally
    for I := 0 to Count - 1 do
      Scores[I].Free;
  end;
end;

end.
