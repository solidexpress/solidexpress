# Rung 8 failing — confirm-r12 (merge-prep, 3 tries exhausted)

Test-and-fix on `cursor/rung-08-20261019` confirm `dafbd6d9` (film `cd537c7b`). Do not open a PR. Do not edit `docs/plan/STATUS.md`. Do not commit `.uid`.

One-clean `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` from row 1 finished 2026-12-10T17:40:33Z at `build/confirm-r12`. Kernel **497/0** (11479). Lint **266**. Headless **262/1**. Walks 1–6 and 8 at expected row totals. Walk 7 **46 FAIL 8**. wrench-t14 **18/22** stays DIAG (T=14).

Godot-floor (not product): r1 A15, r2 A25, r3 A26, r4 A21, r5 A25, r6 A36, r7 A37, r8 A37 — all `suites: 262 run, 1 failed` (`film_spanner`). Walk 7 also has product FAILs (A9 cascade).

## Remaining (3 tries used; do not loosen bands)

### Film Convert+Offset never closed (isolated 3/3)

Walk A29 Convert of the filleted handle-top + Offset 5 Reverse still closes at area **1895** Cut Blind 1 on this confirm (A18 xmin **22.944**, A21 n=3). Do not touch that path (trim/solver remap, contour west-cap, Mirror on-axis skip, `kOffsetters` elliptical_arc, edge chord-centre mid).

`film_spanner` now Convert → prune → select → Offset 5 Reverse → Cut Blind 1 first; racetrack 40–215 only if that cut fails (same sketch `clear_profile_ents`). Isolated tries:

| try | HEAD | offset_ok | film | vol | notes |
|---|---|---|---|---|---|
| 1 | `f5ce2a93` | false (y=5 line) | 12/1 FEATURES extra sketch | 38970.855 | racetrack in a **second** sketch |
| 2c | `074be694` | false | **12/0** | 38966.945 | same-sketch racetrack; leftover Xvfb :40 C-pad n=2 flake killed first |
| 3 | `cd537c7b` | false | **12/0** FEATURES exact | 38966.945 | refill `sm.selected` after Offset ARM_CLEAR; `offset select n=18` |

Root cause: film Convert of handle-top (edge filter + 3 mm dedup) still keeps **C-jaw crumbs and duplicate arcs** — dump n=18 line/arc/elliptical_arc. Offset `_resolve_sources` takes line/arc/circle only (elliptical_arc is not a KIND). That set Offsets to **four 0-area chips**, not 1895. Walk prune drops chain-breakers; film `prune_stray_convert` only deletes short lines with \|y\|<8.5. ARM_CLEAR on Offset arm was a real bug (try 3 refill); it was not sufficient. Do not inset the racetrack. Do not loosen 0.5%.

Isolated racetrack fallback dv **−1925**, checker **8/8**, FEATURES `sketch 1, extrude 2, extrude 3, fillet 4, fillet 5, sketch 6, extrude 7, fillet 8, mirror 9, fillet 10`.

### In-suite `film_spanner` 12/7 (C-pad n=2)

confirm-r12 dummy-renderer in-suite: after handle trim **n=2** (handle **3999.1** + ring **275.2**, C gone). R30 fillet failed (limit 10.214; 6 mm vertical at (22.937, 10)). FEATURES `sketch 1, extrude 2, extrude 3`. 3mf vol **26743**. Never reached Convert/Offset/racetrack.

confirm-r11 in-suite dummy **had** n=3 C **1495.8** handle **3999.9** ring **275.2**, neck **42851**, racetrack **38977.036** (1.1 over 38976) → **12/2**. Isolated Xvfb try 3 **n=3** / **12/0**. C-pad click is display-sensitive; leftover Xvfb :40 previously caused n=2. Dummy vs lavapipe is the in-suite/isolated split. Not a band issue.

### Walk 7 A9 R15 flake on this confirm

A9 3-point Arc armed; radius **12.96** not 15. C opening xmin **−25.214** (want −24.95±0.2). A23 boss **4/5**. A24 R30 `graph_add_fillet failed` (runner-gap). A26 neck **41858** **3/5**. L4 missing fillet 5. A34 **37994** **6/8**. N4 same bbox/vol. A18/A21/A29/A32 still ran; A29 Offset **1895** still PASS. Film/docs only vs `c76c2518` — not a walk-7 product edit. No restore (one-clean confirm).

| try | HEAD | A18 west xmin | A26 neck | A34 final | notes |
|---|---|---|---|---|---|
| confirm-r8 | `fed0a886` | west chord | **42370** | **38528** | recess *did* cut |
| confirm-r9 | `b8d12a1a` | **22.944** | **42836** PASS | **42836** FAIL | seated ellipse; racetrack open-shell |
| confirm-r10 | `700cfb69` | **24.009** FAIL | **42393** FAIL | **38551** FAIL | Convert analytic; Cut closed; west drifted |
| walk7-r11c | `60f14706` | **22.944** PASS | **42834** PASS | **38991** FAIL | A32 R1 ids=[] (mid=endpoint) |
| confirm-r11 | `c76c2518` | **22.944** PASS | **42834** PASS | **38970** PASS | R1 n=48; film **38977** |
| confirm-r12 | `dafbd6d9` | **22.944** PASS | **41858** FAIL | **37994** FAIL | A9 r=12.96; film in-suite C-pad n=2 |

## Closed this round (film only)

- `film_spanner` Convert+Offset first; same-sketch racetrack fallback if cut fails; kernel_cut last resort.
- Offset ARM_CLEAR: refill line/arc/circle into `sm.selected` after arm.
- Isolated racetrack fallback **12/0** vol **38966.945** in 0.5%.
- Walk 7 product path **not** edited. A29 still **1895** on this confirm.

## Known findings (carried to rung 9)

- **wrench-t14 18/22 DIAG (T=14).** Four checker rows are T=14 vs the 10 mm head. By design on the DIAG part (same as rungs 1–7); not a regression. Full wrench checker stays **28/28**.
- **Hex wires (t0235).** Lesson Power-Trims inside both AF-25 hexes to a 12-point star in Sketch1. We leave two closed AF-25 polygons; kernel overlapping-hex punch is the same ring **275.2**. Wires differ; solid matches.
- **C-head R1 (t0498).** Lesson fillets the outer C (tangent-propagated Edge\<1\>, Arc Length 139.23) then remaining. Walk/film `fillet_remaining` is box-end 12-point face rims only (n=48 on r11, dv≈−21). C-head 10 mm Z-edge pulled xmin (281.09) and leftover UI created `fillet 11 failed`.
- **Hidden Lines Removed (t0321).** Lesson uses HLR after Exit Sketch. W cycle stays Shade / Edges / Wire. Viewing-only; no geometry effect.
- **Film Offset of Convert’d handle-top.** 18 ents / 0-area chips; elliptical_arc not an Offset KIND; film prune too weak vs walk chain-breaker prune. Isolated racetrack in-band; in-suite needs C-pad n=3 first.
- **In-suite C-pad n=2.** Dummy-renderer film lost the C after handle trim; R30 died; **12/7**. Isolated Xvfb kept n=3. Same as leftover-Xvfb flake.
- **Walk A9 3-point R15 click.** This confirm r=12.96; r11 was 15. Cascade bbox/R30/volume. Re-run walk 7 only if a later rung owns it — this merge-prep did not restore.

## Not this round

No fourth film try. No band move. No racetrack inset. No walk-7 product edit. No PR. Headless **262/1**. Walk 7 not product-green on this confirm.
