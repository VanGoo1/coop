"""Run the Win64 save spectator experiment against the workspace test copy.

Modes (environment): SR_COOP_PROBE_SEED=<n> plays one human with a fixed seed, for comparing
with the unmodified game; SR_COOP_PROBE_PLAYERS=<2..4> starts a new game with that many
humans (checklist p1-hotseat, step C), and with SR_COOP_PROBE_BUSY=1 (3 or more players) the
second one jumps to another star and the third sits out quest days for 25 days (step D);
SR_COOP_PROBE_QUEST=1 (2 or more players, 20 days) lands the second one on its home planet and
checks the --coop-test-quests and --coop-test-battles offers, and generates with
--coop-test-terron and --coop-test-hole and checks them; SR_COOP_PROBE_PIRATES=1 (2 or more players, 20 days)
starts with --coop-test-pirates, keeps every human in space and checks that pirates pick and hit a human who
is not the active one (checklist p1-ai); SR_COOP_PROBE_BENCH=<1, 2 or 4> (4 players, 30 days) spreads the
humans over that many stars and logs the time of the day's jobs (checklist p2-bench); none of them: a
second human joins after the new game.
"""

import csv
import os
from pathlib import Path
import re
import subprocess
import tempfile
import time
from datetime import datetime


def main():
    repo = Path(__file__).resolve().parents[2]
    game = repo.parent / "game"
    binary = repo / ".local/win64-x86_64/debug/bin/Rangers.exe"
    runs = repo.parent / "runs"
    runs.mkdir(exist_ok=True)
    run = Path(tempfile.mkdtemp(prefix=datetime.now().strftime("%Y%m%d-%H%M%S-save-probe-"), dir=runs))
    print(run, flush=True)
    config = (game / "CFG.TXT").read_bytes()
    # MultiThread=True: the two copies are not both pinned to CPU 0 (the original's default).
    # Without CurrentVersion the game takes the profile for a first run and resets MultiThread.
    config = (config.replace(b"Window=False", b"Window=True").replace(b"VideoMode=0,0", b"VideoMode=1024,768")
              .replace(b"MultiThread=False", b"MultiThread=True"))
    if b"\nCurrentVersion=" not in config:
        config = config.rstrip() + b"\r\nCurrentVersion=2.1.2500\r\n"
    processes = {}
    try:
        for role in ("viewer", "host"):
            profile = run / role
            profile.mkdir()
            (profile / "CFG.TXT").write_bytes(config)
            env = dict(os.environ, SR_COOP_PROBE_DIR=str(run), SR_COOP_PROBE_ROLE=role, SR_LOG_LEVEL="info",
                       SDL_AUDIODRIVER="dummy", SDL_VIDEODRIVER="dummy", SDL_RENDER_DRIVER="software")
            startup = subprocess.STARTUPINFO()
            startup.dwFlags |= subprocess.STARTF_USESHOWWINDOW
            processes[role] = subprocess.Popen(
                [binary, f"--game-dir={game}", f"--user-dir={profile}", "--coop-save-probe"],
                cwd=binary.parent, env=env, startupinfo=startup)
        busy = os.environ.get("SR_COOP_PROBE_BUSY") == "1" and int(os.environ.get("SR_COOP_PROBE_PLAYERS") or 0) >= 3
        # Hole mode (checklist p2-jump) runs as long as busy mode.
        hole = not busy and os.environ.get("SR_COOP_PROBE_HOLE") == "1" and int(os.environ.get("SR_COOP_PROBE_PLAYERS") or 0) >= 3
        quest = not busy and not hole and os.environ.get("SR_COOP_PROBE_QUEST") == "1" and int(os.environ.get("SR_COOP_PROBE_PLAYERS") or 0) >= 2
        pirates = not busy and not hole and not quest and os.environ.get("SR_COOP_PROBE_PIRATES") == "1"             and int(os.environ.get("SR_COOP_PROBE_PLAYERS") or 0) >= 2
        bench = not busy and not hole and not quest and not pirates and os.environ.get("SR_COOP_PROBE_BENCH") in ("1", "2", "4")             and int(os.environ.get("SR_COOP_PROBE_PLAYERS") or 0) == 4
        days = 25 if busy or hole else 30 if bench else 20 if quest or pirates else 5
        deadline = time.monotonic() + (480 if busy or hole or bench else 180)
        while any(p.poll() is None for p in processes.values()):
            for role, p in processes.items():
                if p.poll() not in (None, 0):
                    raise RuntimeError(f"{role} exited with {p.returncode}. See {run / role}")
            if time.monotonic() > deadline:
                raise TimeoutError(f"See logs in {run}")
            time.sleep(0.1)
        measurements = {}
        seeded = bool(os.environ.get("SR_COOP_PROBE_SEED"))
        players = 0 if seeded else int(os.environ.get("SR_COOP_PROBE_PLAYERS") or 0)
        joined = not seeded and players <= 1
        for role, p in processes.items():
            log = (run / role / "rangers-fpc.log").read_text(encoding="utf-8-sig", errors="replace")
            done = f"Completed {days} consecutive days" if days != 5 else "Completed five consecutive days"
            if p.returncode or done not in log:
                raise RuntimeError(f"Incomplete {role} run. See {run / role}")
            if role == "host" and "Protected state is not masked" not in log:
                raise RuntimeError(f"Protected state check missing. See {run / role}")
            # Human player list (checklist p1-index): after the new game and every day.
            if log.count("Human players ok after") != (7 if role == "host" and joined else days + 1 if role == "host" else days):
                raise RuntimeError(f"Human player checks missing. See {run / role}")
            # Active player switch with two humans (checklist p1-local).
            if role == "host" and "Player switch ok" not in log and joined:
                raise RuntimeError(f"Player switch check missing. See {run / role}")
            # Two humans saved and loaded every day (checklist p1-save).
            if log.count("Saved human ok after") != (0 if not joined else 6 if role == "host" else 5):
                raise RuntimeError(f"Saved human checks missing. See {run / role}")
            # The other human's star waits for its orders (checklist p1-hotseat).
            if role == "host" and log.count("Deferred star ok") != (5 if joined else 0):
                raise RuntimeError(f"Deferred star checks missing. See {run / role}")
            # Every star runs one day per day, prepared once (also single player).
            if role == "host" and log.count("Star days ok") != days:
                raise RuntimeError(f"Star day checks missing. See {run / role}")
            if role == "host" and log.count("Hot-seat round ok") != (0 if seeded else days):
                raise RuntimeError(f"Hot-seat round checks missing. See {run / role}")
            # A new game with several humans (checklist p1-hotseat, step C).
            if role == "host" and log.count("New game humans ok") != (1 if players > 1 else 0):
                raise RuntimeError(f"New game human check missing. See {run / role}")
            # Humans who cannot act are skipped by the round (checklist p1-hotseat, step D).
            if role == "host" and log.count("Busy humans ok") != (days if busy else 0):
                raise RuntimeError(f"Busy human checks missing. See {run / role}")
            # The last day's check raises unless the dive is over (CheckHoleDive).
            if role == "host" and log.count(f"Hole dive ok on day {days}:") != (1 if hole else 0):
                raise RuntimeError(f"Hole dive check missing. See {run / role}")
            if role == "host" and log.count("Test quest offer ok") != (1 if quest else 0):
                raise RuntimeError(f"Test quest offer check missing. See {run / role}")
            if role == "host" and log.count("Test battle offer ok") != (1 if quest else 0):
                raise RuntimeError(f"Test battle offer check missing. See {run / role}")
            if role == "host" and log.count("Test pirates ok") != (1 if pirates else 0):
                raise RuntimeError(f"Test pirates check missing. See {run / role}")
            if role == "host" and log.count("Bench ok:") != (1 if bench else 0):
                raise RuntimeError(f"Bench summary missing. See {run / role}")
            if role == "host" and log.count("Test Terron and hole ok") != (2 if quest else 0):
                raise RuntimeError(f"Test Terron and hole check missing. See {run / role}")
            rows = re.findall(rf"{role},(\d+),(\d+),([0-9,-]+)", log)
            if [int(seq) for seq, _, _ in rows] != list(range(1, days + 1)):
                raise ValueError(f"Incomplete {role} measurements")
            measurements[role] = rows
        with (run / "results.csv").open("w", newline="", encoding="utf-8") as f:
            writer = csv.writer(f)
            writer.writerow("sequence,bytes,save_ms,load_ms,turn,seed,player_id,money,star_id,stars,planets,rangers,planet_money".split(","))
            for host, viewer in zip(measurements["host"], measurements["viewer"]):
                if host[2] != viewer[2]:
                    raise ValueError(f"State mismatch on sample {host[0]}")
                size = (run / f"day-{host[0]}.sav").stat().st_size
                writer.writerow([host[0], size, host[1], viewer[1], *host[2].split(",")])
        print((run / "results.csv").read_text(), end="")
    finally:
        for p in processes.values():
            if p.poll() is None:
                p.kill()
            p.wait()


if __name__ == "__main__":
    main()
