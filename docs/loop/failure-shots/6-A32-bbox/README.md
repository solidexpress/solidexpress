# Walk 6 A32 — bbox

- Walk: **6**
- Row: **A32**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

exported=ok: final.3mf; bbox=FAIL: FAIL  bbox        got 197.101×116.307×35.000 min (0.002,0.004,-17.500)  want 304.100×220.000×224.000 min (-112.000,0.000,-112.000) ± 0.2

## State-snapshot diff

```
status 'Isometric view' -> 'Exported 3MF → /agent/repos/solidexpress/build/confirm-r27/walk6/final.3mf'
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png
