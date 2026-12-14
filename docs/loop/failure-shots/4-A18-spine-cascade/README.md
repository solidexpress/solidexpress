# Walk 4 A18 — spine-cascade

- Walk: **4**
- Row: **A18**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

Inside/outside probes along the centred spine.

## Expected

Three spine samples inside the solid.

## What happened

inside short=FAIL: FAIL  inside      got (0.000,0.000,5.000) out (0.000,4.393,32.607) out (0.000,50.000,37.000) in  want all three on the centred spine; inside arc=FAIL: FAIL  inside      got (0.000,0.000,5.000) out (0.000,4.393,32.607) out (0.000,50.000,37.000) in  want all three on the centred spine; inside long=FAIL: FAIL  inside      got (0.000,0.000,5.000) out (0.000,4.393,32.607) out (0.000,50.000,37.000) in  want all three on the centred spine

## State-snapshot diff

```
(no delta)
```

## Cause (read)

Cascade of A10 construction-source.

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png
