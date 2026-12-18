# Walk 7 N4 — one-body

- Walk: **7**
- Row: **N4**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

reopened=ok: Opened /agent/repos/solidexpress/build/confirm-r27/walk7/final.sxp; one body=FAIL: [{'aim': [-9.356, -3.413, 5.0], 'hidden': False, 'id': 'cc36cb2b-a7f0-4486-988b-eb6f3c59cec0', 'max': [4.908, 11.29, 5.0], 'min': [-25.223, -18.464, -5.0], 'name': 'extrude 2', 'screen': [640.0, 400.0], 'volume': 6642.12270657032}, {'aim': [-10.158, -3.587, 0.0], 'hidden': False, 'id': '780b1354-99de-413c-87f3-b1ed79614354', 'max': [4.908, 11.29, 5.0], 'min': [-25.223, -18.464, -5.0], 'name': 'extrude 3', 'screen': [628.47, 402.5], 'volume': 6642.12270657032}]; no error=ok: Opened /agent/repos/solidexpress/build/confirm-r27/walk7/final.sxp; bbox=FAIL: FAIL  bbox        got 30.131×29.754×10.000 min (-25.223,-18.464,-5.000)  want 281.4×54.6×10.0 min (-24.95,-27.30,-5.00) ± 0.2; volume=FAIL: FAIL  volume      got 6639.952  want 38782.000 ± 0.5%

## State-snapshot diff

```
camera.distance 31.414 -> 36.2638
camera.pitch 0.6981 -> 1.5708
camera.position[0] -23.9603 -> -9.3561
camera.position[1] -23.2995 -> -3.4133
camera.position[2] 20.1925 -> 36.2638
camera.size 48.2096 -> 55.6523
camera.target[0] -10.1575 -> -9.3561
camera.target[1] -3.587 -> -3.4133
camera.yaw -0.6109 -> 0.0
finish.extrude_distance 1.0 -> 20.0
input.last_accepted_code 55 -> -1
input.memo_n 61 -> 0
status 'Isometric view' -> 'Exported 3MF → /agent/repos/solidexpress/build/confirm-r27/walk7/final-reopen.3mf'
undo.doc 16 -> 0
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png
