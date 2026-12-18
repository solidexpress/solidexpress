#!/usr/bin/env python3
"""Instrumented replay of walk 1 row N21b from ckpts/N21.sxp (the nearest checkpoint).

Read-only diagnostics: logs the camera, badge/dim rects, the 9 wall samples,
and for each sample what the pointer hits, plus an X screen grab after each click.
usage: probe_n21b.py OUT DISPLAY PORT
"""
import json, subprocess, sys, time
from pathlib import Path
sys.path.insert(0, "/tmp/sx-wt-n21b/tools")
from walk.app import WalkApp  # noqa
import walk.registry as registry

out, disp, port = Path(sys.argv[1]), sys.argv[2], int(sys.argv[3])
w = WalkApp(out, port, Path("/tmp/sx-wt-spanner/tools/godot/godot"), disp, False, True, None,
            "1280x800", registry.RUNG1, False, False)
log = open(out / "probe.jsonl", "w")
def L(tag, **kw):
    kw["tag"] = tag; kw["t"] = time.time()
    log.write(json.dumps(kw) + "\n"); log.flush()
    print(tag, json.dumps(kw)[:300], flush=True)
def grab(name):
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "x11grab", "-video_size", "1280x800",
                    "-i", disp, "-frames:v", "1", str(out / f"{name}.png")])
def snap(tag):
    st = w.d.state(filter="camera,selection,hover,status,panels")
    L(tag, camera=st.get("camera"), sel=st.get("selection"), hover=st.get("hover"), status=st.get("status"))

w.launch()
try:
    # Same path as the cut subsection: File>New, open jaw.sxp golden, re-enter the sketch, run A9..N21.
    from walk.subsections import _reenter_sketch
    w.file_new("ok"); w.d.wait_idle(frames=2)
    w.d.call("open_path", path="/tmp/sx-wt-n21b/tools/walk/goldens/rung01/jaw.sxp"); w.d.wait_idle(frames=4)
    _reenter_sketch(w)
    for rid, nxt in (("A9", "L4"), ("L4", "N1a"), ("N1a", "N21"), ("N21", "N21b")):
        w.run_row(rid, nxt)
    grab("p00-restored"); snap("restored")
    w.click("rail:Select")
    L("has_fit_sketch", has=hasattr(w, "fit_sketch"))
    if hasattr(w, "fit_sketch"):
        w.fit_sketch(); w.d.wait_idle(frames=3)
    grab("p01-after-fit"); snap("after-fit")
    st = w.refresh("sketch", "glyphs", "dims")
    L("glyphs", glyphs=[{k: g.get(k) for k in ("type", "text", "rect", "visible")} for g in st.get("glyphs") or []])
    L("dims", dims=[{k: d.get(k) for k in ("text", "rect", "hit_rect")} for d in st.get("dims") or []])
    ents = [e for e in w._entities() if e.get("type") == "line"]
    for e in ents:
        a = w.d.project(sketch=e["start"])["screen"]; b = w.d.project(sketch=e["end"])["screen"]
        L("line", id=e.get("id"), c=e.get("construction"), uv=[e["start"], e["end"]], screen=[a, b])
    samples = w.wall_screen_points(9)
    L("samples", samples=samples)
    grab("p02-after-sampling"); snap("after-sampling")
    for i, pt in enumerate(samples[:9]):
        w.click(sketch=[300, 80], no_frame=True)
        snap(f"s{i}-cleared")
        w.d.hover(screen=pt); w.d.wait_idle(frames=2)
        hv = w.d.state(filter="hover,glyphs,status")
        L(f"s{i}-hover", pt=pt, hover=hv.get("hover"), status=hv.get("status"))
        r = w.click(screen=pt)
        w.refresh("status")
        L(f"s{i}-click", pt=pt, reply=r, status=w.S())
        grab(f"p1{i}-click{i}")
        snap(f"s{i}-after")
finally:
    w.shutdown()
