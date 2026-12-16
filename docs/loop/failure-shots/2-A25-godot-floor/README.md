# Walk 2 A25 — godot-floor

- Walk: **2**
- Row: **A25**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

Walk 2 headless floor (kernel / godot / lint / unit / registry / errors).

## Expected

Godot clause ok (0 failed suites).

## What happened

kernel=ok: All tests passed (8 assertions in 1 test case); godot=FAIL: suites: 266 run, 2 failed; lint=ok: lint_suites: 270 suites ok (93 ci, 173 full, 4 known-red); unit=ok: OK; registry=ok: OK; errors=ok: none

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
