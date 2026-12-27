# Walk 13 c_sim_vase — command

- Walk: **13**
- Row: **c_sim_vase**
- Source: live-rerun
- Verdict: FAIL runner-gap
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

new=ok: New — empty part, Top plane (XY). View ▸ Timeline to edit features; command=FAIL: control not found: palette:Box

## State-snapshot diff

```
camera.ortho False -> True
camera.pitch 0.6981 -> 1.5708
camera.position[0] -6.5908 -> 0.0
camera.position[1] -9.4126 -> 0.0
camera.position[2] 9.6418 -> 15.0
camera.projection 'perspective' -> 'orthogonal'
camera.size 1.0 -> 23.0198
camera.yaw -0.6109 -> 0.0
input.last_accepted_code 55 -> -1
input.memo_n 1 -> 0
status 'Isometric view' -> 'New — empty part, Top plane (XY). View ▸ Timeline to edit features'
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png
