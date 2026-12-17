#!/usr/bin/env python3
"""Obsidian Bloom (SPEC #3 / motion table "Dock reveal"): when the dock reveals, its icons rise and fade in one
after another (~25 ms apart) instead of arriving all at once with the panel. Hiding is unchanged (the dock melts
away as one piece). Only in the dock, not in a bar-hosted app strip; off when DMS animations are off.
Usage: dock-stagger.py <dms-root>. Fails loudly if DMS changed these lines."""
import sys

p = sys.argv[1].rstrip("/") + "/Modules/SurfaceWidgets/ApplicationItem.qml"
s = open(p).read()
edits = [
    # state: the dock's reveal flag (SurfaceContext.host is the DockBody) and a per-item delayed "risen"
    ("    required property var modelData\n    required property int index\n",
     """    required property var modelData
    required property int index

    // Obsidian Bloom: staggered rise on dock reveal (40 ms + 25 ms per item, capped so long docks don't drag)
    readonly property bool obStagger: strip.surfaceContext?.kind === "dock" && Theme.shortDuration > 0
    readonly property bool obDockShown: obStagger ? (strip.surfaceContext.host?.reveal ?? true) : true
    property bool obRisen: true
    property real obLift: obRisen ? 0 : 10
    Behavior on obLift {
        NumberAnimation { duration: 260; easing.type: Easing.OutBack; easing.overshoot: 1.6 }
    }
    onObDockShownChanged: {
        if (obDockShown) {
            obRisen = false;
            obRise.interval = 40 + Math.min(index, 12) * 25;
            obRise.restart();
        } else {
            obRise.stop();
            obRisen = true;
        }
    }
    Timer {
        id: obRise
        repeat: false
        onTriggered: delegateItem.obRisen = true
    }
"""),
    ("    opacity: (isInOverflow && !strip.overflowExpanded) ? 0 : 1\n",
     "    opacity: ((isInOverflow && !strip.overflowExpanded) ? 0 : 1) * (obRisen ? 1 : 0)\n"),
    ("        x: strip.isVertical ? 0 : shiftSpring.value\n        y: strip.isVertical ? shiftSpring.value : 0\n",
     "        x: strip.isVertical ? 0 : shiftSpring.value\n        y: (strip.isVertical ? shiftSpring.value : 0) + (strip.isVertical ? 0 : delegateItem.obLift)\n"),
]
for old, new in edits:
    assert s.count(old) == 1, f"DMS changed ApplicationItem.qml: update dock-stagger.py ({old[:50]!r})"
    s = s.replace(old, new)
open(p, "w").write(s)
print("dock stagger patch applied")
