# Walk 3 A19 — applied

- Walk: **3**
- Row: **A19**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

applied=FAIL: Fillet r=100.00 — 9 edge(s) selected. Edit Radius, Enter to apply | Fillet r=100.00 exceeds the 12.500 mm limit set by the 219.911 mm arc edge — click it again to remove it, or reduce Radius; one feature=FAIL: []; nine edges=FAIL: Fillet r=100.00 — 9 edge(s) selected. Edit Radius, Enter to apply | Fillet r=100.00 exceeds the 12.500 mm limit set by the 219.911 mm arc edge — click it again to remove it, or reduce Radius; disarmed=FAIL: Fillet r=100.00 — 9 edge(s) selected. Edit Radius, Enter to apply | Fillet r=100.00 exceeds the 12.500 mm limit set by the 219.911 mm arc edge — click it again to remove it, or reduce Radius; S0=ok: extrude 2 (372702.5) bbox 120.000×120.000×55.000 want 120×120×55; r5=FAIL: 4/14 passed

## State-snapshot diff

```
input.last_accepted_code 55 -> 4194309
input.memo_n 49 -> 51
status 'Fillet r=57.00 — 9 edge(s) selected. Edit Radius, Enter to apply' -> 'Exported 3MF → /agent/repos/solidexpress/build/confirm-r22/walk3/r5.3mf'
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png
