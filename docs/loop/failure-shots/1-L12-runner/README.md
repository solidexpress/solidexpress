# Walk 1 L12 — runner

- Walk: **1**
- Row: **L12**
- Source: live-rerun
- Verdict: FAIL runner-gap
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

circle has no measure=ok: []; hover delta=ok: 20.16 Δu 14.25 Δv 14.25; runner=FAIL: Traceback (most recent call last):
  File "/agent/repos/solidexpress/tools/walk/harness.py", line 230, in run_row
    self._row_fn(rid)(self)
  File "/agent/repos/solidexpress/tools/walk/rung1/rows_chunk3.py", line 391, in row_L12
    empty = self.empty_canvas_screen()
            ^^^^^^^^^^^^^^^^^^^^^^^^^^
  File "/agent/repos/solidexpress/tools/walk/rung1/jaw_geometry.py", line 63, in empty_canvas_screen
    size = self.window_size()
           ^^^^^^^^^^^^^^^^
AttributeError: 'WalkApp' object has no attribute 'window_size'


## State-snapshot diff

```
camera.distance 213.4613 -> 58.283
camera.position[0] 112.0905 -> 185.6932
camera.position[1] 28.6641 -> 7.7714
camera.position[2] 223.4613 -> 68.283
camera.size 327.5893 -> 89.4442
camera.target[0] 112.0905 -> 185.6932
camera.target[1] 28.6641 -> 7.7714
hover.snap len 0->2
hover.uv[0] 188.94 -> 185.8028
hover.uv[1] 3.08 -> -0.055
sketch_live.snap len 0->2
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png, f017.png, f018.png, f019.png, f020.png
