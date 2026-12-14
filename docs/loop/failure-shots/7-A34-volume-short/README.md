# Walk 7 A34 — volume-short

- Walk: **7**
- Row: **A34**
- Source: r20-state
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

Final volume probe after dress (fillets + mirror).

## Expected

Volume inside 38782 ±0.5% (~38968 class).

## What happened

confirm-r20: vol 38540 (7/8). C was 1495.8; recess/handle short.

## State-snapshot diff

```
confirm-r20: vol 38540 (7/8). C was 1495.8; recess/handle short.
```

## Cause (read)

C-pad nest sliver from A18-era trim. confirm-r21 vol 38967.9 (8/8).

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png
