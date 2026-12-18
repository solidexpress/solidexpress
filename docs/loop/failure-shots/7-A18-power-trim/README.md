# Walk 7 A18 — power-trim

- Walk: **7**
- Row: **A18**
- Source: r20-state
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

Coincident handle ends on the C, Power Trim overflow, seat on the ellipse.

## Expected

C pad kept (~1495 mm²); xmin<=23.4; not a 21 mm² sliver.

## What happened

confirm-r19 ate C (area 21.1). confirm-r20 A18 PASS but final volume 38540 (0.62% low).

## State-snapshot diff

```
confirm-r19 ate C (area 21.1). confirm-r20 A18 PASS but final volume 38540 (0.62% low).
```

## Cause (read)

Trim overflow / nest sliver hid the split pad. 50 mm² floor + elliptical mouth closed volume on r21.

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png
