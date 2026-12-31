#!/usr/bin/env python3
"""Check Windows Rust linker setup, latest-release selection, and saved macOS intermediates."""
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


def job_block(text, job):
    """Return the YAML for one top-level job in release.yml."""
    start = text.index(f"\n  {job}:\n")
    rest = text[start + 1:]
    nxt = re.search(r"\n  [A-Za-z0-9_-]+:\n", rest)
    return rest[: nxt.start()] if nxt else rest


class MacosIntermediateArtifactTest(unittest.TestCase):
    def setUp(self):
        self.text = read("release.yml")
        self.build = job_block(self.text, "macos-build")
        self.macos = job_block(self.text, "macos")

    def test_exported_app_is_saved_before_signing(self):
        export = self.build.index("      - name: Export macOS release\n")
        upload = self.build.index("      - name: Upload exported macOS app (before signing)\n")
        self.assertLess(export, upload)
        step = self.build[upload:]
        self.assertIn("uses: actions/upload-artifact@v4", step)
        self.assertIn("name: macos-exported-app", step)
        self.assertIn("retention-days: 7", step)
        self.assertIn("if-no-files-found: error", step)
        # tar keeps the executable bits and framework symlinks of the .app.
        self.assertIn("tar -czpf", self.build)
        # Signing and notarization happen only in the dependent job.
        self.assertNotIn("sign-and-notarize.sh", self.build)
        self.assertNotIn("APPLE_CERTIFICATE", self.build)

    def test_sign_and_notarize_retry_without_rebuilding(self):
        self.assertIn("\n    needs: macos-build\n", self.macos)
        download = self.macos.index("name: macos-exported-app")
        restore = self.macos.index("      - name: Restore exported macOS app\n")
        sign = self.macos.index("      - name: Sign app (Developer ID)\n")
        dmg = self.macos.index("      - name: Build DMG\n")
        save = self.macos.index("      - name: Upload macOS build before notarization\n")
        notarize = self.macos.index("      - name: Sign, notarize, and staple DMG\n")
        final = self.macos.index("      - name: Upload macOS artifact\n")
        self.assertLess(download, restore)
        self.assertLess(restore, sign)
        self.assertLess(sign, dmg)
        self.assertLess(dmg, save)
        self.assertLess(save, notarize)
        self.assertLess(notarize, final)
        self.assertIn("tar -xzpf", self.macos[restore:sign])
        pre = self.macos[save:notarize]
        self.assertIn("name: macos-pre-notarize", pre)
        self.assertIn("retention-days: 7", pre)
        self.assertIn("if: always()", self.macos[self.macos.index("      - name: Save macOS build before notarization\n"):notarize])
        # Intermediate artifacts must never be mistaken for the final release artifact.
        self.assertNotIn("name: SolidExpress-macos\n", self.build)
        self.assertNotIn("macos-pre-notarize", self.build)
        self.assertIn("name: SolidExpress-macos\n", self.macos[final:])
        # The expensive compile stays out of the retry job.
        for heavy in ("install_occt.sh", "export-macos.sh", "rust-toolchain"):
            self.assertNotIn(heavy, self.macos)

    def test_publish_still_gates_on_notarized_macos(self):
        publish = job_block(self.text, "publish")
        self.assertIn("needs: [linux, windows, macos]", publish)
        self.assertIn("name: SolidExpress-macos\n", publish)
        self.assertNotIn("macos-exported-app", publish)
        self.assertNotIn("macos-pre-notarize", publish)
        self.assertNotIn("macos-build", publish)

    def test_macos_jobs_use_apple_silicon_runner_choice(self):
        for job in (self.build, self.macos):
            self.assertIn("runs-on: ${{ inputs.macos_runner || 'macos-15' }}", job)
        self.assertNotIn("intel", self.text)
        inputs = self.text.split("  workflow_dispatch:\n", 1)[1].split("\npermissions:", 1)[0]
        self.assertIn("macos_runner:", inputs)
        options = re.findall(r"^          - (macos\S*)$", inputs, re.M)
        self.assertEqual(options, ["macos-15", "macos-26"])
        self.assertIn('default: "macos-15"', inputs)

    def test_occt_cache_directory_exists_before_restore(self):
        prep = self.build.index("      - name: Prepare OCCT cache directory\n")
        cache = self.build.index("      - name: Cache OCCT ")
        self.assertLess(prep, cache)
        step = self.build[prep:cache]
        self.assertIn('sudo mkdir -p "/opt/occt-${OCCT_VERSION}"', step)
        self.assertIn('sudo chown "$(id -u):$(id -g)" "/opt/occt-${OCCT_VERSION}"', step)


if __name__ == "__main__":
    raise SystemExit(unittest.main())
