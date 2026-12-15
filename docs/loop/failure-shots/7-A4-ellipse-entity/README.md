# Walk 7 A4 — ellipse-entity

- Walk: **7**
- Row: **A4**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

three click=ok: Ellipse — click the centre, then major, then minor; ellipse entity=FAIL: ['line']; centre origin=FAIL: (99.0, 99.0)

## State-snapshot diff

```
camera.distance 113.1013 -> 74.9713
camera.position[0] 19.783 -> 11.81
camera.position[1] 0.5424 -> 4.0142
camera.position[2] 113.1013 -> 74.9713
camera.size 173.5714 -> 115.0549
camera.target[0] 19.783 -> 11.81
camera.target[1] 0.5424 -> 4.0142
hover.snap len 2->0
hover.uv[0] 80.0 -> 23.9076
hover.uv[1] 0.0 -> 7.3093
scratch.sketch.tool 15 -> 16
scratch.sketch.tool_points 0 -> 2
sketch_live.snap len 2->0
sketch_live.tool_points len 0->2
status 'Centerline added — construction, not part of the profile' -> 'Ellipse — click the centre, then major, then minor'
tool.id 15 -> 16
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png
