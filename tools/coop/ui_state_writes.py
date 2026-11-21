"""Which UI screens change game state directly (checklist item r-ui).

Collects the methods of game classes (source/game, source/script), then lists, per
screen, every call of a method that is not a pure query and every assignment to a field
of a game object. Each such place becomes a command the client sends to the host.

Usage: python tools/coop/ui_state_writes.py [--detail FILE]   (from the repository root)
"""

import argparse
import re
import sys
from collections import Counter, defaultdict
from pathlib import Path

SRC = Path("source")
GAME_DIRS = [SRC / "game", SRC / "script"]
SCREENS = sorted((SRC / "screens").glob("*.pas")) + [
    SRC / "quests/fPlanetQuest.pas", SRC / "arcade/ab_MainForm.pas"]

DECL = re.compile(r"^\s+(?:class\s+)?(?:procedure|function)\s+(\w+)", re.I)
ROUTINE = re.compile(r"^(?:class\s+)?(?:procedure|function|constructor|destructor)\s+([\w.]+)", re.I)
QUERY = re.compile(
    r"^(Get|Is|Can|Has|Find|Count|Calc|Compute|Lookup|Estimate|Format|Build\w*Text|"
    r"Classify|Select|Choose|Check\w*Allowed|In[A-Z]|Are|Was|Should|Needs|Resolve|"
    r"Shop\w*Price|Rel(ation)?\w*To|Id\b|IdTo|Text|Name|Load\w*Image|Queue\w*Load)", )
# Same-named widget methods and presentation-only refreshes.
NOISE = {
    "SetPosition", "SetSize", "SetText", "SetImagePath", "Clear", "Add", "AddData",
    "ContainsPoint", "Run", "Init", "Execute", "Delete", "Insert", "Free", "Show", "Hide",
    "Draw", "Paint", "Update", "SetSequenceFrameIndex", "ReleaseItemGraphics",
    "RebuildShipMovementPaths", "GenerateSpaceBackground", "RefreshSpaceObjectPositions",
    "RefreshStorageBubbles", "OpenSpaceScene", "SaveToBuffer", "LoadFromBuffer",
    "ReplaceInfoTokens", "DisplayScale", "AwardVisibleCount", "ScoreScreenDismissed",
}
# Anti-tamper checksums around state edits: counted apart, removed with the anti-cheat.
INTEGRITY = re.compile(r"(Prime|Check)IntegrityChecksum")
# Writes that do not go through a method of a game class.
EXTRA_WRITES = re.compile(
    r"\b(CalculateGalaxyTurnAndWait|CalculatePlayerStarTurnAndWait|"
    r"QueueGalaxyTurnCalculation|QueuePlayerStarTurnCalculation|SetPlayer|AddGalaxyEvent|"
    r"RunActionCode|RunItemConfigActionCode)\b")
FIELD_WRITE = re.compile(
    r"\b(GetPlayer|Player|Ship|Planet|Galaxy|Ruins|Star|Item|Target|Station)"
    r"((?:\.\w+(?:\[[^\]]*\])?)+)\s*:=")
# Fields that only a screen uses (selection, scroll, cached UI state).
UI_FIELDS = re.compile(r"\.(Graphic|FilmObject|ScreenPosition|Selected\w*|UI\w*|Visible)\b")


def game_methods():
    names = set()
    for d in GAME_DIRS:
        for p in d.glob("*.pas"):
            text = p.read_text(encoding="utf-8", errors="replace")
            head = text.split("\nimplementation", 1)[0]
            for line in head.splitlines():
                m = DECL.match(line)
                if m:
                    names.add(m.group(1))
    return names


def scan(path, methods):
    call = re.compile(r"\.(\w+)\s*(\(|;|\s+then\b|\s*$)")
    routine = "<unit>"
    out = []
    for n, line in enumerate(path.read_text(encoding="utf-8", errors="replace").splitlines(), 1):
        m = ROUTINE.match(line)
        if m:
            routine = m.group(1)
        code = re.sub(r"//.*", "", line)
        if not code.strip():
            continue
        for c in call.finditer(code):
            name = c.group(1)
            if name == "IndexOf":
                continue
            if INTEGRITY.match(name):
                out.append((routine, n, "integrity", name, line.strip()))
            elif name in methods and name not in NOISE and not QUERY.match(name):
                out.append((routine, n, "call", name, line.strip()))
        f = FIELD_WRITE.search(code)
        if f and not UI_FIELDS.search(f.group(2)) and f.group(2).split(".")[-1] not in NOISE:
            out.append((routine, n, "field", f.group(1) + f.group(2), line.strip()))
        e = EXTRA_WRITES.search(code)
        if e:
            out.append((routine, n, "turn" if "Turn" in e.group(1) else "call", e.group(1), line.strip()))
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--detail", help="print every write in this screen (file name)")
    ap.add_argument("--markdown", action="store_true", help="print a routine table per screen")
    args = ap.parse_args()
    methods = game_methods()
    print(f"game methods known: {len(methods)}")
    print(f"{'screen':28} {'writes':>6} {'routines':>8} {'checks':>6}  most used")
    for p in SCREENS:
        allrows = scan(p, methods)
        checks = sum(1 for r in allrows if r[2] == "integrity")
        rows = [r for r in allrows if r[2] != "integrity"]
        if args.detail and p.name == args.detail:
            for r in rows:
                print(f"  {r[1]:>6} {r[0]:45} {r[2]:5} {r[3]:35} {r[4][:90]}")
        if not rows:
            continue
        routines = {r[0] for r in rows}
        top = Counter(r[3].split('.')[-1] if r[2] == "field" else r[3] for r in rows).most_common(6)
        print(f"{p.name:28} {len(rows):6} {len(routines):8} {checks:6}  " + ", ".join(f"{k} {v}" for k, v in top))
    if args.markdown:
        for p in SCREENS:
            rows = [r for r in scan(p, methods) if r[2] != "integrity" and r[3] != "IndexOf"]
            if not rows:
                continue
            per = defaultdict(list)
            for r in rows:
                per[r[0]].append(r)
            print(f"\n### {p.relative_to(SRC).as_posix()}\n")
            print("| Routine | Line | Writes | Operations |\n|---|---|---|---|")
            for routine, rs in sorted(per.items(), key=lambda kv: kv[1][0][1]):
                ops = Counter(x[3].split(".")[-1] if x[2] == "field" else x[3] for x in rs)
                text = ", ".join(k if v == 1 else f"{k} x{v}" for k, v in ops.most_common(6))
                print(f"| `{routine}` | {rs[0][1]} | {len(rs)} | {text} |")
    return 0


if __name__ == "__main__":
    sys.exit(main())
