# Walk 1 A8r — viewhud-z

- Walk: **1**
- Row: **A8r**
- Source: r20-film
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

Jaw click-2 / click-3 names the long side; labels sit right of the ViewHud rail.

## Expected

Jaw committed; width and angle labels clear of ViewHud (Z).

## What happened

confirm-r20: ViewHud Zebra overlapped the 0° / width labels. Film 022-A8r.png.

## State-snapshot diff

```
dims list 0->2 [] -> [{"constraint": "824a94c6-6658-4868-9090-4fbf9495f2be", "driving": true, "expr"…
dof '—' -> '3'
hover.snap len 0->2
hover.uv[0] 0.0 -> 220.0013
hover.uv[1] 0.0 -> -48.4014
scratch.sketch.angle_datum_n 0 -> 2
scratch.sketch.jaw_armed False -> True
scratch.sketch.last_dofs -1 -> 3
scratch.sketch.last_solve_status '' -> 'success'
scratch.sketch.tool 1 -> 2
scratch.sketch.undo_n 0 -> 1
sketch_live.constraint_count 0 -> 15
sketch_live.constraints list 0->15 [] -> [{"driving": true, "expr": "", "id": "1b21b0c2-7f75-49e0-892e-16e5072ba577", "r…
sketch_live.entities list 0->7 [] -> [{"construction": false, "end": [220.0013, -48.4014], "id": "b71684ea-3ca5-48ae…
sketch_live.entity_count 0 -> 7
sketch_live.snap len 0->2
status 'Sketch on face (plane +Z @ origin 0.0,0.0,10.0)' -> 'Jaw committed — width 96.8028, long side 0.0° — click a label to edit it'
tool.id 1 -> 2
tool.jaw False -> True
tool.name 'center' -> 'center_three_point'
tool.variant 'center' -> 'center_three_point'
undo.sketch 0 -> 1
```

## Cause (read)

ViewHud inset did not keep sketch_fit_canvas_rect off the chrome. Closed on confirm-r21.

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png
