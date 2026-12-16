# Walk 1 N18 — saved

- Walk: **1**
- Row: **N18**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

2.5=ok: 2.5; slot cut=ok: Extrude Blind 2.5000 mm; saved=FAIL: Saved /agent/repos/solidexpress/game/wrench-wip.sxp; top after slot=ok: before={'target': [106.25, 0.0, 5.0], 'distance': 239.249926678004, 'yaw': 0.0, 'pitch': 1.5707963267949, 'p0': [408.5, 400.0], 'p1': [844.27, 400.0]} now target=[106.25, 0.0, 5.0] p0=[408.5, 400.0] p1=[844.27, 400.0]

## State-snapshot diff

```
bodies list 1->1 [{"id": "1c5f2b08-98ed-4608-bc94-c7b81f56056b", "max": [222.5, 22.5, 10.0], "mi… -> [{"id": "1c5f2b08-98ed-4608-bc94-c7b81f56056b", "max": [222.5, 22.5, 10.0], "mi…
camera.distance 139.2822 -> 239.2499
camera.position[0] 93.2328 -> 106.25
camera.position[1] 14.0273 -> 0.0
camera.position[2] 149.2822 -> 244.2499
camera.size 213.75 -> 367.1659
camera.target[0] 93.2328 -> 106.25
camera.target[1] 14.0273 -> 0.0
camera.target[2] 10.0 -> 5.0
camera.yaw 3.1416 -> 0.0
dims list 3->0 [{"constraint": "044f2272-617a-411d-9113-4d175165741f", "driving": true, "expr"… -> []
features list 4->6 [{"failed": false, "id": "380422b6-d5c8-4d7e-8ab0-8e6d742536c4", "name": "sketc… -> [{"failed": false, "id": "380422b6-d5c8-4d7e-8ab0-8e6d742536c4", "name": "sketc…
finish.extrude_distance 20.0 -> 2.5
input.last_accepted_code 4194312 -> 51
input.memo_n 25 -> 32
panels.free[0] 137.0 -> 594.0
panels.free[1] 143.0 -> 122.0
panels.free[2] 1008.0 -> 551.0
panels.free[3] 619.0 -> 640.0
panels.items list 4->6 [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", … -> [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", …
scratch.sketch.active True -> False
selection.bodies len 0->1
selection.face '359eb41d-e277-4e41-b563-39670cc471fe' -> ''
selection.faces len 1->0
sketch_live.active True -> False
sketch_live.constraint_count - 7
sketch_live.constraints - [{"driving": true, "expr": "", "id": "044f2272-617a-411d-9113-4d175165741f", "r…
sketch_live.editing_fid - ""
sketch_live.entities - [{"construction": false, "end": [168.5, 5.0], "id": "d67a19fc-ab1a-41d7-b404-04…
sketch_live.entity_count - 4
sketch_live.intersection_n - 9
sketch_live.snap - []
sketch_live.tool_points - []
sketches list 2->3 [{"constraint_count": 12, "constraints": [{"driving": true, "expr": "", "id": "… -> [{"constraint_count": 12, "constraints": [{"driving": true, "expr": "", "id": "…
status 'Deleted 1' -> 'Top view'
tool.active True -> False
undo.doc 7 -> 9
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png
