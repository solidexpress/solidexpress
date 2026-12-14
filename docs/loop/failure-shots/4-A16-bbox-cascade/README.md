# Walk 4 A16 — bbox-cascade

- Walk: **4**
- Row: **A16**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

Export the swept hex-key and check bbox.

## Expected

bbox 7.650×98.417×41.417 class.

## What happened

exported=ok: final.3mf; bbox=FAIL: PASS  bbox        got 7.650×98.417×41.417 min (-3.825000,-4.416730,0.000000)  want 7.650×98.417×41.417 min (-3.825000,-4.416730,0.000000) ± 0.2

## State-snapshot diff

```
status 'Sweep solid created along path' -> 'Exported 3MF → /tmp/sx-r21-w4/final.3mf'
```

## Cause (read)

Cascade of A10 construction-source.

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png
