"""Independent tutorial-section checkpoints for walks 1, 4, 6, 7, 8, and 9.

Full-chain confirm_all stays the pass gate (checkpoint mode OFF).
`--subsections` loads the previous section's known-good .sxp and scores
only that section, so an early miss cannot cascade.
"""
from __future__ import annotations

import os
import shutil
import time
from dataclasses import dataclass
from pathlib import Path

from sxdrive import SxError
from walk.harness import RowAbort
from walk.registry import CANONICAL_ROWS, RUNG4_ROWS, RUNG6_ROWS, RUNG7_ROWS, RUNG8_ROWS, RUNG9_ROWS, RUNG10_ROWS, RUNG11_ROWS, RUNG12_ROWS


@dataclass(frozen=True)
class Subsection:
    """One tutorial section. `load` is the previous section's golden basename."""

    name: str
    rows: tuple[str, ...]
    golden: str
    load: str | None = None
    reenter: bool = False
    dims: tuple[str, ...] = ()
    lengths: tuple[tuple[float, float], ...] = ()  # (want_mm, tol)
    entities: tuple[tuple[str, int, int], ...] = ()  # kind, min, max
    bodies: int | None = None
    instances: int | None = None
    checker: tuple[str, str] | None = None  # (stage, 3mf name)


def _slice(rows: list[str], start: str, end: str) -> tuple[str, ...]:
    i = rows.index(start)
    j = rows.index(end)
    return tuple(rows[i : j + 1])


_R1 = CANONICAL_ROWS
_R4 = RUNG4_ROWS
_R6 = RUNG6_ROWS
_R7 = RUNG7_ROWS
_R8 = RUNG8_ROWS
_R9 = RUNG9_ROWS
_R10 = RUNG10_ROWS
_R11 = RUNG11_ROWS
_R12 = RUNG12_ROWS

# Tutorial sections from the rung checklists. Walks 1/4/8 match the
# documented chunks so an early miss cannot cascade.
SUBSECTIONS: dict[str, tuple[Subsection, ...]] = {
    "rung01": (
        Subsection(
            "blank",
            _slice(_R1, "N22", "N17"),
            "blank.sxp",
            bodies=1,
            checker=("blank", "blank.3mf"),
        ),
        Subsection(
            "jaw",
            _slice(_R1, "A7", "N8a"),
            "jaw.sxp",
            load="blank.sxp",
            dims=("20", "45"),
        ),
        Subsection(
            "cut",
            _slice(_R1, "A9", "A9b"),
            "cut.sxp",
            load="jaw.sxp",
            reenter=True,
            bodies=1,
        ),
        Subsection(
            "slot",
            _slice(_R1, "A16", "N18"),
            "wrench-wip.sxp",
            load="cut.sxp",
            bodies=1,
        ),
        Subsection(
            "fillets",
            _slice(_R1, "A11b", "N23"),
            "fillets.sxp",
            load="wrench-wip.sxp",
            bodies=1,
        ),
        Subsection(
            "finish",
            _slice(_R1, "A12", "A15"),
            "final.sxp",
            load="fillets.sxp",
            bodies=1,
            checker=("wrench", "wrench.3mf"),
        ),
    ),
    "rung04": (
        Subsection(
            "hex",
            _slice(_R4, "N1", "A6"),
            "hex.sxp",
            dims=("7.65",),
            entities=(("line", 6, 8),),
        ),
        Subsection(
            "path",
            _slice(_R4, "A7", "A14"),
            "path.sxp",
            load="hex.sxp",
            # 37/94 are typed line lengths (A9), not live dim labels after
            # Exit Sketch. Surviving labels are Ø30 → r=15.
            lengths=((37.0, 0.5), (94.0, 0.5)),
            entities=(("line", 2, 8), ("arc", 1, 3)),
        ),
        Subsection(
            "sweep",
            _slice(_R4, "N4", "A21"),
            "final.sxp",
            load="path.sxp",
            bodies=1,
            checker=("final", "final.3mf"),
        ),
    ),
    "rung06": (
        Subsection(
            "profile",
            _slice(_R6, "N1", "L2"),
            "profile.sxp",
            dims=("20", "220", "90", "10", "40", "80"),
            entities=(("line", 4, 16), ("arc", 3, 10)),
        ),
        Subsection(
            "revolve",
            _slice(_R6, "A13", "A15"),
            "revolve.sxp",
            load="profile.sxp",
            reenter=True,
            bodies=1,
            checker=("revolve", "revolve.3mf"),
        ),
        Subsection(
            "path",
            _slice(_R6, "A16", "A23"),
            "path.sxp",
            load="revolve.sxp",
            bodies=1,
            # After Exit Sketch only the path sketch's live labels remain
            # (A22 already dropped 60; 65/10 were geometry, not labels).
            dims=("150", "20"),
        ),
        Subsection(
            "sweep",
            _slice(_R6, "N3", "A29"),
            "sweep.sxp",
            load="path.sxp",
            bodies=1,
            checker=("sweep", "sweep.3mf"),
        ),
        Subsection(
            "cut",
            _slice(_R6, "A30", "A36"),
            "final.sxp",
            load="sweep.sxp",
            bodies=1,
            checker=("final", "final.3mf"),
        ),
    ),
    "rung07": (
        Subsection(
            "c_head",
            _slice(_R7, "N1", "L2"),
            "c_head.sxp",
            # 12.5 / 55 / 50 are geometry (A7), not live labels after A9–A10.
            # Surviving labels: 17°, 20, 15 (typed R15).
            dims=("17", "20", "15"),
            entities=(("line", 2, 12), ("arc", 1, 4)),
        ),
        Subsection(
            "sketch",
            _slice(_R7, "A11", "A20"),
            "sketch.sxp",
            load="c_head.sxp",
            reenter=True,
            # Ø33 is live as r=16.5; AF25 / 240 / 10 are geometry, not labels.
            dims=("17", "20", "15", "16.5"),
            entities=(("circle", 1, 3), ("line", 8, 40)),
        ),
        Subsection(
            "neck",
            _slice(_R7, "N2", "A27"),
            "neck.sxp",
            load="sketch.sxp",
            bodies=1,
            checker=("neck", "neck.3mf"),
        ),
        Subsection(
            "dress",
            _slice(_R7, "A28", "A37"),
            "final.sxp",
            load="neck.sxp",
            bodies=1,
            checker=("final", "final.3mf"),
        ),
    ),
    "rung08": (
        Subsection(
            "insert",
            _slice(_R8, "N1", "N2"),
            "inserted.sxp",
            instances=3,
        ),
        Subsection(
            "pin",
            _slice(_R8, "A6", "L3"),
            "pin.sxp",
            load="inserted.sxp",
            checker=("pin", "pin.3mf"),
        ),
        Subsection(
            "copies",
            _slice(_R8, "A12", "A15"),
            "counts.sxp",
            load="pin.sxp",
            instances=20,
        ),
        Subsection(
            "pipes",
            _slice(_R8, "N3", "A19"),
            "pipes.sxp",
            load="counts.sxp",
            checker=("pipes", "pipes.3mf"),
        ),
        Subsection(
            "bolted",
            _slice(_R8, "A20", "A25"),
            "bolted.sxp",
            load="pipes.sxp",
            checker=("bolted", "bolted.3mf"),
        ),
        Subsection(
            "wrench",
            _slice(_R8, "A26", "A37"),
            "final.sxp",
            load="bolted.sxp",
            checker=("final", "assembly.3mf"),
        ),
    ),
    "rung09": (
        Subsection(
            "t2_base",
            _slice(_R9, "N1", "A5"),
            "t2_base.sxp",
            bodies=1,
            checker=("t2_base", "t2_base.3mf"),
        ),
        Subsection(
            "t2_fillet",
            _slice(_R9, "A6", "A8"),
            "t2_fillet.sxp",
            load="t2_base.sxp",
            bodies=1,
            checker=("t2_fillet", "t2_fillet.3mf"),
        ),
        Subsection(
            "t2_shell",
            _slice(_R9, "A9", "A11"),
            "t2_shell.sxp",
            load="t2_fillet.sxp",
            bodies=1,
            checker=("t2_shell", "t2_shell.3mf"),
        ),
        Subsection(
            "t2_rim_cut",
            _slice(_R9, "A12", "A15"),
            "t2_rim_cut.sxp",
            load="t2_shell.sxp",
            reenter=True,
            bodies=1,
            checker=("t2_rim_cut", "t2_rim_cut.3mf"),
        ),
        Subsection(
            "asm_insert",
            _slice(_R9, "A16", "A19"),
            "asm_insert.sxp",
            load="t2_rim_cut.sxp",
            instances=2,
            checker=("asm_insert", "asm_insert.json"),
        ),
        Subsection(
            "asm_mates",
            _slice(_R9, "A20", "A23"),
            "asm_mates.sxp",
            load="asm_insert.sxp",
            checker=("asm_mates", "asm_mates.json"),
        ),
        Subsection(
            "export",
            _slice(_R9, "A24", "A26"),
            "asm_mates.sxp",
            load="asm_mates.sxp",
        ),
        Subsection(
            "floor",
            _slice(_R9, "A27", "A28"),
            "asm_mates.sxp",
            load="asm_mates.sxp",
        ),
    ),
    "rung10": (
        Subsection(
            "gauge",
            _slice(_R10, "c10_chrome", "c10_generate"),
            "gauge.sxp",
        ),
        Subsection(
            "export",
            _slice(_R10, "c10_iso", "c10_export"),
            "gauge.sxp",
            load="gauge.sxp",
            checker=("gauge", "gauge.3mf"),
        ),
        Subsection(
            "calibrate",
            _slice(_R10, "c10_phrase", "c10_save"),
            "calibrated.sxp",
            load="gauge.sxp",
            checker=("calibrated", "calibrated.sxp"),
        ),
    ),
    "rung11": (
        Subsection(
            "frame",
            _slice(_R11, "c11_frame_sketch", "c11_boss_hole"),
            "frame.sxp",
        ),
        Subsection(
            "parts",
            _slice(_R11, "c11_screw", "c11_bush"),
            "parts.sxp",
            load="frame.sxp",
        ),
        Subsection(
            "assembly",
            _slice(_R11, "c11_asm_insert", "c11_print"),
            "assembly.sxp",
            load="parts.sxp",
            checker=("print", "c-clamp.3mf"),
        ),
    ),
    "rung12": (
        Subsection(
            "pin",
            _slice(_R12, "p12_pin", "p12_handle_thin"),
            "handle.sxp",
        ),
        Subsection(
            "handle",
            _slice(_R12, "p12_cuts", "p12_serrations"),
            "parts.sxp",
            load="handle.sxp",
        ),
        Subsection(
            "assembly",
            _slice(_R12, "p12_asm", "p12_print"),
            "assembly.sxp",
            load="parts.sxp",
            checker=("print", "pliers.3mf"),
        ),
    ),
}


def golden_dir(repo: Path, rung_name: str) -> Path:
    return Path(repo) / "tools" / "walk" / "goldens" / rung_name


def for_rung(name: str) -> tuple[Subsection, ...]:
    return SUBSECTIONS.get(name, ())


def _subsection_rows_ok(walk, spec: Subsection) -> bool:
    wanted = set(spec.rows)
    scored = [r for r in walk.rows if r.get("row") in wanted]
    if len(scored) < len(spec.rows):
        return False
    for rec in scored[-len(spec.rows) :]:
        verdict = str(rec.get("verdict", ""))
        if verdict.startswith("PASS") or verdict.startswith("BLOCKED"):
            continue
        return False
    return True


def _reenter_sketch(walk) -> None:
    walk._show_timeline()
    walk.d.wait_idle(frames=2)
    if hasattr(walk, "feature_names"):
        names = [str(n) for n in walk.feature_names()]
    else:
        raw = walk._timeline_names(records=True)
        names = [
            str(r.get("name", "")) if isinstance(r, dict) else str(r)
            for r in raw
        ]
    last = ""
    for name in names:
        if "sketch" in name.lower():
            last = name
    if last:
        pencil = getattr(walk, "_pencil", None)
        if callable(pencil):
            pencil(last)
        else:
            walk.click(f"timeline:pencil:{last}")
            walk.d.wait_idle(frames=3)
        walk.refresh("sketch", "status")
        print(f"subsection-reenter {last} status={walk.S()}", flush=True)
        return
    print(f"subsection-reenter miss timeline={names}", flush=True)


def _resolve_load(spec: Subsection, gdir: Path, fallback: Path | None) -> Path | None:
    if not spec.load:
        return None
    golden = gdir / spec.load
    if golden.is_file():
        return golden
    if fallback is not None and fallback.is_file() and fallback.name == spec.load:
        return fallback
    return None


def _count_kind(walk, kind: str) -> int:
    return len(walk._entities(kind=kind) if hasattr(walk, "_entities") else [])


def run_expect(walk, spec: Subsection) -> str:
    """Score the subsection's known-good snapshot. Own row, not a cascade."""
    walk.clauses = []
    started = time.monotonic()
    try:
        if spec.reenter or spec.entities or spec.dims or spec.lengths:
            try:
                n = len(walk._entities() if hasattr(walk, "_entities") else [])
                if n == 0:
                    _reenter_sketch(walk)
            except Exception:
                pass
        if spec.dims:
            texts = " ".join(walk.dim_texts()) if hasattr(walk, "dim_texts") else ""
            for tok in spec.dims:
                ok = (
                    walk.label_has(tok)
                    if hasattr(walk, "label_has")
                    else tok in texts
                )
                walk.clause(f"dim {tok}", ok, texts)
        if spec.lengths:
            if hasattr(walk, "ents"):
                lines = walk.ents("line")
            elif hasattr(walk, "_entities"):
                lines = [
                    e for e in walk._entities()
                    if str(e.get("type", "")) == "line"
                ]
            else:
                lines = []
            lens: list[float] = []
            for ln in lines:
                L = walk.line_length(ln) if hasattr(walk, "line_length") else None
                if L is not None:
                    lens.append(float(L))
            for want, tol in spec.lengths:
                ok = any(abs(L - want) <= tol for L in lens)
                walk.clause(f"len {want:g}", ok, str([round(L, 2) for L in lens]))
        if spec.entities:
            for kind, lo, hi in spec.entities:
                n = _count_kind(walk, kind)
                walk.clause(f"n {kind}", lo <= n <= hi, f"{kind}={n} want {lo}..{hi}")
        if spec.bodies is not None:
            n = len(walk.refresh("bodies").get("bodies") or [])
            walk.clause("bodies", n >= spec.bodies, f"n={n}")
        if spec.instances is not None:
            n = len(walk.instances()) if hasattr(walk, "instances") else 0
            walk.clause("instances", n >= spec.instances, f"n={n}")
        if spec.checker:
            stage, name = spec.checker
            check_name = name
            # pipes/bolted/final checkers want the instance JSON, not a
            # merged-at-identity 3MF (that bbox is a leftover nut).
            if stage in ("pipes", "bolted", "final") and hasattr(walk, "write_stage_json"):
                try:
                    walk.write_stage_json(stage, name)
                    check_name = Path(name).with_suffix(".json").name
                except Exception:
                    check_name = name
            path = walk.out / check_name
            if not path.is_file():
                path = walk.out / name
                check_name = name
            if path.is_file():
                rc, text = walk.checker(stage, check_name)
                walk.clause(f"checker {stage}", rc == 0, text[:240])
            else:
                walk.clause(f"checker {stage}", False, f"missing {check_name}")
    except (SxError, RowAbort) as exc:
        walk.clause("expect", False, str(exc))
    except Exception as exc:
        walk.clause("expect", False, str(exc))
    verdict = walk.verdict_of(walk.clauses)
    evidence = "; ".join(
        f"{c['name']}={'ok' if c.get('ok') else 'FAIL'}: {c.get('evidence', '')}"
        for c in walk.clauses
    )
    clicks, keys = walk._row_input_counts()
    rec = {
        "row": f"SUB:{spec.name}",
        "verdict": verdict,
        "seconds": round(time.monotonic() - started, 2),
        "clicks": clicks,
        "keys": keys,
        "clauses": walk.clauses,
        "evidence": evidence,
        "status": walk.st.get("status", ""),
        "subsection": spec.name,
    }
    walk.rows.append(rec)
    print(
        f"SUB:{spec.name:8} {verdict:8} {rec['seconds']:6.1f}s  "
        f"{clicks}C {keys}K  {evidence[:220]}",
        flush=True,
    )
    return verdict


def run_subsections(walk) -> None:
    """File→New, load previous golden, run only this section, check expect."""
    specs = for_rung(walk.rung.name if walk.rung else "")
    only = os.environ.get("SX_SUBSECTION", "").strip()
    if only:
        specs = tuple(s for s in specs if s.name == only)
    if not specs:
        print(f"subsections: none for {getattr(walk.rung, 'name', None)}", flush=True)
        return
    gdir = golden_dir(walk.repo, walk.rung.name)
    gdir.mkdir(parents=True, exist_ok=True)
    prev_written: Path | None = None
    for spec in specs:
        print(
            f"subsection {spec.name} load={spec.load or '-'} "
            f"rows={spec.rows[0]}..{spec.rows[-1]}",
            flush=True,
        )
        try:
            walk.file_new("ok")
            walk.d.wait_idle(frames=2)
        except SxError as exc:
            print(f"subsection {spec.name}: File→New failed: {exc}", flush=True)
        load = _resolve_load(spec, gdir, prev_written)
        if spec.load and load is None:
            walk.clauses = []
            walk.clause("golden", False, f"missing {gdir / spec.load}")
            rec = {
                "row": f"SUB:{spec.name}",
                "verdict": "FAIL",
                "seconds": 0.0,
                "clauses": walk.clauses,
                "evidence": f"missing golden {spec.load}",
                "status": "",
                "subsection": spec.name,
            }
            walk.rows.append(rec)
            print(f"SUB:{spec.name:8} FAIL     0.0s  missing golden {spec.load}", flush=True)
            prev_written = None
            continue
        if load is not None:
            try:
                walk.d.call("open_path", path=str(load.resolve()))
                walk.d.wait_idle(frames=4)
                walk.refresh("status", "sketch", "bodies")
                print(f"subsection-load {load}", flush=True)
                if hasattr(walk, "_dump_state_snapshot"):
                    walk._dump_state_snapshot(f"LOAD-{spec.name}")
            except SxError as exc:
                print(f"subsection {spec.name}: open {load} failed: {exc}", flush=True)
            if spec.reenter:
                try:
                    _reenter_sketch(walk)
                except SxError as exc:
                    print(f"subsection {spec.name}: reenter failed: {exc}", flush=True)
        for i, rid in enumerate(spec.rows):
            nxt = spec.rows[i + 1] if i + 1 < len(spec.rows) else None
            try:
                walk.run_row(rid, nxt)
            except RowAbort:
                break
        run_expect(walk, spec)
        dest = walk.out / spec.golden
        try:
            dest.parent.mkdir(parents=True, exist_ok=True)
            sk = walk.refresh("sketch").get("sketch") or {}
            if sk.get("active") and hasattr(walk, "exit_sketch"):
                walk.exit_sketch()
            walk.d.call("save_path", path=str(dest.resolve()))
        except SxError as exc:
            print(f"subsection {spec.name}: save {dest} failed: {exc}", flush=True)
        passed = _subsection_rows_ok(walk, spec) and str(
            walk.rows[-1].get("verdict", "")
        ).startswith("PASS")
        if passed and dest.is_file():
            prev_written = dest
            if getattr(walk, "write_goldens", False):
                target = gdir / spec.golden
                shutil.copy2(dest, target)
                print(f"golden-write {target}", flush=True)
        else:
            prev_written = None
