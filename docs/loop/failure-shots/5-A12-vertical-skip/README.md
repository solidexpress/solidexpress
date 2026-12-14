# Walk 5 A12 — vertical-skip

- Walk: **5**
- Row: **A12**
- Source: r20-film
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

Ø10 on +Y, dim Ø10 and 94, Vertical the two centres.

## Expected

Vertical: success; seed on +Y.

## What happened

confirm-r20: Vertical skipped (yank / two-circle offer). Film 015-A12.png.

## State-snapshot diff

```
dims list 1->3 [{"constraint": "38989519-622d-4d8c-b10c-2ba66c58a437", "driving": true, "expr"… -> [{"constraint": "38989519-622d-4d8c-b10c-2ba66c58a437", "driving": true, "expr"…
hover.snap len 0->2
hover.uv[0] 56.8905 -> 0.0
hover.uv[1] -68.999 -> 99.0
input.last_accepted_code 4194309 -> 4194325
input.memo_n 47 -> 57
scratch.interaction.lmb_depth 1 -> 0
scratch.sketch.selected 1 -> 2
scratch.sketch.tool 9 -> 6
scratch.sketch.undo_n 3 -> 8
selection.sketch len 1->2
sketch_live.constraint_count 2 -> 5
sketch_live.constraints list 2->5 [{"driving": true, "expr": "", "id": "962ef2d7-e344-4c3b-b42f-8a9675406bdc", "r… -> [{"driving": true, "expr": "", "id": "962ef2d7-e344-4c3b-b42f-8a9675406bdc", "r…
sketch_live.entities list 1->2 [{"center": [0.0, 0.0], "construction": false, "id": "f183cf44-c5e9-4487-a408-5… -> [{"center": [0.0, 0.0], "construction": false, "id": "f183cf44-c5e9-4487-a408-5…
sketch_live.entity_count 1 -> 2
sketch_live.snap len 0->2
status 'Dimension updated' -> 'Vertical: success'
tool.id 9 -> 6
undo.sketch 3 -> 8
```

## Cause (read)

Ø10 was too small at 1280 fit; Vertical offered the two circles instead of the centres. Closed on confirm-r21.

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png
