unit CoopNotes;

{$I GameOptions.inc}

// A network guest's own notes (checklist p13-bubbles): what its player does with the message bubbles
// (closes, reads, bookmarks) and with the journal happens in the guest's copy of the galaxy, and the next
// day's copy came from the host without it: closed bubbles were back every day, their sound too.
//
// The guest looks at its box and journal now and then (NotesLook) and makes a change of every difference
// since the last look, wherever in the game's screens it was made. The changes go to the host, which
// does the same to that human's box; and the guest does them again on every galaxy it loads, as one or
// two may have been made before the host took them. All of them can be done twice.

interface

uses
  EC_Buf,
  Globals;

// A new session, or its end.
procedure NotesForget;
// Guest: Human's galaxy was loaded (its fingerprint taken already).
procedure NotesLoaded(Human: TObject);
// Guest: finds what changed since NotesLoaded or the last look.
procedure NotesLook(Human: TObject);
// Guest: the player closed this bubble, which goes from its box when its animation is over: a day may come first.
procedure NotesBubbleClosing(Entry: TMessagePlayer);
// Guest: the player wrote Text into its journal.
procedure NotesJournalAdded(const Text: WideString);
// Guest: the changes not sent yet, nil if none; the caller owns the buffer.
function NotesToSend: TBufEC;
// Guest: a new connection; what went over the last one may be lost with it.
procedure NotesSendAgain;
// Host: does a guest's changes; how many found what they change.
function NotesApply(Human: TObject; Changes: TBufEC): Integer;

var
  // Tests: changes made (guest) and done (host).
  NotesMade: Integer = 0;
  NotesDone: Integer = 0;

implementation

uses
  Classes,
  SysUtils,
  aGalaxy,
  aPlayer;

const
  noBubbleClosed = 1;
  noBubbleSeen = 2;     // Flags: 1 read, 2 its sound was played
  noBubbleAdded = 3;    // the player's bookmark
  noRecordAdded = 4;
  noRecordDeleted = 5;
  noNewsCleared = 6;    // up to the news Turn (its id)
  MaxChanges = 2000;
  // Galaxies loaded after a change was sent that may still be without it.
  KeepLoads = 4;

type
  TNoteChange = record
    Op, Kind, Flags: Byte;
    Turn: Integer;
    Key, Text: WideString;
    Sent: Boolean;
    Loads: Integer;
  end;

  TBubbleSeen = record
    Kind, Flags: Byte;
    Turn: Integer;
    Key, Text: WideString;
    Found: Boolean;
  end;

  TRecordSeen = record
    Turn: Integer;
    Text: WideString;
    Found: Boolean;
  end;

var
  Changes: array of TNoteChange;
  Bubbles: array of TBubbleSeen;
  Records: array of TRecordSeen;
  NewsSeen: Integer = 0;
  NewsLast: Integer = 0;
  Watched: TObject = nil;
  WatchedGalaxy: TObject = nil;

function FlagsOf(Entry: TMessagePlayer): Byte;
begin
  Result := Ord(Entry.WasRead) or (Ord(Entry.NotificationSoundPlayed) shl 1);
end;

function SameBubble(Entry: TMessagePlayer; Kind: Byte; Turn: Integer; const Key, Text: WideString): Boolean;
begin
  // A tip's day becomes the day it was read (TfPanelMain).
  Result := (Ord(Entry.Kind) = Kind) and ((Entry.Turn = Turn) or (Entry.Kind = pmTip)) and (Entry.Key = Key)
      and (Entry.Text = Text);
end;

function LastNewsId(Human: TPlayer): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to Human.NewsEntries.Count - 1 do
    if Integer(PPlanetNewsEntry(Human.NewsEntries[I]).Id) > Result then
      Result := Integer(PPlanetNewsEntry(Human.NewsEntries[I]).Id);
end;

procedure RememberNow(Human: TPlayer);
var
  Entry: TMessagePlayer;
  I, Count: Integer;
begin
  Watched := Human;
  WatchedGalaxy := Galaxy;
  PersistentPlayerMessageLock.Enter;
  try
    Count := 0;
    Entry := PlayerMessageBox(Human).First;
    while Entry <> nil do
    begin
      Inc(Count);
      Entry := Entry.Next;
    end;
    SetLength(Bubbles, Count);
    I := 0;
    Entry := PlayerMessageBox(Human).First;
    while Entry <> nil do
    begin
      Bubbles[I].Kind := Ord(Entry.Kind);
      Bubbles[I].Flags := FlagsOf(Entry);
      Bubbles[I].Turn := Entry.Turn;
      Bubbles[I].Key := Entry.Key;
      Bubbles[I].Text := Entry.Text;
      Inc(I);
      Entry := Entry.Next;
    end;
  finally
    PersistentPlayerMessageLock.Leave;
  end;
  SetLength(Records, Human.JournalRecords.Count);
  for I := 0 to High(Records) do
  begin
    Records[I].Turn := TJournalRecord(Human.JournalRecords[I]).DateTurn;
    Records[I].Text := TJournalRecord(Human.JournalRecords[I]).Text;
  end;
  NewsSeen := Human.NewsEntries.Count;
  NewsLast := LastNewsId(Human);
end;

procedure AddChange(Op, Kind, Flags: Byte; Turn: Integer; const Key, Text: WideString);
var
  Index: Integer;
begin
  Index := Length(Changes);
  SetLength(Changes, Index + 1);
  Changes[Index].Op := Op;
  Changes[Index].Kind := Kind;
  Changes[Index].Flags := Flags;
  Changes[Index].Turn := Turn;
  Changes[Index].Key := Key;
  Changes[Index].Text := Text;
  Changes[Index].Sent := False;
  Changes[Index].Loads := 0;
  Inc(NotesMade);
end;

function DoChange(Human: TPlayer; Op, Kind, Flags: Byte; Turn: Integer; const Key, Text: WideString): Boolean;
var
  Entry: TMessagePlayer;
  Note: TJournalRecord;
  I: Integer;
begin
  Result := False;
  case Op of
    noBubbleClosed, noBubbleSeen, noBubbleAdded:
    begin
      PersistentPlayerMessageLock.Enter;
      try
        Entry := PlayerMessageBox(Human).First;
        while (Entry <> nil) and not SameBubble(Entry, Kind, Turn, Key, Text) do
          Entry := Entry.Next;
        if Op = noBubbleAdded then
        begin
          if (Entry <> nil) or (Kind <> Ord(pmUserNote)) then
            Exit;
          Entry := AddOrUpdatePlayerBubbleFor(Human, pmUserNote, Turn, Text, Key);
          if Entry <> nil then
            Entry.NotificationSoundPlayed := True;
          Exit(True);
        end;
        if Entry = nil then
          Exit;
        if Op = noBubbleClosed then
          RemovePersistentPlayerMessageFor(Human, Entry, True)
        else
        begin
          Entry.WasRead := Entry.WasRead or (Flags and 1 <> 0);
          Entry.Turn := Turn;
          Entry.NotificationSoundPlayed := Entry.NotificationSoundPlayed or (Flags and 2 <> 0);
        end;
        Result := True;
      finally
        PersistentPlayerMessageLock.Leave;
      end;
    end;
    noRecordAdded, noRecordDeleted:
    begin
      I := Human.JournalRecords.Count - 1;
      while (I >= 0) and ((TJournalRecord(Human.JournalRecords[I]).DateTurn <> Turn)
          or (TJournalRecord(Human.JournalRecords[I]).Text <> Text)) do
        Dec(I);
      if (Op = noRecordDeleted) and (I >= 0) then
      begin
        Human.DeleteJournalRecord(I);
        Result := True;
      end
      else if (Op = noRecordAdded) and (I < 0) then
      begin
        Note := TJournalRecord.Create;
        Note.Text := Text;
        Note.DateTurn := Turn;
        Human.JournalRecords.Add(Note);
        Result := True;
      end;
    end;
    noNewsCleared:
      for I := Human.NewsEntries.Count - 1 downto 0 do
        if Integer(PPlanetNewsEntry(Human.NewsEntries[I]).Id) <= Turn then
        begin
          Dispose(PPlanetNewsEntry(Human.NewsEntries[I]));
          Human.NewsEntries.Delete(I);
          Result := True;
        end;
  end;
end;

procedure NotesForget;
begin
  SetLength(Changes, 0);
  SetLength(Bubbles, 0);
  SetLength(Records, 0);
  Watched := nil;
  WatchedGalaxy := nil;
end;

procedure NotesLoaded(Human: TObject);
var
  I, Kept: Integer;
begin
  Watched := nil;
  if not (Human is TPlayer) then
    Exit;
  Kept := 0;
  for I := 0 to High(Changes) do
  begin
    DoChange(TPlayer(Human), Changes[I].Op, Changes[I].Kind, Changes[I].Flags, Changes[I].Turn, Changes[I].Key, Changes[I].Text);
    if Changes[I].Sent then
      Inc(Changes[I].Loads);
    if Changes[I].Loads < KeepLoads then
    begin
      if Kept <> I then
        Changes[Kept] := Changes[I];
      Inc(Kept);
    end;
  end;
  SetLength(Changes, Kept);
  RememberNow(TPlayer(Human));
end;

procedure NotesLook(Human: TObject);
var
  Own: TPlayer;
  Entry: TMessagePlayer;
  I, J, Count: Integer;
  Different: Boolean;
begin
  if (Watched = nil) or (Human <> Watched) or (WatchedGalaxy <> TObject(Galaxy)) then
    Exit;
  Own := TPlayer(Human);
  // Mostly nothing changed: the same bubbles in the same order.
  Different := (Own.JournalRecords.Count <> Length(Records)) or (Own.NewsEntries.Count <> NewsSeen);
  Count := Length(Changes);
  PersistentPlayerMessageLock.Enter;
  try
    I := 0;
    Entry := PlayerMessageBox(Own).First;
    while (Entry <> nil) and not Different do
    begin
      Different := (I > High(Bubbles)) or (Bubbles[I].Flags <> FlagsOf(Entry))
          or not SameBubble(Entry, Bubbles[I].Kind, Bubbles[I].Turn, Bubbles[I].Key, Bubbles[I].Text);
      Inc(I);
      Entry := Entry.Next;
    end;
    if not Different and (I = Length(Bubbles)) then
      Exit;
    for I := 0 to High(Bubbles) do
      Bubbles[I].Found := False;
    Entry := PlayerMessageBox(Own).First;
    while Entry <> nil do
    begin
      J := High(Bubbles);
      while (J >= 0) and (Bubbles[J].Found
          or not SameBubble(Entry, Bubbles[J].Kind, Bubbles[J].Turn, Bubbles[J].Key, Bubbles[J].Text)) do
        Dec(J);
      if J >= 0 then
      begin
        Bubbles[J].Found := True;
        if FlagsOf(Entry) and not Bubbles[J].Flags <> 0 then
          AddChange(noBubbleSeen, Bubbles[J].Kind, FlagsOf(Entry), Entry.Turn, Entry.Key, Entry.Text);
      end
      // Any other new bubble is a script's or a command's, which the host repeats itself.
      else if Entry.Kind = pmUserNote then
        AddChange(noBubbleAdded, Ord(Entry.Kind), 0, Entry.Turn, Entry.Key, Entry.Text);
      Entry := Entry.Next;
    end;
    for I := 0 to High(Bubbles) do
      // A storage's or a quest's bubble is the game's own to take away.
      if not Bubbles[I].Found and not (TPlayerMessageKind(Bubbles[I].Kind) in [pmQuestActive, pmStorage]) then
        AddChange(noBubbleClosed, Bubbles[I].Kind, 0, Bubbles[I].Turn, Bubbles[I].Key, Bubbles[I].Text);
  finally
    PersistentPlayerMessageLock.Leave;
  end;
  for I := 0 to High(Records) do
    Records[I].Found := False;
  for J := 0 to Own.JournalRecords.Count - 1 do
    for I := 0 to High(Records) do
      if not Records[I].Found and (Records[I].Turn = TJournalRecord(Own.JournalRecords[J]).DateTurn)
          and (Records[I].Text = TJournalRecord(Own.JournalRecords[J]).Text) then
      begin
        Records[I].Found := True;
        Break;
      end;
  for I := 0 to High(Records) do
    if not Records[I].Found then
      AddChange(noRecordDeleted, 0, 0, Records[I].Turn, '', Records[I].Text);
  if (NewsSeen > 0) and (Own.NewsEntries.Count = 0) then
    AddChange(noNewsCleared, 0, 0, NewsLast, '', '');
  if (Length(Changes) <> Count) or Different or (Length(Bubbles) > 0) then
    RememberNow(Own);
end;

procedure NotesBubbleClosing(Entry: TMessagePlayer);
begin
  if (Watched <> nil) and (WatchedGalaxy = TObject(Galaxy)) then
    AddChange(noBubbleClosed, Ord(Entry.Kind), 0, Entry.Turn, Entry.Key, Entry.Text);
end;

procedure NotesJournalAdded(const Text: WideString);
begin
  if Watched <> nil then
    AddChange(noRecordAdded, 0, 0, Galaxy.CurrentTurn, '', Text);
end;

function NotesToSend: TBufEC;
var
  I, Count: Integer;
begin
  Result := nil;
  Count := 0;
  for I := 0 to High(Changes) do
    if not Changes[I].Sent and (Count < MaxChanges) then
      Inc(Count);
  if Count = 0 then
    Exit;
  Result := TBufEC.Create;
  Result.AddWord(Count);
  for I := 0 to High(Changes) do
    if not Changes[I].Sent and (Count > 0) then
    begin
      Result.AddByte(Changes[I].Op);
      Result.AddByte(Changes[I].Kind);
      Result.AddByte(Changes[I].Flags);
      Result.AddInt32(Changes[I].Turn);
      Result.AddWideStringZ(Changes[I].Key);
      Result.AddWideStringZ(Changes[I].Text);
      Changes[I].Sent := True;
      Dec(Count);
    end;
end;

procedure NotesSendAgain;
var
  I: Integer;
begin
  for I := 0 to High(Changes) do
  begin
    Changes[I].Sent := False;
    Changes[I].Loads := 0;
  end;
end;

function NotesApply(Human: TObject; Changes: TBufEC): Integer;
var
  I, Count, Turn: Integer;
  Op, Kind, Flags: Byte;
  Key, Text: WideString;
begin
  Result := 0;
  Count := Changes.GetWord;
  if Count > MaxChanges then
    raise EAbort.Create('too many note changes');
  for I := 1 to Count do
  begin
    Op := Changes.GetByte;
    Kind := Changes.GetByte;
    Flags := Changes.GetByte;
    Turn := Changes.GetInt32;
    Key := Changes.ReadWideString;
    Text := Changes.ReadWideString;
    if (Human is TPlayer) and DoChange(TPlayer(Human), Op, Kind, Flags, Turn, Key, Text) then
      Inc(Result);
  end;
  Inc(NotesDone, Result);
end;

end.
