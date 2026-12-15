# Walk 1 N17 — third Esc "leaves the body selected" (reproduced on the box)

Repro by SolidExpress-Spy on Andy's box, 2026-12-14 (America/New_York, about 9:00–9:55 AM).
Product under test: branch `cursor/rung-08-20261019` at `6019bbf2`, and the confirm-r21
product `20eb221e`. Real Godot 4.7-stable, Xvfb 1280x800, software Vulkan (llvmpipe), walk 1,
`SX_JOBS=1`. No code was changed. Local evidence: `/workspace/sx-loop/repro/walk1-N17/`.

## Plain-language answer

The third Esc is not broken. **The click that is supposed to select the body never selects it.**

1. Earlier rows leave the camera looking straight down (Top view, orthographic). Row L11 then
   zooms in to a 48 mm window.
2. N17 asks the app "where on screen is the body?" The app answers with a point on the body's
   **side wall** (`aim = [89.92, 10, 5]`). From straight above, a side wall is edge-on, so the
   point sits exactly on the outline of the body (screen y = 233.33, the strip's top edge).
3. The click lands one pixel outside. The viewport treats it as a click on empty space and
   **deselects** (L11 had left the body selected).
4. The status bar says nothing new, because a deselect sends empty text and the status bar
   ignores empty text. It keeps showing the old "Selected body …".
5. The walk reads that stale text for all three Escs. The first two Escs "keep the selection"
   only because the text never changed. The third Esc finds nothing to clear, so "Selection
   cleared" never appears → FAIL.

The saved state after N17 says the same thing: selection is empty but the status is still
"Selected body …" (this is the `selection.bodies len 1->0` line in the failure-shot README).

## Reproduction results

| Run | Product | Failure shots | Result |
|---|---|---|---|
| Walk 1 rows N22…N17 from the start (clean app) | 20eb221e (r21) | n/a (code not there yet) | **N17 FAIL** (twice, clean app each time) |
| Same rows, instrumented probe | 20eb221e | n/a | **FAIL**, same numbers |
| Same rows | tip 6019bbf2 | on (default) | PASS (twice, rows via runner and full-chain flags `--a15` + `SX_CONFIRM_DIR`) |
| Same rows | tip 6019bbf2 | **off** (`SX_FAILURE_SHOTS=0`) | **N17 FAIL** (runner) and FAIL (probe) |
| N17 only, from checkpoint `L11.sxp` | 20eb221e | n/a | PASS (this is why "it passes alone") |
| L11 + N17 from checkpoint `L8.sxp` | 20eb221e | n/a | PASS (checkpoint reload resets the camera to isometric) |
| Probe: click the **top face** `model=[80,0,10]` instead of the aim point | 20eb221e | n/a | PASS, third Esc says "Selection cleared" |

So: it reproduces here, it needs the leaked **camera** (not a selection or Esc counter), and
the tip only passes because the failure-shot code resets the camera before every row.

## What leaks, and from which step

The state snapshot (`state_snapshot`) does **not include the camera**, so the side-effect
ledger could not see this. Camera after each row (probe log `probe.log`):

- A1…L10: sketch view, Top ortho, yaw 180°.
- **A5 (extrude)**: still Top ortho, now yaw 0°, size 304.8, target (66.8, 1.1, 5). The part is
  left in the sketch's straight-down view instead of the part view. **This is the first leak.**
- N12, A5b, L8: unchanged (nothing resets it).
- **L11**: its `click(model=[80,0,5])` zooms to size 48.0, target (80, 0, 5). Camera is now close
  and still straight down. N17 starts here.

Checkpoint loads (`--from`, `--subsections`) reset the camera to the default isometric view,
which hides it. That is why the step "passes from its checkpoint".

Why the tip passes: `tools/walk/failure_shots.py:344-379` (`frame_geometry`, called from
`failure_shots.begin` at `tools/walk/harness.py:228` before **every** row) presses key 7
(isometric + zoom extents) in part mode. That hides the leak. With `SX_FAILURE_SHOTS=0` the
tip fails exactly like r21. So CI (failure shots on) and a confirm run (older code, no
shots) disagree. Do not read the tip pass as a fix.

## Evidence frames (filmed at 3 fps, 1280x800)

Film: `probe-r21/probe/n17.mp4`, frames `probe-r21/probe/frames/f001…f039.png` (frame N = f(N+1)).
Contact sheet frame numbers below are 0-based.

- **Frames 0–4** (`f001`): body selected (blue, Selection panel and context bar showing).
  Status "Selected body". Camera Top ortho zoomed on the body.
- **Frame 5** (`f006`): right after the N17 click at screen (805.4, 233.3): body no longer blue,
  panel gone — **deselected** — but the status bar still reads "Selected body".
- **Frames 11–15** (`f012–f016`): View menu open (Esc 1 closes it). Nothing is selected
  during these frames, but the status text stays the same, so the row's "esc keeps selection"
  check passes by accident.
- **Frames 22–23** (`f023–f024`): ViewHud open (Esc 2).
- **Last frames** (`f038–f039`): after the third Esc: still nothing selected, status still
  "Selected body" — the FAIL.
- Probe snapshots `01-after-click.state.json`: `selection.bodies = []` while `status` = "Selected body …".
- `probe-r21/probe.log`: `body0 aim=[89.922, 10.0, 5.0] screen=[805.37, 233.33]`.

## Where the shared state and the two bugs are (tip 6019bbf2)

1. **Edge-on aim choice** — `game/scripts/automation_bridge.gd:2900-2929` (`_body_aim`; the
   distance test is at line 2921, used for `aim`/`screen` at 2944-2948). It picks the face
   sample with the smallest straight-line distance to the camera *position*. For an
   orthographic Top camera at (80, 0, 36) the side-wall sample (89.9, 10, 5) is at distance² ≈ 1159 and was chosen over
   the top-face sample (the probe shows the winner; I did not print the loser's distance).
   Its face is edge-on, so the projected point lies on the silhouette and the ray misses.
2. **Stale status after deselect** — `game/scripts/main.gd:3253-3255` (`_on_status` drops
   `text == ""`). Empty-space deselects emit `status.emit("")` at
   `game/scripts/viewport_interaction.gd:4999`, `5188` and `5236`, so the old "Selected …"
   label stays on screen. (A user sees the same lie: body deselected, status says selected.)
3. **Leaked camera (the shared state)** — the extrude commit (walk row A5) leaves the part in
   the straight-down sketch view, and the walk rows never reset it. The snapshot tool omits the
   camera (`game/scripts/state_snapshot.gd`).
4. **Row asserts the wrong thing** — `tools/walk/rung1/rows_chunk1.py:404-423` (N17) judges
   selection from status text only.

## Proposed fix (not committed)

Fix the source, not the row:

1. `_body_aim`: choose by depth along the view direction for an orthographic camera, and skip
   faces that are edge-on to the camera:
   - compute `fwd = -cam.global_transform.basis.z`; for each sample
     `depth = (ms.to_global(pick) - cam_pos).dot(fwd)` when `cam.projection == PROJECTION_ORTHOGONAL`,
     else the current distance;
   - require the face normal to face the camera (`abs(normal.dot(fwd)) > 0.2`); fall back to the
     bbox centre if none qualifies;
   - verify the answer with the same ray the click uses (`view.pick` at `_model_to_screen(aim)`
     must return this body); otherwise try the next sample.
2. `main.gd:_on_status`: when empty text arrives and the label still shows a
   "Selected …"/selection result for something no longer selected, clear the label (or have
   the three `status.emit("")` sites in `viewport_interaction.gd` emit "Selection cleared").
   The status bar must not claim a selection that is gone.
3. Reset the part camera on leaving the sketch (extrude/finish): the part view should be the
   part view (isometric), not the sketch's straight-down view.
4. Add `camera` (projection, yaw, pitch, size, target) to `state_snapshot.gd` so the
   side-effect diff can see this class of leak.
5. N17 row: after the body click assert `selection.bodies == [id]` from the snapshot, not
   the status text, and assert the exact delta per Esc (see test).
6. Keep `frame_geometry` in failure shots, but it must not be what makes rows pass; run one
   confirm with `SX_FAILURE_SHOTS=0` as the honest gate until 1–4 land.

## Proposed exact-delta regression test (not committed)

New Godot suite `game/tests/run_n17_aim.gd` (+ `packaging/ci/suites.d/n17_aim.suite`, `tier=ci`):

1. Build the walk-1 blank (20 / 45 circles + 10 mm extrude, 232.5 mm long), set the camera to
   Top ortho, yaw 0, size 48, target (80, 0, 5).
2. Call the automation `bodies` state. Assert `aim.z == 10.0` (top face), **not** a side wall,
   and that `view.pick` along `screen` returns the body.
3. Click `screen`. Assert `selection.bodies == [body_id]` and status starts "Selected".
4. Deselect by clicking empty space: assert `selection.bodies == []` **and** the status label is
   not "Selected …".
5. Reselect, then Esc 1 (menu open → closed) and Esc 2 (HudView): assert selection unchanged each
   time; Esc 3: assert `selection.bodies == []` and status == "Selection cleared".
6. Repeat 2–5 with the camera in perspective isometric. Same results.

## Notes for the next agent

- Do not "fix" the third Esc handler (`main.gd:_unhandled_input` ~5253, `viewport_interaction.gd`
  `cancel_stack`): it works. A probe click on the top face gets "Selection cleared" on Esc 3.
- Run this walk with `SX_FAILURE_SHOTS=0` when judging N17.
- Repro recipe: build per `AGENTS.md`, run
  `SX_AUTOMATION=1 SX_FAILURE_SHOTS=0 python3 tools/walk_rung01.py --a15 --rows N22,A1,A2,N7,L1,A3,L5,A4,L6,L10,A5,N12,A5b,L8,L11,N17 --display :71 --port 47491 --resolution 1280x800 --out <dir>`
  (about 130 s on the box). Probe script: `/workspace/sx-050/probe/probe_n17.py`.
- Box build notes: no sudo, so Eigen/Boost headers were unpacked from Debian packages into
  `~/.local/opt/sxdeps`; OCCT 8.0.1 from `/workspace/sx-build/deps/occt/V8_0_1`; Vulkan from the
  Android emulator's `libvulkan_lvp.so` via `VK_ICD_FILENAMES`.
