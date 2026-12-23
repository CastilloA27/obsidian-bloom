#!/usr/bin/env python3
"""Obsidian Bloom: island notification "liquid neck" (SPEC custom piece #4).

While a notification is showing and the island is not expanded, the pill stays as it is and a
card drips out of it (Gemini reference docs/reference/gemini/island-notification.gif): the pill's underside
sags into a drop on a stretching stem, the bulb spreads into the card, the stem stays as a thin liquid neck
(one filled path: no seam). Dismiss runs it backwards. The card shows icon, title, "time • app", body; x dismisses, a click activates; hovering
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
        readonly property real slow: Math.max(1, Number(Quickshell.env("OB_SLOWMO")) || 1)   // test sessions only
        readonly property real pillX: root.currentVisualX
        readonly property real pillW: root.currentVisualWidth
        readonly property real pillBottom: root.currentVisualY + root.currentVisualHeight
        readonly property real pillR: Math.min(root.currentVisualHeight / 2, pillW / 2)
        readonly property real cardW: Math.max(pillW, 380)
        property real cardH: 64
        Binding {   // held while closing: the text is already gone then, and the card would shrink a step
            target: obNeck; property: "cardH"
            value: Math.max(64, obNeckContent.implicitHeight + 24)
            when: obNeck.shown; restoreMode: Binding.RestoreNone
        }
        readonly property real gap: 26     // stem length while the card is shown (Gemini reference: a long liquid neck)
        // Outline traced around stem + card (one glowing liquid shape)
        readonly property color edge: root.notificationAccentColor.a > 0 ? root.notificationAccentColor : Theme.primary  // (a color never !== "transparent")
        readonly property real edgeOn: Math.max(0, Math.min(1, progress * 3))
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
            // carry on from the shape on screen, so a dismiss (or a new notification) mid-way never jumps
            d0 = drop; s0 = stretch; h0 = growH; w0 = growW; q0 = progress;
            entering = shown;
            clock = 0;
            if (shown) obNeckIn.start(); else obNeckOut.start();
        }
        // In: the pill morphs into its notification face first, then the drip: a drop sags out of the pill's
        // underside on a stretching stem, its bulb spreads into the card; the stem stays as a thin neck.
        // Stem, card height and card width each run on their own spring (response s, damping fraction).
        // Out: content fades, the card shrinks back to a drop, the stem thins and pulls it up.
        property var pack: ({})
        FileView {
            path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/obsidian-bloom/motion-pack.json"
            watchChanges: true
            printErrors: false
            onFileChanged: reload()
            onLoaded: { try { obNeck.pack = JSON.parse(text()); } catch (e) {} }
        }
        readonly property var tune: {
            const t = { "pause": 140, "drop": 230, "stemR": 0.42, "stemD": 0.50, "card": 260, "cardR": 0.42, "cardD": 0.60, "wide": 70, "wideR": 0.42, "wideD": 0.72, "out": 460 };
            Object.assign(t, obNeck.pack.neck || {});   // the chosen animation pack (hypr/motion.lua)
            for (const kv of String(Quickshell.env("OB_NECK_TUNE") || "").split(",")) {   // test sessions only: "stemR=0.4,cardD=0.5"
                const i = kv.indexOf("=");
                if (i > 0) t[kv.slice(0, i)] = Number(kv.slice(i + 1));
            }
            return t;
        }
        readonly property real inMs: 1100   // long enough for every spring to settle
        property bool entering: false
        property real clock: 0              // ms since the current direction started
        property real d0: 0
        property real s0: 0
        property real h0: 0
        property real w0: 0
        property real q0: 0
        SequentialAnimation {
            id: obNeckIn
            PauseAnimation { duration: root.reducedMotion || obNeck.q0 > 0 ? 0 : obNeck.tune.pause * obNeck.slow }
            ParallelAnimation {
                NumberAnimation { target: obNeck; property: "progress"; from: obNeck.q0; to: 1; duration: root.reducedMotion ? 0 : (obNeck.tune.card + obNeck.tune.cardR * 900) * obNeck.slow; easing.type: Easing.Linear }
                NumberAnimation { target: obNeck; property: "clock"; from: 0; to: obNeck.inMs; duration: root.reducedMotion ? 0 : obNeck.inMs * obNeck.slow; easing.type: Easing.Linear }
            }
        }
        NumberAnimation { id: obNeckOut; target: obNeck; property: "progress"; to: 0; duration: root.reducedMotion ? 0 : obNeck.tune.out * obNeck.slow; easing.type: Easing.InQuad }

        // 0 -> 1 on a damped spring, ms after its start (response = seconds, damping = fraction of critical)
        function spring(ms, response, damping) {
            if (ms <= 0) return 0;
            const t = ms / 1000, w = 2 * Math.PI / response, z = Math.min(damping, 0.999), wd = w * Math.sqrt(1 - z * z);
            return 1 - Math.exp(-z * w * t) * (Math.cos(wd * t) + z * w / wd * Math.sin(wd * t));
        }
        function c01(x) { return Math.max(0, Math.min(1, x)); }
        function sm(x) { x = c01(x); return x * x * (3 - 2 * x); }
        function lerp(a, b, k) { return a + (b - a) * k; }

        // ---- geometry: each part on its own curve ----
        readonly property real p: Math.max(0, progress)
        readonly property real back: q0 > 0 ? c01(p / q0) : 0        // out: 1 -> 0 from wherever it was
        readonly property real drop: entering ? lerp(d0, 1, sm(clock / tune.drop)) : d0 * sm(back / 0.3)                              // the bulb forms
        readonly property real stretch: entering ? lerp(s0, 1, spring(clock, tune.stemR, tune.stemD)) : s0 * sm(back / 0.5)           // the stem stretches down
        readonly property real growH: entering ? lerp(h0, 1, spring(clock - tune.card, tune.cardR, tune.cardD)) : h0 * sm((back - 0.32) / 0.68)
        readonly property real growW: entering ? lerp(w0, 1, spring(clock - tune.card - tune.wide, tune.wideR, tune.wideD)) : w0 * sm((back - 0.32) / 0.68)
        readonly property real m: c01(growW)
        readonly property real d: 26 * drop                          // bulb diameter
        readonly property real sx: pillX + pillW / 2                 // stem centre
        readonly property real topY: pillBottom - mouth
        readonly property real len: gap * stretch                    // stem length (top of bulb/card below the pill)
        readonly property real w: Math.max(0, lerp(d, cardW, growW))
        readonly property real h: Math.max(0, lerp(d, cardH, growH))
        readonly property real cx: sx - w / 2
        readonly property real cy: pillBottom + len
        readonly property real rr: Math.max(0, Math.min(lerp(d / 2, 18, sm((p - 0.4) / 0.6)), h / 2, w / 2))
        readonly property real a: Math.min(lerp(2.5, 8, sm(p / 0.6)), w / 2)        // stem half width
        readonly property real f1: Math.min(lerp(5, 15, sm(p / 0.6)), pillW / 2 - pillR + 6, len * 0.6)   // flare into the pill
        readonly property real f2: Math.max(0, Math.min(lerp(2, 15, m), w / 2 - a - rr, len * 0.5))       // flare into the card
        readonly property real k: 0.55

        // open outline (no line across the pill's mouth) and the closed fill share one path
        readonly property string outlinePath: {
            const sx = obNeck.sx, a = obNeck.a, T = obNeck.topY, f1 = obNeck.f1, f2 = obNeck.f2, k = obNeck.k;
            const cy = obNeck.cy, cx = obNeck.cx, w = obNeck.w, h = obNeck.h, r = obNeck.rr;
            const L = sx - a, R = sx + a;
            return `M ${R + f1} ${T}`
                + ` C ${R + f1 - k * f1} ${T} ${R} ${T + f1 - k * f1} ${R} ${T + f1}`
                + ` L ${R} ${cy - f2}`
                + ` C ${R} ${cy - f2 + k * f2} ${R + f2 - k * f2} ${cy} ${R + f2} ${cy}`
                + ` L ${cx + w - r} ${cy}`
                + ` C ${cx + w - r + k * r} ${cy} ${cx + w} ${cy + r - k * r} ${cx + w} ${cy + r}`
                + ` L ${cx + w} ${cy + h - r}`
                + ` C ${cx + w} ${cy + h - r + k * r} ${cx + w - r + k * r} ${cy + h} ${cx + w - r} ${cy + h}`
                + ` L ${cx + r} ${cy + h}`
                + ` C ${cx + r - k * r} ${cy + h} ${cx} ${cy + h - r + k * r} ${cx} ${cy + h - r}`
                + ` L ${cx} ${cy + r}`
                + ` C ${cx} ${cy + r - k * r} ${cx + r - k * r} ${cy} ${cx + r} ${cy}`
                + ` L ${L - f2} ${cy}`
                + ` C ${L - f2 + k * f2} ${cy} ${L} ${cy - f2 + k * f2} ${L} ${cy - f2}`
                + ` L ${L} ${T + f1}`
                + ` C ${L} ${T + f1 - k * f1} ${L - f1 + k * f1} ${T} ${L - f1} ${T}`;
        }

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            visible: obNeck.h > 0.5
            ShapePath {   // soft glow under the rim
                fillColor: "transparent"
                strokeWidth: 6
                strokeColor: Theme.withAlpha(obNeck.edge, 0.22 * obNeck.edgeOn)
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                PathSvg { path: obNeck.outlinePath }
            }
            ShapePath {   // glass body (closed along the pill's underside)
                strokeWidth: -1
                fillColor: root.effectiveSurfaceColor
                PathSvg { path: obNeck.outlinePath + " Z" }
            }
            ShapePath {   // rim
                fillColor: "transparent"
                strokeWidth: 1.5
                strokeColor: Theme.withAlpha(obNeck.edge, 0.9 * obNeck.edgeOn)
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                PathSvg { path: obNeck.outlinePath }
            }
        }

        Item {
            id: obNeckCard
            x: obNeck.cx; y: obNeck.cy; width: obNeck.w; height: obNeck.h
            clip: true
            opacity: obNeck.shown ? Math.max(0, Math.min(1, (obNeck.progress - 0.6) / 0.35)) : 0   // content once the card has formed; gone at once on dismiss (the model is already empty)
            Behavior on opacity { enabled: !obNeck.shown; NumberAnimation { duration: 90 * obNeck.slow } }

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
    ("import QtQuick\n", "import QtQuick\nimport QtQuick.Shapes\nimport Quickshell\nimport Quickshell.Io\n"),
    ("".join(ENV_OLD), ENV_NEW),
    ("\n    function updateFittsPointerInside() {", NECK),
    # While the neck is out, the pill wears the same outline, so pill + neck + card read as one shape
    ('        border.width: root.notificationAccentColor !== "transparent" ? 1.5 :',
     '        border.width: (obNeck.progress > 0.05 || root.notificationAccentColor.a > 0) ? 1.5 :'),
    ('        border.color: root.notificationAccentColor !== "transparent" ? root.notificationAccentColor :',
     '        border.color: obNeck.progress > 0.05 ? Theme.withAlpha(obNeck.edge, 0.9 * obNeck.edgeOn) : root.notificationAccentColor.a > 0 ? root.notificationAccentColor :'),
])
print("island neck patch applied")
