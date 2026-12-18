# Walk 5 A23 — final

- Walk: **5**
- Row: **A23**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

exported=ok: final.3mf; final=FAIL: 9/10 passed; bbox=ok: PASS  bbox        got 225.000×224.930×520.000 min (-112.500,-112.465,-260.000)  want 225.000×225.000×520.000 min (-112.500,-112.500,-260.000) ± 0.2; volume=ok: PASS  volume      got 2715755.573  want 2704332.648 ± 0.5%; watertight=ok: PASS  watertight  got open 0 nonmanifold 0 components 1  want closed, one component

## State-snapshot diff

```
status 'Isometric view' -> 'Exported 3MF → /agent/repos/solidexpress/build/confirm-r27/walk5/final.3mf'
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png
