# Walk 3 L7 — cap-colour

- Walk: **3**
- Row: **L7**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

cap colour=FAIL: got=[29, 32, 41] want=(158, 168, 184); removed is background=FAIL: removed=[29, 32, 41] cap=[29, 32, 41]; outline inside=ok: [711.3, 585.14]; [767.7, 298.86]; [579.55, 420.2]; [899.45, 456.46]

## State-snapshot diff

```
camera.distance 125.1096 -> 272.336
camera.position[0] -54.9713 -> -154.1514
camera.position[1] -78.5072 -> -129.524
camera.position[2] 107.9189 -> 219.3627
camera.size 192.0 -> 417.9415
camera.target[0] 0.0 -> -34.491
camera.target[1] 0.0 -> 41.3687
camera.target[2] 27.5 -> 44.3085
input.last_accepted_code 55 -> 70
input.memo_n 1 -> 3
status 'Isometric view' -> 'Framed selection'
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png, f017.png, f018.png, f019.png, f020.png
