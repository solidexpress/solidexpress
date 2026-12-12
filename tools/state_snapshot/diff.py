"""Structural diff of two state dumps. Leftover = delta not in expected."""
from __future__ import annotations

import json
from typing import Any


def diff_states(before: dict[str, Any], after: dict[str, Any], *, prefix: str = "") -> list[str]:
    """Return paths that changed. Dict keys union; lists compared by index or as JSON."""
    lines: list[str] = []
    _walk(before, after, prefix, lines)
    return lines


def format_diff(changes: list[str], *, limit: int = 80) -> str:
    if not changes:
        return "(no delta)"
    shown = changes[:limit]
    extra = len(changes) - len(shown)
    text = "\n".join(shown)
    if extra > 0:
        text += f"\n… {extra} more"
    return text


def unexplained(actual: list[str], expected_prefixes: list[str]) -> list[str]:
    """Changes whose path is not covered by an expected prefix or exact path."""
    leftover = []
    for change in actual:
        path = change.split(" ", 1)[0]
        if any(path == exp or path.startswith(exp.rstrip(".") + ".") or path.startswith(exp) for exp in expected_prefixes):
            continue
        leftover.append(change)
    return leftover


def _walk(a: Any, b: Any, path: str, out: list[str]) -> None:
    if type(a) is not type(b) and not _both_num(a, b):
        out.append(f"{path or '<root>'} type {type(a).__name__}->{type(b).__name__}")
        return
    if isinstance(a, dict) and isinstance(b, dict):
        keys = sorted(set(a) | set(b))
        for k in keys:
            p = f"{path}.{k}" if path else str(k)
            if k not in a:
                out.append(f"{p} + {_brief(b[k])}")
            elif k not in b:
                out.append(f"{p} - {_brief(a[k])}")
            else:
                _walk(a[k], b[k], p, out)
        return
    if isinstance(a, list) and isinstance(b, list):
        if _list_of_dicts(a) or _list_of_dicts(b):
            if json.dumps(a, sort_keys=True) != json.dumps(b, sort_keys=True):
                out.append(f"{path or '<root>'} list {len(a)}->{len(b)} {_brief(a)} -> {_brief(b)}")
            return
        n = max(len(a), len(b))
        if len(a) != len(b):
            out.append(f"{path or '<root>'} len {len(a)}->{len(b)}")
        for i in range(min(len(a), len(b))):
            _walk(a[i], b[i], f"{path}[{i}]", out)
        return
    if a != b:
        out.append(f"{path or '<root>'} {a!r} -> {b!r}")


def _both_num(a: Any, b: Any) -> bool:
    return isinstance(a, (int, float)) and isinstance(b, (int, float))


def _list_of_dicts(v: list) -> bool:
    return bool(v) and isinstance(v[0], dict)


def _brief(v: Any, n: int = 80) -> str:
    text = json.dumps(v, sort_keys=True, default=str)
    return text if len(text) <= n else text[: n - 1] + "…"
