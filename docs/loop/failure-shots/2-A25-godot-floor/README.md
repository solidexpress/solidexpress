# Walk 2 A25 — godot-floor

- Walk: **2**
- Row: **A25**
- Source: godot-floor
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

Walk 2 headless floor (kernel / godot / lint / unit / registry / errors).

## Expected

Godot clause ok (0 failed suites).

## What happened

godot floor — same 264/8 as confirm-r21. Box part is fine.

## State-snapshot diff

```
godot floor — same 264/8 as confirm-r21. Box part is fine.
```

## Cause (read)

Suite-count, not a viewport miss.

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png
