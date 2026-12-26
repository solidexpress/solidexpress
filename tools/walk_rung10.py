#!/usr/bin/env python3
"""Walk the Rung-10 clearance-gauge checklist against a live window.

    python3 tools/walk_rung10.py --out /tmp/sx-rung10
    python3 tools/walk_rung10.py --rows c10_chrome,c10_new --dry-run
"""
from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from walk.app10 import main  # noqa: E402

if __name__ == "__main__":
    raise SystemExit(main())
