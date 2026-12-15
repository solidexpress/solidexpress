# Walk 7 A7 — major-55-steep

- Walk: **7**
- Row: **A7**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

major 55 steep=FAIL: rx=0.0 ['17°', '50', '20', '17°']; minor 50 along 17=ok: ry=0.0 ['17°', '50', '20', '17°']; offset 12.5=ok: off=12.498 ['17°', '50', '20', '17°']; length 20=ok: ['17°', '50', '20', '17°']; 60 gone=ok: ['17°', '50', '20', '17°']

## State-snapshot diff

```
camera.distance 119.9258 -> 100.5345
camera.position[0] 15.8599 -> 19.8071
camera.position[1] 4.9601 -> 8.2428
camera.position[2] 119.9258 -> 100.5345
camera.size 184.0446 -> 154.2857
camera.target[0] 15.8599 -> 19.8071
camera.target[1] 4.9601 -> 8.2428
dims list 1->4 [{"constraint": "8152a40a-aaea-4140-9049-41245fd77621", "driving": true, "expr"… -> [{"constraint": "8152a40a-aaea-4140-9049-41245fd77621", "driving": true, "expr"…
dof '9' -> '11'
hover.uv[0] -8.0402 -> -16.5657
hover.uv[1] 26.2984 -> 29.4764
input.last_accepted_code 4194325 -> 4194309
input.memo_n 17 -> 31
scratch.interaction.lmb_depth 0 -> 1
scratch.sketch.angle_datum_n 0 -> 1
scratch.sketch.last_dofs 9 -> 11
scratch.sketch.tool 6 -> 9
scratch.sketch.undo_n 6 -> 11
sketch_live.constraint_count 3 -> 9
sketch_live.constraints list 3->9 [{"driving": true, "expr": "", "id": "81ccab2a-fe0e-40a1-87a9-fcde3642bdf4", "r… -> [{"driving": true, "expr": "", "id": "81ccab2a-fe0e-40a1-87a9-fcde3642bdf4", "r…
sketch_live.entities list 3->5 [{"construction": true, "end": [80.0, 0.0], "id": "fdf6d112-ba0c-4c32-a793-74a4… -> [{"construction": true, "end": [80.0, 0.0], "id": "fdf6d112-ba0c-4c32-a793-74a4…
sketch_live.entity_count 3 -> 5
status 'Selected 1 sketch entity' -> 'Dimension updated'
tool.id 6 -> 9
undo.sketch 6 -> 11
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png, f017.png, f018.png, f019.png, f020.png
