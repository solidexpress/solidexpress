# Walk 4 A21 — godot-floor

- Walk: **4**
- Row: **A21**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

Walk 4 headless floor.

## Expected

Godot clause ok.

## What happened

kernel=ok: All tests passed (8 assertions in 1 test case); godot=FAIL: suites: 264 run, 5 failed; lint=ok: lint_suites: 268 suites ok (91 ci, 173 full, 4 known-red); unit=ok: OK; registry=ok: OK; errors=ok: none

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
