# Walk 1 A15 — godot-floor

- Walk: **1**
- Row: **A15**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

End-of-walk headless floor: lint + make test-godot (not a viewport action).

## Expected

Godot suites 0 failed.

## What happened

lint_rung01_e2e=ok: lint_rung01_e2e: 5 replan21 scripts are clean; lint_suites=ok: lint_suites: 189 suites ok (94 ci, 91 full, 4 known-red); headless tier=FAIL: suites: 185 run, 3 failed; suite floors=FAIL: rung01 wrench walk: 711 checks, 0 failures (floor 702); rung01 replan19 keys: 3032 checks, 1 failures (floor 151); rung01 replan19 shield: 3032 checks, 1 failures (floor 32); rung01 replan19 jaw: 787 checks, 0 failures (floor 77); rung01 replan19 hint: 3032 checks, 1 failures (floor 30); rung01 replan19 glyphs: 604 checks, 0 failures (floor 83); rung01 replan19 timeline: 3032 checks, 1 failures (floor 75); rung01 replan19 camera: 490 checks, 0 failures (floor 25); rung01 replan19 fillet pick: 410 checks, 0 failures (floor 44); rung01 replan19 polish: 3032 checks, 1 failures (floor 68); rung01 replan21 sketch undo: 525 checks, 0 failures (floor 40); rung01 replan21 angle: 1382 checks, 0 failures (floor 80); rung01 replan21 pick: 410 checks, 0 failures (floor 36); rung01 replan21 dressup: 506 checks, 0 failures (floor 20); rung01 replan21 state: 525 checks, 0 failures (floor 40)

## State-snapshot diff

```
(no delta)
```

## Cause (read)

In-suite UI tests, not the walk part. See Headless bar in docs/loop/rung-08-result.md.

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png
