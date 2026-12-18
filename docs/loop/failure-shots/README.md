# Failure shots

Walk misses write text records here (`INDEX.md`, per-miss `README.md`, `meta.json`, `delta.txt`). Image files (`*.png`, `*.jpg`, `*.jpeg`, `*.webp`, `*.gif`) and `report.html` are generated output: they are gitignored and must not be checked in.

The walks workflow uploads the full folder as the `failure-shots` GitHub Actions artifact (90-day retention). Download that artifact for stills. Disable capture with `SX_FAILURE_SHOTS=0`.
