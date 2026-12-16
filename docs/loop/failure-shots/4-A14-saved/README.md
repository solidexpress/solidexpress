# Walk 4 A14 — saved

- Walk: **4**
- Row: **A14**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

exit=ok: Sketch saved; role rail=ok: ['profile', 'rail']; hex remains=ok: ['profile', 'rail']; no body=ok: []; saved=FAIL: build/confirm-r30/walk4/path.sxp

## State-snapshot diff

```
camera.distance 147.2287 -> 15.0
camera.position[0] -147.2287 -> 15.0
camera.position[1] 69.3276 -> 0.0
camera.position[2] 27.4676 -> 0.0
camera.size 225.9451 -> 23.0198
camera.target[1] 69.3276 -> 0.0
camera.target[2] 27.4676 -> 0.0
camera.yaw -1.5708 -> 1.5708
dims list 2->0 [{"constraint": "7c69fef9-145e-445e-a701-b2350457c6ab", "driving": true, "expr"… -> []
features list 1->2 [{"failed": false, "id": "9bd6444f-ee1e-4ffe-b050-045ce2330ed0", "name": "sketc… -> [{"failed": false, "id": "9bd6444f-ee1e-4ffe-b050-045ce2330ed0", "name": "sketc…
hover.snap len 2->0
panels.free[0] 137.0 -> 112.0
panels.free[1] 143.0 -> 48.0
panels.free[2] 1008.0 -> 1033.0
panels.free[3] 619.0 -> 714.0
panels.items list 4->4 [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", … -> [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", …
scratch.sketch.active True -> False
scratch.sketch.has_sketch True -> False
scratch.sketch.last_dofs 5 -> -1
scratch.sketch.last_solve_status 'success' -> ''
scratch.sketch.tool 1 -> 0
scratch.sketch.tool_points 2 -> 0
scratch.sketch.undo_n 8 -> 0
sketch_live.active True -> False
sketch_live.constraint_count - 12
sketch_live.constraints - [{"driving": true, "expr": "", "id": "54782de6-842d-42bd-888b-f00e0ffc0fa3", "r…
sketch_live.editing_fid - ""
sketch_live.entities - [{"construction": true, "end": [37.0, 0.0], "id": "03a052b2-0cd4-422f-b835-eb3c…
sketch_live.entity_count - 5
sketch_live.intersection_n - 0
sketch_live.snap - [37.0, 94.0]
sketch_live.tool_points - [[37.0, 15.0], [37.0, 94.0]]
sketches list 1->2 [{"constraint_count": 25, "constraints": [{"driving": true, "expr": "", "id": "… -> [{"constraint_count": 25, "constraints": [{"driving": true, "expr": "", "id": "…
status 'Line — click 2 points (or type a length)' -> 'Saved /agent/repos/solidexpress/game/path.sxp'
tool.active True -> False
tool.id 1 -> 0
undo.doc 1 -> 2
undo.sketch 8 -> 0
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png
