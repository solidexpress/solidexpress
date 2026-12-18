# Walk 6 N5 — bbox

- Walk: **6**
- Row: **N5**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

reopened=ok: Opened /agent/repos/solidexpress/build/confirm-r27/walk6/final.sxp; one body=ok: [{'aim': [30.002, 5.0, -17.5], 'hidden': False, 'id': '83163131-0509-4584-aac9-eefe425ecc56', 'max': [197.112, 116.329, 17.5], 'min': [0.002, 0.0, -17.5], 'name': 'sweep 5', 'screen': [382.71, 593.15], 'volume': 87618.3247739849}]; no error=ok: Opened /agent/repos/solidexpress/build/confirm-r27/walk6/final.sxp; bbox=FAIL: FAIL  bbox        got 197.101×116.307×35.000 min (0.002,0.004,-17.500)  want 304.100×220.000×224.000 min (-112.000,0.000,-112.000) ± 0.2; volume=FAIL: FAIL  volume      got 86969.507  want 1730343.000 ± 0.5%

## State-snapshot diff

```
camera.distance 205.503 -> 145.3686
camera.pitch 0.6981 -> 1.5708
camera.position[0] 8.262 -> 101.751
camera.position[1] -70.79 -> 58.8617
camera.position[2] 132.0948 -> 145.3687
camera.size 315.376 -> 223.0905
camera.target[0] 98.557 -> 101.751
camera.target[1] 58.1645 -> 58.8617
camera.target[2] 0.0 -> 0.0001
camera.yaw -0.6109 -> 0.0
finish.extrude_distance 25.0 -> 20.0
input.last_accepted_code 55 -> -1
input.memo_n 33 -> 0
scratch.path_fid '7f6642fe-b9b9-4ff8-af73-00ef4c9d4b29' -> ''
status 'Isometric view' -> 'Exported 3MF → /agent/repos/solidexpress/build/confirm-r27/walk6/final-reopen.3mf'
ui.path_fid '7f6642fe-b9b9-4ff8-af73-00ef4c9d4b29' -> ''
undo.doc 6 -> 0
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png, f017.png
