#!/usr/bin/env python3
"""Obsidian Bloom dock (SPEC #3, owner's picks 2026-12-16): liquid reveal + glowing running dots + launch bounce.

- Liquid dock (v3, Gemini reference docs/reference/gemini/dock-reveal*): the dock body is NOT drawn by DMS. The obBulge
  plugin draws one continuous liquid outline (bulge -> dome -> dock body, joined to the bottom edge with concave
  fillets). DMS keeps only the icons: no body, border, blur or slide; the icon row fades in after the outline rises
  and fades out first on hide. Only when the plugin claims the screen (ConnectedModeState.obLiquidHost), so without
  the plugin the stock dock comes back. The dock's geometry is published for the plugin (obDockGeom).
  (v1 wide neck + v2 floating pill on a pinched neck: rejected by the owner, 2026-12-16/17.)
- Running dots glow in the accent colour (focused = full, others softer).
- Launch bounce: clicking an app that isn't running bounces its icon until its window shows up (max 3 hops).
Glass body + purple rim: the plugin's outline (dock transparency/border settings still apply to the stock fallback).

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



LIQUID_PROPS = r"""    readonly property string _dockScreenName: dock.modelData ? dock.modelData.name : (dock.screen ? dock.screen.name : "")
    // ---- Obsidian Bloom liquid dock: the obBulge plugin draws the body; DMS keeps the icons ----
    readonly property bool obLiquid: !dock.isVertical && dock.config.position === SettingsData.Position.Bottom
        && !usesConnectedFrameChrome && dock._dockScreenName !== ""
        && !!(ConnectedModeState.obLiquidHost && ConnectedModeState.obLiquidHost[dock._dockScreenName])
    // the icon row sits this far above the screen edge, inside the outline (DMS's own margin is spent by the hidden slide)
    readonly property real obLift: 12
    readonly property real obSlow: Math.max(1, Number(Quickshell.env("OB_SLOWMO")) || 1)   // test sessions only
    // icons: fade in once the outline has nearly finished widening (~230 ms in), fade out first when hiding.
    // Started by hand: a Behavior read the direction before it changed, so each move ran with the other one's timing
    // (icons came in ahead of the glass and hung in the air after it had gone).
    property real obIconAlpha: 0
    readonly property bool obIconsShown: dock.reveal
    onObIconsShownChanged: { obIconMove.stop(); obIconMove.show = obIconsShown; obIconMove.start(); }
    SequentialAnimation {
        id: obIconMove
        property bool show: false
        PauseAnimation { duration: (obIconMove.show ? (ConnectedModeState.obIconDelayMs || 230) : 0) * dock.obSlow }
        NumberAnimation {
            target: dock; property: "obIconAlpha"; to: obIconMove.show ? 1 : 0
            duration: (obIconMove.show ? 200 : 90) * dock.obSlow; easing.type: obIconMove.show ? Easing.OutCubic : Easing.InQuad
        }
    }
    readonly property var obGeom: dock.obLiquid && dock.hasApps && dock.screen
        ? ({ "cx": surfaceBounds.x + surfaceBounds.width / 2, "w": surfaceBounds.width, "h": dock.screen.height - surfaceBounds.y,
             "bodyH": surfaceBounds.height, "shown": dock.reveal })
        : null
    onObGeomChanged: {
        if (!dock._dockScreenName) return;
        const m = Object.assign({}, ConnectedModeState.obDockGeom); m[dock._dockScreenName] = dock.obGeom;
        ConnectedModeState.obDockGeom = m;
    }
"""

patch("Modules/Dock/DockBody.qml", [
    ('    readonly property string _dockScreenName: dock.modelData ? dock.modelData.name : (dock.screen ? dock.screen.name : "")\n', LIQUID_PROPS, 1),
    # no slide: the outline does the motion
    ("                        if (dock.reveal)\n                            return 0;\n                        if (dock.usesConnectedFrameChrome) {\n                            const retractDist = dockBackground.height",
     "                        if (dock.obLiquid)\n                            return -dock.obLift;\n                        if (dock.reveal)\n                            return 0;\n                        if (dock.usesConnectedFrameChrome) {\n                            const retractDist = dockBackground.height", 1),
    ("                opacity: dock.startupRevealDone ? 1 : 0\n",
     "                opacity: (dock.startupRevealDone ? 1 : 0) * (dock.obLiquid ? dock.obIconAlpha : 1)\n", 1),
    # hiding: the icons sink with the glass while they fade
    ("                    y: !dock.isVertical ? slideYSpring.value : 0\n",
     "                    y: !dock.isVertical ? slideYSpring.value + (dock.obLiquid && !dock.reveal ? (1 - dock.obIconAlpha) * 18 : 0) : 0\n", 1),
    # no DMS body / border / blur
    ("                        visible: !usesConnectedFrameChrome && (!FrameTransitionState.effectiveConnectedFrameModeActive || dock.reveal)\n",
     "                        visible: !dock.obLiquid && !usesConnectedFrameChrome && (!FrameTransitionState.effectiveConnectedFrameModeActive || dock.reveal)\n", 1),
    ("                    visible: dock.config.borderEnabled && dock.hasApps && !usesConnectedFrameChrome\n",
     "                    visible: !dock.obLiquid && dock.config.borderEnabled && dock.hasApps && !usesConnectedFrameChrome\n", 1),
    ("    readonly property real blurWidth: dock.hasApps && dock.reveal ? dockBackground.width : 0\n    readonly property real blurHeight: dock.hasApps && dock.reveal ? dockBackground.height : 0\n",
     "    readonly property real blurWidth: dock.hasApps && dock.reveal && !dock.obLiquid ? dockBackground.width : 0\n    readonly property real blurHeight: dock.hasApps && dock.reveal && !dock.obLiquid ? dockBackground.height : 0\n", 1),
])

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
     "    property var dockRetractRequests: ({})\n    property var obDockShown: ({})   // Obsidian Bloom: screenName -> dock revealed\n"
     "    property var obLiquidHost: ({})  // Obsidian Bloom: screenName -> true while the obBulge plugin draws that dock's body\n"
     "    property var obDockGeom: ({})    // Obsidian Bloom: screenName -> {cx, w, h, bodyH, shown} (screen coords) or null\n"
     "    property int obIconDelayMs: 0    // Obsidian Bloom: when the body has spread enough for the icons (0 = default)\n", 1),
])
patch("Modules/Dock/DockBody.qml", [
    ("    // ---- Obsidian Bloom liquid dock: the obBulge plugin draws the body; DMS keeps the icons ----\n",
     "    // ---- Obsidian Bloom liquid dock: the obBulge plugin draws the body; DMS keeps the icons ----\n"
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
# Quickshell.env (OB_SLOWMO) needs the Quickshell module in DockBody
p = f"{root}/Modules/Dock/DockBody.qml"
s = open(p).read()
if "\nimport Quickshell\n" not in s:
    assert "\nimport QtQuick\n" in s, "DMS changed DockBody.qml imports: update dock-liquid.py"
    s = s.replace("\nimport QtQuick\n", "\nimport QtQuick\nimport Quickshell\n", 1)
    open(p, "w").write(s)
print("dock liquid patch applied")
