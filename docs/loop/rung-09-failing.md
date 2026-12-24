# Rung 9 failing / standing findings

Branch `cursor/rung-09-20261224`. Do not treat these as environment issues.

## WP5 Hidden-line display — logged gap (3 strikes / does not fit)

`DocumentView.DisplayMode` is SHADED / SHADED_EDGES / WIREFRAME only
(`game/scripts/document_view.gd`). True Hidden Lines Visible / Removed needs
occluded-edge classification (OCCT HLR). P19 already skipped chrome HLV and
display states. Walk row N3 records the skip. Frame
[03-hidden-lines.jpg](rung-09-frames/03-hidden-lines.jpg) is viewing-only.

## F10 sidecar transforms

3MF export uses the existing writer. Instance transforms in a merged 3MF are
F10. Walk 9 writes an assembly JSON dump (`asm_insert` / `asm_mates`) the
checker prefers. Log only: do not invent a second transform table here.

## VOLUMES pin

OCCT 8.0.1 replica pinned `t2_shell` = 215358 and `t2_rim_cut`/`final` = 196753
(0.5 % band). `t2_base` 1 296 000, `t2_fillet` 1 294 068.6.

## Carried from rung 8

See `docs/loop/rung-08-failing.md`. Walks 1–8 must stay green.
