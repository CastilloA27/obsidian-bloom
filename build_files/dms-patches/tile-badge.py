#!/usr/bin/env python3
"""Obsidian Bloom: a small pill on launcher tiles whose item sets obBadge (the Games shelf: "Windows only",
"Anti-cheat OK"). Exact-text patch: fails the build if DMS changes."""
import pathlib, sys

f = pathlib.Path(sys.argv[1]) / "Modals/DLauncherV2/TileItem.qml"
s = f.read_text()
old = "            SourceBadge {\n                anchors.top: parent.top\n"
new = '''            Rectangle {   // Obsidian Bloom: item.data.obBadge
                id: obBadge
                readonly property bool good: root.item?.data?.obBadgeGood === true
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.margins: Theme.spacingXS
                width: obBadgeRow.implicitWidth + Theme.spacingS * 2
                height: obBadgeRow.implicitHeight + 6
                radius: height / 2
                color: Qt.rgba(0.05, 0.04, 0.08, 0.78)   // readable on any cover, day or night
                border.width: 1
                border.color: good ? Qt.rgba(1, 1, 1, 0.16) : Theme.withAlpha(Theme.warning, 0.6)
                visible: (root.item?.data?.obBadge || "") !== ""

                Row {
                    id: obBadgeRow
                    anchors.centerIn: parent
                    spacing: 4
                    DIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: obBadge.good ? "verified_user" : "desktop_windows"
                        size: 13
                        color: obBadge.good ? "#8BE0A8" : Theme.warning
                    }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.item?.data?.obBadge || ""
                        color: "white"
                        font.pixelSize: 11
                        font.weight: Font.Medium
                    }
                }
            }

'''
if s.count(old) != 1:
    sys.exit("tile-badge: TileItem.qml changed")
f.write_text(s.replace(old, new + old))
print("tile badge patch applied")
