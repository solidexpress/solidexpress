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

## Sub-moves

- F6-a: fuzzy palette + selection suggestions (`command.search` / `command.suggest`)
- F6-b: keymap table tooltips + chains (finish→Extrude, repeat last, line↔arc)
- F6-c: S-key radial + right-drag flick via InputQueue
- F6-d: `command_ux` suite, MCP parity, confirm_all, critique
