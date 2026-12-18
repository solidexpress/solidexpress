# Post-rung-8 cleanup — confirm pass

One-clean `SX_JOBS=1 SX_WALK_JOBS=1 SX_CONFIRM_DIR=build/confirm-pr08 tools/confirm_all.sh` from row 1 (`--a15`, checkpoint OFF, 1280×800). Start 2026-12-18T11:40:34Z, end 2026-12-18T14:29:34Z. Wall 10380 s. `CONFIRM_RC:0`. Branch `cursor/post-rung-08-cleanup-20261218-2bc9`. No PR. Do not edit `docs/plan/STATUS.md`.

Harness: zoom-to-target before geometry clicks; tutorial numbers typed. Snapshots after every walk row. Dummy renderer for headless. Walks on Xvfb 1280×800.

| Bar | Count |
|---|---|
| Walk 1 | **77** FAIL 0. wrench **28/28**. 289C 443K |
| Walk 2 | **44** FAIL 0. 124C 111K |
| Walk 3 | **46** FAIL 0. Checkers **29/29**. 108C 139K |
| Walk 4 | **32** FAIL 0. Final **5/5**. 77C 35K |
| Walk 5 | **36** FAIL 0. Final **10/10**. 125C 142K |
| Walk 6 | **46** FAIL 0. Final **7/7**. 305C 102K |
| Walk 7 | **46** FAIL 0. A21 C **1495.8**. A26 **5/5** vol **42843.108**. L4 two fillets. A34 vol **38979.723**. 363C 203K |
| Walk 8 | **48** FAIL 0. final **10/10**. 14C 124K |
| `check_rung05` | **10/10** |
| `check_rung06` | **7/7** |
| `check_rung07` | **8/8** vol **38979.723** bbox **281.45×54.59** |
| `check_rung08` | **10/10** |
| Other checkers | wrench **28/28**, wrench-noext **28/28**, wrench-t14 **18/22 DIAG** (T=14), thick **7/7**, nut **7/7**, blank **5/5** |
| Headless | **269/0**. Isolated `film_pipeline_tests` **11/0**, checker **10/10**. Smoke skip `pipeline` owned by `film_pipeline_tests` |
| Kernel | **516/0** + sxvoice **8/0** |
| Lint | **273** suites ok (93 ci, 176 full, 4 known-red) |
| Critique | **9/10** |

DIAG 18/22 is the four T=14 rows, by design. The four known-red suites are not in the 269. `run_film_caption_tests.gd` and `run_ui_scroll_tests.gd` stay unregistered. Featured website set stays 12 (`website_demos: ok — 17 curated, home=ubc_wrench,pliers_motion,flanged_pipe,loft_guide_rail`). No `.webm` / `.vtt` on this branch.

A3: `git ls-files docs/loop/failure-shots | grep -E 'png|jpg|report.html'` empty. `.gitignore` already ignores those globs.

## Recess / volume (one line)

Walk 7 A21 C pad **1495.8**. L4 two fillets. A26 **5/5** vol **42843.108**. A34 **38979.723** want 38800 ±0.5% (watertight T-junction fill, in-band). Walk 8 assembly **10/10**. Walk 3 final **29/29**. Walk 1 wrench **28/28**.

## Critique — 9/10 (pass ≥ 9)

Judged against [How to Sketch Combination Spanner in Solidworks](https://www.youtube.com/watch?v=RZB8m9li098) and stills `docs/loop/rung-07-frames/` **t0181** (C + Ø33 hex, Polygon 6, R15/20/50) and **t0516** (finished combo: Extrude1/2, Fillet1–5, Cut, Mirror).

Walk 7 A21 C **1495.8** matches t0181 C pad. L4 two fillets + A26 **42843.108** + A34 **8/8**. Walk 8 bolted stack **10/10**. Isolated `film_pipeline` checker **10/10** at bbox **322.497×228.995×1040.000**. Godot **269/0**.

Off 10: A24/A25 first pick still hits a 6 mm vertical before rematch (logged, fillets land). A34 **38979.7** vs 38800 is filled T-junctions, in-band.

Walks **77/44/46/32/36/46/46/48**. Godot **269/0**. Kernel **516/0**. Pass gate met. No PR.

## Film

`pipeline` enabled, no `website` object, not on the 12-card homepage. C-one `film_pipeline_tests` **11 checks, 0 failures**, `check_rung08.py final` **10/10**. Dummy renderer click-picks the wrong face (finding 3); the film drops those mates and `add_mate`s by id, seats pipe-2 at z=520, parks the wrench at (200, 94, 250) without a trailing solve.

WebM VP9 1600×900, container **263.866 s**, last caption **00:09:02.700**. Poster `website/assets/screenshots/pipeline.png` (1600×900). WebM/VTT not in git (`/opt/cursor/artifacts/pipeline.webm` and `.vtt`, `/tmp/sx-movies/`).

Pending publish (token cannot upload to Release `demo-movies`):

```
gh release upload demo-movies -R solidexpress/solidexpress --clobber pipeline.webm pipeline.vtt
SX_MOVIES_OUT=/tmp/sx-movies SX_SKIP_UPLOAD=1 scripts/sx-publish-demo-movies pipeline
```

Then a person who can upload decides whether to feature it. Do not grow the homepage past 12.

## Rung 9 prep (docs only)

- `docs/loop/rung-09-prep.md` — Lesson 2 Assembly (Tutor2) mapping, gaps, locked numbers
- `docs/loop/rung-09-plan.md` — P19 scope (WP4/WP5/WP6/WP9/WP10 only; skip WP1/2/3/7/8/11/12)
- `docs/loop/rung-09-frames/` — labeled schematics (YouTube `au8Vdnw-XyU` was IP-blocked)

## WPs

None reverted. A3 verify-only (no commit).

| WP | Title | Net |
|---|---|---|
| A1 | clock and lint line | empty commit (`d7214ea5`); lint 272, Godot 268, kernel 516, dry-runs 75/44/46/32/36/46/46/48 |
| A2 | spent docs | `post-rung-07-cleanup.md`, `rung-08-progress.md` removed; STATUS untouched |
| A3 | failure images | verify only; none tracked |
| A4 | click counter | per-row `NC MK` in WALK_LOG; live totals in `click-counts.md` |
| A5 | carried findings | log only (`post-rung-08-findings.md`); `film_spanner` closed; sidecar 3MF is F10 |
| A6 | dead code | unused twelve-point recovery + walk helpers |
| B1 | pipeline film | enabled, not featured; C-one 11/0, 10/10; poster committed |
| C1 | Tutor2 frames | `rung-09-frames/` labeled JPGs |
| C2 | rung-09-prep.md | steps → mapping, gaps, walk 9 checkpoints |
| C3 | rung-09-plan.md | P19 keep WP4/5/6/9/10 |
| Gate | confirm_all + this file | `CONFIRM_RC:0` at `build/confirm-pr08` |
