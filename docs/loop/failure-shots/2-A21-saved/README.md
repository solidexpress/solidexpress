# Walk 2 A21 — saved

- Walk: **2**
- Row: **A21**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

op cut=ok: op='Cut'; end through all=ok: Extrude Through All 50.0000 mm; applied=ok: Extrude Through All 50.0000 mm; feature=ok: ['extrude 6']; one body=ok: [{'aim': [2.929, 2.929, 25.0], 'hidden': False, 'id': '1454c607-e3eb-4aca-8627-762f63a98d7c', 'max': [100.0, 60.0, 50.0], 'min': [0.0, 0.0, 0.0], 'name': 'extrude 2', 'screen': [524.84, 558.04], 'volume': 93388.273369263}]; S0=ok: extrude 2 (93388.3) bbox 100.000×60.000×50.000 want 100×60×50; final=ok: 16/16 passed; saved=FAIL: Saved /agent/repos/solidexpress/game/final.sxp

## State-snapshot diff

```
bodies list 1->1 [{"id": "1454c607-e3eb-4aca-8627-762f63a98d7c", "max": [100.0, 60.0, 50.0], "mi… -> [{"id": "1454c607-e3eb-4aca-8627-762f63a98d7c", "max": [100.0, 60.0, 50.0], "mi…
features list 5->6 [{"failed": false, "id": "a7236a7e-f49a-479e-a1d3-7e5835120b85", "name": "sketc… -> [{"failed": false, "id": "a7236a7e-f49a-479e-a1d3-7e5835120b85", "name": "sketc…
input.last_accepted_code 55 -> 48
input.memo_n 49 -> 53
panels.free[0] 112.0 -> 594.0
panels.free[1] 48.0 -> 122.0
panels.free[2] 1033.0 -> 551.0
panels.free[3] 714.0 -> 640.0
panels.items list 4->6 [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", … -> [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", …
scratch.sketch.has_sketch False -> True
scratch.sketch.intersection_n 0 -> 4
scratch.sketch.last_dofs -1 -> 0
scratch.sketch.last_solve_status '' -> 'success'
scratch.sketch.tool 0 -> 1
selection.bodies len 0->1
selection.body '' -> '1454c607-e3eb-4aca-8627-762f63a98d7c'
status 'Isometric view' -> 'Saved /agent/repos/solidexpress/game/final.sxp'
tool.id 0 -> 1
undo.doc 14 -> 16
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png, f017.png, f018.png, f019.png, f020.png
