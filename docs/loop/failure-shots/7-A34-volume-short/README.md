# Walk 7 A34 — volume-short

- Walk: **7**
- Row: **A34**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

Final volume probe after dress (fillets + mirror).

## Expected

Volume inside 38782 ±0.5% (~38968 class).

## What happened

volume=FAIL: FAIL  volume      got 37988.847  want 38782.000 ± 0.5%

## State-snapshot diff

```
(no delta)
```

## Cause (read)

C-pad nest sliver from A18-era trim. confirm-r21 vol 38967.9 (8/8).

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png
