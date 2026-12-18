# Pipeline assembly: two pipes, 16 nuts, 8 pins, one wrench

Goal: build UBC ELEC391 Exercise 4 (SolidWorks & Tinkerine 3D Printing Tutorial, pages 20–25) with clicks only — File → New Assembly, Insert Components for the hex nut, flanged pipe and wrench, Insert → New Part for an in-context pin (Front R10 head, Ø10×35 shank, R10 tail, Revolve 360), Ctrl+C / Ctrl+V to **2 / 16 / 8 / 1**, then concentric + coincident + tangent mates. The finished stack passes `check_rung08.py final` **10/10**.

## Steps

1. **File → New Assembly.** Empty assembly, origin planes, mmgs.
2. **Insert → Components…** Open `nut.sxp`, then `pipe.sxp`, then `wrench.sxp`. First insert is auto-Fixed.
3. **Insert → New Part.** Pick the **Front** origin plane. **Line** the axis (0, 0) → (0, **55**). **Arc** R**10** from the tail pole to (10, 10). **Line** the shank (10,10)–(5,10)–(5,45)–(10,45). **Arc** R**10** back to the head pole. **Select** the axis. Finish bar **Revolve** 360°. Unselect **Edit Component**.
4. Select the pipe, **Ctrl+C** **Ctrl+V** (2). Nut ×15 pastes (16). Pin ×7 pastes (8). Wrench stays 1.
5. **Float** every instance, **Fix** pipe 1. **Add mate** **concentric** on both pipe bores. **plane_coincident** on the flange outer faces so the joint sits at Z = 260. **concentric** on the +Y Ø10 holes.
6. For each of the 8 bolt holes: pin concentric in the hole, nut concentric + coincident on each flange back, pin collar coincident to the outer nut.
7. Wrench: bottom coincident to the flange back, inner jaw coincident to a nut flat, head curve **tangent** to the nut side.

Film: pipeline.

## Pending publish

The website card stays off the live Release list until `pipeline.webm` is on `demo-movies`. Do not add the id to `published-demos.json` or `demo-catalog.json` before that. After the webm and vtt are rendered outside the tree:

```
gh release upload demo-movies -R solidexpress/solidexpress --clobber pipeline.webm pipeline.vtt
SX_MOVIES_OUT=/tmp/sx-movies SX_SKIP_UPLOAD=1 scripts/sx-publish-demo-movies pipeline
```

Then a person who can upload decides whether to put it on the homepage (`website.home`); every `website` film is on the features page. `website/features.html` renders `demo-catalog.json` ∩ the live Release list; it needs no markup change.
