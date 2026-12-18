#!/usr/bin/env python3
"""Pack remaining confirm-r21 FAILs into docs/loop/failure-shots/.

Live runner recapture (N17, A10) overwrites the matching folder. Cascade
rows reuse the A10 stills plus confirm-r21 state diffs; godot-floor rows
reuse an existing floor still.
"""
from __future__ import annotations

import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))

from walk.failure_shots import seed_folder, write_index  # noqa: E402


def _diff(before: str, after: str) -> str:
    b = ROOT / "build" / "confirm-r21" / before
    a = ROOT / "build" / "confirm-r21" / after
    if not b.is_file() or not a.is_file():
        return "(no confirm-r21 state dump)"
    try:
        from state_snapshot.diff import diff_states, format_diff
        from state_snapshot.dump import load_dump

        return format_diff(diff_states(load_dump(b), load_dump(a)), limit=80)
    except Exception as exc:
        return f"(diff unavailable: {exc})"


def main() -> int:
    a10 = ROOT / "docs" / "loop" / "failure-shots" / "4-A10-construction-source"
    frames = [a10 / f"f{i:03d}.png" for i in range(1, 8)]
    floor_src = ROOT / "docs" / "loop" / "failure-shots" / "7-A37-godot-floor"
    floor_before = floor_src / "before.png"
    floor_after = floor_src / "after.png"

    for rid, prev, happened in (
        ("L4", "A10", "confirm-r21: construction style n=1"),
        ("A11", "A10", "confirm-r21: lines remain FAIL (cons=1)"),
        ("A12", "A11", "confirm-r21: lines remain FAIL after trim"),
    ):
        seed_folder(
            ROOT, 4, rid,
            before=a10 / "before.png",
            after=a10 / "after.png",
            frames=frames,
            source="r21-cascade",
            diff=_diff(f"walk4/state/{prev}.json", f"walk4/state/{rid}.json"),
            happened=happened,
        )
    for rid, prev, happened in (
        ("A16", "A15", "confirm-r21: bbox clause FAIL (A10 pad)"),
        ("A17", "A16", "confirm-r21: volume 4436.494 vs 6313.045"),
        ("A18", "A17", "confirm-r21: spine inside FAIL (thin pad)"),
        ("N5", "A20", "confirm-r21: reopen volume 4436 vs 6313"),
    ):
        seed_folder(
            ROOT, 4, rid,
            before=a10 / "after.png",
            after=a10 / "after.png",
            frames=frames[:3],
            source="r21-cascade",
            diff=_diff(f"walk4/state/{prev}.json", f"walk4/state/{rid}.json"),
            happened=happened,
        )
    for walk_n, rid in ((4, "A21"), (8, "A37")):
        seed_folder(
            ROOT, walk_n, rid,
            before=floor_before if floor_before.is_file() else None,
            after=floor_after if floor_after.is_file() else None,
            frames=[floor_src / "f001.png"] if (floor_src / "f001.png").is_file() else None,
            source="godot-floor",
            diff="(no viewport delta — godot suite floor)",
        )
    write_index(ROOT)
    print(f"seeded {ROOT / 'docs' / 'loop' / 'failure-shots'}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
