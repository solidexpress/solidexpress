# Walk 5 A18 — mirror

- Walk: **5**
- Row: **A18**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

exported=ok: mirror.3mf; mirror=FAIL: 7/8 passed; solid half=ok: PASS  solidHalf   got True  want inside (0,0,-125); bbox=ok: PASS  bbox        got 225.000×224.930×520.000 min (-112.500,-112.465,-260.000)  want 225.000×225.000×520.000 min (-112.500,-112.500,-260.000) ± 0.2

## State-snapshot diff

```
status 'Isometric view' -> 'Exported 3MF → /agent/repos/solidexpress/build/confirm-r27/walk5/mirror.3mf'
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png
