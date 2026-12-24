# Rung 9 BUILD result (P19)

Branch: `cursor/rung-09-20261224` (from F4 `7243a405`). No PR. No merge.

## WP status

| WP | Status | Notes |
|---|---|---|
| WP1 Tutor2 part | pass | 120×120×90, R5, shell 4, lip 2×20. Checker + Catch2 + `run_rung09_part.gd` |
| WP2 Assembly | pass | generic `MateType::EdgeCoincident`; tutor1+tutor2; two plane coincidents |
| WP3 Snaps | pass | F4 `pierce_uvs`; Ctrl suppress; typed values win |
| WP4 Live auto-dim | pass | weak lengths; type strengthens; F1/F3 conflict list |
| WP5 Hidden-line | logged | SHADED / SHADED_EDGES / WIREFRAME only; N3 skip |
| WP6 Walk 9 | pass | 35/35 try10; 64 clicks, 60 keys; subsections + `confirm_all` walk 9 |

## Walks (registry)

77 / 44 / 46 / 32 / 36 / 46 / 46 / 48 / 35.

Walk 9 try10 (`build/walk9-try10`): **35 PASS**, wall 391.6s, 64C 60K.
A14 lip reseed; A20 edge coincident solved; A24 counts (nested AABB is F10);
A27 instances 2, mates 4 (Fixed + 3 coincident); A28 kernel/godot/lint green.

## Confirm

`SX_WALK_JOBS=2 SX_CONFIRM_DIR=build/confirm-r09b tools/confirm_all.sh`
(checkpoint OFF, 1280×800) on `7150f3bb`: **exit 0**.

- kernel 549 cases / 12448 assertions (+ sxvoice 8/1)
- Godot 171/0; lint_suites 175; `test_check_rung09.py` 15/15
- walks 77 / 44 / 46 / 32 / 36 / 46 / 46 / 48 / **35** (walk 9 64C 60K)
- checkers: t2_base 3/3, t2_fillet 7/7, t2_shell 9/9, t2_rim_cut 11/11, final 11/11

## Critique

**9/10** on try10, same product as the walk-9 green commit.

- [01-t2-base.jpg](rung-09-frames/01-t2-base.jpg): A2–A4 Front 120×120, Blind 90, bbox ±0.2.
- [05-t2-rim-cut.jpg](rung-09-frames/05-t2-rim-cut.jpg): A12–A14 Convert+Offset 2 + Cut 20; volume 196753. Convert of filleted rim is not a closed R5 wire (logged); walk reseeds the 2 mm band.
- [07-mate1-edges.jpg](rung-09-frames/07-mate1-edges.jpg): A20 `edge_coincident` solved (Tutor1 +Y rim ↔ Tutor2 lip outer).
- Off-1: WP5 HLV ([03-hidden-lines.jpg](rung-09-frames/03-hidden-lines.jpg)) and F10 nested AABB ([10-orientation.jpg](rung-09-frames/10-orientation.jpg)).

## Findings

`docs/loop/rung-09-failing.md`.
