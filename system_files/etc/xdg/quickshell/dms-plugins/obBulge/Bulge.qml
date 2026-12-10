import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Common
import qs.Modules.Plugins

// The bulge: a soft bump growing out of the bottom frame edge, glowing faintly (7 s breathing),
// where the auto-hidden dock waits. When DMS reveals the dock it swells and melts into it;
// when the dock hides it settles back. Click-through, so the dock's own edge trigger still works.
// Shows on the main monitor (DP-2); falls back to the first screen if no output has that name.
PluginComponent {
    id: root

    readonly property var preferred: ["DP-2"]
    readonly property bool hasPreferred: Quickshell.screens.some(s => preferred.includes(s.name))
    // Approved motion (motion/motion.json): dock-in 350 ms spring, dock-out 250 ms ease-in, idle 7000 ms
    readonly property int tIn: 350
    readonly property int tOut: 250
    readonly property int tIdle: 7000

    Variants {
        model: Quickshell.screens.filter(s => root.hasPreferred ? root.preferred.includes(s.name) : s === Quickshell.screens[0])

        PanelWindow {
            id: win
            required property var modelData
            screen: modelData
            visible: SettingsData.frameEnabled

            WlrLayershell.namespace: "ob:bulge"
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            exclusionMode: ExclusionMode.Ignore
            anchors.bottom: true
            margins.bottom: Math.max(0, SettingsData.frameThickness - 1)   // base sits on the frame's inner edge
            implicitWidth: 240
            implicitHeight: 48
            color: "transparent"
            mask: Region {}   // never takes input

            // Dock state as DMS publishes it for the connected frame
            readonly property bool dockShown: {
                ConnectedModeState.surfaceDescriptors;   // re-evaluate when any surface changes
                return ConnectedModeState.surfaceDescriptorsOfKind(win.modelData.name, "dock").some(d => d && d.phase && d.phase !== "hidden");
            }

            Item {
                id: bump
                width: 168
                height: 18
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                transformOrigin: Item.Bottom

                // Hidden dock: resting bulge. Dock revealed: swell up, then fade into the dock.
                scale: 1
                opacity: win.dockShown ? 0 : 1
                property real swell: win.dockShown ? 1.9 : 1
                transform: Scale { origin.x: bump.width / 2; origin.y: bump.height; yScale: bump.swell; xScale: 1 + (bump.swell - 1) * 0.25 }
                Behavior on swell {
                    SpringAnimation { spring: 4.5; damping: 0.32; epsilon: 0.005; duration: win.dockShown ? root.tIn : root.tOut }
                }
                Behavior on opacity {
                    NumberAnimation { duration: win.dockShown ? root.tIn : root.tOut; easing.type: win.dockShown ? Easing.InQuad : Easing.OutCubic }
                }

                // Glow under the shape
                Canvas {
                    id: glow
                    anchors.fill: parent
                    anchors.margins: -14
                    property real breathe: 0.55
                    SequentialAnimation on breathe {
                        loops: Animation.Infinite
                        running: !win.dockShown
                        NumberAnimation { to: 0.9; duration: root.tIdle / 2; easing.type: Easing.InOutSine }
                        NumberAnimation { to: 0.55; duration: root.tIdle / 2; easing.type: Easing.InOutSine }
                    }
                    onBreatheChanged: requestPaint()
                    onPaint: {
                        const ctx = getContext("2d");
                        ctx.reset();
                        const cx = width / 2, by = height;
                        const g = ctx.createRadialGradient(cx, by, 4, cx, by, width / 2);
                        const a = Theme.primary;
                        g.addColorStop(0, Qt.rgba(a.r, a.g, a.b, 0.55 * breathe));
                        g.addColorStop(0.5, Qt.rgba(a.r, a.g, a.b, 0.18 * breathe));
                        g.addColorStop(1, Qt.rgba(a.r, a.g, a.b, 0));
                        ctx.fillStyle = g;
                        ctx.fillRect(0, 0, width, height);
                    }
                }

                // The bump itself, in the frame's own surface color, with a thin lit rim
                Canvas {
                    id: shape
                    anchors.fill: parent
                    onPaint: {
                        const ctx = getContext("2d");
                        ctx.reset();
                        const w = width, h = height;
                        // Smooth hump: flat base, eased shoulders, rounded top
                        ctx.beginPath();
                        ctx.moveTo(0, h);
                        ctx.bezierCurveTo(w * 0.22, h, w * 0.24, 0, w * 0.5, 0);
                        ctx.bezierCurveTo(w * 0.76, 0, w * 0.78, h, w, h);
                        ctx.closePath();
                        ctx.fillStyle = Theme.frameSurfaceColor;
                        ctx.fill();
                        ctx.lineWidth = 1.5;
                        const a = Theme.primary;
                        const rim = ctx.createLinearGradient(0, 0, w, 0);
                        rim.addColorStop(0.15, Qt.rgba(a.r, a.g, a.b, 0));
                        rim.addColorStop(0.5, Qt.rgba(a.r, a.g, a.b, 0.85));
                        rim.addColorStop(0.85, Qt.rgba(a.r, a.g, a.b, 0));
                        ctx.strokeStyle = rim;
                        ctx.beginPath();
                        ctx.moveTo(0, h);
                        ctx.bezierCurveTo(w * 0.22, h, w * 0.24, 0, w * 0.5, 0);
                        ctx.bezierCurveTo(w * 0.76, 0, w * 0.78, h, w, h);
                        ctx.stroke();
                    }
                    Connections {
                        target: Theme
                        function onPrimaryChanged() { shape.requestPaint(); glow.requestPaint(); }
                    }
                }
            }
        }
    }
}
