# Walk 2 A16 — left-edge

- Walk: **2**
- Row: **A16**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

left edge=FAIL: Convert: edge is not on this face; bottom edge=ok: Convert: external line; two externals=FAIL: externals=1; construction=ok: [{'construction': True, 'end': [60.0, 0.0], 'external': True, 'id': '3ccf116a-a735-4409-ac5b-65193636ee8c', 'params': [0.0, 0.0, 60.0, 0.0], 'projected_from': 'b3fba569-6454-4796-a0ec-0cb5def24924', 'start': [0.0, 0.0], 'type': 'line'}]

## State-snapshot diff

```
features list 3->4 [{"failed": false, "id": "c0f9721b-38dd-416b-8408-83b0555bd9c1", "name": "sketc… -> [{"failed": false, "id": "c0f9721b-38dd-416b-8408-83b0555bd9c1", "name": "sketc…
hover.snap len 2->0
hover.uv[0] 45.0 -> 30.0
hover.uv[1] 40.0 -> 0.0
scratch.sketch.editing_fid '' -> '072a8714-75ab-4942-b482-da2ab28015e7'
scratch.sketch.tool 3 -> 10
scratch.sketch.undo_n 1 -> 2
sketch_live.constraint_count 0 -> 1
sketch_live.constraints list 0->1 [] -> [{"driving": true, "expr": "", "id": "e5042252-8a24-4367-b007-8fcb4ffd105e", "r…
sketch_live.editing_fid '' -> '072a8714-75ab-4942-b482-da2ab28015e7'
sketch_live.entities list 1->2 [{"center": [35.0, 40.0], "construction": false, "id": "f7cb8d26-b864-4f98-b4f0… -> [{"center": [35.0, 40.0], "construction": false, "id": "f7cb8d26-b864-4f98-b4f0…
sketch_live.entity_count 1 -> 2
sketch_live.snap len 2->0
sketches list 1->2 [{"constraint_count": 12, "constraints": [{"driving": true, "expr": "", "id": "… -> [{"constraint_count": 12, "constraints": [{"driving": true, "expr": "", "id": "…
status 'Circle r=10.0000 (Ø20.0000)' -> 'Convert: external line'
tool.editing_fid '' -> '072a8714-75ab-4942-b482-da2ab28015e7'
tool.id 3 -> 10
undo.doc 3 -> 6
undo.sketch 1 -> 2
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png
