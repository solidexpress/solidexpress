# Walk 4 A12 — trim-lines-remain

- Walk: **4**
- Row: **A12**
- Source: r21-cascade
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

Trim the Ø30 to a quarter arc; construction legs stay.

## Expected

One R15 quarter; construction lines still >=2.

## What happened

confirm-r21: lines remain FAIL after trim

## State-snapshot diff

```
dims list 1->0 [{"constraint": "e5512984-8333-4988-bbde-92384f6ca0ad", "driving": true, "expr"… -> []
dof '2' -> '7'
hover.uv[0] 40.4914 -> 7.0
hover.uv[1] 7.3486 -> 15.0
input.last_accepted_code 4194309 -> 4194305
input.memo_n 22 -> 26
scratch.interaction.lmb_depth 1 -> 0
scratch.sketch.last_dofs 2 -> 7
scratch.sketch.selected 1 -> 0
scratch.sketch.tool 9 -> 7
scratch.sketch.undo_n 7 -> 8
selection.sketch len 1->0
sketch_live.constraint_count 7 -> 4
sketch_live.constraints list 7->4 [{"driving": true, "expr": "", "id": "45788461-857f-46a4-b1a3-73f3370c97f4", "r… -> [{"driving": true, "expr": "", "id": "45788461-857f-46a4-b1a3-73f3370c97f4", "r…
sketch_live.entities list 3->3 [{"construction": false, "end": [37.0, 0.0], "id": "c942fa51-1d01-407e-88e5-465… -> [{"construction": false, "end": [37.0, 0.0], "id": "c942fa51-1d01-407e-88e5-465…
status 'Dimension updated' -> 'Trimmed'
tool.id 9 -> 7
undo.sketch 7 -> 8
```

## Cause (read)

Cascade of A10 construction-source.

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png
