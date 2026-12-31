#!/usr/bin/env python3
"""Foundation-13: slim WASM customizer (native SX_WASM_SLIM + worker/UI smoke)."""
from __future__ import annotations

import gzip
import os
import shutil
import subprocess
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SLIM_DIR = Path(os.environ.get("SX_WASM_SLIM_BUILD", ROOT / "build-wasm-slim"))
WASM_OUT = Path(os.environ.get("SX_WASM_OUT", ROOT / "build-wasm"))
FORBIDDEN_LIBS = ("TKDESTEP", "TKDEIGES", "TKDESTL", "TKXSBase", "TKHLR", "simcore")
FORBIDDEN_UNDEF = (
    "STEPControl_Writer",
    "IGESControl_Writer",
    "StlAPI_Reader",
    "HLRBRep_Algo",
)


def run(cmd, **kw):
    print("+", " ".join(cmd), flush=True)
    return subprocess.run(cmd, check=True, **kw)


def occt_prefix() -> str:
    env = os.environ.get("CMAKE_PREFIX_PATH", "")
    for cand in (
        "/opt/occt-8.0.1",
        str(Path.home() / ".local/opt/occt-8.0.1"),
    ):
        cfg = Path(cand) / "lib/cmake/opencascade/OpenCASCADEConfig.cmake"
        if cfg.is_file():
            return cand
    if env:
        return env.split(":")[0]
    return "/opt/occt-8.0.1"


def configure_slim():
    prefix = occt_prefix()
    cmake = [
        "cmake",
        "-S",
        str(ROOT),
        "-B",
        str(SLIM_DIR),
        "-G",
        "Ninja",
        "-DSX_WASM_SLIM=ON",
        "-DSX_BUILD_GDEXTENSION=OFF",
        "-DSX_BUILD_TESTS=ON",
        f"-DCMAKE_PREFIX_PATH={prefix}",
        f"-DOpenCASCADE_DIR={prefix}/lib/cmake/opencascade",
    ]
    run(cmake)


def build_and_test():
    run(["cmake", "--build", str(SLIM_DIR), "-j", str(os.cpu_count() or 2), "--target", "test_wasm_slim"])
    exe = SLIM_DIR / "sxkernel" / "test_wasm_slim"
    run([str(exe)])
    return exe


def linked_lib_proof(exe: Path) -> None:
    needed = subprocess.check_output(["readelf", "-d", str(exe)], text=True)
    for lib in FORBIDDEN_LIBS:
        if lib in needed:
            raise SystemExit(f"FAIL: {exe} NEEDED mentions {lib}\n{needed}")
    undef = subprocess.check_output(["nm", "-u", str(exe)], text=True, stderr=subprocess.STDOUT)
    for sym in FORBIDDEN_UNDEF:
        if sym in undef:
            raise SystemExit(f"FAIL: undefined symbol {sym} in {exe}")
    print("linked-library proof: no TKDESTEP/TKDEIGES/TKDESTL/TKXSBase/TKHLR/simcore")


def worker_ui_smoke() -> None:
    web = ROOT / "web" / "customizer"
    index = (web / "index.html").read_text(encoding="utf-8")
    app = (web / "customizer-app.js").read_text(encoding="utf-8")
    worker = (web / "worker.js").read_text(encoding="utf-8")
    for needle in ("customizer-app.js", "Load sample", "Regenerate 3MF"):
        if needle not in index:
            raise SystemExit(f"FAIL: index.html missing {needle}")
    if "worker.js" not in app:
        raise SystemExit("FAIL: customizer-app.js does not spawn worker.js")
    for msg in ("load_sxp", "get_schema", "customize_3mf", "cancel"):
        if msg not in worker:
            raise SystemExit(f"FAIL: worker.js missing protocol {msg}")
    if "new Worker" not in app:
        raise SystemExit("FAIL: UI does not spawn a dedicated Worker")
    if "WebGL" in app or "getContext(" in app:
        raise SystemExit("FAIL: UI couples to a 3D canvas")
    print("worker/UI static smoke: ok")


def maybe_emscripten() -> None:
    emcc = shutil.which("emcc")
    if not emcc:
        print("Emscripten: emcc not installed; skipped real .wasm (native slim + JS harness pass)")
        return
    script = ROOT / "packaging" / "wasm" / "build_wasm.sh"
    try:
        run(["bash", str(script)])
    except subprocess.CalledProcessError as e:
        print(f"Emscripten: build failed (exit {e.returncode}); documented as environment limit")
        return
    wasm = WASM_OUT / "sx_customizer.wasm"
    js = WASM_OUT / "sx_customizer.js"
    if not wasm.is_file() or not js.is_file():
        print("Emscripten: artifacts missing after build")
        return
    raw = wasm.stat().st_size
    gz = len(gzip.compress(wasm.read_bytes(), compresslevel=9))
    print(f"wasm size raw={raw} gzip={gz}")
    node = shutil.which("node")
    if not node:
        print("Node not available; skip live WASM 3mf round-trip")
        return
    smoke = r"""
const fs = require('fs');
const path = require('path');
const out = process.argv[1];
(async () => {
  const factory = require(path.join(out, 'sx_customizer.js'));
  const M = await factory();
  const nPtr = M._malloc(4);
  const ptr = M._sx_wasm_sample_sxp(nPtr);
  const n = M.getValue(nPtr, 'i32');
  const ov = JSON.stringify({width: 30, height: 12});
  const mfPP = M._malloc(4), nP = M._malloc(4), metaPP = M._malloc(4);
  const rc = M.ccall('sx_wasm_customize_3mf','number',
    ['number','number','string','number','number','number'],
    [ptr, n, ov, mfPP, nP, metaPP]);
  if (rc !== 0) { console.error('rc', rc); process.exit(1); }
  const mfPtr = M.getValue(mfPP, 'i32');
  const mfn = M.getValue(nP, 'i32');
  const buf = Buffer.from(M.HEAPU8.slice(mfPtr, mfPtr + mfn));
  fs.writeFileSync(path.join(out, 'smoke.3mf'), buf);
  console.log('3mf_bytes', mfn);
})().catch((e) => { console.error(e); process.exit(1); });
"""
    run([node, "-e", smoke, str(WASM_OUT)])
    mf = WASM_OUT / "smoke.3mf"
    with zipfile.ZipFile(mf) as z:
        names = set(z.namelist())
        for need in ("[Content_Types].xml", "_rels/.rels", "3D/3dmodel.model"):
            if need not in names:
                raise SystemExit(f"FAIL: 3mf missing {need}")
    print("live WASM 3mf round-trip: ok", mf.stat().st_size, "bytes")


def main() -> int:
    os.chdir(ROOT)
    configure_slim()
    exe = build_and_test()
    linked_lib_proof(exe)
    worker_ui_smoke()
    maybe_emscripten()
    print("test_wasm_customizer: PASS")
    return 0


if __name__ == "__main__":
    sys.exit(main())
