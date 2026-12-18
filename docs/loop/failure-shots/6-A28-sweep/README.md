# Walk 6 A28 — sweep

- Walk: **6**
- Row: **A28**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

exported=ok: sweep.3mf; sweep=FAIL: 2/4 passed; bbox=FAIL: FAIL  bbox        got 197.101×116.307×35.000 min (0.002,0.004,-17.500)  want 304.100×220.000×224.000 min (-112.000,0.000,-112.000) ± 0.2; handle plus x=ok: xmax=197.112

## State-snapshot diff

```
status 'Isometric view' -> 'Exported 3MF → /agent/repos/solidexpress/build/confirm-r27/walk6/sweep.3mf'
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png
