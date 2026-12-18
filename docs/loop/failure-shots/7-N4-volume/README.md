# Walk 7 N4 — volume

- Walk: **7**
- Row: **N4**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

reopened=ok: Opened /agent/repos/solidexpress/build/confirm-r28/walk7/final.sxp; one body=ok: [{'aim': [14.763, 1.564, 5.0], 'hidden': False, 'id': '047ed5a4-2c2e-419b-9415-52cf8f4d086b', 'max': [256.5, 27.295, 5.0], 'min': [-24.95, -27.295, -5.0], 'name': 'extrude 2', 'screen': [360.72, 465.85], 'volume': 42817.9836367132}]; no error=ok: Opened /agent/repos/solidexpress/build/confirm-r28/walk7/final.sxp; bbox=ok: PASS  bbox        got 281.450×54.590×10.000 min (-24.950,-27.295,-5.000)  want 281.4×54.6×10.0 min (-24.95,-27.30,-5.00) ± 0.2; volume=FAIL: FAIL  volume      got 42810.185  want 38782.000 ± 0.5%

## State-snapshot diff

```
camera.distance 293.4342 -> 196.64
camera.pitch 0.6981 -> 1.5708
camera.position[0] -13.1556 -> 120.1132
camera.position[1] -184.132 -> 26.4052
camera.position[2] 188.6159 -> 196.64
camera.size 450.32 -> 301.7743
camera.target[0] 115.775 -> 120.1132
camera.target[1] 0.0 -> 26.4053
camera.yaw -0.6109 -> 0.0
finish.extrude_distance 6.0 -> 20.0
input.last_accepted_code 55 -> -1
input.memo_n 3 -> 0
scratch.sketch.tool 1 -> 0
status 'Isometric view' -> 'Exported 3MF → /agent/repos/solidexpress/build/confirm-r28/walk7/final-reopen.3mf'
tool.id 1 -> 0
undo.doc 8 -> 0
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png, f017.png, f018.png, f019.png, f020.png
