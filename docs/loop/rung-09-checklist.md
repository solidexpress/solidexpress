# Rung 9 walk rows — Lesson 2 Tutor2 + assembly

35 rows. Frames: `docs/loop/rung-09-frames/`. Fillet **R5** (classic). Shell front 4, offset 2 reverse, cut 20.

| Id | Chunk | What |
|---|---|---|
| N1 | t2_base | Window 1280×800, chrome inside |
| A1 | t2_base | New part, Front/sketch |
| A2 | t2_base | Center rectangle 120×120 |
| L1 | t2_base | Rect / Smart Dim / Convert / Offset |
| A3 | t2_base | Dim both sides 120, lengths 120 |
| N2 | t2_base | Zero dim refused |
| A4 | t2_base | Extrude Blind 90, `check_rung09 t2_base` |
| A5 | t2_base | Save `t2_base.sxp` |
| A6 | t2_fillet | Fillet 5, four vertical corners |
| L2 | t2_fillet | Fillet chip |
| A7 | t2_fillet | Apply, `t2_fillet` checker |
| A8 | t2_fillet | Save `t2_fillet.sxp` |
| A9 | t2_shell | Select +Z face, Shell chip |
| A10 | t2_shell | Thickness 4 |
| A11 | t2_shell | `t2_shell` checker, save |
| A12 | t2_rim_cut | Face sketch, Convert outer rim |
| L3 | t2_rim_cut | Offset 2 Reverse |
| A13 | t2_rim_cut | Apply offset |
| A14 | t2_rim_cut | Cut Blind 20, checker |
| A15 | t2_rim_cut | Save `tutor2.sxp`, `final` |
| A16 | asm_insert | New Assembly |
| L4 | asm_insert | Insert → Components |
| A17 | asm_insert | Insert tutor1 fixture |
| A18 | asm_insert | Insert tutor2 |
| A19 | asm_insert | `asm_insert` dump |
| A20 | asm_mates | Edge coincident (lip) |
| A21 | asm_mates | Right faces coincident |
| A22 | asm_mates | Top faces coincident |
| A23 | asm_mates | Save |
| A24 | export | `asm_mates` checker |
| A25 | export | 3MF via existing writer |
| A26 | export | Reopen |
| A27 | floor | Instances + mates present |
| N3 | floor | HLV skipped (WP5 log) |
| A28 | floor | Headless evidence (`--a15`) |
