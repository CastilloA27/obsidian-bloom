#!/usr/bin/env python3
"""Obsidian Bloom dock (SPEC #3, owner's picks 2026-12-16): liquid reveal + glowing running dots + launch bounce.

- Grow from the bulge: the dock scales up out of the bottom centre (OutBack) instead of popping in at full size, and
  shrinks back into it when hiding; the bulge plugin shrinks at the same time (it "pours" into the dock).
- Liquid bridge: during that motion only, a thin waisted bridge joins dock and bulge, then pinches off like a drop.
  (v1 kept a wide neck under the dock at rest + a swelling bulge: the owner found the result ugly, 2026-12-16.)
- Running dots glow in the accent colour (focused = full, others softer).
- Launch bounce: clicking an app that isn't running bounces its icon until its window shows up (max 3 hops).
Glass body + purple rim are DMS settings (transparency, border primary) + a Hyprland blur rule on `dms:dock`.

Usage: dock-liquid.py <dms-root>. Fails loudly if DMS changed the lines it hooks into.
"""
import sys

root = sys.argv[1].rstrip("/")


def patch(path, edits):
    p = f"{root}/{path}"
    s = open(p).read()
    for old, new, count in edits:
        assert s.count(old) == count, f"DMS changed {path}: update dock-liquid.py ({old[:60]!r})"
        s = s.replace(old, new)
    open(p, "w").write(s)


NECK = r'''                // ---- Obsidian Bloom: liquid neck between the screen edge (bulge) and the dock body ----
                Shape {
                    id: obNeck
                    readonly property bool obOn: !dock.isVertical && dock.config.position === SettingsData.Position.Bottom
                        && dock.hasApps && !usesConnectedFrameChrome
                    // a thin bridge that only lives while the dock rises out of / sinks into the bulge: it stretches,
                    // then pinches off like a separating drop (at rest the dock floats clean above the bulge)
                    property real ob_amount: 0
                    Connections {
                        target: dock
                        function onRevealChanged() { if (obNeck.obOn && Theme.shortDuration > 0) obBridge.restart() }
                    }
                    SequentialAnimation {
                        id: obBridge
                        NumberAnimation { target: obNeck; property: "ob_amount"; from: 0; to: 1; duration: 140; easing.type: Easing.OutQuad }
                        PauseAnimation { duration: 70 }
                        NumberAnimation { target: obNeck; property: "ob_amount"; to: 0; duration: 320; easing.type: Easing.InOutCubic }
                    }
                    // the screen edge in this (sliding) container's coordinates
                    readonly property real ob_edge: dockContainer.height - dockSlide.y
                    readonly property real ob_top: dockBackground.y + dockBackground.height
                    readonly property real ob_gap: ob_edge - ob_top
                    readonly property real ob_cx: dockBackground.x + dockBackground.width / 2
                    readonly property real ob_tw: Math.max(0, Math.min(dockBackground.width / 2 - dock.surfaceRadius, 40)) * ob_amount
                    readonly property real ob_bw: 34 * ob_amount
                    readonly property real ob_waist: 0.2
                    visible: obOn && ob_gap > 0.5 && ob_amount > 0.02
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer

                    ShapePath {
                        strokeWidth: -1
                        fillColor: dock.surfaceColor
                        startX: obNeck.ob_cx - obNeck.ob_tw; startY: obNeck.ob_top
                        PathCubic {
                            x: obNeck.ob_cx - obNeck.ob_bw; y: obNeck.ob_edge
                            control1X: obNeck.ob_cx - obNeck.ob_tw * obNeck.ob_waist; control1Y: obNeck.ob_top + obNeck.ob_gap * 0.55
                            control2X: obNeck.ob_cx - obNeck.ob_bw * 0.8; control2Y: obNeck.ob_edge - obNeck.ob_gap * 0.15
                        }
                        PathLine { x: obNeck.ob_cx + obNeck.ob_bw; y: obNeck.ob_edge }
                        PathCubic {
                            x: obNeck.ob_cx + obNeck.ob_tw; y: obNeck.ob_top
                            control1X: obNeck.ob_cx + obNeck.ob_bw * 0.8; control1Y: obNeck.ob_edge - obNeck.ob_gap * 0.15
                            control2X: obNeck.ob_cx + obNeck.ob_tw * obNeck.ob_waist; control2Y: obNeck.ob_top + obNeck.ob_gap * 0.55
                        }
                        PathLine { x: obNeck.ob_cx - obNeck.ob_tw; y: obNeck.ob_top }
                    }
                    // the dock's rim continues down the neck's sides
                    ShapePath {
                        fillColor: "transparent"
                        strokeWidth: dock.config.borderEnabled ? Math.max(1, dock.borderThickness) : 0
                        strokeColor: Theme.withAlpha(Theme.primary, dock.config.borderOpacity * Math.min(1, obNeck.ob_amount))
                        capStyle: ShapePath.RoundCap
                        startX: obNeck.ob_cx - obNeck.ob_tw; startY: obNeck.ob_top
                        PathCubic {
                            x: obNeck.ob_cx - obNeck.ob_bw; y: obNeck.ob_edge
                            control1X: obNeck.ob_cx - obNeck.ob_tw * obNeck.ob_waist; control1Y: obNeck.ob_top + obNeck.ob_gap * 0.55
                            control2X: obNeck.ob_cx - obNeck.ob_bw * 0.8; control2Y: obNeck.ob_edge - obNeck.ob_gap * 0.15
                        }
                        PathMove { x: obNeck.ob_cx + obNeck.ob_bw; y: obNeck.ob_edge }
                        PathCubic {
                            x: obNeck.ob_cx + obNeck.ob_tw; y: obNeck.ob_top
                            control1X: obNeck.ob_cx + obNeck.ob_bw * 0.8; control1Y: obNeck.ob_edge - obNeck.ob_gap * 0.15
                            control2X: obNeck.ob_cx + obNeck.ob_tw * obNeck.ob_waist; control2Y: obNeck.ob_top + obNeck.ob_gap * 0.55
                        }
                    }
                }

                Item {
                    id: dockBackground
'''

GROW = '''                id: dockContainer
                // Obsidian Bloom: the dock grows out of the bulge (bottom centre) with a soft overshoot instead of
                // arriving at full size; hiding shrinks it back down into the bulge
                property real obGrow: dock.reveal ? 1 : 0.3
                Behavior on obGrow {
                    NumberAnimation {
                        duration: dock.reveal ? 420 : 200
                        easing.type: dock.reveal ? Easing.OutBack : Easing.InCubic
                        easing.overshoot: 1.3
                    }
                }
                scale: (!dock.isVertical && dock.config.position === SettingsData.Position.Bottom && Theme.shortDuration > 0) ? obGrow : 1
                transformOrigin: Item.Bottom
'''

patch("Modules/Dock/DockBody.qml", [
    ("                Item {\n                    id: dockBackground\n", NECK, 1),
    ("                id: dockContainer\n", GROW, 1),
])
# Shape lives in QtQuick.Shapes
p = f"{root}/Modules/Dock/DockBody.qml"
s = open(p).read()
if "import QtQuick.Shapes" not in s:
    assert "\nimport QtQuick\n" in s, "DMS changed DockBody.qml imports: update dock-liquid.py"
    s = s.replace("\nimport QtQuick\n", "\nimport QtQuick\nimport QtQuick.Shapes\n", 1)
    open(p, "w").write(s)

DOT_OLD = '                    color: !appData ? "transparent" : (dotFocused ? Theme.primary : Theme.surfaceTextSecondary)\n'
DOT_NEW = ('                    // Obsidian Bloom: running dots glow in the accent colour\n'
           '                    color: !appData ? "transparent" : (dotFocused ? Theme.primary : Theme.withAlpha(Theme.primary, 0.6))\n'
           '                    layer.enabled: !!appData\n'
           '                    layer.effect: MultiEffect {\n'
           '                        shadowEnabled: true\n'
           '                        shadowColor: Theme.primary\n'
           '                        shadowBlur: 0.9\n'
           '                        shadowHorizontalOffset: 0\n'
           '                        shadowVerticalOffset: 0\n'
           '                        shadowOpacity: dotFocused ? 1 : 0.6\n'
           '                        blurMax: 12\n'
           '                    }\n')

BOUNCE = '''
    // ---- Obsidian Bloom: launch bounce (until the app's window appears, max 3 hops) ----
    readonly property bool obRunning: !!appData && (appData.isRunning || appData.type === "window")
    property real obLaunchY: 0
    function obBounce() {
        if (Theme.springMotionDisabled || (root.dockApps?.barHosted ?? false))
            return;
        obLaunchBounce.obStopAfterHop = obRunning;
        obLaunchBounce.restart();
    }
    // stop after the current hop once the window is up (changing loops on a running animation is not reliable)
    onObRunningChanged: if (obRunning && obLaunchBounce.running) obLaunchBounce.obStopAfterHop = true
    SequentialAnimation {
        id: obLaunchBounce
        property bool obStopAfterHop: false
        loops: 3
        onStopped: root.obLaunchY = 0
        NumberAnimation { target: root; property: "obLaunchY"; to: -root.actualIconSize * 0.38; duration: 230; easing.type: Easing.OutQuad }
        NumberAnimation { target: root; property: "obLaunchY"; to: 0; duration: 230; easing.type: Easing.InQuad }
        NumberAnimation { target: root; property: "obLaunchY"; to: -root.actualIconSize * 0.1; duration: 110; easing.type: Easing.OutQuad }
        NumberAnimation { target: root; property: "obLaunchY"; to: 0; duration: 110; easing.type: Easing.InQuad }
        PauseAnimation { duration: 180 }
        ScriptAction { script: if (obLaunchBounce.obStopAfterHop) obLaunchBounce.stop() }
    }

    readonly property real hoverAnimOffset: hoverBounce.offset
'''

patch("Modules/Dock/DockAppButton.qml", [
    (DOT_OLD, DOT_NEW, 2),
    ("\n    readonly property real hoverAnimOffset: hoverBounce.offset\n", BOUNCE, 1),
    ("        y: (parent.height - height) / 2\n        width: root.options.compact === false && !root.isVertical ? root.actualIconSize + Theme.spacingS : parent.width\n",
     "        y: (parent.height - height) / 2 + root.obLaunchY\n        width: root.options.compact === false && !root.isVertical ? root.actualIconSize + Theme.spacingS : parent.width\n", 1),
    ("                SessionService.launchDesktopEntry(pinnedEntry);\n",
     "                root.obBounce();\n                SessionService.launchDesktopEntry(pinnedEntry);\n", 1),
    ("        SessionService.launchDesktopEntry(desktopEntry);\n    }\n",
     "        root.obBounce();\n        SessionService.launchDesktopEntry(desktopEntry);\n    }\n", 1),
])
# Obsidian Bloom: publish "dock shown" per screen even without the connected frame (DMS only publishes its surface
# lease when the frame is on), so the bulge plugin can pour itself into the dock as it rises
patch("Common/ConnectedModeState.qml", [
    ("    property var dockRetractRequests: ({})\n",
     "    property var dockRetractRequests: ({})\n    property var obDockShown: ({})   // Obsidian Bloom: screenName -> dock revealed\n", 1),
])
patch("Modules/Dock/DockBody.qml", [
    ("    readonly property string _dockScreenName: dock.modelData ? dock.modelData.name : (dock.screen ? dock.screen.name : \"\")\n",
     "    readonly property string _dockScreenName: dock.modelData ? dock.modelData.name : (dock.screen ? dock.screen.name : \"\")\n"
     "    readonly property bool obShownFlag: dock.reveal && dock.hasApps && (hostWindow?.visible ?? true)\n"
     "    function obPublishShown() {\n"
     "        if (!dock._dockScreenName) return;\n"
     "        const m = Object.assign({}, ConnectedModeState.obDockShown); m[dock._dockScreenName] = dock.obShownFlag;\n"
     "        ConnectedModeState.obDockShown = m;\n"
     "    }\n"
     "    onObShownFlagChanged: obPublishShown()\n", 1),
    ("    on_DockScreenNameChanged: dockChromeSync.schedule()\n",
     "    on_DockScreenNameChanged: { dockChromeSync.schedule(); dock.obPublishShown(); }\n", 1),
])
print("dock liquid patch applied")
