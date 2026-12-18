# Walk 4 A11 — lines-remain

- Walk: **4**
- Row: **A11**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

Perimeter Ø30 tangent to both construction legs.

## Expected

Tangent circle Ø30; construction lines still >=2.

## What happened

tangent pair=ok: Tangent circle Ø30.0000; diameter 30=ok: ['Ø30']; centre=ok: [{'center': [22.0, 15.0], 'construction': False, 'external': False, 'id': '2a15f0b4-2d96-45b2-b6cd-888a6a78c567', 'params': [22.0000076293945, 14.9999961853027, 14.9999961853027], 'projected_from': '', 'radius': 14.9999961853027, 'type': 'circle'}]; lines remain=FAIL: construction lines

## State-snapshot diff

```
dims list 0->1 [] -> [{"constraint": "d28ab03a-b9b0-4c19-9b9b-466e92071f10", "driving": true, "expr"…
hover.snap len 2->0
hover.uv[0] 37.0 -> 40.4914
hover.uv[1] 47.0 -> 7.3486
input.last_accepted_code 70 -> 4194309
input.memo_n 9 -> 12
scratch.interaction.lmb_depth 0 -> 1
scratch.sketch.selected 2 -> 1
scratch.sketch.tool 6 -> 9
scratch.sketch.undo_n 4 -> 7
selection.sketch len 2->1
selection.sketch[0] 'f2ee40c8-728b-44f1-8dc3-1b69494d7772' -> '2a15f0b4-2d96-45b2-b6cd-888a6a78c567'
sketch_live.constraint_count 4 -> 7
sketch_live.constraints list 4->7 [{"driving": true, "expr": "", "id": "d19a01c5-a9b6-40a7-8f7c-f32522ae2195", "r… -> [{"driving": true, "expr": "", "id": "d19a01c5-a9b6-40a7-8f7c-f32522ae2195", "r…
sketch_live.entities list 2->3 [{"construction": false, "end": [37.0, 0.0], "id": "f2ee40c8-728b-44f1-8dc3-1b6… -> [{"construction": false, "end": [37.0, 0.0], "id": "f2ee40c8-728b-44f1-8dc3-1b6…
sketch_live.entity_count 2 -> 3
sketch_live.snap len 2->0
status 'Construction on' -> 'Dimension updated'
tool.id 6 -> 9
tool.name 'corner' -> 'perimeter'
tool.variant 'corner' -> 'perimeter'
undo.sketch 4 -> 7
```

## Cause (read)

Cascade of A10 construction-source.

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png, f017.png, f018.png, f019.png, f020.png
