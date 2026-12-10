# Rung 8 failing — confirm-r9 (round 9)

Test-and-fix on `cursor/rung-08-20261019` confirm `b8d12a1a`, head `d73e22f0`. Do not open a PR. Do not edit `docs/plan/STATUS.md`. Do not commit `.uid`.

One-clean `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` from row 1 finished 2026-12-10T04:40:24Z at `build/confirm-r9`. Headless **262/0**. In-suite film **12/0**. Walks 1–6 and 8 at expected totals. wrench-t14 **18/22** stays DIAG (T=14).

## Remaining (3 tries, do not loosen bands)

### Walk 7 A34 / N4 — recess Cut after both R30 crotches

A18 ellipse west **(22.94, 10) / (23.93, −10)** xmin **22.944** (t0285/t0315). A26 neck **42836** in [42519, 42947] (both crotches, film dv **971**).

A29 Convert+Offset then recovery racetrack 40–215×11 Cut Blind: `open shell (74/6517 edges not shared twice)`. A34 **42836** vs 38782 (still neck). A30 no R3 edges. L5 no extrude 7. Final checker **5/8**.

| try | HEAD | A26 neck | A34 final | notes |
|---|---|---|---|---|
| confirm-r8 | `fed0a886` | **42370** | **38528** | west chord; recess *did* cut |
| confirm-r9 | `b8d12a1a` | **42836** PASS | **42836** FAIL | seated ellipse; racetrack overlaps R30 top |
| `36178d14` | inset 56–204 + midplane on open-shell | — | — | no second all-8 confirm; isolated walk7 retry was dirty/flaky |

Film in-suite Blind Cut **extrude 7**, final **38958** in 0.5%. Do not loosen.

40 PASS / 6 FAIL (A30, A34, A35, L5, N4, A37 leftover graph errors). Boss **5/5**. Neck **5/5**. Final **5/8**.

## Closed this round

- Neck-fillet rematch encapsulated (`is_neck`, window `max(2,min(8,0.25*r))`, crumb-only skip, mixed over-limit refuse). Walk 3 **46/46**. Kernel plate r=30 refuse test.
- Handle west seated on 17° ellipse (drop Symmetric, coincident, re-seat after solve). A26 **42836**.
- Per-suite Xvfb `DISPLAY` (hexkey-then-spanner no longer punches C). `XDG_RUNTIME_DIR` already unique.
- `finish_extrude` Blind sliver retry **<40 mm³** (not 100; 8×4×2.5 pocket stands).
- `rung07_boss` in-sketch hex punch; neck **42837**.
- In-suite `film_spanner` **12/0** (kernel_cut used; R30 dv 971).
- Walks 1 **77/77**, 2 **44/44**, 4 **32/32**, 5 **36/36**, 8 **48/48** (no godot-floor; headless 262/0).

## Not this round

wrench-t14 **18/22 DIAG** (T=14). No PR. Recess racetrack inset not re-confirmed on all 8.
