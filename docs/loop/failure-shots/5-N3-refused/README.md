# Walk 5 N3 — refused

- Walk: **5**
- Row: **N3**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

refused=FAIL: Pattern needs a selection; no extra=ok: 0 -> 0; esc=ok: count=None; field 8=FAIL: field='1'

## State-snapshot diff

```
input.last_accepted_code 48 -> 4194305
input.memo_n 6 -> 15
scratch.sketch.tool 12 -> 6
status 'Pattern needs a selection' -> 'Tool dropped — Esc again exits the sketch'
tool.id 12 -> 6
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png, f017.png, f018.png, f019.png, f020.png
