# Walk 6 A34 — inside

- Walk: **6**
- Row: **A34**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

inside=FAIL: FAIL  inside      got (0.000,100.000,0.000) out (40.000,10.000,0.000) out (18.000,215.000,0.000) out  want stem, base, top cylinder; outside=FAIL: FAIL  outside     got (113.000,10.000,0.000) in (0.000,221.000,0.000) out (0.000,205.000,0.000) out (193.000,86.000,0.000) in  want past rim, above, frustum, past scroll; draft hole=FAIL: FAIL  draftHole   got (13.000,195.000,0.000) out  want inside (drafted wall, empty if straight); watertight=ok: PASS  watertight  got open 0 nonmanifold 0 components 1  want closed, one component

## State-snapshot diff

```
(no delta)
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png
