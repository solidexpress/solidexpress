# Walk 4 A12 — trim-lines-remain

- Walk: **4**
- Row: **A12**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

Trim the Ø30 to a quarter arc; construction legs stay.

## Expected

One R15 quarter; construction lines still >=2.

## What happened

one arc=ok: arcs=1 circles=0; radius 15=ok: [{'center': [22.0, 15.0], 'construction': False, 'end': [37.0, 15.0], 'end_angle': 6.28318530717959, 'external': False, 'id': '34e9e4dd-b612-4ed4-806b-1bbbb285992e', 'params': [22.0000076293945, 15.0, 15.0, 4.71238898038469, 6.28318530717959, 22.0000076293945, 0.0, 37.0000076293945, 15.0], 'projected_from': '', 'radius': 15.0, 'start': [22.0, 0.0], 'start_angle': 4.71238898038469, 'type': 'arc'}]; quarter=ok: span=90.0000000000002; endpoints=ok: [{'center': [22.0, 15.0], 'construction': False, 'end': [37.0, 15.0], 'end_angle': 6.28318530717959, 'external': False, 'id': '34e9e4dd-b612-4ed4-806b-1bbbb285992e', 'params': [22.0000076293945, 15.0, 15.0, 4.71238898038469, 6.28318530717959, 22.0000076293945, 0.0, 37.0000076293945, 15.0], 'projected_from': '', 'radius': 15.0, 'start': [22.0, 0.0], 'start_angle': 4.71238898038469, 'type': 'arc'}]; lines remain=FAIL: construction

## State-snapshot diff

```
dims list 1->0 [{"constraint": "d28ab03a-b9b0-4c19-9b9b-466e92071f10", "driving": true, "expr"… -> []
dof '2' -> '7'
hover.uv[0] 40.4914 -> 7.0
hover.uv[1] 7.3486 -> 15.0
scratch.interaction.lmb_depth 1 -> 0
scratch.sketch.last_dofs 2 -> 7
scratch.sketch.selected 1 -> 0
scratch.sketch.tool 9 -> 7
scratch.sketch.undo_n 7 -> 8
selection.sketch len 1->0
sketch_live.constraint_count 7 -> 4
sketch_live.constraints list 7->4 [{"driving": true, "expr": "", "id": "d19a01c5-a9b6-40a7-8f7c-f32522ae2195", "r… -> [{"driving": true, "expr": "", "id": "d19a01c5-a9b6-40a7-8f7c-f32522ae2195", "r…
sketch_live.entities list 3->3 [{"construction": false, "end": [37.0, 0.0], "id": "f2ee40c8-728b-44f1-8dc3-1b6… -> [{"construction": false, "end": [37.0, 0.0], "id": "f2ee40c8-728b-44f1-8dc3-1b6…
status 'Dimension updated' -> 'Trimmed'
tool.id 9 -> 7
undo.sketch 7 -> 8
```

## Cause (read)

Cascade of A10 construction-source.

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png
