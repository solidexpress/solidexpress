# Walk 7 A21 — contours-heads

- Walk: **7**
- Row: **A21**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

contours heads=FAIL: C + ring | Contour 1 of 3 — 203.9 × 20.0 mm at (124.9, 0.0) area=3998.2 ; Contour 2 of 3 — 30.1 × 29.8 mm at (-10.2, -3.6) area=664.2 ; Contour 3 of 3 — 33.0 × 33.0 mm at (240.0, 0.0) area=275.2; midplane=ok: ; 10=ok: 10; two pads=ok: [{'aim': [222.311, -4.221, 9.623], 'hidden': False, 'id': 'cc36cb2b-a7f0-4486-988b-eb6f3c59cec0', 'max': [256.5, 16.5, 5.0], 'min': [223.5, -16.5, -5.0], 'name': 'extrude 2', 'screen': [653.51, 499.28], 'volume': 2751.71583444346}, {'aim': [240.0, 0.0, 0.0], 'hidden': False, 'id': '780b1354-99de-413c-87f3-b1ed79614354', 'max': [256.5, 16.5, 5.0], 'min': [223.5, -16.5, -5.0], 'name': 'extrude 3', 'screen': [739.5, 489.5], 'volume': 2751.71583444346}]; z pm 5=FAIL: None

## State-snapshot diff

```
bodies list 0->2 [] -> [{"id": "cc36cb2b-a7f0-4486-988b-eb6f3c59cec0", "max": [256.5, 16.5, 5.0], "min…
camera.distance 267.1321 -> 73.1669
camera.pitch 1.5708 -> 0.6981
camera.position[0] 107.7376 -> 201.0431
camera.position[1] -3.8439 -> -31.288
camera.position[2] 267.1321 -> 56.6538
camera.size 409.9554 -> 112.2858
camera.target[0] 107.7376 -> 233.1915
camera.target[1] -3.8439 -> 14.6247
camera.target[2] 0.0 -> 9.623
camera.yaw 3.1416 -> -0.6109
dims list 7->0 [{"constraint": "8152a40a-aaea-4140-9049-41245fd77621", "driving": true, "expr"… -> []
features list 1->3 [{"failed": false, "id": "bd075be2-a669-4496-be94-ceddfc4a0312", "name": "sketc… -> [{"failed": false, "id": "bd075be2-a669-4496-be94-ceddfc4a0312", "name": "sketc…
finish.extrude_distance 20.0 -> 10.0
hover.uv[0] 232.0 -> 8.0402
hover.uv[1] -10.0 -> -26.2984
input.last_accepted_code 4194305 -> 48
input.memo_n 63 -> 11
panels.free[0] 137.0 -> 334.0
panels.free[1] 43.0 -> 122.0
panels.free[2] 1008.0 -> 811.0
panels.free[3] 719.0 -> 640.0
panels.items list 4->6 [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", … -> [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", …
scratch.sketch.active True -> False
scratch.sketch.editing_fid 'bd075be2-a669-4496-be94-ceddfc4a0312' -> ''
scratch.sketch.tool 6 -> 1
selection.bodies len 0->1
selection.body '' -> '780b1354-99de-413c-87f3-b1ed79614354'
sketch_live.active True -> False
sketch_live.constraint_count - 25
sketch_live.constraints - [{"driving": true, "expr": "", "id": "81ccab2a-fe0e-40a1-87a9-fcde3642bdf4", "r…
sketch_live.editing_fid - "bd075be2-a669-4496-be94-ceddfc4a0312"
sketch_live.entities - [{"construction": true, "end": [80.0, 0.0], "id": "fdf6d112-ba0c-4c32-a793-74a4…
sketch_live.entity_count - 28
sketch_live.intersection_n - 0
sketch_live.snap - []
sketch_live.tool_points - []
sketches list 1->1 [{"constraint_count": 25, "constraints": [{"driving": true, "expr": "", "id": "… -> [{"constraint_count": 25, "constraints": [{"driving": true, "expr": "", "id": "…
status 'Tool dropped — Esc again exits the sketch' -> 'Extrude Midplane 10.0000 mm'
tool.active True -> False
tool.editing_fid 'bd075be2-a669-4496-be94-ceddfc4a0312' -> ''
tool.id 6 -> 1
undo.doc 1 -> 5
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png, f017.png, f018.png, f019.png, f020.png
