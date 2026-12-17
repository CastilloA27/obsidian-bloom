import QtQuick
import QtQuick.Shapes
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import qs.Common
import qs.Modules.Plugins

// The liquid dock body (v3, reference: docs/reference/gemini/dock-reveal*). One continuous outline grows out of the
// bottom edge: at rest a soft glowing bulge; when DMS reveals the dock the same outline swells into a tall dome, then
// widens and flattens into the dock body, joined to the edge by concave fillets the whole time (never a neck, never
// detached), with a slight overshoot. Hiding melts it back down along the same path. DMS draws only the icons on top
// (dock-liquid.py), and only while this plugin claims the screen (ConnectedModeState.obLiquidHost).
// Click-through, so the dock's own edge trigger still works. Main monitor (DP-2), else the first screen.
PluginComponent {
    id: root

    readonly property var preferred: ["DP-2"]
    readonly property bool hasPreferred: Quickshell.screens.some(s => preferred.includes(s.name))
    // Approved motion (motion/motion.json): dock-in 350 ms spring, dock-out 250 ms ease-in, idle 7000 ms
    // OB_SLOWMO=<n> (test sessions only) slows the reveal/hide n times, for recording preview GIFs frame by frame
    readonly property real slow: Math.max(1, Number(Quickshell.env("OB_SLOWMO")) || 1)
    readonly property int tIn: 380 * slow
    readonly property int tOut: 260 * slow
    readonly property int tIdle: 7000

    Variants {
        model: Quickshell.screens.filter(s => root.hasPreferred ? root.preferred.includes(s.name) : s === Quickshell.screens[0])

        PanelWindow {
            id: win
            required property var modelData
            screen: modelData
            visible: true

            WlrLayershell.namespace: "ob:bulge"
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            exclusionMode: ExclusionMode.Ignore
            anchors.bottom: true
            anchors.left: true
            anchors.right: true
            margins.bottom: SettingsData.frameEnabled ? Math.max(0, SettingsData.frameThickness - 1) : 0
            implicitHeight: 170
            color: "transparent"
            mask: Region {}   // never takes input

            readonly property string screenName: modelData.name
            // claim this screen's dock body (DMS stops drawing its own) for as long as the plugin runs
            function claim(on) {
                const m = Object.assign({}, ConnectedModeState.obLiquidHost);
                if (on) m[screenName] = true; else delete m[screenName];
                ConnectedModeState.obLiquidHost = m;
            }
            Component.onCompleted: claim(true)
            Component.onDestruction: claim(false)

            // dock geometry + state from the patched DMS (dock-liquid.py); sane fallback until it arrives
            readonly property var geom: (ConnectedModeState.obDockGeom || {})[screenName] || null
            readonly property bool dockShown: {
                const own = ConnectedModeState.obDockShown;
                if (own && own[screenName] !== undefined) return own[screenName];
                return false;
            }
            readonly property real cx: geom ? geom.cx : width / 2
            readonly property real dockW: geom ? geom.w : 420
            readonly property real dockH: geom ? Math.min(geom.h, height - 30) : 76

            // 0 = resting bulge, 1 = dock body; OutBack overshoots past 1 (the outline stretches up, a bit narrower)
            property real t: dockShown ? 1 : 0
            Behavior on t {
                NumberAnimation {
                    duration: win.dockShown ? root.tIn : root.tOut
                    easing.type: win.dockShown ? Easing.OutBack : Easing.InCubic
                    easing.overshoot: 1.5
                }
            }

            function clamp01(x) { return Math.max(0, Math.min(1, x)); }
            function smooth(x) { x = clamp01(x); return x * x * (3 - 2 * x); }
            function lerp(a, b, k) { return a + (b - a) * k; }

            // ---- outline geometry (window coords; base B = bottom edge) ----
            readonly property real u: clamp01(t)
            readonly property real over: Math.max(0, t - 1)
            readonly property real B: height
            // height leads (tall narrow dome first), width follows, corners flatten last
            readonly property real hNow: lerp(16, dockH, smooth(u * 1.6)) + over * dockH * 0.8
            readonly property real wNow: Math.max(40, lerp(120, dockW, smooth((u - 0.12) / 0.88)) - over * dockW * 0.3)
            readonly property real cornerFinal: Math.min(dockH * 0.42, 34)
            readonly property real flat: smooth((u - 0.4) / 0.6)
            readonly property real rx: Math.min(wNow / 2, lerp(lerp(40, wNow / 2, smooth(u * 2.2)), cornerFinal, flat))
            readonly property real fx: lerp(40, 18, smooth(u * 1.5))
            readonly property real fy: Math.min(hNow / 2, lerp(8, 18, smooth(u * 1.5)))
            readonly property real ry: Math.max(0, Math.min(hNow - fy, lerp(lerp(8, hNow * 0.8, smooth(u * 2.2)), cornerFinal, flat)))
            readonly property real xl: cx - wNow / 2
            readonly property real xr: cx + wNow / 2
            readonly property real top: B - hNow
            readonly property real leg: 90
            readonly property real k: 0.55

            // Glow behind the bulge: painted once, breathes as a GPU opacity animation (fades while the dock is open)
            Canvas {
                id: glow
                width: 240
                height: 46
                x: win.cx - width / 2
                anchors.bottom: parent.bottom
                property real breathe: 0.55
                opacity: (1 - win.u) * breathe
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
                Connections {
                    target: Theme
                    function onPrimaryChanged() { glow.requestPaint(); }
                }
            }

            // One path, used for the glass body (filled) and the rim (stroked, faded out along the legs)
            readonly property string outline: {
                const B = win.B, xl = win.xl, xr = win.xr, T = win.top;
                const fx = win.fx, fy = win.fy, rx = win.rx, ry = win.ry, L = win.leg, k = win.k;
                return `M ${xl - fx - L} ${B} L ${xl - fx} ${B}`
                    + ` C ${xl - fx + k * fx} ${B} ${xl} ${B - fy + k * fy} ${xl} ${B - fy}`
                    + ` L ${xl} ${T + ry}`
                    + ` C ${xl} ${T + ry - k * ry} ${xl + rx - k * rx} ${T} ${xl + rx} ${T}`
                    + ` L ${xr - rx} ${T}`
                    + ` C ${xr - rx + k * rx} ${T} ${xr} ${T + ry - k * ry} ${xr} ${T + ry}`
                    + ` L ${xr} ${B - fy}`
                    + ` C ${xr} ${B - fy + k * fy} ${xr + fx - k * fx} ${B} ${xr + fx} ${B}`
                    + ` L ${xr + fx + L} ${B}`;
            }

            // Glass body: dark, slightly lighter towards the top (the reference's glossy dome)
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeWidth: -1
                    fillGradient: LinearGradient {
                        x1: 0; y1: win.top
                        x2: 0; y2: win.B
                        GradientStop { position: 0; color: Theme.withAlpha(Qt.lighter(Theme.hostSurface, 1.5), 0.9) }
                        GradientStop { position: 0.35; color: Theme.withAlpha(Theme.hostSurface, 0.86) }
                        GradientStop { position: 1; color: Theme.withAlpha(Theme.hostSurface, 0.92) }
                    }
                    PathSvg { path: win.outline }
                }
            }

            // Rim: a soft wide glow + a thin bright line, both fading out along the legs
            Item {
                id: rim
                anchors.fill: parent
                visible: false
                layer.enabled: true
                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: Theme.withAlpha(Theme.primary, 0.22)
                        strokeWidth: 7
                        capStyle: ShapePath.RoundCap
                        joinStyle: ShapePath.RoundJoin
                        PathSvg { path: win.outline }
                    }
                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: Theme.withAlpha(Qt.lighter(Theme.primary, 1.25), 0.95)
                        strokeWidth: 1.6
                        capStyle: ShapePath.RoundCap
                        PathSvg { path: win.outline }
                    }
                }
            }
            Item {
                id: rimFade
                anchors.fill: parent
                visible: false
                layer.enabled: true
                Rectangle {
                    readonly property real span: win.wNow / 2 + win.fx + win.leg
                    x: win.cx - span
                    width: span * 2
                    height: parent.height
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: "transparent" }
                        GradientStop { position: 0.5 - (win.wNow / 2 + win.fx * 0.3) / (2 * parent.span); color: "white" }
                        GradientStop { position: 0.5 + (win.wNow / 2 + win.fx * 0.3) / (2 * parent.span); color: "white" }
                        GradientStop { position: 1; color: "transparent" }
                    }
                }
            }
            MultiEffect {
                anchors.fill: parent
                source: rim
                maskEnabled: true
                maskSource: rimFade
                maskThresholdMin: 0
                maskSpreadAtMin: 1
            }
        }
    }
}
