# Walk 7 A6 — coincident-ellipse

- Walk: **7**
- Row: **A6**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

parallel=ok: ['horizontal', 'angle', 'parallel']; coincident ellipse=FAIL: ['horizontal', 'angle', 'parallel']; not centre=ok: {'construction': False, 'end': [-5.82, 11.29], 'external': False, 'id': '74eaeb98-2886-427c-9085-46938ae047f7', 'params': [-24.9497299194336, 5.44324937341325, -5.82363700866699, 11.2906827926636], 'projected_from': '', 'start': [-24.95, 5.44], 'type': 'line'}

## State-snapshot diff

```
camera.distance 119.9258 -> 46.9814
camera.position[0] 15.8599 -> -8.1303
camera.position[1] 4.9601 -> 26.5237
camera.position[2] 119.9258 -> 46.9814
camera.size 184.0446 -> 72.1001
camera.target[0] 15.8599 -> -8.1303
camera.target[1] 4.9601 -> 26.5237
dof '6' -> '9'
hover.uv[0] 7.9168 -> -8.0402
hover.uv[1] 1.1811 -> 26.2984
input.last_accepted_code 4194309 -> 4194325
input.memo_n 15 -> 17
scratch.interaction.lmb_depth 1 -> 0
scratch.sketch.last_dofs 6 -> 9
scratch.sketch.selected 2 -> 1
scratch.sketch.tool 9 -> 6
scratch.sketch.undo_n 4 -> 6
selection.sketch len 2->1
selection.sketch[0] 'fdf6d112-ba0c-4c32-a793-74a436d0f511' -> '74eaeb98-2886-427c-9085-46938ae047f7'
sketch_live.constraint_count 2 -> 3
sketch_live.constraints list 2->3 [{"driving": true, "expr": "", "id": "81ccab2a-fe0e-40a1-87a9-fcde3642bdf4", "r… -> [{"driving": true, "expr": "", "id": "81ccab2a-fe0e-40a1-87a9-fcde3642bdf4", "r…
sketch_live.entities list 2->3 [{"construction": true, "end": [80.0, 0.0], "id": "fdf6d112-ba0c-4c32-a793-74a4… -> [{"construction": true, "end": [80.0, 0.0], "id": "fdf6d112-ba0c-4c32-a793-74a4…
sketch_live.entity_count 2 -> 3
status 'Dimension updated' -> 'Selected 1 sketch entity'
tool.id 9 -> 6
undo.sketch 4 -> 6
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png, f017.png, f018.png, f019.png, f020.png
