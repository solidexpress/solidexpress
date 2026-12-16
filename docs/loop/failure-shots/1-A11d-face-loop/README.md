# Walk 1 A11d — face-loop

- Walk: **1**
- Row: **A11d**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

released=ok: Top view; face loop=FAIL: Fillet: 3 edge(s) — 10.0 mm vertical, 10.0 mm vertical, 20.2 mm line — click more, Enter to apply, Esc cancel; top fillet=FAIL: Fillet 3 edges 1.00 applied — View ▸ Timeline to edit parameters — Fillet no longer armed; bottom fillet=ok: Fillet 11 edges 1.00 applied — View ▸ Timeline to edit parameters — Fillet no longer armed

## State-snapshot diff

```
bodies list 1->1 [{"id": "67c2d7e7-1b31-47ac-98be-c08c63d7723e", "max": [222.5, 22.5, 10.0], "mi… -> [{"id": "67c2d7e7-1b31-47ac-98be-c08c63d7723e", "max": [222.5, 22.5, 10.0], "mi…
camera.distance 242.3999 -> 31.2774
camera.pitch 0.6981 -> -1.5708
camera.position[0] -0.2569 -> 50.0
camera.position[1] -152.1076 -> 0.0
camera.position[2] 160.8117 -> -31.2774
camera.size 372.0 -> 48.0
camera.target[0] 106.25 -> 50.0
camera.target[2] 5.0 -> 0.0
camera.yaw -0.6109 -> 0.0
features list 6->8 [{"failed": false, "id": "4f393d09-d373-4b6e-9149-a7009ee06ea7", "name": "sketc… -> [{"failed": false, "id": "4f393d09-d373-4b6e-9149-a7009ee06ea7", "name": "sketc…
input.last_accepted_code 55 -> 4194309
input.memo_n 9 -> 21
panels.free[0] 594.0 -> 372.0
panels.free[1] 122.0 -> 48.0
panels.free[2] 551.0 -> 773.0
panels.free[3] 640.0 -> 714.0
panels.items list 6->5 [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", … -> [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", …
scratch.interaction.pending 10 -> 0
selection.body '67c2d7e7-1b31-47ac-98be-c08c63d7723e' -> ''
selection.edges len 2->0
status 'Isometric view' -> 'Fillet 11 edges 1.00 applied — View ▸ Timeline to edit parameters — Fillet no longer armed'
undo.doc 9 -> 11
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png, f017.png, f018.png, f019.png, f020.png
