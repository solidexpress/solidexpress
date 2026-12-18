# Walk 2 L7 — rows

- Walk: **2**
- Row: **L7**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

rows=FAIL: ['sketch 1', 'extrude 2', 'Shell 5.0000 mm', 'sketch 4', 'extrude 5']; names distinct=FAIL: ['sketch 1', 'extrude 2', 'Shell 5.0000 mm', 'sketch 4', 'extrude 5']; not truncated=ok: ['sketch 1', 'extrude 2', 'Shell 5.0000 mm', 'sketch 4', 'extrude 5']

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
