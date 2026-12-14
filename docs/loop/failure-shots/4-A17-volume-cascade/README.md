# Walk 4 A17 — volume-cascade

- Walk: **4**
- Row: **A17**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

Volume of the swept hex-key.

## Expected

6313 ±0.5%.

## What happened

volume=FAIL: FAIL  volume      got 4436.494  want 6313.045 ± 0.5%

## State-snapshot diff

```
(no delta)
```

## Cause (read)

Cascade of A10 construction-source (one profile leg became the pad).

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png
