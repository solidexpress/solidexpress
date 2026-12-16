# Walk 7 A37 — godot-floor

- Walk: **7**
- Row: **A37**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

Walk 7 headless floor.

## Expected

Godot clause ok.

## What happened

kernel=ok: All tests passed (8 assertions in 1 test case); godot=FAIL: suites: 266 run, 2 failed; lint=ok: lint_suites: 270 suites ok (93 ci, 173 full, 4 known-red); unit=ok: OK; registry=ok: OK; errors=FAIL: [1797387006656] [ERROR] regenerate stopped at feature extrude 2; [1797387006656] [ERROR] edit sketch: extrude 2: profile: no profile entities in sketch; [1797387063633] [ERROR] regenerate stopped at feature mirror 6

## State-snapshot diff

```
(no delta)
```

## Cause (read)

Suite-count, not a viewport miss.

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png
