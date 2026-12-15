# Walk 7 A31 — features-fillet3-cut

- Walk: **7**
- Row: **A31**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

plane front datum=ok: Selected body cc36cb2b; features fillet3 cut=FAIL: ['extrude 3']; recess both=FAIL: Selection cleared; one body=FAIL: [{'aim': [-6.614, 5.523, 0.0], 'hidden': False, 'id': 'cc36cb2b-a7f0-4486-988b-eb6f3c59cec0', 'max': [4.908, 11.29, 5.0], 'min': [-25.223, -18.464, -5.0], 'name': 'extrude 2', 'screen': [601.45, 298.72], 'volume': 6642.12270657032}, {'aim': [-10.158, -3.587, 0.0], 'hidden': False, 'id': '780b1354-99de-413c-87f3-b1ed79614354', 'max': [4.908, 11.29, 5.0], 'min': [-25.223, -18.464, -5.0], 'name': 'extrude 3', 'screen': [640.0, 400.0], 'volume': 6642.12270657032}]

## State-snapshot diff

```
panels.free[0] 334.0 -> 112.0
panels.free[1] 122.0 -> 43.0
panels.free[2] 811.0 -> 1033.0
panels.free[3] 640.0 -> 719.0
panels.items list 6->5 [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", … -> [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", …
selection.bodies len 1->0
selection.body 'cc36cb2b-a7f0-4486-988b-eb6f3c59cec0' -> ''
status 'Isometric view' -> 'Selection cleared'
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png, f017.png, f018.png, f019.png, f020.png
