#!/usr/bin/env python3
"""Obsidian Bloom: island notification "liquid neck" (SPEC custom piece #4).

While a notification is showing and the island is not expanded, the pill stays as it is and a
card hangs below it, joined by a waisted bridge (one filled path, so no seam between bridge and
card). The card shows icon, title, "time • app", body; x dismisses, a click activates; hovering
the card holds the notification timeout.

Usage: island-neck.py <dms-root>   (e.g. /usr/share/quickshell/dms)
Fails loudly if DMS changed the lines it hooks into, instead of silently dropping the patch.
"""
import sys

root = sys.argv[1].rstrip("/")


def patch(path, edits):
    p = f"{root}/{path}"
    s = open(p).read()
    for old, new in edits:
        assert s.count(old) == 1, f"DMS changed {path}: update island-neck.py ({old[:60]!r})"
        s = s.replace(old, new)
    open(p, "w").write(s)


# ---- Controller: hovering the neck card holds the timeout, like hovering the island does ----
patch("Modules/DIsland/IslandController.qml", [
    ("    property bool pointerInside: false\n",
     "    property bool pointerInside: false\n"
     "    property bool obNeckHovered: false // Obsidian Bloom neck\n"
     "    onObNeckHoveredChanged: syncNotificationTimeout(!obNeckHovered)\n"),
    ("    readonly property bool timeoutSuspended: pointerInside || ",
     "    readonly property bool timeoutSuspended: pointerInside || obNeckHovered || "),
])

NECK = r'''
    // ---- Obsidian Bloom: notification liquid neck ----
    Item {
        id: obNeck

        readonly property bool shown: root.controller.notificationActive && !root.controller.expanded
                                      && !root.isVertical && !root.farEdge && root.notificationModel.summary.length > 0
        property real progress: 0
        readonly property real pillX: root.currentVisualX
        readonly property real pillW: root.currentVisualWidth
        readonly property real pillBottom: root.currentVisualY + root.currentVisualHeight
        readonly property real pillR: Math.min(root.currentVisualHeight / 2, pillW / 2)
        readonly property real cardW: Math.max(pillW, 380)
        readonly property real cardH: Math.max(64, obNeckContent.implicitHeight + 24)
        readonly property real gap: 12
        // Outline traced around pill + neck + card (mockup: one glowing liquid shape)
        readonly property color edge: root.notificationAccentColor.a > 0 ? root.notificationAccentColor : Theme.primary  // (a color never !== "transparent")
        readonly property real edgeOn: Math.max(0, Math.min(1, progress * 2))
        readonly property real mouth: 2   // the fill reaches up under the pill's border: no seam at the joint
        // Stable (non-animated) card rect for the Wayland input mask.
        readonly property bool maskOn: shown
        readonly property real maskX: pillX + pillW / 2 - cardW / 2
        readonly property real maskY: pillBottom
        readonly property real maskW: cardW
        readonly property real maskH: gap + cardH

        anchors.fill: parent
        z: island.z + 1
        visible: progress > 0.001

        onShownChanged: {
            obNeckIn.stop();
            obNeckOut.stop();
            if (shown) obNeckIn.start(); else obNeckOut.start();
        }
        // Wait for the pill to morph into its notification face, then grow the neck out of it.
        SequentialAnimation {
            id: obNeckIn
            PauseAnimation { duration: root.reducedMotion ? 0 : 140 }
            NumberAnimation { target: obNeck; property: "progress"; to: 1; duration: root.reducedMotion ? 0 : 280; easing.type: Easing.OutBack; easing.overshoot: 1.4 }
        }
        NumberAnimation { id: obNeckOut; target: obNeck; property: "progress"; to: 0; duration: root.reducedMotion ? 0 : 200; easing.type: Easing.InCubic }

        // Animated geometry: the card grows out of the pill's width, the bridge stretches with it.
        readonly property real p: Math.max(0, progress)
        readonly property real g: gap * Math.min(1, p)
        readonly property real w: pillW + (cardW - pillW) * p
        readonly property real h: Math.max(0, cardH * p)
        readonly property real cx: pillX + pillW / 2 - w / 2
        readonly property real cy: pillBottom + g
        readonly property real rr: Math.min(18, h / 2, w / 2)
        readonly property real bx0: pillX + pillR
        readonly property real bx1: pillX + pillW - pillR
        readonly property real waist: Math.min(g * 0.9, (bx1 - bx0) / 3)

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            visible: obNeck.h > 1 && obNeck.bx1 > obNeck.bx0
            ShapePath {   // outline (open: no line across the pill's mouth)
                fillColor: "transparent"
                strokeWidth: 6
                strokeColor: Theme.withAlpha(obNeck.edge, 0.22 * obNeck.edgeOn)
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                startX: obNeck.bx1; startY: obNeck.pillBottom - obNeck.mouth
                PathQuad { x: obNeck.bx1 + obNeck.waist; y: obNeck.cy; controlX: obNeck.bx1 - obNeck.waist; controlY: obNeck.pillBottom + obNeck.g * 0.55 }
                PathLine { x: obNeck.cx + obNeck.w - obNeck.rr; y: obNeck.cy }
                PathArc { x: obNeck.cx + obNeck.w; y: obNeck.cy + obNeck.rr; radiusX: obNeck.rr; radiusY: obNeck.rr }
                PathLine { x: obNeck.cx + obNeck.w; y: obNeck.cy + obNeck.h - obNeck.rr }
                PathArc { x: obNeck.cx + obNeck.w - obNeck.rr; y: obNeck.cy + obNeck.h; radiusX: obNeck.rr; radiusY: obNeck.rr }
                PathLine { x: obNeck.cx + obNeck.rr; y: obNeck.cy + obNeck.h }
                PathArc { x: obNeck.cx; y: obNeck.cy + obNeck.h - obNeck.rr; radiusX: obNeck.rr; radiusY: obNeck.rr }
                PathLine { x: obNeck.cx; y: obNeck.cy + obNeck.rr }
                PathArc { x: obNeck.cx + obNeck.rr; y: obNeck.cy; radiusX: obNeck.rr; radiusY: obNeck.rr }
                PathLine { x: obNeck.bx0 - obNeck.waist; y: obNeck.cy }
                PathQuad { x: obNeck.bx0; y: obNeck.pillBottom - obNeck.mouth; controlX: obNeck.bx0 + obNeck.waist; controlY: obNeck.pillBottom + obNeck.g * 0.55 }
            }

            ShapePath {
                strokeWidth: -1
                fillColor: root.effectiveSurfaceColor
                startX: obNeck.bx0; startY: obNeck.pillBottom - obNeck.mouth
                PathLine { x: obNeck.bx1; y: obNeck.pillBottom - obNeck.mouth }
                PathQuad { x: obNeck.bx1 + obNeck.waist; y: obNeck.cy; controlX: obNeck.bx1 - obNeck.waist; controlY: obNeck.pillBottom + obNeck.g * 0.55 }
                PathLine { x: obNeck.cx + obNeck.w - obNeck.rr; y: obNeck.cy }
                PathArc { x: obNeck.cx + obNeck.w; y: obNeck.cy + obNeck.rr; radiusX: obNeck.rr; radiusY: obNeck.rr }
                PathLine { x: obNeck.cx + obNeck.w; y: obNeck.cy + obNeck.h - obNeck.rr }
                PathArc { x: obNeck.cx + obNeck.w - obNeck.rr; y: obNeck.cy + obNeck.h; radiusX: obNeck.rr; radiusY: obNeck.rr }
                PathLine { x: obNeck.cx + obNeck.rr; y: obNeck.cy + obNeck.h }
                PathArc { x: obNeck.cx; y: obNeck.cy + obNeck.h - obNeck.rr; radiusX: obNeck.rr; radiusY: obNeck.rr }
                PathLine { x: obNeck.cx; y: obNeck.cy + obNeck.rr }
                PathArc { x: obNeck.cx + obNeck.rr; y: obNeck.cy; radiusX: obNeck.rr; radiusY: obNeck.rr }
                PathLine { x: obNeck.bx0 - obNeck.waist; y: obNeck.cy }
                PathQuad { x: obNeck.bx0; y: obNeck.pillBottom - obNeck.mouth; controlX: obNeck.bx0 + obNeck.waist; controlY: obNeck.pillBottom + obNeck.g * 0.55 }
            }
            ShapePath {   // outline (open: no line across the pill's mouth)
                fillColor: "transparent"
                strokeWidth: 1.5
                strokeColor: Theme.withAlpha(obNeck.edge, 0.9 * obNeck.edgeOn)
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                startX: obNeck.bx1; startY: obNeck.pillBottom - obNeck.mouth
                PathQuad { x: obNeck.bx1 + obNeck.waist; y: obNeck.cy; controlX: obNeck.bx1 - obNeck.waist; controlY: obNeck.pillBottom + obNeck.g * 0.55 }
                PathLine { x: obNeck.cx + obNeck.w - obNeck.rr; y: obNeck.cy }
                PathArc { x: obNeck.cx + obNeck.w; y: obNeck.cy + obNeck.rr; radiusX: obNeck.rr; radiusY: obNeck.rr }
                PathLine { x: obNeck.cx + obNeck.w; y: obNeck.cy + obNeck.h - obNeck.rr }
                PathArc { x: obNeck.cx + obNeck.w - obNeck.rr; y: obNeck.cy + obNeck.h; radiusX: obNeck.rr; radiusY: obNeck.rr }
                PathLine { x: obNeck.cx + obNeck.rr; y: obNeck.cy + obNeck.h }
                PathArc { x: obNeck.cx; y: obNeck.cy + obNeck.h - obNeck.rr; radiusX: obNeck.rr; radiusY: obNeck.rr }
                PathLine { x: obNeck.cx; y: obNeck.cy + obNeck.rr }
                PathArc { x: obNeck.cx + obNeck.rr; y: obNeck.cy; radiusX: obNeck.rr; radiusY: obNeck.rr }
                PathLine { x: obNeck.bx0 - obNeck.waist; y: obNeck.cy }
                PathQuad { x: obNeck.bx0; y: obNeck.pillBottom - obNeck.mouth; controlX: obNeck.bx0 + obNeck.waist; controlY: obNeck.pillBottom + obNeck.g * 0.55 }
            }
        }

        Item {
            id: obNeckCard
            x: obNeck.cx; y: obNeck.cy; width: obNeck.w; height: obNeck.h
            clip: true
            opacity: Math.max(0, Math.min(1, (obNeck.progress - 0.35) / 0.5))

            HoverHandler { onHoveredChanged: root.controller.obNeckHovered = hovered }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.notificationModel.activate()
            }

            Item {
                id: obNeckContent
                x: 14; y: 12
                width: obNeck.cardW - 28
                implicitHeight: Math.max(40, obNeckText.implicitHeight)

                Rectangle {
                    id: obNeckIcon
                    width: 40; height: 40; radius: 12
                    color: Theme.withAlpha(Theme.primary, 0.22)
                    clip: true
                    Image {
                        anchors.fill: parent
                        source: root.notificationModel.imageSource
                        fillMode: Image.PreserveAspectCrop
                        visible: status === Image.Ready
                        asynchronous: true
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: root.notificationModel.imageSource.length === 0
                        text: (root.notificationModel.appName || root.notificationModel.summary || "?").charAt(0).toUpperCase()
                        color: Theme.primary
                        font.family: Theme.fontFamily
                        font.pixelSize: 18
                        font.weight: Font.DemiBold
                    }
                }

                Column {
                    id: obNeckText
                    anchors.left: obNeckIcon.right; anchors.leftMargin: 12
                    anchors.right: obNeckClose.left; anchors.rightMargin: 8
                    spacing: 2
                    Text {
                        width: parent.width
                        text: root.notificationModel.summary
                        color: Theme.surfaceText
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeMedium
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    Text {
                        width: parent.width
                        text: [root.notificationModel.timeText, root.notificationModel.appName].filter(t => t && t.length).join(" • ")
                        color: Theme.surfaceVariantText
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        elide: Text.ElideRight
                        visible: text.length > 0
                    }
                    Text {
                        width: parent.width
                        text: root.notificationModel.body
                        textFormat: Text.PlainText
                        color: Theme.surfaceText
                        opacity: 0.85
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        wrapMode: Text.Wrap
                        maximumLineCount: 3
                        elide: Text.ElideRight
                        visible: text.length > 0
                    }
                }

                Rectangle {
                    id: obNeckClose
                    anchors.right: parent.right
                    width: 24; height: 24; radius: 12
                    color: obNeckCloseArea.containsMouse ? Theme.withAlpha(Theme.primary, 0.3) : "transparent"
                    Text {
                        anchors.centerIn: parent
                        text: "✕"
                        color: Theme.surfaceVariantText
                        font.pixelSize: 12
                    }
                    MouseArea {
                        id: obNeckCloseArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.notificationModel.dismiss()
                    }
                }
            }
        }
    }

    function updateFittsPointerInside() {'''

ENV_OLD = [
    "        x: (motion.running ? Math.min(root.motionStartBounds.x, root.targetVisualX) : root.targetVisualX) - overshootBudget\n",
    "        y: (motion.running ? Math.min(root.motionStartBounds.y, root.targetVisualY) : root.targetVisualY) - overshootBudget\n",
    "        width: (motion.running ? Math.max(root.motionStartBounds.x + root.motionStartBounds.width, root.targetVisualX + motion.targetWidth) : root.targetVisualX + motion.targetWidth) + overshootBudget - x\n",
    "        height: (motion.running ? Math.max(root.motionStartBounds.y + root.motionStartBounds.height, root.targetVisualY + motion.targetHeight) : root.targetVisualY + motion.targetHeight) + overshootBudget - y\n",
]
ENV_NEW = (
    ENV_OLD[0].replace("        x:", "        readonly property real obBaseX:")
    + ENV_OLD[1].replace("        y:", "        readonly property real obBaseY:")
    + ENV_OLD[2].replace("        width:", "        readonly property real obBaseR:").replace(" - x\n", "\n")
    + ENV_OLD[3].replace("        height:", "        readonly property real obBaseB:").replace(" - y\n", "\n")
    + "        // Obsidian Bloom neck: the card below the pill takes input too.\n"
    + "        x: obNeck.maskOn ? Math.min(obBaseX, obNeck.maskX) : obBaseX\n"
    + "        y: obNeck.maskOn ? Math.min(obBaseY, obNeck.maskY) : obBaseY\n"
    + "        width: (obNeck.maskOn ? Math.max(obBaseR, obNeck.maskX + obNeck.maskW) : obBaseR) - x\n"
    + "        height: (obNeck.maskOn ? Math.max(obBaseB, obNeck.maskY + obNeck.maskH) : obBaseB) - y\n"
)

patch("Modules/DIsland/DIslandSurface.qml", [
    ("import QtQuick\n", "import QtQuick\nimport QtQuick.Shapes\n"),
    ("".join(ENV_OLD), ENV_NEW),
    ("\n    function updateFittsPointerInside() {", NECK),
    # While the neck is out, the pill wears the same outline, so pill + neck + card read as one shape
    ('        border.width: root.notificationAccentColor !== "transparent" ? 1.5 :',
     '        border.width: (obNeck.progress > 0.05 || root.notificationAccentColor.a > 0) ? 1.5 :'),
    ('        border.color: root.notificationAccentColor !== "transparent" ? root.notificationAccentColor :',
     '        border.color: obNeck.progress > 0.05 ? Theme.withAlpha(obNeck.edge, 0.9 * obNeck.edgeOn) : root.notificationAccentColor.a > 0 ? root.notificationAccentColor :'),
])
print("island neck patch applied")
