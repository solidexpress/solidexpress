# Walk 1 N17 — leftover-esc

- Walk: **1**
- Row: **N17**
- Source: live-rerun
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

Select the blank body, Esc out of View menu and ViewHud, then a third Esc.

## Expected

Menu/Hud Esc keep the body selected. Third Esc clears selection.

## What happened

body=ok: no body; selected=ok: Selected body a9bfe0c4; esc keeps selection=ok: Selected body a9bfe0c4; hud esc keeps selection=ok: Selected body a9bfe0c4; third esc=FAIL: Selected body a9bfe0c4

## State-snapshot diff

```
input.memo_n 1 -> 2
selection.bodies len 1->0
selection.body 'a9bfe0c4-685a-4281-a6c4-7bb0ca95b736' -> ''
```

## Cause (read)

Esc ladder treats leftover-body Esc as keep-selection (same class as ViewHud Esc). 3-strike finding. Isolated N22–N17 from a blank window PASSes (face pick + third Esc); this folder is the full-chain miss with the body selected.

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png, f005.png, f006.png, f007.png, f008.png, f009.png, f010.png
