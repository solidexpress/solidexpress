# Walk 1 A13c — thick-7-7

- Walk: **1**
- Row: **A13c**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

S0=ok: extrude 2 (63181.0) bbox 232.500×45.000×14.000 T=14.0; thick 7/7=FAIL: PASS  bbox Z == new thickness              got 14.0  want 14.0
PASS  pivot hole still through at new T    got flipX=False flipY=False  want open at 0.5, T/2, T-0.5
FAIL  jaw still through at new T           got   want open at 0.5, T/2, T-0.5
PASS  grip slot open from the top          got   want open at z=T-1.25, floor T-2.5, solid skin absent at z=T-0.5
FAIL  1mm top fillet at new T              got   want outside
FAIL  1mm jaw top fillet at new T          got   want outside

4/7 passed; DIAG=FAIL: failed=['1mm fillet on jaw top edge', '1mm fillet top outer edge', 'bbox Z (thickness)', 'grip slot present at y=0,z=8.75', 'head-shaft R10 fillet +Y', 'head-shaft R10 fillet -Y', 'jaw floor at head centre (u=-1 solid)', 'jaw open through full depth', 'jaw opening AF at z=2', 'jaw opening AF at z=5', 'jaw opening AF at z=8']

## State-snapshot diff

```
status 'Isometric view' -> 'Exported 3MF → /agent/repos/solidexpress/build/confirm-r28/walk1/wrench-t14.3mf'
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png
