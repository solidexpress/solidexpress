# Walk 7 N4 — volume

- Walk: **7**
- Row: **N4**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

reopened=ok: Opened /agent/repos/solidexpress/build/confirm-r24/walk7/final.sxp; one body=ok: [{'aim': [127.911, -7.767, 3.0], 'hidden': False, 'id': '354bfc8e-edef-4a8a-a15d-7cf4514448db', 'max': [256.5, 27.295, 5.0], 'min': [-24.95, -27.295, -5.0], 'name': 'extrude 2', 'screen': [666.69, 424.88], 'volume': 38005.2492746016}]; no error=ok: Opened /agent/repos/solidexpress/build/confirm-r24/walk7/final.sxp; bbox=ok: PASS  bbox        got 281.450×54.590×10.000 min (-24.950,-27.295,-5.000)  want 281.4×54.6×10.0 min (-24.95,-27.30,-5.00) ± 0.2; volume=FAIL: FAIL  volume      got 37988.846  want 38782.000 ± 0.5%

## State-snapshot diff

```
finish.extrude_distance 1.0 -> 20.0
input.last_accepted_code 55 -> -1
input.memo_n 53 -> 0
scratch.sketch.has_sketch True -> False
scratch.sketch.intersection_n 37 -> 0
scratch.sketch.last_dofs 4 -> -1
scratch.sketch.last_solve_status 'success' -> ''
scratch.sketch.tool 1 -> 0
scratch.sketch.undo_n 4 -> 0
status 'Isometric view' -> 'Exported 3MF → /agent/repos/solidexpress/build/confirm-r24/walk7/final-reopen.3mf'
tool.id 1 -> 0
undo.doc 26 -> 0
undo.sketch 4 -> 0
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png, f017.png, f018.png, f019.png, f020.png
