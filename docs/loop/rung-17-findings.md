# Rung-17 findings

- Channel connectivity cannot use a straight line from port probe to gallery
  probe: outlets are L-shaped (port axis then gallery axis). The checker walks
  that two-segment path. Voxel union-find of AABB exterior+void is one
  component whenever ports open to air, so it is only a secondary check.
- Wall rays that start at tap-drill radius hit internal-thread flanks first
  (~0.4 mm). Samples start in metal past the thread (`radius + max(2 mm,
  4·nozzle)`) and skip void starts so `min_wall_mm` is block wall, not the V.
- Heat-set / captive-nut library JSON has no required `target` input: the
  CommandBus verb picks the `manifold` body (or the first body). Instantiating
  at the origin would punch the gallery; Walk 18 reapplies pockets on the ears.
- `material_list()` omitted `yield_strength_mpa`; hoop SF now uses that field,
  then `sigma_t`, then 50 MPa for PETG/PLA.
- This VM had no OCCT 8.0.1 / Godot until install; Visualization needed
  `libgl1-mesa-dev`. Not a product bug.
