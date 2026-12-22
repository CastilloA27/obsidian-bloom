#!/usr/bin/env python3
"""Obsidian Bloom: popups catch the light like glass.

Blur alone disappears over a dark desktop, so popups, modals, the launcher, menus and
notifications get a soft light falloff at the top and a bright hairline along the top edge.
Only shown while the glass (blur) setting is on. Exact-text patch: fails the build if DMS changes."""
import sys, pathlib

root = pathlib.Path(sys.argv[1])
(root / "Widgets/ObGlassSheen.qml").write_text('''import QtQuick
import qs.Common
import qs.Services

// Put inside a popup's rounded border rectangle: follows its size and radius, never takes input.
Item {
    id: sheen
    readonly property real corner: parent && parent.radius !== undefined ? parent.radius : 0
    readonly property bool light: Theme.isLightMode
    readonly property real fall: Math.min(1, 120 / Math.max(1, height))
    anchors.fill: parent
    visible: BlurService.enabled

    Rectangle {
        anchors.fill: parent
        radius: sheen.corner
        antialiasing: true
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.rgba(1, 1, 1, sheen.light ? 0.35 : 0.085) }
            GradientStop { position: sheen.fall * 0.35; color: Qt.rgba(1, 1, 1, sheen.light ? 0.14 : 0.032) }
            GradientStop { position: sheen.fall; color: Qt.rgba(1, 1, 1, 0) }
        }
    }

    Rectangle {
        x: sheen.corner * 0.6
        width: parent.width - 2 * x
        height: 1
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0) }
            GradientStop { position: 0.28; color: Qt.rgba(1, 1, 1, sheen.light ? 0.95 : 0.5) }
            GradientStop { position: 0.62; color: Qt.rgba(1, 1, 1, sheen.light ? 0.7 : 0.2) }
            GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0) }
        }
    }
}
''')


def sub(path, old, new):
    f = root / path
    s = f.read_text()
    assert s.count(old) == 1, f"glass-sheen: expected exactly one match in {path} for {old[:60]!r}, got {s.count(old)}"
    f.write_text(s.replace(old, new))


def after(path, old):
    pad = old[:len(old) - len(old.lstrip())].split("\n")[-1]
    sub(path, old, old + "\n" + pad + "ObGlassSheen {}")


after("Widgets/DPopoutHost.qml", "                    border.color: BlurService.borderColor\n                    border.width: BlurService.borderWidth")
after("Widgets/DContextMenu.qml", "                border.color: BlurService.borderColor\n                border.width: BlurService.borderWidth")
after("Modals/DLauncherV2/DLauncherV2ModalHost.qml", "                    border.color: BlurService.borderColor\n                    border.width: BlurService.borderWidth")
after("Modals/Common/DModalHost.qml", "                            border.width: root.frameOwnsConnectedChrome ? 0 : BlurService.borderWidth")
after("Modules/Notifications/Popup/NotificationPopup.qml", "            border.width: win.connectedFrameMode ? 0 : BlurService.borderWidth")
print("glass-sheen: patched", root)
