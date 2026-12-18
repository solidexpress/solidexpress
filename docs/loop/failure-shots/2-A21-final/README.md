# Walk 2 A21 — final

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

op cut=ok: op='Cut'; end through all=ok: Extrude Through All 50.0000 mm; applied=ok: Extrude Through All 50.0000 mm; feature=ok: ['extrude 5']; one body=ok: [{'aim': [50.0, 2.5, 50.0], 'hidden': False, 'id': '930adb73-cfba-4b69-b0b1-2927ee90d6f5', 'max': [100.0, 60.0, 50.0], 'min': [0.0, 0.0, 0.0], 'name': 'extrude 2', 'screen': [718.87, 376.64], 'volume': 96714.6018366025}]; S0=ok: extrude 2 (96714.6) bbox 100.000×60.000×50.000 want 100×60×50; final=FAIL: 11/16 passed; saved=ok: Saved /agent/repos/solidexpress/build/confirm-r22/walk2/final.sxp

## State-snapshot diff

```
bodies list 1->1 [{"id": "930adb73-cfba-4b69-b0b1-2927ee90d6f5", "max": [100.0, 60.0, 50.0], "mi… -> [{"id": "930adb73-cfba-4b69-b0b1-2927ee90d6f5", "max": [100.0, 60.0, 50.0], "mi…
features list 4->5 [{"failed": false, "id": "c0f9721b-38dd-416b-8408-83b0555bd9c1", "name": "sketc… -> [{"failed": false, "id": "c0f9721b-38dd-416b-8408-83b0555bd9c1", "name": "sketc…
finish.extrude_distance 20.0 -> 50.0
input.last_accepted_code 55 -> 48
input.memo_n 27 -> 31
scratch.sketch.has_sketch False -> True
scratch.sketch.intersection_n 0 -> 4
scratch.sketch.last_dofs -1 -> 1
scratch.sketch.last_solve_status '' -> 'success'
scratch.sketch.tool 0 -> 1
selection.bodies len 0->1
selection.body '' -> '930adb73-cfba-4b69-b0b1-2927ee90d6f5'
status 'Isometric view' -> 'Saved /agent/repos/solidexpress/build/confirm-r22/walk2/final.sxp'
tool.id 0 -> 1
undo.doc 10 -> 12
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png, f017.png, f018.png, f019.png, f020.png
