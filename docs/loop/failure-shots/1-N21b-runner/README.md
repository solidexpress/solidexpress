# Walk 1 N21b — runner

- Walk: **1**
- Row: **N21b**
- Source: live-rerun
- Verdict: FAIL runner-gap
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

runner=FAIL: Traceback (most recent call last):
  File "/agent/repos/solidexpress/tools/walk/harness.py", line 230, in run_row
    self._row_fn(rid)(self)
  File "/agent/repos/solidexpress/tools/walk/rung1/rows_chunk3.py", line 188, in row_N21b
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
hover.uv[0] 300.0 -> 188.94
hover.uv[1] 80.0 -> 3.08
status 'No sketch entities' -> 'Select — click geometry, or a dimension label to edit it'
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png, f017.png, f018.png, f019.png, f020.png
