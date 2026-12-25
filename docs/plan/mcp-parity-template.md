# MCP parity template

Every later SolidExpress pass (rungs, foundation, simulator) must keep the
local MCP server truthful. The server is a **thin wrapper** over `CommandBus`
+ `sx_query`. There is no second command path, no network listener, and no
telemetry.

## Contract (all three)

1. **CommandBus is the only write path.** Every user-visible modeling
   operation is registered on `CommandBus` with F2 typed `args_schema`
   (`kind` / `unit`), F4 stable refs or selector strings, and truthful F1
   results: `{ok, code, message, state, ids}`. A refused op returns
   `ok: false`. Never `ok: true` with the reason only on the status bar.
2. **`sx_query` has visual parity.** Every new entity, feature, check, or
   assembly object shows up in `describe` / `snapshot` / `verify` so a model
   can act without clicking. Faces and edges carry F4 refs plus topology
   (`surface`/`curve`, `inner_outer`, `semantic_tag`, `visible`).
3. **MCP tools are generated from the registry.** `tools/mcp/sx_mcp.py` and
   `game/scripts/mcp_stdio.gd` list `CommandBus.entries()`. Adding a command
   is enough; do not hand-maintain a parallel tool table.

## Refusal shape

```
{ "ok": false, "code": "fillet.limit", "message": "...", "state": "", "ids": ["…"] }
```

Named `state` and failing `ids` come from F1. `code` is a stable token
(`cut.fraction`, `shell.planar`, `mate.incomplete`, …). Dry-run helpers
(`feature.fillet_dry_run`, `feature.shell_dry_run`, `feature.cut_preview`)
return limits *before* a refusal.

## Batches

`run_commands` / `CommandBus.run_batch` runs steps in order and undoes the
whole batch if any step returns `ok: false`. The result includes
`failed_index` and the structured `error`.

## `verify(spec)`

One call. Pass/fail plus a plain-English `message` and `diffs[]` for bbox,
volume (relative `volume_rel`, default `1e-6`), surface area, mass, COM,
body/face/edge counts, watertight, inside/outside probes, and print checks
(min wall, overhang, bed). Prefer this over export + an external checker.

## Checklist for a new feature

- [ ] `CommandBus` (or `CommandMcp`) `register` with `args_schema`
- [ ] Apply returns `_ok` / `refuse` / `_finish_apply` (pending kernel refusal)
- [ ] `sx_query.describe` includes the new state
- [ ] `verify` covers any new numeric/print check
- [ ] No TCP, no second apply path, no tutorial-part names in product code
- [ ] `run_mcp_parity` stays green

CI: `packaging/ci/suites.d/mcp_parity.suite` and `tools/test_mcp_parity.py`.
