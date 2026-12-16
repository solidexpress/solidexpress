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
bodies list 1->0 [{"id": "fc980db6-95bc-4a18-9dfd-801939579752", "max": [100.0, 60.0, 50.0], "mi… -> []
camera.distance 104.258 -> 15.0
camera.ortho True -> False
camera.position[0] 4.1906 -> -6.5908
camera.position[1] -35.4226 -> -9.4126
camera.position[2] 92.0158 -> 9.6418
camera.projection 'orthogonal' -> 'perspective'
camera.size 160.0 -> 1.0
camera.target[0] 50.0 -> 0.0
camera.target[1] 30.0 -> 0.0
camera.target[2] 25.0 -> 0.0
dof 'OK' -> '—'
features list 6->0 [{"failed": false, "id": "7bdb901a-f34e-494b-bd1d-e6f02785bbce", "name": "sketc… -> []
hover.uv[0] 95.1055 -> 0.0
hover.uv[1] 32.5 -> 0.0
input.last_accepted_code 55 -> -1
input.memo_n 2 -> 0
panels.free[0] 372.0 -> 112.0
panels.free[2] 773.0 -> 1033.0
panels.items list 5->4 [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", … -> [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", …
scratch.interaction.lmb_depth 1 -> 0
sketches list 2->0 [{"constraint_count": 12, "constraints": [{"driving": true, "expr": "", "id": "… -> []
status 'Isometric view' -> 'empty-drag / Alt-drag / two-finger orbit · middle / 3-finger pan · wheel zoom · F fit · 1/2/3/7 views · click select · drag to move · drag face to push/pull · Del delete · Ctrl+Z/Y undo · Ctrl+S save'
tool.name 'center' -> 'corner'
tool.variant 'center' -> 'corner'
```

## Cause (read)

Suite-count, not a viewport miss.

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png
