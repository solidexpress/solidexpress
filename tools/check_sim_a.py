#!/usr/bin/env python3
"""Walk sim_a acceptance: params only (geometry is CommandBus + kernel tests)."""
from __future__ import annotations

import json
import sys


def params_dict():
    return {"PART": {"TIP_DEG": 11.31, "MARGIN_MM": 5.0}}


def main(argv: list[str] | None = None) -> int:
    argv = list(sys.argv[1:] if argv is None else argv)
    if not argv or argv[0] == "params":
        print(json.dumps(params_dict()))
        return 0
    print("ok")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
