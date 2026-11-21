"""Inventory of PlayerStar references (checklist item r-playerstar).

Every reference to the global PlayerStar (and the PlayerStarDayPrepared flag) in
source/, with the routine it sits in and its role in a multi-star co-op day:
  detail   "is this the detailed star?"           -> Star.IsDetailed (star with a human)
  pipeline day job order and the prepared flag    -> one job per detailed star (host)
  travel   interrupt/combat flags kept on the star -> per player
  switch   PlayerStar changes when the player moves -> update the set of detailed stars
  view     the star the local player looks at     -> local player's CurrentStar (client)
  film     script effects written into the film    -> the film of the star they happen in

Usage: python tools/coop/playerstar_inventory.py [--markdown]   (from the repository root)
"""

import argparse
import re
import sys
from collections import Counter
from pathlib import Path

SRC = Path("source")
ROUTINE = re.compile(
    r"^\s*(?:class\s+)?(procedure|function|constructor|destructor)\s+([A-Za-z_][\w.]*)",
    re.IGNORECASE,
)
TOKEN = re.compile(r"\bPlayerStar(DayPrepared)?\b")

# Manual review 2026-11-21, keyed by "file routine".
ROLE = {
    "arcade/ab_MainForm.pas TfAB.FinishCampaignTransition": "switch",
    "game/aGalaxy.pas <unit>": "pipeline",
    "game/aGalaxy.pas TGalaxy.Destroy": "switch",
    "game/aGalaxy.pas TGalaxy.SaveToBuffer": "pipeline",
    "game/aGalaxy.pas TGalaxy.LoadFromBuffer": "pipeline",
    "game/aGalaxy.pas TGalaxy.CompleteDay": "travel",
    "game/aGalaxy.pas TGalaxy.GenerateSpaceBackground": "view",
    "game/aGalaxy.pas TStar.DropMinerals": "detail",
    "game/aGalaxy.pas ShouldContinuePlayerTravel": "travel",
    "game/aGalaxy.pas EstimatePlayerTravelTurns": "travel",
    "game/aGalaxy.pas TStar.NextDay": "detail",
    "game/aNormalShip.pas TNormalShip.NextDay": "pipeline",
    "game/aRanger.pas TRanger.BuildMoneyExtortionResponse": "travel",
    "game/aRanger.pas TRanger.BuildCargoExtortionResponse": "travel",
    "game/aRanger.pas TRanger.BuildTrucePaymentResponse": "travel",
    "game/aRanger.pas TRanger.BuildAttackRequestResponse": "travel",
    "game/aSaveLoad.pas SaveGameToFile": "pipeline",
    "game/aSaveLoad.pas LoadGameFromFile": "pipeline",
    "game/aShip.pas TShip.TransferToStar": "switch",
    "game/aShip.pas TShip.PrepareTurnMovement": "detail",
    "game/aShip.pas TShip.BuildOrderMovementPath": "detail",
    "game/aShip.pas TShip.AppendPathToWithTurnPadding": "detail",
    "game/aShip.pas TShip.AppendStarAvoidingPathWithTurnPadding": "detail",
    "game/aShip.pas TShip.AppendOrbitalPath": "detail",
    "game/aShip.pas TShip.AppendHyperspaceTransitionPath": "detail",
    "game/ThreadCalc.pas ProcessPlayerStarTurn": "pipeline",
    "game/ThreadCalc.pas TThreadCalc.Execute": "pipeline",
    "Globals.pas <unit>": "pipeline",
    "scene/fFilm.pas TfFilm.CopyLiveVisualStateToFilm": "view",
    "scene/fFilm.pas TfFilm.CopyFilmVisualStateToLive": "view",
    "screens/fCfgSettings.pas TfCfgSettings.ApplyClicked": "view",
    "screens/fGameSettings.pas TThreadCreateNewGame.Execute": "switch",
    "screens/fHangar.pas TfHangar.TryTakeOff": "view",
    "screens/fJump.pas TfJump.AdvanceTravel": "switch",
    "screens/fLoad.pas QueueSpaceLoadingAssets": "view",
    "screens/fLoad.pas QueueHyperspaceLoadingAssets": "view",
    "screens/fPanelRuins.pas TfPanelRuins.TakeOffForStationTravel": "view",
    "screens/fPlanetNO.pas TfPlanetNO.TakeoffClicked": "view",
    "screens/fStarMap.pas TfStarMap.EndTurnClicked": "pipeline",
    "screens/fStarMap.pas TfStarMap.WaitForTurnOrTalk": "pipeline",
    "script/aScriptFun.pas SF_ShipChangeStar": "switch",
    "script/aScriptFun.pas SF_FilmFlags": "film",
    "script/aScriptFun.pas SF_ShowEffect": "film",
    "script/aScriptFun.pas SF_ShowStaticEffect": "film",
    "script/aScriptFun.pas SF_FilmSound": "film",
}
DEFAULT_BY_FILE = {"screens/fStarMap.pas": "view"}

# Lines inside TStar.NextDay that are the prepared flag, not the detail checks.
PIPELINE_LINE = re.compile(r"PlayerStarDayPrepared")


def scan():
    for path in sorted(SRC.rglob("*.pas")):
        rel = path.relative_to(SRC).as_posix()
        lines = path.read_text(encoding="utf-8", errors="replace").splitlines()
        top, nested, impl = "<unit>", None, False
        for n, line in enumerate(lines, 1):
            if re.match(r"^\s*implementation\b", line, re.IGNORECASE):
                impl = True
            m = ROUTINE.match(line)
            if m and impl:
                if line[:1].isspace():
                    nested = m.group(2)
                else:
                    top, nested = m.group(2), None
            elif line.rstrip() == "begin":
                nested = None
            stripped = line.strip()
            if stripped.startswith("//") or not TOKEN.search(line):
                continue
            if "PlayerStarTurn" in line and not re.search(r"\bPlayerStar(DayPrepared)?\b(?!Turn)", line):
                continue
            key = f"{rel} {top}"
            role = ROLE.get(key) or DEFAULT_BY_FILE.get(rel)
            if role == "detail" and PIPELINE_LINE.search(line):
                role = "pipeline"
            yield {"file": rel, "line": n, "routine": top, "role": role or "?",
                   "code": stripped}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--markdown", action="store_true", help="print a table per role")
    args = ap.parse_args()
    rows = list(scan())
    c = Counter(r["role"] for r in rows)
    print(f"references: {len(rows)} in {len({r['file'] for r in rows})} files")
    for role, n in c.most_common():
        print(f"  {role:9} {n}")
    unknown = [r for r in rows if r["role"] == "?"]
    for r in unknown:
        print(f"warning: no role for {r['file']}:{r['line']} {r['routine']}")
    if args.markdown:
        for role in ("detail", "pipeline", "travel", "switch", "film", "view"):
            print(f"\n### `{role}`\n\n| Place | Routine | Code |\n|---|---|---|")
            for r in rows:
                if r["role"] == role:
                    code = r["code"].replace("|", "\\|")[:110]
                    print(f"| `{r['file']}:{r['line']}` | `{r['routine']}` | `{code}` |")
    return 1 if unknown else 0


if __name__ == "__main__":
    sys.exit(main())
