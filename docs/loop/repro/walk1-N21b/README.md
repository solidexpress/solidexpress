# Walk 1, row N21b ("8 of 9 free") — why it fails and the fix

Repro by SolidExpress-Spy on Andy's box, Dec 15, 2026 (about 1:00–2:30 PM EST).
Code under test: branch `cursor/rung-08-20261019` at `4bddc49d` (worktree /tmp/sx-wt-n21b, local branch
`spy/walk1-n21b-repro`). App built fresh at 4bddc49d (Release, box Godot 4.7, Xvfb 1280x800, lavapipe).
Nothing pushed.

## What the row checks

N21b picks 9 points along the longest slanted jaw wall that are "clear of badges", clicks each one, and
expects at least 8 of them to select the wall ("Selected 1 sketch entity").

## Plain-language answer

**The wall is too small on screen and the "45°" label sits on it, so a click on the wall opens the 45°
dimension editor instead of selecting the wall.**

1. **The row never zooms in.** It was meant to call `fit_sketch`, but walk 1's runner doesn't have that
   helper (`hasattr(self, "fit_sketch")` is False), so N21b just uses whatever zoom earlier rows left: the
   whole-part view, about 2.4 px per mm. The 20 mm wall is only ~49 px long there.
2. **The app's click area for a dimension label is much bigger than the label you see.** The drawn "45°"
   is 29x18 px, but the app treats a 46x42 px box **plus 8 px of padding** around it as "click the label"
   (`sketch_mode._dimension_claims_click` → text rect or `DIM_LABEL_PAD_PX`). The "20" label has the same.
   Together the two click areas cover the **entire** 49 px wall at this zoom — a person couldn't pick that
   wall either without first zooming in.
3. **The point picker only stepped around constraint badges (⊥, ∥, H), not dimension labels.** So it handed
   back 9 points 2 px apart, all inside the 45° click area (01), and every click opened "Dim: 45.0" (02).

The hunch that the check changes state was **not** the cause: the selection change in the r27 record is the
check's own intended click (it is a "can I click the wall" test), and the hover change came from the
point picker's hover. With the fix, the row leaves selection, hover, camera and status exactly as it found them
(state snapshots after N21 vs after N21b are equal in runs h1–h3).

### Why the score jumped around (r22 7/9, r23 8/9, r24 7/9, r27 2/9, box 0/9)

The pass/fail depended on where leftover zoom and the label layout happened to put labels relative to a
~50 px wall. In r24 the sketch sat lower on screen (samples at y≈590); after the free-rect commits
(d4d989a3, de20189e, 3e6e521c "free-rect ignores corner-panel bands") the sketch is centred (samples at
y≈407) and the labels land on the wall. That ordering is from the failure records; I did not re-run older
commits. On the box it is fully repeatable: same 9 points, 0/9, every run.

## What I saw (film at 3 fps, frame numbers from run r1 film-3fps.mp4)

| image | what it shows |
|---|---|
| 01-wall-under-45-label-f374.png | frame 374, zoomed: the wall (cyan), the 9 sample clicks (yellow), the 45° click area (red) and the 20 click area (orange). Samples 4-8 are on the 45° text area, 0-3 in its 8 px padding. |
| 02-wall-click-opens-dim-45-editor-f376.png | frame 376: right after click 0 at (876,416) the "Dim: 45.0" editor opens; status stays "No sketch entities". |
| 03-contact-sheet-f370-f405.png | frames 370-405: 370-372 the picker hovering the wall (length 20.16 overlay); then the dark "Dim:" box opens after each wall click (375-377, 380-381, 385, 388-389, 394-395, 397, 400-401) and closes on the next empty click. |
| 04-fixed-framed-wall-selected-f320.png | fixed run h1, frame 320: the row first frames the wall (~250 px long), labels are clear of it, the click selects the wall (green end markers). |
| 05-fixed-contact-sheet-f312-f329.png | fixed run h1 frames 312-329: hover overlay while picking points, then wall selected (320-322, 327-329). |

Probe logs (logs/probe-p3-debug.txt, from probe-instrumentation.patch) show for all 9 wall clicks:
`dhit_raw=0` (the 45° dimension), `pad=true`, `text=true` for samples 4-8, the wall id under the
pointer, and `claims=true` → the editor wins.

## Runs

| run | code | N21b | notes |
|---|---|---|---|
| r1, r2, r3 | 4bddc49d as is (r3 with the fresh 4bddc49d build) | FAIL 0/9 ×3 | identical sample points every time |
| p1, p2, p3 | instrumented probes | 0/9 ×3 | same camera, same points |
| f1, f2, f3 | first fix (frame + skip labels) | PASS 9/9 ×3 | L12/N24b fail, as in baseline |
| g1 | + sketch-mm reuse | PASS 9/9 | N24b now passes |
| **h1, h2, h3** | **final patch** | **PASS 9/9 ×3**, "view restored" ok | N24b PASS, N26 PASS, L12 FAIL (same as baseline) |

Each run = the walk's own "cut" checkpoint (loads goldens/rung01/jaw.sxp, runs A9, L4, N1a, N21, N21b …):
`SX_SUBSECTION=cut python3 tools/walk_rung01.py --subsections` (see run_n21b.sh). Logs: logs/walk-*.txt.

## The fix — fix-walk1-n21b.patch (git apply at repo root)

- `tools/walk/rung1/jaw_geometry.py`
  - `frame_wall()`: zoom onto the longest jaw wall with the bridge's `frame_target` before picking it (test-design rule: frame the target before geometry clicks). Waits for the camera to settle.
  - `wall_screen_points()`: also skips dimension-label click areas (bridge `hit_rect` + 10 px, since the app adds 8 px). Records each point's sketch mm.
  - `wall_click_screen()`: later rows re-project N21b's working point from sketch mm instead of reusing stale pixels.
- `tools/walk/rung1/rows_chunk3.py`
  - N21b: frames the wall, clicks, requires the selection to be **exactly** the wall id (exact-change), then puts the camera back to the pose it found and adds a "view restored" clause (side-effect rule).
  - L12 and N24b: use `wall_click_screen()` (they used N21b's raw pixels, which go stale when the camera moves).
- `game/scripts/automation_bridge.gd`: test-only `camera_pose` command (read, or restore with `set`) using OrbitCamera capture_pose/apply_pose. Only reachable with SX_AUTOMATION=1.
- `tools/test_wall_samples.py` (regression test): at the repro pose no wall point is clickable (picker must return none, it returned 9); at a framed pose 9 points, none in a label click area; picking never clicks or changes selection; frame_wall targets the wall midpoint. Old code: FAIL (logs/regression-test-control-FAIL.txt). New: 4/4 pass (logs/regression-test-fixed-PASS.txt).

No product behaviour changed, no input is blocked, nothing is loosened (still 8 of 9).

## Still open

- **L12 "click clears" fails on the box before and after** (cloud confirm runs show it passing). It clicks the remembered wall point at the whole-part zoom, where the label click areas cover the wall on this box. Suggested follow-up: L12 frames the wall too (same `frame_wall()` + restore).
- **Product question for Andy:** a dimension label claims a click area far bigger than its drawn text (46x42 + 8 px for a 29x18 "45°"). At normal zoom that makes a short wall impossible to click. Making the click area match the drawn label (+ small pad) would fix it for people, not just the test; it touches label clicks in other walks (walk 3 N2), so it needs its own run.
- The empty-canvas "clear" click at sketch (300,80) lands off-window while zoomed (e.g. (1585,-477)); it still clears the selection, but a visible empty point would be more person-like.

## How to verify

```bash
cd <repo> && git apply fix-walk1-n21b.patch
python3 tools/test_wall_samples.py -v
SX_SUBSECTION=cut python3 tools/walk_rung01.py --subsections --out /tmp/n21b-check   # N21b PASS 9/9, "view restored" ok
```
