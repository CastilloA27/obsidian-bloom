#!/usr/bin/env python3
"""Obsidian Bloom: glowing password pill on the DMS lock screen (spec mockup: lock screen).

Accent outline plus a soft accent glow behind the password field; brighter while it has
focus, red after a failed attempt. Exact-text patch: fails the build if DMS changes."""
import sys, pathlib

root = pathlib.Path(sys.argv[1])
f = root / "Modules/Lock/Widgets/LockAuthWidget.qml"
s = f.read_text()

def sub(old, new):
    global s
    assert s.count(old) == 1, f"lock-glow: expected exactly one match for {old[:60]!r}"
    s = s.replace(old, new)

sub("import QtQuick.Shapes\n", "import QtQuick.Shapes\nimport QtQuick.Effects\n")
sub("                border.color: focusRingShown ? Theme.focusRingColor : Theme.outlineMedium\n                Accessible.name: I18n.tr(\"Password\")\n",
    "                border.color: root.failed ? Theme.error : Theme.primary\n                Accessible.name: I18n.tr(\"Password\")\n\n"
    "                RectangularShadow {\n"
    "                    id: obGlow\n"
    "                    z: -1\n"
    "                    anchors.fill: parent\n"
    "                    visible: root.contained\n"
    "                    radius: parent.radius\n"
    "                    blur: 26\n"
    "                    spread: 2\n"
    "                    color: root.failed ? Theme.error : Theme.primary\n"
    "                    opacity: passwordBox.focusRingShown ? 0.85 : 0.5\n"
    "                    Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }\n"
    "                    Behavior on color { ColorAnimation { duration: 200 } }\n"
    "                }\n")
f.write_text(s)
print("lock-glow: patched", f)
