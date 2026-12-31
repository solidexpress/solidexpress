#!/usr/bin/env python3
"""Offline tests for the MCP Registry publishing preflight."""
from __future__ import annotations

import contextlib
import copy
import hashlib
import io
import json
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "packaging" / "release"))

import verify_mcp_registry as preflight  # noqa: E402
from build_mcpb import build_mcpb, build_server_json  # noqa: E402
from common import PLATFORMS, mcpb_name  # noqa: E402

TAG = "v0.1.8"
BASE = f"https://github.com/solidexpress/solidexpress/releases/download/{TAG}/"


class VerifyTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        stage = self.root / "stage"
        (stage / "tools/mcp").mkdir(parents=True)
        (stage / "tools/mcp/sx_mcp.py").write_text("print('test')\n")
        releases = self.root / "releases"
        for platform in PLATFORMS:
            build_mcpb(staging=stage, out_dir=releases, version="0.1.8", platform=platform)
        build_server_json(releases_dir=releases, version="0.1.8")
        self.files = {p.name: p.read_bytes() for p in releases.iterdir()}
        self.out = self.root / "out"
        self.release = {
            "id": 1,
            "tag_name": TAG,
            "draft": False,
            "published_at": "2026-12-29T00:00:00Z",
            "assets": [],
        }
        self.missing_public = set()

    def refresh(self):
        self.release["assets"] = [
            {
                "id": i + 1,
                "name": name,
                "size": len(data),
                "state": "uploaded",
                "digest": "sha256:" + hashlib.sha256(data).hexdigest(),
                "browser_download_url": BASE + name,
            }
            for i, (name, data) in enumerate(sorted(self.files.items()))
        ]

    def fetch(self, url, sink, limit):
        self.assertTrue(url.startswith(BASE))
        name = url[len(BASE):]
        if name in self.missing_public or name not in self.files:
            raise preflight.VerificationError(f"Public download failed: {url}: HTTP 404")
        data = self.files[name]
        sink.write(data)
        sink.seek(0)
        return hashlib.sha256(data).hexdigest(), len(data)

    def run_verify(self, tag=TAG, fetch_release=None):
        if fetch_release is None:
            self.refresh()
            fetch_release = lambda _: copy.deepcopy(self.release)
        with contextlib.redirect_stdout(io.StringIO()):
            return preflight.verify(tag, self.out, fetch_release=fetch_release, fetch=self.fetch)

    def assert_rejected(self, tag=TAG):
        with self.assertRaises(preflight.VerificationError):
            self.run_verify(tag)
        self.assertFalse((self.out / "server.json").exists())

    def edit_doc(self, edit):
        doc = json.loads(self.files["server.json"])
        edit(doc)
        self.files["server.json"] = json.dumps(doc).encode()

    def test_verified_release_preserves_server_json(self):
        self.assertEqual(self.run_verify().read_bytes(), self.files["server.json"])
        self.assertEqual(json.loads(self.files["server.json"])["name"], "express.solid/solidexpress")

    def test_legacy_github_namespace_is_rewritten(self):
        self.edit_doc(lambda d: d.update(name="io.github.solidexpress/solidexpress"))
        published = json.loads(self.files["server.json"])
        saved = json.loads(self.run_verify().read_bytes())
        self.assertEqual(saved["name"], "express.solid/solidexpress")
        published["name"] = "express.solid/solidexpress"
        self.assertEqual(saved, published)

    def test_draft_release(self):
        self.release["draft"] = True
        self.assert_rejected()

    def test_missing_release_asset(self):
        del self.files[mcpb_name("0.1.8", "windows-x64")]
        self.assert_rejected()

    def test_public_download_404(self):
        self.missing_public.add(mcpb_name("0.1.8", "linux-x86_64"))
        self.assert_rejected()

    def test_partial_release(self):
        self.edit_doc(lambda d: d["packages"].pop())
        self.assert_rejected()

    def test_wrong_version(self):
        self.edit_doc(lambda d: d.update(version="0.1.7"))
        self.assert_rejected()

    def test_wrong_name(self):
        self.edit_doc(lambda d: d.update(name="io.github.other/solidexpress"))
        self.assert_rejected()

    def test_wrong_hash(self):
        self.edit_doc(lambda d: d["packages"][0].update(fileSha256="0" * 64))
        self.assert_rejected()

    def test_wrong_sidecar(self):
        name = mcpb_name("0.1.8", "linux-x86_64")
        self.files[name + ".sha256"] = ("0" * 64 + "  " + name + "\n").encode()
        self.assert_rejected()

    def test_foreign_url(self):
        self.edit_doc(lambda d: d["packages"][0].update(
            identifier="https://example.com/other-mcp.mcpb"))
        self.assert_rejected()

    def test_invalid_tag(self):
        for tag in ("", "0.1.8", "v0.1.8; echo bad", "../v0.1.8", "v0.1.8\n"):
            with self.subTest(tag=tag):
                self.assert_rejected(tag)

    def test_release_changes_during_verification(self):
        self.refresh()
        calls = []

        def fetch_release(_):
            calls.append(1)
            result = copy.deepcopy(self.release)
            if len(calls) > 1:
                result["assets"][0]["id"] = 999
            return result

        with self.assertRaises(preflight.VerificationError):
            self.run_verify(fetch_release=fetch_release)
        self.assertFalse((self.out / "server.json").exists())

    def test_workflow_is_manual_and_uses_domain_login(self):
        text = (ROOT / ".github/workflows/publish-mcp-registry.yml").read_text()
        self.assertNotIn("\t", text)
        trigger = text.split("\non:\n", 1)[1].split("\npermissions:\n", 1)[0]
        self.assertEqual(trigger.strip().splitlines()[0], "workflow_dispatch:")
        for forbidden in ("\n  push:", "\n  pull_request:", "\n  release:", "\n  schedule:"):
            self.assertNotIn(forbidden, "\n" + trigger)
        for required in (
            "packaging/release/verify_mcp_registry.py",
            'mcp-publisher" login http --domain solid.express --private-key-file',
            "MCP_PRIVATE_KEY: ${{ secrets.MCP_REGISTRY_PRIVATE_KEY }}",
            "https://solid.express/.well-known/mcp-registry-auth",
            'mcp-publisher" publish --skip-existing',
            'mcp-publisher" validate',
        ):
            self.assertIn(required, text)
        for forbidden in ("id-token: write", "github-oidc", "--private-key ", "io.github.solidexpress"):
            self.assertNotIn(forbidden, text)
        # The private key is written to a mode-600 file, never put on a command line.
        self.assertIn('printf \'%s\' "$MCP_PRIVATE_KEY" > "$key_file"', text)
        self.assertNotIn("--private-key \"", text)
        try:
            import yaml  # type: ignore
            yaml.safe_load(text)
        except ImportError:
            pass


if __name__ == "__main__":
    unittest.main()
