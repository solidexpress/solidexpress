# Walk 4 A6 — saved

- Walk: **4**
- Row: **A6**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

exit=ok: Sketch saved; one sketch=ok: ['profile']; no body=ok: []; role profile=ok: ['profile']; saved=FAIL: build/confirm-r30/walk4/hex.sxp

## State-snapshot diff

```
camera.distance 47.7498 -> 15.0
camera.pitch 1.5708 -> 0.0
camera.position[0] -0.0916 -> 0.0
camera.position[1] 4.809 -> -15.0
camera.position[2] 47.7498 -> 0.0
camera.size 73.2795 -> 23.0198
camera.target[0] -0.0916 -> 0.0
camera.target[1] 4.809 -> 0.0
camera.yaw 3.1416 -> 0.0
dims list 1->0 [{"constraint": "c71fa9d9-a560-4f99-9598-ef944025fdd2", "driving": true, "expr"… -> []
features list 0->1 [] -> [{"failed": false, "id": "9bd6444f-ee1e-4ffe-b050-045ce2330ed0", "name": "sketc…
hover.snap len 2->0
panels.free[0] 137.0 -> 112.0
panels.free[1] 143.0 -> 48.0
panels.free[2] 1008.0 -> 1033.0
panels.free[3] 619.0 -> 714.0
panels.items list 4->4 [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", … -> [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", …
scratch.sketch.active True -> False
scratch.sketch.has_sketch True -> False
scratch.sketch.last_dofs 0 -> -1
scratch.sketch.last_solve_status 'success' -> ''
scratch.sketch.selected 2 -> 0
scratch.sketch.tool 6 -> 0
scratch.sketch.undo_n 5 -> 0
selection.sketch len 2->0
sketch_live.active True -> False
sketch_live.constraint_count - 25
sketch_live.constraints - [{"driving": true, "expr": "", "id": "196c7f94-4a7f-4aae-889a-50a049542db3", "r…
sketch_live.editing_fid - ""
sketch_live.entities - [{"construction": false, "end": [3.825, -2.2084], "id": "f5a500c1-7af0-4804-9c5…
sketch_live.entity_count - 8
sketch_live.intersection_n - 0
sketch_live.snap - [-4.4167, 0.0]
sketch_live.tool_points - []
sketches list 0->1 [] -> [{"constraint_count": 25, "constraints": [{"driving": true, "expr": "", "id": "…
status 'Vertical: success' -> 'Saved /agent/repos/solidexpress/game/hex.sxp'
tool.active True -> False
tool.id 6 -> 0
undo.doc 0 -> 1
undo.sketch 5 -> 0
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png
