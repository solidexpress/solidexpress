"""Assemble each walk app from its row mixins and UI class."""
from __future__ import annotations

from walk.cli import main as walk_main
from walk.gestures import WalkGestures
from walk.rung1.jaw_geometry import WalkJaw
from walk.rung1.rows_chunk1 import RowsChunk1
from walk.rung1.rows_chunk2 import RowsChunk2
from walk.rung1.rows_chunk3 import RowsChunk3
from walk.rung1.rows_chunk4 import RowsChunk4
from walk.rung1.rows_chunk5 import RowsChunk5
from walk.rung1.rows_chunk6 import RowsChunk6
from walk.rung1.ui import WalkUI
from walk.rung1.variants import WalkVariants
from walk.rung2.rows02_chunk1 import Rows02Chunk1
from walk.rung2.rows02_chunk2 import Rows02Chunk2
from walk.rung2.rows02_chunk3 import Rows02Chunk3
from walk.rung2.rows02_chunk4 import Rows02Chunk4
from walk.rung2.rows02_chunk5 import Rows02Chunk5
from walk.rung2.ui02 import WalkUI02
from walk.rung3.rows03_chunk1 import Rows03Chunk1
from walk.rung3.rows03_chunk2 import Rows03Chunk2
from walk.rung3.rows03_chunk3 import Rows03Chunk3
from walk.rung3.rows03_chunk4 import Rows03Chunk4
from walk.rung3.rows03_chunk5 import Rows03Chunk5
from walk.rung3.rows03_chunk6 import Rows03Chunk6
from walk.rung3.ui03 import WalkUI03
from walk.rung4.rows04_chunk1 import Rows04Chunk1
from walk.rung4.rows04_chunk2 import Rows04Chunk2
from walk.rung4.rows04_chunk3 import Rows04Chunk3
from walk.rung4.ui04 import WalkUI04
from walk.rung5.rows05_chunk1 import Rows05Chunk1
from walk.rung5.rows05_chunk2 import Rows05Chunk2
from walk.rung5.rows05_chunk3 import Rows05Chunk3
from walk.rung5.rows05_chunk4 import Rows05Chunk4
from walk.rung5.ui05 import WalkUI05
from walk.rung6.rows06_chunk1 import Rows06Chunk1
from walk.rung6.rows06_chunk2 import Rows06Chunk2
from walk.rung6.rows06_chunk3 import Rows06Chunk3
from walk.rung6.rows06_chunk4 import Rows06Chunk4
from walk.rung6.ui06 import WalkUI06
from walk.rung7.rows07_chunk1 import Rows07Chunk1
from walk.rung7.rows07_chunk2 import Rows07Chunk2
from walk.rung7.rows07_chunk3 import Rows07Chunk3
from walk.rung7.rows07_chunk4 import Rows07Chunk4
from walk.rung7.ui07 import WalkUI07
from walk.rung8.rows08_chunk1 import Rows08Chunk1
from walk.rung8.rows08_chunk2 import Rows08Chunk2
from walk.rung8.rows08_chunk3 import Rows08Chunk3
from walk.rung8.rows08_chunk4 import Rows08Chunk4
from walk.rung8.ui08 import WalkUI08
from walk.rung9.rows09_chunk1 import Rows09Chunk1
from walk.rung9.rows09_chunk2 import Rows09Chunk2
from walk.rung9.rows09_chunk3 import Rows09Chunk3
from walk.rung9.ui09 import WalkUI09
from walk.rung10.rows10 import Rows10
from walk.rung10.ui10 import WalkUI10
from walk.rung11.rows11 import Rows11
from walk.rung11.ui11 import WalkUI11
from walk.rung12.rows12 import Rows12
from walk.rung12.ui12 import WalkUI12
from walk.rung13.rows13 import Rows13
from walk.rung13.ui13 import WalkUI13
from walk.rung14.rows14 import Rows14
from walk.rung14.ui14 import WalkUI14
from walk.rung15.rows15 import Rows15
from walk.rung15.ui15 import WalkUI15
from walk.rung16.rows16 import Rows16
from walk.rung16.ui16 import WalkUI16
from walk.rung17.rows17 import Rows17
from walk.rung17.ui17 import WalkUI17
from walk.sim_a.rows import RowsSimA
from walk.sim_a.ui import WalkUISimA
import walk.registry as registry


class WalkApp(RowsChunk1, RowsChunk2, RowsChunk3, RowsChunk4, RowsChunk5, RowsChunk6,
              WalkVariants, WalkJaw, WalkUI, WalkGestures):
    pass


class WalkApp02(Rows02Chunk1, Rows02Chunk2, Rows02Chunk3, Rows02Chunk4, Rows02Chunk5,
                WalkUI02, WalkGestures):
    pass


class WalkApp03(Rows03Chunk1, Rows03Chunk2, Rows03Chunk3, Rows03Chunk4, Rows03Chunk5,
                Rows03Chunk6, WalkUI03, WalkGestures):
    pass


class WalkApp04(Rows04Chunk1, Rows04Chunk2, Rows04Chunk3, WalkUI04, WalkGestures):
    pass


class WalkApp05(Rows05Chunk1, Rows05Chunk2, Rows05Chunk3, Rows05Chunk4, WalkUI05, WalkGestures):
    pass


class WalkApp06(Rows06Chunk1, Rows06Chunk2, Rows06Chunk3, Rows06Chunk4, WalkUI06, WalkGestures):
    pass


class WalkApp07(Rows07Chunk1, Rows07Chunk2, Rows07Chunk3, Rows07Chunk4, WalkUI07, WalkGestures):
    pass


class WalkApp08(Rows08Chunk1, Rows08Chunk2, Rows08Chunk3, Rows08Chunk4, WalkUI08, WalkGestures):
    pass


class WalkApp09(Rows09Chunk1, Rows09Chunk2, Rows09Chunk3, WalkUI09, WalkGestures):
    pass


class WalkApp10(Rows10, WalkUI10, WalkGestures):
    pass


class WalkApp11(Rows11, WalkUI11, WalkGestures):
    pass


class WalkApp12(Rows12, WalkUI12, WalkGestures):
    pass


class WalkApp13(Rows13, WalkUI13, WalkGestures):
    pass


class WalkApp14(Rows14, WalkUI14, WalkGestures):
    pass


class WalkApp15(Rows15, WalkUI15, WalkGestures):
    pass


class WalkApp16(Rows16, WalkUI16, WalkGestures):
    pass


class WalkApp17(Rows17, WalkUI17, WalkGestures):
    pass


class WalkAppSimA(RowsSimA, WalkUISimA, WalkGestures):
    pass


registry.RUNG1 = registry.install("rung01", WalkApp)
registry.RUNG2 = registry.install("rung02", WalkApp02)
registry.RUNG3 = registry.install("rung03", WalkApp03)
registry.RUNG4 = registry.install("rung04", WalkApp04)
registry.RUNG5 = registry.install("rung05", WalkApp05)
registry.RUNG6 = registry.install("rung06", WalkApp06)
registry.RUNG7 = registry.install("rung07", WalkApp07)
registry.RUNG8 = registry.install("rung08", WalkApp08)
registry.RUNG9 = registry.install("rung09", WalkApp09)
registry.RUNG10 = registry.install("rung10", WalkApp10)
registry.RUNG11 = registry.install("rung11", WalkApp11)
registry.RUNG12 = registry.install("rung12", WalkApp12)
registry.RUNG13 = registry.install("rung13", WalkApp13)
registry.RUNG14 = registry.install("rung14", WalkApp14)
registry.RUNG15 = registry.install("rung15", WalkApp15)
registry.RUNG16 = registry.install("rung16", WalkApp16)
registry.RUNG17 = registry.install("rung17", WalkApp17)
registry.SIM_A = registry.install("sim_a", WalkAppSimA)

_APPS = {
    1: (WalkApp, "RUNG1", "Walk the sx-041 checklist through the automation bridge", "/tmp/sx-041"),
    2: (WalkApp02, "RUNG2", "Walk the Lesson 2 box through the automation bridge", "/tmp/sx-rung02"),
    3: (WalkApp03, "RUNG3", "Walk the Lesson 1 parts through the automation bridge", "/tmp/sx-rung03"),
    4: (WalkApp04, "RUNG4", "Walk the hex key through the automation bridge", "/tmp/sx-rung04"),
    5: (WalkApp05, "RUNG5", "Walk the pipe section through the automation bridge", "/tmp/sx-rung05"),
    6: (WalkApp06, "RUNG6", "Walk the candlestick through the automation bridge", "/tmp/sx-rung06"),
    7: (WalkApp07, "RUNG7", "Walk the combination spanner through the automation bridge", "/tmp/sx-rung07"),
    8: (WalkApp08, "RUNG8", "Walk the UBC pipeline assembly through the automation bridge", "/tmp/sx-rung08"),
    9: (WalkApp09, "RUNG9", "Walk the Lesson 2 Tutor2 part and assembly through the automation bridge", "/tmp/sx-rung09"),
    10: (WalkApp10, "RUNG10", "Walk the clearance gauge and 0.25 freed calibration through the automation bridge", "/tmp/sx-rung10"),
    11: (WalkApp11, "RUNG11", "Walk the printable C-clamp through the automation bridge", "/tmp/sx-rung11"),
    12: (WalkApp12, "RUNG12", "Walk the needle-nose pliers through the automation bridge", "/tmp/sx-rung12"),
    13: (WalkAppSimA, "SIM_A", "Walk Simulator Stage A (stability, drop, motion)", "/tmp/sx-sim-a"),
    14: (WalkApp13, "RUNG13", "Walk the print-in-place hinge through the automation bridge", "/tmp/sx-rung13"),
    15: (WalkApp14, "RUNG14", "Walk the snap-fit enclosure through the automation bridge", "/tmp/sx-rung14"),
    16: (WalkApp15, "RUNG15", "Walk the multicolour sign split and Print workspace", "/tmp/sx-rung15"),
    17: (WalkApp16, "RUNG16", "Walk the print-in-place planetary gearbox", "/tmp/sx-rung16"),
    18: (WalkApp17, "RUNG17", "Walk the threaded pneumatic manifold", "/tmp/sx-rung17"),
}


def spec(n: int):
    if n not in _APPS:
        raise KeyError(n)
    cls, attr, desc, out = _APPS[n]
    return cls, getattr(registry, attr), desc, out


def main_for(n: int) -> int:
    cls, rung, desc, out = spec(n)
    return walk_main(cls, rung, desc, out)
