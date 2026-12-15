# Walk 6 A23 — one-body

- Walk: **6**
- Row: **A23**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

exit=ok: Sketch saved; role rail=ok: ['rail', 'rail']; one body=FAIL: []; saved=ok: /agent/repos/solidexpress/build/confirm-r27/walk6/path.sxp

## State-snapshot diff

```
camera.distance 195.2663 -> 15.0
camera.pitch 1.5708 -> 0.0
camera.position[0] 91.4204 -> 0.0
camera.position[1] 85.9364 -> -15.0
camera.position[2] 195.2663 -> 0.0
camera.size 299.6662 -> 23.0198
camera.target[0] 91.4204 -> 0.0
camera.target[1] 85.9365 -> 0.0
camera.yaw 3.1416 -> 0.0
dims list 3->0 [{"constraint": "c3b66269-1da6-41e5-8efc-a373165d3bc6", "driving": true, "expr"… -> []
panels.free[0] 137.0 -> 112.0
panels.free[2] 1008.0 -> 1033.0
panels.items list 4->5 [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", … -> [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", …
scratch.sketch.active True -> False
scratch.sketch.editing_fid 'd7d50315-3af3-4bc9-8402-b14339570ecf' -> ''
scratch.sketch.has_sketch True -> False
scratch.sketch.last_dofs 4 -> -1
scratch.sketch.last_solve_status 'success' -> ''
scratch.sketch.selected 1 -> 0
scratch.sketch.tool 9 -> 0
scratch.sketch.undo_n 10 -> 0
selection.sketch len 1->0
sketch_live.active True -> False
sketch_live.constraint_count - 9
sketch_live.constraints - [{"driving": true, "expr": "", "id": "2a7ca081-a98f-4da5-a7e7-3304ad5dc5ff", "r…
sketch_live.editing_fid - "d7d50315-3af3-4bc9-8402-b14339570ecf"
sketch_live.entities - [{"construction": false, "end": [60.0017, 10.0], "id": "b8dd61f9-c60d-49f8-b68b…
sketch_live.entity_count - 3
sketch_live.intersection_n - 0
sketch_live.snap - []
sketch_live.tool_points - []
sketches list 2->2 [{"constraint_count": 11, "constraints": [{"driving": true, "expr": "", "id": "… -> [{"constraint_count": 11, "constraints": [{"driving": true, "expr": "", "id": "…
status 'Convert: no pierce points on this plane' -> 'Saved /agent/repos/solidexpress/build/confirm-r27/walk6/path.sxp'
tool.active True -> False
tool.editing_fid 'd7d50315-3af3-4bc9-8402-b14339570ecf' -> ''
tool.id 9 -> 0
undo.doc 2 -> 3
undo.sketch 10 -> 0
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png
