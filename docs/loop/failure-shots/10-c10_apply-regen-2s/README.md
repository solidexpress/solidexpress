# Walk 10 c10_apply — regen-2s

- Walk: **10**
- Row: **c10_apply**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

applied=ok: applied 0.25 mm per side → slide 0.25 0.25 mm / side; regen < 2s=FAIL: 2.210s

## State-snapshot diff

```
bodies list 7->7 [{"id": "05736e2a-ffb8-462c-aad9-01cd89ffcf6e", "max": [98.0, 16.0, 6.55], "min… -> [{"id": "05736e2a-ffb8-462c-aad9-01cd89ffcf6e", "max": [98.0, 16.0, 6.55], "min…
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png, f017.png, f018.png, f019.png, f020.png
