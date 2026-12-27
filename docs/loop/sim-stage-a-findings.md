# Simulator Stage A findings

Log failing items after 3 tries. Do not leave the branch red.

| Item | Tries | Status | Notes |
|---|---|---|---|
| Headless `ProjectSettings` physics engine | 3 | workaround | `project.godot` `[physics] 3d/physics_engine="Jolt Physics"` is ignored (stays `DEFAULT`) until `game/override.cfg` restates it. ConfigFile also skips a `[physics]` section whose first key is `3d/…`. Pin both files; first key is `common/physics_ticks_per_second=60`. |
| Isolated `PhysicsServer3D` RID space | 2 | workaround | Jolt did not integrate RID-only bodies in a SubViewport world. Drop/settle uses `RigidBody3D` + `ConvexPolygonShape3D` nodes in an `own_world_3d` SubViewport, gravity 981 along −Z. |
| L-bracket hand calc | 1 | test fix | Fused overlapping 10³ corner, V=7000, COM 13.571 mm (not 12.5). |

Walk `sim_a` first confirm: `control not found: palette:Box` / SimFindPoses / SimDrop — `_find_auto` matches `sx_auto`, not `node.name`. Tagged palette buttons and Sim Check/Find/Drop. Second confirm: 5/5 PASS.

`SX_WALK_JOBS=2 ./tools/confirm_all.sh` (default `SX_JOBS`) → **CONFIRM_EXIT:0** at `c8fdac9d`. Walk 3 L7/A24 vis PARTIAL is pre-existing; rc=0.

Follow-ups already owned by `docs/plan/sim-architecture.md`: V-HACD/CoACD for concave drop parts; Jolt constraints mirroring AKI joints (Stage B).
