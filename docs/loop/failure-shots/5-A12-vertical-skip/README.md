# Walk 5 A12 — vertical-skip

- Walk: **5**
- Row: **A12**
- Source: live-rerun
- Verdict: FAIL runner-gap
- Resolution: 1280x800

## What the step does

Ø10 on +Y, dim Ø10 and 94, Vertical the two centres.

## Expected

Vertical: success; seed on +Y.

## What happened

command=FAIL: control not found: chip:Vertical

## State-snapshot diff

```
camera.distance 170.7968 -> 225.9021
camera.position[0] -0.3276 -> -0.4334
camera.position[1] 0.8191 -> 48.0834
camera.position[2] 430.7968 -> 485.9021
camera.size 262.114 -> 346.6815
camera.target[0] -0.3276 -> -0.4334
camera.target[1] 0.8191 -> 48.0834
dof 'OK' -> '2'
features list 5->6 [{"failed": false, "id": "f62d91ec-5df9-4033-b2d2-9e7bfd37a896", "name": "sketc… -> [{"failed": false, "id": "f62d91ec-5df9-4033-b2d2-9e7bfd37a896", "name": "sketc…
hover.snap len 0->2
hover.uv[0] -26.4885 -> 0.0
hover.uv[1] 88.0127 -> 94.0
input.last_accepted_code 4194309 -> 4194325
input.memo_n 57 -> 62
scratch.interaction.lmb_depth 1 -> 0
scratch.sketch.editing_fid '' -> '429c19ce-601e-42a5-91ae-84257cdd8894'
scratch.sketch.last_dofs 0 -> 2
scratch.sketch.selected 1 -> 0
scratch.sketch.tool 9 -> 6
scratch.sketch.undo_n 3 -> 4
selection.sketch len 1->0
sketch_live.editing_fid '' -> '429c19ce-601e-42a5-91ae-84257cdd8894'
sketch_live.entities list 1->2 [{"center": [0.0, 0.0], "construction": false, "id": "842f074d-76d5-444d-9b88-b… -> [{"center": [0.0, 0.0], "construction": false, "id": "842f074d-76d5-444d-9b88-b…
sketch_live.entity_count 1 -> 2
sketch_live.snap len 0->2
sketches list 2->3 [{"constraint_count": 2, "constraints": [{"driving": true, "expr": "", "id": "7… -> [{"constraint_count": 2, "constraints": [{"driving": true, "expr": "", "id": "7…
status 'Dimension updated' -> 'No sketch entities'
tool.editing_fid '' -> '429c19ce-601e-42a5-91ae-84257cdd8894'
tool.id 9 -> 6
undo.doc 7 -> 8
undo.sketch 3 -> 4
```

## Cause (read)

Ø10 was too small at 1280 fit; Vertical offered the two circles instead of the centres. Closed on confirm-r21.

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png, f017.png, f018.png, f019.png, f020.png
