#!/usr/bin/env python3
"""Check Windows Rust linker setup and latest-release selection."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


def read(name):
    return (ROOT / ".github" / "workflows" / name).read_text(encoding="utf-8")


class ReleaseFixTest(unittest.TestCase):
    def test_linker_is_set_before_windows_builds(self):
        for name, build in (
            ("release.yml", "      - name: Export Windows release\n"),
            ("windows-nightly.yml", "      - name: Configure + build + run kernel tests\n"),
        ):
            with self.subTest(workflow=name):
                text = read(name)
                setup = text.index("      - uses: ilammy/msvc-dev-cmd@v1")
                fix = text.index("      - name: Use Microsoft linker for Rust")
                end = text.index(build)
                self.assertLess(setup, fix)
                self.assertLess(fix, end)
                step = text[fix:end]
                self.assertIn(r"bin\Hostx64\x64\link.exe", step)
                self.assertIn("$env:VCToolsInstallDir", step)
                self.assertIn("CARGO_TARGET_X86_64_PC_WINDOWS_MSVC_LINKER=$linker", step)
                self.assertIn("throw", step)

    def test_windows_synchronization_library(self):
        import textwrap

        kernel = (ROOT / "sxkernel" / "CMakeLists.txt").read_text(encoding="utf-8")
        self.assertIn(
            "target_link_libraries(sxkernel PUBLIC legacy_stdio_definitions.lib synchronization.lib)",
            kernel,
        )
        text = read("release.yml")
        start = text.index("      - name: Link Windows synchronization library")
        end = text.index("      - name: Export Windows release\n")
        self.assertLess(text.index("      - name: Use Microsoft linker for Rust"), start)
        self.assertLess(start, end)
        step = text[start:end]
        script = step.split('"$py" - <<\'PY\'\n', 1)[1].split("          PY\n", 1)[0]
        script = textwrap.dedent(script)

        import subprocess
        import sys
        import tempfile

        cases = (
            (b"target_link_libraries(sxkernel PUBLIC simcore::ffi)\n", True, 1),
            (b"target_link_libraries(sxkernel PUBLIC simcore::ffi synchronization.lib)\n", True, 1),
            (b"add_library(sxkernel STATIC old.cpp)\n", True, 0),
            (None, False, 0),
        )
        for content, exists, expected in cases:
            with self.subTest(content=content), tempfile.TemporaryDirectory() as tmp:
                root = Path(tmp)
                path = root / "sxkernel" / "CMakeLists.txt"
                path.parent.mkdir()
                core = root / "sxcore" / "CMakeLists.txt"
                core.parent.mkdir()
                core.write_bytes(b"target_link_libraries(sxcore PRIVATE sxkernel)\n")
                if exists:
                    path.write_bytes(content)
                previous = None
                for _ in range(2):
                    subprocess.run([sys.executable, "-c", script], cwd=root, check=True)
                    current = (path.read_bytes() if path.exists() else b"") + core.read_bytes()
                    self.assertEqual(current.lower().count(b"synchronization.lib"), expected)
                    if previous is not None:
                        self.assertEqual(current, previous)
                    previous = current

    def test_macos_release_uses_intel_runner_and_separate_cache(self):
        macos = read("release.yml").split("\n  macos:\n", 1)[1].split("\n  publish:\n", 1)[0]
        self.assertRegex(macos, r"(?m)^    runs-on: macos-15-intel$")
        self.assertIn(
            "key: occt-${{ env.OCCT_VERSION }}-macos-x86_64-shared-tbb-freetype-rapidjson-v1",
            macos,
        )
        self.assertNotIn("macos-arm64-shared", macos)
        self.assertIn("--platform macos-universal", macos)

    def test_macos_dylib_search_uses_dynamic_homebrew_prefix(self):
        script = (ROOT / "packaging" / "macos" / "bundle-dylibs.sh").read_text(encoding="utf-8")
        self.assertIn("brew --prefix", script)
        for path in (
            "/opt/homebrew/lib/$base",
            "/usr/local/lib/$base",
            "${BREW_PREFIX:-/usr/local}/lib/$base",
        ):
            with self.subTest(path=path):
                self.assertIn(path, script)

    def test_only_complete_release_can_become_latest(self):
        publish = read("release.yml").split("\n  publish:\n", 1)[1].split("\n  sync-website:\n", 1)[0]
        match = re.search(r"make_latest:\s*\$\{\{\s*(.*?)\s*\}\}", publish)
        self.assertIsNotNone(match)
        expr = match.group(1)
        expr = expr.replace("&&", " and ").replace("||", " or ")

        class Needs:
            pass

        import itertools
        for states in itertools.product(("success", "failure", "cancelled", "skipped"), repeat=3):
            needs = {}
            for platform, state in zip(("linux", "windows", "macos"), states):
                needs[platform] = type("Result", (), {"result": state})()
            value = eval(expr, {"__builtins__": {}}, {"needs": type("N", (), needs)()})
            with self.subTest(states=states):
                self.assertEqual(value, "true" if all(s == "success" for s in states) else "false")


if __name__ == "__main__":
    raise SystemExit(unittest.main())
