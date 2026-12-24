# Rung 9 BUILD progress (P19)

Branch: `cursor/rung-09-20261224` (from F4 `7243a405`). No PR.

## WP status

| WP | Status | Notes |
|---|---|---|
| WP1 Tutor2 part | in | checker, Catch2 replica, `run_rung09_part.gd` |
| WP2 Assembly | in | `MateType::EdgeCoincident`, `run_rung09_asm.gd` |
| WP3 Snaps | in | F4 `pierce_uvs` + Ctrl suppress |
| WP4 Live auto-dim | in | `add_weak_length_dims`; type strengthens; driven/weak color |
| WP5 Hidden-line | logged | `rung-09-failing.md` |
| WP6 Walk 9 | in | 35 rows, subsections, `confirm_all` walk 9 |

## Walks

Registry frozen: 77 / 44 / 46 / 32 / 36 / 46 / 46 / 48 / 35.

Confirm: not yet run on this commit (`SX_WALK_JOBS=2 tools/confirm_all.sh`).

## Critique

Pending frames on the same build: `01-t2-base.jpg`, `05-t2-rim-cut.jpg`,
`07-mate1-edges.jpg`. Off-10 only for HLV / display states (logged) or R10
mutant (locked R5).
