# Rung-17 result

Threaded pneumatic manifold (default ISO: M10×1.5 inlet, 3× M5×0.8 outlets,
Ø6 mm gallery, mounting ears). NPT / other pitches via `inlet_thread` /
`outlet_thread` and optional `*_major_mm` / `*_pitch_mm`.

## Channel check (`manifold.check_channels`)

- Ports: gallery + inlet + outlet_0..2, all connected (zero disconnected, zero
  cross-leak on the declared graph).
- `nozzle_mm` = 0.40 → wall limit `2 * nozzle` = **0.80 mm**.
- Measured `min_wall_mm` = **7.9201 mm** (Walk 18, twice).

## Feature Library (Foundation-11)

All five live: `hinge` (print_in_place_hinge), `snap_tab`, `dovetail`,
`heat_set_insert`, `captive_nut`. Insert/nut recipes read `PrinterFitProfile`
(`press` / `slide` + hole compensation).

## Catalog mate refs (`M4`)

`ptc_m10_straight`, `ptc_m5_straight`, `ptc_m5_elbow`, `hex_plug_m5`,
`hex_plug_m10` each expose `port_axis` (axis) and `seat_face` (plane).
Walk 18 mates M10 inlet + M5 outlet + M5 hex plug via `catalog.insert_and_mate`.

## Hoop stress (`sim.quick.hoop`, Simulator-A)

Working pressure **0.6 MPa** (6 bar), gallery r = **3.0 mm**, thickness =
`min_wall_mm` = **7.9201 mm**.

- Thin-wall hoop σ = p·r/t = **0.227270 MPa**
- Material: PETG (`MaterialRegistry`; tensile/yield used **34.0 MPa**)
- Safety factor = **149.602** (≫ 2)

Closed-form check at nominal gallery wall 9.0 mm / yield 50 MPa: σ = 0.20 MPa,
SF = 250 (Catch2 `[manifold]`).

## Exports (Walk 18)

- `manifold.step`, `manifold.stl`
- Multi-object `manifold.3mf`: **4 objects** (manifold + 3 fittings), `xmlns:sx`

## Tests

- Catch2 `[manifold]` / `[rung17]`: 7 cases / 32 assertions
- Godot `rung17_tests.suite` (tier=ci): 18 checks, 0 failures
- MCP parity: 197 CommandBus names; Godot mcp_parity 341 checks, 0 failures
- Walk 18 twice: 6/6 PASS (step names identical)
- `SX_WALK_JOBS=2 ./tools/confirm_all.sh` → **CONFIRM_EXIT:0**
  (kernel 698 cases / 14123 assertions; Godot 193 suites 0 failed;
  walks 1–18 rc=0 including Walk 18 `6 rows PASS 6`)

## Commands

`manifold.build`, `manifold.check_channels`, `manifold.dims`,
`feature.heat_set_insert`, `feature.captive_nut`, `catalog.insert_and_mate`,
`catalog.fitting`
