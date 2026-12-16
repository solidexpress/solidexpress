# Walk 7 L5 — order

- Walk: **7**
- Row: **L5**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

order=FAIL: ['sketch', 'extrude', 'extrude', 'fillet', 'fillet', 'fillet']; names distinct=ok: ['sketch 1', 'extrude 2', 'extrude 3', 'fillet 4', 'fillet 5']; no material=ok: no material feature; no lettering=ok: no extruded lettering

## State-snapshot diff

```
(no delta)
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png
