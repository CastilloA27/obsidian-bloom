import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Common
import qs.Modules.Plugins

// The bulge: a soft bump growing out of the bottom frame edge, glowing faintly (7 s breathing),
// where the auto-hidden dock waits. When DMS reveals the dock it pours itself into it (shrinks as the dock grows out);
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
            // Shown with or without DMS's frame: the island bar layout turns the frame off (DMS treats them as
            // exclusive), and the spec wants the island *and* the bulge dock.
            visible: true

            WlrLayershell.namespace: "ob:bulge"
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            exclusionMode: ExclusionMode.Ignore
            anchors.bottom: true
            // base sits on the frame's inner edge, or on the screen edge when there's no frame
            margins.bottom: SettingsData.frameEnabled ? Math.max(0, SettingsData.frameThickness - 1) : 0
            implicitWidth: 240
            implicitHeight: 48
            color: "transparent"
            mask: Region {}   // never takes input

            // Dock state: the image's dock patch publishes obDockShown (stock DMS only publishes surface descriptors
            // when the connected frame is on); the descriptor check covers that frame mode / an unpatched DMS
            readonly property bool dockShown: {
                const own = ConnectedModeState.obDockShown;
                if (own && own[win.modelData.name] !== undefined) return own[win.modelData.name];
                ConnectedModeState.surfaceDescriptors;   // re-evaluate when any surface changes
                return ConnectedModeState.surfaceDescriptorsOfKind(win.modelData.name, "dock").some(d => d && d.phase && d.phase !== "hidden");
            }

            // Glow behind the bump: an ellipse that fades out fully inside this surface (no hard edge),
            // drawn outside the bump so the swell never stretches it past the top of the surface.
            Canvas {
                id: glow
                width: win.implicitWidth
                height: win.implicitHeight - 2
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                // Breathing is a GPU opacity animation: the gradient is painted once, never per frame
                // (per-frame Canvas repaints kept DMS's UI thread busy and made its own animations stutter).
                property real breathe: 0.55
                opacity: bump.opacity * breathe
                SequentialAnimation on breathe {
                    loops: Animation.Infinite
                    running: !win.dockShown
                    NumberAnimation { to: 0.9; duration: root.tIdle / 2; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 0.55; duration: root.tIdle / 2; easing.type: Easing.InOutSine }
                }
                onPaint: {
                    const ctx = getContext("2d");
                    ctx.reset();
                    const rx = width / 2, ry = height;
                    ctx.translate(rx, height);
                    ctx.scale(1, ry / rx);
                    const g = ctx.createRadialGradient(0, 0, 4, 0, 0, rx);
                    const a = Theme.primary;
                    g.addColorStop(0, Qt.rgba(a.r, a.g, a.b, 0.6));
                    g.addColorStop(0.45, Qt.rgba(a.r, a.g, a.b, 0.22));
                    g.addColorStop(1, Qt.rgba(a.r, a.g, a.b, 0));
                    ctx.fillStyle = g;
                    ctx.fillRect(-rx, -rx, 2 * rx, rx);
                }
            }

            Item {
                id: bump
                width: 168
                height: 18
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                transformOrigin: Item.Bottom

                // Hidden dock: resting bulge. Dock revealed: the bulge pours itself into the dock (shrinks + fades)
                // while the dock grows out of it (dock-liquid.py); hiding refills it with a small springy splash.
                scale: 1
                opacity: win.dockShown ? 0 : 1
                property real swell: win.dockShown ? 0.35 : 1
                transform: Scale { origin.x: bump.width / 2; origin.y: bump.height; yScale: bump.swell; xScale: 1 - (1 - bump.swell) * 0.45 }
                Behavior on swell {
                    SpringAnimation { spring: 4.5; damping: 0.32; epsilon: 0.005; duration: win.dockShown ? root.tIn : root.tOut }
                }
                Behavior on opacity {
                    NumberAnimation { duration: win.dockShown ? root.tIn : root.tOut; easing.type: win.dockShown ? Easing.InQuad : Easing.OutCubic }
                }

                // The bump itself, in the frame's surface color (no frame: the dock's glass), with a thin lit rim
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
                        ctx.fillStyle = SettingsData.frameEnabled ? Theme.frameSurfaceColor : Theme.withAlpha(Theme.hostSurface, 0.85);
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
                    Connections {
                        target: SettingsData
                        function onFrameEnabledChanged() { shape.requestPaint(); }
                    }
                }
            }
        }
    }
}
