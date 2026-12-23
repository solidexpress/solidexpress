"""Wait until a predicate is true instead of sleeping a fixed interval."""
from __future__ import annotations

import time
from collections.abc import Callable


def eventually(
    predicate: Callable[[], bool],
    timeout_s: float = 5.0,
    interval_s: float = 0.05,
) -> bool:
    """Poll `predicate` until it is true, or `timeout_s` elapses.

    Returns True on the first success. Returns False if the deadline is hit
    with the predicate still false. `interval_s` is the pause between tries.
    """
    deadline = time.monotonic() + timeout_s
    while True:
        if predicate():
            return True
        if time.monotonic() >= deadline:
            return False
        time.sleep(interval_s)


def mtime_can_advance(before: float, timeout_s: float = 3.0) -> bool:
    """Wait until a rewrite can land a newer mtime (many filesystems round to 1 s)."""
    return eventually(lambda: time.time() > float(before) + 1.0, timeout_s=timeout_s)
