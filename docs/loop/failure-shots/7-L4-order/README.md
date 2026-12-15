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

order=FAIL: ['sketch', 'extrude', 'extrude', 'fillet']; names distinct=ok: ['sketch 1', 'extrude 2', 'extrude 3']; one body=ok: [{'aim': [5.934, -26.834, 0.0], 'hidden': False, 'id': '354bfc8e-edef-4a8a-a15d-7cf4514448db', 'max': [256.5, 27.295, 5.0], 'min': [-24.95, -27.295, -5.0], 'name': 'extrude 2', 'screen': [507.5, 497.04], 'volume': 41868.6098328599}]

## State-snapshot diff

```
(no delta)
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png
