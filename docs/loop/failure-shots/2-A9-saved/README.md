# Walk 2 A9 — saved

- Walk: **2**
- Row: **A9**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

applied=ok: Fillet 4 edges 10.00 applied — View ▸ Timeline to edit parameters — Fillet no longer armed; one feature=ok: ['fillet 3']; four edges=ok: Fillet 4 edges 10.00 applied — View ▸ Timeline to edit parameters — Fillet no longer armed; disarmed=ok: Fillet 4 edges 10.00 applied — View ▸ Timeline to edit parameters — Fillet no longer armed; S0=ok: extrude 2 (295708.0) bbox 100.000×60.000×50.000 want 100×60×50; rounded=ok: 7/7 passed; saved=FAIL: Saved /agent/repos/solidexpress/game/rounded.sxp

## State-snapshot diff

```
bodies list 1->1 [{"id": "1454c607-e3eb-4aca-8627-762f63a98d7c", "max": [100.0, 60.0, 50.0], "mi… -> [{"id": "1454c607-e3eb-4aca-8627-762f63a98d7c", "max": [100.0, 60.0, 50.0], "mi…
features list 2->3 [{"failed": false, "id": "a7236a7e-f49a-479e-a1d3-7e5835120b85", "name": "sketc… -> [{"failed": false, "id": "a7236a7e-f49a-479e-a1d3-7e5835120b85", "name": "sketc…
input.last_accepted_code 55 -> 4194309
input.memo_n 3 -> 4
panels.free[0] 594.0 -> 372.0
panels.free[1] 122.0 -> 48.0
panels.free[2] 551.0 -> 773.0
panels.free[3] 640.0 -> 714.0
panels.items list 6->5 [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", … -> [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", …
scratch.interaction.pending 10 -> 0
selection.body '1454c607-e3eb-4aca-8627-762f63a98d7c' -> ''
selection.edges len 4->0
status 'Isometric view' -> 'Saved /agent/repos/solidexpress/game/rounded.sxp'
undo.doc 2 -> 3
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png
