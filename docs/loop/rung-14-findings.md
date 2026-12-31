# Rung-14 findings

Working notes while landing the snap-fit enclosure and M6 Text feature.

- Text solids use a self-contained stick-font stroke table (no third-party font).
- `feature.snap_tab` is the CommandBus step behind `game/feature_library/snap_tab.json` (same id, placeholder false).
- Enclosure walk (CLI 15) builds from a synthetic board STEP, F12 split, in-context lip, port cut, snap tab, Sim-A cantilever, lid text, and STEP/STL/3MF export.
- Cut/flush text extrudes *into* the target (raise stays outward); otherwise planar cut volume did not change.
- Library instantiate stores the recipe as a JSON object on the UserFeature marker. `apply_user_feature` must treat `recipe` as a string only when it is a string (`snap_tab` kernel recipe), otherwise marker regen throws.
