"""Canonical app+model snapshots and diffs for leftover-state hunts.

Walks dump after every row (`out/state/<row>.json`). Diff two dumps, or
canonicalise ids so a live section can be compared to loading that
section's known-good `.sxp`.
"""
from .dump import canonicalize, load_dump, write_dump
from .diff import diff_states, format_diff, unexplained

__all__ = [
    "canonicalize",
    "load_dump",
    "write_dump",
    "diff_states",
    "format_diff",
    "unexplained",
]
