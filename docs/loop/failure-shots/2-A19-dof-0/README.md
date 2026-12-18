# Walk 2 A19 — dof-0

- Walk: **2**
- Row: **A19**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

label 40=ok: ['Ø10', '40']; centre z 40=ok: world=[100.0, 35.03, 40.0]; dof 0=FAIL: dof='1'

## State-snapshot diff

```
dims list 2->2 [{"constraint": "686f1674-e3c9-4071-964d-75e2e74beadd", "driving": true, "expr"… -> [{"constraint": "686f1674-e3c9-4071-964d-75e2e74beadd", "driving": true, "expr"…
hover.uv[0] 60.5266 -> 30.0
hover.uv[1] 22.1067 -> 0.0
input.memo_n 17 -> 20
scratch.sketch.selected 2 -> 1
scratch.sketch.smart_dim_pending 0 -> 2
scratch.sketch.undo_n 6 -> 7
selection.sketch len 2->1
sketch_live.constraints list 3->3 [{"driving": true, "expr": "", "id": "e5042252-8a24-4367-b007-8fcb4ffd105e", "r… -> [{"driving": true, "expr": "", "id": "e5042252-8a24-4367-b007-8fcb4ffd105e", "r…
sketch_live.entities list 2->2 [{"center": [35.0119, 25.0], "construction": false, "id": "f7cb8d26-b864-4f98-b… -> [{"center": [35.0268, 40.0], "construction": false, "id": "f7cb8d26-b864-4f98-b…
sketches list 2->2 [{"constraint_count": 12, "constraints": [{"driving": true, "expr": "", "id": "… -> [{"constraint_count": 12, "constraints": [{"driving": true, "expr": "", "id": "…
undo.doc 9 -> 10
undo.sketch 6 -> 7
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png
