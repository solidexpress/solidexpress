# Walk 2 A24 — final-60

- Walk: **2**
- Row: **A24**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

edited=ok: ['100', '60']; regen ok=ok: Sketch saved; bbox=ok: size=(100.0, 60.0, 50.0); S0=ok: extrude 2 (96714.6) bbox 100.000×60.000×50.000 want 100×60×50; final 60=FAIL: 11/16 passed; same as A21=ok: A21=96714.6018366025 now=96714.6018366025

## State-snapshot diff

```
bodies list 1->1 [{"id": "930adb73-cfba-4b69-b0b1-2927ee90d6f5", "max": [100.0, 65.0, 50.0], "mi… -> [{"id": "930adb73-cfba-4b69-b0b1-2927ee90d6f5", "max": [100.0, 60.0, 50.0], "mi…
hover.uv[0] 94.9037 -> 95.0279
hover.uv[1] 30.0048 -> 32.4986
input.last_accepted_code 55 -> 4194309
input.memo_n 13 -> 16
sketches list 2->2 [{"constraint_count": 12, "constraints": [{"driving": true, "expr": "", "id": "… -> [{"constraint_count": 12, "constraints": [{"driving": true, "expr": "", "id": "…
status 'Isometric view' -> 'Exported 3MF → /agent/repos/solidexpress/build/confirm-r22/walk2/final-60b.3mf'
undo.doc 13 -> 14
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png, f017.png, f018.png, f019.png, f020.png
