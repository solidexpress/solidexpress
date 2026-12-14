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

reopened=ok: Opened /tmp/sx-a16-iso/final.sxp; one body=ok: [{'aim': [1.913, 54.5, 40.313], 'hidden': False, 'id': '9e501609-009a-47ee-9633-8a8c1c6eb3ae', 'max': [3.825, 94.0, 41.417], 'min': [-3.825, -4.417, 0.0], 'name': 'sweep 4', 'screen': [640.1, 364.43], 'volume': 4437.81239957386}]; no error=ok: Opened /tmp/sx-a16-iso/final.sxp; bbox=FAIL: PASS  bbox        got 7.650×98.417×41.417 min (-3.825000,-4.416730,0.000000)  want 7.650×98.417×41.417 min (-3.825000,-4.416730,0.000000) ± 0.2; volume=FAIL: FAIL  volume      got 4436.494  want 6313.045 ± 0.5%

## State-snapshot diff

```
input.last_accepted_code 55 -> -1
input.memo_n 16 -> 0
scratch.path_fid '85121b0c-7f0a-4eda-a82e-74a94985dfd7' -> ''
status 'Isometric view' -> 'Exported 3MF → /tmp/sx-a16-iso/final-reopen.3mf'
ui.path_fid '85121b0c-7f0a-4eda-a82e-74a94985dfd7' -> ''
undo.doc 2 -> 0
```

## Cause (read)

Cascade of A10 construction-source.

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png, f011.png, f012.png, f013.png, f014.png, f015.png, f016.png
