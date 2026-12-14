# Walk 4 N5 — reopen-cascade

- Walk: **4**
- Row: **N5**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

File→Open the saved final.sxp.

## Expected

One body; same solid as A16–A18.

## What happened

reopened=ok: Opened /tmp/sx-r21-w4/final.sxp; one body=ok: [{'aim': [1.913, 54.5, 40.313], 'hidden': False, 'id': 'eab231a9-7a7f-4e0a-9596-1293fca0cd1b', 'max': [3.825, 94.0, 41.417], 'min': [-3.825, -4.417, 0.0], 'name': 'sweep 4', 'screen': [640.1, 364.43], 'volume': 4437.81239957386}]; no error=ok: Opened /tmp/sx-r21-w4/final.sxp; bbox=FAIL: PASS  bbox        got 7.650×98.417×41.417 min (-3.825000,-4.416730,0.000000)  want 7.650×98.417×41.417 min (-3.825000,-4.416730,0.000000) ± 0.2; volume=FAIL: FAIL  volume      got 4436.494  want 6313.045 ± 0.5%

## State-snapshot diff

```
bodies list 1->1 [{"id": "d8fc0fe8-912a-449e-a394-52214bbd236a", "max": [3.825, 94.0, 41.4167], … -> [{"id": "eab231a9-7a7f-4e0a-9596-1293fca0cd1b", "max": [3.825, 94.0, 41.4167], …
features list 4->4 [{"failed": false, "id": "c47775b5-efce-4fbd-8bb3-9580c4b4e413", "name": "sketc… -> [{"failed": false, "id": "c47775b5-efce-4fbd-8bb3-9580c4b4e413", "name": "sketc…
input.last_accepted_code 4194305 -> -1
input.memo_n 1 -> 0
scratch.path_fid 'e41b197c-3676-4a10-92ce-f3f3e91f6262' -> ''
status 'Exported 3MF → /tmp/sx-r21-w4/final.3mf' -> 'Exported 3MF → /tmp/sx-r21-w4/final-reopen.3mf'
ui.path_fid 'e41b197c-3676-4a10-92ce-f3f3e91f6262' -> ''
undo.doc 2 -> 0
```

## Cause (read)

Cascade of A10 construction-source.

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png, f017.png, f018.png, f019.png
