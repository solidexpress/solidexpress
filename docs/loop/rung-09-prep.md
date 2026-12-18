# Rung 9 prep — SOLIDWORKS Lesson 2 Assembly (Tutor2)

Analysis only, against `main` after rung 8 #286 + P01 #287 (this cleanup branch).
Source: *Learn SOLIDWORKS Lesson 2: Assembly*,
[au8Vdnw-XyU](https://www.youtube.com/watch?v=au8Vdnw-XyU). Video pixels were
**not** recovered (YouTube bot wall). Locked procedure is 2026 SOLIDWORKS Design
Help Lesson 2 + 2010 Student Guide / instructor workbook 2011. Stills:
[`rung-09-frames/`](rung-09-frames/) (labeled schematics) and
[`index.md`](rung-09-frames/index.md). Where a later dump of the 2009 movie
disagrees, **frames win**.

**Axis map.** Same as rungs 3–8. Front = XY (normal +Z). Extrude **+Z**. Sketch Y
on Front is world +Y (up). Units MMGS.

**Reused parts.** Tutor1 is the rung-3 Lesson 1 solid (`check_rung03.py final`
29/29): 120×120×55, base 30 + boss Ø70×25, hole Ø60, R5 / R1.5, wall **1**,
shell **back** open. No committed `.sxp` goldens. An assembly walk re-walks
rung 3 (or a kernel fixture) and `insert_sxp`.

## Locked values

| Item | Locked value | Frame / source |
|---|---|---|
| New document | Part for Tutor2; later **New Assembly** | [06-asm-insert.jpg](rung-09-frames/06-asm-insert.jpg) |
| Sketch | Front, Center Rectangle from origin, **120 × 120** | [01-t2-base.jpg](rung-09-frames/01-t2-base.jpg) |
| Base | Extrude Blind **90** | 2026 Creating the Base Feature; brief bbox |
| Fillet | **Four vertical corners**. **R5** (2009 video / 2010 guide / instructor 2011). 2026 help types **R10** — mutant, not a second target | [02-t2-fillet.jpg](rung-09-frames/02-t2-fillet.jpg) |
| Hidden lines | Hidden Lines Visible after fillet (pick back verticals), then Hidden Lines Removed | [03-hidden-lines.jpg](rung-09-frames/03-hidden-lines.jpg); P19 skip |
| Shell | Faces-to-Remove = **FRONT** (+Z, z=90). Thickness **4** | [04-t2-shell.jpg](rung-09-frames/04-t2-shell.jpg) |
| Lip sketch plane | **Front face of the thin wall** (the 4 mm rim at z=90) | Creating a Lip; [05-t2-rim-cut.jpg](rung-09-frames/05-t2-rim-cut.jpg) |
| Convert | Convert Entities: **outer edges** of that rim (lines + fillet arcs) | Creating a Lip step 5 |
| Offset | Distance **2**. Preview first goes **outward**. **Reverse** inward | Completing the Lip steps 1–3 |
| Cut | Blind **20**. Flip side to cut so the band between the two loops is removed on the **outer** face → 2 mm × 20 mm external lip | Completing the Lip steps 5–6 |
| Color | Viewing-only | Changing the Color; out of this rung |
| Insert | New Assembly. Tutor1 left (boss+hole), Tutor2 right (open box) | [06-asm-insert.jpg](rung-09-frames/06-asm-insert.jpg) |
| Mate 1 | Coincident **top back edge of Tutor1** (open-back +Y rim) ↔ **outside edge of the lip on the top of Tutor2** | 2026 Mating the Components; instructor “top back edge”; brief “top edge of tutor2”. [07-mate1-edges.jpg](rung-09-frames/07-mate1-edges.jpg) |
| Mate 2 | Coincident **rightmost faces** | Adding More Mates; [08-mate-faces.jpg](rung-09-frames/08-mate-faces.jpg) |
| Mate 3 | Coincident **top faces** | same |
| Display states | Add a state; Tutor2 Display Mode = Hidden Lines Visible; restore Display State-1 | [09-display-states.jpg](rung-09-frames/09-display-states.jpg); P19 skip |
| Tutor1 size | **120 × 120 × 55** (Lesson 1 video depth 30, not Student Guide 50), wall 1, offset 5 | `check_rung03.py` `PART` |
| Tutor2 bbox | **120 × 120 × 90**, wall 4, cut 20, offset 2 | brief; AABB ignores R5 |
| Nested assembly | Tutor1 sits in/on the lip, tops and right faces coincident, combined height **90** (Tutor2 owns Z) | [10-orientation.jpg](rung-09-frames/10-orientation.jpg) |

**Unpinned (reasoned).**

1. **Fillet R5 vs R10.** 2026 help Creating the Base Feature now types 10. The 2009 movie, 2010 Student Guide, and 2011 instructor workbook type **5**. Brief did not pin it. Lock **R5**. A checker mutant at R10 must fail a volume or inner-opening row, not bbox (AABB stays 120).
2. **Which front.** Shell removes the **+Z** face (the face you look at after Blind 90). Same convention as rung 3 “front = z = 30”.
3. **Lip = external rabbet.** Convert outer + Offset 2 Reverse + Flip-side cut on the outer face removes the 2 mm band, so the open end outer is ~116 for 20 mm then steps out to 120. That step is the lip Tutor1 mates to.
4. **Edge names.** 2026: “top edge of Tutor1” + “outside edge of the lip on the top of Tutor2”. Instructor: “top back edge of Tutor1” + “edge of the lip on Tutor2”. Brief: “top edge of tutor2” + “top back edge of tutor1”. All three name the same pair.
5. **Tutor1 into Tutor2.** Lip-to-mate-with-Lesson-1 plus three coincident mates (edge, right, top) fully defines the pair. Nested (Tutor1 inside the 90 mm box) keeps combined AABB **120 × 120 × 90**. Boss-out (Tutor1 sticking +Z) would grow Z; that is a mutant.

## 1. Demands (source order)

1. **New part, MMGS.** Front plane. Center Rectangle 120×120 at the origin. Smart Dim both sides. Fully defined. ([01-t2-base.jpg](rung-09-frames/01-t2-base.jpg))
2. **Extrude Blind 90.** OK. bbox 120×120×90, Z 0..90.
3. **Fillet R5** on the four vertical corners. Hidden Lines Visible so the back two are pickable, then Hidden Lines Removed. ([02-t2-fillet.jpg](rung-09-frames/02-t2-fillet.jpg), [03-hidden-lines.jpg](rung-09-frames/03-hidden-lines.jpg))
4. **Shell** thickness 4, remove the **front** face. Open box, 4 mm rim. ([04-t2-shell.jpg](rung-09-frames/04-t2-shell.jpg))
5. Zoom a corner. Select the **front thin-wall face**. Extruded Cut (sketch opens on that face). **Convert Entities** (outer edges). Click the face again. **Offset Entities 2**, Reverse inward. ([05-t2-rim-cut.jpg](rung-09-frames/05-t2-rim-cut.jpg))
6. Exit Sketch. Cut **Blind 20**. Flip side to cut if the preview is inward. Material between the two loops is removed on the outer face. Trimetric.
7. Color (viewing). Save `tutor2`.
8. **New Assembly.** Insert Tutor1 and Tutor2 beside each other. ([06-asm-insert.jpg](rung-09-frames/06-asm-insert.jpg))
9. **Mate** coincident: Tutor1 top-back edge, Tutor2 lip outer top edge. Drag Tutor2 to see leftover DOF. ([07-mate1-edges.jpg](rung-09-frames/07-mate1-edges.jpg))
10. Coincident **right faces**. Coincident **top faces**. Save. ([08-mate-faces.jpg](rung-09-frames/08-mate-faces.jpg))
11. Display Pane → Add Display State → Tutor2 Hidden Lines Visible. Restore Display State-1. ([09-display-states.jpg](rung-09-frames/09-display-states.jpg))

## 2. Gap critique

Grep / read on this tree (rung 8 merged). HAVE = the named tool does this step.

- **Sketch / extrude / fillet / shell:** HAVE (rungs 2–5). Center Rectangle, Blind, edge fillet, Shell with Faces-to-Remove.
- **Convert + Offset:** HAVE for lines, full circles, and circular arcs (rungs 3 and 7, WP-S1). Reverse exists. The **gap** is using them on the **4 mm-wide shelled rim** (thin face pick + filleted-rectangle outer loop as the convert set) and Cut Blind 20 with Flip side on the outer band.
- **New Assembly / Insert / Float / Fix:** HAVE (rung 8). One `.sxp` at a time.
- **Mates:** kernel `plane_coincident`, `plane_parallel`, `concentric`, `tangent`, `fastened`, `fixed`. **No edge-to-edge coincident.** Mate 1 is the stop. Mates 2–3 are face `plane_coincident` (HAVE).
- **Hidden-line / display states:** MISSING (visual-survey #15; no instance display-mode table). P19 skips both.
- **3MF of instances:** sidecar JSON (F10 owns native instance transforms). Walk 8 already exports a sidecar the checker prefers.

| # | Demand | Mark | What the code does |
|---|---|---|---|
| 1 | Front 120×120, Blind 90 | HAVE | Same path as the Lesson 2 box / Tutor1 base. Type 90. |
| 2 | Fillet four verticals R5 | HAVE | Edge-pick fillet. Zoom so the four Z-edges are the hits, not the rim. |
| 3 | Hidden Lines Visible / Removed | **MISSING** | No dashed hidden-line style. P19 skip WP1. Walk uses Iso / key 7. |
| 4 | Shell front, 4 | HAVE | `strip:shell`, Faces-to-Remove = +Z, thickness 4. Same as Tutor1 back-open, other face. |
| 5 | Convert outer of the **narrow** rim + Offset 2 Reverse | PARTIAL | Tools exist. Thin-face pick + mix of lines and R5 arcs on a 4 mm band is unproven. **Named-tool stop** for the lip. |
| 6 | Cut Blind 20, Flip side, band between loops | PARTIAL | Cut Blind HAVE. Flip-side-to-cut on a frame region (not a disk) is the same contour-chip problem as other cuts. |
| 7 | Color | SKIP | Viewing. P19 WP3. |
| 8 | New Assembly, insert two `.sxp` | HAVE | Rung 8 File → New Assembly, Insert Components. |
| 9 | Edge coincident (lip) | **MISSING** | No `MateType` for two edges. First hard assembly stop. |
| 10 | Face coincident right + top | HAVE | `plane_coincident`, oppose-normals, Flip. |
| 11 | Display states | **MISSING** | P19 skip WP2. |

**Readiness.** A named-tool click-through of Tutor2 **as a part** gets through base, fillet, and shell with HAVE tools. It **stops at the rim Convert+Offset** if the thin-face pick or the outer-loop convert set fails. The assembly **stops at mate 1** (edge coincident). Face mates 2–3 and insert are already rung-8 machinery.

**Risks, largest first.**

- **No edge coincident.** Substituting two faces for mate 1 is a different lesson. WP9 must add edge-to-edge or the walk cannot click the tutorial’s first mate.
- **Narrow rim.** The 4 mm face is easy to miss; zoom/frame onto the target before the pick (standing test-design rule). Convert of a filleted rectangle must emit four lines + four arcs (or a chain), not a construction rectangle of wrong size.
- **Flip side.** Completing the Lip warns the cut may go inward. The band between Convert and Offset must be the **outer** 2 mm. A contour-chip / Flip default that cuts the cavity is a mutant (inner opening 116 the full 86 mm depth).
- **Fillet R10 mutant.** Typing the 2026 help 10 instead of 5 still yields bbox 120×120×90. Volume / inner-opening probes must catch it.
- **Hidden-line / display states.** Out of P19. Do not block the walk on them.
- **Tutor1 fixture.** Re-walk rung 3 or a kernel replica; do not commit a golden `.sxp`.

## 3. Checker numbers (prep; replica in WP4/WP10)

`PART` lives in `check_rung09.py` only. Prep digits are analytic; WP4’s OCCT 8.0.1 replica of the kernel calls replaces volume if it differs by more than 0.2 %. Band 1 % until the replica, then 0.5 % like rung 5.

| Key | Value |
|---|---|
| `SIDE` | 120 |
| `H` | 90 |
| `R` | 5 |
| `WALL` | 4 |
| `OFFSET` | 2 |
| `CUT` | 20 |
| `OPEN` | `+Z` |

**t2_base.** Box 120×120×90. Volume **1 296 000**. min `(−60,−60,0)`, max `(60,60,90)`.

**t2_fillet.** Four vertical R5. Removed \(4(1-\pi/4)R^2 H = 1931.4\). Volume **1 294 069**. AABB still 120×120×90.

**t2_shell.** Remove +Z, thickness 4. Inner XY ±56, inner Z 4..90. Analytic cavity \(112\times 112\times 86 = 1 078 784\) on a sharp box (fillets change it). Replica locks `VOLUMES["shell"]`.

**t2_rim_cut / final.** Outer 2 mm × 20 mm band removed. Open-end outer ~116 for Z 70..90, then 120. AABB still **120 × 120 × 90**. Replica locks `VOLUMES["final"]`.

**asm_insert.** Two instances, no mates required. Counts Tutor1=1, Tutor2=1.

**asm_mates.** Three coincident mates. Nested: combined AABB **120 × 120 × 90**. Mutant boss-out fails `bbox` Z.

**export / floor.** Sidecar JSON + 3MF. Headless Godot floor row like walks 7–8.

Walk 9 subsection checkpoints (each loads on its own; full-chain confirm stays from row 1):

`t2_base`, `t2_fillet`, `t2_shell`, `t2_rim_cut`, `asm_insert`, `asm_mates`, `export`, `floor`.

## 4. SolidExpress mapping (click path)

| # | Lesson step | SolidExpress | Checkpoint |
|---|---|---|---|
| 1 | New part, Front, Center Rectangle 120×120 | File → New. Datum Front / ground sketch. `rail:Rect` variant Center, origin, `(60,60)`. Smart Dim 120, 120. DOF 0 | |
| 2 | Blind 90 | Extrude New, Blind, type **90** | `t2_base` |
| 3 | Fillet R5, four verticals | Fillet, Radius 5, four Z-edges (zoom first). Skip HLV | `t2_fillet` |
| 4 | Shell front 4 | Bottom/Front so +Z is pickable. `strip:shell`, thickness 4, click z=90 face | `t2_shell` |
| 5 | Convert + Offset 2 Reverse on the rim | Zoom the rim. Click the 4 mm front face. Sketch / Extrude Cut. `rail:Convert` outer loop. `rail:Offset` 2, Reverse, OK | |
| 6 | Cut Blind 20, Flip if needed | Distance 20, Flip so the **outer** band is the cut | `t2_rim_cut` |
| 7 | New Assembly, insert both | File → New Assembly. Insert `tutor1.sxp`, `tutor2.sxp` | `asm_insert` |
| 8 | Mate 1 edges | Mate coincident, two **edges** (WP9) | |
| 9 | Mate 2–3 faces | `plane_coincident` right, then top | `asm_mates` |
| 10 | Save / export / Godot | Save As, sidecar + 3MF, headless | `export`, `floor` |

Display states and hidden-line are documented, not walked (P19).
