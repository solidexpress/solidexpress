# Walk 1 A13 — commit-14

- Walk: **1**
- Row: **A13**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

(see the walk row handler)

## Expected

(see the walk clause)

## What happened

extrude row=ok: [{'kind': 'title', 'rect': [340.0, 128.0, 240.0, 23.0], 'text': 'Timeline', 'visible': True}, {'kind': 'panel', 'rect': [334.0, 122.0, 252.0, 200.0], 'visible': True}, {'id': 'timeline:row:sketch 1', 'name': 'sketch 1', 'pencil': [528.0, 155.0, 44.0, 44.0], 'rect': [366.0, 155.0, 160.0, 44.0], 'visible': True}, {'id': 'timeline:row:extrude 2', 'name': 'extrude 2', 'pencil': [482.0, 203.0, 44.0, 44.0], 'rect': [366.0, 203.0, 114.0, 44.0], 'visible': True}, {'id': 'timeline:row:sketch 3', 'name': 'sketch 3', 'pencil': [528.0, 251.0, 44.0, 44.0], 'rect': [366.0, 251.0, 160.0, 44.0], 'visible': True}, {'id': 'timeline:row:extrude 4', 'name': 'extrude 4', 'pencil': [482.0, 299.0, 44.0, 44.0], 'rect': [366.0, 299.0, 114.0, 44.0], 'visible': True}, {'id': 'timeline:row:sketch 5', 'name': 'sketch 5', 'pencil': [528.0, 347.0, 44.0, 44.0], 'rect': [366.0, 347.0, 160.0, 44.0], 'visible': True}, {'id': 'timeline:row:extrude 6', 'name': 'extrude 6', 'pencil': [482.0, 395.0, 44.0, 44.0], 'rect': [366.0, 395.0, 114.0, 44.0], 'visible': True}, {'id': 'timeline:row:fillet 7', 'name': 'fillet 7', 'pencil': [482.0, 443.0, 44.0, 44.0], 'rect': [366.0, 443.0, 114.0, 44.0], 'visible': True}, {'id': 'timeline:row:fillet 8', 'name': 'fillet 8', 'pencil': [482.0, 491.0, 44.0, 44.0], 'rect': [366.0, 491.0, 114.0, 44.0], 'visible': True}, {'id': 'timeline:row:fillet 9', 'name': 'fillet 9', 'pencil': [482.0, 539.0, 44.0, 44.0], 'rect': [366.0, 539.0, 114.0, 44.0], 'visible': True}, {'id': 'timeline:row:fillet 10', 'name': 'fillet 10', 'pencil': [482.0, 587.0, 44.0, 44.0], 'rect': [366.0, 587.0, 114.0, 44.0], 'visible': True}, {'id': '', 'name': '═══ rollback ═══', 'pencil': [], 'rect': [340.0, 635.0, 370.0, 25.0], 'visible': True}]; focused=ok: /root/Main/UI/Timeline/TimelineOuter/@PanelContainer@855/@VBoxContainer@856/@VBoxContainer@858/@HBoxContainer@6968/Param_distance/@SpinBoxLineEdit@6970; prefix silent=ok: after 1 status=Extrude — Distance and End field=1->14; commit 14=FAIL: preview='Preview: distance = 14.0' commit='Selection cleared'; no error soft-skip=ok: count=0

## State-snapshot diff

```
bodies list 1->1 [{"id": "19de631c-8e40-43a2-891e-461044b721c9", "max": [222.5, 22.5, 10.0], "mi… -> [{"id": "19de631c-8e40-43a2-891e-461044b721c9", "max": [222.5, 22.5, 14.0], "mi…
input.last_accepted_code 55 -> 4194309
input.memo_n 3 -> 6
panels.free[0] 334.0 -> 112.0
panels.free[1] 122.0 -> 43.0
panels.free[2] 811.0 -> 1033.0
panels.free[3] 640.0 -> 719.0
panels.items list 6->5 [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", … -> [{"name": "TopChrome", "rect": [4.0, 4.0, 363.0, 31.0]}, {"name": "StatusBar", …
selection.bodies len 1->0
selection.body '19de631c-8e40-43a2-891e-461044b721c9' -> ''
status 'Isometric view' -> 'Selection cleared'
undo.doc 13 -> 14
```

## Cause (read)

(see happened)

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png, f017.png, f018.png, f019.png, f020.png
