"""Inventory of GetPlayer references in the core game logic (checklist item r-getplayer).

Every reference is put into one of three groups:
  identity  - "is this ship the player?"         -> becomes "is this ship a human?"
  world     - the world reacts to THE player     -> becomes "for each human" or "for the
              (reads its star, relations, ...)      human this concerns"
  ui        - messages, events, sounds, film,     -> stays local, or is routed to the
              achievements, score screen           player it concerns

Usage: python tools/coop/getplayer_inventory.py [--csv out.csv]
Run from the repository root. Prints a summary; --csv writes one row per reference.
"""

import argparse
import csv
import re
import sys
from collections import Counter, defaultdict
from pathlib import Path

FILES = ["aShip", "aGalaxy", "aRanger", "aNormalShip"]
# Other logic units: counted with the automatic first pass only (not reviewed by hand).
# Scripts (source/script) belong to phase 6 and UI screens stay as they are.
EXTRA_FILES = ["aPlanet", "aPirate", "aPlayer", "aTransport", "aKling", "aSaveLoad",
               "aWarrior", "aRuins", "aItem", "aTranclucator", "aConst", "ThreadCalc",
               "aMissile", "aAsteroid"]
SRC = Path("source/game")

ROUTINE = re.compile(
    r"^\s*(?:class\s+)?(procedure|function|constructor|destructor)\s+([A-Za-z_][\w.]*)",
    re.IGNORECASE,
)
IMPLEMENTATION = re.compile(r"^\s*implementation\b", re.IGNORECASE)

# One GetPlayer token plus what immediately surrounds it.
TOKEN = re.compile(r"GetPlayer\b")

UI_HINTS = re.compile(
    r"AddGalaxyEvent|ScoreScreen|Achievement|Message|PlaySound|Sound|Film|Hint|"
    r"Interface|GR_Main|Notify|News|Log[A-Z]|Talk|Dialog|Screen|Effect|Camera|"
    r"Statistics|AchievementStats",
    re.IGNORECASE,
)


def strip_comment(line: str) -> str:
    # Good enough for this codebase: drop // comments and single-line { } comments.
    line = re.sub(r"\{[^}]*\}", "", line)
    in_str = False
    for i, ch in enumerate(line):
        if ch == "'":
            in_str = not in_str
        elif not in_str and line.startswith("//", i):
            return line[:i]
    return line


def classify(code: str, pos: int) -> tuple[str, str]:
    """Return (group, pattern) for the GetPlayer token starting at pos."""
    before = code[:pos].rstrip()
    after = code[pos + len("GetPlayer"):].lstrip()

    # Comparisons with nil: a guard, it belongs with whatever it protects.
    if re.match(r"(=|<>)\s*nil\b", after) or re.search(r"\bnil\s*(=|<>)$", before):
        return "guard", "nil check"

    # Identity: GetPlayer compared to some object.
    if re.match(r"(=|<>)(?!=)", after) or re.search(r"(?<![:<>])(=|<>)$", before):
        other = re.match(r"(?:=|<>)\s*([\w.\[\]()]+)", after)
        if other is None:
            other = re.search(r"([\w.\[\]()]+)\s*(?:=|<>)$", before)
        name = other.group(1) if other else "?"
        if name.lower() in ("self", "tship(self)"):
            return "identity", "self is player"
        return "identity", "other is player"

    # Assigned somewhere or passed as an argument.
    if re.search(r":=\s*$", before) and not after.startswith("."):
        return "world", "stored reference"
    if re.search(r"[(,]\s*$", before) and not after.startswith("."):
        if UI_HINTS.search(code):
            return "ui", "argument to UI"
        return "world", "passed as argument"

    # Member access.
    m = re.match(r"\.\s*(\w+)", after)
    if m:
        member = m.group(1)
        if UI_HINTS.search(member) or UI_HINTS.search(code[:pos]):
            return "ui", "member " + member
        return "world", "member " + member

    if re.search(r"\bwith\s*$", before):
        return "world", "with block"
    if re.search(r"\bas\s*$|\bis\s*$", before) or re.match(r"(as|is)\b", after):
        return "identity", "type test"
    return "other", "unclassified"


def scan(path: Path):
    lines = path.read_text(encoding="utf-8", errors="replace").splitlines()
    top = "<interface>"
    nested = None
    seen_impl = False
    for n, raw in enumerate(lines, 1):
        if IMPLEMENTATION.match(raw):
            seen_impl = True
            top, nested = "<unit>", None
        m = ROUTINE.match(raw)
        if m and seen_impl:
            if raw[:1].isspace():
                nested = m.group(2)  # nested helper inside the current routine
            else:
                top, nested = m.group(2), None
        elif raw.rstrip() == "begin":
            nested = None  # body of the top-level routine starts at column 0
        routine = f"{top}/{nested}" if nested else top
        code = strip_comment(raw)
        for t in TOKEN.finditer(code):
            group, pattern = classify(code, t.start())
            yield {
                "file": path.stem,
                "line": n,
                "routine": routine,
                "group": group,
                "pattern": pattern,
                "code": raw.strip(),
            }


def resolve_guards(rows):
    """A nil guard takes the group of the other references on the same line,
    or of the routine's next reference."""
    by_line = defaultdict(list)
    for r in rows:
        by_line[(r["file"], r["line"])].append(r)
    for i, r in enumerate(rows):
        if r["group"] != "guard":
            continue
        same = [o["group"] for o in by_line[(r["file"], r["line"])] if o["group"] != "guard"]
        if same:
            r["group"] = same[0]
            continue
        for o in rows[i + 1:i + 6]:
            if o["routine"] == r["routine"] and o["group"] != "guard":
                r["group"] = o["group"]
                break
        else:
            r["group"] = "world"


# Manual review (2026-11-21) of every routine that has "world" references: what the
# non-identity references in it turn into. Keys are routine names as scan() prints them.
#   follow   GetPlayer.X right after "GetPlayer = Ship" (or a routine only ever called on
#            the player): replace with TPlayer(Ship). Mechanical, group 1.
#   each     the world reacts to the player: loop over all humans. Group 2.
#   param    the code needs to know WHICH human (viewer, speaker, killer, quest
#            taker): pass the player in. Group 2.
#   global   one-per-game state: save format, turn control, the detailed star, seeds.
#            Group 2, handled with the save format and phases 2-4.
#   ui       local presentation only. Group 3.
ROLE = {
    # aShip
    "TShip.Destroy": "each",
    "TShip.RefreshTechKnowledgeAtLocation": "follow",
    "TShip.GetSpaceInfoText": "param",
    "TShip.LookupVisibleTalkText": "param",
    "TShip.CalculateWealth": "follow",
    "TShip.GetCaptainPortraitResourceBase": "each",
    "TShip.HasPlayerChameleonCharges": "follow",
    "TShip.IsPlayerChameleonEffectiveAgainstSelf": "param",
    "TShip.TryRelocateUnseenShip": "each",
    "TShip.InNormalSpace": "follow",
    "TShip.IsOutsideStarSpace": "follow",
    "TShip.NotifyCompanionDeath": "ui",
    "TShip.ApplyDamage": "each",
    "TShip.FireWeaponAtItem": "follow",
    "TShip.ApplyAsteroidImpactDamage": "each",
    "TShip.ApplyExplosionDamage": "each",
    "TShip.ApplyStarHeatDamage": "each",
    "TShip.SetJointAttackTarget": "follow",
    "TShip.TryExtortShip": "each",
    "TShip.TruceWithShip": "follow",
    "TShip.RequestAlliesAttackShip": "follow",
    "TShip.IsInPrison": "follow",
    "TShip.AddItemToPlayerStorage": "follow",
    "TShip.MergeItemIntoPlayerStorage": "follow",
    "TShip.AddGoodsToPlayerStorage": "follow",
    "TShip.StoreLooseInventoryAt": "follow",
    "TShip.RetrieveStoredItems": "follow",
    "TShip.DropRandomValuableItemsOnDestruction/SelectValuableItem": "each",
    "TShip.SelectTreasureMapPlanet": "param",
    "TShip.DropItemIntoStar": "follow",
    "TShip.ApplyItemDegradation": "follow",
    "TShip.ImproveRandomEquipment": "each",
    "TShip.GenerateExtraWeapon": "each",
    "TShip.PrepareTurnMovement": "follow",
    "TShip.ProcessMovementStep": "follow",
    "TShip.AppendPathToWithTurnPadding": "follow",
    "TShip.AppendStarAvoidingPathWithTurnPadding": "follow",
    "TShip.OpenPlayerConversation": "param",
    "TShip.NotifyMoneyDemand": "each",
    "TShip.NotifyCargoDemand": "each",
    "TShip.NotifyFearCargoDrop": "each",
    "TShip.NotifyTruceOffer": "each",
    "TShip.NotifyAttackRequest": "each",
    "TShip.NotifyPartnershipOffer": "each",
    "TShip.NotifyPartnerBreak": "each",
    "TShip.NotifyPartnershipExpired": "each",
    "TShip.NotifyPartnerRebellion": "each",
    "TShip.ShowMessageToPlayer": "param",
    "TShip.NotifyPiratePartnerRelationBreak": "each",
    "TShip.NotifyPiratePartnerRatingBreak": "each",
    "TShip.NotifyPiratePartnershipExpired": "each",
    "TShip.NotifyPiratePartnerRebellion": "each",
    "TShip.GetGreetingText": "param",
    "TShip.GainExperience": "follow",
    "TShip.IsFemaleHumanPilot": "follow",
    "TShip.UsesVeteranHumanRangerAppearance": "follow",
    "TShip.ScriptItemsAct": "follow",
    # aGalaxy
    "TGalaxy.SaveToBuffer": "global",
    "TGalaxy.LoadFromBuffer": "global",
    "TGalaxy.SaveEditableState": "global",
    "TGalaxy.ApplyEditableState": "global",
    "TGalaxy.NextDay": "each",
    "TGalaxy.CompleteDay": "each",
    "TGalaxy.IdToShip": "each",
    "TStar.ProcessPlayerAsteroidKill": "param",
    "TStar.PrepareNextDay": "global",
    "TStar.HandleObjectLeavingStar": "each",
    "TStar.OpenSpaceScene": "ui",
    "ShouldContinuePlayerTravel": "global",
    "EstimatePlayerTravelTurns": "global",
    "GetLocalObjectLink": "ui",
    "TGalaxy.InitializeConstellationDistanceTiers": "global",
    "TGalaxy.AssignTextQuestsToPlanets": "each",
    "TGalaxy.ProcessPlayerSatelliteExploration": "each",
    "TGalaxy.CountExistingSatellites": "each",
    "TGalaxy.ReplenishStationType": "each",
    "TGalaxy.TryAwardDepositPrize": "each",
    "TGalaxy.ProcessBankDebtAndDeposits": "each",
    "TGalaxy.ProcessRangerCenterNewYearEvent": "each",
    "TGalaxy.TryCreateLiberationGroup": "each",
    "TGalaxy.AssignSpecialStationService": "global",
    "TGalaxy.ProcessCoalitionDefeat": "each",
    "TStar.GetControlPresence": "each",
    "TStar.UpdateControlFaction": "each",
    "TStar.RefreshMovementStepParameters": "global",
    "TStar.CountPirateForces": "follow",
    "TStar.CountPirateShips": "follow",
    "TStar.CountForcesByOwnerGroups/AccumulateFactionForces": "follow",
    "TStar.NextDay": "each",
    # aRanger
    "TRanger.NextDayLogic": "each",
    "TRanger.SimulateUnseenProgression": "each",
    "TRanger.RecomputeFearState": "follow",
    "TRanger.TryOfferRansomToPursuer": "each",
    "TRanger.AcceptsRansomDemandFrom": "follow",
    "TRanger.TryRecruitWingman": "each",
    "TRanger.ProcessPrisonAndHostileCheck/Imprison": "each",
    "TRanger.AssignWeaponTargetsInStar": "each",
    "TRanger.SelectEnemyShipInStar": "each",
    "TRanger.BuildMoneyExtortionResponse/AcceptMoneyDemand": "follow",
    "TRanger.BuildMoneyExtortionResponse": "follow",
    "TRanger.BuildCargoExtortionResponse": "follow",
    "TRanger.BuildTrucePaymentResponse/AcceptTrucePayment": "follow",
    "TRanger.BuildTrucePaymentResponse": "follow",
    "TRanger.BuildAttackRequestResponse": "follow",
    "TRanger.RefreshCurrentStanding": "follow",
    "TRanger.ProcessQuestTimersAndOutcomes": "follow",
    "TRanger.TryTurnInQuest": "follow",
    "TRanger.GrantPlanetQuestReward": "follow",
    "TRanger.GenerateQuestOffer": "param",
    "TRanger.BuildQuestText": "follow",
    "TRanger.ProcessShipDestructionQuests": "follow",
    "TRanger.ShouldKeepShipForQuests": "follow",
    "TRanger.RefreshPlayerQuestTargets": "follow",
    # aNormalShip
    "TNormalShip.NextDay": "each",
    "TNormalShip.CollectLiberationRewards": "follow",
    "TNormalShip.ProcessShipKill": "follow",
    "ProcessSystemLiberationRewards/LogPlayerEvent": "follow",
    "ProcessSystemLiberationRewards": "each",
    "TNormalShip.AddRankPoints": "follow",
    "TNormalShip.SelectSituationalMessage": "param",
}

# Members that are presentation wherever they appear.
UI_MEMBERS = {"RefreshStorageBubbles", "AchievementStats"}

GROUP_OF_ROLE = {
    "identity": 1, "follow": 1,
    "each": 2, "param": 2, "global": 2,
    "ui": 3,
}


def assign_roles(rows):
    missing = set()
    for r in rows:
        if r["group"] == "identity":
            r["role"] = "identity"
        elif r["group"] == "ui" or r["pattern"].split()[-1] in UI_MEMBERS:
            r["role"] = "ui"
        else:
            role = ROLE.get(r["routine"])
            if role is None:
                missing.add((r["file"], r["routine"]))
                role = "each"
            r["role"] = role
        r["final_group"] = GROUP_OF_ROLE[r["role"]]
    return missing


DEATH = re.compile(r"AddGalaxyEvent\('PlayerDeath'\)|SetPlayer\(nil")


def death_sites():
    out = []
    for f in FILES:
        lines = (SRC / f"{f}.pas").read_text(encoding="utf-8", errors="replace").splitlines()
        for n, line in enumerate(lines, 1):
            if DEATH.search(line):
                out.append((f, n, line.strip()))
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--csv")
    args = ap.parse_args()
    rows = []
    for f in FILES:
        rows.extend(scan(SRC / f"{f}.pas"))
    resolve_guards(rows)
    missing = assign_roles(rows)
    for f, routine in sorted(missing):
        print(f"warning: no manual role for {f} {routine}, counted as 'each'")

    roles = ["identity", "follow", "each", "param", "global", "ui"]
    print(f"references: {len(rows)}")
    print(f"{'file':12} " + " ".join(f"{x:>8}" for x in roles))
    for f in FILES + [None]:
        c = Counter(r["role"] for r in rows if f is None or r["file"] == f)
        print(f"{f or 'total':12} " + " ".join(f"{c[x]:8}" for x in roles))
    print()
    g = Counter(r["final_group"] for r in rows)
    print(f"group 1 (is it a human?)        {g[1]}")
    print(f"group 2 (for each/which human)  {g[2]}")
    print(f"group 3 (UI, stays local)       {g[3]}")
    rt = defaultdict(set)
    for r in rows:
        rt[r["role"]].add((r["file"], r["routine"]))
    print("routines per role: " + ", ".join(f"{x}={len(rt[x])}" for x in roles))
    extra = []
    for f in EXTRA_FILES:
        extra.extend(scan(SRC / f"{f}.pas"))
    resolve_guards(extra)
    c = Counter(r["group"] for r in extra)
    print(f"other logic units, automatic pass only: {len(extra)} references "
          f"(identity={c['identity']}, world={c['world']}, ui={c['ui']})")
    print()
    print("player death sites:")
    for f, n, line in death_sites():
        print(f"  {f}.pas:{n}  {line}")

    if args.csv:
        with open(args.csv, "w", newline="", encoding="utf-8") as fh:
            w = csv.DictWriter(fh, fieldnames=list(rows[0].keys()))
            w.writeheader()
            w.writerows(rows)
    return 0


if __name__ == "__main__":
    sys.exit(main())
