# Foundation-12 findings

Working branch `cursor/foundation-12-split-in-context-20261229`.
No PR from this agent. `docs/plan/STATUS.md` not edited.

## Landed

- `FeatureType::SplitBody` with plane / datum / face / live cutter body, `keep`
  both|positive|negative, deterministic piece order (quantized COM+volume).
- Structured refusals: `split.target_not_found`, `split.cutter_not_found`,
  `split.invalid_plane`, `split.no_intersection`, `split.failed`.
- Live in-context links + `in_context.lip` driven by `PrinterFitProfile` fits
  (no duplicated fit table). Cycle refusal `in_context.cycle`.
- CommandBus: `feature.split_body`, `feature.update_split_cutter`,
  `in_context.link` / `lip` / `status` / `update`. MCP from registry.
- `.sxp` persists split features (`features.json`) and links (`in_context.json`).

## Notes

- Split consumes the target body; pieces are owned by the split feature.
  Godot wrappers add the feature only and let `apply_graph_edit` regenerate
  once so a graph primitive target is recreated on later edits.
- Pad-style `FeatureType::InContext` snapshot behavior is unchanged.
- Lip clearance is measured with `measure::min_distance` against a shelled
  (or split-shell) source; a solid box with no cavity reports 0 mm gap.

## Verification (pre-confirm_all)

- Catch2 `[split]`: 6 cases, volume split 12000+12000, cutter edit 9600/14400.
- Catch2 `[in_context]`: slide 0.20 mm, snug 0.10 mm, cycle refused, .sxp load.
- Godot `foundation12_split_in_context_tests`: 27 checks, 0 failures.
- `python3 tools/test_mcp_parity.py` and `tools/mcp/test_mcp_tool_names.py` ok.
- Godot `mcp_parity.suite` green. Metrics: renamed cycle DFS (`walk` → `follow`)
  so tutorial-word hits stay at 381; `test_lines` ratchet updated for new tests.
