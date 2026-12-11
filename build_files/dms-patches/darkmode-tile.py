#!/usr/bin/env python3
"""Obsidian Bloom: DMS's Dark Mode control-center tile goes through mode-swap, so it switches
the whole desktop (Hyprland, GTK, kitty, DMS) with the animated wave, like Super+Shift+D.
Usage: darkmode-tile.py <dms-root>. Fails loudly if DMS changed these lines."""
import sys
p = sys.argv[1].rstrip("/") + "/Modules/ControlCenter/Widgets/DarkModeTile.qml"
s = open(p).read()
edits = [
    ("import QtQuick\nimport qs.Common\n", "import QtQuick\nimport Quickshell\nimport qs.Common\n"),
    ("        Theme.screenTransition();\n        Theme.setLightMode(newMode);\n",
     '        Quickshell.execDetached(["/usr/libexec/obsidian-bloom/mode-swap", newMode ? "day" : "night"]); // Obsidian Bloom\n'),
    ("                            Theme.screenTransition();\n                            Theme.setLightMode(light);\n",
     '                            Quickshell.execDetached(["/usr/libexec/obsidian-bloom/mode-swap", light ? "day" : "night"]); // Obsidian Bloom\n'),
]
for old, new in edits:
    assert s.count(old) == 1, f"DMS changed DarkModeTile.qml: update darkmode-tile.py ({old[:50]!r})"
    s = s.replace(old, new)
open(p, "w").write(s)
print("dark mode tile patch applied")
