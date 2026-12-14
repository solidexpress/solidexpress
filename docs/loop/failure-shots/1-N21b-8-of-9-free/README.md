# Walk 1 N21b — 8-of-9-free

- Walk: **1**
- Row: **N21b**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

8 of 9 free=FAIL: 7/9 only 7 wall samples clear of badges | 0@(892,592):Selected 1 sketch entity | 1@(894,590):Selected 1 sketch entity | 2@(896,588):Selected 1 sketch entity | 3@(898,586):Selected 1 sketch entity | 4@(900,584):Selected 1 sketch entity | 5@(903,582):Selected 1 sketch entity | 6@(905,580):Selected 1 sketch entity

## State-snapshot diff

```
hover.snap len 0->2
hover.uv[0] 300.0 -> 221.3233
hover.uv[1] 80.0 -> 7.1811
scratch.sketch.selected 0 -> 1
selection.sketch len 0->1
sketch_live.snap len 0->2
status 'No sketch entities' -> 'Selected 1 sketch entity'
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png, f017.png, f018.png, f019.png, f020.png
