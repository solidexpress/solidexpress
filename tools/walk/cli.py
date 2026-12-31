"""Shared argv for walk_rung01.py and `python3 -m walk.cli --rung N`."""
from __future__ import annotations

import argparse
import os
import sys
from pathlib import Path

from walk.harness import RowAbort


def main(app_cls: type, rung, description: str, default_out: str) -> int:
    parser = argparse.ArgumentParser(description=description)
    parser.add_argument("--out", default=default_out)
    parser.add_argument("--port", type=int, default=47321)
    parser.add_argument("--rows", default="", help="comma-separated row ids, e.g. A8,L4")
    parser.add_argument("--from", dest="from_row", default="", help="start at this row and continue")
    parser.add_argument("--godot", default="")
    parser.add_argument("--app", default="", help="exported binary to launch instead of the Godot editor")
    parser.add_argument("--resolution", default="1280x800", help="window size passed to the app, e.g. 1920x1200")
    parser.add_argument("--display", default=os.environ.get("DISPLAY", ":1"))
    parser.add_argument("--a15", action="store_true", help="note that the full headless tier should run")
    parser.add_argument("--no-launch", action="store_true", help="attach to an app that is already listening")
    parser.add_argument("--dry-run", action="store_true", help="print the selected rows and do not launch")
    parser.add_argument(
        "--checkpoint",
        action="store_true",
        help="reload the previous chunk's saved part before a later chunk",
    )
    parser.add_argument(
        "--subsections",
        action="store_true",
        help="run each tutorial subsection from the previous known-good golden (not the confirm_all pass gate)",
    )
    parser.add_argument(
        "--write-goldens",
        action="store_true",
        help="copy a passing subsection .sxp into tools/walk/goldens/",
    )
    args = parser.parse_args()
    rows = list(rung.rows)
    if args.rows:
        wanted = [p.strip() for p in args.rows.split(",") if p.strip()]
        unknown = [r for r in wanted if r not in rows]
        if unknown:
            print("unknown rows: " + ", ".join(unknown), file=sys.stderr)
            return 2
        selected = [r for r in rows if r in wanted]
    elif args.from_row:
        if args.from_row not in rows:
            print("unknown row " + args.from_row, file=sys.stderr)
            return 2
        selected = rows[rows.index(args.from_row):]
    else:
        selected = rows
    if args.dry_run:
        from walk.checkpoint import list_out_files, plan_resume
        from walk.subsections import for_rung

        if args.subsections:
            for spec in for_rung(rung.name):
                print(
                    f"dry-run subsection {spec.name} load={spec.load or '-'} "
                    f"golden={spec.golden} rows={','.join(spec.rows)}",
                    flush=True,
                )
            return 0
        if selected and selected[0] != rows[0]:
            plan = plan_resume(rung, selected[0], list_out_files(args.out))
            print(
                f"dry-run resume {selected[0]} chunk={plan.restore_chunk} "
                f"file={plan.restore_file} replay={','.join(plan.replay) or '-'}",
                flush=True,
            )
        for rid in selected:
            handler = rung.handlers.get(rid)
            print(f"dry-run {rid} {handler.__name__ if handler else 'missing'}", flush=True)
        return 0 if all(rid in rung.handlers for rid in selected) else 2
    godot = Path(args.godot) if args.godot else Path(__file__).resolve().parents[2] / "tools" / "godot" / "godot"
    app = Path(args.app).resolve() if args.app else None
    if app is not None and not app.is_file():
        print("missing --app binary: " + str(app), file=sys.stderr)
        return 2
    walk = app_cls(
        Path(args.out),
        args.port,
        godot,
        args.display,
        args.a15 or bool(os.environ.get("SX_CONFIRM_DIR", "").strip()),
        args.checkpoint,
        app,
        args.resolution,
        rung,
        args.subsections,
        args.write_goldens,
    )
    resume_failed = False
    try:
        if args.no_launch:
            walk.d.connect()
        else:
            walk.launch()
        full = not args.rows and not args.from_row
        auto_ckpt = full or args.checkpoint
        try:
            if args.subsections:
                from walk.subsections import run_subsections

                run_subsections(walk)
            else:
                if selected and selected[0] != rows[0]:
                    walk.resume_from(selected[0])
                prev_chunk = rung.chunk_of(selected[0]) if selected else 0
                for i, rid in enumerate(selected):
                    chunk = rung.chunk_of(rid)
                    nxt = selected[i + 1] if i + 1 < len(selected) else None
                    if auto_ckpt and prev_chunk and chunk != prev_chunk:
                        walk.ensure_chunk_start(chunk)
                    prev_chunk = chunk
                    walk.run_row(rid, nxt)
                if full and rung.variants:
                    walk.run_variants()
        except RowAbort as exc:
            resume_failed = True
            print(f"resume failed: {exc}", flush=True)
    finally:
        walk.write_report()
        if not args.no_launch:
            walk.shutdown()
    failed = [r for r in walk.rows if str(r["verdict"]).startswith("FAIL")]
    return 1 if failed or resume_failed else 0


_RUNG_NUM = {
    "1": 1, "01": 1, "rung1": 1, "rung01": 1,
    "2": 2, "02": 2, "rung2": 2, "rung02": 2,
    "3": 3, "03": 3, "rung3": 3, "rung03": 3,
    "4": 4, "04": 4, "rung4": 4, "rung04": 4,
    "5": 5, "05": 5, "rung5": 5, "rung05": 5,
    "6": 6, "06": 6, "rung6": 6, "rung06": 6,
    "7": 7, "07": 7, "rung7": 7, "rung07": 7,
    "8": 8, "08": 8, "rung8": 8, "rung08": 8,
    "9": 9, "09": 9, "rung9": 9, "rung09": 9,
    "10": 10, "rung10": 10,
    "11": 11, "rung11": 11,
    "12": 12, "rung12": 12,
    "13": 13, "sima": 13, "sim_a": 13,
    "14": 14, "rung13": 14,
    "15": 15, "rung14": 15,
    "16": 16, "rung15": 16,
    "17": 17, "rung16": 17,
    "18": 18, "rung17": 18,
}


def parse_rung_token(token: str) -> int:
    key = str(token).strip().lower().replace("_", "").replace("-", "")
    if key not in _RUNG_NUM:
        raise ValueError(token)
    return _RUNG_NUM[key]


def cli_main(argv: list[str] | None = None) -> int:
    """`python3 -m walk.cli --rung N` plus the usual walk flags."""
    argv = list(sys.argv[1:] if argv is None else argv)
    rung_n = None
    rest: list[str] = []
    i = 0
    while i < len(argv):
        a = argv[i]
        if a == "--rung":
            if i + 1 >= len(argv):
                print("missing --rung value", file=sys.stderr)
                return 2
            rung_n = argv[i + 1]
            i += 2
            continue
        if a.startswith("--rung="):
            rung_n = a.split("=", 1)[1]
            i += 1
            continue
        rest.append(a)
        i += 1
    if rung_n is None:
        print("usage: python3 -m walk.cli --rung N [walk args]", file=sys.stderr)
        return 2
    try:
        n = parse_rung_token(rung_n)
    except ValueError:
        print("unknown --rung " + str(rung_n), file=sys.stderr)
        return 2
    sys.argv = [sys.argv[0], *rest]
    from walk.apps import main_for

    return main_for(n)


if __name__ == "__main__":
    raise SystemExit(cli_main())

