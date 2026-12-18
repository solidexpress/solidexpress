# Walk 4 A10 — construction-source

- Walk: **4**
- Row: **A10**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

Toggle both Right-plane path legs (the 37 mm + 94 mm L at (18.5,0) and
(37,47)) to construction. The Front hexagon is a different sketch and is
edge-on in this view; the failing click is on the L.

## Expected

cons>=2 and solid==0 (both legs construction, no profile line).

## What happened

both construction=FAIL: cons=1; not profile=FAIL: solid=1

## State-snapshot diff

```
hover.snap[1] 94.0 -> 47.0
hover.uv[1] 94.0 -> 47.0
scratch.sketch.selected 0 -> 2
scratch.sketch.tool 1 -> 6
scratch.sketch.tool_points 2 -> 0
scratch.sketch.undo_n 2 -> 4
selection.sketch len 0->2
sketch_live.entities list 2->2 [{"construction": false, "end": [37.0, 0.0], "id": "f2ee40c8-728b-44f1-8dc3-1b6… -> [{"construction": false, "end": [37.0, 0.0], "id": "f2ee40c8-728b-44f1-8dc3-1b6…
sketch_live.snap[1] 94.0 -> 47.0
sketch_live.tool_points len 2->0
status 'Line — click 2 points (or type a length)' -> 'Construction on'
tool.id 1 -> 6
undo.sketch 2 -> 4
```

## Cause (read)

Leftover selection + coincident CL: second Construction toggled both. Esc-clear + profile-prefer pick closed it after r21.

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png
