# Foundation F10 — Print foundation

Pass P25. Branch `cursor/foundation-f10-print-3mf-20261225` from
Foundation-9 `cursor/foundation-f9-aki-simcore-20261225` (`8503b0eb`).
No PR. Do not merge to `main`.

## Sub-moves

| WP | Status | Note |
|---|---|---|
| F10-a | done | `PrinterFitProfile` per printer+filament; fits labelled **mm per side**; holes/threads/mates take `press/snug/slide/free` |
| F10-b | done | `MaterialRegistry` over `simcore_materials_json`; 13 SX densities + PETG/ABS/ASA/PA-CF anisotropic TDS fields |
| F10-c | done | `PrintChecks` overhang slider 30–70, min wall, bed faces, AKI clearance groups; orientation writes `PrintSetup.rot` |
| F10-d | done | Multi-object 3MF (`xmlns:sx`, basematerials, m:colorgroup, item transforms); CommandBus/MCP parity |

## Commands

`print.get_fit_profile` `print.set_fit_profile` `print.list_fit_profiles`
`print.check_overhangs` `print.check_min_wall` `print.detect_bed_faces`
`print.check_clearance` `print.set_orientation` `export.threemf`
`material.list` `material.get` `material.assign`
