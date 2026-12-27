# SolidExpress training ladder (SolidWorks sources)

Prepared 2026-10-01 (CT) as an out-of-repo plan; moved into the repo in
Stage 1 step 11. Pass criterion and per-rung source / features /
extractability / pass checks below are the original text. Status:
rungs 1–8 **Done** (merge shas in the table). Baseline when this was
written: SolidExpress 0.0.12 recut (PR #44).

## Pass criterion (every rung)

> **Pass** = the part can be fully rebuilt in SolidExpress by following the
> source's own steps. The exported 3MF bounding box and the rung's key dimensions
> match the source within **±0.2 mm**. The critique score is **≥ 9**.

Each rung has a `rung-NN-*/GAPS.md`. That file lists the exact source steps, what
SolidExpress can and cannot do for each step, and the acceptance tests the critic
runs. A rung moves to **Done** only when all three pass conditions hold on one
build, in one critique, with no rework between steps.

Extractability rule: a source is admitted only if its construction steps
**and** dimensions can be recovered as text. That means a PDF with text, numbers
in the figures, or spoken narration we could transcribe (YouTube auto-captions
pulled with `yt-dlp`). Rejected candidates are listed at the end.

---

## Done

| Rung | Source | Merge | Date |
|---|---|---|---|
| 1 | UBC ECE ELEC391 Ex 1–2: hex nut + simple wrench | `7c0288ff` (#239) | 2026-10-09 |
| 2 | Student's Guide Lesson 2 box | `fb627c4c` (#246) | 2026-10-11 |
| 3 | SOLIDWORKS Lesson 1 Parts (Tutor1) | `44d149a3` (#252) | 2026-10-14 |
| 4 | Pano Central hex key (sweep) | `f03968f7` (#256) | 2026-10-15 |
| 5 | UBC Ex 3 pipe section | `8bd01c33` (#270) | 2026-10-16 |
| 6 | Fully Defined revolve & sweep candlestick | `24a8306c` (#275) | 2026-10-17 |
| 7 | CAD CAM Tutorial combination spanner | `4d16894c` (#280) | 2026-10-19 |
| 8 | UBC Ex 4 pipeline assembly | `2ce9118c` (#286) | 2026-12-18 |

History before the ladder (shop-tool wrench critiques, not ladder rungs):

| Critique | Build | Score | Note |
|---|---|---|---|
| sx-004 / -retest | 0.0.4 | — | first binary; test-plate 3MF only, no CRITIQUE.md |
| sx-005 / -recut | 0.0.5 | 1 | shop-tool critique basis established |
| sx-006 | 0.0.6 | 3 | |
| sx-008 | 0.0.8 | 5 | hex + params + 3MF the first real step |
| sx-009 | 0.0.9 | 5 | |
| sx-010 / -recut / -redo | 0.0.10 (#32/#33) | 5 → 7 → 8 | hole/fillet/hex-by-expression |
| sx-011 | 0.0.10 #42 (PR #34) | 8 | open-profile Extrude honest; chamfer lost |
| sx-012 | 0.0.10 #43 (PR #35) | **9** | chamfer + named `extrude N` from a sketch (only time sketch→solid worked) |
| sx-013 | 0.0.11 (PR #36) | 8 | sketch→extrude regressed |
| sx-014 | 0.0.11 recut (PR #37) | 7 | `Failed to add sketch` |
| sx-015 | 0.0.11 recut (PR #38) | 6 | |
| sx-016 | 0.0.11 recut (PR #39+#40) | 8 | |
| sx-017 | 0.0.12 (PR #41) | 8 | hex through-cut + resize remap |
| sx-018 | 0.0.12 recut (PR #42+#43) | 7 | TriBall Esc fixed; through-cut regressed to a 1.5 mm pocket |
| sx-019 | 0.0.12 recut (PR #44) | 8 | through-cut back; no hex edit panel; AF/resize unclamped |

Takeaway: sixteen critiques scored a *box plate with a hex hole*. None
rebuilt a source's wrench. The ladder replaces that with "follow a named
tutorial step by step".

---

## Rungs

### Rung 1 — UBC ECE ELEC391 Exercise 2: Simple Wrench (+ Exercise 1 hex nut)

- **Title:** *SolidWorks & Tinkerine 3D Printing Tutorial — ELEC391*, Engineering
  Services, Dept. of ECE, University of British Columbia. Exercise 1 "Basic Hex Nut",
  Exercise 2 "Simple Wrench".
- **URL:** https://people.ece.ubc.ca/~eng-services/files/tutorials/SolidWorks%20&%203D%20Printing%20Tutorial-R1.pdf
  (verified: curl 200, 3,605,811 bytes, `%PDF-1.5`. Local copy
  `docs/loop/` / rung-01 worktree `ubc.pdf`, text `ubc.txt`, figures `img/`).
- **Source type:** university course (written, with screenshots; not a video).
- **Features required:** sketch on a plane; polygon (6 sides) with center-to-flat
  dimension; circles; tangent lines; Smart Dimension; multi-contour Extruded
  Boss; sketch on a model face; 3-point center rectangle at 45°; Midpoint
  relation; Trim Entities; Extruded Cut **Up To Surface**; Straight Slot; blind
  cut 2.5 mm; fillets 10 mm (concave head–shaft) and 1 mm (face edge sets).
- **Extractable:** yes. Steps are in the PDF text. Dimensions are in the
  figures: Ø20 / Ø45 / 200 / Ø10 / 20 / 45° / R5 / 150. Read and recorded in
  `rung-01-ubc-wrench/GAPS.md`. One position (grip-slot X) is not dimensioned
  in the source; noted in GAPS.
- **Key checks:** wrench 3MF bbox **232.5 × 45 × 10**. Jaw opening **20.0** at
  45°. Nut bbox **23.094 × 20 × 7.5**.
- Gaps and acceptance tests: `docs/loop/` / rung-01 `GAPS.md`.

### Rung 2 — SOLIDWORKS *Student's Guide to Learning SolidWorks Software*, Lesson 2 "Basic Functionality" (box)

- **URL:** https://www.solidworks.com/sw/docs/student_wb_2011_eng.pdf (verified:
  WebFetch returned the full text; curl `--http1.1` 200, 3,724,324 bytes). Official Dassault
  Systèmes SolidWorks Corp. document PMS0119-ENG.
- **Part:** 100 × 60 rectangle (first set to 65, then edited to 60), extruded
  Blind 50. R10 fillet on the 4 corner edges as **one feature**. **Shell 5 mm**
  with the top face removed. A Ø10 circle sketched **on the right side face**,
  located 25 / 40 from the edges, then Extruded Cut **Through All**.
- **Why harder than rung 1:** it is the first rung with a **Shell**. The cut is
  sketched on a **side (vertical) face**, not the top, and must go Through All
  across a hollow part. Editing a driving dimension (65 → 60) must regenerate
  the fillets, the shell and the cut downstream.
- **New features:** shell (face to remove + thickness), side-face sketch, Through
  All, multi-edge single fillet feature, dimension edit + full regen.
- **Extractable:** yes, fully. All numbers are in the PDF text.
- **Pass checks:** bbox 100 × 60 × 50; wall 5.0 ±0.2; open top; Ø10 hole through
  both side walls at 25/40.

### Rung 3 — SOLIDWORKS official video "Tutorial – Learn SOLIDWORKS Lesson 1: Parts" (Tutor1)

- **URL:** https://www.youtube.com/watch?v=dQMS8KuDGoM (verified via YouTube
  oEmbed: author **SOLIDWORKS**, 4:06, uploaded 2009-11-02). Follows the built-in
  *Getting Started → Lesson 1 – Parts* tutorial.
- **Part (from narration):** center rectangle 120 × 120 on the Front plane,
  extruded 30. On the front face, a Ø70 circle boss 25 deep. On the boss face,
  **Offset Entities 5 mm inward**, then cut **Through All**. R5 fillets on the
  4 corner edges plus the front face. R1.5 on the narrow front circular face.
  **Shell 1 mm** removing the back face. Then a section view.
- **Why harder than rung 2:** a boss built on a face, Offset Entities (a sketch
  derived from model edges), fillets chosen **by face** (all of its edges), and
  a 1 mm shell that leaves thin walls behind fillets. Fillet then shell order
  matters.
- **New features:** sketch on a boss face, offset entities, through-all cut
  inside a boss, face-based fillet selection, thin shell after fillets.
- **Extractable:** yes. The narration speaks every dimension.
- Note: the Student's Guide Lesson 3 uses a 50 mm base depth for Tutor1, but
  the video narrates **30**. Follow the video and record which one you used.

### Rung 4 — "Solidworks Hex Key using Swept Boss" (Pano Central) — hex key for 3D printing

- **URL:** https://www.youtube.com/watch?v=8IfR-YH6Ghw (verified oEmbed: author
  *Pano Central*, 7:33, 2017-03-22).
- **Part (from narration):** MMGS. Polygon 6 sides on the Front plane from the
  origin, **7.65 mm** across (the narrator undersizes from 8 mm on purpose for
  print shrink), with one vertex pair made vertical. A path sketch on the Right
  plane with a horizontal leg of **37**, a vertical leg of **94**, and an
  **Ø30** tangent bend arc (trim to closest), legs as construction then
  re-drawn. Then **Swept Boss/Base** (profile + path).
- **Why harder than rung 3:** the first non-extrude solid. It needs two sketches
  on perpendicular planes, a profile that must pierce the path, and a
  tangent arc in the path. It is a real shop tool with print clearance
  stated on camera (spiritual twin of SolidExpress's `jaw_af+clearance`).
- **New features:** sweep (profile + path), sketch on a second datum plane,
  tangent arc, construction geometry, polygon orientation relation.
- **Extractable:** yes. The narration speaks 7.65 / 37 / 94 / 30. One step needs a frame
  check before promotion: whether "7.65" is across flats or across corners
  (the narrator says "width from this end to this end" on an inscribed-circle
  polygon). Treat it as across flats unless frames say otherwise.

### Rung 5 — UBC ECE ELEC391 Exercise 3: Pipe Section (same PDF as rung 1)

- **URL:** same as rung 1 (verified). Pages 12–16 of the PDF.
- **Part:** Ø150 circle extruded **250**. **Shell 10** removing **both** end faces.
  A flange Ø225 × 10 boss on one end. A Ø130 bore sketch, then one Ø10 hole
  94 mm from center, made into a **Circular Sketch Pattern, 8 instances / 360°**,
  cut through the flange. Then **Mirror** all 4 features about the plain end
  face. Re-shell the mirrored half. **5 mm fillets** on the flange inside and
  outside diameters.
- **Why harder than rung 4:** pattern and mirror of features, and the tutorial's
  own lesson that **feature order** changes the result (the mirror does not
  carry the shell). It is the first rung where history-order edits must
  regenerate correctly.
- **New features:** cylinder from a sketch, shell with multiple faces removed,
  circular sketch pattern, Mirror (features about a face), feature-order
  semantics, fillets on circular edges.
- **Extractable:** yes. Text plus figure (Ø150 / 250 read from the step-1 figure).
  Expected bbox **225 × 225 × 520**
  (2 × (250 + 10)). Confirm against the figure when the rung opens.
- Printable at a reduced scale only (520 mm long). The critic may scale the
  whole part ×0.25 and check ratios.

### Rung 6 — "SolidWorks Tutorials – Revolve & Sweep" (Fully Defined) — official built-in *Revolves and Sweeps* candlestick

- **URL:** https://www.youtube.com/watch?v=m7GuVfPN164 (verified oEmbed: author
  *Fully Defined*, 15:56, 2024-06-27). The video narrates the SOLIDWORKS built-in
  tutorial *Basic Techniques → Revolves and Sweeps* (official help page exists:
  https://help.solidworks.com/2025/English/swconntutorial/t_tut_revolve_createsweep.htm,
  but its body is JS-rendered and could not be read by fetch).
- **Part:** a revolved candlestick body. The profile uses lines and arcs:
  narrated dims 90 / 20 / 20, R10, ~150, 40, R60, 60, R150, 65, 20. Revolve
  360° about a centerline. A handle swept along a path (ellipse section in the
  official version), offset 10. A Ø30 cut 25 deep with a **15° draft**.
- **Why harder than rung 5:** the first **revolve**. Arcs with tangency and
  relations must be fully defined. It has a sweep with a non-circular section
  and a **draft** on a cut.
- **New features:** revolve about a centerline, arc/tangent relations, sweep with
  a custom section, draft-angle cut.
- **Extractable:** mostly. Most dimensions are spoken. A few are "as shown" and
  need frame grabs. Do not promote to Current until a frame-grab pass fills
  those in.

### Rung 7 — "How to Sketch Combination Spanner in Solidworks" (CAD CAM Tutorial by Mahtabalam)

- **URL:** https://www.youtube.com/watch?v=RZB8m9li098 (verified oEmbed, 9:19,
  2016-08-01).
- **Part (from narration):** ellipse handle along a centerline at **17°**. Ring
  end Ø33 with two hexagons of 25 (12-point box end via trim). Open end sized
  with a 10 mm gap. Overall center distance **240**. Head extruded **Mid Plane
  10**, handle Mid Plane **6**. End fillets 30 / 20. Offset Entities 5 mm, then
  cut 1 mm deep for the handle recess, with 3 mm fillets. **Mirror** the recess
  + fillet about the Front plane. 1 mm fillets on all edges.
- **Why harder than rung 6:** a true combination wrench. Two different head
  types, a 12-point box end from two rotated hexes, mixed thickness (mid-plane
  10 vs 6), a recess on both faces by mirroring, and many fillet sets.
  This is the shop-tool "graduation" part.
- **New features:** ellipse, angled construction, two-hex 12-point trim,
  mid-plane extrude, multi-thickness bodies merged, mirror features about a
  plane, offset-entity recess.
- **Extractable:** **partially.** Dimensions are spoken but some are ambiguous
  ("assign distance 60 mm 55 mm 50 mm"). **Conditional rung:** it
  needs a frame-grab pass to pin the ambiguous dims, or it gets swapped out
  (see alternates).

### Rung 8 — UBC ECE ELEC391 Exercise 4: Pipeline Assembly (same PDF) — first assembly

- **URL:** same as rung 1 (verified). Pages 17–22.
- **Content:** insert the hex nut (rung 1, Ex 1), the wrench (rung 1, Ex 2) and
  the pipe section (rung 5). Build an in-context **revolved pin**. Copy to 2
  pipes, 16 nuts and 8 pins. Concentric / Coincident / Lock mates. Finally,
  **mate the wrench jaw to a nut flat**.
- **Why harder than rung 7:** multi-part, references between parts, and mates.
  It proves the rung-1 jaw actually fits the rung-1 nut. It reuses three
  earlier rungs, so regressions show up here.
- **New features:** assemblies, mates (concentric/coincident/lock), in-context
  part, revolve, component copy.
- **Extractable:** yes for the procedure. The pin profile dims are in a figure;
  read them when the rung opens.

---

## Next (needs Andy's pick)

Stage 2 already picked the order (Andy, Dec 17, 2026). Next rungs after F1–F4:

| Order | Pass | Kind | Status |
|---|---|---|---|
| 5 | **R9 Tutor2 assembly** | Rung | Planned (after F1–F4) |
| 12 | **R10 Clearance gauge** (old 12) | Rung | Done (`cursor/rung-10-clearance-gauge-20261225`) |
| 13 | **R11 C-clamp, printable** (old 10) | Rung | In progress (`cursor/rung-11-c-clamp-20261226`) |
| 14 | **R12 Needle-nose pliers** (old 11) | Rung | Gate green on `cursor/rung-12-pliers-20261226` (not merged) |

R9 source: SOLIDWORKS "Learn SOLIDWORKS Lesson 2 Assembly" (Tutor2),
https://www.youtube.com/watch?v=au8Vdnw-XyU (narrated with dims, official).
Prep: `docs/loop/rung-09-prep.md`, `docs/loop/rung-09-plan.md`.

---

## Foundation-first order after rung 8 (approved by Andy, Dec 17, 2026)

One pass at a time, one agent per pass. Full list: `docs/plan/ROADMAP.md` Stage 2.

| Order | Pass | Kind | Status |
|---|---|---|---|
| 1 | Stage 1 steps 1–12 (12 steps incl. 10K kernel splits) | Foundation cleanup | In progress (this step is 12 of 12) |
| 2 | F1 Kernel honesty (bounded fuzz, LM retry, failing ids) | Foundation | Planned |
| 3 | F2 ExactValue (one number/unit/fraction parser) | Foundation | Planned |
| 4 | F3 Diagnostics UI (named failures, red highlight) | Foundation | Planned |
| 5 | F4 Stable refs + SelectByRule | Foundation | Planned |
| 6 | R9 Tutor2 assembly | Rung | Planned |
| 7 | F5 MCP server + verify | Foundation | Planned |
| 8 | F6 Command UX (palette, keymap chains, radial menu) | Foundation | Planned |
| 9 | F7 Handles (DragRuler, Press-Pull, triad) | Foundation | Planned |
| 10 | F8 Splines + exactness II | Foundation | Planned |
| 11 | F9 AKI: assembly kinematics and interference | Foundation | Planned |
| 12 | F10 Print foundation (Profile, PrintChecks, materials, 3MF) | Foundation | In progress (`cursor/foundation-f10-print-3mf-20261225`) |
| 13 | R10 Clearance gauge → calibrated Profile (old 12) | Rung | Done (`cursor/rung-10-clearance-gauge-20261225`) |
| 14 | R11 C-clamp, printable (old 10) | Rung | In progress (`cursor/rung-11-c-clamp-20261226`) |
| 15 | R12 Needle-nose pliers (old 11) | Rung | Gate green on `cursor/rung-12-pliers-20261226` (not merged) |
| 16 | Sim A: stability, Jolt drop, motion over AKI, quick checks | Simulator | Planned |
| 17 | F11 Custom features + macros | Foundation | Planned |
| 18 | R13 Print-in-place hinge | Rung | Planned |
| 19 | F12 Split op + in-context multi-part | Foundation | Planned |
| 20 | R14 Snap-fit enclosure | Rung | Planned |
| 21 | R15 Multicolour split + Print workspace | Rung | Planned |
| 22 | R16 Print-in-place planetary gearbox | Rung | Planned |
| 23 | R17 Threaded manifold | Rung | Planned |
| 24 | R18 Gravity rung | Rung | Planned |
| 25 | Sim B (core, then B-plus) | Simulator | Planned |
| 26 | R19 Sell-ready pack + versions | Rung | Planned |
| 27 | Sim C1, C3, C4, C2 | Simulator | Planned |

---

## Alternates / rejected candidates

| Candidate | URL | Verdict |
|---|---|---|
| GrabCAD "Solidworks Tutorial #139 How to Make a Wrench Design" (Solidworks Easy Design) | https://www.youtube.com/watch?v=BQHlLw5bRH8 | **Rejected**: music only, no spoken steps or dims (confirmed in the earlier notes; oEmbed resolves) |
| SOLIDWORKS official "Beginners Guide to SOLIDWORKS" needle-nose pliers series (Nick Laister) | https://www.youtube.com/watch?v=qjtYqxNpj50 (+ W-7UGc8uDTc, vDJrohlryS4, zjMe-0NmoqY, XcOzOMelEyc) | **Rejected for now**: narrated, but almost no dimensions are spoken (0–11 numeric tokens per video). Steps are clear; sizes are not extractable without frame grabs. Strong official shop-tool alternate if frames are pulled |
| Scoilnet "Introduction to Sweep – Allen Key part (A)" | https://www.scoilnet.ie/uploads/resources/40472/40331.pdf | **Alternate to rung 4**: steps are in the text (WebFetch), but every dimension is in a figure. Box curl got 403, so the figures were not read |
| Cudacountry "Socket" (SW14) | https://www.cudacountry.net/assets/applets/sw14_socket_jss.pdf | **Rejected**: not a mechanic's socket (a plastic trapezoid part with a Ø35.5 hole) |
| SOLIDWORKS "Learn SOLIDWORKS Lesson 2 Assembly" (Tutor2) | https://www.youtube.com/watch?v=au8Vdnw-XyU | Alternate to rung 8 (narrated with dims, official). Not chosen because UBC Ex 4 reuses the rung-1 wrench + nut. Now **R9**. |
| CAD CAM Tutorial "C-Clamp Parts and Assembly" | https://www.youtube.com/watch?v=H-kwYx8wOHc | Post-ladder candidate (narrated, ~99 numeric tokens, multi-part + assembly). Not checked in detail. Now **R11**. |
| Design-table videos (SolidProfessor frwLg3Pwbvw, TriMech Ln-tbae-v2M) | — | Rejected as rungs: feature demos with no part dimensions. SolidExpress's AF 10/12/14 configs are covered by its own critique rubric |
| SOLIDWORKS Help online tutorials (help.solidworks.com `swconntutorial`) | e.g. …/t_tut_revolve_createsweep.htm | URL resolves (200) but the body is JS-rendered. Fetch saw no steps, so it is not usable as the step source; narrated walkthroughs are used instead |
| Allen-key videos qvCE8Pag78w (TecnisiaCAD), wqGDErTBsJY, VGx9_Pg1ZT4 | — | Not chosen: thin narration (qvCE8Pag78w, 585 words) or no captions |
| Bottle opener / knurled knob / 12-pt socket videos (A8dtv-X2dcs, abPuVrWK7Ow, XdDeYFuFCPM, OTKeJgD7psI, foyuzfcPS2M, UZfW8t85M3s, 7hOqDy1dz3Y, S0qhkHBPyMY) | — | **Rejected**: no captions/narration available, so steps are not extractable |
