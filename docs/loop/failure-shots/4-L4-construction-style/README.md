# Walk 4 L4 — construction-style

- Walk: **4**
- Row: **L4**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

Both hex legs stay construction after A10.

## Expected

cons>=2 construction legs.

## What happened

construction style=FAIL: n=1; labels visible=ok: construction legs; no overlap=ok: labels

## State-snapshot diff

```
(no delta)
```

## Cause (read)

Cascade of A10 construction-source.

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png
