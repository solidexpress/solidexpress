# Walk 7 A29 — command

- Walk: **7**
- Row: **A29**
- Source: live-rerun
- Verdict: FAIL runner-gap
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

command=FAIL: sketch point is not on screen (no active sketch camera)

## State-snapshot diff

```
camera.distance 293.4342 -> 31.2774
camera.pitch 0.6981 -> 1.5708
camera.position[0] -13.1556 -> 124.343
camera.position[1] -184.132 -> 0.0
camera.position[2] 188.6159 -> 34.2774
camera.size 450.32 -> 48.0
camera.target[0] 115.775 -> 124.343
camera.target[2] 0.0 -> 3.0
camera.yaw -0.6109 -> 0.0
dof '!' -> '—'
features list 5->5 [{"failed": false, "id": "e2e0bbae-db41-4adb-bea4-4c1535993ea3", "name": "sketc… -> [{"failed": false, "id": "e2e0bbae-db41-4adb-bea4-4c1535993ea3", "name": "sketc…
hover.uv[0] 8.0402 -> 200.0
hover.uv[1] -26.2984 -> 10.0
input.last_accepted_code 55 -> 51
input.memo_n 17 -> 58
panels.free[0] 594.0 -> 334.0
panels.free[2] 551.0 -> 811.0
panels.items list 6->5 [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", … -> [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", …
scratch.interaction.pending 10 -> 4
scratch.sketch.c_head_armed True -> False
scratch.sketch.c_pad 1 -> 0
scratch.sketch.c_pad_fid 'e2e0bbae-db41-4adb-bea4-4c1535993ea3' -> ''
scratch.sketch.has_sketch True -> False
scratch.sketch.last_dofs 77 -> -1
scratch.sketch.last_solve_status 'failed' -> ''
scratch.sketch.tool 6 -> 1
status 'Isometric view' -> 'Line — click 2 points (or type a length)'
tool.id 6 -> 1
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png, f017.png, f018.png, f019.png, f020.png
