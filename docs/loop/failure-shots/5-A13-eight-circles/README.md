# Walk 5 A13 — eight-circles

- Walk: **5**
- Row: **A13**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

variant circular=ok: Pattern — select geometry, then a linear or circular variant; count 8=ok: count='8'; eight circles=FAIL: n=0; pitch 94=FAIL: n=0

## State-snapshot diff

```
hover.snap len 2->0
input.last_accepted_code 4194325 -> 48
input.memo_n 62 -> 6
scratch.sketch.tool 6 -> 12
sketch_live.snap len 2->0
status 'No sketch entities' -> 'Pattern needs a selection'
tool.id 6 -> 12
tool.name 'center' -> 'circular'
tool.variant 'center' -> 'circular'
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png, f017.png
