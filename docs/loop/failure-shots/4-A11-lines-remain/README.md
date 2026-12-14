# Walk 4 A11 — lines-remain

- Walk: **4**
- Row: **A11**
- Source: r21-cascade
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

Perimeter Ø30 tangent to both construction legs.

## Expected

Tangent circle Ø30; construction lines still >=2.

## What happened

confirm-r21: lines remain FAIL (cons=1)

## State-snapshot diff

```
dims list 0->1 [] -> [{"constraint": "e5512984-8333-4988-bbde-92384f6ca0ad", "driving": true, "expr"…
hover.snap len 2->0
hover.uv[0] 37.0 -> 40.4914
hover.uv[1] 47.0 -> 7.3486
input.last_accepted_code 56 -> 4194309
input.memo_n 18 -> 22
scratch.interaction.lmb_depth 0 -> 1
scratch.sketch.selected 2 -> 1
scratch.sketch.tool 6 -> 9
scratch.sketch.undo_n 4 -> 7
selection.sketch len 2->1
selection.sketch[0] 'c942fa51-1d01-407e-88e5-4650851f9388' -> '15177362-8988-44d5-8a95-c7c5c0bcd90d'
sketch_live.constraint_count 4 -> 7
sketch_live.constraints list 4->7 [{"driving": true, "expr": "", "id": "45788461-857f-46a4-b1a3-73f3370c97f4", "r… -> [{"driving": true, "expr": "", "id": "45788461-857f-46a4-b1a3-73f3370c97f4", "r…
sketch_live.entities list 2->3 [{"construction": false, "end": [37.0, 0.0], "id": "c942fa51-1d01-407e-88e5-465… -> [{"construction": false, "end": [37.0, 0.0], "id": "c942fa51-1d01-407e-88e5-465…
sketch_live.entity_count 2 -> 3
sketch_live.snap len 2->0
status 'Construction on' -> 'Dimension updated'
tool.id 6 -> 9
tool.name 'across_flats' -> 'perimeter'
tool.variant 'across_flats' -> 'perimeter'
undo.sketch 4 -> 7
```

## Cause (read)

Cascade of A10 construction-source.

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png
