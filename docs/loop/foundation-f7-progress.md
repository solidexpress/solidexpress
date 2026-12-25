# Foundation F7 — Handles (DragRuler, Press-Pull, triad)

Pass P22. Branch `cursor/foundation-f7-handles-20261225` from
`cursor/foundation-f6-command-ux-20261224`. No PR. Do not merge. Do not edit
`docs/plan/STATUS.md` or `VERSION`.

Sources: ROADMAP F7; Stream 2 Q1/Q4/M8; `docs/plan/mcp-parity-template.md`.

## Sub-moves

- F7-a: shared `DragRuler` (zoom-scaled 1.0 / 0.5 / 0.1 mm), Tab / pill → F2 ExactValue, InputQueue start-vs-current. **done**
- F7-b: one Press-Pull verb; sketch region → extrude/cut; graph-body face → recorded `Move face` DirectEdit. **done**
- F7-c: compact triad (translate + rotate) + drag-sign fillet/chamfer + radius eyedropper. **done**
- F7-d: `handles` + book-holder suites, MCP parity, confirm_all, critique. **done**

## Gate result (`SX_WALK_JOBS=2`, checkpoint OFF, 1280×800)

`SX_CONFIRM_DIR=/tmp/sx-confirm-f7b` **CONFIRM_EXIT:0**. Tip after this note.
No PR. Do not merge.

| Gate | F6 | F7 |
|---|---|---|
| 1 Kernel | 554/0 (12537) + sxvoice 8/1 | **555/0** (12545) + sxvoice 8/1 |
| 2 Godot full | 174/0 | **176/0** (+`handles`, `book_holder`) |
| 3 Lint + ratchet | 178 suites | **180** suites; ratchet ok (down-only) |
| 4 9-walk | 77/44/46/32/36/46/46/48/35 | **same PASS** FAIL 0 |
| 5 Critique | 9/10 | **9/10** (DragRuler −11.5 mm pill; Press-Pull arrow; triad rings; dressup dot; book-holder L) |
| 6 Side-effects | F6 palette/S-pie | handles pick tips only; walks 1–9 product rows unchanged |

Walk 1 **77** 289C 443K; 2 **44**; 3 **46**; 4 **32**; 5 **36**; 6 **46**;
7 **46** 362C 203K; 8 **48**; 9 **35**.

Book-holder: **12 clicks, 7 keys, 1265 ms**, vol=135680, 3MF ok.

### MCP

- CommandBus / MCP names: **158** (`python3 tools/test_mcp_parity.py`).
- `test_mcp_parity` Godot: 142/0 in the 176/0 full tier.
- New: `feature.press_pull`, `feature.move_face`, `feature.eyedropper`,
  `body.translate`, `body.rotate`, `handle.exact`.

## Findings

- Recording DirectEdit on palette primitives broke `run_ui_tests` (Box face UUID
  dies on regenerate). Graph bodies (extrude/cut) keep `graph_add_push_pull`;
  primitives still bake `doc.push_pull` into params; imports stay
  `graph_add_direct_edit`.
- Existing TriBall rings remain; HandleSystem adds compact RGB tips + DragRuler
  outside the AABB so mesh clicks / orbit stay free.
- First confirm (`/tmp/sx-confirm-f7`) failed A15/A25 only on `ui_tests`;
  product rows were already green. Re-run after the primitive skip is the gate.
