#!/usr/bin/env python3
"""Obsidian Bloom: focus timer countdown in the island, next to the clock.

A ring that empties and the time left. Click pauses/continues, middle click stops. State comes from
hypr/focus.lua through the new singleton Services/ObFocusTimer.qml (also used by the Study Mode tile).
While a countdown runs, the island stays on its home face instead of switching to the media face by itself.

Usage: focus-timer.py <dms-root>
"""
import sys

root = sys.argv[1].rstrip("/")


def patch(path, edits):
    p = f"{root}/{path}"
    s = open(p).read()
    for old, new in edits:
        assert s.count(old) == 1, f"DMS changed {path}: update focus-timer.py ({old[:60]!r})"
        s = s.replace(old, new)
    open(p, "w").write(s)


open(f"{root}/Services/ObFocusTimer.qml", "w").write(r'''pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

// Obsidian Bloom focus timer: state written by hypr/focus.lua
Singleton {
    id: root

    readonly property string dir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/obsidian-bloom/"
    property string state: "idle"
    property string kind: "sprint"
    property real ends: 0
    property real pausedLeft: 0
    property real total: 0
    property real now: Date.now() / 1000

    readonly property bool active: state !== "idle"
    readonly property bool running: state === "running"
    readonly property bool paused: state === "paused"
    readonly property bool done: state === "done"
    readonly property int left: running ? Math.max(0, Math.ceil(ends - now)) : (paused ? pausedLeft : 0)
    readonly property real fraction: done ? 1 : (total > 0 ? Math.max(0, Math.min(1, left / total)) : 0)
    readonly property string label: {
        const h = Math.floor(left / 3600), m = Math.floor(left / 60) % 60, s = left % 60;
        const pad = v => String(v).padStart(2, "0");
        return (kind === "break" ? "Break " : "") + (h > 0 ? h + ":" + pad(m) + ":" + pad(s) : m + ":" + pad(s));
    }

    function call(code) {
        Quickshell.execDetached(["hyprctl", "eval", code]);
    }

    FileView {
        path: root.dir + "focus.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const d = JSON.parse(text());
                root.now = Date.now() / 1000;
                root.ends = d.ends || 0;
                root.pausedLeft = d.left || 0;
                root.total = d.total || 0;
                root.kind = d.kind || "sprint";
                root.state = d.state || "idle";
            } catch (e) {}
        }
    }
    // The owner's college tracker ("Charge to 110" app) starts and stops the timer by writing
    // {"id","at":<epoch ms>,"cmd":"start|pause|stop","minutes","rest"} here. Only these commands, only numbers, only fresh ones.
    property string lastRequest: ""
    FileView {
        path: root.dir + "focus-request.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            let r;
            try {
                r = JSON.parse(text());
            } catch (e) {
                return;
            }
            if (!r || typeof r.id !== "string" || r.id === root.lastRequest || !(Math.abs(Date.now() - r.at) < 15000))
                return;
            root.lastRequest = r.id;
            const num = (v, max) => Math.max(0, Math.min(max, Number(v) || 0));
            if (r.cmd === "start" && num(r.minutes, 360) > 0)
                root.call("OB.focus_start(" + num(r.minutes, 360) + "," + num(r.rest, 60) + ")");
            else if (r.cmd === "pause")
                root.call("OB.focus_pause()");
            else if (r.cmd === "stop")
                root.call("OB.focus_stop()");
        }
    }
    Timer {
        interval: 250
        repeat: true
        running: root.running
        onTriggered: root.now = Date.now() / 1000
    }
}
''')

# Instant Replay captures the screen all the time, which DMS takes for screen sharing: it kept Do Not Disturb on for
# good and muted every notification (2026-12-23). Off by default; the switch stays in Settings > Notifications.
patch("Common/settings/SettingsSpec.js", [
    ("notificationDndWhileScreenSharing: {\n        def: true", "notificationDndWhileScreenSharing: {\n        def: false"),
])

# The timer's alarm shows even in Do Not Disturb
patch("Services/NotificationService.qml", [
    ("""            "bypassDnd": false,
            "urgency": baseUrgency
""", """            "bypassDnd": notif.appName === "Obsidian Bloom Timer",
            "urgency": baseUrgency
"""),
])

patch("Modules/DIsland/Activities/HomeCompact.qml", [
    ("import QtQuick\n", "import QtQuick\nimport QtQuick.Shapes\n"),
    ('.concat(["clock"]).concat(', '.concat(["clock"]).concat(ObFocusTimer.active ? ["obFocus"] : []).concat('),
    ('        switch (groupId) {\n        case "media":\n',
     '        switch (groupId) {\n        case "obFocus":\n'
     '            ObFocusTimer.call(ObFocusTimer.done ? "OB.focus_stop()" : "OB.focus_pause()");\n            return;\n'
     '        case "media":\n'),
    ("            if (event.button === Qt.MiddleButton) {\n",
     "            if (event.button === Qt.MiddleButton) {\n"
     "                if (group.isObFocus)\n                    ObFocusTimer.call(\"OB.focus_stop()\");\n"),
    ('        readonly property bool isMedia: group.groupId === "media"\n',
     '        readonly property bool isMedia: group.groupId === "media"\n'
     '        readonly property bool isObFocus: group.groupId === "obFocus"\n'),
    ("            AudioVisualization {\n", r'''            // ---- Obsidian Bloom: focus timer ----
            Item {
                id: obRing
                visible: group.isObFocus
                width: root.iconSize
                height: root.iconSize
                opacity: ObFocusTimer.paused ? 0.55 : 1
                Behavior on opacity { NumberAnimation { duration: Theme.shortDuration } }
                readonly property real thick: Math.max(2, width * 0.15)
                property real sweep: 360 * ObFocusTimer.fraction
                Behavior on sweep { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

                Shape {
                    anchors.fill: parent
                    visible: !ObFocusTimer.paused && !ObFocusTimer.done
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeColor: Theme.withAlpha(Theme.primary, 0.25)
                        strokeWidth: obRing.thick
                        fillColor: "transparent"
                        PathAngleArc { centerX: obRing.width / 2; centerY: obRing.height / 2; radiusX: (obRing.width - obRing.thick) / 2; radiusY: radiusX; startAngle: 0; sweepAngle: 360 }
                    }
                    ShapePath {
                        strokeColor: Theme.primary
                        strokeWidth: obRing.thick
                        capStyle: ShapePath.RoundCap
                        fillColor: "transparent"
                        PathAngleArc { centerX: obRing.width / 2; centerY: obRing.height / 2; radiusX: (obRing.width - obRing.thick) / 2; radiusY: radiusX; startAngle: -90; sweepAngle: obRing.sweep }
                    }
                }
                DIcon {
                    anchors.centerIn: parent
                    visible: ObFocusTimer.paused || ObFocusTimer.done
                    name: ObFocusTimer.done ? "check_circle" : "pause"
                    size: root.iconSize
                    color: Theme.primary
                    filled: true
                }
                SequentialAnimation {
                    running: group.isObFocus && ObFocusTimer.done
                    onRunningChanged: if (!running) obRing.scale = 1  // a break can follow mid-beat
                    loops: 4
                    NumberAnimation { target: obRing; property: "scale"; to: 1.25; duration: 420; easing.type: Easing.OutCubic }
                    NumberAnimation { target: obRing; property: "scale"; to: 1; duration: 620; easing.type: Easing.InOutSine }
                }
            }

            NumericText {
                visible: group.isObFocus && !ObFocusTimer.done
                text: group.vertical ? Math.ceil(ObFocusTimer.left / 60) : ObFocusTimer.label
                reserveText: group.vertical ? "00" : (ObFocusTimer.kind === "break" ? "Break " : "") + (ObFocusTimer.left >= 3600 ? "0:00:00" : "00:00")
                color: ObFocusTimer.paused ? Theme.surfaceTextMedium : Theme.surfaceText
                font.pixelSize: root.textSize
            }

            StyledText {
                visible: group.isObFocus && ObFocusTimer.done && !group.vertical
                text: "Done"
                color: Theme.primary
                font.pixelSize: root.textSize
                font.weight: Font.Medium
            }

            AudioVisualization {
'''),
])

patch("Modules/DIsland/IslandController.qml", [
    ("import qs.Modules.DDash\n", "import qs.Modules.DDash\nimport qs.Services\n"),
    ("    function autoSwitchToMedia() {\n",
     "    // Obsidian Bloom: the countdown lives on the home face\n"
     "    property bool obFocusActive: ObFocusTimer.active\n"
     "    onObFocusActiveChanged: {\n"
     "        if (!obFocusActive)\n            return;\n"
     "        mediaPreferred = false;\n"
     "        if (activeActivity === \"media\" && !expanded)\n            activeActivity = \"home\";\n"
     "    }\n\n"
     "    function autoSwitchToMedia() {\n"
     "        if (obFocusActive)\n            return;\n"),
])
print("focus timer patch applied")
