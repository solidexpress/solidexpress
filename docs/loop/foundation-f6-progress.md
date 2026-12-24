# Foundation F6 — Command UX (palette, keymap chains, radial)

Pass P21. Branch `cursor/foundation-f6-command-ux-20261224` from
`cursor/foundation-f5-mcp-server-20261224`. No PR. Do not merge. Do not edit
`docs/plan/STATUS.md` or `VERSION`.

Sources: ROADMAP F6; Stream 2 Q3/Q7; `docs/plan/mcp-parity-template.md`.

## Finding: F vs Frame

Walks 1–9 and `orbit_camera` use **F / Home** as zoom extents (`view.fit`).
Rebinding F to the command palette would fail those walks. Palette live key is
**`/`** (and CommandBus `command.palette`). F stays Frame. Slash is ignored in
text/number fields.

## Sub-moves (landed)

- F6-a: `command.search` / `command.suggest` / `command.palette`; `/` opens
  PanelLayout palette; F stays `view.fit`.
- F6-b: `Keymap` from `CommandRegistry.TABLE`; rail/HUD/strip tooltips;
  `command.repeat` + line↔tangent arc via `sketch.tool.arc` on an open chain.
- F6-c: S-key pie `MarkingMenu`; short right-drag `radial.flick` via InputQueue
  (orbit still starts after 56 px).
- F6-d: `command_ux` 41/0; `mcp_parity` 132/0; kernel 554/0; lint 178.
- Enter steal: `command.repeat` yields when fillet/chamfer/hole wait for
  Enter; finish-sketch pending clears on other verbs. RMB flick band 28–56 px
  so 12–22 px jitter stays context menu (film_candlestick extra Shell).

## Sub-moves

- F6-a: fuzzy palette + selection suggestions (`command.search` / `command.suggest`)
- F6-b: keymap table tooltips + chains (finish→Extrude, repeat last, line↔arc)
- F6-c: S-key radial + right-drag flick via InputQueue
- F6-d: `command_ux` suite, MCP parity, confirm_all, critique
