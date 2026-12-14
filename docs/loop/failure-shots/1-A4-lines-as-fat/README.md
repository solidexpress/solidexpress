# Walk 1 A4 — lines-as-fat

- Walk: **1**
- Row: **A4**
- Source: r20-film
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

Select both shaft lines as thin construction (not fat profile) then delete/undo.

## Expected

Each shaft-line click is Selected 1 sketch entity. Lines stay construction.

## What happened

confirm-r20: click yanked the circle (lines-as-fat skip-yank). Film 008-A4.png.

## State-snapshot diff

```
dims list 3->5 [{"constraint": "be12eb30-b67c-490d-9d83-2a6c96af23bb", "driving": true, "expr"… -> [{"constraint": "be12eb30-b67c-490d-9d83-2a6c96af23bb", "driving": true, "expr"…
finish.contours len 2->3
hover.snap len 0->2
hover.uv[0] 30.0 -> 89.9222
hover.uv[1] 0.0 -> 10.0
input.last_accepted_code 70 -> 90
input.memo_n 23 -> 27
scratch.interaction.lmb_depth 1 -> 0
scratch.sketch.redo_n 0 -> 1
scratch.sketch.selected 2 -> 0
scratch.sketch.tool 9 -> 6
scratch.sketch.undo_n 4 -> 6
selection.sketch len 2->0
sketch_live.constraint_count 5 -> 17
sketch_live.constraints list 5->17 [{"driving": true, "expr": "", "id": "7260fbdb-6193-4d3d-a170-abc62acd0a92", "r… -> [{"driving": true, "expr": "", "id": "7260fbdb-6193-4d3d-a170-abc62acd0a92", "r…
sketch_live.entities list 2->6 [{"center": [0.0, 0.0], "construction": false, "id": "10d0e17a-72a3-4f25-b144-6… -> [{"center": [0.0, 0.0], "construction": false, "id": "10d0e17a-72a3-4f25-b144-6…
sketch_live.entity_count 2 -> 6
sketch_live.snap len 0->2
status 'Sketch view fit' -> 'Undo: Delete'
tool.id 9 -> 6
undo.sketch 4 -> 6
undo.sketch_redo 0 -> 1
```

## Cause (read)

Shaft midpoints sat under the circle; the thin line was not the pick. Closed on confirm-r21.

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png
