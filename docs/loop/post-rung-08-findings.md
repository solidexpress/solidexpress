# Post-rung-8 carried findings

fix8x left walk 7 A24/A25 R30/R20 open. confirm-r33 (fix8y) closed it
(L4 two fillets, A26 5/5, A34 8/8). `film_spanner` closed by fix8x
(isolated 5/5, TRACE after mouth trim n=1 area 1495.7).

This pass does not reopen those. At most three tries on anything still
open; otherwise log.

## Logged, not tried

1. **A24/A25 first pick** still emits `Fillet r=30.00 exceeds the … 6.000 mm
   vertical edge` / `could not be built on 2 edge(s)` before rematch. Both
   fillets land. A34 volume 38979.7 vs pin 38800 is watertight T-junction
   fill, in-band. Not a fail. No product edit this pass.

2. **Sidecar 3MF transforms — F10.** `run_rung08_export.gd` already writes
   instance `translation` / `rotation` plus source meshes in JSON.
   `check_rung08.py load_subject` prefers that dump when meshes exist; a
   JSON-without-meshes used to collapse bbox to 0 after preferring JSON
   over 3MF. Native 3MF of instances-at-transforms is owned by pass F10.

3. **Dummy renderer mate picks.** Headless `--rendering-driver dummy`
   click-picks the wrong face, so a click-only `Add mate` grows `mate_list`
   with concentric-on-planes. `film_pipeline` drops those, `add_mate`s by
   id, seats pipe-2 at z=520, and parks the wrench at (200, 94, 250)
   without a trailing solve. Walk 8 uses named `mate:Add`. Isolated C-one
   `film_pipeline_tests` **11/0**, checker **10/10**. No product edit.

## Closed, do not reopen

- `film_spanner` C pad (fix8x Dim 17/20 + origin pin)
- Walk 7 neck R30/R20 (fix8y rematch + fuse fuzzy 0.01)
