# Walk 1 A11c — applied

- Walk: **1**
- Row: **A11c**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

applied=FAIL: Fillet r=10.00 exceeds the 1.527 mm limit set by the 10.000 mm vertical edge — click it again to remove it, or reduce Radius

## State-snapshot diff

```
input.last_accepted_code 55 -> 4194309
input.memo_n 6 -> 7
status 'Isometric view' -> 'Fillet r=10.00 exceeds the 1.527 mm limit set by the 10.000 mm vertical edge — click it again to remove it, or reduce Radius'
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png
