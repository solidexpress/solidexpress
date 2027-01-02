# Foundation-14 findings (OpenSCAD importer — Plan C)

## Native control flow

- `FeatureType::IfBlock` / `ForBlock` nest child features as JSON `then_steps` /
  `else_steps` / `steps` (not extra timeline rows). `Document::apply_feature`
  replays them with a scoped parameter env so `=i * pitch` updates live.
- Scoped body ids are `EntityId::from_key("<loop_id>#<i>/<child_id>")`.
- `ForBlock` combine `union` / `cut_compound` uses a single compound OCCT
  boolean; cap is 1000 iterations.
- Condition formulas use the P30c engine (comparisons, `?:`, OpenSCAD-degree
  trig). Nested step keys are skipped by `resolve_params`.

## Geometry

- `Transform` (gp_Trsf vs `BRepBuilderAPI_GTransform`), `Hull` (2D/3D +
  minkowski vertex-sum), `Polyhedron` (sew), twisted/tapered `Extrude`
  (`BRepOffsetAPI_ThruSections` only when twist/scale is not identity),
  `RegionBoolean` + 2D offset.
- Primitive kinds `square` / `circle` / `polygon` mint planar faces for
  OpenSCAD 2D → `linear_extrude` via nested `steps`.

## Importer + minkowski ladder

- Parser accepts `.scad` / flattened `.csg`, customizer `// [min:step:max]`,
  module/`children()` flatten, non-recursive functions as P30c formulas.
- Six-step lowering in `openscad_lower.cpp`: algebraic (commute, translate
  factor, N-ary fold), sphere/disk, cylinder, cone/box, 2D + fake-shell,
  distribute-over-union + convex hull sum, else a structured diagnostic.
- CommandBus `import.openscad` plus `feature.if_block` / `for_block` /
  `transform` / `hull` / `polyhedron` / `region_boolean`.

## WASM

- All new kernel files are under `src/` (GLOB) so `SX_WASM_SLIM=ON` compiles
  them. No STEP/HLR/simcore. Live If/For regen is asserted in
  `test_wasm_slim` via `sx_wasm_customize_3mf`.

## Corpus audit (30 scripts)

- Import ok: 30/30 (100%). Valid solids: 30/30.
- minkowski() original nodes: 10. Ladder steps applied: 13. Intentional
  exotic diagnostic: 1 (`19_minkowski_exotic.scad`).
- Lowerable hit (excluding the exotic remainder): **100%** (9/9). The 99.9%
  target is the lowerable population; the exotic class is the documented
  `<0.1%` remainder (differenced non-convex + arbitrary kernel).
- All 6 ladder tiers fired: sphere_round, cylinder_round, translate_factor,
  nary_fold, cone_chamfer, 2d_disk, fake_shell, distribute_union, box_kernel,
  convex_hull_sum, plus diagnostic.
- Live If/For regen on imported source: volume 2592 mm³ (n=3, lid=1) →
  1920 mm³ (n=5, lid=0). `sx_wasm_customize_3mf` / `test_wasm_customizer.py`
  PASS including If/For 3MF.

## Foundation-14b-1 audit fixes (this branch)

P0 F-01–F-07 and P1 F-08–F-11, F-13–F-15: fake_shell only when the
cutout is the original solid; cylinder_round is radial XY + `extra_h`;
array index fold; const-`if` + expansion budget; rotate_extrude XY→XZ;
2D offset `join_type`; box_kernel per-axis expand; cone chamfer loft;
local assign/`let`; multi-`for`; postfix `[i]`/`.xyz`; nested
module/function; recursive `children()` / `$children`; string customizer
skip; half-sphere minkowski kernel.

## Foundation-14b-2 audit fixes

P1 remainder F-12, F-16, F-17, F-18 plus a curated real-world corpus ratchet:

- List comprehensions (`for` / `let` / `if` / `each`, nested generators)
  fold to constant arrays during flatten so `polygon` / `polyhedron`
  generators work.
- `projection(cut)`, `resize`, `rotate(a, v)` Rodrigues, positional
  `cube(..., true)`, and `assert(...)` / `echo(...)` expression prefixes.
- Relative `include` / `use` against the importing file with a canonical
  cycle guard; missing libraries warn instead of crashing.
- `!` / `&&` / `||` / `undef` in P30c and IfBlock; polyhedron vertex
  expressions; `for_block` `cut_compound` fuzzy retry; 3D offset of
  hollow minkowski solids.

## Foundation-14b-3 parity pass

Highest-leverage regen failures and silent geometry mismatches vs OpenSCAD
2021.01:

- Formula emit no longer leaks `[` / `undef` / comments into VariableTable;
  OpenSCAD `#` / `%` / `!` / `*` modifiers (`%`/`*` skip, `#` keeps, `!` isolates).
- `for_block` empty iterations skip; cut/union fall back to sequential fuzzy
  fuse/cut + UnifySameDomain instead of aborting regen.
- Empty `translate`/`rotate`/`scale`/`mirror`/`multmatrix` is a no-op.
- Defaults `$t=0` (plus `$preview`/`$fn`/`$fa`/`$fs`); module assignments hoist;
  recursive user functions (depth 64); module expansion stops at depth 32 /
  50k nodes.
- STL export drops bodies with zero solids (consumed 2D profiles).
- `intersection_for` unrolls to a real intersection; hull `for` loops unroll
  constant ranges during flatten so every corner child is in the hull.
- `undef` stays NaN through P30c so `(opt==undef && w>10)?12:4` is 12.
- Positional `cylinder(h, r1, r2)` is not `center=true`.
- Twisted `linear_extrude` is a ruled ThruSections loft; `scale=0` is an apex
  vertex.
- Convex cube+cone minkowski uses exact `{a+b}` hull (`cone_chamfer`); hollow
  `sphere_round` dilates with vertex spheres + edge cylinders + face prisms.

## Foundation-14b-4 parity pass

Ten remaining mismatches vs OpenSCAD 2021.01 (67-STL audit):

- 2D `difference`/`union`/`intersection` (and `for_block` of planar faces)
  go through `region_boolean` with `SetFuzzyValue(1e-4)` and Z=0 faces.
- Vector `+`/`-`/`*` on primitive and transform args (including loop vars).
- User function calls assigned to variables (`h = pow_rec(2, 3)`).
- `children(i)` with a computed / loop index unrolls during flatten.
- `hull()` samples spherical and cylindrical faces at the true radius.
- `linear_extrude` / `rotate_extrude` union every 2D child, not just the first.
- `undef` ternary folds inside customizer / local assignments.
- `lookup(key, [[k,v],…])` linear interpolation; trailing commas in arg lists.
- `linear_extrude(twist=…)` clockwise-positive about −Z (OpenSCAD convention).
- Minkowski `{a+b}` uses convex-hull extreme vertices; module recursion
  stops at depth 24 / 4096 nodes with a warning instead of crashing.

## Foundation-14b-5 parity pass

Remaining official/real-world minkowski, offset, and control-flow gaps:

- Module parameters shadow top-level customizer ids and fold to numbers so
  `minkowski { cube; sphere(r=radius) }` lowers (`Basics__minkowski` tray
  bbox `[60,40,16]` after top trim).
- Constant `for` ranges unroll (including `[expr, expr]` lists) so
  `lookup(i, …)` / `rot[axis]` / `size[(axis+1)%3]` become numbers; unary `+`
  in ranges and tables.
- `offset(10)` positional ≡ `offset(r=10)`; negative inward 2D offset;
  non-twisted `linear_extrude(scale=)` is a two-section ruled loft of every
  wire (holes kept).
- Non-recursive expansion 64 000 nodes; recursive depth 16 / 500 calls so
  `module_recursion` finishes in <1 s while `HeaterMeter` can expand.
- `for_block` compound cut skips a degenerate tool instead of aborting;
  `intersection` retries at fuzzy `1e-4` and per-solid. Nested OpenSCAD
  `for` inside `difference()` unions iterations so the parent boolean
  cuts the tools (a parent `cut_compound` hint no longer subtracts
  iterations from each other).
- `text(halign, valign)` shifts to OpenSCAD cap-height alignment; 2D text is
  a planar profile; `rotate_extrude` revolves every face and unions.

## Foundation-14b-7 parity pass

- `hull()` recursively collects children of nested `union`/`group`/`for` so
  `hull() { union() { … } }` matches a flat child list (analytic cylinder
  samples, not a fused undersampled shell).
- Minkowski of a transformed convex cone/polyhedron with a cube uses
  convex `{a+b}` hull-sum instead of an AABB `box_kernel`.
- Difference tools that are unions/`for` loops stay separate and cut in one
  n-ary `BRepAlgoAPI_Cut` (Menger-style recursive holes).
- `text()` positional args follow OpenSCAD order (`text, size, font, halign,
  valign, spacing, …`); 2D text is a filled 5×7 glyph so
  `linear_extrude(center=true)` and 3-way letter intersections work.
- `search()` evaluates to a list and binds in module-local and file-scope
  environments so `ids = search(…); for (i = [0:len(ids)-1])` works.
- Empty conditional branches inside `group`/`union`/`difference` are skipped
  instead of `boolean steps produced no geometry`.
- Non-uniform `scale([sx,sy,sz])` NURBS-converts cylinders/circles before
  `BRepBuilderAPI_GTransform`.

## Foundation-14b-8 parity pass

- 2D `text()` uses Liberation Sans (or Arial/Helvetica) TrueType outlines via
  vendored `stb_truetype` — holes, OpenSCAD size/advance/halign/valign, bold
  via `:style=Bold`. Falls back to the stick/bitmap font when no TTF exists.
- Minkowski `{a+b}` of a rotated/scaled `$fn` pyramid welds the apex and
  bakes world-space vertices so the hull is a watertight solid; 3D offset
  refuses non-solids instead of hanging.
- `search("one", table, 1, 1)` matches each character against table rows.
- `polygon(points, paths)` builds a planar face with holes.
- `difference()` tools keep leaf solids (no pre-fuse of nested
  union/group/for/if/transform). Overlapping axis-aligned box cutters
  (Menger) use an AABB voxel cut into a compound of remaining boxes —
  n-ary `BRepAlgoAPI_Cut` of 219 bars hangs. Skip subshape naming on
  compounds with >64 solids so 3-level sponges finish in ~1 s.

## Foundation-14b-10 parity pass

- `$fn` on `circle` / `cylinder` / cone is a regular n-gon only for `3..24`.
  `$fn=256` (and unset / `$fn=0`) keeps OCCT analytic geometry so Project-Box
  `snap_box` cannot emit 256-edge polygon cylinders.
- Document-level objects stay separate bodies. A *module* with 2–32 geometry
  children is still one CSG union (shoji `roof3()`), without fusing GEB's four
  colored top-level objects into a failing boolean.
- Convex pyramid/hull ⊕ sphere lowers to `{a+b}` hull-sum (one solid) instead
  of a 3d offset that grows an inner cavity. A covering z-slab cutter clips
  convex leftovers by intersecting edges with the plane (BOP often no-ops on
  a spherical sample cap). Analytic tapered cups ⊕ ball rebuild as 24-gon
  frustums so XY grows uniformly. `apply_boolean` still refuses unusable
  results; smaller solids are not discarded.
- Recursive module expansion is not wrapped in `union()` so F14b5 `rec(12)`
  stays sibling features.

## Foundation-14b-11 parity pass

- Twist origin is `(0,0)`, not the profile centroid. `linear_extrude(twist)`
  lofts horizontal XY sections at `z_k = H·k/N` (ThruSections, ≤90° per
  chunk). Caps sit at `z=0` and `z=H`; no Frenet pipe and no Z-scale clip.
- Hollow frustum ⊕ ball: outer radii `+r`, inner radii `-r`, cavity floor
  `z0+r` so the cup bottom is filled and the top is a ring.
- Intersection/half-space-clipped convex ⊕ sphere or cylinder is hull-sum
  (shoji `roof` minkowski no longer 3d-offsets the clip).
- `projection(cut=true)` builds planar faces with holes from section wires
  (mesh-plane contour when a whole-solid Section would hang);
  `cut=false` flattens the largest XY-facing planar face (holes kept;
  never a convex hull; dense ≥40-face solids skip whole-solid mesh/Section).
- `intersection` with a covering XY slab clips Z when BOP Common fails.
- `union(){ …; for() … }` stays one boolean (for-block nested, not spliced
  as difference tools).

## Tests

- Catch2 `[openscad]` / `[controlflow]` / `[minkowski]` / `[corpus]` /
  `[f12]` `[f16]` `[f17]` `[f18]` plus idiom scripts 31–36 and
  Godot `openscad_import_tests` (`tier=ci`) and `test_mcp_parity` (import +
  if/for/transform/hull/polyhedron/region_boolean on CommandBus + MCP list).
