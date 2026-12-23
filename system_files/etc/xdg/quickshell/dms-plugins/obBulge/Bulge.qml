import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Common
import qs.Modules.Plugins

// The liquid dock body (v3, reference: docs/reference/gemini/dock-reveal*). One continuous outline grows out of the
// bottom edge: at rest a soft glowing bulge; when DMS reveals the dock the same outline swells into a tall dome, then
// widens and flattens into the dock body, joined to the edge by concave fillets the whole time (never a neck, never
// detached), with a slight overshoot. Hiding melts it back into the bulge (closing()). DMS draws only the icons on top
// (dock-liquid.py), and only while this plugin claims the screen (ConnectedModeState.obLiquidHost).
// Click-through, so the dock's own edge trigger still works. Main monitor (DP-2), else the first screen.
PluginComponent {
    id: root

    readonly property var preferred: ["DP-2"]
    readonly property bool hasPreferred: Quickshell.screens.some(s => preferred.includes(s.name))
    // Approved motion (motion/motion.json): dock-in 350 ms spring, dock-out 250 ms ease-in, idle 7000 ms
    // OB_SLOWMO=<n> (test sessions only) slows the reveal/hide n times, for recording preview GIFs frame by frame
    readonly property real slow: Math.max(1, Number(Quickshell.env("OB_SLOWMO")) || 1)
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
    // Two damped springs (Apple-style response in seconds + damping fraction) for height and width.
    // OB_DOCK_SPRING="hResp,hDamp,wDelayMs,wResp,wDamp" overrides them (motion-picker test sessions).
    readonly property var spring: {
        // default = the owner's pick from the motion picker (2026-12-18, rounds 1-3: "F and E" mix)
        const v = (Quickshell.env("OB_DOCK_SPRING") || root.pack.dock || "0.34,0.58,50,0.34,0.72").split(",").map(Number);
        return v.length === 5 && v.every(x => isFinite(x) && x >= 0) ? v : null;
    }
    // a spring needs time to settle: ~4.6 / (damping * omega) seconds, longest of the two
    function settleMs(resp, damp) { return 4.6 / (Math.max(0.2, Math.min(1, damp)) * 2 * Math.PI / resp) * 1000; }
    readonly property int tIn: (spring ? Math.max(settleMs(spring[0], spring[1]), spring[2] + settleMs(spring[3], spring[4])) : 420) * slow
    // How it closes: "<kind>,<ms>" (closing() below). Default = the owner's pick (2026-12-23, D); "now" = the opening played backwards. OB_DOCK_CLOSE overrides it
    // (motion-picker test sessions); an animation pack may bring its own time.
    readonly property var close: (Quickshell.env("OB_DOCK_CLOSE") || root.pack.dockClose || "gather,400").split(",")
    readonly property string closeKind: close[0]
    readonly property int tOut: (Quickshell.env("OB_DOCK_CLOSE") ? Number(close[1]) || 280 : pack.dockOut || Number(close[1]) || 400) * slow
    // icons fade in once the width spring has spread the glass to 90% (published for the patched DockBody)
    readonly property int iconDelayMs: {
        if (!spring) return 230;
        const w = 2 * Math.PI / spring[3], z = Math.min(spring[4], 0.999), wd = w * Math.sqrt(1 - z * z);
        for (let t = 0; t < 2000; t += 5) {
            const s = t / 1000;
            if (1 - Math.exp(-z * w * s) * (Math.cos(wd * s) + (z * w / wd) * Math.sin(wd * s)) >= 0.9) return spring[2] + t;
        }
        return 230;
    }
    onIconDelayMsChanged: ConnectedModeState.obIconDelayMs = iconDelayMs
    Component.onCompleted: ConnectedModeState.obIconDelayMs = iconDelayMs
    readonly property int tIdle: 7000

    // Genie minimize/restore from the Hyprland glue
    property string gulpLine: ""
    signal gulp(string kind, string monitor, real ms)
    FileView {
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/obsidian-bloom/genie"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const line = (text() || "").trim();
            const f = line.split(" ");
            // the first read only remembers what's there (an old line from before this start)
            if (line !== root.gulpLine && root.gulpLine !== "" && f.length === 4)
                root.gulp(f[0], f[1], Number(f[2]) || 400);
            root.gulpLine = line || "-";
        }
        onLoadFailed: root.gulpLine = "-"
    }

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
            Connections {
                target: root
                function onGulp(kind, monitor, ms) { if (monitor === win.screenName && !win.dockShown) win.startGulp(kind, ms); }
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
            readonly property real dockW: (geom ? geom.w : 420) + 20   // 10 px of glass beyond the outer icons
            readonly property real dockH: geom ? Math.min(geom.h, height - 30) : 76

            // Each dimension runs on its own curve, 0 = the bulge at rest, 1 = the open dock. x is linear time through the
            // current move; every move starts from wherever the outline is, so changing direction halfway never jumps.
            property real x: 1
            property bool opening: false
            property var from: ({ h: 0, w: 0, f: 0, u: 0 })
            onDockShownChanged: {
                from = { h: hp, w: wp, f: flat, u: u };
                opening = dockShown;
                move.stop();
                x = 0;
                move.duration = dockShown ? root.tIn : root.tOut;
                move.start();
            }
            NumberAnimation { id: move; target: win; property: "x"; from: 0; to: 1 }

            function clamp01(x) { return Math.max(0, Math.min(1, x)); }
            function smooth(x) { x = clamp01(x); return x * x * (3 - 2 * x); }
            function lerp(a, b, k) { return a + (b - a) * k; }
            function outBack(x) { x = clamp01(x); const c1 = 1.9, c3 = c1 + 1; return 1 + c3 * Math.pow(x - 1, 3) + c1 * Math.pow(x - 1, 2); }
            function outCubic(x) { x = clamp01(x); return 1 - Math.pow(1 - x, 3); }

            // ---- outline geometry (window coords; baseY = bottom edge) ----
            readonly property real baseY: height - 3   // the edge line sits just above the screen edge, fully visible
            // damped spring step response at t ms (0 -> 1, overshoots when damp < 1)
            function springAt(t, resp, damp) {
                if (t <= 0) return 0;
                const w = 2 * Math.PI / resp, z = Math.min(damp, 0.999), s = t / 1000;
                const wd = w * Math.sqrt(1 - z * z);
                return 1 - Math.exp(-z * w * s) * (Math.cos(wd * s) + (z * w / wd) * Math.sin(wd * s));
            }
            // reveal: height first with a springy overshoot (tall narrow dome), width later (it spreads into the dock),
            // corners flatten last
            function openingAt(x) {
                const t = x * root.tIn / root.slow;
                return {
                    h: root.spring ? springAt(t, root.spring[0], root.spring[1]) : outBack(x / 0.62),
                    w: root.spring ? Math.min(1.08, springAt(t - root.spring[2], root.spring[3], root.spring[4])) : outCubic((x - 0.22) / 0.78),
                    f: smooth((x - 0.42) / 0.58), u: x
                };
            }
            // hide: what is left of each dimension (1 -> 0; below 0 = dips under the resting bulge for a moment)
            function closing(kind, x) {
                const s = (a, b) => 1 - smooth((x - a) / (b - a));
                switch (kind) {
                case "melt":     // sinks and gathers together, no bounce
                    return { h: s(0, 1), w: 1 - Math.pow(smooth(x), 1.25), f: s(0.1, 0.8), u: s(0, 1) };
                case "puddle":   // drops flat first, then the puddle drains into the bulge
                    return { h: s(0.06, 0.6) - 0.10 * bump(x, 0.45, 0.62, 1), w: 1 + 0.05 * bump(x, 0, 0.3, 0.6) - smooth((x - 0.3) / 0.7) , f: s(0.45, 1), u: s(0.1, 1) };
                case "gather":   // pulls in to a dome, then the edge swallows it and ripples
                    return { h: 1 + 0.16 * bump(x, 0, 0.32, 0.6) - smooth((x - 0.34) / 0.4) - 0.16 * bump(x, 0.62, 0.8, 1), w: s(0.06, 0.6) + 0.10 * bump(x, 0.6, 0.8, 1), f: s(0.05, 0.45), u: s(0.2, 0.9) };
                case "dip": {    // a small lift, then it falls in and settles
                    const y = clamp01((x - 0.16) / 0.5), fall = y * y * (2.2 - 1.2 * y);
                    return { h: 1 + 0.09 * bump(x, 0, 0.14, 0.34) - fall - 0.18 * bump(x, 0.62, 0.76, 1), w: 1 - smooth((x - 0.16) / 0.56) + 0.08 * bump(x, 0.64, 0.8, 1), f: s(0.2, 0.62), u: s(0.16, 0.8) };
                }
                case "spring": { // the opening's own spring, let go
                    const t = x * root.tOut / root.slow;
                    return { h: 1 - springAt(t, 0.5, 0.55), w: 1 - springAt(t - 25, 0.5, 0.72), f: s(0, 0.45), u: s(0, 0.7) };
                }
                }
                return openingAt(1 - x * x);
            }
            readonly property var now: {
                const f = win.from;
                if (opening) {
                    const o = openingAt(x), mix = (a, k) => a + (1 - a) * k;
                    return { h: mix(f.h, o.h), w: mix(f.w, o.w), f: mix(f.f, o.f), u: mix(f.u, o.u) };
                }
                const c = closing(root.closeKind, x), end = clamp01((1 - x) * 8);  // a spring's last remainder: to exactly 0
                return { h: f.h * c.h * end, w: f.w * c.w * end, f: f.f * c.f, u: f.u * c.u };
            }
            readonly property real hp: now.h
            readonly property real wp: now.w
            readonly property real flat: clamp01(now.f)
            readonly property real u: clamp01(now.u)
            // Genie (glue.lua writes "<min|restore> <monitor> <ms> <n>"): q runs 0 -> 1 over the warp plus a settling
            // tail. Minimize: reach up thin to meet the stream, swell as it swallows, wobble to rest.
            // Restore: dip, shoot up a tall droplet stem the window grows out of, snap back, wobble.
            property real q: 1
            property bool gulpIn: true
            readonly property real tail: 1.7          // whole reaction = tail x the warp's own duration
            function startGulp(kind, ms) { gulpIn = kind === "min"; gulpAnim.duration = ms * tail; gulpAnim.restart(); }
            NumberAnimation { id: gulpAnim; target: win; property: "q"; from: 0; to: 1 }
            function bump(x, a, m, b) { return x <= a || x >= b ? 0 : (x < m ? smooth((x - a) / (m - a)) : 1 - smooth((x - m) / (b - m))); }
            function wobble(x) { return x <= 0 ? 0 : Math.exp(-4.2 * x) * Math.sin(x * 2 * Math.PI * 1.6); }
            readonly property real qt: q * tail       // 1 = the warp has just finished
            readonly property real gulpH: q >= 1 ? 0 : gulpIn
                ? 46 * bump(qt, 0.0, 0.42, 0.8) + 24 * bump(qt, 0.6, 0.95, 1.35) - 9 * wobble(qt - 1.15)
                : -8 * bump(qt, 0.0, 0.05, 0.12) + 104 * bump(qt, 0.03, 0.2, 0.62) - 12 * wobble(qt - 0.55)
            readonly property real gulpW: q >= 1 ? 0 : gulpIn
                ? -34 * bump(qt, 0.0, 0.42, 0.75) + 74 * bump(qt, 0.6, 0.98, 1.45) + 16 * wobble(qt - 1.25)
                : 26 * bump(qt, 0.0, 0.05, 0.14) - 46 * bump(qt, 0.05, 0.24, 0.62) + 20 * wobble(qt - 0.55)
            readonly property real hNow: Math.max(4, lerp(15 + gulpH, dockH, hp))
            readonly property real wNow: lerp(110 + gulpW, dockW, wp)
            readonly property real cornerFinal: Math.min(dockH * 0.42, 34)
            // fillets: soft and wide at rest (a smooth hump), still generous on the open dock
            readonly property real fx: lerp(44, 30, smooth(u * 1.4))
            readonly property real fy: Math.min(hNow * 0.5, lerp(7, 24, smooth(u * 1.4)))
            // corners: fully round while it's a dome, then the dock's radius
            readonly property real rx: Math.min(wNow / 2, lerp(wNow / 2, cornerFinal, flat))
            readonly property real ry: Math.max(0, Math.min(hNow - fy, lerp(hNow - fy, cornerFinal, flat)))
            readonly property real xl: cx - wNow / 2
            readonly property real xr: cx + wNow / 2
            readonly property real top: baseY - hNow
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
                const B = win.baseY, xl = win.xl, xr = win.xr, T = win.top;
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
                        x2: 0; y2: win.baseY
                        GradientStop { position: 0; color: Theme.withAlpha(Qt.lighter(Theme.hostSurface, 1.5), 0.9) }
                        GradientStop { position: 0.35; color: Theme.withAlpha(Theme.hostSurface, 0.86) }
                        GradientStop { position: 1; color: Theme.withAlpha(Theme.hostSurface, 0.92) }
                    }
                    PathSvg { path: win.outline }
                }
            }

            // Rim: a soft wide glow + a thin bright line along the outline (fillet to fillet) ...
            readonly property string rimPath: {
                const B = win.baseY, xl = win.xl, xr = win.xr, T = win.top;
                const fx = win.fx, fy = win.fy, rx = win.rx, ry = win.ry, k = win.k;
                return `M ${xl - fx} ${B}`
                    + ` C ${xl - fx + k * fx} ${B} ${xl} ${B - fy + k * fy} ${xl} ${B - fy}`
                    + ` L ${xl} ${T + ry}`
                    + ` C ${xl} ${T + ry - k * ry} ${xl + rx - k * rx} ${T} ${xl + rx} ${T}`
                    + ` L ${xr - rx} ${T}`
                    + ` C ${xr - rx + k * rx} ${T} ${xr} ${T + ry - k * ry} ${xr} ${T + ry}`
                    + ` L ${xr} ${B - fy}`
                    + ` C ${xr} ${B - fy + k * fy} ${xr + fx - k * fx} ${B} ${xr + fx} ${B}`;
            }
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: Theme.withAlpha(Theme.primary, 0.25)
                    strokeWidth: 7
                    capStyle: ShapePath.FlatCap
                    joinStyle: ShapePath.RoundJoin
                    PathSvg { path: win.rimPath }
                }
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: Theme.withAlpha(Qt.lighter(Theme.primary, 1.3), 0.95)
                    strokeWidth: 1.6
                    capStyle: ShapePath.FlatCap
                    PathSvg { path: win.rimPath }
                }
            }
            // ... and the edge line continuing left and right from the fillets, fading out
            Repeater {
                model: [-1, 1]
                Item {
                    id: legItem
                    required property int modelData
                    readonly property bool isRight: modelData > 0
                    width: win.leg + 40
                    height: 8
                    x: isRight ? win.xr + win.fx : win.xl - win.fx - width
                    y: win.baseY - height / 2
                    Rectangle {   // glow
                        anchors.fill: parent
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: Theme.withAlpha(Theme.primary, legItem.isRight ? 0.25 : 0) }
                            GradientStop { position: 1; color: Theme.withAlpha(Theme.primary, legItem.isRight ? 0 : 0.25) }
                        }
                    }
                    Rectangle {   // line
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        height: 1.6
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: Theme.withAlpha(Qt.lighter(Theme.primary, 1.3), legItem.isRight ? 0.95 : 0) }
                            GradientStop { position: 1; color: Theme.withAlpha(Qt.lighter(Theme.primary, 1.3), legItem.isRight ? 0 : 0.95) }
                        }
                    }
                }
            }
        }
    }
}
