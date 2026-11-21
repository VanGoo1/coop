"""One-off refactor (p1-separate): one message-bubble list per human player.

Globals.pas kept a single list (FirstPersistentPlayerMessage/LastPersistentPlayerMessage).
Each list routine becomes <Name>In(Box, ...) working on a TPlayerMessageBox; the original
names stay as wrappers over the active player's box (PlayerMessages) and <Name>For(Player,
...) wrappers address one player's box. Run once from the repository root."""
import re
from pathlib import Path

P = Path("source/Globals.pas")
s = P.read_bytes().decode("latin-1").replace("\r\n", "\n")

NAMES = ["ClearPersistentPlayerMessages", "CountPersistentPlayerMessages", "IsPersistentPlayerMessageQueued",
         "RemovePersistentPlayerMessage", "RemovePlayerMessagesExceptKinds", "FindPlayerBubbleByText",
         "FindPlayerBubbleByKey", "RemovePlayerBubbleByKey", "RemovePlayerBubblePages",
         "FindPlayerMessageExceptKinds", "CreatePersistentPlayerMessage", "AddOrUpdatePlayerBubble",
         "PruneExpiredPersistentPlayerMessages"]


def one(old, new, text):
    assert text.count(old) == 1, (text.count(old), old[:70])
    return text.replace(old, new, 1)


# --- interface: the box type, the globals, the new routines
s = one("""    function GetPressedImageName: WideString;
  end;

var
""", """    function GetPressedImageName: WideString;
  end;

  // Co-op: the message bubbles of one human player (radio, news, quests, storage...).
  // Owner is the TPlayer; the unassigned box (Owner nil) holds messages while no player is
  // active, e.g. those read from a save before its galaxy, and hands them to the next one.
  TPlayerMessageBox = class(TObject)
    Owner: TObject;
    First: TMessagePlayer;
    Last: TMessagePlayer;
  end;

var
""", s)
s = one("""  FirstPersistentPlayerMessage: TMessagePlayer;

  LastPersistentPlayerMessage: TMessagePlayer;
""", """  // The active player's box: the UI and the original single-list routines use it.
  PlayerMessages: TPlayerMessageBox;

  UnassignedPlayerMessages: TPlayerMessageBox;
""", s)

iface_end = s.index("\nimplementation\n")
decls = {}
for name in NAMES:
    m = re.search(r"^(procedure|function) " + name + r"\b(\([^)]*\))?(: [A-Za-z]+)?;\n", s[:iface_end], re.M)
    assert m, name
    decls[name] = m
last_decl = max(m.end() for m in decls.values())


def params_of(m):
    return m.group(2)[1:-1] if m.group(2) else ""


def arg_names(params):
    names = []
    for group in params.split(";"):
        group = group.strip()
        if not group:
            continue
        group = re.sub(r"^(const|var)\s+", "", group)
        names += [n.strip() for n in group.split(":")[0].split(",")]
    return names


for_decls = []
for name in NAMES:
    m = decls[name]
    params = params_of(m)
    sep = "; " if params else ""
    for_decls.append(f"{m.group(1)} {name}For(Player: TObject{sep}{params}){m.group(3) or ''};\n")
s = s[:last_decl] + """
// Co-op: the box of one human player (created on first use); nil means the active one.
function PlayerMessageBox(Player: TObject): TPlayerMessageBox;

// Co-op: makes Player's box the active one (nil: the unassigned box). Messages waiting in
// the unassigned box move to the player's box, so a loaded save keeps its messages.
procedure SelectPlayerMessages(Player: TObject);

// Co-op: frees Player's box when the player object goes away. If no other player is active
// its messages stay visible in the unassigned box, as the single list did before.
procedure ReleasePlayerMessages(Player: TObject);

// Co-op: the same routines for the box of one player.
""" + "\n".join(for_decls) + s[last_decl:]

# --- implementation: turn each routine into <Name>In(Box, ...)
impl = s.index("\nimplementation\n")
head, body = s[:impl], s[impl:]
start = body.index("\nprocedure ClearPersistentPlayerMessages;")
end_m = re.search(r"\nprocedure PruneExpiredPersistentPlayerMessages;.*?\nend;\n", body, re.S)
region = body[start:end_m.end()]
for name in NAMES:
    region = re.sub(r"^(procedure|function) " + name + r"\b(\(?)",
                    lambda m: f"{m.group(1)} {name}In(Box: TPlayerMessageBox" + ("; " if m.group(2) else ")"),
                    region, flags=re.M)
region = region.replace("FirstPersistentPlayerMessage", "Box.First").replace("LastPersistentPlayerMessage", "Box.Last")
for name in NAMES:
    region = re.sub(r"(?<![A-Za-z_])" + name + r"\((?!Box: )", name + "In(Box, ", region)
region = one("      else if not GetPlayer.InNormalSpace and (Entry.Kind = pmRadio) then",
             "      else if not MessageBoxPlayer(Box).InNormalSpace and (Entry.Kind = pmRadio) then", region)
region = """
// Co-op: the player whose box this is; the unassigned box answers for the active player,
// as the single list did.
function MessageBoxPlayer(Box: TPlayerMessageBox): TPlayer;
begin
  if Box.Owner <> nil then
    Result := TPlayer(Box.Owner)
  else
    Result := GetPlayer;
end;
""" + region

wrappers = []
for name in NAMES:
    m = decls[name]
    params, kind, ret = params_of(m), m.group(1), m.group(3) or ""
    args = arg_names(params)
    call_tail = (", " + ", ".join(args)) if args else ""
    assign = "Result := " if kind == "function" else ""
    sep = "; " if params else ""
    header = f"{kind} {name}{'(' + params + ')' if params else ''}{ret};"
    wrappers.append(f"\n{header}\nbegin\n  {assign}{name}In(PlayerMessages{call_tail});\nend;\n")
    wrappers.append(f"\n{kind} {name}For(Player: TObject{sep}{params}){ret};\nbegin\n"
                    f"  {assign}{name}In(PlayerMessageBox(Player){call_tail});\nend;\n")
wrappers.append("""
var
  // Co-op: the boxes of all player objects that have one (TPlayerMessageBox, owned).
  PlayerMessageBoxes: TList;

function FindPlayerMessageBox(Player: TObject): TPlayerMessageBox;
var
  I: Integer;
begin
  for I := 0 to PlayerMessageBoxes.Count - 1 do
    if TPlayerMessageBox(PlayerMessageBoxes[I]).Owner = Player then
    begin
      Result := TPlayerMessageBox(PlayerMessageBoxes[I]);
      Exit;
    end;
  Result := nil;
end;

function PlayerMessageBox(Player: TObject): TPlayerMessageBox;
begin
  if Player = nil then
  begin
    Result := PlayerMessages;
    Exit;
  end;
  PersistentPlayerMessageLock.Enter;
  try
    Result := FindPlayerMessageBox(Player);
    if Result = nil then
    begin
      Result := TPlayerMessageBox.Create;
      Result.Owner := Player;
      PlayerMessageBoxes.Add(Result);
    end;
  finally
    PersistentPlayerMessageLock.Leave;
  end;
end;

// Appends all messages of Source to Target, leaving Source empty.
procedure MovePlayerMessages(Source, Target: TPlayerMessageBox);
begin
  if Source.First = nil then
    Exit;
  if Target.Last <> nil then
    Target.Last.Next := Source.First
  else
    Target.First := Source.First;
  Source.First.Prev := Target.Last;
  Target.Last := Source.Last;
  Source.First := nil;
  Source.Last := nil;
end;

procedure SelectPlayerMessages(Player: TObject);
var
  Box: TPlayerMessageBox;
begin
  PersistentPlayerMessageLock.Enter;
  try
    if Player = nil then
      Box := UnassignedPlayerMessages
    else
      Box := PlayerMessageBox(Player);
    if (PlayerMessages = UnassignedPlayerMessages) and (Box <> UnassignedPlayerMessages) then
      MovePlayerMessages(UnassignedPlayerMessages, Box);
    PlayerMessages := Box;
  finally
    PersistentPlayerMessageLock.Leave;
  end;
end;

procedure ReleasePlayerMessages(Player: TObject);
var
  Box: TPlayerMessageBox;
begin
  if Player = nil then
    Exit;
  PersistentPlayerMessageLock.Enter;
  try
    Box := FindPlayerMessageBox(Player);
    if Box = nil then
      Exit;
    if PlayerMessages = Box then
      PlayerMessages := UnassignedPlayerMessages;
    if (PlayerMessages = UnassignedPlayerMessages) and (UnassignedPlayerMessages.First = nil) then
      MovePlayerMessages(Box, UnassignedPlayerMessages)
    else
      ClearPersistentPlayerMessagesIn(Box);
    PlayerMessageBoxes.Remove(Box);
    Box.Free;
  finally
    PersistentPlayerMessageLock.Leave;
  end;
end;
""")
region = region + "".join(wrappers)
body = body[:start] + region + body[end_m.end():]
s = head + body

s = one("""  PersistentPlayerMessageLock := TCriticalSection.Create;
""", """  PersistentPlayerMessageLock := TCriticalSection.Create;
  UnassignedPlayerMessages := TPlayerMessageBox.Create;
  PlayerMessages := UnassignedPlayerMessages;
  PlayerMessageBoxes := TList.Create;
""", s)
s = one("""  if PersistentPlayerMessageLock <> nil then
  begin
    PersistentPlayerMessageLock.Free;""", """  if PlayerMessageBoxes <> nil then
  begin
    while PlayerMessageBoxes.Count > 0 do
      ReleasePlayerMessages(TPlayerMessageBox(PlayerMessageBoxes[0]).Owner);
    FreeAndNil(PlayerMessageBoxes);
    ClearPersistentPlayerMessagesIn(UnassignedPlayerMessages);
    FreeAndNil(UnassignedPlayerMessages);
    PlayerMessages := nil;
  end;
  if PersistentPlayerMessageLock <> nil then
  begin
    PersistentPlayerMessageLock.Free;""", s)
P.write_bytes(s.replace("\n", "\r\n").encode("latin-1"))

for f in ["source/game/aSaveLoad.pas", "source/screens/fPanelMain.pas"]:
    p = Path(f)
    t = p.read_bytes().decode("latin-1")
    t = t.replace("FirstPersistentPlayerMessage", "PlayerMessages.First").replace("LastPersistentPlayerMessage", "PlayerMessages.Last")
    p.write_bytes(t.encode("latin-1"))

p = Path("source/game/aPlayer.pas")
t = p.read_bytes().decode("latin-1").replace("\r\n", "\n")
t = one("""    CurrentPlayer := Player;
    // SetPlayer(nil) only clears""", """    CurrentPlayer := Player;
    SelectPlayerMessages(Player);
    // SetPlayer(nil) only clears""", t)
t = one("""    raise Exception.Create('SetActivePlayer: not a human player of the current galaxy');
  CurrentPlayer := Player;
""", """    raise Exception.Create('SetActivePlayer: not a human player of the current galaxy');
  CurrentPlayer := Player;
  SelectPlayerMessages(Player);
""", t)
p.write_bytes(t.replace("\n", "\r\n").encode("latin-1"))
print("done")
