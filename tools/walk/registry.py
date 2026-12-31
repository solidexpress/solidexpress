"""Rows register against a rung. Rung 1's frozen list is unchanged."""
from __future__ import annotations

from collections.abc import Callable

from walk.checkpoint import checkpoint_reload
from walk.rung import CheckpointAfter, Rung, expect_from
from walk.rung1.chunk_start import Rung1ChunkStart

_PENDING: dict[str, list[tuple]] = {}
_VARIANTS: dict[str, list[tuple[str, Callable]]] = {}


def row(rid: str, chunk: int, expect: dict | None = None, *, on: str = "rung01"):
    def deco(fn: Callable):
        _PENDING.setdefault(on, []).append((rid, chunk, fn, expect))
        return fn
    return deco


def variant(rid: str, *, on: str = "rung01"):
    def deco(fn: Callable):
        _VARIANTS.setdefault(on, []).append((rid, fn))
        return fn
    return deco


# Checklist order copied from the pre-split walk_rung01.py ROWS list.
CANONICAL_ROWS = [
    "N22", "A1", "A2", "N7", "L1", "A3", "L5", "A4", "L6", "L10",
    "A5", "N12", "A5b", "L8", "L11", "N17",
    "A7", "L2", "A6", "N4", "A7b", "A8r", "A8w", "A8", "N5", "N25", "A8b", "N8a",
    "A9", "L4", "N1a", "N21", "N21b", "N26", "L12", "N24", "N24b", "A17",
    "A9c", "N1b", "N20", "A9b",
    "A16", "N6", "A11a", "N10", "N18",
    "A11b", "N2", "L3", "A11c", "N3", "A11d", "A11e", "A11f", "N15", "N13",
    "N16", "N19", "N23",
    "A12", "N11", "A13b", "A13d", "A13", "A13c", "N9", "L7", "N8b", "N14",
    "A10", "A10b", "A14", "L9", "A15",
]

# Lesson 2 box. Order is the checklist, not import order.
RUNG2_ROWS = [
    "N1", "A1", "A2", "L1", "A3", "N2", "A4", "L2", "N3", "A5", "A6",
    "A7", "L3", "A8", "N4", "N5", "A9",
    "A10", "L4", "N6", "N7", "A11", "A12",
    "A13", "A14", "L5", "A15", "A16", "N8", "A17", "A18", "A19", "L6", "N9", "A20", "N10", "A21",
    "A22", "A23", "N11", "A24", "N12", "L7", "A25",
]

# Hex key (rung 4). Order is the checklist, not import order.
RUNG4_ROWS = [
    "N1", "A1", "A2", "L1", "A3", "A4", "N2", "A5", "L2", "A6",
    "A7", "A8", "L3", "A9", "A10", "L4", "A11", "N3", "A12", "L5", "A13", "A14",
    "N4", "A15", "A16", "A17", "A18", "A19", "L6", "A20", "N5", "A21",
]

# Pipe section (rung 5). Order is the checklist, not import order.
RUNG5_ROWS = [
    "N1", "A1", "A2", "L1", "A3", "A4", "A5", "N2", "A6", "A7",
    "A8", "A9", "A10", "A11", "A12", "L2", "A13", "L3", "N3", "A14", "A15", "A16",
    "N4", "A17", "A18", "L4", "A19", "A20", "A21",
    "A22", "N5", "A23", "L5", "A24", "N6", "A25",
]

# Candlestick (rung 6). Order is the checklist, not import order.
RUNG6_ROWS = [
    "N1", "A1", "A2", "L1", "A3", "A4", "A5", "A6", "A7", "A8", "A9", "N2",
    "A10", "A11", "A12", "L2", "A13", "A14", "A15",
    "A16", "A17", "A18", "A19", "A20", "A21", "A22", "L3", "A23",
    "N3", "A24", "A25", "A26", "A27", "A28", "L4", "A29",
    "A30", "A31", "N4", "A32", "A33", "A34", "L5", "A35", "N5", "A36",
]

# Combination spanner (rung 7). Order is the checklist, not import order.
RUNG7_ROWS = [
    "N1", "A1", "A2", "L1", "A3", "A4", "A5", "A6", "A7", "A8", "A9", "A10", "L2",
    "A11", "A12", "A13", "A14", "A15", "A16", "A17", "A18", "L3", "A19", "A20",
    "N2", "A21", "A22", "A23", "A24", "A25", "A26", "L4", "A27",
    "A28", "N3", "A29", "A30", "A31", "A32", "A33", "A34", "A35", "L5", "A36", "N4", "A37",
]

# Pipeline assembly (rung 8). Order is the checklist, not import order.
RUNG8_ROWS = [
    "N1", "A1", "L1", "A2", "A3", "A4", "L2", "A5", "N2",
    "A6", "A7", "A8", "A9", "A10", "A11", "L3",
    "A12", "A13", "A14", "L4", "A15",
    "N3", "A16", "L5", "A17", "A18", "A19",
    "A20", "A21", "A22", "A23", "L6", "A24", "A25",
    "A26", "A27", "A28", "A29", "A30", "A31", "L7", "A32", "A33", "A34", "N4", "A35", "A36", "A37",
]

# Lesson 2 assembly (rung 9). Order is the checklist, not import order.
RUNG9_ROWS = [
    "N1", "A1", "A2", "L1", "A3", "N2", "A4", "A5",
    "A6", "L2", "A7", "A8",
    "A9", "A10", "A11",
    "A12", "L3", "A13", "A14", "A15",
    "A16", "L4", "A17", "A18", "A19",
    "A20", "A21", "A22", "A23",
    "A24", "A25", "A26",
    "A27", "N3", "A28",
]

# Clearance gauge (rung 10). Order is the checklist, not import order.
RUNG10_ROWS = [
    "c10_chrome", "c10_new", "c10_form", "c10_fit", "c10_generate",
    "c10_iso", "c10_checks", "c10_export",
    "c10_phrase", "c10_apply", "c10_coupon", "c10_save",
]

# Printable C-clamp (rung 11).
RUNG11_ROWS = [
    "c11_frame_sketch", "c11_frame_extrude", "c11_boss_hole",
    "c11_screw", "c11_bar_cap", "c11_bush",
    "c11_asm_insert", "c11_asm_mates", "c11_print",
]

# Needle-nose pliers (rung 12).
RUNG12_ROWS = [
    "p12_pin", "p12_head_sketch", "p12_head_extrude", "p12_handle_thin",
    "p12_cuts", "p12_mirror_fillet", "p12_serrations",
    "p12_asm", "p12_motion", "p12_print",
]

# Rung-13 print-in-place hinge (CLI walk index 14).
RUNG13_ROWS = [
    "p13_leaves", "p13_cone", "p13_clearance_offset", "p13_fillet",
    "p13_bed_chamfer", "p13_library", "p13_joint_sweep", "p13_sim", "p13_export",
]

# Rung-14 snap-fit enclosure (CLI walk index 15).
RUNG14_ROWS = [
    "p14_board", "p14_shell", "p14_split", "p14_lip", "p14_port",
    "p14_snap", "p14_sim", "p14_text", "p14_export",
]

# Rung-15 multicolour split (CLI walk index 16).
RUNG15_ROWS = [
    "p15_sign", "p15_checklist_before", "p15_split",
    "p15_colour", "p15_checklist_after", "p15_library",
    "p15_workspace", "p15_export",
]

# Rung-16 planetary gearbox (CLI walk index 17).
RUNG16_ROWS = [
    "p16_build", "p16_ratio", "p16_sweep", "p16_clearance", "p16_overhangs", "p16_export",
]

# Rung-17 threaded manifold (CLI walk index 18).
RUNG17_ROWS = [
    "p17_build", "p17_pockets", "p17_fittings", "p17_channels", "p17_hoop", "p17_export",
]

# Simulator Stage A.
SIM_A_ROWS = [
    "c_sim_chrome", "c_sim_vase", "c_sim_poses", "c_sim_drop", "c_sim_flap",
]

# Lesson 1 parts (rung 3). Order is the checklist, not import order.
RUNG3_ROWS = [
    "N1", "A1", "A2", "L1", "A3", "N2", "A4", "A5",
    "A6", "L2", "A7", "A8", "N3", "A9", "A10",
    "A11", "A12", "L3", "N4", "A13", "N5", "A14", "L4", "A15",
    "A16", "L5", "A17", "N6", "A18", "N7", "N8", "A19", "A20",
    "A21", "L6", "N9", "A22", "N10", "A23", "L7", "A24", "N11",
    "A25", "N12", "L8", "A26",
]

_RUNG_SPEC = {
    "rung01": {
        "checker": "check_rung01.py",
        "checkpoints": {2: "blank.sxp", 4: "cut.sxp", 5: "wrench-wip.sxp", 6: "wrench-wip.sxp"},
        "canonical": CANONICAL_ROWS,
        "chunk_start": Rung1ChunkStart(),
        "report_title": "sx-042 walk",
        "checkpoint_after": (
            CheckpointAfter("L7", "wrench-t14.sxp"),
            CheckpointAfter("N20", "pre-cut.sxp", chunk=3),
        ),
    },
    "rung02": {
        "checker": "check_rung02.py",
        "checkpoints": {2: "box.sxp", 3: "rounded.sxp", 4: "shelled.sxp", 5: "final.sxp"},
        "canonical": RUNG2_ROWS,
        "chunk_start": checkpoint_reload,
        "report_title": "rung-02 walk",
        "checkpoint_after": (),
    },
    "rung03": {
        "checker": "check_rung03.py",
        "checkpoints": {
            2: "base.sxp",
            3: "boss.sxp",
            4: "cut.sxp",
            5: "rounded.sxp",
            6: "final.sxp",
        },
        "canonical": RUNG3_ROWS,
        "chunk_start": checkpoint_reload,
        "report_title": "rung-03 walk",
        "checkpoint_after": (),
    },
    "rung04": {
        "checker": "check_rung04.py",
        "checkpoints": {2: "hex.sxp", 3: "path.sxp"},
        "canonical": RUNG4_ROWS,
        "chunk_start": checkpoint_reload,
        "report_title": "rung-04 walk",
        "checkpoint_after": (),
    },
    "rung05": {
        "checker": "check_rung05.py",
        "checkpoints": {2: "shelled.sxp", 3: "cut.sxp", 4: "reshell.sxp"},
        "canonical": RUNG5_ROWS,
        "chunk_start": checkpoint_reload,
        "report_title": "rung-05 walk",
        "checkpoint_after": (),
    },
    "rung06": {
        "checker": "check_rung06.py",
        "checkpoints": {2: "revolve.sxp", 3: "path.sxp", 4: "sweep.sxp"},
        "canonical": RUNG6_ROWS,
        "chunk_start": checkpoint_reload,
        "report_title": "rung-06 walk",
        "checkpoint_after": (),
    },
    "rung07": {
        "checker": "check_rung07.py",
        "checkpoints": {3: "sketch.sxp", 4: "neck.sxp"},
        "canonical": RUNG7_ROWS,
        "chunk_start": checkpoint_reload,
        "report_title": "rung-07 walk",
        "checkpoint_after": (),
    },
    "rung08": {
        "checker": "check_rung08.py",
        "checkpoints": {
            2: "inserted.sxp",
            3: "pin.sxp",
            4: "counts.sxp",
            5: "pipes.sxp",
            6: "bolted.sxp",
        },
        "canonical": RUNG8_ROWS,
        "chunk_start": checkpoint_reload,
        "report_title": "rung-08 walk",
        "checkpoint_after": (),
    },
    "rung09": {
        "checker": "check_rung09.py",
        "checkpoints": {
            2: "t2_base.sxp",
            3: "t2_fillet.sxp",
            4: "t2_shell.sxp",
            5: "t2_rim_cut.sxp",
            6: "asm_insert.sxp",
            7: "asm_mates.sxp",
            8: "asm_mates.sxp",
        },
        "canonical": RUNG9_ROWS,
        "chunk_start": checkpoint_reload,
        "report_title": "rung-09 walk",
        "checkpoint_after": (),
    },
    "rung10": {
        "checker": "check_rung10.py",
        "checkpoints": {2: "gauge.sxp", 3: "gauge.sxp"},
        "canonical": RUNG10_ROWS,
        "chunk_start": checkpoint_reload,
        "report_title": "rung-10 walk",
        "checkpoint_after": (),
    },
    "rung11": {
        "checker": "check_rung11.py",
        "checkpoints": {2: "frame.sxp", 3: "assembly.sxp"},
        "canonical": RUNG11_ROWS,
        "chunk_start": checkpoint_reload,
        "report_title": "rung-11 walk",
        "checkpoint_after": (),
    },
    "rung12": {
        "checker": "check_rung12.py",
        "checkpoints": {2: "handle.sxp", 3: "assembly.sxp"},
        "canonical": RUNG12_ROWS,
        "chunk_start": checkpoint_reload,
        "report_title": "rung-12 walk",
        "checkpoint_after": (),
    },
    "rung13": {
        "checker": "check_rung13.py",
        "checkpoints": {2: "hinge.sxp", 3: "hinge.sxp"},
        "canonical": RUNG13_ROWS,
        "chunk_start": checkpoint_reload,
        "report_title": "rung-13 walk",
        "checkpoint_after": (),
    },
    "sim_a": {
        "checker": "check_sim_a.py",
        "checkpoints": {2: "sim_a.sxp"},
        "canonical": SIM_A_ROWS,
        "chunk_start": checkpoint_reload,
        "report_title": "sim_a walk",
        "checkpoint_after": (),
    },
    "rung14": {
        "checker": "check_rung14.py",
        "checkpoints": {2: "enclosure.sxp", 3: "enclosure.sxp"},
        "canonical": RUNG14_ROWS,
        "chunk_start": checkpoint_reload,
        "report_title": "rung-14 walk",
        "checkpoint_after": (),
    },
    "rung15": {
        "checker": "check_rung15.py",
        "checkpoints": {2: "sign.sxp", 3: "sign.sxp"},
        "canonical": RUNG15_ROWS,
        "chunk_start": checkpoint_reload,
        "report_title": "rung-15 walk",
        "checkpoint_after": (),
    },
    "rung16": {
        "checker": "check_rung16.py",
        "checkpoints": {2: "gearbox.sxp"},
        "canonical": RUNG16_ROWS,
        "chunk_start": checkpoint_reload,
        "report_title": "rung-16 walk",
        "checkpoint_after": (),
    },
    "rung17": {
        "checker": "check_rung17.py",
        "checkpoints": {2: "manifold.sxp"},
        "canonical": RUNG17_ROWS,
        "chunk_start": checkpoint_reload,
        "report_title": "rung-17 walk",
        "checkpoint_after": (),
    },
}


def _assemble(name: str) -> tuple[list[str], dict[int, list[str]], dict, dict[str, Callable]]:
    spec = _RUNG_SPEC[name]
    rank = {rid: i for i, rid in enumerate(spec["canonical"])}
    chunks: dict[int, list[str]] = {}
    expectations = {}
    handlers: dict[str, Callable] = {}
    for rid, chunk, fn, expect in _PENDING.get(name, []):
        chunks.setdefault(chunk, []).append(rid)
        handlers[rid] = fn
        built = expect_from(expect)
        if built is not None:
            expectations[rid] = built
    for n, ids in chunks.items():
        chunks[n] = sorted(ids, key=lambda rid: rank.get(rid, len(rank)))
    rows: list[str] = []
    for n in sorted(chunks):
        rows.extend(chunks[n])
    return rows, chunks, expectations, handlers


def _defined_on(fn: Callable, app_cls: type) -> bool:
    return any(cls.__dict__.get(fn.__name__) is fn for cls in app_cls.__mro__)


def install(name: str, app_cls: type) -> Rung:
    spec = _RUNG_SPEC[name]
    rows, chunks, expectations, handlers = _assemble(name)
    variants = dict(_VARIANTS.get(name, []))
    for fn in (*handlers.values(), *variants.values()):
        if not _defined_on(fn, app_cls):
            raise RuntimeError(f"{name} handler {fn.__name__} is not defined on {app_cls.__name__}")
    return Rung(
        name=name,
        checker=spec["checker"],
        chunks=chunks,
        checkpoints=dict(spec["checkpoints"]),
        expectations=expectations,
        rows=tuple(rows),
        handlers=handlers,
        checkpoint_after=tuple(spec["checkpoint_after"]),
        chunk_start=spec["chunk_start"],
        report_title=spec["report_title"],
        variants=variants,
    )


RUNG1: Rung | None = None
RUNG2: Rung | None = None
RUNG3: Rung | None = None
RUNG4: Rung | None = None
RUNG5: Rung | None = None
RUNG6: Rung | None = None
RUNG7: Rung | None = None
RUNG8: Rung | None = None
RUNG9: Rung | None = None
RUNG10: Rung | None = None
RUNG11: Rung | None = None
RUNG12: Rung | None = None
RUNG13: Rung | None = None
RUNG14: Rung | None = None
RUNG15: Rung | None = None
RUNG16: Rung | None = None
RUNG17: Rung | None = None
SIM_A: Rung | None = None
