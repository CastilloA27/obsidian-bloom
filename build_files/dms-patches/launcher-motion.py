#!/usr/bin/env python3
"""Obsidian Bloom: launcher open/close motion (SPEC: "rises from the bulge, results stagger in, ~300 ms").

Works on DMS's own "fluid" launcher path: one spring drives a body rectangle that the glass, blur, border and
content clip all follow. This swaps the rectangle's path and the spring, and lets the result rows arrive one by one.
Kinds: now (DMS), rise, liquid (rise with a neck to the bulge), unfold, pill (flies up, then unfolds), zoom.
OB_LAUNCHER="kind,response s,damping,stagger ms" overrides the default (motion-picker test sessions); OB_SLOWMO slows it.

Usage: launcher-motion.py <dms-root>
"""
import sys

root = sys.argv[1].rstrip("/")
DEFAULT = "zoom,0.34,0.58,260"


def patch(path, edits):
    p = f"{root}/{path}"
    s = open(p).read()
    for old, new in edits:
        assert s.count(old) == 1, f"DMS changed {path}: update launcher-motion.py ({old[:60]!r}: {s.count(old)})"
        s = s.replace(old, new)
    open(p, "w").write(s)


HOST = "Modals/DLauncherV2/DLauncherV2ModalHost.qml"
patch(HOST, [
    ("import QtQuick\n", "import QtQuick\nimport QtQuick.Shapes\n"),
    ("    readonly property rect fluidBody: ", '''    // ---- Obsidian Bloom launcher motion ----
    readonly property var obSpec: (Quickshell.env("OB_LAUNCHER") || "%s").split(",")
    readonly property string obKind: spotlight || frameOwnsConnectedChrome ? "now" : obSpec[0]
    // Animation packs (hypr/motion.lua) set modalAnimationDuration: Snap 120, Bloom 250, Silk 420 ms. Snap and Silk don't bounce.
    readonly property real obPace: Math.max(0.3, Math.min(3, SettingsData.modalAnimationDuration / 250))
    readonly property bool obCalm: obPace < 0.7 || obPace > 1.4
    readonly property real obSlow: Math.max(1, Number(Quickshell.env("OB_SLOWMO")) || 1) * obPace
    readonly property bool obOn: obKind !== "now"
    readonly property bool obPath: obOn && obKind !== "zoom"
    readonly property real obOmega: 2 * Math.PI / (Math.max(0.05, Number(obSpec[1]) || 0.3) * obSlow * (spotlightOpen ? 1 : 0.72))
    readonly property real obDamp: spotlightOpen && !obCalm ? (Number(obSpec[2]) || 0.8) : 1
    property real obReveal: 1   // 0..1 while the result rows arrive
    readonly property real obStagger: obPace < 0.7 ? 0 : (Number(obSpec[3]) || 0) * obSlow
    SequentialAnimation {   // the rows start once the panel has mostly arrived
        id: obRevealAnim
        PropertyAction { target: root; property: "obReveal"; value: 0 }
        PauseAnimation { duration: 0.38 * 1000 * (Number(root.obSpec[1]) || 0) * root.obSlow }
        NumberAnimation { target: root; property: "obReveal"; to: 1; duration: root.obStagger }
    }
    function obSmooth(t) { t = Math.max(0, Math.min(1, t)); return t * t * (3 - 2 * t); }
    function obBody(p) {
        const W = alignedWidth, H = contentSurfaceHeight, bottom = screenHeight - alignedY;
        const q = Math.min(p, 1 + 14 / Math.max(1, H));   // bounce at most 14 px past the end
        const mix = (a, b, t) => a + (b - a) * t;
        const rect = (w, h, y) => Qt.rect((W - Math.max(1, w)) / 2, y, Math.max(1, w), Math.max(1, h));
        const pill = Math.min(H, 68);
        if (obKind === "unfold")
            return rect(mix(W * 0.45, W, obSmooth(q / 0.45)), q < 0.3 ? pill : mix(pill, H, (q - 0.3) / 0.7), 0);
        if (obKind === "pill") {
            const up = obSmooth(q / 0.55), open = Math.max(0, (q - 0.5) / 0.5);
            return rect(mix(mix(110, W * 0.5, up), W, obSmooth(open * 1.3)), mix(mix(14, pill, up), H, open), mix(bottom - 14, 0, up));
        }
        // rise / liquid: a drop leaves the bulge, narrower than tall at first, and spreads as it lands
        const h = mix(14, H, Math.max(0, q));
        return rect(mix(110, W, Math.pow(Math.max(0, q), 1.35)), h, mix(bottom - 14, 0, Math.max(0, q)));
    }
    readonly property rect fluidBody: _fluidMotionActive && obPath ? obBody(morph.value) : ''' % DEFAULT),
    ("        reducedMotion: root.launcherAnimationDuration <= 0\n        positionEpsilon: 0.001\n        velocityEpsilon: 0.001\n"
     "        stiffness: Theme.springPreset(\"default\", root.launcherAnimationDuration).stiffness\n"
     "        damping: Theme.springPreset(\"default\", root.launcherAnimationDuration).damping\n",
     "        reducedMotion: root.launcherAnimationDuration <= 0\n        positionEpsilon: 0.001\n        velocityEpsilon: 0.001\n"
     "        stiffness: root.obOn ? root.obOmega * root.obOmega : Theme.springPreset(\"default\", root.launcherAnimationDuration).stiffness\n"
     "        damping: root.obOn ? 2 * root.obDamp * root.obOmega : Theme.springPreset(\"default\", root.launcherAnimationDuration).damping\n"),
    ("            _fluidMotionActive = Theme.isFluidEffect;\n",
     "            _fluidMotionActive = Theme.isFluidEffect && obKind !== \"zoom\";\n"),
    ("        morph.retarget(floatingMotionVisible ? 1 : 0);\n",
     "        morph.retarget(floatingMotionVisible ? 1 : 0);\n"
     "        if (floatingMotionVisible && obOn && obStagger > 0)\n            obRevealAnim.restart();\n"
     "        else if (floatingMotionVisible) {\n            obRevealAnim.stop();\n            obReveal = 1;\n        }\n"),
    ("root._fluidMotionActive || root.spotlight ? 1 : 0.96 + 0.04 * morph.value",
     "root._fluidMotionActive || root.spotlight ? 1 : (root.obKind === \"zoom\" ? 0.72 + 0.28 * morph.value : 0.96 + 0.04 * morph.value)"),
    ("                ElevationShadow {\n                    anchors.fill: root._fluidMotionActive ? undefined : contentWrapper\n",
     '''                // liquid: the drop stays joined to the bulge by a neck that thins out and lets go
                Shape {
                    id: obNeck
                    readonly property real grow: Math.max(0, Math.min(1, morph.value / 0.62))
                    readonly property real w: 46 * Math.pow(1 - grow, 0.8)
                    readonly property real cx: parent.width / 2
                    readonly property real y0: root.fluidBody.y + root.fluidBody.height - Math.min(18, root.fluidBody.height / 2)
                    readonly property real y1: root.screenHeight - root.alignedY
                    readonly property real topW: Math.min(root.fluidBody.width * 0.32, 90)
                    readonly property real my: (y0 + y1) / 2
                    visible: root.obKind === "liquid" && root._fluidMotionActive && grow < 1 && morph.value > 0.01
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        fillColor: root.backgroundColor
                        strokeColor: Theme.withAlpha(Theme.primary, 0.5)
                        strokeWidth: 1.2
                        startX: obNeck.cx - 70; startY: obNeck.y1
                        PathCubic { x: obNeck.cx - obNeck.w / 2; y: obNeck.my; control1X: obNeck.cx - 22; control1Y: obNeck.y1; control2X: obNeck.cx - obNeck.w / 2; control2Y: obNeck.my + (obNeck.y1 - obNeck.my) * 0.45 }
                        PathCubic { x: obNeck.cx - obNeck.topW; y: obNeck.y0; control1X: obNeck.cx - obNeck.w / 2; control1Y: obNeck.my - (obNeck.my - obNeck.y0) * 0.45; control2X: obNeck.cx - obNeck.topW * 0.35; control2Y: obNeck.y0 }
                        PathLine { x: obNeck.cx + obNeck.topW; y: obNeck.y0 }
                        PathCubic { x: obNeck.cx + obNeck.w / 2; y: obNeck.my; control1X: obNeck.cx + obNeck.topW * 0.35; control1Y: obNeck.y0; control2X: obNeck.cx + obNeck.w / 2; control2Y: obNeck.my - (obNeck.my - obNeck.y0) * 0.45 }
                        PathCubic { x: obNeck.cx + 70; y: obNeck.y1; control1X: obNeck.cx + obNeck.w / 2; control1Y: obNeck.my + (obNeck.y1 - obNeck.my) * 0.45; control2X: obNeck.cx + 22; control2Y: obNeck.y1 }
                    }
                }

                ElevationShadow {
                    anchors.fill: root._fluidMotionActive ? undefined : contentWrapper
'''),
    ("                        active: root._fluidMotionActive\n                        body: root.fluidBody\n",
     "                        active: root._fluidMotionActive\n                        obRide: root.obPath\n                        body: root.fluidBody\n"),
])

# The content travels with the moving body instead of being uncovered in place
patch("Widgets/SurfaceContentClip.qml", [
    ("    property bool active: false\n", "    property bool active: false\n    property bool obRide: false // Obsidian Bloom launcher\n"),
    ("        y: -root.y\n", "        y: root.obRide && root.active ? 0 : -root.y\n"),
    # its search bar shows as soon as the body is wide enough, however low the body still is
    ("        opacity: root.active ? ", "        opacity: root.active && root.obRide ? Math.max(0, Math.min(1, (root.body.width / Math.max(1, root.targetRect.width) - 0.4) * 2.5)) : root.active ? "),
])

patch("Modals/DLauncherV2/LauncherContent.qml", [
    ("ResultsList {\n", "ResultsList {\n                obReveal: root.parentModal?.obReveal ?? 1\n"),
])

RL = "Modals/DLauncherV2/ResultsList.qml"
patch(RL, [
    ("    id: root\n", "    id: root\n\n    property real obReveal: 1 // Obsidian Bloom: rows arrive one by one, top first\n"),
    ("                Component.onCompleted: mainListView.fadeIn(delegateRoot, index)\n",
     '''                readonly property real obIn: {
                    if (root.obReveal >= 1)
                        return 1;
                    const at = Math.max(0, Math.min(1, (y - mainListView.contentY) / Math.max(1, mainListView.height)));
                    const t = Math.max(0, Math.min(1, (root.obReveal - at * 0.55) / 0.45));
                    return 1 - Math.pow(1 - t, 3);
                }
                readonly property real obShift: 26 * (1 - obIn)
                transform: Translate { y: delegateRoot.obShift }

                Component.onCompleted: mainListView.fadeIn(delegateRoot, index)
'''),
    ("                animate: root._selectionMotionReady\n", "                animate: root._selectionMotionReady\n                opacity: mainListView.currentItem?.obIn ?? 1\n"),
    ("                        y: delegateRoot.y\n", "                        y: delegateRoot.y + delegateRoot.obShift\n"),
    ("                        opacity: delegateRoot.opacity\n                        color", "                        opacity: delegateRoot.opacity * delegateRoot.obIn\n                        color"),
    ("                                    y: delegateRoot.y + LauncherMetrics.tileGap / 2\n", "                                    y: delegateRoot.y + delegateRoot.obShift + LauncherMetrics.tileGap / 2\n"),
    ("                                    opacity: delegateRoot.opacity\n", "                                    opacity: delegateRoot.opacity * delegateRoot.obIn\n"),
])
p = f"{root}/{RL}"
s = open(p).read()
for kind in ("header", "list_item", "grid_row"):
    old = f'                    active: delegateRoot.rowType === "{kind}"\n                    visible: active\n'
    assert s.count(old) == 1, f"DMS changed {RL}: update launcher-motion.py ({kind})"
    s = s.replace(old, old + "                    opacity: delegateRoot.obIn\n")
open(p, "w").write(s)
print("launcher motion patch applied")
