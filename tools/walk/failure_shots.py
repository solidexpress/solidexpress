"""Andy (Dec 13): every walk FAIL reruns with before/after PNGs + low-fps frames.

On FAIL the harness writes:

    docs/loop/failure-shots/<walk>-<row>-<short>/{before,after,f###}.png
    README.md   — step, expected, happened, state-snapshot diff, cause
    meta.json   — INDEX.md input

INDEX.md is regenerated after every capture. Disable with SX_FAILURE_SHOTS=0.
Override the dest root with SX_FAILURE_SHOTS_DIR.
"""
from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import tempfile
from pathlib import Path
from typing import Any

MAX_FRAMES = 20
SCALE_WIDTH = 960
FPS = 3

# Godot-floor rows run make test-godot; skip x11grab (minutes of idle viewport).
FLOOR_RID = {
    1: "A15",
    2: "A25",
    3: "A26",
    4: "A21",
    5: "A25",
    6: "A36",
    7: "A37",
    8: "A37",
}

# Known miss names. Unknown FAILs slug the first failing clause.
CATALOG: dict[tuple[int, str], dict[str, str]] = {
    (1, "A4"): {
        "short": "lines-as-fat",
        "does": "Select both shaft lines as thin construction (not fat profile) then delete/undo.",
        "expected": "Each shaft-line click is Selected 1 sketch entity. Lines stay construction.",
        "happened": "confirm-r20: click yanked the circle (lines-as-fat skip-yank). Film 008-A4.png.",
        "cause": "Shaft midpoints sat under the circle; the thin line was not the pick. Closed on confirm-r21.",
    },
    (1, "A8r"): {
        "short": "viewhud-z",
        "does": "Jaw click-2 / click-3 names the long side; labels sit right of the ViewHud rail.",
        "expected": "Jaw committed; width and angle labels clear of ViewHud (Z).",
        "happened": "confirm-r20: ViewHud Zebra overlapped the 0° / width labels. Film 022-A8r.png.",
        "cause": "ViewHud inset did not keep sketch_fit_canvas_rect off the chrome. Closed on confirm-r21.",
    },
    (1, "A9"): {
        "short": "zebra-z",
        "does": "Pivot Ø10 + head Ø45, line, Power Trim the jaw, cut-up-to.",
        "expected": "Trimmed open jaw; no yellow infer hint; Cut / Up To armed.",
        "happened": "confirm-r20: ViewHud Zebra sat on the trim stroke. Film 029-A9.png.",
        "cause": "Same ViewHud inset as A8r. Closed on confirm-r21 (Trimmed open jaw).",
    },
    (1, "N17"): {
        "short": "leftover-esc",
        "does": "Select the blank body, Esc out of View menu and ViewHud, then a third Esc.",
        "expected": "Menu/Hud Esc keep the body selected. Third Esc clears selection.",
        "happened": "Third Esc left status at Selected body <uuid> (confirm-r21 3.45s).",
        "cause": "Top-ortho aim hit an edge-on side wall; click deselected; empty status left Selected body. See docs/loop/repro/walk1-N17-esc.md.",
    },
    (1, "A15"): {
        "short": "godot-floor",
        "does": "End-of-walk headless floor: lint + make test-godot (not a viewport action).",
        "expected": "Godot suites 0 failed.",
        "happened": "suites: 264 run, 8 failed (confirm-r21). Viewport is the finished wrench.",
        "cause": "In-suite UI tests, not the walk part. See Headless bar in docs/loop/rung-08-result.md.",
    },
    (2, "A25"): {
        "short": "godot-floor",
        "does": "Walk 2 headless floor (kernel / godot / lint / unit / registry / errors).",
        "expected": "Godot clause ok (0 failed suites).",
        "happened": "godot floor — same 264/8 as confirm-r21. Box part is fine.",
        "cause": "Suite-count, not a viewport miss.",
    },
    (3, "A26"): {
        "short": "godot-floor",
        "does": "Walk 3 headless floor.",
        "expected": "Godot clause ok.",
        "happened": "godot floor — same 264/8. Offset part is fine.",
        "cause": "Suite-count, not a viewport miss.",
    },
    (4, "A10"): {
        "short": "construction-source",
        "does": "Toggle both hex legs (18.5,0) and (37,47) to construction.",
        "expected": "cons>=2 and solid==0 (both legs construction, no profile line).",
        "happened": "confirm-r21: cons=1 solid=1 — one leg stayed profile. Cascade vol 4436 vs 6313.",
        "cause": "Leftover selection + coincident CL: second Construction toggled both. Esc-clear + profile-prefer pick closed it after r21.",
        "frame_uvs": ((0.0, 0.0), (37.0, 0.0), (37.0, 94.0)),
    },
    (4, "L4"): {
        "short": "construction-style",
        "does": "Both hex legs stay construction after A10.",
        "expected": "cons>=2 construction legs.",
        "happened": "confirm-r21: construction style n=1 (A10 left one profile).",
        "cause": "Cascade of A10 construction-source.",
    },
    (4, "A11"): {
        "short": "lines-remain",
        "does": "Perimeter Ø30 tangent to both construction legs.",
        "expected": "Tangent circle Ø30; construction lines still >=2.",
        "happened": "confirm-r21: lines remain FAIL (only one construction leg).",
        "cause": "Cascade of A10 construction-source.",
    },
    (4, "A12"): {
        "short": "trim-lines-remain",
        "does": "Trim the Ø30 to a quarter arc; construction legs stay.",
        "expected": "One R15 quarter; construction lines still >=2.",
        "happened": "confirm-r21: lines remain FAIL.",
        "cause": "Cascade of A10 construction-source.",
    },
    (4, "A16"): {
        "short": "bbox-cascade",
        "does": "Export the swept hex-key and check bbox.",
        "expected": "bbox 7.650×98.417×41.417 class.",
        "happened": "confirm-r21: bbox clause FAIL after the A10 profile-leg pad.",
        "cause": "Cascade of A10 construction-source.",
    },
    (4, "A17"): {
        "short": "volume-cascade",
        "does": "Volume of the swept hex-key.",
        "expected": "6313 ±0.5%.",
        "happened": "confirm-r21: volume 4436.494 vs 6313.045.",
        "cause": "Cascade of A10 construction-source (one profile leg became the pad).",
    },
    (4, "A18"): {
        "short": "spine-cascade",
        "does": "Inside/outside probes along the centred spine.",
        "expected": "Three spine samples inside the solid.",
        "happened": "confirm-r21: inside short / inside arc FAIL (thin pad).",
        "cause": "Cascade of A10 construction-source.",
    },
    (4, "N5"): {
        "short": "reopen-cascade",
        "does": "File→Open the saved final.sxp.",
        "expected": "One body; same solid as A16–A18.",
        "happened": "confirm-r21: reopen inherited the 4436 mm³ pad.",
        "cause": "Cascade of A10 construction-source.",
    },
    (4, "A21"): {
        "short": "godot-floor",
        "does": "Walk 4 headless floor.",
        "expected": "Godot clause ok.",
        "happened": "godot floor — same 264/8.",
        "cause": "Suite-count, not a viewport miss.",
    },
    (8, "A37"): {
        "short": "godot-floor",
        "does": "Walk 8 headless floor.",
        "expected": "Godot clause ok.",
        "happened": "godot floor — same 264/8. pin/pipes/bolted/final all 10/10.",
        "cause": "Suite-count, not a viewport miss.",
    },
    (5, "A12"): {
        "short": "vertical-skip",
        "does": "Ø10 on +Y, dim Ø10 and 94, Vertical the two centres.",
        "expected": "Vertical: success; seed on +Y.",
        "happened": "confirm-r20: Vertical skipped (yank / two-circle offer). Film 015-A12.png.",
        "cause": "Ø10 was too small at 1280 fit; Vertical offered the two circles instead of the centres. Closed on confirm-r21.",
    },
    (5, "A25"): {
        "short": "godot-floor",
        "does": "Walk 5 headless floor.",
        "expected": "Godot clause ok.",
        "happened": "godot floor — same 264/8. Flange 10/10.",
        "cause": "Suite-count, not a viewport miss.",
    },
    (6, "A13"): {
        "short": "open-loop",
        "does": "Clip the rim for revolve, then Blind 360 revolve of the candlestick profile.",
        "expected": "One body; revolve 3/3; no open-loop refusal.",
        "happened": "confirm-r20: profile has an open loop (bodies=0). Film 017-A13.png.",
        "cause": "Leftover duplicate stem after join_rim_ends. Dropped on confirm-r21 (bbox 223.993, 3/3).",
    },
    (6, "A36"): {
        "short": "godot-floor",
        "does": "Walk 6 headless floor.",
        "expected": "Godot clause ok.",
        "happened": "godot floor — same 264/8. Sweep 4/4 final 7/7.",
        "cause": "Suite-count, not a viewport miss.",
    },
    (7, "A18"): {
        "short": "power-trim",
        "does": "Coincident handle ends on the C, Power Trim overflow, seat on the ellipse.",
        "expected": "C pad kept (~1495 mm²); xmin<=23.4; not a 21 mm² sliver.",
        "happened": "confirm-r19 ate C (area 21.1). confirm-r20 A18 PASS but final volume 38540 (0.62% low).",
        "cause": "Trim overflow / nest sliver hid the split pad. 50 mm² floor + elliptical mouth closed volume on r21.",
    },
    (7, "A34"): {
        "short": "volume-short",
        "does": "Final volume probe after dress (fillets + mirror).",
        "expected": "Volume inside 38800 ±0.5% (~38980 watertight class).",
        "happened": "confirm-r20: vol 38540 (7/8). C was 1495.8; recess/handle short.",
        "cause": "C-pad nest sliver from A18-era trim. confirm-r21 vol 38967.9 (8/8).",
    },
    (7, "A37"): {
        "short": "godot-floor",
        "does": "Walk 7 headless floor.",
        "expected": "Godot clause ok.",
        "happened": "godot floor — same 264/8. Final 8/8 on r21.",
        "cause": "Suite-count, not a viewport miss.",
    },
}


def enabled() -> bool:
    return os.environ.get("SX_FAILURE_SHOTS", "1").strip().lower() not in ("0", "off", "false", "no")


def shots_root(repo: Path) -> Path:
    override = os.environ.get("SX_FAILURE_SHOTS_DIR", "").strip()
    if override:
        return Path(override)
    return repo / "docs" / "loop" / "failure-shots"


def slug(text: str) -> str:
    text = re.sub(r"[^a-zA-Z0-9]+", "-", (text or "").strip().lower()).strip("-")
    return (text[:40] or "fail")


def walk_number(walk) -> int:
    n = int(getattr(walk, "_RUNG", 0) or 0)
    if n:
        return n
    name = str(getattr(getattr(walk, "rung", None), "name", "") or "")
    m = re.search(r"(\d+)$", name.replace("rung", ""))
    if m:
        return int(m.group(1))
    return 0


def short_for(walk_n: int, rid: str, rec: dict | None = None) -> str:
    hit = CATALOG.get((walk_n, rid))
    if hit:
        return hit["short"]
    clauses = list((rec or {}).get("clauses") or [])
    for clause in clauses:
        if clause.get("ok") is False:
            return slug(str(clause.get("name") or "fail"))
    return slug(rid.lower())


def folder_name(walk_n: int, rid: str, short: str) -> str:
    return f"{walk_n}-{rid}-{slug(short)}"


def is_floor_row(walk_n: int, rid: str) -> bool:
    return FLOOR_RID.get(walk_n) == rid


def _resolution(walk) -> tuple[int, int]:
    raw = str(getattr(walk, "resolution", "1280x800") or "1280x800")
    parts = raw.lower().replace(" ", "").split("x")
    try:
        return int(parts[0]), int(parts[1])
    except (ValueError, IndexError):
        return 1280, 800


def _display(walk) -> str:
    raw = str(getattr(walk, "display", "") or os.environ.get("DISPLAY", ":0"))
    if not raw.startswith(":"):
        raw = ":" + raw
    return raw.split(".")[0]


def downscale_png(src: Path, dest: Path, width: int = SCALE_WIDTH) -> None:
    dest.parent.mkdir(parents=True, exist_ok=True)
    if not src.is_file():
        return
    try:
        from PIL import Image

        im = Image.open(src)
        if im.width > width:
            height = max(1, int(im.height * width / im.width))
            im = im.resize((width, height), Image.Resampling.LANCZOS)
        im.save(dest, "PNG", optimize=True)
        return
    except Exception:
        pass
    cmd = [
        "ffmpeg", "-y", "-loglevel", "error", "-i", str(src),
        "-vf", f"scale={width}:-1", str(dest),
    ]
    try:
        subprocess.run(cmd, check=False, timeout=30)
        if dest.is_file():
            return
    except (OSError, subprocess.TimeoutExpired):
        pass
    if src.resolve() != dest.resolve():
        shutil.copy2(src, dest)


def entity_uvs(entities: list[dict] | None) -> list[tuple[float, float]]:
    """Sketch-plane points that bound the live entities (including construction)."""
    pts: list[tuple[float, float]] = []
    for ent in entities or []:
        for key in ("start", "end", "center"):
            val = ent.get(key)
            if isinstance(val, (list, tuple)) and len(val) >= 2:
                pts.append((float(val[0]), float(val[1])))
        if ent.get("type") == "circle" and ent.get("center") is not None and ent.get("radius") is not None:
            cx, cy = float(ent["center"][0]), float(ent["center"][1])
            radius = float(ent["radius"])
            pts.extend((
                (cx + radius, cy),
                (cx - radius, cy),
                (cx, cy + radius),
                (cx, cy - radius),
            ))
    return pts


def frame_span(
    pts: list[tuple[float, float]],
    *,
    pad: float = 1.25,
    extra: float = 12.0,
    floor: float = 24.0,
) -> tuple[float, float, float, float, float] | None:
    """Return (cx, cy, span_mm, half_x, half_y) covering pts, or None when empty."""
    if not pts:
        return None
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    dx = max(max(xs) - min(xs), floor)
    dy = max(max(ys) - min(ys), floor)
    span = max(dx, dy) * pad + extra
    half_x = max(dx * 0.5 * pad + extra * 0.5, 8.0)
    half_y = max(dy * 0.5 * pad + extra * 0.5, 8.0)
    return ((min(xs) + max(xs)) * 0.5, (min(ys) + max(ys)) * 0.5, span, half_x, half_y)


def frame_geometry(walk, rid: str = "") -> None:
    """Fit the camera on the live sketch AABB or the part bbox before a shot."""
    if is_floor_row(walk_number(walk), rid):
        return
    try:
        sketch_on = bool(hasattr(walk, "_sketch_active") and walk._sketch_active())
        if sketch_on:
            ents = walk._entities() if hasattr(walk, "_entities") else []
            pts = entity_uvs(ents)
            extra = CATALOG.get((walk_number(walk), rid), {}).get("frame_uvs") or ()
            for uv in extra:
                pts.append((float(uv[0]), float(uv[1])))
            boxed = frame_span(pts)
            if boxed is not None:
                cx, cy, span, half_x, half_y = boxed
                walk.d.frame_target(
                    sketch=[cx, cy], span=float(span),
                    half_x=float(half_x), half_y=float(half_y),
                )
            elif hasattr(walk, "fit_sketch"):
                walk.fit_sketch()
            else:
                walk.d.key("f")
        else:
            # Isometric + zoom extents (key 7). A leftover sketch-normal camera
            # otherwise shows only the end of a sweep (walk 4 A16 hex-key).
            # Tab first: a focused StripR would swallow 7 as 107 clamped to 100.
            try:
                if hasattr(walk, "view_key"):
                    walk.view_key("7")
                else:
                    focus = ""
                    if hasattr(walk, "refresh"):
                        focus = str((walk.refresh("focus") or {}).get("focus", ""))
                    if "LineEdit" in focus or "SpinBox" in focus:
                        walk.d.key("tab")
                    walk.d.key("7")
            except Exception:
                try:
                    walk.d.click("hud:Frame")
                except Exception:
                    walk.d.key("f")
            bodies = []
            if hasattr(walk, "refresh"):
                bodies = list((walk.refresh("bodies").get("bodies") or []))
            lo: list[float] | None = None
            hi: list[float] | None = None
            for body in bodies:
                mn, mx = body.get("min"), body.get("max")
                if not (isinstance(mn, (list, tuple)) and isinstance(mx, (list, tuple))):
                    continue
                if len(mn) < 3 or len(mx) < 3:
                    continue
                cur_lo = [float(mn[0]), float(mn[1]), float(mn[2])]
                cur_hi = [float(mx[0]), float(mx[1]), float(mx[2])]
                if lo is None:
                    lo, hi = cur_lo, cur_hi
                else:
                    lo = [min(lo[i], cur_lo[i]) for i in range(3)]
                    hi = [max(hi[i], cur_hi[i]) for i in range(3)]
            if lo is not None and hi is not None:
                center = [(lo[i] + hi[i]) * 0.5 for i in range(3)]
                extent = max(hi[i] - lo[i] for i in range(3))
                walk.d.frame_target(model=center, span=float(max(extent * 1.6, 40.0)))
        walk.d.wait_idle(frames=6)
    except Exception as exc:
        print(f"failshot-frame: {rid} {exc}", flush=True)


def _stop_ffmpeg(proc: subprocess.Popen | None) -> None:
    if proc is None or proc.poll() is not None:
        return
    proc.send_signal(2)  # SIGINT — x11grab flushes
    try:
        proc.wait(timeout=4)
    except subprocess.TimeoutExpired:
        proc.kill()
        try:
            proc.wait(timeout=2)
        except subprocess.TimeoutExpired:
            pass


def begin(walk, rid: str) -> dict[str, Any] | None:
    """Screenshot + optional 3 fps x11grab just before the row body runs."""
    if not enabled():
        return None
    tmp = Path(tempfile.mkdtemp(prefix=f"sx-failshot-{rid}-"))
    before = tmp / "raw-before.png"
    # Do not frame_geometry here: key 7 in part mode hid walk 1 N17's leaked
    # Top-ortho camera (docs/loop/repro/walk1-N17-esc.md). Frame on finish.
    snap: dict[str, Any] = {}
    try:
        snap = walk.d.state_snapshot() or {}
    except Exception:
        snap = {}
    try:
        walk.d.screenshot(str(before))
    except Exception as exc:
        print(f"failshot-before: {rid} {exc}", flush=True)
    proc = None
    walk_n = walk_number(walk)
    if not is_floor_row(walk_n, rid):
        proc = _start_grab(walk, tmp / "row.mp4")
    return {
        "tmp": tmp,
        "before": before,
        "proc": proc,
        "snap": snap,
        "walk_n": walk_n,
    }


def _start_grab(walk, dest: Path) -> subprocess.Popen | None:
    w, h = _resolution(walk)
    display = _display(walk)
    log = dest.with_suffix(".ffmpeg.log")
    cmd = [
        "ffmpeg", "-y", "-loglevel", "warning",
        "-f", "x11grab", "-draw_mouse", "0", "-framerate", str(FPS),
        "-video_size", f"{w}x{h}",
        "-i", f"{display}.0",
        "-an", "-pix_fmt", "yuv420p", str(dest),
    ]
    try:
        fp = open(log, "w")
        return subprocess.Popen(
            cmd, stdin=subprocess.DEVNULL, stdout=fp, stderr=fp, start_new_session=True,
        )
    except OSError as exc:
        print(f"failshot-ffmpeg: {exc}", flush=True)
        return None


def extract_frames(
    mp4: Path,
    dest: Path,
    max_frames: int = MAX_FRAMES,
    width: int = SCALE_WIDTH,
    tail_sec: float | None = None,
) -> list[Path]:
    """Keep ≤max_frames evenly spaced frames, scaled to `width`."""
    if not mp4.is_file() or mp4.stat().st_size < 32:
        return []
    raw = dest / "_raw"
    raw.mkdir(parents=True, exist_ok=True)
    pattern = raw / "f%03d.png"
    cmd = ["ffmpeg", "-y", "-loglevel", "error"]
    if tail_sec and tail_sec > 0:
        cmd += ["-sseof", f"-{tail_sec}"]
    cmd += [
        "-i", str(mp4),
        "-vf", f"fps={FPS},scale={width}:-1", str(pattern),
    ]
    try:
        subprocess.run(cmd, check=False, timeout=60)
    except (OSError, subprocess.TimeoutExpired):
        shutil.rmtree(raw, ignore_errors=True)
        return []
    frames = sorted(raw.glob("f*.png"))
    if not frames:
        shutil.rmtree(raw, ignore_errors=True)
        return []
    if len(frames) > max_frames:
        picked = []
        last = len(frames) - 1
        for i in range(max_frames):
            idx = round(i * last / (max_frames - 1)) if max_frames > 1 else 0
            picked.append(frames[idx])
        # unique preserve order
        seen: set[Path] = set()
        frames = [p for p in picked if not (p in seen or seen.add(p))]
    out: list[Path] = []
    for i, src in enumerate(frames, start=1):
        target = dest / f"f{i:03d}.png"
        shutil.copy2(src, target)
        out.append(target)
    shutil.rmtree(raw, ignore_errors=True)
    return out


def pack_stills(paths: list[Path], dest: Path, *, before: Path | None = None, after: Path | None = None) -> None:
    """Copy/downscale stills into dest as before/after/f###.png."""
    dest.mkdir(parents=True, exist_ok=True)
    if before and before.is_file():
        downscale_png(before, dest / "before.png")
    if after and after.is_file():
        downscale_png(after, dest / "after.png")
    keep = paths[:MAX_FRAMES]
    for i, src in enumerate(keep, start=1):
        if src.is_file():
            downscale_png(src, dest / f"f{i:03d}.png")


def _diff_text(before: dict, after: dict) -> str:
    try:
        from state_snapshot.diff import diff_states, format_diff

        changes = diff_states(before or {}, after or {})
        return format_diff(changes, limit=80)
    except Exception as exc:
        return f"(diff unavailable: {exc})"


def _load_json(path: Path) -> dict:
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except Exception:
        return {}


def write_readme(dest: Path, meta: dict[str, Any], *, diff: str = "", evidence: str = "") -> None:
    cat = CATALOG.get((int(meta.get("walk") or 0), str(meta.get("row") or "")), {})
    does = meta.get("does") or cat.get("does") or ""
    expected = meta.get("expected") or cat.get("expected") or ""
    happened = meta.get("happened") or evidence or cat.get("happened") or ""
    cause = meta.get("cause") or cat.get("cause") or ""
    frames = sorted(p.name for p in dest.glob("f*.png"))
    body = "\n".join([
        f"# Walk {meta.get('walk')} {meta.get('row')} — {meta.get('short')}",
        "",
        f"- Walk: **{meta.get('walk')}**",
        f"- Row: **{meta.get('row')}**",
        f"- Source: {meta.get('source') or 'live'}",
        f"- Verdict: {meta.get('verdict') or 'FAIL'}",
        f"- Resolution: {meta.get('resolution') or '1280x800'}",
        "",
        "## What the step does",
        "",
        does or "(see the walk row handler)",
        "",
        "## Expected",
        "",
        expected or "(see the walk clause)",
        "",
        "## What happened",
        "",
        happened or "(no evidence string)",
        "",
        "## State-snapshot diff",
        "",
        "```",
        (diff or "(no snapshot)").rstrip(),
        "```",
        "",
        "## Cause (read)",
        "",
        cause or "(see happened)",
        "",
        "## Images",
        "",
        "- `before.png` — just before the failing action",
        "- `after.png` — right after",
        f"- frames: {', '.join(frames) if frames else '(none)'}",
        "",
    ])
    (dest / "README.md").write_text(body, encoding="utf-8")
    (dest / "meta.json").write_text(json.dumps(meta, indent=2, sort_keys=True) + "\n", encoding="utf-8")


def write_index(repo: Path) -> Path:
    root = shots_root(repo)
    root.mkdir(parents=True, exist_ok=True)
    rows = []
    for meta_path in sorted(root.glob("*/meta.json")):
        meta = _load_json(meta_path)
        folder = meta_path.parent.name
        rows.append(meta | {"folder": folder})
    lines = [
        "# Failure shots",
        "",
        "Andy (Dec 13): *Failures should rerun capturing images.* The walk runner",
        "writes a folder here on every FAIL (`tools/walk/failure_shots.py`).",
        "Stills are ~960 px wide; at most 20 `f###.png` frames per miss.",
        "",
        "Disable with `SX_FAILURE_SHOTS=0`.",
        "",
        "| Walk | Row | Short | Source | Verdict | Folder |",
        "|------|-----|-------|--------|---------|--------|",
    ]
    for meta in rows:
        folder = meta["folder"]
        lines.append(
            f"| {meta.get('walk', '')} | {meta.get('row', '')} | {meta.get('short', '')} "
            f"| {meta.get('source', '')} | {meta.get('verdict', 'FAIL')} "
            f"| [{folder}]({folder}/) |"
        )
    if not rows:
        lines.append("| — | — | — | — | — | *(none yet)* |")
    lines.append("")
    lines.append(f"{len(rows)} captured miss(es).")
    lines.append("")
    path = root / "INDEX.md"
    path.write_text("\n".join(lines), encoding="utf-8")
    return path


def finish(walk, rid: str, rec: dict, session: dict[str, Any] | None) -> Path | None:
    """Keep shots only on FAIL. Always stop ffmpeg and wipe the temp dir."""
    if session is None:
        return None
    tmp: Path = session["tmp"]
    proc = session.get("proc")
    _stop_ffmpeg(proc)
    frame_geometry(walk, rid)
    after_raw = tmp / "raw-after.png"
    try:
        walk.d.screenshot(str(after_raw))
    except Exception as exc:
        print(f"failshot-after: {rid} {exc}", flush=True)
    verdict = str(rec.get("verdict") or "")
    keep = verdict.startswith("FAIL") or os.environ.get("SX_FAILURE_SHOTS_KEEP", "").strip() in (
        "1", "pass", "always",
    )
    dest = None
    try:
        if keep:
            dest = _commit_session(walk, rid, rec, session, after_raw)
    finally:
        shutil.rmtree(tmp, ignore_errors=True)
    return dest


def _commit_session(walk, rid: str, rec: dict, session: dict, after_raw: Path) -> Path:
    repo: Path = walk.repo
    walk_n = int(session.get("walk_n") or walk_number(walk) or 0)
    short = short_for(walk_n, rid, rec)
    dest = shots_root(repo) / folder_name(walk_n, rid, short)
    if dest.exists():
        shutil.rmtree(dest)
    dest.mkdir(parents=True, exist_ok=True)
    before_raw: Path = session["before"]
    if before_raw.is_file():
        downscale_png(before_raw, dest / "before.png")
    if after_raw.is_file():
        downscale_png(after_raw, dest / "after.png")
    mp4 = tmp_mp4(session)
    if mp4 is not None:
        extract_frames(mp4, dest)
    if not list(dest.glob("f*.png")):
        # Look-rows can finish before x11grab flushes a frame. Andy still
        # wants a listed f###.png on every FAIL.
        for i, name in enumerate(("before.png", "after.png"), start=1):
            src = dest / name
            if src.is_file():
                shutil.copy2(src, dest / f"f{i:03d}.png")
    after_snap = _load_json(walk.out / "state" / f"{rid}.json")
    diff = _diff_text(session.get("snap") or {}, after_snap)
    (dest / "delta.txt").write_text(diff + "\n", encoding="utf-8")
    cat = CATALOG.get((walk_n, rid), {})
    meta = {
        "walk": walk_n,
        "row": rid,
        "short": short,
        "source": "live-rerun",
        "verdict": rec.get("verdict") or "FAIL",
        "resolution": getattr(walk, "resolution", "1280x800"),
        "seconds": rec.get("seconds"),
        "does": cat.get("does", ""),
        "expected": cat.get("expected", ""),
        "happened": rec.get("evidence") or cat.get("happened", ""),
        "cause": cat.get("cause", ""),
    }
    write_readme(dest, meta, diff=diff, evidence=str(rec.get("evidence") or ""))
    write_index(repo)
    print(f"failshot: {dest.relative_to(repo)}", flush=True)
    return dest


def tmp_mp4(session: dict) -> Path | None:
    tmp: Path = session["tmp"]
    path = tmp / "row.mp4"
    return path if path.is_file() and path.stat().st_size > 32 else None


def seed_folder(
    repo: Path,
    walk_n: int,
    rid: str,
    *,
    before: Path | None = None,
    after: Path | None = None,
    frames: list[Path] | None = None,
    mp4: Path | None = None,
    source: str = "r20-film",
    diff: str = "",
    happened: str = "",
    verdict: str = "FAIL",
    tail_sec: float | None = 8.0,
) -> Path:
    """Write a folder from historical stills / a film (no live Godot)."""
    short = short_for(walk_n, rid, None)
    dest = shots_root(repo) / folder_name(walk_n, rid, short)
    if dest.exists():
        shutil.rmtree(dest)
    dest.mkdir(parents=True, exist_ok=True)
    pack_stills(list(frames or []), dest, before=before, after=after)
    if mp4 is not None and mp4.is_file():
        extract_frames(mp4, dest, tail_sec=tail_sec)
    cat = CATALOG.get((walk_n, rid), {})
    meta = {
        "walk": walk_n,
        "row": rid,
        "short": short,
        "source": source,
        "verdict": verdict,
        "resolution": "1280x800",
        "does": cat.get("does", ""),
        "expected": cat.get("expected", ""),
        "happened": happened or cat.get("happened", ""),
        "cause": cat.get("cause", ""),
    }
    write_readme(dest, meta, diff=diff or "(historical pack — see confirm-r21 state/ if present)")
    write_index(repo)
    return dest
