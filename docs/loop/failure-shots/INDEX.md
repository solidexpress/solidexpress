# Failure shots

Andy (Dec 13): *Failures should rerun capturing images.* The walk runner
writes a folder here on every FAIL (`tools/walk/failure_shots.py`).
Stills are ~960 px wide; at most 20 `f###.png` frames per miss. Before
each still the camera fits the live sketch AABB (or isometric + extents
in part mode) so the geometry the step acts on is on camera.

Disable with `SX_FAILURE_SHOTS=0`.

| Walk | Row | Short | Source | Verdict | Folder |
|------|-----|-------|--------|---------|--------|
| 1 | A15 | godot-floor | godot-floor | FAIL | [1-A15-godot-floor](1-A15-godot-floor/) |
| 1 | A4 | lines-as-fat | r20-film | FAIL | [1-A4-lines-as-fat](1-A4-lines-as-fat/) |
| 1 | A8r | viewhud-z | r20-film | FAIL | [1-A8r-viewhud-z](1-A8r-viewhud-z/) |
| 1 | A9 | zebra-z | r20-film | FAIL | [1-A9-zebra-z](1-A9-zebra-z/) |
| 1 | N17 | leftover-esc | live-rerun | FAIL | [1-N17-leftover-esc](1-N17-leftover-esc/) |
| 2 | A25 | godot-floor | godot-floor | FAIL | [2-A25-godot-floor](2-A25-godot-floor/) |
| 3 | A26 | godot-floor | godot-floor | FAIL | [3-A26-godot-floor](3-A26-godot-floor/) |
| 4 | A10 | construction-source | live-rerun | FAIL | [4-A10-construction-source](4-A10-construction-source/) |
| 4 | A11 | lines-remain | live-rerun | FAIL | [4-A11-lines-remain](4-A11-lines-remain/) |
| 4 | A12 | trim-lines-remain | live-rerun | FAIL | [4-A12-trim-lines-remain](4-A12-trim-lines-remain/) |
| 4 | A16 | bbox-cascade | live-rerun | FAIL | [4-A16-bbox-cascade](4-A16-bbox-cascade/) |
| 4 | A17 | volume-cascade | live-rerun | FAIL | [4-A17-volume-cascade](4-A17-volume-cascade/) |
| 4 | A18 | spine-cascade | live-rerun | FAIL | [4-A18-spine-cascade](4-A18-spine-cascade/) |
| 4 | A21 | godot-floor | godot-floor | FAIL | [4-A21-godot-floor](4-A21-godot-floor/) |
| 4 | L4 | construction-style | live-rerun | FAIL | [4-L4-construction-style](4-L4-construction-style/) |
| 4 | N5 | reopen-cascade | live-rerun | FAIL | [4-N5-reopen-cascade](4-N5-reopen-cascade/) |
| 5 | A12 | vertical-skip | r20-film | FAIL | [5-A12-vertical-skip](5-A12-vertical-skip/) |
| 5 | A25 | godot-floor | godot-floor | FAIL | [5-A25-godot-floor](5-A25-godot-floor/) |
| 6 | A13 | open-loop | r20-film | FAIL | [6-A13-open-loop](6-A13-open-loop/) |
| 6 | A36 | godot-floor | godot-floor | FAIL | [6-A36-godot-floor](6-A36-godot-floor/) |
| 7 | A18 | power-trim | r20-state | FAIL | [7-A18-power-trim](7-A18-power-trim/) |
| 7 | A34 | volume-short | r20-state | FAIL | [7-A34-volume-short](7-A34-volume-short/) |
| 7 | A37 | godot-floor | godot-floor | FAIL | [7-A37-godot-floor](7-A37-godot-floor/) |
| 8 | A37 | godot-floor | godot-floor | FAIL | [8-A37-godot-floor](8-A37-godot-floor/) |

24 captured miss(es).
