# Walk 8 A37 — godot-floor

- Walk: **8**
- Row: **A37**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

Walk 8 headless floor.

## Expected

Godot clause ok.

## What happened

kernel=ok: All tests passed (8 assertions in 1 test case); godot=FAIL: suites: 268 run, 1 failed; lint=ok: lint_suites: 272 suites ok (93 ci, 175 full, 4 known-red); unit=ok: OK; registry=ok: OK; errors=ok: none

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
