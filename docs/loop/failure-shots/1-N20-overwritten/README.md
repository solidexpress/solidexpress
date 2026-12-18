# Walk 1 N20 — overwritten

- Walk: **1**
- Row: **N20**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

overwritten=FAIL: 0 -> 0 Saved /agent/repos/solidexpress/game/pre-cut.sxp; finish stays=ok: {'contours': [0, 1], 'fields': [{'id': 'finish:Distance', 'rect': [482.0, 42.0, 182.0, 31.0], 'text': '20.0 mm'}, {'id': 'finish:Radius', 'rect': [137.0, 42.0, 182.0, 31.0], 'text': 'mm'}, {'id': 'finish:Op', 'rect': [517.0, 77.0, 68.0, 31.0], 'text': 'Cut'}, {'id': 'finish:End', 'rect': [137.0, 77.0, 140.0, 31.0], 'text': 'Up To Surface'}]}; sketch undo=ok: Undo: Delete

## State-snapshot diff

```
input.last_accepted_code 4194305 -> 90
input.memo_n 59 -> 64
status 'Saved /agent/repos/solidexpress/game/pre-cut.sxp' -> 'Redo: Delete'
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png
