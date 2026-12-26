#!/usr/bin/env python3
"""Walk the Rung-11 C-clamp checklist against a live window.

    python3 tools/walk_rung11.py --out /tmp/sx-rung11
    python3 tools/walk_rung11.py --rows c11_frame_sketch --dry-run
"""
from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from walk.app11 import main  # noqa: E402

if __name__ == "__main__":
    raise SystemExit(main())
