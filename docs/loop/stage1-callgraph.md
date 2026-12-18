# Stage 1 library map

Read-only reference. Line numbers were taken at rung 8 tip `9427daaa`. Later briefs re-measure.

Library table: funcs / lines moved out of `sketch_mode` | `viewport_interaction` | `main`.

| Library | sketch_mode | viewport_interaction | main | Notes |
|---|---|---|---|---|
| SessionState (step 4) | 19/251 | 5/62 | 10/119 | |
| InputQueue (step 5) | — | 57/1,757 | 16/255 | |
| PanelLayout (step 6) | — | 8/97 | 35/537 | + `panel_layout.gd` 475 existing |
| ViewFraming (step 6) | 11/99 | 5/33 | 5/56 | + `orbit_camera.gd` `frame_*` 886–1444 |
| ClickTargets (step 7) | 55/864 | 42/694 | 1/8 | |
| SketchLabelLayout (step 8) | 97/2,307 | — | — | |
| Sketch tools ×9 (step 8) | 282/6,082 | — | — | |
| CommandBus (step 9) | 32/552 | 35/479 | 36/655 | + `command_registry.gd` 139 |
| SelectionStrip (step 10) | — | 42/901 | — | |
| PointerGesture (step 10) | — | 42/1,006 | — | |
| Test bridge (step 10) | 20 funcs queried by bridge | 4 | 18/210 film/trace hooks | `automation_bridge.gd` 3,405 lines moves to a test add-on |
| main.gd slimming (step 10) | — | — | FileDialogs/ExportPaths 66/916, SketchHostWiring 41/482, UIBuild/Theme/World 34/1,294 | `_build_ui` alone 693 |

Projected after all moves: `sketch_mode` ~2,900; `viewport_interaction` ~3,460 (needs Measure/UpToFace or Place/Transform moved to reach <3,000); `main` ~850.

Hot shared fields: `sketch_mode`: sketch (15 clusters), selected (12), active/dimensions (10), view/`_tool_points` (8). `viewport_interaction`: camera, sketch_mode, view, `_place_kind` (10 each).

158 underscore functions in these three files are named by tests (38 / 70 / 50), and 36 are queried by `automation_bridge.gd` (20 / 4 / 12), so keep same-name wrappers.
