# Walk 3 N12 — final

- Walk: **3**
- Row: **N12**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

reopened=ok: Opened /agent/repos/solidexpress/build/confirm-r22/walk3/final.sxp; order=ok: ['sketch 1', 'extrude 2', 'sketch 3', 'extrude 4', 'sketch 5', 'extrude 6', 'fillet 7', 'Shell 1.0000 mm']; bbox=ok: size=(120.0, 120.0, 55.0); no error=ok: Opened /agent/repos/solidexpress/build/confirm-r22/walk3/final.sxp; section off=ok: {'normal': [0.0, -1.0, 0.0], 'on': False, 'plane': 'Top', 'point': [0.0, 0.0, 0.0]}; final=FAIL: 15/29 passed

## State-snapshot diff

```
input.last_accepted_code 55 -> -1
input.memo_n 40 -> 0
selection.bodies len 1->0
selection.body '0c2edfb5-cb30-4f4f-989e-f420f753dd8f' -> ''
status 'Isometric view' -> 'Exported 3MF → /agent/repos/solidexpress/build/confirm-r22/walk3/final-reopen.3mf'
undo.doc 15 -> 0
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png, f017.png, f018.png, f019.png, f020.png
