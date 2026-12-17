#!/usr/bin/env python3
"""Obsidian Bloom: the launcher rises out of the dock bulge (bottom centre of its screen) and sinks
back into it on close, using DMS's own fluid body motion for the launcher only (other popups keep
the global animation effect). Usage: launcher-bulge.py <dms-root>. Fails loudly if DMS changed."""
import sys
p = sys.argv[1].rstrip("/") + "/Modals/DLauncherV2/DLauncherV2ModalHost.qml"
s = open(p).read()
edits = [
    ("    property bool _fluidMotionActive: false\n",
     "    property bool _fluidMotionActive: false\n"
     "    // Obsidian Bloom: floating launcher grows out of the bulge at the bottom centre of its screen\n"
     "    readonly property bool obRiseFromBulge: !connected\n"
     "    readonly property real obBulgeW: 150\n"),
    ("    readonly property rect fluidCollapsedRect: !_fluidMotionActive ? fluidTarget : FluidGeometry.collapsed(",
     "    readonly property rect fluidCollapsedRect: !_fluidMotionActive ? fluidTarget : (obRiseFromBulge && fluidSide === \"\") ? Qt.rect(screenWidth / 2 - _ccX - obBulgeW / 2, screenHeight - _ccY - 1, obBulgeW, 1) : FluidGeometry.collapsed("),
    ("            _fluidMotionActive = Theme.isFluidEffect;\n",
     "            _fluidMotionActive = Theme.isFluidEffect || obRiseFromBulge;\n"),
]
for old, new in edits:
    assert s.count(old) == 1, f"DMS changed DLauncherV2ModalHost.qml: update launcher-bulge.py ({old[:50]!r})"
    s = s.replace(old, new)
open(p, "w").write(s)
print("launcher bulge patch applied")
