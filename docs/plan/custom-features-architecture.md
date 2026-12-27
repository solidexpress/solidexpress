# Custom features, CommandBus macros, Feature Library (F11)

Permanent home for how recorded macros and the Feature Library must land.
Rungs 13–15 and 17 drop templates into this library; they do not invent a
second recipe format. MCP / CommandBus contract stays
[mcp-parity-template.md](mcp-parity-template.md).

Kernel types: `sx/custom_feature.hpp`. Godot: `custom_feature_schema.gd`,
`macro_recorder.gd` / `command_macro.gd`, `feature_library.gd`,
`feature_library_panel.gd`. The existing kernel `UserFeature` (hole/box
recipes) stays as a graph marker; F11 geometry is **CommandBus replay**.

## Schema `sx_custom_feature_v1`

Portable JSON. Canonical dump sorts object keys lexicographically so two
identical features round-trip byte-for-byte.

| Field | Rule |
|---|---|
| `schema` | Exactly `"sx_custom_feature_v1"` |
| `id` | Stable slug: `[a-z][a-z0-9_]*` |
| `name` | Display name |
| `category` | Library slot (see below) |
| `version` | String, default `"1"` |
| `description` | Plain text |
| `tags` | String array |
| `params` | Typed F2 parameters |
| `inputs` | F4 topology inputs |
| `steps` | Ordered `{cmd, args}` CommandBus list |
| `placeholder` | Optional bool. Empty slot for a later rung; instantiate refuses |

### Parameters (F2)

Each param:

```
{ "name", "kind", "unit", "default", "required"?, "expression"? }
```

`kind` is one of `length`, `angle`, `count`, `fit_class`, `text`, `bool`.
`unit` is `mm` / `deg` / empty. `default` is required unless `required: true`.
`fit_class` defaults are `press` / `snug` / `slide` / `free`; replay looks up
the active F10 `PrinterFitProfile` millimetres-per-side.

Argument strings may contain:

- `$param.<name>` — bound parameter
- `$input.<name>` — resolved TopoRef string or selector hit list
- `$profile.<fit>` — `press` / `snug` / `slide` / `free` (and
  `clearance_slide` → slide) from the active fit profile
- F2 expressions after substitution: `3/8 in`, `width/2`,
  `$param.width + 2 * $profile.slide`

Unknown `$param` / `$input` refs, missing required inputs, or a failed F2
parse refuse **before** any CommandBus step runs:

```
{ ok: false, code, message, state, ids, failed_index, arg }
```

`code` tokens: `feature.schema`, `param.unknown`, `param.invalid`,
`input.required`, `input.unresolved`, `expr.invalid`, `macro.placeholder`,
`macro.step`, `library.unknown`.

### Inputs (F4)

```
{ "name", "kind": "topo_ref" | "selector", "query"?, "required"? }
```

At instantiate, each input is a TopoRef (`F:<uuid>` / `E:<uuid>` / `V:<uuid>`)
or a selector query (`"top faces"`, `"top edges"`). Replay calls
`eval_selector` / `parse_topo_ref` on the **live** document so a parent
dimension change remaps survivors. Prefer selectors in built-ins.

### Steps

```
{ "cmd": "feature.chamfer", "args": { "distance": "$param.chamfer", "selector": "top edges" } }
```

`cmd` must be a CommandBus id. Values may be literals or the `$param` /
`$input` / `$profile` forms above. Nested arrays/objects are walked.

## Macro recording

`macro.record_start` / `macro.record_stop` / `macro.status`. While recording,
every successful top-level `CommandBus.run` (except `macro.*`,
`feature_lib.*`, `undo`, `redo`, `command.*`, `describe`, `snapshot`,
`verify`) appends `{cmd, args}` with `_command` / event payloads stripped.

`macro.save` promotes the draft: optional `params[]` with `bind` paths
(`"0.distance"`) replace literals with `$param.<name>`; `inputs[]` with
`bind` replace id/selector fields with `$input.<name>`. Result is a valid
`sx_custom_feature_v1` document written to the user library.

`macro.load` / `macro.run` validate, resolve, then `run_batch`. Failure
rolls the whole batch back (`failed_index`, structured `error`). Nested
recording is off during replay.

## Instantiation and history

`feature_lib.instantiate` (and `macro.run`):

1. Validate schema + required params/inputs.
2. Resolve F2 values (including F10 fit lookups) and F4 refs.
3. Substitute into steps.
4. Execute through CommandBus inside one undoable `run_batch`.
5. Append a `UserFeature` marker (`schema: sx_custom_feature_v1`) whose
   params store the recipe, instance param values, input bindings, and
   child feature ids. Kernel `apply_user_feature` is a no-op for this
   schema — child sketch/extrude/chamfer/hole features already sit on the
   timeline.

Editing the marker’s params or changing a **parent** primitive dimension
then `graph_regenerate`s. Child features replay through the kernel; F4
naming remaps refs when topology count is unchanged. `feature.edit_params`
on the marker re-runs CommandBus steps with the new values (delete children
in reverse, then instantiate again) so a boss height or chamfer distance
stays parametric.

## Feature Library

| Store | Path | Writable |
|---|---|---|
| Built-in | `res://feature_library/*.json` | No |
| User | `user://feature_library/*.json` (globalize before any GDExtension I/O) | Yes |

Categories / slots (later rungs drop JSON here, they do not rename):

`hinges` (R13), `snap_fits` (R14), `connectors` (R15 dovetail/peg/dowel/snap/thread),
`fastener_pockets` (R17 insert + captive-nut), `living_hinges`, `tool_catalog`
(open-end wrench, hex socket, driver bit), `general`.

`feature_lib.list` merges built-in then user (user overrides same `id`).
`save` / `delete` touch only the user store. Import/export is the same JSON.

Shipped working templates: `chamfered_mounting_boss`, `captive_nut_pocket_basic`.

## CommandBus / MCP

Exact ids: `macro.record_start`, `macro.record_stop`, `macro.status`,
`macro.save`, `macro.load`, `macro.run`, `feature_lib.list`,
`feature_lib.get`, `feature_lib.save`, `feature_lib.delete`,
`feature_lib.instantiate`. Registry-generated MCP tools. `sx_query.describe`
includes `feature_library` (ids, categories, recording flag).

## Determinism

- Sorted-key JSON dump; no wall-clock or pointer fields in the file.
- Replay uses F2 + F4 only; no hash-map iteration into the solver.
- `[determinism]` kernel test: dump → parse → dump is identical; two
  instantiates with the same args produce the same resolved step list.
