# SolidExpress Roadmap

**Status:** in-repo after rung 8 (`2ce9118c`, 2026-12-18, #286) and Stage 1.
Replaces the two former plan files (`ROADMAP.md` + `roadmap.md`) and pulls the
training ladder in as `docs/plan/ladder.md`. Written Thu Dec 17, 2026 (ET);
rung 8 status updated to the merge sha.

**Doc roles after this lands**

| Doc | Role |
|---|---|
| **This file** (`docs/plan/ROADMAP.md`) | Single priority order: north star, stages, waves, website sync |
| `docs/plan/ladder.md` | Training-ladder rungs 1–N (source, features, pass checks) |
| `docs/plan/STATUS.md` | Done / not-done checkboxes only |
| `docs/plan/implementation-plan.md` | P0–P11 architecture bible — not weekly priority |
| `docs/plan/landing-protocol.md` | Chrome budget, L1–L5, film ids per wave |
| `docs/survey/` | Feature universe + workflow studies |
| `docs/loop/` | Per-rung plans, findings, side-effects, state-sharing |

`docs/plan/roadmap.md` is deleted in this commit (Stage 1 step 11). Keep a
one-line redirect at the top of any external link that still points at it.

---

## 1. North star

SolidWorks-shaped parametric MCAD: history-based solids, sketch constraints, feature timeline, assemblies with mates — **Linux-first**, OCCT B-rep, PlaneGCS sketcher, Godot shell.

Near-term product owner: **print-first custom mechanic tools** (Wave 6 / Stage 4 below). The SolidWorks training ladder is the regression and skill ladder that keeps every release honest.

Standing choices: FeatureGraph as source of truth (ADR-001); UUID topology refs (ADR-002); Path merge instead of free 3D sketch; mate connectors + DOF joints as the assembly model.

### Pass criterion (every ladder rung)

> **Pass** = the part can be fully rebuilt in SolidExpress by following the source's own steps. The exported 3MF bounding box and the rung's key dimensions match the source within **±0.2 mm**. The critique score is **≥ 9**.

Each rung has a `rung-NN-*/GAPS.md` (under `docs/loop/` or the rung worktree) listing source steps, gaps and acceptance tests. A rung is **Done** only when all three pass on one build, in one critique, with no rework between steps.

Extractability rule: a source is admitted only if its construction steps **and** dimensions can be recovered as text (PDF text, numbers in figures, or narrated captions). Rejected candidates stay at the end of `docs/plan/ladder.md`.

---

## 2. Where we are (Dec 2026)

### Ladder

| Rung | Source | Status |
|---|---|---|
| 1 | UBC ECE ELEC391 Ex 1–2: hex nut + simple wrench | **Done** (`7c0288ff`, 2026-10-09, #239) |
| 2 | SOLIDWORKS Student's Guide (PMS0119-ENG) Lesson 2 "Basic Functionality" box — shell + side-face through-all | **Done** (`fb627c4c`, 2026-10-11, #246) |
| 3 | SOLIDWORKS Lesson 1 Parts (Tutor1, video dQMS8KuDGoM) | **Done** (`44d149a3`, 2026-10-14, #252) |
| 4 | Pano Central hex key (sweep, 8IfR-YH6Ghw) | **Done** (`f03968f7`, 2026-10-15, #256) |
| 5 | UBC Ex 3 pipe section (pattern + mirror) | **Done** (`8bd01c33`, 2026-10-16, #270) |
| 6 | Fully Defined revolve & sweep candlestick (m7GuVfPN164) | **Done** (`24a8306c`, 2026-10-17, #275) |
| 7 | CAD CAM Tutorial combination spanner (RZB8m9li098) | **Done** (`4d16894c`, 2026-10-19, #280) |
| 8 | UBC Ex 4 pipeline assembly (first assembly) | **Done** (`2ce9118c`, 2026-12-18, #286; walks 77/44/46/32/36/46/46/48; critique 9/10) |
| 9 | Tutor2 assembly (after F1–F4) | Planned |
| F1–F12, R10–R19, Sim A–C | Foundation-first order (see Stage 2) | Planned |

Rungs 2–7 each took 1–2 days (Oct 10–19). Rung 8 opened Oct 19 and landed Dec 18.

### Ships today (honest marketing floor)

Synced from STATUS. Not a full dump.

- **Sketch** — PlaneGCS entities/relations, Smart Dim, expressions, Fully Define / Analyze, Convert/Mirror/Pattern, Power Trim, Path, loft guide rails, ellipse, spline approx
- **Features** — extrude (blind / through_all / midplane / up-to-surface) + thin + flip; open-profile cut + Flip Side; Selected Contours; revolve / sweep / loft; boolean / fillet / chamfer / shell / offset / draft / hole / Hole Wizard / helix / thread; feature-level + body mirror; patterns; variables / configs / timeline
- **Assemblies** — multi-doc insert; concentric + plane_coincident (Flip Mate Alignment) + fixed; revolute DOF instance drag; mate/instance undo; revolute joint limits
- **Docs / interop** — drawings MVP (HLR → SVG); STEP / IGES / STL / 3MF; measure; materials + mass
- **Shell** — Linux / Windows / macOS binaries; ViewCube; section view; display modes

**Explicit not-yet:** production drawings / GD&T; free 3D sketch; sheet metal / frames / surfacing; full joint library / explode / interference / BOM; MCP / AI command layer.

### The structural problem (why Stage 1 exists)

Three product scripts did almost everything at rung 8 tip `9427daaa`: `sketch_mode.gd` 13,077 lines / 540 funcs, `viewport_interaction.gd` 8,492 / 384, `main.gd` 5,379 / 263. Single functions up to 365 / 382 / 693 lines. Tutorial words outside the allow-list: 898 hits in product code. 1,655 failure-shot PNGs (247 MB) were checked into git. 124 `run_rung01_replan*.gd` leftovers from rung 1. Full evidence: `docs/loop/stage1-callgraph.md` and `tools/metrics.py`.

---

## 3. Stages (priority order)

### Stage 0 — Finish rung 8

**Done.** Merge `2ce9118c` (#286), bump 0.1.7, pipeline film, website. Carried into later work: walk 7 A4 ellipse three-click, walk 1 N21b wall-sample flake, film C pad (from `docs/loop/rung-08-failing.md`).

### Stage 1 — Foundation cleanup (right after rung 8 merges, one agent)

Behavior unchanged. One library, one job. Gate after every step: kernel suite, full Godot tier, clean 8-walk `confirm_all` with the same counts, critique ≥ 9. If a step is red after 2 honest tries, revert and log under Structural debt.

Order (progress: `docs/loop/stage1-lib-progress.md`; call graph: `docs/loop/stage1-callgraph.md`):

1. Metrics script + ratchets (no behavior change).
2. Deterministic solver + same-answer-5-runs test (finish d2ff61d3).
3. Failure images out of git; walk-engine consolidation (test side only).
4. SessionState.
5. InputQueue.
6. PanelLayout + ViewFraming.
7. ClickTargets (label-click rule).
8. SketchLabelLayout; then sketch tools one file each (quarantine tutorial specials).
9. CommandBus (base for the MCP server).
10. SelectionStrip / PointerGesture; slim main.gd; move test bridge out.
10K. Kernel file splits (`sketch.cpp` → sketch_{entities,constraints,regions,project}.cpp; `sx_document.cpp` → sx_document_{bodies,sketch,features,assembly,print,files}.cpp) and named region rules.
11 (step 12 of 12). Merge `run_rung01_replan*` into topic suites; merge the two roadmap files; move the ladder into the repo as `docs/plan/ladder.md`, using the reordered ladder.

Targets: sketch_mode < 4,000 lines; viewport_interaction < 3,000; main < 2,000; no new product file > 1,500; tutorial words → 0 outside the allow-list; film_spanner 5/5; repo growth per rung < 20 MB.

### Stage 2 — Foundation-first ladder (approved by Andy, Dec 17, 2026)

Rule: every shared foundation lands in its own pass, with fast library tests, before the first rung or pass that uses it. Rungs call foundations and never rebuild them. This removes the "bundle common functionality" sweeps between rungs.

Rung numbers: the clearance gauge (old 12) is **R10**, the C-clamp (old 10) is **R11**, the pliers (old 11) are **R12**. Rungs 13–18 keep their numbers. R19 is new.

| Order | Pass | What it builds | Reuses |
|---|---|---|---|
| 1 | F1 Kernel honesty | Bounded boolean fuzz (1e-6 × size, larger fuzz = warning); LM retry on Failed only; every kernel result carries failing face/edge/constraint ids and a named state | S1-02 determinism, S1-10K splits |
| 2 | F2 ExactValue | One number parser and field: exact typed text, mm/in, fractions (3/8, 1 1/2), math, variables; CommandBus typed args use it | CommandBus, SketchLabelLayout fields |
| 3 | F3 Diagnostics UI | Named solver states, red highlight on failing ids, plain-word failure panel, sketch colour grammar | F1, ClickTargets, PanelLayout |
| 4 | F4 Stable refs + SelectByRule | Stable topological refs; select_rule (tangent, loop, chain, equal radius/length, parallel faces, hole faces, bounded faces); selector grammar | S1-10K, ClickTargets, CommandBus |
| 5 | **R9 Tutor2 assembly** | Tutor2 part + assembly, edge-to-edge coincident mate, hinge drag, inferred sketch snaps, live auto-dimension, hidden-line display, walk 9 | Stage 1, F1–F4 |
| 6 | F5 MCP server + verify | Local stdio MCP server as a thin wrapper over CommandBus + sx_query; verify(spec); AI eval suite | CommandBus, sx_query, F2–F4 |
| 7 | F6 Command UX | F / "/" palette with suggestions for the selection; keymap as data + keyboard chains; radial gesture menu | CommandBus, InputQueue action table, F4 |
| 8 | F7 Handles | DragRuler with snapping and Tab-to-type; Press-Pull; compact triad; drag sign = fillet vs chamfer; drags recorded as editable features | InputQueue, ClickTargets, F2, CommandBus |
| 9 | F8 Exactness II | Splines (Convert keeps splines, spline editing) and the lossy-conversion audit | F1–F3 |
| 10 | F9 AKI (Assembly Kinematics & Interference) | One DOF solver over mates and joints; limits; one Coupler (screw, gear, rack); as-built joints; instance-aware interference and clearance; sweep; fit-check view | SessionState, CommandBus, F4, ClickTargets |
| 11 | F10 Print foundation | PrinterFitProfile (fits per side), PrintChecks, MaterialRegistry, multi-object 3MF | AKI, F2, F4 |
| 12 | **R10 Clearance gauge** (old 12) | Gauge 0.50/0.40/0.30/0.20/0.15 mm → calibrated Profile (done on `cursor/rung-10-clearance-gauge-20261225`) | F10, AKI clearance, F2, F5 |
| 13 | **R11 C-clamp, printable** (old 10) | 5 parts / 6 instances, printable threads, screw Coupler, distance limit 1–54, 6-object 3MF (in progress on `cursor/rung-11-c-clamp-20261226`) | AKI, F10, F2, F4, F7 |
| 14 | **R12 Needle-nose pliers** (old 11) | Inch/fraction walk, serrations, revolute limits 0–30° + sweep, spline grip, drag-to-mate — `CONFIRM_EXIT:0` on `cursor/rung-12-pliers-20261226` (not merged) | F2, F4, F8, AKI, F10 |
| 15 | **Sim A** | Stability, Jolt drop, motion panel over AKI `asm.sweep`, quick-check formulas | AKI, F10, PanelLayout, CommandBus |
| 16 | F11 Custom features + macros | Record a command sequence as a named, parameterised feature; feature library scaffold | CommandBus, F5, F4, F10 |
| 17 | **R13 Print-in-place hinge** | Built as the first F11 library feature; 0–180° sweep; flop-shut check | F7, F10, AKI, F11, Sim A |
| 18 | F12 Split + in-context | Split body by plane/face with an editable cutter; multi-part in-context references | F4, F10, F11 |
| 19 | **R14 Snap-fit enclosure** | Board STEP import, shell, split case, lip/groove, snap tab library feature, text feature | F12, F11, F8, Sim A |
| 20 | **R15 Multicolour split + Print workspace** | Connectors, bed-size cut planes, colour bodies → multicolour 3MF, "Make it printable" | F12, F11, F10, R13, R14 |
| 21 | **R16 Print-in-place planetary gearbox** | Involute/herringbone generator, gear Couplers, collision sweep | AKI, F8, F10, Sim A |
| 22 | **R17 Threaded manifold** | Printable threads, drilled channels, insert and captive-nut pockets, hoop check | R11 threads, R12 drag-to-mate, F11, Sim A |
| 23 | **R18 Gravity rung** | Tip angle and COM, rest pose, hinge closes under gravity | Sim A, AKI, R13, R16 |
| 24 | **Sim B** (core, then B-plus) | FEM core; singularity, convergence, coupon calibration | F4, F10, CommandBus, Sim A |
| 25 | **R19 Sell-ready pack + versions** | Versions/branches, visual compare, export pack for Cults3D / Printables / MakerWorld | F4, F10, F11, R15 |
| 26 | **Sim C** (C1, C3, C4, C2) | Snap-fit/thermal checks, AI design loop, flow + modal, nonlinear last | Sim B, F5, F11 |

Why R9 comes before F5–F10: R9 only needs F1–F4. Everything after R9 needs AKI and the print foundation, so those land before the C-clamp.

### Stage 3 — One command layer + AI / MCP server

Andy's plan from Oct 19–21: "after rung 8". Stage 1 step 9 builds CommandBus (typed inputs, undo, side-effect snapshot, failure log). The MCP server is then a thin wrapper, not a second code path. Modeling checks can run through commands in seconds; click-like-a-person walks stay for the interface.

### Stage 4 — Later waves (from the feature roadmap)

Maps to `implementation-plan.md` without renumbering STATUS or P-phases. Landing chrome, films and slices: `landing-protocol.md`.

| Wave | Theme | Maps to | Notes |
|---|---|---|---|
| **Wave 6 (near-term product owner)** | Print a tool this afternoon | Residual P4–P6 + print track | W6.0 stabilize → W6.1 construction chrome → W6.2 clearance language (`jaw_af+clearance`) → W6.3 see-the-print → W6.4 open in slicer → W6.5 tool catalog → W6.6 build-the-wrench film |
| Wave 0 leftovers | Mate connectors + DOF joints data model; TriBall; weak dims / Relax; marking menu | Finish P3 leftovers, P4.3–4.9, P5.2–5.3 v0 | Face-pair mates load as two implicit connectors + one DOF joint |
| Wave 1 leftovers | Joint set depth; explode; BOM; drawing sheet UI / associative dims / DXF+PDF; projected geometry | P5 rest, P6 | Keep Nick Ler SW beginner films as regression |
| Wave 2 | Sheet metal, frames, surfaces | P8 | Deferred until the solid/assembly ladder closes |
| Wave 3 | AI-first: selection query language, card digests, user features, intent→constraints, What's Wrong, auto-dimension, headless JSON-RPC | P10 | Built on CommandBus |
| Wave 4 | Specialized backlog (configs v2, advanced fillets, 2.5-axis CAM, FEA, SubD, PDM-lite, routing, mold, MBD, standard-parts catalog, ECAD) | P9, P11 | Capacity-driven |
| Wave 5 | Print-first foundations (wall thickness digest, overhang/orient, 3MF metadata) — absorbed into Wave 6 | — | |

Friendliness phases 22–27 and voice unmatched-phrase AI schedule around the ladder, not ahead of it.

---

## 4. Ladder (summary — full text lives in docs/plan/ladder.md)

Full per-rung source URLs, dimensions, new features and pass checks live in `docs/plan/ladder.md`. Short form:

1. **UBC wrench + hex nut** — polygon AF, tangent lines, Extruded Boss, Midpoint, Trim, Extruded Cut Up To Surface, Straight Slot, fillets.
2. **Student's Guide Lesson 2 box** — Shell, side-face sketch, Through All, multi-edge single fillet, dimension edit + regen.
3. **Tutor1** — boss on a face, Offset Entities, face-based fillet, thin shell after fillets.
4. **Hex key** — Sweep (profile + path), tangent arc, print clearance undersize.
5. **Pipe section** — circular sketch pattern, Mirror features, feature-order semantics.
6. **Candlestick** — Revolve, custom-section sweep, draft-angle cut.
7. **Combination spanner** — ellipse, 12-point trim, mid-plane multi-thickness, mirrored recess.
8. **Pipeline assembly** — multi-part insert, Concentric / Coincident / Lock mates, in-context revolve pin, jaw-to-nut-flat mate.

Alternates / rejected: GrabCAD music-only wrench; pliers series (needs frames); Scoilnet Allen key (dims in figures); Cudacountry "Socket"; design-table demos; JS-rendered SW Help pages; videos without captions. See ladder.md for the table.

---

## 5. Website sync checklist

Canonical public story: [solidexpress.github.io](https://github.com/solidexpress/solidexpress.github.io).

**Near-term cards (ordered):**
1. Clearance language (named print params; configs for AF sizes)
2. See the print (color-by-thickness + overhang paint on Form; bed ghost)
3. Open in slicer (registered Prusa/Orca/Bambu; 3MF in mm; one body per file)
4. Tool catalog (open-end, hex socket, driver bit, nozzle sizes)

**Later (one card):** drawings/AP242 leftovers; automation / plugins; MBD / PMI; sheet metal & frames & surfacing — after Wave 6.

**Remove / never claim as future:** Ready-to-run builds (binaries already on Download); near-term sheet metal as a primary card. `build.html` must point to homepage downloads.

**Demo movies (never-broken):** homepage / Features play buttons are hydrated from the live `demo-movies` Release (`website/assets/demo.js`). Featured ids ⊆ `published-demos.json`. Gate: `make check-website-demos`. **Never commit `.webm` / `.mp4` to either git repo.**

---

## 6. Structural debt (parked refactors)

Absorbed from `ROADMAP.md` §§7–13 and the Stage 1 call-graph map. Stage 1 steps close #13–#15 and the CommandBus / layout / state items. Remaining after Stage 1:

| Item | What | Design | Why parked |
|---|---|---|---|
| Cue schema split | Fillet `face_cues` array vs Shell object | Loader migration before rename | Save compatibility |
| Edge-cache key | Revision-only vs camera-keyed face cache | Same keying as faces if screen positions go stale | Latent |
| Timeline-row click | Viewport picks timeline as geometry | Row rect the viewport does not treat as model | Product defect |
| Dimension entry flags | 13 `_dim_*` vars in sketch_context_chrome | One `DimEntry` state enum | High |
| Section shader vs SectionCap | Discard near half vs fill the cut | Do not merge in a cleanup pass | Two jobs |
| Pixel `render=viewport` | `rung03_section` framebuffer | Start Godot on X11 + Vulkan without dummy | Cap colour sample; do not reopen |
| Offset kind table | `SketchOffset.click` branches on `kind == "circle"` | `KINDS` rows | After Stage 1 tools split |
| HintLayer / Keymap as data | Native tooltips; keys bound locally | Owned hover hint; one table that tooltips render | Ranks 7–8 of click audit |
| CI composite on export workflows | release.yml / linux-test-build.yml still inline OCCT | Same `.github/actions/setup-occt` as WP13 | Those workflows are not PR-gated |

---

## 7. Decisions still open for Andy

1. Cleanup size: bigger foundation cleanup (Stage 1) before rung 9? (Recommended: yes. In flight.)
2. Failure images: workflow artifacts / release asset, keep only index + thumbnails? (Recommended: yes.)
3. Next ladder: decided Dec 17, 2026. Andy approved the foundation-first order in Stage 2 (R9 Tutor2, then F5–F10, R10 gauge, R11 C-clamp, R12 pliers, …).
4. Command layer / MCP timing: inside Stage 1 step 9, or after rung 9?
5. Second agent in parallel? (Recommended: no — one agent, box for prep.)
6. Roadmap home: this merge + ladder into the repo? (Recommended: yes; this file.)

---

## Related

- `docs/plan/STATUS.md`, `implementation-plan.md`, `decisions.md`, `landing-protocol.md`, `ladder.md`
- `docs/survey/` (feature-matrix, tool-approaches, print-first, next-roadmap)
- `docs/loop/` (per-rung plans, `rung-08-state-sharing.md`, `side-effects.md`)
- Stage 1: `docs/loop/stage1-callgraph.md`, `docs/loop/stage1-lib-progress.md`, `tools/metrics.py`
- Rung 9: `docs/loop/rung-09-prep.md`, `docs/loop/rung-09-plan.md`
