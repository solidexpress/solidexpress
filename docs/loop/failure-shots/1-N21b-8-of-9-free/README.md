# Walk 1 N21b — 8-of-9-free

- Walk: **1**
- Row: **N21b**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

8 of 9 free=FAIL: 2/9 only 2 wall samples clear of badges | 0@(885,407):Selected 1 sketch entity | 1@(887,404):Selected 1 sketch entity

## State-snapshot diff

```
hover.snap len 0->2
hover.uv[0] 300.0 -> 214.1972
hover.uv[1] 80.0 -> 0.055
scratch.sketch.selected 0 -> 1
selection.sketch len 0->1
sketch_live.entities list 10->10 [{"construction": false, "end": [221.3233, 7.1811], "id": "a399ef17-430c-44f3-9… -> [{"construction": false, "end": [221.3233, 7.1811], "id": "a399ef17-430c-44f3-9…
sketch_live.snap len 0->2
sketches list 2->2 [{"constraint_count": 12, "constraints": [{"driving": true, "expr": "", "id": "… -> [{"constraint_count": 12, "constraints": [{"driving": true, "expr": "", "id": "…
status 'No sketch entities' -> 'Selected 1 sketch entity'
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png
