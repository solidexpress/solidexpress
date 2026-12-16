# Walk 7 A35 — outside

- Walk: **7**
- Row: **A35**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

inside=ok: PASS  inside      got (0.000,18.000,0.000) in (120.000,0.000,0.000) in (240.000,15.000,0.000) in  want C body, handle core, ring wall; outside=FAIL: FAIL  outside     got (-30.000,0.000,0.000) out (240.000,0.000,0.000) out (270.000,0.000,0.000) out (0.000,0.000,8.000) out (120.000,0.000,4.000) out (120.000,0.000,2.500) in (120.000,0.000,-2.500) in  want past jaws, bore, past ring, above, recess; recess both=FAIL: FAIL  recessBoth  got (120.000,0.000,2.500) in (120.000,0.000,-2.500) in  want both handle faces empty at z=±2.5; watertight=ok: PASS  watertight  got open 0 nonmanifold 0 components 1  want closed, one component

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
