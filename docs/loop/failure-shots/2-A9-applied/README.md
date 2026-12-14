# Walk 2 A9 — applied

- Walk: **2**
- Row: **A9**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

applied=FAIL: Fillet r=100.00 — 4 edge(s) selected. Edit Radius, Enter to apply | Fillet r=100.00 exceeds the 30.000 mm limit set by the 50.000 mm vertical edge — click it again to remove it, or reduce Radius; one feature=FAIL: []; four edges=FAIL: Fillet r=100.00 — 4 edge(s) selected. Edit Radius, Enter to apply | Fillet r=100.00 exceeds the 30.000 mm limit set by the 50.000 mm vertical edge — click it again to remove it, or reduce Radius; disarmed=FAIL: Fillet r=100.00 — 4 edge(s) selected. Edit Radius, Enter to apply | Fillet r=100.00 exceeds the 30.000 mm limit set by the 50.000 mm vertical edge — click it again to remove it, or reduce Radius; S0=ok: extrude 2 (300000.0) bbox 100.000×60.000×50.000 want 100×60×50; rounded=FAIL: 2/7 passed; saved=ok: Saved /agent/repos/solidexpress/build/confirm-r22/walk2/rounded.sxp

## State-snapshot diff

```
input.last_accepted_code 55 -> 4194309
input.memo_n 10 -> 12
status 'Fillet r=10.00 — 4 edge(s) selected. Edit Radius, Enter to apply' -> 'Saved /agent/repos/solidexpress/build/confirm-r22/walk2/rounded.sxp'
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png
