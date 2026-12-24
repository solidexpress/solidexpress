# Walk click / keystroke counts

Informational. Each walk row logs `NC MK` from `SX_INPUT_TRACE`:
`[input-trace] … press` and `[key-trace] … pressed=1 echo=0`.
`WALK_LOG.md` and `walk_report.json` carry the per-row and walk totals.
Not a pass/fail ratchet.

## Dry-run rows (A1, 2026-12-18)

| Walk | Dry-run handlers | Class |
|---|---|---|
| 1 | 75 | 77 (plus `A8b-variant-walk`, `A9-variant-walk`) |
| 2 | 44 | 44 |
| 3 | 46 | 46 |
| 4 | 32 | 32 |
| 5 | 36 | 36 |
| 6 | 46 | 46 |
| 7 | 46 | 46 |
| 8 | 48 | 48 |
| 9 | 35 | 35 |

## Live totals (input-trace)

Filled from `build/confirm-pr08` (`SX_JOBS=1 SX_WALK_JOBS=1`, `CONFIRM_RC:0`).

| Walk | Clicks | Keys | Actions | Source |
|---|---|---|---|---|
| 1 | 289 | 443 | 732 | confirm-pr08 77/77 |
| 2 | 124 | 111 | 235 | confirm-pr08 44/44 |
| 3 | 108 | 139 | 247 | confirm-pr08 46/46 |
| 4 | 77 | 35 | 112 | confirm-pr08 32/32 |
| 5 | 125 | 142 | 267 | confirm-pr08 36/36 |
| 6 | 305 | 102 | 407 | confirm-pr08 46/46 |
| 7 | 363 | 203 | 566 | confirm-pr08 46/46 |
| 8 | 14 | 124 | 138 | confirm-pr08 48/48 |

## Scripted estimates (static, not live)

Count of `.click(` / `.d.click(` / `.d.key(` / `.d.type(` / `.esc(` / `.enter(` / `.type_into(` in `tools/walk/rungN`. Helpers share call sites, so this is a ceiling, not the confirm trace.

| Walk | Scripted C | Scripted K | Actions |
|---|---|---|---|
| 1 | 149 | 148 | 297 |
| 2 | 20 | 20 | 40 |
| 3 | 27 | 22 | 49 |
| 4 | 35 | 12 | 47 |
| 5 | 25 | 20 | 45 |
| 6 | 86 | 28 | 114 |
| 7 | 56 | 32 | 88 |
| 8 | 26 | 4 | 30 |
