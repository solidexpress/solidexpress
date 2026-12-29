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
