# Walk 1 A9 — zebra-z

- Walk: **1**
- Row: **A9**
- Source: r20-film
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

Pivot Ø10 + head Ø45, line, Power Trim the jaw, cut-up-to.

## Expected

Trimmed open jaw; no yellow infer hint; Cut / Up To armed.

## What happened

confirm-r20: ViewHud Zebra sat on the trim stroke. Film 029-A9.png.

## State-snapshot diff

```
dims list 2->4 [{"constraint": "bf08f7a7-de40-4cd3-a031-2bf60b7e0102", "driving": true, "expr"… -> [{"constraint": "70e68802-0d97-4e75-b947-2aeabfa265ff", "driving": true, "expr"…
dof '3' -> '2'
finish.contours len 0->2
hover.uv[0] 201.3634 -> 250.0
hover.uv[1] -12.7761 -> 10.0
input.last_accepted_code 90 -> 4194309
input.memo_n 20 -> 28
scratch.sketch.last_dofs 3 -> 2
scratch.sketch.tool 1 -> 7
scratch.sketch.undo_n 0 -> 4
sketch_live.constraint_count 15 -> 22
sketch_live.constraints list 15->22 [{"driving": true, "expr": "", "id": "214b6e18-3127-4235-a8d8-99af5c71953d", "r… -> [{"driving": true, "expr": "", "id": "1e414087-dd26-4e09-864a-8f1ad4bce402", "r…
sketch_live.entities list 7->10 [{"construction": false, "end": [220.039, 5.8969], "id": "e9aa3426-b867-4377-b8… -> [{"construction": false, "end": [221.3233, 7.1811], "id": "e9aa3426-b867-4377-b…
sketch_live.entity_count 7 -> 10
sketches list 2->2 [{"constraint_count": 12, "constraints": [{"driving": true, "expr": "", "id": "… -> [{"constraint_count": 12, "constraints": [{"driving": true, "expr": "", "id": "…
status 'Editing sketch' -> 'Jaw is already open — nothing left to trim here'
tool.id 1 -> 7
tool.name 'center_three_point' -> 'center'
tool.variant 'center_three_point' -> 'center'
undo.sketch 0 -> 4
```

## Cause (read)

Same ViewHud inset as A8r. Closed on confirm-r21 (Trimmed open jaw).

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png
