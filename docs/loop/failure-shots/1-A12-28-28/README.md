# Walk 1 A12 — 28-28

- Walk: **1**
- Row: **A12**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

S0=ok: extrude 2 (43984.8) bbox 232.500×45.000×10.000 T=10.0; exported=ok: Exported 3MF → /agent/repos/solidexpress/build/confirm-r28/walk1/wrench.3mf; 28/28=FAIL: FAIL  1mm fillet top outer edge                got   want outside
PASS  1mm fillet bottom outer edge             got   want outside
PASS  outer wall solid mid-z                   got   want inside
PASS  1mm fillet on jaw top edge               got   want outside

19/28 passed; click budget=ok: walk log ubc_wrench: 217C 356K = 573 (budget 120) (film suite ratchets)

## State-snapshot diff

```
status 'Isometric view' -> 'Exported 3MF → /agent/repos/solidexpress/build/confirm-r28/walk1/wrench.3mf'
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png
