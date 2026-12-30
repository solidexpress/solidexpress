#!/usr/bin/env python3
"""Check that Windows workflows persist newly built vcpkg binary packages."""
from pathlib import Path
import os
import re
import subprocess
import tempfile
import textwrap
import unittest

PREFIX = "vcpkg-win-x64-occt-8.0.1-eigen3-tbb-boost-system-filesystem-graph"
REPO_ROOT = Path(__file__).resolve().parents[2]


def steps(text):
    return re.split(r"(?m)(?=^      - )", text)


def windows_jobs():
    jobs = []
    for filename in ("release.yml", "windows-nightly.yml"):
        text = (REPO_ROOT / ".github" / "workflows" / filename).read_text(encoding="utf-8")
        for job in re.split(r"(?m)(?=^  [a-zA-Z0-9_-]+:\s*$)", text):
            if "name: Cache vcpkg binary packages" in job:
                jobs.append((filename + ":" + job.splitlines()[0].strip(), steps(job)))
    return jobs


def find(items, name):
    return next(i for i, step in enumerate(items) if step.startswith("      - name: " + name + "\n"))


def script(step):
    body = step.split("        run: |\n", 1)[1]
    return textwrap.dedent(body)


class WindowsVcpkgCacheKeyTest(unittest.TestCase):
    def test_all_windows_jobs_restore_and_save_shared_cache(self):
        jobs = windows_jobs()
        self.assertEqual(
            [name for name, _ in jobs],
            ["release.yml:windows:", "windows-nightly.yml:windows-vcpkg:", "windows-nightly.yml:windows-export:"],
        )
        scripts = []
        for name, items in jobs:
            with self.subTest(job=name):
                restore = find(items, "Cache vcpkg binary packages")
                install = next(i for i, s in enumerate(items) if 'vcpkg.exe" install' in s)
                check = find(items, "Check for changed vcpkg binary packages")
                save = find(items, "Save changed vcpkg binary packages")
                self.assertLess(restore, install)
                self.assertLess(install, check)
                self.assertLess(check, save)
                self.assertIn("uses: actions/cache/restore@v4", items[restore])
                self.assertIn(f"key: {PREFIX}-v2\n", items[restore])
                self.assertIn(f"{PREFIX}-v2-\n", items[restore])
                self.assertIn("vcpkg-win-x64-occt-8.0.1-\n", items[restore])
                self.assertIn("uses: actions/cache/save@v4", items[save])
                self.assertIn("if: steps.vcpkg-changed.outputs.save == 'true'", items[save])
                self.assertIn("key: ${{ steps.vcpkg-changed.outputs.key }}", items[save])
                before, after = items[install].split('vcpkg.exe" install', 1)
                self.assertRegex(before, r"(?m)^\s*choco install ninja cmake -y")
                fingerprint = script(items[check]).strip()
                self.assertIn(PREFIX + "-v2-", fingerprint)
                scripts.append(fingerprint)
        self.assertEqual(len(set(scripts)), 1)

    def test_saves_only_when_binary_packages_change(self):
        items = windows_jobs()[0][1]
        body = script(items[find(items, "Check for changed vcpkg binary packages")])
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            output = root / "output"
            cache = root / "vcpkg-binary-cache"

            def run(restored=""):
                output.write_text("")
                env = dict(os.environ, GITHUB_WORKSPACE=str(root), GITHUB_OUTPUT=str(output), RESTORED_KEY=restored)
                subprocess.run(["bash", "-c", body], env=env, check=True)
                return dict(line.split("=", 1) for line in output.read_text().splitlines())

            self.assertEqual(run(), {})
            (cache / "ab").mkdir(parents=True)
            self.assertEqual(run(), {})
            (cache / "ab" / "old.zip").write_bytes(b"old")
            initial = run(PREFIX)
            self.assertEqual(initial["save"], "true")
            self.assertRegex(initial["key"], "^" + re.escape(PREFIX) + r"-v2-[0-9a-f]{64}$")
            self.assertEqual(run(initial["key"]), {"key": initial["key"]})
            (cache / "ab" / "new.zip").write_bytes(b"new")
            changed = run(initial["key"])
            self.assertEqual(changed["save"], "true")
            self.assertNotEqual(changed["key"], initial["key"])
            self.assertEqual(run(changed["key"]), {"key": changed["key"]})


if __name__ == "__main__":
    raise SystemExit(unittest.main())
