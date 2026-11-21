"""p1-logic, group 1: turn "is it THE player?" into "is it A human?" where that is safe.

The original asks `GetPlayer = X` and then uses `GetPlayer.Y` meaning X. With several
humans this becomes `IsHumanPlayer(X)` and `TPlayer(X).Y`. This tool rewrites one `if`
statement at a time, and only when the meaning is unambiguous:

  * positive test: the condition is a conjunction (`and` at the top level) with one term
    `GetPlayer = X`. The terms after it and the `then` branch run only when X is the
    player. Terms before it and the `else` branch must not mention GetPlayer.
  * negative test: a disjunction (`or`) with one term `GetPlayer <> X`. The terms after
    it and the `else` branch run only when X is the player; the `then` branch must not
    mention GetPlayer, unless it is a bare `Exit` at the top of the routine body, in
    which case the rest of the routine is the player's part.

In the player's part every `GetPlayer` must be `GetPlayer.Y` (-> `TPlayer(X).Y`), the
same test on X again, a nil test (-> `X <> nil`) or the bare value (-> `TPlayer(X)`).
X must be `Self` or a plain (dotted) name, so evaluating it twice changes nothing.
Statements whose player part shows something to the player (messages, tips, screens,
sounds, achievements, the detailed star) or calls other *Player* helpers are left for the
per-player messages step. For one human, IsHumanPlayer(X) = (GetPlayer = X), so the
rewrite does not change single-player behaviour.

Usage (repository root):
  python tools/coop/getplayer_convert.py            list what would change
  python tools/coop/getplayer_convert.py --apply    rewrite source/game/{aShip,...}.pas
  python tools/coop/getplayer_convert.py --skipped  list skipped statements and why
"""
import argparse
import re
import sys
from collections import Counter
from pathlib import Path

FILES = ["aShip", "aGalaxy", "aRanger", "aNormalShip"]
SRC = Path("source/game")

# Shown to the player, or "the player" reached in another way: not safe to generalize.
PRESENT = re.compile(
    r"^(AddOrUpdatePlayerBubble|FindPlayerBubbleByKey|ShowPlayerTip|ShowPlayerTipOnce|"
    r"HasShownPlayerTip|CurrentScreenId|PlaySound|PlaySoundEffect|ScoreScreen|"
    r"AddGalaxyEvent|RefreshStorageBubbles|ShowMessageToPlayer|OpenPlayerConversation|"
    r"PlayerStar|PlayerStarDayPrepared|RequestedScreenId|AchievementStats|"
    r"ClearPersistentPlayerMessages|AddPersistentPlayerMessage)$|"
    r"Sound|Achievement|Camera|Hint|Message|Dialog|Talk|Player", re.IGNORECASE)
ALLOWED_PLAYER_WORDS = {"getplayer", "tplayer", "ishumanplayer"}

# Message-bubble routines that have a <Name>For(Player, ...) variant (Globals.pas, checklist
# p1-separate). Inside the branch for X they address X's own box.
TARGETED_MESSAGES = {n.lower(): n for n in (
    "AddOrUpdatePlayerBubble", "FindPlayerBubbleByKey", "FindPlayerBubbleByText", "RemovePlayerBubbleByKey",
    "RemovePlayerBubblePages", "FindPlayerMessageExceptKinds", "RemovePlayerMessagesExceptKinds")}


def top_level_args(p, open_i, close_i):
    """Number of top-level arguments between the parentheses at open_i and close_i."""
    if close_i == open_i + 1:
        return 0
    depth, count = 0, 1
    for j in range(open_i + 1, close_i):
        if p.t[j].text in "([":
            depth += 1
        elif p.t[j].text in ")]":
            depth -= 1
        elif p.t[j].text == "," and depth == 0:
            count += 1
    return count

KEYWORDS = {"begin", "end", "if", "then", "else", "case", "try", "repeat", "until", "for",
            "while", "with", "do", "and", "or", "not", "asm", "of", "except", "finally"}

TOKEN = re.compile(
    r"(?P<ws>\s+)|(?P<comment>//[^\n]*|\{[^}]*\}|\(\*.*?\*\))|(?P<str>'(?:[^']|'')*')|"
    r"(?P<word>[A-Za-z_]\w*)|(?P<num>\$[0-9A-Fa-f]+|\d+(?:\.\d+)?(?:[eE][+-]?\d+)?)|"
    r"(?P<sym><>|<=|>=|:=|\.\.|[^\sA-Za-z_0-9])",
    re.S)


class Tok:
    __slots__ = ("kind", "text", "low", "start", "end")

    def __init__(self, kind, text, start):
        self.kind, self.text, self.start = kind, text, start
        self.end = start + len(text)
        self.low = text.lower()


def tokenize(text):
    out = []
    for m in TOKEN.finditer(text):
        kind = m.lastgroup
        if kind in ("ws", "comment"):
            continue
        out.append(Tok(kind, m.group(), m.start()))
    return out


class Parser:
    """Just enough Pascal statement structure to find branches and their extents."""

    def __init__(self, toks):
        self.t = toks

    def low(self, i):
        return self.t[i].low if i < len(self.t) else ""

    def match_end(self, i):
        """i at begin/case/try/asm/record: index of the matching `end`."""
        depth = 0
        while i < len(self.t):
            w = self.t[i].low if self.t[i].kind == "word" else ""
            if w in ("begin", "case", "try", "asm", "record"):
                depth += 1
            elif w == "end":
                depth -= 1
                if depth == 0:
                    return i
            i += 1
        raise ValueError("unbalanced begin/end")

    def simple_end(self, i):
        """End (exclusive) of a simple statement or expression starting at i."""
        depth = 0
        while i < len(self.t):
            tk = self.t[i]
            if tk.text in "([":
                depth += 1
            elif tk.text in ")]":
                if depth == 0:
                    return i
                depth -= 1
            elif depth == 0 and (tk.text == ";" or tk.low in ("end", "else", "until", "except", "finally")):
                return i
            elif tk.kind == "word" and tk.low in ("begin", "case", "try"):
                i = self.match_end(i)
            i += 1
        return i

    def find_word(self, i, word):
        depth = 0
        while i < len(self.t):
            tk = self.t[i]
            if tk.text in "([":
                depth += 1
            elif tk.text in ")]":
                depth -= 1
            elif depth == 0 and tk.kind == "word" and tk.low == word:
                return i
            i += 1
        raise ValueError("missing " + word)

    def statement(self, i):
        """Parse one statement at i; return (end_exclusive, info)."""
        w = self.low(i)
        if w == "begin":
            return self.match_end(i) + 1, None
        if w in ("case", "try", "asm"):
            return self.match_end(i) + 1, None
        if w == "if":
            then = self.find_word(i + 1, "then")
            then_end, _ = self.statement(then + 1)
            info = {"if": i, "then": then, "then_end": then_end, "else": None, "else_end": None}
            j = then_end
            if self.low(j) == "else":
                else_end, _ = self.statement(j + 1)
                info["else"], info["else_end"] = j, else_end
                j = else_end
            return j, info
        if w in ("for", "while", "with"):
            do = self.find_word(i + 1, "do")
            return self.statement(do + 1)[0], None
        if w == "repeat":
            depth, j = 0, i
            while j < len(self.t):
                if self.low(j) == "repeat":
                    depth += 1
                elif self.low(j) == "until":
                    depth -= 1
                    if depth == 0:
                        break
                j += 1
            return self.simple_end(j + 1), None
        if self.low(i) in (";",) or i >= len(self.t):
            return i, None
        return self.simple_end(i), None


def collect_ifs(p, lo, hi, out, top_level_body=None):
    """Walk statements in [lo, hi), recording every if statement with its context."""
    i = lo
    while i < hi:
        tk = p.t[i]
        if tk.text == ";":
            i += 1
            continue
        if tk.low in ("end", "until", "except", "finally"):
            i += 1
            continue
        if tk.low == "else":
            i += 1
            continue
        end, info = p.statement(i)
        if end <= i:
            i += 1
            continue
        if info is not None:
            info["body_end"] = top_level_body
            out.append(info)
        # Recurse into the statement's inner blocks.
        inner_lo = i + 1
        if p.low(i) == "if" and info is not None:
            collect_ifs(p, info["then"] + 1, info["then_end"], out)
            if info["else"] is not None:
                collect_ifs(p, info["else"] + 1, info["else_end"], out)
        elif p.low(i) in ("begin", "try", "repeat"):
            collect_ifs(p, inner_lo, end, out)
        elif p.low(i) == "case":
            # case X of label: stmt; ... end
            of = p.find_word(i + 1, "of")
            j = of + 1
            while j < end - 1:
                if p.t[j].text == ":" and p.t[j + 1].text != "=":
                    e, inf = p.statement(j + 1)
                    if inf is not None:
                        inf["body_end"] = None
                        out.append(inf)
                        collect_ifs(p, inf["then"] + 1, inf["then_end"], out)
                        if inf["else"] is not None:
                            collect_ifs(p, inf["else"] + 1, inf["else_end"], out)
                    else:
                        collect_ifs(p, j + 1, e, out)
                    j = e
                j += 1
        elif p.low(i) in ("for", "while", "with"):
            do = p.find_word(i + 1, "do")
            collect_ifs(p, do + 1, end, out)
        i = end


def split_top(p, lo, hi, op):
    """Split tokens [lo, hi) at top-level `op` (and/or); strip one outer paren pair."""
    while p.t[lo].text == "(" and closing(p, lo) == hi - 1:
        lo, hi = lo + 1, hi - 1
    parts, depth, start = [], 0, lo
    for i in range(lo, hi):
        tx = p.t[i].text
        if tx in "([":
            depth += 1
        elif tx in ")]":
            depth -= 1
        elif depth == 0 and p.t[i].low == op:
            parts.append((start, i))
            start = i + 1
    parts.append((start, hi))
    return parts


def closing(p, i):
    depth = 0
    for j in range(i, len(p.t)):
        if p.t[j].text in "([":
            depth += 1
        elif p.t[j].text in ")]":
            depth -= 1
            if depth == 0:
                return j
    return -1


def ident_test(p, lo, hi):
    """If tokens [lo, hi) are `GetPlayer = X` / `X <> GetPlayer` (optionally in parens),
    return (op, X tokens text)."""
    while p.t[lo].text == "(" and closing(p, lo) == hi - 1:
        lo, hi = lo + 1, hi - 1
    seg = p.t[lo:hi]
    texts = [t.text for t in seg]
    for k, t in enumerate(seg):
        if t.text in ("=", "<>"):
            left, right = seg[:k], seg[k + 1:]
            if len(left) == 1 and left[0].low == "getplayer":
                other = right
            elif len(right) == 1 and right[0].low == "getplayer":
                other = left
            else:
                return None
            name = "".join(x.text for x in other)
            if not re.fullmatch(r"[A-Za-z_]\w*(\.[A-Za-z_]\w*)*", name) or name.lower() == "nil":
                return None
            if any(x.low == "getplayer" for x in other):
                return None
            return t.text, name
    return None


def has_getplayer(p, lo, hi):
    return any(p.t[i].low == "getplayer" for i in range(lo, hi))


def operand_matches(p, i, step, x):
    """Do tokens from i (going right if step=1, left if -1) spell exactly X?"""
    parts = x.split(".")
    want = []
    for k, part in enumerate(parts):
        if k:
            want.append(".")
        want.append(part.lower())
    if step < 0:
        want.reverse()
    j = i
    for w in want:
        if j < 0 or j >= len(p.t) or p.t[j].low != w:
            return None
        j += step
    # the operand must end here: no member access, call or index continuing it
    if step > 0 and j < len(p.t) and p.t[j].text in (".", "(", "[", "^"):
        return None
    if step < 0 and j >= 0 and p.t[j].text in (".", "^"):
        return None
    return j - step  # index of the last token of the operand


def plan_region(p, lo, hi, x, edits):
    """Rewrite GetPlayer uses in [lo, hi) that mean X. Return a reason string to skip."""
    i = lo
    while i < hi:
        tk = p.t[i]
        nxt = p.t[i + 1].text if i + 1 < len(p.t) else ""
        # A message bubble or galaxy event raised in the branch for X belongs to X.
        if tk.kind == "word" and tk.low in TARGETED_MESSAGES and nxt == "(":
            edits.append((tk.start, p.t[i + 1].end, f"{TARGETED_MESSAGES[tk.low]}For({x}, "))
            i += 2
            continue
        if tk.kind == "word" and tk.low == "addgalaxyevent" and nxt == "(":
            close = closing(p, i + 1)
            n = top_level_args(p, i + 1, close)
            if n not in (1, 2):
                return "galaxy event with player argument"
            edits.append((p.t[close].start, p.t[close].start, ", nil, " + x if n == 1 else ", " + x))
            i += 2
            continue
        if tk.kind == "word" and tk.low != "getplayer" and tk.low not in ALLOWED_PLAYER_WORDS:
            if PRESENT.search(tk.text):
                return "shows to the player: " + tk.text
        if tk.low != "getplayer":
            i += 1
            continue
        nxt = p.t[i + 1].text if i + 1 < len(p.t) else ""
        prv = p.t[i - 1].text if i > 0 else ""
        if nxt == ".":
            edits.append((tk.start, tk.end, f"TPlayer({x})"))
        elif nxt in ("=", "<>"):
            if i + 2 < len(p.t) and p.t[i + 2].low == "nil":
                edits.append((tk.start, p.t[i + 2].end, f"({x} {nxt} nil)"))
                i += 3
                continue
            last = operand_matches(p, i + 2, 1, x)
            if last is None:
                return "compared with another object"
            edits.append((tk.start, p.t[last].end,
                          f"IsHumanPlayer({x})" if nxt == "=" else f"not IsHumanPlayer({x})"))
            i = last + 1
            continue
        elif prv in ("=", "<>"):
            if i >= 2 and p.t[i - 2].low == "nil":
                return "nil on the left"
            first = operand_matches(p, i - 2, -1, x)
            if first is None:
                return "compared with another object"
            # the left operand was already scanned as plain words; replace it with the test
            edits.append((p.t[first].start, tk.end,
                          f"IsHumanPlayer({x})" if prv == "=" else f"not IsHumanPlayer({x})"))
        elif prv in ("(", ",", ":=") and nxt in (")", ",", ";"):
            edits.append((tk.start, tk.end, f"TPlayer({x})"))
        else:
            return "unrecognized GetPlayer use"
        i += 1
    return None


def jumps(p, lo, hi):
    return any(p.t[i].low in ("exit", "continue", "break", "goto", "raise") for i in range(lo, hi))


def plan_if(p, info, body_end, routine_close):
    """Return ((edits, span), None) or (None, reason)."""
    why = plan_if_inner(p, info, body_end)
    if why[0] is None:
        return why
    # A branch that leaves early makes the code after this statement depend on the test
    # too. Unless that is the handled top-level Exit form, nothing after the statement
    # may use GetPlayer.
    end = info["else_end"] or info["then_end"]
    exit_form = body_end is not None and why[0][1][1] >= p.t[routine_close - 1].end
    if not exit_form and jumps(p, info["then"] + 1, end) and has_getplayer(p, end, routine_close):
        return None, "early exit with GetPlayer after it"
    return why


def plan_if_inner(p, info, body_end):
    ifi, then = info["if"], info["then"]
    cond = (ifi + 1, then)
    for op, positive in (("and", "="), ("or", "<>")):
        parts = split_top(p, *cond, op)
        tests = [(k, ident_test(p, a, b)) for k, (a, b) in enumerate(parts)]
        hits = [(k, t) for k, t in tests if t is not None and t[0] == positive]
        if len(hits) != 1:
            continue
        k, (sym, x) = hits[0]
        if any(t is not None for kk, t in tests if kk != k):
            return None, "several player tests"
        before = (parts[0][0], parts[k][0])
        if has_getplayer(p, *before):
            return None, "GetPlayer before the test"
        edits = []
        a, b = parts[k]
        edits.append((p.t[a].start, p.t[b - 1].end,
                      f"IsHumanPlayer({x})" if positive == "=" else f"not IsHumanPlayer({x})"))
        after = (parts[k][1], cond[1])
        regions = [after]
        if positive == "=":
            regions.append((then + 1, info["then_end"]))
            if info["else"] is not None and has_getplayer(p, info["else"] + 1, info["else_end"]):
                return None, "GetPlayer in the non-player branch"
        else:
            then_lo, then_hi = then + 1, info["then_end"]
            is_exit = then_hi - then_lo == 1 and p.t[then_lo].low == "exit"
            if info["else"] is not None:
                regions.append((info["else"] + 1, info["else_end"]))
                if has_getplayer(p, then_lo, then_hi):
                    return None, "GetPlayer in the non-player branch"
            elif is_exit and body_end is not None:
                regions.append((info["then_end"], body_end))
            elif has_getplayer(p, then_lo, then_hi):
                return None, "GetPlayer in the non-player branch"
        for lo, hi in regions:
            why = plan_region(p, lo, hi, x, edits)
            if why:
                return None, why
        last = max(hi for lo, hi in regions + [(0, info["else_end"] or info["then_end"])])
        return (edits, (p.t[ifi].start, p.t[last - 1].end)), None
    # Lone test: the statement mentions GetPlayer exactly once, as `GetPlayer = X` or
    # `GetPlayer <> X` anywhere in the condition. Nothing else depends on which player it
    # is, so only the test changes; neither branch may show anything to the player.
    end = info["else_end"] or info["then_end"]
    uses = [i for i in range(ifi + 1, end) if p.t[i].low == "getplayer"]
    if len(uses) == 1 and uses[0] < then:
        i = uses[0]
        edits = []
        for lo, hi in ((ifi + 1, end),):
            for j in range(lo, hi):
                tk = p.t[j]
                if tk.kind == "word" and tk.low not in ALLOWED_PLAYER_WORDS and PRESENT.search(tk.text):
                    return None, "shows to the player: " + tk.text
        nxt = p.t[i + 1].text
        prv = p.t[i - 1].text
        if nxt in ("=", "<>") and p.t[i + 2].low != "nil":
            name_end = i + 2
            while name_end + 2 < len(p.t) and p.t[name_end + 1].text == "." and p.t[name_end + 2].kind == "word":
                name_end += 2
            x = "".join(t.text for t in p.t[i + 2:name_end + 1])
            last = operand_matches(p, i + 2, 1, x)
            if last is not None and re.fullmatch(r"[A-Za-z_]\w*(\.[A-Za-z_]\w*)*", x):
                edits.append((p.t[i].start, p.t[last].end,
                              f"IsHumanPlayer({x})" if nxt == "=" else f"not IsHumanPlayer({x})"))
                return (edits, (p.t[ifi].start, p.t[end - 1].end)), None
        if prv in ("=", "<>") and p.t[i - 2].low != "nil":
            name_start = i - 2
            while name_start - 2 >= 0 and p.t[name_start - 1].text == "." and p.t[name_start - 2].kind == "word":
                name_start -= 2
            x = "".join(t.text for t in p.t[name_start:i - 1])
            first = operand_matches(p, i - 2, -1, x)
            if first is not None and re.fullmatch(r"[A-Za-z_]\w*(\.[A-Za-z_]\w*)*", x):
                edits.append((p.t[first].start, p.t[i].end,
                              f"IsHumanPlayer({x})" if prv == "=" else f"not IsHumanPlayer({x})"))
                return (edits, (p.t[ifi].start, p.t[end - 1].end)), None
    return None, "condition shape"


ROUTINE_HEAD = re.compile(r"^(procedure|function|constructor|destructor)\s+[\w.]+", re.I | re.M)


def routine_bodies(text):
    """(body_begin_offset, body_end_offset) for every top-level routine in implementation."""
    impl = re.search(r"^implementation\b", text, re.I | re.M).end()
    heads = [m.start() for m in ROUTINE_HEAD.finditer(text, impl)]
    heads.append(len(text))
    for a, b in zip(heads, heads[1:]):
        m = re.search(r"^begin\s*$", text[a:b], re.M)
        if m:
            yield a + m.start(), b


def process(path, apply, show_skipped, stats):
    raw = path.read_bytes().decode("latin-1")
    edits, skipped = [], []
    for lo, hi in routine_bodies(raw):
        seg = raw[lo:hi]
        toks = tokenize(seg)
        for t in toks:
            t.start += lo
            t.end += lo
        p = Parser(toks)
        if not toks or toks[0].low != "begin":
            continue
        try:
            body_close = p.match_end(0)
        except ValueError:
            continue
        ifs = []
        try:
            collect_ifs(p, 1, body_close, ifs, top_level_body=body_close)
        except (ValueError, IndexError):
            stats["unparsed routine"] += 1
            continue
        # only direct children of the body may use the Exit form
        top_ifs = set()
        i = 1
        while i < body_close:
            if p.t[i].text == ";":
                i += 1
                continue
            e, inf = p.statement(i)
            if inf is not None:
                top_ifs.add(inf["if"])
            i = max(e, i + 1)
        taken = []
        for info in sorted(ifs, key=lambda d: d["if"]):
            if not has_getplayer(p, info["if"] + 1, info["then"]):
                continue
            body_end = body_close if info["if"] in top_ifs else None
            plan, why = plan_if(p, info, body_end, body_close)
            if plan is not None:
                plan, span = plan
            line = raw.count("\r\n", 0, p.t[info["if"]].start) + 1
            if plan is None:
                skipped.append((line, why))
                stats["skip: " + why.split(":")[0]] += 1
                continue
            if any(a < span[1] and span[0] < b for a, b in taken):
                stats["nested in a converted statement"] += 1
                continue
            taken.append(span)
            edits += plan
            stats["converted if"] += 1
            stats["rewritten refs"] += len(plan)
    edits.sort()
    stats["targeted message/event calls"] += sum(1 for _, _, r in edits if r.endswith("For(") or "For(" in r and r.endswith(", ")
                                                 or r.startswith(", "))
    for (a1, b1, _), (a2, b2, _) in zip(edits, edits[1:]):
        assert b1 <= a2, (path, a1, a2)
    if show_skipped:
        for line, why in skipped:
            print(f"{path.stem}:{line} skipped: {why}")
    out, pos = [], 0
    for a, b, r in edits:
        out.append(raw[pos:a])
        out.append(r)
        pos = b
    out.append(raw[pos:])
    new = "".join(out)
    if apply:
        path.write_bytes(new.encode("latin-1"))
    elif not show_skipped:
        old_lines, new_lines = raw.split("\r\n"), new.split("\r\n")
        for n, (o, w) in enumerate(zip(old_lines, new_lines), 1):
            if o != w:
                print(f"{path.stem}:{n}\n  - {o.strip()}\n  + {w.strip()}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--apply", action="store_true")
    ap.add_argument("--skipped", action="store_true")
    args = ap.parse_args()
    stats = Counter()
    for f in FILES:
        process(SRC / f"{f}.pas", args.apply, args.skipped, stats)
    for k, v in sorted(stats.items()):
        print(f"{k}: {v}", file=sys.stderr)


if __name__ == "__main__":
    main()
