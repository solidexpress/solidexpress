# Foundation F8 — Splines & Exactness II

Pass P23. Branch `cursor/foundation-f8-exactness-ii-20261225` from
`cursor/foundation-f7-handles-20261225`. No PR. Do not merge. Do not edit
`docs/plan/STATUS.md` or `VERSION`.

Sources: ROADMAP F8; rung-08 L/S WPs; `docs/plan/mcp-parity-template.md`.

Rung 8 landed kernel L1–L12 / S1 / S2. F8 closes remaining lossy paths after
Stage 1 splits and F1–F7, then gates.

## Sub-moves

- F8-a: WP-L7 one interpolant; WP-S1 Convert keeps splines; WP-S2 spline edit.
- F8-b: WP-L2 exact path/sweep/rib/thread; WP-L3 guided loft; WP-L4 DPrism.
- F8-c: WP-L6 Convert associativity; WP-L8 sketch copies.
- F8-d: WP-L10 doubles; WP-L11 save/undo; WP-L12 export/import; MCP parity.

## Status

| WP | Status | Note |
|---|---|---|
| L7 | gate | overlay/pick/pad use kernel polyline; Fix locks all fits; 100-param interpolant |
| S1 | gate | Convert copies BSpline/Bezier poles (`native_spline`); resample cannot hit 1e-6 |
| S2 | gate | fit/pole + dir/mag tangent handles; line+arc tangent pin; comb; MCP; N fit points |
| L2 | gate | Path/Sweep/Rib/Thin/Loft-open use `sketch_exact_wire`; polyline + `"approximated path"` |
| L3 | gate | guided loft 1e-6 DistShapeShape; refuse missing guide |
| L4 | gate | FeatureMirror uses `draft_prism_profile`; 1 mm cut poke-back kept |
| L6 | gate | kernel Convert ellipse/tilt; MCP Convert is exact; pick still tessellates |
| L8 | gate | circular pattern all types + Angle/Equal rays; linear Distance on ellipse/spline |
| L10 | gate | `params` + `fit_points64` PackedFloat64Array; drag-cancel snapshot |
| L11 | gate | unknown sketch/feature types fail load by name; SxSketch.last_restore_error |
| L12 | gate | print mesh_linear/angular in MCP + print.json; DXF export/import on CommandBus |
| MCP | gate | 163 names; Godot `test_mcp_parity` 153/0 |

## Gate result (`SX_WALK_JOBS=2`, checkpoint OFF, 1280×800)

`SX_CONFIRM_DIR=/tmp/sx-confirm-f8` **CONFIRM_EXIT:0**. Tip after this note.
No PR. Do not merge.

| Gate | F7 | F8 |
|---|---|---|
| 1 Kernel | 555/0 (12545) + sxvoice 8/1 | **560/0** (12806) + sxvoice 8/1 |
| 2 Godot full | 176/0 | **176/0** |
| 3 Lint + ratchet | 180 suites | **180** suites; ratchet ok |
| 4 9-walk | 77/44/46/32/36/46/46/48/35 | **same PASS** FAIL 0 |
| 5 Critique | 9/10 | **9/10** (spline 5 fit points; comb on; pole mode; Convert native poles) |
| 6 Side-effects | handles | Rung 6 7/7; Rung 7 A28 PASS; walks 1–9 unchanged |

Walk 1 **77** 289C 443K; 2 **44**; 3 **46**; 4 **32**; 5 **36**; 6 **46**;
7 **46** 362C 203K A28 PASS; 8 **48**; 9 **35**.

### MCP

- CommandBus / MCP names: **163** (`python3 tools/test_mcp_parity.py`).
- `test_mcp_parity` Godot: 153/0 in the 176/0 full tier.
- New/updated: `sketch.spline_set_fit`, `sketch.spline_set_pole`,
  `sketch.spline_set_tangent`, `sketch.spline_mode`, `sketch.spline_comb`,
  `sketch.convert_edges` via `sketch_add_external_edge`, print mesh, DXF.

## Notes

- View tess stays 0.2/0.35 (walk perf). Print mesh is 0.01 mm / 0.1 rad.
- Convert click still uses `get_edge_lines` for hit-test; apply is kernel.
- OCCT 8.0.1 built into `~/.local/opt/occt-8.0.1` (this VM has no `/opt/occt`).
- Convert of interpolating BSpline/Bezier keeps `native_spline` poles/knots so
  `spline_edge` matches the model edge; user fit-point/tangent edits drop native
  and return to GeomAPI_Interpolate. Uniform resample cannot hit 1e-6 (Runge).
- L4 1 mm cut poke-back kept (OCCT Height1 SIGSEGV).
