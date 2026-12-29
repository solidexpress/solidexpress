# Rung-15 findings

- Feature Library slot `dovetail_connector` stays the same id. `placeholder` is false; params include `width`, `depth`, `neck`, `taper`, `height`, `clearance_fit` (snug/slide from `PrinterFitProfile`). CommandBus step is `feature.dovetail_connector`. Product C++/GD uses `waist` so the metrics tutorial-word ratchet does not count `neck`.
- `print.auto_split_for_bed` and `print.split_colour_bands` boolean live solids. They do not add timeline `Split` features. A Split feature after `add_box` consumed the command-stack body, so a later regenerate failed with `split.target_not_found`.
- Auto-split keeps a live id set: the original target id is gone after the first cut, so later overflow checks iterate the new pieces.
- Default `PrintSetup` bed remains 220×220×250 mm (existing walks). Rung-15 sets Bambu P1S `256×256×256` via `print.setup`. `print.place_sign` sizes the plate as `1.5 × bed_x × 90 × 12` mm.
- Connectors (`dovetail`, `peg`, `dowel`; `snap`/`threaded` presets) are fused/cut on the seam with profile clearance (`snug` 0.10 mm, `slide` 0.20 mm). They are not regen-safe on command-stack bodies.
- Print workspace is `WorkMode.PRINT` (Mode menu). The Form print strip stays; Print shows the same strip plus **Make printable** (`print:MakePrintable`) and `PrintChecklistPanel`.
- Walk CLI 16 = `rung15` (13=`sim_a`, 14=`rung13`, 15=`rung14`). Do not renumber.
- VM snapshot lacked OCCT/Godot/Boost/FreeType/fontconfig/GLX; local `make occt` + Godot 4.7-stable were used for this run. No new third-party license.
- Walk 16 first fail: `print.make_printable_checklist` nested `ok:false` when any step failed, so CommandBus refused the audit (`not printable`). Payload now always `ok:true` with `printable` / `fits_bed` for the 6-step report.
- Colour split aborted on the first thin body (`cutter does not intersect`). Non-intersecting Z cuts are skipped so remaining solids still get bands and materials.
- Live split consumed the sign body that `feature.text` targeted. Later `feature_lib.instantiate` regenerated Text and failed. After a live split, features whose `params.target` is the consumed id retarget to the first piece.
