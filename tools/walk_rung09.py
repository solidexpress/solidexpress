#!/usr/bin/env python3
"""Walk the Lesson 2 Tutor2 / assembly checklist against a live window.

    python3 tools/walk_rung09.py --out /tmp/sx-rung09
    python3 tools/walk_rung09.py --rows N1,A1 --dry-run
    python3 tools/walk_rung09.py --subsections --out /tmp/sx-rung09-sub
"""
from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from walk.app09 import main  # noqa: E402

if __name__ == "__main__":
    raise SystemExit(main())
