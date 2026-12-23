import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Common
import qs.Modules.Plugins

// Animated day/night swap (SPEC: "palette, glass and wallpaper crossfade, ~1.5 s").
// `dms ipc call obSwap run <day|night> <x> <y>` (from /usr/libexec/obsidian-bloom/mode-swap):
// every monitor is captured in-process and frozen on an overlay, the new palette is applied
// underneath (OB.set_mode in the Lua glue), then a soft-edged circle grows from the cursor and
// wipes the old frame away as one wave across all monitors, with an accent ring riding its front.
// Runs inside DMS, so there is no startup delay; the overlay only exists during a swap.
PluginComponent {
    id: root

    property bool active: false
    property string mode: "night"
    property real ox: 0
    property real oy: 0
    property real radius: 0
    property int captured: 0
    property bool applied: false
    // The chosen animation pack (hypr/motion.lua)
    property var pack: ({})
    FileView {
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/obsidian-bloom/motion-pack.json"
        watchChanges: true
        blockLoading: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { try { root.pack = JSON.parse(text()); } catch (e) {} }
    }
    // Shape of the reveal: "<ms> <soft edge px> <ring 0-1> <wave|horizon|fade>".
    // horizon: the new look rises from below for day and sinks from above for night, across all monitors.
    // OB_SWAP_TUNE / OB_SLOWMO are for test sessions only (comparing variants, recording frame by frame).
    readonly property var tune: (Quickshell.env("OB_SWAP_TUNE") || (root.pack.swap || 1300) + " 260 0.6 horizon").split(" ")
    readonly property real slow: Math.max(1, Number(Quickshell.env("OB_SLOWMO")) || 1)
    readonly property int duration: Number(tune[0]) * slow
    readonly property real ringStrength: Number(tune[2])
    readonly property string shape: tune[3]
    readonly property int hold: 220       // after DMS has flipped: let GTK apps and kitty repaint too
    readonly property bool wantLight: mode === "day"
    property bool waitingTheme: false
    readonly property real soft: Number(tune[1])
    readonly property color ring: mode === "day" ? Qt.lighter(Theme.primary, 1.5) : Theme.primary   // follows the song colour too
    readonly property real maxR: {
        let m = 0;
        for (const s of Quickshell.screens) {
            for (const [x, y] of [[s.x, s.y], [s.x + s.width, s.y], [s.x, s.y + s.height], [s.x + s.width, s.y + s.height]])
                m = Math.max(m, Math.hypot(x - ox, y - oy));
        }
        return m + soft;
    }
    property real minR: 0   // where the wave starts: 0 at the cursor, or just short of the screens for the horizon
    readonly property real progress: Math.max(0, Math.min(1, (radius - minR) / Math.max(1, maxR - minR)))

    function placeHorizon() {
        const far = 3000;
        let l = Infinity, r = -Infinity, t = Infinity, b = -Infinity;
        for (const s of Quickshell.screens) {
            l = Math.min(l, s.x); r = Math.max(r, s.x + s.width);
            t = Math.min(t, s.y); b = Math.max(b, s.y + s.height);
        }
        root.ox = (l + r) / 2;
        root.oy = root.mode === "day" ? b + far : t - far;
        root.minR = far;
    }

    function apply() {
        if (root.applied)
            return;
        root.applied = true;
        Quickshell.execDetached(["hyprctl", "eval", "OB.set_mode('" + root.mode + "')"]);
        // Start the reveal once DMS itself has switched light/dark (it takes a few hundred ms),
        // so the revealed area already shows the new palette; give up waiting after 1.2 s.
        if (Theme.isLightMode === root.wantLight) {
            holdTimer.start();
        } else {
            root.waitingTheme = true;
            themeTimeout.start();
        }
    }

    Connections {
        target: Theme
        function onIsLightModeChanged() {
            if (root.waitingTheme && Theme.isLightMode === root.wantLight) {
                root.waitingTheme = false;
                themeTimeout.stop();
                holdTimer.start();
            }
        }
    }
    Timer { id: themeTimeout; interval: 1200; onTriggered: { root.waitingTheme = false; holdTimer.start(); } }

    function frameCaptured() {
        root.captured += 1;
        if (root.captured >= Quickshell.screens.length)
            root.apply();
    }

    function finish() {
        wave.stop();
        holdTimer.stop();
        themeTimeout.stop();
        root.waitingTheme = false;
        root.active = false;
        root.radius = 0;
    }

    IpcHandler {
        target: "obSwap"

        function run(mode: string, x: string, y: string): string {
            if (root.active)
                return "busy";
            root.mode = mode === "day" ? "day" : "night";
            root.ox = Number(x) || 0;
            root.oy = Number(y) || 0;
            root.minR = 0;
            if (root.shape === "horizon")
                root.placeHorizon();
            root.radius = root.minR;
            root.captured = 0;
            root.applied = false;
            root.active = true;
            captureTimeout.restart();
            safety.restart();
            return "ok";
        }
    }

    // If a capture never arrives (e.g. a monitor asleep), swap anyway after 600 ms.
    Timer { id: captureTimeout; interval: 600; onTriggered: if (root.active) root.apply() }
    Timer { id: holdTimer; interval: root.hold; onTriggered: wave.start() }
    Timer { id: safety; interval: 5000 * root.slow; onTriggered: root.finish() }  // never leave a frozen frame up
    NumberAnimation {
        id: wave
        target: root; property: "radius"; from: root.minR; to: root.maxR
        duration: root.duration; easing.type: Easing.InOutCubic
        onFinished: root.finish()
    }

    Variants {
        model: root.active ? Quickshell.screens : []

        PanelWindow {
            id: win
            required property var modelData
            screen: modelData
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "ob:swap"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            color: "transparent"
            mask: Region {}

            readonly property real cx: root.ox - modelData.x
            readonly property real cy: root.oy - modelData.y

            ScreencopyView {
                id: frozen
                anchors.fill: parent
                captureSource: win.modelData
                live: false
                visible: false
                property bool counted: false
                onHasContentChanged: if (hasContent && !counted) { counted = true; root.frameCaptured(); }
            }

            // Mask: opaque outside the circle (old frame stays), clear inside (new frame shows).
            Item {
                id: hole
                anchors.fill: parent
                visible: false
                layer.enabled: true
                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeWidth: -1
                        fillGradient: RadialGradient {
                            centerX: win.cx; centerY: win.cy; focalX: win.cx; focalY: win.cy
                            centerRadius: Math.max(1, root.radius)
                            focalRadius: 0
                            GradientStop { position: 0; color: "transparent" }
                            GradientStop { position: Math.max(0, 1 - root.soft / Math.max(root.soft, root.radius)); color: "transparent" }
                            GradientStop { position: 1; color: "white" }
                        }
                        startX: 0; startY: 0
                        PathLine { x: win.width; y: 0 }
                        PathLine { x: win.width; y: win.height }
                        PathLine { x: 0; y: win.height }
                        PathLine { x: 0; y: 0 }
                    }
                }
            }

            MultiEffect {
                anchors.fill: parent
                source: frozen
                maskEnabled: root.shape !== "fade"
                opacity: root.shape === "fade" ? 1 - root.progress : 1
                maskSource: hole
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0
                visible: frozen.hasContent
            }

            // Accent ring at the wave front: bright while the wave is young, gone by the time it clears.
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                visible: root.ringStrength > 0 && root.shape !== "fade" && root.radius > root.minR + 1 && root.radius < root.maxR
                opacity: (1 - root.progress) * root.ringStrength
                layer.enabled: true
                layer.effect: MultiEffect { blurEnabled: true; blur: 0.6; blurMax: 24; brightness: 0.1 }
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: root.ring
                    strokeWidth: 4
                    PathAngleArc {
                        centerX: win.cx; centerY: win.cy
                        radiusX: Math.max(1, root.radius - root.soft * 0.5)
                        radiusY: Math.max(1, root.radius - root.soft * 0.5)
                        startAngle: 0; sweepAngle: 360
                    }
                }
            }
        }
    }
}
