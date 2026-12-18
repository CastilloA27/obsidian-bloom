#!/usr/bin/env python3
"""Obsidian Bloom: accent changes glide, all together (owner 2026-12-17: "make sure all colour shifts line up").

When the accent changes (a song colour, or back to the brand purple) every DMS element bound to the accent
roles used to switch on its own timing (some snapped, some had their own colour animations). Animating the
roles themselves in Theme gives one shared 1.2 s clock; the wallpaper tint and the Hyprland borders
(ob-song-colors) use the same duration and start together. Exact-text patch: fails the build if DMS changes."""
import sys, pathlib

root = pathlib.Path(sys.argv[1])
f = root / "Common/Theme.qml"
s = f.read_text()

def sub(old, new):
    global s
    assert s.count(old) == 1, f"accent-glide: expected exactly one match for {old[:60]!r}"
    s = s.replace(old, new)

sub("    property color surfaceTint: currentThemeData.surfaceTint\n",
    "    property color surfaceTint: currentThemeData.surfaceTint\n"
    "    // ---- Obsidian Bloom: the accent roles glide together (same clock as wallpaper + borders) ----\n"
    "    readonly property int obAccentGlideMs: 1200\n"
    "    Behavior on primary { ColorAnimation { duration: root.obAccentGlideMs; easing.type: Easing.InOutCubic } }\n"
    "    Behavior on primaryText { ColorAnimation { duration: root.obAccentGlideMs; easing.type: Easing.InOutCubic } }\n"
    "    Behavior on secondary { ColorAnimation { duration: root.obAccentGlideMs; easing.type: Easing.InOutCubic } }\n"
    "    Behavior on surfaceTint { ColorAnimation { duration: root.obAccentGlideMs; easing.type: Easing.InOutCubic } }\n")

f.write_text(s)

# DColorAnimation (used across the bar and widgets) restarted its own eased tween on every new target, so while
# the accent glides (a new target every frame) it barely moved and then caught up late: out of step with
# everything else. Targets arriving < 50 ms apart mean the source is animating itself: follow it directly.
f = root / "DCommon/Widgets/DColorAnimation.qml"
s = f.read_text()
sub("    property bool _ready: false\n",
    "    property bool _ready: false\n    property double _obLast: 0   // Obsidian Bloom: when the target last changed\n")
sub("        if (Qt.colorEqual(to, _target))\n            return;\n",
    "        if (Qt.colorEqual(to, _target))\n            return;\n"
    "        const obNow = Date.now(), obStream = obNow - _obLast < 50;\n"
    "        _obLast = obNow;\n"
    "        if (obStream) {          // the target is gliding (theme accent): track it, one clock for everything\n"
    "            _anim.stop();\n"
    "            _from = to;\n"
    "            _target = to;\n"
    "            _mix = 1;\n"
    "            return;\n"
    "        }\n")
f.write_text(s)
print("accent-glide: ok")
