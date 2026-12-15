# Rung 8 result — confirm-r24 (fix8s)

One-clean `SX_JOBS=1 SX_WALK_JOBS=1 tools/confirm_all.sh` from row 1 (`--a15`, no restores, checkpoint OFF) at `build/confirm-r24`. Start 2026-12-14T22:38:07Z, end 2026-12-15T02:27:04Z. Confirm product `03a23dc1`. Head after this run adds `XY_ALIGN_MM` 3.0 + A24 harness require-fillet. No PR.

Harness: zoom-to-target before geometry clicks; tutorial numbers typed. Snapshots after every walk row. Confirm_all stays full-chain at Xvfb 1280×800.

| Bar | Count |
|---|---|
| Head sha | confirm product `03a23dc1`; A24 XY_ALIGN 3.0 + harness after this run |
| Confirm sha | `03a23dc1` (`build/confirm-r24`) |
| Walk 1 | **75** FAIL 2. N17 leftover Esc **PASS** (`Selection cleared`). Extra **N21b 7/9** (3-try flake; r22 7/9, r23 8/9, r24 7/9). A15 godot floor. wrench **28/28** blank **5/5** nut **7/7**. Expected 77 class (A15 only) — worse by N21b |
| Walk 2 | **43** FAIL 1. A9 Fillet **4 edges 10.00** (r=100 leftover **CLOSED**). A25 floor. Expected 44 class |
| Walk 3 | **45** FAIL 1. L7 cap-colour **PASS** `[158,168,184]`. A26 floor. Expected 46 class |
| Walk 4 | **31** FAIL 1 (A21 floor). A10 **PASS cons=2**. **VERIFIED**. Expected 32 class |
| Walk 5 | **35** FAIL 1 (A25 floor). A12 Vertical **PASS**. Expected 36 class |
| Walk 6 | **45** FAIL 1 (A36 floor). A12 **80 PASS**. A13 revolve **PASS**. Expected 46 class |
| Walk 7 | **41** FAIL 5. Isolated iso-walk7 was **45 FAIL1** A24 **PASS** vol **38967.9 8/8**. Full-chain A24 **PASS** n=2 but fillet **did not apply** (limit-26 warn, vol **41698** unchanged, Timeline no fillet — [7-A26-neck](failure-shots/7-A26-neck/) f001 R30 still armed, sharp C crotch). A26 neck **4/5** vol **41852**. L4 one-fillet. A34/N4 vol **37988.8** **7/8**. A37 floor. Worse than expected **46** / main 13a73865 |
| Walk 8 | **47** FAIL 1 (A37 floor). pin **3/3** pipes **5/5** bolted **7/7** final **10/10**. Expected 48 class |
| `check_rung05` | **10/10** |
| `check_rung06` | revolve **3/3**, sweep **4/4**, final **7/7** |
| `check_rung07` | boss **5/5** neck **4/5** final **7/8** vol **37988.8** bbox **281.450** |
| `check_rung08` | pin **3/3** pipes **5/5** bolted **7/7** final **10/10** |
| Other checkers | wrench **28/28**, wrench-t14 **18/22 DIAG** (T=14), nut **7/7** |
| Headless | **264/1** (`film_spanner` overflow n=5 **4000/589.7/585.4/427.1/275.2** — 3-strike, carry rung 9) |
| Kernel | **508/0** (11551) + sxvoice **8/0** |
| Lint | **268** (e2e clean) |
| Critique | **8/10** |

## Recess / volume (one line)

Walk 7 confirm-r24 C pad kept through A21 (C **1495.8** ring **275.2**). A24 R30 kernel/UI refused `limit 26` at the 6 mm crotch (`is_neck` XY_ALIGN 1.0 too tight on tessellated drift); harness false-PASSed on bbox_y + 2 ids with **no fillet feature**. Neck vol **41852** / final **37988.8** (2.0% below 38782). Isolated same product (pre-3.0): A24 dv **+972** vol **42669** then **8/8** **38967.9**. After r24, `XY_ALIGN_MM` 3.0 + require-fillet-feature; isolated verify A24 **fillet 4** vol **42674**, neck **5/5** **42836**.

## Critique — 8/10 (pass ≥ 9)

Judged against [How to Sketch Combination Spanner in Solidworks](https://www.youtube.com/watch?v=RZB8m9li098) and stills `docs/loop/rung-07-frames/` t0181–t0516.

Named tools fire: 3-point Arc then typed R15 (walk 7 A9 labels include **15**), 17° held. Power Trim of the C mouth ([t0385.jpg](rung-07-frames/t0385.jpg)): confirm A10/A21 **PASS** `elliptical_arc` C **1495.8**. Walk 4 A10 both construction ([walk4 A10](failure-shots/4-A10-construction-source/) live **cons=2**). Walk 6 A13 revolve. Walk 1 N17 third Esc **Selection cleared**. Walk 2 A9 **Fillet 4 edges 10.00**. Walk 3 L7 cap `[158,168,184]` ([3-L7-cap-colour](failure-shots/3-L7-cap-colour/) closed this run).

Findings that keep it off 9:

1. **Walk 7 A24/A26** R30 did not land. [7-A26-neck](failure-shots/7-A26-neck/) **f001**: Timeline `sketch 1 / extrude 2 / extrude 3` (no fillet), Fillet chip **R 30 mm** still armed, one 6 mm edge selected, C crotch sharp. iso-walk7 same HEAD **f001-class** applied (`fillet 30=ok: 1805.0`, vol **41697→42669**). Source after this run: `XY_ALIGN_MM` 3.0 + harness requires a new fillet feature.
2. **Walk 1 N21b** 7/9 wall samples ([1-N21b-8-of-9-free](failure-shots/1-N21b-8-of-9-free/) f012–f016 badges on the shaft). 3-try flake (7/9, 8/9, 7/9). Finding.
3. In-suite `film_spanner` handle overflow n=5 **4000/589.7/585.4/427.1/275.2** (C split) — 3-strike, carry rung 9.
4. **Hex wires** — [t0235.jpg](rung-07-frames/t0235.jpg). **Hidden Lines Removed** — [t0321.jpg](rung-07-frames/t0321.jpg).

Closed vs confirm-r23: walk 3 L7 cap; `replan19_keys` echo 200 (in-suite green); original Godot 6 minus `film_spanner`; walk 7 A24 isolated 8/8 (full-chain still missed). Walks 2/3/4/5/6/8 at expected class. Walk 1 extra N21b; walk 7 worse. Headless **264/1** (r23 **264/2**). leftover-hex sketch 4; polyline C; skip elliptical trim; body-mirror for origin Front; major along 17°; racetrack inset; band loosening.
