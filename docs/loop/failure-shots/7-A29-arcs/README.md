# Walk 7 A29 — arcs

- Walk: **7**
- Row: **A29**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

offset 5=ok: Sketch view fit; inward=ok: Reverse; arcs=FAIL: n=1 ['line', 'line', 'point', 'line', 'arc', 'circle', 'elliptical_arc', 'line', 'line', 'line', 'line', 'line', 'line', 'line', 'line', 'line', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point', 'point']; area 1895=ok: 1895; cut blind 1=ok: {'field': '2', 'op': 'Cut', 'end': 'midplane', 'reply': {'disposition': 'drop:not-owner:@MenuButton@95', 'focus': '/root/Main/UI/Interaction', 'id': 2362.0, 'ok': True, 'settled_frames': 12, 'status': 'Line at (-24.9, 5.4) breaks the chain — delete or trim it', 'trace_cursor': 1274}, 'status': 'Line at (-24.9, 5.4) breaks the chain — delete or trim it', 'sketch': True, 'bodies': [{'aim': [240.0, 0.0, 0.0], 'hidden': False, 'id': 'cc36cb2b-a7f0-4486-988b-eb6f3c59cec0', 'max': [256.5, 16.5, 5.0], 'min': [223.5, -16.5, -5.0], 'name': 'extrude 2', 'screen': [2850.93, 402.5], 'volume': 2751.71583444346}, {'aim': [240.0, 0.0, 0.0], 'hidden': False, 'id': '780b1354-99de-413c-87f3-b1ed79614354', 'max': [256.5, 16.5, 5.0], 'min': [223.5, -16.5, -5.0], 'name': 'extrude 3', 'screen': [2850.93, 402.5], 'volume': 2751.71583444346}], 'names': ['sketch 1', 'extrude 2', 'extrude 3']}; one face=FAIL: None

## State-snapshot diff

```
bodies list 2->2 [{"id": "cc36cb2b-a7f0-4486-988b-eb6f3c59cec0", "max": [256.5, 16.5, 5.0], "min… -> [{"id": "cc36cb2b-a7f0-4486-988b-eb6f3c59cec0", "max": [4.9075, 11.29, 5.0], "m…
camera.distance 267.1321 -> 58.9844
camera.pitch 1.5708 -> 0.6981
camera.position[0] 107.7376 -> 214.0831
camera.position[1] -3.8439 -> -37.0131
camera.position[2] 267.1321 -> 37.9145
camera.size 409.9554 -> 90.5207
camera.target[0] 107.7376 -> 240.0
camera.target[1] -3.8439 -> 0.0
camera.yaw 3.1416 -> -0.6109
dims list 5->0 [{"constraint": "8152a40a-aaea-4140-9049-41245fd77621", "driving": true, "expr"… -> []
dof '350' -> '!'
finish.contours len 2->0
finish.extrude_distance 20.0 -> 1.0
hover.uv[0] 120.0 -> 40.0
hover.uv[1] 5.0 -> 5.5
infer.text 'H' -> '◉'
input.last_accepted_code 4194305 -> 49
input.memo_n 16 -> 46
panels.free[0] 137.0 -> 112.0
panels.free[2] 1008.0 -> 1033.0
panels.items list 4->5 [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", … -> [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", …
scratch.sketch.active True -> False
scratch.sketch.c_head_armed True -> False
scratch.sketch.c_pad 1 -> 0
scratch.sketch.c_pad_fid 'bd075be2-a669-4496-be94-ceddfc4a0312' -> ''
scratch.sketch.editing_fid 'bd075be2-a669-4496-be94-ceddfc4a0312' -> ''
scratch.sketch.has_sketch True -> False
scratch.sketch.intersection_n 25 -> 0
scratch.sketch.last_dofs 350 -> -1
scratch.sketch.last_solve_status 'success' -> ''
scratch.sketch.tool 6 -> 0
scratch.sketch.undo_n 19 -> 0
sketch_live.active True -> False
sketch_live.constraint_count - 17
sketch_live.constraints - [{"driving": true, "expr": "", "id": "81ccab2a-fe0e-40a1-87a9-fcde3642bdf4", "r…
sketch_live.editing_fid - "bd075be2-a669-4496-be94-ceddfc4a0312"
sketch_live.entities - [{"construction": true, "end": [80.0, 0.0], "id": "fdf6d112-ba0c-4c32-a793-74a4…
sketch_live.entity_count - 168
sketch_live.intersection_n - 25
sketch_live.snap - []
sketch_live.tool_points - []
sketches list 1->1 [{"constraint_count": 17, "constraints": [{"driving": true, "expr": "", "id": "… -> [{"constraint_count": 33, "constraints": [{"driving": true, "expr": "", "id": "…
status 'Tool dropped — Esc again exits the sketch' -> 'Sketch saved'
tool.active True -> False
tool.editing_fid 'bd075be2-a669-4496-be94-ceddfc4a0312' -> ''
tool.id 6 -> 0
ui.snap True -> False
undo.doc 15 -> 16
undo.sketch 19 -> 0
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png, f017.png, f018.png, f019.png, f020.png
