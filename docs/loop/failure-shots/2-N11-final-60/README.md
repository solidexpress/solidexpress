# Walk 2 N11 — final-60

- Walk: **2**
- Row: **N11**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

undo to 60=ok: size=(100.0, 60.0, 50.0); final 60=FAIL: 11/16 passed; redo to 65=ok: size=(100.0, 65.0, 50.0); one body=ok: [{'aim': [50.0, 2.5, 50.0], 'hidden': False, 'id': '930adb73-cfba-4b69-b0b1-2927ee90d6f5', 'max': [100.0, 65.0, 50.0], 'min': [0.0, 0.0, 0.0], 'name': 'extrude 2', 'screen': [726.04, 383.23], 'volume': 101464.601836603}]

## State-snapshot diff

```
input.last_accepted_code 55 -> 90
input.memo_n 6 -> 11
status 'Isometric view' -> 'Redo'
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png
