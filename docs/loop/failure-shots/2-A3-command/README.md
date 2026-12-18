# Walk 2 A3 — command

- Walk: **2**
- Row: **A3**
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
bodies list 0->1 [] -> [{"id": "891b8710-cbcd-4d94-9fb6-de9fe5da738c", "max": [100.0, 130.0, 65.0], "m…
camera.distance 106.016 -> 617.9475
camera.pitch 1.5708 -> 0.6981
camera.position[0] 49.7966 -> -216.5556
camera.position[1] 43.177 -> -324.5615
camera.position[2] 106.016 -> 398.8961
camera.size 162.6979 -> 948.3356
camera.target[0] 49.7966 -> 54.9613
camera.target[1] 43.177 -> 63.2049
camera.target[2] 0.0 -> 1.6871
camera.yaw 3.1416 -> -0.6109
dof '2' -> '1'
features list 0->2 [] -> [{"failed": false, "id": "e8711950-cc23-4605-95c1-b9627aa0611c", "name": "sketc…
hover.uv[0] 100.0 -> 50.0
hover.uv[1] 65.0 -> 61.001
input.last_accepted_code 83 -> 70
input.memo_n 7 -> 13
panels.free[0] 137.0 -> 112.0
panels.free[1] 143.0 -> 48.0
panels.free[2] 1008.0 -> 1033.0
panels.free[3] 619.0 -> 714.0
panels.items list 4->4 [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", … -> [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", …
scratch.interaction.lmb_depth 0 -> 1
scratch.sketch.active True -> False
scratch.sketch.last_dofs 2 -> 1
scratch.sketch.tool 6 -> 9
scratch.sketch.undo_n 1 -> 3
sketch_live.active True -> False
sketch_live.constraint_count - 10
sketch_live.constraints - [{"driving": true, "expr": "", "id": "f45d15be-16f8-4edb-aa39-f0f63e484847", "r…
sketch_live.editing_fid - ""
sketch_live.entities - [{"construction": false, "end": [100.0, 0.0], "id": "b51e1309-f43e-432c-8dfb-e8…
sketch_live.entity_count - 5
sketch_live.intersection_n - 0
sketch_live.snap - []
sketch_live.tool_points - []
sketches list 0->1 [] -> [{"constraint_count": 11, "constraints": [{"driving": true, "expr": "", "id": "…
status 'Select — click geometry, or a dimension label to edit it' -> 'Face — click selects body first, click again for face · then Pull arrow'
tool.active True -> False
tool.id 6 -> 9
undo.doc 0 -> 2
undo.sketch 1 -> 3
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png, f017.png, f018.png, f019.png, f020.png
