# Walk 6 A31 — op-cut

- Walk: **6**
- Row: **A31**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

op cut=FAIL: {'field': '25', 'draft': '', 'reply': {'at': [854.0, 57.5], 'disposition': 'drop:over-chrome:FinishBar', 'focus': '/root/Main/UI/SketchContextChrome/FinishBar/FinishDimRow/ExtrudeButton', 'id': 1290.0, 'ok': True, 'settled_frames': 8, 'status': 'Line at (0.0, 10.0) breaks the chain — delete or trim it', 'target': 'finish:Extrude', 'trace_cursor': 552}, 'results': ['Line at (0.0, 10.0) breaks the chain — delete or trim it'], 'status': 'Line at (0.0, 10.0) breaks the chain — delete or trim it', 'sketch': True, 'bodies': [{'aim': [30.002, 5.0, -17.5], 'hidden': False, 'id': '83163131-0509-4584-aac9-eefe425ecc56', 'max': [197.112, 116.329, 17.5], 'min': [0.002, 0.0, -17.5], 'name': 'sweep 5', 'screen': [596.62, 631.81], 'volume': 87618.3247739849}], 'names': ['sketch 1', 'sketch 2', 'sketch 3', 'path 4', 'sweep 5']}; blind 25=ok: {'field': '25', 'draft': '', 'reply': {'at': [854.0, 57.5], 'disposition': 'drop:over-chrome:FinishBar', 'focus': '/root/Main/UI/SketchContextChrome/FinishBar/FinishDimRow/ExtrudeButton', 'id': 1290.0, 'ok': True, 'settled_frames': 8, 'status': 'Line at (0.0, 10.0) breaks the chain — delete or trim it', 'target': 'finish:Extrude', 'trace_cursor': 552}, 'results': ['Line at (0.0, 10.0) breaks the chain — delete or trim it'], 'status': 'Line at (0.0, 10.0) breaks the chain — delete or trim it', 'sketch': True, 'bodies': [{'aim': [30.002, 5.0, -17.5], 'hidden': False, 'id': '83163131-0509-4584-aac9-eefe425ecc56', 'max': [197.112, 116.329, 17.5], 'min': [0.002, 0.0, -17.5], 'name': 'sweep 5', 'screen': [596.62, 631.81], 'volume': 87618.3247739849}], 'names': ['sketch 1', 'sketch 2', 'sketch 3', 'path 4', 'sweep 5']}; draft 15=FAIL: {'field': '25', 'draft': '', 'reply': {'at': [854.0, 57.5], 'disposition': 'drop:over-chrome:FinishBar', 'focus': '/root/Main/UI/SketchContextChrome/FinishBar/FinishDimRow/ExtrudeButton', 'id': 1290.0, 'ok': True, 'settled_frames': 8, 'status': 'Line at (0.0, 10.0) breaks the chain — delete or trim it', 'target': 'finish:Extrude', 'trace_cursor': 552}, 'results': ['Line at (0.0, 10.0) breaks the chain — delete or trim it'], 'status': 'Line at (0.0, 10.0) breaks the chain — delete or trim it', 'sketch': True, 'bodies': [{'aim': [30.002, 5.0, -17.5], 'hidden': False, 'id': '83163131-0509-4584-aac9-eefe425ecc56', 'max': [197.112, 116.329, 17.5], 'min': [0.002, 0.0, -17.5], 'name': 'sweep 5', 'screen': [596.62, 631.81], 'volume': 87618.3247739849}], 'names': ['sketch 1', 'sketch 2', 'sketch 3', 'path 4', 'sweep 5']}; inward=ok: Line at (0.0, 10.0) breaks the chain — delete or trim it; one body=ok: [{'aim': [30.002, 5.0, -17.5], 'hidden': False, 'id': '83163131-0509-4584-aac9-eefe425ecc56', 'max': [197.112, 116.329, 17.5], 'min': [0.002, 0.0, -17.5], 'name': 'sweep 5', 'screen': [596.62, 631.81], 'volume': 87618.3247739849}]

## State-snapshot diff

```
camera.distance 205.503 -> 352.3602
camera.pitch 0.6981 -> 1.5708
camera.position[0] 8.262 -> 59.3258
camera.position[1] -70.79 -> 161.6899
camera.position[2] 132.0948 -> 352.3602
camera.size 315.376 -> 540.751
camera.target[0] 98.557 -> 59.3258
camera.target[1] 58.1645 -> 161.6899
camera.yaw -0.6109 -> 3.1416
dims list 0->3 [] -> [{"constraint": "c3b66269-1da6-41e5-8efc-a373165d3bc6", "driving": true, "expr"…
finish.extrude_distance 20.0 -> 25.0
input.last_accepted_code 55 -> 53
input.memo_n 3 -> 13
panels.free[0] 112.0 -> 137.0
panels.free[2] 1033.0 -> 1008.0
panels.items list 5->4 [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", … -> [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", …
scratch.sketch.active False -> True
scratch.sketch.editing_fid '' -> 'd7d50315-3af3-4bc9-8402-b14339570ecf'
scratch.sketch.has_sketch False -> True
scratch.sketch.intersection_n 0 -> 8
scratch.sketch.last_dofs -1 -> 4
scratch.sketch.last_solve_status '' -> 'success'
scratch.sketch.tool 0 -> 1
sketch_live.active False -> True
sketch_live.constraint_count + 9
sketch_live.constraints + [{"driving": true, "expr": "", "id": "2a7ca081-a98f-4da5-a7e7-3304ad5dc5ff", "r…
sketch_live.editing_fid + "d7d50315-3af3-4bc9-8402-b14339570ecf"
sketch_live.entities + [{"construction": false, "end": [60.0017, 10.0], "id": "b8dd61f9-c60d-49f8-b68b…
sketch_live.entity_count + 3
sketch_live.intersection_n + 8
sketch_live.snap + []
sketch_live.tool_points + []
sketches list 3->3 [{"constraint_count": 11, "constraints": [{"driving": true, "expr": "", "id": "… -> [{"constraint_count": 11, "constraints": [{"driving": true, "expr": "", "id": "…
status 'Isometric view' -> 'Timeline hidden'
tool.active False -> True
tool.editing_fid '' -> 'd7d50315-3af3-4bc9-8402-b14339570ecf'
tool.id 0 -> 1
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png, f017.png, f018.png, f019.png, f020.png
