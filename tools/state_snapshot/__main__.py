"""CLI: dump / canonicalize / diff state_snapshot JSON files.

  python3 -m state_snapshot dump a.json
  python3 -m state_snapshot canon a.json
  python3 -m state_snapshot diff before.json after.json
  python3 -m state_snapshot boundary live.json golden.json
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

from .diff import diff_states, format_diff
from .dump import canonicalize, load_dump, write_dump


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="SolidExpress state snapshot / diff")
    sub = parser.add_subparsers(dest="cmd", required=True)
    p_dump = sub.add_parser("dump", help="pretty-print a snapshot")
    p_dump.add_argument("path")
    p_canon = sub.add_parser("canon", help="write id-stripped canonical JSON")
    p_canon.add_argument("path")
    p_canon.add_argument("-o", "--out", default="")
    p_diff = sub.add_parser("diff", help="session diff (ids kept)")
    p_diff.add_argument("before")
    p_diff.add_argument("after")
    p_bound = sub.add_parser("boundary", help="canonical live-vs-golden diff")
    p_bound.add_argument("live")
    p_bound.add_argument("golden")
    args = parser.parse_args(argv)

    if args.cmd == "dump":
        data = load_dump(args.path)
        sys.stdout.write(json.dumps(data, indent=2, sort_keys=True) + "\n")
        return 0
    if args.cmd == "canon":
        data = canonicalize(load_dump(args.path))
        dest = Path(args.out) if args.out else Path(args.path).with_suffix(".canon.json")
        write_dump(dest, data, canonical=False)
        print(dest)
        return 0
    if args.cmd == "diff":
        changes = diff_states(load_dump(args.before), load_dump(args.after))
        print(format_diff(changes, limit=200))
        return 0 if not changes else 1
    live = canonicalize(load_dump(args.live))
    golden = canonicalize(load_dump(args.golden))
    changes = diff_states(golden, live)
    print(format_diff(changes, limit=200))
    return 0 if not changes else 1


if __name__ == "__main__":
    raise SystemExit(main())
