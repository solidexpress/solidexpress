# Walk 1 N17 — leftover-esc

- Walk: **1**
- Row: **N17**
- Source: r20-film
- Verdict: FAIL
- Resolution: 1280x800

## What the step does

Select the blank body, Esc out of View menu and ViewHud, then a third Esc.

## Expected

Menu/Hud Esc keep the body selected. Third Esc clears selection.

## What happened

confirm-r21 full-chain: third esc=FAIL, status stayed `Selected body 4f53093a`.
Live isolated `--rows L11,N17` from `blank.sxp` at 1280×800 **PASS**ed (third Esc cleared).
Stills here are the r20-era film `walk1-1280-a9-after/016-N17.png` (`Selected body 0f358b9e`).

## State-snapshot diff

```
input.memo_n 1 -> 2
selection.bodies len 1->0
selection.body '4f53093a-bb42-4ee9-b868-d0b4253c9628' -> ''
```

## Cause (read)

Esc ladder treats leftover-body Esc as keep-selection (same class as ViewHud Esc). 3-strike finding.

## Images

- `before.png` — just before the failing action
- `after.png` — right after
- frames: f001.png, f002.png, f003.png, f004.png
