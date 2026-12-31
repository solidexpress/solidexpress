#!/usr/bin/env bash
# One pass: build, kernel, python checks, headless Godot suites, walks 1–12 + sim_a.
# Each headless command is written once under SX_CONFIRM_DIR. The walks read
# those logs (A15 / A25 / A26) instead of launching the suite again.
#
# Prints a compact summary on stdout. Command noise stays in the log dir.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${ROOT}"

# shellcheck source=/dev/null
source "${ROOT}/packaging/occt.version"
if [[ -z "${OCCT_PREFIX:-}" ]]; then
  if [[ -d "/opt/occt-${OCCT_VERSION}/lib" ]]; then
    OCCT_PREFIX="/opt/occt-${OCCT_VERSION}"
  elif [[ -d "${HOME}/.local/opt/occt-${OCCT_VERSION}/lib" ]]; then
    OCCT_PREFIX="${HOME}/.local/opt/occt-${OCCT_VERSION}"
  else
    OCCT_PREFIX="/opt/occt-${OCCT_VERSION}"
  fi
fi
export OCCT_PREFIX
export CMAKE_PREFIX_PATH="${OCCT_PREFIX}${CMAKE_PREFIX_PATH:+:${CMAKE_PREFIX_PATH}}"
export LD_LIBRARY_PATH="${OCCT_PREFIX}/lib${LD_LIBRARY_PATH:+:${LD_LIBRARY_PATH}}"

OUT="${SX_CONFIRM_DIR:-${ROOT}/build/confirm}"
mkdir -p "${OUT}"
OUT="$(cd "${OUT}" && pwd)"
export SX_CONFIRM_DIR="${OUT}"

JOBS="${SX_JOBS:-$(nproc)}"
GODOT="${ROOT}/tools/godot/godot"

record() {
  local name="$1"
  shift
  set +e
  "$@" >"${OUT}/${name}.log" 2>"${OUT}/${name}.err"
  local rc=$?
  set -e
  if [[ -s "${OUT}/${name}.err" ]]; then
    printf '\n' >>"${OUT}/${name}.log"
    cat "${OUT}/${name}.err" >>"${OUT}/${name}.log"
  fi
  rm -f "${OUT}/${name}.err"
  printf '%s\n' "${rc}" >"${OUT}/${name}.rc"
}

# Same steps as Makefile `build`. GNU make is not in the VM snapshot.
confirm_build() {
  cmake -S . -B build -G Ninja \
    -DCMAKE_PREFIX_PATH="${CMAKE_PREFIX_PATH}" \
    && cmake --build build -j "${JOBS}"
}

echo "confirm: build" >&2
record build confirm_build
if [[ "$(cat "${OUT}/build.rc")" != "0" ]]; then
  echo "BUILD FAIL (see ${OUT}/build.log)"
  exit 1
fi

echo "confirm: import" >&2
record import "${GODOT}" --headless --path game --import

echo "confirm: kernel, lints, godot suites" >&2
record kernel python3 -c '
import sys
from pathlib import Path
sys.path.insert(0, "tools")
from walk.gates import run_kernel
r = run_kernel(Path("."))
sys.stdout.write(r.stdout or "")
sys.stderr.write(r.stderr or "")
raise SystemExit(r.returncode)
' &
record lint_suites python3 tools/lint_suites.py &
record lint_e2e python3 tools/lint_rung01_e2e.py &
record unit_rung02 python3 tools/test_check_rung02.py &
record unit_rung03 python3 tools/test_check_rung03.py &
record unit_rung04 python3 tools/test_check_rung04.py &
record unit_rung05 python3 tools/test_check_rung05.py &
record unit_rung06 python3 tools/test_check_rung06.py &
record unit_rung07 python3 tools/test_check_rung07.py &
record unit_rung08 python3 tools/test_check_rung08.py &
record unit_rung09 python3 tools/test_check_rung09.py &
record unit_rung10 python3 tools/test_check_rung10.py &
record unit_rung11 python3 tools/test_check_rung11.py &
record unit_rung12 python3 tools/test_check_rung12.py &
record unit_rung13 python3 tools/test_check_rung13.py &
record unit_rung14 python3 tools/test_check_rung14.py &
record unit_rung15 python3 tools/test_check_rung15.py &
record unit_rung16 python3 tools/test_check_rung16.py &
record unit_rung17 python3 tools/test_check_rung17.py &
record unit_sim_a python3 tools/check_sim_a.py &
record unit_state_snapshot python3 tools/test_state_snapshot.py &
record unit_sx_exact python3 tools/test_sx_exact.py &
record registry python3 tools/test_walk_registry.py &
record unit_walk_poll python3 tools/test_walk_poll.py &
record unit_walk_failure python3 tools/test_walk_failure_report.py &
record ratchet python3 tools/metrics.py --repo . --check tools/metrics-ratchet.json &
record godot env GODOT_BIN="${GODOT}" packaging/ci/run_suites.sh --tier full --keep-going --jobs "${JOBS}" &
wait

start_xvfb() {
  local display="$1"
  local n="${display#:}"
  # A leftover walk display from a prior confirm (or a reused 1600x900 film
  # server) made walk 7 A9 land r=12.96 instead of 15.
  if [[ -f "${OUT}/xvfb-${n}.pid" ]]; then
    kill "$(cat "${OUT}/xvfb-${n}.pid")" 2>/dev/null || true
    rm -f "${OUT}/xvfb-${n}.pid"
  fi
  pkill -9 -f "Xvfb ${display} " >/dev/null 2>&1 || true
  rm -f "/tmp/.X11-unix/X${n}" "/tmp/.X${n}-lock"
  Xvfb "${display}" -screen 0 1280x800x24 -ac +extension GLX +render -noreset >/dev/null 2>&1 &
  echo $! >"${OUT}/xvfb-${n}.pid"
  local i
  for i in 1 2 3 4 5 6 7 8 9 10; do
    [[ -S "/tmp/.X11-unix/X${n}" ]] && return 0
    sleep 0.2
  done
  echo "Xvfb ${display} did not start" >&2
  return 1
}

echo "confirm: walks" >&2
# 8 concurrent Godot walks starve product rows on a 4-core / 15GiB image.
# SX_WALK_JOBS=N caps how many walks run at once (each with its own Xvfb).
# SX_WALK_JOBS=1 stays serial; default is 8 (cap 18, one Xvfb per walk).
WALK_JOBS="${SX_WALK_JOBS:-8}"
if ! [[ "${WALK_JOBS}" =~ ^[1-9][0-9]*$ ]]; then
  echo "SX_WALK_JOBS must be a positive integer (got ${WALK_JOBS})" >&2
  exit 1
fi
if (( WALK_JOBS > 18 )); then
  WALK_JOBS=18
fi

stop_xvfb() {
  local display="$1"
  local n="${display#:}"
  if [[ -f "${OUT}/xvfb-${n}.pid" ]]; then
    kill "$(cat "${OUT}/xvfb-${n}.pid")" 2>/dev/null || true
    rm -f "${OUT}/xvfb-${n}.pid"
  fi
}

run_one_walk() {
  local n="$1" display="$2" port="$3"
  start_xvfb "${display}"
  set +e
  PYTHONPATH="${ROOT}/tools${PYTHONPATH:+:${PYTHONPATH}}" \
  SX_AUTOMATION=1 python3 -m walk.cli --rung "${n}" --a15 --port "${port}" --display "${display}" \
    --resolution 1280x800 --out "${OUT}/walk${n}" >"${OUT}/walk${n}.stdout" 2>&1
  echo $? >"${OUT}/walk${n}.rc"
  set -e
  stop_xvfb "${display}"
}

WALKS=(
  "1 :21 47321"
  "2 :22 47322"
  "3 :23 47323"
  "4 :24 47324"
  "5 :25 47325"
  "6 :26 47326"
  "7 :27 47327"
  "8 :28 47328"
  "9 :29 47329"
  "10 :30 47330"
  "11 :31 47331"
  "12 :32 47332"
  "13 :33 47333"
  "14 :34 47334"
  "15 :35 47335"
  "16 :36 47336"
  "17 :37 47337"
  "18 :38 47338"
)

if (( WALK_JOBS == 1 )); then
  for spec in "${WALKS[@]}"; do
    # shellcheck disable=SC2086
    run_one_walk ${spec}
  done
else
  running=0
  for spec in "${WALKS[@]}"; do
    if (( running >= WALK_JOBS )); then
      set +e
      wait -n
      set -e
      running=$((running - 1))
    fi
    # shellcheck disable=SC2086
    run_one_walk ${spec} &
    running=$((running + 1))
  done
  set +e
  wait
  set -e
fi

if [[ -f "${OUT}/xvfb-21.pid" ]]; then kill "$(cat "${OUT}/xvfb-21.pid")" 2>/dev/null || true; fi
if [[ -f "${OUT}/xvfb-22.pid" ]]; then kill "$(cat "${OUT}/xvfb-22.pid")" 2>/dev/null || true; fi
if [[ -f "${OUT}/xvfb-23.pid" ]]; then kill "$(cat "${OUT}/xvfb-23.pid")" 2>/dev/null || true; fi
if [[ -f "${OUT}/xvfb-24.pid" ]]; then kill "$(cat "${OUT}/xvfb-24.pid")" 2>/dev/null || true; fi
if [[ -f "${OUT}/xvfb-25.pid" ]]; then kill "$(cat "${OUT}/xvfb-25.pid")" 2>/dev/null || true; fi
if [[ -f "${OUT}/xvfb-26.pid" ]]; then kill "$(cat "${OUT}/xvfb-26.pid")" 2>/dev/null || true; fi
if [[ -f "${OUT}/xvfb-27.pid" ]]; then kill "$(cat "${OUT}/xvfb-27.pid")" 2>/dev/null || true; fi
if [[ -f "${OUT}/xvfb-28.pid" ]]; then kill "$(cat "${OUT}/xvfb-28.pid")" 2>/dev/null || true; fi
if [[ -f "${OUT}/xvfb-29.pid" ]]; then kill "$(cat "${OUT}/xvfb-29.pid")" 2>/dev/null || true; fi
if [[ -f "${OUT}/xvfb-30.pid" ]]; then kill "$(cat "${OUT}/xvfb-30.pid")" 2>/dev/null || true; fi
if [[ -f "${OUT}/xvfb-31.pid" ]]; then kill "$(cat "${OUT}/xvfb-31.pid")" 2>/dev/null || true; fi
if [[ -f "${OUT}/xvfb-32.pid" ]]; then kill "$(cat "${OUT}/xvfb-32.pid")" 2>/dev/null || true; fi
if [[ -f "${OUT}/xvfb-33.pid" ]]; then kill "$(cat "${OUT}/xvfb-33.pid")" 2>/dev/null || true; fi
if [[ -f "${OUT}/xvfb-34.pid" ]]; then kill "$(cat "${OUT}/xvfb-34.pid")" 2>/dev/null || true; fi
if [[ -f "${OUT}/xvfb-35.pid" ]]; then kill "$(cat "${OUT}/xvfb-35.pid")" 2>/dev/null || true; fi
if [[ -f "${OUT}/xvfb-36.pid" ]]; then kill "$(cat "${OUT}/xvfb-36.pid")" 2>/dev/null || true; fi
if [[ -f "${OUT}/xvfb-37.pid" ]]; then kill "$(cat "${OUT}/xvfb-37.pid")" 2>/dev/null || true; fi
if [[ -f "${OUT}/xvfb-38.pid" ]]; then kill "$(cat "${OUT}/xvfb-38.pid")" 2>/dev/null || true; fi

python3 - "${OUT}" <<'PY'
import sys
from pathlib import Path

out = Path(sys.argv[1])

def rc(name):
    p = out / f"{name}.rc"
    if not p.is_file():
        return "missing"
    return p.read_text().strip() or "missing"

def last_match(name, needle):
    p = out / f"{name}.log"
    if not p.is_file():
        return "missing"
    hit = ""
    for line in p.read_text(errors="replace").splitlines():
        if needle in line:
            hit = line.strip()
    return hit or "missing"

def tail_line(name):
    p = out / f"{name}.log"
    if not p.is_file():
        return "missing"
    lines = [ln.strip() for ln in p.read_text(errors="replace").splitlines() if ln.strip()]
    return lines[-1] if lines else "empty"

def summary(walk):
    p = out / walk / "SUMMARY.txt"
    if not p.is_file():
        return "missing"
    line = p.read_text(errors="replace").splitlines()
    return line[0] if line else "empty"

def check_tail(walk, name):
    p = out / walk / name
    if not p.is_file():
        return f"{name}: missing"
    lines = [ln.strip() for ln in p.read_text(errors="replace").splitlines() if ln.strip()]
    return f"{name}: {lines[-1] if lines else 'empty'}"

rows = [
    f"build {rc('build')}",
    f"kernel {rc('kernel')} {tail_line('kernel')}",
    f"lint_suites {rc('lint_suites')} {last_match('lint_suites', 'lint_suites:')}",
    f"lint_e2e {rc('lint_e2e')} {last_match('lint_e2e', 'clean')}",
    f"unit_rung02 {rc('unit_rung02')}",
    f"unit_rung03 {rc('unit_rung03')}",
    f"unit_rung04 {rc('unit_rung04')}",
    f"unit_rung05 {rc('unit_rung05')}",
    f"unit_rung06 {rc('unit_rung06')}",
    f"unit_rung07 {rc('unit_rung07')}",
    f"unit_rung08 {rc('unit_rung08')}",
    f"unit_rung09 {rc('unit_rung09')}",
    f"unit_rung10 {rc('unit_rung10')}",
    f"unit_rung11 {rc('unit_rung11')}",
    f"unit_rung12 {rc('unit_rung12')}",
    f"unit_rung13 {rc('unit_rung13')}",
    f"unit_rung14 {rc('unit_rung14')}",
    f"unit_rung15 {rc('unit_rung15')}",
    f"unit_rung16 {rc('unit_rung16')}",
    f"unit_rung17 {rc('unit_rung17')}",
    f"unit_sim_a {rc('unit_sim_a')}",
    f"unit_sx_exact {rc('unit_sx_exact')}",
    f"registry {rc('registry')}",
    f"unit_walk_poll {rc('unit_walk_poll')}",
    f"ratchet {rc('ratchet')} {last_match('ratchet', 'ratchet')}",
    f"godot {rc('godot')} {last_match('godot', 'suites:')}",
    f"rung1 {summary('walk1')}",
    check_tail("walk1", "check-blank-blank.txt"),
    check_tail("walk1", "check-wrench-wrench.txt"),
    check_tail("walk1", "check-wrench-wrench-noext.txt"),
    check_tail("walk1", "check-thick-wrench-t14.txt"),
    check_tail("walk1", "check-wrench-wrench-t14.txt"),
    check_tail("walk1", "check-nut-nut.txt"),
    f"rung2 {summary('walk2')}",
    check_tail("walk2", "check-final-final-60.txt"),
    check_tail("walk2", "check-final-final-65.txt"),
    f"rung3 {summary('walk3')}",
    check_tail("walk3", "check-base-base.txt"),
    check_tail("walk3", "check-boss-boss.txt"),
    check_tail("walk3", "check-cut-cut.txt"),
    check_tail("walk3", "check-r5-r5.txt"),
    check_tail("walk3", "check-rounded-rounded.txt"),
    check_tail("walk3", "check-final-final.txt"),
    check_tail("walk3", "check-final-final-reopen.txt"),
    f"rung4 {summary('walk4')}",
    check_tail("walk4", "check-final-final.txt"),
    f"rung5 {summary('walk5')}",
    check_tail("walk5", "check-final-final.txt"),
    f"rung6 {summary('walk6')}",
    check_tail("walk6", "check-final-final.txt"),
    f"rung7 {summary('walk7')}",
    check_tail("walk7", "check-final-final.txt"),
    f"rung8 {summary('walk8')}",
    check_tail("walk8", "check-final-final.txt"),
    f"rung9 {summary('walk9')}",
    check_tail("walk9", "check-t2_base-t2_base.txt"),
    check_tail("walk9", "check-t2_fillet-t2_fillet.txt"),
    check_tail("walk9", "check-t2_shell-t2_shell.txt"),
    check_tail("walk9", "check-t2_rim_cut-t2_rim_cut.txt"),
    check_tail("walk9", "check-final-final.txt"),
    f"rung10 {summary('walk10')}",
    check_tail("walk10", "check-gauge-gauge.txt"),
    check_tail("walk10", "check-calibrated-calibrated.txt"),
    f"rung11 {summary('walk11')}",
    check_tail("walk11", "check-print-c-clamp.txt"),
    f"rung12 {summary('walk12')}",
    check_tail("walk12", "check-print-pliers.txt"),
    f"sim_a {summary('walk13')}",
    f"rung13 {summary('walk14')}",
    check_tail("walk14", "check-print-hinge.txt"),
    f"rung14 {summary('walk15')}",
    check_tail("walk15", "check-print-enclosure.txt"),
    f"rung15 {summary('walk16')}",
    check_tail("walk16", "check-print-sign.txt"),
    f"rung16 {summary('walk17')}",
    check_tail("walk17", "check-print-gearbox.txt"),
    f"rung17 {summary('walk18')}",
    check_tail("walk18", "check-print-manifold.txt"),
]
print("\n".join(rows))

must = [
    "build", "kernel", "lint_suites", "lint_e2e", "godot", "ratchet",
    "unit_rung02", "unit_rung03", "unit_rung04", "unit_rung05",
    "unit_rung06", "unit_rung07", "unit_rung08", "unit_rung09", "unit_rung10",
    "unit_rung11", "unit_rung12", "unit_rung13", "unit_rung14", "unit_rung15", "unit_rung16", "unit_rung17", "unit_sim_a",
    "unit_sx_exact", "unit_state_snapshot", "registry",
    "unit_walk_poll", "unit_walk_failure",
]
bad = [n for n in must if rc(n) != "0"]
for i in range(1, 19):
    if rc(f"walk{i}") != "0":
        label = "sim_a" if i == 13 else ("rung13" if i == 14 else ("rung14" if i == 15 else ("rung15" if i == 16 else ("rung16" if i == 17 else ("rung17" if i == 18 else f"walk{i}")))))
        bad.append(label)
    sm = summary(f"walk{i}")
    if sm.startswith("0 rows") or sm == "missing":
        empty = "sim_a-empty" if i == 13 else ("rung13-empty" if i == 14 else ("rung14-empty" if i == 15 else ("rung15-empty" if i == 16 else ("rung16-empty" if i == 17 else ("rung17-empty" if i == 18 else f"walk{i}-empty")))))
        bad.append(empty)
print("CONFIRM_EXIT:%d" % (1 if bad else 0))
if bad:
    print("FAILED: " + ", ".join(bad))
    sys.exit(1)
PY
