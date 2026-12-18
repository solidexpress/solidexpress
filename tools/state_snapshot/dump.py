"""Load, round, and id-strip a state_snapshot JSON."""
from __future__ import annotations

import json
from pathlib import Path
from typing import Any

ROUND = 4


def load_dump(path: str | Path) -> dict[str, Any]:
    return json.loads(Path(path).read_text())


def write_dump(path: str | Path, state: dict[str, Any], *, canonical: bool = False) -> None:
    data = canonicalize(state) if canonical else _round(state)
    Path(path).write_text(json.dumps(data, indent=2, sort_keys=True) + "\n")


def canonicalize(state: dict[str, Any]) -> dict[str, Any]:
    """Id-stable form for live-vs-golden diffs.

    Entity / constraint / feature / body ids are replaced by signatures
    (type + rounded geometry). Camera, screen, hover UV, and undo labels
    are dropped.
    """
    data = _round(state)
    if not isinstance(data, dict):
        return data
    data.pop("status", None)
    data.pop("hover", None)
    data.pop("camera", None)
    data.pop("panels", None)
    live = data.get("sketch_live") or {}
    if isinstance(live, dict):
        live.pop("tool_points", None)
        live.pop("snap", None)
        data["sketch_live"] = _canon_sketch(live)
    sketches = []
    for sk in data.get("sketches") or []:
        if isinstance(sk, dict):
            rec = dict(sk)
            rec.pop("fid", None)
            sketches.append(_canon_sketch(rec))
    sketches.sort(key=lambda s: (s.get("name", ""), s.get("entity_count", 0)))
    data["sketches"] = sketches
    data["dims"] = _canon_dims(data.get("dims") or [])
    data["features"] = _canon_features(data.get("features") or [])
    data["bodies"] = _canon_bodies(data.get("bodies") or [])
    data["instances"] = _canon_instances(data.get("instances") or [])
    data["mates"] = _canon_mates(data.get("mates") or [])
    sel = dict(data.get("selection") or {})
    for key in ("sketch", "constraint", "body", "face", "faces", "edges", "bodies"):
        if key in sel:
            sel[key] = [] if isinstance(sel[key], list) else ""
    data["selection"] = sel
    scratch = dict(data.get("scratch") or {})
    if "sketch" in scratch and isinstance(scratch["sketch"], dict):
        sk = dict(scratch["sketch"])
        sk["editing_fid"] = ""
        sk["c_pad_fid"] = ""
        scratch["sketch"] = sk
    data["scratch"] = scratch
    return data


def _canon_sketch(sk: dict[str, Any]) -> dict[str, Any]:
    out = dict(sk)
    entities = list(out.get("entities") or [])
    id_sig = {}
    for e in entities:
        if not isinstance(e, dict):
            continue
        sig = _entity_sig(e)
        id_sig[str(e.get("id", ""))] = sig
        e["id"] = sig
    entities.sort(key=lambda e: (
        str(e.get("type", "")),
        bool(e.get("construction", False)),
        str(e.get("id", "")),
    ))
    cons = []
    for c in out.get("constraints") or []:
        if not isinstance(c, dict):
            continue
        rec = dict(c)
        rec.pop("id", None)
        refs = []
        for r in rec.get("refs") or []:
            if isinstance(r, dict):
                refs.append({
                    "entity": id_sig.get(str(r.get("entity", "")), str(r.get("entity", ""))),
                    "role": str(r.get("role", "")),
                })
        refs.sort(key=lambda r: (r["entity"], r["role"]))
        rec["refs"] = refs
        cons.append(rec)
    cons.sort(key=lambda c: (
        str(c.get("type", "")),
        bool(c.get("driving", True)),
        bool(c.get("weak", False)),
        float(c.get("value", 0.0)),
        json.dumps(c.get("refs") or [], sort_keys=True),
    ))
    out["entities"] = entities
    out["constraints"] = cons
    out["entity_count"] = len(entities)
    out["constraint_count"] = len(cons)
    return out


def _entity_sig(e: dict[str, Any]) -> str:
    kind = str(e.get("type", "?"))
    cons = "C" if e.get("construction") else "P"
    geom = []
    for key in ("start", "end", "center", "position"):
        v = e.get(key)
        if isinstance(v, list) and len(v) >= 2:
            geom.append(f"{key}={_f(v[0])},{_f(v[1])}")
    for key in ("radius", "rx", "ry"):
        if key in e:
            geom.append(f"{key}={_f(e[key])}")
    return f"{kind}:{cons}:{';'.join(geom)}"


def _canon_dims(dims: list) -> list:
    out = []
    for i, d in enumerate(dims):
        if not isinstance(d, dict):
            continue
        rec = {k: v for k, v in d.items() if k not in ("i", "ids", "constraint")}
        rec["i"] = i
        out.append(rec)
    out.sort(key=lambda d: (str(d.get("type", "")), float(d.get("value", 0.0)), str(d.get("text", ""))))
    return out


def _canon_features(feats: list) -> list:
    out = []
    for f in feats:
        if not isinstance(f, dict):
            continue
        rec = dict(f)
        rec.pop("id", None)
        rec.pop("output_body", None)
        out.append(rec)
    out.sort(key=lambda f: (str(f.get("type", "")), str(f.get("name", ""))))
    return out


def _canon_bodies(bodies: list) -> list:
    out = []
    for b in bodies:
        if not isinstance(b, dict):
            continue
        rec = dict(b)
        rec.pop("id", None)
        out.append(rec)
    out.sort(key=lambda b: str(b.get("name", "")))
    return out


def _canon_instances(insts: list) -> list:
    out = []
    for inst in insts:
        if not isinstance(inst, dict):
            continue
        rec = dict(inst)
        rec.pop("id", None)
        rec.pop("source_body", None)
        out.append(rec)
    out.sort(key=lambda i: (
        str(i.get("name", "")),
        json.dumps(i.get("translation") or [], sort_keys=True),
    ))
    return out


def _canon_mates(mates: list) -> list:
    out = []
    for m in mates:
        if not isinstance(m, dict):
            continue
        rec = dict(m)
        rec.pop("id", None)
        rec.pop("instance_a", None)
        rec.pop("instance_b", None)
        rec.pop("face_a", None)
        rec.pop("face_b", None)
        out.append(rec)
    out.sort(key=lambda m: (str(m.get("type", "")), str(m.get("name", ""))))
    return out


def _round(v: Any) -> Any:
    if isinstance(v, float):
        return _f(v)
    if isinstance(v, dict):
        return {str(k): _round(val) for k, val in v.items()}
    if isinstance(v, list):
        return [_round(x) for x in v]
    return v


def _f(v: Any) -> float:
    return round(float(v), ROUND)
