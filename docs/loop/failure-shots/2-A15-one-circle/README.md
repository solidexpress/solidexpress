# Walk 2 A15 — one-circle

- Walk: **2**
- Row: **A15**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

circle=ok: Circle — centre set, click the rim or type a radius; one circle=FAIL: circles=0

## State-snapshot diff

```
hover.uv[0] 50.0 -> 45.0
hover.uv[1] 61.001 -> 40.0
scratch.interaction.lmb_depth 1 -> 0
scratch.sketch.tool 1 -> 3
scratch.sketch.tool_points 0 -> 1
sketch_live.tool_points len 0->1
status 'Sketch view fit' -> 'Circle — centre set, click the rim or type a radius'
tool.id 1 -> 3
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png
