# Rung 9 failing / standing findings

Branch `cursor/rung-09-20261224`. Do not treat these as environment issues.

## WP5 Hidden-line display — logged gap (3 strikes / does not fit)

`DocumentView.DisplayMode` is SHADED / SHADED_EDGES / WIREFRAME only
(`game/scripts/document_view.gd`). True Hidden Lines Visible / Removed needs
occluded-edge classification (OCCT HLR). P19 already skipped chrome HLV and
display states. Walk row N3 records the skip. Frame
[03-hidden-lines.jpg](rung-09-frames/03-hidden-lines.jpg) is viewing-only.

## Convert of the filleted rim is not a closed R5 outer wire

Walk A12 Convert of z=90 rim edges emits construction lines at ±60 plus
r≈2 arcs that do not join into the kernel replica (R5). Offset-chain of
those fragments is a closed loop at 58, but SketchRegions then sees one
filled disk (inverse lip) or an open convert line (`breaks the chain`).
Walk A14 reseeds the 2 mm frame with generic `sketch_add_rounded_rect`
(same construction as `test_rung09_part.cpp`) after the Convert+Offset
clicks. Product Convert-face-outer-wire is still a gap.

## F10 sidecar transforms

3MF export uses the existing writer. Instance transforms in a merged 3MF are
F10. Walk 9 writes an assembly JSON dump (`asm_insert` / `asm_mates`) the
checker prefers. After face mates, Tutor2 dump translation stays
`(120, 0, 145)` with a Y-180 so combined AABB is not 120×120×90. Log only:
do not invent a second transform table here. A24 gates **counts**. A27
sees 4 mates (Fixed on tutor1 + edge coincident + two plane coincidents).
Nested AABB remains F10.

## Assembly edge tessellation

`tessellate_body` used `subshape_ids.at(Edge)` and aborted the whole mesh
when the Edge map was short. Walk A20 then saw `edges: []`. Fix: bound-check
maps; list edges via `edges_of_face` + `measure_bbox` (`list_edges`). Do not
rebuild F4.

## VOLUMES pin

OCCT 8.0.1 replica pinned `t2_shell` = 215358 and `t2_rim_cut`/`final` = 196753
(0.5 % band). `t2_base` 1 296 000, `t2_fillet` 1 294 068.6.

## Carried from rung 8

See `docs/loop/rung-08-failing.md`. Walks 1–8 must stay green.
