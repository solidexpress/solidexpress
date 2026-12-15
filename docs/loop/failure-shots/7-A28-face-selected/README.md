# Walk 7 A28 — face-selected

- Walk: **7**
- Row: **A28**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

face selected=FAIL: {'face': '', 'status': '', 'record': {}}; is handle top=FAIL: {}; sketch on face=FAIL: Select a face or existing sketch (Esc to cancel); convert arcs=ok: Converted 25 pierce points | Converted 25 pierce points | Converted 25 pierce points | Converted 25 pierce points | Convert: silhouette | Convert: silhouette; four entities=ok: lines=13 arcs=1

## State-snapshot diff

```
camera.distance 57.4427 -> 46.9814
camera.pitch 0.6981 -> 1.5708
camera.position[0] 215.9001 -> 229.0849
camera.position[1] -36.6275 -> -7.9597
camera.position[2] 37.1345 -> 46.9814
camera.size 88.1547 -> 72.1001
camera.target[0] 241.1396 -> 229.0849
camera.target[1] -0.5818 -> -7.9597
camera.target[2] 0.211 -> 0.0
camera.yaw -0.6109 -> 3.1416
dims list 0->5 [] -> [{"constraint": "8152a40a-aaea-4140-9049-41245fd77621", "driving": true, "expr"…
dof '!' -> '350'
finish.contours len 0->2
hover.snap len 0->2
hover.uv[0] 8.0402 -> 229.1747
hover.uv[1] -26.2984 -> -8.1838
input.last_accepted_code -1 -> 4194312
input.memo_n 0 -> 12
panels.free[0] 112.0 -> 137.0
panels.free[2] 1033.0 -> 1008.0
panels.items list 5->4 [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", … -> [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", …
scratch.sketch.active False -> True
scratch.sketch.c_head_armed False -> True
scratch.sketch.c_pad 0 -> 1
scratch.sketch.c_pad_fid '' -> 'bd075be2-a669-4496-be94-ceddfc4a0312'
scratch.sketch.editing_fid '' -> 'bd075be2-a669-4496-be94-ceddfc4a0312'
scratch.sketch.has_sketch False -> True
scratch.sketch.intersection_n 0 -> 25
scratch.sketch.last_dofs -1 -> 350
scratch.sketch.last_solve_status '' -> 'success'
scratch.sketch.tool 0 -> 6
scratch.sketch.undo_n 0 -> 19
sketch_live.active False -> True
sketch_live.constraint_count + 17
sketch_live.constraints + [{"driving": true, "expr": "", "id": "81ccab2a-fe0e-40a1-87a9-fcde3642bdf4", "r…
sketch_live.editing_fid + "bd075be2-a669-4496-be94-ceddfc4a0312"
sketch_live.entities + [{"construction": true, "end": [80.0, 0.0], "id": "fdf6d112-ba0c-4c32-a793-74a4…
sketch_live.entity_count + 168
sketch_live.intersection_n + 25
sketch_live.snap + [229.1747, -8.1838]
sketch_live.tool_points + []
sketches list 1->1 [{"constraint_count": 25, "constraints": [{"driving": true, "expr": "", "id": "… -> [{"constraint_count": 17, "constraints": [{"driving": true, "expr": "", "id": "…
status 'Opened /agent/repos/solidexpress/build/confirm-r27/walk7/neck.sxp' -> 'Deleted 1'
tool.active False -> True
tool.editing_fid '' -> 'bd075be2-a669-4496-be94-ceddfc4a0312'
tool.id 0 -> 6
undo.doc 5 -> 15
undo.sketch 0 -> 19
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png, f017.png, f018.png, f019.png, f020.png
