# SolidExpress marketing site (canonical source)

This directory is the **canonical** source for [solid.express](https://solid.express).
Deploy by syncing to the GitHub Pages repo:

```bash
# from the app repo
scripts/sx-sync-website
# then commit + push inside ../solidexpress.github.io
```

Demo preview posters live in `assets/screenshots/`. Full demo WebMs live **only**
on the Pages-repo GitHub Release
[`demo-movies`](https://github.com/solidexpress/solidexpress.github.io/releases/tag/demo-movies)
— never in this git tree, and never in `solidexpress.github.io` git. **Never put
a play button on a film that is not on that Release** — `assets/demo.js` hydrates
cards from the live asset list (fallback: `assets/published-demos.json`).
Featured titles live in `assets/demo-catalog.json` and are generated from the
manifest `website` objects by `tools/website_demos.py`. Two tiers:

- **Features page** (`features.html`): every film with a `website` object,
  sectioned by `website.group` (one of `website_demos.GROUPS`).
- **Homepage** (`index.html`): films with `website.home: true` (3 to 6; one
  also has `website.hero: true`), then a "See more" card to the features page.

Posters load lazily; a WebM is fetched only on hover preview or click.
Shared styles live in `assets/site.css`.

```bash
make movies && scripts/sx-publish-demo-movies
make check-website-demos          # HEAD every published WebM; CI runs this
scripts/sx-sync-website           # also copies ui_movie_manifest.json
```

Releases regenerate all enabled demo films: the release workflow renders every
manifest entry and refreshes the `demo-movies` Release assets. Posters are kept
in this repo and in `solidexpress.github.io` (only assets are updated — the
Pages repo's `.gitignore` and `README.md` are never overwritten).

## Download links (hard rule)

Every platform button must hydrate from **`/repos/solidexpress/solidexpress/releases/latest` only**.
Never fall back to an older release when an asset is missing (that is how macOS used to keep serving `v0.0.1` while the page claimed a newer version). See `.cursor/rules/website-latest-release-downloads.mdc`.

The rolling **`linux-test-build` prerelease** is an internal Linux GUI-test tarball, not a product release. GitHub’s `/releases/latest` already skips prereleases; the download script also refuses `prerelease`, tag `linux-test-build`, and asset names containing `linux-test`. Testers: [docs/loop/linux-test-build.md](../docs/loop/linux-test-build.md).

The Linux download button selects only the standard `SolidExpress-<version>-linux-x86_64.tar.gz` desktop archive. Agent-facing unified archives remain available on the GitHub release page.
