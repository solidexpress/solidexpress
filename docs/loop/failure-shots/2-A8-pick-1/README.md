# Walk 2 A8 — pick-1

- Walk: **2**
- Row: **A8**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

pick 1=FAIL: no edge at (100.0, 0.0); pick 2=FAIL: no edge at (0.0, 0.0); pick 3=FAIL: no edge at (100.0, None); pick 4=FAIL: no edge at (0.0, None); four edges one pick each=FAIL: 1:None:no edge at (100.0, 0.0); 2:None:no edge at (0.0, 0.0); 3:None:no edge at (100.0, None); 4:None:no edge at (0.0, None)

## State-snapshot diff

```
camera.distance 135.5354 -> 323.3032
camera.pitch 0.6981 -> 0.0
camera.position[0] -9.5522 -> -273.3032
camera.position[1] -20.0494 -> 65.0
camera.position[2] 87.1205 -> 0.0
camera.size 208.0 -> 496.1585
camera.yaw -0.6109 -> -1.5708
input.last_accepted_code 55 -> 54
input.memo_n 8 -> 12
status 'Isometric view' -> 'Left view'
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png
