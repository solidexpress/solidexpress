# Loop docs

Priority order: [`docs/plan/ROADMAP.md`](../plan/ROADMAP.md). Training ladder: [`docs/plan/ladder.md`](../plan/ladder.md). Stage 1: [`stage1-callgraph.md`](stage1-callgraph.md), [`stage1-lib-progress.md`](stage1-lib-progress.md). F1 kernel honesty: [`foundation-f1-progress.md`](foundation-f1-progress.md). F2 ExactValue: [`foundation-f2-progress.md`](foundation-f2-progress.md). F3 diagnostics UI: [`foundation-f3-progress.md`](foundation-f3-progress.md). F4 SelectByRule: [`foundation-f4-progress.md`](foundation-f4-progress.md).

What remains here is the live contract, not the per-round plans:

- `automation-bridge.md` — test-only localhost JSON bridge (`SX_AUTOMATION=1`)
- `linux-test-build.md` — rolling Linux GUI-test tarball
- `rung-01-replan-21.md` — 77-row checklist the walk implements
- `rung-02-plan.md` — rung 2 (the SolidWorks box): gap analysis, work packages, 44-row checklist, `check_rung02.py` spec
- `rung-03-plan.md` — rung 3 (SOLIDWORKS Lesson 1: Parts, video depth 30): measured gaps, work packages, 46-row checklist, `check_rung03.py` spec
- `rung-03-result.md` — confirm pass (`tools/confirm_all.sh` counts)
- `rung-04-plan.md` — rung 4 (Pano Central hex key, Swept Boss): measured gaps, work packages, 32-row checklist, `check_rung04.py` spec
- `rung-04-checklist.md` — 32 walk rows
- `walk_rung04.py` listed with the other walks
- `rung-05-plan.md` — rung 5 (UBC ELEC391 Exercise 3: pipe section): measured gaps, work packages, 36-row checklist, `check_rung05.py` spec
- `walk_rung05.py` listed with the other walks
- `rung-06-plan.md` — rung 6 (SolidWorks Revolve & Sweep candlestick): measured gaps, 16 work packages, 46-row checklist, `check_rung06.py` spec
- `rung-06-checklist.md` — 46 walk rows
- `walk_rung06.py` listed with the other walks
- `rung-07-plan.md` — rung 7 (Mahtabalam combination spanner): measured gaps, 10 work packages, 46-row checklist, `check_rung07.py` spec
- `rung-07-checklist.md` — 46 walk rows
- `rung-07-result.md` — confirm pass (`tools/confirm_all.sh` counts)
- `rung-07-failing.md` — handoff: checklist rows still red (none at `45e96e3`)
- `walk_rung07.py` listed with the other walks
- `rung-08-state-sharing.md` — why C-pad / selection / fillet / place leaked across sessions; source teardown + isolation tests
- `side-effects.md` — per-step state snapshot/diff tool and leftover-delta ledger
- `click-counts.md` — per-walk click/keystroke totals (informational; live counts from confirm)
- `post-rung-08-findings.md` — carried fix8x leftovers; sidecar 3MF is F10
- [`failure-shots/INDEX.md`](failure-shots/INDEX.md) — text record of every walk FAIL. Images (`before.png` / `after.png` / frames) and `report.html` are **not** in git; they are the walks workflow Artifacts zip `failure-shots.zip` (retention 90 days). Open that zip from the run's Artifacts tab.
- `rung-08-plan.md` — rung 8 (UBC ELEC391 Ex 4 pipeline assembly): 25 work packages, 48-row checklist, exactness/spline track
- `rung-08-checklist.md` — 48 walk rows
- `rung-08-prep.md` — pre-plan notes (frames win over prep)
- `rung-08-result.md` — confirm pass (`tools/confirm_all.sh` counts; confirm-r33 77/44/46/32/36/46/46/48)
- `rung-08-failing.md` — handoff: checklist rows still red (none at confirm-r33)
- `rung-08-checkpoints.md` — independent subsection loads (confirm stays full-chain)
- `rung-08-build-diff.md` — walk 7 vs tutorial frames
- `walk_rung08.py` listed with the other walks
- `post-rung-03-result.md` — confirm pass after the rung-3 layering pass (headless 214)
- `post-rung-04-result.md` — confirm pass after region pick, click budget, hexkey film
- `post-rung-05-result.md` — confirm pass after the flanged-pipe film (headless 229)
- `post-rung-06-result.md` — confirm pass after Part A + candlestick film
- `post-rung-07-result.md` — confirm pass after Part A + combination-spanner film (headless 245)
- `post-rung-08-result.md` — confirm pass after pipeline film (headless 269)
- `rung-09-prep.md` — Lesson 2 Assembly (Tutor2) mapping, gaps, checker numbers
- `rung-09-plan.md` — P19 scope (WP4/WP5/WP6/WP9/WP10 only)
- `rung-09-checklist.md` — 35 walk rows
- `rung-09-result.md` — BUILD progress / confirm counts
- `rung-09-failing.md` — HLV gap, F10 transforms, volume pin
- `rung-09-frames/` — labeled schematics (YouTube au8Vdnw-XyU was IP-blocked)
- `rung-11-result.md` — printable C-clamp (Walk 11, 9 `c11_*` rows, 6-object 3MF)

The walks are `python3 -m walk.cli --rung N` (PYTHONPATH=`tools`; shims `tools/walk_rung01.py`…`walk_rung11.py` still work): 77 / 44 / 46 / 32 / 36 / 46 / 46 / 48 / 35 / 12 / 9 rows. A walk is a `Rung` in `tools/walk/rung.py`: rows, chunks, checkpoints, checker, expectations. History of deleted per-round plans: `git log --diff-filter=D --name-only -- docs/loop`. `tools/gui_click_probe.sh` stays: it sends real X11 clicks, which the in-engine bridge does not; it is the dead-first-click probe from re-PLAN 17.
