# Walk 7 A22 — one-body

- Walk: **7**
- Row: **A22**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

contour handle=ok: handle | Contour 1 of 3 — 203.9 × 20.0 mm at (124.9, 0.0) area=3998.2 ; Contour 2 of 3 — 30.1 × 29.8 mm at (-10.2, -3.6) area=664.2 ; Contour 3 of 3 — 33.0 × 33.0 mm at (240.0, 0.0) area=275.2; midplane=ok: Midplane; 6=ok: 6; merge=ok: op=Fuse closed=False names=['sketch 1', 'extrude 2', 'extrude 3']; one body=FAIL: [{'aim': [224.563, 0.001, 5.0], 'hidden': False, 'id': 'cc36cb2b-a7f0-4486-988b-eb6f3c59cec0', 'max': [256.5, 16.5, 5.0], 'min': [223.5, -16.5, -5.0], 'name': 'extrude 2', 'screen': [885.09, 400.44], 'volume': 2751.71583444346}, {'aim': [240.0, 0.0, 0.0], 'hidden': False, 'id': '780b1354-99de-413c-87f3-b1ed79614354', 'max': [256.5, 16.5, 5.0], 'min': [223.5, -16.5, -5.0], 'name': 'extrude 3', 'screen': [917.48, 400.44], 'volume': 2751.71583444346}]

## State-snapshot diff

```
camera.distance 34.4051 -> 248.4041
camera.pitch 0.6981 -> 1.5708
camera.position[0] 224.8829 -> 107.7735
camera.position[1] -21.5895 -> 0.2091
camera.position[2] 22.1152 -> 248.4041
camera.size 52.8 -> 381.2143
camera.target[0] 240.0 -> 107.7735
camera.target[1] 0.0 -> 0.2091
camera.yaw -0.6109 -> 3.1416
dims list 0->7 [] -> [{"constraint": "8152a40a-aaea-4140-9049-41245fd77621", "driving": true, "expr"…
finish.contours len 0->1
finish.extrude_distance 10.0 -> 6.0
input.last_accepted_code 55 -> 54
input.memo_n 12 -> 18
panels.free[0] 334.0 -> 137.0
panels.free[1] 122.0 -> 43.0
panels.free[2] 811.0 -> 1008.0
panels.free[3] 640.0 -> 719.0
panels.items list 6->4 [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", … -> [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", …
scratch.sketch.active False -> True
scratch.sketch.editing_fid '' -> 'bd075be2-a669-4496-be94-ceddfc4a0312'
sketch_live.active False -> True
sketch_live.constraint_count + 25
sketch_live.constraints + [{"driving": true, "expr": "", "id": "81ccab2a-fe0e-40a1-87a9-fcde3642bdf4", "r…
sketch_live.editing_fid + "bd075be2-a669-4496-be94-ceddfc4a0312"
sketch_live.entities + [{"construction": true, "end": [80.0, 0.0], "id": "fdf6d112-ba0c-4c32-a793-74a4…
sketch_live.entity_count + 28
sketch_live.intersection_n + 0
sketch_live.snap + []
sketch_live.tool_points + []
sketches list 1->1 [{"constraint_count": 25, "constraints": [{"driving": true, "expr": "", "id": "… -> [{"constraint_count": 25, "constraints": [{"driving": true, "expr": "", "id": "…
status 'Isometric view' -> 'Timeline hidden'
tool.active False -> True
tool.editing_fid '' -> 'bd075be2-a669-4496-be94-ceddfc4a0312'
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png, f017.png, f018.png, f019.png, f020.png
