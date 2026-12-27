"""Walk 12 CLI entry.
    python3 tools/walk_rung12.py --out /tmp/sx-rung12
    python3 tools/walk_rung12.py --rows p12_pin --dry-run
"""
from walk.apps import main_for

if __name__ == "__main__":
    raise SystemExit(main_for(12))
