#!/usr/bin/env python3
"""Pack confirm-r20-era stills into docs/loop/failure-shots/ (no Godot).

Live FAIL recapture overwrites the matching folder. This is the seed for
rows that now PASS on HEAD (A4/A8r/A9/A12/A13/A18/A34) plus godot-floor
placeholders until the walk runner fills them.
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


def _p(*parts: str) -> Path:
    return ROOT.joinpath(*parts)


def main() -> int:
    films = ROOT / "build" / "films"
    w1 = films / "walk1-1280-a9-after"
    if not (w1 / "008-A4.png").is_file():
        w1 = films / "walk1-1280-a9"
    w5 = films / "walk5-1280-a12"
    w6 = films / "walk6-a13"

    seed_folder(
        ROOT, 1, "A4",
        before=w1 / "007-L5.png",
        after=w1 / "008-A4.png",
        frames=[w1 / n for n in ("006-A3.png", "007-L5.png", "008-A4.png", "009-L6.png")],
        source="r20-film",
        diff=_diff("walk1/state/L5.json", "walk1/state/A4.json"),
    )
    seed_folder(
        ROOT, 1, "A8r",
        before=w1 / "021-A7b.png",
        after=w1 / "022-A8r.png",
        frames=[w1 / n for n in ("020-N4.png", "021-A7b.png", "022-A8r.png", "023-A8w.png")],
        source="r20-film",
        diff=_diff("walk1/state/A7b.json", "walk1/state/A8r.json"),
    )
    seed_folder(
        ROOT, 1, "A9",
        before=w1 / "028-N8a.png",
        after=w1 / "029-A9.png",
        frames=[w1 / n for n in ("027-A8b.png", "028-N8a.png", "029-A9.png")],
        source="r20-film",
        diff=_diff("walk1/state/N8a.json", "walk1/state/A9.json"),
    )
    seed_folder(
        ROOT, 1, "N17",
        before=w1 / "015-L11.png",
        after=w1 / "016-N17.png",
        frames=[w1 / n for n in ("014-L8.png", "015-L11.png", "016-N17.png", "017-A7.png")],
        source="r20-film",
        diff=_diff("walk1/state/L11.json", "walk1/state/N17.json"),
        happened="Third Esc left Selected body (confirm-r21 still FAIL). Live recapture overwrites this folder.",
    )
    seed_folder(
        ROOT, 5, "A12",
        before=w5 / "014-A11.png",
        after=w5 / "015-A12.png",
        frames=[w5 / n for n in ("013-A10.png", "014-A11.png", "015-A12.png")],
        mp4=films / "walk5-1280-a12" / "x11.mp4",
        source="r20-film",
        diff=_diff("walk5/state/A11.json", "walk5/state/A12.json"),
    )
    seed_folder(
        ROOT, 6, "A13",
        before=w6 / "016-L2.png",
        after=w6 / "017-A13.png",
        frames=[w6 / n for n in ("015-A12.png", "016-L2.png", "017-A13.png")],
        mp4=w6 / "x11.mp4",
        source="r20-film",
        diff=_diff("walk6/state/A12.json", "walk6/state/A13.json"),
    )
    # Walk 7 volume/trim: no remaining r20 x11 film. Seed from confirm-r21 dump only;
    # live PASS will not overwrite. README states r20 numbers.
    seed_folder(
        ROOT, 7, "A18",
        source="r20-state",
        diff=_diff("walk7/state/A17.json", "walk7/state/A18.json"),
    )
    seed_folder(
        ROOT, 7, "A34",
        source="r20-state",
        diff=_diff("walk7/state/A33.json", "walk7/state/A34.json"),
    )
    for walk_n, rid in (
        (1, "A15"), (2, "A25"), (3, "A26"), (4, "A21"),
        (5, "A25"), (6, "A36"), (7, "A37"), (8, "A37"),
    ):
        seed_folder(
            ROOT, walk_n, rid,
            source="godot-floor",
            diff="(no viewport delta — godot suite floor)",
        )
    write_index(ROOT)
    print(f"seeded {ROOT / 'docs' / 'loop' / 'failure-shots'}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
