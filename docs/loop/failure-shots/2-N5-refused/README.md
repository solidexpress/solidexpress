# Walk 2 N5 — refused

- Walk: **2**
- Row: **N5**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

refused=FAIL: Fillet r=30.00 — edit Radius, click edges, Enter | No edges selected — cancelled; timeline unchanged=ok: ['sketch 1', 'revolve 2'] -> ['sketch 1', 'revolve 2']; picks kept=FAIL: ; radius 10=FAIL: 

## State-snapshot diff

```
camera.distance 135.5354 -> 359.3031
camera.pitch 0.6981 -> 0.0
camera.position[0] -9.5522 -> 50.0
camera.position[1] -20.0494 -> -294.3031
camera.position[2] 87.1205 -> 0.0
camera.size 208.0 -> 551.406
camera.yaw -0.6109 -> 0.0
features list 2->1 [{"failed": false, "id": "e8711950-cc23-4605-95c1-b9627aa0611c", "name": "sketc… -> [{"failed": false, "id": "e8711950-cc23-4605-95c1-b9627aa0611c", "name": "sketc…
input.last_accepted_code 55 -> 4194306
input.memo_n 14 -> 25
panels.free[0] 334.0 -> 594.0
panels.free[2] 811.0 -> 551.0
panels.items list 5->6 [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", … -> [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", …
scratch.interaction.pending 10 -> 0
status 'Isometric view' -> 'No view for key 0 — use 1 2 3 4 6 7 8'
undo.doc 2 -> 3
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png
