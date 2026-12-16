# Walk 7 A13 — second-hex

- Walk: **7**
- Row: **A13**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

second hex=FAIL: 8 -> 8; af 25=FAIL: ['17.01°', '50', '69.849', '20.003', '90°', '15', '60°']; rotated 30=FAIL: added=0

## State-snapshot diff

```
camera.distance 267.1321 -> 57.8418
camera.position[0] 107.7376 -> 227.389
camera.position[1] 38.8711 -> 7.7671
camera.position[2] 267.1321 -> 57.8418
camera.size 409.9554 -> 88.7671
camera.target[0] 107.7376 -> 227.389
camera.target[1] 38.8711 -> 7.7671
hover.uv[0] 294.2825 -> 227.5
hover.uv[1] 34.3051 -> 0.0
input.last_accepted_code 4194309 -> 4194325
input.memo_n 61 -> 62
scratch.interaction.lmb_depth 1 -> 0
status 'Dimension rejected — constraints could not be satisfied' -> 'Conflicts with Horizontal, Fix, Coincident, Angle, Parallel, Distance, Point On Line, Symmetric (mirror), Radius, and Equal'
tool.name 'across_flats' -> 'vertex'
tool.variant 'across_flats' -> 'vertex'
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png, f017.png, f018.png, f019.png, f020.png
