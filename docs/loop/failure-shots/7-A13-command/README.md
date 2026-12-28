# Walk 7 A13 — command

- Walk: **7**
- Row: **A13**
- Source: live-rerun
- Verdict: FAIL runner-gap
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

command=FAIL: connection lost after the command was sent; it was not retried

## State-snapshot diff

```
bodies - []
camera - {"distance": 267.1321, "ortho": true, "pitch": 1.5708, "position": [107.7376, 3…
diagnostics + {"ids": ["01240eb3-4578-4cf0-9862-1fb877266785", "0134e175-2d8f-4176-a06c-5902e…
dims - [{"constraint": "f958bccd-e407-4737-950d-23ec878253ca", "driving": true, "expr"…
dof - "!"
edit_component - {"instance": "", "on": false, "pending": false, "source": ""}
failure_log + [{"code": "inconsistent", "command": "sketch.solve", "ids": ["3d034bf8-3c6e-49c…
features - []
finish - {"contours": [0, 1], "extrude_distance": 20.0, "sweep_armed": false}
hidden_bodies - []
hover - {"length_override": -1.0, "snap": [], "uv": [294.2825, 34.2801]}
infer - {"text": "", "visible": false}
input - {"last_accepted_code": 4194309, "memo_n": 61}
instances - []
kind - "part"
mates - []
panels - {"free": [137.0, 143.0, 1008.0, 619.0], "items": [{"name": "TopChrome", "rect":…
scratch - {"interaction": {"drag_mode": 0, "lmb_depth": 1, "pending": 0, "place_kind": ""…
selection - {"bodies": [], "body": "", "constraint": "", "edges": [], "face": "", "faces": …
sketch_live - {"active": true, "constraint_count": 41, "constraints": [{"driving": true, "exp…
sketches - []
status - "Dimension rejected \u2014 constraints could not be satisfied"
tool - {"active": true, "editing_fid": "", "id": 9, "jaw": false, "name": "across_flat…
ui - {"infer_constraints": true, "path_fid": "", "placing": false, "preview_typed": …
undo - {"doc": 0, "doc_redo": 0, "sketch": 22, "sketch_redo": 0}
units - "mmgs"
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png
