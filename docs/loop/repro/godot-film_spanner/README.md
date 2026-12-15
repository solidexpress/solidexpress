# film_spanner — fails run to run because the sketch solver is not repeatable

Repro by SolidExpress-Spy on Andy's box, 2026-12-14 (America/New_York, about 8:35-10:05 PM).
Product under test: branch `cursor/rung-08-20261019` at `5cd5712e` (worktree /tmp/sx-wt-spanner).
Real Godot 4.7-stable, headless + dummy renderer, run the way `packaging/ci/run_suites.sh` runs it.
Nothing was pushed. Local evidence: this folder.

## Plain-language answer

**It is not a leak from an earlier test.** I could not make film_spanner pass at all on this box,
alone or otherwise (0 of about 16 runs). The same film gives a *different* answer every run:

- "C ellipse stayed closed after trim" (7 runs)
- "handle overflow split the C pad" with 1 region (4 runs), with 2 regions 4000.7/275.2 (2 runs; this is the
  exact "n=2 4001/275" signature in rung-08-failing.md), with 3 regions (1 run, control build)
- the run sometimes spins for minutes in the sketch solver and never finishes (3 runs hit my time limit)

Same code, same inputs, different answer each time. So "each fix held a run or two and came back" is luck, not a fix.

### Why: the sketch solver orders its work by memory address

The sketch solver (planegcs, `thirdparty/planegcs`) keeps its parameters and constraints in maps and sets keyed by pointer
(`std::map<double*,...>`, `std::set<Constraint*>`, `std::map<Constraint*,...>` in GCS.h / SubSystem.h / GCS.cpp).
Pointers sort by address, so the order the solver works in follows the memory layout of the process.
SolidExpress made it worse: `sxkernel/src/solver_planegcs.cpp` creates every solver number with its own `new double(...)`
(sketch params, ellipse axis ends, spline poles, dimension values in a separate vector), so their relative
addresses are whatever malloc hands out. Heap layout changes with environment size, startup timing, which suites
ran in parallel, ASLR, etc. A sketch that is under-constrained and has redundant constraints (the spanner's has
2-4 "redundants" per solve) then lands on different answers depending on that order.

Evidence it is address order and nothing else:

1. Two baseline runs with identical clicks diverge at step 14 ("Dim 50") in the 6th decimal
   (`params[0] 0.00000154858924 vs 0.00000210507155`), and later by millimetres. Same with ASLR off (`setarch -R`), so it is
   heap history, not just ASLR.
2. `--fixed-fps 60`, `taskset` to 1 core: still different every run (wall-clock frame rate is not it).
3. Camera is not it: in 84 logged clicks across runs, no camera tween was active and the pose never changed in the
   click (`logs/*.dbg.txt`, `DBGCAM` lines). A "wait for camera settle" gate (`FilmUI.wait_camera_settled`, in probe-instrumentation.patch)
   waited 1 frame every time and the run was bit-identical to the run without it. Not needed.
4. **The fix below makes runs bit-identical**: fixed build runs 1, 2, 3 (and a 4th with a pin experiment) give identical
   step logs for all 32 steps and the identical failure text (logs/fx1..fx3.dbg.txt, `cmp.py`: "no diff in 32").
5. Exact-change unit test (below): fails on the unfixed solver, passes on the fixed one.

### What the fix is (verified for repeatability, NOT enough to make the film pass)

`fix-planegcs-determinism.patch` (apply with `git apply` at the repo root; 1 test + 6 source files):

- `solver_planegcs.cpp`: one `StableDoubles` block (a reserved `std::vector<double>`, never reallocates, throws if too small)
  holds every number GCS points at, including dimension values, so address order == creation order.
  (It also removes a latent bug: `dim_values` was a vector reserved to constraints*4 and pointed into; a 5th push would have moved it.)
- `Constraints.h/.cpp`, `GCS.h/.cpp`, `SubSystem.h`: each `Constraint` gets a creation `serial`; every `map/set<Constraint*>` orders by it (`ConstraintLess`).
- `sxkernel/tests/test_solver_determinism.cpp` (regression test): solve a spanner-C sketch (ellipse, centrelines, jaw, 55/50/20 dims, parallel,
  not pinned), then 40 more times with the heap shuffled in between; require every param bit-identical.
  Control (unfixed): **FAILED** (logs/regression-test-control-FAIL.txt). Fixed: **passed, 41 assertions**
  (logs/regression-test-fixed-PASS.txt). I compiled and ran this test by hand (not through ctest); the Catch2 build is off by default.
  Built with the same Release flags; fixed libs saved at /workspace/sx-050/libs-fixed/.

### Once the solver is repeatable, the real film bug shows (deterministically)

With the fix every run fails at the same step. Frames below (rebuilt from sketch dumps after each film click; the box has no
GPU renderer for headless runs, so these are drawn from the solved sketch geometry, not screenshots):

| frame | what it shows |
|---|---|
| 01-fixed-before-dim20.png (click 16) | one ellipse region, centred on the origin, as the film expects |
| 02-fixed-after-dim20-ellipse-jumped.png (click 17) | typing **Dim 20** (jaw length) moved the whole sketch: ellipse centre (0,0) -> (-16.24, +1.18), ellipse angle 107 deg -> 138 deg, horizontal centreline y 0 -> 5 |
| 03-fixed-after-trim-retries-still-closed.png (click 22) | every "Trim C opening" click is aimed at the original place (uv -24.82,-3.41) so it hits nothing; 1 region, ellipse still closed -> "C ellipse stayed closed after trim" |

So the sketch **floats**: nothing in the film anchors the ellipse centre / sketch to the origin (the origin click is just
a number; no constraint), and the redundant constraints let the solver translate and rotate the whole thing to satisfy Dim 20.
The film then clicks at fixed (u,v) positions that assume nothing moved. Before the fix the amount of drift was luck:

| run (same code) | ellipse centre drift after Dim 20 |
|---|---|
| control build, run 1 (ct1) | 0.12 mm -> the first trim click works, C opens; run goes on and fails later (handle overflow, n=3, frame 06) |
| fixed build, runs 1-3 | 16.3 mm every time -> trim never works |
| baseline libs, other runs | various (closed ellipse / lower jaw eaten, frame 04 / n=2 / spins) |

04-baseline-run-lower-jaw-eaten.png: baseline run where the first Trim C opening click removed the *lower jaw line* instead of the
ellipse mouth (0 regions) — because the solved geometry sat somewhere else than the click assumed.
05/06 (control build): before the handle trim there is only the ring region (275 mm2); after it the C jaw pad is merged into the
handle (region 1 = 4427 mm2, region 2 = 585 mm2, ring 275 mm2) — the "C jaw pad lost / wrong region count" symptom from the task.

### Why it looks like "fails in the full suite, passes alone"

Each suite is its own process (own HOME, TMPDIR, Xvfb, game/ copy: run_suites.sh), headless with the dummy renderer, so there is
no Godot-level singleton, autoload or file to leak between suites; no predecessor test is needed, and there is no minimal predecessor.
(I did not bisect predecessors because it fails alone here.) What differs in a full run is the process environment, timing and 8 parallel
jobs, which change the heap layout and so the solver order. Each agent's change reshuffled the film's steps, which re-rolled the luck.
CI does not run these suites at all (ci.yml, linux-test-build.yml, walks.yml never call run_suites.sh; film_spanner is tier=full),
so "passes alone" only ever came from agents' own machines.

The earlier in-repo theories (Xvfb reuse, `cp --reflink`, hexkey C-pad golden) may have been real bugs, but they did not explain this failure; film_spanner
fails with none of them in play.

## What to do next (in order)

1. Apply fix-planegcs-determinism.patch (repeatable solves; also helps every other film/walk that flaked "run to run").
2. Anchor the sketch in the film and in the app: the first ellipse centre should create a Coincident to the origin (or the film should add a Fix
   on a point at the origin). My quick try, a `Fix` on the ellipse `center` role through `SxSketch.add_constraint("fix", ...)`, returned a constraint id but
   did not stop the jump (logs/pin1.dbg.txt: identical numbers) — Fix on an ellipse centre looks like a silent no-op; not investigated further.
3. Add the side-effect check the rung-8 rules ask for to sketch_front_c: after every dimension, the ellipse centre must not move more than
   0.5 mm (this catches "Dim 20 moved the whole sketch" at the step that does it).
4. Re-run the film 5x; a pass needs the same result every time.

## Drag question (Andy)

No drag is used in the spanner path: it uses injected clicks (`x11_click_screen`), zoom lerps per frame (`_lerp_pose_and_pointer`, absolute start->end by t),
and typed numbers. Code that does sum relative motion per event: `orbit_camera.gd:355-357` (pan/orbit by `mm.relative`) and
`viewport_interaction.gd:3674-3680` (select gesture start = screen - relative). Measuring from start-vs-current would be safer there, but it
is not involved in this failure.

## Caveats

- Libs: baseline runs used the Dec 14 09:09 box build (kernel at 6019bbf2) with scripts at 5cd5712e; the kernel diff between the two is only
  `ops_dress.cpp` (fillet), not the sketch. Control and fixed runs were built fresh at 5cd5712e with identical flags (control = fix reverted).
- The box is loaded by another process (lotus-miner at ~450% CPU), so runs are slow and sometimes hit my 240-500 s limits (counted as "spins").
- I never ran the whole 269-suite order; the suite-order bisect from the brief was skipped as moot.

## Files

- 01-06 *.png frames; plot.py draws them from sketch dumps; cmp.py finds the first differing step between two logs.
- fix-planegcs-determinism.patch (kernel fix + regression test); probe-instrumentation.patch (film step logging, sketch dumps, camera settle gate; test-only, off unless env vars are set).
- logs/: per-click step logs (fx = fixed, ct = control, p1 = baseline with camera lines), regression-test outputs.
