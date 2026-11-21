"""Compare galaxy dumps of two seeded save-probe runs (SR_COOP_PROBE_SEED + _DUMP).

Two runs of the same build differ only in script state, where object references are
stored as 32-bit heap addresses after a type byte 0x02. Those 4-byte values are ignored;
any other difference means the simulated game state differs.

Usage: python tools/coop/compare_galaxy_dumps.py <run dir A> <run dir B>
Run dirs are the probe's folders under runs/; days are matched by the host log.
"""
import re
import sys
from pathlib import Path


def dumps(run):
    log = (Path(run) / "host" / "rangers-fpc.log").read_text(encoding="utf-8-sig", errors="replace")
    return {int(d): Path(run) / f"galaxy-{crc}.bin" for d, crc in re.findall(r"fingerprint,(\d+),([0-9A-F]{8})", log)}


def compare(a, b):
    if len(a) != len(b):
        return f"sizes differ: {len(a)} vs {len(b)}"
    i, noise = 0, 0
    while i < len(a):
        if a[i] == b[i]:
            i += 1
            continue
        # find the pointer slot this byte belongs to: [k, k+4) with a type byte 0x02 at k-1
        for k in range(i, i - 4, -1):
            if k >= 1 and a[k - 1] == 0x02 and b[k - 1] == 0x02 and a[k - 1:k] == b[k - 1:k]:
                if all(a[j] == b[j] for j in range(k - 5, k - 1)):
                    break
        else:
            return f"state differs at offset {i}: {a[max(0, i - 8):i + 8].hex()} vs {b[max(0, i - 8):i + 8].hex()}"
        noise += 1
        i = k + 4
    return f"same ({noise} address slots ignored)"


def main():
    da, db = dumps(sys.argv[1]), dumps(sys.argv[2])
    days = sorted(set(da) & set(db))
    if not days:
        sys.exit("no common days")
    bad = False
    for d in days:
        result = compare(da[d].read_bytes(), db[d].read_bytes())
        print(f"day {d}: {result}")
        bad |= not result.startswith("same")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
