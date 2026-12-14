# Walk 3 A22 — order

- Walk: **3**
- Row: **A22**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

panel=ok: strip:shell; thickness 1=ok: shown='1'; status=ok: Shell 1.0000 mm applied; order=FAIL: ['sketch 1', 'extrude 2', 'sketch 3', 'extrude 4', 'sketch 5', 'extrude 6', 'fillet 7', 'Shell 1.0000 mm']; bbox=ok: size=(120.0, 120.0, 55.0); S0=ok: extrude 2 (40704.2) bbox 120.000×120.000×55.000 want 120×120×55; final=FAIL: 15/29 passed

## State-snapshot diff

```
bodies list 1->1 [{"id": "0c2edfb5-cb30-4f4f-989e-f420f753dd8f", "max": [60.0, 60.0, 55.0], "min… -> [{"id": "0c2edfb5-cb30-4f4f-989e-f420f753dd8f", "max": [60.0, 60.0, 55.0], "min…
features list 7->8 [{"failed": false, "id": "f1ccb1e5-11f3-465d-8c8a-033398fa08d9", "name": "sketc… -> [{"failed": false, "id": "f1ccb1e5-11f3-465d-8c8a-033398fa08d9", "name": "sketc…
input.last_accepted_code 55 -> 4194309
input.memo_n 13 -> 17
selection.body '0c2edfb5-cb30-4f4f-989e-f420f753dd8f' -> ''
selection.face '2624939e-4ab0-48b8-b418-63ceb6564470' -> ''
selection.faces len 1->0
status 'Isometric view' -> 'Exported 3MF → /agent/repos/solidexpress/build/confirm-r22/walk3/final.3mf'
undo.doc 14 -> 15
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png, f017.png, f018.png, f019.png, f020.png
