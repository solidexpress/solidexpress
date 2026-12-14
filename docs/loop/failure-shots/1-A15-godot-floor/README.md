# Walk 1 A15 — godot-floor

- Walk: **1**
- Row: **A15**
- Source: godot-floor
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

End-of-walk headless floor: lint + make test-godot (not a viewport action).

## Expected

Godot suites 0 failed.

## What happened

suites: 264 run, 8 failed (confirm-r21). Viewport is the finished wrench.

## State-snapshot diff

```
suites: 264 run, 8 failed (confirm-r21). Viewport is the finished wrench.
```

## Cause (read)

In-suite UI tests, not the walk part. See Headless bar in docs/loop/rung-08-result.md.

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png
