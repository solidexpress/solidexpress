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
| L7 | code | overlay/pick/pad use kernel polyline; Fix locks all fits; 100-param interpolant |
| S1 | gate | Convert copies BSpline/Bezier poles (`native_spline`); interpolant resample cannot hit 1e-6 (Runge). Kernel `[convert][spline]` 3/0 |
| S2 | code | fit/pole + dir/mag tangent handles; line+arc tangent pin; comb; MCP; N fit points |
| L2 | code | Path/Sweep/Rib/Thin/Loft-open use `sketch_exact_wire`; polyline + `"approximated path"` |
| L3 | code | guided loft 1e-6 DistShapeShape; refuse missing guide |
| L4 | code | FeatureMirror uses `draft_prism_profile`; 1 mm cut poke-back kept (OCCT Height1 SIGSEGV) |
| L6 | code | kernel Convert already ellipse/tilt; MCP Convert is exact; pick still tessellates |
| L8 | code | circular pattern all entity types + Angle/Equal rays; linear Distance on ellipse/spline |
| L10 | code | `params` + `fit_points64` PackedFloat64Array; drag-cancel snapshot |
| L11 | code | unknown sketch/feature types fail load by name; SxSketch.last_restore_error |
| L12 | code | print mesh_linear/angular in MCP + print.json; DXF export/import on CommandBus |
| MCP | code | spline.* + convert_edges + print mesh + dxf; `test_mcp_parity` names added |

## Notes

- View tess stays 0.2/0.35 (walk perf). Print mesh is 0.01 mm / 0.1 rad.
- Convert click still uses `get_edge_lines` for hit-test; apply is kernel.
- OCCT 8.0.1 built into `~/.local/opt/occt-8.0.1` (this VM has no `/opt/occt`).
- Kernel **560/0** (12806). Convert of interpolating BSpline/Bezier keeps
  `native_spline` poles/knots so `spline_edge` matches the model edge; user
  fit-point/tangent edits drop native and return to GeomAPI_Interpolate.
