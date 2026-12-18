# Walk 1 N9 — pass-head-shaft-r10-fillet-y

- Walk: **1**
- Row: **N9**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

PASS  head-shaft R10 fillet +Y=FAIL: FAIL  head-shaft R10 fillet +Y               got   want inside; PASS  head-shaft R10 fillet -Y=FAIL: FAIL  head-shaft R10 fillet -Y               got   want inside; PASS  R10 fillet not oversized=ok: PASS  R10 fillet not oversized (174,12.5)    got   want outside; PASS  1mm fillet bottom outer edge=ok: PASS  1mm fillet bottom outer edge           got   want outside; tris=ok: /agent/repos/solidexpress/build/confirm-r28/walk1/wrench-t14.3mf: 19553 verts, 35129 tris, bbox [232.497, 44.999, 14.0]

## State-snapshot diff

```
(no delta)
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png
