# Walk 7 A28 — face-selected

- Walk: **7**
- Row: **A28**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

face selected=FAIL: {'face': '', 'status': '', 'record': {}}; is handle top=FAIL: {}; sketch on face=FAIL: No edge near click — click on an edge (a face click fillets the whole face only as the first pick); convert arcs=FAIL: Missed the solid — click a face or edge | Missed the solid — click a face or edge | Fillet: 10 edge(s) — 0.0 mm line, 0.0 mm line, 20.4 mm line, 18.1 mm line, 34.0 mm arc, 34.0 mm arc, 171.0 mm line, 9.9 mm line, 18.4 mm line, 20.0 mm line — click more, Enter to apply, Esc cancel — removed 18.7 mm line | No edge near click — click on an edge (a face click fillets the whole face only as the first pick) | Missed the solid — click a face or edge | Missed the solid — click a face or edge; four entities=FAIL: lines=0 arcs=0

## State-snapshot diff

```
camera.distance 293.4342 -> 31.2774
camera.pitch 0.6981 -> 1.5708
camera.position[0] -13.1556 -> 226.9
camera.position[1] -184.132 -> -14.0
camera.position[2] 188.6159 -> 34.2774
camera.size 450.32 -> 48.0
camera.target[0] 115.775 -> 226.9
camera.target[1] 0.0 -> -14.0
camera.target[2] 0.0 -> 3.0
camera.yaw -0.6109 -> 0.0
input.last_accepted_code 55 -> 51
input.memo_n 15 -> 16
scratch.sketch.tool 1 -> 6
selection.edges len 2->11
status 'Isometric view' -> 'Select — click geometry, or a dimension label to edit it'
tool.id 1 -> 6
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png, f017.png, f018.png, f019.png, f020.png
