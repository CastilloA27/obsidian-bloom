import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Login bloom (started by /usr/libexec/obsidian-bloom/login-intro next to DMS at login).
// Every monitor goes near-black within ~1 s; once DMS's island is on screen the desktop blooms open
// from the centre of the main monitor (Acer, DP-2) behind an accent ring, like the day/night swap.
ShellRoot {
    id: root

    property real radius: 0
    property bool shellUp: false
    readonly property int duration: Number(Quickshell.env("OB_INTRO_MS")) || 2400
    readonly property real soft: 220
    readonly property var origin: {
        const list = Quickshell.screens;
        const s = list.find(x => x.name === "DP-2") || list[0];
        return s ? Qt.point(s.x + s.width / 2, s.y + s.height / 2) : Qt.point(0, 0);
    }
    readonly property real maxR: {
        let m = 0;
        for (const s of Quickshell.screens) {
            for (const [x, y] of [[s.x, s.y], [s.x + s.width, s.y], [s.x, s.y + s.height], [s.x + s.width, s.y + s.height]])
                m = Math.max(m, Math.hypot(x - origin.x, y - origin.y));
        }
        return m + soft;
    }

    // Wait for DMS: its island layer appears once wallpaper, bar and dock are painted.
    Process {
        id: probe
        command: ["hyprctl", "layers"]
        stdout: StdioCollector {
            onStreamFinished: if (!root.shellUp && text.indexOf("dms:dankisland") >= 0) { root.shellUp = true; settle.start(); }
        }
    }
    Timer { interval: 100; repeat: true; running: !root.shellUp; triggeredOnStart: true; onTriggered: if (!probe.running) probe.running = true }
    Timer { id: settle; interval: 450; onTriggered: wave.start() }          // let the rest of DMS land
    Timer { interval: 9000; running: true; onTriggered: root.done() }        // never leave the cover up

    function done() { Quickshell.execDetached(["sh", "-c", "kill " + Quickshell.processId]); }

    NumberAnimation {
        id: wave
        target: root; property: "radius"; from: 0; to: root.maxR
        duration: root.duration; easing.type: Easing.InOutQuad
        onFinished: root.done()
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win
            required property var modelData
            screen: modelData
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "ob:intro"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            color: "transparent"
            mask: Region {}

            readonly property real cx: root.origin.x - modelData.x
            readonly property real cy: root.origin.y - modelData.y

            Rectangle {
                id: cover
                anchors.fill: parent
                visible: false
                color: "#050308"
                Rectangle {
                    x: win.cx - width / 2; y: win.cy - height / 2
                    width: 900; height: 900; radius: 450
                    color: "#A020F0"; opacity: 0.16
                    layer.enabled: true
                    layer.effect: MultiEffect { blurEnabled: true; blur: 1.0; blurMax: 64 }
                }
            }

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
                source: cover
                maskEnabled: true
                maskSource: hole
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0
            }

            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                visible: root.radius > 1 && root.radius < root.maxR
                opacity: Math.max(0, 1 - root.radius / root.maxR)
                layer.enabled: true
                layer.effect: MultiEffect { blurEnabled: true; blur: 0.7; blurMax: 32; brightness: 0.15 }
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: "#A020F0"
                    strokeWidth: 5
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
