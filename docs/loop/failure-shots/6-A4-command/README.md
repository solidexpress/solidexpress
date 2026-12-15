# Walk 6 A4 — command

- Walk: **6**
- Row: **A4**
- Source: live-rerun
- Verdict: FAIL runner-gap
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

command=FAIL: sketch point is not on screen (no active sketch camera)

## State-snapshot diff

```
camera.distance 280.9094 -> 40.3688
camera.pitch 1.5708 -> 0.0
camera.position[0] 44.4611 -> 0.0
camera.position[1] 111.3472 -> -34.4363
camera.position[2] 280.9094 -> -10.7381
camera.size 431.0988 -> 61.9521
camera.target[0] 44.4611 -> 0.0
camera.target[1] 111.3472 -> 5.9325
camera.target[2] 0.0 -> -10.7381
camera.yaw 3.1416 -> 0.0
dims list 3->0 [{"constraint": "a5f1890c-c975-4b76-9174-642be9f5ca90", "driving": true, "expr"… -> []
dof 'OK' -> '2'
features list 0->1 [] -> [{"failed": false, "id": "4c8b5dfa-3842-45f1-916c-a2aab98bf9eb", "name": "sketc…
hover.uv[0] 45.0 -> 30.0
hover.uv[1] 8.0392 -> 210.0
input.last_accepted_code 4194309 -> 70
input.memo_n 21 -> 22
panels.free[0] 137.0 -> 112.0
panels.free[2] 1008.0 -> 1033.0
panels.items list 4->4 [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", … -> [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", …
scratch.interaction.lmb_depth 1 -> 0
scratch.sketch.active True -> False
scratch.sketch.has_sketch True -> False
scratch.sketch.last_dofs 0 -> -1
scratch.sketch.last_solve_status 'success' -> ''
scratch.sketch.selected 1 -> 0
scratch.sketch.undo_n 7 -> 0
selection.sketch len 1->0
sketch_live.active True -> False
sketch_live.constraint_count - 9
sketch_live.constraints - [{"driving": true, "expr": "", "id": "2cd7feea-dadc-4809-a175-7ebcfc18d23f", "r…
sketch_live.editing_fid - ""
sketch_live.entities - [{"construction": false, "end": [0.0, 220.0], "id": "95485742-1af9-4390-90fa-b4…
sketch_live.entity_count - 3
sketch_live.intersection_n - 0
sketch_live.snap - []
sketch_live.tool_points - []
sketches list 0->1 [] -> [{"constraint_count": 11, "constraints": [{"driving": true, "expr": "", "id": "…
status 'Dimension updated' -> 'Framed all'
tool.active True -> False
tool.name 'corner' -> 'tangent'
tool.variant 'corner' -> 'tangent'
undo.doc 0 -> 1
undo.sketch 7 -> 0
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png, f017.png, f018.png, f019.png, f020.png
