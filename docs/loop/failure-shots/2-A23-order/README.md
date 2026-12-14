# Walk 2 A23 — order

- Walk: **2**
- Row: **A23**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

edited=ok: ['100', '65']; regen ok=ok: Sketch saved; no soft-skip=ok: none; order=FAIL: ['sketch 1', 'extrude 2', 'Shell 5.0000 mm', 'sketch 4', 'extrude 5']; bbox=ok: size=(100.0, 65.0, 50.0); S0=ok: extrude 2 (101464.6) bbox 100.000×65.000×50.000 want 100×65×50; final 65=FAIL: 11/16 passed

## State-snapshot diff

```
bodies list 1->1 [{"id": "930adb73-cfba-4b69-b0b1-2927ee90d6f5", "max": [100.0, 60.0, 50.0], "mi… -> [{"id": "930adb73-cfba-4b69-b0b1-2927ee90d6f5", "max": [100.0, 65.0, 50.0], "mi…
dims list 2->0 [{"constraint": "a6b68884-a2a1-4e0a-bcca-21078257c062", "driving": true, "expr"… -> []
hover.uv[0] 30.0 -> 94.9037
hover.uv[1] 0.0 -> 30.0048
input.last_accepted_code 55 -> 4194309
input.memo_n 1 -> 4
scratch.sketch.active True -> False
scratch.sketch.editing_fid 'c0f9721b-38dd-416b-8408-83b0555bd9c1' -> ''
scratch.sketch.has_sketch True -> False
scratch.sketch.intersection_n 4 -> 0
scratch.sketch.last_dofs 0 -> -1
scratch.sketch.last_solve_status 'success' -> ''
scratch.sketch.tool 1 -> 0
sketch_live.active True -> False
sketch_live.constraint_count - 12
sketch_live.constraints - [{"driving": true, "expr": "", "id": "b558c799-2068-419a-a72f-f815d1854ea9", "r…
sketch_live.editing_fid - "c0f9721b-38dd-416b-8408-83b0555bd9c1"
sketch_live.entities - [{"construction": false, "end": [100.0, 0.0], "id": "532e61da-f380-4619-a7ce-08…
sketch_live.entity_count - 5
sketch_live.intersection_n - 4
sketch_live.snap - []
sketch_live.tool_points - []
sketches list 2->2 [{"constraint_count": 12, "constraints": [{"driving": true, "expr": "", "id": "… -> [{"constraint_count": 12, "constraints": [{"driving": true, "expr": "", "id": "…
status 'Timeline hidden' -> 'Exported 3MF → /agent/repos/solidexpress/build/confirm-r22/walk2/final-65.3mf'
tool.active True -> False
tool.editing_fid 'c0f9721b-38dd-416b-8408-83b0555bd9c1' -> ''
tool.id 1 -> 0
undo.doc 12 -> 13
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png, f017.png, f018.png, f019.png, f020.png
