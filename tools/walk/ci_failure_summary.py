#!/usr/bin/env python3
"""GitHub Actions job summary + confirm_all status for walk FAILs.

Reads docs/loop/failure-shots/ (README + before/after PNGs) and optional
SX_CONFIRM_DIR rc files. Writes $GITHUB_STEP_SUMMARY (or --summary) with
expected vs happened and inlined thumbnails so the run page shows the miss
without downloading. Also writes report.html next to INDEX.md for the
failure-shots artifact zip.

`--check-only` exits 1 when confirm_all recorded a non-zero rc or a walk
SUMMARY has FAIL. Writing the job summary always exits 0.
"""
from __future__ import annotations

import argparse
import base64
import html
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def _load(path: Path) -> dict:
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except Exception:
        return {}


def _section(readme: str, heading: str) -> str:
    lines = readme.splitlines()
    want = f"## {heading}".lower()
    out: list[str] = []
    grab = False
    for line in lines:
        if line.strip().lower().startswith("## "):
            grab = line.strip().lower() == want
            continue
        if grab:
            out.append(line)
    return "\n".join(out).strip()


def _folders(shots: Path) -> list[Path]:
    found = []
    for meta in sorted(shots.glob("*/meta.json")):
        found.append(meta.parent)
    return found


def _jpeg_data_uri(src: Path, width: int = 640) -> str:
    if not src.is_file():
        return ""
    try:
        with tempfile.NamedTemporaryFile(suffix=".jpg", delete=False) as tmp:
            dest = Path(tmp.name)
        cmd = [
            "ffmpeg", "-y", "-loglevel", "error", "-i", str(src),
            "-vf", f"scale={width}:-1", "-q:v", "7", str(dest),
        ]
        subprocess.run(cmd, check=False, timeout=30)
        if not dest.is_file() or dest.stat().st_size < 32:
            dest.unlink(missing_ok=True)
            return ""
        raw = dest.read_bytes()
        dest.unlink(missing_ok=True)
        if len(raw) > 180_000:
            return ""
        b64 = base64.b64encode(raw).decode("ascii")
        return f"data:image/jpeg;base64,{b64}"
    except (OSError, subprocess.TimeoutExpired):
        return ""


def _summary_has_fail(line: str) -> bool:
    """True when a walk SUMMARY first line reports at least one FAIL."""
    return bool(re.search(r"\bFAIL\s*[1-9]", line.upper()))


def _confirm_failures(confirm: Path) -> list[str]:
    if not confirm.is_dir():
        return []
    fails: list[str] = []
    for rc_path in sorted(confirm.glob("*.rc")):
        text = rc_path.read_text(encoding="utf-8", errors="replace").strip()
        if text and text != "0":
            fails.append(f"{rc_path.name}={text}")
    for walk in range(1, 9):
        summary = confirm / f"walk{walk}" / "SUMMARY.txt"
        if not summary.is_file():
            continue
        line = (summary.read_text(encoding="utf-8", errors="replace").splitlines() or [""])[0]
        if _summary_has_fail(line):
            fails.append(f"walk{walk}: {line.strip()}")
    return fails


def markdown_summary(shots: Path, *, confirm_fails: list[str], embed: bool) -> str:
    folders = _folders(shots)
    lines = [
        "# Walk failures",
        "",
        "PNGs live in this run's **failure-shots** artifact "
        "(Actions → this run → Artifacts). Open `report.html` in the zip "
        "for before/after side by side.",
        "",
    ]
    if confirm_fails:
        lines.append("## confirm_all status")
        lines.append("")
        for item in confirm_fails:
            lines.append(f"- `{item}`")
        lines.append("")
    if not folders:
        lines.append("No `docs/loop/failure-shots/` folders from this run.")
        lines.append("")
        return "\n".join(lines)
    lines.append(f"{len(folders)} captured miss(es).")
    lines.append("")
    budget = 700_000
    used = 0
    embed_left = 6
    for dest in folders:
        meta = _load(dest / "meta.json")
        readme = (dest / "README.md").read_text(encoding="utf-8") if (dest / "README.md").is_file() else ""
        expected = meta.get("expected") or _section(readme, "Expected")
        happened = meta.get("happened") or _section(readme, "What happened")
        cause = meta.get("cause") or _section(readme, "Cause (read)")
        title = f"Walk {meta.get('walk', '?')} {meta.get('row', dest.name)} — {meta.get('short', dest.name)}"
        lines += [
            f"## {title}",
            "",
            f"- Folder: `{dest.name}/`",
            f"- Source: {meta.get('source', '')} · Verdict: {meta.get('verdict', 'FAIL')}",
            "",
            "**Expected**",
            "",
            expected or "_(none)_",
            "",
            "**Happened**",
            "",
            happened or "_(none)_",
            "",
            "**Cause**",
            "",
            cause or "_(none)_",
            "",
        ]
        before = dest / "before.png"
        after = dest / "after.png"
        if embed and used < budget and embed_left > 0:
            b_uri = _jpeg_data_uri(before) if before.is_file() else ""
            a_uri = _jpeg_data_uri(after) if after.is_file() else ""
            if b_uri or a_uri:
                lines.append("| before | after |")
                lines.append("| --- | --- |")
                b_cell = f'<img src="{b_uri}" alt="before" width="480" />' if b_uri else "_missing_"
                a_cell = f'<img src="{a_uri}" alt="after" width="480" />' if a_uri else "_missing_"
                lines.append(f"| {b_cell} | {a_cell} |")
                lines.append("")
                used += len(b_uri) + len(a_uri)
                embed_left -= 1
            else:
                lines.append(f"- before: `{dest.name}/before.png`")
                lines.append(f"- after: `{dest.name}/after.png`")
                lines.append("")
        else:
            lines.append(f"- before: `{dest.name}/before.png`")
            lines.append(f"- after: `{dest.name}/after.png`")
            lines.append("")
        frames = sorted(p.name for p in dest.glob("f*.png"))
        if frames:
            lines.append(f"- frames: {', '.join(frames)}")
            lines.append("")
    return "\n".join(lines)


def html_report(shots: Path) -> str:
    folders = _folders(shots)
    parts = [
        "<!DOCTYPE html><html><head><meta charset='utf-8'>",
        "<title>Walk failure shots</title>",
        "<style>body{font-family:sans-serif;max-width:1100px;margin:24px auto;padding:0 16px}",
        "img{max-width:48%;height:auto;border:1px solid #ccc}",
        "pre{background:#111;color:#eee;padding:8px;overflow:auto}",
        "h2{margin-top:2.5em;border-top:1px solid #ddd;padding-top:1em}</style></head><body>",
        "<h1>Walk failure shots</h1>",
        f"<p>{len(folders)} captured miss(es). before / after / frames.</p>",
    ]
    for dest in folders:
        meta = _load(dest / "meta.json")
        readme = (dest / "README.md").read_text(encoding="utf-8") if (dest / "README.md").is_file() else ""
        expected = html.escape(meta.get("expected") or _section(readme, "Expected") or "")
        happened = html.escape(meta.get("happened") or _section(readme, "What happened") or "")
        cause = html.escape(meta.get("cause") or _section(readme, "Cause (read)") or "")
        title = html.escape(
            f"Walk {meta.get('walk', '?')} {meta.get('row', dest.name)} — {meta.get('short', dest.name)}"
        )
        rel = dest.name
        parts.append(f"<h2>{title}</h2>")
        parts.append(f"<p><code>{html.escape(rel)}/</code> · {html.escape(str(meta.get('source', '')))}</p>")
        parts.append(f"<p><b>Expected</b><br>{expected or '—'}</p>")
        parts.append(f"<p><b>Happened</b><br>{happened or '—'}</p>")
        parts.append(f"<p><b>Cause</b><br>{cause or '—'}</p>")
        if (dest / "before.png").is_file():
            parts.append(f"<img src='{html.escape(rel)}/before.png' alt='before'>")
        if (dest / "after.png").is_file():
            parts.append(f"<img src='{html.escape(rel)}/after.png' alt='after'>")
        frames = sorted(dest.glob("f*.png"))
        if frames:
            parts.append("<p>frames:</p>")
            for frame in frames:
                parts.append(
                    f"<img src='{html.escape(rel)}/{html.escape(frame.name)}' alt='{html.escape(frame.name)}'>"
                )
    parts.append("</body></html>")
    return "\n".join(parts)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Walk failure-shot CI summary")
    parser.add_argument("--shots", default=str(ROOT / "docs" / "loop" / "failure-shots"))
    parser.add_argument("--confirm", default=os.environ.get("SX_CONFIRM_DIR", str(ROOT / "build" / "confirm")))
    parser.add_argument("--summary", default=os.environ.get("GITHUB_STEP_SUMMARY", ""))
    parser.add_argument("--no-embed", action="store_true")
    parser.add_argument(
        "--check-only",
        action="store_true",
        help="Exit 1 on misses; do not write the job summary or report.html",
    )
    args = parser.parse_args(argv)
    shots = Path(args.shots)
    shots.mkdir(parents=True, exist_ok=True)
    confirm_fails = _confirm_failures(Path(args.confirm))
    has_shots = bool(_folders(shots))
    missed = bool(confirm_fails or has_shots)
    if args.check_only:
        return 1 if missed else 0
    md = markdown_summary(shots, confirm_fails=confirm_fails, embed=not args.no_embed)
    if args.summary:
        Path(args.summary).parent.mkdir(parents=True, exist_ok=True)
        with Path(args.summary).open("a", encoding="utf-8") as fp:
            fp.write(md)
            if not md.endswith("\n"):
                fp.write("\n")
    else:
        sys.stdout.write(md if md.endswith("\n") else md + "\n")
    (shots / "report.html").write_text(html_report(shots), encoding="utf-8")
    # Writing the summary must not fail the step — --check-only is the gate.
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
