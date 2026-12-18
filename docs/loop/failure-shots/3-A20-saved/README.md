# Walk 3 A20 — saved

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

armed 1.5=ok: {'status': 'Fillet r=1.50 — edit Radius, click edges, Enter', 'radius': '1.5'}; two edges=ok: Fillet: 2 edge(s) — 219.9 mm arc, 188.5 mm arc — click more, Enter to apply, Esc cancel; applied=ok: Fillet 2 edges 1.50 applied — View ▸ Timeline to edit parameters — Fillet no longer armed; one feature=ok: ['fillet 8']; S0=ok: extrude 2 (370587.4) bbox 120.000×120.000×55.000 want 120×120×55; rounded=ok: 16/16 passed; saved=FAIL: build/confirm-r30/walk3/rounded.sxp Saved /agent/repos/solidexpress/game/rounded.sxp

## State-snapshot diff

```
bodies list 1->1 [{"id": "ea781646-24f3-4b64-a05f-3fa7d513e026", "max": [60.0, 60.0, 55.0], "min… -> [{"id": "ea781646-24f3-4b64-a05f-3fa7d513e026", "max": [60.0, 60.0, 55.0], "min…
camera.distance 125.1096 -> 253.6645
camera.pitch 0.6981 -> 1.5708
camera.position[0] -54.9713 -> 0.0
camera.position[1] -78.5072 -> 0.0
camera.position[2] 107.9189 -> 281.1645
camera.size 192.0 -> 389.2872
camera.yaw -0.6109 -> 0.0
features list 7->8 [{"failed": false, "id": "d970aec8-f5ce-4906-a493-6d86d91bf5a0", "name": "sketc… -> [{"failed": false, "id": "d970aec8-f5ce-4906-a493-6d86d91bf5a0", "name": "sketc…
input.last_accepted_code 55 -> 4194309
input.memo_n 33 -> 41
status 'Isometric view' -> 'Saved /agent/repos/solidexpress/game/rounded.sxp'
undo.doc 14 -> 15
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png, f017.png, f018.png, f019.png, f020.png
