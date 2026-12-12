# Rung 8 — subsection checkpoint mode

Walks 1, 4, 6, 7, and 8 can run as independent tutorial sections so an
early miss (A9 R15, A12 80, walk-1 A4 shaft) does not cascade. The
full-chain `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` from row 1
remains the pass gate. Confirm does **not** pass `--subsections`.

## Command

```bash
python3 tools/walk_rung01.py --subsections --out /tmp/sx-r1-sub
python3 tools/walk_rung04.py --subsections --out /tmp/sx-r4-sub
python3 tools/walk_rung06.py --subsections --out /tmp/sx-r6-sub
python3 tools/walk_rung07.py --subsections --out /tmp/sx-r7-sub
python3 tools/walk_rung08.py --subsections --out /tmp/sx-r8-sub
# After a passing section, freeze its .sxp for later runs:
python3 tools/walk_rung06.py --subsections --write-goldens --out /tmp/sx-r6-sub
```

`--dry-run --subsections` lists sections, load files, and rows.

`SX_SUBSECTION=<name>` runs one section (loads that section’s previous
golden). Confirm_all does not set this.

## What it does

For each section: File → New, `open_path` the previous section’s known-good
`.sxp` from `tools/walk/goldens/<rung>/` (or this run’s passing save if the
golden is not frozen yet), optionally re-enter the live sketch, run **only**
that section’s rows, then score that section’s expected result (dims, entity
counts, bodies, checker stage). A missing golden is a FAIL for that section
only; later sections still run.

## Walk 1 (wrench)

| Section | Rows | Loads | Saves | Expect |
|---|---|---|---|---|
| blank | N22–N17 | (empty) | blank.sxp | 1 body; `check_rung01 blank` |
| jaw | A7–N8a | blank.sxp | jaw.sxp | dims 20 / 45° |
| cut | A9–A9b | jaw.sxp (re-enter) | cut.sxp | 1 body |
| slot | A16–N18 | cut.sxp | wrench-wip.sxp | 1 body |
| fillets | A11b–N23 | wrench-wip.sxp | fillets.sxp | 1 body |
| finish | A12–A15 | fillets.sxp | final.sxp | 1 body; `check_rung01 wrench` |

## Walk 4 (hex key)

| Section | Rows | Loads | Saves | Expect |
|---|---|---|---|---|
| hex | N1–A6 | (empty) | hex.sxp | dim 7.65; lines 6–8 |
| path | A7–A14 | hex.sxp | path.sxp | lengths 37 / 94; lines 2–8; arc 1–3 |
| sweep | N4–A21 | path.sxp | final.sxp | 1 body; `check_rung04 final` |

## Walk 6 (candlestick)

| Section | Rows | Loads | Saves | Expect |
|---|---|---|---|---|
| profile | N1–L2 | (empty) | profile.sxp | dims 20/220/90/10/40/80; lines 4–16; arcs 3–10 |
| revolve | A13–A15 | profile.sxp (re-enter sketch) | revolve.sxp | 1 body; `check_rung06 revolve` |
| path | A16–A23 | revolve.sxp | path.sxp | 1 body; live path dims 150/20 |
| sweep | N3–A29 | path.sxp | sweep.sxp | 1 body; `check_rung06 sweep` |
| cut | A30–A36 | sweep.sxp | final.sxp | 1 body; `check_rung06 final` |

## Walk 7 (spanner)

| Section | Rows | Loads | Saves | Expect |
|---|---|---|---|---|
| c_head | N1–L2 | (empty) | c_head.sxp | dims 17/20/15 (typed R15); 12.5/55/50 are geometry |
| sketch | A11–A20 | c_head.sxp (re-enter) | sketch.sxp | 17/20/15/16.5 (Ø33 as radius); AF25/240/10 geometry |
| neck | N2–A27 | sketch.sxp | neck.sxp | 1 body; `check_rung07 neck` |
| dress | A28–A37 | neck.sxp | final.sxp | 1 body; `check_rung07 final` |

## Walk 8 (pipeline assembly)

| Section | Rows | Loads | Saves | Expect |
|---|---|---|---|---|
| insert | N1–N2 | (empty) | inserted.sxp | three floated instances |
| pin | A6–L3 | inserted.sxp | pin.sxp | `check_rung08 pin` |
| copies | A12–A15 | pin.sxp | counts.sxp | 2 pipes / 16 nuts / 8 pins |
| pipes | N3–A19 | counts.sxp | pipes.sxp | `check_rung08 pipes` |
| bolted | A20–A25 | pipes.sxp | bolted.sxp | `check_rung08 bolted` |
| wrench | A26–A37 | bolted.sxp | final.sxp | `check_rung08 final` |

## Zoom-to-target / typed numbers

Geometry clicks (`sketch=`, `model=`, `edge=`, `face=`) frame a ~48 mm
window on the pick before the pointer lands. Offset retries pass
`no_frame`. Tutorial numbers are typed (`type_radius_value`, Smart Dim
editor); clicks only choose which entity.

## Goldens

Known-good `.sxp` files live in `tools/walk/goldens/rung01/`, `rung04/`,
`rung06/`, `rung07/`, and `rung08/`. Generate them with `--write-goldens`
from a clean passing section, or copy a correct run’s save. Do not use a
failing section’s output as the next load.

`BLOCKED-by-flag` rows (A37 without `--a15`) do not fail a section’s golden freeze.

Checkpoint results (this rework):

- Walk 1: blank expect **PASS** (A4/A5 PASS; L8/N17 logged). jaw **PASS**. cut rows N21/N26/N24b **PASS** (empty-canvas zoom skip); N21b 2/9 wall samples under badges (logged); L12 **PASS** after jaw_px builds basis. SUB:cut **PASS** bodies=1. Frozen blank/jaw/cut.sxp. slot/fillets/finish not re-run.
- Walk 4: hex **PASS**, path **PASS** (lengths 37/94), sweep **PASS** checker final **5/5**. Goldens frozen. A21 BLOCKED-by-flag without `--a15`.
- Walk 6: profile/revolve/path **PASS**; sweep **PASS 4/4** bbox **304.109** (upper R20 hook y=86.33). cut **PASS** A31 22.7s (no hang) final bbox 304.1. Frozen profile/revolve/path/sweep/final.sxp. A36 BLOCKED without `--a15`.
- Walk 7: c_head **PASS** (17° + r=15.0). sketch **PASS** 17° held, C **1495.6**. neck **PASS 5/5**. dress **PASS** final vol **38963** (racetrack A29). A37 BLOCKED-by-flag.
- Walk 8: insert **PASS** (3 instances), pin **PASS 3/3**, copies **PASS** n=27, pipes **PASS** JSON 5/5, bolted **PASS** JSON 7/7, wrench checker final **10/10** bbox 322.5 (A29–A31). A33 checkpoint needed live pipes/bolted JSON dumps. A37 BLOCKED without `--a15`. Frozen inserted/pin/counts/pipes/bolted/final.sxp.

Full-chain confirm-r17 does **not** pass `--subsections` (pass gate stays chain-from-row-1). Confirm product `fe140141`. Walk 8 full-chain **48 FAIL 1** (A37 floor) final **10/10**. Walks 4/6/7 still leak on the full chain vs these independent loads.

A ground sketch whose first line starts on the origin is pinned there
(`SketchOriginAnchor.pin_vertex_at_origin`) so Exit Sketch / regenerate
cannot DogLeg the axis. Without that pin, walk 6 `profile.sxp` saved
y≈−5.68 and A13 revolved an open loop. Do not freeze a drifted profile.
