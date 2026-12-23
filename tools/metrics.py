#!/usr/bin/env python3
"""SolidExpress code-health metrics and ratchets (Stage 1 step 1).

Reads a git checkout (working tree, or any ref via git objects) and reports:
  (a) product script sizes (lines / bytes) against the line targets,
  (b) function counts per product script,
  (c) tutorial-specific words in product code outside an allow-list,
  (d) repo / asset size (tracked images, films, failure shots, .git folder).

Usage:
  python3 metrics.py --repo PATH [--ref REF] [--format md|json] [--out FILE]
  python3 metrics.py --repo PATH --write-baseline ratchet.json
  python3 metrics.py --repo PATH --check ratchet.json     # exit 1 if any ratcheted number grew

Read-only: never writes into the repo. Python 3.8+, standard library only.
"""
import argparse
import collections
import json
import os
import re
import subprocess
import sys

FENCE = chr(96) * 3

# ---- configuration ----------------------------------------------------------
PRODUCT_GD = re.compile(r'^game/(scripts|addons)/.*\.gd$')
PRODUCT_CPP = re.compile(r'^(sxkernel|sxcore)/src/.*\.(cpp|cc|h|hpp)$')
TEST_GD = re.compile(r'^game/tests/.*\.gd$')
WALK_PY = re.compile(r'^tools/walk/.*\.py$')
EXCLUDE = re.compile(r'(^|/)thirdparty/|(^|/)\.godot/')
FAILURE_SHOTS = 'docs/loop/failure-shots/'

LINE_TARGET = 4000          # no product script at or above this
NEW_FILE_TARGET = 1500      # target for files created by Stage 1
FILE_TARGETS = {            # per-file goals from the Stage 1 plan
    'game/scripts/sketch_mode.gd': 4000,
    'game/scripts/viewport_interaction.gd': 3000,
    'game/scripts/main.gd': 2000,
}

# Words that name one tutorial part or the test loop. Counted case-insensitively
# as substrings of identifiers, strings and comments in product code.
TUTORIAL_WORDS = {
    'jaw': r'jaw',
    'c_pad': r'c[ _-]?pad|c[ _-]?head|front[ _-]?c\b',
    'neck': r'neck',
    'walk': r'walk',
    'rung': r'rung',
    'spanner': r'spanner',
    'wrench': r'wrench',
    'hexkey': r'hex[ _-]?key',
    'candlestick': r'candlestick',
    'tutor': r'tutor\d',
    'ubc': r'\bubc\b',
    'golden': r'golden',
}
# Generic, legitimate uses. A hit that sits inside one of these tokens is not counted.
ALLOW_TOKENS = [
    r'jaw_af',            # W6.2 clearance builtin (real print parameter)
    r'walkthrough',
]
ALLOW_FILES = {
    # Field/method names stay on SketchMode accessors; the holder is not a
    # second source. Stage 1 libraries that SketchMode still wraps.
    'game/scripts/sketch_session.gd',
    'game/scripts/sketch_label_layout.gd',
    'game/scripts/sketch_jaw_trim.gd',
    'game/scripts/sketch_trim.gd',
    'game/scripts/sketch_draw.gd',
    'game/scripts/sketch_constrain.gd',
    'game/scripts/sketch_tutorial_repairs.gd',
    'game/scripts/sketch_contour.gd',
    'game/scripts/sketch_smart_dim.gd',
    'game/scripts/sketch_snap_infer.gd',
    'game/scripts/sketch_ops.gd',
    'game/scripts/sketch_dimension_values.gd',
    'game/scripts/selection_strip.gd',
    'game/scripts/pointer_gesture.gd',
    'game/scripts/main_file_dialogs.gd',
    'game/scripts/main_sketch_host.gd',
    'game/scripts/main_ui_build.gd',
    'game/scripts/world_environment_builder.gd',
    'game/addons/sx_test_bridge/automation_bridge.gd',
    'game/addons/sx_test_bridge/film_hooks.gd',
    'game/addons/sx_test_bridge/plugin.gd',
}

IMAGE_EXT = {'.png', '.jpg', '.jpeg', '.webp', '.gif', '.bmp'}
FILM_EXT = {'.webm', '.mp4', '.mov', '.mkv', '.vtt'}
MODEL_EXT = {'.sxp', '.stl', '.3mf', '.step', '.stp', '.iges', '.igs'}

FUNC_GD = re.compile(r'^\s*(?:static\s+)?func\s+\w+', re.M)
FUNC_CPP = re.compile(r'^[A-Za-z_][\w:<>,\s\*&]*\s[\*&]?[A-Za-z_][\w:~]*\s*\([^;{}]*\)\s*(const\s*)?(noexcept\s*)?(override\s*)?\{', re.M)
CPP_NOT_FUNC = re.compile(r'^\s*(if|for|while|switch|return|else|do|catch)\b')


# ---- repo access --------------------------------------------------------------
class Repo:
    def __init__(self, path, ref=None):
        self.path = path
        self.ref = ref
        self.sha = self._git('rev-parse', ref or 'HEAD').strip()
        self.label = ref or 'working tree (HEAD %s)' % self.sha[:8]

    def _git(self, *args):
        r = subprocess.run(['git', '-C', self.path, *args], capture_output=True, check=True)
        return r.stdout.decode('utf-8', 'replace')

    def files(self):
        """Return {path: size_bytes} for tracked files."""
        out = {}
        if self.ref:
            for line in self._git('ls-tree', '-r', '-l', self.ref).splitlines():
                meta, path = line.split('\t', 1)
                parts = meta.split()
                if parts[1] == 'blob':
                    out[path] = int(parts[3]) if parts[3] != '-' else 0
        else:
            for path in self._git('ls-files', '-z').split('\0'):
                if not path:
                    continue
                full = os.path.join(self.path, path)
                out[path] = os.path.getsize(full) if os.path.isfile(full) else 0
        return out

    def read_many(self, paths):
        """Yield (path, text) for paths, using one git cat-file process for refs."""
        if not self.ref:
            for p in paths:
                full = os.path.join(self.path, p)
                if os.path.isfile(full):
                    with open(full, 'rb') as fh:
                        yield p, fh.read().decode('utf-8', 'replace')
            return
        proc = subprocess.Popen(['git', '-C', self.path, 'cat-file', '--batch'], stdin=subprocess.PIPE, stdout=subprocess.PIPE)
        try:
            for p in paths:
                proc.stdin.write(('%s:%s\n' % (self.ref, p)).encode())
                proc.stdin.flush()
                header = proc.stdout.readline().decode().split()
                if len(header) < 3 or header[1] == 'missing':
                    continue
                size = int(header[2])
                data = proc.stdout.read(size)
                proc.stdout.read(1)
                yield p, data.decode('utf-8', 'replace')
        finally:
            proc.stdin.close()
            proc.wait()

    def git_dir_bytes(self):
        if self.ref:
            return None
        gd = self._git('rev-parse', '--absolute-git-dir').strip()
        total = 0
        for root, _, names in os.walk(gd):
            for n in names:
                try:
                    total += os.lstat(os.path.join(root, n)).st_size
                except OSError:
                    pass
        return total


# ---- measurements ---------------------------------------------------------------
def count_lines(text):
    return text.count('\n') + (0 if text.endswith('\n') or not text else 1)


def count_cpp_functions(text):
    return sum(1 for m in FUNC_CPP.finditer(text) if not CPP_NOT_FUNC.match(m.group(0)))


def tutorial_hits(text):
    low = text.lower()
    allow_spans = []
    for pat in ALLOW_TOKENS:
        allow_spans += [m.span() for m in re.finditer(pat, low)]
    hits = collections.Counter()
    allowed = collections.Counter()
    for word, pat in TUTORIAL_WORDS.items():
        for m in re.finditer(pat, low):
            s, e = m.span()
            if any(a <= s and e <= b for a, b in allow_spans):
                allowed[word] += 1
            else:
                hits[word] += 1
    return hits, allowed


def measure(repo):
    files = repo.files()
    paths = sorted(p for p in files if not EXCLUDE.search(p))
    gd_prod = [p for p in paths if PRODUCT_GD.match(p)]
    cpp_prod = [p for p in paths if PRODUCT_CPP.match(p)]
    tests = [p for p in paths if TEST_GD.match(p)]
    walks = [p for p in paths if WALK_PY.match(p)]

    prod = {}
    tut_total, tut_allowed = collections.Counter(), collections.Counter()
    tut_by_file = {}
    for p, text in repo.read_many(gd_prod + cpp_prod):
        is_gd = p.endswith('.gd')
        funcs = len(FUNC_GD.findall(text)) if is_gd else count_cpp_functions(text)
        prod[p] = {'lines': count_lines(text), 'bytes': files[p], 'functions': funcs, 'lang': 'gd' if is_gd else 'cpp'}
        if p in ALLOW_FILES:
            continue
        hits, allowed = tutorial_hits(text)
        tut_total.update(hits)
        tut_allowed.update(allowed)
        if hits:
            tut_by_file[p] = dict(hits)

    def lines_of(ps):
        return sum(count_lines(t) for _, t in repo.read_many(ps))

    test_lines = lines_of(tests)
    walk_lines = lines_of(walks)

    cats = collections.Counter()
    cat_files = collections.Counter()
    shots_bytes = shots_files = 0
    for p, size in files.items():
        ext = os.path.splitext(p)[1].lower()
        cat = 'image' if ext in IMAGE_EXT else 'film' if ext in FILM_EXT else 'model' if ext in MODEL_EXT else 'other'
        cats[cat] += size
        cat_files[cat] += 1
        if p.startswith(FAILURE_SHOTS) and (ext in IMAGE_EXT or ext in FILM_EXT or ext == '.html'):
            shots_bytes += size
            shots_files += 1

    gd_items = {p: v for p, v in prod.items() if v['lang'] == 'gd'}
    over = sorted((p for p, v in gd_items.items() if v['lines'] >= LINE_TARGET), key=lambda p: -gd_items[p]['lines'])
    return {
        'ref': repo.label, 'sha': repo.sha,
        'product': prod,
        'gd_files': len(gd_items), 'gd_lines': sum(v['lines'] for v in gd_items.values()),
        'cpp_files': len(prod) - len(gd_items), 'cpp_lines': sum(v['lines'] for p, v in prod.items() if v['lang'] == 'cpp'),
        'largest_gd_lines': max((v['lines'] for v in gd_items.values()), default=0),
        'files_over_target': over,
        'file_targets': {p: {'lines': prod.get(p, {}).get('lines'), 'target': t} for p, t in FILE_TARGETS.items()},
        'tutorial_hits': dict(tut_total), 'tutorial_hits_total': sum(tut_total.values()),
        'tutorial_allowed': dict(tut_allowed), 'tutorial_by_file': tut_by_file,
        'test_files': len(tests), 'test_lines': test_lines,
        'top_suites': sum(1 for p in tests if p.count('/') == 2 and os.path.basename(p).startswith('run_')),
        'replan_suites': sum(1 for p in tests if os.path.basename(p).startswith('run_rung01_replan')),
        'walk_files': len(walks), 'walk_lines': walk_lines,
        'tracked_files': len(files), 'tracked_bytes': sum(files.values()),
        'bytes_by_kind': dict(cats), 'files_by_kind': dict(cat_files),
        'failure_shot_files': shots_files, 'failure_shot_bytes': shots_bytes,
        'git_dir_bytes': repo.git_dir_bytes(),
    }


# ---- ratchets -------------------------------------------------------------------
def ratchet_values(m):
    vals = {
        'largest_gd_lines': m['largest_gd_lines'],
        'files_over_target': len(m['files_over_target']),
        'tutorial_hits_total': m['tutorial_hits_total'],
        'test_lines': m['test_lines'],
        'replan_suites': m['replan_suites'],
        'failure_shot_bytes': m['failure_shot_bytes'],
        'tracked_film_bytes': m['bytes_by_kind'].get('film', 0),
    }
    for p in FILE_TARGETS:
        if p in m['product']:
            vals['lines:' + p] = m['product'][p]['lines']
    return vals


def check(m, baseline_path):
    with open(baseline_path) as fh:
        base = json.load(fh)
    now = ratchet_values(m)
    grew = [(k, base[k], v) for k, v in now.items() if k in base and v > base[k]]
    for k, b, v in grew:
        print('RATCHET FAIL %s: %s -> %s' % (k, b, v))
    if not grew:
        print('ratchets ok (%d checked)' % len([k for k in now if k in base]))
    return 1 if grew else 0


# ---- report -----------------------------------------------------------------------
def kb(n):
    return '%.0f KB' % (n / 1024.0) if n < 10 * 1024 * 1024 else '%.1f MB' % (n / 1048576.0)


def to_markdown(m, top=15):
    L = []
    L.append('# SolidExpress metrics — %s (%s)\n' % (m['ref'], m['sha'][:8]))
    L.append('## (a) Product script sizes vs targets\n')
    L.append('- GDScript product files: %d, %d lines. C++ product files: %d, %d lines.' % (m['gd_files'], m['gd_lines'], m['cpp_files'], m['cpp_lines']))
    L.append('- Line target: no product script >= %d lines; new Stage 1 files < %d.' % (LINE_TARGET, NEW_FILE_TARGET))
    L.append('- Files at or over %d lines: %d (%s)\n' % (LINE_TARGET, len(m['files_over_target']), ', '.join(os.path.basename(p) for p in m['files_over_target']) or 'none'))
    L.append('| File | Lines | Bytes | Functions | Target | Status |')
    L.append('|---|---:|---:|---:|---:|---|')
    rows = sorted(m['product'].items(), key=lambda kv: -kv[1]['lines'])[:top]
    for p, v in rows:
        t = FILE_TARGETS.get(p, LINE_TARGET)
        st = 'OVER (%+d)' % (v['lines'] - t) if v['lines'] >= t else 'ok'
        L.append('| %s | %d | %s | %d | %d | %s |' % (p, v['lines'], kb(v['bytes']), v['functions'], t, st))
    L.append('\n## (b) Function counts (GDScript product files with the most functions)\n')
    L.append('| File | Functions | Lines/function |')
    L.append('|---|---:|---:|')
    gd = [(p, v) for p, v in m['product'].items() if v['lang'] == 'gd']
    for p, v in sorted(gd, key=lambda kv: -kv[1]['functions'])[:top]:
        L.append('| %s | %d | %.1f |' % (p, v['functions'], v['lines'] / max(1, v['functions'])))
    L.append('\n## (c) Tutorial-specific words in product code\n')
    L.append('- Total hits outside the allow-list: **%d**. Allowed (inside %s): %d.' % (m['tutorial_hits_total'], ', '.join(ALLOW_TOKENS), sum(m['tutorial_allowed'].values())))
    L.append('- By word: ' + ', '.join('%s %d' % kv for kv in sorted(m['tutorial_hits'].items(), key=lambda kv: -kv[1])))
    L.append('\n| File | Hits | Words |')
    L.append('|---|---:|---|')
    for p, h in sorted(m['tutorial_by_file'].items(), key=lambda kv: -sum(kv[1].values()))[:top]:
        L.append('| %s | %d | %s |' % (p, sum(h.values()), ', '.join('%s %d' % kv for kv in sorted(h.items(), key=lambda kv: -kv[1]))))
    L.append('\n## (d) Repo and asset size\n')
    L.append('| Measure | Value |')
    L.append('|---|---|')
    L.append('| Tracked files / bytes | %d / %s |' % (m['tracked_files'], kb(m['tracked_bytes'])))
    for k in ('image', 'film', 'model', 'other'):
        L.append('| Tracked %s files | %d (%s) |' % (k, m['files_by_kind'].get(k, 0), kb(m['bytes_by_kind'].get(k, 0))))
    L.append('| Failure-shot images in git (%s) | %d (%s) |' % (FAILURE_SHOTS, m['failure_shot_files'], kb(m['failure_shot_bytes'])))
    L.append('| .git folder | %s |' % (kb(m['git_dir_bytes']) if m['git_dir_bytes'] is not None else 'n/a (ref mode)'))
    L.append('| Godot test scripts / lines (game/tests/**, incl. lib/) | %d / %d (product GDScript %d lines; ratio %.2f) |' % (m['test_files'], m['test_lines'], m['gd_lines'], m['test_lines'] / max(1, m['gd_lines'])))
    L.append('| Top-level game/tests/run_*.gd suites | %d |' % m['top_suites'])
    L.append('| run_rung01_replan*.gd suites | %d |' % m['replan_suites'])
    L.append('| Walk Python files / lines | %d / %d |' % (m['walk_files'], m['walk_lines']))
    L.append('\n## Ratchet values (may only go down)\n')
    L.append(FENCE + 'json\n' + json.dumps(ratchet_values(m), indent=1) + '\n' + FENCE)
    return '\n'.join(L) + '\n'


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('--repo', default='.', help='path to a solidexpress git checkout')
    ap.add_argument('--ref', default=None, help='git ref to read instead of the working tree')
    ap.add_argument('--format', choices=('md', 'json'), default='md')
    ap.add_argument('--out', default=None, help='write the report here instead of stdout')
    ap.add_argument('--write-baseline', default=None, help='write ratchet values to this JSON file')
    ap.add_argument('--check', default=None, help='compare against a ratchet JSON; exit 1 if anything grew')
    a = ap.parse_args(argv)
    m = measure(Repo(a.repo, a.ref))
    if a.write_baseline:
        with open(a.write_baseline, 'w') as fh:
            json.dump(ratchet_values(m), fh, indent=1)
    if a.check:
        return check(m, a.check)
    text = to_markdown(m) if a.format == 'md' else json.dumps(m, indent=1)
    if a.out:
        with open(a.out, 'w') as fh:
            fh.write(text)
    else:
        sys.stdout.write(text)
    return 0


if __name__ == '__main__':
    sys.exit(main())
