# Walk 7 L4 — order

- Walk: **7**
- Row: **L4**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

order=FAIL: ['sketch', 'extrude', 'extrude']; names distinct=ok: ['sketch 1', 'extrude 2', 'extrude 3']; one body=FAIL: [{'aim': [224.563, 0.001, 5.0], 'hidden': False, 'id': 'cc36cb2b-a7f0-4486-988b-eb6f3c59cec0', 'max': [256.5, 16.5, 5.0], 'min': [223.5, -16.5, -5.0], 'name': 'extrude 2', 'screen': [867.98, 392.5], 'volume': 2751.71583444346}, {'aim': [240.0, 0.0, 0.0], 'hidden': False, 'id': '780b1354-99de-413c-87f3-b1ed79614354', 'max': [256.5, 16.5, 5.0], 'min': [223.5, -16.5, -5.0], 'name': 'extrude 3', 'screen': [898.1, 392.5], 'volume': 2751.71583444346}]

## State-snapshot diff

```
status 'Timeline hidden' -> 'Timeline shown'
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png
