# Foundation F6 — Command UX (palette, keymap chains, radial)

Pass P21. Branch `cursor/foundation-f6-command-ux-20261224` from
`cursor/foundation-f5-mcp-server-20261224`. No PR. Do not merge. Do not edit
`docs/plan/STATUS.md` or `VERSION`.

Sources: ROADMAP F6; Stream 2 Q3/Q7; `docs/plan/mcp-parity-template.md`.

## Finding: F vs Frame

Walks 1–9 and `orbit_camera` use **F / Home** as zoom extents (`view.fit`).
Rebinding F to the command palette would fail those walks. Palette live key is
**`/`** (and CommandBus `command.palette`). F stays Frame. Slash is ignored in
text/number fields.

## Sub-moves

- F6-a: `command.search` / `command.suggest` / `command.palette`; `/` opens
  PanelLayout palette; F stays `view.fit`.
- F6-b: `Keymap` from `CommandRegistry.TABLE`; rail/HUD/strip tooltips;
  `command.repeat` + line↔tangent arc via `sketch.tool.arc` on an open chain.
  Viewport Enter applies fillet/chamfer first; finish-sketch → Extrude only if
  `chains.pending` is still set.
- F6-c: S-key pie `MarkingMenu`; `radial.flick` only with S held or pie open
  (bare RMB stays context <56 px / orbit ≥56).
- F6-d: `command_ux` + MCP parity + confirm_all + critique frames.

## Gate result (`SX_WALK_JOBS=2`, checkpoint OFF, 1280×800)

`SX_CONFIRM_DIR=/tmp/sx-confirm-f6b` **CONFIRM_EXIT:0**. Tip after this note.
No PR. Do not merge.

| Gate | F5 | F6 |
|---|---|---|
| 1 Kernel | 554/0 (12537) + sxvoice 8/1 | **554/0** (12537) + sxvoice 8/1 |
| 2 Godot full | 173/0 | **174/0** (+`command_ux`) |
| 3 Lint + ratchet | 177 suites | **178** suites; ratchet ok (down-only) |
| 4 9-walk | 77/44/46/32/36/46/46/48/35 | **same PASS** FAIL 0 |
| 5 Critique | 9/10 | **9/10** (palette `/`; S-key pie; walk1 wrench 289C/443K; walk7 vol 8/8; walk9 t2_shell 9/9) |
| 6 Side-effects | F5 MCP | `/` palette when not in a field; F still Frame; S in sketch still Select; bare RMB not a flick |

Walk 1 **77** 289C 443K; 2 **44**; 3 **46**; 4 **32**; 5 **36**; 6 **46**;
7 **46** 362C 203K; 8 **48**; 9 **35**.

### MCP

- CommandBus / MCP names: **152** (`python3 tools/test_mcp_parity.py`).
- `test_mcp_parity` (Godot, confirm full tier): in 174/0.
- New: `command.search`, `command.suggest`, `command.palette`, `command.repeat`,
  `command.chain_line_arc`, `radial.flick`.

## Findings

- First confirm (`/tmp/sx-confirm-f6`) failed films/walks: Enter repeated
  Extrude/view.iso; RMB 28–56 px fired Shell. Fixed: Enter after `_gui_key`;
  flick is S-chord.
- Palette empty-selection list is alphabetical (`assembly.describe` first).
  Face/edge ranking is covered by `command_ux` / `command.suggest`.
