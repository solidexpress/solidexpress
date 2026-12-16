# Walk 2 N8 — refused

- Walk: **2**
- Row: **N8**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

refused=FAIL: no edge; no new external=ok: 0 -> 0; esc=ok: Tool dropped — Esc again exits the sketch Tool dropped — Esc again exits the sketch

## State-snapshot diff

```
input.last_accepted_code 70 -> 4194305
input.memo_n 7 -> 8
scratch.sketch.tool 3 -> 6
scratch.sketch.tool_points 1 -> 0
sketch_live.tool_points len 1->0
status 'Circle — centre set, click the rim or type a radius' -> 'Tool dropped — Esc again exits the sketch'
tool.id 3 -> 6
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png
