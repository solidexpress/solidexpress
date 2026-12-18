# Walk 7 A30 — fillet-3

- Walk: **7**
- Row: **A30**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

fillet 3=FAIL: No edges selected — cancelled ids=[]; both ends=ok: n=0; one body=FAIL: [{'aim': [-6.615, 5.523, 0.0], 'hidden': False, 'id': 'cc36cb2b-a7f0-4486-988b-eb6f3c59cec0', 'max': [4.908, 11.29, 5.0], 'min': [-25.223, -18.464, -5.0], 'name': 'extrude 2', 'screen': [625.66, 362.32], 'volume': 6642.12270657032}, {'aim': [-10.158, -3.587, 0.0], 'hidden': False, 'id': '780b1354-99de-413c-87f3-b1ed79614354', 'max': [4.908, 11.29, 5.0], 'min': [-25.223, -18.464, -5.0], 'name': 'extrude 3', 'screen': [640.0, 400.0], 'volume': 6642.12270657032}]

## State-snapshot diff

```
camera.distance 31.414 -> 84.4325
camera.position[0] -23.9603 -> -47.2563
camera.position[1] -23.2995 -> -56.5692
camera.position[2] 20.1925 -> 54.2722
camera.size 48.2096 -> 129.5747
camera.target[0] -10.1575 -> -10.1579
camera.target[1] -3.587 -> -3.5872
input.last_accepted_code 55 -> 4194309
input.memo_n 47 -> 53
panels.free[0] 112.0 -> 334.0
panels.free[1] 43.0 -> 122.0
panels.free[2] 1033.0 -> 811.0
panels.free[3] 719.0 -> 640.0
panels.items list 5->6 [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", … -> [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", …
selection.bodies len 0->1
selection.body '' -> 'cc36cb2b-a7f0-4486-988b-eb6f3c59cec0'
status 'Isometric view' -> 'No edges selected — cancelled'
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png, f017.png, f018.png, f019.png, f020.png
