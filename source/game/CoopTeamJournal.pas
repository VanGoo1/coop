unit CoopTeamJournal;

{$I GameOptions.inc}

// Co-op (DECISIONS.md 2026-12-08, "The team's journal"): the talks of the team's story lines.
// With 2+ humans every text a line's character says in a dialogue (the script functions DText
// and DAddText) and every answer the human chooses (TScript.ExecuteDialogAnswer) goes into one
// record per talk: the line's script, the human talking and the day. The records are the
// galaxy's (TGalaxy.CoopTeamJournal), saved at the end of the co-op block; the host writes them
// also while it repeats a network client's dialogue (the texts are computed then too, only not
// shown), so the snapshots carry them to the clients. The journal screen shows them in its
// third tab (fJournal).

interface

uses
  Classes,
  EC_Buf;

type
  TTeamJournalEntry = class
    Template: WideString;  // the script's file name, e.g. Script.PC_part2
    Leader: TObject;       // the human who talked (a TPlayer)
    Turn: Integer;
    Place: WideString;
    Text: WideString;
  end;

const
  // Older records go when there are more (a whole campaign has some hundreds of talks).
  MaxTeamJournalEntries = 2000;
  MaxTeamJournalEntryLength = 60000;

// A script of the team's lines: PC_* but PC_final and PC_part0 (the pirates' offer, each human's
// own), and the bosses' MS_Blazer, MS_Keller and MS_Terron. FileName with or without the 'Script.'
// prefix.
function CoopTeamLineScript(const FileName: WideString): Boolean;
// The line a team script belongs to: 'pirate' (PC_part*), 'ruler' (PC_pla*), else its bare name.
function TeamLineGroup(const FileName: WideString): WideString;
// The line's title for the journal (localized).
function TeamLineTitle(const Group: WideString): WideString;

// Co-op (DECISIONS.md 2026-12-08, "A teammate takes a line's lead over"): Human (a TPlayer) meets
// the line's own condition, the one the original's script sets for its step: the pirate career's
// step PC_partN (N >= 1) only for a human in the pirate clan with at least the rank the step starts
// at (N - 1); a ruler's task PC_pla* (PC_part6 gives them at rank 5) for a pirate of rank 5 or more.
// The other lines have none: PC_fem_rangers, PC_destroyer, the bosses' MS_*.
function CoopTeamLineOpenTo(const FileName: WideString; Human: TObject): Boolean;
// A team line's script that a new galaxy starts unowned and that goes to the first human it shows a
// dialogue: PC_* but PC_part0 and PC_final. The bosses' MS_* stay open to all.
function CoopTeamLineClaimable(const FileName: WideString): Boolean;

// Co-op (DECISIONS.md 2026-12-08, "A team line's pirate rank is the team's"): the pirate career is
// the team's line, so its rank is too. The team's rank is the highest pirate rank of its humans
// (only the career's scripts raise a human's rank); every human of the team in the pirate clan below
// it is raised to it. Called when a script raises a human's rank (RaisePirateRank) and when a human
// joins the clan (ShipJoinsClan), so a late member gets the team's rank at once. One human: nothing.
procedure CoopShareTeamPirateRank;

// The script function DText (Append False) or DAddText (True) of Script (a TScript) gives the
// dialogue Text, as the screen shows it.
procedure TeamJournalText(Script: TObject; const Text: WideString; Append: Boolean);
// DAnswer, building Script's answer Index, gives it the text Text (a keyword answer included).
procedure TeamJournalAnswerBuilt(Script: TObject; Index: Integer; const Text: WideString);
// The human chose Script's answer Index (TScript.ExecuteDialogAnswer).
procedure TeamJournalAnswerChosen(Script: TObject; Index: Integer);

// Entries: a galaxy's CoopTeamJournal; Humans: its HumanPlayers.
procedure ClearTeamJournal(Entries: TList);
procedure SaveTeamJournal(Buffer: TBufEC; Entries: TList; Humans: TList);
procedure LoadTeamJournal(Buffer: TBufEC; Entries: TList; Humans: TList);

// The galaxy's records, nil without a galaxy.
function TeamJournalEntries: TList;

implementation

uses
  SysUtils,
  aConst,
  aGalaxy,
  aPlayer,
  aScript,
  EC_Str,
  GameDiagnostics,
  GlobalsV;

type
  TAnswerText = record
    Script: TObject;
    Index: Integer;
    Text: WideString;
  end;

var
  // The answers of the dialogue on screen as DAnswer built them (not saved).
  AnswerTexts: array of TAnswerText;
  // The record the last text went to and whether it ended with the character's text (so that
  // DAddText goes on with it); not saved: after a load a text starts a new paragraph.
  LastEntry: TTeamJournalEntry = nil;
  LastWasText: Boolean = False;

function BareName(const FileName: WideString): WideString;
begin
  Result := FileName;
  if Copy(Result, 1, 7) = 'Script.' then
    Delete(Result, 1, 7);
end;

function CoopTeamLineScript(const FileName: WideString): Boolean;
var
  Name: WideString;
begin
  Name := BareName(FileName);
  Result := ((Copy(Name, 1, 3) = 'PC_') and (Name <> 'PC_final') and (Name <> 'PC_part0'))
      or (Name = 'MS_Blazer') or (Name = 'MS_Keller') or (Name = 'MS_Terron');
end;

function TeamLineGroup(const FileName: WideString): WideString;
var
  Name: WideString;
begin
  Name := BareName(FileName);
  if Copy(Name, 1, 7) = 'PC_part' then
    Result := 'pirate'
  else if Copy(Name, 1, 6) = 'PC_pla' then
    Result := 'ruler'
  else
    Result := Name;
end;

function CoopTeamLineOpenTo(const FileName: WideString; Human: TObject): Boolean;
var
  Name: WideString;
  Step, NeededRank: Integer;
begin
  Result := True;
  if not (Human is TPlayer) then
    Exit;
  Name := BareName(FileName);
  if Copy(Name, 1, 7) = 'PC_part' then
  begin
    Step := StrToIntDef(string(Copy(Name, 8, MaxInt)), 0);
    if Step < 1 then
      Exit;
    NeededRank := Step - 1;
  end
  else if Copy(Name, 1, 6) = 'PC_pla' then
    NeededRank := 5
  else
    Exit;
  Result := TPlayer(Human).PirateClanReal and (Integer(TPlayer(Human).PirateRank) >= NeededRank);
end;

function CoopTeamLineClaimable(const FileName: WideString): Boolean;
var
  Name: WideString;
begin
  Name := BareName(FileName);
  Result := CoopTeamLineScript(Name) and (Copy(Name, 1, 3) = 'PC_') and (Name <> 'PC_part0');
end;

procedure CoopShareTeamPirateRank;
var
  I, TeamRank: Integer;
  Human: TPlayer;
begin
  if (Galaxy = nil) or (Galaxy.HumanPlayers.Count < 2) then
    Exit;
  // All humans are one team until the teams of PvP exist.
  TeamRank := 0;
  for I := 0 to Galaxy.HumanPlayers.Count - 1 do
    if Integer(TPlayer(Galaxy.HumanPlayers[I]).PirateRank) > TeamRank then
      TeamRank := TPlayer(Galaxy.HumanPlayers[I]).PirateRank;
  for I := 0 to Galaxy.HumanPlayers.Count - 1 do
  begin
    Human := TPlayer(Galaxy.HumanPlayers[I]);
    if Human.CoopEnded or not Human.PirateClanReal or (Integer(Human.PirateRank) >= TeamRank) then
      Continue;
    LogGameMessage(gllInfo, 'script', Human.Name + ': the team''s pirate rank ' + IntToStr(TeamRank)
        + ' (was ' + IntToStr(Human.PirateRank) + ')');
    Human.PirateRank := TeamRank;
    // Checklist p6-ratings: the BARON achievement of a team rank.
    Human.AchievementStats.CheckBaronAchievement;
  end;
end;

function TeamLineTitle(const Group: WideString): WideString;
begin
  if Group = 'pirate' then
    Result := LocalizedText('Coop.LinePirate')
  else if Group = 'ruler' then
    Result := LocalizedText('Coop.LineRuler')
  else if Group = 'PC_fem_rangers' then
    Result := LocalizedText('Coop.LineWomen')
  else if Group = 'PC_destroyer' then
    Result := LocalizedText('Coop.LineDestroyer')
  else if Group = 'MS_Blazer' then
    Result := LocalizedText('Coop.LineBlazer')
  else if Group = 'MS_Keller' then
    Result := LocalizedText('Coop.LineKeller')
  else if Group = 'MS_Terron' then
    Result := LocalizedText('Coop.LineTerron')
  else
    Result := Group;
end;

function TeamJournalEntries: TList;
begin
  if Galaxy = nil then
    Result := nil
  else
    Result := Galaxy.CoopTeamJournal;
end;

// The human talking now, nil when nothing is to be written (one human, no galaxy, not a team
// line's script).
function TalkingHuman(Script: TObject): TPlayer;
begin
  Result := nil;
  if (Script = nil) or (Galaxy = nil) or (Galaxy.HumanPlayers.Count < 2) then
    Exit;
  if not CoopTeamLineScript(TScript(Script).ScriptFileName) then
    Exit;
  Result := GetPlayer;
  if (Result = nil) or (Galaxy.HumanPlayers.IndexOf(Result) < 0) then
    Result := nil;
end;

function PlaceOf(Human: TPlayer): WideString;
begin
  Result := '';
  if Human.CurrentStar <> nil then
    Result := Human.CurrentStar.Name;
  if Human.IsDockedToShip and (Human.DockedTo <> nil) then
    Result := Result + ', ' + Human.DockedTo.GetFullName(' ')
  else if Human.IsOnPlanet and (Human.CurrentPlanet <> nil) then
    Result := Result + ', ' + Human.CurrentPlanet.Name;
end;

// The record of this talk: the last one if it is the same line's, human's and day's, else new.
function TalkEntry(Script: TObject; Human: TPlayer): TTeamJournalEntry;
var
  Entries: TList;
begin
  Result := nil;
  Entries := Galaxy.CoopTeamJournal;
  if Entries.Count > 0 then
  begin
    Result := TTeamJournalEntry(Entries[Entries.Count - 1]);
    if (Result.Template = TScript(Script).ScriptFileName) and (Result.Leader = Human)
        and (Result.Turn = Galaxy.CurrentTurn) then
      Exit;
  end;
  Result := TTeamJournalEntry.Create;
  Result.Template := TScript(Script).ScriptFileName;
  Result.Leader := Human;
  Result.Turn := Galaxy.CurrentTurn;
  Result.Place := PlaceOf(Human);
  Result.Text := '';
  Entries.Add(Result);
  while Entries.Count > MaxTeamJournalEntries do
  begin
    if Entries[0] = Pointer(LastEntry) then
      LastEntry := nil;
    TTeamJournalEntry(Entries[0]).Free;
    Entries.Delete(0);
  end;
  LastWasText := False;
end;

procedure AddParagraph(Entry: TTeamJournalEntry; const Text: WideString);
begin
  if Length(Entry.Text) + Length(Text) > MaxTeamJournalEntryLength then
    Exit;
  if Entry.Text <> '' then
    Entry.Text := Entry.Text + #13#10 + ' ' + #13#10;
  Entry.Text := Entry.Text + Text;
end;

// The text of the last paragraph (after the last empty line).
function LastParagraph(const Text: WideString): WideString;
var
  I: Integer;
begin
  I := Length(Text) - 3;
  while I >= 1 do
  begin
    if (Text[I] = #13) and (Text[I + 1] = #10) and (Text[I + 2] = ' ') and (Text[I + 3] = #13) then
      Exit(Copy(Text, I + 5, MaxInt));
    Dec(I);
  end;
  Result := Text;
end;

procedure TeamJournalText(Script: TObject; const Text: WideString; Append: Boolean);
var
  Human: TPlayer;
  Entry: TTeamJournalEntry;
begin
  Human := TalkingHuman(Script);
  if (Human = nil) or (Trim(Text) = '') then
    Exit;
  Entry := TalkEntry(Script, Human);
  if Append and LastWasText and (Entry = LastEntry) then
  begin
    if Length(Entry.Text) + Length(Text) <= MaxTeamJournalEntryLength then
      Entry.Text := Entry.Text + Text;
  end
  else if LastWasText and (Entry = LastEntry) and (LastParagraph(Entry.Text) = Text) then
    // The same text shown again (the screen redrawn).
  else
    AddParagraph(Entry, Text);
  LastEntry := Entry;
  LastWasText := True;
end;

procedure TeamJournalAnswerBuilt(Script: TObject; Index: Integer; const Text: WideString);
var
  I: Integer;
begin
  if TalkingHuman(Script) = nil then
    Exit;
  for I := 0 to High(AnswerTexts) do
    if (AnswerTexts[I].Script = Script) and (AnswerTexts[I].Index = Index) then
    begin
      AnswerTexts[I].Text := Text;
      Exit;
    end;
  if Length(AnswerTexts) >= 256 then
    SetLength(AnswerTexts, 0);
  I := Length(AnswerTexts);
  SetLength(AnswerTexts, I + 1);
  AnswerTexts[I].Script := Script;
  AnswerTexts[I].Index := Index;
  AnswerTexts[I].Text := Text;
end;

// What the screen shows of an answer's text: after the keyword and its '~', nothing for a bare
// keyword.
function ShownAnswer(const Text: WideString): WideString;
var
  Tilde: Integer;
begin
  Tilde := Pos('~', Text);
  if Tilde > 0 then
    Exit(Trim(Copy(Text, Tilde + 1, MaxInt)));
  if (Pos(' ', Text) = 0) and (LowerCase(AnsiString(Text)) = AnsiString(Text)) then
    Exit('');  // a keyword: continue, main, exit...
  Result := Trim(Text);
end;

procedure TeamJournalAnswerChosen(Script: TObject; Index: Integer);
var
  I: Integer;
  Human: TPlayer;
  Text: WideString;
  Entry: TTeamJournalEntry;
begin
  Human := TalkingHuman(Script);
  if Human = nil then
    Exit;
  Text := '';
  for I := 0 to High(AnswerTexts) do
    if (AnswerTexts[I].Script = Script) and (AnswerTexts[I].Index = Index) then
      Text := ShownAnswer(AnswerTexts[I].Text);
  if Text = '' then
    Exit;
  Entry := TalkEntry(Script, Human);
  AddParagraph(Entry, '- ' + Human.Name + ': ' + Text);
  LastEntry := Entry;
  LastWasText := False;
end;

procedure ClearTeamJournal(Entries: TList);
var
  I: Integer;
begin
  LastEntry := nil;
  LastWasText := False;
  SetLength(AnswerTexts, 0);
  if Entries = nil then
    Exit;
  for I := 0 to Entries.Count - 1 do
    TTeamJournalEntry(Entries[I]).Free;
  Entries.Clear;
end;

procedure SaveTeamJournal(Buffer: TBufEC; Entries: TList; Humans: TList);
var
  I: Integer;
  Entry: TTeamJournalEntry;
begin
  Buffer.AddInt32(Entries.Count);
  for I := 0 to Entries.Count - 1 do
  begin
    Entry := TTeamJournalEntry(Entries[I]);
    Buffer.AddWideStringZ(Entry.Template);
    Buffer.AddByte(Byte(Humans.IndexOf(Entry.Leader) + 1));
    Buffer.AddInt32(Entry.Turn);
    Buffer.AddWideStringZ(Entry.Place);
    Buffer.AddWideStringZ(Entry.Text);
  end;
end;

procedure LoadTeamJournal(Buffer: TBufEC; Entries: TList; Humans: TList);
var
  I, Count, Leader: Integer;
  Entry: TTeamJournalEntry;
begin
  ClearTeamJournal(Entries);
  Count := Buffer.GetInt32;
  if (Count < 0) or (Count > MaxTeamJournalEntries) then
    raise EAbort.Create('Err in human players load: team journal');
  for I := 0 to Count - 1 do
  begin
    Entry := TTeamJournalEntry.Create;
    Entries.Add(Entry);
    Entry.Template := Buffer.ReadWideString;
    Leader := Buffer.GetByte;
    if Leader > Humans.Count then
      raise EAbort.Create('Err in human players load: team journal leader');
    if Leader > 0 then
      Entry.Leader := Humans[Leader - 1];
    Entry.Turn := Buffer.GetInt32;
    Entry.Place := Buffer.ReadWideString;
    Entry.Text := Buffer.ReadWideString;
  end;
end;

end.
