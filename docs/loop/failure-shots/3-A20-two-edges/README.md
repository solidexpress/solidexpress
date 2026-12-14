# Walk 3 A20 — two-edges

- Walk: **3**
- Row: **A20**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

armed 1.5=ok: {'status': 'Fillet r=1.50 — 9 edge(s) selected. Edit Radius, Enter to apply', 'radius': '1.5'}; two edges=FAIL: No edge near click — click on an edge (a face click fillets the whole face only as the first pick); applied=FAIL: Fillet 9 edges 1.50 applied — View ▸ Timeline to edit parameters — Fillet no longer armed; one feature=ok: ['fillet 7']; S0=ok: extrude 2 (372522.2) bbox 120.000×120.000×55.000 want 120×120×55; rounded=FAIL: 4/16 passed; saved=ok: /agent/repos/solidexpress/build/confirm-r22/walk3/rounded.sxp Saved /agent/repos/solidexpress/build/confirm-r22/walk3/rounded.sxp

## State-snapshot diff

```
bodies list 1->1 [{"id": "0c2edfb5-cb30-4f4f-989e-f420f753dd8f", "max": [60.0, 60.0, 55.0], "min… -> [{"id": "0c2edfb5-cb30-4f4f-989e-f420f753dd8f", "max": [60.0, 60.0, 55.0], "min…
features list 6->7 [{"failed": false, "id": "f1ccb1e5-11f3-465d-8c8a-033398fa08d9", "name": "sketc… -> [{"failed": false, "id": "f1ccb1e5-11f3-465d-8c8a-033398fa08d9", "name": "sketc…
input.last_accepted_code 55 -> 4194309
input.memo_n 53 -> 61
scratch.interaction.pending 10 -> 0
selection.body '0c2edfb5-cb30-4f4f-989e-f420f753dd8f' -> ''
selection.edges len 9->0
status 'Isometric view' -> 'Saved /agent/repos/solidexpress/build/confirm-r22/walk3/rounded.sxp'
undo.doc 13 -> 14
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png, f017.png, f018.png, f019.png, f020.png
