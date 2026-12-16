# Walk 6 A23 — saved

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

exit=ok: Sketch saved; role rail=ok: ['profile', 'rail']; one body=ok: [{'aim': [89.016, 0.0, 44.508], 'hidden': False, 'id': 'c37ed3ca-9412-481b-9a21-c105af7ec9f9', 'max': [111.999, 220.0, 111.999], 'min': [-111.999, 0.0, -111.999], 'name': 'revolve 2', 'screen': [759.27, 340.36], 'volume': 1690740.61596819}]; saved=FAIL: build/confirm-r30/walk6/path.sxp

## State-snapshot diff

```
camera.distance 263.7286 -> 389.0569
camera.pitch 1.5708 -> 0.0
camera.position[0] 36.7941 -> 0.0
camera.position[1] 106.5605 -> -279.0569
camera.position[2] 263.7286 -> 0.0
camera.size 404.7321 -> 597.0677
camera.target[0] 36.7941 -> 0.0
camera.target[1] 106.5605 -> 110.0
camera.yaw 3.1416 -> 0.0
dims list 3->0 [{"constraint": "f1163d24-8fab-4657-8bda-a5116364ff00", "driving": true, "expr"… -> []
panels.free[0] 137.0 -> 372.0
panels.free[1] 143.0 -> 48.0
panels.free[2] 1008.0 -> 773.0
panels.free[3] 619.0 -> 714.0
panels.items list 4->5 [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", … -> [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", …
scratch.sketch.active True -> False
scratch.sketch.editing_fid '87fd2644-4c00-4f31-9af2-023d202e3f35' -> ''
scratch.sketch.has_sketch True -> False
scratch.sketch.intersection_n 16 -> 0
scratch.sketch.last_dofs 4 -> -1
scratch.sketch.last_solve_status 'success' -> ''
scratch.sketch.selected 2 -> 0
scratch.sketch.tool 9 -> 0
scratch.sketch.undo_n 12 -> 0
selection.sketch len 2->0
sketch_live.active True -> False
sketch_live.constraint_count - 9
sketch_live.constraints - [{"driving": true, "expr": "", "id": "e2f71c64-36b6-4a3e-8fdb-122a2b03f962", "r…
sketch_live.editing_fid - "87fd2644-4c00-4f31-9af2-023d202e3f35"
sketch_live.entities - [{"construction": false, "end": [60.0037, 10.0], "id": "7c53a148-8fff-423b-a7cb…
sketch_live.entity_count - 4
sketch_live.intersection_n - 16
sketch_live.snap - []
sketch_live.tool_points - []
sketches list 2->2 [{"constraint_count": 29, "constraints": [{"driving": true, "expr": "", "id": "… -> [{"constraint_count": 29, "constraints": [{"driving": true, "expr": "", "id": "…
status 'Dimension updated' -> 'Saved /agent/repos/solidexpress/game/path.sxp'
tool.active True -> False
tool.editing_fid '87fd2644-4c00-4f31-9af2-023d202e3f35' -> ''
tool.id 9 -> 0
undo.sketch 12 -> 0
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png
