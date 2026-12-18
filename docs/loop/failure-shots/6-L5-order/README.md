# Walk 6 L5 — order

- Walk: **6**
- Row: **L5**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

order=FAIL: ['sketch', 'sketch', 'sketch', 'path', 'sweep']; names distinct=ok: ['sketch 1', 'sketch 2', 'sketch 3', 'path 4', 'sweep 5']; taper=ok: taper; no fillet=ok: ['sketch', 'sketch', 'sketch', 'path', 'sweep']

## State-snapshot diff

```
(no delta)
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png
