# Walk 1 A9c — saved

- Walk: **1**
- Row: **A9c**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

saved=FAIL: Saved /agent/repos/solidexpress/game/pre-cut.sxp; finish kept=ok: {'contours': [0, 1], 'fields': [{'id': 'finish:Distance', 'rect': [482.0, 42.0, 182.0, 31.0], 'text': '20.0 mm'}, {'id': 'finish:Radius', 'rect': [137.0, 42.0, 182.0, 31.0], 'text': 'mm'}, {'id': 'finish:Op', 'rect': [517.0, 77.0, 68.0, 31.0], 'text': 'Cut'}, {'id': 'finish:End', 'rect': [137.0, 77.0, 140.0, 31.0], 'text': 'Up To Surface'}]}

## State-snapshot diff

```
hover.snap len 2->0
panels.free[1] 143.0 -> 178.0
panels.free[3] 619.0 -> 584.0
scratch.sketch.intersection_n 0 -> 4
sketch_live.intersection_n 0 -> 4
sketch_live.snap len 2->0
status 'Deleted 1' -> 'Saved /agent/repos/solidexpress/game/pre-cut.sxp'
undo.doc 3 -> 4
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png
