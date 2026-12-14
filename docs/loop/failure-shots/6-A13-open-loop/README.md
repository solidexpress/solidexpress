# Walk 6 A13 — open-loop

- Walk: **6**
- Row: **A13**
- Source: r20-film
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

Clip the rim for revolve, then Blind 360 revolve of the candlestick profile.

## Expected

One body; revolve 3/3; no open-loop refusal.

## What happened

confirm-r20: profile has an open loop (bodies=0). Film 017-A13.png.

## State-snapshot diff

```
bodies list 0->1 [] -> [{"id": "e9df8a04-7018-4073-bba3-aa34e659b29c", "max": [111.9988, 220.0, 111.99…
dims list 11->0 [{"constraint": "983d765d-05b2-46b1-831a-fe534b5e1275", "driving": true, "expr"… -> []
dof '10' -> '9'
features list 0->2 [] -> [{"failed": false, "id": "af2eb93f-48de-47ff-8860-10e92eb133f8", "name": "sketc…
hover.snap len 2->0
hover.uv[0] 0.0 -> 1.1429
hover.uv[1] 307.955 -> 110.0
input.last_accepted_code 4194305 -> 70
input.memo_n 53 -> 59
scratch.interaction.lmb_depth 1 -> 0
scratch.sketch.active True -> False
scratch.sketch.last_dofs 10 -> 9
scratch.sketch.selected 2 -> 0
scratch.sketch.undo_n 29 -> 32
selection.bodies len 0->1
selection.body '' -> 'e9df8a04-7018-4073-bba3-aa34e659b29c'
selection.sketch len 2->0
sketch_live.active True -> False
sketch_live.constraint_count - 29
sketch_live.constraints - [{"driving": true, "expr": "", "id": "8dd531a6-ce04-4d42-9fa5-4633790741cc", "r…
sketch_live.editing_fid - ""
sketch_live.entities - [{"construction": false, "end": [0.0, 220.0], "id": "d3ba56e4-6723-40c9-8db1-36…
sketch_live.entity_count - 10
sketch_live.intersection_n - 0
sketch_live.snap - [0.0, 307.955]
sketch_live.tool_points - []
sketches list 0->1 [] -> [{"constraint_count": 29, "constraints": [{"driving": true, "expr": "", "id": "…
status 'Select — click geometry, or a dimension label to edit it' -> 'Region 1 — New Blind'
tool.active True -> False
undo.doc 0 -> 2
undo.sketch 29 -> 32
```

## Cause (read)

Leftover duplicate stem after join_rim_ends. Dropped on confirm-r21 (bbox 223.993, 3/3).

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png
