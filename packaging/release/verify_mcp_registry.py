#!/usr/bin/env python3
"""Download and verify a published SolidExpress release before MCP Registry submission.

The saved server.json always uses the registry name express.solid/solidexpress.
A release published under the legacy name io.github.solidexpress/solidexpress
(v0.1.8 and earlier) is accepted and only its name field is rewritten.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import sys
import tempfile
import time
import urllib.error
import urllib.request
import zipfile
from pathlib import Path

_HERE = Path(__file__).resolve().parent
if str(_HERE) not in sys.path:
    sys.path.insert(0, str(_HERE))

from build_mcpb import SCHEMA_URL
from common import (
    LEGACY_SERVER_NAMES,
    MCP_ENTRY,
    PLATFORMS,
    PLATFORM_TO_MCPB_OS,
    SERVER_NAME,
    download_url,
    mcpb_name,
)

REPO = "solidexpress/solidexpress"
TAG_RE = re.compile(r"v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)")
SHA_RE = re.compile(r"[a-f0-9]{64}")


class VerificationError(Exception):
    pass


def require(condition: bool, message: str) -> None:
    if not condition:
        raise VerificationError(message)


def get_release(tag: str) -> dict:
    headers = {
        "User-Agent": "SolidExpress-MCP-Registry",
        "Accept": "application/vnd.github+json",
    }
    token = os.environ.get("GH_TOKEN")
    if token:
        headers["Authorization"] = f"Bearer {token}"
    req = urllib.request.Request(
        f"https://api.github.com/repos/{REPO}/releases/tags/{tag}", headers=headers
    )
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            return json.load(resp)
    except urllib.error.HTTPError as exc:
        raise VerificationError(f"Cannot read GitHub Release {tag}: HTTP {exc.code}") from exc


def download_public(url: str, sink, limit: int = 1024 * 1024 * 1024) -> tuple[str, int]:
    """Download anonymously, as registry clients do, and return SHA-256 and size."""
    for attempt in range(3):
        sink.seek(0)
        sink.truncate()
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "SolidExpress-MCP-Registry"})
            with urllib.request.urlopen(req, timeout=60) as resp:
                require(resp.status == 200, f"Unexpected HTTP {resp.status}: {url}")
                require(resp.geturl().startswith("https://"), f"Insecure redirect: {url}")
                digest = hashlib.sha256()
                size = 0
                while True:
                    chunk = resp.read(1024 * 1024)
                    if not chunk:
                        break
                    size += len(chunk)
                    require(size <= limit, f"Download exceeds size limit: {url}")
                    digest.update(chunk)
                    sink.write(chunk)
                sink.seek(0)
                return digest.hexdigest(), size
        except urllib.error.HTTPError as exc:
            if exc.code not in (429, 500, 502, 503, 504) or attempt == 2:
                raise VerificationError(f"Public download failed: {url}: HTTP {exc.code}") from exc
        except (urllib.error.URLError, TimeoutError, ConnectionError) as exc:
            if attempt == 2:
                raise VerificationError(f"Public download failed: {url}: {exc}") from exc
        time.sleep(5 * (attempt + 1))
    raise VerificationError(f"Public download failed: {url}")


def parse_json(data: bytes, label: str):
    def unique(pairs):
        result = {}
        for key, value in pairs:
            require(key not in result, f"Duplicate JSON key in {label}: {key}")
            result[key] = value
        return result

    try:
        return json.loads(data, object_pairs_hook=unique)
    except (ValueError, UnicodeDecodeError) as exc:
        raise VerificationError(f"Invalid JSON in {label}: {exc}") from exc


def release_assets(release: dict, tag: str) -> dict:
    require(isinstance(release, dict), "Invalid GitHub Release response")
    require(release.get("tag_name") == tag, f"GitHub Release does not match {tag}")
    require(
        release.get("draft") is False and bool(release.get("published_at")),
        f"GitHub Release {tag} is not published",
    )
    assets = {}
    for asset in release.get("assets", []):
        name = asset.get("name")
        require(name not in assets, f"Duplicate release asset: {name}")
        assets[name] = asset
    return assets


def snapshot(release: dict, assets: dict, names: list[str]):
    result = [release.get("id")]
    for name in names:
        a = assets.get(name)
        require(a is not None, f"Missing release asset: {name}")
        require(a.get("state") == "uploaded" and a.get("size", 0) > 0, f"Incomplete release asset: {name}")
        result.append((name, a.get("id"), a.get("size"), a.get("digest"), a.get("updated_at")))
    return result


def verify(tag: str, out_dir: Path, *, fetch_release=get_release, fetch=download_public) -> Path:
    require(isinstance(tag, str) and TAG_RE.fullmatch(tag) is not None,
            "Tag must be a stable release tag such as v0.1.8")
    version = tag[1:]
    release = fetch_release(tag)
    assets = release_assets(release, tag)
    bundles = {platform: mcpb_name(version, platform) for platform in PLATFORMS}
    names = ["server.json"] + list(bundles.values()) + [b + ".sha256" for b in bundles.values()]
    before = snapshot(release, assets, names)

    base = f"https://github.com/{REPO}/releases/download/{tag}/"
    for name in names:
        require(assets[name].get("browser_download_url") == base + name,
                f"Unexpected download URL for {name}")

    def get_asset(name: str, sink) -> tuple[str, int]:
        is_bundle = name.endswith(".mcpb")
        limit = 1024 * 1024 * 1024 if is_bundle else 128 * 1024
        digest, size = fetch(base + name, sink, limit=limit)
        asset = assets[name]
        require(size == asset["size"], f"Size mismatch for {name}")
        if asset.get("digest"):
            require(asset["digest"] == "sha256:" + digest, f"GitHub digest mismatch for {name}")
        return digest, size

    with tempfile.TemporaryFile() as tmp:
        get_asset("server.json", tmp)
        original = tmp.read()
    doc = parse_json(original, "server.json")
    require(isinstance(doc, dict), "server.json must be an object")
    require(doc.get("$schema") == SCHEMA_URL, "Unexpected server.json $schema")
    published_name = doc.get("name")
    require(
        published_name == SERVER_NAME or published_name in LEGACY_SERVER_NAMES,
        f"Expected server name {SERVER_NAME} (or legacy {', '.join(LEGACY_SERVER_NAMES)})",
    )
    require(doc.get("version") == version, f"server.json version does not match {tag}")
    description = doc.get("description")
    require(isinstance(description, str) and 1 <= len(description) <= 100,
            "server.json description must contain 1 to 100 characters")

    packages = doc.get("packages")
    require(isinstance(packages, list) and len(packages) == len(PLATFORMS),
            "server.json must contain all three platform bundles (Linux, macOS, Windows)")
    by_url = {}
    for package in packages:
        require(isinstance(package, dict), "Invalid package entry")
        ident = package.get("identifier")
        require(isinstance(ident, str) and ident not in by_url, "Invalid or duplicate package identifier")
        by_url[ident] = package

    for platform, bundle in bundles.items():
        url = download_url(version, bundle)
        require(url == base + bundle and "mcp" in url, f"Unexpected bundle URL: {url}")
        package = by_url.get(url)
        require(package is not None, f"server.json is missing {bundle}")
        require(package.get("registryType") == "mcpb", f"Expected mcpb package: {bundle}")
        transport = package.get("transport")
        require(isinstance(transport, dict) and transport.get("type") == "stdio",
                f"Expected stdio transport: {bundle}")
        expected = package.get("fileSha256")
        require(isinstance(expected, str) and SHA_RE.fullmatch(expected) is not None,
                f"Invalid fileSha256: {bundle}")
        with tempfile.TemporaryFile() as tmp:
            digest, _ = get_asset(bundle, tmp)
            require(digest == expected, f"fileSha256 mismatch for {bundle}")
            try:
                with zipfile.ZipFile(tmp) as archive:
                    info = archive.getinfo("manifest.json")
                    require(info.file_size <= 128 * 1024, f"Manifest too large in {bundle}")
                    manifest = parse_json(archive.read(info), f"{bundle}/manifest.json")
                    require(MCP_ENTRY in archive.namelist(), f"Missing {MCP_ENTRY} in {bundle}")
            except (zipfile.BadZipFile, KeyError) as exc:
                raise VerificationError(f"Invalid MCP bundle {bundle}: {exc}") from exc
        require(isinstance(manifest, dict) and manifest.get("version") == version,
                f"Bundle manifest version mismatch: {bundle}")
        compatibility = manifest.get("compatibility")
        require(isinstance(compatibility, dict)
                and compatibility.get("platforms") == [PLATFORM_TO_MCPB_OS[platform]],
                f"Bundle manifest platform mismatch: {bundle}")
        server = manifest.get("server")
        require(isinstance(server, dict) and server.get("entry_point") == MCP_ENTRY,
                f"Bundle entry point mismatch: {bundle}")

        with tempfile.TemporaryFile() as tmp:
            get_asset(bundle + ".sha256", tmp)
            checksum = tmp.read().decode("utf-8").strip().split()
        require(checksum == [expected, bundle], f"Checksum asset mismatch for {bundle}")
        print(f"Verified {bundle}: sha256:{expected}")

    # Detect a concurrent rebuild or replacement while the assets were being checked.
    latest = fetch_release(tag)
    latest_assets = release_assets(latest, tag)
    require(snapshot(latest, latest_assets, names) == before,
            f"GitHub Release {tag} changed during verification; run the workflow again")
    with tempfile.TemporaryFile() as tmp:
        get_asset("server.json", tmp)
        require(tmp.read() == original, "server.json changed during verification")

    out_dir.mkdir(parents=True, exist_ok=True)
    out = out_dir / "server.json"
    if published_name == SERVER_NAME:
        out.write_bytes(original)
    else:
        # v0.1.8 and earlier releases carry the GitHub namespace in their
        # published server.json. Everything else was verified above, so only
        # the registry name changes; packages and SHA-256s stay as published.
        doc["name"] = SERVER_NAME
        out.write_text(json.dumps(doc, indent=2) + "\n", encoding="utf-8")
        print(f"Rewrote server.json name {published_name} -> {SERVER_NAME}")
    return out


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--tag", required=True)
    parser.add_argument("--out-dir", required=True, type=Path)
    args = parser.parse_args()
    try:
        out = verify(args.tag, args.out_dir)
    except (VerificationError, OSError, UnicodeDecodeError, ValueError) as exc:
        print(f"MCP Registry preflight failed: {exc}", file=sys.stderr)
        return 1
    print(f"OK: verified release assets; saved {out}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
