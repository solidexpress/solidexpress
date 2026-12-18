# Walk 1 A9b — cut-saved

- Walk: **1**
- Row: **A9b**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

cut=ok: Extrude Up To Surface 10.0000 mm; size=ok: [232.5, 45.0, 10.0]; cut saved=FAIL: Saved /agent/repos/solidexpress/game/cut.sxp

## State-snapshot diff

```
bodies list 1->1 [{"id": "1c5f2b08-98ed-4608-bc94-c7b81f56056b", "max": [222.5, 22.5, 10.0], "mi… -> [{"id": "1c5f2b08-98ed-4608-bc94-c7b81f56056b", "max": [222.5, 22.5, 10.0], "mi…
camera.distance 213.4613 -> 242.3999
camera.pitch 1.5708 -> 0.6981
camera.position[0] 112.0905 -> -0.2569
camera.position[1] 28.6641 -> -152.1076
camera.position[2] 223.4613 -> 160.8117
camera.size 327.5893 -> 372.0
camera.target[0] 112.0905 -> 106.25
camera.target[1] 28.6641 -> 0.0
camera.target[2] 10.0 -> 5.0
camera.yaw 3.1416 -> -0.6109
dims list 4->0 [{"constraint": "9166afd0-7e5a-464d-b918-3d5478aaae60", "driving": true, "expr"… -> []
features list 3->4 [{"failed": false, "id": "380422b6-d5c8-4d7e-8ab0-8e6d742536c4", "name": "sketc… -> [{"failed": false, "id": "380422b6-d5c8-4d7e-8ab0-8e6d742536c4", "name": "sketc…
finish.contours len 2->0
finish.extrude_distance 10.0 -> 20.0
panels.free[0] 137.0 -> 594.0
panels.free[1] 178.0 -> 122.0
panels.free[2] 1008.0 -> 551.0
panels.free[3] 584.0 -> 640.0
panels.items list 4->6 [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", … -> [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", …
scratch.sketch.active True -> False
scratch.sketch.editing_fid '1112627f-cb99-4c65-8006-05a0e847798d' -> ''
selection.bodies len 0->1
selection.body '' -> '1c5f2b08-98ed-4608-bc94-c7b81f56056b'
sketch_live.active True -> False
sketch_live.constraint_count - 22
sketch_live.constraints - [{"driving": true, "expr": "", "id": "1c03b4d6-e077-4ebe-8a01-5a6b92f656a6", "r…
sketch_live.editing_fid - "1112627f-cb99-4c65-8006-05a0e847798d"
sketch_live.entities - [{"construction": false, "end": [221.3233, 7.1811], "id": "2966af7a-e4a6-41ca-9…
sketch_live.entity_count - 10
sketch_live.intersection_n - 4
sketch_live.snap - []
sketch_live.tool_points - []
sketches list 2->2 [{"constraint_count": 12, "constraints": [{"driving": true, "expr": "", "id": "… -> [{"constraint_count": 12, "constraints": [{"driving": true, "expr": "", "id": "…
status 'Redo: Delete' -> 'Saved /agent/repos/solidexpress/game/cut.sxp'
tool.active True -> False
tool.editing_fid '1112627f-cb99-4c65-8006-05a0e847798d' -> ''
undo.doc 4 -> 7
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png
